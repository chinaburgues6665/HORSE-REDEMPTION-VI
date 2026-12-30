--!nonstrict
-- CAVALO VI SAUDE 0.1.3: saude e folego para o Cavalo VI (0.4.1 ou mais novo), que carrega este modulo sozinho.
-- Entrada: vital:tick(h, dt, { montado, vel, marcha, acelerado, ms, p, umidade, sacudindo }) uma vez por quadro.
-- umidade (0..1) e sacudindo sao opcionais e vem do modulo de sujeira e agua.
-- Saida: { folego 0..1, teto 0..4, pode_acelerar, vida 0..100 }. Nunca da ordem de movimento.
-- Licenca: GPL-3.0-or-later.
local VERSAO = "0.1.3"

local Config = require("cavalo_vi_saude/HorseVitalsConfiguration")
local Saude = require("cavalo_vi_saude/HorseHealth")
local Folego = require("cavalo_vi_saude/HorseStamina")
local Reacoes = require("cavalo_vi_saude/HorseReactions")
local Hud = require("cavalo_vi_saude/HorseHud")

local Vital = {}
Vital.__index = Vital

function Vital.novo(_, JogoBase)
    local cfg, avisos = Config.conferir(Config.padrao)
    -- mesmas funcoes do Cavalo VI, com o log identificado
    local Jogo = setmetatable({ log = function(t) vise.log("cavalo_saude: " .. t) end }, { __index = JogoBase })
    for _, a in avisos do
        Jogo.log("CONFIGURACAO " .. a)
    end
    local self = setmetatable({ cfg = cfg, Jogo = Jogo, h = nil, erros = {}, desligada = {}, relogio = 0 }, Vital)
    self.saude = Saude.novo(cfg, Jogo)
    self.folego = Folego.novo(cfg)
    self.reacoes = Reacoes.novo(cfg, Jogo)
    self.hud = Hud.novo(cfg, vise.time.clock)
    vise.on_unload(function()
        pcall(self.largar, self)
    end)
    Jogo.log("versao " .. VERSAO .. " carregada")
    return self
end

-- Um erro numa parte e registrado e, na terceira vez, so aquela parte se desliga.
function Vital:protegido(parte, f, ...)
    if self.desligada[parte] then
        return nil
    end
    local ok, r = pcall(f, ...)
    if ok then
        return r
    end
    self.erros[parte] = (self.erros[parte] or 0) + 1
    self.Jogo.log(string.format("ERRO em %s (%d de 3): %s", parte, self.erros[parte], tostring(r)))
    if self.erros[parte] >= 3 then
        self.desligada[parte] = true
        self.Jogo.log("parte desligada: " .. parte)
    end
    return nil
end

function Vital:avisar(texto)
    self.Jogo.log(texto)
    if self.cfg.mensagens and vise.subtitle ~= nil then
        pcall(vise.subtitle.show, texto, 2500)
    end
end

function Vital:largar()
    local h = self.h
    self.h, self.hud.ver = nil, false
    if h ~= nil and self.Jogo.existe(h) then
        self.reacoes:largar(h)
        self.saude:largar(h)
    end
end

function Vital:trocar(h)
    self:largar()
    self.h, self.avisou_ferido = h, false
    self.saude:trocar(h)
    self.folego:trocar()
    self.reacoes:trocar()
end

function Vital:tick(h, dt, s)
    if h ~= self.h then
        self:trocar(h)
    end
    local cfg, Jogo = self.cfg, self.Jogo
    s = { montado = s.montado == true, vel = s.vel or 0, ms = s.ms or 0, acelerado = s.acelerado == true, p = s.p,
        umidade = s.umidade, sacudindo = s.sacudindo == true }
    local evento = self:protegido("saude", self.saude.tick, self.saude, h, dt, s)
    local vida = self.saude.valor or 100
    local molhado = if type(s.umidade) == "number" then math.clamp(s.umidade, 0, 1) else 0
    local esgotado = self.folego.esgotado
    self.folego:tick(dt, s, vida, molhado)
    if self.folego.esgotado and not esgotado and s.montado then
        self:avisar("O cavalo está exausto. Deixe ele recuperar o fôlego")
    end

    if vida > 0 then
        if evento ~= nil then
            self.reacoes:machucou(evento.dano)
        end
        if vida < 25 and not self.avisou_ferido then
            self.avisou_ferido = true
            self:avisar("O cavalo está muito ferido. Desça e deixe ele descansar")
        elseif vida > 40 then
            self.avisou_ferido = false
        end
        self:protegido("reacoes", self.reacoes.tick, self.reacoes, h, dt, s, self.folego:cansaco())
    else
        self.reacoes:largar(h)
    end

    local hud = self.hud
    hud.ver = s.montado or (s.p ~= nil and Jogo.distancia(h, s.p) <= cfg.barras_perto_m)
    hud.em, hud.saude, hud.folego = vise.time.clock(), vida, self.folego.valor
    hud.esgotado = self.folego.esgotado

    self.relogio += dt
    if cfg.log_detalhado and self.relogio >= 5 then
        self.relogio = 0
        Jogo.log(string.format("saude %.0f folego %.2f teto %d umidade %.2f", vida, self.folego.valor, self.folego.teto, molhado))
    end
    return { folego = self.folego.valor, teto = self.folego.teto, pode_acelerar = self.folego:pode_acelerar(vida), vida = vida }
end

return Vital
