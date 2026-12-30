--!nonstrict
-- HorseInteraction: chamar, criar, montar e desmontar.
-- Fases: nada, carregando, procurando, escolhendo, solto, indo, montando, montado, parando, desmontando.
-- Criacao do cavalo e tempos de montaria adaptados do Ofhorse 1.0.0, (c) keiranross, GPL-3.0.
local Interacao = {}
Interacao.__index = Interacao

local INDO_S = 5.0
local CHEGOU_M = 0.35

function Interacao.novo(cfg, Jogo, Anima, IA, chamada, tamanho)
    return setmetatable({
        cfg = cfg, Jogo = Jogo, anima = Anima, ia = IA, chamada = chamada, tamanho = tamanho, fase = "nada", cavalo = nil, em = 0, lugar = nil,
        antes = {}, soltou = 0, etapa = 0,
    }, Interacao)
end

function Interacao:mudar(fase)
    if self.cfg.log_detalhado then
        self.Jogo.log("fase " .. self.fase .. " > " .. fase)
    end
    self.fase, self.em = fase, 0
end

function Interacao:no_cavalo()
    local f = self.fase
    return f == "montando" or f == "montado" or f == "parando" or f == "desmontando"
end

-- Tecla de chamar. O cavalo que ja existe e so mudado de lugar; so nasce outro se nao houver nenhum.
function Interacao:chamar_cavalo(p)
    local Jogo, cfg = self.Jogo, self.cfg
    if self.fase ~= "nada" and self.fase ~= "solto" then
        return -- montado, montando ou com um cavalo a caminho
    end
    if Jogo.em_veiculo(p) then
        Jogo.avisar(cfg, "Saia do veiculo para chamar o cavalo")
        return
    end
    if not self.chamada:pronta() then
        return
    end
    local x, y, z = Jogo.posicao(p)
    if x == nil then
        return
    end
    local h = self.cavalo
    if h == nil or not Jogo.valido(h) or not Jogo.vivo(h) then
        h = Jogo.cavalos_perto(x, y, z, cfg.distancia_adotar_m)[1]
        if h ~= nil then
            Jogo.cuidar(h)
            self.ia:zerar()
        end
    end
    if h == nil then
        self.lugar = self.chamada:achar_lugar(p, nil)
        if self.lugar == nil then
            Jogo.avisar(cfg, "Sem espaco seguro para o cavalo aqui")
            return
        end
        Jogo.chamar("STREAMING::REQUEST_MODEL", "u64->", Jogo.CAVALO)
        self.tamanho:comecar()
        self:mudar("carregando")
        Jogo.log("trazendo um cavalo")
        return
    end
    self.cavalo = h
    self:mudar("solto")
    if self.chamada:trazer(p, h) then
        self.ia:ficar()
        Jogo.avisar(cfg, "Seu cavalo esta aqui")
    else
        Jogo.avisar(cfg, "Sem espaco seguro para o cavalo aqui")
    end
end

function Interacao:criar(dt)
    local Jogo, l = self.Jogo, self.lugar
    if self.fase == "carregando" then
        if not Jogo.sim("STREAMING::HAS_MODEL_LOADED", "u64->b", Jogo.CAVALO) then
            if self.em > 10 then
                self:mudar("nada")
                Jogo.avisar(self.cfg, "O modelo do cavalo nao carregou")
            end
            return
        end
        self.antes = {}
        for _, h in Jogo.cavalos_perto(l[1], l[2], l[3], 15) do
            self.antes[h] = true
        end
        local ok, r = Jogo.chamar("VISE::_CREATE_PED", "u64,v3,f32->i32", Jogo.CAVALO, l[1], l[2], l[3] + 1.05, l[4])
        if ok and r == 1 then
            self:mudar("procurando")
        elseif not ok or r ~= 0 or self.em > 12 then
            self:mudar("nada")
            Jogo.avisar(self.cfg, "O jogo recusou o cavalo (" .. tostring(r) .. ")")
        end
        return
    end
    if self.fase == "escolhendo" then
        local r = self.tamanho:tick(dt)
        if r == "outro" then
            self:mudar("carregando")
        elseif r == "serve" then
            local h = self.tamanho.h
            self.tamanho.h = nil
            Jogo.cuidar(h)
            self.cavalo = h
            self.ia:zerar()
            self:mudar("solto")
            Jogo.avisar(self.cfg, "Seu cavalo esta aqui")
        end
        return
    end
    for _, h in Jogo.cavalos_perto(l[1], l[2], l[3], 15) do
        if not self.antes[h] then
            self.tamanho:candidato(h)
            self:mudar("escolhendo")
            return
        end
    end
    if self.em > 4 then
        self:mudar("nada")
        Jogo.avisar(self.cfg, "O cavalo nao apareceu, tente de novo")
    end
end

local function ate(Jogo, p, x, y)
    local px, py = Jogo.posicao(p)
    if px == nil or x == nil then
        return math.huge
    end
    return math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
end

function Interacao:andar_ate(p, h, x, y)
    self.Jogo.chamar("TASK::TASK_GO_STRAIGHT_TO_COORD_RELATIVE_TO_ENTITY", "h,h,v3,f32,i32,i32->", p, h, x, y, 0.0, 1.0,
        math.floor(INDO_S * 1000), 0)
end

function Interacao:tentar_montar(p)
    local Jogo = self.Jogo
    if (self.fase ~= "nada" and self.fase ~= "solto") or Jogo.em_veiculo(p) then
        return false
    end
    local x, y, z = Jogo.posicao(p)
    if x == nil then
        return false
    end
    local h = Jogo.cavalos_perto(x, y, z, self.cfg.distancia_montar_m)[1]
    if h == nil then
        return false
    end
    self.chamada:esquecer()
    Jogo.cuidar(h)
    if h ~= self.cavalo then
        self.ia:zerar()
    end
    self.cavalo = h
    Jogo.limpar(h, false)
    Jogo.parar(h)
    self.anima.tam = self.tamanho:medir(h) or 1
    if not self.anima:prontas() then
        if self.anima.completo then
            return false -- ainda carregando: o proximo aperto funciona
        end
        self:sentar(p, h)
        return true
    end
    -- De que lado o jogador esta? As animacoes sobem pela esquerda; vindo da direita, da a volta.
    local d = Jogo.direcao(h) or 0
    local hx, hy = Jogo.posicao(h)
    local rx, ry = x - (hx or x), y - (hy or y)
    local lado = rx * math.cos(d) + ry * math.sin(d)
    local frente = -rx * math.sin(d) + ry * math.cos(d)
    self:mudar("indo")
    if lado > -0.2 then
        self.etapa = if frente > -0.4 then 1.9 else -2.1
        self:andar_ate(p, h, -0.3, self.etapa)
    else
        self.etapa = 0
        self:andar_ate(p, h, self.anima.AO_LADO.x, self.anima.AO_LADO.y)
    end
    return true
end

function Interacao:sentar(p, h)
    if not self.anima:prender(p, h) then
        self:mudar("solto")
        return
    end
    self.Jogo.colisao_entre(p, h, false)
    self.anima:sentar(p)
    self.soltou = 0
    self:mudar("montado")
    self.Jogo.log("montado")
end

function Interacao:montar_agora(p, h)
    local Jogo, A = self.Jogo, self.anima
    Jogo.limpar(p, false)
    if not A:prender(p, h, A.caminho(0, false)) then
        self:mudar("solto")
        return
    end
    Jogo.colisao_entre(p, h, false)
    A:comecar_montar(p)
    self.soltou = 0
    self:mudar("montando")
end

-- Pedido do jogador. Em movimento, o cavalo para primeiro.
function Interacao:pedir_desmontar()
    if self.fase == "montado" then
        self:mudar("parando")
    end
end

function Interacao:desmontar_agora(p)
    if self.anima.completo then
        self.Jogo.parar(self.cavalo)
        self.anima:comecar_desmontar(p)
        self:mudar("desmontando")
    else
        self:sair(p, "desceu")
    end
end

-- Solta o jogador ja, em pe ao lado do cavalo quando der.
function Interacao:sair(p, motivo)
    local Jogo, h = self.Jogo, self.cavalo
    self.anima:soltar_pose()
    local x, y, d = nil, nil, nil
    if h ~= nil and Jogo.valido(h) then
        local lado = self.anima.AO_LADO
        x, y = Jogo.ponto_relativo(h, lado.x - 0.15, lado.y, 0)
        d = Jogo.direcao(h)
    end
    self.anima:largar(p)
    if x ~= nil and Jogo.vivo(p) then
        local _, _, z = Jogo.posicao(p)
        local chao = if z ~= nil then Jogo.chao(x, y, z + 0.5) else nil
        if z ~= nil then
            Jogo.colocar(p, x, y, if chao ~= nil then chao + 1.0 else z)
        end
        if d ~= nil then
            Jogo.virar(p, d - math.pi / 2)
        end
    end
    if h ~= nil and Jogo.valido(h) then
        Jogo.colisao_entre(p, h, true)
        Jogo.ritmo(h, nil)
        if Jogo.vivo(h) then
            Jogo.parar(h)
        end
        self.ia:ficar()
        self:mudar("solto")
    else
        self.cavalo = nil
        self:mudar("nada")
    end
    Jogo.log("fora do cavalo: " .. motivo)
end

-- Fases com tempo. Devolve false quando nao e assunto deste modulo.
function Interacao:tick(p, dt, mexeu)
    local Jogo, A = self.Jogo, self.anima
    self.em += dt
    local f, h = self.fase, self.cavalo
    if f == "nada" then
        return
    end
    if f == "carregando" or f == "procurando" or f == "escolhendo" then
        self:criar(dt)
        return
    end
    if h == nil or not Jogo.existe(h) or not Jogo.vivo(h) then
        local morreu = h ~= nil and Jogo.valido(h) and not Jogo.vivo(h)
        if self:no_cavalo() then
            self:sair(p, if morreu then "o cavalo morreu" else "o cavalo sumiu")
        end
        if morreu then
            Jogo.soltar(h)
        end
        self.cavalo = nil
        self:mudar("nada")
        Jogo.avisar(self.cfg, if morreu then "Seu cavalo morreu" else "Seu cavalo se perdeu. Chame outro")
        return
    end
    if self:no_cavalo() and not Jogo.vivo(p) then
        self:sair(p, "o jogador morreu")
        return
    end

    if f == "indo" then
        if mexeu and self.em > 0.4 then
            Jogo.limpar(p, false)
            self:mudar("solto")
            return
        end
        if self.etapa ~= 0 then
            local x, y = Jogo.ponto_relativo(h, -0.3, self.etapa, 0)
            if ate(Jogo, p, x, y) <= 0.6 or self.em >= INDO_S then
                self.etapa = 0
                self.em = 0.5
                self:andar_ate(p, h, A.AO_LADO.x, A.AO_LADO.y)
            end
            return
        end
        local x, y = Jogo.ponto_relativo(h, A.AO_LADO.x, A.AO_LADO.y, 0)
        local falta = ate(Jogo, p, x, y)
        if falta <= CHEGOU_M or (self.em >= INDO_S and falta <= 1.2) then
            self:montar_agora(p, h)
        elseif self.em >= INDO_S then
            Jogo.limpar(p, false)
            self:mudar("solto")
            Jogo.avisar(self.cfg, "Nao deu para chegar ao lado do cavalo")
        end
    elseif f == "montando" then
        A:prender(p, h, A.caminho(self.em / A.MONTAR_S, false))
        if self.em >= A.MONTAR_S - A.ENTREGA_S then
            A:prender(p, h)
            A:sentar(p)
            self:mudar("montado")
            Jogo.log("montado")
        end
    elseif f == "desmontando" then
        A:prender(p, h, A.caminho(self.em / A.MONTAR_S, true))
        if self.em >= A.MONTAR_S then
            self:sair(p, "desceu")
        end
    elseif f == "montado" or f == "parando" then
        if not A:preso(p, h) then
            self.soltou += 1
            if self.soltou >= 3 then
                self:sair(p, "o jogo soltou o jogador 3 vezes")
                return
            end
            A:prender(p, h)
            A:sentar(p)
        end
    end
end

return Interacao
