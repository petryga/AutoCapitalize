local R = require("rules")
local eq = test.eq

---------------------------------------------------------------------------
-- shouldCapitalize: the text before the cursor -> capital next?
-- "\n" at the start means "this is the start of the field or a line".

local capitalize = {
  -- start of a field or line
  { "\n", true }, { "\n  ", false }, { "hello\n", true }, { "\n(", true }, { '\n"', true },
  { "\n\t", false },                                  -- indented line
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
  -- "no." ends a sentence ("No. 5" is followed by a digit, so it never matters)
  { "I said no. ", true }, { "No. ", true }, { "a fig. ", true },
  -- initialisms ending a sentence
  { "in the U.S. ", false },
}

local stayLower = {
  { "", false }, { "word ", false }, { "num", false }, { "end.", false },   -- no space yet
  { "3.5 ", false }, { "example.com ", false }, { "v1.2 ", false },
  { "wait... ", false }, { "wait.. ", false },                               -- ellipsis
  { "e.g. ", false }, { "(e.g. ", false }, { "see i.e. ", false }, { "at 5 p.m. ", false },
  { "and etc. ", false }, { "Dr. ", false }, { "ask Prof. ", false },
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
eq("inCode flag", R.shouldCapitalize("end. ", { inCode = true }), false)
eq("inCode false overrides backticks", R.shouldCapitalize("x` end. ", { inCode = false }), true)
eq("custom abbreviation", R.shouldCapitalize("see Abb. ", { abbreviations = R.toSet({ "abb." }) }), false)

---------------------------------------------------------------------------
-- upperOf

local letters = {
  { "a", "A" }, { "z", "Z" }, { "é", "É" }, { "ü", "Ü" }, { "ñ", "Ñ" }, { "ø", "Ø" },
  { "ą", "Ą" }, { "ł", "Ł" }, { "ś", "Ś" }, { "ż", "Ż" }, { "ź", "Ź" }, { "ń", "Ń" },
  { "я", "Я" }, { "ё", "Ё" }, { "α", "Α" }, { "ω", "Ω" }, { "ÿ", "Ÿ" }, { "ά", "Ά" }, { "ώ", "Ώ" },
  { "ß", nil },
  { "A", nil }, { "1", nil }, { " ", nil }, { ".", nil }, { "÷", nil }, { "Ł", nil }, { "😀", nil },
}
for _, c in ipairs(letters) do eq("upperOf " .. c[1], R.upperOf(c[1]), c[2]) end

---------------------------------------------------------------------------
-- doubleCapsFix: a whole word, "THe" -> "The"

local doubleCaps = {
  { "THe", "The" }, { "WHen", "When" }, { "ANd", "And" }, { "ITalian", "Italian" },
  { "IDs", nil }, { "PCs", nil }, { "UIs", nil }, { "OSes", nil },     -- plurals
  { "DJing", nil }, { "MCed", nil }, { "GBps", nil }, { "MBps", nil },  -- 2-letter acronyms
  { "MHz", nil }, { "GHz", nil }, { "THz", nil },                       -- longer entries
  { "AAA", nil }, { "AAAs", nil }, { "IDEs", nil }, { "USA", nil },     -- 3+ capitals
  { "The", nil }, { "A", nil }, { "TH", nil }, { "iPhone", nil }, { "THE1", nil },
}
for _, c in ipairs(doubleCaps) do eq("doubleCaps " .. c[1], R.doubleCapsFix(c[1]), c[2]) end
eq("doubleCaps custom OK", R.doubleCapsFix("VRing", { "VR" }), nil)
for _, w in ipairs({ "OAuth", "XPath", "XQuery", "VMware", "OAuths" }) do eq("doubleCaps " .. w, R.doubleCapsFix(w), nil) end

---------------------------------------------------------------------------
-- wordEndFix: rewrite a word when it ends

local auto = function(typed) return { typed = typed, cap = R.upperOf(typed) } end

-- words that stay lowercase (we capitalized them, then saw the whole word)
eq("iphone -> iPhone", R.wordEndFix("Iphone", auto("i"), " ", "\n"), "iPhone")
eq("IPhone -> iPhone", R.wordEndFix("IPhone", auto("i"), " ", "\n"), "iPhone")
eq("ios -> iOS", R.wordEndFix("Ios", auto("i"), " ", "\n"), "iOS")
eq("ebay -> eBay", R.wordEndFix("Ebay", auto("e"), ",", "\n"), "eBay")
eq("npm restored", R.wordEndFix("Npm", auto("n"), " ", "\n"), "npm")
eq("THe after our capital kept", R.wordEndFix("THe", auto("t"), " ", "\n"), nil)
eq("THe typed by you fixed", R.wordEndFix("THe", nil, " ", "so "), "The")
eq("IPhone mid-sentence -> iPhone", R.wordEndFix("IPhone", nil, " ", "my "), "iPhone")
eq("EBay mid-sentence -> eBay", R.wordEndFix("EBay", nil, " ", "on "), "eBay")
eq("IOS all caps kept", R.wordEndFix("IOS", nil, " ", "Cisco "), nil)
eq("inCode flag wins", R.wordEndFix("THe", nil, " ", "so ", { inCode = true }), nil)
eq("inCode false wins", R.wordEndFix("THe", nil, " ", "`x ", { inCode = false }), "The")
eq("double caps off", R.wordEndFix("THe", nil, " ", "so ", { fixDoubleCapitals = false }), nil)
eq("double caps in code", R.wordEndFix("THe", nil, " ", "`x "), nil)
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
eq("(i) stays: a list marker", R.wordEndFix("i", nil, ")", "me ("), nil)
eq("(i think) still capitalized", R.wordEndFix("i", nil, " ", "me ("), "I")
eq("i at line start", R.wordEndFix("i", nil, " ", "\n"), "I")
eq("i.e. untouched", R.wordEndFix("i", nil, ".", "see "), nil)
eq("unknown before", R.wordEndFix("i", nil, " ", ""), nil)
eq("hi untouched", R.wordEndFix("hi", nil, " ", "say "), nil)
eq("i in inline code", R.wordEndFix("i", nil, " ", "for `"), nil)
eq("i in code after space", R.wordEndFix("i", nil, " ", "`for "), nil)
eq("capitalizeI off", R.wordEndFix("i", nil, " ", "so ", { capitalizeI = false }), nil)
eq("custom lowercase word", R.wordEndFix("Foo", auto("f"), " ", "\n", { lowercaseWords = R.toCaseMap({ "fOO" }) }), "fOO")
eq("i then Return", R.wordEndFix("i", nil, "\n", "ok "), "I")
eq("i then Tab", R.wordEndFix("i", nil, "\t", "ok "), "I")

---------------------------------------------------------------------------
-- helpers

eq("isWordChar a", R.isWordChar("a"), true)
eq("isWordChar 7", R.isWordChar("7"), true)
eq("isWordChar ł", R.isWordChar("ł"), true)
eq("isWordChar space", R.isWordChar(" "), false)
eq("isWordChar .", R.isWordChar("."), false)
eq("isWordChar ’", R.isWordChar("’"), false)
eq("isWordChar nbsp", R.isWordChar("\u{00A0}"), false)
eq("isWordChar _", R.isWordChar("_"), true)
eq("isWordChar “", R.isWordChar("“"), false)
eq("isWordChar —", R.isWordChar("—"), false)
eq("isWordChar …", R.isWordChar("…"), false)
eq("isWordChar 😀", R.isWordChar("😀"), false)
eq("isWordChar ж", R.isWordChar("ж"), true)

local w, b = R.lastWord("said “John")
eq("lastWord after curly quote", w, "John") eq("lastWord before", b, "said “")
w = R.lastWord("a—Bob") eq("lastWord after dash", w, "Bob")
w = R.lastWord("my_var") eq("lastWord with underscore", w, "my_var")
w = R.lastWord("end. ") eq("lastWord empty", w, "")
w = R.lastWord("Zażółć") eq("lastWord accents", w, "Zażółć")

eq("normalize CRLF", R.normalize("a\r\nb\rc"), "a\nb\nc")
eq("normalize nbsp", R.normalize("a\u{00A0}b"), "a b")
eq("normalize line separator", R.normalize("a\u{2028}b"), "a\nb")

eq("utf16Sub ascii", R.utf16Sub("hello", 1, 3), "el")
eq("utf16Sub emoji", R.utf16Sub("a😀bc", 3, 5), "bc")
eq("utf16Sub accents", R.utf16Sub("żółw", 1, 3), "ół")
eq("utf16Sub past end", R.utf16Sub("ab", 1, 10), "b")

---------------------------------------------------------------------------
-- Third review and interview safety
eq("upper dotless i", R.upperOf("ı"), "I")
eq("upper ơ", R.upperOf("ơ"), "Ơ")
eq("upper ạ", R.upperOf("ạ"), "Ạ")
eq("ạ is a word char", R.isWordChar("ạ"), true)
eq("deleteCount plain", R.deleteCount("abc"), 3)
eq("deleteCount: accent goes with its letter", R.deleteCount("e\u{0301}"), 1)
eq("lastWord", R.lastWord("hello wor"), "wor")
eq("lastWord accented", R.lastWord("x żółw"), "żółw")
eq("looksLikeCode =", R.looksLikeCode("let x = 1"), true)
eq("looksLikeCode ()", R.looksLikeCode("call f()"), true)
eq("looksLikeCode ->", R.looksLikeCode("a -> b"), true)
eq("looksLikeCode prose", R.looksLikeCode("so i think, yes"), false)
eq("looksLikeCode only current line", R.looksLikeCode("x = 1\nso i"), false)
eq("after etc.", R.afterSentenceAbbreviation("apples etc. ", R.sentenceEndingAbbreviations), "etc.")
eq("after e.g.", R.afterSentenceAbbreviation("see e.g. ", R.sentenceEndingAbbreviations), false)

---------------------------------------------------------------------------
-- Fourth review
local sc = function(b) return R.shouldCapitalize(b) end
eq("indented line: no capital", sc("\n    "), false)
eq("tab indent: no capital", sc("x\n\t"), false)
eq("plain new line: capital", sc("x\n"), true)
eq("after inc.", sc("Acme Inc. "), false)
eq("after ph.d.", sc("a Ph.D. "), false)
eq("for i stays", R.wordEndFix("i", nil, " ", "for "), nil)
eq("let i stays", R.wordEndFix("i", nil, " ", "so let "), nil)
eq("so i still I", R.wordEndFix("i", nil, " ", "so "), "I")

eq("isWordChar space", R.isWordChar(" "), false)
eq("isWordChar a", R.isWordChar("a"), true)
eq("isWordChar é", R.isWordChar("é"), true)
eq("isWordChar dot", R.isWordChar("."), false)

-- two-letter acronyms allow only common endings
eq("IDea fixed", R.doubleCapsFix("IDea"), "Idea")
eq("PReview fixed", R.doubleCapsFix("PReview"), "Preview")
eq("DJing kept", R.doubleCapsFix("DJing"), nil)
eq("QAed kept", R.doubleCapsFix("QAed"), nil)
eq("GBps kept", R.doubleCapsFix("GBps"), nil)
eq("PRs kept", R.doubleCapsFix("PRs"), nil)

eq("code: semicolon in prose", R.looksLikeCode("Done; i"), false)
eq("code: footnote", R.looksLikeCode("see [1] i"), false)
eq("code: indexing", R.looksLikeCode("use arr["), true)
eq("code: assignment", R.looksLikeCode("set x = "), true)
eq("code: arrow", R.looksLikeCode("a -> "), true)
eq("code: call", R.looksLikeCode("f() "), true)
eq("code: semicolon at end", R.looksLikeCode("x = 1;"), true)
eq("code: brace", R.looksLikeCode("if x {"), true)
eq("dialogue tag after ?", R.shouldCapitalize('"what?" '), false)
eq("quote then period", R.shouldCapitalize('said "hi." '), true)
eq("checkbox being filled", R.shouldCapitalize("\n- ["), false)

---------------------------------------------------------------------------
-- Tenth review
for _, b in ipairs({ "See you Fri. ", "Born Jan. ", "Smith et al. ", "Acme Corp. ", "Main St. and 5th Ave. ", "a.k.a. " }) do
  eq("no capital after " .. b, R.shouldCapitalize(b), false)
end
eq("called Al. still a sentence end", R.shouldCapitalize("I called Al. "), true)
eq("DOes fixed", R.doubleCapsFix("DOes"), "Does")
eq("THes fixed", R.doubleCapsFix("THes"), "Thes")
eq("OSes kept", R.doubleCapsFix("OSes"), nil)
eq("VMs kept", R.doubleCapsFix("VMs"), nil)
eq("i) list marker stays", R.wordEndFix("i", nil, ")", "\n"), nil)
eq("heading", R.shouldCapitalize("\n# "), true)
eq("subheading", R.shouldCapitalize("\n## "), true)
