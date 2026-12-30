--!nonstrict
-- HorseSize: porte do cavalo. O jogo sorteia o tamanho de cada cavalo ao cria-lo (o arquivo de dados do modelo
-- diz escala 1,0 com variacao de 0,075, ou seja, de 0,925 a 1,075) e nao tem funcao para mudar isso depois.
-- Por isso o mod pede cavalos, mede cada um ainda invisivel e fica com o primeiro de porte grande.
-- Assim corpo, esqueleto, colisao e animacao continuam sendo os do proprio jogo, sem deformar nada.
local Tamanho = {}
Tamanho.__index = Tamanho

local ROSTO = { "FACIAL_L_EyelidUpper", "FACIAL_R_EyelidUpper", "FACIAL_L_LipCorner", "FACIAL_R_LipCorner" }
local ROSTO_REF = 0.7390 -- soma das distancias do rosto num cavalo de escala 1,00 (medida do Ofhorse 1.0.0, GPL-3.0)
local TENTATIVAS = 16
local MEDIR_S, APAGAR_S = 0.8, 1.0

function Tamanho.novo(cfg, Jogo)
    return setmetatable({ cfg = cfg, Jogo = Jogo, vistos = {}, as_claras = false, sondou = false }, Tamanho)
end

function Tamanho:comecar()
    self.vistos, self.h = {}, nil
end

local function dist(a, b)
    return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
end

-- Escala do cavalo (1,00 = padrao do jogo), ou nil se os ossos ainda nao estao prontos.
function Tamanho:medir(h)
    local p = {}
    for i, nome in ROSTO do
        local b = self.Jogo.osso(h, nome)
        if b == nil then
            return nil
        end
        local x, y, z = self.Jogo.osso_em(h, b)
        if x == nil then
            return nil
        end
        p[i] = { x, y, z }
    end
    local s = (dist(p[1], p[3]) + dist(p[2], p[4]) + dist(p[1], p[2])) / ROSTO_REF
    return if s > 0.8 and s < 1.25 then s else nil
end

-- Quanto e aceito na tentativa `n`: a exigencia cai aos poucos, para a chamada nao demorar.
function Tamanho:minimo(n)
    local m = self.cfg.tamanho_minimo
    if n <= 8 then
        return m
    elseif n <= 12 then
        return math.min(m, m - 0.03)
    elseif n < TENTATIVAS then
        return math.min(m, 1.0)
    end
    return 0
end

function Tamanho:candidato(h)
    self.h, self.em, self.antes, self.apagando = h, 0, nil, false
    if not self.as_claras then
        self.Jogo.visivel(h, false)
    end
end

-- Um quadro com o candidato. "medindo", "serve" ou "outro" (ja apagado: pode pedir o proximo).
function Tamanho:tick(dt)
    local Jogo, h = self.Jogo, self.h
    self.em += dt
    if self.apagando then
        if not Jogo.existe(h) then
            self.h = nil
            return "outro"
        elseif self.em > APAGAR_S then
            Jogo.log("porte: o jogo nao deixou trocar o cavalo; fica este")
            return self:aceitar()
        end
        return "medindo"
    end
    if not Jogo.existe(h) then
        self.h = nil
        return "outro"
    end
    local s = self:medir(h)
    if s == nil or self.antes == nil or math.abs(s - self.antes) > 0.006 then
        self.antes = s
        if self.em > MEDIR_S then
            if not self.as_claras then
                -- invisivel, o jogo pode nao mexer os ossos: mede com ele a vista
                self.as_claras, self.em = true, 0
                Jogo.visivel(h, true)
                return "medindo"
            end
            Jogo.log("porte: nao deu para medir; fica este")
            return self:aceitar()
        end
        return "medindo"
    end
    if not self.sondou then
        self:sondar(h, dt)
        return "medindo"
    end
    table.insert(self.vistos, s)
    local n = #self.vistos
    local v = self.vistos
    local igual = n >= 3 and math.abs(v[n] - v[n - 1]) < 0.002 and math.abs(v[n] - v[n - 2]) < 0.002
    if s >= self:minimo(n) or igual then
        Jogo.log(string.format("porte: escala %.3f, escolhido na tentativa %d%s", s, n, if igual then " (o jogo repete o tamanho)" else ""))
        return self:aceitar()
    end
    Jogo.apagar(h)
    self.apagando, self.em = true, 0
    return "medindo"
end

function Tamanho:aceitar()
    self.Jogo.visivel(self.h, true)
    return "serve"
end

-- Desiste no meio (o mod foi desligado): nao deixa um cavalo invisivel no mundo.
function Tamanho:largar()
    if self.h ~= nil then
        self.Jogo.visivel(self.h, true)
        self.Jogo.soltar(self.h)
        self.h = nil
    end
end

-- SONDA, uma vez por sessao e com o cavalo ainda invisivel: o VISE consegue mudar a escala de um osso so?
-- Escala 1,10 no osso 42 da coluna. Se o jogo obedecer, a distancia dele ao 44 cresce; se os filhos herdarem,
-- a do 44 ao 46 tambem. So escreve o resultado no log.
function Tamanho:sondar(h, dt)
    local Jogo = self.Jogo
    local function lados()
        local p = {}
        for _, o in { 42, 44, 46 } do
            local x, y, z = Jogo.osso_em(h, o)
            if x == nil then
                return nil
            end
            p[o] = { x, y, z }
        end
        return dist(p[42], p[44]), dist(p[44], p[46]), dist(p[42], p[46])
    end
    local s = self.sonda
    if s == nil or s.h ~= h then
        local a, b, c = lados()
        if a == nil or a < 0.02 or b < 0.02 then
            self.sondou = true
            return
        end
        self.sonda = { h = h, a = a, b = b, c = c, em = 0 }
        s = self.sonda
    end
    s.em += dt
    local pose = vise.anim ~= nil and vise.anim.pose
    local g = math.rad(15) / 2
    local ok, feito, erro = false, false, "sem servico de pose"
    if pose and pose.is_available() then
        ok, feito, erro = pcall(pose.set_many, h, {
            [42] = { scale = { x = 0.1, y = 0.1, z = 0.1 } },
            [44] = { rot = { x = 0, y = 0, z = math.sin(g), w = math.cos(g) } },
        }, { additive = true, weight = 1, ttl = 300 })
    end
    if not ok or feito ~= true then
        Jogo.log("sonda escala por osso: recusada (" .. tostring(if ok then erro else feito) .. ")")
        self.sondou = true
    elseif s.em > 0.25 then
        local a, b, c = lados()
        if a ~= nil then
            Jogo.log(string.format("sonda escala por osso: 42-44 x%.3f, 44-46 x%.3f, 42-46 x%.3f (1,000 = sem efeito)", a / s.a, b / s.b, c / s.c))
        end
        self.sondou = true
        pcall(pose.clear, h, 42)
        pcall(pose.clear, h, 44)
    end
end

return Tamanho
