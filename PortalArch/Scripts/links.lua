-- Enlaces entre arcos, guardados por planeta y posición respecto a su centro.
local L = {}

local function near(a, b, tol)
    if a.planet ~= b.planet then return false end
    local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
    return x * x + y * y + z * z <= tol * tol
end
L.near = near

local function side(s)
    return string.format("{planet=%q,x=%.1f,y=%.1f,z=%.1f,front=%d}", s.planet, s.x, s.y, s.z, s.front)
end

local function data(v)
    if type(v) == "number" then return string.format("%.3f", v) elseif type(v) ~= "table" then return string.format("%q", v) end
    local keys, out = {}, {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do out[#out + 1] = (type(k) == "string" and k .. "=" or "") .. data(v[k]) end
    return "{" .. table.concat(out, ",") .. "}"
end

L.data = data

local function field(k, name) return k[name] and #k[name] > 0 and "," .. name .. "=" .. data(k[name]) or "" end

function L.encode(list)
    local out = { "return {" }
    for _, k in ipairs(list) do out[#out + 1] = "  {a=" .. side(k.a) .. ",b=" .. side(k.b) .. field(k, "rails") .. field(k, "cables") .. "}," end
    out[#out + 1] = "}"
    return table.concat(out, "\n") .. "\n"
end

function L.decode(text)
    local f = load(text, "links", "t", {})
    local ok, t = pcall(f or error)
    return ok and type(t) == "table" and t or {}
end

-- Índice del enlace y lado ("a"/"b") que corresponde a un arco.
function L.find(list, spot, tol)
    for i, k in ipairs(list) do
        if near(k.a, spot, tol) then return i, "a" end
        if near(k.b, spot, tol) then return i, "b" end
    end
end

-- Cada arco pertenece como mucho a una pareja.
function L.link(list, a, b, tol)
    if near(a, b, tol) then return false end
    for i = #list, 1, -1 do
        local k = list[i]
        if near(k.a, a, tol) or near(k.b, a, tol) or near(k.a, b, tol) or near(k.b, b, tol) then table.remove(list, i) end
    end
    list[#list + 1] = { a = a, b = b }
    return true
end

return L
