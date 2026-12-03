--- Reading the text before the cursor through macOS Accessibility.
--- Pure Lua: every Accessibility call goes through an adapter `ax`, so the tests can use a fake.
---
--- ax.now()                          seconds (any clock)
--- ax.windowTitle(timeout)           title of the focused window, or nil
--- ax.focusedElement(timeout)        the focused element, or nil
--- ax.expose()                       ask the front app to share its text (Chrome, Electron)
--- ax.attr(el, name, timeout)        an attribute value, or nil
--- ax.param(el, name, arg, timeout)  a parameterized attribute value, or nil
--- ax.pageURL(el, timeout)           (optional) address of the web page holding el, or nil
---
--- An app that doesn't answer in time makes a call return nil, like a missing value.
--- A nil after the deadline counts as "slow"; a nil before it as "not there".

local given = ...
local R = type(given) == "table" and given or require("rules")

local C = {}

--- How many characters to read before the cursor. More than the engine keeps, so it can tell
--- whether an earlier backtick opened `inline code` or a ``` fence opened a code block.
C.READ_CHARS = 1000

--- opts: excludedTitles (list of plain strings), codeClasses (list of plain strings),
---       trustStart (the cursor was just sent to the start: trust a position of 0),
---       cache (a table kept between calls: remembers the verdict for the focused field)
--- ax.same(a, b) (optional): are two elements the same? Needed for the cache.
--- Returns: text before the cursor (with R.START in front when it reaches the start of the field),
---          "" when the app gives no usable text, or nil + reason to leave the field alone.
---          The reason "slow" means: the app didn't answer within `budget` seconds.
---          Third value: how many characters are selected after that text (0 if none).
function C.read(ax, budget, opts)
  opts = opts or {}
  local deadline = ax.now() + budget
  local function left() return math.max(0.01, deadline - ax.now()) end
  local function late() return ax.now() >= deadline end
  local function get(el, name) return ax.attr(el, name, left()) end

  -- The title matters only when there are titles to match (browsers): skip 3 calls otherwise.
  local title
  if (opts.excludedTitles and #opts.excludedTitles > 0) or opts.onlySites then
    title = ax.windowTitle(left())
    if title == nil and late() then return nil, "slow" end
  end

  local el = ax.focusedElement(left())
  if not el and not late() then
    ax.expose()
    el = ax.focusedElement(left())
  end
  if not el then return nil, late() and "slow" or "no focused element" end

  -- Is this a field we handle? Remember the answer until the element or the title changes.
  local cache = opts.cache
  local verdict
  -- The cache keeps the last few fields, so going back and forth between two boxes (a channel
  -- and a thread) doesn't classify them again each time.
  if cache and ax.same then
    for _, entry in ipairs(cache) do
      if entry.title == title and ax.same(entry.el, el) then verdict = entry.verdict break end
    end
  end
  if not verdict then
    local unsure
    verdict, unsure = C.classify(ax, el, title, opts, get, late, left)
    if verdict == "slow" then return nil, "slow" end
    -- a missing role or an unreadable page address may be a hiccup: don't remember that answer
    if cache and not unsure then
      table.insert(cache, 1, { el = el, title = title, verdict = verdict })
      cache[5] = nil
    end
  end
  if verdict ~= "ok" then return nil, verdict end

  local range = get(el, "AXSelectedTextRange")
  if type(range) ~= "table" or range.location == nil then
    return nil, late() and "slow" or "not a text field"
  end
  local selected = range.length or 0

  local loc = range.location
  if loc == 0 then
    -- Check the length first: reading a long note's whole value just to see if it's empty is slow.
    local total = get(el, "AXNumberOfCharacters")
    if type(total) == "number" then
      if total == 0 or selected >= total then return R.START, nil, selected end
      if opts.trustStart then return R.START, nil, selected end
      if total > C.READ_CHARS then return "", nil, selected end
    end
    local value = get(el, "AXValue")
    if type(value) ~= "string" then
      if late() then return nil, "slow" end
      return "", nil, selected
    end
    if not value:match("%S") then return R.START, nil, selected end       -- empty field
    total = type(total) == "number" and total or utf8.len(value) or #value
    if selected >= total then return R.START, nil, selected end          -- everything selected
    -- Some apps report 0 wherever the cursor is. Trust it only right after a jump to the start.
    if opts.trustStart then return R.START, nil, selected end
    return "", nil, selected
  end

  local start = math.max(0, loc - C.READ_CHARS)
  local text = ax.param(el, "AXStringForRange", { location = start, length = loc - start }, left())
  if type(text) ~= "string" then
    local value = get(el, "AXValue")
    if type(value) ~= "string" then
      if late() then return nil, "slow" end
      return "", nil, selected
    end
    text = R.utf16Sub(value, start, loc)
  end
  text = R.normalize(text)
  if start == 0 then text = R.START .. text end
  return text, nil, selected
end

--- The last `n` characters before the cursor, straight from the app, or nil if it can't say
--- within `budget`. Used to double-check before deleting anything.
function C.textBeforeCursor(ax, budget, n)
  local deadline = ax.now() + budget
  local function left() return math.max(0.01, deadline - ax.now()) end
  local el = ax.focusedElement(left())
  if not el then return nil end
  local range = ax.attr(el, "AXSelectedTextRange", left())
  if type(range) ~= "table" or range.location == nil or (range.length or 0) > 0 then return nil end
  local loc = range.location
  local start = math.max(0, loc - n)
  local text = ax.param(el, "AXStringForRange", { location = start, length = loc - start }, left())
  if type(text) ~= "string" then
    local value = ax.attr(el, "AXValue", left())
    if type(value) ~= "string" then return nil end
    text = R.utf16Sub(value, start, loc)
  end
  return R.normalize(text)
end

--- Does the window title contain `entry` as a whole word, ignoring case?
--- ("Two Sum - LeetCode" has "LeetCode"; "Karate class" doesn't have "Karat".)
function C.titleHas(title, entry)
  local t, e = title:lower(), entry:lower()
  local from = 1
  while true do
    local s, f = t:find(e, from, true)
    if not s then return false end
    local before, after = t:sub(s - 1, s - 1), t:sub(f + 1, f + 1)
    if not before:match("[%w_]") and not after:match("[%w_]") then return true end
    from = s + 1
  end
end

--- Does a page address belong to one of `sites`? An entry is a domain ("linkedin.com" also
--- matches "www.linkedin.com") or a domain and path ("google.com/calendar").
function C.siteMatches(url, sites)
  local host, path = url:lower():match("^%a[%w+.-]*://([^/?#]*)([^?#]*)")
  if not host then return false end
  host = host:gsub("^.*@", ""):gsub(":%d+$", "")
  for _, entry in ipairs(sites) do
    local e = entry:lower()
    local eHost, ePath = e:match("^([^/]+)(.*)$")
    if eHost and (host == eHost or host:sub(-#eHost - 1) == "." .. eHost)
       and (ePath == "" or path:sub(1, #ePath) == ePath) then
      return true
    end
  end
  return false
end

--- In a browser with a list of sites: "ok" if the page is on it, else a reason.
--- Uses the page address; if the browser won't give one, the window title (opts.onlyTitles).
function C.onAllowedSite(ax, el, title, opts, late, left)
  local url = ax.pageURL and ax.pageURL(el, left and left() or 0.1)
  if type(url) == "string" and url ~= "" then
    return C.siteMatches(url, opts.onlySites) and "ok" or "site not on the list"
  end
  if late() then return "slow" end
  for _, t in ipairs(opts.onlyTitles or {}) do
    if title and C.titleHas(title, t) then return "ok" end
  end
  -- no address: we don't know the site. Don't remember this; ask again next time.
  return "site unknown", true
end

--- "ok", "slow", or the reason to leave this field alone.
function C.classify(ax, el, title, opts, get, late, left)
  for _, t in ipairs(opts.excludedTitles or {}) do
    if title and C.titleHas(title, t) then return "excluded title" end
  end
  -- In a browser with a list of sites, the site decides first (it's the cheapest "no").
  if opts.onlySites then
    local site, unsure = C.onAllowedSite(ax, el, title, opts, late, left)
    if site ~= "ok" then return site, unsure end
  end

  local classes = get(el, "AXDOMClassList")
  if type(classes) == "table" then
    for _, c in ipairs(classes) do
      for _, code in ipairs(opts.codeClasses or {}) do
        -- the class itself, or one built on it ("monaco-editor"), not "message-inputarea"
        if type(c) == "string" and (c == code or c:sub(1, #code + 1) == code .. "-") then
          return "code editor"
        end
      end
    end
  end
  local desc = get(el, "AXDescription")
  if type(desc) == "string" and desc:find("Editor content", 1, true) then return "code editor" end

  -- Only multi-line boxes (chat, notes, email bodies). Single-line fields (address bar,
  -- search boxes, email, username) and combo boxes (Google's search box) are left alone.
  local role = get(el, "AXRole")
  if role == nil and late() then return "slow" end
  local subrole = get(el, "AXSubrole")
  if role == "AXTextArea" or role == "AXWebArea" then
    if subrole == "AXSearchField" then return "single-line field (search)" end
    -- A web page itself is only a text box when it's editable; otherwise single-key
    -- shortcuts (Gmail, YouTube, Vimium) would get capitals.
    if role == "AXWebArea" and get(el, "AXEditableAncestor") == nil then
      return late() and "slow" or "not a text field"
    end
    return "ok"
  end
  if role == "AXTextField" or role == "AXComboBox" or role == "AXSearchField" then
    return "single-line field (" .. role .. ")"
  end
  return "not a text field", role == nil
end

return C
