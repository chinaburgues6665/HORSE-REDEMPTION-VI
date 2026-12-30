--!nonstrict
-- HorseConfiguration: todos os ajustes do mod. ESTE E O ARQUIVO PARA EDITAR.
-- Valor invalido volta sozinho para o padrao e aparece um aviso no vise.log.
-- Licenca: GPL-3.0-or-later (ver LICENSE).
local Config = {}

Config.padrao = {
    -- TECLAS (nomes do VISE). No controle, "LB+DPAD_UP" = segurar LB e apertar para cima.
    tecla_chamar = "H", -- traz o cavalo para perto; ele fica parado ate a proxima chamada
    botao_chamar = "LB+DPAD_UP",
    tecla_seguir = "J", -- liga e desliga o acompanhar a pe
    botao_seguir = "LB+DPAD_DOWN",
    tecla_acelerar = "SHIFT", -- cada toque sobe uma andadura; segurar continua subindo
    botao_acelerar = "A",
    tecla_frear = "CTRL", -- segurar reduz; parado, segurar recua
    botao_frear = "RB",
    tecla_empinar = "SPACE", -- junto com o freio, com o cavalo parado
    botao_empinar = "X",
    -- Montar e desmontar usam o "entrar" do proprio jogo: F no teclado, Y / Triangulo no controle.

    -- VELOCIDADE. Escala do jogo: 1 passo, 2 trote, 3 galope (nao e m/s).
    passo = 1.0,
    trote = 2.0,
    canter = 2.5,
    galope = 3.0,
    galope_acelerado = 1.15, -- multiplicador do ritmo no galope com o acelerador segurado (1 = desligado)
    aceleracao = 0.7, -- quanto a escala sobe por segundo
    desaceleracao = 1.1,
    freada = 2.2,
    recuo_ms = 0.9, -- metros por segundo

    -- CURVAS (graus por segundo)
    giro_passo = 120,
    giro_galope = 45,

    inclina_curva = 3, -- graus que o corpo do cavalo deita para dentro da curva no galope (0 = desligado)

    -- FOLEGO (sem o modulo de saude; com ele, vale a configuracao dele)
    folego_infinito = true, -- true: o galope acelerado nunca cansa; false: vale o que esta abaixo
    -- segundos de galope acelerado ate cansar, e para recuperar tudo
    folego_s = 25,
    recupera_s = 40,

    -- TERRENO E OBSTACULOS
    ajuda = "parcial", -- "manual" (nenhuma), "parcial" (freia e desvia pouco), "total" (desvia mais)
    queda_maxima_m = 2.0, -- beirada mais alta que isto: o cavalo para
    subida_lenta_graus = 22, -- acima disto, no maximo trote
    subida_maxima_graus = 40, -- acima disto, nao sobe

    -- COMPORTAMENTO
    distancia_montar_m = 5.0,
    chamar_intervalo_s = 1.5, -- espera minima entre duas chamadas
    distancia_adotar_m = 60, -- sem cavalo proprio, a chamada pega um que ja exista ate esta distancia
    tamanho_minimo = 1.04, -- porte ao chamar um cavalo novo: 0.92 aceita qualquer um, 1.07 e o maior que o jogo faz
    assusta = true, -- explosao perto ou ferimento deixam o cavalo agitado

    -- CAMERA
    camera = true, -- false usa a camera normal do jogo
    tecla_camera = "O", -- troca: perto, media, longe, primeira pessoa
    botao_camera = "BACK",
    camera_visao = "media", -- a que vale ao abrir o jogo: "perto", "media", "longe" ou "primeira"
    camera_perto_m = 3.0,
    camera_media_m = 4.5,
    camera_longe_m = 7.0,
    camera_primeira_fov = 60,
    camera_galope_fov = 4, -- graus a mais de campo de visao no galope

    -- ARMAS MONTADO. O mod nao tem mais nenhuma animacao propria de sacar, mirar ou atirar.
    armas_montado = "jogo", -- "jogo": o GTA VI faz o que faria sozinho; "bloqueadas": sem arma na sela

    -- PARTES DO MOD
    arreios = true, -- sela, cabresto e redeas
    maos_vivas = true, -- mede o corpo ao montar, fecha os punhos na redea e segue o cavalo
    empinar = false, -- desligado: fora do escopo (experimental)
    recuar = false, -- desligado: fora do escopo (experimental)
    mensagens = true, -- avisos curtos na tela
    log_detalhado = false,
}

-- minimo e maximo aceitos
local LIMITES = {
    passo = { 0.5, 1.5 }, trote = { 1.5, 2.3 }, canter = { 2.0, 2.9 }, galope = { 2.4, 3.0 },
    galope_acelerado = { 1.0, 1.3 }, inclina_curva = { 0, 6 }, aceleracao = { 0.2, 4 }, desaceleracao = { 0.3, 6 }, freada = { 0.5, 8 },
    recuo_ms = { 0.3, 1.8 }, giro_passo = { 30, 240 }, giro_galope = { 15, 120 }, folego_s = { 3, 600 },
    recupera_s = { 3, 600 }, queda_maxima_m = { 0.8, 10 }, subida_lenta_graus = { 5, 60 },
    subida_maxima_graus = { 15, 80 }, distancia_montar_m = { 1.5, 6 }, distancia_adotar_m = { 0, 150 }, tamanho_minimo = { 0.92, 1.07 },
    chamar_intervalo_s = { 0.5, 10 }, camera_perto_m = { 1.5, 6 }, camera_media_m = { 2, 9 }, camera_longe_m = { 3, 15 }, camera_primeira_fov = { 40, 90 }, camera_galope_fov = { 0, 15 },
}

-- Confere uma tabela de ajustes. Devolve a tabela pronta e a lista de avisos.
function Config.conferir(dados)
    local pronto, avisos = {}, {}
    for nome, padrao in Config.padrao do
        local v = dados[nome]
        local limite = LIMITES[nome]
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
    if pronto.ajuda ~= "manual" and pronto.ajuda ~= "parcial" and pronto.ajuda ~= "total" then
        table.insert(avisos, "ajuda: use manual, parcial ou total")
        pronto.ajuda = "parcial"
    end
    if pronto.armas_montado ~= "jogo" and pronto.armas_montado ~= "bloqueadas" then
        table.insert(avisos, "armas_montado: use jogo ou bloqueadas")
        pronto.armas_montado = "jogo"
    end
    if not table.find({ "perto", "media", "longe", "primeira" }, pronto.camera_visao) then
        table.insert(avisos, "camera_visao: use perto, media, longe ou primeira")
        pronto.camera_visao = "media"
    end
    if not (pronto.passo < pronto.trote and pronto.trote < pronto.canter and pronto.canter <= pronto.galope) then
        table.insert(avisos, "andaduras fora de ordem, usando as do padrao")
        for _, n in { "passo", "trote", "canter", "galope" } do
            pronto[n] = Config.padrao[n]
        end
    end
    return pronto, avisos
end

return Config
