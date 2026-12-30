--!nonstrict
-- HorseStamina: o folego, de 0 a 1. So calcula: quem controla a velocidade e o HorseMovement do Cavalo VI,
-- que respeita o teto de andadura devolvido aqui.
local Folego = {}
Folego.__index = Folego

function Folego.novo(cfg)
    return setmetatable({ cfg = cfg, valor = 1, esgotado = false, teto = 4, teto_ha = 0 }, Folego)
end

function Folego:trocar()
    self.valor, self.esgotado, self.teto, self.teto_ha = 1, false, 4, 0
end

-- 0 parado, 1 passo, 2 trote, 3 canter, 4 galope, 5 galope acelerado
function Folego.esforco(s)
    if s.ms < 0.3 then
        return 0
    elseif s.montado then
        if s.acelerado then
            return 5
        end
        return if s.vel >= 2.75 then 4 elseif s.vel >= 2.25 then 3 elseif s.vel >= 1.5 then 2 else 1
    end
    return if s.ms > 8 then 4 elseif s.ms > 5.5 then 3 elseif s.ms > 2.5 then 2 else 1
end

-- `s` = { montado, vel, ms, acelerado }, `saude` 0..100, `umidade` 0..1
function Folego:tick(dt, s, saude, umidade)
    local cfg = self.cfg
    local e = if cfg.folego_infinito then 0 else Folego.esforco(s)
    local v = if cfg.folego_infinito then 1 else self.valor
    -- ferido ou encharcado: cansa mais rapido (a recuperacao tem sempre o tempo da configuracao)
    local peso = 1 + 0.5 * (1 - saude / 100) + 0.2 * umidade
    if e == 0 then
        v += dt / (if s.montado then cfg.parado_s else cfg.solto_s)
    elseif e == 1 then
        if self.esgotado or v < 0.5 then
            v = math.min(math.max(v, 0.5), v + dt / cfg.passo_recupera_s)
        else
            v = math.max(0.5, v - dt / cfg.passo_s * peso) -- so de passo ele nunca se esgota
        end
    else
        v -= dt / ({ cfg.passo_s, cfg.trote_s, cfg.canter_s, cfg.galope_s, cfg.acelerado_s })[e] * peso
    end
    self.valor = math.clamp(v, 0, 1)

    if self.valor <= 0 then
        self.esgotado = true
    elseif self.esgotado and self.valor >= cfg.volta_em then
        self.esgotado = false
    end
    local quer = 4
    if self.esgotado then
        quer = 1
    elseif saude < 25 then
        quer = 2
    elseif self.valor < cfg.cansado_em or saude < 50 then
        quer = 3
    end
    -- desce uma andadura por vez, para frear aos poucos; subir e livre
    self.teto_ha += dt
    if quer >= self.teto then
        self.teto = quer
    elseif self.teto_ha >= cfg.reduz_s then
        self.teto, self.teto_ha = self.teto - 1, 0
    end
end

function Folego:pode_acelerar(saude)
    return self.teto >= 4 and not self.esgotado and self.valor >= self.cfg.cansado_em and saude >= 50
end

-- 0 descansado, 1 exausto: usado na respiracao e na cabeca baixa
function Folego:cansaco()
    return math.clamp((0.6 - self.valor) / 0.6, 0, 1)
end

return Folego
