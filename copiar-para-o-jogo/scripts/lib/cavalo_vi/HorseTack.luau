--!nonstrict
-- HorseTack: sela, manta, cabresto e redeas.
-- Copiado do Ofhorse 1.0.0 (scripts/horseride.luau), (c) keiranross, GPL-3.0, com estas mudancas:
-- virou modulo, saiu o "ponto guia" escondido e o caminho alternativo da sela que nao era usado.
-- Usa os modelos horseride_tack_* e horseride_rein de mods/stream/addon (pacote do Ofhorse).
local Jogo = require("cavalo_vi/HorseGame")
local call, valid, HORSE, bone_of, bone_at = Jogo.chamar, Jogo.valido, Jogo.CAVALO, Jogo.osso, Jogo.osso_em

local function log(texto)
    Jogo.log(texto)
end

-- cavaleiro: quem segura as redeas agora (nil: ninguem montado); redeas: a fisica delas
local ctx = { cavaleiro = nil, redeas = nil }
local PEDACO_M = 0.17 -- comprimento do modelo
local REIN_N = 10 -- pedacos por lado; o ultimo termina dentro da mao fechada
local rn = { objs = {}, spots = {}, phase = "none", wait = 0, asks = 0, next = 1 }

-- The horse model's saddled outfit. MISC::_GET_KIT_ENTRIES_FOR_MODEL lists 5:
-- three coats the game picks (31979DC0, 3F4D392B, DC7E739B), D56D8A3A, and this
-- one, whose kit record holds the 8 saddled pieces. Applying its request to a
-- horse put it on live (2026-12-19).
local SADDLED_OUTFIT = 0xCC985005
local NO_REQUEST = string.rep("\0", 16)
local SIZES = { 88, 92, 96, 100, 104, 108, 112 } -- horseride_tack_<size>
local SIZE_REF = 0.7390 -- eyelid/lip-corner distances (below) of a horse of size 1.00, metres
local TACK = vise.mm3_64("horseride_tack_100")
local TACK_AT = { x = 0.0, y = 0.0, z = 0.0, rx = 0.0, ry = 0.0, rz = 0.0 }
local TACK_FIND_M = 4.0
local CALIB_BONES = { "FACIAL_L_LipCorner", "FACIAL_R_LipCorner", "FACIAL_L_EyelidUpper", "FACIAL_R_EyelidUpper",
    "SKEL_L_Ear1", "SKEL_R_Ear1", "FACIAL_C_Brow", "FACIAL_C_Jaw", "SKEL_Neck2" }

type Tack = {
    horse: string?, saddle: string, polls: number, outfit: string?,
    bridle: string, obj: string?, bone: number, wait: number, asks: number, calibrated: boolean,
    scale: number,
}
local tk: Tack = { horse = nil, saddle = "none", polls = 0, outfit = nil,
    bridle = "none", obj = nil, bone = -1, wait = 0, asks = 0, calibrated = false, scale = 1.0 }

local function release_coll()
    if tk.outfit ~= nil then
        call("MISC::_RELEASE_OUTFIT_REQUEST", "h->", tk.outfit)
        tk.outfit = nil
    end
end

local function saddle_tick(h: string)
    if tk.saddle == "none" then
        local ok, req = call("VISE::_REQUEST_MODEL_OUTFIT", "u64,u32->h", HORSE, SADDLED_OUTFIT)
        if not ok or type(req) ~= "string" or req == NO_REQUEST then
            log("saddle: the game refused the saddled outfit")
            tk.saddle = "failed"
            return
        end
        tk.outfit, tk.saddle, tk.polls = req, "streaming", 0
        return
    end
    if tk.saddle == "streaming" then
        tk.polls += 1
        local _, l = call("MISC::_HAS_OUTFIT_REQUEST_LOADED", "h->b", tk.outfit)
        if l ~= true then
            if tk.polls > 600 then
                log("saddle: the saddled outfit never streamed in")
                release_coll()
                tk.saddle = "failed"
            end
            return
        end
        -- Horses don't wear outfit collections (a copy of one is empty): the
        -- outfit request itself goes on the horse.
        local _, put = call("INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED", "h,h,b->b", h, tk.outfit, false)
        log(string.format("saddle: saddled outfit on after %d ticks, put on %s", tk.polls, tostring(put)))
        tk.saddle = if put == true then "on" else "failed"
        return
    end
end

local function tack_pin(h: string)
    local o = tk.obj :: string
    call("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", o, h, tk.bone,
        TACK_AT.x, TACK_AT.y, TACK_AT.z, TACK_AT.rx, TACK_AT.ry, TACK_AT.rz, false, false, false, false, 2)
end

local reins_drop: () -> ()
local function tack_drop()
    if reins_drop ~= nil then
        reins_drop()
    end
    local o = tk.obj
    tk.obj = nil
    if o ~= nil and valid(o) then
        call("ENTITY::DETACH_ENTITY", "h,b,b->", o, false, false)
        call("OBJECT::DELETE_OBJECT", "buf->", buffer.fromstring(o))
    end
end

-- Where the head bone's face points are in the bridle's own frame (logged once:
-- the numbers that place the bridle on the head).
local function tack_calibrate(h: string)
    local o = tk.obj :: string
    local ok, ox, oy, oz = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", o, 0.0, 0.0, 0.0)
    if not ok or type(ox) ~= "number" then
        return
    end
    local ax = {}
    for i, d in { { 1.0, 0.0, 0.0 }, { 0.0, 1.0, 0.0 }, { 0.0, 0.0, 1.0 } } do
        local _, x, y, z = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", o, d[1], d[2], d[3])
        if type(x) ~= "number" then
            return
        end
        ax[i] = { x - ox, y - oy, z - oz }
    end
    local parts = {}
    for _, name in CALIB_BONES do
        local b = bone_of(h, name)
        local x, y, z
        if b ~= nil then
            x, y, z = bone_at(h, b)
        end
        if x ~= nil and y ~= nil and z ~= nil then
            local d = { x - ox, y - oy, z - oz }
            local l = {}
            for i = 1, 3 do
                l[i] = d[1] * ax[i][1] + d[2] * ax[i][2] + d[3] * ax[i][3]
            end
            table.insert(parts, string.format("%s=%d(%.3f,%.3f,%.3f)", name, b :: number, l[1], l[2], l[3]))
        else
            table.insert(parts, name .. "=none")
        end
    end
    log(string.format("bridle frame: x(%.2f,%.2f,%.2f) y(%.2f,%.2f,%.2f) z(%.2f,%.2f,%.2f)",
        ax[1][1], ax[1][2], ax[1][3], ax[2][1], ax[2][2], ax[2][3], ax[3][1], ax[3][2], ax[3][3]))
    log("bridle calib: " .. table.concat(parts, " "))
    tk.calibrated = true
end

-- The horse's size against the model's: eyelid to lip corner on each side plus
-- eye to eye (nil when a bone is missing).
local function horse_size(h: string): number?
    local p = {}
    for i, name in { "FACIAL_L_EyelidUpper", "FACIAL_R_EyelidUpper", "FACIAL_L_LipCorner", "FACIAL_R_LipCorner" } do
        local b = bone_of(h, name)
        local x, y, z
        if b ~= nil then
            x, y, z = bone_at(h, b)
        end
        if x == nil then
            return nil
        end
        p[i] = { x, y, z }
    end
    local function d(a, b): number
        return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
    end
    return (d(p[1], p[3]) + d(p[2], p[4]) + d(p[1], p[2])) / SIZE_REF
end

local function bridle_tick(h: string, dt: number)
    if tk.bridle == "none" then
        local b = bone_of(h, "SKEL_Head")
        if b == nil then
            log("bridle: the horse has no SKEL_Head bone")
            tk.bridle = "failed"
            return
        end
        tk.bone = b
        local size = horse_size(h)
        local pick = 100
        if size ~= nil then
            for _, sz in SIZES do
                if math.abs(sz / 100 - size) < math.abs(pick / 100 - size) then
                    pick = sz
                end
            end
        end
        TACK = vise.mm3_64(string.format("horseride_tack_%03d", pick))
        tk.scale = pick / 100
        log(string.format("bridle: horse size %s, bridle size %d", if size then string.format("%.3f", size) else "unknown", pick))
        local _, known = call("STREAMING::IS_MODEL_VALID", "u64->b", TACK)
        if known ~= true then
            log(string.format("bridle: the game doesn't know the model horseride_tack_%03d (mods/stream/addon missing?)", pick))
            tk.bridle = "failed"
            return
        end
        call("STREAMING::REQUEST_MODEL", "u64->", TACK)
        tk.bridle, tk.wait = "model", 0
        return
    end
    tk.wait += dt
    if tk.bridle == "model" then
        local _, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", TACK)
        if loaded == true then
            tk.bridle, tk.wait = "ask", 0
        elseif tk.wait > 20 then
            log("bridle: the model did not load")
            tk.bridle = "failed"
        end
    elseif tk.bridle == "ask" then
        local x, y, z = bone_at(h, tk.bone)
        if x == nil then
            return
        end
        local ok, r = call("VISE::_CREATE_OBJECT", "u64,v3,b->i32", TACK, x, y, z, false)
        if ok and r ~= 0 then
            tk.asks += 1
            tk.bridle, tk.wait = "find", 0
        end
    elseif tk.bridle == "find" then
        local x, y, z = bone_at(h, tk.bone)
        if x == nil then
            return
        end
        for _, mission in { true, false } do
            local ok, o = call("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", x, y, z, TACK_FIND_M, TACK, 0, mission)
            if ok and valid(o) then
                tk.obj = o
                call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", o, false, false, false)
                tack_pin(h)
                tk.bridle, tk.wait = "on", 0
                log(string.format("bridle: on the head (bone %d)", tk.bone))
                return
            end
        end
        if tk.wait > 6 then
            if tk.asks >= 3 then
                log("bridle: the game made no bridle after 3 asks")
                tk.bridle = "failed"
            else
                tk.bridle = "ask"
            end
        end
    elseif tk.bridle == "on" then
        if tk.wait < 1.0 then
            return
        end
        tk.wait = 0
        local o = tk.obj
        if o == nil or not valid(o) then
            tk.obj, tk.bridle = nil, "ask"
            return
        end
        local _, on = call("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY", "h,h->b", o, h)
        if on ~= true then
            tack_pin(h)
        elseif not tk.calibrated then
            tack_calibrate(h)
        end
    end
end

-- Live reins. Reins fixed to the head missed the rider's fists by up to 40 cm at a
-- gallop (live 2026-12-19), so the bridle has only the loops at its rings and each rein
-- is REIN_N round segments (mods/stream/addon/horseride_rein), pinned to the head bone
-- again every tick along a slightly sagging line from where the rein leaves its ring to
-- the fist, or to the saddle horn when nobody rides. A segment lies along its +x; the
-- attach turn (0, pitch, yaw) points it (no roll: the rein is round).
local REIN = vise.mm3_64("horseride_rein")
-- where each rein leaves its ring, head bone frame, a size 1.00 bridle (game_export.py)
local REIN_START = { L = { 0.3353, 0.0764, 0.0821 }, R = { 0.3352, 0.0764, -0.0831 } }
local REIN_SPOT_UP = 25.0 -- new segments are made this far over the horse, one at a time
local rider_bones: { [string]: number } = {}

function reins_drop()
    for _, o in rn.objs do
        if valid(o) then
            call("ENTITY::DETACH_ENTITY", "h,b,b->", o, false, false)
            call("OBJECT::DELETE_OBJECT", "buf->", buffer.fromstring(o))
        end
    end
    rn.objs, rn.spots, rn.phase, rn.wait, rn.asks = {}, {}, "none", 0, 0
    table.clear(rider_bones)
end

local function rider_bone(p: string, name: string): number?
    local b = rider_bones[name]
    if b == nil then
        b = bone_of(p, name)
        if b ~= nil then
            rider_bones[name] = b
        end
    end
    return b
end

-- All segments asked for at once, each at its own spot high over the horse, and
-- each found at its spot (the same model everywhere, so the spot tells them apart).
local REIN_MAKE_BUDGET_S = 0.010 -- segments are made until this much of a tick is used (at least one)
local clock_now: () -> number = (vise.time :: any).clock
local function reins_make(h: string, dt: number)
    local want = 2 * REIN_N
    if rn.phase == "none" or rn.phase == "ask" or rn.phase == "again" then
        local ok, hx, hy, hz = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, false)
        if not ok or hx == nil then
            return
        end
        -- One segment asked for per tick: each VISE::_CREATE_OBJECT takes 11-25 ms on the game
        -- thread, all 15 in one tick froze the game for 250 ms when a horse came (probe
        -- 2026-12-19; user: "fix the lag when the horse spawns").
        if rn.phase ~= "ask" then
            rn.spots, rn.next, rn.phase = {}, 1, "ask"
        end
        local t0 = clock_now()
        repeat
            while rn.next <= want and rn.objs[rn.next] ~= nil do
                rn.next += 1
            end
            if rn.next > want then
                break
            end
            local i = rn.next
            local spot = { hx + i * 0.7, hy, hz + REIN_SPOT_UP }
            local ok2, r = call("VISE::_CREATE_OBJECT", "u64,v3,b->i32", REIN, spot[1], spot[2], spot[3], false)
            if ok2 and r ~= 0 then
                rn.spots[i] = spot
            end
            rn.next += 1
        until clock_now() - t0 >= REIN_MAKE_BUDGET_S
        if rn.next <= want then
            return
        end
        rn.asks += 1
        rn.phase, rn.wait = "find", 0
        return
    end
    if rn.phase == "find" then
        rn.wait += dt
        local have = 0
        for i = 1, want do
            local spot = rn.spots[i]
            if rn.objs[i] == nil and spot ~= nil then
                for _, mission in { true, false } do
                    local ok, o = call("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", spot[1], spot[2], spot[3], 0.35, REIN, 0, mission)
                    if ok and valid(o) then
                        call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", o, false, false, false)
                        rn.objs[i] = o
                        rn.spots[i] = nil
                        break
                    end
                end
            end
            if rn.objs[i] ~= nil then
                have += 1
            end
        end
        if have >= want then
            rn.phase = "on"
            log(string.format("reins: %d segments made ", have))
        elseif rn.wait > 3.0 then
            if rn.asks >= 3 then
                log(string.format("reins: the game made only %d of %d segments", have, want))
                rn.phase = "failed"
            else
                rn.phase = "again"
            end
        end
    end
end

-- The point in the head bone's frame (o, ax: the bridle's origin and axes, world).
local function in_frame(o: { number }, ax: { { number } }, x: number, y: number, z: number): { number }
    local d = { x - o[1], y - o[2], z - o[3] }
    return {
        d[1] * ax[1][1] + d[2] * ax[1][2] + d[3] * ax[1][3],
        d[1] * ax[2][1] + d[2] * ax[2][2] + d[3] * ax[2][3],
        d[1] * ax[3][1] + d[2] * ax[3][2] + d[3] * ax[3][3],
    }
end

-- Meio da mao fechada na altura de um dedo: a media das tres juntas que dobram em volta da redea.
local function vao_da_mao(p, side, dedo)
    local sx, sy, sz = 0, 0, 0
    for k = 1, 3 do
        local b = rider_bone(p, "SKEL_" .. side .. "_Finger" .. dedo .. k)
        if b == nil then
            return nil
        end
        local x, y, z = bone_at(p, b)
        if x == nil then
            return nil
        end
        sx, sy, sz = sx + x / 3, sy + y / 3, sz + z / 3
    end
    return { sx, sy, sz }
end

local avisou_mao = false
local OSSO_CERNELHA = 46 -- o ultimo osso da coluna antes do pescoco

-- Onde a ponta da redea descansa com as duas maos ocupadas: em cima da cernelha, na frente da sela.
local DESCANSA = { lado = 0.13, cima = 0.26 }
local function descanso(h, side)
    local x, y, z = bone_at(h, OSSO_CERNELHA)
    local d = Jogo.direcao(h)
    if x == nil or d == nil then
        return nil
    end
    local tam = ctx.redeas.tam or 1
    local l = DESCANSA.lado * tam * (if side == "L" then -1 else 1)
    return x + l * math.cos(d), y + l * math.sin(d), z + DESCANSA.cima * tam
end

-- Do referencial da cabeca para o do cavalo, corda simulada, e de volta.
local function pontos_da_corda(h, side, o, ax, a, t, n, dt)
    local hx, hy, hz = Jogo.posicao(h)
    local d = Jogo.direcao(h)
    local r = ctx.redeas
    if hx == nil or d == nil or r == nil then
        local reta = {}
        for i = 0, n do
            local u = i / n
            reta[i + 1] = { a[1] + (t[1] - a[1]) * u, a[2] + (t[2] - a[2]) * u, a[3] + (t[3] - a[3]) * u }
        end
        return reta
    end
    local c, s = math.cos(d), math.sin(d)
    local function para_cavalo(p)
        local x = o[1] + p[1] * ax[1][1] + p[2] * ax[2][1] + p[3] * ax[3][1] - hx
        local y = o[2] + p[1] * ax[1][2] + p[2] * ax[2][2] + p[3] * ax[3][2] - hy
        local z = o[3] + p[1] * ax[1][3] + p[2] * ax[2][3] + p[3] * ax[3][3] - hz
        return { x * c + y * s, -x * s + y * c, z }
    end
    local pescoco = nil
    local bx, by, bz = bone_at(h, OSSO_CERNELHA)
    if bx ~= nil then
        local wx, wy = bx - hx, by - hy
        pescoco = { { wx * c + wy * s, -wx * s + wy * c, bz - hz }, para_cavalo({ 0, 0, 0 }) }
    end
    local pts = r:corda(side, para_cavalo(a), para_cavalo(t), n, dt, pescoco)
    local volta = {}
    for i, q in pts do
        volta[i] = in_frame(o, ax, hx + q[1] * c - q[2] * s, hy + q[1] * s + q[2] * c, hz + q[3])
    end
    return volta
end

local function reins_place(h: string, dt: number)
    local b = tk.obj :: string
    local ok, ox, oy, oz = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", b, 0.0, 0.0, 0.0)
    if not ok or ox == nil then
        return
    end
    local o = { ox, oy, oz }
    local ax = {}
    for i, d in { { 1.0, 0.0, 0.0 }, { 0.0, 1.0, 0.0 }, { 0.0, 0.0, 1.0 } } do
        local _, x, y, z = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", b, d[1], d[2], d[3])
        if x == nil then
            return
        end
        ax[i] = { x - ox, y - oy, z - oz }
    end
    local p = ctx.cavaleiro
    local horn = nil
    if p == nil then
        local x, y, z = bone_at(h, Jogo.OSSO_LOMBO)
        if x == nil then
            return
        end
        horn = in_frame(o, ax, x, y, z + 0.30)
    end
    local scale = tk.scale or 1.0
    for si, side in { "L", "R" } do
        local target, por_dentro = horn, false
        if p ~= nil then
            -- com um braco emprestado, a outra mao segura as duas redeas
            local lado_mao = if ctx.redeas ~= nil and ctx.redeas.mao_unica then ctx.redeas.mao_unica else side
            local hb, fb = rider_bone(p, "SKEL_" .. lado_mao .. "_Hand"), rider_bone(p, "SKEL_" .. lado_mao .. "_Finger21")
            if hb == nil or fb == nil then
                return
            end
            local hx, hy, hz = bone_at(p, hb)
            local fx, fy, fz = bone_at(p, fb)
            if hx == nil or fx == nil then
                return
            end
            target = in_frame(o, ax, hx + (fx - hx) * 0.55, hy + (fy - hy) * 0.55, hz + (fz - hz) * 0.55)
            -- a redea entra na mao fechada por baixo, do lado do dedo minimo
            local entra, sai = vao_da_mao(p, lado_mao, 4), vao_da_mao(p, lado_mao, 2)
            if entra ~= nil and sai ~= nil then
                local e1, s1 = in_frame(o, ax, entra[1], entra[2], entra[3]), in_frame(o, ax, sai[1], sai[2], sai[3])
                local d = math.sqrt((s1[1] - e1[1]) ^ 2 + (s1[2] - e1[2]) ^ 2 + (s1[3] - e1[3]) ^ 2)
                if d > 0.01 and d < 0.15 then
                    target = e1
                    por_dentro = true
                end
            end
            if not avisou_mao then
                avisou_mao = true
                log(if por_dentro then "reins: through the closed hands" else "reins: finger bones not usable, ending at the knuckles")
            end
            local w = if ctx.redeas ~= nil then ctx.redeas.largada or 0 else 0
            if w > 0 then
                local x, y, z = descanso(h, side)
                if x ~= nil then
                    w = w * w * (3 - 2 * w)
                    local m, r = target :: { number }, in_frame(o, ax, x, y, z)
                    target = { m[1] + (r[1] - m[1]) * w, m[2] + (r[2] - m[2]) * w, m[3] + (r[3] - m[3]) * w }
                end
            end
        elseif side == "R" then
            target = { (horn :: { number })[1], (horn :: { number })[2], (horn :: { number })[3] - 0.04 }
        end
        local t = target :: { number }
        local s0 = REIN_START[side]
        local a = { s0[1] * scale, s0[2] * scale, s0[3] * scale }
        local corda = pontos_da_corda(h, side, o, ax, a, t, REIN_N, dt)
        local p0 = corda[1]
        for i = 1, REIN_N do
            local p1 = corda[i + 1]
            local dx, dy, dz = p1[1] - p0[1], p1[2] - p0[2], p1[3] - p0[3]
            local len = math.sqrt(dx * dx + dy * dy + dz * dz)
            if len > 1e-4 then
                local pitch = -math.asin(math.clamp(dz / len, -1, 1))
                local yaw = math.atan2(dy, dx)
                local seg = rn.objs[(si - 1) * REIN_N + i]
                -- o pedaco e mais comprido que o espaco: no ultimo a sobra fica para tras, nao fura a mao
                if i == REIN_N then
                    local k = PEDACO_M / len
                    p0 = { p1[1] - dx * k, p1[2] - dy * k, p1[3] - dz * k }
                end
                call("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", seg, h, tk.bone,
                    p0[1], p0[2], p0[3], 0.0, pitch, yaw, false, false, false, false, 2)
            end
            p0 = p1
        end
    end
end

local function reins_tick(h: string, dt: number)
    if tk.bridle ~= "on" or tk.obj == nil then
        return
    end
    if rn.phase ~= "on" then
        if rn.phase ~= "failed" then
            reins_make(h, dt)
        end
        return
    end
    for _, o in rn.objs do
        if not valid(o) then
            reins_drop() -- the game took one: make them again
            return
        end
    end
    reins_place(h, dt)
end

local function tack_tick(h: string?, dt: number)
    if h ~= tk.horse then
        tack_drop()
        release_coll()
        tk.horse, tk.saddle, tk.bridle, tk.asks, tk.calibrated = h, "none", "none", 0, false
    end
    if h == nil or not valid(h) then
        return
    end
    saddle_tick(h)
    bridle_tick(h, dt)
    reins_tick(h, dt)
end


return {
    -- `h`: o cavalo do jogador; `cavaleiro`: quem esta montado, ou nil
    tick = function(h, cavaleiro, dt, redeas)
        ctx.redeas = redeas
        if ctx.cavaleiro ~= cavaleiro then
            table.clear(rider_bones) -- Jason e Lucia podem ter ossos em posicoes diferentes
        end
        ctx.cavaleiro = cavaleiro
        tack_tick(h, dt)
    end,
    tirar = function()
        tack_drop()
        release_coll()
        tk.horse = nil
    end,
}
