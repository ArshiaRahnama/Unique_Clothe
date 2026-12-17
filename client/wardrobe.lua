Wardrobe = {}

local T = Locale.t

local usedMap = {}
local ownedMap = {}
local loaded = false
local sendTimer = 0
local graceUntil = {}
local strikes = {}

local function storageMode()
    return Bridge.storageMode()
end

local function inventory()
    return Bridge.inventory()
end

local function ownedCount(name)
    if storageMode() == 'database' then
        return ownedMap[name] and 1 or 0
    end
    for _, it in ipairs(inventory()) do
        if it.name == name then return it.count or 0 end
    end
    return 0
end

local function mySex()
    return Skin.sex()
end

local function copyMap(m)
    local c = {}
    for k, v in pairs(m) do c[k] = v end
    return c
end

local function scheduleSend()
    sendTimer = sendTimer + 1
    local mine = sendTimer
    SetTimeout(250, function()
        if mine == sendTimer then
            TriggerServerEvent('Unique_Clothe:setUsed', copyMap(usedMap))
        end
    end)
end

local function wornNameOfType(ctype)
    for name in pairs(usedMap) do
        local it = Clothes.byName[name]
        if it and it.type == ctype then return name end
    end
    return nil
end

function Wardrobe.owned(name)
    return ownedCount(name)
end

function Wardrobe.ownedNames()
    local names = {}
    if storageMode() == 'database' then
        for name in pairs(ownedMap) do
            if Clothes.byName[name] then names[#names + 1] = name end
        end
    else
        for _, it in ipairs(inventory()) do
            if Clothes.byName[it.name] then names[#names + 1] = it.name end
        end
    end
    return names
end

function Wardrobe.isWorn(name)
    return usedMap[name] == true
end

function Wardrobe.worn()
    return copyMap(usedMap)
end

function Wardrobe.wear(name, force)
    local item = Clothes.byName[name]
    if not item then return false end
    if not force and ownedCount(name) < 1 then return false end
    if item.sex ~= mySex() then return false end

    local previous = wornNameOfType(item.type)
    if previous then usedMap[previous] = nil end
    usedMap[name] = true
    graceUntil[name] = GetGameTimer() + 10000
    Skin.loadStuff(item.num)
    scheduleSend()
    return true
end

function Wardrobe.unUseType(ctype)
    local name = wornNameOfType(ctype)
    if name then usedMap[name] = nil end
    Skin.loadStuff(Config.Defaults[mySex()][ctype])
    if name then scheduleSend() end
end

function Wardrobe.reapply()
    for name in pairs(usedMap) do
        local item = Clothes.byName[name]
        if item and item.sex == mySex() then Skin.loadStuff(item.num) end
    end
end

exports('getClotheData', function(name)
    local item = Clothes.byName[name]
    if not item then return nil end
    return { name = item.name, type = item.type, label = item.label, sex = item.sex, num = item.num, price = item.price, antiSearch = false }
end)

exports('getImageUrl', function(name)
    local base = Config.ImageServer
    if type(name) ~= 'string' or not base or base == '' then return nil end
    local item = Clothes.byName[name]
    if item then return ('%s/clothes/%s/%s.png'):format(base, item.type, item.name) end
    if name:find('^pack_') then return base .. '/clothes/menu/box.png' end
    return nil
end)

exports('getUsed', function()
    return copyMap(usedMap)
end)

exports('getUsedType', function()
    local t = {}
    for name in pairs(usedMap) do
        local it = Clothes.byName[name]
        if it then t[it.type] = true end
    end
    return t
end)

exports('getOwnedClotheByType', function(mode, sexCheck)
    local list = {}
    local sex = sexCheck and mySex() or nil
    for _, name in ipairs(Wardrobe.ownedNames()) do
        local item = Clothes.byName[name]
        if item and item.type == mode and (sex == nil or item.sex == sex) then
            list[#list + 1] = { name = item.name, label = item.label, type = item.type, count = 1, used = usedMap[item.name] == true }
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end)

exports('getOwnedPack', function()
    local list = {}
    if storageMode() ~= 'inventory' then return list end
    for _, inv in ipairs(inventory()) do
        if type(inv.name) == 'string' and inv.name:find('^pack_%d+$') then
            list[#list + 1] = { name = inv.name, label = inv.label or inv.name, count = inv.count }
        end
    end
    return list
end)

local function toggleClothe(name, silent, force)
    local item = Clothes.byName[name]
    if not item then return false end
    if usedMap[name] then
        Wardrobe.unUseType(item.type)
        return true
    end
    local ok = Wardrobe.wear(name, force)
    if not ok and not silent then
        Bridge.notify(item.sex ~= mySex() and T('wrong_sex') or T('invalid'))
    end
    return ok
end

Wardrobe.toggle = toggleClothe
exports('toggleClothe', toggleClothe)

RegisterNetEvent('Unique_Clothe:toggle', function(name)
    if type(name) == 'string' then toggleClothe(name) end
end)

RegisterNetEvent('Unique_Clothe:usePack', function(packName)
    if type(packName) ~= 'string' then return end
    Bridge.callback('clothe:usePack', function(items)
        if type(items) ~= 'table' then return end
        for name in pairs(items) do Wardrobe.wear(name, true) end
    end, packName)
end)

RegisterNetEvent('Unique_Clothe:owned', function(map)
    ownedMap = {}
    if type(map) == 'table' then
        for name, v in pairs(map) do
            if v == true and Clothes.byName[name] then ownedMap[name] = true end
        end
    end
end)

exports('unUseByType', function(ctype)
    Wardrobe.unUseType(ctype)
end)

CreateThread(function()
    while not loaded do
        Wait(2000)
        if Bridge.ready and Bridge.isLoaded() then
            Bridge.callback('Unique_Clothe:getUsed', function(map)
                if type(map) == 'table' then
                    usedMap = {}
                    for name, v in pairs(map) do
                        if v == true and Clothes.byName[name] then usedMap[name] = true end
                    end
                    loaded = true
                    TriggerEvent('unique_character:clothesReady')
                    if Skin.mode() == 'native' then
                        SetTimeout(2500, Wardrobe.reapply)
                    end
                end
            end)
            if storageMode() == 'database' then
                Bridge.callback('Unique_Clothe:getOwned', function(map)
                    TriggerEvent('Unique_Clothe:owned', map)
                end)
            end
        end
    end
end)

CreateThread(function()
    while true do
        Wait(3000)
        local ready = Bridge.ready and Bridge.isLoaded() and #inventory() > 0
        if loaded and ready and storageMode() == 'inventory' and next(usedMap) then
            local now = GetGameTimer()
            for name in pairs(copyMap(usedMap)) do
                if ownedCount(name) < 1 and now > (graceUntil[name] or 0) then
                    strikes[name] = (strikes[name] or 0) + 1
                    if strikes[name] >= 3 then
                        strikes[name] = nil
                        local item = Clothes.byName[name]
                        if item then Wardrobe.unUseType(item.type) end
                    end
                else
                    strikes[name] = nil
                end
            end
        end
    end
end)

AddEventHandler('playerSpawned', function()
    if loaded and Skin.mode() == 'native' then SetTimeout(3000, Wardrobe.reapply) end
end)

Bridge.onLoaded(function()
    if Skin.mode() == 'native' then SetTimeout(5000, function() if loaded then Wardrobe.reapply() end end) end
end)
