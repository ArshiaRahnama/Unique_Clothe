Bridge = { name = nil, ready = false }
Skin = {}

local ESX, QBCore

local function started(resource)
    return GetResourceState(resource) == 'started'
end

local function detect()
    local forced = Config.Framework
    if forced == 'esx' or forced == 'qb' or forced == 'essentialmode' then return forced end
    if started('qb-core') then return 'qb' end
    if started('es_extended') then return 'esx' end
    if started('essentialmode') then return 'essentialmode' end
    return nil
end

CreateThread(function()
    local name
    while not name do
        name = detect()
        if not name then Wait(250) end
    end
    Bridge.name = name

    if name == 'qb' then
        while not QBCore do
            local ok, obj = pcall(function() return exports['qb-core']:GetCoreObject() end)
            if ok and obj then QBCore = obj else Wait(200) end
        end
    else
        while not ESX do
            if name == 'esx' then
                local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
                if ok and obj then ESX = obj end
            end
            if not ESX then
                TriggerEvent('esx:getSharedObject', function(o) ESX = o end)
            end
            if not ESX then Wait(200) end
        end
    end
    Bridge.ready = true
end)

function Bridge.storageMode()
    local wanted = Config.Storage
    if wanted == 'inventory' or wanted == 'database' then return wanted end
    return Bridge.name == 'essentialmode' and 'inventory' or 'database'
end

function Bridge.callback(name, cb, ...)
    if QBCore then return QBCore.Functions.TriggerCallback(name, cb, ...) end
    if ESX and ESX.TriggerServerCallback then return ESX.TriggerServerCallback(name, cb, ...) end
end

function Bridge.notify(message)
    if QBCore then return QBCore.Functions.Notify(message) end
    if ESX and ESX.ShowNotification then return ESX.ShowNotification(message) end
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(message)
    EndTextCommandThefeedPostTicker(false, false)
end

function Bridge.helpText(message)
    AddTextEntry('UNIQUE_CLOTHE_HELP', message)
    BeginTextCommandDisplayHelp('UNIQUE_CLOTHE_HELP')
    EndTextCommandDisplayHelp(0, false, true, -1)
end

function Bridge.isLoaded()
    if QBCore then
        local data = QBCore.Functions.GetPlayerData()
        return data ~= nil and data.citizenid ~= nil
    end
    if ESX then
        if ESX.IsPlayerLoaded then return ESX.IsPlayerLoaded() end
        return true
    end
    return false
end

function Bridge.inventory()
    local list = {}
    if QBCore then
        local data = QBCore.Functions.GetPlayerData()
        for _, it in pairs(data and data.items or {}) do
            if it and (it.amount or 0) > 0 then
                list[#list + 1] = { name = it.name, count = it.amount, label = it.label }
            end
        end
        return list
    end
    local data = ESX and ESX.GetPlayerData and ESX.GetPlayerData() or nil
    for _, it in ipairs(data and data.inventory or {}) do
        if (it.count or 0) > 0 then list[#list + 1] = { name = it.name, count = it.count, label = it.label } end
    end
    return list
end

function Bridge.onLoaded(fn)
    AddEventHandler('esx:playerLoaded', fn)
    AddEventHandler('QBCore:Client:OnPlayerLoaded', fn)
end

local function copy(t)
    return json.decode(json.encode(t))
end

local COMPONENT = {
    tshirt = 8, torso = 11, pants = 4, shoes = 6, mask = 1, bproof = 9,
    chain = 7, bag = 5, arms = 3, decals = 10,
}
local PROP = { helmet = 0, glasses = 1, ears = 2, watches = 6, bracelets = 7 }

local function skinMode()
    local wanted = Config.SkinMode
    if wanted == 'skinchanger' or wanted == 'native' then return wanted end
    return started('skinchanger') and 'skinchanger' or 'native'
end

function Skin.mode()
    return skinMode()
end

local function nativeGet()
    local ped = PlayerPedId()
    local skin = { sex = GetEntityModel(ped) == GetHashKey('mp_f_freemode_01') and 1 or 0 }
    for ctype, keys in pairs(Clothes.keys) do
        if COMPONENT[ctype] then
            skin[keys[1]] = GetPedDrawableVariation(ped, COMPONENT[ctype])
            skin[keys[2]] = GetPedTextureVariation(ped, COMPONENT[ctype])
        elseif PROP[ctype] then
            skin[keys[1]] = GetPedPropIndex(ped, PROP[ctype])
            skin[keys[2]] = GetPedPropTextureIndex(ped, PROP[ctype])
        end
    end
    return skin
end

local function nativeLoad(values)
    local ped = PlayerPedId()
    for ctype, keys in pairs(Clothes.keys) do
        local drawable, texture = values[keys[1]], values[keys[2]]
        if drawable ~= nil or texture ~= nil then
            if COMPONENT[ctype] then
                local comp = COMPONENT[ctype]
                drawable = drawable or GetPedDrawableVariation(ped, comp)
                texture = texture or GetPedTextureVariation(ped, comp)
                SetPedComponentVariation(ped, comp, drawable, texture, 0)
            elseif PROP[ctype] then
                local prop = PROP[ctype]
                drawable = drawable or GetPedPropIndex(ped, prop)
                texture = texture or GetPedPropTextureIndex(ped, prop)
                if drawable < 0 then
                    ClearPedProp(ped, prop)
                else
                    SetPedPropIndex(ped, prop, drawable, math.max(texture, 0), true)
                end
            end
        end
    end
end

function Skin.get()
    if skinMode() == 'native' then return nativeGet() end
    local result
    TriggerEvent('skinchanger:getSkin', function(s) result = copy(s) end)
    local t = GetGameTimer()
    while not result and GetGameTimer() - t < 2000 do Wait(0) end
    return result
end

function Skin.sex()
    if skinMode() == 'native' then return nativeGet().sex end
    local sex = 0
    TriggerEvent('skinchanger:getSkin', function(s) sex = (s and s.sex == 1) and 1 or 0 end)
    return sex
end

function Skin.loadStuff(values)
    if not values or not next(values) then return end
    if skinMode() == 'native' then return nativeLoad(values) end
    if Bridge.name == 'essentialmode' then
        return TriggerEvent('skinchanger:loadStuff', values)
    end
    TriggerEvent('skinchanger:getSkin', function(current)
        TriggerEvent('skinchanger:loadClothes', current, values)
    end)
end

function Skin.loadSkin(skin)
    if not skin then return end
    if skinMode() == 'native' then return nativeLoad(skin) end
    TriggerEvent('skinchanger:loadSkin', skin)
end
