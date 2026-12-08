# retro_console

A retro handheld game console for FiveM, powered by [TIC-80](https://tic80.com) (MIT) running in the NUI.

Players found **game companies**, make games together at **role-specific work terminals** (code / art & map / music), keep their work on **floppy disks** (items), publish to the project's **main**, **burn** it onto **cartridges** (items) and play on a **handheld** (item with a two-handed hold animation and a custom prop).

日本語: [README.ja.md](README.ja.md)

> **Status (v0.6.0)** — Qbox + ox_inventory: server logic is covered by automated checks (mock FiveM + real MariaDB) and the resource starts cleanly on a real server (DB migration verified). **In-game flows of the latest version (terminals, menus, floppies) are still being confirmed.** QBCore and ESX bridges are **experimental (untested)**. MySQL 8 is **untested** (MariaDB 12 only).

## Features

- **Ownership by company** — a company owns its projects, floppies' history, and cartridges. Nobody outside the company can open them.
- **Who may use the "making" side** — by default: *a member of a company* **and** *holding the configured job* (`Access`). Playing cartridges needs neither.
- Three terminals, one per role. Each role only gets its own TIC-80 screens (code editor / sprite+map editor / SFX+music editor), so merging cannot break other parts.
- Floppies (work files) are independent of projects; **push** to `main` is allowed only for the role the floppy is for (the boss for all); conflicts ask for confirmation; `main` keeps a history (boss can restore).
- Cartridges are burned from `main`; credits = people who pushed. Admins can disable/delete cartridges.
- Admin commands, audit log (console + DB), optional Discord webhook, exports/events.
- Framework auto-detection (`bridge/`), optional `ox_target`.

## Requirements

| | |
|---|---|
| Required | OneSync, [oxmysql](https://github.com/overextended/oxmysql), [ox_lib](https://github.com/overextended/ox_lib), [ox_inventory](https://github.com/overextended/ox_inventory) |
| Framework (auto-detected) | **Qbox (`qbx_core`)** — verified. `qb-core`, `es_extended` — experimental. None — *standalone* (no jobs; use the ACE `retro_console.use`) |
| Optional | `ox_target` (otherwise terminals use the **E** key) |
| Database | MariaDB (tested with 12.3). Tables are created automatically (prefix `retro_`). |

## Install

1. **Get the resource.** The patched TIC-80 (`web/tic80.js`, `web/tic80lua.wasm`) is part of it — nothing else to download. (To rebuild it: `tools/tic80/README.md`.)
2. **Put the folder** in `resources/` (any folder name works; `retro_console` is recommended).
3. **Items** — paste [`install/ox_inventory/items.lua`](install/ox_inventory/items.lua) (Japanese: `items.ja.lua`) into `ox_inventory/data/items.lua`, and copy `assets/icons/*.png` to `ox_inventory/web/images/`. If you rename items, also edit `Items` in `config.lua`.
4. **Job** (default mode) — create a job named like `Access.Jobs` in `config.lua` (default `softmaker`). Qbox example: [`install/jobs/qbox_jobs.lua`](install/jobs/qbox_jobs.lua); to let players take the job at the city hall, add one line to `employment.jobs` of `qbx_cityhall` ([`install/jobs/qbox_cityhall.lua`](install/jobs/qbox_cityhall.lua); it applies the job at grade 0). For other frameworks create the job the usual way. Or set `Access.Mode = 'company'` (no job needed) — or give players the ACE `retro_console.use`.
5. **server.cfg** — see [`install/server.cfg.example`](install/server.cfg.example): `ensure retro_console` after `oxmysql`, `ox_lib`, `ox_inventory`; `add_ace group.admin retro_console.admin allow`.
6. **Terminal positions** — terminals (`office` = company terminal, `code`, `gfx`, `sound`) are **points**: no object is spawned; only the **ALT (ox_target) menu** is placed at a position. Desks and screens come from your own housing / MLO. Each kind can be placed in several places.
   - **In game, as an admin (recommended):** **look at the spot** (e.g. a desk in a house) and run `retro_terminal_point code` (also `gfx`, `sound`, `office`). The point is saved where your crosshair hits, height included; if nothing is hit it goes 1 m in front of you. Check with `retro_terminal_show` (spheres and kind names for 30 s), remove with `retro_terminal_remove` (look at it, or stand within 4 m), list with `retro_terminal_list`. Positions are saved in the database and need no restart.
   - **Or in `config.lua`:** `Terminals = { { kind = 'code', x = 100.0, y = 200.0, z = 31.5 }, ... }` (the height `z` matters: a point on another floor is not usable, because distance includes height). The default is **empty**. The first command-placed point replaces the defaults in `config.lua`; `retro_terminal_reset yes` goes back to them.
   - Needs ox_target (`Interact = 'auto'`; without it, the E key within 2 m). Nothing is drawn at a point in normal play (no floating text).
7. The language follows `setr ox:locale` of your server (Japanese or English; other languages use English). Start the server. Check the console: `[retro_console] フレームワーク: qbox / インベントリ: ox_inventory` (framework / inventory detected). The database tables are created/updated automatically.
8. Give a player the job and use `retro_give <id>` (console or admin) or `/giveitem` to hand out a handheld.

## How players use it

1. Have the game developer job, found a company at the **company terminal** (*Company management menu* → *Found a company*), invite nearby players (boss). The boss assigns **roles** (which parts a member may push). The company terminal has two menus: **Company management menu** (found a company, members, projects: new / copy / history / delete, company stash) and **Cartridge (ROM) menu** (burn a project's main onto a cartridge).
2. At a terminal: create/open a **floppy** (work file) → TIC-80 opens with only that role's editors. `Ctrl+S` saves into the floppy. A floppy can be **renamed** or **erased (formatted)** from its menu (with `Floppy.ReturnOnDelete = true` an erased floppy gives back a blank floppy). Optionally use a project's `main` as the background to test the whole game.
3. **Push** the floppy to the project's **main** (role must match). **Pull** copies a part of `main` into a new floppy. **Try main** runs the whole game read-only.
4. **Burn** `main` onto a cartridge in the **Cartridge (ROM) menu** (with the `studio` preset: at the company terminal only). Anyone holding a **handheld** can use a cartridge to play.
5. **Volume**: the handheld's frame (bottom right) and the work terminal's bottom bar have a **volume control** (mute · − · 10 bars · +); on the handheld the keys **− / +** (also PageUp/PageDown, numpad) work too. The level (0–10) is **remembered on the player's PC** (resource KVP), so it stays the same next time. Until the player chooses, `DefaultVolume` (default 5) is used.

## Studio workflow (optional; `Preset = 'studio'`)

Principle: **use the standard Qbox / ox_inventory feature wherever one exists**; this resource only adds what has no standard equivalent. With `Preset = 'studio'` (set in `config.lua`; `'none'` = nothing is required) the flow is:

1. **City hall** (`qbx_cityhall`): players take the Game Developer job (see Install, step 4).
2. **Company terminal** (`retro_terminal_point office`): a company can only be founded there (`Company.FoundAt = 'office'`, checked by the server) for `Company.FoundFee` cash.
3. **Crafting bench** (the standard ox_inventory bench, `data/crafting.lua`; example: [`install/ox_inventory/crafting_example.lua`](install/ox_inventory/crafting_example.lua)): players gather materials and craft a **Blank Floppy** (`retro_blank_floppy`) and a **Blank Cartridge** (`retro_blank_cartridge`). A bench can only make fixed items, so the items that carry data (a role's work file, a game) are made at the terminals from these blanks.
4. **Development terminal**: *New floppy* / *Take from main* use one **blank floppy** (`Floppy.Materials`) and give a floppy for the terminal's role. Then burn the finished game onto the blank cartridge — **only at the company terminal** (`Burn.At = 'office'`, checked by the server; `'any'` allows every terminal) (uses one blank cartridge + `Burn.Fee`, with a progress bar). Order: check → consume → burn → if anything fails, the blank cartridge and the fee are returned; every consumption is logged. (`Burn.Source = 'stash'` instead takes the blank cartridges from a **company stash** that members fill from the company menu — an ox_inventory stash.)
5. **Selling** the cartridges is left to your normal shops and player-to-player trade; this resource does not sell them. (Standard ox_inventory shops sell fixed items, so a game-specific cartridge is usually handed over directly.)

The amounts are in `Presets.studio` at the bottom of `config.lua`; change them there. Blips mark the studio on the map (`Blip`). Money works with the framework's cash (verified for Qbox's `qbx_core`); keep fees at 0 on other frameworks. The optional parts-shop example is [`install/ox_inventory/shop_example.lua`](install/ox_inventory/shop_example.lua) (use it *instead of* the bench if you prefer to sell blank cartridges directly).

## Configuration (`config.lua`)

| Key | Meaning |
|---|---|
| `Preset` | `'studio'` (workflow above, with example amounts in `Presets.studio`) or `'none'` (nothing required). |
| `Locale` | `'auto'` (default: follows ox_lib's `setr ox:locale "ja"`, the Qbox standard) or `'ja'` / `'en'`; languages without a translation use English. Add a language by copying `locales/en.lua` (the original Japanese text is the key) and listing it in `fxmanifest.lua`; `tools/test/check_locale.py` checks for gaps. |
| `Access.Mode` / `Jobs` / `Ace` | Who may use the making side: `'job'` (company member + job, default) or `'company'`; `Jobs = { jobName = minGrade }`; ACE that bypasses the job check. |
| `Framework` / `Inventory` | `'auto'` (default) or force one. |
| `Interact` | `'auto'` / `'ox_target'` / `'key'`. |
| `Items` | Item names. |
| `DefaultVolume` | Volume (0–10; 10 = TIC-80's own loudness) used until the player sets one with the volume control. |
| `Terminals`, `TerminalInfo`, `TerminalRadius` | Default terminal points (empty by default), the name / icon of each kind, and the size of the ALT target sphere. Points placed in game (`retro_terminal_point`) override `Terminals`. |
| `Burn` (`Materials`, `Fee`, `Source`, `At`, `AtRange`), `Company.FoundFee` / `FoundAt` / `Stash*` | Materials, fee and place (`At`: `'any'` / `'office'`) for burning cartridges, company founding fee and place, stash size — see *Making it work like a shop*. |
| `Blip` | Map blip of the studio. |
| `Company`, `Cart` | Limits (members, projects, versions, ROMs per company, cart size, …). |
| `Timing`, `TerminalRange` | Rate limits (ms) and the distance (m) checked **by the server**. |
| `Admin.Ace`, `Log` | Admin ACE; log to console/DB, retention days, which kinds go to the webhook. |
| `TablePrefix` | Database table prefix (`retro_`). |
| `Debug` | Keep `false` in production (debug commands and diagnostics are off). |

The Discord webhook URL is **not** in `config.lua` (that file is sent to every client). Put `set retro_console_webhook "https://discord.com/api/webhooks/..."` in `server.cfg`.

## Admin

ACE `retro_console.admin` (or the server console): `retro_roms [page]`, `retro_rom_disable <id>`, `retro_rom_enable <id>`, `retro_rom_delete <id>`, `retro_companies`, `retro_company_delete <id> yes`, `retro_logs [n]`, `retro_give <playerId>`, `retro_terminal_point <code|gfx|sound|office>` (look at the spot), `retro_terminal_remove` (nearest within 4 m, or the one you look at), `retro_terminal_list`, `retro_terminal_show`, `retro_terminal_reset yes`.

Exports (server): `GetCartridge(cartId)`, `SetCartridgeDisabled(cartId, bool)`, `GetCompaniesOf(source)`, `CanUseTerminals(source)`. Event (server): `retro_console:burned (source, cartId, companyId, title)`.

## Security and privacy notes

- All checks are on the server: character, company membership, job, role, terminal distance (needs OneSync), item possession, rate limits, sizes. The client/NUI is not trusted.
- Cartridge data is validated (base64, size limit, TIC-80 chunk format). Names typed by players are stripped of Markdown/HTML link syntax.
- Player identifiers (citizenid/license) are never sent to clients or NUI and not sent to webhooks. Members are referenced by a database row number. Only the character name at the time of joining is stored for display.
- **A cartridge contains the game's data (including source code) and is sent to the player who plays it.** Anyone holding a cartridge can extract it. Keep this in mind for "secret" games.
- **A cartridge (or your own code) with an infinite loop freezes TIC-80, and TIC-80 cannot be interrupted** (tested in a browser). The game screen is a web page, so the player's screen freezes, not the server or other players. The page sends a heartbeat every second regardless of what the game is doing (watching a long scene, a slow game, or a hidden window do not stop it — measured: longest gap 1 s idle, 3 s for a game at 3 fps). If it stops for `Timing.NuiWarnMs` (6 s) the client shows "Not responding. Hold E to power off"; holding **E** powers off (**needs in-game confirmation**: it relies on `SetNuiFocusKeepInput`), and after `Timing.NuiHangMs` (30 s) it closes automatically and refuses to reopen until the page recovers. The last frame may stay on screen until the player reconnects (**not yet confirmed in game**). A normal **POWER switch** on the handheld's frame (and a POWER button under the work terminal) closes the game at any time while the page is responsive.
- A **floppy is a physical item**: whoever holds it can open it at a terminal of the matching role.
- Logs: kind, character name, text, company id and the actor's identifier (database only). `Log.KeepDays` controls retention.

## Performance (server and client load)

**Server** — designed not to load the whole server:
- **No permanent server loops.** Nothing runs while nobody uses it (every start-up thread ends by itself); work happens only when a player uses a terminal, a handheld or a command.
- The only heavy work is splitting/merging TIC-80 cartridges (pure-Lua base64). Measured on a desktop PC (Lua 5.5, similar to FiveM's 5.4): a typical cart (2 KB) takes < 1 ms, 100 KB about 9 ms, the **maximum size (300 KB) about 34 ms** (was 96 ms before optimisation). Large data is processed in slices (`Wait(0)` every ~48 KB), so the server is never blocked for more than a few ms at a time, and `Perf.MaxHeavy` (default 2) limits how many such jobs run at once (the rest wait up to 10 s, then are refused).
- Database: the company screen takes a constant 5 queries (no per-project / per-member queries); heavy columns (cartridge data) are loaded only when needed; lists never load them. All lookups use indexes. Logs are written asynchronously and old ones are purged (`Log.KeepDays`); they are also forwarded to ox_lib's standard logger (`lib.logger`; configure the destination with `ox:logger` convars).
- Abuse limits: per-player rate limits (`Timing`, `Cart.MinIntervalMs`), size limits (`Cart.MaxBytes`), and counts (`Company`, `Cart.MaxRomsPerAuthor`, 30 terminals). Storage grows with `Company.MaxVersions` × cart size; typical carts are small (a few KB to tens of KB).
- Tuning knobs: `Perf.MaxHeavy`, `Cart.MaxBytes` (lower it, e.g. 200 KB, if you want less), `Company.MaxVersions`, `Log.Database` / `Log.Console`.
- *Not measured yet:* `resmon` on a live server with players.

**Client:**
- The game screen (a web page) does **nothing while closed** (no timers; TIC-80 is loaded only when you open a screen).
- Game loops run once per second (terminals appear within `TerminalDrawDistance`, props are created only inside it and are client-side only). A per-frame loop runs only within 12 m of a terminal (floating label) or 2 m (E-key hint).
- While a screen is open, TIC-80 runs at 60 fps in the browser engine; a weak PC may feel it. The screen closes by itself if it freezes.
- Players download **about 1.7 MB** when connecting (`web/tic80lua.wasm` 1.4 MB, `web/tic80.js` 0.15 MB, JS/CSS/HTML ≈ 0.05 MB, prop ≈ 13 KB) — FiveM downloads every file listed in `files {}`. (One Lua-only TIC-80 serves both the work terminals and the handheld; the official full build would add 10.9 MB.)

## Templates (base games) and the tutorial

**New project → pick a base game.** In the company menu, "New project" lists the **templates**; the chosen one becomes the first `main` of the project (code, art/map and sound), so people start from a working game instead of a blank screen. Genres: **Tutorial**, **Action** (side-scrolling platformer), **Shooter** (side-scrolling), **Puzzle** (falling blocks), **Breakout**, **Adventure/RPG** (a small town, talking, a chest, a gate), **Racing** (dodge the cars), and **Blank** (TIC-80's own first cartridge). Each has its own pixel art, sound effects and a short BGM, and the code is commented so it can be read and changed.

- The **tutorial** template is a tiny game whose code is a lesson (7 lessons, comments in kana-only Japanese or in English). The first menu of the work terminal has **Getting started (tutorial)**: a 4-page guide to the whole workflow (job → company → project → floppy → push → cartridge) and to the TIC-80 keys.
- Language: the `.ja.tic` or `.en.tic` of each template is used according to the server language (`ox:locale` / `Locale`). Japanese comments and texts use hiragana/katakana only (the editor cannot show kanji).
- Files: `templates/<id>.ja.tic` / `<id>.en.tic`, built by `python tools/templates/build_templates.py` from `tools/templates/src/<id>.lua` (code; lines starting with `--ja ` / `--en ` are language-specific) and `<id>.py` (sprites, map, sounds, music). Nothing is downloaded by players — templates are read by the server only.
- Config (`config.lua`, `Templates`): `List` (which ones, in which order), `Default`, and `Custom` to add your own: put a cartridge in `templates/mygame.tic` (or `.ja.tic` / `.en.tic`), add `{ id = 'mygame', label = 'My game', desc = '...', icon = 'gamepad', controls = '...', file = 'templates/mygame' }` to `Custom` and the id to `List`.
- Tests: `tools/test/test_server.py` (templates load, create a project from one, unknown id, empty list), `tools/test/test_client_menu.py` (menus with a mocked ox_lib), `tools/browser_test/probe_template.js` (runs a template in the player with scripted keys and fails on a Lua error). **Sounds and music were not listened to** (generated from numbers) — please check by ear in game.

## Languages (English / Japanese)

Everything players and admins see is available in **English and Japanese**: menus, notifications, error messages, admin command replies, console messages, the game screen (NUI), the README and the item definitions (`install/ox_inventory/items.lua` / `items.ja.lua`). Switch with `setr ox:locale "en"` in `server.cfg` (the same setting as the rest of your Qbox / ox_lib stack) or with `Locale` in `config.lua`. Developer-only output (`Debug = true` logs, debug commands) and code comments are in Japanese. The language follows ox_lib's standard `ox:locale` setting unless you set `Locale` yourself.

## TIC-80 and Japanese (kana)

**You can type hiragana and katakana in the code editor, and `print("こんにちは")` shows them** (no kanji — like the old games). This needs a **patched TIC-80**, which this resource ships (`web/tic80.js`, `web/tic80lua.wasm`; patch and build script in [`tools/tic80/`](tools/tic80/README.md)).

- **Typing:** turn the IME on and type as usual in the code editor of a work terminal; the committed hiragana / katakana (also full-width letters, half-width katakana) go into the code. Kanji and emoji are dropped (a message says so). *Verified in a desktop browser; **not yet verified in FiveM's own browser with a real IME** — please check in game.*
- **Showing:** `print(text, x, y, color)` draws kana with the 8x8 Misaki font (`font()` is unchanged). Mixed text works (`print("HP: 100 たいりょく", ...)`).
- **Editor:** lines are 9 px apart (kana are 8 px tall), kana are 8 px wide, the system font stays 6 px wide.
- **How it is stored:** kana are **1 byte each (0x80-0xFF, a code page — not UTF-8)**; a voiced kana (が, ぱ…) is the base kana + a mark byte, drawn as one character. Table: [`tools/tic80/kana8/kana8_codepage.md`](tools/tic80/kana8/kana8_codepage.md). Copy/paste to and from other programs converts to/from UTF-8.
- The glyphs are the Misaki font (see [NOTICE.md](NOTICE.md)). Older projects keep working (their code has no such bytes).

## Layout / extending

`bridge/` framework and inventory adapters (add a framework: `framework_<name>.lua` + `select.lua`), `server/` (`store.lua` database and migrations, `company.lua` company/projects/floppies, `access.lua` who may use it, `admin.lua`, `log.lua`, `main.lua` cartridges), `client/`, `web/` (NUI: TIC-80 + `retro.js`), `locales/` (translations), `templates/` (base-game cartridges), `install/`, `tools/` (tests, template builder `tools/templates/`, patched TIC-80 `tools/tic80/`, release script `tools/make_release.py`).

## Troubleshooting

- *"Players' coordinates cannot be read"* — OneSync is off. It is required.
- *No terminals at all* — the default `Terminals` is empty: place points in game with `retro_terminal_point`, or write them in `config.lua`.
- *No ALT menu at a point* — check with `retro_terminal_show` (a sphere and the kind name appear for 30 s); ox_target must be running (`Interact = 'auto'`); the point's height `z` must be close to where you stand (a point on another floor is not usable); aim at the sphere, which is `TerminalRadius` (default 1 m) around the saved position.
- *"Only game developers may use this"* — see `Access` and the job name; `retro_console.use` ACE bypasses it.
- *Database error at start* — read the red message in the console; migrations are in `server/store.lua` (`MIGRATIONS`). A database backup before updating is recommended.

## Data

Tables (prefix `retro_`): `meta` (schema version), `companies`, `members`, `projects`, `project_parts` (= `main`), `part_versions` (history), `files` (floppies), `roms` (cartridges), `logs`. To remove: drop them. Back them up with `mysqldump`.

## Credits and licenses

- **TIC-80** © Vadim Grigoruk, MIT License — see [`web/TIC-80_LICENSE.txt`](web/TIC-80_LICENSE.txt) and [NOTICE.md](NOTICE.md). The `web/tic80.js` / `web/tic80lua.wasm` files are TIC-80 v1.4.1 **with this resource's patch** (kana input/display; [`tools/tic80/`](tools/tic80/README.md)), built Lua-only. TIC-80 itself bundles third-party components under their own licenses (the complete list is not bundled here — see the TIC-80 repository).
- This resource's name, art (handheld prop, icons, UI) and code are original. "Game Boy" and other trademarks are not used; the handheld is a deliberately different design.
- **License of this resource: MIT**, Copyright (c) 2026 N.GORO & Claude — see [LICENSE](LICENSE) (and [NOTICE.md](NOTICE.md) for TIC-80).
- **Other people's work inside this resource**: the TIC-80 build contains several libraries, one of them under the **LGPL** (blip_buf: its source and license are in [`third_party/blip-buf/`](third_party/blip-buf/)), and the kana glyphs come from the Misaki Font. All licenses are in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) and [NOTICE.md](NOTICE.md); they must stay with the files.
