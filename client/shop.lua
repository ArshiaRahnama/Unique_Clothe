local T = Locale.t

local shopOpen, mode, currentShop, originalSkin, cam, currentType
local wardrobeCats = {}
local lastClose = 0
local buying = false

local CATEGORY_ORDER = {
    'arms', 'tshirt', 'torso', 'shoes', 'pants', 'bproof', 'mask', 'helmet',
    'glasses', 'ears', 'chain', 'watches', 'bracelets', 'bag',
}

local function notify(msg)
    Bridge.notify(msg)
end

local function deepCopy(t)
    return json.decode(json.encode(t))
end

local allowedKeys = {}
for _, keys in pairs(Clothes.keys) do
    allowedKeys[keys[1]] = true
    allowedKeys[keys[2]] = true
end

local function applyStuff(num)
    local clean = {}
    for k, v in pairs(num) do
        if allowedKeys[k] and type(v) == 'number' then clean[k] = v end
    end
    if next(clean) then Skin.loadStuff(clean) end
end

local function currentSex()
    return (originalSkin and originalSkin.sex == 1) and 1 or 0
end

local function categoryAllowed(ctype)
    if type(ctype) ~= 'string' then return false end
    if mode == 'wardrobe' then return wardrobeCats[ctype] == true end
    if not currentShop then return false end
    for _, c in ipairs(currentShop.categories) do
        if c == ctype then return true end
    end
    return false
end

local function localePayload()
    local data = Locale.data()
    return { dir = data.dir, lang = data.lang, digits = data.digits, ui = Locale.ui(), types = data.types }
end

local CAM_PRESETS = {
    full  = { pos = vector3(0.0, 2.4, 0.35),  look = vector3(0.0, 0.0, -0.05) },
    head  = { pos = vector3(0.0, 0.85, 0.68), look = vector3(0.0, 0.0, 0.66) },
    torso = { pos = vector3(0.0, 1.5, 0.25),  look = vector3(0.0, 0.0, 0.2) },
    legs  = { pos = vector3(0.0, 1.7, -0.45), look = vector3(0.0, 0.0, -0.5) },
    feet  = { pos = vector3(0.0, 1.1, -0.75), look = vector3(0.0, 0.0, -0.9) },
}
local CAT_PRESET = {
    helmet = 'head', glasses = 'head', mask = 'head', ears = 'head',
    chain = 'torso', tshirt = 'torso', torso = 'torso', bproof = 'torso', arms = 'torso',
    bag = 'torso', watches = 'torso', bracelets = 'torso', pants = 'legs', shoes = 'feet',
}
local camPreset, camZoom, camToken = 'full', 1.0, 0

local function camTarget()
    local ped = PlayerPedId()
    local p = CAM_PRESETS[camPreset] or CAM_PRESETS.full
    local pos = GetOffsetFromEntityInWorldCoords(ped, p.pos.x, p.pos.y * camZoom, p.pos.z)
    local look = GetOffsetFromEntityInWorldCoords(ped, p.look.x, p.look.y, p.look.z)
    return pos, look
end

local function createCam()
    if cam then return end
    local pos, look = camTarget()
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, pos.x, pos.y, pos.z)
    PointCamAtCoord(cam, look.x, look.y, look.z)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 500, true, true)
end

local function destroyCam()
    camToken = camToken + 1
    if not cam then return end
    RenderScriptCams(false, true, 500, true, false)
    DestroyCam(cam, false)
    cam = nil
end

local function moveCam(duration)
    if not cam then return createCam() end
    camToken = camToken + 1
    local mine = camToken
    local from = GetCamCoord(cam)
    local pos, look = camTarget()
    local startT, dur = GetGameTimer(), duration or 350
    CreateThread(function()
        while cam and mine == camToken do
            local t = math.min(1.0, (GetGameTimer() - startT) / dur)
            t = t * t * (3.0 - 2.0 * t)
            local c = from + (pos - from) * t
            SetCamCoord(cam, c.x, c.y, c.z)
            PointCamAtCoord(cam, look.x, look.y, look.z)
            if t >= 1.0 then break end
            Wait(0)
        end
    end)
end

local function openSession(sessionMode, shop, categoryNames)
    if shopOpen then return end
    if GetGameTimer() - lastClose < Config.OpenCooldown then return notify(T('wait')) end

    local skin = Skin.get()
    if not skin then return end

    originalSkin, currentShop, currentType, mode = skin, shop, nil, sessionMode
    camPreset, camZoom = 'full', 1.0
    shopOpen = true

    FreezeEntityPosition(PlayerPedId(), true)
    createCam()

    local categories = {}
    for _, c in ipairs(categoryNames) do
        categories[#categories + 1] = { name = c, label = Locale.type(c) }
    end
    SendNUIMessage({
        display = true, mode = sessionMode, category = categories, imageServer = Config.ImageServer,
        locale = localePayload(), worn = Wardrobe.worn(),
    })
    SetNuiFocus(true, true)
end

local function openShop(index)
    local shop = Config.Shops[index]
    if shop then openSession('shop', shop, shop.categories) end
end

local function openWardrobe()
    if shopOpen then return end
    local sex = Skin.sex()
    local have = {}
    for _, name in ipairs(Wardrobe.ownedNames()) do
        local item = Clothes.byName[name]
        if item and item.sex == sex then have[item.type] = true end
    end
    local list = {}
    for _, c in ipairs(CATEGORY_ORDER) do
        if have[c] then list[#list + 1] = c end
    end
    if #list == 0 then return notify(T('empty_wardrobe')) end
    wardrobeCats = have
    openSession('wardrobe', nil, list)
end

exports('openWardrobe', openWardrobe)

local function closeShop()
    if not shopOpen then return end
    shopOpen = false
    SetNuiFocus(false, false)
    destroyCam()
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    ClearPedTasks(ped)
    lastClose = GetGameTimer()
    if originalSkin then Skin.loadSkin(originalSkin) end
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if shopOpen then
        closeShop()
        SendNUIMessage({ hide = true })
    end
end)

CreateThread(function()
    while true do
        if shopOpen then
            DisableControlAction(0, 1, true)  DisableControlAction(0, 2, true)
            DisableControlAction(0, 24, true) DisableControlAction(0, 25, true)
            DisableControlAction(0, 140, true) DisableControlAction(0, 141, true) DisableControlAction(0, 142, true)
            DisableControlAction(0, 289, true) DisableControlAction(0, 170, true)
            DisableControlAction(0, 37, true)
            local ped = PlayerPedId()
            if IsEntityDead(ped) or IsPedCuffed(ped) then
                closeShop()
                SendNUIMessage({ hide = true })
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

local points = {}
for shopIndex, shop in ipairs(Config.Shops) do
    for _, coords in ipairs(shop.points) do
        points[#points + 1] = { coords = coords, shop = shopIndex }
    end
end

local function canInteract(ped)
    return not IsNuiFocused() and not IsEntityDead(ped) and not IsPedCuffed(ped) and not IsPedInAnyVehicle(ped, false)
end

CreateThread(function()
    local m = Config.Marker
    while true do
        local sleep = 1000
        if not shopOpen and Bridge.ready then
            local ped = PlayerPedId()
            local pc = GetEntityCoords(ped)
            for _, p in ipairs(points) do
                local d = #(pc - p.coords)
                if d < m.DrawDistance then
                    sleep = 0
                    DrawMarker(m.Type, p.coords.x, p.coords.y, p.coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                        m.Size.x, m.Size.y, m.Size.z, m.Color.r, m.Color.g, m.Color.b, m.Color.a,
                        false, false, 2, false, nil, nil, false)
                    if d < m.OpenDistance then
                        Bridge.helpText(T('help_open'))
                        if IsControlJustReleased(0, Config.Key) and canInteract(ped) then
                            openShop(p.shop)
                        end
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

CreateThread(function()
    local names = Locale.data().blip
    for _, shop in ipairs(Config.Shops) do
        if shop.blip then
            local cfg = shop.mask and Config.Blip.Mask or Config.Blip.Shop
            local blip = AddBlipForCoord(shop.blip.x, shop.blip.y, shop.blip.z)
            SetBlipSprite(blip, cfg.sprite)
            SetBlipDisplay(blip, 4)
            SetBlipScale(blip, cfg.scale)
            SetBlipColour(blip, cfg.colour)
            SetBlipAsShortRange(blip, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentString(shop.mask and names.mask or names.shop)
            EndTextCommandSetBlipName(blip)
        end
    end
end)

if Config.WardrobeCommand then
    RegisterCommand(Config.WardrobeCommand, function()
        if canInteract(PlayerPedId()) then openWardrobe() end
    end, false)
    if Config.WardrobeKey then
        RegisterKeyMapping(Config.WardrobeCommand, Locale.ui().wardrobe_title, 'keyboard', Config.WardrobeKey)
    end
end

local function ownedGroups(ctype)
    local sex = currentSex()
    local byId, order = {}, {}
    for _, name in ipairs(Wardrobe.ownedNames()) do
        local item = Clothes.byName[name]
        if item and item.type == ctype and item.sex == sex then
            local g = byId[item.id]
            if not g then
                g = { id = item.id, variants = {} }
                byId[item.id] = g
                order[#order + 1] = g
            end
            g.variants[#g.variants + 1] = item
        end
    end
    table.sort(order, function(a, b) return a.id < b.id end)
    for _, g in ipairs(order) do
        table.sort(g.variants, function(a, b) return a.variant < b.variant end)
    end
    return order
end

local function groupsFor(ctype)
    if mode == 'wardrobe' then return ownedGroups(ctype) end
    return Clothes.groups[ctype] and Clothes.groups[ctype][currentSex()] or {}
end

RegisterNUICallback('close', function(_, cb)
    closeShop()
    cb('ok')
end)

RegisterNUICallback('loadClothe', function(data, cb)
    cb('ok')
    local ctype = type(data) == 'table' and data.name or nil
    if not shopOpen or not categoryAllowed(ctype) then return end
    currentType = ctype
    camPreset = CAT_PRESET[ctype] or 'full'
    moveCam(450)

    local list = {}
    for _, g in ipairs(groupsFor(ctype)) do
        local first = g.variants[1]
        local members = {}
        for _, v in ipairs(g.variants) do members[#members + 1] = v.name end
        list[#list + 1] = {
            id = g.id, name = first.name, label = first.groupLabel, price = first.price,
            num = first.num, variants = #g.variants, members = members,
        }
    end
    SendNUIMessage({ loadClothe = { type = ctype, data = list } })
end)

RegisterNUICallback('loadColor', function(data, cb)
    cb('ok')
    local id = tonumber(data)
    if not shopOpen or not currentType or not id then return end

    local colors = {}
    for _, g in ipairs(groupsFor(currentType)) do
        if g.id == id then
            for _, v in ipairs(g.variants) do
                colors[#colors + 1] = { id = g.id, name = v.name, label = v.groupLabel, price = v.price, num = v.num }
            end
            break
        end
    end
    SendNUIMessage({ loadColor = colors })
end)

RegisterNUICallback('preview', function(data, cb)
    cb('ok')
    if shopOpen and type(data) == 'table' and type(data.num) == 'table' then applyStuff(data.num) end
end)

RegisterNUICallback('undress', function(data, cb)
    cb('ok')
    if not shopOpen or type(data) ~= 'table' then return end
    local def = Config.Defaults[currentSex()][data.category]
    if def then applyStuff(def) end
end)

RegisterNUICallback('restoreClothing', function(data, cb)
    cb('ok')
    if not shopOpen or type(data) ~= 'table' or not originalSkin then return end
    local keys = Clothes.keys[data.category]
    if not keys then return end
    local restore = {}
    for _, k in ipairs(keys) do restore[k] = originalSkin[k] end
    applyStuff(restore)
end)

RegisterNUICallback('wear', function(data, cb)
    cb('ok')
    if not shopOpen or mode ~= 'wardrobe' or type(data) ~= 'table' then return end
    local name = data.name
    local item = type(name) == 'string' and Clothes.byName[name] or nil
    if not item or not categoryAllowed(item.type) or Wardrobe.owned(name) < 1 then return end

    if Wardrobe.isWorn(name) then
        Wardrobe.unUseType(item.type)
        for k, v in pairs(Config.Defaults[currentSex()][item.type] or {}) do originalSkin[k] = v end
    elseif Wardrobe.wear(name) then
        for k, v in pairs(item.num) do originalSkin[k] = v end
    end
    SendNUIMessage({ worn = Wardrobe.worn() })
end)

RegisterNUICallback('rotation', function(direction, cb)
    cb('ok')
    if not shopOpen then return end
    local ped = PlayerPedId()
    SetEntityHeading(ped, GetEntityHeading(ped) + (tonumber(direction) == 1 and -5.0 or 5.0))
end)

RegisterNUICallback('resetCamera', function(_, cb)
    cb('ok')
    if not shopOpen then return end
    camPreset, camZoom = 'full', 1.0
    moveCam(450)
end)

RegisterNUICallback('zoom', function(direction, cb)
    cb('ok')
    if not shopOpen then return end
    camZoom = math.max(0.5, math.min(1.4, camZoom + (tonumber(direction) == 1 and -0.12 or 0.12)))
    moveCam(200)
end)

RegisterNUICallback('cameraPreset', function(name, cb)
    cb('ok')
    if not shopOpen or not CAM_PRESETS[name] then return end
    camPreset = name
    moveCam(450)
end)

RegisterNUICallback('tryout', function(data, cb)
    cb('ok')
    if not shopOpen or mode ~= 'shop' or type(data) ~= 'table' or not originalSkin then return end
    Skin.loadSkin(originalSkin)
    Wait(100)
    for _, entry in ipairs(data) do
        local item = type(entry) == 'table' and Clothes.byName[entry.name] or nil
        if item and categoryAllowed(item.type) then applyStuff(item.num) end
    end
    camPreset, camZoom = 'full', 1.0
    moveCam(450)
    if Config.TryoutEmote then ExecuteCommand('e ' .. Config.TryoutEmote) end
end)

RegisterNUICallback('buy', function(data, cb)
    cb('ok')
    if not shopOpen or mode ~= 'shop' or buying or type(data) ~= 'table' then return end

    local names = {}
    for _, entry in ipairs(data) do
        if type(entry) == 'table' and type(entry.name) == 'string' then names[#names + 1] = entry.name end
    end
    if #names == 0 then return end

    buying = true
    Bridge.callback('Unique_Clothe:buy', function(result)
        buying = false
        if type(result) ~= 'table' then
            return SendNUIMessage({ notification = { type = 'error', message = T('invalid') } })
        end
        if not result.success then
            return SendNUIMessage({ notification = { type = 'error', message = result.message } })
        end

        local purchased = {}
        for name in pairs(result.purchased or {}) do
            if Clothes.byName[name] then purchased[name] = true end
        end

        if Config.WearAfterBuy then
            local newSkin = deepCopy(originalSkin)
            for name in pairs(purchased) do
                for k, v in pairs(Clothes.byName[name].num) do newSkin[k] = v end
            end
            originalSkin = newSkin
            Skin.loadSkin(newSkin)
            for name in pairs(purchased) do Wardrobe.wear(name, true) end
        end

        SendNUIMessage({
            notification = { type = result.type or 'success', message = result.message },
            purchasedItems = purchased,
            worn = Wardrobe.worn(),
        })
    end, names)
end)
