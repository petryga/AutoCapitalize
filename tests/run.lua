-- Tiny test runner. No dependencies.
--   lua tests/run.lua                         (needs Lua 5.4: brew install lua)
--   hs -c 'dofile("/path/to/tests/run.lua")'  (uses Hammerspoon's own Lua; also runs init_smoke.lua)

local here = debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./"
package.path = here .. "../AutoCapitalize.spoon/?.lua;" .. package.path
package.loaded.rules, package.loaded.engine, package.loaded.context = nil, nil, nil

local passed, failed = 0, {}

local function show(v) return type(v) == "string" and string.format("%q", v) or tostring(v) end

_G.test = {
  eq = function(name, got, want)
    if got == want then passed = passed + 1
    else failed[#failed + 1] = name .. ": got " .. show(got) .. ", want " .. show(want) end
  end,
}

for _, file in ipairs({ "rules_test.lua", "engine_test.lua", "context_test.lua", "init_smoke.lua" }) do
  dofile(here .. file)
end

for _, f in ipairs(failed) do print("FAIL  " .. f) end
print(string.format("%d passed, %d failed", passed, #failed))

if not hs and #failed > 0 then os.exit(1) end
return #failed == 0
