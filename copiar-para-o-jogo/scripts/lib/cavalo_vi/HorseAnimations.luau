--!nonstrict
-- HorseAnimations: poses do cavaleiro, montar, desmontar e empinar.
-- O jogo nao tem animacao de cavaleiro. As usadas aqui (horseride@rider e horseride@ride) e a
-- trajetoria CAMINHO sao do Ofhorse 1.0.0, (c) keiranross, GPL-3.0. horseride@ride vem ajustado neste
-- pacote: punhos fechados na redea e galope mais calmo (ferramentas/ajustar_animacao.py).
-- Empinar e novo: o GTA VI nao publica um clipe de empinar, entao o mod levanta a coluna do
-- cavalo com o servico de pose do VISE (vise.anim.pose). EXPERIMENTAL.
local CAMINHO = {
    { -0.6400, 0.1205, -0.7829 },
    { -0.6332, 0.1155, -0.7755 },
    { -0.6226, 0.1084, -0.7691 },
    { -0.6118, 0.0986, -0.7601 },
    { -0.5996, 0.0868, -0.7516 },
    { -0.5881, 0.0731, -0.7458 },
    { -0.5762, 0.0601, -0.7395 },
    { -0.5646, 0.0487, -0.7272 },
    { -0.5538, 0.0392, -0.7062 },
    { -0.5426, 0.0320, -0.6746 },
    { -0.5306, 0.0285, -0.6343 },
    { -0.5179, 0.0298, -0.5859 },
    { -0.5063, 0.0352, -0.5291 },
    { -0.4948, 0.0440, -0.4655 },
    { -0.4831, 0.0554, -0.3964 },
    { -0.4717, 0.0708, -0.3223 },
    { -0.4591, 0.0904, -0.2441 },
    { -0.4451, 0.1139, -0.1634 },
    { -0.4295, 0.1410, -0.0815 },
    { -0.4124, 0.1703, -0.0007 },
    { -0.3947, 0.2006, 0.0769 },
    { -0.3771, 0.2304, 0.1484 },
    { -0.3601, 0.2575, 0.2048 },
    { -0.3452, 0.2800, 0.2052 },
    { -0.3325, 0.2966, 0.2053 },
    { -0.3219, 0.3065, 0.2056 },
    { -0.3131, 0.3088, 0.2065 },
    { -0.3067, 0.3056, 0.2086 },
    { -0.3010, 0.2976, 0.2109 },
    { -0.2949, 0.2854, 0.2131 },
    { -0.2878, 0.2706, 0.2151 },
    { -0.2789, 0.2552, 0.2165 },
    { -0.2684, 0.2402, 0.2173 },
    { -0.2566, 0.2264, 0.2174 },
    { -0.2435, 0.2152, 0.2167 },
    { -0.2296, 0.2059, 0.2154 },
    { -0.2159, 0.1975, 0.2139 },
    { -0.2018, 0.1920, 0.2121 },
    { -0.1867, 0.1851, 0.2099 },
    { -0.1708, 0.1786, 0.2072 },
    { -0.1543, 0.1725, 0.2018 },
    { -0.1372, 0.1667, 0.1927 },
    { -0.1194, 0.1614, 0.1829 },
    { -0.1016, 0.1561, 0.1715 },
    { -0.0838, 0.1505, 0.1593 },
    { -0.0666, 0.1440, 0.1464 },
    { -0.0499, 0.1362, 0.1314 },
    { -0.0343, 0.1256, 0.1143 },
    { -0.0201, 0.1106, 0.0950 },
    { -0.0087, 0.0927, 0.0741 },
    { 0.0010, 0.0718, 0.0519 },
    { 0.0067, 0.0509, 0.0313 },
    { 0.0080, 0.0337, 0.0171 },
    { 0.0074, 0.0199, 0.0086 },
    { 0.0057, 0.0094, 0.0049 },
    { 0.0039, 0.0022, 0.0031 },
    { 0.0026, -0.0022, 0.0014 },
    { 0.0021, -0.0025, 0.0007 },
    { 0.0015, -0.0020, 0.0001 },
    { 0.0008, -0.0012, -0.0001 },
    { 0.0004, -0.0005, -0.0000 },
    { 0.0001, -0.0001, 0.0000 },
    { 0.0000, -0.0000, 0.0000 },
    { 0.0000, -0.0000, 0.0000 },
    { 0.0000, -0.0000, 0.0000 },
    { 0.0000, -0.0000, 0.0000 },
    { 0.0000, 0.0000, 0.0000 },
}

local Anima = {}
Anima.__index = Anima

local D_MONTAR, D_ANDAR = vise.joaat("horseride@rider"), vise.joaat("horseride@ride")
local C_MONTAR, C_DESMONTAR = vise.joaat("mount"), vise.joaat("dismount")
local PARADO, PASSO, TROTE, GALOPE =
    vise.joaat("ride_idle"), vise.joaat("ride_walk"), vise.joaat("ride_trot"), vise.joaat("ride_gallop")
-- Cada clipe e uma passada inteira: duracao em segundos e quantas vezes o quadril balanca nela (lido do arquivo).
local PASSADA = { [PASSO] = { 1.0667, 2 }, [TROTE] = { 0.6, 2 }, [GALOPE] = { 0.5, 1 } }
local RITMO_MIN, RITMO_MAX = 0.7, 1.35
local ACERTA_S = 4 -- tempo minimo entre dois acertos de compasso
-- Sem os arquivos do Ofhorse: garupa de quadriciclo do proprio jogo.
local D_RESERVA, C_RESERVA = vise.joaat("gameplay@vehicles@motorbike@in_seat@quad@verus@rear@normal@base"), vise.joaat("still")

Anima.MONTAR_S = 2.2
Anima.ENTREGA_S = 0.15
Anima.AO_LADO = { x = -0.64, y = 0.112, z = -0.783 } -- onde o jogador fica em pe, visto da sela

-- Assento no osso 42 (eixos: x frente, y baixo, z esquerda)
local ASSENTO = { x = 0.124, y = -0.385 }
local ALTURA_SENTADO = 1.78 -- do chao ao centro do jogador sentado, num cavalo de escala 1,00
local ASSENTO_RESERVA = { x = 0.05, y = -0.28 }

-- Empinar: a coluna sobe em quatro ossos, de tras para a frente. O eixo z aponta para a
-- esquerda, entao giro negativo levanta a frente.
local COLUNA = { [39] = 14, [42] = 12, [44] = 10, [46] = 8 }
local SOBE_S, SEGURA_S, DESCE_S = 0.55, 0.6, 0.65

function Anima.caminho(parte, ao_contrario)
    local n = #CAMINHO
    local f = math.clamp(parte, 0, 1) * (n - 1)
    if ao_contrario then
        f = (n - 1) - f
    end
    local i = math.floor(f)
    local u = f - i
    local a, b = CAMINHO[i + 1], CAMINHO[math.min(i + 2, n)]
    return a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u
end

-- 0..1 ao longo do empinar
function Anima.curva_empinar(t)
    local function macio(u)
        u = math.clamp(u, 0, 1)
        return u * u * (3 - 2 * u)
    end
    if t < SOBE_S then
        return macio(t / SOBE_S)
    elseif t < SOBE_S + SEGURA_S then
        return 1
    end
    return 1 - macio((t - SOBE_S - SEGURA_S) / DESCE_S)
end

function Anima.novo(cfg, Jogo)
    return setmetatable({
        cfg = cfg, Jogo = Jogo, completo = nil, clipe = PARADO, trocou_ha = 0, confere_ha = 0,
        empinando = nil, pose_ok = cfg.empinar, tam = 1,
    }, Anima)
end

-- true quando as animacoes proprias existem e estao carregadas
function Anima:prontas()
    local Jogo = self.Jogo
    if self.completo == nil then
        self.completo = Jogo.dicionario_existe(D_MONTAR) and Jogo.dicionario_existe(D_ANDAR)
        if not self.completo then
            Jogo.log("AVISO: animacoes horseride@* nao encontradas em mods/stream/addon; usando pose reserva")
        end
    end
    if not self.completo then
        Jogo.dicionario_pronto(D_RESERVA)
        return false
    end
    local a, b = Jogo.dicionario_pronto(D_MONTAR), Jogo.dicionario_pronto(D_ANDAR)
    return a and b
end

function Anima:prender(p, h, dx, dy, dz)
    local a = if self.completo then ASSENTO else ASSENTO_RESERVA
    -- num cavalo maior o assento sobe com o lombo, e o chao fica mais longe dele
    local s = self.tam
    dx = (dx or 0) * s
    dz = dz or 0
    if dz < 0 then
        dz *= 1 + ALTURA_SENTADO / 0.783 * (s - 1)
    end
    -- 4o verdadeiro/falso: quem e preso e uma pessoa. Rotacao em radianos.
    return self.Jogo.chamar("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", p, h, self.Jogo.OSSO_LOMBO,
        a.x * s + (dy or 0), a.y * s - dz, -dx, 0.0, math.pi / 2, -math.pi / 2, false, false, false, true, 2)
end

function Anima:preso(p, h)
    return self.Jogo.sim("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY", "h,h->b", p, h)
end

function Anima:sentar(p)
    self.emprestado = false
    if self.completo then
        self.clipe = PARADO
        self.Jogo.tocar(p, D_ANDAR, PARADO, true, 0.25)
    elseif self.Jogo.dicionario_pronto(D_RESERVA) then
        self.Jogo.tocar(p, D_RESERVA, C_RESERVA, true, 0.25)
    end
    self.trocou_ha, self.confere_ha, self.vel_clipe = 0, 0, 0
end

function Anima:comecar_montar(p)
    self.Jogo.tocar(p, D_MONTAR, C_MONTAR, false, 0.1)
end

function Anima:comecar_desmontar(p)
    self.Jogo.parar_clipe(p, D_ANDAR, self.clipe, 1000.0)
    self.Jogo.tocar(p, D_MONTAR, C_DESMONTAR, false, 0.1)
end

function Anima:largar(p)
    local Jogo = self.Jogo
    for _, c in { PARADO, PASSO, TROTE, GALOPE } do
        Jogo.parar_clipe(p, D_ANDAR, c, 8.0)
    end
    Jogo.parar_clipe(p, D_MONTAR, C_MONTAR, 8.0)
    Jogo.parar_clipe(p, D_MONTAR, C_DESMONTAR, 1000.0)
    Jogo.parar_clipe(p, D_RESERVA, C_RESERVA, 8.0)
    Jogo.chamar("ENTITY::DETACH_ENTITY", "h,b,b->", p, false, false)
    Jogo.limpar(p, true)
end

-- Pose do cavaleiro para a velocidade. A folga evita ficar trocando na divisa.
function Anima.escolher(vel, atual)
    local function acima(v)
        return vel >= v - (if atual == PARADO then 0 else 0.15)
    end
    if vel <= 0 then
        return PARADO
    elseif acima(2.4) then
        return GALOPE
    elseif acima(1.7) then
        return TROTE
    end
    return PASSO
end

-- Em que ponto e em que rapidez tocar o clipe para o quadril balancar junto com o lombo do cavalo.
function Anima.compasso(clipe, passada)
    local c = PASSADA[clipe]
    if c == nil or passada == nil or not passada:pronta() then
        return 0, 1
    end
    return passada:fase() / c[2], math.clamp(c[1] / (c[2] * passada.periodo), RITMO_MIN, RITMO_MAX)
end

function Anima:tocar_andadura(p, clipe, mistura, passada)
    local fase, ritmo = Anima.compasso(clipe, passada)
    self.ritmo = ritmo
    self.Jogo.tocar(p, D_ANDAR, clipe, true, mistura, fase, ritmo)
end

-- Compara o clipe com a passada e, se sairam do compasso, recomeca no ponto certo com mistura longa.
function Anima:acertar(p, dt, passada)
    local c = PASSADA[self.clipe]
    if c == nil or passada == nil or self.sem_tempo or not passada:pronta() or self.trocou_ha < 1.5 then
        self.fora_ha = 0
        return
    end
    self.olhou_ha = (self.olhou_ha or 0) + dt
    if self.olhou_ha < 0.1 then
        return
    end
    self.olhou_ha = 0
    local t = self.Jogo.tempo_do_clipe(p, D_ANDAR, self.clipe)
    if t == nil or (t == self.tempo_antes and t == self.tempo_antes2) then
        self.parado_em = (self.parado_em or 0) + 1
        if self.parado_em >= 10 then
            self.sem_tempo = true
            self.Jogo.log("compasso: o jogo nao diz onde o clipe esta; fica so o acerto ao trocar de andadura")
        end
        return
    end
    self.tempo_antes2, self.tempo_antes, self.parado_em = self.tempo_antes, t, 0
    local erro = (t * c[2] - passada:fase() + 0.5) % 1 - 0.5
    local _, ritmo = Anima.compasso(self.clipe, passada)
    self.erro_compasso = erro
    self.fora_ha = if math.abs(erro) > 0.2 or math.abs(ritmo - (self.ritmo or 1)) > 0.12 then (self.fora_ha or 0) + 0.1 else 0
    if self.fora_ha >= 0.6 and self.trocou_ha >= ACERTA_S then
        self.acertos = (self.acertos or 0) + 1
        if self.acertos <= 20 then
            self.Jogo.log(string.format("compasso: acerto %d, estava %.0f%% fora, passada %.2f s, ritmo %.2f", self.acertos, erro * 100, passada.periodo, ritmo))
        end
        self.trocou_ha, self.fora_ha = 0, 0
        self:tocar_andadura(p, self.clipe, 0.6, passada)
    end
end

-- `livre`: outro mod esta tocando o corpo inteiro do cavaleiro; aqui nada e tocado nem conferido.
-- `passada`: HorseStride, o compasso real do cavalo.
function Anima:cavaleiro(p, vel, dt, livre, passada)
    -- o corpo do cavalo leva um instante para mudar de andadura depois do pedido; o cavaleiro muda junto com ele
    self.vel_clipe = (self.vel_clipe or vel) + (vel - (self.vel_clipe or vel)) * (1 - math.exp(-dt / 0.3))
    vel = if self.vel_clipe < 0.45 then 0 else self.vel_clipe
    if livre then
        self.emprestado = true
        return
    elseif self.emprestado then
        self.emprestado, self.trocou_ha, self.confere_ha = false, 0, 0
        if self.completo then
            self.clipe = Anima.escolher(vel, self.clipe)
            self:tocar_andadura(p, self.clipe, 0.25, passada)
        else
            self.Jogo.tocar(p, D_RESERVA, C_RESERVA, true, 0.25)
        end
        return
    end
    self.trocou_ha += dt
    self.confere_ha += dt
    if self.completo then
        local quer = Anima.escolher(vel, self.clipe)
        if quer ~= self.clipe and self.trocou_ha >= 0.8 then
            self.clipe, self.trocou_ha = quer, 0
            self:tocar_andadura(p, quer, 0.8, passada)
        end
        self:acertar(p, dt, passada)
    end
    if self.confere_ha >= 2 then
        self.confere_ha = 0
        local d, c = D_ANDAR, self.clipe
        if not self.completo then
            d, c = D_RESERVA, C_RESERVA
        end
        if not self.Jogo.tocando(p, d, c) and self.Jogo.dicionario_pronto(d) then
            if self.completo then
                self:tocar_andadura(p, c, 0.25, passada)
            else
                self.Jogo.tocar(p, d, c, true, 0.25)
            end
        end
    end
end

-- CURVA: o corpo do cavalo deita um pouco para dentro e a frente dele aponta para a curva. A sela e o cavaleiro
-- estao presos na coluna depois do osso 39, entao vao juntos. `giro` em rad/s, + para a esquerda.
-- Eixos do osso: x frente, y baixo, z esquerda.
function Anima:inclinar(h, giro, ms, dt)
    local maximo = self.cfg.inclina_curva
    if maximo <= 0 or self.sem_curva or self.empinando ~= nil then
        return
    end
    -- a inclinacao que equilibra a curva e atan(v * giro / g); aqui vai uma parte dela, com limite
    local quer = math.clamp(math.deg(math.atan(ms * giro / 9.8)) * 0.35, -maximo, maximo)
    self.curva = (self.curva or 0) + (quer - (self.curva or 0)) * (1 - math.exp(-dt / 0.35))
    if math.abs(self.curva) < 0.1 then
        if self.curvado ~= nil then
            self:endireitar()
        end
        return
    end
    local pose = vise.anim ~= nil and vise.anim.pose
    if not pose or not pose.is_available() then
        return
    end
    -- so o osso 39: 42, 44 e 46 sao da respiracao, da dor e da sacudida (modulos de saude e de pelo)
    local r, y = math.rad(-self.curva) / 2, math.rad(-self.curva * 0.4) / 2
    local ossos = { [39] = { rot = { x = math.sin(r) * math.cos(y), y = math.cos(r) * math.sin(y),
        z = math.sin(r) * math.sin(y), w = math.cos(r) * math.cos(y) } } }
    local ok, feito, erro = pcall(pose.set_many, h, ossos, { additive = true, weight = 1, ttl = 300 })
    if not ok or feito ~= true then
        self.sem_curva = true
        self.Jogo.log("AVISO: inclinacao na curva recusada pelo VISE (" .. tostring(if ok then erro else feito) .. "); desligada")
        return
    end
    self.curvado = h
end

function Anima:endireitar()
    if self.curvado ~= nil then
        pcall(vise.anim.pose.clear, self.curvado, 39)
    end
    self.curvado, self.curva = nil, 0
end

-- EMPINAR
function Anima:empinar(h)
    if not self.pose_ok or self.empinando ~= nil then
        return false
    end
    local pose = vise.anim ~= nil and vise.anim.pose
    if not pose or not pose.is_available() then
        self.pose_ok = false
        self.Jogo.log("AVISO: servico de pose do VISE indisponivel; empinar desligado")
        return false
    end
    self.empinando = { h = h, t = 0 }
    return true
end

function Anima:cavalo(dt)
    local e = self.empinando
    if e == nil then
        return
    end
    e.t += dt
    if e.t >= SOBE_S + SEGURA_S + DESCE_S or not self.Jogo.valido(e.h) then
        self:soltar_pose()
        return
    end
    local k = Anima.curva_empinar(e.t)
    local ossos = {}
    for osso, graus in COLUNA do
        local meio = math.rad(-graus * k) / 2
        ossos[osso] = { rot = { x = 0, y = 0, z = math.sin(meio), w = math.cos(meio) } }
    end
    -- ttl: se o mod parar no meio, o cavalo volta ao normal sozinho
    local ok, feito, erro = pcall(vise.anim.pose.set_many, e.h, ossos, { additive = true, weight = 1, ttl = 300 })
    if not ok or feito ~= true then
        self.Jogo.log("AVISO: empinar recusado pelo VISE (" .. tostring(if ok then erro else feito) .. "); desligado")
        self.pose_ok = false
        self:soltar_pose()
    end
end

function Anima:soltar_pose()
    local e = self.empinando
    self.empinando = nil
    if e ~= nil then
        pcall(vise.anim.pose.clear, e.h)
    end
end

return Anima
