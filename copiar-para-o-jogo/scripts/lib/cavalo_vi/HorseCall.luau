--!nonstrict
-- HorseCall: chamar o cavalo com uma tecla. Acha um lugar livre e seguro perto do jogador e poe la o MESMO
-- cavalo, que fica parado ate a proxima chamada. Nao cria cavalo e nao manda o cavalo andar.
local Chamada = {}
Chamada.__index = Chamada

-- Onde procurar: graus a partir da frente do jogador (90 = lado, 180 = atras), dos melhores para os piores.
local ANGULOS = { 125, -125, 100, -100, 150, -150, 180, 75, -75, 50, -50, 20, -20 }
local PERTO = { 3.6, 4.2, 4.8 } -- metros
local LONGE = { 6.0, 8.0 } -- so se nao houver lugar entre 3 e 5 m
-- Corpo do cavalo com folga, em metros a partir do centro
local MEIO_COMPRIDO, MEIO_LARGO = 1.55, 0.65
local DEGRAU_MAX = 0.45 -- diferenca de chao aceita debaixo do corpo
local DESNIVEL_MAX = 1.5 -- entre o chao do jogador e o do cavalo
local AGUA_MAX = 0.4
local ALTURA_PADRAO = 1.05 -- centro do cavalo acima do chao

function Chamada.novo(cfg, Jogo)
    return setmetatable({ cfg = cfg, Jogo = Jogo, ultima = -math.huge, relogio = 0 }, Chamada)
end

-- Pontos em volta do centro do corpo: frente, tras, lados e os quatro cantos.
local CONTORNO = {
    { 0, MEIO_COMPRIDO }, { 0, -MEIO_COMPRIDO }, { -MEIO_LARGO, 0 }, { MEIO_LARGO, 0 },
    { -MEIO_LARGO, MEIO_COMPRIDO }, { MEIO_LARGO, MEIO_COMPRIDO }, { -MEIO_LARGO, -MEIO_COMPRIDO }, { MEIO_LARGO, -MEIO_COMPRIDO },
}

-- Cabe um cavalo aqui? Devolve o chao, ou nil e o motivo.
function Chamada:cabe(p, h, px, py, pz, x, y, d)
    local Jogo = self.Jogo
    local chao = Jogo.chao(x, y, pz + 1.0)
    if chao == nil or math.abs(chao - (pz - 1)) > DESNIVEL_MAX then
        return nil, "chao"
    end
    local agua = Jogo.agua(x, y, chao + 1.0)
    if agua ~= nil and agua > chao + AGUA_MAX then
        return nil, "agua"
    end
    -- do jogador ate la sem parede, carro, arvore ou objeto no meio: garante o mesmo lado da parede
    if Jogo.raio(px, py, pz + 0.3, x, y, chao + 1.3, p) ~= nil then
        return nil, "barrado"
    end
    if Jogo.raio(x, y, chao + 0.6, x, y, chao + 2.4, p) ~= nil then
        return nil, "teto baixo"
    end
    local c, s = math.cos(d), math.sin(d)
    for _, q in CONTORNO do
        local qx, qy = x + q[1] * c - q[2] * s, y + q[1] * s + q[2] * c
        local g = Jogo.chao(qx, qy, chao + 1.0)
        if g == nil or math.abs(g - chao) > DEGRAU_MAX then
            return nil, "terreno torto"
        end
        for _, alto in { 0.6, 1.4 } do
            if Jogo.raio(x, y, chao + alto, qx, qy, g + alto, p) ~= nil then
                return nil, "sem espaco"
            end
        end
    end
    -- raios ao longo do corpo, para nao deixar passar poste ou tronco fino entre os do contorno
    for lado = -4, 4 do
        local l = lado * MEIO_LARGO / 4
        local ax, ay = x + l * c + MEIO_COMPRIDO * s, y + l * s - MEIO_COMPRIDO * c
        local bx, by = x + l * c - MEIO_COMPRIDO * s, y + l * s + MEIO_COMPRIDO * c
        if Jogo.raio(ax, ay, chao + 0.9, bx, by, chao + 0.9, p) ~= nil then
            return nil, "sem espaco"
        end
    end
    if Jogo.gente_perto(x, y, chao + 1, 1.6, p, h) then
        return nil, "tem gente"
    end
    return chao
end

-- Lugar livre em volta do jogador: { x, y, chao, direcao, distancia } ou nil. `h` = o cavalo a mover, se houver.
function Chamada:achar_lugar(p, h)
    local Jogo = self.Jogo
    local px, py, pz = Jogo.posicao(p)
    local dp = Jogo.direcao(p)
    if px == nil or dp == nil then
        return nil
    end
    local recusas = {}
    for _, raios in { PERTO, LONGE } do
        for _, longe in raios do
            for _, a in ANGULOS do
                local r = dp + math.pi / 2 + math.rad(a)
                local x, y = px + math.cos(r) * longe, py + math.sin(r) * longe
                -- de lado para o jogador, com o lado de montar (o esquerdo) virado para ele
                local d = Jogo.volta(r)
                local chao, motivo = self:cabe(p, h, px, py, pz, x, y, d)
                if chao ~= nil then
                    return { x, y, chao, d, longe }
                end
                recusas[motivo] = (recusas[motivo] or 0) + 1
            end
        end
    end
    local t = {}
    for motivo, n in recusas do
        table.insert(t, motivo .. " " .. n)
    end
    Jogo.log("chamada: nenhum lugar livre (" .. table.concat(t, ", ") .. ")")
    return nil
end

-- Intervalo entre chamadas. true quando pode chamar agora.
function Chamada:pronta()
    if self.relogio - self.ultima < self.cfg.chamar_intervalo_s then
        return false
    end
    self.ultima = self.relogio
    return true
end

function Chamada:por(h, l)
    local Jogo = self.Jogo
    Jogo.segurar(h, false)
    Jogo.limpar(h, true)
    Jogo.ritmo(h, nil)
    Jogo.parado_ja(h)
    Jogo.colocar(h, l[1], l[2], l[3] + (self.altura or ALTURA_PADRAO))
    Jogo.virar(h, l[4])
    Jogo.parado_ja(h)
    Jogo.parar(h)
end

-- Move o cavalo `h` para perto do jogador. Devolve true se moveu.
function Chamada:trazer(p, h)
    local Jogo = self.Jogo
    local l = self:achar_lugar(p, h)
    if l == nil then
        return false
    end
    -- altura real do centro deste cavalo, medida onde ele esta, se estiver em pe no chao
    self.altura = nil
    local x, y, z = Jogo.posicao(h)
    if x ~= nil then
        local g = Jogo.chao(x, y, z + 0.5)
        if g ~= nil and z - g > 0.7 and z - g < 1.5 then
            self.altura = z - g
        end
    end
    self:por(h, l)
    self.confere = { h = h, l = l, em = 0, vezes = 1 }
    self.moveu = true
    Jogo.log(string.format("chamada: cavalo posto a %.1f m", l[5]))
    return true
end

-- Depois de um instante, confere se ele ficou onde foi posto (o jogo pode recusar ou deixar cair).
function Chamada:tick(dt)
    self.relogio += dt
    self.moveu = false
    local c = self.confere
    if c == nil then
        return
    end
    c.em += dt
    if c.em < 0.6 then
        return
    end
    self.confere = nil
    local Jogo = self.Jogo
    local x, y, z = Jogo.posicao(c.h)
    if x == nil then
        return
    end
    local fora = math.sqrt((x - c.l[1]) ^ 2 + (y - c.l[2]) ^ 2)
    local alto = z - c.l[3]
    if fora < 1.5 and alto > 0.3 and alto < 2.2 then
        Jogo.log(string.format("chamada conferida: a %.2f m do lugar, centro a %.2f m do chao", fora, alto))
    elseif c.vezes < 2 then
        self:por(c.h, c.l)
        self.moveu = true
        self.confere = { h = c.h, l = c.l, em = 0, vezes = 2 }
        Jogo.log(string.format("chamada: ficou a %.1f m do lugar, tentando de novo", fora))
    else
        Jogo.log(string.format("AVISO: chamada: o cavalo ficou a %.1f m do lugar", fora))
    end
end

-- Montou ou o cavalo sumiu: nada mais a conferir.
function Chamada:esquecer()
    self.confere = nil
end

return Chamada
