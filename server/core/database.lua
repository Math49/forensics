local Database = {}

-- Toujours ajouter à la fin, ne jamais modifier un fichier déjà appliqué.
local MIGRATIONS = {
    '001_socle',
    '002_empreintes',
    '003_sang',
    '004_nettoyeurs',
    '005_reglage'
}

function Database.migrate()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS forensic_migrations (
            name VARCHAR(64) PRIMARY KEY,
            applied_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )
    ]])

    local done = {}
    for _, row in ipairs(MySQL.query.await('SELECT name FROM forensic_migrations')) do
        done[row.name] = true
    end

    for _, name in ipairs(MIGRATIONS) do
        if not done[name] then
            local sql = LoadResourceFile(cache.resource, ('sql/%s.sql'):format(name))
            if not sql then error(('migration introuvable : %s'):format(name)) end

            sql = sql:gsub('%-%-[^\n]*', '')
            for statement in sql:gmatch('[^;]+') do
                if statement:find('%S') then MySQL.query.await(statement) end
            end

            MySQL.insert.await('INSERT INTO forensic_migrations (name) VALUES (?)', { name })
            print(('migration %s appliquée'):format(name))
        end
    end
end

---Lignes « (?, NULL, ?) » : oxmysql ne sait pas recevoir de trou dans une liste.
---@param rows table[]
---@param columns string[]
function Database.values(rows, columns)
    local lines, params = {}, {}

    for r, row in ipairs(rows) do
        local marks = {}
        for c, column in ipairs(columns) do
            local value = row[column]
            if value == nil then
                marks[c] = 'NULL'
            else
                marks[c] = '?'
                params[#params + 1] = value
            end
        end
        lines[r] = '(' .. table.concat(marks, ',') .. ')'
    end

    return table.concat(lines, ','), params
end

return Database
