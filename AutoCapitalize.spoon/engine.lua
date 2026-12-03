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

local MAX = 24   -- characters of context we keep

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
end

function E:needsContext() return self.buffer == nil and not self.off end

--- Set the text before the cursor (START-prefixed at the start of a field), or nil to stay off.
function E:setContext(text)
  if text then self.buffer = text else self.buffer, self.off = "", true end
end

function E:append(s)
  self.buffer = self.buffer .. s
  if #self.buffer > MAX * 2 then
    local cut = utf8.offset(self.buffer, -MAX) or (#self.buffer - MAX + 1)
    self.buffer = self.buffer:sub(cut)
  end
end

--- A word ended with `delimiter`. Returns a rewrite action or nil.
function E:finishWord(delimiter)
  local word, before = R.lastWord(self.buffer)
  local auto = self.pending and self.pending.text == word and self.pending or nil
  self.pending = nil
  local fixed = R.wordEndFix(word, auto, delimiter, before, {
    lowercaseWords = self.opts.lowercaseWords, capitalizeI = self.opts.capitalizeI,
    fixDoubleCapitals = self.opts.fixDoubleCapitals, doubleCapsOK = self.opts.doubleCapsOK,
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

  -- "Example.com": the word before the dot was a domain or file name, not a sentence start.
  if self.pendingDot then
    local pd = self.pendingDot
    self.pendingDot = nil
    if R.isWordChar(ch) and self.buffer:sub(-(#pd.word + 1)) == pd.word .. "." then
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
  if upper and self.suppress then
    self.suppress = false
  elseif upper and R.shouldCapitalize(self.buffer, { abbreviations = self.opts.abbreviations,
                                                     listItems = self.opts.listItems }) then
    self.pending = { typed = ch, cap = upper, text = upper }
    self.lastAuto = true
    self:append(upper)
    return { upper = upper }
  end

  if self.pending then self.pending.text = self.pending.text .. ch end
  self:append(ch)
  return nil
end

--- Delete (backspace) was pressed.
function E:delete()
  if self.lastAuto then self.suppress = true end
  self.lastAuto, self.pendingDot = false, nil
  if self.pending then
    local n = utf8.offset(self.pending.text, -1)
    self.pending.text = self.pending.text:sub(1, (n or 1) - 1)
    if self.pending.text == "" then self.pending = nil end
  end
  if self.buffer and #self.buffer > 1 then
    local n = utf8.offset(self.buffer, -1) or #self.buffer
    self.buffer = self.buffer:sub(1, n - 1)
    if self.buffer == "" then self.buffer = nil end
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
