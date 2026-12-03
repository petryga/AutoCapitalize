--- === AutoCapitalize ===
---
--- Capitalizes the first letter of every sentence as you type, in any Mac app.
---
--- Works in chat boxes, notes and email bodies, including Chrome and Electron apps
--- (Slack, Discord, Notion, Claude). Stays out of terminals, code editors, search boxes,
--- address bars and single-line fields.
---
--- Download: https://github.com/petryga/AutoCapitalize

local obj = {}
obj.__index = obj

obj.name = "AutoCapitalize"
obj.version = "1.0.0"
obj.author = "Alexandra Petryga"
obj.homepage = "https://github.com/petryga/AutoCapitalize"
obj.license = "MIT - https://opensource.org/licenses/MIT"

local R = dofile(hs.spoons.resourcePath("rules.lua"))
local Engine = assert(loadfile(hs.spoons.resourcePath("engine.lua")))(R)
local Context = assert(loadfile(hs.spoons.resourcePath("context.lua")))(R)
obj.rules = R

---------------------------------------------------------------------------
-- Settings (change these before calling :start())

--- AutoCapitalize.excludedApps
--- Variable
--- Bundle IDs of apps to leave alone. An entry ending in "*" matches every ID that starts with it.
obj.excludedApps = {
  -- Terminals
  "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty",
  "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm", "co.zeit.hyper", "org.tabby",
  -- Code editors and IDEs
  "com.microsoft.VSCode", "com.microsoft.VSCodeInsiders", "com.vscodium", "com.todesktop.230313mzl4w4u92",
  "com.exafunction.windsurf", "dev.zed.Zed", "dev.zed.Zed-Preview", "com.apple.dt.Xcode",
  "com.google.android.studio", "com.jetbrains.*", "com.sublimetext.*", "com.panic.Nova",
  "com.barebones.bbedit", "com.coteditor.CotEditor", "org.vim.MacVim", "org.gnu.Emacs",
  "com.apple.ScriptEditor2", "org.hammerspoon.Hammerspoon",
  -- API clients
  "com.postmanlabs.*", "com.insomnia.app", "com.usebruno.app", "com.luckymarmot.Paw", "com.rapidapi.*",
  "com.httpie.desktop", "io.hoppscotch.desktop",
  -- Database apps
  "com.tinyapp.TablePlus", "org.jkiss.dbeaver.*", "com.sequel-ace.sequel-ace", "com.sequelpro.SequelPro",
  "at.eggerapps.*", "com.mongodb.compass", "io.beekeeperstudio.desktop", "org.pgadmin.pgadmin4",
  "com.azuredatastudio.oss", "com.microsoft.azuredatastudio", "org.RedisLabs.*", "com.redis.*",
  "com.prisma.studio", "com.dbngin.*", "com.mysql.workbench", "com.oracle.workbench.MySQLWorkbench",
  "com.navicat.*", "com.3t.*", "com.surrealdb.*", "com.supabase.*",
}

--- AutoCapitalize.excludedTitles
--- Variable
--- Window titles (usually browser tabs) to leave alone. Matched as plain text anywhere in the title.
obj.excludedTitles = {
  "Google Docs", "Google Sheets", "Google Slides", "Colab", "Jupyter",
  "Visual Studio Code", "github.dev", "CodeSandbox", "Replit", "DevTools",
  "LeetCode", "HackerRank", "CoderPad", "CodeSignal", "NeetCode", "Codewars", "Exercism",
}

--- AutoCapitalize.codeClasses
--- Variable
--- CSS classes that mark a code editor inside a web page or Electron app.
obj.codeClasses = { "inputarea", "monaco", "cm-content", "CodeMirror", "ace_text-input" }

--- AutoCapitalize.lowercaseWords
--- Variable
--- Words that start with a lowercase letter. At the start of a sentence they're written exactly
--- as listed, whatever capitals were typed after the first letter ("iphone" -> "iPhone").
obj.lowercaseWords = R.defaultLowercaseWords

--- AutoCapitalize.abbreviations
--- Variable
--- Abbreviations that end with a dot but don't end a sentence.
obj.abbreviations = R.defaultAbbreviations

--- AutoCapitalize.doubleCapsOK
--- Variable
--- Words that really start with two capitals then lowercase (not a typo).
obj.doubleCapsOK = R.defaultDoubleCapsOK

--- AutoCapitalize.capitalizeI
--- Variable
--- Turn a lone "i" into "I". Default true.
obj.capitalizeI = true

--- AutoCapitalize.fixDoubleCapitals
--- Variable
--- Turn "THe" into "The". Default true.
obj.fixDoubleCapitals = true

--- AutoCapitalize.listItems
--- Variable
--- Capitalize the first letter of list items ("- item", "1) item"). Default true.
obj.listItems = true

--- AutoCapitalize.showMenubar
--- Variable
--- Show the "Aa" menu bar item. Default true.
obj.showMenubar = true

--- AutoCapitalize.logger
--- Variable
--- Logger object. Set `spoon.AutoCapitalize.logger.setLogLevel("debug")` to see decisions.
obj.logger = hs.logger.new("AutoCap", "warning")

---------------------------------------------------------------------------
-- Internal state

local MARK = 0x41434150                 -- marks keys this Spoon types itself
local SETTINGS_DISABLED = "AutoCapitalize.disabledApps"
local SETTINGS_ENABLED = "AutoCapitalize.enabled"
-- Reading a field inside the key handler holds the key until the app answers, so it gets a
-- tight budget. Background reads (after clicks, Return, app switches) can wait longer.
local TAP_BUDGET = 0.1
local BACKGROUND_BUDGET = 0.3

local props = hs.eventtap.event.properties
local types = hs.eventtap.event.types
local keys = hs.keycodes.map

local chromiumApps = {
  ["com.google.Chrome"] = true, ["com.google.Chrome.beta"] = true, ["com.google.Chrome.canary"] = true,
  ["com.brave.Browser"] = true, ["com.microsoft.edgemac"] = true, ["company.thebrowser.Browser"] = true,
  ["org.chromium.Chromium"] = true, ["com.vivaldi.Vivaldi"] = true, ["com.operasoftware.Opera"] = true,
}

local function keySet(names)
  local set = {}
  for _, k in ipairs(names) do if keys[k] then set[keys[k]] = true end end
  return set
end

local moveKeys = keySet({ "left", "right", "up", "down", "escape", "home", "end", "pageup", "pagedown", "help" })
-- Cmd/Ctrl shortcuts that change neither the text nor the focus: copy, save, bold, italic, underline.
local harmlessShortcuts = keySet({ "c", "s", "b", "i", "u" })

local S = {
  enabled = true,
  frontID = nil,      -- bundle ID of the front app (kept up to date by the app watcher)
  exposed = {},       -- pids of apps already asked to share their text
  generation = 0,     -- bumps on every reset, so stale background reads are dropped
  waiting = false,    -- the app was slow: let keys through until a pause, then read the field
  engine = nil,
}

local sets = {}

local function log(...) obj.logger.d(...) end

---------------------------------------------------------------------------
-- Accessibility

--- Ask an app to share its text with other apps, once per process.
--- Electron apps need AXManualAccessibility; Chromium browsers need AXEnhancedUserInterface.
local function exposeText(app)
  if not app then return end
  local pid = app:pid()
  if S.exposed[pid] then return end
  S.exposed[pid] = true
  pcall(function()
    local ae = hs.axuielement.applicationElement(app)
    ae:setTimeout(0.2)
    ae:setAttributeValue("AXManualAccessibility", true)
    if chromiumApps[app:bundleID() or ""] then ae:setAttributeValue("AXEnhancedUserInterface", true) end
  end)
end

local function timed(el, timeout) el:setTimeout(timeout) return el end

--- The real Accessibility adapter for context.lua.
local ax = {
  now = hs.timer.secondsSinceEpoch,
  windowTitle = function(timeout)
    local appEl = timed(hs.axuielement.systemWideElement(), timeout):attributeValue("AXFocusedApplication")
    local win = appEl and timed(appEl, timeout):attributeValue("AXFocusedWindow")
    return win and timed(win, timeout):attributeValue("AXTitle") or nil
  end,
  focusedElement = function(timeout)
    return timed(hs.axuielement.systemWideElement(), timeout):attributeValue("AXFocusedUIElement")
  end,
  expose = function() exposeText(hs.application.frontmostApplication()) end,
  attr = function(el, name, timeout) return timed(el, timeout):attributeValue(name) end,
  param = function(el, name, arg, timeout) return timed(el, timeout):parameterizedAttributeValue(name, arg) end,
}

local function readContext(budget)
  return Context.read(ax, budget, { excludedTitles = obj.excludedTitles, codeClasses = obj.codeClasses })
end

---------------------------------------------------------------------------
-- State changes

--- Forget what we know about the cursor. With `delay`, read the field in the background
--- after that many seconds, so the next keypress doesn't have to wait for the app.
--- Calls in quick succession (a held arrow key) share one read.
--- With `waitForPause`, keys pass through untouched until the read has happened (used when the
--- app is slow, so the read is sure to include everything typed meanwhile).
local function reset(delay, waitForPause)
  if S.engine then S.engine:reset() end
  S.generation = S.generation + 1
  S.waiting = waitForPause and true or false
  if obj._prefetch then obj._prefetch:stop() obj._prefetch = nil end
  if delay and S.enabled then
    local gen = S.generation
    obj._prefetch = hs.timer.doAfter(delay, function()
      obj._prefetch = nil
      if S.generation ~= gen or not S.engine or not S.engine:needsContext() then return end
      local ok, ctx, why = pcall(readContext, BACKGROUND_BUDGET)
      if S.generation ~= gen or not S.engine:needsContext() then return end
      if ok and ctx then
        S.engine:setContext(ctx)
        S.waiting = false
      elseif S.waiting and not (ok and why == "slow") then
        S.engine:setContext(nil)   -- not a field we handle: stay off until the next reset
        S.waiting = false
      end
      -- Otherwise keep only a good answer: the next key asks again (or, when waiting,
      -- the next pause does).
    end)
  end
end

local PAUSE = 0.15   -- seconds without typing before reading a slow app's field

local function appExcluded(bundleID)
  if not bundleID then return false end
  if sets.disabled[bundleID] or sets.apps[bundleID] then return true end
  for _, prefix in ipairs(sets.appPrefixes) do
    if bundleID:sub(1, #prefix) == prefix then return true end
  end
  return false
end

---------------------------------------------------------------------------
-- Typing keys ourselves

local function mark(e) e:setProperty(props.eventSourceUserData, MARK) return e end

local function postKey(code, mods, str)
  for _, down in ipairs({ true, false }) do
    local e = hs.eventtap.event.newKeyEvent(mods, code, down)
    if str then e:setUnicodeString(str) end
    mark(e):post()
  end
end

local function postText(text)
  for _, c in utf8.codes(text) do
    local chr = utf8.char(c)
    if chr:match("^%u$") then postKey(keys[chr:lower()], { "shift" }, chr)
    else postKey(keys[chr] or 0, {}, chr) end
  end
end

--- Carry out an engine action for `event`. Returns true if we swallowed the key.
local function perform(action, event, flags)
  if not action then return false end
  if action.upper then
    flags.shift = true
    event:setFlags(flags)
    event:setUnicodeString(action.upper)
    return false
  end
  log("rewrote '" .. action.old .. "' as '" .. action.new .. "'")
  for _ = 1, utf8.len(action.old) do postKey(keys["delete"], {}) end
  postText(action.new)
  mark(event:copy()):post()
  return true
end

---------------------------------------------------------------------------
-- The key handler

--- Returns true to swallow the key (because we typed a corrected version ourselves).
local function handleKey(event)
  if event:getProperty(props.eventSourceUserData) == MARK then return false end
  if appExcluded(S.frontID) then return false end
  if hs.keycodes.currentMethod() then return false end   -- Chinese/Japanese/Korean... input methods

  local E = S.engine
  local flags = event:getFlags()
  local code = event:getKeyCode()

  -- Cmd/Ctrl shortcuts: paste, undo, select all, find, new tab... may change the text or the
  -- focus, so read the field again. Copy, save and text styles don't.
  if flags.cmd or flags.ctrl then
    if not harmlessShortcuts[code] then reset(0.1) end
    return false
  end
  if moveKeys[code] then reset(0.1) return false end

  -- Return and Tab finish the word, then we read the field again: Return might have sent a
  -- message, picked an autocomplete item or started a new line.
  if code == keys["return"] or code == keys["padenter"] or code == keys["tab"] then
    local action = E:lineKey(code == keys["tab"] and "\t" or "\n")
    local swallowed = perform(action, event, flags)
    reset(code == keys["tab"] and 0.1 or 0.3)
    return swallowed
  end

  -- The app was slow: let keys through untouched and read the field after a pause in typing.
  if S.waiting then reset(PAUSE, true) return false end

  if code == keys["forwarddelete"] then return false end   -- text before the cursor is unchanged
  if code == keys["delete"] then
    if flags.alt then reset(0.1) else E:delete() end        -- Option+Delete removes a whole word
    return false
  end

  -- Everything else types a character. That includes Option+letter (ą, å, é on many layouts).
  local ch = event:getCharacters()
  if not ch or ch == "" then return false end
  local okcp, cp = pcall(utf8.codepoint, ch)
  if okcp and cp and cp >= 0xF700 and cp <= 0xF8FF then reset(0.1) return false end  -- F-keys etc.
  ch = R.normalize(ch)

  if E:needsContext() then
    local ok, ctx, why = pcall(readContext, TAP_BUDGET)
    if ok and ctx then
      E:setContext(ctx)
    elseif ok and why == "slow" then
      reset(PAUSE, true)   -- the app is slow: let keys through, read after a pause in typing
      return false
    else
      E:setContext(nil)
      log("leaving field alone: " .. tostring(ok and why or ctx))
    end
  end

  return perform(E:char(ch), event, flags)
end

---------------------------------------------------------------------------
-- Menu bar

local function disabledList()
  return hs.settings.get(SETTINGS_DISABLED) or {}
end

local function setDisabled(bundleID, off)
  local list = {}
  for _, id in ipairs(disabledList()) do if id ~= bundleID then list[#list + 1] = id end end
  if off then list[#list + 1] = bundleID end
  hs.settings.set(SETTINGS_DISABLED, list)
  sets.disabled = R.toSet(list)
  reset()
end

local function updateMenubar()
  if not obj._menubar then return end
  obj._menubar:setTitle(S.enabled and "Aa" or "aa")
  obj._menubar:setTooltip(S.enabled and "Auto-Capitalize is on" or "Auto-Capitalize is off")
end

local function menuItems()
  local items = {
    { title = S.enabled and "Turn off" or "Turn on", fn = function() obj:toggle() end },
  }
  local app = hs.application.frontmostApplication()
  local id = app and app:bundleID()
  if id and id ~= "org.hammerspoon.Hammerspoon" then
    if sets.disabled[id] then
      items[#items + 1] = { title = "Turn back on in " .. app:name(), fn = function() setDisabled(id, false) end }
    elseif appExcluded(id) then
      items[#items + 1] = { title = "Always off in " .. app:name(), disabled = true }
    else
      items[#items + 1] = { title = "Turn off in " .. app:name(), fn = function() setDisabled(id, true) end }
    end
  end
  items[#items + 1] = { title = "-" }
  items[#items + 1] = { title = "AutoCapitalize " .. obj.version, disabled = true }
  return items
end

---------------------------------------------------------------------------
-- Public API

local function startTaps()
  if obj._keyTap then obj._keyTap:start() end
  if obj._mouseTap then obj._mouseTap:start() end
end

local function stopTaps()
  if obj._keyTap then obj._keyTap:stop() end
  if obj._mouseTap then obj._mouseTap:stop() end
end

--- AutoCapitalize:start()
--- Method
--- Starts watching the keyboard. Settings are read here, so change them before calling this.
function obj:start()
  self:stop()
  sets.apps, sets.appPrefixes = {}, {}
  for _, id in ipairs(self.excludedApps) do
    if id:sub(-1) == "*" then sets.appPrefixes[#sets.appPrefixes + 1] = id:sub(1, -2)
    else sets.apps[id] = true end
  end
  sets.disabled = R.toSet(disabledList())
  S.engine = Engine.new({
    abbreviations = R.toSet(self.abbreviations, true),
    lowercaseWords = R.toCaseMap(self.lowercaseWords),
    doubleCapsOK = self.doubleCapsOK,
    capitalizeI = self.capitalizeI,
    fixDoubleCapitals = self.fixDoubleCapitals,
    listItems = self.listItems,
  })
  S.enabled = hs.settings.get(SETTINGS_ENABLED) ~= false

  self._keyTap = hs.eventtap.new({ types.keyDown }, function(event)
    local ok, result = pcall(handleKey, event)
    if not ok then
      reset()
      self.logger.e("error: " .. tostring(result))
      return false
    end
    return result == true
  end)

  -- A click moves the cursor somewhere we can't see; read the field once the click is done.
  self._mouseTap = hs.eventtap.new({ types.leftMouseDown, types.rightMouseDown, types.otherMouseDown,
                                     types.leftMouseUp }, function(event)
    if event:getType() == types.leftMouseUp then reset(0.1) else reset() end
    return false
  end)

  self._appWatcher = hs.application.watcher.new(function(_, kind, app)
    if kind == hs.application.watcher.activated then
      S.frontID = app and app:bundleID()
      reset(0.2)
      -- Ask the app to share its text (once per app), outside of any key press.
      obj._expose = hs.timer.doAfter(0, function() exposeText(app) end)
    elseif kind == hs.application.watcher.terminated and app then
      S.exposed[app:pid()] = nil
    end
  end)

  local front = hs.application.frontmostApplication()
  S.frontID = front and front:bundleID()
  exposeText(front)

  self._appWatcher:start()
  if S.enabled then startTaps() end

  -- macOS switches an event tap off if it is ever too slow. Switch it back on.
  self._watchdog = hs.timer.doEvery(5, function()
    if not S.enabled then return end
    if self._keyTap and not self._keyTap:isEnabled() then reset() self._keyTap:start() end
    if self._mouseTap and not self._mouseTap:isEnabled() then self._mouseTap:start() end
  end)

  if self.showMenubar then
    self._menubar = hs.menubar.new()
    self._menubar:setMenu(menuItems)
    updateMenubar()
  end
  return self
end

--- AutoCapitalize:stop()
--- Method
--- Stops watching the keyboard and removes the menu bar item.
function obj:stop()
  for _, name in ipairs({ "_keyTap", "_mouseTap", "_appWatcher", "_watchdog", "_prefetch", "_expose" }) do
    if self[name] then self[name]:stop() self[name] = nil end
  end
  if self._menubar then self._menubar:delete() self._menubar = nil end
  reset()
  return self
end

--- AutoCapitalize:toggle()
--- Method
--- Turns capitalizing on or off. The choice is remembered across Hammerspoon restarts.
function obj:toggle()
  S.enabled = not S.enabled
  hs.settings.set(SETTINGS_ENABLED, S.enabled)
  reset()
  if S.enabled then startTaps() else stopTaps() end
  updateMenubar()
  hs.alert.show("Auto-Capitalize " .. (S.enabled and "on" or "off"))
  return self
end

--- AutoCapitalize:isEnabled()
--- Method
--- Returns true if capitalizing is on.
function obj:isEnabled() return S.enabled end

--- AutoCapitalize:bindHotkeys(mapping)
--- Method
--- Binds hotkeys. Supported key: `toggle`.
--- Example: `spoon.AutoCapitalize:bindHotkeys({ toggle = { { "ctrl", "alt", "cmd" }, "c" } })`
function obj:bindHotkeys(mapping)
  hs.spoons.bindHotkeysToSpec({ toggle = function() self:toggle() end }, mapping)
  return self
end

return obj
