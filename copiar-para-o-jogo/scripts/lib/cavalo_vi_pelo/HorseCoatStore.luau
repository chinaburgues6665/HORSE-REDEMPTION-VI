--!nonstrict
-- HorseCoatStore: guarda sujeira e umidade de cada cavalo em vise.storage (chave "pelo").
-- O jogo nao da identidade fixa aos cavalos: o codigo de cada um muda ao reabrir. Na mesma sessao cada cavalo tem
-- o seu registro; ao reabrir, o primeiro cavalo chamado recebe o registro do ultimo usado.
local Guarda = {}
Guarda.__index = Guarda
local MAXIMO = 8

local function hex(h)
    local s = ""
    for i = 1, #h do
        s ..= string.format("%02x", string.byte(h, i))
    end
    return s
end

local function nivel(v)
    return if type(v) == "number" and v == v then math.clamp(v, 0, 1) else 0
end

local function limpo(r)
    r = if type(r) == "table" then r else {}
    local saida = { id = if type(r.id) == "string" then r.id else "", lama = nivel(r.lama), umidade = 0 }
    if type(r.umidade) == "number" and r.umidade == r.umidade then
        saida.umidade = math.clamp(r.umidade, 0, 100)
    end
    local z = if type(r.sujeira) == "table" then r.sujeira else {}
    saida.sujeira = { patas = nivel(z.patas), barriga = nivel(z.barriga), corpo = nivel(z.corpo) }
    return saida
end

function Guarda.novo(cfg, Jogo)
    local self = setmetatable({ cfg = cfg, Jogo = Jogo, cavalos = {}, usou = false, ha = 0 }, Guarda)
    if cfg.salvar and vise.storage ~= nil then
        local ok, v = pcall(vise.storage.get, "pelo")
        if ok and type(v) == "table" and v.versao == 1 and type(v.cavalos) == "table" then
            for _, r in v.cavalos do
                if #self.cavalos < MAXIMO then
                    table.insert(self.cavalos, limpo(r))
                end
            end
        end
    end
    return self
end

-- O registro do cavalo; o mais recente fica em primeiro.
function Guarda:do_cavalo(h)
    local id, achado = hex(h), nil
    for i, r in self.cavalos do
        if r.id == id then
            achado = i
            break
        end
    end
    if achado == nil and not self.usou and #self.cavalos > 0 then
        achado = 1
        self.cavalos[1].umidade = 0 -- jogo reaberto: comeca seco
    end
    self.usou = true
    local r = if achado then table.remove(self.cavalos, achado) else limpo(nil)
    r.id = id
    table.insert(self.cavalos, 1, r)
    while #self.cavalos > MAXIMO do
        table.remove(self.cavalos)
    end
    return r
end

function Guarda:morreu(h)
    local id = hex(h)
    for i, r in self.cavalos do
        if r.id == id then
            table.remove(self.cavalos, i)
            self:salvar()
            return
        end
    end
end

local function soma(r)
    local s = r.sujeira
    return r.umidade / 50 + 10 * (s.patas + s.barriga + s.corpo) + 100 * r.lama
end

function Guarda:salvar()
    if not self.cfg.salvar or vise.storage == nil then
        return
    end
    local ok, feito = pcall(vise.storage.set, "pelo", { versao = 1, cavalos = self.cavalos })
    if (not ok or feito == false) and not self.falhou then
        self.falhou = true
        self.Jogo.log("AVISO: nao deu para salvar o pelo: " .. tostring(feito))
    end
end

function Guarda:tick(dt, r)
    self.ha += dt
    if self.ha >= 10 then
        self.ha = 0
        local s = soma(r)
        if self.antes == nil or math.abs(s - self.antes) > 0.05 then
            self.antes = s
            self:salvar()
        end
    end
end

return Guarda
