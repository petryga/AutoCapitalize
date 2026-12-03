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
--- Words that keep a lowercase first letter at the start of a sentence (matched ignoring case).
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
local MAX = 24                          -- characters of context we keep / read
local AX_TIMEOUT = 0.2                  -- seconds we wait for an app to answer
local MARK = 0x41434150                 -- marks keys this Spoon types itself
local SETTINGS_KEY = "AutoCapitalize.disabledApps"

local props = hs.eventtap.event.properties
local types = hs.eventtap.event.types
local keys = hs.keycodes.map

local chromiumApps = {
  ["com.google.Chrome"] = true, ["com.google.Chrome.beta"] = true, ["com.google.Chrome.canary"] = true,
  ["com.brave.Browser"] = true, ["com.microsoft.edgemac"] = true, ["company.thebrowser.Browser"] = true,
  ["org.chromium.Chromium"] = true, ["com.vivaldi.Vivaldi"] = true, ["com.operasoftware.Opera"] = true,
}

local navKeys = {}
for _, k in ipairs({ "left", "right", "up", "down", "escape", "tab", "home", "end", "pageup", "pagedown",
                     "return", "padenter", "help" }) do
  if keys[k] then navKeys[keys[k]] = true end
end

local S = {
  enabled = true,
  buffer = nil,       -- text just before the cursor; nil = unknown (ask the app)
  fieldOff = false,   -- this field is code / unreadable / single-line: leave it alone
  lastAuto = false,   -- the last key was a capital we added
  suppress = false,   -- you deleted our capital: leave the next letter as typed
  pending = nil,      -- word whose first letter we capitalized: { typed, cap, text }
  pendingDot = nil,   -- same, just ended with "." (could be a domain: "Example.com")
  usingIME = false,
  generation = 0,     -- bumps on every reset, so stale background reads are dropped
}

local sets = {}

local function log(...) obj.logger.d(...) end

---------------------------------------------------------------------------
-- Accessibility: reading the focused field

local function exposeText(app)
  pcall(function()
    local ae = hs.axuielement.applicationElement(app)
    ae:setTimeout(AX_TIMEOUT)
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

--- The text before the cursor (START-prefixed when it reaches the start of the field),
--- or nil if this field should be left alone.
local function readContext()
  if titleExcluded() then return nil, "excluded title" end

  local sys = hs.axuielement.systemWideElement()
  sys:setTimeout(AX_TIMEOUT)
  local el = sys:attributeValue("AXFocusedUIElement")
  if not el then
    local app = hs.application.frontmostApplication()
    if app then exposeText(app) end
    el = sys:attributeValue("AXFocusedUIElement")
  end
  if not el then return nil, "no focused element" end
  el:setTimeout(AX_TIMEOUT)

  if isCodeField(el) then return nil, "code editor" end

  local range = el:attributeValue("AXSelectedTextRange")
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
    local value = el:attributeValue("AXValue")
    if type(value) ~= "string" then return "" end
    if not value:match("%S") then return START end                       -- empty field
    local total = el:attributeValue("AXNumberOfCharacters") or utf8.len(value) or #value
    if (range.length or 0) >= total then return START end                -- everything selected
    return ""   -- some apps report 0 wherever the cursor is: don't guess
  end

  local start = math.max(0, loc - MAX)
  local text = el:parameterizedAttributeValue("AXStringForRange", { location = start, length = loc - start })
  if type(text) ~= "string" then
    local value = el:attributeValue("AXValue")
    if type(value) ~= "string" then return "" end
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
  S.buffer, S.fieldOff, S.lastAuto, S.suppress, S.pending, S.pendingDot = nil, false, false, false, nil, nil
  S.generation = S.generation + 1
  if delay and S.enabled then
    local gen = S.generation
    obj._prefetch = hs.timer.doAfter(delay, function()
      if S.generation ~= gen or S.buffer ~= nil then return end
      local ok, ctx = pcall(readContext)
      -- Keep only a good answer. If the field isn't ready yet, the next key asks again.
      if ok and ctx and S.generation == gen and S.buffer == nil then S.buffer = ctx end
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

local function trimBuffer()
  if #S.buffer > MAX * 2 then
    local cut = utf8.offset(S.buffer, -MAX) or (#S.buffer - MAX + 1)
    S.buffer = S.buffer:sub(cut)
  end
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

--- Replace the last `old` characters before the cursor with `new`, then send `event`.
local function retype(old, new, event)
  for _ = 1, utf8.len(old) do postKey(keys["delete"], {}) end
  postText(new)
  if event then mark(event:copy()):post() end
end

--- A word just ended with `delimiter`. Rewrite it if a rule says so. True = key handled.
local function finishWord(event, delimiter)
  local buf = S.buffer or ""
  local word = buf:match("([^%s%p]*)$") or ""
  local auto = S.pending and S.pending.text == word and S.pending or nil
  S.pending = nil
  if word == "" then return false end
  local before = buf:sub(1, #buf - #word)
  local fixed = R.wordEndFix(word, auto, delimiter or "\n", before, {
    lowercaseWords = sets.lowercase, capitalizeI = obj.capitalizeI,
  })
  if fixed then
    log("rewrote '" .. word .. "' as '" .. fixed .. "'")
    retype(word, fixed, event)
    S.buffer = before .. fixed .. (delimiter or "")
    return true
  end
  if delimiter == "." and auto then
    S.pendingDot = { word = word, restored = auto.typed .. word:sub(#auto.cap + 1) }
  end
  return false
end

---------------------------------------------------------------------------
-- The key handler

--- Returns true to swallow the key (because we typed a corrected version ourselves).
local function handleKey(event)
  if event:getProperty(props.eventSourceUserData) == MARK then return false end
  if not S.enabled or S.usingIME then return false end

  local app = hs.application.frontmostApplication()
  if app and appExcluded(app:bundleID()) then return false end

  local flags = event:getFlags()
  local code = event:getKeyCode()

  -- Shortcuts (paste, undo, select all...): we can't know the text any more. Read it again.
  if flags.cmd or flags.ctrl or flags.alt then reset(0.1) return false end

  -- Cursor movement and Return. Return might send a message, pick an autocomplete item
  -- or start a new line, so we ask the app afterwards instead of guessing.
  if navKeys[code] then
    local swallowed = false
    if (code == keys["return"] or code == keys["padenter"]) and S.buffer and not S.fieldOff then
      swallowed = finishWord(event, nil)
    end
    reset((code == keys["return"] or code == keys["padenter"]) and 0.3 or 0.1)
    return swallowed
  end

  if code == keys["forwarddelete"] then return false end   -- text before the cursor is unchanged

  if code == keys["delete"] then
    if S.lastAuto then S.suppress = true end
    S.lastAuto, S.pendingDot = false, nil
    if S.pending then
      local n = utf8.offset(S.pending.text, -1)
      S.pending.text = S.pending.text:sub(1, (n or 1) - 1)
      if S.pending.text == "" then S.pending = nil end
    end
    if S.buffer and #S.buffer > 1 then
      local n = utf8.offset(S.buffer, -1) or #S.buffer
      S.buffer = S.buffer:sub(1, n - 1)
      if S.buffer == "" then S.buffer = nil end
    else
      S.buffer = nil
    end
    return false
  end

  local ch = event:getCharacters()
  if not ch or ch == "" then return false end
  local okcp, cp = pcall(utf8.codepoint, ch)
  if okcp and cp and cp >= 0xF700 and cp <= 0xF8FF then reset(0.1) return false end  -- F-keys etc.
  ch = R.normalize(ch)

  if S.buffer == nil then
    local ok, ctx, why = pcall(readContext)
    if ok and ctx then S.buffer = ctx
    else
      S.buffer, S.fieldOff = "", true
      log("leaving field alone: " .. tostring(ok and why or ctx))
    end
  end
  if S.fieldOff then return false end

  -- "Example.com": the word before the dot was a domain or file name, not a sentence start.
  if S.pendingDot then
    local pd = S.pendingDot
    S.pendingDot = nil
    if R.isWordChar(ch) and S.buffer:sub(-(#pd.word + 1)) == pd.word .. "." then
      retype(pd.word .. ".", pd.restored .. ".", event)
      S.buffer = S.buffer:sub(1, -(#pd.word + 2)) .. pd.restored .. "." .. ch
      S.lastAuto = false
      return true
    end
  end

  -- End of a word: lowercase-word list, emails and web addresses, lone "i".
  if not R.isWordChar(ch) then
    S.lastAuto = false
    if finishWord(event, ch) then return true end
    S.buffer = S.buffer .. ch
    trimBuffer()
    return false
  end

  -- "THe" -> "The"
  if obj.fixDoubleCapitals then
    local second = R.doubleCapsFix(S.buffer, ch, sets.doubleCaps)
    if second then
      retype(S.buffer:sub(-1), second, event)
      S.buffer = S.buffer:sub(1, -2) .. second .. ch
      if S.pending then S.pending.text = S.pending.text:sub(1, -2) .. second .. ch end
      S.lastAuto = false
      return true
    end
  end

  S.lastAuto = false
  local upper = R.upperOf(ch)
  if upper and S.suppress then
    S.suppress = false
  elseif upper and R.shouldCapitalize(S.buffer, { abbreviations = sets.abbreviations, listItems = obj.listItems }) then
    flags.shift = true
    event:setFlags(flags)
    event:setUnicodeString(upper)
    S.pending = { typed = ch, cap = upper, text = upper }
    S.lastAuto = true
    S.buffer = S.buffer .. upper
    return false
  end

  if S.pending then S.pending.text = S.pending.text .. ch end
  S.buffer = S.buffer .. ch
  trimBuffer()
  return false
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
  sets.lowercase = R.toSet(self.lowercaseWords, true)
  sets.abbreviations = R.toSet(self.abbreviations, true)
  sets.doubleCaps = R.toSet(self.doubleCapsOK)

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
