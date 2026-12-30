--!nocheck
-- HorseHands: bracos, punhos e dedos do cavaleiro.
-- Ate a 0.3.0 a pose vinha pronta no clipe, feita com medidas de braco e de dedo chutadas. Aqui o mod
-- mede o personagem de verdade: ao montar ele poe uma pose conhecida, le a posicao de cada osso no
-- jogo, tira dai o tamanho de cada pedaco e so entao calcula o punho fechado e os bracos.
-- Depois confere se os ossos foram parar onde a conta mandou; se nao foram, desliga e avisa no log.
--
-- OMBRO E BRACO SAO DO CLIPE (0.7.0). A camiseta segue ossos auxiliares que o jogo calcula a partir do clipe.
-- Ate a 0.6.0 o mod girava o braco depois dessa conta: o braco ia e a manga ficava. Agora o mod so SOMA um
-- giro pequeno ao antebraco, fecha os dedos e inclina um pouco o tronco.
--
-- Eixos do cavalo: x direita, y frente, z cima. Eixos de um osso: +x segue o osso; na mao, +z e a
-- palma e +y o lado do polegar. O lado direito e resolvido como se fosse o esquerdo, num espelho.
local Maos = {}
Maos.__index = Maos

-- MATEMATICA. Quaternion = { x, y, z, w }.
local function soma(a, b, k)
    k = k or 1
    return { a[1] + b[1] * k, a[2] + b[2] * k, a[3] + b[3] * k }
end
local function dot(a, b)
    return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end
local function cruz(a, b)
    return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end
local function tam(a)
    return math.sqrt(dot(a, a))
end
local function uni(a)
    local n = math.max(tam(a), 1e-9)
    return { a[1] / n, a[2] / n, a[3] / n }
end
local function mul(a, b)
    return {
        a[4] * b[1] + a[1] * b[4] + a[2] * b[3] - a[3] * b[2],
        a[4] * b[2] - a[1] * b[3] + a[2] * b[4] + a[3] * b[1],
        a[4] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[4],
        a[4] * b[4] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3],
    }
end
local function conj(q)
    return { -q[1], -q[2], -q[3], q[4] }
end
local function gira(q, v)
    local t = cruz(q, v)
    t = { 2 * t[1], 2 * t[2], 2 * t[3] }
    local u = cruz(q, t)
    return { v[1] + q[4] * t[1] + u[1], v[2] + q[4] * t[2] + u[2], v[3] + q[4] * t[3] + u[3] }
end
local function rv(x, y, z) -- vetor de giro (radianos)
    local a = math.sqrt(x * x + y * y + z * z)
    if a < 1e-9 then
        return { 0, 0, 0, 1 }
    end
    local s = math.sin(a / 2) / a
    return { x * s, y * s, z * s, math.cos(a / 2) }
end
local function nlerp(a, b, k)
    local s = if a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4] < 0 then -1 else 1
    local q, n = {}, 0
    for i = 1, 4 do
        q[i] = a[i] + (b[i] * s - a[i]) * k
        n += q[i] * q[i]
    end
    n = math.sqrt(n)
    return { q[1] / n, q[2] / n, q[3] / n, q[4] / n }
end
-- rotacao cujos eixos x e z sao os dados (z e corrigido para ficar em esquadro)
local function quadro(x, z)
    x = uni(x)
    z = uni(soma(z, x, -dot(z, x)))
    local y = cruz(z, x)
    local t = x[1] + y[2] + z[3]
    local q
    if t > 0 then
        local s = math.sqrt(t + 1) * 2
        q = { (y[3] - z[2]) / s, (z[1] - x[3]) / s, (x[2] - y[1]) / s, s / 4 }
    elseif x[1] > y[2] and x[1] > z[3] then
        local s = math.sqrt(1 + x[1] - y[2] - z[3]) * 2
        q = { s / 4, (y[1] + x[2]) / s, (z[1] + x[3]) / s, (y[3] - z[2]) / s }
    elseif y[2] > z[3] then
        local s = math.sqrt(1 + y[2] - x[1] - z[3]) * 2
        q = { (y[1] + x[2]) / s, s / 4, (z[2] + y[3]) / s, (z[1] - x[3]) / s }
    else
        local s = math.sqrt(1 + z[3] - x[1] - y[2]) * 2
        q = { (z[1] + x[3]) / s, (z[2] + y[3]) / s, s / 4, (x[2] - y[1]) / s }
    end
    return q
end
local function espelha_q(q)
    return { -q[1], -q[2], q[3], q[4] }
end
Maos.mat = { mul = mul, conj = conj, gira = gira, rv = rv, quadro = quadro, soma = soma, tam = tam, uni = uni, dot = dot, espelha_q = espelha_q }

-- OSSOS de um lado, pai antes do filho.
local CADEIA = { { "UpperArm" }, { "Forearm", "UpperArm" }, { "Hand", "Forearm" } }
for d = 0, 4 do
    for k = 0, (if d == 0 then 2 else 3) do
        table.insert(CADEIA, { "Finger" .. d .. k, if k == 0 then "Hand" else "Finger" .. d .. (k - 1) })
    end
end
Maos.CADEIA = CADEIA

-- Pose conhecida, lado esquerdo: a do clipe parado. Bracos e base dos dedos vem do Ofhorse.
local BASE = {
    UpperArm = { -0.021787, -0.504471, 0.508803, 0.697247 },
    Forearm = { 0.000000, -0.000000, 0.489590, 0.871952 },
    Hand = { 0.149429, 0.081829, -0.041315, 0.984514 },
    Finger00 = { -0.490509, -0.034238, 0.067012, 0.868181 },
    Finger01 = { -0.008564, -0.207412, -0.224453, 0.952118 },
    Finger02 = { 0.000002, 0.000001, -0.545873, 0.837868 },
    Finger10 = { -0.706138, -0.037007, 0.037007, 0.706138 },
    Finger11 = { -0.056918, 0.071189, -0.575054, 0.813022 },
    Finger12 = { -0.000000, 0.000000, -0.737277, 0.675590 },
    Finger13 = { 0.000000, 0.000000, -0.438371, 0.898794 },
    Finger20 = { -0.707080, -0.006171, 0.006171, 0.707080 },
    Finger21 = { -0.004197, 0.001925, -0.561512, 0.827456 },
    Finger22 = { -0.000000, -0.000000, -0.737277, 0.675590 },
    Finger23 = { -0.000000, 0.000000, -0.438371, 0.898794 },
    Finger30 = { -0.706864, 0.018510, -0.018510, 0.706864 },
    Finger31 = { 0.042174, -0.061319, -0.558758, 0.825985 },
    Finger32 = { -0.000000, -0.000000, -0.737277, 0.675590 },
    Finger33 = { 0.000000, -0.000000, -0.438371, 0.898794 },
    Finger40 = { -0.705384, 0.049325, -0.049325, 0.705384 },
    Finger41 = { 0.094922, -0.130029, -0.564057, 0.809890 },
    Finger42 = { -0.000000, 0.000000, -0.737277, 0.675590 },
    Finger43 = { 0.000000, 0.000000, -0.438371, 0.898794 },
}
Maos.BASE = BASE

-- OSSOS DA PALMA (Finger10, 20, 30, 40). O clipe do Ofhorse os dobrava uns 70 graus para dentro, como se
-- fossem a primeira junta do dedo, e isso amassava a mao. Aqui eles ficam retos, abrindo em leque.
local LEQUE = { 6, 1, -3, -8 } -- graus, enquanto o mod nao observou a mao de verdade
-- Onde comecam o polegar e os ossos da palma, no eixo da mao. Lido do personagem no jogo em 2026-12-29.
local RAIZ = {
    [0] = { 0.0129, 0.0285, 0.0174 }, { 0.0184, 0.0238, -0.0022 }, { 0.0233, 0.0099, -0.0053 },
    { 0.0230, -0.0060, -0.0072 }, { 0.0207, -0.0223, -0.0011 },
}
function Maos.palma_reta(d)
    local a = math.rad(LEQUE[d])
    return quadro({ math.cos(a), math.sin(a), 0 }, { -math.sin(a), math.cos(a), 0 })
end

-- Le a mao do personagem a pe, na pose do proprio jogo, e tira dela como os ossos da palma ficam de verdade.
-- `pos` = Hand e Finger00..43 num lado (espelhado se for o direito). Devolve os giros, ou nil e o motivo.
function Maos.palma_natural(pos)
    local function eixos(raiz)
        local meio = { 0, 0, 0 }
        for d = 1, 4 do
            meio = soma(meio, raiz[d], 0.25)
        end
        return quadro(soma(raiz[1], raiz[4], -1), meio), tam(soma(raiz[1], raiz[4], -1))
    end
    local visto = {}
    for d = 0, 4 do
        visto[d] = soma(pos["Finger" .. d .. "0"], pos.Hand, -1)
    end
    local qv, lv = eixos(visto)
    local qr, lr = eixos(RAIZ)
    local escala = lv / lr
    if escala < 0.7 or escala > 1.3 then
        return nil, "mao de outro tamanho"
    end
    local mao = mul(qv, conj(qr))
    for d = 0, 4 do
        if tam(soma(gira(conj(mao), visto[d]), RAIZ[d], -escala)) > 0.006 then
            return nil, "raiz do dedo " .. d .. " fora do lugar"
        end
    end
    local r = {}
    for d = 1, 4 do
        local n = "Finger" .. d
        local v = {}
        for k = 0, 2 do
            v[k] = uni(gira(conj(mao), soma(pos[n .. (k + 1)], pos[n .. k], -1)))
        end
        if v[0][1] < 0.8 then
            return nil, "osso da palma " .. d .. " torto"
        end
        -- a dobradica do dedo aparece quando ele esta um pouco dobrado; esticado, usa o lado do polegar
        local eixo = cruz(v[2], v[1])
        if tam(eixo) < 0.2 or eixo[2] < 0.7 * tam(eixo) then
            eixo = { 0, 1, 0 }
        end
        r[n .. "0"] = quadro(v[0], eixo)
    end
    return r
end

-- MEDIR. `pos` = posicao de cada osso no espaco do peito, com a pose BASE no corpo.
-- Devolve { o = deslocamento de cada osso no eixo do pai, C = giro do pai do braco, erro = graus }.
function Maos.medir(pos, base)
    base = base or BASE
    local u, f = soma(pos.Forearm, pos.UpperArm, -1), soma(pos.Hand, pos.Forearm, -1)
    -- os dois ossos seguem +x; em relacao ao pai do braco as direcoes sao conhecidas
    local a = gira(base.UpperArm, { 1, 0, 0 })
    local b = gira(mul(base.UpperArm, base.Forearm), { 1, 0, 0 })
    local certo, visto = dot(a, b), dot(uni(u), uni(f))
    local erro = math.abs(math.deg(math.acos(math.clamp(certo, -1, 1)) - math.acos(math.clamp(visto, -1, 1))))
    local C = mul(quadro(u, cruz(u, f)), conj(quadro(a, cruz(a, b))))
    local giro, o = { [""] = C }, {}
    for _, osso in CADEIA do
        local nome, pai = osso[1], osso[2]
        local gp = if pai then giro[pai] else C
        if pai then
            o[nome] = gira(conj(gp), soma(pos[nome], pos[pai], -1))
        end
        giro[nome] = mul(gp, base[nome])
    end
    return { o = o, C = C, erro = erro }
end

-- Posicao de cada osso para giros locais dados.
function Maos.montar(o, giros, origem, C)
    local pos, giro = { UpperArm = origem }, {}
    for _, osso in CADEIA do
        local nome, pai = osso[1], osso[2]
        if pai then
            pos[nome] = soma(pos[pai], gira(giro[pai], o[nome]))
        end
        giro[nome] = mul(if pai then giro[pai] else C, giros[nome])
    end
    return pos, giro
end

-- PUNHO FECHADO em volta da redea, para as medidas `o` desta mao.
local ABRE = { -5, 0, 5, 10 } -- graus de cada dedo para o lado do polegar: indicador, medio, anelar, minimo
local PIP, DIP = math.rad(95), math.rad(52)
local PALMA = 0.034 -- ponta do dedo ate a linha dos ossos da palma: carne, redea e meio dedo

function Maos.punho(o, base)
    base = base or BASE
    local g, nos = {}, {}
    for d = 1, 4 do
        nos[d] = soma(o["Finger" .. d .. "0"], gira(base["Finger" .. d .. "0"], o["Finger" .. d .. "1"]))
    end
    -- palma de verdade: do pulso ao meio dos nos, e do minimo ao indicador
    local px = uni(soma(nos[2], nos[3]))
    local pz = uni(cruz(px, soma(nos[1], nos[4], -1)))
    local py = cruz(pz, px)
    local dedos = {}
    for d = 1, 4 do
        local n = "Finger" .. d
        local ab = math.rad(ABRE[d])
        local reto = soma({ px[1] * math.cos(ab), px[2] * math.cos(ab), px[3] * math.cos(ab) }, py, math.sin(ab))
        local eixo = cruz(pz, reto) -- a dobradica do dedo: osso +z
        local function dir(t)
            return soma({ reto[1] * math.cos(t), reto[2] * math.cos(t), reto[3] * math.cos(t) }, pz, math.sin(t))
        end
        local l1, l2 = tam(o[n .. "2"]), tam(o[n .. "3"])
        local l3 = l2 * 0.85
        local function ponta(t)
            return soma(soma(soma(nos[d], dir(t), l1), dir(t + PIP), l2), dir(t + PIP + DIP), l3)
        end
        -- fecha a primeira junta ate a ponta encostar na redea contra a palma
        local a, b = math.rad(50), math.rad(88)
        for _ = 1, 20 do
            local m = (a + b) / 2
            if dot(soma(ponta(m), nos[d], -1), pz) > PALMA * math.clamp(l1 / 0.045, 0.7, 1.3) then
                a = m
            else
                b = m
            end
        end
        local pai = base[n .. "0"]
        g[n .. "0"] = pai
        for k, t in { a, a + PIP, a + PIP + DIP } do
            local desloc = if k < 3 then o[n .. (k + 1)] else { 1, 0, 0 }
            local mundo = mul(quadro(dir(t), eixo), conj(quadro(desloc, { 0, 0, 1 })))
            g[n .. k] = mul(conj(pai), mundo)
            pai = mundo
        end
        dedos[d] = { no = nos[d], t = a, l1 = l1, l2 = l2, dir = dir, ponta = ponta(a),
            p2 = soma(nos[d], dir(a), l1), p3 = soma(soma(nos[d], dir(a), l1), dir(a + PIP), l2) }
    end
    -- polegar: passa por cima do indicador e aperta a frente dele
    local i = dedos[1]
    local grosso = i.l1 / 0.045
    local alvo_ponta = soma(soma(soma(i.p2, i.dir(i.t + PIP), i.l2 * 0.9), i.dir(i.t + PIP - math.pi / 2), 0.018 * grosso), py, -0.003 * grosso)
    local alvo_junta = soma(soma(i.no, i.dir(i.t), i.l1 * 0.55), py, 0.021 * grosso)
    local tp = tam(o.Finger02) * 0.8
    local function polegar(v)
        local q0 = mul(base.Finger00, rv(v[1], v[2], v[3]))
        local q1 = mul(base.Finger01, rv(0, 0, v[4]))
        local q2 = mul(base.Finger02, rv(0, 0, v[5]))
        local w0 = q0
        local p1 = soma(o.Finger00, gira(w0, o.Finger01))
        local w1 = mul(w0, q1)
        local p2 = soma(p1, gira(w1, o.Finger02))
        local w2 = mul(w1, q2)
        return q0, q1, q2, p1, p2, soma(p2, gira(w2, { tp, 0, 0 }))
    end
    local function custo(v)
        local _, _, _, _, p2, pt = polegar(v)
        local e, j = soma(pt, alvo_ponta, -1), soma(p2, alvo_junta, -1)
        local c = dot(e, e) * 1e4 + dot(j, j) * 0.5e4 + 0.10 * v[1] * v[1] + 0.03 * (v[2] * v[2] + v[3] * v[3] + v[4] * v[4] + v[5] * v[5])
        -- as juntas do polegar so dobram para a palma, e ate um limite
        for k = 4, 5 do
            c += 20 * (math.max(0, v[k] - 0.15) ^ 2 + math.max(0, -1.1 - v[k]) ^ 2)
        end
        return c
    end
    local v, passo = { 0, 0, 0, 0, 0 }, 0.3
    local melhor = custo(v)
    while passo > 0.002 do
        local andou = false
        for k = 1, 5 do
            for _, s in { 1, -1 } do
                local antes = v[k]
                v[k] = antes + passo * s
                local c = custo(v)
                if c < melhor then
                    melhor, andou = c, true
                else
                    v[k] = antes
                end
            end
        end
        if not andou then
            passo /= 2
        end
    end
    local q0, q1, q2, p1, p2, pt = polegar(v)
    g.Finger00, g.Finger01, g.Finger02 = q0, q1, q2
    dedos[0] = { no = o.Finger00, p2 = p1, p3 = p2, ponta = pt, falta = tam(soma(pt, alvo_ponta, -1)) }
    return g, quadro(px, pz), dedos
end

-- BRACO. `alvo` = pulso; `C` = giro do pai do braco. Tudo nos eixos do cavalo, lado esquerdo.
local COTOVELO = { -0.45, -0.35, -0.82 } -- para onde o cotovelo aponta: baixo, um pouco fora e atras
local PALMA_PARA = { 0.80, -0.10, -0.60 } -- palma para dentro e para baixo: nos dos dedos para a frente e para cima
local MAO_PARA = { 0.22, 0.95, -0.22 }
local PUNHO_MAX = math.rad(15)

function Maos.braco(o, palma, ombro, alvo, C)
    local l1, l2 = tam(o.Forearm), tam(o.Hand)
    local reta = soma(alvo, ombro, -1)
    local d = math.clamp(tam(reta), math.abs(l1 - l2) + 0.02, (l1 + l2) * 0.985)
    reta = uni(reta)
    local fora = uni(soma(COTOVELO, reta, -dot(COTOVELO, reta)))
    local ca = math.clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1)
    local cot = soma(soma(ombro, reta, l1 * ca), fora, l1 * math.sqrt(1 - ca * ca))
    local pulso = soma(ombro, reta, d)
    local u, f = uni(soma(cot, ombro, -1)), uni(soma(pulso, cot, -1))
    local eixo = cruz(u, f)
    local U = mul(quadro(u, eixo), conj(quadro(o.Forearm, { 0, 0, 1 })))
    local F = mul(quadro(f, eixo), conj(quadro(o.Hand, { 0, 0, 1 })))
    -- pulso quase reto, virando no maximo PUNHO_MAX para a frente
    local quer = uni(MAO_PARA)
    local ang = math.acos(math.clamp(dot(f, quer), -1, 1))
    local h = if ang < 1e-3 then f else uni(soma(f, uni(soma(quer, f, -dot(quer, f))), math.tan(math.min(ang, PUNHO_MAX))))
    local H = mul(quadro(h, PALMA_PARA), conj(palma))
    return { UpperArm = mul(conj(C), U), Forearm = mul(conj(U), F), Hand = mul(conj(F), H) }, cot, pulso
end

-- NO JOGO -----------------------------------------------------------------------------------------
local OSSO_CERNELHA, SUBIR_S, MEDIR_S, FECHAR_S = 46, 0.5, 0.35, 0.5
-- pulso em relacao ao meio dos ombros: ao lado, a frente, para cima
local PULSO = { -0.10, 0.34, -0.36 }
-- RITMO DOS BRACOS: a mao persegue o lugar pedido com um amortecedor critico, sem passar do ponto. Isso tira os
-- solavancos do cotovelo e deixa o vai e vem mais lento, no compasso do cavalo e sem atrasar a redea.
local RITMO = 23 -- por segundo; menor = mais lento
local BALANCO = 0.88 -- parte do balanco do galope que passa para os bracos
function Maos.seguir(e, alvo, dt)
    if e.x == nil then
        e.x, e.v, e.lento = alvo, { 0, 0, 0 }, alvo
        return alvo
    end
    e.lento = soma(e.lento, soma(alvo, e.lento, -1), 1 - math.exp(-dt / 0.8))
    alvo = soma(e.lento, soma(alvo, e.lento, -1), BALANCO)
    local k = math.exp(-RITMO * dt)
    local x, v = {}, {}
    for i = 1, 3 do
        local d = e.x[i] - alvo[i]
        local t = (e.v[i] + RITMO * d) * dt
        x[i] = alvo[i] + (d + t) * k
        v[i] = (e.v[i] - RITMO * t) * k
    end
    e.x, e.v = x, v
    return x
end
local SOBRE_CERNELHA = 0.26 -- altura minima do pulso sobre o osso da cernelha

function Maos.novo(cfg, Jogo)
    return setmetatable({ cfg = cfg, Jogo = Jogo, medidas = {}, naturais = {}, fase = nil }, Maos)
end

-- Pose do clipe vista do osso do braco: o giro do braco nao entra na conta, porque ele e do clipe.
local DO_CLIPE = table.clone(BASE)
DO_CLIPE.UpperArm = { 0, 0, 0, 1 }
local ANTEBRACO_MAX = math.rad(14) -- quanto o antebraco sai do clipe, no maximo
local CORRIGE_MAX = 0.06 -- metros

-- Eixos do antebraco (x segue o osso, z e a dobradica do cotovelo), pela posicao dos tres ossos.
local function eixos_do_braco(ombro, cot, pulso)
    local u, f = soma(cot, ombro, -1), soma(pulso, cot, -1)
    if tam(u) < 0.05 or tam(f) < 0.05 then
        return nil
    end
    u, f = uni(u), uni(f)
    local z = cruz(u, f)
    if tam(z) < 0.05 then
        return nil -- braco esticado: a dobradica nao aparece
    end
    return u, f, uni(z)
end

-- Giro a somar no antebraco para o pulso andar `d` metros (eixos do cavalo). So a parte atravessada conta.
function Maos.antebraco(ombro, cot, pulso, d)
    local u, f, z = eixos_do_braco(ombro, cot, pulso)
    if u == nil then
        return { 0, 0, 0, 1 }
    end
    d = soma(d, f, -dot(d, f))
    local n = tam(d)
    if n < 1e-5 then
        return { 0, 0, 0, 1 }
    end
    local a = math.min(math.atan(n / tam(soma(pulso, cot, -1))), ANTEBRACO_MAX)
    local eixo = uni(cruz(f, d))
    return rv(0, dot(eixo, cruz(z, f)) * a, dot(eixo, z) * a)
end

local function olhos_do_cavalo(d)
    return { math.cos(d), math.sin(d) }
end

-- Com o jogador a pe e parado, observa as maos uma vez por personagem.
function Maos:observar(p, dt)
    if not self.cfg.maos_vivas or self.fase == "desligada" or self.naturais[p] ~= nil then
        return
    end
    local o = self.obs
    if o == nil or o.p ~= p then
        local i = self:achar_ossos(p)
        if i == nil then
            self.naturais[p] = false
            return
        end
        o = { p = p, i = i, n = 0, somas = { L = {}, R = {} }, falhas = 0 }
        self.obs = o
    end
    if (self.Jogo.velocidade(p) or 9) > 0.2 then
        return
    end
    local x, y, z = self.Jogo.posicao(p)
    local d = self.Jogo.direcao(p)
    if x == nil or d == nil then
        return
    end
    local chao, cs = { x, y, z }, { math.cos(d), math.sin(d) }
    local agora = { L = {}, R = {} }
    for _, lado in { "L", "R" } do
        for _, osso in CADEIA do
            if osso[1] ~= "UpperArm" and osso[1] ~= "Forearm" then
                local v = self:ler(p, o.i[lado][osso[1]], chao, cs)
                if v == nil then
                    return
                end
                agora[lado][osso[1]] = if lado == "R" then { -v[1], v[2], v[3] } else v
            end
        end
    end
    -- cada leitura e resolvida sozinha, porque a mao se mexe; a media e dos giros
    for _, lado in { "L", "R" } do
        local r, motivo = Maos.palma_natural(agora[lado])
        if r == nil then
            o.falhas += 1
            if o.falhas >= 60 then
                self.naturais[p] = false
                self.Jogo.log("maos: nao deu para ler a palma (" .. tostring(motivo) .. "); usando a padrao")
            end
            return
        end
        agora[lado] = r
    end
    o.n += 1
    for _, lado in { "L", "R" } do
        for nome, q in agora[lado] do
            local s = o.somas[lado][nome]
            o.somas[lado][nome] = if s then nlerp(s, q, 1 / o.n) else q
        end
    end
    if o.n >= 20 then
        self.naturais[p], self.obs = o.somas, nil
        local t = {}
        for d = 1, 4 do
            local v = gira(o.somas.L["Finger" .. d .. "0"], { 1, 0, 0 })
            table.insert(t, string.format("(%.2f %.2f %.2f)", v[1], v[2], v[3]))
        end
        self.Jogo.log("maos: palma lida do personagem " .. table.concat(t, " "))
    end
end

-- Pose conhecida de cada lado, com a palma do personagem quando ela ja foi lida.
function Maos:bases(p)
    local r = {}
    for _, lado in { "L", "R" } do
        r[lado] = table.clone(BASE)
        for nome, q in (self.naturais[p] or {})[lado] or {} do
            r[lado][nome] = q
        end
    end
    return r
end

function Maos:ler(alvo, indice, chao, cs)
    local x, y, z = self.Jogo.osso_em(alvo, indice)
    if x == nil then
        return nil
    end
    x, y, z = x - chao[1], y - chao[2], z - chao[3]
    return { x * cs[1] + y * cs[2], -x * cs[2] + y * cs[1], z }
end

-- Peito: meio dos ombros e um giro feito dos dois ombros e do pescoco.
function Maos:peito(p, chao, cs)
    local i = self.indices
    local l, r, n = self:ler(p, i.L.UpperArm, chao, cs), self:ler(p, i.R.UpperArm, chao, cs), self:ler(p, i.pescoco, chao, cs)
    if l == nil or r == nil or n == nil then
        return nil
    end
    local meio = soma(l, soma(r, l, -1), 0.5)
    local lado, alto = soma(r, l, -1), soma(n, meio, -1)
    if tam(lado) < 0.1 or tam(lado) > 0.8 or tam(cruz(uni(lado), alto)) < 0.02 then
        return nil
    end
    return meio, quadro(lado, alto), l, r
end

function Maos:desligar(motivo)
    self.fase = "desligada"
    self.Jogo.log("AVISO: maos calculadas desligadas (" .. motivo .. "); fica a pose do clipe")
    self:largar()
end

function Maos:largar()
    if self.com ~= nil then
        pcall(vise.anim.pose.clear, self.com)
        self.com = nil
    end
end

function Maos:soltar()
    self:largar()
    if self.fase ~= "desligada" then
        self.fase = nil
    end
end

-- `giros` por lado, e `outros` = ossos do meio do corpo. Tudo e SOMADO ao que o clipe ja faz.
function Maos:escrever(p, giros, outros, peso)
    local ossos = {}
    for lado, g in giros do
        for nome, q in g do
            local r = if lado == "R" then espelha_q(q) else q
            ossos["skel_" .. string.lower(lado .. "_" .. nome)] = { rot = { x = r[1], y = r[2], z = r[3], w = r[4] } }
        end
    end
    for nome, q in outros do
        ossos[nome] = { rot = { x = q[1], y = q[2], z = q[3], w = q[4] } }
    end
    -- ttl: se o mod parar no meio, o corpo volta ao clipe sozinho
    local ok, feito, erro = pcall(vise.anim.pose.set_many, p, ossos, { additive = true, weight = peso, ttl = 300 })
    if not ok or feito ~= true then
        self:desligar("recusadas pelo VISE: " .. tostring(if ok then erro else feito))
        return false
    end
    self.com = p
    return true
end

function Maos:achar_ossos(p)
    local i = { L = {}, R = {}, pescoco = self.Jogo.osso(p, "SKEL_Neck0") }
    if i.pescoco == nil then
        return nil, "SKEL_Neck0"
    end
    for _, lado in { "L", "R" } do
        for _, osso in CADEIA do
            local nome = "SKEL_" .. lado .. "_" .. osso[1]
            i[lado][osso[1]] = self.Jogo.osso(p, nome)
            if i[lado][osso[1]] == nil then
                return nil, nome
            end
        end
    end
    return i
end

local function espelha_v(v, lado)
    return if lado == "R" then { -v[1], v[2], v[3] } else v
end

-- Soma uma leitura de todos os ossos, nos eixos do proprio braco (o lado direito ja espelhado).
function Maos:amostra(p, chao, cs)
    local lidos = { L = {}, R = {} }
    for _, lado in { "L", "R" } do
        for _, osso in CADEIA do
            local v = self:ler(p, self.indices[lado][osso[1]], chao, cs)
            if v == nil then
                return
            end
            lidos[lado][osso[1]] = espelha_v(v, lado)
        end
    end
    for _, lado in { "L", "R" } do
        local r = lidos[lado]
        local u, _, z = eixos_do_braco(r.UpperArm, r.Forearm, r.Hand)
        if u == nil then
            return
        end
        local giro, origem = conj(quadro(u, z)), r.UpperArm
        for nome, v in r do
            r[nome] = gira(giro, soma(v, origem, -1))
        end
    end
    self.n += 1
    for lado, r in lidos do
        for nome, v in r do
            self.somas[lado][nome] = soma(self.somas[lado][nome] or { 0, 0, 0 }, v)
        end
    end
end

function Maos:media()
    local r = { L = {}, R = {} }
    for lado, s in self.somas do
        for nome, v in s do
            r[lado][nome] = { v[1] / self.n, v[2] / self.n, v[3] / self.n }
        end
    end
    return r
end

local function zera(self)
    self.n, self.somas = 0, { L = {}, R = {} }
end

-- Mede os dois lados e resolve os punhos. false se as contas nao fecham com o corpo.
function Maos:resolver(media)
    local m = {}
    for lado, pos in media do
        local r = Maos.medir(pos, DO_CLIPE)
        local palma_ok = tam(r.o.Finger21) > 0.005 and tam(r.o.Finger22) > 0.01 and tam(r.o.Finger23) > 0.005
        local texto = string.format("medida %s: braco %.3f antebraco %.3f mao-no %.3f medio %.3f/%.3f polegar %.3f/%.3f erro %.1f graus",
            lado, tam(r.o.Forearm), tam(r.o.Hand), tam(soma(pos.Finger21, pos.Hand, -1)), tam(r.o.Finger22), tam(r.o.Finger23),
            tam(r.o.Finger01), tam(r.o.Finger02), r.erro)
        self.Jogo.log(texto)
        for _, d in { 0, 1, 2, 3, 4 } do
            local partes = {}
            for k = 0, (if d == 0 then 2 else 3) do
                local v = r.o["Finger" .. d .. k]
                table.insert(partes, string.format("(%.4f %.4f %.4f)", v[1], v[2], v[3]))
            end
            self.Jogo.log("medida " .. lado .. " dedo " .. d .. ": " .. table.concat(partes, " "))
        end
        if r.erro > 8 or not palma_ok or tam(r.o.Forearm) < 0.15 or tam(r.o.Forearm) > 0.45 or tam(r.o.Hand) < 0.15 or tam(r.o.Hand) > 0.45 then
            return nil
        end
        local g, palma, dedos = Maos.punho(r.o, self.base[lado])
        local dedo = {}
        for nome, q in g do
            dedo[nome] = mul(conj(BASE[nome]), q) -- o que falta ao dedo do clipe para chegar ao punho medido
        end
        m[lado] = { o = r.o, C = r.C, punho = g, dedo = dedo, palma = palma, falta = dedos[0].falta }
    end
    return m
end

-- Um quadro. `redeas:pedir_maos` da o ajuste de curva, arrancada e freada.
-- `livres`: "L", "R" ou "LR", bracos que outro mod quer usar agora. Volta sozinho quando o pedido some.
-- `outro_clipe`: o corpo esta com o clipe de outro mod; nao serve para medir nem conferir.
function Maos:tick(p, h, redeas, dt, livres, outro_clipe)
    livres = livres or ""
    redeas.mao_unica = if livres == "R" then "L" elseif livres == "L" then "R" else nil
    redeas:largar(livres == "LR" or livres == "RL", dt)
    if not self.cfg.maos_vivas or self.fase == "desligada" or not self.com_clipe then
        return -- sem o clipe proprio nao ha pose conhecida para medir nem corrigir
    end
    local Jogo = self.Jogo
    local pose = vise.anim ~= nil and vise.anim.pose
    if not pose or not pose.is_available() then
        self:desligar("servico de pose do VISE indisponivel")
        return
    end
    local ok, hx, hy, hz = Jogo.chamar("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, false)
    local d = Jogo.direcao(h)
    if not ok or hx == nil or d == nil then
        return
    end
    local chao, cs = { hx, hy, hz }, olhos_do_cavalo(d)
    if self.fase == nil then
        local i, falta = self:achar_ossos(p)
        if i == nil then
            self:desligar("osso ausente: " .. tostring(falta))
            return
        end
        self.indices, self.t, self.quem = i, 0, p
        self.m = self.medidas[p]
        self.base = self:bases(p)
        self.fase = if self.m then "fechar" else "esperar"
        self.peso = 0
        self.solta = { L = 0, R = 0 }
        self.ritmo, self.pedido, self.corrige = { L = {}, R = {} }, {}, { L = { 0, 0, 0 }, R = { 0, 0, 0 } }
        self.tronco = { 0, 0 }
        self.coluna = {}
        for _, n in { "SKEL_Spine1", "SKEL_Spine3" } do
            if Jogo.osso(p, n) ~= nil then
                table.insert(self.coluna, string.lower(n))
            end
        end
        zera(self)
    end
    self.t += dt
    if outro_clipe then
        if self.fase == "esperar" or self.fase == "medir" then
            self.fase, self.t = "esperar", 0
            zera(self)
            return
        elseif self.fase == "conferir" then
            self.t = 0
        end
    end
    -- mede com o clipe puro no corpo: nada e escrito ate as medidas ficarem prontas
    if self.fase == "esperar" then
        if self.t > SUBIR_S + 0.2 then
            self.fase = "medir"
        end
        return
    elseif self.fase == "medir" then
        self:amostra(p, chao, cs)
        if self.t > SUBIR_S + 0.2 + MEDIR_S and self.n >= 5 then
            self.m = self:resolver(self:media())
            if self.m == nil then
                self:desligar("as medidas nao batem com o corpo")
                return
            end
            self.medidas[p] = self.m
            self.fase, self.t = "fechar", 0
        elseif self.t > 5 then
            self:desligar("nao consegui ler os ossos")
        end
        return
    end

    -- pronta: o antebraco deste quadro
    local meio = self:peito(p, chao, cs)
    local cern, cab = self:ler(h, OSSO_CERNELHA, chao, cs), Jogo.osso_cabeca ~= nil and Jogo.osso_cabeca(h) or nil
    if meio == nil or cern == nil then
        return
    end
    local ate = soma(meio, cern, -1)
    self.ate = if self.ate and self.fase ~= "fechar" then soma(self.ate, soma(ate, self.ate, -1), 1 - math.exp(-dt / 0.8)) else ate
    -- as maos cedem com o balanco da cabeca
    local cede = { 0, 0, 0 }
    local c = cab and self:ler(h, cab, chao, cs)
    if c ~= nil then
        c = soma(c, cern, -1)
        self.cab = if self.cab then soma(self.cab, soma(c, self.cab, -1), 1 - math.exp(-dt / 0.6)) else c
        local v = soma(c, self.cab, -1)
        cede = { math.clamp(v[1] * 0.15, -0.03, 0.03), math.clamp(v[2] * 0.35, -0.05, 0.05), math.clamp(v[3] * 0.25, -0.04, 0.04) }
    end
    local ax, ay, az, curva = redeas:pedir_maos(dt)
    local balanco = redeas.balanco or 0
    local giros = {}
    self.previsto = {}
    for _, lado in { "L", "R" } do
        local s = if lado == "L" then 1 else -1
        local m = self.m[lado]
        local ombro, cot, pulso = self:ler(p, self.indices[lado].UpperArm, chao, cs), self:ler(p, self.indices[lado].Forearm, chao, cs),
            self:ler(p, self.indices[lado].Hand, chao, cs)
        if ombro == nil or cot == nil or pulso == nil then
            return
        end
        ombro, cot, pulso = espelha_v(ombro, lado), espelha_v(cot, lado), espelha_v(pulso, lado)
        -- lugar de descanso da mao, junto da cernelha; o erro e corrigido devagar e sem puxar o braco
        local alvo = soma(espelha_v(soma(cern, self.ate), lado), PULSO)
        alvo[3] = math.max(alvo[3], cern[3] + SOBRE_CERNELHA * (redeas.tam or 1))
        local descanso = soma(pulso, self.pedido[lado] or { 0, 0, 0 }, -1)
        local corrige = soma(self.corrige[lado], soma(alvo, descanso, -1), 1 - math.exp(-dt / 0.6))
        corrige = soma(self.corrige[lado], soma(corrige, self.corrige[lado], -1), self.peso)
        local f = uni(soma(pulso, cot, -1))
        corrige = soma(corrige, f, -dot(corrige, f))
        local n = tam(corrige)
        if n > CORRIGE_MAX then
            corrige = { corrige[1] / n * CORRIGE_MAX, corrige[2] / n * CORRIGE_MAX, corrige[3] / n * CORRIGE_MAX }
        end
        self.corrige[lado] = corrige
        self.altura = pulso[3] - cern[3]
        -- ordens do cavaleiro e balanco da cabeca; a mao de dentro da curva puxa um pouco mais
        local vivo = Maos.seguir(self.ritmo[lado], { (ax + cede[1]) * s, ay + cede[2] - 0.03 * math.max(0, curva * s), az + cede[3] }, dt)
        -- o balanco do tronco leva os ombros; o antebraco devolve, e a mao fica quieta na redea
        vivo = soma(vivo, { 0, -0.15 * balanco, 0.35 * balanco })
        local giro = Maos.antebraco(ombro, cot, pulso, soma(vivo, corrige))
        self.pedido[lado] = soma(vivo, corrige)
        local g = table.clone(m.dedo)
        g.Forearm = giro
        -- emprestar o braco: 0,2 s ate a pose do clipe, depois os ossos dele ficam livres
        local pedido = string.find(livres, lado, 1, true) ~= nil
        local antes = self.solta[lado]
        self.solta[lado] = math.clamp(antes + (if pedido then dt / 0.2 else -dt / 0.3), 0, 1)
        if self.solta[lado] > 0 then
            for nome, q in g do
                g[nome] = nlerp(q, { 0, 0, 0, 1 }, self.solta[lado])
            end
        end
        if self.solta[lado] < 1 then
            giros[lado] = g
        elseif antes < 1 then
            for nome in g do
                pcall(vise.anim.pose.clear, p, "skel_" .. string.lower(lado .. "_" .. nome))
            end
        end
        self.previsto[lado] = { giro = giro, m = m }
    end
    -- tronco: vai a frente na arrancada, recua ao frear e deita um pouco para dentro da curva
    local frente, lado = redeas:pedir_tronco()
    local k = 1 - math.exp(-dt / 0.25)
    self.tronco[1] += (frente - self.tronco[1]) * k
    self.tronco[2] += (lado - self.tronco[2]) * k
    local outros = {}
    for _, n in self.coluna do
        outros[n] = rv(0, -self.tronco[2] / #self.coluna, (self.tronco[1] + balanco) / #self.coluna)
    end
    self.peso = math.min(1, self.peso + dt / SUBIR_S)
    if next(giros) == nil and next(outros) == nil then
        return
    end
    if not self:escrever(p, giros, outros, self.peso) then
        return
    end
    if outro_clipe or livres ~= "" or self.solta.L > 0 or self.solta.R > 0 then
        if self.fase == "conferir" then
            self.t = 0 -- so confere com as duas maos na redea
        end
        return
    end
    if self.fase == "fechar" and self.t >= FECHAR_S and self.peso >= 1 then
        self.fase, self.t = "conferir", 0
        zera(self)
    elseif self.fase == "conferir" and self.t > 0.5 then
        self:conferir(p, chao, cs)
    end
end

local function graus(q)
    return math.deg(2 * math.acos(math.clamp(math.abs(q[4]), 0, 1)))
end

-- Os ossos foram parar onde a conta mandou?
function Maos:conferir(p, chao, cs)
    zera(self)
    self:amostra(p, chao, cs)
    if self.n == 0 then
        return
    end
    local visto, pior, onde = self:media(), 0, ""
    for _, lado in { "L", "R" } do
        local v = self.previsto[lado]
        local g = table.clone(DO_CLIPE)
        for nome, q in v.m.punho do
            g[nome] = q
        end
        g.Forearm = mul(g.Forearm, v.giro)
        local quer = Maos.montar(v.m.o, g, { 0, 0, 0 }, v.m.C)
        -- nos mesmos eixos da leitura: tirados da dobra do proprio braco
        local u, _, z = eixos_do_braco(quer.UpperArm, quer.Forearm, quer.Hand)
        local giro = if u then conj(quadro(u, z)) else { 0, 0, 0, 1 }
        for nome, q in quer do
            quer[nome] = gira(giro, q)
        end
        for nome, q in quer do
            local e = tam(soma(q, visto[lado][nome], -1))
            if e > pior then
                pior, onde = e, lado .. "_" .. nome
            end
        end
    end
    self.fase = "pronta"
    self.Jogo.log(string.format("maos conferidas: maior erro %.1f cm (%s); polegar a %.1f/%.1f cm do indicador; pulsos a %.0f cm um do outro; antebraco %.0f/%.0f graus fora do clipe, braco e ombro do clipe; mao %.2f m acima da cernelha",
        pior * 100, onde, self.m.L.falta * 100, self.m.R.falta * 100, tam(soma(self:ler(p, self.indices.L.Hand, chao, cs) or { 0, 0, 0 }, self:ler(p, self.indices.R.Hand, chao, cs) or { 0, 0, 0 }, -1)) * 100,
        graus(self.previsto.L.giro), graus(self.previsto.R.giro), self.altura or 0))
    if pior > 0.06 then
        self.medidas[p] = nil
        self:desligar("os ossos nao foram para o lugar calculado")
    end
end

return Maos
