-- Typing whole sentences through the engine, the way init.lua does with a real app.
local R = require("rules")
local Engine = require("engine")
local eq = test.eq

local function newEngine(opts)
  opts = opts or {}
  return Engine.new({
    abbreviations = R.toSet(R.defaultAbbreviations, true),
    lowercaseWords = R.toCaseMap(R.defaultLowercaseWords),
    doubleCapsOK = R.defaultDoubleCapsOK,
    capitalizeI = opts.capitalizeI, fixDoubleCapitals = opts.fixDoubleCapitals, listItems = opts.listItems,
  })
end

-- Remove the last n characters of s.
local function dropChars(s, n)
  for _ = 1, n do
    local i = utf8.offset(s, -1)
    s = s:sub(1, i - 1)
  end
  return s
end

--- Type `keys` into an empty box and return what the box shows.
--- In `keys`: "\n" is Return, "\t" is Tab, "\b" is Delete. Everything else is typed as is.
--- `context` is what the app reports before the cursor at the start ("\n" = empty box).
local function typeInto(keys, context, opts)
  local e = newEngine(opts)
  local box = ""
  local problems = {}

  local function apply(action, ch)
    if not action then box = box .. ch return end
    if action.upper then box = box .. action.upper return end
    -- a rewrite: the text it deletes must really be there
    if box:sub(-#action.old) ~= action.old then
      problems[#problems + 1] = "tried to replace " .. string.format("%q", action.old) .. " in " .. string.format("%q", box)
    end
    box = dropChars(box, utf8.len(action.old)) .. action.new .. ch
  end

  for _, c in utf8.codes(keys) do
    local ch = utf8.char(c)
    if ch == "\n" or ch == "\t" then
      apply(e:lineKey(ch), ch)
      -- after Return/Tab the Spoon reads the field again
      e:reset()
      e:setContext(R.START .. box)
    elseif ch == "\b" then
      e:delete()
      box = dropChars(box, 1)
      if e:needsContext() then e:setContext(R.START .. box) end
    else
      if e:needsContext() then e:setContext(context or R.START) end
      apply(e:char(ch), ch)
    end
  end
  return box, table.concat(problems, "; ")
end

local function typed(name, keys, want, context, opts)
  local got, problems = typeInto(keys, context, opts)
  eq(name, got, want)
  if problems ~= "" then eq(name .. " (rewrites)", problems, "") end
end

---------------------------------------------------------------------------
-- Sentences

typed("first letter", "hello", "Hello")
typed("after a period", "hello. world", "Hello. World")
typed("after ? and !", "really? yes! ok", "Really? Yes! Ok")
typed("new line", "one\ntwo", "One\nTwo")
typed("quotes", 'he said "hi." then', 'He said "hi." Then')
typed("brackets", "end. (then)", "End. (Then)")
typed("abbreviation", "see e.g. this", "See e.g. this")
typed("ellipsis", "wait... no", "Wait... no")
typed("I said no.", "i said no. then", "I said no. Then")
typed("list items", "list\n- one\n- two\n1) three", "List\n- One\n- Two\n1) Three")
typed("domain mid-sentence", "visit example.com now", "Visit example.com now")
typed("decimal", "it is 3.5 kg", "It is 3.5 kg")
typed("mid-sentence context", "world", "world", "hello ")
typed("after existing sentence", "world", "World", "Hello. ")

---------------------------------------------------------------------------
-- Words that start lowercase (the review's bug #1)

typed("iPhone typed correctly", "iPhone is great", "iPhone is great")
typed("iphone typed lowercase", "iphone is great", "iPhone is great")
typed("iPad, iOS", "ok. iPad and iOS. iOS rocks", "Ok. iPad and iOS. iOS rocks")
typed("iPhone then comma", "iPhone, nice", "iPhone, nice")
typed("npm", "npm install", "npm install")
typed("macOS", "macOS update", "macOS update")
typed("eBay at line start", "ok\nebay ", "Ok\neBay ")
typed("iPhone mid-sentence untouched", "my iPhone", "My iPhone")

---------------------------------------------------------------------------
-- "i"

typed("lone i", "so i think i'm right", "So I think I'm right")
typed("i curly apostrophe", "and i’m here", "And I’m here")
typed("i then Return", "ok i\nyes", "Ok I\nYes")
typed("i then Tab", "ok i\t", "Ok I\t")
typed("i at sentence start", "i am", "I am")
typed("i.e. untouched", "use i.e. this", "Use i.e. this")
typed("hi untouched", "hi there", "Hi there")
typed("capitalizeI off", "so i am", "So i am", nil, { capitalizeI = false })

---------------------------------------------------------------------------
-- Double capitals

typed("THe", "THe end", "The end")
typed("THe mid-sentence", "so THe end", "So The end")
typed("OSes", "two OSes here", "Two OSes here")
typed("UIs and IDs", "the UIs and IDs", "The UIs and IDs")
typed("DJing", "DJing is fun", "DJing is fun")
typed("GBps", "10 GBps fine", "10 GBps fine")
typed("AAA", "AAA ok", "AAA ok")
typed("THe at word end with dot", "end THe.", "End The.")
typed("fixDoubleCapitals off", "THe end", "THe end", nil, { fixDoubleCapitals = false })

---------------------------------------------------------------------------
-- Emails, web addresses, file names (also after curly quotes: the review's bug #3)

typed("email", "ok. john@x.com wrote", "Ok. john@x.com wrote")
typed("email after curly quote", "ok. “john@x.com” wrote", "Ok. “john@x.com” wrote")
typed("https", "ok. https://x.io", "Ok. https://x.io")
typed("www", "ok. www.x.io", "Ok. www.x.io")
typed("file name", "ok. readme.md here", "Ok. readme.md here")
typed("a real sentence end", "ok. note. then", "Ok. Note. Then")
typed("note: stays", "ok. note: yes", "Ok. Note: yes")

---------------------------------------------------------------------------
-- Undo a capital with Delete (and the review's suppress bug)

typed("delete our capital, retype", "end. t\bthen", "End. then")
typed("suppress lasts one letter", "end. t\bt x. now", "End. t x. Now")
typed("suppress ends at punctuation", "end. t\b, so. now", "End. , so. Now")

---------------------------------------------------------------------------
-- Inline code and accents

typed("inline code", "run `ls. foo` now", "Run `ls. foo` now")
typed("accented start", "żółw. ćma", "Żółw. Ćma")
typed("Cyrillic", "привет. мир", "Привет. Мир")

---------------------------------------------------------------------------
-- The second review's cases

typed("OAuth", "use OAuth here. ok", "Use OAuth here. Ok")
typed("XPath", "try XPath. done", "Try XPath. Done")
typed("IPhone mid-sentence", "my IPhone is new", "My iPhone is new")

-- inline code whose opening backtick is far back: the window used to lose it
typed("long inline code closed", "run `some_long_function_name_with_many_parts()`. then", "Run `some_long_function_name_with_many_parts()`. Then")
typed("long inline code still open", "run `some_long_function_name_with_many_parts(). then", "Run `some_long_function_name_with_many_parts(). then")
-- context from the app with an open backtick long before the cursor
typed("open backtick in context", "x. then", "x. then", "\nsee `" .. string.rep("a", 150) .. " ")
typed("closed backtick in context", "x. then", "x. Then", "\nsee `" .. string.rep("a", 150) .. "` ")
-- deleting a backtick reopens / closes code
typed("delete closing backtick", "a `b`\b. then", "A `b. then")
-- deleting a line break: the engine asks the app again
typed("delete line break", "one\n\b. two", "One. Two")

---------------------------------------------------------------------------
-- Third review

-- select text, then Delete: only the selection goes, the buffer stays right
do
  local e = newEngine()
  e:setContext("\nHello. ", 5)
  e:delete()
  eq("delete selection keeps buffer", e.buffer, "\nHello. ")
  local a = e:char("w")
  eq("after deleting a selection, still a sentence start", a and a.upper, "W")
end
typed("combining accent deleted with its letter", "tope\u{0301}\b\b. then", "Top. Then")
typed("etc. ends a sentence before a starter", "apples etc. then pears", "Apples etc. Then pears")
typed("etc. mid-sentence", "apples etc. and pears", "Apples etc. and pears")
typed("p.m. then thanks", "at 5 p.m. thanks ", "At 5 p.m. Thanks ")
typed("Vietnamese", "ừ. ơi", "Ừ. Ơi")

---------------------------------------------------------------------------
-- Code-like lines keep words as typed

typed("for (i, j) keeps i", "loop for (i, j) ok", "Loop for (i, j) ok")
typed("arr[i] keeps i", "use arr[i] now", "Use arr[i] now")
typed("(i) list marker keeps i", "see (i) ok", "See (i) ok")
typed("x = i keeps i", "set x = i now", "Set x = i now")
typed("THe on code line untouched", "a = THe ", "A = THe ")
typed("next line is prose again", "x = 1;\nso i ", "X = 1;\nSo I ")

typed("indented code line", "x\n    return y", "X\n    return y")
typed("for i in range", "loop: for i in range ", "Loop: for i in range ")

---------------------------------------------------------------------------
-- Fifth review
typed("U.S. then a common word", "in the U.S. we ", "In the U.S. we ")
typed("U.S. mid-sentence", "the U.S. economy is", "The U.S. economy is")
typed("undo a capital, then a digit ends it", "end. t\b5 ok. now", "End. 5 ok. Now")
typed("mid-word letters untouched", "hello. wORLD", "Hello. WORLD")

---------------------------------------------------------------------------
-- Seventh review
typed("code fence", "```\nhello. world\n```\nok. now", "```\nhello. world\n```\nOk. Now")
typed("code fence in context", "x. then", "x. then", "\nsee\n```\nfoo\n")
typed("p.m. if stays", "at 5 p.m. if that works ", "At 5 p.m. if that works ")
typed("p.m. thanks", "at 5 p.m. thanks ", "At 5 p.m. Thanks ")
typed("etc. if", "pens etc. if ", "Pens etc. If ")
typed("semicolon prose keeps i fix", "done; i will ", "Done; I will ")
typed("footnote keeps i fix", "see [1] i think ", "See [1] I think ")
typed("checkbox", "- [x] done", "- [x] Done")
typed("dialogue tag", '"what?" he said', '"What?" he said')

typed("p.m. next stays", "meet at 3 p.m. next tuesday ", "Meet at 3 p.m. next tuesday ")
-- a long code block: the opening fence is far back, but still seen
typed("long code block", "x. now", "x. now", "\n```\n" .. string.rep("code line here\n", 40))

typed("E.g. at a sentence start", "e.g. this", "E.g. this")
typed("Example.com still restored", "example.com is", "example.com is")
typed("roman list", "i) first", "i) First")
typed("heading", "# title", "# Title")
typed("delete an emoji: field read again", "ok 😀\b. then", "Ok . Then")
typed("letter list", "a) first\nb) second", "a) First\nb) Second")
