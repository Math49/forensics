-- Adaptateur esx_ambulancejob, esx_death et esx_policejob.
local Medical = {}

function Medical.isDead(source)
    return Player(source).state.isDead == true
end

function Medical.isHandcuffed(source)
    return Player(source).state.isHandcuffed == true
end

return Medical
