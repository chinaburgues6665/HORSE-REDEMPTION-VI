--!nonstrict
-- CAVALO VI 0.8.3: montaria inspirada no RDR2 para o GTA VI 1.0.2.1, com VISE 1.2.0 ou mais novo.
-- Baseado no Ofhorse 1.0.0 (https://github.com/keiranross/Ofhorse), (c) keiranross, GPL-3.0.
-- Este mod tambem e GPL-3.0-or-later. Ajustes: lib/cavalo_vi/HorseConfiguration.luau
-- Nao use junto com o scripts/horseride.luau original: os dois disputam o mesmo cavalo.
local VERSAO = "0.8.3"

local Config = require("cavalo_vi/HorseConfiguration")
local Jogo = require("cavalo_vi/HorseGame")
local Controle = require("cavalo_vi/HorseController")
local Movimento = require("cavalo_vi/HorseMovement")
local Fisica = require("cavalo_vi/HorsePhysics")
local Anima = require("cavalo_vi/HorseAnimations")
local IA = require("cavalo_vi/HorseAI")
local Tamanho = require("cavalo_vi/HorseSize")
local Desarmado = require("cavalo_vi/HorseUnarmed")
local Chamada = require("cavalo_vi/HorseCall")
local Seguir = require("cavalo_vi/HorseFollow")
local Interacao = require("cavalo_vi/HorseInteraction")
local Camera = require("cavalo_vi/HorseCamera")
local Arreios = require("cavalo_vi/HorseTack")
local Redeas = require("cavalo_vi/HorseReins")
local Maos = require("cavalo_vi/HorseHands")
local Passada = require("cavalo_vi/HorseStride")
-- Mods opcionais que se ligam a este, na ordem em que rodam. Ver INTERFACE.md.
-- O antigo tiro a cavalo (cavalo_vi_combate) saiu da lista na 0.8.0: mesmo com os arquivos na pasta, nao carrega.
local OPCIONAIS = {
    { "mod de pelo", pcall(require, "cavalo_vi_pelo/HorseCoat") },
    { "mod de saude", pcall(require, "cavalo_vi_saude/HorseVitals") },
}

local cfg, avisos = Config.conferir(Config.padrao)
for _, a in avisos do
    Jogo.log("CONFIGURACAO " .. a)
end

local controle = Controle.novo(cfg, Jogo)
local movimento = Movimento.novo(cfg, Jogo)
local fisica = Fisica.novo(cfg, Jogo)
local anima = Anima.novo(cfg, Jogo)
local ia = IA.novo(cfg, Jogo)
local chamada = Chamada.novo(cfg, Jogo)
local tamanho = Tamanho.novo(cfg, Jogo)
local seguir = Seguir.novo(cfg, Jogo, chamada)
local interacao = Interacao.novo(cfg, Jogo, anima, ia, chamada, tamanho)
local desarmado = Desarmado.novo(Jogo)
local camera = Camera.novo(cfg, Jogo)
local redeas = Redeas.novo(cfg)
local maos = Maos.novo(cfg, Jogo)
local passada = Passada.novo(Jogo)
local ligados = {}
for _, o in OPCIONAIS do
    local nome, tem, modulo = o[1], o[2], o[3]
    if tem and type(modulo) == "table" and modulo.novo then
        local ok, r = pcall(modulo.novo, cfg, Jogo)
        Jogo.log(if ok then nome .. " ligado" else "ERRO no " .. nome .. ": " .. tostring(r))
        if ok then
            table.insert(ligados, { nome = nome, m = r })
        end
    end
end

-- Um erro numa parte e registrado e, na terceira vez, so aquela parte se desliga.
local erros, desligada = {}, {}
local function protegido(parte, f, ...)
    if desligada[parte] then
        return nil
    end
    local ok, r = pcall(f, ...)
    if ok then
        return r
    end
    erros[parte] = (erros[parte] or 0) + 1
    Jogo.log(string.format("ERRO em %s (%d de 3): %s", parte, erros[parte], tostring(r)))
    if erros[parte] >= 3 then
        desligada[parte] = true
        Jogo.log("parte desligada: " .. parte)
    end
    return nil
end

local cavaleiro_livre = false -- idem: outro mod toca o corpo inteiro do cavaleiro
local camera_livre, maos_livres, armas_livres = false, "", false -- pedidos dos mods opcionais
local fuga, fuga_ha = nil, 0
local FUGA_MAX_S = 5 -- depois disso o jogador manda de novo, mesmo que o pedido continue
local quer_seguir = false -- J sem cavalo: chama e, quando ele chegar, segue
local arma_na_mao = false
local relogio, log_em, montado_antes, marcha_atual = 0, 0, false, 0

local function andar(p, h, e, dt)
    local ms = Jogo.velocidade(h) or 0
    local descendo = interacao.fase == "parando"
    local marcha, recuar = 0, false
    if not descendo and anima.empinando == nil then
        marcha, recuar = controle:andadura(e, dt, movimento.parado)
    end
    if e.empinar and cfg.empinar and movimento.parado and not descendo and anima:empinar(h) then
        controle:zerar()
    end

    if recuar and cfg.recuar and movimento.parado and anima.empinando == nil then
        movimento:recuar(h)
    else
        local rumo = movimento.rumo or ((Jogo.direcao(h) or 0) + math.pi / 2)
        local f = fisica:olhar(h, rumo, ms, dt)
        if descendo then
            e = table.clone(e)
            e.empurrao, e.frear, e.acelerar = 0, true, false
        elseif fuga ~= nil then
            e = table.clone(e)
            e.empurrao, e.frear, e.acelerar, e.rumo = 1, false, false, fuga.rumo
            marcha = fuga.marcha
        end
        movimento:conduzir(h, e, marcha, f, ia:obediencia(), dt)
        if fisica:esta_travado(movimento.vel, ms, dt) then
            controle:limitar(1)
            movimento:parar(h)
            Jogo.log("travado em alguma coisa: andadura zerada")
        end
        if movimento.cansado then
            controle:limitar(3)
        end
        if cfg.log_detalhado and relogio - log_em >= 2 then
            log_em = relogio
            Jogo.log(string.format("marcha %d escala %.2f real %.1f m/s ladeira %.0f folego %.2f motivo %s",
                marcha, movimento.vel, ms, math.deg(f.ladeira), movimento.folego, tostring(f.motivo)))
        end
    end
    marcha_atual = marcha
    protegido("passada", passada.tick, passada, h, ms, dt)
    redeas.balanco = if cavaleiro_livre then 0 else passada:balanco(movimento.vel)
    anima:cavaleiro(p, movimento.vel, dt, cavaleiro_livre and not descendo, passada)
    protegido("curva", anima.inclinar, anima, h, movimento.giro, ms, dt)
    if descendo and movimento.parado and (ms < 0.6 or interacao.em > 4) then
        interacao:desmontar_agora(p)
    end
end

local function tick(dt)
    relogio += dt
    if not vise.native.available() then
        return
    end
    local p = Jogo.jogador()
    if p == nil then
        return
    end
    Jogo.aprender_lista(p)
    if Jogo.em_cena() then
        if interacao:no_cavalo() then
            interacao:sair(p, "comecou uma cena")
        end
        maos:soltar()
        camera:desligar()
        return
    end

    chamada:tick(dt)
    local e = controle:ler()
    if e.montar then
        if interacao.fase == "montado" then
            interacao:pedir_desmontar()
        else
            interacao:tentar_montar(p)
        end
    elseif e.chamar then
        -- H traz e deixa parado: quem quiser que ele siga aperta J depois
        quer_seguir = false
        seguir:desligar(interacao.cavalo, false, true)
        interacao:chamar_cavalo(p)
        if chamada.moveu then
            ia.prende_ha = 0 -- mudou de lugar: deixa assentar no chao antes de prender de novo
        end
    elseif e.seguir then
        if seguir.ligado or quer_seguir then
            quer_seguir = false
            seguir:desligar(interacao.cavalo)
            interacao.ia:ficar()
            Jogo.avisar(cfg, "Seu cavalo vai esperar aqui")
        elseif interacao.fase == "solto" and Jogo.em_veiculo(p) then
            Jogo.avisar(cfg, "Saia do veiculo para o cavalo seguir voce")
        elseif interacao.fase == "solto" then
            seguir:ligar()
            Jogo.avisar(cfg, "Seu cavalo vai seguir voce")
        elseif interacao.fase == "nada" then
            interacao:chamar_cavalo(p)
            quer_seguir = interacao.fase ~= "nada"
        end
    end

    interacao:tick(p, dt, e.empurrao > 0.5)
    local h = interacao.cavalo
    local montado = interacao.fase == "montado" or interacao.fase == "parando"
    if montado and not montado_antes then
        controle:zerar()
        movimento:zerar()
        fisica:zerar()
        redeas:zerar()
        redeas.tam = anima.tam
        passada:zerar()
    elseif montado_antes and not montado then
        anima:endireitar()
    end
    montado_antes = montado
    if interacao.fase == "nada" then
        quer_seguir = false
        if seguir.ligado then
            seguir:desligar(nil)
        end
    elseif interacao.fase == "indo" or interacao:no_cavalo() then
        if seguir.ligado or seguir.estado ~= "MOUNTED" then
            seguir:desligar(nil, true)
        end
    elseif interacao.fase == "solto" then
        if seguir.estado == "MOUNTED" then
            seguir:desligar(nil)
        end
        if quer_seguir then
            quer_seguir = false
            seguir:ligar()
        end
    end
    if interacao:no_cavalo() then
        -- subindo e descendo a arma fica guardada; ja na sela, vale a configuracao
        local do_jogo = cfg.armas_montado == "jogo" and interacao.fase == "montado" and interacao.em >= 0.5
        protegido("armas", desarmado.tick, desarmado, p, dt, armas_livres or do_jogo)
        arma_na_mao = do_jogo and protegido("armas", desarmado.armado, desarmado, p, dt) == true
    else
        desarmado:soltar()
    end

    if h ~= nil then
        if montado then
            ia:largar(h)
        elseif interacao.fase == "indo" or interacao.fase == "montando" then
            protegido("quieto", ia.quieto, ia, h, dt) -- quieto enquanto o jogador chega e sobe
        end
        if interacao.fase == "solto" then
            anima:prontas() -- carrega as animacoes antes do primeiro F
            if protegido("HorseFollow", seguir.tick, seguir, p, h, ia, dt) ~= true then
                protegido("HorseAI", ia.solto, ia, h, dt)
            end
        end
        if protegido("humor", ia.humor, ia, h, dt) == "empinar" and cfg.empinar and movimento.vel < cfg.trote then
            anima:empinar(h)
        end
        movimento.vital = nil
        if #ligados > 0 then
            -- `pedido` junta o que os mods opcionais respondem; cada um ja ve o que os anteriores disseram
            local estado = { montado = montado, fase = interacao.fase, p = p, ms = Jogo.velocidade(h) or 0,
                vel = if montado then movimento.vel else 0, marcha = if montado then marcha_atual else 0,
                acelerado = montado and movimento.acelerado == true,
                rumo = movimento.rumo, agitacao = ia.agitacao, medidas = maos.medidas[p],
                reposicionado = chamada.moveu, tamanho = anima.tam }
            for _, o in ligados do
                local r = protegido(o.nome, o.m.tick, o.m, h, dt, estado)
                if type(r) == "table" then
                    for k, v in r do
                        estado[k] = v
                    end
                    if o.nome == "mod de saude" then
                        movimento.vital = r
                    end
                end
            end
            camera_livre = montado and estado.camera_livre == true
            if type(estado.susto) == "number" and estado.susto > 0 and cfg.assusta then
                ia:assustar(estado.susto)
            end
            local f = if montado then estado.fuga else nil
            if type(f) == "table" and type(f.rumo) == "number" and f.rumo == f.rumo and type(f.marcha) == "number" then
                fuga_ha += dt
                fuga = if fuga_ha <= FUGA_MAX_S then { rumo = f.rumo, marcha = math.clamp(math.floor(f.marcha), 1, 4) } else nil
            else
                fuga, fuga_ha = nil, 0
            end
            cavaleiro_livre = interacao.fase == "montado" and estado.cavaleiro_livre == true
            armas_livres = montado and estado.armas_livres == true
            maos_livres = if montado and type(estado.maos_livres) == "string" then estado.maos_livres else ""
        end
        if montado then
            andar(p, h, e, dt)
            if interacao:no_cavalo() and interacao.fase ~= "desmontando" then
                redeas:sentir({ vel = movimento.vel, fracao = movimento:fracao(), giro = movimento.giro,
                    ms = Jogo.velocidade(h) or 0, freando = e.frear or interacao.fase == "parando" }, dt)
                maos.com_clipe = anima.completo == true
                -- com arma na mao direita, ela larga a redea e a esquerda segura as duas
                local livres = if maos_livres == "" and arma_na_mao then "R" else maos_livres
                protegido("maos", maos.tick, maos, p, h, redeas, dt, livres, cavaleiro_livre)
            end
        end
        protegido("empinar", anima.cavalo, anima, dt)
    end
    if not montado or not interacao:no_cavalo() then
        camera_livre, maos_livres, armas_livres, fuga = false, "", false, nil
        cavaleiro_livre = false
        maos:soltar()
        if h ~= nil and interacao.fase == "solto" then
            protegido("observar maos", maos.observar, maos, p, dt)
        end
    end
    if montado and e.camera and cfg.camera then
        Jogo.avisar(cfg, "Camera: " .. camera:trocar())
    end
    if montado and interacao:no_cavalo() and h ~= nil and not camera_livre then
        protegido("HorseCamera", camera.tick, camera, h, p, movimento:fracao(), dt)
    else
        camera:desligar(camera_livre)
    end
    if cfg.arreios then
        protegido("HorseTack", Arreios.tick, h, if montado and interacao:no_cavalo() then p else nil, dt, redeas)
    end
end

-- Erro na parte principal: desce o jogador em seguranca em vez de deixa-lo preso no cavalo.
local falhas = 0
vise.on_tick(function(dt)
    if falhas >= 3 then
        return
    end
    local ok, erro = pcall(tick, math.clamp(dt, 0, 0.25))
    if ok then
        return
    end
    falhas += 1
    Jogo.log(string.format("ERRO (%d de 3): %s", falhas, tostring(erro)))
    pcall(function()
        camera:desligar()
        maos:soltar()
        anima:endireitar()
        if interacao.cavalo ~= nil then
            Jogo.segurar(interacao.cavalo, false)
        end
        local p = Jogo.jogador()
        if p ~= nil and interacao:no_cavalo() then
            interacao:sair(p, "erro no mod")
        end
    end)
    if falhas >= 3 then
        Jogo.log("mod desligado por erros repetidos")
    end
end)

vise.on_unload(function()
    for _, o in ligados do
        if o.m.desligar then
            pcall(o.m.desligar, o.m)
        end
    end
    pcall(camera.desligar, camera)
    pcall(anima.endireitar, anima)
    pcall(Arreios.tirar)
    pcall(tamanho.largar, tamanho)
    local p = Jogo.jogador()
    if p ~= nil and interacao:no_cavalo() then
        pcall(interacao.sair, interacao, p, "o mod foi desligado")
    end
    if interacao.cavalo ~= nil then
        pcall(seguir.colidir, seguir, interacao.cavalo, true)
        pcall(Jogo.soltar, interacao.cavalo)
    end
end)

Jogo.log("versao " .. VERSAO .. " carregada. " .. cfg.tecla_chamar .. " chama o cavalo, " .. cfg.tecla_seguir .. " segue, F monta")
