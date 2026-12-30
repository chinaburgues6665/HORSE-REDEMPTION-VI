--!nonstrict
-- HorseCoatConfiguration: todos os ajustes de sujeira e agua. ESTE E O ARQUIVO PARA EDITAR.
-- Valor invalido volta ao padrao e gera um aviso no vise.log. Licenca: GPL-3.0-or-later.
local Config = {}

Config.padrao = {
    -- SUJEIRA
    sujar = 1.0, -- multiplicador geral (0 = nunca suja)
    -- AGUA E SECAGEM (umidade de 0 a 100)
    secar_s = 8, -- segundos exatos para secar, contados do fim da chuva ou da saida da agua
    molhar_agua_s = 3, -- segundos na agua ate 100
    molhar_chuva_s = 30, -- segundos de chuva forte ate 100
    sacudir = true,
    sacudir_espera_s = 45,

    -- VISUAL
    visual_molhado = true,
    visual_sujeira = true,
    -- Pacotes de marcas do proprio jogo. Vistos em pessoas; em cavalo, so o teste no jogo diz.
    pacote_poeira = 0x4FD8E7BF,
    pacote_lama = 0xBD2F3424,

    salvar = true,
    log_detalhado = false,
}

local LIMITES = {
    sujar = { 0, 10 },
    molhar_agua_s = { 0.5, 60 }, molhar_chuva_s = { 1, 1200 }, secar_s = { 1, 600 }, sacudir_espera_s = { 5, 600 },
    pacote_poeira = { 0, 0xFFFFFFFF }, pacote_lama = { 0, 0xFFFFFFFF },
}

function Config.conferir(bruto)
    local cfg, avisos = {}, {}
    for nome, padrao in Config.padrao do
        local v = bruto[nome]
        local l = LIMITES[nome]
        if type(v) ~= type(padrao) or (l and not (v >= l[1] and v <= l[2])) then
            table.insert(avisos, nome .. ": valor invalido, usando o padrao")
            v = padrao
            if type(v) == "number" and l then
                v = math.clamp(v, l[1], l[2])
            end
        end
        cfg[nome] = v
    end
    return cfg, avisos
end

return Config
