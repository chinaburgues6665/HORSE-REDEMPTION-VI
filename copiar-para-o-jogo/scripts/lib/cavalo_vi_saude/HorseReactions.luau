--!nonstrict
-- HorseReactions: dor, respiracao e cabeca baixa. Sao giros pequenos somados a animacao do jogo
-- em ossos da coluna do cavalo (42, 44, 46, de tras para a frente; x frente, y baixo, z esquerda).
-- O cavaleiro fica preso no osso 42: com alguem montado, so 44 e 46 se mexem.
local Reacoes = {}
Reacoes.__index = Reacoes

local OSSOS = { 42, 44, 46 }
local DOR_S = 0.7

function Reacoes.novo(cfg, Jogo)
    return setmetatable({ cfg = cfg, Jogo = Jogo, ok = cfg.dor or cfg.respiracao }, Reacoes)
end

function Reacoes:trocar()
    self.fase, self.dor = 0, nil
    self.ativo = false
end

function Reacoes:largar(h)
    if self.ativo then
        self.ativo = false
        for _, osso in OSSOS do -- so os seus: outro modulo pode estar usando os demais
            pcall(vise.anim.pose.clear, h, osso)
        end
    end
end

function Reacoes:machucou(dano)
    if self.cfg.dor and dano >= 2 then
        self.dor = { t = 0, k = math.clamp(dano / 25, 0.35, 1) }
    end
end

-- Giros em graus por osso: { [osso] = { x = , z = } }. Separado para dar para testar.
function Reacoes:giros(dt, s, cansaco)
    local g = {}
    local function soma(osso, x, z)
        if s.montado and osso < 44 then
            return
        end
        local o = g[osso] or { x = 0, z = 0 }
        o.x += x
        o.z += z
        g[osso] = o
    end
    if self.dor ~= nil then
        self.dor.t += dt
        local u = self.dor.t / DOR_S
        if u >= 1 then
            self.dor = nil
        else
            local k = math.sin(u * math.pi) * (1 - 0.4 * u) * self.dor.k
            soma(46, 5 * k * math.sin(self.dor.t * 22), -11 * k) -- joga a cabeca para cima
            soma(44, 0, -6 * k)
            soma(42, 0, 3 * k)
        end
    end
    if self.cfg.respiracao and cansaco > 0.05 and s.ms < 2.5 then
        self.fase += dt * (0.5 + 0.9 * cansaco) * 2 * math.pi
        local ar = math.sin(self.fase) * 1.6 * cansaco
        soma(44, 0, ar * 0.6)
        soma(46, 0, ar + 6 * cansaco) -- cabeca mais baixa quando exausto
    end
    return g
end

function Reacoes:tick(h, dt, s, cansaco)
    if not self.ok then
        return
    end
    local g = self:giros(dt, s, cansaco)
    if next(g) == nil or s.sacudindo then -- sacudindo a agua: o modulo do pelo usa os ossos
        self:largar(h)
        return
    end
    local pose = vise.anim ~= nil and vise.anim.pose
    if not pose or not pose.is_available() then
        self.ok = false
        self.Jogo.log("AVISO: servico de pose do VISE indisponivel; reacoes do corpo desligadas")
        return
    end
    local ossos = {}
    for osso, a in g do
        local x, z = math.rad(a.x) / 2, math.rad(a.z) / 2
        -- giro em x seguido de giro em z
        ossos[osso] = { rot = { x = math.sin(x) * math.cos(z), y = -math.sin(x) * math.sin(z),
            z = math.cos(x) * math.sin(z), w = math.cos(x) * math.cos(z) } }
    end
    self.ativo = true
    -- ttl: se o mod parar no meio, o cavalo volta ao normal sozinho
    local ok, feito, erro = pcall(pose.set_many, h, ossos, { additive = true, weight = 1, ttl = 300 })
    if not ok or feito ~= true then
        self.Jogo.log("AVISO: reacoes do corpo recusadas pelo VISE (" .. tostring(if ok then erro else feito) .. "); desligadas")
        self:largar(h)
        self.ok = false
    end
end

return Reacoes
