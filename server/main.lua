local QBCore
local unlocks = {}
local attempts = {}
local promptCooldown = {}

local function debugPrint(...)
    if Config.Debug then
        print('[ot_glovebox_lock]', ...)
    end
end

local function normalizePlate(plate)
    if not plate then return nil end
    plate = tostring(plate):gsub('^%s*(.-)%s*$', '%1'):upper()
    return plate ~= '' and plate or nil
end

-- ox_inventory glovebox IDs are commonly plate-derived.
-- This accepts raw plates as well as IDs prefixed with "glove".
local function plateFromInventoryId(inventoryId)
    if type(inventoryId) == 'table' then
        inventoryId = inventoryId.id or inventoryId.plate or inventoryId.netid
    end

    if type(inventoryId) ~= 'string' then return nil end

    local value = inventoryId
    value = value:gsub('^glovebox[%-%_:]?', '')
    value = value:gsub('^glove[%-%_:]?', '')
    return normalizePlate(value)
end

local function validPin(pin)
    pin = tostring(pin or '')

    if #pin < Config.MinPinLength or #pin > Config.MaxPinLength then
        return false
    end

    if Config.DigitsOnly and not pin:match('^%d+$') then
        return false
    end

    return true
end

local function getCitizenId(source)
    if Config.Framework == 'qbox' then
        local ok, player = pcall(function()
            return exports.qbx_core:GetPlayer(source)
        end)

        if ok and player and player.PlayerData then
            return player.PlayerData.citizenid
        end
    elseif Config.Framework == 'qb' then
        if not QBCore then
            QBCore = exports['qb-core']:GetCoreObject()
        end

        local player = QBCore.Functions.GetPlayer(source)
        if player and player.PlayerData then
            return player.PlayerData.citizenid
        end
    elseif Config.Framework == 'none' then
        return GetPlayerIdentifierByType(source, 'license')
    end
end

local function ownsVehicle(source, plate)
    if not Config.RequireOwnership or Config.Framework == 'none' then
        return true
    end

    local citizenid = getCitizenId(source)
    if not citizenid then
        return false
    end

    -- Table/column names come only from server config, never from player input.
    local sql = ('SELECT 1 FROM `%s` WHERE UPPER(TRIM(`%s`)) = ? AND `%s` = ? LIMIT 1')
        :format(Config.VehicleTable, Config.PlateColumn, Config.OwnerColumn)

    return MySQL.scalar.await(sql, { plate, citizenid }) ~= nil
end

local function hasLock(plate)
    return MySQL.scalar.await(
        'SELECT 1 FROM `ot_glovebox_locks` WHERE `plate` = ? LIMIT 1',
        { plate }
    ) ~= nil
end

local function unlockedKey(source, plate)
    return ('%s:%s'):format(source, plate)
end

local function isTemporarilyUnlocked(source, plate)
    if Config.UnlockSeconds <= 0 then return false end

    local expires = unlocks[unlockedKey(source, plate)]
    if not expires then return false end

    if expires <= os.time() then
        unlocks[unlockedKey(source, plate)] = nil
        return false
    end

    return true
end

local function grantUnlock(source, plate)
    if Config.UnlockSeconds > 0 then
        unlocks[unlockedKey(source, plate)] = os.time() + Config.UnlockSeconds
    end
end

local function attemptKey(source, plate)
    return ('%s:%s'):format(source, plate)
end

local function getAttemptState(source, plate)
    local key = attemptKey(source, plate)
    local state = attempts[key]

    if not state then
        state = { count = 0, lockedUntil = 0 }
        attempts[key] = state
    end

    if state.lockedUntil > 0 and state.lockedUntil <= os.time() then
        state.count = 0
        state.lockedUntil = 0
    end

    return state
end

local function notify(source, text, ntype)
    TriggerClientEvent('ot_glovebox_lock:notify', source, text, ntype)
end

local function hasManagementItem(source)
    if not Config.RequireManagementItem then
        return true
    end

    local count = exports.ox_inventory:Search(source, 'count', Config.ManagementItem) or 0
    return count > 0
end

local function requireManagementItem(source)
    if hasManagementItem(source) then
        return true
    end

    notify(source, ('You need a %s to manage glovebox security.'):format(Config.ManagementItem), 'error')
    return false
end

lib.callback.register('ot_glovebox_lock:getStatus', function(source, plate)
    plate = normalizePlate(plate)
    if not plate then return nil end

    return {
        locked = hasLock(plate),
        owner = ownsVehicle(source, plate),
        hasItem = hasManagementItem(source)
    }
end)

RegisterNetEvent('ot_glovebox_lock:setPin', function(plate, pin)
    local source = source
    plate = normalizePlate(plate)
    pin = tostring(pin or '')

    if not plate or not validPin(pin) then
        notify(source, ('PIN must be %d-%d%s.'):format(
            Config.MinPinLength,
            Config.MaxPinLength,
            Config.DigitsOnly and ' digits' or ' characters'
        ), 'error')
        return
    end

    if not requireManagementItem(source) then
        return
    end

    if not ownsVehicle(source, plate) then
        notify(source, 'You do not own this vehicle.', 'error')
        return
    end

    local wasLocked = hasLock(plate)

    if wasLocked and not Config.OwnerCanResetPin then
        notify(source, 'This glovebox already has a PIN and owner reset is disabled.', 'error')
        return
    end

    local owner = getCitizenId(source) or 'unknown'

    -- The plain PIN is never stored. MySQL creates a random salt and SHA-256 hash.
    MySQL.query.await([[
        INSERT INTO `ot_glovebox_locks` (`plate`, `owner_id`, `salt`, `pin_hash`)
        VALUES (?, ?, LOWER(HEX(RANDOM_BYTES(16))), '')
        ON DUPLICATE KEY UPDATE
            `owner_id` = VALUES(`owner_id`),
            `salt` = LOWER(HEX(RANDOM_BYTES(16))),
            `pin_hash` = ''
    ]], { plate, owner })

    MySQL.update.await([[
        UPDATE `ot_glovebox_locks`
        SET `pin_hash` = SHA2(CONCAT(?, `salt`), 256),
            `updated_at` = CURRENT_TIMESTAMP
        WHERE `plate` = ?
    ]], { pin, plate })

    unlocks[unlockedKey(source, plate)] = nil
    attempts[attemptKey(source, plate)] = nil

    if Config.RequireManagementItem and not Config.ReusableManagementItem and not wasLocked then
        exports.ox_inventory:RemoveItem(source, Config.ManagementItem, 1)
    end

    notify(source, ('Glovebox PIN set for %s.'):format(plate), 'success')
    debugPrint(('PIN set for %s by %s'):format(plate, source))
end)

RegisterNetEvent('ot_glovebox_lock:removePin', function(plate)
    local source = source
    plate = normalizePlate(plate)
    if not plate then return end

    if not requireManagementItem(source) then
        return
    end

    if not ownsVehicle(source, plate) then
        notify(source, 'You do not own this vehicle.', 'error')
        return
    end

    local changed = MySQL.update.await(
        'DELETE FROM `ot_glovebox_locks` WHERE `plate` = ?',
        { plate }
    )

    unlocks[unlockedKey(source, plate)] = nil
    attempts[attemptKey(source, plate)] = nil

    if changed and changed > 0 then
        notify(source, ('Glovebox PIN removed from %s.'):format(plate), 'success')
    else
        notify(source, 'This glovebox does not have a PIN.', 'inform')
    end
end)

RegisterNetEvent('ot_glovebox_lock:verifyPin', function(plate, pin, inventoryId)
    local source = source
    plate = normalizePlate(plate)
    pin = tostring(pin or '')

    if not plate or type(inventoryId) ~= 'string' then return end

    -- Do not trust the client to choose a different plate than the inventory being opened.
    local inventoryPlate = plateFromInventoryId(inventoryId)
    if inventoryPlate ~= plate then
        debugPrint(('Rejected mismatched inventory ID from %s: %s / %s'):format(source, plate, inventoryId))
        return
    end

    local state = getAttemptState(source, plate)

    if state.lockedUntil > os.time() then
        local remaining = state.lockedUntil - os.time()
        notify(source, ('Too many wrong attempts. Try again in %d seconds.'):format(remaining), 'error')
        return
    end

    if not validPin(pin) then
        notify(source, 'Invalid PIN format.', 'error')
        return
    end

    local matched = MySQL.scalar.await([[
        SELECT 1
        FROM `ot_glovebox_locks`
        WHERE `plate` = ?
          AND `pin_hash` = SHA2(CONCAT(?, `salt`), 256)
        LIMIT 1
    ]], { plate, pin })

    if not matched then
        state.count = state.count + 1

        if state.count >= Config.MaxAttempts then
            state.count = 0
            state.lockedUntil = os.time() + Config.LockoutSeconds
            notify(source, ('Too many wrong attempts. Locked for %d seconds.'):format(Config.LockoutSeconds), 'error')
        else
            notify(source, ('Incorrect PIN. %d attempt(s) remaining.'):format(Config.MaxAttempts - state.count), 'error')
        end

        return
    end

    attempts[attemptKey(source, plate)] = nil
    grantUnlock(source, plate)

    -- This is deliberately server-side and only runs after verification.
    exports.ox_inventory:forceOpenInventory(source, 'glovebox', inventoryId)
end)

CreateThread(function()
    exports.ox_inventory:registerHook('openInventory', function(payload)
        if payload.inventoryType ~= 'glovebox' then
            return
        end

        local source = payload.source
        local inventoryId = payload.inventoryId
        local plate = plateFromInventoryId(inventoryId)

        if not plate then
            debugPrint('Could not determine plate from glovebox inventory:', tostring(inventoryId))
            return
        end

        if not hasLock(plate) then
            return
        end

        if isTemporarilyUnlocked(source, plate) then
            return
        end

        local state = getAttemptState(source, plate)
        if state.lockedUntil > os.time() then
            local remaining = state.lockedUntil - os.time()
            notify(source, ('Glovebox temporarily locked. Try again in %d seconds.'):format(remaining), 'error')
            return false
        end

        -- Stop repeated prompts if the inventory key is spammed.
        local key = unlockedKey(source, plate)
        local now = GetGameTimer()
        if not promptCooldown[key] or (now - promptCooldown[key]) > 1500 then
            promptCooldown[key] = now
            TriggerClientEvent('ot_glovebox_lock:requestPin', source, {
                plate = plate,
                inventoryId = inventoryId
            })
        end

        return false
    end, {
        print = Config.Debug
    })

    print(('[ot_glovebox_lock] Started. Framework: %s'):format(Config.Framework))
end)

AddEventHandler('playerDropped', function()
    local source = source
    local prefix = tostring(source) .. ':'

    for key in pairs(unlocks) do
        if key:sub(1, #prefix) == prefix then
            unlocks[key] = nil
        end
    end

    for key in pairs(attempts) do
        if key:sub(1, #prefix) == prefix then
            attempts[key] = nil
        end
    end

    for key in pairs(promptCooldown) do
        if key:sub(1, #prefix) == prefix then
            promptCooldown[key] = nil
        end
    end
end)
