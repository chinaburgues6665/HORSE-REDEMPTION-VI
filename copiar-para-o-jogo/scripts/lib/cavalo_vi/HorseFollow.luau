--!nonstrict
-- HorseFollow: acompanhar o jogador a pe. A tecla liga e desliga; sem ela o cavalo nunca sai do lugar.
-- Ele NAO vai ate o jogador: vai ate um lugar ATRAS E AO LADO dele, e anda junto por ali. Duas formas de andar:
--   lado: perto e com caminho livre, conduzido por HorseMovement (a mesma conducao da montaria) ate o lugar,
--         contornando um circulo em volta do jogador e desviando do que HorsePhysics ve;
--   rota: longe ou com algo no meio, a ordem do proprio jogo de ir ate uma pessoa (TASK_GO_TO_ENTITY), que acha o
--         caminho. Assim que ha linha livre e ele esta perto, volta para "lado".
-- Estados: IDLE (desligado), APPROACH (longe, vindo), FOLLOW (andando junto), STOP (parado perto) e MOUNTED.
local Movimento = require("cavalo_vi/HorseMovement")
local Fisica = require("cavalo_vi/HorsePhysics")
local Seguir = {}
Seguir.__index = Seguir

local ATRAS_M, LADO_M, SO_ATRAS_M = 3.4, 3.4, 5.2 -- o lugar dele; sem espaco dos lados, so atras
local VOLTA_M = 4.0 -- raio que ele contorna quando o jogador esta no caminho
local PERIGO_M = 3.3 -- daqui para dentro ele e preso na hora: nunca encosta no jogador
local PARA_M, SAI_M = 6.3, 8.0 -- entre os centros; a folga entre parar e sair e o que evita o vai e volta
local FREIA_S = 0.7 -- na rota do jogo, para com esta antecedencia
local PREVE_S, PREVE_M = 0.9, 2.6 -- se nesse tempo os dois passariam a menos disto, ele para antes
local SAI_S = 0.4 -- o jogador precisa estar longe por este tempo
local CHEGA_M = 5.0 -- ate onde a ordem do jogo leva
local ROTA_M, LADO_ATE_M = 20, 15 -- alem do primeiro usa a rota do jogo; aquem do segundo volta a "lado"
local ROTA_MIN_S = 2.0
local LONGE_M = 16 -- mais que isto e APPROACH
local BUSCA_M = 45 -- mais que isto: um unico reposicionamento, em lugar seguro
local BUSCA_CADA_S = 20
local QUIETO_S = 1.2 -- tempo minimo parado
local ACALMA_S, ACALMA_MS = 1.4, 2.2 -- antes de parar de vez, diminui ate o passo
local OLHA_S = 2 -- de quanto em quanto confere se ele esta mesmo vindo
local LOGS_MAX = 150

function Seguir.novo(cfg, Jogo, chamada)
    local meu = table.clone(cfg)
    -- a pe ele cuida do proprio caminho, seja qual for a ajuda escolhida para montar
    meu.ajuda, meu.giro_galope, meu.aceleracao = "total", math.max(cfg.giro_galope, 60), math.max(cfg.aceleracao, 0.9)
    local self = setmetatable({ cfg = cfg, Jogo = Jogo, chamada = chamada, ligado = false, estado = "IDLE", em = 0,
        buscou = -math.huge, t = 0, logs = 0, mov = Movimento.novo(meu, Jogo), fis = Fisica.novo(meu, Jogo) }, Seguir)
    self:zerar()
    return self
end

function Seguir:anotar(texto)
    if self.logs < LOGS_MAX then
        self.logs += 1
        self.Jogo.log("seguir: " .. texto)
    end
end

function Seguir:mudar(e)
    if e ~= self.estado then
        self:anotar(string.format("%s > %s%s", self.estado, e, if self.d then string.format(" (a %.1f m)", self.d) else ""))
        self.estado, self.em = e, 0
    end
end

function Seguir:zerar()
    self.passo, self.trocou, self.fora, self.fecha = nil, 9, 0, 0
    self.presos, self.olhou, self.ox, self.oy, self.d = 0, 0, nil, nil, nil
    self.modo, self.modo_ha, self.acalma = nil, 0, 0
    self.vp, self.vh, self.ap, self.ah, self.dir = { 0, 0 }, { 0, 0 }, nil, nil, nil
    self.lado, self.troca_ha, self.livre, self.livre_ha, self.barrado, self.emperrado = nil, 0, { true, true }, 9, 0, 0
end

function Seguir:ligar()
    self:zerar()
    self.ligado = true
    self:mudar("STOP")
    self.em = 9
end

function Seguir:colidir(h, sim)
    if (self.atravessa == true) == sim and self.jog ~= nil then
        self.atravessa = not sim
        self.Jogo.colisao_entre(self.jog, h, sim)
    end
end

-- `h` = o cavalo, se for para ele parar. `ja`: ele vai ser movido (chamada), nao ha o que frear.
function Seguir:desligar(h, montado, ja)
    if self.ligado and h ~= nil then
        self:frear(h)
        self.parando = not ja and self.estado ~= "STOP"
        if ja then
            self.Jogo.parar(h)
        end
    end
    if montado or h == nil then
        self.parando = false
    end
    self.ligado = false
    if montado then
        self.atravessa = false -- montar e desmontar cuidam da colisao
    end
    self:mudar(if montado then "MOUNTED" else "IDLE")
end

-- Prepara a parada: do trote ou galope ele cai para o passo antes de ficar quieto.
function Seguir:frear(h)
    self.passo, self.fora, self.presos = nil, 0, 0
    self.acalma = if (self.Jogo.velocidade(h) or 0) > ACALMA_MS then ACALMA_S else 0
end

function Seguir:ficar(h)
    self:frear(h)
    self:mudar("STOP")
end

-- Diminui no rumo em que ja vai e depois fica preso no lugar. `ja`: sem tempo para isso.
function Seguir:aquietar(h, ia, dt, ja)
    if ja or self.acalma <= 0 or (self.Jogo.velocidade(h) or 0) <= ACALMA_MS then
        self.acalma, self.modo = 0, nil
        ia:quieto(h, dt, ja)
        return
    end
    self.acalma -= dt
    self:conduzir(h, self.mov.rumo or ((self.Jogo.direcao(h) or 0) + math.pi / 2), 1, dt)
end

-- 1 passo, 2 trote, 3 galope. Longe, vai mais rapido que o jogador; perto, no maximo como ele; no meio, continua
-- como esta. Essa faixa do meio e o que evita trocar de andadura toda hora.
function Seguir:ritmo_do_caminho(d, v)
    local r = self.passo
    if d > 22 or (d > 16 and v > 4.3) then
        return 3
    elseif d > 14 then
        return math.max(2, r or 2)
    elseif d < (if r == 3 then 11.5 else 10) then
        return if v > 4.3 then 2 else 1
    end
    if r == nil then
        return if v > 4.3 then 3 elseif v > 2.2 then 2 else 1
    end
    return if v > 2.2 then math.max(r, 2) else r
end

-- Entra no modo pedido sem perder a velocidade em que ja vem.
function Seguir:usar(h, modo, motivo)
    if modo == self.modo then
        return
    end
    if self.modo ~= nil or motivo then
        self:anotar(string.format("%s%s, a %.1f m", if modo == "lado" then "indo para o lado do jogador" else "pela rota do jogo",
            if motivo then " (" .. motivo .. ")" else "", self.d or 0))
    end
    self.modo, self.modo_ha, self.passo, self.trocou, self.ox = modo, 0, nil, 9, nil
    self.barrado, self.emperrado = 0, 0
    if modo == "lado" then
        self.Jogo.soltar_andadura(h)
        self.mov:zerar()
        self.fis:zerar()
        self.mov.continua = false -- ordens inteiras: perto do jogador a reducao tem de valer
        self.mov.vel = Movimento.escala(self.Jogo.velocidade(h) or 0)
    end
end

function Seguir:conduzir(h, rumo, ritmo, dt)
    self:usar(h, "lado")
    local ms = self.Jogo.velocidade(h) or 0
    local f = self.fis:olhar(h, self.mov.rumo or rumo, ms, dt)
    self.mov:conduzir(h, { x = 0, y = 0, empurrao = 0, frear = false, acelerar = false, rumo = rumo, ritmo = ritmo }, 4, f, 1, dt)
    return f, ms
end

-- Velocidades alisadas dos dois e a direcao em que o jogador anda.
function Seguir:medir(p, x, y, hx, hy, dt)
    local function alisa(v, antes, nx, ny)
        if antes ~= nil and dt > 0 then
            local vx, vy = (nx - antes[1]) / dt, (ny - antes[2]) / dt
            if vx * vx + vy * vy < 900 then -- salto de posicao nao e velocidade
                local k = 1 - math.exp(-dt / 0.15)
                v[1] += (vx - v[1]) * k
                v[2] += (vy - v[2]) * k
            end
        end
        return { nx, ny }
    end
    self.ap, self.ah = alisa(self.vp, self.ap, x, y), alisa(self.vh, self.ah, hx, hy)
    if self.dir == nil then
        self.dir = (self.Jogo.direcao(p) or 0) + math.pi / 2
    end
    if self.vp[1] ^ 2 + self.vp[2] ^ 2 > 0.5 then
        self.dir += self.Jogo.volta(math.atan2(self.vp[2], self.vp[1]) - self.dir) * (1 - math.exp(-dt / 0.4))
    end
end

-- Os dois vao passar perto demais daqui a pouco?
function Seguir:vai_bater(x, y, hx, hy)
    local rx, ry = x - hx, y - hy
    local wx, wy = self.vh[1] - self.vp[1], self.vh[2] - self.vp[2]
    local w2 = wx * wx + wy * wy
    if w2 < 0.25 then
        return false
    end
    local t = (rx * wx + ry * wy) / w2
    return t > 0 and t < PREVE_S and math.sqrt((rx - wx * t) ^ 2 + (ry - wy * t) ^ 2) < PREVE_M
end

-- O lugar dele: atras e ao lado, do lado em que ja esta. Sem espaco ali, o outro lado; sem nenhum, so atras.
function Seguir:lugar(p, x, y, z, hx, hy, dt)
    local c, s = math.cos(self.dir), math.sin(self.dir)
    local function ponto(lado)
        local a, l = if lado == 0 then SO_ATRAS_M else ATRAS_M, LADO_M * lado -- lado: 1 esquerda, -1 direita
        return x - c * a - s * l, y - s * a + c * l
    end
    self.livre_ha += dt
    if self.livre_ha >= 0.5 then
        self.livre_ha = 0
        for i, lado in { 1, -1 } do
            local px, py = ponto(lado)
            local d = math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
            local ux, uy = (px - x) / d, (py - y) / d
            local chao = self.Jogo.chao(px, py, z + 1.5)
            self.livre[i] = self.Jogo.raio(x, y, z, x + ux * (d + 1.2), y + uy * (d + 1.2), z, p) == nil
                and not (chao ~= nil and math.abs(chao - (z - 1)) > 2)
        end
    end
    local onde = -(hx - x) * s + (hy - y) * c -- + esta a esquerda do jogador
    local quer = if onde >= 0 then 1 else -1
    if self.lado == nil then
        self.lado = quer
    end
    -- so troca de lado se ele ja passou bem para o outro, por um tempo
    self.troca_ha = if quer ~= self.lado and math.abs(onde) > 1.5 then self.troca_ha + dt else 0
    if self.troca_ha > 0.8 then
        self.lado, self.troca_ha = quer, 0
    end
    local lado = self.lado
    if not self.livre[if lado == 1 then 1 else 2] then
        lado = if self.livre[if lado == 1 then 2 else 1] then -lado else 0
    end
    return ponto(lado)
end

-- Rumo e velocidade para chegar ao lugar sem passar por cima do jogador.
function Seguir:rumo_ate(px, py, x, y, hx, hy, v)
    local Jogo = self.Jogo
    local fx, fy = px - hx, py - hy
    local falta = math.sqrt(fx * fx + fy * fy)
    local c, s = math.cos(self.dir), math.sin(self.dir)
    local base = Movimento.escala(v)
    if v > 0.8 and falta < 3.5 then
        -- ja esta no lugar: anda paralelo ao jogador e corrige aos poucos
        local frente = fx * c + fy * s
        return math.atan2(s + fy * 0.12, c + fx * 0.12), base + 0.22 * frente, falta
    end
    local rumo = math.atan2(fy, fx)
    local rx, ry = x - hx, y - hy
    local d = math.max(0.01, math.sqrt(rx * rx + ry * ry))
    local reto = Jogo.volta(math.atan2(ry, rx) - rumo) -- onde o jogador esta, visto do caminho; + = a esquerda
    local meio = if d > VOLTA_M then math.asin(VOLTA_M / d) else math.pi / 2 + 0.3
    if math.abs(reto) < meio and d * math.cos(reto) < falta + 1 then
        rumo = Jogo.volta(math.atan2(ry, rx) + (if reto >= 0 then -1 else 1) * (meio + 0.05))
    end
    return rumo, base + 0.3 * (falta - 1.5), falta
end

function Seguir:trazer(p, h, motivo)
    if self.t - self.buscou < BUSCA_CADA_S then
        return false
    end
    self.buscou = self.t
    self:anotar("reposicionando: " .. motivo)
    if not self.chamada:trazer(p, h) then
        return false
    end
    self:zerar()
    self:mudar("STOP")
    return true
end

-- Um quadro com o cavalo solto. Devolve false se nao esta seguindo (o cavalo e do HorseAI).
-- `ia` segura o cavalo quando ele tem de ficar parado.
function Seguir:tick(p, h, ia, dt)
    self.t += dt
    local Jogo = self.Jogo
    if not self.ligado then
        -- desligou andando: termina de parar; a colisao volta quando os dois nao estao um dentro do outro
        local d = Jogo.distancia(p, h)
        if self.parando then
            self:aquietar(h, ia, dt, d < PERIGO_M)
            self.parando = not Jogo.seguro(h)
        end
        if self.atravessa and d > 2.6 and (Jogo.velocidade(h) or 0) < 0.5 then
            self:colidir(h, true)
        end
        return self.parando
    end
    self.em += dt
    self.modo_ha += dt
    local x, y, z = Jogo.posicao(p)
    local hx, hy, hz = Jogo.posicao(h)
    if x == nil or hx == nil then
        return true
    end
    local d = math.sqrt((x - hx) ^ 2 + (y - hy) ^ 2)
    local v, ms = Jogo.velocidade(p) or 0, Jogo.velocidade(h) or 0
    -- rapidez com que a distancia encolhe, venha ela do cavalo ou do jogador
    local fecha = if self.d ~= nil and self.d - d < 3 then math.max(0, (self.d - d) / math.max(dt, 0.001)) else 0
    self.fecha = (self.fecha or 0) + (fecha - (self.fecha or 0)) * (1 - math.exp(-dt / 0.1))
    self.d = d
    self.jog = p
    self:medir(p, x, y, hx, hy, dt)
    -- andando perto do jogador ele nao colide com ele, entao nao tem como derrubar nem empurrar; parado, volta
    local parado = self.estado == "STOP"
    if not parado then
        self:colidir(h, false)
    elseif d > 2.6 and Jogo.seguro(h) then
        self:colidir(h, true)
    end
    local perigo = d < PERIGO_M or self:vai_bater(x, y, hx, hy)

    if Jogo.em_veiculo(p) then
        if not parado then
            self:ficar(h)
        end
        self:aquietar(h, ia, dt, perigo)
        return true
    end
    -- Longe demais (veiculo, viagem): traz uma vez para um lugar seguro e segue dali.
    if (d > BUSCA_M or math.abs(z - hz) > 12) and v < 9 and self:trazer(p, h, string.format("a %.0f m", d)) then
        return true
    end

    if parado then
        self.fora = if d > SAI_M then self.fora + dt else 0
        if self.fora < SAI_S or self.em < QUIETO_S or perigo then
            self:aquietar(h, ia, dt, perigo)
            return true
        end
        ia:largar(h)
        self.modo, self.passo, self.trocou, self.olhou, self.ox, self.presos = nil, nil, 9, 0, nil, 0
        self:mudar(if d > LONGE_M then "APPROACH" else "FOLLOW")
    elseif perigo or (v < 0.4 and d <= PARA_M) or (self.modo == "rota" and d <= CHEGA_M + 0.5 + FREIA_S * self.fecha) then
        self:ficar(h)
        self:aquietar(h, ia, dt, perigo)
        return true
    elseif self.estado == "APPROACH" and d < LONGE_M - 3 then
        self:mudar("FOLLOW")
    elseif self.estado == "FOLLOW" and d > LONGE_M + 3 then
        self:mudar("APPROACH")
    end

    local px, py = self:lugar(p, x, y, z, hx, hy, dt)
    -- ha algo solido entre ele e o lugar? Olha na altura do peito, 4 vezes por segundo.
    self.viu = (self.viu or 0) - dt
    if self.viu <= 0 then
        self.viu = 0.25
        self.tapado = Jogo.raio(hx, hy, hz + 0.2, px, py, z + 0.2, h) ~= nil
        self.barrado = if self.tapado then self.barrado + 1 else 0
    end
    if self.modo ~= "rota" then
        if d > ROTA_M then
            self:usar(h, "rota")
        elseif self.barrado >= 2 or self.emperrado > 1.2 then
            self:usar(h, "rota", if self.barrado >= 2 then "algo no caminho" else "nao saia do lugar")
        end
    elseif self.modo_ha > ROTA_MIN_S and d < LADO_ATE_M and not self.tapado then
        self:usar(h, "lado")
    end

    if self.modo ~= "rota" then
        local rumo, ritmo, falta = self:rumo_ate(px, py, x, y, hx, hy, v)
        if v < 0.4 and falta < 1.2 then
            self:ficar(h)
            self:aquietar(h, ia, dt, false)
            return true
        end
        local f = self:conduzir(h, rumo, math.clamp(ritmo, 1, 3), dt)
        self.emperrado = if f.parar or (ms < 0.35 and self.modo_ha > 1) then self.emperrado + dt else 0
        self.olhou += dt
        if self.olhou >= OLHA_S then
            self.olhou = 0
            self:anotar(string.format("ao lado: a %.1f m do jogador e %.1f m do lugar, ritmo %.1f, cavalo %.1f m/s, jogador %.1f m/s", d, falta, self.mov.vel, ms, v))
        end
        return true
    end

    -- ROTA DO JOGO: uma ordem por andadura; a ordem ja acompanha o jogador, repetir so daria tranco
    self.trocou += dt
    local r = self:ritmo_do_caminho(d, v)
    if self.passo == nil or (r ~= self.passo and self.trocou >= 0.8) then
        self.passo, self.trocou = r, 0
        Jogo.ir_ate(h, p, CHEGA_M, r)
    end

    -- ele esta vindo mesmo? Mede quanto andou NA DIRECAO do jogador.
    if self.ox == nil then
        self.ox, self.oy, self.olhou = hx, hy, 0
        return true
    end
    self.olhou += dt
    if self.olhou >= OLHA_S then
        local ux, uy = (x - self.ox), (y - self.oy)
        local n = math.max(0.01, math.sqrt(ux * ux + uy * uy))
        local andou = math.sqrt((hx - self.ox) ^ 2 + (hy - self.oy) ^ 2)
        local para_ele = ((hx - self.ox) * ux + (hy - self.oy) * uy) / n
        self:anotar(string.format("a %.1f m, passo %d, cavalo %.1f m/s, jogador %.1f m/s, chegou %.1f m mais perto", d, self.passo, ms, v, para_ele))
        self.ox, self.oy, self.olhou = hx, hy, 0
        if andou < 0.5 or para_ele < -0.5 then
            self.presos += 1
            if self.presos == 1 then
                return true -- os primeiros segundos podem ser so ele se virando
            end
            self:anotar(if andou < 0.5 then "nao saiu do lugar, mandando de novo" else "indo para longe, mandando de novo")
            if self.presos >= 4 then
                if d > 10 and self:trazer(p, h, "preso") then
                    ia:largar(h)
                    return true
                end
                self:ficar(h) -- sem caminho: espera quieto e tenta de novo depois
                self.modo = nil
                self.em = -3
                return true
            end
            Jogo.ir_ate(h, p, CHEGA_M, self.passo)
        else
            self.presos = 0
        end
    end
    return true
end

return Seguir
