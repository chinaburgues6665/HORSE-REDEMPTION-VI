--!nonstrict
-- HorseGame: o unico arquivo que fala com o jogo. Toda chamada e protegida: um erro
-- vira uma linha no vise.log (uma vez por funcao) em vez de derrubar o mod.
-- As assinaturas vem do Ofhorse 1.0.0 (testado em jogo pelo autor), do VISE 1.2.0 e do
-- vi-natives. Partes adaptadas do Ofhorse, (c) keiranross, GPL-3.0.
local Jogo = {}

Jogo.CAVALO = vise.mm3_64("crm_horse_generic_m_00")
Jogo.OSSO_LOMBO = 42 -- osso da coluna onde o cavaleiro fica preso (medido pelo Ofhorse)
Jogo.falhas = {}

function Jogo.log(texto)
    vise.log("cavalo_vi: " .. texto)
end

function Jogo.chamar(nome, assinatura, ...)
    local ok, a, b, c = pcall(vise.native.call, nome, assinatura, ...)
    if not ok then
        local n = (Jogo.falhas[nome] or 0) + 1
        Jogo.falhas[nome] = n
        if n == 1 then
            Jogo.log("ERRO em " .. nome .. ": " .. string.sub(tostring(a), 1, 200))
        end
        return false, nil, nil, nil
    end
    return true, a, b, c
end
local chamar = Jogo.chamar

local function numero(v)
    return type(v) == "number" and v == v and math.abs(v) ~= math.huge
end

local function sim(nome, assinatura, ...)
    local ok, r = chamar(nome, assinatura, ...)
    return ok and r == true
end
Jogo.sim = sim

-- ANGULOS
function Jogo.volta(a)
    return (a + math.pi) % (2 * math.pi) - math.pi
end

-- ENTIDADES
function Jogo.valido(h)
    return type(h) == "string" and vise.native.handle_valid(h) == true
end

function Jogo.existe(h)
    return Jogo.valido(h) and sim("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
end

function Jogo.jogador()
    local ok, p = chamar("PLAYER::PLAYER_PED_ID", "->h")
    return if ok and Jogo.valido(p) then p else nil
end

function Jogo.posicao(h)
    local ok, x, y, z = chamar("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
    if ok and numero(x) and numero(y) and numero(z) then
        return x, y, z
    end
    return nil, nil, nil
end

function Jogo.direcao(h)
    local ok, r = chamar("ENTITY::GET_ENTITY_HEADING", "h->f32", h) -- radianos
    return if ok and numero(r) then r else nil
end

function Jogo.velocidade(h)
    local ok, v = chamar("ENTITY::GET_ENTITY_SPEED", "h->f32", h)
    return if ok and numero(v) then v else nil
end

function Jogo.vida(h)
    local ok, v = chamar("ENTITY::GET_ENTITY_HEALTH", "h->i32", h)
    return if ok and numero(v) then v else nil
end

function Jogo.vivo(h)
    local ok, morto = chamar("ENTITY::IS_ENTITY_DEAD", "h->b", h)
    return ok and morto ~= true
end

function Jogo.distancia(a, b)
    local x1, y1 = Jogo.posicao(a)
    local x2, y2 = Jogo.posicao(b)
    if x1 == nil or x2 == nil then
        return math.huge
    end
    return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2)
end

function Jogo.ponto_relativo(h, dx, dy, dz)
    local ok, x, y, z = chamar("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", h, dx, dy, dz)
    if ok and numero(x) then
        return x, y, z
    end
    return nil, nil, nil
end

function Jogo.osso(h, nome)
    local hash = vise.joaat(string.lower(nome))
    if hash >= 0x80000000 then
        hash -= 0x100000000
    end
    local ok, b = chamar("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,i32->i32", h, hash)
    return if ok and numero(b) and b > 0 and b < 1024 then b else nil
end

function Jogo.osso_em(h, indice)
    local ok, x, y, z = chamar("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", h, indice)
    if ok and numero(x) then
        return x, y, z
    end
    return nil, nil, nil
end

-- PROCURAR CAVALOS. O tipo de lista que traz pessoas (1 ou 3) e aprendido com o jogador.
local tipo_de_lista = nil

local function perto(tipo, x, y, z, raio)
    local achados = {}
    local ok, conjunto = chamar("ITEMSETS::CREATE_ITEMSET", "b->i32", true)
    if not ok then
        return achados
    end
    if chamar("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,i32,i32->i32", x, y, z, raio, conjunto, tipo) then
        local ok_n, n = chamar("ITEMSETS::GET_ITEMSET_SIZE", "i32->i32", conjunto)
        if ok_n and numero(n) then
            for i = 0, n - 1 do
                local ok_i, item = chamar("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,i32->i32", i, conjunto)
                if ok_i then
                    local ok_e, e = chamar("MISC::_GET_PED_FROM_INDEXED_ITEM", "i32->h", item)
                    if ok_e and Jogo.valido(e) then
                        local ok_m, modelo = chamar("ENTITY::GET_ENTITY_MODEL", "h->u64", e)
                        achados[e] = if ok_m and type(modelo) == "string" then string.upper(modelo) else "?"
                    end
                end
            end
        end
    end
    chamar("ITEMSETS::DESTROY_ITEMSET", "i32->", conjunto)
    return achados
end

function Jogo.aprender_lista(ped)
    if tipo_de_lista ~= nil then
        return
    end
    local x, y, z = Jogo.posicao(ped)
    if x == nil then
        return
    end
    for _, t in { 1, 3 } do
        if perto(t, x, y, z, 5)[ped] ~= nil then
            tipo_de_lista = t
            return
        end
    end
end

-- Cavalos vivos em volta de um ponto, do mais perto para o mais longe.
function Jogo.cavalos_perto(x, y, z, raio)
    if tipo_de_lista == nil then
        return {}
    end
    local lista, saida = {}, {}
    local quero = string.upper(Jogo.CAVALO)
    for p, modelo in perto(tipo_de_lista, x, y, z, raio) do
        if modelo == quero and Jogo.vivo(p) then
            local hx, hy = Jogo.posicao(p)
            if hx ~= nil then
                table.insert(lista, { h = p, d = math.sqrt((hx - x) ^ 2 + (hy - y) ^ 2) })
            end
        end
    end
    table.sort(lista, function(a, b)
        return a.d < b.d
    end)
    for _, e in lista do
        table.insert(saida, e.h)
    end
    return saida
end

-- Ha alguma pessoa ou bicho perto do ponto, fora os dois que interessam?
function Jogo.gente_perto(x, y, z, raio, p, h)
    if tipo_de_lista == nil then
        return false
    end
    for e in perto(tipo_de_lista, x, y, z, raio) do
        if e ~= p and e ~= h then
            return true
        end
    end
    return false
end

-- CUIDAR DO CAVALO: aparece, nao foge sozinho e o jogo nao o apaga.
function Jogo.cuidar(h)
    chamar("ENTITY::RESET_ENTITY_ALPHA", "h->", h)
    chamar("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, true)
    chamar("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", h, 255, false)
    chamar("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, true)
    chamar("PED::SET_PED_KEEP_TASK", "h,b->", h, true)
    Jogo.manter(h)
end

function Jogo.manter(h)
    chamar("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
    chamar("PED::_BLOCK_PED_CLEANUP_FOR_TIME", "h,f32->", h, 3600.0)
end

function Jogo.visivel(h, sim_)
    chamar("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, sim_)
end

-- Apaga um cavalo que este mod acabou de criar.
function Jogo.apagar(h)
    chamar("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
    chamar("PED::DELETE_PED", "buf->", buffer.fromstring(h))
end

-- Devolve o cavalo ao jogo, que passa a tratar dele como qualquer animal.
function Jogo.soltar(h)
    if not Jogo.existe(h) then
        return
    end
    Jogo.segurar(h, false)
    chamar("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, false)
    chamar("ENTITY::SET_PED_AS_NO_LONGER_NEEDED", "buf->", buffer.fromstring(h))
end

-- Prende a posicao: nem tarefa, nem empurrao tiram o cavalo do lugar. A animacao de parado continua.
local seguros = {}
function Jogo.segurar(h, sim_)
    if (seguros[h] == true) ~= sim_ then
        seguros[h] = if sim_ then true else nil
        chamar("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, sim_)
    end
end

function Jogo.seguro(h)
    return seguros[h] == true
end

-- ORDENS
-- A velocidade pedida por Jogo.andadura fica gravada no cavalo e sobrevive a ordem de parar: sem apagar, ele
-- segue andando reto (defeito da 0.7.0). Por isso toda ordem de parar ou de ir ate alguem apaga antes.
function Jogo.soltar_andadura(h)
    chamar("TASK::_CLEAR_PED_DESIRED_MOVE_BLEND_RATIO", "h->", h)
end

-- Vai ate `alvo`, mesmo que ele ande, e para a `distancia` metros. O caminho e do jogo.
function Jogo.ir_ate(h, alvo, distancia, passo)
    Jogo.segurar(h, false)
    Jogo.soltar_andadura(h)
    chamar("TASK::TASK_GO_TO_ENTITY", "h,h,i32,f32,f32->", h, alvo, -1, distancia, passo)
end

function Jogo.parar(h)
    Jogo.soltar_andadura(h)
    chamar("TASK::TASK_STAND_STILL", "h,i32->", h, -1)
end

function Jogo.limpar(h, ja)
    chamar("TASK::CLEAR_PED_TASKS", "h,b->", h, ja == true)
end

function Jogo.ritmo(h, r)
    if r == nil then
        chamar("PED::_CLEAR_PED_MOVE_RATE_OVERRIDE", "h->", h)
    else
        chamar("PED::SET_PED_MOVE_RATE_OVERRIDE", "h,f32->", h, r)
    end
end

-- Muda a velocidade da ordem que ja esta rodando, sem comecar outra (cada ordem nova da um tranco nas patas).
function Jogo.andadura(h, v)
    return (chamar("TASK::SET_PED_DESIRED_MOVE_BLEND_RATIO", "h,f32->", h, v))
end

function Jogo.andadura_pedida(h)
    local ok, v = chamar("TASK::GET_PED_DESIRED_MOVE_BLEND_RATIO", "h->f32", h)
    return if ok and numero(v) then v else nil
end

function Jogo.colocar(h, x, y, z)
    chamar("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", h, x, y, z, false, false, false, 0.0)
end

function Jogo.virar(h, direcao)
    chamar("ENTITY::SET_ENTITY_HEADING", "h,f32->", h, Jogo.volta(direcao))
end

function Jogo.velocidade_ms(h, vx, vy)
    local ok, _, _, vz = chamar("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", h, 0)
    chamar("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", h, vx, vy, if ok and numero(vz) then vz else 0.0)
end

function Jogo.parado_ja(h)
    chamar("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", h, 0.0, 0.0, 0.0)
end

-- Tira parte da velocidade: `resta` de 0 a 1.
function Jogo.frear(h, resta)
    local ok, x, y, z = chamar("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", h, 0)
    if ok and numero(x) and numero(y) and numero(z) then
        chamar("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", h, x * resta, y * resta, z)
    end
end

function Jogo.colisao_entre(a, b, ligada)
    chamar("ENTITY::SET_ENTITY_NO_COLLISION_ENTITY", "h,h,b->", a, b, ligada)
end

-- CHAO E OBSTACULOS
local b_z, b_n = buffer.create(16), buffer.create(16)
function Jogo.chao(x, y, z)
    buffer.fill(b_z, 0, 0)
    if sim("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, z, b_z, b_n) then
        local gz = buffer.readf32(b_z, 0)
        if numero(gz) and gz > -500 and gz < 3000 then
            return gz
        end
    end
    return nil
end

-- Altura da superficie da agua naquele ponto, ou nil
function Jogo.agua(x, y, z)
    buffer.fill(b_z, 0, 0)
    if sim("WATER::GET_WATER_HEIGHT", "v3,buf->b", x, y, z, b_z) then
        local a = buffer.readf32(b_z, 0)
        return if numero(a) then a else nil
    end
    return nil
end

local r_acerto, r_ponto, r_normal, r_ent = buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16)
-- 1 mapa + 2 veiculos + 16 objetos + 256 vegetacao; opcao 7 ignora vidro e o que nao tem colisao
local MASCARA, OPCOES = 1 + 2 + 16 + 256, 7
-- Distancia ate o primeiro obstaculo na linha, ou nil se o caminho esta livre.
function Jogo.raio(x1, y1, z1, x2, y2, z2, ignorar, mascara)
    buffer.fill(r_acerto, 0, 0)
    local ok, id = chamar("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32",
        x1, y1, z1, x2, y2, z2, mascara or MASCARA, ignorar, OPCOES)
    if not ok or not numero(id) or id == 0 then
        return nil
    end
    local ok2, estado = chamar("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->i32",
        id, r_acerto, r_ponto, r_normal, r_ent, false)
    if not ok2 or estado ~= 2 or buffer.readu8(r_acerto, 0) == 0 then
        return nil
    end
    local d = math.sqrt((buffer.readf32(r_ponto, 0) - x1) ^ 2 + (buffer.readf32(r_ponto, 4) - y1) ^ 2
        + (buffer.readf32(r_ponto, 8) - z1) ^ 2)
    return if numero(d) then d else nil
end

-- Posicao da cabeca de uma pessoa, ou nil
function Jogo.cabeca(p)
    local b = Jogo.osso(p, "SKEL_Head")
    if b == nil then
        return nil
    end
    return Jogo.osso_em(p, b)
end

local cabecas = {}
function Jogo.osso_cabeca(h)
    if cabecas[h] == nil then
        cabecas[h] = Jogo.osso(h, "SKEL_Head")
    end
    return cabecas[h]
end

-- ANIMACOES
function Jogo.dicionario_existe(d)
    return sim("STREAMING::DOES_ANIM_DICT_EXIST", "u32->b", d)
end

function Jogo.dicionario_pronto(d)
    if sim("STREAMING::HAS_ANIM_DICT_LOADED", "u32->b", d) then
        return true
    end
    chamar("STREAMING::REQUEST_ANIM_DICT", "u32->", d)
    return false
end

-- Bloco de parametros de PLAY_ENTITY_SCRIPTED_ANIM, como no Ofhorse.
-- `fase` (0 a 1) e onde o clipe comeca e `ritmo` a rapidez: campos +0x10 e +0x14 na documentacao do VISE.
function Jogo.tocar(ped, dict, clipe, repetir, mistura, fase, ritmo)
    local b = buffer.create(0x90)
    buffer.writeu32(b, 0x08, dict)
    buffer.writeu32(b, 0x0C, clipe)
    buffer.writef32(b, 0x10, fase or 0.0)
    buffer.writef32(b, 0x14, ritmo or 1.0)
    buffer.writef32(b, 0x18, 1.0)
    buffer.writef32(b, 0x20, mistura)
    buffer.writef32(b, 0x24, 0.25)
    buffer.writei32(b, 0x28, -1)
    buffer.writeu32(b, 0x38, if repetir then 1 else 0)
    buffer.writeu32(b, 0x40, if repetir then 0x30 else 0x10)
    buffer.writeu32(b, 0x48, 1) -- sem ajuste automatico das pernas ao chao
    buffer.writef32(b, 0x50, -1.0)
    return chamar("TASK::PLAY_ENTITY_SCRIPTED_ANIM", "h,buf->", ped, b)
end

function Jogo.tocando(ped, dict, clipe)
    return sim("ENTITY::IS_ENTITY_PLAYING_ANIM", "h,u32,u32,i32->b", ped, dict, clipe, 1)
end

-- Onde o clipe esta, de 0 a 1, ou nil
function Jogo.tempo_do_clipe(ped, dict, clipe)
    local ok, t = chamar("ENTITY::GET_ENTITY_ANIM_CURRENT_TIME", "h,u32,u32->f32", ped, dict, clipe)
    return if ok and numero(t) and t >= 0 and t <= 1 then t else nil
end

function Jogo.parar_clipe(ped, dict, clipe, mistura)
    chamar("TASK::STOP_ANIM_TASK", "h,u32,u32,f32->", ped, dict, clipe, mistura)
end

-- ESTADO DO JOGO
function Jogo.em_cena()
    return sim("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b")
end

function Jogo.em_veiculo(p)
    return sim("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", p, false, false, false)
end

function Jogo.explosao_perto(x, y, z, raio)
    return sim("FIRE::IS_EXPLOSION_IN_SPHERE", "i32,v3,f32->b", -1, x, y, z, raio)
end

function Jogo.camera_direcao()
    local ok, _, _, z = chamar("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
    return if ok and numero(z) then z else nil
end

local ultimo_aviso = nil
function Jogo.avisar(cfg, texto)
    Jogo.log(texto)
    if cfg.mensagens and vise.subtitle ~= nil and texto ~= ultimo_aviso then
        pcall(vise.subtitle.show, texto, 2500)
    end
    ultimo_aviso = texto
end

return Jogo
