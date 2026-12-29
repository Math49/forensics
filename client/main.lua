lib.locale()

require 'client.gloves'
require 'client.collect'
require 'client.stations'
require 'client.uv'
require 'client.draw'
require 'client.shots'
require 'client.casings'
require 'client.gsr'
require 'client.clean'
require 'client.contracts'
require 'client.staff'

-- Main posée sur une portière, même verrouillée. Le serveur vérifie la distance.
CreateThread(function()
    local touched

    while true do
        local vehicle = cache.vehicle and 0 or GetVehiclePedIsTryingToEnter(cache.ped)

        if vehicle ~= 0 then
            if touched ~= vehicle and NetworkGetEntityIsNetworked(vehicle) then
                touched = vehicle
                TriggerServerEvent('forensics:door', VehToNet(vehicle), GetSeatPedIsTryingToEnter(cache.ped))
            end
        else
            touched = nil
        end

        Wait(300)
    end
end)

CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(500) end
    TriggerServerEvent('forensics:ready')
end)
