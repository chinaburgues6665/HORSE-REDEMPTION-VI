--!nonstrict
-- HorseAI: o cavalo quando ninguem monta e o humor dele. Solto, ele fica parado:
-- ate a 0.4.3 ele seguia o jogador e passeava, e isso fazia o vai e volta.
local IA = {}
IA.__index = IA

function IA.novo(cfg, Jogo)
    return setmetatable({
        cfg = cfg, Jogo = Jogo, andou = 0, ordem = nil,
        agitacao = 0, vida = nil, olhou_ha = 0, renovou_ha = 0,
    }, IA)
end

function IA:zerar()
    self:ficar()
    self.agitacao, self.vida, self.susto_fora = 0, nil, 0
end

-- Vale dar de novo a ordem de ficar parado.
function IA:ficar()
    self.ordem, self.andou = nil, 0
end

-- Humor: devolve "empinar" quando o susto e grande. Vale montado ou solto.
-- Susto vindo de outro mod (tiro perto, por exemplo), de 0 a 1.
function IA:assustar(quanto)
    self.susto_fora = math.max(self.susto_fora or 0, math.clamp(quanto, 0, 1))
end

function IA:humor(h, dt)
    self.renovou_ha += dt
    if self.renovou_ha >= 60 then
        self.renovou_ha = 0
        self.Jogo.manter(h) -- para o jogo nao apagar o cavalo
    end
    self.agitacao = math.max(0, self.agitacao - dt / 20)
    self.olhou_ha += dt
    if not self.cfg.assusta or self.olhou_ha < 0.25 then
        return nil
    end
    self.olhou_ha = 0
    local susto = 0
    local vida = self.Jogo.vida(h)
    if vida ~= nil then
        if self.vida ~= nil and vida < self.vida then
            susto = 0.5
        end
        self.vida = vida
    end
    local x, y, z = self.Jogo.posicao(h)
    if x ~= nil and self.Jogo.explosao_perto(x, y, z, 25) then
        susto = 0.7
    end
    susto, self.susto_fora = math.max(susto, self.susto_fora or 0), 0
    if susto > 0 then
        local antes = self.agitacao
        self.agitacao = math.min(1, antes + susto)
        if antes < 0.6 and self.agitacao >= 0.6 then
            return "empinar"
        end
    end
    return nil
end

-- Quanto ele obedece as redeas: 1 calmo, 0.6 em panico.
function IA:obediencia()
    return 1 - 0.4 * self.agitacao
end

-- Parado de verdade. No jogo, depois de seguir o jogador, a ordem de ficar parado nao bastou: o cavalo continuou
-- a ate 6,5 m/s (log da 0.7.1). Entao: ordem de parar, freio em menos de um segundo e posicao presa.
-- `ja`: perto demais do jogador, prende neste quadro.
local FREIO_S, PARADO_MS = 0.6, 0.25
function IA:quieto(h, dt, ja)
    local Jogo = self.Jogo
    if self.prende ~= h then
        self.prende, self.prende_ha = h, 0
        Jogo.parar(h)
        if not ja then
            return
        end
    end
    if Jogo.seguro(h) then
        return
    end
    self.prende_ha += dt
    local ms = Jogo.velocidade(h) or 0
    if ja or ms <= PARADO_MS or self.prende_ha >= FREIO_S then
        Jogo.parado_ja(h)
        Jogo.segurar(h, true)
        Jogo.log(string.format("parado: preso no lugar depois de %.1f s, vinha a %.1f m/s", self.prende_ha, ms))
    else
        Jogo.frear(h, math.exp(-dt / 0.18))
    end
end

-- Vai andar de novo (seguir, montaria, chamada).
function IA:largar(h)
    self.prende = nil
    if h ~= nil then
        self.Jogo.segurar(h, false)
    end
end

-- Chamado so com o cavalo solto e sem seguir. Uma ordem de ficar parado; se sair andando sozinho, prende.
function IA:solto(h, dt)
    local Jogo = self.Jogo
    if self.prende == h then
        self:quieto(h, dt)
        return
    end
    self.andou = if (Jogo.velocidade(h) or 0) > 0.5 then self.andou + dt else 0
    if self.ordem == nil then
        self.ordem, self.andou = "parado", 0
        Jogo.parar(h)
    elseif self.andou >= 1 then
        self.andou = 0
        self:quieto(h, dt)
    end
end

return IA
