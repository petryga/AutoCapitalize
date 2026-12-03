--- Text rules for AutoCapitalize.
--- Pure Lua 5.4, no Hammerspoon calls, so the rules can be tested anywhere.

local R = {}

--- Marks the start of a field or a line in the text before the cursor.
R.START = "\n"

local NBSP = "\u{00A0}"

R.openers = { '"', "'", "(", "[", "{", "“", "‘", "«", "„", "¿", "¡" }
R.closers = { '"', "'", ")", "]", "}", "”", "’", "»" }

--- Words that end with a dot but don't end a sentence (lowercase).
--- Not "no." or "fig.": they end sentences ("I said no.") and before a number ("No. 5")
--- the next character isn't a letter anyway.
R.defaultAbbreviations = {
  "e.g.", "i.e.", "etc.", "vs.", "approx.", "a.m.", "p.m.", "cf.", "viz.",
  "mr.", "mrs.", "ms.", "dr.", "prof.", "jr.", "sr.", "st.",
  "inc.", "ltd.", "dept.", "ph.d.", "u.s.", "u.k.", "corp.", "co.", "a.k.a.",
  -- days and months
  "mon.", "tue.", "tues.", "wed.", "thu.", "thur.", "thurs.", "fri.", "sat.", "sun.",
  "jan.", "feb.", "mar.", "apr.", "jun.", "jul.", "aug.", "sep.", "sept.", "oct.", "nov.", "dec.",
  -- citations and Latin
  "et al.", "ca.", "esp.", "incl.", "vol.", "pp.",
  -- titles and addresses
  "gov.", "sen.", "gen.", "lt.", "sgt.", "capt.", "rev.", "mt.", "ave.", "blvd.", "rd.",
}

--- Abbreviations that often end a sentence too ("Bring pens, paper, etc. Then leave").
--- After these, the next word gets a capital when it's a common sentence starter.
R.sentenceEndingAbbreviations = { "etc.", "a.m.", "p.m.", "u.s.", "u.k." }

--- Words that usually start a sentence. Used only after sentenceEndingAbbreviations.
--- After "a.m.", "p.m.", "U.S." and "U.K." only these start a sentence: "at 5 p.m. if that
--- works" stays lowercase.
R.strongSentenceStarters = { "thanks", "thank", "please", "however", "also" }

R.sentenceStarters = {
  "the", "then", "thanks", "thank", "we", "it", "this", "that", "these", "those", "they",
  "there", "but", "so", "see", "please", "also", "however", "now", "next", "my", "our",
  "you", "he", "she", "what", "how", "why", "when", "if", "let", "after", "before",
}

--- Words with a lowercase first letter. At the start of a sentence they're written exactly
--- like this, whatever capitals you typed after the first letter ("iphone" -> "iPhone").
R.defaultLowercaseWords = {
  "iPhone", "iPad", "iPod", "iOS", "iPadOS", "iCloud", "iMac", "iMessage", "iTerm", "iTunes",
  "macOS", "watchOS", "tvOS", "visionOS", "eBay", "jQuery", "npm", "pnpm", "eSIM",
}

--- Two capitals then lowercase is a typo ("THe"), except for these.
--- A 2-letter entry allows any ending ("DJing", "MCed", "GBps"); a longer entry must match the
--- start of the word ("THz" is fine, but "THe" is still fixed).
--- Plurals are always fine: "IDs", "PCs", "OSes".
R.defaultDoubleCapsOK = {
  "OS", "UI", "PC", "TV", "DB", "VM",
  "DJ", "VJ", "MC", "KB", "MB", "GB", "TB", "PB", "QA", "PR", "ID", "OK", "KO",
  "MHz", "GHz", "KHz", "THz", "OAuth", "XPath", "XQuery", "VMware", "QBasic",
}

--- Words that start a web address when followed by ":" (or "." for www).
local SCHEMES = { http = ":", https = ":", ftp = ":", mailto = ":", www = "." }

--- Keys after a lone "i" that make it "I". Not "." so that "i.e." stays.
local CODE_WORDS = { ["for"] = true, ["let"] = true, ["int"] = true, ["var"] = true,
                     ["const"] = true, ["each"] = true, ["foreach"] = true, ["auto"] = true }
local I_TRIGGERS = { [" "] = true, [","] = true, ["'"] = true, ["’"] = true, ["!"] = true,
                     ["?"] = true, [";"] = true, [":"] = true, [")"] = true,
                     ["\n"] = true, ["\t"] = true }

---------------------------------------------------------------------------
-- Helpers

local function endsWith(s, suffix) return suffix ~= "" and s:sub(-#suffix) == suffix end

local QUOTE_CLOSERS = { '"', "'", "”", "’", "»" }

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

--- Turn a list of words into a map from lowercase to the word as written.
function R.toCaseMap(list)
  local map = {}
  for _, w in ipairs(list or {}) do map[w:lower()] = w end
  return map
end

--- Normalize text read from an app: line separators to "\n", non-breaking spaces to spaces.
function R.normalize(text)
  return (text:gsub("\r\n?", "\n"):gsub("\u{2028}", "\n"):gsub("\u{2029}", "\n"):gsub(NBSP, " "))
end

--- Is this one character part of a word? Letters (ASCII, Latin, Greek, Cyrillic), digits and "_".
--- Everything else (spaces, punctuation, curly quotes, dashes, "…", emoji) ends a word.
function R.isWordChar(ch)
  if #ch == 1 then return ch:match("^[%w_]$") ~= nil end
  local ok, len = pcall(utf8.len, ch)
  if not ok or len ~= 1 then return false end
  local cp = utf8.codepoint(ch)
  return (cp >= 0xC0 and cp <= 0x24F and cp ~= 0xD7 and cp ~= 0xF7)   -- Latin letters
      or (cp >= 0x300 and cp <= 0x36F)                                 -- combining accents
      or (cp >= 0x370 and cp <= 0x3FF and cp ~= 0x37E and cp ~= 0x387) -- Greek
      or (cp >= 0x400 and cp <= 0x4FF)                                 -- Cyrillic
      or (cp >= 0x1E00 and cp <= 0x1EFF)                               -- Vietnamese and more
end

--- Is this code point a combining accent (part of the letter before it)?
function R.isCombining(cp) return cp >= 0x300 and cp <= 0x36F end

--- How many times Delete must be pressed to remove `s`: one per letter, accents included.
function R.deleteCount(s)
  local n = 0
  for _, cp in utf8.codes(s) do if not R.isCombining(cp) then n = n + 1 end end
  return n
end

--- Split text into its last word and the text before it, using isWordChar.
function R.lastWord(buf)
  local cut = #buf + 1
  while cut > 1 do
    local prev = utf8.offset(buf, -1, cut)
    if not prev or not R.isWordChar(buf:sub(prev, cut - 1)) then break end
    cut = prev
  end
  return buf:sub(cut), buf:sub(1, cut - 1)
end

--- Does the current line look like code? Then words are never rewritten on it (a variable
--- called "i" stays "i"). Sentence starts are still capitalized.
--- Prose with a semicolon or "see [1]" doesn't count; "arr[i]", "x = 1", "f()", "a -> b" do.
local CODE_SIGNS = {
  "[%w_%]%)]%[",        -- indexing: arr[i], m[k][j]
  "%(%)",               -- f()
  "[%-=]>", "[=!<>]=",  -- -> => == != <= >=
  "[%w_%)%]] *=[^=>]", "[%w_%)%]] *=$", -- x = 1, x=y
  ";$", ";%S",          -- a semicolon at the end of the line or followed by code
  "[{}]",
}
function R.looksLikeCode(buf)
  local line = buf:match("[^\n]*$") or ""
  for _, p in ipairs(CODE_SIGNS) do
    if line:find(p) then return true end
  end
  return false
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
--- opts.abbreviations: set of lowercase abbreviations; opts.listItems: capitalize "- item";
--- opts.inCode: whether the cursor is inside `inline code` (default: count backticks in buf).
function R.shouldCapitalize(buf, opts)
  opts = opts or {}
  local abbreviations = opts.abbreviations or R.toSet(R.defaultAbbreviations)
  buf = buf:gsub(NBSP, " ")
  local inCode = opts.inCode
  if inCode == nil then inCode = R.insideInlineCode(buf) end
  if inCode then return false end

  -- "- [x": a checkbox being filled in, not the start of an item
  if buf:match("\n[ \t]*[-%*%+][ \t]+%[$") then return false end
  local s = stripSuffixes(buf, R.openers)          -- '. "hello' and '. (hello'
  local t = s:gsub(" +$", "")
  -- Start of the field or a line. Not after indentation: an indented line is most likely code
  -- in an editor we didn't recognise ("    return x" must not become "Return").
  if endsWith(t, R.START) then return #t == #s end
  if t:match("\t+$") then return false end

  if opts.listItems ~= false then                   -- "- item", "* item", "1) item", "- [ ] item"
    local line = t:match("\n([^\n]*)$")
    if line and #t < #s and (line:match("^[ \t]*[-%*%+>]$") or line:match("^#+$") or line:match("^[ \t]*%a%)$") or line:match("^[ \t]*•$")
        or line:match("^[ \t]*[-%*%+][ \t]+%[[ xX]%]$") or line:match("^[ \t]*%d+[%.%)]$")) then
      return true
    end
  end

  if #t == #s then return false end                 -- need a space after the punctuation
  local inner = stripSuffixes(t, QUOTE_CLOSERS)
  local quoted = #inner < #t
  t = stripSuffixes(t, R.closers)                   -- 'said "hi." then'
  if not t:match("[%.!%?]$") then return false end
  if quoted and t:match("[!%?]$") then return false end  -- '"what?" he said': a dialogue tag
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

--- Does the text end with one of the abbreviations that often end a sentence, then a space?
--- Returns that abbreviation (lowercase), or false.
--- ("pens, paper, etc. " -> true). The next word decides: see R.sentenceStarters.
function R.afterSentenceAbbreviation(buf, list)
  local t = buf:gsub(NBSP, " ")
  local s = t:gsub(" +$", "")
  if #s == #t then return false end
  local lower = s:lower()
  for _, abbr in ipairs(list or R.sentenceEndingAbbreviations) do
    if endsWith(lower, abbr) then
      local prev = lower:sub(-#abbr - 1, -#abbr - 1)
      if prev == "" or not prev:match("[%w_]") then return abbr end
    end
  end
  return false
end

---------------------------------------------------------------------------
-- Letters

local GREEK_TONOS = { [0x3AC] = 0x386, [0x3AD] = 0x388, [0x3AE] = 0x389, [0x3AF] = 0x38A,
                      [0x3CC] = 0x38C, [0x3CD] = 0x38E, [0x3CE] = 0x38F }

--- Uppercase one lowercase letter (ASCII, accented Latin, Greek, Cyrillic). nil if not one.
function R.upperOf(ch)
  if ch:match("^%l$") then return ch:upper() end
  local ok, len = pcall(utf8.len, ch)
  if not ok or len ~= 1 then return nil end
  local cp = utf8.codepoint(ch)
  local u
  if cp >= 0xE0 and cp <= 0xFE and cp ~= 0xF7 then u = cp - 32                      -- à..þ
  elseif cp == 0xFF then u = 0x178                                                  -- ÿ
  elseif cp == 0x131 then u = 0x49                                                  -- Turkish ı -> I
  elseif (cp >= 0x100 and cp <= 0x137) or (cp >= 0x14A and cp <= 0x177) then        -- ā ą ć ę ś
    if cp % 2 == 1 then u = cp - 1 end
  elseif (cp >= 0x139 and cp <= 0x148) or (cp >= 0x179 and cp <= 0x17E) then       -- ł ń ż ź
    if cp % 2 == 0 then u = cp - 1 end
  elseif cp == 0x1A1 or cp == 0x1B0 then u = cp - 1                              -- Vietnamese ơ ư
  elseif GREEK_TONOS[cp] then u = GREEK_TONOS[cp]                                   -- ά έ ή ί ό ύ ώ
  elseif cp >= 0x3B1 and cp <= 0x3C9 and cp ~= 0x3C2 then u = cp - 32               -- Greek
  elseif cp >= 0x430 and cp <= 0x44F then u = cp - 32                               -- Cyrillic
  elseif cp >= 0x450 and cp <= 0x45F then u = cp - 80
  elseif (cp >= 0x1E00 and cp <= 0x1E95) or (cp >= 0x1EA0 and cp <= 0x1EFF) then     -- ạ ả ấ ầ ...
    if cp % 2 == 1 then u = cp - 1 end
  end
  return u and utf8.char(u) or nil
end

local TWO_LETTER_ENDINGS = { ing = true, ed = true, er = true, ers = true, ps = true, ["'s"] = true }

--- "THe" -> "The" for a whole word; nil if the word is fine.
function R.doubleCapsFix(word, okList)
  okList = okList or R.defaultDoubleCapsOK
  if not word:match("^%u%u%l+$") then return nil end
  local rest = word:sub(3)
  if rest == "s" then return nil end                      -- plurals: "IDs", "VMs"
  local prefix = word:sub(1, 2)
  if rest == "es" then                                    -- "OSes", but not "DOes" or "THes"
    for _, ok in ipairs(okList) do if ok == prefix then return nil end end
  end
  for _, ok in ipairs(okList) do
    -- two-letter entries allow only common endings: "DJing", "QAed", "GBps", not "IDea"
    if #ok == 2 and word:sub(1, 2) == ok and TWO_LETTER_ENDINGS[rest] then return nil end
    if #ok > 2 and word:sub(1, #ok) == ok then return nil end
  end
  return word:sub(1, 1) .. word:sub(2):lower()
end

---------------------------------------------------------------------------
-- Word ends

--- When a word ends (delimiter typed), should it be rewritten?
---   word        the word as it is now (e.g. "IPhone")
---   auto        nil, or { typed = "i", cap = "I" } if we capitalized its first letter
---   delimiter   the character that ended it (" ", "@", ":", "\n", ...)
---   before      the text before the word
---   opts        { lowercaseWords = map from toCaseMap, capitalizeI = bool,
---                 fixDoubleCapitals = bool, doubleCapsOK = list,
---                 inCode = bool (default: count backticks in `before`) }
--- Returns the replacement word, or nil.
function R.wordEndFix(word, auto, delimiter, before, opts)
  opts = opts or {}
  if word == "" then return nil end
  local inCode = opts.inCode
  if inCode == nil then inCode = R.insideInlineCode(before) end
  local lw = word:lower()
  local lowercaseWords = opts.lowercaseWords or R.toCaseMap(R.defaultLowercaseWords)
  if not auto and lowercaseWords[lw] and word:match("^%u%u%l") and not inCode then
    return lowercaseWords[lw]                              -- "IPhone" mid-sentence -> "iPhone"
  end
  if auto then
    if lowercaseWords[lw] then                             -- "iphone"/"IPhone" -> "iPhone"
      return lowercaseWords[lw] ~= word and lowercaseWords[lw] or nil
    end
    local restored = auto.typed .. word:sub(#auto.cap + 1)
    if delimiter == "@" then return restored end           -- "john@..." is an email
    -- "a) first", "i) first": a one-letter list marker at the start of a line keeps its case
    if delimiter == ")" and utf8.len(word) == 1 and before:sub(-1) == R.START then return restored end
    if SCHEMES[lw] and SCHEMES[lw] == delimiter then return restored end  -- "https:", "www."
  end
  if opts.capitalizeI ~= false and word == "i" and I_TRIGGERS[delimiter] then
    local prev = before:sub(-1)
    local boundary = prev == R.START or prev == " " or prev == "\t" or prev == "(" or prev == '"'
                     or endsWith(before, "“") or endsWith(before, "‘")
    -- "(i, j)" and "(i)" are code or list markers, not the pronoun
    local listy = (prev == "(" and (delimiter == "," or delimiter == ")"))
                  or (prev == R.START and delimiter == ")")      -- "i) first": a list marker
    -- "for i in", "let i =", "int i": a loop variable in a technical explanation
    local prevWord = before:match("(%a+)[ \t]+$")
    local codeWord = prevWord and CODE_WORDS[prevWord:lower()]
    if boundary and not inCode and not listy and not codeWord then return "I" end
  end
  -- "THe" -> "The". Not when we added the first capital: then a capital second letter was
  -- typed on purpose ("iPhone"-style names).
  if opts.fixDoubleCapitals ~= false and not auto and not inCode then
    return R.doubleCapsFix(word, opts.doubleCapsOK)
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
