--!nonstrict
-- HorsePhysics: olha o caminho a frente. A colisao de verdade e a do jogo; aqui o mod
-- preve batida, beirada e ladeira e diz ao movimento o que fazer.
local Fisica = {}
Fisica.__index = Fisica

local A_CADA_S = 0.15
local ALTURA_RAIZ = 1.0 -- a raiz do cavalo fica 1 m acima do chao (pedCapsules: GroundToRootOffset)
local SAIDA_M = 1.5 -- os raios saem da frente do peito
local ABERTURA = math.rad(22)
local TRAVADO_S = 0.7

local LIVRE = { desvio = 0, teto = 4, parar = false, frear = false, motivo = nil, ladeira = 0 }

function Fisica.novo(cfg, Jogo)
    return setmetatable({ cfg = cfg, Jogo = Jogo, em = 0, ultimo = table.clone(LIVRE), travado = 0, falhou = 0 }, Fisica)
end

function Fisica:zerar()
    self.em, self.travado, self.ultimo = 0, 0, table.clone(LIVRE)
end

-- Um raio na altura do peito, acompanhando a inclinacao do chao.
function Fisica:sondar(h, x, y, chao, rumo, longe, ladeira)
    local dx, dy = math.cos(rumo), math.sin(rumo)
    local sobe = math.tan(ladeira)
    local melhor = nil
    for _, alto in { 0.65, 1.2 } do
        local d = self.Jogo.raio(
            x + dx * SAIDA_M, y + dy * SAIDA_M, chao + alto + sobe * SAIDA_M,
            x + dx * (SAIDA_M + longe), y + dy * (SAIDA_M + longe), chao + alto + sobe * (SAIDA_M + longe), h)
        if d ~= nil and (melhor == nil or d < melhor) then
            melhor = d
        end
    end
    return melhor
end

-- `rumo`: para onde o cavalo vai (radianos); `ms`: velocidade real.
function Fisica:olhar(h, rumo, ms, dt)
    self.em -= dt
    if self.em > 0 then
        return self.ultimo
    end
    self.em = A_CADA_S
    local cfg, Jogo = self.cfg, self.Jogo
    local r = table.clone(LIVRE)
    self.ultimo = r
    local x, y, z = Jogo.posicao(h)
    if x == nil then
        return r
    end
    local chao = Jogo.chao(x, y, z + 0.5) or (z - ALTURA_RAIZ)
    local dx, dy = math.cos(rumo), math.sin(rumo)

    -- LADEIRA: altura do chao 3 m a frente. Numa subida acima de 45 graus esse ponto passa
    -- da sonda e o jogo nao responde; ai vale o chao 1,5 m a frente.
    local passo = 3
    local frente = Jogo.chao(x + dx * passo, y + dy * passo, chao + 3.0)
    if frente == nil then
        passo = 1.5
        frente = Jogo.chao(x + dx * passo, y + dy * passo, chao + 3.0)
    end
    if frente ~= nil then
        r.ladeira = math.atan2(frente - chao, passo)
        local graus = math.deg(r.ladeira)
        if graus > cfg.subida_maxima_graus then
            r.parar, r.motivo = true, "subida"
        elseif graus > cfg.subida_lenta_graus or graus < -cfg.subida_lenta_graus then
            r.teto, r.motivo = 2, "ladeira"
        end
    end
    -- Subida impossivel mais longe: baixa a andadura conforme a distancia. O alcance nao depende
    -- da velocidade, senao ao frear o cavalo "esqueceria" a subida e aceleraria de novo.
    if not r.parar then
        local base = chao
        for _, m in { 3, 4.5, 6, 7.5, 9, 10.5 } do
            local g = Jogo.chao(x + dx * m, y + dy * m, base + 3.0)
            if g == nil then
                break
            end
            if m > 3 and math.deg(math.atan2(g - base, 1.5)) > cfg.subida_maxima_graus then
                r.teto, r.motivo = if m > 6 then 2 else 1, "subida"
                r.frear = true
                break
            end
            base = g
        end
    end
    if cfg.ajuda == "manual" then
        r.parar, r.frear, r.teto = false, false, 4
        return r
    end

    -- BEIRADA: chao muito abaixo logo a frente. Sem resposta do jogo nao vale como beirada.
    local alcance = math.clamp(2.5 + ms * 0.45, 2.5, 8)
    for _, m in { 2.5, alcance } do
        local g = Jogo.chao(x + dx * m, y + dy * m, chao + 1.5 + math.max(0, math.tan(r.ladeira) * m))
        if g ~= nil and chao - g > cfg.queda_maxima_m + m * 0.7 then
            r.parar, r.motivo = true, "beirada"
            return r
        end
    end

    -- OBSTACULO
    local longe = math.clamp(ms * 0.9, 1.5, 12)
    local rampa = math.clamp(r.ladeira, -0.7, 0.7)
    local meio = self:sondar(h, x, y, chao, rumo, longe, rampa)
    if meio == nil then
        return r
    end
    local esq = self:sondar(h, x, y, chao, rumo + ABERTURA, longe, rampa) or longe
    local dir = self:sondar(h, x, y, chao, rumo - ABERTURA, longe, rampa) or longe
    local forca = if cfg.ajuda == "total" then math.rad(35) else math.rad(16)
    local aperto = 1 - math.clamp(meio / longe, 0, 1)
    if math.max(esq, dir) > meio + 0.5 then
        r.desvio = (if esq >= dir then 1 else -1) * forca * (0.4 + 0.6 * aperto)
    end
    r.motivo = "obstaculo"
    if meio < 0.6 and math.max(esq, dir) < 1.2 then
        r.parar = true
    elseif meio < ms * 0.45 then
        r.teto = math.min(r.teto, 2)
    end
    return r
end

-- Pede velocidade e nao sai do lugar: verdadeiro uma vez quando fica travado.
function Fisica:esta_travado(pedida, ms, dt)
    if pedida >= 1 and ms < 0.35 then
        self.travado += dt
        if self.travado >= TRAVADO_S * 2 then
            self.travado = 0
            return true
        end
    else
        self.travado = 0
    end
    return false
end

return Fisica
