--!nonstrict
-- HorseVitalsConfiguration: ajustes de saude e folego. ESTE E O ARQUIVO PARA EDITAR.
-- Valor invalido volta sozinho para o padrao e aparece um aviso no vise.log.
-- Licenca: GPL-3.0-or-later.
local Config = {}

Config.padrao = {
    -- SAUDE (de 0 a 100)
    pode_morrer = true, -- false: as batidas e quedas DESTE mod param em 5; tiros seguem a regra do jogo
    batida_livre_ms = 5.0, -- perder menos velocidade que isto numa batida (m/s) nao machuca
    batida_por_ms = 3.0, -- pontos de dano por m/s acima disso
    batida_maxima = 30, -- o maximo que uma batida tira
    queda_livre_m = 3.0, -- cair menos que isto nao machuca
    queda_por_m = 9.0, -- pontos por metro acima disso
    arranhao = 2.0, -- perda menor que isto, sem ser tiro nem explosao, e devolvida
    descanso_espera_s = 0, -- sem dano por este tempo, comeca a se recuperar
    descanso_cura_s = 5, -- parado, montado ou nao: segundos para ir de 0 a 100
    limpar_sangue = true, -- com a saude de volta a 100, limpa o sangue do pelo

    -- FOLEGO
    folego_infinito = true, -- true: nunca gasta e os tempos abaixo nao valem; false: gasta e recupera
    -- segundos para gastar tudo em cada andadura
    passo_s = 900,
    trote_s = 240,
    canter_s = 120,
    galope_s = 75,
    acelerado_s = 25,
    -- e para recuperar tudo
    parado_s = 4,
    solto_s = 4, -- parado e sem ninguem montado
    passo_recupera_s = 10, -- no passo, com pouco folego
    cansado_em = 0.30, -- abaixo disto: sem galope acelerado e no maximo canter
    volta_em = 0.25, -- depois de zerar, so sai do passo com este folego
    reduz_s = 1.5, -- ao zerar, perde uma andadura a cada tantos segundos

    -- REACOES DO CORPO
    dor = true,
    respiracao = true,

    -- BARRAS NA TELA
    barras = true,
    barras_x = 0.985, -- borda direita das barras (0 esquerda, 1 direita da tela)
    barras_y = 0.90, -- 0 topo, 1 base
    barras_tamanho = 1.0,
    barras_perto_m = 8, -- a pe, aparecem com o cavalo ate esta distancia

    mensagens = true,
    log_detalhado = false,
}

local LIMITES = {
    batida_livre_ms = { 2, 15 }, batida_por_ms = { 0, 20 }, batida_maxima = { 0, 100 }, queda_livre_m = { 1, 20 },
    queda_por_m = { 0, 50 }, arranhao = { 0, 10 }, descanso_espera_s = { 0, 300 }, descanso_cura_s = { 1, 7200 },
    passo_s = { 30, 86400 }, trote_s = { 20, 86400 }, canter_s = { 15, 86400 }, galope_s = { 10, 86400 },
    acelerado_s = { 3, 86400 }, parado_s = { 1, 3600 }, solto_s = { 1, 3600 }, passo_recupera_s = { 1, 7200 },
    cansado_em = { 0.05, 0.9 }, volta_em = { 0.05, 0.9 }, reduz_s = { 0.2, 10 }, barras_x = { 0.1, 1 }, barras_y = { 0.05, 1 },
    barras_tamanho = { 0.5, 3 }, barras_perto_m = { 0, 50 },
}

function Config.conferir(dados)
    local pronto, avisos = {}, {}
    for nome, padrao in Config.padrao do
        local v, limite = dados[nome], LIMITES[nome]
        if v == nil then
            v = padrao
        elseif type(v) ~= type(padrao) then
            table.insert(avisos, nome .. ": tipo errado, usando " .. tostring(padrao))
            v = padrao
        elseif limite ~= nil and not (v >= limite[1] and v <= limite[2]) then
            table.insert(avisos, string.format("%s: fora de %g a %g, usando %s", nome, limite[1], limite[2], tostring(padrao)))
            v = padrao
        end
        pronto[nome] = v
    end
    return pronto, avisos
end

return Config
