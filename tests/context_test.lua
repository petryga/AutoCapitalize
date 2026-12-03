-- Reading the field, with a fake Accessibility layer and a fake clock.
local R = require("rules")
local C = require("context")
local eq = test.eq

local opts = { excludedTitles = { "LeetCode", "Google Docs" }, codeClasses = { "monaco", "cm-content" } }

--- A fake app. `field` holds the focused element's attributes; `cost` how many seconds each
--- call takes; `slow` names calls that take longer than any budget (they return nil, like a
--- real timeout).
local function fakeAX(setup)
  local clock = 0
  local calls = {}
  local field = setup.field
  local function call(name, value, timeout)
    calls[#calls + 1] = name
    local cost = (setup.slow and setup.slow[name]) and math.huge or (setup.cost or 0.001)
    if cost > timeout then clock = clock + timeout return nil end   -- timed out, like real AX
    clock = clock + cost
    return value
  end
  local ax = {
    now = function() return clock end,
    windowTitle = function(t) return call("title", setup.title or "Chat", t) end,
    focusedElement = function(t)
      if setup.focusAfterExpose and not setup.exposed then return call("focus", nil, t) end
      return call("focus", field, t)
    end,
    expose = function() setup.exposed = true calls[#calls + 1] = "expose" end,
    attr = function(el, name, t) return call(name, el[name], t) end,
    param = function(el, name, arg, t)
      local value = el.AXValue
      if setup.noStringForRange or type(value) ~= "string" then return call(name, nil, t) end
      return call(name, R.utf16Sub(value, arg.location, arg.location + arg.length), t)
    end,
  }
  return ax, calls
end

local function textArea(value, location, length)
  return { AXRole = "AXTextArea", AXValue = value,
           AXSelectedTextRange = { location = location, length = length or 0 },
           AXNumberOfCharacters = utf8.len(value) }
end

local function read(setup, budget)
  local ax = fakeAX(setup)
  return C.read(ax, budget or 0.1, opts)
end

---------------------------------------------------------------------------
-- Good answers

eq("empty box", read({ field = textArea("", 0) }), "\n")
eq("only spaces", read({ field = textArea("  ", 0) }), "\n")
eq("text before cursor", read({ field = textArea("Hello. wor", 10) }), "\nHello. wor")
eq("cursor mid-text", read({ field = textArea("Hello. world", 7) }), "\nHello. ")
eq("everything selected", read({ field = textArea("old text", 0, 8) }), "\n")
eq("cursor 0 in non-empty field", read({ field = textArea("text", 0) }), "")
eq("CRLF and nbsp normalized", read({ field = textArea("a\r\nb.\u{00A0}", 6) }), "\na\nb. ")
eq("emoji before cursor", read({ field = textArea("😀 hi. ", 7) }), "\n😀 hi. ")
eq("editable web area", read({ field = { AXRole = "AXWebArea", AXEditableAncestor = {}, AXValue = "x. ", AXSelectedTextRange = { location = 3, length = 0 } } }), "\nx. ")

-- long text: reads up to READ_CHARS before the cursor, without the start marker
local long = string.rep("a", C.READ_CHARS + 100) .. ". "
local got = read({ field = textArea(long, #long) })
eq("long text length", utf8.len(got), C.READ_CHARS)
eq("long text has no start marker", got:sub(1, 1), "a")

-- AXStringForRange missing: falls back to AXValue
eq("fallback to AXValue", read({ field = textArea("Hi. yo", 6), noStringForRange = true }), "\nHi. yo")

-- Chrome/Electron: no focused element until asked to share text
local setup = { field = textArea("", 0), focusAfterExpose = true }
eq("expose then retry", read(setup), "\n")
eq("expose was called", setup.exposed, true)

---------------------------------------------------------------------------
-- Fields to leave alone

local function reason(setup2, budget)
  local text, why = read(setup2, budget)
  return text == nil and why or ("text: " .. tostring(text))
end

eq("excluded title", reason({ title = "Two Sum - LeetCode", field = textArea("", 0) }), "excluded title")
eq("no focused element", reason({ field = nil }), "no focused element")
eq("search field", reason({ field = { AXRole = "AXTextField", AXSelectedTextRange = { location = 0, length = 0 } } }),
   "single-line field (AXTextField)")
eq("combo box (Google search)", reason({ field = { AXRole = "AXComboBox", AXSelectedTextRange = { location = 0, length = 0 } } }),
   "single-line field (AXComboBox)")
eq("search subrole", reason({ field = { AXRole = "AXTextArea", AXSubrole = "AXSearchField", AXSelectedTextRange = { location = 0, length = 0 } } }),
   "single-line field (search)")
eq("not a text field", reason({ field = { AXRole = "AXButton" } }), "not a text field")
local monaco = textArea("", 0) monaco.AXDOMClassList = { "inputarea", "monaco-mouse-cursor-text" }
eq("code editor by class", reason({ field = monaco }), "code editor")
local vscode = textArea("", 0) vscode.AXDescription = "Editor content;Press Alt+F1"
eq("code editor by description", reason({ field = vscode }), "code editor")

---------------------------------------------------------------------------
-- Slow apps: the review's bug (a timeout was reported as "" instead of "slow")

eq("slow title", reason({ field = textArea("", 0), slow = { title = true } }), "slow")
eq("slow focus", reason({ field = textArea("", 0), slow = { focus = true } }), "slow")
eq("slow range", reason({ field = textArea("", 0), slow = { AXSelectedTextRange = true } }), "slow")
eq("slow role", reason({ field = textArea("", 0), slow = { AXRole = true } }), "slow")
local noCount = textArea("x", 0) noCount.AXNumberOfCharacters = nil
eq("slow value at cursor 0", reason({ field = noCount, slow = { AXValue = true } }), "slow")
eq("slow value in fallback", reason({ field = textArea("Hi. yo", 6), noStringForRange = true, slow = { AXValue = true } }), "slow")
-- a missing value that arrives in time is not "slow"
local noValue = textArea("", 0) noValue.AXValue = nil noValue.AXNumberOfCharacters = nil
eq("missing value in time", reason({ field = noValue }), "text: ")
-- every call costs 30 ms, budget 100 ms: runs out partway
eq("budget runs out", reason({ field = textArea("", 0), cost = 0.03 }, 0.1), "slow")
eq("budget enough", reason({ field = textArea("", 0), cost = 0.01 }, 0.1), "text: \n")

---------------------------------------------------------------------------
-- Third review: selection, trusted start, cache

local function read3(setup2, o)
  local ax = fakeAX(setup2)
  local merged = {}
  for k, v in pairs(opts) do merged[k] = v end
  for k, v in pairs(o or {}) do merged[k] = v end
  return C.read(ax, 0.1, merged)
end

local t, _, sel = read3({ field = textArea("Hello world", 6, 5) })
eq("selection: text before it", t, "\nHello ")
eq("selection: length", sel, 5)
eq("cursor 0 trusted after jump", read3({ field = textArea("text", 0) }, { trustStart = true }), "\n")

-- the cache: a second read of the same field skips classification
local cache = {}
local setupC = { field = textArea("Hi. ", 4) }
local axC, calls = fakeAX(setupC)
axC.same = function(a, b) return a == b end
local o2 = { excludedTitles = opts.excludedTitles, codeClasses = opts.codeClasses, cache = cache }
C.read(axC, 0.1, o2)
local first = #calls
C.read(axC, 0.1, o2)
eq("cache: verdict kept", cache[1] and cache[1].verdict, "ok")
eq("cache: fewer calls the second time", #calls - first < first, true)

---------------------------------------------------------------------------
-- Checking the text before a rewrite

local function before(setup2, n, budget)
  return C.textBeforeCursor(fakeAX(setup2), budget or 0.1, n)
end
eq("before: last n chars", before({ field = textArea("so i", 4) }, 2), " i")
eq("before: near start", before({ field = textArea("i", 1) }, 2), "i")
eq("before: fallback to AXValue", before({ field = textArea("my iphone", 9), noStringForRange = true }, 7), " iphone")
eq("before: selection -> nil", before({ field = textArea("abc", 1, 1) }, 2), nil)
eq("before: no field -> nil", before({ field = nil }, 2), nil)
eq("before: slow -> nil", before({ field = textArea("so i", 4), slow = { AXSelectedTextRange = true } }, 2), nil)

eq("title match ignores case", reason({ title = "Technical interview – Zoom", field = textArea("", 0) }), "text: \n")
local opts2 = { excludedTitles = { "Interview" } }
eq("title match ignores case (excluded)", select(2, C.read(fakeAX({ title = "Technical interview", field = textArea("", 0) }), 0.1, opts2)), "excluded title")

---------------------------------------------------------------------------
-- Fifth review

-- position 0 in a long note: decided from the length, without reading the whole value
do
  local big = textArea(string.rep("a", 5000), 0)
  local axB, callsB = fakeAX({ field = big })
  eq("long field at 0", C.read(axB, 0.1, opts), "")
  local readValue = false
  for _, c in ipairs(callsB) do if c == "AXValue" then readValue = true end end
  eq("long field at 0: value not read", readValue, false)
end

-- a missing role isn't remembered: the next read tries again
do
  local cacheR = {}
  local field = { AXSelectedTextRange = { location = 0, length = 0 } }   -- no role yet
  local axR = fakeAX({ field = field })
  axR.same = function(a, b) return a == b end
  local o3 = { cache = cacheR }
  local _, why1 = C.read(axR, 0.1, o3)
  eq("no role: not a text field", why1, "not a text field")
  eq("no role: not cached", #cacheR, 0)
  field.AXRole, field.AXValue, field.AXNumberOfCharacters = "AXTextArea", "", 0
  eq("role arrives: read works", C.read(axR, 0.1, o3), "\n")
end

-- titles match whole words, ignoring case
eq("title: whole word", C.titleHas("Two Sum - LeetCode", "LeetCode"), true)
eq("title: other case", C.titleHas("technical interview", "Interview"), true)
eq("title: inside a word", C.titleHas("Karate class", "Karat"), false)
eq("title: with a dot", C.titleHas("Board - draw.io", "draw.io"), true)
eq("title: later match", C.titleHas("Karate and Karat test", "Karat"), true)

---------------------------------------------------------------------------
-- Seventh review
eq("page that isn't editable", reason({ field = { AXRole = "AXWebArea", AXValue = "", AXSelectedTextRange = { location = 0, length = 0 } } }), "not a text field")
local chat = textArea("", 0) chat.AXDOMClassList = { "message-inputarea" }
eq("class containing inputarea is not Monaco", reason({ field = chat }), "text: \n")
local mon = textArea("", 0) mon.AXDOMClassList = { "monaco-editor" }
eq("monaco- class is a code editor", reason({ field = mon }), "code editor")
do
  local axT, callsT = fakeAX({ field = textArea("", 0), title = "LeetCode" })
  eq("no titles to match: excluded title ignored", C.read(axT, 0.1, { codeClasses = {} }), "\n")
  local askedTitle = false
  for _, c in ipairs(callsT) do if c == "title" then askedTitle = true end end
  eq("no titles to match: title not read", askedTitle, false)
end

---------------------------------------------------------------------------
-- Only the listed sites
local sites = { "linkedin.com", "meet.google.com", "greenhouse.io", "google.com/calendar" }
eq("site: www", C.siteMatches("https://www.linkedin.com/messaging/", sites), true)
eq("site: subdomain", C.siteMatches("https://job-boards.greenhouse.io/acme/jobs/1", sites), true)
eq("site: exact host", C.siteMatches("https://meet.google.com/abc-defg-hij", sites), true)
eq("site: other google page", C.siteMatches("https://mail.google.com/mail/u/0", sites), false)
eq("site: path entry", C.siteMatches("https://www.google.com/calendar/r", sites), true)
eq("site: lookalike", C.siteMatches("https://notlinkedin.com/", sites), false)
eq("site: in the path only", C.siteMatches("https://evil.com/linkedin.com", sites), false)
eq("site: port", C.siteMatches("http://localhost:3000/", { "localhost" }), true)

local function siteRead(url, title)
  local axS = fakeAX({ field = textArea("", 0), title = title or "Page" })
  axS.pageURL = function() return url end
  local text, why = C.read(axS, 0.1, { onlySites = sites, onlyTitles = { "LinkedIn" } })
  return text or why
end
eq("only sites: listed page", siteRead("https://www.linkedin.com/feed/"), "\n")
eq("only sites: other page", siteRead("https://news.ycombinator.com/"), "site not on the list")
eq("only sites: no address, title matches", siteRead(nil, "Messaging | LinkedIn"), "\n")
eq("only sites: no address, other title", siteRead(nil, "Hacker News"), "site unknown")

-- an unreadable address isn't remembered; a read address that doesn't match is
do
  local cacheU = {}
  local field = textArea("", 0)
  local axU = fakeAX({ field = field, title = "Some page" })
  axU.same = function(a, b) return a == b end
  local url = nil
  axU.pageURL = function() return url end
  local o4 = { onlySites = { "linkedin.com" }, cache = cacheU }
  local _, why = C.read(axU, 0.1, o4)
  eq("unknown site: reason", why, "site unknown")
  eq("unknown site: not cached", #cacheU, 0)
  url = "https://www.linkedin.com/feed/"
  eq("address arrives: on", C.read(axU, 0.1, o4), "\n")
  eq("now cached", #cacheU, 1)
end
-- the cache keeps several fields
do
  local cacheM = {}
  local f1, f2 = textArea("a. ", 3), textArea("b. ", 3)
  local cur = f1
  local axM = fakeAX({ field = f1 })
  axM.focusedElement = function() return cur end
  axM.same = function(a, b) return a == b end
  local o5 = { cache = cacheM }
  C.read(axM, 0.1, o5) cur = f2 C.read(axM, 0.1, o5) cur = f1 C.read(axM, 0.1, o5)
  eq("cache: two fields kept", #cacheM, 2)
end
-- Meet's title is "Meet - abc-defg-hij"
eq("Meet title", C.titleHas("Meet - abc-defg-hij", "Meet"), true)
eq("Meet call title", C.titleHas("Meet - abc-defg-hij", "Meet -"), true)
eq("Meet the team is not Meet", C.titleHas("Meet the team", "Meet -"), false)
