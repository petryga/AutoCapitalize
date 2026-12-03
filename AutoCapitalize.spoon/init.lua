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

local START = R.START
local MAX = 24                          -- characters of context we read
local MARK = 0x41434150                 -- marks keys this Spoon types itself
local SETTINGS_KEY = "AutoCapitalize.disabledApps"
-- Reading a field inside the key handler holds the key until the app answers, so it gets a
-- tight budget. Background reads (after clicks, Return, app switches) can wait longer.
local TAP_BUDGET = 0.1
local BACKGROUND_TIMEOUT = 0.3

local props = hs.eventtap.event.properties
local types = hs.eventtap.event.types
local keys = hs.keycodes.map

local chromiumApps = {
  ["com.google.Chrome"] = true, ["com.google.Chrome.beta"] = true, ["com.google.Chrome.canary"] = true,
  ["com.brave.Browser"] = true, ["com.microsoft.edgemac"] = true, ["company.thebrowser.Browser"] = true,
  ["org.chromium.Chromium"] = true, ["com.vivaldi.Vivaldi"] = true, ["com.operasoftware.Opera"] = true,
}

local moveKeys = {}
for _, k in ipairs({ "left", "right", "up", "down", "escape", "home", "end", "pageup", "pagedown", "help" }) do
  if keys[k] then moveKeys[keys[k]] = true end
end

local S = {
  enabled = true,
  usingIME = false,
  generation = 0,     -- bumps on every reset, so stale background reads are dropped
  engine = nil,
}

local sets = {}

local function log(...) obj.logger.d(...) end

---------------------------------------------------------------------------
-- Accessibility: reading the focused field

local function exposeText(app)
  pcall(function()
    local ae = hs.axuielement.applicationElement(app)
    ae:setTimeout(BACKGROUND_TIMEOUT)
    ae:setAttributeValue("AXManualAccessibility", true)          -- Electron apps
    if chromiumApps[app:bundleID() or ""] then
      ae:setAttributeValue("AXEnhancedUserInterface", true)      -- Chrome and friends
    end
  end)
end

local function isCodeField(el)
  local classes = el:attributeValue("AXDOMClassList")
  if type(classes) == "table" then
    for _, c in ipairs(classes) do
      for _, code in ipairs(obj.codeClasses) do
        if type(c) == "string" and c:find(code, 1, true) then return true end
      end
    end
  end
  local desc = el:attributeValue("AXDescription")
  return type(desc) == "string" and desc:find("Editor content", 1, true) ~= nil
end

local function titleExcluded()
  local win = hs.window.focusedWindow()
  local title = win and win:title() or ""
  for _, t in ipairs(obj.excludedTitles) do
    if title:find(t, 1, true) then return true end
  end
  return false
end

--- Read the text before the cursor.
--- Returns text (START-prefixed at the start of the field), or nil + a reason to leave the
--- field alone, or nil + "slow" if the app didn't answer within `budget` seconds.
local function readContext(budget)
  local deadline = hs.timer.secondsSinceEpoch() + budget
  local function late() return hs.timer.secondsSinceEpoch() > deadline end
  local function timed(el)
    el:setTimeout(math.max(0.01, deadline - hs.timer.secondsSinceEpoch()))
    return el
  end

  if titleExcluded() then return nil, "excluded title" end

  local sys = timed(hs.axuielement.systemWideElement())
  local el = sys:attributeValue("AXFocusedUIElement")
  if not el then
    if late() then return nil, "slow" end
    local app = hs.application.frontmostApplication()
    if app then exposeText(app) end
    el = timed(sys):attributeValue("AXFocusedUIElement")
  end
  if late() then return nil, "slow" end
  if not el then return nil, "no focused element" end
  timed(el)

  if isCodeField(el) then return nil, "code editor" end

  local range = el:attributeValue("AXSelectedTextRange")
  if late() then return nil, "slow" end
  if type(range) ~= "table" or range.location == nil then return nil, "not a text field" end

  -- Only multi-line boxes (chat, notes, email bodies). Single-line fields (address bar,
  -- search boxes, email, username) and combo boxes (Google's search box) are left alone.
  local role = el:attributeValue("AXRole")
  local subrole = el:attributeValue("AXSubrole")
  if not (role == "AXTextArea" or role == "AXWebArea") or subrole == "AXSearchField" then
    return nil, "single-line field (" .. tostring(role) .. ")"
  end

  local loc = range.location
  if loc == 0 then
    local value = timed(el):attributeValue("AXValue")
    if type(value) ~= "string" then return late() and nil or "", late() and "slow" or nil end
    if not value:match("%S") then return START end                       -- empty field
    local total = el:attributeValue("AXNumberOfCharacters") or utf8.len(value) or #value
    if (range.length or 0) >= total then return START end                -- everything selected
    return ""   -- some apps report 0 wherever the cursor is: don't guess
  end

  local start = math.max(0, loc - MAX)
  local text = timed(el):parameterizedAttributeValue("AXStringForRange", { location = start, length = loc - start })
  if type(text) ~= "string" then
    if late() then return nil, "slow" end
    local value = timed(el):attributeValue("AXValue")
    if type(value) ~= "string" then return late() and nil or "", late() and "slow" or nil end
    text = R.utf16Sub(value, start, loc)
  end
  text = R.normalize(text)
  if start == 0 then text = START .. text end
  return text
end

---------------------------------------------------------------------------
-- State changes

--- Forget what we know about the cursor. With `delay`, read the field in the background
--- after that many seconds, so the next keypress doesn't have to wait for the app.
local function reset(delay)
  if S.engine then S.engine:reset() end
  S.generation = S.generation + 1
  if delay and S.enabled then
    local gen = S.generation
    obj._prefetch = hs.timer.doAfter(delay, function()
      if S.generation ~= gen or not S.engine or not S.engine:needsContext() then return end
      local ok, ctx = pcall(readContext, BACKGROUND_TIMEOUT)
      -- Keep only a good answer. If the field isn't ready yet, the next key asks again.
      if ok and ctx and S.generation == gen and S.engine:needsContext() then S.engine:setContext(ctx) end
    end)
  end
end

local function appExcluded(bundleID)
  if not bundleID then return false end
  if sets.disabled[bundleID] then return true end
  if sets.apps[bundleID] then return true end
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
  if not S.enabled or S.usingIME then return false end

  local app = hs.application.frontmostApplication()
  if app and appExcluded(app:bundleID()) then return false end

  local E = S.engine
  local flags = event:getFlags()
  local code = event:getKeyCode()

  -- Shortcuts (paste, undo, select all...) and cursor movement: read the field again.
  if flags.cmd or flags.ctrl or flags.alt or moveKeys[code] then reset(0.1) return false end

  -- Return and Tab finish the word, then we read the field again: Return might have sent a
  -- message, picked an autocomplete item or started a new line.
  if code == keys["return"] or code == keys["padenter"] or code == keys["tab"] then
    local action = E:lineKey(code == keys["tab"] and "\t" or "\n")
    local swallowed = perform(action, event, flags)
    reset(code == keys["tab"] and 0.1 or 0.3)
    return swallowed
  end

  if code == keys["forwarddelete"] then return false end   -- text before the cursor is unchanged
  if code == keys["delete"] then E:delete() return false end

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
      reset(0.05)   -- the app is slow: let this key through and read in the background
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
  return hs.settings.get(SETTINGS_KEY) or {}
end

local function setDisabled(bundleID, off)
  local list = {}
  for _, id in ipairs(disabledList()) do if id ~= bundleID then list[#list + 1] = id end end
  if off then list[#list + 1] = bundleID end
  hs.settings.set(SETTINGS_KEY, list)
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
      if app then exposeText(app) end
      reset(0.2)
    end
  end)

  local function checkIME() S.usingIME = hs.keycodes.currentMethod() ~= nil end
  checkIME()
  hs.keycodes.inputSourceChanged(function() checkIME() reset() end)
  self._watchingInput = true

  local front = hs.application.frontmostApplication()
  if front then exposeText(front) end

  self._keyTap:start()
  self._mouseTap:start()
  self._appWatcher:start()

  -- macOS switches an event tap off if it is ever too slow. Switch it back on.
  self._watchdog = hs.timer.doEvery(5, function()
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
  for _, name in ipairs({ "_keyTap", "_mouseTap", "_appWatcher", "_watchdog", "_prefetch" }) do
    if self[name] then self[name]:stop() self[name] = nil end
  end
  if self._menubar then self._menubar:delete() self._menubar = nil end
  if self._watchingInput then hs.keycodes.inputSourceChanged(nil) self._watchingInput = false end
  reset()
  return self
end

--- AutoCapitalize:toggle()
--- Method
--- Turns capitalizing on or off (the keyboard watcher keeps running).
function obj:toggle()
  S.enabled = not S.enabled
  reset()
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
