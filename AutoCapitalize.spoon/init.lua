--- === AutoCapitalize ===
---
--- Capitalizes the first letter of every sentence as you type, in the apps and websites you
--- list (onlyApps, onlySites), or everywhere except a list of exclusions (everywhere = true).
---
--- Works in chat boxes, notes and email bodies, including Chrome and Electron apps.
--- Stays out of search boxes, address bars, single-line fields and code editors.
---
--- Download: https://github.com/petryga/AutoCapitalize

local obj = {}
obj.__index = obj

obj.name = "AutoCapitalize"
obj.version = "2.0.0"
obj.author = "Alexandra Petryga"
obj.homepage = "https://github.com/petryga/AutoCapitalize"
obj.license = "MIT - https://opensource.org/licenses/MIT"

local R = dofile(hs.spoons.resourcePath("rules.lua"))
local Engine = assert(loadfile(hs.spoons.resourcePath("engine.lua")))(R)
local Context = assert(loadfile(hs.spoons.resourcePath("context.lua")))(R)
obj.rules = R

---------------------------------------------------------------------------
-- Settings (change these before calling :start())

--- AutoCapitalize.everywhere
--- Variable
--- false (default): capitalize only in onlyApps and, in browsers, on onlySites.
--- true: capitalize in every app except excludedApps and excludedTitles.
obj.everywhere = false

--- AutoCapitalize.onlyApps
--- Variable
--- Bundle IDs of the apps to capitalize in (when everywhere is false).
obj.onlyApps = {
  "com.tinyspeck.slackmacgap",  -- Slack
  "us.zoom.xos",                -- Zoom
  "notion.id",                  -- Notion
}

--- AutoCapitalize.onlySites
--- Variable
--- Web sites to capitalize on in a browser (when everywhere is false): a domain, which also
--- covers its subdomains, or a domain and path.
obj.onlySites = {
  "linkedin.com", "meet.google.com", "wellfound.com", "workatastartup.com",
  "notion.so", "notion.com",
  -- job application forms
  "greenhouse.io", "lever.co", "ashbyhq.com", "workable.com",
}

--- AutoCapitalize.onlyTitles
--- Variable
--- If a browser won't say which page it's on, words in the window title that mean the page is
--- on the list (whole words, any case).
obj.onlyTitles = { "LinkedIn", "Google Meet", "Meet -", "Meet –", "Wellfound", "Work at a Startup", "Notion",
                   "Job Application for" }

--- AutoCapitalize.excludedApps
--- Variable
--- Bundle IDs of apps to leave alone. An entry ending in "*" matches every ID that starts with it.
obj.excludedApps = {
  -- Terminals
  "com.apple.Terminal", "com.googlecode.iterm2", "com.termius-dmg.mac", "dev.warp.Warp-Stable", "com.mitchellh.ghostty",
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
  -- Coding tests and interview tools
  "Codility", "HackerEarth", "Coderbyte", "TestDome", "Karat", "Woven", "CodeInterview",
  "StrataScratch", "DataLemur", "interviewing.io", "HireVue",
  -- Whiteboards and diagrams
  "Excalidraw", "Miro", "FigJam", "draw.io",
}

--- AutoCapitalize.codeClasses
--- Variable
--- CSS classes that mark a code editor inside a web page or Electron app.
obj.codeClasses = { "inputarea", "monaco", "cm-content", "cm-editor", "CodeMirror", "ace_text-input",
                    "xterm" }

--- AutoCapitalize.browsers
--- Variable
--- Apps whose window title is the web page's title, so excludedTitles applies to them.
--- Chromium browsers (Chrome, Edge, Brave, Arc, Vivaldi, Opera...) are always included.
obj.browsers = { "com.apple.Safari", "com.apple.SafariTechnologyPreview", "org.mozilla.firefox",
                 "org.mozilla.firefoxdeveloperedition", "org.mozilla.nightly", "app.zen-browser.zen",
                 "com.kagi.kagimacOS" }

--- AutoCapitalize.proseApps
--- Variable
--- Apps whose editor uses code-editor building blocks for normal writing (Obsidian uses
--- CodeMirror). codeClasses aren't checked in them. Bundle IDs.
obj.proseApps = { "md.obsidian" }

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

--- AutoCapitalize.sentenceEndingAbbreviations
--- Variable
--- Abbreviations that often end a sentence ("etc.", "a.m.", "p.m."). After them, a common
--- sentence starter ("then", "thanks", "we"...) gets a capital once the word is typed.
obj.sentenceEndingAbbreviations = R.sentenceEndingAbbreviations

--- AutoCapitalize.strongSentenceStarters
--- Variable
--- After "a.m.", "p.m.", "U.S." and "U.K.", only these words start a sentence.
obj.strongSentenceStarters = R.strongSentenceStarters

--- AutoCapitalize.sentenceStarters
--- Variable
--- The words that count as sentence starters after sentenceEndingAbbreviations.
obj.sentenceStarters = R.sentenceStarters

--- AutoCapitalize.chromeAccessibility
--- Variable
--- Turn on Chrome's accessibility mode (also Brave, Edge, Arc...), which lets this Spoon see
--- the text in web pages. Default true. Some window managers (Rectangle, Magnet) can animate
--- Chrome windows more slowly with it on; set false to avoid that. Then capitals at the very
--- start of a box in Chrome may be missed, but capitals after ". " still work.
obj.chromeAccessibility = true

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
local SETTINGS_RESUME = "AutoCapitalize.resumeAt"
local SETTINGS_ADDED = "AutoCapitalize.addedApps"
local SETTINGS_SITES = "AutoCapitalize.addedSites"
-- Reading a field inside the key handler holds the key until the app answers, so it gets a
-- tight budget. Background reads (after clicks, Return, app switches) can wait longer.
local TAP_BUDGET = 0.1
local BACKGROUND_BUDGET = 0.3

local props = hs.eventtap.event.properties
local types = hs.eventtap.event.types
-- Hammerspoon replaces hs.keycodes.map when the keyboard layout changes: always look it up.
local keys = setmetatable({}, { __index = function(_, k) return hs.keycodes.map[k] end })

local chromiumApps = {
  ["com.google.Chrome"] = true, ["com.google.Chrome.beta"] = true, ["com.google.Chrome.canary"] = true,
  ["com.brave.Browser"] = true, ["com.microsoft.edgemac"] = true, ["company.thebrowser.Browser"] = true,
  ["org.chromium.Chromium"] = true, ["com.vivaldi.Vivaldi"] = true, ["com.operasoftware.Opera"] = true,
  ["com.google.Chrome.dev"] = true, ["com.brave.Browser.beta"] = true, ["com.brave.Browser.nightly"] = true,
  ["com.microsoft.edgemac.Beta"] = true, ["com.microsoft.edgemac.Dev"] = true,
  ["com.microsoft.edgemac.Canary"] = true, ["company.thebrowser.dia"] = true, ["ai.perplexity.comet"] = true,
}

local function keySet(names)
  local set = {}
  for _, k in ipairs(names) do if keys[k] then set[keys[k]] = true end end
  return set
end

-- Key sets, rebuilt when the keyboard layout changes (see keySets()).
local moveKeys, harmlessShortcuts, slowShortcuts, tabShortcuts
local keySetsFor
local function keySets()
  if keySetsFor == hs.keycodes.map then return end
  keySetsFor = hs.keycodes.map
  moveKeys = keySet({ "left", "right", "up", "down", "escape", "home", "end", "pageup", "pagedown", "help" })
  -- Plain Cmd shortcuts that change neither the text nor the focus: copy, save, bold, italic,
  -- underline. With any other modifier (Cmd+Opt+I opens DevTools) or with Ctrl (Ctrl+B moves
  -- the cursor) they count as a change.
  harmlessShortcuts = keySet({ "c", "s", "b", "i", "u" })
  -- Paste, cut, undo: slow apps can take a moment to apply them before we read the field.
  slowShortcuts = keySet({ "v", "x", "z" })
  -- Switching, opening or closing tabs: give the new tab time to appear before reading it.
  tabShortcuts = keySet({ "tab", "1", "2", "3", "4", "5", "6", "7", "8", "9", "[", "]", "t", "w",
                          "pageup", "pagedown", "left", "right" })
end
keySets()

local S = {
  enabled = true,
  frontID = nil,      -- bundle ID of the front app (kept up to date by the app watcher)
  exposed = {},       -- pids of apps already asked to share their text
  generation = 0,     -- bumps on every reset, so stale background reads are dropped
  waiting = false,    -- the app was slow: let keys through until a pause, then read the field
  trustStart = false, -- the last key sent the cursor to the start of the field (Cmd+Up, Home)
  ime = false,        -- an input method (Chinese, Japanese...) is active
  imeCheckedAt = 0,
  excludedCache = {}, -- bundle ID -> excluded?
  fieldCache = {},    -- context.lua's verdict for the focused field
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
  local chromium = obj.chromeAccessibility and chromiumApps[app:bundleID() or ""]
  local ok, ae = pcall(hs.axuielement.applicationElement, app)
  if not ok or not ae then return end
  ae:setTimeout(0.2)
  if chromium then
    -- Chrome can drop this setting (or ignore it while starting up), and the call reports an
    -- error even when it works. Check the value each time instead of trusting the call.
    if ae:attributeValue("AXEnhancedUserInterface") ~= true then
      pcall(ae.setAttributeValue, ae, "AXEnhancedUserInterface", true)
    end
    return
  end
  if S.exposed[pid] then return end
  -- Electron apps (Slack, Notion): a failed set returns nil and an error (it doesn't raise),
  -- so go by what it returns. Reading the value back doesn't work: Slack accepts the set but
  -- still reports false. An app that refused (still starting up) is asked again next time.
  local ok2, result = pcall(ae.setAttributeValue, ae, "AXManualAccessibility", true)
  if ok2 and result then S.exposed[pid] = true end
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
  same = function(a, b) return a == b end,
  -- the page's address: walk up from the field to its web area (a few steps)
  pageURL = function(el, timeout)
    local deadline = hs.timer.secondsSinceEpoch() + (timeout or 0.1)
    local node = el
    for _ = 1, 60 do
      local left = deadline - hs.timer.secondsSinceEpoch()
      if not node or left <= 0 then return nil end
      timed(node, math.min(0.05, left))   -- a small slice each: one slow step can't take it all
      if node:attributeValue("AXRole") == "AXWebArea" then
        local url = node:attributeValue("AXURL")
        if type(url) == "table" then url = url.url end
        return type(url) == "string" and url or nil
      end
      node = node:attributeValue("AXParent")
    end
    return nil
  end,
  param = function(el, name, arg, timeout) return timed(el, timeout):parameterizedAttributeValue(name, arg) end,
}

--- onlySites plus the sites added from the menu.
local function allSites()
  if not sets.allSites then
    local list = {}
    for _, x in ipairs(obj.onlySites or {}) do
      -- "https://www.x.com/" is a common way to write "x.com": accept it
      list[#list + 1] = x:gsub("^%a[%w+.-]*://", ""):gsub("^www%.", ""):gsub("/$", "")
    end
    for _, x in ipairs(hs.settings.get(SETTINGS_SITES) or {}) do list[#list + 1] = x end
    sets.allSites = list
  end
  return sets.allSites
end

local function isBrowser(id) return chromiumApps[id] or (sets.browsers and sets.browsers[id]) end

local function readContext(budget)
  local id = S.frontID or ""
  local prose = sets.prose and sets.prose[id]
  -- Window titles name the web page only in browsers. Elsewhere ("leetcode" as a Slack
  -- channel, "Miro" in an email subject) they'd switch it off by accident.
  local browser = isBrowser(id)
  local only = browser and not obj.everywhere
  return Context.read(ax, budget, {
    excludedTitles = browser and obj.excludedTitles or nil, codeClasses = prose and {} or obj.codeClasses,
    onlySites = only and allSites() or nil, onlyTitles = only and obj.onlyTitles or nil,
    trustStart = S.trustStart, cache = S.fieldCache,
  })
end

---------------------------------------------------------------------------
-- State changes

--- Forget what we know about the cursor. With `delay`, read the field in the background
--- after that many seconds, so the next keypress doesn't have to wait for the app.
--- Calls in quick succession (a held arrow key) share one read.
--- With `waitForPause`, keys pass through untouched until the read has happened (used when the
--- app is slow, so the read is sure to include everything typed meanwhile).
local appExcluded, usingIME, prefetch, followFront   -- defined below; used before that
-- Reasons that won't change until the focus or the title does (others may be a hiccup).
local DEFINITE = { ["code editor"] = true, ["excluded title"] = true, ["site not on the list"] = true }

local function reset(delay, waitForPause, trustStart)
  if S.engine then S.engine:reset() end
  S.generation = S.generation + 1
  S.waiting = waitForPause and true or false
  S.trustStart = trustStart and true or false
  S.imeCheckedAt = 0
  if delay and S.enabled then
    -- one timer, restarted on every call: a held arrow key doesn't make a timer per repeat
    S.prefetchGen = S.generation
    if not obj._prefetch then
      obj._prefetch = hs.timer.delayed.new(delay, function() prefetch(S.prefetchGen) end)
    end
    obj._prefetch:setDelay(delay)
    obj._prefetch:start()
  elseif obj._prefetch then
    obj._prefetch:stop()
  end
end

--- The background read scheduled by reset().
function prefetch(gen)
  if S.generation ~= gen or not S.engine or not S.engine:needsContext() then return end
  if appExcluded(S.frontID) or usingIME() then return end
  local ok, ctx, why, selected = pcall(readContext, BACKGROUND_BUDGET)
  if S.generation ~= gen or not S.engine:needsContext() then return end
  if ok and ctx then
    S.engine:setContext(ctx, selected)
    S.waiting = false
  elseif S.waiting and not (ok and why == "slow") then
    S.engine:setContext(nil)   -- not a field we handle: stay off until the next reset
    S.waiting = false
  elseif ok and DEFINITE[why] or (ok and type(why) == "string" and why:find("^single%-line")) then
    S.engine:setContext(nil)   -- a field we never handle: the first key needn't ask again
  end
  -- Otherwise keep only a good answer: the next key asks again (or, when waiting,
  -- the next pause does).
end

local PAUSE = 0.15   -- seconds without typing before reading a slow app's field

function appExcluded(bundleID)
  if not bundleID then return not obj.everywhere end   -- unknown app: only lists can't include it
  local cached = S.excludedCache[bundleID]
  if cached ~= nil then return cached end
  if not sets.apps then return false end
  if not obj.everywhere then
    -- only the listed apps, and browsers (where the site decides)
    local allowed = sets.onlyApps[bundleID] or sets.added[bundleID] or chromiumApps[bundleID]
                    or sets.browsers[bundleID]
    local excluded = not allowed or sets.disabled[bundleID] and true or false
    S.excludedCache[bundleID] = excluded
    return excluded
  end
  local excluded = (sets.disabled[bundleID] or sets.apps[bundleID]) and true or false
  if not excluded then
    for _, prefix in ipairs(sets.appPrefixes) do
      if bundleID:sub(1, #prefix) == prefix then excluded = true break end
    end
  end
  S.excludedCache[bundleID] = excluded
  return excluded
end

--- Is an input method (Chinese, Japanese, Korean...) active? Checked at most once a second,
--- and right after any reset (switching input sources is a shortcut or a click).
function usingIME()
  local now = hs.timer.secondsSinceEpoch()
  if now - S.imeCheckedAt > 1 then
    S.ime = hs.keycodes.currentMethod() ~= nil
    S.imeCheckedAt = now
  end
  return S.ime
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
    elseif chr == " " then postKey(keys["space"], {}, chr)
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
  -- Before deleting anything, check with the app that the text before the cursor really ends
  -- with the word we're about to replace. If it doesn't, or the app can't say, leave it alone.
  local n = utf8.len(action.old) + 1
  local expected = action.old
  local function matches()
    local ok, actual = pcall(Context.textBeforeCursor, ax, TAP_BUDGET / 2, n)
    return ok and type(actual) == "string" and actual:sub(-#expected) == expected
       and not (utf8.len(actual) == n and R.isWordChar(actual:sub(1, utf8.offset(actual, 2) - 1)))
  end
  -- When typing fast the app may not have shown the last letters yet: look once more.
  local good = matches()
  if not good then hs.timer.usleep(30000) good = matches() end
  if not good then
    log("skipped rewrite of '" .. action.old .. "': the field doesn't match")
    reset(0.1)
    return false
  end
  log("rewrote '" .. action.old .. "' as '" .. action.new .. "'")
  for _ = 1, R.deleteCount(action.old) do postKey(keys["delete"], {}) end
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
  if usingIME() then return false end

  local E = S.engine
  local flags = event:getFlags()
  local code = event:getKeyCode()
  keySets()

  -- Cmd/Ctrl shortcuts: paste, undo, select all, find, new tab... may change the text or the
  -- focus, so read the field again. Copy, save and text styles don't.
  if flags.cmd or flags.ctrl then
    if code == keys["return"] or code == keys["padenter"] then
      -- Cmd+Return / Ctrl+Return often sends a message: finish the last word first
      local swallowed = not S.waiting and perform(E:lineKey("\n"), event, flags)
      reset(0.3)
      return swallowed
    elseif flags.cmd and (code == keys["up"] or code == keys["home"]) then
      reset(0.1, false, true)   -- jumped to the start of the field: a position of 0 is real
    elseif not (harmlessShortcuts[code] and flags.cmd and not (flags.ctrl or flags.alt or flags.shift)) then
      -- give a paste, an undo or a new tab time to land before reading the field
      reset((slowShortcuts[code] or tabShortcuts[code]) and 0.3 or 0.1)
    end
    return false
  end
  if moveKeys[code] then reset(0.1, false, code == keys["home"]) return false end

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
  if #ch > 1 then ch = R.normalize(ch) end   -- only non-ASCII can need it (nbsp, line separators)

  if E:needsContext() then
    -- The app watcher can lag behind Cmd+Tab: check which app is really in front.
    local front = hs.application.frontmostApplication()
    local id = front and front:bundleID()
    if id ~= S.frontID then
      S.frontID = id
      if appExcluded(id) then return false end
    end
    local ok, ctx, why, selected = pcall(readContext, TAP_BUDGET)
    if ok and ctx then
      E:setContext(ctx, selected)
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
  S.excludedCache = {}
  followFront()
  reset()
end

--- Apps added from the menu (allowlist mode), remembered across restarts.
local function setAdded(bundleID, on)
  local list = {}
  for _, id in ipairs(hs.settings.get(SETTINGS_ADDED) or {}) do
    if id ~= bundleID then list[#list + 1] = id end
  end
  if on then list[#list + 1] = bundleID end
  hs.settings.set(SETTINGS_ADDED, list)
  sets.added = R.toSet(list)
  S.excludedCache = {}
  followFront()
  reset(0.1)
end

--- Sites added from the menu (allowlist mode), remembered across restarts. Stored as the host.
local function setSite(host, on)
  local list = {}
  for _, h in ipairs(hs.settings.get(SETTINGS_SITES) or {}) do
    if h ~= host then list[#list + 1] = h end
  end
  if on then list[#list + 1] = host end
  hs.settings.set(SETTINGS_SITES, list)
  sets.allSites = nil
  S.fieldCache = {}
  reset(0.1)
end

--- The host of the page in the front browser window, if the browser will say (menu only).
local function currentHost()
  local ok, host = pcall(function()
    local el = ax.focusedElement(0.2)
    local url = el and ax.pageURL(el, 0.3)
    local h = url and url:lower():match("^https?://([^/?#]+)")
    return h and h:gsub("^.*@", ""):gsub(":%d+$", ""):gsub("^www%.", "")
  end)
  return ok and host or nil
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
  if S.enabled then
    items[#items + 1] = { title = "Turn off for 1 hour", fn = function() obj:pause(3600) end }
    items[#items + 1] = { title = "Turn off for today", fn = function() obj:pauseForToday() end }
  elseif obj._resume then
    local today = os.date("%Y%m%d") == os.date("%Y%m%d", S.resumeAt)
    items[#items + 1] = { title = today and ("Off until " .. os.date("%H:%M", S.resumeAt))
                                         or "Off until tomorrow", disabled = true }
  end
  local app = hs.application.frontmostApplication()
  local id = app and app:bundleID()
  if id and id ~= "org.hammerspoon.Hammerspoon" then
    if sets.disabled[id] then
      items[#items + 1] = { title = "Turn back on in " .. app:name(), fn = function() setDisabled(id, false) end }
    elseif appExcluded(id) and not obj.everywhere then
      items[#items + 1] = { title = "Turn on in " .. app:name(), fn = function() setAdded(id, true) end }
    elseif appExcluded(id) then
      items[#items + 1] = { title = "Always off in " .. app:name(), disabled = true }
    elseif sets.added[id] then
      items[#items + 1] = { title = "Turn off in " .. app:name(), fn = function() setAdded(id, false) end }
    else
      items[#items + 1] = { title = "Turn off in " .. app:name(), fn = function() setDisabled(id, true) end }
    end
  end
  -- In a browser: turn it on or off for the site you're on
  if id and not obj.everywhere and isBrowser(id) and S.enabled then
    local host = currentHost()
    if host then
      local added = false
      for _, h in ipairs(hs.settings.get(SETTINGS_SITES) or {}) do if h == host then added = true end end
      if added then
        items[#items + 1] = { title = "Turn off on " .. host, fn = function() setSite(host, false) end }
      elseif not Context.siteMatches("https://" .. host .. "/", obj.onlySites) then
        items[#items + 1] = { title = "Turn on for " .. host, fn = function() setSite(host, true) end }
      end
    end
  end
  items[#items + 1] = { title = "-" }
  items[#items + 1] = { title = "AutoCapitalize " .. obj.version, disabled = true }
  return items
end

---------------------------------------------------------------------------
-- Public API

--- Watch the keyboard only while an app we work in is in front: elsewhere we don't see keys.
function followFront()
  if not S.enabled then return end
  local on = not appExcluded(S.frontID)
  for _, name in ipairs({ "_keyTap", "_mouseTap" }) do
    local t = obj[name]
    if t then
      if on and not t:isEnabled() then t:start() elseif not on and t:isEnabled() then t:stop() end
    end
  end
end

local function startTaps()
  followFront()
  -- macOS switches an event tap off if it is ever too slow. Switch it back on.
  if obj._watchdog then obj._watchdog:stop() end
  obj._watchdog = hs.timer.doEvery(2, function()
    -- the app watcher can miss a switch: check which app is really in front
    local front = hs.application.frontmostApplication()
    local id = front and front:bundleID()
    if id ~= S.frontID then S.frontID = id reset() followFront() end
    if appExcluded(S.frontID) then return end
    if obj._keyTap and not obj._keyTap:isEnabled() then reset() obj._keyTap:start() end
    if obj._mouseTap and not obj._mouseTap:isEnabled() then obj._mouseTap:start() end
  end)
end

local function stopTaps()
  if obj._keyTap then obj._keyTap:stop() end
  if obj._mouseTap then obj._mouseTap:stop() end
  if obj._watchdog then obj._watchdog:stop() obj._watchdog = nil end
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
  sets.prose = R.toSet(self.proseApps or {})
  sets.browsers = R.toSet(self.browsers or {})
  sets.onlyApps = R.toSet(self.onlyApps or {})
  sets.added = R.toSet(hs.settings.get(SETTINGS_ADDED) or {})
  sets.allSites = nil
  S.engine = Engine.new({
    abbreviations = R.toSet(self.abbreviations, true),
    lowercaseWords = R.toCaseMap(self.lowercaseWords),
    doubleCapsOK = self.doubleCapsOK,
    capitalizeI = self.capitalizeI,
    fixDoubleCapitals = self.fixDoubleCapitals,
    listItems = self.listItems,
    sentenceEndingAbbreviations = self.sentenceEndingAbbreviations,
    sentenceStarters = R.toSet(self.sentenceStarters, true),
    strongStarters = R.toSet(self.strongSentenceStarters, true),
  })
  S.excludedCache, S.fieldCache = {}, {}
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
    if appExcluded(S.frontID) then return false end
    if event:getType() == types.leftMouseUp then reset(0.1) else reset() end
    return false
  end)

  self._appWatcher = hs.application.watcher.new(function(_, kind, app)
    if kind == hs.application.watcher.activated then
      S.frontID = app and app:bundleID()
      -- ask it to share its text, just after this callback (a hung app mustn't hold us up here)
      if not appExcluded(S.frontID) then
        obj._expose = hs.timer.doAfter(0.05, function() obj._expose = nil exposeText(app) end)
      end
      followFront()
      reset(0.2)
    elseif kind == hs.application.watcher.terminated and app then
      S.exposed[app:pid()] = nil
    end
  end)

  local front = hs.application.frontmostApplication()
  S.frontID = front and front:bundleID()
  if not appExcluded(S.frontID) then exposeText(front) end

  self._appWatcher:start()
  if S.enabled then startTaps() end
  -- Paused for a while before Hammerspoon restarted: keep the pause, or end it if it's over.
  S.resumeAt = hs.settings.get(SETTINGS_RESUME)
  if S.resumeAt then
    if S.enabled then S.resumeAt = nil hs.settings.clear(SETTINGS_RESUME)
    else self:_scheduleResume() end
  end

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
  for _, name in ipairs({ "_keyTap", "_mouseTap", "_appWatcher", "_watchdog", "_prefetch", "_resume", "_expose" }) do
    if self[name] then self[name]:stop() self[name] = nil end
  end
  if self._menubar then self._menubar:delete() self._menubar = nil end
  -- Chrome's accessibility mode makes it build extra data for every page: switch it back off
  -- (applicationsForBundleID: an exact lookup. hs.application.get would fall back to searching
  -- every app's windows, and one hung app would freeze Hammerspoon.)
  for id in pairs(chromiumApps) do
    for _, app in ipairs(hs.application.applicationsForBundleID(id) or {}) do
      pcall(function()
        local ae = hs.axuielement.applicationElement(app)
        ae:setTimeout(0.2)
        ae:setAttributeValue("AXEnhancedUserInterface", false)
      end)
    end
  end
  reset()
  return self
end

--- AutoCapitalize:toggle()
--- Method
--- Turns capitalizing on or off. The choice is remembered across Hammerspoon restarts.
function obj:toggle()
  -- turning it on by hand ends a pause
  if self._resume then self._resume:stop() self._resume = nil end
  if S.resumeAt then S.resumeAt = nil hs.settings.clear(SETTINGS_RESUME) end
  S.enabled = not S.enabled
  hs.settings.set(SETTINGS_ENABLED, S.enabled)
  reset()
  if S.enabled then startTaps() else stopTaps() end
  updateMenubar()
  hs.alert.show("Auto-Capitalize " .. (S.enabled and "on" or "off"))
  return self
end

--- AutoCapitalize:pause(seconds)
--- Method
--- Turns capitalizing off, and back on after `seconds` (for an interview or a coding test).
--- Does nothing if it's already off. The pause survives a Hammerspoon restart.
function obj:pause(seconds)
  if not S.enabled then return self end
  self:toggle()
  S.resumeAt = os.time() + seconds
  hs.settings.set(SETTINGS_RESUME, S.resumeAt)
  self:_scheduleResume()
  return self
end

--- AutoCapitalize:pauseForToday()
--- Method
--- Turns capitalizing off until midnight. Does nothing if it's already off.
function obj:pauseForToday()
  local t = os.date("*t")
  local midnight = os.time({ year = t.year, month = t.month, day = t.day + 1, hour = 0 })
  return self:pause(midnight - os.time())
end

function obj:_scheduleResume()
  if self._resume then self._resume:stop() end
  self._resume = hs.timer.doAfter(math.max(1, S.resumeAt - os.time()), function()
    self._resume = nil
    if not S.enabled then self:toggle() end   -- toggle also clears the saved pause
  end)
end

--- AutoCapitalize:isEnabled()
--- Method
--- Returns true if capitalizing is on.
function obj:isEnabled() return S.enabled end

--- AutoCapitalize:bindHotkeys(mapping)
--- Method
--- Binds hotkeys. Supported keys: `toggle` (on/off), `pause` (off for 1 hour; on again if off).
--- Example: `spoon.AutoCapitalize:bindHotkeys({ toggle = { { "ctrl", "alt", "cmd" }, "c" } })`
function obj:bindHotkeys(mapping)
  hs.spoons.bindHotkeysToSpec({
    toggle = function() self:toggle() end,
    pause = function()
      if S.enabled then self:pause(3600) else self:toggle() end
    end,
  }, mapping)
  return self
end

-- For tests/init_smoke.lua only.
obj._test = { reset = reset, prefetch = prefetch, menuItems = menuItems, handleKey = handleKey, appExcluded = appExcluded, usingIME = usingIME,
              state = S, readContext = readContext }

return obj
