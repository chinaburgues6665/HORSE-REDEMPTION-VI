-- Calcula bracos e dedos do clipe com HorseHands e as medidas que o mod leu do personagem no jogo (vise.log, 2026-12-29).
-- Chamado por ajustar_animacao.py, que junta este arquivo ao modulo Maos e a tabela DADOS.
local M = Maos.mat
local base0 = DADOS.dedos
for d = 1, 4 do
    base0["Finger" .. d .. "0"] = Maos.palma_reta(d)
end
local o = { Forearm = { 0.308, 0, 0 }, Hand = { 0.266, 0, 0 },
    Finger00 = { 0.0129, 0.0285, 0.0174 }, Finger01 = { 0.0541, 0, 0 }, Finger02 = { 0.0332, 0, 0 },
    Finger10 = { 0.0184, 0.0238, -0.0022 }, Finger11 = { 0.0752, 0, 0 }, Finger12 = { 0.0473, 0, 0 }, Finger13 = { 0.0259, 0, 0 },
    Finger20 = { 0.0233, 0.0099, -0.0053 }, Finger21 = { 0.0717, 0, 0 }, Finger22 = { 0.0503, 0, 0 }, Finger23 = { 0.0313, 0, 0 },
    Finger30 = { 0.0230, -0.0060, -0.0072 }, Finger31 = { 0.0660, 0, 0 }, Finger32 = { 0.0479, 0, 0 }, Finger33 = { 0.0301, 0, 0 },
    Finger40 = { 0.0207, -0.0223, -0.0011 }, Finger41 = { 0.0619, 0, 0 }, Finger42 = { 0.0392, 0, 0 }, Finger43 = { 0.0224, 0, 0 } }
MEDIDAS = o
local function sai(...)
    print("Q", ...)
end
if DADOS.clipes then
    local punho, palma, dedos = Maos.punho(o, base0)
    for nome, q in punho do
        sai("dedo", nome, q[1], q[2], q[3], q[4])
    end
    print("polegar a", dedos[0].falta * 100, "cm")
    for clipe, lados in DADOS.clipes do
        for lado, quadros in lados do
            for i, f in quadros do
                local g = Maos.braco(o, palma, f.ombro, f.alvo, f.C)
                for _, osso in { "UpperArm", "Forearm", "Hand" } do
                    local q = g[osso]
                    if lado == "R" then
                        q = M.espelha_q(q)
                    end
                    sai(clipe, lado .. "_" .. osso, i, q[1], q[2], q[3], q[4])
                end
            end
        end
    end
end
