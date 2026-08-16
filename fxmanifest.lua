fx_version '1.2.0'
game 'gta5'

author 'Overtime RP'
description 'PIN-protected vehicle gloveboxes for ox_inventory'
version '1.2.0'

lua54 'yes'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua'
}

dependencies {
    'ox_lib',
    'ox_inventory',
    'oxmysql'
}
