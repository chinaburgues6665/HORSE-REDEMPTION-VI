--!nonstrict
-- HorseCoatSensors: o que ha em volta do cavalo, lido do proprio jogo: material do chao, agua e clima.
-- Assinaturas: github.com/letilav0/VISE, docs/re-shards e docs/re-deep, build 1.0.2.1.
local Sensores = {}
Sensores.__index = Sensores

-- Quanto cada chao suja por metro andado { patas, barriga, corpo }, teto da sujeira seca e se e lama.
local TIPOS = {
    lama = { 0.022, 0.009, 0.004, teto = 1.0, lama = 1 },
    terra = { 0.0045, 0.0018, 0.0009, teto = 0.75 },
    areia = { 0.0035, 0.0012, 0.0006, teto = 0.6 },
    grama = { 0.0008, 0.0003, 0.0001, teto = 0.25 },
    limpo = { 0, 0, 0, teto = 0 },
}
Sensores.TIPOS = TIPOS

-- Nomes e codigos da lista de materiais do jogo (vi-natives, enums/b930.json, 0xB0E42B2D).
local MATERIAIS = {
    lama = { MUD_HARD = 0xC27E81A2, MUD_SOFT = 0x1FB0F92D, MUD_DEEP = 0x4896000A, MUD_UNDERWATER = 0xC96D9F22,
        MARSH = 0x4E65CD29, MARSH_DEEP = 0xC9B64FB4, GRAVEL_MUDDY = 0x45A42DD2, GRAVEL_MUDDY_DEEP = 0xC5ED7BB9,
        LIQUID_MUD = 0x7AA12D8C, QUICKSAND = 0xC1A8D918, MANURE = 0xCCD8E1EC, TAR_PIT = 0x3822D41B },
    terra = { DIRT_DRY = 0x5248C2C2, DIRT_DRY_DEEP = 0x41F3748B, DIRT_LOOSE = 0x70157162, DIRT_GRASS = 0x97D0429D,
        SAND_DIRT = 0xBA054E0E, STONE_DIRT = 0x8B22730F, GRAVEL_DIRT = 0x979D0ACC, CLAY = 0xC0C80C92,
        CLAY_HARD = 0x540ED63E, ASH = 0x11274622, COAL = 0x932C5BBE },
    areia = { SAND_COMPACT = 0x92218A3F, SAND_DEEP = 0xBFD46E29, SAND_LOOSE = 0xA85AD2B3, SAND_WET = 0xA327505C,
        SAND_WET_DEEP = 0xE1D49BAC, SAND_GRASS = 0x262B261C, SAND_GRAVEL = 0x397FB3DA, SAND_SHELLS = 0x76ED850D,
        GRAVEL = 0x88078BF9, GRAVEL_DEEP = 0x8B54B6A8, GRAVEL_SMALL = 0xDB09B5BA },
    grama = { GRASS = 0x13E612F3, GRASS_SHORT = 0x34449BE5, GRASS_LUSH = 0x6C4D00A0, GRASS_DEAD = 0x8CBBD137,
        GRAVEL_GRASS = 0xA9B4296B, HAY = 0xB5682346, WOODCHIPS = 0xD8BA0AB6, LEAVES = 0x3742FD6F,
        LEAVES_DEAD = 0xE24EC6E6, PINE_NEEDLES = 0xB786CE61, MOSS = 0x989F2E4E },
    limpo = { CONCRETE = 0x62D6B590, TARMAC = 0xA44BB01B, STONE = 0x3EB29E2A, STONE_BOULDER = 0x7D172308,
        BRICK = 0x897D45EE, MARBLE = 0x3683C8C6, PAVING = 0x0BCB6A96, METAL = 0x665FC0E1, WOOD = 0x694647B1,
        PUDDLE = 0xA647D06A, LIQUID_WATER = 0xDBFAC6CB, SANDSTONE = 0xB99E1C78 },
}

-- No jogo (log de 29/12/2026) o codigo e o hash de nomes como terrain_grass_short, terrain_dirt_compact,
-- terrain_mixed_sand_gravel e road_tarmac. Vistos no log: grama, areia, terra, cascalho, pedra e asfalto.
-- Os nomes de lama seguem o mesmo padrao, mas ainda nao apareceram no log.
local BASES = { mud = "lama", marsh = "lama", swamp = "lama", dirt = "terra", soil = "terra", clay = "terra",
    sand = "areia", gravel = "areia", grass = "grama", leaves = "grama", seaweed = "grama", rock = "limpo", stone = "limpo" }
local VARIANTES = { "compact", "loose", "hard", "soft", "deep", "shallow", "wet", "dry", "small", "medium", "large", "short",
    "long", "lush", "dead", "old", "track", "path", "underwater" }
local ORDEM = { "mud", "marsh", "dirt", "soil", "clay", "sand", "gravel", "grass", "rock" } -- em mistura vale o que suja mais

local por_codigo = nil
local function mapa()
    if por_codigo == nil then
        por_codigo = {}
        for tipo, lista in MATERIAIS do
            for nome, codigo in lista do
                por_codigo[codigo] = { tipo, nome }
                por_codigo[vise.joaat(string.lower(nome))] = { tipo, nome }
            end
        end
        local function por(nome, tipo)
            por_codigo[vise.joaat(nome)] = { tipo, nome }
        end
        for base, tipo in BASES do
            por("terrain_" .. base, tipo)
            for _, v in VARIANTES do
                por("terrain_" .. base .. "_" .. v, tipo)
            end
        end
        for i, a in ORDEM do
            for j = i + 1, #ORDEM do
                local b = ORDEM[j]
                por("terrain_mixed_" .. a .. "_" .. b, BASES[a])
                por("terrain_mixed_" .. b .. "_" .. a, BASES[a])
            end
        end
        for _, n in { "road_tarmac", "road_tarmac_old", "road_concrete", "road_concrete_old", "default" } do
            por(n, "limpo")
        end
    end
    return por_codigo
end

local function num(ok, v)
    return if ok and type(v) == "number" and v == v and math.abs(v) ~= math.huge then v else nil
end

function Sensores.novo(cfg, Jogo)
    return setmetatable({ cfg = cfg, Jogo = Jogo, vistos = {}, n_vistos = 0 }, Sensores)
end

function Sensores:zerar()
    self.chao_ha, self.agua_ha, self.clima_ha = 9, 9, 9
    self.tipo, self.material = "limpo", nil
    self.na_agua, self.fundura = false, 0
    self.chuva, self.chovendo, self.abrigo, self.abrigo_ha = 0, false, false, 9
end

local b_hit, b_fim, b_normal, b_mat, b_ent = buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16)

function Sensores:ler_chao(h)
    local Jogo = self.Jogo
    local x, y, z = Jogo.posicao(h)
    if x == nil then
        return
    end
    -- 1 = so o mapa
    local ok, id = Jogo.chamar("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32",
        x, y, z + 0.3, x, y, z - 2.5, 1, h, 7)
    if num(ok, id) == nil or id == 0 then
        return
    end
    buffer.fill(b_hit, 0, 0)
    buffer.fill(b_mat, 0, 0)
    local ok2, estado = Jogo.chamar("SHAPETEST::GET_SHAPE_TEST_RESULT_INCLUDING_MATERIAL", "i32,buf,buf,buf,buf,buf->u32",
        id, b_hit, b_fim, b_normal, b_mat, b_ent)
    if not ok2 or estado ~= 2 or buffer.readu8(b_hit, 0) == 0 then
        self.tipo, self.material = "limpo", nil -- no ar ou fundo demais
        return
    end
    local codigo = buffer.readu32(b_mat, 0)
    local achado = mapa()[codigo]
    self.tipo = if achado then achado[1] else "limpo"
    if codigo ~= self.material then
        self.material = codigo
        if not self.vistos[codigo] and self.n_vistos < 60 then
            self.vistos[codigo] = true
            self.n_vistos += 1
            Jogo.log(string.format("chao novo: 0x%08X = %s", codigo, if achado then achado[2] .. " (" .. achado[1] .. ")" else "DESCONHECIDO"))
        end
    end
end

local b_agua = buffer.create(16)
function Sensores:ler_agua(h)
    local Jogo = self.Jogo
    local antes = self.na_agua
    self.na_agua = Jogo.sim("ENTITY::IS_ENTITY_IN_WATER", "h->b", h)
    if antes ~= self.na_agua then
        Jogo.log(if self.na_agua then "entrou na agua" else "saiu da agua")
    end
    self.fundura = 0
    if not self.na_agua then
        return
    end
    if Jogo.sim("PED::IS_PED_SWIMMING", "h->b", h) then
        self.fundura = 2
        return
    end
    local x, y, z = Jogo.posicao(h)
    if x ~= nil then
        buffer.fill(b_agua, 0, 0)
        local chao = Jogo.chao(x, y, z + 0.5)
        if chao ~= nil and Jogo.sim("WATER::GET_WATER_HEIGHT", "v3,buf->b", x, y, z, b_agua) then
            local f = buffer.readf32(b_agua, 0) - chao
            if f == f and f > 0 and f < 50 then
                self.fundura = math.min(f, 2)
                return
            end
        end
    end
    -- sem a altura da agua (poca, piscina): usa a parte do corpo coberta
    local s = num(Jogo.chamar("ENTITY::GET_ENTITY_SUBMERGED_LEVEL", "h->f32", h))
    self.fundura = if s then math.clamp(s, 0, 1) * 1.8 else 0.2
end

function Sensores:ler_clima(h)
    local Jogo = self.Jogo
    self.chuva = math.clamp(num(Jogo.chamar("MISC::GET_RAIN_LEVEL", "->f32")) or 0, 0, 1)
    local antes = self.chovendo
    -- dois limites, para um chuvisco no limite nao ligar e desligar sem parar
    self.chovendo = self.chuva > (if antes then 0.04 else 0.08)
    if antes ~= self.chovendo then
        Jogo.log(string.format("chuva %s (nivel do jogo %.2f)", if self.chovendo then "comecou" else "acabou", self.chuva))
    end
    if not self.chovendo then
        self.abrigo, self.abrigo_ha = false, 9
        return
    end
    self.abrigo_ha += 1
    if self.abrigo_ha >= 4 then
        self.abrigo_ha = 0
        local dentro = num(Jogo.chamar("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", h)) or 0
        self.abrigo = dentro ~= 0 and Jogo.sim("INTERIOR::IS_VALID_INTERIOR", "i32->b", dentro)
        if not self.abrigo then
            local x, y, z = Jogo.posicao(h)
            self.abrigo = x ~= nil and Jogo.raio(x, y, z + 1.6, x, y, z + 14, h, 1 + 16) ~= nil
        end
    end
end

function Sensores:tick(h, dt, ms)
    self.chao_ha += dt
    self.agua_ha += dt
    self.clima_ha += dt
    if self.chao_ha >= (if ms > 0.3 then 0.25 else 1.5) then
        self.chao_ha = 0
        self:ler_chao(h)
    end
    if self.agua_ha >= 0.25 then
        self.agua_ha = 0
        self:ler_agua(h)
    end
    if self.clima_ha >= 0.5 then
        self.clima_ha = 0
        self:ler_clima(h)
    end
end

return Sensores
