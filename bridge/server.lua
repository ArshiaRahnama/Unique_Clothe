Bridge = { name = nil, ready = false }

local RES = GetCurrentResourceName()
local adapter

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

local function readUsersSkin(identifier)
    local ok, raw = pcall(MySQL.scalar.await, 'SELECT skin FROM users WHERE identifier = ?', { identifier })
    if ok and raw and raw ~= '' then
        local decoded = json.decode(raw)
        if type(decoded) == 'table' then return decoded end
    end
    return nil
end

local function writeUsersSkin(identifier, skin)
    return (pcall(MySQL.update.await, 'UPDATE users SET skin = ? WHERE identifier = ?', { json.encode(skin), identifier }))
end

local function wrapEsx(x, src)
    local P = { src = src, id = x.identifier, raw = x }

    function P.money(account)
        local acc = x.getAccount(account)
        return acc and acc.money or 0
    end
    function P.addMoney(account, amount) x.addAccountMoney(account, amount) end
    function P.removeMoney(account, amount) x.removeAccountMoney(account, amount) end

    function P.count(name)
        local it = x.getInventoryItem(name)
        return it and it.count or 0
    end
    function P.give(name) x.addInventoryItem(name, 1) end
    function P.take(name) x.removeInventoryItem(name, 1) end

    function P.hasSpace(extraWeight)
        local max = (x.getMaxWeight and x.getMaxWeight()) or x.maxWeight
        local used = (x.getWeight and x.getWeight()) or (x.getUsedWeight and x.getUsedWeight())
        if not max or not used then return true end
        return used + extraWeight <= max
    end

    function P.items()
        local list = {}
        for _, it in ipairs(x.inventory or (x.getInventory and x.getInventory()) or {}) do
            if (it.count or 0) > 0 then list[#list + 1] = { name = it.name, count = it.count } end
        end
        return list
    end

    function P.sex()
        local skin = Bridge.readSkin(P)
        if skin and skin.sex ~= nil then return skin.sex == 1 and 1 or 0 end
        return nil
    end

    return P
end

local esx = { cash = 'money' }

function esx.init()
    local waited = 0
    while not esx.obj and waited < 30000 do
        local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
        if ok and obj then esx.obj = obj break end
        TriggerEvent('esx:getSharedObject', function(o) esx.obj = o end)
        Wait(200)
        waited = waited + 200
    end
    return esx.obj ~= nil
end

function esx.player(src)
    local x = esx.obj.GetPlayerFromId(src)
    return x and wrapEsx(x, src) or nil
end

function esx.registerItem(name, label, weight)
    if esx.obj.Items then
        esx.obj.Items[name] = esx.obj.Items[name] or { label = label, weight = weight, rare = false, canRemove = true, name = name }
    end
    pcall(MySQL.update.await, 'INSERT IGNORE INTO items (name, label, weight) VALUES (?, ?, ?)', { name, label, weight })
    return true
end

function esx.registerUsable(name, handler)
    esx.obj.RegisterUsableItem(name, function(src) handler(name, src) end)
    return true
end

function esx.callback(name, fn)
    esx.obj.RegisterServerCallback(name, fn)
end

function esx.onLoaded(fn)
    AddEventHandler('esx:playerLoaded', function(src, xPlayer)
        fn(type(src) == 'number' and src or (xPlayer and xPlayer.source))
    end)
end

function esx.notify(src, message)
    TriggerClientEvent('esx:showNotification', src, message)
end

function esx.players()
    local list = {}
    for _, id in ipairs(GetPlayers()) do list[#list + 1] = tonumber(id) end
    return list
end

local em = {}
for k, v in pairs(esx) do em[k] = v end
em.cash = 'money'

local emCallbacks, emRegistered = {}, {}

local function emPush(name)
    local ok, res = pcall(function() return exports['essentialmode']:RegisterServerCallback(name) end)
    if ok and res == true then emRegistered[name] = true return true end
    return false
end

function em.init()
    local waited = 0
    while not em.obj and waited < 30000 do
        TriggerEvent('esx:getSharedObject', function(o) em.obj = o end)
        Wait(100)
        waited = waited + 100
    end
    if not em.obj then return false end
    esx.obj = em.obj

    AddEventHandler('essentialmode:relayServerCallback:' .. RES, function(name, requestId, source, ...)
        local fn = emCallbacks[name]
        if not fn then
            return TriggerEvent('essentialmode:relayServerCallbackReply', requestId)
        end
        local replied = false
        local function reply(...)
            if replied then return end
            replied = true
            TriggerEvent('essentialmode:relayServerCallbackReply', requestId, ...)
        end
        local ok, err = pcall(fn, source, reply, ...)
        if not ok then
            print(('^1[%s]^0 callback "%s" failed: %s'):format(RES, tostring(name), tostring(err)))
            reply(nil)
        end
    end)

    CreateThread(function()
        while true do
            Wait(5000)
            for name in pairs(emCallbacks) do
                if not emRegistered[name] then emPush(name) end
            end
        end
    end)
    return true
end

function em.player(src)
    local x = em.obj.GetPlayerFromId(src)
    return x and wrapEsx(x, src) or nil
end

function em.callback(name, fn)
    emCallbacks[name] = fn
    CreateThread(function()
        local waited = 0
        while not started('essentialmode') and waited < 30000 do
            Wait(100)
            waited = waited + 100
        end
        if started('essentialmode') then emPush(name) end
    end)
end

function em.registerItem(name, label, weight)
    local ok, res = pcall(function() return exports['essentialmode']:RegisterItem(name, label, weight) end)
    return ok and res and true or false
end

local emUsable, emUsableHandler = {}, nil

function em.registerUsable(name, handler)
    emUsableHandler = handler
    if emUsable[name] then return true end
    local ok, res = pcall(function() return exports['essentialmode']:RegisterUsableItemRelay(name) end)
    if ok and res then emUsable[name] = true return true end
    return false
end

AddEventHandler('essentialmode:relayUsableItem:' .. RES, function(name, source)
    if emUsableHandler and type(name) == 'string' then emUsableHandler(name, source) end
end)

local qb = { cash = 'cash' }

local function wrapQb(x, src)
    local P = { src = src, id = x.PlayerData.citizenid, raw = x }

    function P.money(account) return x.Functions.GetMoney(account) or 0 end
    function P.addMoney(account, amount) x.Functions.AddMoney(account, amount, RES) end
    function P.removeMoney(account, amount) x.Functions.RemoveMoney(account, amount, RES) end

    function P.count(name)
        local it = x.Functions.GetItemByName(name)
        return it and (it.amount or it.count) or 0
    end
    function P.give(name) x.Functions.AddItem(name, 1) end
    function P.take(name) x.Functions.RemoveItem(name, 1) end
    function P.hasSpace() return true end

    function P.items()
        local list = {}
        for _, it in pairs(x.PlayerData.items or {}) do
            if it and (it.amount or 0) > 0 then list[#list + 1] = { name = it.name, count = it.amount } end
        end
        return list
    end

    function P.sex()
        local info = x.PlayerData.charinfo
        local g = info and tonumber(info.gender)
        if g == nil then return nil end
        return g == 1 and 1 or 0
    end

    return P
end

function qb.init()
    local waited = 0
    while not qb.obj and waited < 30000 do
        local ok, obj = pcall(function() return exports['qb-core']:GetCoreObject() end)
        if ok and obj then qb.obj = obj break end
        Wait(200)
        waited = waited + 200
    end
    return qb.obj ~= nil
end

function qb.player(src)
    local x = qb.obj.Functions.GetPlayer(src)
    return x and wrapQb(x, src) or nil
end

function qb.registerItem(name, label, weight)
    if qb.obj.Shared and qb.obj.Shared.Items and qb.obj.Shared.Items[name] then return true end
    local data = {
        name = name, label = label, weight = math.floor(weight * 1000), type = 'item', image = name .. '.png',
        unique = false, useable = true, shouldClose = true, description = '',
    }
    local ok = pcall(function() return exports['qb-core']:AddItem(name, data) end)
    if ok then return true end
    if qb.obj.Shared and qb.obj.Shared.Items then
        qb.obj.Shared.Items[name] = data
        return true
    end
    return false
end

function qb.registerUsable(name, handler)
    qb.obj.Functions.CreateUseableItem(name, function(src) handler(name, src) end)
    return true
end

function qb.callback(name, fn)
    qb.obj.Functions.CreateCallback(name, fn)
end

function qb.onLoaded(fn)
    AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
        local src = player and player.PlayerData and player.PlayerData.source
        if src then fn(src) end
    end)
end

function qb.notify(src, message, kind)
    TriggerClientEvent('QBCore:Notify', src, message, kind or 'primary')
end

function qb.players()
    local list = {}
    for _, id in ipairs(GetPlayers()) do list[#list + 1] = tonumber(id) end
    return list
end

local adapters = { esx = esx, essentialmode = em, qb = qb }

function Bridge.init()
    local name
    local waited = 0
    while not name and waited < 30000 do
        name = detect()
        if not name then
            Wait(250)
            waited = waited + 250
        end
    end
    if not name then
        print(('^1[%s]^0 no supported framework found (es_extended, qb-core or essentialmode)'):format(RES))
        return false
    end
    adapter = adapters[name]
    Bridge.name = name
    if not adapter.init or adapter.init() == false then
        print(('^1[%s]^0 framework "%s" did not become ready'):format(RES, name))
        return false
    end
    Bridge.cash = Config.CashAccount or adapter.cash
    Bridge.bank = Config.BankAccount or 'bank'
    Bridge.ready = true
    return true
end

function Bridge.player(src) return adapter and adapter.player(src) or nil end
function Bridge.registerItem(name, label, weight) return adapter.registerItem(name, label, weight) end
function Bridge.registerUsable(name, handler) return adapter.registerUsable(name, handler) end
function Bridge.callback(name, fn) return adapter.callback(name, fn) end
function Bridge.onLoaded(fn) return adapter.onLoaded and adapter.onLoaded(fn) end
function Bridge.players() return adapter.players() end

function Bridge.notify(src, message, kind)
    if adapter and adapter.notify then adapter.notify(src, message, kind) end
end

function Bridge.readSkin(P)
    if Bridge.name == 'qb' then return nil end
    if Bridge.name ~= 'essentialmode' and GetResourceState('skinchanger') ~= 'started' then return nil end
    return readUsersSkin(P.id)
end

function Bridge.writeSkin(P, skin)
    return writeUsersSkin(P.id, skin)
end
