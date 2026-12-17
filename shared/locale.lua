Locale = {}

local function current()
    return Locales[Config.Locale] or Locales['en']
end

function Locale.data()
    return current()
end

function Locale.t(key, ...)
    local s = current().strings[key] or Locales['en'].strings[key] or key
    if select('#', ...) > 0 then return s:format(...) end
    return s
end

function Locale.type(ctype)
    return current().types[ctype] or Locales['en'].types[ctype] or ctype
end

function Locale.ui()
    local base, cur = Locales['en'].ui, current().ui
    local out = {}
    for k, v in pairs(base) do out[k] = cur[k] or v end
    return out
end
