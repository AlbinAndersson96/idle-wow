local H = dofile("tests/helpers.lua")
local F = H.loadAddon(H.PURE).Format or {}

test("short_small", function()
    eq(F.Short(0), "0")
    eq(F.Short(999.9), "999")
    eq(F.Short(12480), "12,480")
    eq(F.Short(999999), "999,999")
end)

test("short_suffixes", function()
    eq(F.Short(1234567), "1.23M")
    eq(F.Short(5e9), "5.00B")
    eq(F.Short(1e12), "1.00T")
end)

test("short_handles_huge", function()
    truthy(#F.Short(1e40) > 0)
    eq(F.Short(math.huge), "∞")
    eq(F.Short(0 / 0), "?")
end)

test("percent_format", function()
    eq(F.Percent(0.07), "7%"); eq(F.Percent(0.015), "1.5%"); eq(F.Percent(0), "0%")
    local s = 0; for _ = 1, 7 do s = s + 0.01 end
    eq(F.Percent(s), "7%")
end)
