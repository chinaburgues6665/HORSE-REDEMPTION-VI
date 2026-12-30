--!nonstrict
-- HorseCamera: camera propria da montaria. O mouse e o analogico continuam girando a camera do
-- jogo; aqui so se usa a DIRECAO dela. A posicao sai de um ponto alisado do cavalo, sem o
-- sobe-e-desce do lombo, por isso nao trepida.
-- Tecla de camera (O / BACK): perto, media, longe e primeira pessoa, como nos carros.
-- Criacao da camera de script adaptada do Ofhorse 1.0.0, (c) keiranross, GPL-3.0.
local Camera = {}
Camera.__index = Camera

local TIPO = vise.joaat("DEFAULT_SCRIPTED_CAMERA")
local TROCAR = vise.joaat("INPUT_NEXT_CAMERA") -- a troca de camera do proprio jogo, desligada na sela
local VISOES = { "perto", "media", "longe", "primeira" }
local FOCO_M = 1.0 -- acima da raiz do cavalo, que fica 1 m acima do chao
local SAIDA_M = 0.25 -- folga entre a camera e a parede
local ENTRADA_S = 0.5
local MAPA_E_OBJETOS = 1 + 2 + 16 -- sem vegetacao: folha nao empurra a camera

local function rumo_a(k, dt)
    return 1 - math.exp(-dt / k)
end

function Camera.novo(cfg, Jogo)
    local visao = 2
    for i, nome in VISOES do
        if nome == cfg.camera_visao then
            visao = i
        end
    end
    local self = setmetatable({ cfg = cfg, Jogo = Jogo, cam = 0, visao = visao }, Camera)
    self:zerar()
    return self
end

function Camera:zerar()
    self.quadro, self.fov, self.entrada, self.junto = -1, nil, 0, 0
    self.x, self.y, self.z, self.vx, self.vy, self.dist, self.olho = nil, nil, nil, 0, 0, nil, nil
end

function Camera:trocar()
    self.visao = self.visao % #VISOES + 1
    return VISOES[self.visao]
end

-- Ponto do cavalo alisado: segue a velocidade media e corrige aos poucos o que sobra.
function Camera:seguir(x, y, z, dt)
    if self.x == nil or math.abs(x - self.x) + math.abs(y - self.y) + math.abs(z - self.z) > 5 then
        self.x, self.y, self.z, self.vx, self.vy, self.px, self.py = x, y, z, 0, 0, x, y
        return
    end
    if dt <= 0 then
        return
    end
    local k = rumo_a(0.2, dt)
    self.vx += ((x - self.px) / dt - self.vx) * k
    self.vy += ((y - self.py) / dt - self.vy) * k
    self.px, self.py = x, y
    local c = rumo_a(0.15, dt)
    self.x += self.vx * dt
    self.y += self.vy * dt
    self.x += (x - self.x) * c
    self.y += (y - self.y) * c
    self.z += (z - self.z) * rumo_a(0.25, dt)
end

function Camera:tick(h, p, fracao, dt)
    local cfg, Jogo = self.cfg, self.Jogo
    local chamar = Jogo.chamar
    if not cfg.camera then
        return
    end
    chamar("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, TROCAR, true)
    local ok_q, quadro = chamar("MISC::GET_FRAME_COUNT", "->i32")
    if ok_q and quadro == self.quadro then
        return
    end
    self.quadro = quadro
    local ok1, gx, gy, gz = chamar("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
    local ok2, rx, ry, rz = chamar("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
    local ok3, fov = chamar("CAMERA::GET_GAMEPLAY_CAM_FOV", "->f32")
    local hx, hy, hz = Jogo.posicao(h)
    if not (ok1 and ok2 and ok3) or type(gx) ~= "number" or type(rx) ~= "number" or type(fov) ~= "number"
        or fov <= 1 or hx == nil then
        return
    end
    self:seguir(hx, hy, hz, dt)

    -- para onde a camera olha (rotacao em radianos)
    local dx, dy, dz = -math.sin(rz) * math.cos(rx), math.cos(rz) * math.cos(rx), math.sin(rx)
    local visao = VISOES[self.visao]
    local primeira = visao == "primeira"
    self.junto += ((if primeira then 1 else 0) - self.junto) * rumo_a(0.12, dt)
    if math.abs(self.junto - (if primeira then 1 else 0)) < 0.005 then
        self.junto = if primeira then 1 else 0
    end

    -- por tras do cavaleiro
    local quer = cfg["camera_" .. (if primeira then "perto" else visao) .. "_m"]
    local fx, fy, fz = self.x, self.y, self.z + FOCO_M
    local livre = Jogo.raio(fx, fy, fz, fx - dx * (quer + SAIDA_M), fy - dy * (quer + SAIDA_M), fz - dz * (quer + SAIDA_M), h, MAPA_E_OBJETOS)
    if livre ~= nil then
        quer = math.clamp(livre - SAIDA_M, 0.6, quer)
    end
    self.dist = self.dist or quer
    self.dist += (quer - self.dist) * rumo_a(if quer < self.dist and livre ~= nil then 0.05 else 0.3, dt)
    local x, y, z = fx - dx * self.dist, fy - dy * self.dist, fz - dz * self.dist

    -- nos olhos do cavaleiro: altura e avanco medios da cabeca, sem o balanco dela
    if self.junto > 0 then
        local cx, cy, cz = Jogo.cabeca(p)
        local d = Jogo.direcao(h)
        if cx ~= nil and d ~= nil then
            local frente = -(cx - hx) * math.sin(d) + (cy - hy) * math.cos(d)
            local o = self.olho
            if o == nil then
                o = { frente, cz - hz }
                self.olho = o
            end
            local k = rumo_a(0.6, dt)
            o[1] += (frente - o[1]) * k
            o[2] += (cz - hz - o[2]) * k
            local avanco = 0.18
            local ox = self.x - math.sin(d) * o[1] + dx * avanco
            local oy = self.y + math.cos(d) * o[1] + dy * avanco
            local oz = self.z + o[2] + 0.08 + dz * avanco
            x += (ox - x) * self.junto
            y += (oy - y) * self.junto
            z += (oz - z) * self.junto
        end
    end

    -- entra deslizando a partir da camera do jogo
    self.entrada = math.min(1, self.entrada + dt / ENTRADA_S)
    local e = self.entrada * self.entrada * (3 - 2 * self.entrada)
    x, y, z = gx + (x - gx) * e, gy + (y - gy) * e, gz + (z - gz) * e

    local quer_fov = (if primeira then math.max(fov, cfg.camera_primeira_fov) else fov)
        + cfg.camera_galope_fov * math.clamp((fracao - 0.6) / 0.4, 0, 1)
    self.fov = self.fov or fov
    self.fov += (quer_fov - self.fov) * rumo_a(0.5, dt)

    if self.cam == 0 then
        local ok, nova = chamar("CAMERA::CREATE_CAMERA_WITH_PARAMS", "u32,v3,v3,f32,b,i32->i32", TIPO, x, y, z, rx, ry, rz, self.fov, true, 2)
        if not ok or type(nova) ~= "number" or nova == 0 then
            return
        end
        self.cam = nova
        chamar("CAMERA::SET_CAM_ACTIVE", "i32,b->", nova, true)
        chamar("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, false, 0, true, false, 0)
    elseif not Jogo.sim("CAMERA::DOES_CAM_EXIST", "i32->b", self.cam) then
        self.cam = 0
        return
    end
    -- ultimo `false`: marcar a camera como trocada a cada quadro deixa a imagem granulada
    chamar("CAMERA::SET_CAM_COORD", "i32,v3,b->", self.cam, x, y, z, false)
    chamar("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", self.cam, rx, ry, rz, 2, false)
    chamar("CAMERA::SET_CAM_FOV", "i32,f32->", self.cam, self.fov)
end

-- `entregue`: outro mod ja esta mostrando a camera dele; so apaga a nossa, sem piscar a do jogo.
function Camera:desligar(entregue)
    if self.cam ~= 0 then
        if not entregue then
            self.Jogo.chamar("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, false, 0, true, false, 0)
        end
        self.Jogo.chamar("CAMERA::DESTROY_CAM", "i32,b->", self.cam, false)
    end
    self.cam = 0
    self:zerar()
end

return Camera
