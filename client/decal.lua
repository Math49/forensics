-- Images posées à plat sur une surface du jeu : taches de sang, résidu de javel, douilles.
local Decal = {}

local DICTIONARY = 'forensics'
local loaded = false

function Decal.load()
    if loaded then return end
    loaded = true
    local dictionary = CreateRuntimeTxd(DICTIONARY)
    for _, name in ipairs({ 'stain1', 'stain2', 'stain3', 'stain4', 'chemical', 'casing' }) do
        CreateRuntimeTextureFromImage(dictionary, name, ('web/images/%s.png'):format(name))
    end
end

---Trouve le vrai sol sous une position donnée par le serveur
---@return vector3 point, vector3 normal
function Decal.settle(coords, below)
    local from = coords + vec3(0.0, 0.0, 0.6)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, from.x, from.y, from.z - (below or 2.0), 1 + 16, cache.ped, 4)
    local _, hit, point, normal = GetShapeTestResult(ray)
    if hit ~= 1 then point, normal = coords, vec3(0.0, 0.0, 1.0) end
    return point + normal * 0.015, normal
end

---@param color number[] rouge, vert, bleu
function Decal.draw(texture, point, normal, turn, size, color, alpha)
    -- Deux axes dans le plan de la surface, tournés au hasard
    local helper = math.abs(normal.z) > 0.9 and vec3(1.0, 0.0, 0.0) or vec3(0.0, 0.0, 1.0)
    local a = norm(cross(normal, helper))
    local b = cross(normal, a)
    local x = (a * math.cos(turn) + b * math.sin(turn)) * size
    local y = (b * math.cos(turn) - a * math.sin(turn)) * size
    local p1, p2, p3, p4 = point - x - y, point + x - y, point + x + y, point - x + y

    local function triangle(q1, q2, q3, u1, v1, u2, v2, u3, v3)
        DrawSpritePoly(q1.x, q1.y, q1.z, q2.x, q2.y, q2.z, q3.x, q3.y, q3.z, color[1], color[2], color[3], alpha,
            DICTIONARY, texture, u1, v1, 1.0, u2, v2, 1.0, u3, v3, 1.0)
    end
    -- Le jeu ne montre qu'une face : on dessine les deux sens.
    triangle(p1, p2, p3, 0.0, 0.0, 1.0, 0.0, 1.0, 1.0)
    triangle(p1, p3, p4, 0.0, 0.0, 1.0, 1.0, 0.0, 1.0)
    triangle(p3, p2, p1, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0)
    triangle(p4, p3, p1, 0.0, 1.0, 1.0, 1.0, 0.0, 0.0)
end

return Decal
