--!nonstrict
-- HorseStride: descobre a passada REAL do cavalo. O lombo sobe e desce a cada tempo da andadura; medindo a altura
-- do osso 42 sobre a raiz do cavalo sai o periodo e a fase, e o corpo do cavaleiro acompanha esse compasso.
-- A medida do sobe e desce vem do Ofhorse 1.0.0, (c) keiranross, GPL-3.0; periodo e fase sao novos.
local Passada = {}
Passada.__index = Passada

local MEDIA_S = 0.6
local MINIMO_M = 0.004 -- menos que isto e respiracao, nao passada
local CURTO_S, LONGO_S = 0.16, 1.4 -- periodos possiveis de um sobe e desce

function Passada.novo(Jogo)
    local self = setmetatable({ Jogo = Jogo }, Passada)
    self:zerar()
    return self
end

function Passada:zerar()
    self.t, self.media, self.antes, self.subiu = 0, nil, 0, nil
    self.periodo, self.certeza, self.alto, self.baixo, self.armado, self.forca = nil, 0, 0, 0, false, 0
end

-- `ms`: velocidade real. Chamar uma vez por quadro, montado.
function Passada:tick(h, ms, dt)
    local Jogo = self.Jogo
    self.t += dt
    local ok, _, _, hz = Jogo.chamar("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, false)
    local _, _, z = Jogo.osso_em(h, Jogo.OSSO_LOMBO)
    if not ok or hz == nil or z == nil then
        return
    end
    local v = z - hz
    self.media = if self.media then self.media + (v - self.media) * (1 - math.exp(-dt / MEDIA_S)) else v
    v -= self.media
    self.alto, self.baixo = math.max(self.alto, v), math.min(self.baixo, v)
    if v < -MINIMO_M then
        self.armado = true -- desceu de verdade: a proxima subida conta
    end
    if self.armado and self.antes < 0 and v >= 0 then
        -- instante exato em que cruzou o meio, entre os dois quadros
        local agora = self.t - dt * v / math.max(v - self.antes, 1e-6)
        local p = if self.subiu then agora - self.subiu else 0
        if p >= CURTO_S and p <= LONGO_S and self.alto > MINIMO_M then
            local parecido = self.periodo ~= nil and math.abs(p / self.periodo - 1) < 0.3
            self.periodo = if parecido then self.periodo + (p - self.periodo) * 0.35 else p
            self.certeza = if parecido then math.min(1, self.certeza + 0.34) else 0.2
        else
            self.certeza = 0
        end
        self.subiu, self.armado, self.alto, self.baixo = agora, false, 0, 0
    end
    self.antes = v
    if self.subiu == nil or ms < 0.5 or self.t - self.subiu > (self.periodo or 1) * 1.8 then
        self.certeza = 0
    end
    self.forca += ((if self.certeza >= 0.5 then 1 else 0) - self.forca) * (1 - math.exp(-dt / 0.4))
end

function Passada:pronta()
    return self.certeza >= 0.8 and self.periodo ~= nil
end

-- 0 a 1 dentro de um sobe e desce; 0 = lombo no meio, subindo.
function Passada:fase()
    return if self.periodo then ((self.t - self.subiu) / self.periodo) % 1 else 0
end

-- Quanto o tronco vai a frente (radianos) por causa da passada: leve no passo, mais no trote, maior no galope.
-- O tronco responde um pouco depois do lombo, como num corpo de verdade.
function Passada:balanco(vel)
    if self.periodo == nil or self.forca < 0.01 then
        return 0
    end
    local graus = if vel <= 1 then 0.7 elseif vel <= 2 then 0.7 + 0.8 * (vel - 1) else 1.5 + 1.0 * math.min(1, vel - 2)
    return math.rad(graus) * self.forca * math.sin(2 * math.pi * self:fase() - 0.9)
end

return Passada
