# AutoCapitalize

Capitalizes the first letter of every sentence as you type, the way your phone does, in the Mac apps and websites where macOS doesn't.

```
you type:   hello world. this works in slack too! and in notes
you get:    Hello world. This works in slack too! And in notes
```

macOS capitalizes sentences in its own apps (Mail, Notes, Messages) but not in Slack, Zoom, Notion or most web pages in Chrome and Firefox. AutoCapitalize fills that gap, only in the places you list: out of the box, Slack, Zoom, Notion, LinkedIn, Google Meet, Wellfound, Work at a Startup and job application forms. Everywhere else it does nothing, so it can't get in the way in a terminal, a code editor or a coding test.

It's a free [Hammerspoon](https://www.hammerspoon.org) Spoon. It runs on your Mac and never sends anything anywhere.

## What it does

| You type | You get |
|---|---|
| `hello` (in an empty chat box) | `Hello` |
| `done. next` / `really? yes` / `wow! ok` | `done. Next` / `really? Yes` / `wow! Ok` |
| a new line | the first letter is a capital |
| `said "hi." then` / `end. (then` | `said "hi." Then` / `end. (Then` |
| `- item` / `1) item` / `- [ ] task` / `# title` | `- Item` / `1) Item` / `- [ ] Task` / `# Title` |
| `so i think i'm right` | `so I think I'm right` |
| `THe end` | `The end` |
| `pens, paper, etc. then` / `at 5 p.m. thanks` | `etc. Then` / `p.m. Thanks`: a word that usually starts a sentence (after a.m., p.m., U.S. and U.K. only a few: thanks, please, however, also, see, next) |
| `ł`, `é`, `ü`, `я`, `ω` at a sentence start | `Ł`, `É`, `Ü`, `Я`, `Ω` |

And what it leaves alone:

| You type | It stays |
|---|---|
| `e.g. this` / `etc. and` / `the U.S. economy` / `Acme Inc. and` / `Dr. smith` / `Fri. at 5` / `Smith et al. found` | lowercase after abbreviations (titles, days, months, citations, addresses) |
| `a) first` / `i) first` | the list marker stays lowercase; the item gets a capital |
| `wait... what` | lowercase after an ellipsis |
| `3.5 apples` / `example.com` / `v1.2` | no space after the dot: not a sentence end |
| `end. iPhone` / `end. iphone` / `end. ebay` / `end. npm` | `iPhone` / `iPhone` / `eBay` / `npm`: written as they should be |
| `end. john@gmail.com` / `end. https://…` / `end. www.…` | email and web addresses |
| `end. readme.md` / `end. example.com` | file names and domains |
| `` `foo. bar` `` / a ```` ``` ```` fenced block | anything inside inline code or a code block |
| `"what?" he said` | lowercase after a question or exclamation in quotes |
| `at 5 p.m. if that works` | lowercase: not a sentence start |
| `arr[i]`, `for (i, j)`, `x = i`, `f()`, `(i)` | on a line that looks like code, words stay as typed (a semicolon in prose or `see [1]` doesn't count) |
| `IDs`, `OSes`, `DJing`, `MCed`, `GBps`, `MHz`, `AAA`, `OAuth`, `XPath` | real acronyms and names, not typos |

### Undo a capital

If it capitalizes something you didn't want, press **Delete** right after it and type the letter again. It stays lowercase.

### Where it works

By default, only in:

- **Apps:** Slack, Zoom, Notion (`onlyApps`).
- **Websites, in any browser:** LinkedIn, Google Meet, Wellfound, Work at a Startup, Notion, and application forms on Greenhouse, Lever, Ashby and Workable (`onlySites`). It goes by the page's address, so `linkedin.com` covers every LinkedIn page and `www.linkedin.com`. If a browser won't share the address, it goes by the window title (`onlyTitles`).

Add your own in [Settings](#settings), or from the menu bar. To remove one of the built-in sites, take it out of `onlySites` in your config (the menu only removes sites you added there). To have it work everywhere instead, set `everywhere = true`. Then it works in every app except the ones below.

### Where it stays off

In the places you list, it still leaves these alone. With `everywhere = true`, it also skips these apps and sites:

- **Terminals, code editors and IDEs:** Terminal, iTerm2, Warp, Ghostty, kitty, Alacritty, WezTerm, VS Code, Cursor, Windsurf, Zed, Xcode, all JetBrains IDEs, Sublime Text, Nova, BBEdit and more.
- **API and database tools:** Postman, Insomnia, Bruno, Paw/RapidAPI, TablePlus, DBeaver, Sequel Ace, Postico, MongoDB Compass, Beekeeper Studio, pgAdmin, RedisInsight and more.
- **Code editors inside web pages and apps** (Monaco, CodeMirror, Ace, xterm): the GitHub web editor, the DevTools console, CodePen, terminals in the browser. Obsidian is the exception: its note editor is built on CodeMirror, so it stays on there (see `proseApps`).
- **Indented lines:** a line that starts with spaces or a tab is most likely code, so its first letter stays as typed.
- **Websites where capitals get in the way:** Google Docs, Sheets and Slides (Docs has its own setting), Colab, Jupyter, vscode.dev, github.dev, CodeSandbox, Replit, LeetCode, HackerRank, CoderPad, CodeSignal, NeetCode, Codewars, Exercism. Titles are checked only in browsers, so a Slack channel called "leetcode" isn't affected.
- **Web pages that aren't text boxes:** keys typed on a page (Gmail and YouTube shortcuts, Vimium) are left alone.
- **Coding tests, interview tools and whiteboards:** Codility, HackerEarth, Coderbyte, TestDome, Karat, Woven, CodeInterview, StrataScratch, DataLemur, interviewing.io, HireVue, Excalidraw, Miro, FigJam, draw.io.
- **Single-line fields:** the browser address bar, Google search, search boxes, email and username fields. Only multi-line boxes (chats, notes, email bodies) are capitalized.
- **Password fields:** macOS hides them from every app.
- **Chinese, Japanese, Korean and other input methods.**

### Turning it off for a while

For an interview, a coding test or a screen share, choose **Turn off for 1 hour** or **Turn off for today** in the **Aa** menu, or bind the `pause` hotkey (below). It turns itself back on afterwards (at midnight for "today"), even if Hammerspoon restarts in between.

Before it deletes a word to fix it, it checks with the app that the word is really there, so a fix can't remove the wrong text. On lines that look like code (`arr[i]`, `for i in`, `x = i`) words stay as typed.

The full list is in [`AutoCapitalize.spoon/init.lua`](AutoCapitalize.spoon/init.lua), and you can add to it (see [Settings](#settings)).

## Privacy

AutoCapitalize needs Accessibility permission, which lets it see what you type. Here's exactly what it does with that:

- **It only watches the keyboard while an app it works in is in front.** In every other app (with the default list, everything except Slack, Zoom, Notion and your browsers) it doesn't see your keys at all.
- **It keeps only the last 24–48 characters** before the cursor, in memory, so it can tell where a sentence starts. It forgets them when you click, switch apps, press Return or use a shortcut.
- **Nothing is saved or sent anywhere.** No files, no network access. If you turn on debug logging, the Hammerspoon console shows the words it corrects; it's off by default.
- **Password fields are hidden from it by macOS**, as they are from every app.
- **When it reads a field**, it asks for only the characters just before the cursor, never the whole text.
- It's about 1,500 lines of Lua in [`AutoCapitalize.spoon`](AutoCapitalize.spoon), so you can read all of it.

## Install

1. **Install Hammerspoon**, if you don't have it:
   ```bash
   brew install --cask hammerspoon
   ```
   (or download it from [hammerspoon.org](https://www.hammerspoon.org))

2. **Install the Spoon.** Download this repository and double-click `AutoCapitalize.spoon`. Hammerspoon copies it to `~/.hammerspoon/Spoons/`.

   Or with git, to get updates with `git pull`:
   ```bash
   git clone https://github.com/petryga/AutoCapitalize.git ~/AutoCapitalize
   mkdir -p ~/.hammerspoon/Spoons
   ln -s ~/AutoCapitalize/AutoCapitalize.spoon ~/.hammerspoon/Spoons/AutoCapitalize.spoon
   ```

3. **Turn it on.** Add this to `~/.hammerspoon/init.lua`:
   ```lua
   hs.loadSpoon("AutoCapitalize")
   spoon.AutoCapitalize:bindHotkeys({
     toggle = { { "ctrl", "alt", "cmd" }, "c" },   -- on / off
     pause  = { { "ctrl", "alt", "cmd" }, "p" },   -- off for 1 hour (on again if it's off)
   })
   spoon.AutoCapitalize:start()
   ```

4. **Give Hammerspoon Accessibility permission:** System Settings → Privacy & Security → Accessibility → turn on Hammerspoon. Then choose **Reload Config** from the Hammerspoon menu.

To start it when you log in, turn on "Launch Hammerspoon at login" in Hammerspoon's preferences.

## Using it

- **Ctrl+Alt+Cmd+C** turns it on and off (if you bound the hotkey as above). The choice is remembered when Hammerspoon restarts. While it's off, it doesn't watch the keyboard at all.
- The **Aa** item in the menu bar shows whether it's on (`Aa`) or off (`aa`). From there you can also **Turn off for 1 hour**, **Turn off for today**, and **Turn on in <app>** or **Turn off in <app>** for the app you're in. In a browser it also offers **Turn on for <site>** for the page you're on (a company's careers page, say). These choices are remembered.

## Settings

Change settings between `hs.loadSpoon` and `:start()`:

```lua
hs.loadSpoon("AutoCapitalize")
local ac = spoon.AutoCapitalize

-- Capitalize in more apps (bundle IDs) and on more websites (domain, or domain/path)
table.insert(ac.onlyApps, "com.hnc.Discord")
table.insert(ac.onlySites, "mail.google.com")

-- Or everywhere, except the apps and sites listed in init.lua
ac.everywhere = true

-- With everywhere = true: leave more apps alone (bundle IDs; "*" at the end matches a prefix)
table.insert(ac.excludedApps, "com.example.MyEditor")
table.insert(ac.excludedApps, "com.example.*")

-- Leave more browser tabs alone (a whole word or phrase in the window title, any case)
-- Titles are checked in Chromium browsers and in the apps listed in ac.browsers
table.insert(ac.excludedTitles, "Overleaf")

-- Words that start lowercase, written exactly like this at the start of a sentence
table.insert(ac.lowercaseWords, "iPadOS")

-- Abbreviations that don't end a sentence
table.insert(ac.abbreviations, "approx.")

-- Acronyms that start with two capitals then lowercase
table.insert(ac.doubleCapsOK, "VR")   -- two letters: allows VRs, VRing, VRed; longer: any ending

-- Apps where the code-editor check is skipped (their writing editor looks like code to it)
table.insert(ac.proseApps, "com.example.NotesApp")

-- Turn features off
ac.capitalizeI = false        -- "i" -> "I"
ac.fixDoubleCapitals = false  -- "THe" -> "The"
ac.listItems = false          -- "- item" -> "- Item"
ac.chromeAccessibility = false -- don't turn on Chrome's accessibility mode (no capitals in Chrome)

-- Words that start a sentence after "etc.", "a.m." or "p.m."
table.insert(ac.sentenceStarters, "anyway")
ac.showMenubar = false        -- the Aa menu bar item

ac:start()
```

To find an app's bundle ID:

```bash
osascript -e 'id of app "Postman"'
```

To see why it did or didn't capitalize something, turn on debug logging and open the Hammerspoon console:

```lua
spoon.AutoCapitalize.logger.setLogLevel("debug")
```

## How it works

- It watches key presses with a Hammerspoon event tap and keeps the last few characters you typed in memory (never more than about 50, never saved).
- When it doesn't know what's before the cursor, for example after a click, Return or switching apps, it asks the app through the macOS Accessibility API. It reads only the characters just before the cursor. It does this in the background right after the click, so typing doesn't wait.
- If an app is slow to answer (more than 0.1 s), your keys go through untouched, and it asks again once you pause typing. It never holds up your typing to wait for a slow app.
- To capitalize, it changes the key you pressed into its capital before the app sees it. To fix a whole word (`iphone`, `i'm`, `THe`), it checks with the app that the word is really there before the cursor, then deletes it and types the fixed version.
- Chrome and Electron apps (Slack, Discord, Notion) only show their text to other apps when asked, so it turns that on for them.

The code is split so most of it can be tested without a Mac:

- [`rules.lua`](AutoCapitalize.spoon/rules.lua): the text rules.
- [`engine.lua`](AutoCapitalize.spoon/engine.lua): what to do with each key. The tests type whole sentences through it and check the result.
- [`context.lua`](AutoCapitalize.spoon/context.lua): reading the field. Every Accessibility call goes through a small adapter, so the tests use a fake app with a fake clock, including slow and unresponsive ones.
- [`init.lua`](AutoCapitalize.spoon/init.lua): connects them to the keyboard, macOS Accessibility and the menu bar.

## Known limits

- **It only knows what you type.** Text added by dictation, autocorrect, paste or snippet tools isn't tracked. After these, it reads the field again before the next capital.
- **Some apps don't share their text.** In those apps it only capitalizes after a sentence end you typed, not at the very start of the box.
- **Chrome's accessibility mode** (needed to read Chrome pages) can make window-management tools like Rectangle animate Chrome windows a little slower.
- **Other words** that start lowercase need to be in `lowercaseWords`, or undone with Delete each time.
- **Only English abbreviations** are built in. Add your language's with `abbreviations`.

## Compared with other tools

Based on each tool's own documentation:

| | AutoCapitalize | TextExpander | Typinator |
|---|---|---|---|
| Price | Free | Subscription | One-time purchase |
| Capital after `. ` | ✓ | ✓ | ✓ |
| Capital after `?`, `!`, a new line, at the start of a box | ✓ | not documented | not documented |
| Abbreviations (`e.g.`) | ✓ | not documented | ✓ (exceptions list) |
| Fixes `THe` → `The` | ✓ | ✓ | not documented |
| Skips code editors, terminals, search boxes | ✓ | not documented | not documented |
| `i` → `I`, list items, lowercase words, emails, URLs | ✓ | not documented | not documented |

## Tests

```bash
brew install lua
lua tests/run.lua
```

Or with Hammerspoon's own Lua, which also runs a smoke test of `init.lua` against the real Hammerspoon APIs:

```bash
hs -c 'dofile("'"$PWD"'/tests/run.lua")'
```

## License

[MIT](LICENSE)
