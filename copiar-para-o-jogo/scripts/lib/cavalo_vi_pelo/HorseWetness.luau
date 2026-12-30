--!nonstrict
-- HorseWetness: a unica dona da umidade do pelo, de 0 a 100.
-- Prioridade: 1 chuva, 2 agua: molha e segura. 3 sem nenhuma das duas: seca em `secar_s` segundos exatos.
-- So existe um relogio de secagem (self.secando); molhar de novo o apaga, e a proxima secagem comeca do zero.
-- No jogo, usa so as funcoes de umidade do personagem. Nao toca em textura nem material.
local Umidade = {}
Umidade.__index = Umidade

function Umidade.novo(cfg, Jogo)
    return setmetatable({ cfg = cfg, Jogo = Jogo, HorseWetness = 0 }, Umidade)
end

function Umidade:trocar(valor)
    self.HorseWetness = math.clamp(valor or 0, 0, 100)
    self.fonte, self.secando, self.de = nil, nil, 0
    self.visto, self.escreveu_ha, self.vigia_ha, self.relimpou = nil, 9, 0, 0
end

-- s = { chuva 0..1 ja decidida pelo sensor, chovendo, abrigo, na_agua, fundura em metros }
function Umidade:calcular(dt, s)
    local cfg = self.cfg
    local fonte = if s.chovendo then "chuva" elseif s.na_agua then "agua" else nil
    if fonte ~= self.fonte then
        self.Jogo.log(string.format("umidade %.0f: %s", self.HorseWetness, if fonte then "molhando (" .. fonte .. ")"
            elseif self.HorseWetness > 0 then "chuva e agua acabaram, secando em " .. cfg.secar_s .. " s" else "seco"))
        self.fonte = fonte
    end
    if fonte ~= nil then
        self.secando = nil
        local w = self.HorseWetness
        if s.na_agua then -- a fundura decide ate onde molha
            local alvo = 35 + 65 * math.clamp((s.fundura - 0.2) / 1.0, 0, 1)
            w = math.max(w, math.min(alvo, w + 100 * dt / cfg.molhar_agua_s))
        end
        if s.chovendo and not s.abrigo then
            w += 100 * dt / cfg.molhar_chuva_s * math.max(0.4, s.chuva)
        end
        self.HorseWetness = math.min(100, w)
    elseif self.HorseWetness > 0 then
        if self.secando == nil then
            self.secando, self.de = 0, self.HorseWetness
        end
        self.secando += dt
        self.HorseWetness = math.max(0, self.de * (1 - self.secando / cfg.secar_s))
        if self.secando >= cfg.secar_s - 1e-6 then
            self.HorseWetness, self.secando = 0, nil
        end
    end
end

function Umidade:ler(h)
    local ok1, a = self.Jogo.chamar("PED::_GET_PED_WETNESS_AMOUNT", "h->f32", h)
    local ok2, b = self.Jogo.chamar("PED::_GET_PED_WETNESS_LEVEL", "h->f32", h)
    return math.max(if ok1 then tonumber(a) or 0 else 0, if ok2 then tonumber(b) or 0 else 0)
end

-- Tira tudo o que e umidade no cavalo.
function Umidade:apagar(h)
    local J = self.Jogo
    J.chamar("PED::_SET_OUTFIT_WETNESS_LEVEL", "h,f32->", h, 0) -- a 0.1.0 deixava um alvo aqui
    J.chamar("PED::_SET_PED_WETNESS_AMOUNT", "h,f32->", h, 0)
    J.chamar("PED::_SET_PED_HAIR_WETNESS", "h,f32->", h, 0) -- crina e cauda: o CLEAR nao mexe nela
    J.chamar("PED::CLEAR_PED_WETNESS", "h->", h)
end

function Umidade:mostrar(h, dt)
    local J, w = self.Jogo, self.HorseWetness / 100
    self.escreveu_ha += dt
    if w <= 0 then
        if self.visto ~= 0 then
            self.visto, self.vigia_ha, self.relimpou = 0, 0, 0
            self:apagar(h)
            return
        end
        -- Seco: nada e escrito. So confere se o proprio jogo molhou o cavalo por conta dele.
        self.vigia_ha += dt
        if self.vigia_ha >= 1 then
            self.vigia_ha = 0
            local u = self:ler(h)
            if self.relimpou == 0 then
                J.log(string.format("seco: umidade 0, o jogo responde %.2f", u))
                self.relimpou = 1
            end
            if u > 0.02 then
                self:apagar(h)
                self.relimpou += 1
                if self.relimpou <= 6 then
                    J.log(string.format("o jogo molhou o cavalo sozinho (%.2f) sem chuva nem agua: limpei", u))
                end
            end
        end
        return
    end
    -- 0,1 s enquanto muda; parado em 100, a cada 0,5 s, porque o jogo seca sozinho
    local mudou = self.visto == nil or math.abs(w - self.visto) > 0.004
    if self.escreveu_ha >= (if mudou then 0.1 else 0.5) then
        self.escreveu_ha, self.visto = 0, w
        J.chamar("PED::SET_PED_WETNESS_HEIGHT", "h,f32->", h, 1.99)
        J.chamar("PED::_SET_PED_WETNESS_AMOUNT", "h,f32->", h, w)
        J.chamar("PED::_SET_PED_HAIR_WETNESS", "h,f32->", h, w)
    end
end

return Umidade
