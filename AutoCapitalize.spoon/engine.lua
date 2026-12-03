--- The typing state machine for AutoCapitalize.
--- Pure Lua 5.4, no Hammerspoon calls: init.lua feeds it keys and carries out what it returns,
--- and the tests feed it whole sentences.
---
--- Every key method returns an action:
---   nil                              let the key through unchanged
---   { upper = "T" }                  send the key as this capital instead
---   { old = "Iphone", new = "iPhone" }  delete `old` (before the cursor), type `new`,
---                                    then let the key through

-- init.lua passes the rules module in; the tests use require.
local given = ...
local R = type(given) == "table" and given or require("rules")

local E = {}
E.__index = E

local defaultStarters = R.toSet(R.sentenceStarters)
local defaultStrong = R.toSet(R.strongSentenceStarters)

--- Is the cursor inside a ``` fenced block? Counts fence lines before the current line.
local function fenceParity(text)
  local n = 0
  local lines = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
  for i = 1, #lines - 1 do
    if lines[i]:match("^%s*```") then n = n + 1 end
  end
  return n % 2 == 1
end

local KEEP = 64  -- characters of context we keep (trimmed back to this at twice the size)

local function backtickParity(text)
  local _, n = (text:match("[^\n]*$") or ""):gsub("`", "")
  return n % 2
end

--- opts: abbreviations (set), lowercaseWords (case map), doubleCapsOK (list),
---       capitalizeI, fixDoubleCapitals, listItems (booleans, default true)
function E.new(opts)
  local self = setmetatable({ opts = opts or {} }, E)
  self:reset()
  return self
end

--- Forget everything about the cursor position.
function E:reset()
  self.buffer = nil     -- text just before the cursor; nil = unknown
  self.off = false      -- leave this field alone until the next reset
  self.pending = nil    -- word whose first letter we capitalized: { typed, cap, text }
  self.pendingDot = nil -- such a word just ended with "." (could be a domain: "Example.com")
  self.suppress = false -- you deleted our capital: leave the next letter as typed
  self.lastAuto = false -- the last key was a capital we added
  self.ticks = 0        -- backticks on the current line, mod 2 (1 = inside `inline code`)
  self.fenced = false   -- inside a ``` fenced code block
  self.selection = 0    -- characters selected after the cursor (Delete removes them, not one)
  self.candidate = nil  -- word typed right after "etc. " / "p.m. ": capital if it starts a sentence
end

function E:needsContext() return self.buffer == nil and not self.off end

--- Set the text before the cursor (START-prefixed at the start of a field), or nil to stay off.
--- The app may send more text than we keep; backticks are counted over all of it.
--- `selection`: how many characters are selected (the text is what comes before them).
function E:setContext(text, selection)
  if not text then self.buffer, self.off = "", true return end
  self.buffer = text
  self.selection = selection or 0
  self.ticks = backtickParity(text)
  self.fenced = fenceParity(text)
  self:trim()
end

function E:inCode() return self.ticks == 1 or self.fenced end

function E:trim()
  if #self.buffer > KEEP * 8 then   -- bytes: cheap to check; at most 4 bytes per character
    self.buffer = self.buffer:sub(utf8.offset(self.buffer, -KEEP) or 1)
  end
end

function E:append(s)
  for _, c in utf8.codes(s) do
    if c == 10 then
      if (self.buffer:match("[^\n]*$") or ""):match("^%s*```") then self.fenced = not self.fenced end
      self.ticks = 0
    elseif c == 96 then
      self.ticks = 1 - self.ticks
    end
  end
  self.buffer = self.buffer .. s
  self:trim()
end

--- A word ended with `delimiter`. Returns a rewrite action or nil.
function E:finishWord(delimiter)
  local word, before = R.lastWord(self.buffer)
  local auto = self.pending and self.pending.text == word and self.pending or nil
  local candidate = self.candidate and self.candidate.text == word
  local candidateAbbr = self.candidate and self.candidate.abbr
  self.pending, self.candidate = nil, nil
  -- "pens, paper, etc. then" -> "Then": a common sentence starter after etc. / a.m. / p.m.
  local codeLine = R.looksLikeCode(before)
  local starters = self.opts.sentenceStarters or defaultStarters
  if candidate and candidateAbbr ~= "etc." then starters = self.opts.strongStarters or defaultStrong end
  if candidate and not codeLine and starters[word:lower()] then
    local first = word:sub(1, (utf8.offset(word, 2) or #word + 1) - 1)
    local upper = R.upperOf(first)
    if upper then
      local fixed = upper .. word:sub(#first + 1)
      if fixed ~= word then
        self.buffer = before .. fixed
        return { old = word, new = fixed }
      end
    end
  end
  local fixed = R.wordEndFix(word, auto, delimiter, before, {
    lowercaseWords = self.opts.lowercaseWords, capitalizeI = self.opts.capitalizeI,
    fixDoubleCapitals = self.opts.fixDoubleCapitals, doubleCapsOK = self.opts.doubleCapsOK,
    inCode = self:inCode() or codeLine,
  })
  if fixed then
    self.buffer = before .. fixed
    return { old = word, new = fixed }
  end
  if delimiter == "." and auto then
    self.pendingDot = { word = word, restored = auto.typed .. word:sub(#auto.cap + 1) }
  end
  return nil
end

--- A character was typed (call needsContext/setContext first).
function E:char(ch)
  if self.off or self.buffer == nil then return nil end
  self.selection = 0   -- typing replaces any selection; the buffer already ends before it

  -- "Example.com": the word before the dot was a domain or file name, not a sentence start.
  if self.pendingDot then
    local pd = self.pendingDot
    self.pendingDot = nil
    -- "E.g." is an abbreviation, not a domain: keep its capital
    local start = (pd.word .. "." .. ch):lower()
    local abbreviation = false
    for abbr in pairs(self.opts.abbreviations or {}) do
      if abbr:sub(1, #start) == start then abbreviation = true break end
    end
    if R.isWordChar(ch) and not abbreviation and self.buffer:sub(-(#pd.word + 1)) == pd.word .. "." then
      self.buffer = self.buffer:sub(1, -(#pd.word + 2)) .. pd.restored .. "."
      self:append(ch)
      self.lastAuto = false
      return { old = pd.word .. ".", new = pd.restored .. "." }
    end
  end

  -- End of a word: lowercase words, emails and web addresses, lone "i", "THe".
  if not R.isWordChar(ch) then
    self.lastAuto, self.suppress = false, false
    local action = self:finishWord(ch)
    self:append(ch)
    return action
  end

  self.lastAuto = false
  local upper = R.upperOf(ch)
  -- Mid-word (after a letter or digit) it's never a sentence start: skip the checks.
  local last = self.buffer:sub(-1)
  local midWord = last:match("[%w_]") ~= nil
  if not midWord and last:byte() and last:byte() >= 0x80 then   -- é, ł: check the whole letter
    local i = utf8.offset(self.buffer, -1)
    midWord = i ~= nil and R.isWordChar(self.buffer:sub(i))
  end
  if not upper then
    self.suppress = false   -- a digit or other non-letter: the undone capital is behind us
  elseif self.suppress then
    self.suppress = false
  elseif midWord then
    -- nothing to do
  elseif R.shouldCapitalize(self.buffer, { abbreviations = self.opts.abbreviations,
                                                     listItems = self.opts.listItems,
                                                     inCode = self:inCode() }) then
    self.pending = { typed = ch, cap = upper, text = upper }
    self.lastAuto = true
    self:append(upper)
    return { upper = upper }
  elseif not self:inCode() then
    local abbr = R.afterSentenceAbbreviation(self.buffer, self.opts.sentenceEndingAbbreviations)
    if abbr then self.candidate = { text = "", abbr = abbr } end
  end

  if self.pending then self.pending.text = self.pending.text .. ch end
  if self.candidate then self.candidate.text = self.candidate.text .. ch end
  self:append(ch)
  return nil
end

--- Delete (backspace) was pressed.
--- Remove the last letter of s, with any accents on it (one press of Delete).
local function dropLetter(s)
  local cut = #s + 1
  repeat
    cut = utf8.offset(s, -1, cut)
    if not cut then return "", "" end
  until not R.isCombining(utf8.codepoint(s, cut)) or cut == 1
  return s:sub(1, cut - 1), s:sub(cut)
end

function E:delete()
  -- With text selected, Delete removes the selection; the text before it stays the same.
  if self.selection > 0 then
    self.selection, self.lastAuto, self.pending, self.candidate, self.pendingDot = 0, false, nil, nil, nil
    return
  end
  if self.lastAuto then self.suppress = true end
  self.lastAuto, self.pendingDot = false, nil
  for _, field in ipairs({ "pending", "candidate" }) do
    local w = self[field]
    if w then
      w.text = dropLetter(w.text)
      if w.text == "" and field == "pending" then self.pending = nil end
    end
  end
  if self.buffer and #self.buffer > 1 then
    local rest, gone = dropLetter(self.buffer)
    self.buffer = rest
    if gone == "`" then self.ticks = 1 - self.ticks end
    -- Deleting a line break joins two lines: ask the app again rather than guess.
    -- So does an emoji: Delete removes a whole flag or 👩‍💻 sequence, we only know one piece.
    local cp = gone ~= "" and utf8.codepoint(gone) or 0
    local emoji = cp >= 0x1F000 or cp == 0x200D or cp == 0xFE0F or (cp >= 0x2600 and cp <= 0x27BF)
    if gone == "\n" or emoji or self.buffer == "" then self.buffer = nil end
  else
    self.buffer = nil
  end
end

--- Return or Tab: finish the word, then forget the cursor position (the app may have sent
--- a message, picked an autocomplete item or moved focus). Returns a rewrite action or nil.
function E:lineKey(ch)
  local action
  if self.buffer and not self.off then action = self:finishWord(ch) end
  self:reset()
  return action
end

return E
