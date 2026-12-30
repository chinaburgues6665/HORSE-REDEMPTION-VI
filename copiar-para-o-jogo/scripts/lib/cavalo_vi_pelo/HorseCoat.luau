--!nonstrict
-- CAVALO VI PELO 0.3.0: sujeira, agua e secagem para o Cavalo VI, que carrega este modulo sozinho.
-- Entrada: pelo:tick(h, dt, { montado, p, ms, vel, marcha, acelerado }) uma vez por quadro.
-- Saida: { HorseWetness 0..100, umidade (o mesmo, de 0 a 1), sujeira 0..1, sacudindo }. Nunca da ordem de movimento ao cavalo.
-- Licenca: GPL-3.0-or-later.
local VERSAO = "0.3.0"

local Config = require("cavalo_vi_pelo/HorseCoatConfiguration")
local Sensores = require("cavalo_vi_pelo/HorseCoatSensors")
local Umidade = require("cavalo_vi_pelo/HorseWetness")
local Visual = require("cavalo_vi_pelo/HorseCoatVisual")
local Guarda = require("cavalo_vi_pelo/HorseCoatStore")

local Pelo = {}
Pelo.__index = Pelo

local ZONAS = { "patas", "barriga", "corpo" }
local PESO = { patas = 0.3, barriga = 0.25, corpo = 0.45 }
-- fundura da agua (m) em que cada parte comeca a molhar e fica toda coberta
local FUNDURA = { patas = { 0.02, 0.6 }, barriga = { 0.65, 1.1 }, corpo = { 1.0, 1.5 } }
local SACUDIR_S = 1.6
local OSSOS = { 39, 42, 44, 46 } -- coluna do cavalo, de tras para a frente

function Pelo.novo(_, JogoBase)
    local cfg, avisos = Config.conferir(Config.padrao)
    local Jogo = setmetatable({ log = function(t) vise.log("cavalo_pelo: " .. t) end }, { __index = JogoBase })
    for _, a in avisos do
        Jogo.log("CONFIGURACAO " .. a)
    end
    local self = setmetatable({ cfg = cfg, Jogo = Jogo, h = nil, sacudiu_ha = math.huge }, Pelo)
    self.sensores, self.visual, self.guarda = Sensores.novo(cfg, Jogo), Visual.novo(cfg, Jogo), Guarda.novo(cfg, Jogo)
    self.umidade = Umidade.novo(cfg, Jogo)
    Jogo.log("versao " .. VERSAO .. " carregada")
    return self
end

local function media(z)
    local s = 0
    for nome, k in PESO do
        s += z[nome] * k
    end
    return s
end

function Pelo:trocar(h)
    local antigo = self.h
    self:parar_sacudida()
    if antigo ~= nil and self.Jogo.valido(antigo) and not self.Jogo.vivo(antigo) then
        self.guarda:morreu(antigo)
    elseif antigo ~= nil and self.Jogo.existe(antigo) then
        self.umidade:apagar(antigo) -- outro cavalo assumiu: o anterior nao fica molhado sem ninguem para secar
        self.r.umidade = 0
    end
    self.h, self.seco_ha = h, 0
    self.r = self.guarda:do_cavalo(h)
    self.umidade:trocar(self.r.umidade)
    self.sensores:zerar()
    self.visual:zerar()
end

function Pelo:sujar(dt, ms)
    local s, r = self.sensores, self.r
    if ms < 0.3 or s.fundura > 0.5 then
        return
    end
    local tipo = s.tipo
    local k = 1
    if tipo == "terra" and s.chuva > 0.2 and not s.abrigo then
        tipo, k = "lama", 0.6 -- terra na chuva vira lama
    end
    local t = Sensores.TIPOS[tipo]
    local metros = math.min(ms, 20) * dt * k * self.cfg.sujar
    local alto = math.clamp((ms - 1.5) / 5, 0.15, 1.5) -- quanto mais rapido, mais alto o respingo chega
    for i, z in ZONAS do
        if r.sujeira[z] < t.teto then
            r.sujeira[z] = math.min(t.teto, r.sujeira[z] + t[i] * metros * (if i == 1 then 1 else alto))
        end
    end
    if t.lama then
        r.lama = math.min(1, r.lama + t[1] * metros)
    end
end

-- So a agua limpa: rapido dentro dela (o que estiver coberto), devagar na chuva.
function Pelo:enxaguar(dt)
    local s, r = self.sensores, self.r
    local chove = s.chovendo and not s.abrigo
    for i, z in ZONAS do
        local f = FUNDURA[z]
        local coberta = if s.na_agua then math.clamp((s.fundura - f[1]) / (f[2] - f[1]), 0, 1) else 0
        local lava = if coberta > 0.3 then dt / 25 * coberta elseif chove then dt / 400 * s.chuva else 0
        if lava > 0 then
            r.sujeira[z] = math.max(0, r.sujeira[z] - lava)
            if i == 1 then
                r.lama = math.max(0, r.lama - lava)
            end
        end
    end
end

-- SACUDIR
function Pelo:parar_sacudida()
    if self.sacode ~= nil then
        self.sacode = nil
        if self.h ~= nil then
            for _, osso in OSSOS do
                pcall(vise.anim.pose.clear, self.h, osso)
            end
        end
    end
end

function Pelo:sacudir(dt, s)
    self.sacudiu_ha += dt
    self.seco_ha = if self.umidade.fonte ~= nil then 0 else self.seco_ha + dt
    if self.sacode == nil then
        if self.cfg.sacudir and not self.sem_pose and not s.montado and s.ms < 0.4 and self.seco_ha > 1
            and self.umidade.HorseWetness > 45 and self.sacudiu_ha > self.cfg.sacudir_espera_s then
            self.sacode, self.sacudiu_ha = 0, 0
        else
            return
        end
    end
    self.sacode += dt
    if self.sacode >= SACUDIR_S or s.montado or s.ms > 1.2 then
        self:parar_sacudida()
        return
    end
    local k = math.sin(self.sacode / SACUDIR_S * math.pi)
    local ossos = {}
    for i, osso in OSSOS do -- a onda corre pelo corpo
        local a = math.rad((4 + 2 * i) * k * math.sin(self.sacode * 2 * math.pi * 5 + i * 0.9)) / 2
        ossos[osso] = { rot = { x = math.sin(a), y = 0, z = 0, w = math.cos(a) } }
    end
    local ok, feito, erro = pcall(vise.anim.pose.set_many, self.h, ossos, { additive = true, weight = 1, ttl = 300 })
    if not ok or feito ~= true then
        self.sem_pose = true
        self.Jogo.log("AVISO: sacudir desligado: " .. tostring(if ok then erro else feito))
        self:parar_sacudida()
    end
end

function Pelo:tick(h, dt, s)
    if h ~= self.h then
        self:trocar(h)
    end
    s = { montado = s.montado == true, p = s.p, ms = s.ms or 0 }
    self.sensores:tick(h, dt, s.ms)
    local r = self.r
    self:sujar(dt, s.ms)
    self:enxaguar(dt)
    local u, l = self.umidade, self.sensores
    u:calcular(dt, { chuva = l.chuva, chovendo = l.chovendo, abrigo = l.abrigo, na_agua = l.na_agua, fundura = l.fundura })
    r.umidade = u.HorseWetness
    if self.cfg.visual_molhado then
        u:mostrar(h, dt)
    end
    self:sacudir(dt, s)
    self.visual:tick(h, dt, math.max(media(r.sujeira), r.sujeira.patas * 0.5), r.lama)
    self.guarda:tick(dt, r)
    if self.cfg.log_detalhado then
        self.log_ha = (self.log_ha or 0) + dt
        if self.log_ha >= 3 then
            self.log_ha = 0
            self.Jogo.log(string.format("chao %s agua %.2fm chuva %.2f | sujeira %.2f/%.2f/%.2f lama %.2f | umidade %.0f",
                l.tipo, l.fundura, l.chuva, r.sujeira.patas, r.sujeira.barriga, r.sujeira.corpo, r.lama, u.HorseWetness))
        end
    end
    return { HorseWetness = u.HorseWetness, umidade = u.HorseWetness / 100, sujeira = media(r.sujeira), sacudindo = self.sacode ~= nil }
end

function Pelo:desligar()
    self:parar_sacudida()
    self.guarda:salvar()
    if self.h ~= nil and self.Jogo.existe(self.h) then
        self.umidade:apagar(self.h)
        self.visual:limpar_tudo(self.h)
    end
end

return Pelo
