local function notify(description, ntype)
    lib.notify({
        title = Config.Title,
        description = description,
        type = ntype or 'inform'
    })
end

local function normalizePlate(plate)
    if not plate then return nil end
    return (plate:gsub('^%s*(.-)%s*$', '%1')):upper()
end

local function getClosestVehicle()
    local coords = GetEntityCoords(cache.ped)
    local vehicle = cache.vehicle

    if vehicle and vehicle ~= 0 then
        return vehicle
    end

    return lib.getClosestVehicle(coords, Config.ManagementDistance, false)
end

local function getVehicleData()
    local vehicle = getClosestVehicle()

    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then
        notify(('No vehicle found within %.1f meters.'):format(Config.ManagementDistance), 'error')
        return
    end

    local plate = normalizePlate(GetVehicleNumberPlateText(vehicle))
    local netid = NetworkGetNetworkIdFromEntity(vehicle)

    if not plate or plate == '' then
        notify('Unable to read this vehicle plate.', 'error')
        return
    end

    return vehicle, plate, netid
end

local function promptForNewPin(plate)
    local result = lib.inputDialog(('Set Glovebox PIN - %s'):format(plate), {
        {
            type = 'input',
            label = ('New PIN (%d-%d digits)'):format(Config.MinPinLength, Config.MaxPinLength),
            password = true,
            required = true,
            min = Config.MinPinLength,
            max = Config.MaxPinLength
        },
        {
            type = 'input',
            label = 'Confirm PIN',
            password = true,
            required = true,
            min = Config.MinPinLength,
            max = Config.MaxPinLength
        }
    })

    if not result then return end

    local pin = tostring(result[1] or '')
    local confirm = tostring(result[2] or '')

    if pin ~= confirm then
        notify('The PINs do not match.', 'error')
        return
    end

    TriggerServerEvent('ot_glovebox_lock:setPin', plate, pin)
end

local function removePin(plate)
    local result = lib.alertDialog({
        header = 'Remove Glovebox PIN',
        content = ('Remove the glovebox PIN from **%s**?'):format(plate),
        centered = true,
        cancel = true,
        labels = { confirm = 'Remove', cancel = 'Cancel' }
    })

    if result == 'confirm' then
        TriggerServerEvent('ot_glovebox_lock:removePin', plate)
    end
end

local function openManagementMenu()
    local _, plate = getVehicleData()
    if not plate then return end

    local status = lib.callback.await('ot_glovebox_lock:getStatus', false, plate)
    if not status then
        notify('Unable to check glovebox status.', 'error')
        return
    end

    if Config.RequireOwnership and not status.owner then
        notify('You do not own this vehicle.', 'error')
        return
    end

    local lockText = status.locked and 'LOCKED' or 'UNLOCKED'

    lib.registerContext({
        id = 'ot_glovebox_lock_menu',
        title = ('Glovebox Security - %s'):format(plate),
        options = {
            {
                title = status.locked and 'Change Glovebox PIN' or 'Install Glovebox PIN',
                description = status.locked and 'Replace the current security code.' or 'Protect this glovebox with a PIN.',
                icon = 'lock',
                onSelect = function()
                    promptForNewPin(plate)
                end
            },
            {
                title = 'Remove Glovebox PIN',
                description = status.locked and 'Remove the PIN protection from this glovebox.' or 'No PIN is currently installed.',
                icon = 'lock-open',
                disabled = not status.locked,
                onSelect = function()
                    removePin(plate)
                end
            },
            {
                title = 'Security Status',
                description = ('Current status: %s'):format(lockText),
                icon = 'circle-info',
                readOnly = true
            }
        }
    })

    lib.showContext('ot_glovebox_lock_menu')
end

-- ox_inventory usable item export.
-- Item definition uses: client = { export = 'ot_glovebox_lock.useLockKit' }
exports('useLockKit', function(data, slot)
    openManagementMenu()
end)

if Config.EnableCommands then
    RegisterCommand(Config.ManageCommand, function()
        openManagementMenu()
    end, false)

    RegisterCommand(Config.RemoveCommand, function()
        local _, plate = getVehicleData()
        if plate then removePin(plate) end
    end, false)
end

RegisterNetEvent('ot_glovebox_lock:notify', function(description, ntype)
    notify(description, ntype)
end)

RegisterNetEvent('ot_glovebox_lock:requestPin', function(data)
    if not data or not data.plate or not data.inventoryId then return end

    local result = lib.inputDialog(('Locked Glovebox - %s'):format(data.plate), {
        {
            type = 'input',
            label = 'Enter PIN',
            password = true,
            required = true,
            min = Config.MinPinLength,
            max = Config.MaxPinLength
        }
    })

    if not result then return end

    TriggerServerEvent('ot_glovebox_lock:verifyPin', data.plate, tostring(result[1] or ''), data.inventoryId)
end)
