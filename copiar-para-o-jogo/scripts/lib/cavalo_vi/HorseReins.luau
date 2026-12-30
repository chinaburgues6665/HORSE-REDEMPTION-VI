--!nonstrict
-- HorseReins: fisica das redeas e ajuste vivo das maos.
-- O GTA VI tem cordas proprias (PHYSICS::_ROPE_*), mas elas pedem uma estrutura de dados que
-- ninguem documentou. Por isso a corda e simulada aqui: pontos com peso ligados entre si
-- (integracao de Verlet), presos no freio do cavalo e na mao. HorseTack desenha o resultado.
-- Conta feita no referencial do cavalo: x direita, y frente, z cima, em metros.
local Redeas = {}
Redeas.__index = Redeas

local PASSO_S = 1 / 120
local VOLTAS = 10
local GRAVIDADE = 9.8
local AMORTECE = 3.5 -- por segundo
local SOLTA_AMORTECE = 12 -- a mais, com as pontas largadas na cernelha: encostada no pescoco ela nao balanca
local PEDACO_MAX = 0.17 -- o modelo tem 17,6 cm; mais que isso abriria um vao
local LATERAL_MAX = 6.0 -- m/s2 nas curvas

function Redeas.novo(cfg)
    return setmetatable({ cfg = cfg, cordas = {}, giro = 0, acel = 0, vel_antes = 0, maos = { 0, 0, 0 } }, Redeas)
end

-- As duas maos ocupadas ("LR"): as pontas descansam na cernelha em vez de ir atras das maos.
function Redeas:largar(sim, dt)
    self.largada = math.clamp((self.largada or 0) + (if sim then dt / 0.2 else -dt / 0.3), 0, 1)
end

function Redeas:zerar()
    self.largada = 0
    self.cordas, self.giro, self.acel, self.vel_antes = {}, 0, 0, 0
    self.maos = { 0, 0, 0 }
end

local function dist(a, b)
    return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
end

-- O que o cavalo esta fazendo. `e` = { vel, fracao 0..1, giro rad/s (+ esquerda), ms, freando }
function Redeas:sentir(e, dt)
    if dt <= 0 then
        return
    end
    local k = 1 - math.exp(-dt / 0.24)
    self.giro += (e.giro - self.giro) * k
    self.acel += ((e.vel - self.vel_antes) / dt - self.acel) * k
    self.vel_antes = e.vel
    self.e = e
    end

-- Folga: quanto a redea e mais comprida que o caminho direto. Parado e no passo ela faz uma curva
-- funda abaixo do pescoco, como na foto de referencia; no galope encurta; freando, estica.
function Redeas:folga(esquerda)
    local e = self.e
    if e == nil then
        return 0.24
    end
    local f = if e.vel <= 0 then 0.24 else 0.22 - 0.17 * e.fracao
    if e.freando then
        f = 0.015
    else
        f += math.clamp(self.acel * 0.04, -0.04, 0.04)
    end
    -- na curva, a redea de dentro estica e a de fora afrouxa
    f += math.clamp(self.giro * 0.05, -0.05, 0.05) * (if esquerda then -1 else 1)
    return math.clamp(f, 0.01, 0.28)
end

-- O pescoco e um tubo oval do ombro ate a nuca. Ponto dentro dele sai pelo lado da propria redea.
-- Larguras aproximadas de um cavalo de sela, com um pouco a mais para a crina.
function Redeas.fora_do_pescoco(p, pescoco, s, tam)
    local a, b = pescoco[1], pescoco[2]
    local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
    local l2 = dx * dx + dy * dy + dz * dz
    if l2 < 0.01 then
        return
    end
    local u = ((p[1] - a[1]) * dx + (p[2] - a[2]) * dy + (p[3] - a[3]) * dz) / l2
    if u < -0.6 or u > 1 then
        return
    end
    -- abaixo da base (u < 0) o pescoco alarga para o peito e os ombros
    local larga = 0.15 - (if u < 0 then 0.17 else 0.065) * u
    larga *= tam or 1
    local alta = 0.22 - (if u < 0 then 0.22 else 0.09) * u
    alta *= tam or 1
    local lado = (p[1] - a[1] - dx * u) * s
    local ny, nz = p[2] - a[2] - dy * u, p[3] - a[3] - dz * u
    local v = math.sqrt(ny * ny + nz * nz) / alta
    if v < 1 then
        local minimo = larga * math.sqrt(1 - v * v)
        if lado < minimo then
            p[1] = a[1] + dx * u + minimo * s
        end
    end
end

-- Um quadro de uma redea. `a` freio, `b` mao, `n` pedacos. Devolve n + 1 pontos.
function Redeas:corda(lado, a, b, n, dt, pescoco)
    local s_lado = if lado == "L" then -1 else 1
    -- caminho mais curto contornando o pescoco
    local d = 0
    local anterior = a
    for i = 1, n do
        local u = i / n
        local q = { a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u }
        if pescoco ~= nil and i < n then
            Redeas.fora_do_pescoco(q, pescoco, s_lado, self.tam)
        end
        d += dist(anterior, q)
        anterior = q
    end
    local c = self.cordas[lado]
    if c == nil or #c.p ~= n + 1 or dist(c.a, a) > 0.6 or dist(c.b, b) > 0.6 then
        c = { p = {}, v = {}, resto = 0, media = d, folga = self:folga(lado == "L"), a = a, b = b }
        for i = 0, n do
            local u = i / n
            local cai = 0.3 * 4 * u * (1 - u) * math.sqrt(c.folga / 0.24)
            local q = { a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u - cai }
            c.p[i + 1], c.v[i + 1] = q, { 0, 0, 0 }
        end
        self.cordas[lado] = c
    end
    -- O comprimento segue a distancia MEDIA: quando a cabeca avanca de repente a redea estica,
    -- quando ela volta a redea cai. Nunca fica menor que a linha reta.
    c.media += (d - c.media) * (1 - math.exp(-dt / 0.35))
    c.folga += (self:folga(lado == "L") - c.folga) * (1 - math.exp(-dt / 0.15))
    local comprimento = math.max(math.min(c.media * (1 + c.folga), n * PEDACO_MAX), d * 1.002)
    local pedaco = comprimento / n

    local e = self.e
    local ms = if e ~= nil then e.ms else 0
    -- empurrao para fora da curva (v * giro) e para tras na arrancada
    local gx = math.clamp(self.giro * ms, -LATERAL_MAX, LATERAL_MAX)
    local gy = -math.clamp(self.acel * 2.5, -4, 4)
    local a0, b0 = c.a, c.b
    c.resto = math.min(c.resto + dt, 0.1)
    local total = math.floor(c.resto / PASSO_S)
    c.resto -= total * PASSO_S
    local perde = math.exp(-(AMORTECE + SOLTA_AMORTECE * (self.largada or 0)) * PASSO_S)
    for passo = 1, total do
        local u = passo / total
        local antes = {}
        for i = 1, n + 1 do
            local p, v = c.p[i], c.v[i]
            antes[i] = { p[1], p[2], p[3] }
            if i > 1 and i <= n then
                v[1] = (v[1] + gx * PASSO_S) * perde
                v[2] = (v[2] + gy * PASSO_S) * perde
                v[3] = (v[3] - GRAVIDADE * PASSO_S) * perde
                for k = 1, 3 do
                    p[k] += v[k] * PASSO_S
                end
            end
        end
        for k = 1, 3 do
            c.p[1][k] = a0[k] + (a[k] - a0[k]) * u
            c.p[n + 1][k] = b0[k] + (b[k] - b0[k]) * u
        end
        for _ = 1, VOLTAS do
            for i = 1, n do
                local p, q = c.p[i], c.p[i + 1]
                local l = dist(p, q)
                if l > 1e-6 then
                    local wp = if i == 1 then 0 else 1
                    local wq = if i == n then 0 else 1
                    local s = if wp + wq > 0 then (l - pedaco) / l / (wp + wq) else 0
                    for k = 1, 3 do
                        local m = (q[k] - p[k]) * s
                        p[k] += m * wp
                        q[k] -= m * wq
                    end
                end
            end
            if pescoco ~= nil then
                for i = 2, n do
                    Redeas.fora_do_pescoco(c.p[i], pescoco, s_lado, self.tam)
                end
            end
        end
        for i = 2, n do
            for k = 1, 3 do
                c.v[i][k] = math.clamp((c.p[i][k] - antes[i][k]) / PASSO_S, -4, 4)
            end
        end
    end
    c.a, c.b = { a[1], a[2], a[3] }, { b[1], b[2], b[3] }
    if total == 0 then
        c.p[1], c.p[n + 1] = { a[1], a[2], a[3] }, { b[1], b[2], b[3] }
    end
    c.tensao = math.clamp(1 - (comprimento / math.max(d, 0.01) - 1) / 0.25, 0, 1)
    return c.p
end

-- MAOS. Quanto as maos se mexem por ordem do cavaleiro, em metros (direita, frente, cima). O balanco
-- que vem do cavalo e somado em HorseHands, da posicao real da cernelha e da cabeca.
function Redeas:pedir_maos(dt)
    local e = self.e
    local x, y, z = 0, 0, 0
    if e ~= nil then
        local curva = math.clamp(self.giro / 1.2, -1, 1)
        x = -0.05 * curva -- as duas vao para o lado da curva
        if e.freando and e.vel > 0 then
            y, z = -0.10, 0.02 -- puxa para o abdomen
        else
            y = math.clamp(self.acel * 0.035, -0.04, 0.03) -- cede na arrancada, recolhe ao diminuir
        end
    end
    local k = 1 - math.exp(-dt / 0.19)
    local m = self.maos
    m[1] += (x - m[1]) * k
    m[2] += (y - m[2]) * k
    m[3] += (z - m[3]) * k
    return m[1], m[2], m[3], math.clamp(self.giro / 1.2, -1, 1)
end

-- TRONCO: radianos para a frente e para a esquerda. Reto parado, a frente no galope, atras na freada e para
-- dentro na curva. O balanco da passada vem de HorseStride e entra em HorseHands.
function Redeas:pedir_tronco()
    local e = self.e
    if e == nil then
        return 0, 0
    end
    local frente = 0.065 * e.fracao + math.clamp(self.acel * 0.05, -0.08, 0.05)
    if e.freando and e.vel > 0 then
        frente = -0.09
    end
    return frente, math.clamp(self.giro * math.min(e.ms, 9) * 0.016, -0.09, 0.09)
end

return Redeas
