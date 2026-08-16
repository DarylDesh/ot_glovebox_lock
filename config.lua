Config = {}

-- 'qbox' = qbx_core
-- 'qb'   = qb-core
-- 'none' = allow anyone with access to the vehicle to set/remove the PIN
Config.Framework = 'qbox'

-- Restrict who can create/change/remove a glovebox PIN.
Config.RequireOwnership = true

-- Standard QBCore/Qbox player vehicle table defaults.
Config.VehicleTable = 'player_vehicles'
Config.PlateColumn = 'plate'
Config.OwnerColumn = 'citizenid'

-- Inventory item used to manage glovebox locks.
Config.RequireManagementItem = true
Config.ManagementItem = 'glovebox_lockkit'

-- Keep the item after use. If false, one kit is removed when a NEW lock is installed.
Config.ReusableManagementItem = true

-- Commands can be kept as an admin/testing fallback.
-- When RequireManagementItem is true, the server still requires the item.
Config.EnableCommands = false
Config.ManageCommand = 'gloveboxcode'
Config.RemoveCommand = 'removegloveboxcode'

-- PIN rules
Config.MinPinLength = 4
Config.MaxPinLength = 6
Config.DigitsOnly = true

-- How long a successful unlock remains valid for that player + plate.
-- Set to 0 to require the PIN every single time.
Config.UnlockSeconds = 120

-- Wrong-code protection
Config.MaxAttempts = 5
Config.LockoutSeconds = 60

-- Maximum distance from the vehicle when managing a code.
Config.ManagementDistance = 4.0

-- If true, owners can change an existing PIN without knowing the old PIN.
Config.OwnerCanResetPin = true

Config.Title = 'Glovebox Security'
Config.Debug = false
