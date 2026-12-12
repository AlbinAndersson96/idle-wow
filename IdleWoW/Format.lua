-- Number formatting for display. Pure Lua, no WoW API.
local ADDON, ns = ...

local Format = {}
ns.Format = Format

-- Index i holds the suffix for 10^(3 * (i + 1)): 1 = million, 2 = billion, ...
local SUFFIXES = { "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

local function withCommas(n)
    local s = ("%d"):format(n)
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

-- 12480 -> "12,480"; 1234567 -> "1.23M"; beyond the suffix list -> "1.00e+40".
function Format.Short(n)
    if n ~= n then return "?" end
    if n == math.huge then return "∞" end
    if n < 0 then return "-" .. Format.Short(-n) end
    if n < 1e6 then return withCommas(math.floor(n)) end

    local tier = math.floor(math.log10(n) / 3) -- 2 = millions
    local text = ("%.2f"):format(n / 10 ^ (tier * 3))
    if text == "1000.00" then
        tier = tier + 1
        text = "1.00"
    end
    local suffix = SUFFIXES[tier - 1]
    if not suffix then return ("%.2e"):format(n) end
    return text .. suffix
end

-- A bonus fraction as a percent: 0.07 -> "7%", 0.015 -> "1.5%". Rounds away float drift.
function Format.Percent(fraction)
    local pct = math.floor(fraction * 10000 + 0.5) / 100
    return ("%g%%"):format(pct)
end
