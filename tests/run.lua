-- Minimal test runner. Run from the repo root: luajit tests/run.lua
-- Runs every tests/test_*.lua in sorted order; exits 1 if anything fails.

local passed, failed = 0, 0
local current = "?"

local function fmt(v)
    if type(v) == "string" then return ("%q"):format(v) end
    return tostring(v)
end

local function fail(msg)
    error({ assertion = msg }, 3)
end

function eq(actual, expected, msg)
    if actual ~= expected then
        fail(("%sexpected %s, got %s"):format(msg and (msg .. ": ") or "", fmt(expected), fmt(actual)))
    end
end

function near(actual, expected, eps, msg)
    eps = eps or 1e-6
    if type(actual) ~= "number" or math.abs(actual - expected) > eps then
        fail(("%sexpected %s (±%g), got %s"):format(msg and (msg .. ": ") or "", fmt(expected), eps, fmt(actual)))
    end
end

function truthy(v, msg)
    if not v then fail(msg or "expected a truthy value") end
end

function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        local text = type(err) == "table" and err.assertion or tostring(err)
        io.write(("FAIL %s > %s\n     %s\n"):format(current, name, text))
    end
end

local files = {}
local p = io.popen("ls tests/test_*.lua 2>/dev/null")
for line in p:lines() do files[#files + 1] = line end
p:close()
table.sort(files)

for _, file in ipairs(files) do
    current = file:match("([^/]+)%.lua$")
    local chunk, err = loadfile(file)
    if not chunk then
        failed = failed + 1
        io.write(("FAIL %s (load)\n     %s\n"):format(current, err))
    else
        local ok, runErr = pcall(chunk)
        if not ok then
            failed = failed + 1
            io.write(("FAIL %s (top level)\n     %s\n"):format(current, tostring(runErr)))
        end
    end
end

io.write(("%d passed, %d failed\n"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
