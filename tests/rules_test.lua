local R = require("rules")
local eq = test.eq

---------------------------------------------------------------------------
-- shouldCapitalize: the text before the cursor -> capital next?
-- "\n" at the start means "this is the start of the field or a line".

local capitalize = {
  -- start of a field or line
  { "\n", true }, { "\n  ", true }, { "hello\n", true }, { "\n(", true }, { '\n"', true },
  { "\n\t", true },                                  -- indented line
  -- sentence ends
  { "end. ", true }, { "end! ", true }, { "what? ", true }, { "end.  ", true }, { "?! ", true },
  { "end.\u{00A0}", true },                          -- non-breaking space (Chrome, Option+Space)
  -- quotes and brackets around the sentence end
  { 'said "hi." ', true }, { "said “hi.” ", true }, { "end.) ", true }, { "end.] ", true },
  { 'end. "', true }, { "end. (", true }, { "end. «", true }, { "end. “", true },
  -- list items at the start of a line
  { "\n- ", true }, { "\n* ", true }, { "\n+ ", true }, { "\n  - ", true }, { "\n• ", true },
  { "\n> ", true }, { "\n- [ ] ", true }, { "\n- [x] ", true }, { "\n1) ", true }, { "\n12. ", true },
  -- numbered sentence ends still work
  { "I have 3. ", true },
}

local stayLower = {
  { "", false }, { "word ", false }, { "num", false }, { "end.", false },   -- no space yet
  { "3.5 ", false }, { "example.com ", false }, { "v1.2 ", false },
  { "wait... ", false }, { "wait.. ", false },                               -- ellipsis
  { "e.g. ", false }, { "(e.g. ", false }, { "see i.e. ", false }, { "at 5 p.m. ", false },
  { "and etc. ", false }, { "Dr. ", false }, { "No. ", false }, { "ask Prof. ", false },
  { "Really?\t", false }, { "end.\t", false },                               -- Tab is not a space
  { "a - ", false }, { "\n-", false }, { "x * ", false },                    -- not list items
  { "use `foo. ", false }, { "run `a.b ", false },                           -- inside inline code
  { "end, ", false }, { "end; ", false }, { "end: ", false },
}

for _, c in ipairs(capitalize) do eq("capitalize after " .. string.format("%q", c[1]), R.shouldCapitalize(c[1]), c[2]) end
for _, c in ipairs(stayLower) do eq("lowercase after " .. string.format("%q", c[1]), R.shouldCapitalize(c[1]), c[2]) end

-- inline code that's closed again
eq("after closed inline code", R.shouldCapitalize("run `ls`. "), true)
-- list items can be switched off
eq("list items off", R.shouldCapitalize("\n- ", { listItems = false }), false)
-- custom abbreviation list
eq("custom abbreviation", R.shouldCapitalize("see Abb. ", { abbreviations = R.toSet({ "abb." }) }), false)

---------------------------------------------------------------------------
-- upperOf

local letters = {
  { "a", "A" }, { "z", "Z" }, { "é", "É" }, { "ü", "Ü" }, { "ñ", "Ñ" }, { "ø", "Ø" },
  { "ą", "Ą" }, { "ł", "Ł" }, { "ś", "Ś" }, { "ż", "Ż" }, { "ź", "Ź" }, { "ń", "Ń" },
  { "я", "Я" }, { "ё", "Ё" }, { "α", "Α" }, { "ω", "Ω" },
  { "A", nil }, { "1", nil }, { " ", nil }, { ".", nil }, { "÷", nil }, { "Ł", nil }, { "😀", nil },
}
for _, c in ipairs(letters) do eq("upperOf " .. c[1], R.upperOf(c[1]), c[2]) end

---------------------------------------------------------------------------
-- doubleCapsFix: "THe" -> "The"

local doubleCaps = {
  { "TH", "e", "h" }, { " WH", "e", "h" }, { "\nAN", "d", "n" }, { "IT", "a", "t" },
  { "ID", "s", nil }, { "PC", "s", nil }, { "TV", "s", nil },          -- plurals
  { "DJ", "i", nil }, { "MC", "e", nil }, { "GB", "p", nil }, { "MB", "p", nil },  -- DJing, MCed, GBps
  { "MH", "z", nil }, { "GH", "z", nil },                               -- MHz, GHz
  { "TH", "z", nil },                                                   -- THz (but "THe" is fixed)
  { "AA", "A", nil }, { "AAA", "s", nil }, { "AAA", "b", nil },        -- three capitals: an acronym
  { "USA", "s", nil }, { "A", "b", nil }, { "Th", "e", nil },
  { "x2TH", "e", nil },                                                 -- part of a longer token
  { "TH", "E", nil }, { "TH", "1", nil },                               -- not a lowercase letter
}
for _, c in ipairs(doubleCaps) do
  eq("doubleCaps " .. c[1] .. "+" .. c[2], R.doubleCapsFix(c[1], c[2]), c[3])
end

---------------------------------------------------------------------------
-- wordEndFix: rewrite a word when it ends

local auto = function(typed) return { typed = typed, cap = R.upperOf(typed) } end

-- words that stay lowercase (we capitalized them, then saw the whole word)
eq("iphone restored", R.wordEndFix("Iphone", auto("i"), " ", "\n"), "iphone")
eq("ios restored", R.wordEndFix("Ios", auto("i"), " ", "\n"), "ios")
eq("ebay restored", R.wordEndFix("Ebay", auto("e"), ",", "\n"), "ebay")
eq("npm restored", R.wordEndFix("Npm", auto("n"), " ", "\n"), "npm")
eq("ordinary word kept", R.wordEndFix("Hello", auto("h"), " ", "\n"), nil)
eq("not ours: kept", R.wordEndFix("Iphone", nil, " ", "\n"), nil)

-- emails and web addresses
eq("email restored", R.wordEndFix("John", auto("j"), "@", "\n"), "john")
eq("https restored", R.wordEndFix("Https", auto("h"), ":", "\n"), "https")
eq("http restored", R.wordEndFix("Http", auto("h"), ":", "\n"), "http")
eq("www restored", R.wordEndFix("Www", auto("w"), ".", "\n"), "www")
eq("note: kept", R.wordEndFix("Note", auto("n"), ":", "\n"), nil)
eq("https then space kept", R.wordEndFix("Https", auto("h"), " ", "\n"), nil)

-- lone "i"
eq("i then space", R.wordEndFix("i", nil, " ", "so "), "I")
eq("i'm", R.wordEndFix("i", nil, "'", "and "), "I")
eq("i’m curly", R.wordEndFix("i", nil, "’", "and "), "I")
eq("i, comma", R.wordEndFix("i", nil, ",", "you and "), "I")
eq("(i)", R.wordEndFix("i", nil, ")", "me ("), "I")
eq("i at line start", R.wordEndFix("i", nil, " ", "\n"), "I")
eq("i.e. untouched", R.wordEndFix("i", nil, ".", "see "), nil)
eq("unknown before", R.wordEndFix("i", nil, " ", ""), nil)
eq("hi untouched", R.wordEndFix("hi", nil, " ", "say "), nil)
eq("i in inline code", R.wordEndFix("i", nil, " ", "for `"), nil)
eq("i in code after space", R.wordEndFix("i", nil, " ", "`for "), nil)
eq("capitalizeI off", R.wordEndFix("i", nil, " ", "so ", { capitalizeI = false }), nil)
eq("custom lowercase word", R.wordEndFix("Foo", auto("f"), " ", "\n", { lowercaseWords = R.toSet({ "fOO" }, true) }), "foo")

---------------------------------------------------------------------------
-- helpers

eq("isWordChar a", R.isWordChar("a"), true)
eq("isWordChar 7", R.isWordChar("7"), true)
eq("isWordChar ł", R.isWordChar("ł"), true)
eq("isWordChar space", R.isWordChar(" "), false)
eq("isWordChar .", R.isWordChar("."), false)
eq("isWordChar ’", R.isWordChar("’"), false)
eq("isWordChar nbsp", R.isWordChar("\u{00A0}"), false)

eq("normalize CRLF", R.normalize("a\r\nb\rc"), "a\nb\nc")
eq("normalize nbsp", R.normalize("a\u{00A0}b"), "a b")
eq("normalize line separator", R.normalize("a\u{2028}b"), "a\nb")

eq("utf16Sub ascii", R.utf16Sub("hello", 1, 3), "el")
eq("utf16Sub emoji", R.utf16Sub("a😀bc", 3, 5), "bc")
eq("utf16Sub accents", R.utf16Sub("żółw", 1, 3), "ół")
eq("utf16Sub past end", R.utf16Sub("ab", 1, 10), "b")
