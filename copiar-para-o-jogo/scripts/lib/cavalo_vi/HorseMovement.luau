--!nonstrict
-- HorseMovement: conduz o cavalo. As patas sao do jogo: o mod manda o cavalo ir reto ate um
-- ponto a frente do focinho e vai girando esse ponto, para ele fazer curva em vez de escorregar.
-- Metodo e tempos de curva adaptados do Ofhorse 1.0.0, (c) keiranross, GPL-3.0.
-- Novidades: andaduras, freio, folego, recuo, desvio, ladeira.
local Movimento = {}
Movimento.__index = Movimento

local PONTO_M = 120.0
local REPETE_S, ESPERA_S = 6.0, 0.3 -- cada ordem nova da um tranquinho nas patas: refaz so quando precisa
local TEMPO_MS = 30000
local ADIANTE_PASSO, ADIANTE_GALOPE = math.rad(30), math.rad(15)
local CORPO_PASSO, CORPO_GALOPE = math.rad(120), math.rad(60)
local MAX_DO_FOCINHO = math.rad(40)
local ACEL_GIRO, ACEL_GIRO_GALOPE = math.rad(130), math.rad(70) -- a curva entra e sai aos poucos
local MEIA_VOLTA, CURVA_ABERTA = math.rad(110), math.rad(35)
local SUAVE_S = 0.15

function Movimento.novo(cfg, Jogo)
    local self = setmetatable({ cfg = cfg, Jogo = Jogo, folego = 1, ritmo = nil }, Movimento)
    self:zerar()
    return self
end

function Movimento:zerar()
    self.taxa_freio = 0
    self.sx, self.sy = 0, 0
    self.rumo, self.giro, self.vel, self.cam, self.impulso = nil, 0, 0, nil, 1
    self.ordem_ha, self.ordem_rumo, self.ordem_vel = math.huge, nil, 0
    self.taxa, self.enviada, self.enviou_ha, self.prova = 0, 0, 0, 0
    self.parado, self.recuando, self.cansado = true, false, false
end

function Movimento:mudar_ritmo(h, r)
    if r ~= self.ritmo then
        self.ritmo = r
        self.Jogo.ritmo(h, r)
    end
end

-- m/s que o cavalo do jogo faz em cada pedido (1 passo, 2 trote, 3 galope), por alto: so serve para a conferencia
local function esperado(v)
    return if v <= 1 then 1.5 * v elseif v <= 2 then 1.5 + 3 * (v - 1) else 4.5 + 5 * (v - 2)
end

-- O contrario: que pedido da mais ou menos `ms` metros por segundo
function Movimento.escala(ms)
    return if ms <= 1.5 then ms / 1.5 elseif ms <= 4.5 then 1 + (ms - 1.5) / 3 else math.min(3, 2 + (ms - 4.5) / 5)
end

-- VELOCIDADE CONTINUA. Em vez de uma ordem nova a cada degrau, muda a velocidade da ordem em curso.
-- Na primeira arrancada o mod confere se o jogo obedece; se nao, volta ao jeito antigo e registra.
function Movimento:ajustar(h, ms, livre, dt)
    if self.continua == false then
        return
    end
    self.enviou_ha += dt
    if self.enviou_ha >= 0.05 and math.abs(self.vel - self.enviada) > 0.01 then
        if not self.Jogo.andadura(h, self.vel) then
            self.continua = false
            return
        end
        self.enviada, self.enviou_ha = self.vel, 0
    end
    if self.continua == true then
        return
    end
    -- a ordem foi dada bem mais devagar, a velocidade subiu sem outra ordem e ja assentou: ele acelerou?
    local vale = livre and self.vel >= 1.7 and self.vel - self.ordem_vel >= 0.6 and math.abs(self.vel - self.enviada) < 0.02
    self.prova = if vale then self.prova + dt else 0
    if self.prova >= 1.2 then
        self.continua = ms > (esperado(self.vel) + esperado(self.ordem_vel)) / 2
        self.Jogo.log(string.format("velocidade continua: %s (ordem %.1f, pedida %.1f, o jogo diz %s, real %.1f m/s)",
            if self.continua then "funciona" else "o jogo nao obedece, volto a dar ordens", self.ordem_vel, self.vel,
            tostring(self.Jogo.andadura_pedida(h)), ms))
    end
end

function Movimento:alvo(marcha)
    local c = self.cfg
    return ({ c.passo, c.trote, c.canter, c.galope })[marcha] or 0
end

function Movimento:fracao()
    return math.clamp((self.vel - self.cfg.passo) / math.max(0.1, self.cfg.galope - self.cfg.passo), 0, 1)
end

-- Folego: gasta no galope acelerado, volta no resto. Devolve se pode acelerar.
function Movimento:folego_tick(gastando, dt)
    -- com o mod de saude instalado, quem conta o folego e ele
    local v = self.vital
    if v ~= nil then
        self.folego, self.cansado = v.folego or 1, v.pode_acelerar == false
        return not self.cansado
    end
    if self.cfg.folego_infinito then
        self.folego, self.cansado = 1, false
        return true
    end
    if gastando then
        self.folego = math.max(0, self.folego - dt / self.cfg.folego_s)
        if self.folego == 0 then
            self.cansado = true
        end
    else
        self.folego = math.min(1, self.folego + dt / self.cfg.recupera_s)
        if self.folego >= 0.3 then
            self.cansado = false
        end
    end
    return not self.cansado
end

function Movimento:parar(h)
    self.vel, self.rumo, self.giro, self.ordem_rumo = 0, nil, 0, nil
    self:mudar_ritmo(h, nil)
    if not self.parado then
        self.parado = true
        self.Jogo.parar(h)
    end
end

function Movimento:recuar(h)
    local Jogo = self.Jogo
    local d = Jogo.direcao(h)
    if d == nil then
        return
    end
    self.recuando = true
    local a = d + math.pi / 2
    -- atras tem beirada ou parede?
    local x, y, z = Jogo.posicao(h)
    if x == nil then
        return
    end
    local tx, ty = x - math.cos(a) * 1.8, y - math.sin(a) * 1.8
    local chao = Jogo.chao(tx, ty, z + 0.5)
    if self.cfg.ajuda ~= "manual" and chao ~= nil and z - 1 - chao > self.cfg.queda_maxima_m then
        return
    end
    Jogo.velocidade_ms(h, -math.cos(a) * self.cfg.recuo_ms, -math.sin(a) * self.cfg.recuo_ms)
end

-- `e` intencao, `marcha` 0..4, `f` leitura da fisica, `obedece` 0..1 (agitado obedece menos).
function Movimento:conduzir(h, e, marcha, f, obedece, dt)
    local cfg, Jogo = self.cfg, self.Jogo
    self.recuando = false
    self.ordem_ha += dt
    local s = 1 - math.exp(-dt / SUAVE_S)
    self.sx += (e.x - self.sx) * s
    self.sy += (e.y - self.sy) * s

    local direcao = Jogo.direcao(h)
    if direcao == nil then
        return
    end
    local focinho = direcao + math.pi / 2
    marcha = math.min(marcha, f.teto)
    if self.vital ~= nil and self.vital.teto ~= nil then
        marcha = math.min(marcha, self.vital.teto)
    end
    if f.parar then
        marcha = 0
    end
    local alvo = self:alvo(marcha)
    if e.ritmo ~= nil then
        alvo = math.min(alvo, e.ritmo) -- seguindo a pe: velocidade fina, para casar com a do jogador
    end

    -- Para onde o analogico aponta, visto pela camera.
    local quer = nil
    if e.empurrao >= 0.18 then
        -- a mira da camera entra alisada: tremida de mouse no galope nao vira curva
        local cam = Jogo.camera_direcao() or direcao
        self.cam = self.cam or cam
        self.cam += Jogo.volta(cam - self.cam) * (1 - math.exp(-dt / (0.06 + 0.12 * self:fracao())))
        cam = self.cam
        quer = math.atan2(math.cos(cam) * self.sy + math.sin(cam) * self.sx,
            -math.sin(cam) * self.sy + math.cos(cam) * self.sx)
    end
    if e.rumo ~= nil then
        quer = e.rumo -- em fuga o cavalo escolhe para onde vai
    end
    -- Barrado de frente: deixa girar no passo para sair dali.
    if quer ~= nil and f.parar and math.abs(Jogo.volta(quer - focinho)) > math.rad(35) then
        alvo = cfg.passo
    end

    if quer ~= nil and (alvo > 0 or self.vel > 0) then
        if self.rumo == nil then
            self.rumo = Jogo.volta(focinho)
        end
        local falta = Jogo.volta(quer + f.desvio - self.rumo)
        if math.abs(falta) > MEIA_VOLTA and self.vel > cfg.passo + 0.3 then
            alvo = math.min(alvo, cfg.passo) -- diminui para dar meia-volta
        elseif math.abs(falta) > CURVA_ABERTA then
            -- quanto mais fechada a curva, mais ele alivia antes de virar
            local aperto = (math.abs(falta) - CURVA_ABERTA) / (MEIA_VOLTA - CURVA_ABERTA)
            alvo = math.min(alvo, cfg.galope + (cfg.trote - cfg.galope) * aperto)
        end
        local k = self:fracao()
        local maximo = math.rad(cfg.giro_passo + (cfg.giro_galope - cfg.giro_passo) * k) * obedece
        local quer_giro = math.clamp(falta * 2.5, -maximo, maximo)
        local ag = (ACEL_GIRO + (ACEL_GIRO_GALOPE - ACEL_GIRO) * k) * dt
        self.giro += math.clamp(quer_giro - self.giro, -ag, ag)
        local passo = self.giro * dt
        if math.abs(passo) > math.abs(falta) and passo * falta > 0 then
            passo, self.giro = falta, 0
        end
        self.rumo = Jogo.volta(focinho + math.clamp(Jogo.volta(self.rumo + passo - focinho), -MAX_DO_FOCINHO, MAX_DO_FOCINHO))
    end

    -- Velocidade sobe e desce aos poucos.
    if alvo > self.vel then
        self.taxa_freio = 0
        -- a propria aceleracao cresce aos poucos: sem puxao no comeco
        self.taxa = math.min(cfg.aceleracao, math.max(self.taxa, 0.25 * cfg.aceleracao) + 2 * cfg.aceleracao * dt)
        self.vel = if self.vel < cfg.passo then cfg.passo else math.min(alvo, self.vel + self.taxa * dt)
    else
        self.taxa = 0
        local freio = if e.frear or f.parar or f.frear then cfg.freada else cfg.desaceleracao
        -- a freada tambem entra aos poucos; diante de obstaculo ela vem inteira
        self.taxa_freio = if f.parar or f.frear then freio
            else math.min(freio, math.max(self.taxa_freio, 0.3 * freio) + 3 * freio * dt)
        self.vel = math.max(alvo, self.vel - self.taxa_freio * dt)
    end
    if self.vel < cfg.passo * 0.9 or self.rumo == nil then
        self:parar(h)
        -- mandou parar e ele continua andando? repete
        self.teima = if (Jogo.velocidade(h) or 0) > 0.6 then (self.teima or 0) + dt else 0
        if self.teima >= 1.5 then
            self.teima = 0
            Jogo.log("montado: mandei parar e ele anda, repetindo")
            Jogo.limpar(h, false)
            Jogo.parar(h)
        end
        self:folego_tick(false, dt)
        return
    end

    local acelerado = e.acelerar and marcha == 4 and self.vel >= cfg.galope - 0.05 and cfg.galope_acelerado > 1
    local pode = self:folego_tick(acelerado and not self.cansado, dt)
    -- o ritmo do galope sobe e desce em degraus pequenos, nao de uma vez
    self.acelerado = acelerado and pode
    local quer_impulso = if acelerado and pode then cfg.galope_acelerado else 1
    self.impulso += math.clamp(quer_impulso - self.impulso, -0.25 * dt, 0.25 * dt)
    local degrau = math.floor(self.impulso * 50 + 0.5) / 50
    self:mudar_ritmo(h, if degrau > 1.001 then degrau else nil)

    -- Gira o corpo aos poucos: o cavalo corre para onde o corpo aponta.
    local k = self:fracao()
    local fora = Jogo.volta(self.rumo - focinho)
    if math.abs(fora) > math.rad(0.5) then
        local m = (CORPO_PASSO + (CORPO_GALOPE - CORPO_PASSO) * k) * dt
        direcao = Jogo.volta(direcao + math.clamp(fora, -m, m))
        Jogo.virar(h, direcao)
    end
    local resta = Jogo.volta(self.rumo - (direcao + math.pi / 2))
    local virou = self.ordem_rumo == nil or math.abs(Jogo.volta(self.rumo - self.ordem_rumo)) > math.rad(4)
    -- velocidade: poucas ordens na subida, e uma ultima quando chega na andadura pedida
    if not self.parado then
        self:ajustar(h, Jogo.velocidade(h) or 0, f.motivo == nil and resta ~= nil and math.abs(resta) < 0.1, dt)
    end
    local mudou = self.continua == false
        and (math.abs(self.vel - self.ordem_vel) > 0.45 or (self.vel == alvo and self.ordem_vel ~= alvo))
    local torto = self.ordem_rumo ~= nil and math.abs(Jogo.volta(self.rumo - self.ordem_rumo)) > math.rad(2)
    -- enquanto confere a primeira arrancada, nao atrapalha com outra ordem
    local repete = if self.continua == nil and self.vel - self.ordem_vel >= 0.6 then 10 else REPETE_S
    if self.parado or self.ordem_ha >= repete or (torto and self.ordem_ha >= 0.8)
        or (self.ordem_ha >= ESPERA_S and (virou or mudou or math.abs(resta) > math.rad(3))) then
        local lim = ADIANTE_PASSO + (ADIANTE_GALOPE - ADIANTE_PASSO) * k
        local d = math.clamp(resta, -lim, lim)
        Jogo.chamar("TASK::TASK_GO_STRAIGHT_TO_COORD_RELATIVE_TO_ENTITY", "h,h,v3,f32,i32,i32->", h, h,
            -math.sin(d) * PONTO_M, math.cos(d) * PONTO_M, 0.0, self.vel, TEMPO_MS, 0)
        self.ordem_ha, self.ordem_rumo, self.ordem_vel, self.parado = 0, self.rumo, self.vel, false
        self.enviada, self.enviou_ha = self.vel, 0
    end
end

return Movimento
