fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'forensics'
description 'Police scientifique : sang, empreintes, douilles, labos SAPD et SAMD, nettoyeurs'
version '0.6.0'

shared_script '@ox_lib/init.lua'

client_script 'client/main.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua'
}

-- Seuls ces fichiers partent chez les joueurs. La configuration serveur n'y figure pas.
ui_page 'web/index.html'

files {
    'config/client.lua',
    'client/**/*.lua',
    'web/**/*',
    'locales/*.json'
}

dependencies {
    '/onesync',
    'es_extended',
    'ox_lib',
    'oxmysql',
    'ox_inventory',
    'ox_target'
}
