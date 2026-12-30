--!nonstrict
-- HorseCoatVisual: mostra a sujeira no cavalo (a umidade e do HorseWetness), com as funcoes do proprio jogo. Nao troca modelo nem textura.
local Visual = {}
Visual.__index = Visual

function Visual.novo(cfg, Jogo)
    return setmetatable({ cfg = cfg, Jogo = Jogo, avisou = {} }, Visual)
end

function Visual:zerar()
    self.ha, self.roupa, self.pacote, self.confere = 9, -1, {}, nil
end

function Visual:por(h, codigo)
    self.Jogo.chamar("PED::APPLY_PED_DAMAGE_PACK", "h,u32,f32,f32->", h, codigo, 1, 1)
end

function Visual:tirar(h, codigo)
    self.Jogo.chamar("PED::_CLEAR_PED_SPECIFIC_DAMAGE_PACK", "h,u32,b->", h, codigo, false)
end

-- O que o jogo diz que o cavalo tem agora
function Visual:leitura(h)
    local J = self.Jogo
    local _, d = J.chamar("PED::_GET_PED_DIRT_LEVEL", "h->f32", h)
    return tonumber(d) or -1, J.sim("PED::_IS_MUDDY_PED", "h->b", h)
end

function Visual:marca(h, nome, codigo, valor, liga, desliga)
    if codigo == 0 then
        return
    end
    local tem = self.pacote[nome] == true
    if not tem and valor >= liga then
        self.pacote[nome] = true
        self:tirar(h, codigo)
        self:por(h, codigo)
        if not self.avisou[nome] then
            self.avisou[nome] = true
            self.confere = { nome = nome, em = 0 }
        end
    elseif tem and valor < desliga then
        self.pacote[nome] = nil
        self:tirar(h, codigo)
    end
end

-- sujo, lama: 0..1
function Visual:tick(h, dt, sujo, lama)
    self.ha += dt
    if self.confere then
        self.confere.em += dt
        if self.confere.em > 1 then
            local d, m = self:leitura(h)
            self.Jogo.log(string.format("marca de %s aplicada; o jogo responde: sujeira %.2f, enlameado %s", self.confere.nome, d, tostring(m)))
            self.confere = nil
        end
    end
    if self.ha < 0.5 then
        return
    end
    self.ha = 0
    if self.cfg.visual_sujeira then
        if math.abs(sujo - self.roupa) > 0.03 or (sujo == 0 and self.roupa > 0) then
            self.roupa = sujo
            self.Jogo.chamar("PED::_SET_OUTFIT_DIRT_LEVEL", "h,f32->", h, sujo)
            if sujo <= 0 then
                self.Jogo.chamar("PED::CLEAR_PED_ENV_DIRT", "h->", h)
            end
        end
        self:marca(h, "poeira", self.cfg.pacote_poeira, sujo, 0.22, 0.12)
        self:marca(h, "lama", self.cfg.pacote_lama, lama, 0.35, 0.2)
    end
end

function Visual:limpar_tudo(h)
    self.Jogo.chamar("PED::_SET_OUTFIT_DIRT_LEVEL", "h,f32->", h, 0)
    self:tirar(h, self.cfg.pacote_poeira)
    self:tirar(h, self.cfg.pacote_lama)
    self.Jogo.chamar("PED::CLEAR_PED_ENV_DIRT", "h->", h)
    self:zerar()
end

return Visual
