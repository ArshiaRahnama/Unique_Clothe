local RES = GetCurrentResourceName()
local T = Locale.t

local lastBuy, lastUsed, usedCache, ownedCache = {}, {}, {}, {}
local registeredItems, registeredUsable = {}, {}
local gaveStarter = {}

Store = { mode = 'inventory' }

local function resolveStorageMode()
    local wanted = Config.Storage
    if wanted == 'inventory' or wanted == 'database' then return wanted end
    return Bridge.name == 'essentialmode' and 'inventory' or 'database'
end

local function fail(message)
    return { success = false, type = 'error', message = message }
end

local function packIdFromName(name)
    local id = type(name) == 'string' and name:match('^pack_(%d+)$')
    return id and tonumber(id) or nil
end

local function isClotheName(name)
    return type(name) == 'string' and (Clothes.byName[name] ~= nil or packIdFromName(name) ~= nil)
end

local function loadOwned(P)
    if ownedCache[P.id] then return ownedCache[P.id] end
    local map = {}
    local ok, raw = pcall(MySQL.scalar.await, 'SELECT items FROM unique_clothe_owned WHERE identifier = ?', { P.id })
    if ok and raw and raw ~= '' then
        local decoded = json.decode(raw)
        if type(decoded) == 'table' then
            for name, v in pairs(decoded) do
                if v == true and Clothes.byName[name] then map[name] = true end
            end
        end
    end
    ownedCache[P.id] = map
    return map
end

local function saveOwned(P)
    local map = ownedCache[P.id] or {}
    pcall(MySQL.update.await, 'INSERT INTO unique_clothe_owned (identifier, items) VALUES (?, ?) ON DUPLICATE KEY UPDATE items = VALUES(items)',
        { P.id, json.encode(map) })
    TriggerClientEvent('Unique_Clothe:owned', P.src, map)
end

local function ensureItem(name, label, weight)
    if registeredItems[name] then return true end
    if Bridge.registerItem(name, label, weight) then
        registeredItems[name] = true
        return true
    end
    return false
end

local function onUse(name, src)
    local P = Bridge.player(src)
    if not P or Store.count(P, name) < 1 then return end
    if Clothes.byName[name] then
        TriggerClientEvent('Unique_Clothe:toggle', src, name)
    elseif packIdFromName(name) then
        TriggerClientEvent('Unique_Clothe:usePack', src, name)
    end
end

local function ensureUsable(name)
    if registeredUsable[name] then return end
    local ok, res = pcall(Bridge.registerUsable, name, onUse)
    if ok and res then registeredUsable[name] = true end
end

local function ensureClotheItem(item)
    if Store.mode ~= 'inventory' then return true end
    local ok = ensureItem(item.name, item.label, Config.ClotheWeight)
    if ok then ensureUsable(item.name) end
    return ok
end

function Store.count(P, name)
    if Store.mode == 'inventory' then return P.count(name) end
    if packIdFromName(name) then return 0 end
    return loadOwned(P)[name] and 1 or 0
end

function Store.give(P, name)
    if Store.mode == 'inventory' then
        P.give(name)
        return
    end
    loadOwned(P)[name] = true
    saveOwned(P)
end

function Store.take(P, name)
    if Store.mode == 'inventory' then
        P.take(name)
        return
    end
    loadOwned(P)[name] = nil
    saveOwned(P)
end

function Store.names(P)
    local names = {}
    if Store.mode == 'inventory' then
        for _, it in ipairs(P.items()) do
            if Clothes.byName[it.name] then names[#names + 1] = it.name end
        end
    else
        for name in pairs(loadOwned(P)) do names[#names + 1] = name end
    end
    return names
end

local function registerOwnedClothes(P)
    if Store.mode ~= 'inventory' then return end
    for _, it in ipairs(P.items()) do
        if isClotheName(it.name) then ensureUsable(it.name) end
    end
end

local function nearestShop(source)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return nil, true end
    local pc = GetEntityCoords(ped)
    if pc.x == 0.0 and pc.y == 0.0 and pc.z == 0.0 then return nil, true end
    local best, bestDist
    for _, shop in ipairs(Config.Shops) do
        for _, p in ipairs(shop.points) do
            local d = #(pc - p)
            if d <= 15.0 and (not bestDist or d < bestDist) then best, bestDist = shop, d end
        end
    end
    return best, false
end

local function shopAllows(shop, ctype)
    for _, c in ipairs(shop.categories) do
        if c == ctype then return true end
    end
    return false
end

local function playerSex(P)
    local skin = Bridge.readSkin(P)
    if skin and skin.sex ~= nil then return skin.sex == 1 and 1 or 0, skin end
    return P.sex(), skin
end

CreateThread(function()
    for _ = 1, 30 do
        local ok = pcall(function()
            MySQL.update.await([[CREATE TABLE IF NOT EXISTS `unique_clothe_used` (
                `identifier` VARCHAR(80) NOT NULL PRIMARY KEY,
                `used` LONGTEXT NULL
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]])
            MySQL.update.await([[CREATE TABLE IF NOT EXISTS `unique_clothe_owned` (
                `identifier` VARCHAR(80) NOT NULL PRIMARY KEY,
                `items` LONGTEXT NULL
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]])
            MySQL.update.await([[CREATE TABLE IF NOT EXISTS `unique_clothe_starter` (
                `identifier` VARCHAR(80) NOT NULL PRIMARY KEY
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]])
            MySQL.update.await([[CREATE TABLE IF NOT EXISTS `unique_clothe_packs` (
                `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
                `identifier` VARCHAR(80) NOT NULL,
                `label` VARCHAR(80) NOT NULL,
                `items` LONGTEXT NOT NULL,
                INDEX (`identifier`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]])
        end)
        if ok then return end
        Wait(2000)
    end
    print(('^1[%s]^0 could not create its tables (is oxmysql running?)'):format(RES))
end)

local function loadUsed(identifier)
    if usedCache[identifier] then return usedCache[identifier] end
    local map = {}
    local ok, raw = pcall(MySQL.scalar.await, 'SELECT used FROM unique_clothe_used WHERE identifier = ?', { identifier })
    if ok and raw and raw ~= '' then
        local decoded = json.decode(raw)
        if type(decoded) == 'table' then
            for name, v in pairs(decoded) do
                if v == true and Clothes.byName[name] then map[name] = true end
            end
        end
    end
    usedCache[identifier] = map
    return map
end

local function typesOf(map)
    local t = {}
    for name in pairs(map) do t[Clothes.byName[name].type] = name end
    return t
end

local function applyUsed(source, requested)
    local P = Bridge.player(source)
    if not P or type(requested) ~= 'table' then return nil end

    local sex, dbSkin = playerSex(P)

    local clean, n, seenType = {}, 0, {}
    for name, v in pairs(requested) do
        n = n + 1
        if n > 40 then break end
        local it = (v == true and type(name) == 'string') and Clothes.byName[name] or nil
        if it and not seenType[it.type] and Store.count(P, name) > 0 and (sex == nil or sex == it.sex) then
            clean[name] = true
            seenType[it.type] = true
        end
    end

    local old = loadUsed(P.id)
    local oldTypes, newTypes = typesOf(old), typesOf(clean)

    if dbSkin then
        local changed = false
        local defaults = Config.Defaults[sex == 1 and 1 or 0]
        for ctype in pairs(oldTypes) do
            if not newTypes[ctype] and defaults[ctype] then
                for k, v in pairs(defaults[ctype]) do dbSkin[k] = v end
                changed = true
            end
        end
        for name in pairs(clean) do
            for k, v in pairs(Clothes.byName[name].num) do
                if dbSkin[k] ~= v then dbSkin[k] = v changed = true end
            end
        end
        if changed then Bridge.writeSkin(P, dbSkin) end
    end

    usedCache[P.id] = clean
    pcall(MySQL.update.await, 'INSERT INTO unique_clothe_used (identifier, used) VALUES (?, ?) ON DUPLICATE KEY UPDATE used = VALUES(used)',
        { P.id, json.encode(clean) })
    return clean
end

local function processPurchase(source, names)
    local P = Bridge.player(source)
    if not P then return fail(T('invalid')) end

    local now = GetGameTimer()
    if lastBuy[source] and now - lastBuy[source] < 1000 then return fail(T('slow_down')) end
    lastBuy[source] = now

    if type(names) ~= 'table' or #names == 0 or #names > 60 then return fail(T('invalid')) end

    local shop, skipDistance = nearestShop(source)
    if not shop and not skipDistance then return fail(T('invalid')) end

    local sex = playerSex(P)

    local chosen, total, count = {}, 0, 0
    for _, name in ipairs(names) do
        local item = type(name) == 'string' and Clothes.byName[name] or nil
        if not item or not item.buyable then return fail(T('invalid')) end
        if shop and not shopAllows(shop, item.type) then return fail(T('invalid')) end
        if sex ~= nil and sex ~= item.sex then return fail(T('wrong_sex')) end
        if not chosen[name] then
            if Store.count(P, name) > 0 then return fail(T('already_owned')) end
            chosen[name] = item
            total = total + item.price
            count = count + 1
        end
    end

    if Store.mode == 'inventory' and not P.hasSpace(count * Config.ClotheWeight) then
        return fail(T('no_space'))
    end

    local cash = P.money(Bridge.cash)
    local bank = Config.UseBankFallback and P.money(Bridge.bank) or 0
    if cash + bank < total then return fail(T('not_enough')) end

    for _, item in pairs(chosen) do
        if not ensureClotheItem(item) then return fail(T('invalid')) end
    end

    local fromCash = math.min(cash, total)
    local fromBank = total - fromCash
    if fromCash > 0 then P.removeMoney(Bridge.cash, fromCash) end
    if fromBank > 0 then P.removeMoney(Bridge.bank, fromBank) end

    local purchased, refund = {}, 0
    for name, item in pairs(chosen) do
        Store.give(P, name)
        if Store.count(P, name) > 0 then
            purchased[name] = true
        else
            refund = refund + item.price
        end
    end
    if refund > 0 then P.addMoney(Bridge.cash, refund) end
    if next(purchased) == nil then return fail(T('give_failed')) end

    local key = Store.mode == 'inventory' and 'bought_inv' or 'bought'
    return { success = true, type = 'success', message = T(key, total - refund), purchased = purchased, total = total - refund }
end

local function readPack(P, packName)
    local id = packIdFromName(packName)
    if not id or Store.count(P, packName) < 1 then return nil end
    local ok, row = pcall(MySQL.single.await, 'SELECT items FROM unique_clothe_packs WHERE id = ? AND identifier = ?', { id, P.id })
    if not ok or not row then return nil end
    local items = json.decode(row.items)
    return type(items) == 'table' and items or nil, id
end

local function registerCallbacks()
    Bridge.callback('Unique_Clothe:getUsed', function(source, cb)
        local P = Bridge.player(source)
        if not P then return cb(nil) end
        cb(loadUsed(P.id))
    end)

    Bridge.callback('Unique_Clothe:getOwned', function(source, cb)
        local P = Bridge.player(source)
        if not P or Store.mode ~= 'database' then return cb(nil) end
        cb(loadOwned(P))
    end)

    Bridge.callback('Unique_Clothe:buy', function(source, cb, names)
        local ok, result = pcall(processPurchase, source, names)
        if not ok then
            print(('^1[%s]^0 purchase error for %s: %s'):format(RES, source, tostring(result)))
            result = fail(T('invalid'))
        end
        cb(result)
    end)

    Bridge.callback('clothe:getPackData', function(source, cb, packName)
        local P = Bridge.player(source)
        if not P or Store.mode ~= 'inventory' then return cb(nil) end
        cb((readPack(P, packName)))
    end)

    Bridge.callback('clothe:usePack', function(source, cb, packName)
        local P = Bridge.player(source)
        if not P or Store.mode ~= 'inventory' then return cb(nil) end
        local items, id = readPack(P, packName)
        if not items then return cb(nil) end

        local give = {}
        for name in pairs(items) do
            local it = Clothes.byName[name]
            if it then give[#give + 1] = it end
        end
        if not P.hasSpace(#give * Config.ClotheWeight - Config.PackWeight) then return cb(nil) end

        Store.take(P, packName)
        pcall(MySQL.update.await, 'DELETE FROM unique_clothe_packs WHERE id = ?', { id })

        local result = {}
        for _, it in ipairs(give) do
            if Store.count(P, it.name) < 1 then
                ensureClotheItem(it)
                Store.give(P, it.name)
            end
            if Store.count(P, it.name) > 0 then result[it.name] = true end
        end
        cb(result)
    end)
end

RegisterNetEvent('Unique_Clothe:setUsed', function(requested)
    local src = source
    if not Bridge.ready then return end
    local now = GetGameTimer()
    if lastUsed[src] and now - lastUsed[src] < 120 then return end
    lastUsed[src] = now
    local ok, err = pcall(applyUsed, src, requested)
    if not ok then print(('^1[%s]^0 setUsed error: %s'):format(RES, tostring(err))) end
end)

RegisterNetEvent('clothe:createPack', function(toPack, label)
    local src = source
    local P = Bridge.ready and Bridge.player(src)
    if not P or Store.mode ~= 'inventory' or type(toPack) ~= 'table' then return end
    if type(label) ~= 'string' then label = '' end
    label = label:gsub('[%c]', ''):sub(1, Config.MaxPackNameLen)
    if label == '' then label = T('outfit_default') end

    local items, n = {}, 0
    for name, v in pairs(toPack) do
        local it = (v == true and type(name) == 'string') and Clothes.byName[name] or nil
        if it and Store.count(P, name) > 0 then
            items[name] = true
            n = n + 1
        end
    end
    if n < 2 or n > 20 then return end

    local used = loadUsed(P.id)
    local stillWorn = false
    for name in pairs(items) do
        if used[name] then stillWorn = true break end
    end
    if stillWorn then
        local rest = {}
        for name in pairs(used) do
            if not items[name] then rest[name] = true end
        end
        applyUsed(src, rest)
    end

    local ok, id = pcall(MySQL.insert.await, 'INSERT INTO unique_clothe_packs (identifier, label, items) VALUES (?, ?, ?)',
        { P.id, label, json.encode(items) })
    if not ok or not id then return end

    local packName = 'pack_' .. id
    if not ensureItem(packName, label, Config.PackWeight) then
        pcall(MySQL.update.await, 'DELETE FROM unique_clothe_packs WHERE id = ?', { id })
        return
    end
    ensureUsable(packName)
    for name in pairs(items) do Store.take(P, name) end
    Store.give(P, packName)
end)

RegisterNetEvent('Unique_Clothe:giveStarter', function()
    local src = source
    if not Bridge.ready or gaveStarter[src] then return end
    gaveStarter[src] = true
    Wait(1500)
    local P = Bridge.player(src)
    if not P then return end

    local okIns, affected = pcall(MySQL.update.await, 'INSERT IGNORE INTO unique_clothe_starter (identifier) VALUES (?)', { P.id })
    if not okIns or not affected or affected < 1 then return end

    if #Store.names(P) > 0 then return end

    local sex = playerSex(P)
    local list = Config.StarterClothes[sex == 1 and 1 or 0] or {}
    for _, name in ipairs(list) do
        local it = Clothes.byName[name]
        if it and Store.count(P, name) < 1 then
            ensureClotheItem(it)
            Store.give(P, name)
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    lastBuy[src], lastUsed[src], gaveStarter[src] = nil, nil, nil
    local ok, P = pcall(Bridge.player, src)
    if ok and P then
        usedCache[P.id] = nil
        ownedCache[P.id] = nil
    end
    for _, id in ipairs(GetPlayerIdentifiers(src) or {}) do
        usedCache[id] = nil
        ownedCache[id] = nil
    end
end)

exports('giveClothe', function(src, name)
    local P = Bridge.ready and Bridge.player(src)
    local item = type(name) == 'string' and Clothes.byName[name] or nil
    if not P or not item then return false end
    ensureClotheItem(item)
    if Store.count(P, name) < 1 then Store.give(P, name) end
    return Store.count(P, name) > 0
end)

exports('hasClothe', function(src, name)
    local P = Bridge.ready and Bridge.player(src)
    return P ~= nil and type(name) == 'string' and Store.count(P, name) > 0
end)

CreateThread(function()
    if not Bridge.init() then return end
    Store.mode = resolveStorageMode()
    registerCallbacks()
    Bridge.onLoaded(function(src)
        local P = Bridge.player(src)
        if P then pcall(registerOwnedClothes, P) end
        if P and Store.mode == 'database' then TriggerClientEvent('Unique_Clothe:owned', src, loadOwned(P)) end
    end)
    for _, src in ipairs(Bridge.players()) do
        local P = Bridge.player(src)
        if P then pcall(registerOwnedClothes, P) end
    end
    print(('^2[%s]^0 framework: %s | storage: %s | locale: %s'):format(RES, Bridge.name, Store.mode, tostring(Config.Locale)))
end)
