--!nonstrict
-- HorseHealth: a saude do cavalo, de 0 a 100. A vida verdadeira e a do proprio jogo: tiros, explosoes e
-- atropelamentos ja tiram dela. Este modulo le essa vida, acrescenta batidas e quedas que o jogo nao cobrou,
-- devolve arranhoes e cura aos poucos no descanso.
local Saude = {}
Saude.__index = Saude

local ZERO = "0x0000000000000000"
local CONFERE_S = 0.35 -- tempo para o jogo cobrar a batida sozinho antes de o mod completar

function Saude.novo(cfg, Jogo)
    return setmetatable({ cfg = cfg, Jogo = Jogo }, Saude)
end

function Saude:trocar(h)
    local Jogo = self.Jogo
    self.valor, self.maximo, self.bruto = nil, nil, nil
    self.calmo, self.sobra, self.idade = math.huge, 0, 0
    self.rapido, self.rapido_ha, self.antes = 0, math.huge, nil
    self.no_ar, self.topo, self.pendente, self.batida_ha = 0, nil, nil, math.huge
    self.sujo = false
    -- a recuperacao automatica do jogo sai: quem cura e o descanso
    Jogo.chamar("PED::_DISABLE_PED_HEALTH_RECHARGE", "h->", h)
    Jogo.chamar("ENTITY::CLEAR_ENTITY_LAST_DAMAGE_ENTITY", "h->", h)
end

function Saude:largar(h)
    self.Jogo.chamar("PED::_RESET_HEALTH_RECHARGE_FOR_PED", "h->", h)
end

function Saude:ler(h)
    local Jogo = self.Jogo
    local v = Jogo.vida(h)
    if self.maximo == nil then
        local ok, m = Jogo.chamar("ENTITY::GET_ENTITY_MAX_HEALTH", "h,b->i32", h, false)
        if not ok or type(m) ~= "number" or m <= 0 then
            return nil
        end
        self.maximo = m
        Jogo.log(string.format("saude: vida %s de %d no jogo", tostring(v), m))
    end
    return v
end

function Saude:gravar(h, bruto)
    bruto = math.clamp(math.floor(bruto + 0.5), 0, self.maximo)
    self.Jogo.chamar("ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", h, bruto, ZERO, ZERO, true, false)
    self.bruto = bruto
    self.valor = bruto / self.maximo * 100
end

function Saude:causa(h, x, y, z)
    local Jogo = self.Jogo
    local causa = "outro"
    if Jogo.explosao_perto(x, y, z, 12) then
        causa = "explosao"
    elseif Jogo.sim("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ANY_VEHICLE", "h->b", h) then
        causa = "veiculo"
    elseif Jogo.sim("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ANY_PED", "h->b", h) then
        causa = "ataque"
    end
    Jogo.chamar("ENTITY::CLEAR_ENTITY_LAST_DAMAGE_ENTITY", "h->", h)
    return causa
end

-- Guarda um dano do mod. So entra a parte que o jogo nao cobrar nos proximos instantes.
function Saude:prever(dano, causa)
    if dano <= 0 then
        return
    end
    local p = self.pendente
    if p == nil then
        self.pendente = { dano = dano, causa = causa, perdeu = 0, em = 0 }
    elseif dano > p.dano then
        p.dano, p.causa = dano, causa
    end
end

function Saude:impactos(h, x, y, z, ms, dt)
    local cfg, Jogo = self.cfg, self.Jogo
    local a = self.antes
    local pulou = a ~= nil and math.sqrt((x - a[1]) ^ 2 + (y - a[2]) ^ 2 + (z - a[3]) ^ 2) > 2 + 40 * dt
    self.antes = { x, y, z }
    if pulou then -- foi colocado em outro lugar: nao e batida nem queda
        self.rapido, self.rapido_ha, self.no_ar, self.topo = 0, math.huge, 0, nil
        return
    end
    -- Batida: perdeu muita velocidade em menos de 0,2 s encostando em algo.
    self.batida_ha += dt
    self.rapido_ha += dt
    if ms >= self.rapido or self.rapido_ha > 0.2 then
        self.rapido, self.rapido_ha = ms, 0
    end
    local perdeu = self.rapido - ms
    if perdeu > cfg.batida_livre_ms and self.batida_ha > 1.5
        and Jogo.sim("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING", "h->b", h) then
        self.batida_ha = 0
        self:prever(math.min(cfg.batida_maxima, (perdeu - cfg.batida_livre_ms) * cfg.batida_por_ms), "batida")
        self.rapido = ms
    end
    -- Queda: do ponto mais alto no ar ate tocar o chao (agua nao conta).
    if Jogo.sim("ENTITY::IS_ENTITY_IN_AIR", "h->b", h) then
        self.no_ar += dt
        self.topo = math.max(self.topo or z, z)
    elseif self.topo ~= nil then
        local altura = self.topo - z
        if self.no_ar > 0.25 and altura > cfg.queda_livre_m
            and not Jogo.sim("ENTITY::IS_ENTITY_IN_WATER", "h->b", h) then
            self:prever(math.min(100, (altura - cfg.queda_livre_m) * cfg.queda_por_m), "queda")
        end
        self.no_ar, self.topo = 0, nil
    end
end

-- `s` = { ms }. Devolve o evento { dano, causa } quando ele se machuca.
function Saude:tick(h, dt, s)
    local cfg, Jogo = self.cfg, self.Jogo
    self.idade += dt
    local x, y, z = Jogo.posicao(h)
    local bruto = self:ler(h)
    if bruto == nil or x == nil then
        return nil
    end
    if self.bruto == nil or self.idade < 0.5 then -- cavalo recem-chegado: so anota
        self.bruto, self.valor = bruto, math.clamp(bruto / self.maximo * 100, 0, 100)
        self.antes = { x, y, z }
        return nil
    end
    self.calmo += dt
    self:impactos(h, x, y, z, s.ms, dt)

    local evento = nil
    if bruto < self.bruto then
        local dano = (self.bruto - bruto) / self.maximo * 100
        local causa = self:causa(h, x, y, z)
        if self.pendente ~= nil then
            self.pendente.perdeu += dano
        end
        if bruto > 0 and dano < cfg.arranhao and causa ~= "ataque" and causa ~= "explosao" then
            self:gravar(h, self.bruto)
        else
            evento = { dano = dano, causa = causa }
            self.bruto = bruto
        end
    elseif bruto > self.bruto then -- outro mod ou o jogo curou
        self.bruto = bruto
    end

    local p = self.pendente
    if p ~= nil and self.bruto > 0 then
        p.em += dt
        if p.em >= CONFERE_S then
            self.pendente = nil
            local falta = p.dano - p.perdeu
            if falta >= 1 then
                local piso = if cfg.pode_morrer then 0 else math.min(self.bruto, self.maximo * 0.05)
                self:gravar(h, math.max(piso, self.bruto - falta / 100 * self.maximo))
                evento = { dano = falta, causa = p.causa }
            end
        end
    end
    self.valor = math.clamp(self.bruto / self.maximo * 100, 0, 100)
    if evento ~= nil then
        self.calmo, self.sobra, self.sujo = 0, 0, true
        Jogo.log(string.format("saude: -%.0f por %s, agora %.0f", evento.dano, evento.causa, self.valor))
        return evento
    end

    -- Descanso: parado e sem dano recente, com alguem montado ou nao.
    if self.bruto > 0 and self.valor < 100 and s.ms < 0.3 and self.calmo >= cfg.descanso_espera_s
        and self.pendente == nil then
        self.sobra += self.maximo * dt / cfg.descanso_cura_s
        if self.sobra >= 1 then
            local n = math.floor(self.sobra)
            self.sobra -= n
            self:gravar(h, self.bruto + n)
        end
    end
    if self.sujo and self.valor >= 100 then
        self.sujo = false
        if cfg.limpar_sangue then
            Jogo.chamar("PED::CLEAR_PED_BLOOD_DAMAGE", "h->", h)
        end
    end
    return nil
end

return Saude
