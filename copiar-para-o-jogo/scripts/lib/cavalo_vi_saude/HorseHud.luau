--!nonstrict
-- HorseHud: as barras na tela. Roda na hora do desenho, onde o jogo nao pode ser consultado: so le o que o tick deixou.
local Hud = {}

function Hud.novo(cfg, relogio)
    local self = { ver = false, em = -1, saude = 100, folego = 1 }
    if not cfg.barras or vise.ui == nil or vise.ui.on_hud == nil then
        return self
    end
    local mostra = { saude = 100, folego = 1 }
    vise.ui.on_hud(function()
        if not self.ver or relogio() - self.em > 0.3 then -- sem tick recente: pausa ou cena
            return
        end
        local w, h = vise.ui.viewport_size()
        if w <= 0 then
            return
        end
        local k = h / 1080 * cfg.barras_tamanho
        local largo, alto = 220 * k, 9 * k
        local x, y = w * cfg.barras_x - largo, h * cfg.barras_y - 50 * k
        mostra.saude += (self.saude - mostra.saude) * 0.15
        mostra.folego += (self.folego - mostra.folego) * 0.15
        local function barra(nome, parte, linha, r, g, b)
            local by = y + linha * 25 * k
            vise.ui.draw_text_px(x, by - 15 * k, nome, 12 * k, 1, 1, 1, 0.85, 1, 0)
            vise.ui.draw_rect(x, by, largo, alto, 0, 0, 0, 0.5, 3 * k)
            local cheio = largo * math.clamp(parte, 0, 1)
            if cheio > 1 then
                vise.ui.draw_rect(x, by, cheio, alto, r, g, b, 0.95, 3 * k)
            end
        end
        if self.saude < 25 then
            barra("SAÚDE", mostra.saude / 100, 0, 0.90, 0.20, 0.16)
        else
            barra("SAÚDE", mostra.saude / 100, 0, 0.42, 0.76, 0.36)
        end
        if self.esgotado then
            barra("FÔLEGO", mostra.folego, 1, 0.90, 0.45, 0.15)
        else
            barra("FÔLEGO", mostra.folego, 1, 0.95, 0.78, 0.25)
        end
    end)
    return self
end

return Hud
