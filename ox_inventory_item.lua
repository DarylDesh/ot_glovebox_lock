-- Add this entry inside ox_inventory/data/items.lua
-- The image field is optional. A matching PNG is included in this resource package.

['glovebox_lockkit'] = {
    label = 'Glovebox Lock Kit',
    weight = 250,
    stack = false,
    close = true,
    consume = 0,
    description = 'Electronic security device used to install or manage a PIN lock on a vehicle glovebox.',
    client = {
        image = 'glovebox_lockkit.png',
        export = 'ot_glovebox_lock.useLockKit'
    }
},
