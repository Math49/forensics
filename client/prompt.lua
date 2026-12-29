-- Invite « [E] » partagée : une seule à la fois, pour que la touche ne serve jamais à deux choses.
local Prompt = {}

local holder

---@param text string? rien pour la retirer
---@return boolean vrai si cette invite est bien celle affichée
function Prompt.set(owner, text, icon)
    if holder and holder ~= owner then return false end
    if text and not holder then
        holder = owner
        lib.showTextUI(text, { icon = icon })
    elseif not text and holder then
        holder = nil
        lib.hideTextUI()
    end
    return text ~= nil
end

return Prompt
