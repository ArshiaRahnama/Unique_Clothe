fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'Unique_Clothe'
author 'Arshia'
description 'Clothing shop and wardrobe for ESX and QBCore'
version '2.0.0'
license 'AGPL-3.0-only'

ui_page 'ui/index.html'

dependency 'oxmysql'

shared_scripts {
    'config.lua',
    'locales/*.lua',
    'shared/locale.lua',
    'data/clothes.lua',
    'shared/clothes.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/wardrobe.lua',
    'client/shop.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'bridge/server.lua',
    'server/main.lua',
}

files {
    'ui/**',
}
