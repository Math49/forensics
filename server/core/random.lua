local Random = {}

local HEX = '0123456789abcdef'

function Random.hex(length)
    local out = {}
    for i = 1, length do
        local n = math.random(16)
        out[i] = HEX:sub(n, n)
    end
    return table.concat(out)
end

---Liste de 1 à n dans un ordre aléatoire
function Random.shuffled(n)
    local list = {}
    for i = 1, n do list[i] = i end
    for i = n, 2, -1 do
        local j = math.random(i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end

return Random
