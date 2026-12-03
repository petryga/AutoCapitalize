--- Reading the text before the cursor through macOS Accessibility.
--- Pure Lua: every Accessibility call goes through an adapter `ax`, so the tests can use a fake.
---
--- ax.now()                          seconds (any clock)
--- ax.windowTitle(timeout)           title of the focused window, or nil
--- ax.focusedElement(timeout)        the focused element, or nil
--- ax.expose()                       ask the front app to share its text (Chrome, Electron)
--- ax.attr(el, name, timeout)        an attribute value, or nil
--- ax.param(el, name, arg, timeout)  a parameterized attribute value, or nil
---
--- An app that doesn't answer in time makes a call return nil, like a missing value.
--- A nil after the deadline counts as "slow"; a nil before it as "not there".

local given = ...
local R = type(given) == "table" and given or require("rules")

local C = {}

--- How many characters to read before the cursor. More than the engine keeps, so it can tell
--- whether an earlier backtick on the line opened `inline code`.
C.READ_CHARS = 200

--- opts: excludedTitles (list of plain strings), codeClasses (list of plain strings)
--- Returns: text before the cursor (with R.START in front when it reaches the start of the field),
---          "" when the app gives no usable text, or nil + reason to leave the field alone.
---          The reason "slow" means: the app didn't answer within `budget` seconds.
function C.read(ax, budget, opts)
  opts = opts or {}
  local deadline = ax.now() + budget
  local function left() return math.max(0.01, deadline - ax.now()) end
  local function late() return ax.now() >= deadline end
  local function get(el, name) return ax.attr(el, name, left()) end

  local title = ax.windowTitle(left())
  if title == nil and late() then return nil, "slow" end
  for _, t in ipairs(opts.excludedTitles or {}) do
    if title and title:find(t, 1, true) then return nil, "excluded title" end
  end

  local el = ax.focusedElement(left())
  if not el and not late() then
    ax.expose()
    el = ax.focusedElement(left())
  end
  if not el then return nil, late() and "slow" or "no focused element" end

  local classes = get(el, "AXDOMClassList")
  if type(classes) == "table" then
    for _, c in ipairs(classes) do
      for _, code in ipairs(opts.codeClasses or {}) do
        if type(c) == "string" and c:find(code, 1, true) then return nil, "code editor" end
      end
    end
  end
  local desc = get(el, "AXDescription")
  if type(desc) == "string" and desc:find("Editor content", 1, true) then return nil, "code editor" end

  local range = get(el, "AXSelectedTextRange")
  if type(range) ~= "table" or range.location == nil then
    return nil, late() and "slow" or "not a text field"
  end

  -- Only multi-line boxes (chat, notes, email bodies). Single-line fields (address bar,
  -- search boxes, email, username) and combo boxes (Google's search box) are left alone.
  local role = get(el, "AXRole")
  if role == nil and late() then return nil, "slow" end
  local subrole = get(el, "AXSubrole")
  if not (role == "AXTextArea" or role == "AXWebArea") or subrole == "AXSearchField" then
    return nil, "single-line field (" .. tostring(role) .. ")"
  end

  local loc = range.location
  if loc == 0 then
    local value = get(el, "AXValue")
    if type(value) ~= "string" then
      if late() then return nil, "slow" end
      return ""
    end
    if not value:match("%S") then return R.START end                     -- empty field
    local total = get(el, "AXNumberOfCharacters") or utf8.len(value) or #value
    if (range.length or 0) >= total then return R.START end              -- everything selected
    return ""   -- some apps report 0 wherever the cursor is: don't guess
  end

  local start = math.max(0, loc - C.READ_CHARS)
  local text = ax.param(el, "AXStringForRange", { location = start, length = loc - start }, left())
  if type(text) ~= "string" then
    local value = get(el, "AXValue")
    if type(value) ~= "string" then
      if late() then return nil, "slow" end
      return ""
    end
    text = R.utf16Sub(value, start, loc)
  end
  text = R.normalize(text)
  if start == 0 then text = R.START .. text end
  return text
end

return C
