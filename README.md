# UILibrary

A Roblox UI library. Right now it makes one thing: a dark window with a
sidebar of pages, sized for phones in landscape.

## Load it

```lua
local UILib = loadstring(game:HttpGet("https://raw.githubusercontent.com/JustClips/lib/main/loader.lua"))()
```

## Make a window

```lua
local Window = UILib:CreateWindow({
	Title = "Black Box",      -- window name, top left
	DefaultPage = "Home",     -- optional
})

local Main = Window:AddSection({ Name = "Main", Order = 1 })
Main:AddPage({ Name = "Home", Icon = "home", Order = 1 })
Main:AddPage({ Name = "Play", Icon = "play", Order = 2 })
```

Or all at once:

```lua
local Window = UILib:CreateWindow({
	Title = "Black Box",
	Pages = {
		{ Section = "Main", Name = "Home", Icon = "home" },
		{ Section = "Main", Name = "Play", Icon = "play" },
		{ Section = "Other", Name = "Settings", Icon = "settings" },
	},
})
```

See `example.lua` for a full example.

## API

| Call | What it does |
| --- | --- |
| `UILib:CreateWindow({ Title, Footer, DefaultPage, Width, Height, Scale, Pages, OnClose, MobileButton, PageHeader })` | Opens a window with a header bar (title, search, X) and a bottom bar (`Footer` text). The X closes it for good |
| `Window:SetFooter(text)` | Changes the bottom bar text |
| `Window:SetScale(scale)` | Makes the whole window bigger or smaller. Default is `Theme.Scale` (1.2). On small screens (phones) the window shrinks automatically so it always fits |
| `Window:SetVisible(on)`, `Window:ToggleVisible()` | Hides or shows the window without closing it. `Window.Hidden` tells you the state |
| Phone and tablet | On touch devices a round button appears on the left; tap it to hide or show the window, drag it to move it. `MobileButton = true` forces it on, `false` turns it off. Sliders and the colour picker stop the page from scrolling while you drag them |
| Search (magnifier, top right) | Tap the magnifier next to – and X: a search field slides open over the header (the page name fades out meanwhile). Type to find pages, boxes and controls as you go. Tap a result (or press Enter for the first) to open that page, scroll to the box and flash it. Tap outside or press Esc to close it; it folds back into the magnifier. `Window.Search:Find(text)` returns the matches |
| Moving the window | Drag the header or bottom bar with mouse or finger. It follows smoothly and stays on screen |
| `Window:Minimize()`, `Window:Restore()`, `Window:ToggleMinimize()` | The – next to the X hides the window and shows a short wide bar at the top centre with the title; tap the bar to bring it back, drag it to move it. `Window.Minimized` tells you the state |
| Long names | When a control's name is cut off with …, hovering it scrolls the name in a nonstop loop like a ticker (on touch devices it loops on its own). Speed, gap and pause live in `Theme.Motion` |
| `Window:OnClose(fn)` | Runs `fn` when the window closes; stop your loops here |
| `Window:SetTitle(text)` | Renames the window |
| `Window:AddSection(name)` or `Window:AddSection({ Name, Order })` | Adds a section label, or returns the existing one with that name. With only one section its label is hidden; with several, sections are split by a thin line. `SectionLabels = true` / `false` in `CreateWindow` always shows / always hides them |
| `Section:AddPage({ Name, Icon, Order, Description, Title })` | Adds a page to a section |
| Page title | The selected page's name shows in the top bar, with its `Description` in grey after it (optional), and the page itself starts straight with its boxes. `page:SetTitle(text)` / `page:SetDescription(text)` change them. `Title = "Other text"` shows different text. `PageHeader = "Content"` in `CreateWindow` puts the old title block back at the top of each page; `PageTitles = false` hides page names everywhere |
| `Window:AddPage({ Name, Icon, Section, Order })` | Adds a page, making the section if needed |
| `Window:SelectPage(name)` | Shows a page. Pages added later won't take over the selection |
| `Window:GetPage(name)` | Returns a page |
| `Page:AddGroup(name)` or `Page:AddGroup({ Name, Side, Minimized, SaveKey })` | Adds a box with a header (name, ^ to collapse) and a thin line under it. Tap the header to fold or unfold it; `group:SetCollapsed(true)` / `group:Toggle()` from code, `Minimized = true` (or `Collapsed = true`) to start folded. Whether each box is folded is remembered by Auto Save and stored in saved configs, so it comes back the way you left it (the key is `"Page.Box"`, or `SaveKey` if you set one). `Side` is `"Left"` or `"Right"`; leave it out to use the column with fewer boxes. Put your UI in `group.Body`; the box grows to fit it |
| `Group:AddLabel("text")` or `Group:AddLabel({ Text, Color, Align, RichText })` | Plain text in a box. Long text wraps onto more lines. `Color` is a `Color3`, `"Muted"` (grey) or `"Accent"`; `Align` is `"Left"`, `"Center"` or `"Right"`; `RichText = true` allows `<b>` and other tags. `label:SetText(text)` / `label:SetColor(color)` change it later |
| `Group:AddSlider({ Name, Min, Max, Default, Step, Suffix, Callback })` | Adds a one-row slider: name on the left, bar on the right. `slider:Set(value)` and `slider:Get()` read and change it; `Callback(value)` runs when the value changes |
| `Group:AddToggle({ Name, Default, Callback })` | Adds an iPhone-style switch. `toggle:Set(true)` and `toggle:Get()`; `Callback(on)` runs when it changes |
| `Group:AddButton({ Name, Icon, Callback })` | Adds a row with a small rounded square on the right. Tapping the row runs `Callback()` with a press animation. `Icon` is any Lucide name (default `pointer`) |
| `Group:AddDropdown({ Name, Options, Default, Multi, Search, Callback })` | Adds a dropdown that opens a list under the row. The list has a search box at the top that filters options as you type (shows "No results" when nothing matches, clears when the list closes); `Search = false` hides it. With `Multi = true` you can tick several and `Default`/values are tables; when every option is ticked the row shows **All**. `dropdown:Set(v)`, `:Get()`, `:SetOptions(list)`, `:Filter(text)`, `:Open()`, `:Close()` |
| `Group:AddSliderToggle({ Name, Min, Max, Default, Step, Suffix, Enabled, Callback })` | Slider and switch on one line. `Callback(value, enabled)` runs when either changes. `:SetEnabled(on)` |
| `Group:AddDropdownToggle({ Name, Options, Default, Multi, Enabled, Callback })` | Dropdown and switch on one line. `Callback(choice, enabled)` runs when either changes. `:SetEnabled(on)` |
| `Group:AddDropdownButton({ Name, Options, Default, Icon, Callback })` | Dropdown and button on one line. Picking only selects; tapping the button runs `Callback(choice)` |
| `Group:AddMultiDropdown({ Name, Options, Default, Callback })` | Dropdown where each option has a checkbox; tick as many as you want and the list stays open. `Default` and `Callback(list)` use tables |
| `Group:AddMultiDropdownToggle({ Name, Options, Default, Enabled, Callback })` | Multi-select dropdown and switch on one line. `Callback(list, enabled)` |
| `Group:AddInput({ Name, Default, Placeholder, Numeric, Live, ClearOnFocus, Callback })` (also `AddTextBox`) | Text box on the right. `Callback(text)` runs when you finish typing and the text changed; `Live = true` runs it on every change; `Numeric = true` only allows numbers and gives a number. `:Set(v)`, `:Get()` |
| `Group:AddColorPicker({ Name, Default, Callback })` | Colour swatch on the right; tap the row to open a saturation square, hue bar and hex box under it. `Callback(color)` gets a Color3. `:Set(color)`, `:Get()`, `:Open()`, `:Close()` |
| `Window:Destroy()` | Same as the X: runs OnClose, clears every callback and value, disconnects input, deletes the UI. `Window.Destroyed` turns true |
| `UILib:Notify({ Title, Text, Duration, Type })` or `UILib:Notify(title, text, duration)` | Shows a notification in the top right. `Type` is `"Success"` (green), `"Warning"` (amber), `"Error"` (red) or `"Info"` (blue): adds a matching icon and line colour; without it the line is coral. It slides in, a line at the bottom drains until it slides out (hovering pauses it), and tapping it closes it early. Up to 5 stack. Returns a handle with `:Close()` |
| `UILib:Destroy()` | Destroys every window this UILib made and clears notifications |

## Settings page and configs

Every window gets a **Settings** page at the bottom of the sidebar:

- **CONFIGS:** type a **Name** and **Save**. Pick one in **Configs**, then **Load**, **Delete** or **Refresh**. **Autoload selected** loads that config automatically about 1 second after the script starts.
- **INTERFACE:** **UI Scale** slider (applied when you let go), **Animations** on/off (remembered; also off when Roblox's Reduced Motion setting is on), and **Unload UI** (press twice within 3 seconds).
- **First launch:** the script's current settings are saved as a config called **default**, and **Autoload** is switched on for it. While Auto Save is on, **default** is updated whenever something changes, so the next launch starts where you left off. Your own configs are never overwritten. Turning Autoload off is remembered.
- **Auto Save** (on by default): every control created with a `SaveKey` is saved about a second after it changes and restored the next time the script runs, with its callback fired. Turning it off is remembered too. Files: `autosave.json` and `settings.json` in the config folder.

Adding a page whose name already exists returns that page instead of erroring, so `AddPage({ Name = "Settings" })` gives you the built-in Settings page to add your own boxes to.

Every toggle, slider, dropdown, multi-select, color picker, text input and combined row is saved. Loading sets each one back and runs its callback. Buttons aren't saved.

| Option / call | What it does |
| --- | --- |
| `Flag = "aimbot_enabled"` on any control | The key it's saved under. Default is `Page.Box.Name` |
| `SaveKey = "aimbot_enabled"` on any control | Auto Save remembers this control between runs (and it's also its config key) |
| `NoConfig = true` on a control or box | Leave it out of configs |
| `SettingsPage = false` | Don't add the Settings page |
| `SettingsName` | Rename the Settings page |
| `ConfigFolder` | Where configs go (default `UILib/configs/<Title>`) |
| `Autoload = false`, `AutoloadDelay` | Turn off or delay the autoload |
| `Window:SaveConfig(name)`, `Window:LoadConfig(name)` | Same as the buttons, from code |
| `Window.Config:List()`, `:Delete(name)`, `:GetAutoload()`, `:SetAutoload(name)` | Manage configs from code |

Configs are JSON files, so they need an executor with `writefile`, `readfile` and `listfiles`. The page's own controls aren't saved in configs. Don't name one of your pages "Settings" unless you rename the built-in one.

## Key system

Same logic as the old UiLib, with the original card colours. While locked, only the
key card shows (KEY SYSTEM, key box, status line, **Get Key** and **Unlock**);
drag it by the card to move it. A valid key expands it into the full UI. `CreateWindow` waits until the key is accepted, so code
after it only runs once unlocked (`WaitForKey = false` turns that off).

```lua
-- your own fixed key
local Window = UILib:CreateWindow({ Title = "Black Box", KeySystem = true, Key = "my-key" })

-- Monolith keys (MONO- keys from the site, free or Premium)
local Window = UILib:CreateWindow({
	Title = "Black Box",
	KeySystem = true,
})
```

| Option | What it does |
| --- | --- |
| `KeySystem = true` | Turns the key screen on |
| `Key` | A fixed key checked locally. Leave it out to check keys with the Monolith API |
| `ApiUrl` | Monolith site address (default in `Key/Backend.lua`, `Backend.BASE_URL`). Verify, Get Key and Premium links all follow it |
| `KeyVerifyUrl` | Override just the verify endpoint (default `ApiUrl .. "/api/v1/verify"`) |
| `GetKeyLink` | Ignored. Get Key always copies the Monolith Discord invite (`Backend.DISCORD_INVITE` in `Key/Backend.lua`), whatever a script sets |
| `OnGetKey(link)` | Your own Get Key action; return `true` to skip the copy |
| `DeveloperKey` | A key that always works |
| `KeyFolder`, `KeyStorageTag` | Where the accepted key is saved (default `UILib/monolith_key.json`, or `UILib/key.json` for a fixed key) |
| `GetKeyText`, `SubmitKeyText` | Button labels |
| `Expire` | Text for the expiry when the server gives no time (default `never`) |
| `WaitForKey = false` | Don't pause `CreateWindow` until unlocked |

- **Server check:** `POST /api/v1/verify` (or `GET` with the same fields as a query when the executor has no `request`) with the key, Roblox id and name, place id, game (universe) id, executor name and HWID. The answer's `valid`, `code` (`ok`, `invalid_key`, `expired`, `banned`, `missing_key`), `message`, `tier` and `expiresIn` drive the card.
- **Error messages:** the site's own message for invalid, expired and banned keys (banned ones add your ban reason; banned devices too), plus rate limits and HTTP errors.
- **No key needed:** when the site's Key system is set to "no key", the first run without a saved key is let straight in and the card never shows.
- **Saved key:** the accepted key is saved and checked again on the next run, so players don't retype it.
- **For your script:** the key is published to `getgenv()`, `_G` and `shared` as `MonolithKey` and `Monolith` (`{ key, premium, tier, expiresIn, keyless, getKey() }`), and as `UILib.Key` / `UILib.GetKey()`. `UnknownHubKey` is still set as an alias for old scripts.
- **Expiry:** the API's `expiresIn` (free keys and Premium with an end date) makes the bottom bar count down, and the window locks again when it runs out.
- `Window.KeyVerified` tells you whether it's unlocked.

**Order:** sections sort by their `Order`, and pages sort by `Order` inside
their section. Leave it out and they appear in the order you add them.

**Icons:** any [Lucide](https://lucide.dev) name, e.g. `"home"`,
`"settings"`, `"shopping-bag"`. Full list:
https://github.com/latte-soft/lucide-roblox/blob/master/md/icon-index.md
You can also pass `"rbxassetid://123"`.

## Files

```
loader.lua               downloads the modules in parallel and returns UILib
example.lua              example window
UILib/
  init.lua               UILib:CreateWindow
  Theme.lua              colors, sizes, fonts (every number the layout uses)
  Icons.lua              Lucide icons by name
  Motion.lua             all state changes go through here (tweens, set Motion.Enabled = false to turn off)
  Util/Create.lua        instance helpers with per-class defaults
  Util/Files.lua         file helpers (JSON, list, delete) for configs
  Util/Parts.lua         shared switch and button square, and the extra control on combined rows
  Components/
    Window.lua           the black box, creates pages and handles selection
    Sidebar.lua          title, sections by name and order
    Section.lua          section label, page ordering
    PageButton.lua       icon + name row, selected highlight
    Page.lua             content area for one page, two columns
    Notifications.lua    top-right notifications
    Search.lua           search box in the header and live results
    Config.lua           save/load/list/delete configs, autoload
    Settings.lua         built-in Settings page (configs, UI scale, unload)
    Group.lua            box with a collapsible header and line; Add<Element> methods come from UILib/Elements
  Elements/
    Slider.lua           slider with a fill and the value in the middle
    Toggle.lua           pill switch with a sliding knob
    Button.lua           row with a tappable rounded square
    Dropdown.lua         single or multi select list that opens under the row
    ColorPicker.lua      swatch with a saturation square, hue bar and hex input
    Input.lua            text box row, optional numbers-only
  Key/
    Backend.lua          key check against the server, saving, publishing, clipboard
    Gate.lua             key card (draggable), lock/unlock, expiry countdown
  Vendor/Lucide/         icon sheet data from lucide-roblox (MIT + ISC)
```

To add an element: create `UILib/Elements/Name.lua` with `Name.new(group, options, order)` and add it to the `Elements` table in `Group.lua`; `Group:AddName` then exists.

To add a module: create `UILib/Something.lua`, start it with
`local import = ...`, and load other modules with `import("Theme")`.

## Premium

Premium works with the Monolith key system. When a key is checked, the API returns `tier`; a `"premium"` tier turns Premium on. Saved keys are re-checked with the server on every launch.

```lua
local Window = UILib:CreateWindow({
	Title = "My Hub",
	KeySystem = true,
})

Group:AddToggle({ Name = "Auto Farm+", Premium = true, Callback = function(on) end })

if Window:IsPremium() then end
if UILib.IsPremium() then end
```

| What | Behaviour |
| --- | --- |
| Key screen | A **Buy Premium** button sits between **Get Key** and **Unlock** and copies the buy link |
| Sidebar | A **Get Premium** row with a crown sits at the bottom. Tapping it reopens the key screen so someone with a free key can enter a premium one (**Back** returns to the UI). For premium users it reads **Premium ✓** |
| `Premium = true` on any control | Without Premium the control is dimmed with a **PREMIUM** badge, its callback never runs and it is left out of configs. Tapping it copies the buy link and shows "Premium feature, link copied". It unlocks as soon as Premium turns on |
| `PremiumLink` | Buy link. Defaults to the Monolith buy page (`ApiUrl .. "/profile/purchase"`) when Monolith keys are used. `false` hides every premium prompt |
| `PremiumKeys = { ... }` | Extra keys that count as premium with a fixed `Key` (no server) |
| `IsPremium` | `true`/`false`, or `function(result) return ... end` to decide yourself |
| `OnBuyPremium = function(link) return true end` | Run your own buy action; return `true` to skip copying the link |
| `PremiumButton = false` | Hide the sidebar row |
| `Window:SetPremium(on)`, `Window:PromptPremium()` | Turn Premium on/off from code, or show the buy prompt |

## Rules

- Colours are the original dark grey palette with the coral accent (all in `Theme.Colors`). Text uses Gotham SSm. The window has 8px rounded corners; the selected page highlight slides between pages.
- Alignment: the first sidebar section label sits on the same line as the page title, and the first box on a page starts level with the second sidebar row.
- Locked Premium controls are dimmed with a PREMIUM badge on the right edge; the dim covers only the row, never an open dropdown or colour picker.
- No CanvasGroup.
- No metatables. Objects are plain tables; `Util/Object` copies a class's methods onto each new one.
- Animations go through `Motion.lua`. Speed and easing live in `Theme.Motion`.

## Sealixo local example

`sealixo/example.lua` runs the SeaHub (sealixo) UI library from a local file instead of a URL.

1. Copy `sealixouilib.lua` (or `sealixouilib (1).txt`) into your executor's `workspace` folder.
2. Run `sealixo/example.lua`.

On first run it copies the library to `workspace/sealixo/sealixouilib.lua` with `writefile` and loads it with `readfile` + `loadstring` every run after that. The example also stores a launch counter (`data.json`), a note (`notes.txt`) and an exported config (`config.json`) in the same folder.
