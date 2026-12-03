-- Smoke test for init.lua. Runs only inside Hammerspoon (hs -c), where the real APIs exist.
-- Loads a second copy of the Spoon, starts and stops it (no taps stay on, no settings change),
-- then calls its internal functions directly.
if not hs then return end
local eq = test.eq
local here = debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./"

local ok, o = pcall(dofile, here .. "../AutoCapitalize.spoon/init.lua")
eq("init.lua loads", ok, true)
if not ok then print(o) return end

o.showMenubar = false
o.logger = hs.logger.new("AutoCapSmoke", "nothing")
eq("start", (pcall(o.start, o)), true)
eq("stop", (pcall(o.stop, o)), true)

local T = o._test
eq("appExcluded defined", type(T.appExcluded), "function")
eq("usingIME defined", type(T.usingIME), "function")
eq("prefetch defined", type(T.prefetch), "function")

-- the background read after a click, Return or app switch
T.reset()
local okP, errP = pcall(T.prefetch, T.state.generation)
eq("background read runs", okP and "ok" or tostring(errP), "ok")

-- only the listed apps and browsers (the default)
eq("only: Slack on", T.appExcluded("com.tinyspeck.slackmacgap"), false)
eq("only: Chrome on (site decides)", T.appExcluded("com.google.Chrome"), false)
eq("only: Firefox on (site decides)", T.appExcluded("org.mozilla.firefox"), false)
eq("only: Terminal off", T.appExcluded("com.apple.Terminal"), true)
eq("only: Notes off", T.appExcluded("com.apple.Notes"), true)
eq("only: no bundle ID off", T.appExcluded(nil), true)

-- everywhere mode: the exclusion lists
o.everywhere = true
T.state.excludedCache = {}
eq("everywhere: Terminal excluded", T.appExcluded("com.apple.Terminal"), true)
eq("everywhere: JetBrains prefix excluded", T.appExcluded("com.jetbrains.intellij"), true)
eq("everywhere: Notes on", T.appExcluded("com.apple.Notes"), false)
o.everywhere = false
T.state.excludedCache = {}

-- a key press goes through the handler without errors (the letter isn't posted anywhere)
T.reset()
local key = hs.eventtap.event.newKeyEvent({}, "a", true)
local okK, errK = pcall(T.handleKey, key)
eq("key handler runs", okK and "ok" or tostring(errK), "ok")
local copy = hs.eventtap.event.newKeyEvent({ "cmd" }, "v", true)
local okV, errV = pcall(T.handleKey, copy)
eq("Cmd+V handler runs", okV and "ok" or tostring(errV), "ok")

local send = hs.eventtap.event.newKeyEvent({ "cmd" }, "return", true)
local okR, errR = pcall(T.handleKey, send)
eq("Cmd+Return handler runs", okR and "ok" or tostring(errR), "ok")
local tab = hs.eventtap.event.newKeyEvent({ "ctrl" }, "tab", true)
local okT, errT = pcall(T.handleKey, tab)
eq("Ctrl+Tab handler runs", okT and "ok" or tostring(errT), "ok")
-- reset reuses one timer
T.reset(5) local t1 = o._prefetch
T.reset(5) eq("one timer for repeated resets", o._prefetch, t1)

-- the menu builds (it reads the front app and, in a browser, the page address)
local okM, items = pcall(T.menuItems)
eq("menu builds", okM and type(items) == "table" and "ok" or tostring(items), "ok")

o:stop()
