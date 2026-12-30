--!nonstrict
-- HorseController: le teclado, mouse e controle e transforma em INTENCAO.
-- Como no RDR2, o jogador escolhe a andadura; quem anda e o cavalo.
local Controle = {}
Controle.__index = Controle

-- Acoes do proprio jogo (joaat dos nomes INPUT_*), confirmadas em jogo pelo Ofhorse.
local ENTRAR = 0xCEFD9220
local MOVER_LADO, MOVER_FRENTE = 0x4D8FB4C1, 0xFDA83190 -- frente e negativo

local TOQUE_S = 0.8 -- segurando o acelerador, sobe uma andadura a cada tanto
local FREIO_S = 0.35 -- segurando o freio, desce uma andadura a cada tanto
local RECUO_S = 0.5 -- parado com o freio, tempo ate comecar a recuar
local MORTA = 0.18 -- empurrao minimo do analogico

function Controle.novo(cfg, Jogo)
    return setmetatable({
        cfg = cfg, Jogo = Jogo, antes = {}, marcha = 0, acelera_em = 0, freia_em = 0, parado_em = 0, freando = false,
    }, Controle)
end

local function tecla(nome)
    local ok, r = pcall(vise.input.is_down, nome)
    return ok and r == true
end

-- "LB+DPAD_UP": todos os botoes ao mesmo tempo
local function botao(combo)
    if combo == "" then
        return false
    end
    for _, nome in string.split(combo, "+") do
        local ok, r = pcall(vise.input.pad_is_down, nome)
        if not ok or r ~= true then
            return false
        end
    end
    return true
end

local function eixo(nome)
    local ok, r = pcall(vise.input.pad_axis, nome)
    return if ok and type(r) == "number" and r == r then r else 0
end

function Controle:borda(nome, agora)
    local antes = self.antes[nome] == true
    self.antes[nome] = agora
    return agora and not antes
end

function Controle:ler()
    local cfg, Jogo = self.cfg, self.Jogo
    local ok1, lado = Jogo.chamar("PAD::GET_CONTROL_NORMAL", "i32,u32->f32", 0, MOVER_LADO)
    local ok2, frente = Jogo.chamar("PAD::GET_CONTROL_NORMAL", "i32,u32->f32", 0, MOVER_FRENTE)
    local x = if ok1 and type(lado) == "number" then lado else 0
    local y = if ok2 and type(frente) == "number" then -frente else 0
    local px, py = eixo("LX"), eixo("LY")
    if math.abs(px) > math.abs(x) then x = px end
    if math.abs(py) > math.abs(y) then y = py end
    if tecla("W") then y = 1 end
    if tecla("S") then y = -1 end
    if tecla("A") then x = -1 end
    if tecla("D") then x = 1 end

    local acelerar = tecla(cfg.tecla_acelerar) or botao(cfg.botao_acelerar)
    local frear = tecla(cfg.tecla_frear) or botao(cfg.botao_frear)
    local pular = tecla(cfg.tecla_empinar) or botao(cfg.botao_empinar)
    local alt = tecla("ALT") -- ALT + letra e de outros mods
    return {
        x = x, y = y,
        empurrao = math.min(1, math.sqrt(x * x + y * y)),
        acelerar = acelerar,
        acelerar_toque = self:borda("acelerar", acelerar),
        frear = frear,
        empinar = self:borda("empinar", frear and pular),
        montar = self:borda("montar", Jogo.sim("PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, ENTRAR)),
        chamar = self:borda("chamar", (tecla(cfg.tecla_chamar) and not alt) or botao(cfg.botao_chamar)),
        seguir = self:borda("seguir", (tecla(cfg.tecla_seguir) and not alt) or botao(cfg.botao_seguir)),
        camera = self:borda("camera", tecla(cfg.tecla_camera) or botao(cfg.botao_camera)),
    }
end

function Controle:zerar()
    self.marcha, self.acelera_em, self.freia_em, self.parado_em, self.freando = 0, 0, 0, 0, false
end

-- Andadura pedida: 0 parado, 1 passo, 2 trote, 3 canter, 4 galope. Segundo valor: recuar.
function Controle:andadura(e, dt, parado)
    if e.frear then
        self.acelera_em = 0
        if not self.freando then
            self.freando, self.freia_em = true, 0
            self.marcha = math.max(0, self.marcha - 1)
        else
            self.freia_em += dt
            if self.freia_em >= FREIO_S then
                self.freia_em = 0
                self.marcha = math.max(0, self.marcha - 1)
            end
        end
        self.parado_em = if parado then self.parado_em + dt else 0
        return self.marcha, self.parado_em >= RECUO_S
    end
    self.freando, self.freia_em, self.parado_em = false, 0, 0
    if e.empurrao < MORTA then
        self.marcha, self.acelera_em = 0, 0
        return 0, false
    end
    if self.marcha == 0 then
        self.marcha = 1
    end
    if e.acelerar_toque then
        self.marcha = math.min(4, self.marcha + 1)
        self.acelera_em = 0
    elseif e.acelerar then
        self.acelera_em += dt
        if self.acelera_em >= TOQUE_S then
            self.acelera_em = 0
            self.marcha = math.min(4, self.marcha + 1)
        end
    else
        self.acelera_em = 0
    end
    return self.marcha, false
end

-- O caminho travou ou o cavalo cansou: a andadura cai junto.
function Controle:limitar(marcha)
    self.marcha = math.min(self.marcha, marcha)
end

Controle.MORTA = MORTA
return Controle
