--!nonstrict
-- HorseUnarmed: guarda a arma para subir e descer do cavalo. Na sela, com armas_montado = "jogo", nada e bloqueado
-- nem animado pelo mod: fica o que o GTA VI fizer sozinho. "bloqueadas" impede arma na sela. A pe, nada muda.
local Desarmado = {}
Desarmado.__index = Desarmado

local CONTROLES = {}
for _, n in {
    "INPUT_AIM", "INPUT_ACCURATE_AIM", "INPUT_ATTACK", "INPUT_RELOAD", "INPUT_DRAW_WEAPON", "INPUT_TOGGLE_HOLSTER",
    "INPUT_MELEE_ATTACK", "INPUT_MELEE_ATTACK_LIGHT", "INPUT_MELEE_ATTACK_HEAVY", "INPUT_NEXT_WEAPON", "INPUT_PREV_WEAPON",
    "INPUT_SELECT_NEXT_WEAPON", "INPUT_SELECT_PREV_WEAPON", "INPUT_SELECT_WEAPON_HANDGUN", "INPUT_SELECT_WEAPON_SHOTGUN",
    "INPUT_SELECT_WEAPON_SMG", "INPUT_SELECT_WEAPON_AUTO_RIFLE", "INPUT_SELECT_WEAPON_SNIPER", "INPUT_SELECT_WEAPON_HEAVY",
    "INPUT_SELECT_WEAPON_MELEE", "INPUT_SELECT_WEAPON_SPECIAL", "INPUT_WEAPON_SPECIAL", "INPUT_WEAPON_SPECIAL_TWO",
} do
    table.insert(CONTROLES, vise.joaat(n))
end

function Desarmado.novo(Jogo)
    return setmetatable({ Jogo = Jogo, espera = 0, arma = buffer.create(16) }, Desarmado)
end

function Desarmado:soltar()
    self.espera = 0
end

-- Ha uma arma na mao? Olha 4 vezes por segundo.
function Desarmado:armado(p, dt)
    self.olha = (self.olha or 0) - dt
    if self.olha <= 0 then
        self.olha = 0.25
        self.tem = self:arma_da_mao(p) ~= nil
    end
    return self.tem == true
end

function Desarmado:arma_da_mao(p)
    local chamar = self.Jogo.chamar
    if self.vazias == nil then
        local ok, a = chamar("WEAPON::_GET_DEFAULT_UNARMED_WEAPON_HASH", "h->u32", p)
        self.vazias = if ok and type(a) == "number" and a ~= 0 then a else nil
        if self.vazias == nil then
            return nil
        end
    end
    buffer.fill(self.arma, 0, 0)
    local ok = chamar("WEAPON::GET_CURRENT_PED_WEAPON", "h,buf,b,i32,b->b", p, self.arma, false, 0, false)
    local atual = buffer.readu32(self.arma, 0)
    return if ok and atual ~= 0 and atual ~= self.vazias then atual else nil
end

-- `armas`: as armas estao liberadas; aqui nada e bloqueado nem guardado.
function Desarmado:tick(p, dt, armas)
    if armas then
        return
    end
    local chamar = self.Jogo.chamar
    for _, c in CONTROLES do
        chamar("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, c, true)
    end
    self.espera -= dt
    if self.espera > 0 then
        return
    end
    self.espera = 0.25
    -- arma na mao: guarda, para a mao poder pegar a redea
    if self:arma_da_mao(p) ~= nil then
        chamar("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", p, self.vazias, true, 0, false, false, 4)
        self.Jogo.log("arma guardada para subir, descer ou andar sem arma")
    end
end

return Desarmado
