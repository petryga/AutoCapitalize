--- Text rules for AutoCapitalize.
--- Pure Lua 5.4, no Hammerspoon calls, so the rules can be tested anywhere.

local R = {}

--- Marks the start of a field or a line in the text before the cursor.
R.START = "\n"

local NBSP = "\u{00A0}"

R.openers = { '"', "'", "(", "[", "{", "“", "‘", "«", "„", "¿", "¡" }
R.closers = { '"', "'", ")", "]", "}", "”", "’", "»" }

--- Words that end with a dot but don't end a sentence (lowercase).
R.defaultAbbreviations = {
  "e.g.", "i.e.", "etc.", "vs.", "approx.", "a.m.", "p.m.", "cf.", "viz.",
  "mr.", "mrs.", "ms.", "dr.", "prof.", "jr.", "sr.", "st.", "no.", "fig.",
}

--- Words that keep a lowercase first letter even at the start of a sentence.
R.defaultLowercaseWords = {
  "iPhone", "iPad", "iPod", "iOS", "iPadOS", "iCloud", "iMac", "iMessage", "iTerm", "iTunes",
  "macOS", "watchOS", "tvOS", "visionOS", "eBay", "jQuery", "npm", "pnpm", "eSIM",
}

--- Two capitals then lowercase is a typo ("THe"), except for these.
--- A 2-letter entry allows any ending ("DJing", "MCed", "GBps"); a longer entry must match the
--- start of the word exactly ("THz" is fine, but "THe" is still fixed).
--- A lowercase "s" after two capitals is always fine ("IDs", "PCs", "TVs").
R.defaultDoubleCapsOK = {
  "DJ", "VJ", "MC", "KB", "MB", "GB", "TB", "PB", "QA", "PR", "ID", "OK", "KO",
  "MHz", "GHz", "KHz", "THz",
}

--- Words that start a web address when followed by ":" (or "." for www).
local SCHEMES = { http = ":", https = ":", ftp = ":", mailto = ":", www = "." }

--- Keys after a lone "i" that make it "I". Not "." so that "i.e." stays.
local I_TRIGGERS = { [" "] = true, [","] = true, ["'"] = true, ["’"] = true, ["!"] = true,
                     ["?"] = true, [";"] = true, [":"] = true, [")"] = true }

---------------------------------------------------------------------------
-- Helpers

local function endsWith(s, suffix) return suffix ~= "" and s:sub(-#suffix) == suffix end

local function stripSuffixes(s, list)
  local changed = true
  while changed do
    changed = false
    for _, x in ipairs(list) do
      if endsWith(s, x) then s = s:sub(1, -#x - 1) changed = true end
    end
  end
  return s
end

--- Turn a list into a lookup set, optionally lowercasing the keys.
function R.toSet(list, lower)
  local set = {}
  for _, w in ipairs(list or {}) do set[lower and w:lower() or w] = true end
  return set
end

--- Normalize text read from an app: line separators to "\n", non-breaking spaces to spaces.
function R.normalize(text)
  return (text:gsub("\r\n?", "\n"):gsub("\u{2028}", "\n"):gsub("\u{2029}", "\n"):gsub(NBSP, " "))
end

--- Is this a character that belongs inside a word? (letters, digits, _, and any non-ASCII letter)
function R.isWordChar(ch)
  if ch:match("^[%w_]$") then return true end
  return #ch > 1 and ch ~= NBSP and ch ~= "“" and ch ~= "”" and ch ~= "‘" and ch ~= "’"
     and ch ~= "«" and ch ~= "»" and ch ~= "„" and ch ~= "…" and ch ~= "¿" and ch ~= "¡"
end

--- Is the cursor inside `inline code` on the current line? (odd number of backticks)
function R.insideInlineCode(buf)
  local line = buf:match("[^\n]*$") or ""
  local _, n = line:gsub("`", "")
  return n % 2 == 1
end

---------------------------------------------------------------------------
-- Sentence starts

--- Should the next letter be a capital, given the text just before the cursor?
--- opts.abbreviations: set of lowercase abbreviations; opts.listItems: capitalize "- item".
function R.shouldCapitalize(buf, opts)
  opts = opts or {}
  local abbreviations = opts.abbreviations or R.toSet(R.defaultAbbreviations)
  buf = buf:gsub(NBSP, " ")
  if R.insideInlineCode(buf) then return false end

  local s = stripSuffixes(buf, R.openers)          -- '. "hello' and '. (hello'
  local t = s:gsub(" +$", "")
  if endsWith(t, R.START) then return true end      -- start of field or line

  local untabbed = t:gsub("\t+$", "")               -- tab: only at the start of a line (indent)
  if #untabbed < #t then return endsWith(untabbed, R.START) end

  if opts.listItems ~= false then                   -- "- item", "* item", "1) item", "- [ ] item"
    local line = t:match("\n([^\n]*)$")
    if line and #t < #s and (line:match("^[ \t]*[-%*%+>]$") or line:match("^[ \t]*•$")
        or line:match("^[ \t]*[-%*%+][ \t]+%[[ xX]%]$") or line:match("^[ \t]*%d+[%.%)]$")) then
      return true
    end
  end

  if #t == #s then return false end                 -- need a space after the punctuation
  t = stripSuffixes(t, R.closers)                   -- 'said "hi." then'
  if not t:match("[%.!%?]$") then return false end
  if t:match("%.%.$") then return false end         -- "..." ellipsis
  local lower = t:lower()
  for abbr in pairs(abbreviations) do
    if endsWith(lower, abbr) then
      local prev = lower:sub(-#abbr - 1, -#abbr - 1)
      if prev == "" or not prev:match("[%w_]") then return false end
    end
  end
  return true
end

---------------------------------------------------------------------------
-- Letters

--- Uppercase one lowercase letter (ASCII, accented Latin, Greek, Cyrillic). nil if not one.
function R.upperOf(ch)
  if ch:match("^%l$") then return ch:upper() end
  local ok, len = pcall(utf8.len, ch)
  if not ok or len ~= 1 then return nil end
  local cp = utf8.codepoint(ch)
  local u
  if cp >= 0xE0 and cp <= 0xFE and cp ~= 0xF7 then u = cp - 32                      -- à..þ
  elseif (cp >= 0x100 and cp <= 0x137) or (cp >= 0x14A and cp <= 0x177) then        -- ā ą ć ę ś
    if cp % 2 == 1 then u = cp - 1 end
  elseif (cp >= 0x139 and cp <= 0x148) or (cp >= 0x179 and cp <= 0x17E) then       -- ł ń ż ź
    if cp % 2 == 0 then u = cp - 1 end
  elseif cp >= 0x3B1 and cp <= 0x3C9 and cp ~= 0x3C2 then u = cp - 32               -- Greek
  elseif cp >= 0x430 and cp <= 0x44F then u = cp - 32                               -- Cyrillic
  elseif cp >= 0x450 and cp <= 0x45F then u = cp - 80
  end
  return u and utf8.char(u) or nil
end

--- "THe" -> "The": if typing `ch` after two capitals is a typo, return the lowercase
--- second capital to put back; otherwise nil.
function R.doubleCapsFix(buf, ch, okSet)
  okSet = okSet or R.toSet(R.defaultDoubleCapsOK)
  if not ch:match("^%l$") or ch == "s" then return nil end
  local word = buf:match("(%a+)$")
  if not word or #word ~= 2 or not word:match("^%u%u$") then return nil end
  if buf:sub(1, -3):match("[%w_]$") then return nil end   -- part of a longer token ("x2TH")
  if okSet[word] or okSet[word .. ch] then return nil end
  return word:sub(2, 2):lower()
end

---------------------------------------------------------------------------
-- Word ends

--- When a word ends (delimiter typed), should it be rewritten?
---   word        the word as it is now (e.g. "Iphone")
---   auto        nil, or { typed = "i", cap = "I" } if we capitalized its first letter
---   delimiter   the character that ended it (" ", "@", ":", ...)
---   before      the text before the word
---   opts        { lowercaseWords = set (lowercase keys), capitalizeI = bool }
--- Returns the replacement word, or nil.
function R.wordEndFix(word, auto, delimiter, before, opts)
  opts = opts or {}
  if auto then
    local restored = auto.typed .. word:sub(#auto.cap + 1)
    local lw = word:lower()
    local lowercaseWords = opts.lowercaseWords or R.toSet(R.defaultLowercaseWords, true)
    if lowercaseWords[lw] then return restored end           -- "iphone" stays "iphone"
    if delimiter == "@" then return restored end             -- "john@..." is an email
    if SCHEMES[lw] and SCHEMES[lw] == delimiter then return restored end  -- "https:", "www."
  end
  if opts.capitalizeI ~= false and word == "i" and I_TRIGGERS[delimiter] then
    local prev = before:sub(-1)
    local boundary = prev == R.START or prev == " " or prev == "\t" or prev == "(" or prev == '"'
                     or endsWith(before, "“") or endsWith(before, "‘")
    if boundary and not R.insideInlineCode(before) then return "I" end
  end
  return nil
end

--- Substring by UTF-16 positions (what macOS Accessibility uses), 0-based, [from, to).
function R.utf16Sub(s, from, to)
  local unit, startByte, endByte = 0, nil, nil
  for pos, cp in utf8.codes(s) do
    if unit >= to then endByte = pos - 1 break end
    if unit >= from and not startByte then startByte = pos end
    unit = unit + (cp > 0xFFFF and 2 or 1)
  end
  if not startByte then return "" end
  return s:sub(startByte, endByte or #s)
end

return R
