# Changelog

All notable changes to this resource, rebuilt from the git history. Format: [Keep a Changelog](https://keepachangelog.com/), versions follow [Semantic Versioning](https://semver.org/) (while 0.x, anything may change).

## [0.6.0] - 2026-12-06

### Added
- **Company terminal, ROM-making menu and company-management menu**; the menu bar and start-up of the role-specific work terminals were improved.
- **Volume button** on the handheld (mute / minus / bar / plus). The volume you set is remembered for the next launch.

### Changed
- **Work terminals are now just "points"**: no desk prop, no floating text. An admin places a point at a position and only the `ox_target` (ALT) menu appears there. `retro_terminal_add` was removed.

### Documentation
- **Third-party licenses made complete**: `THIRD_PARTY_LICENSES.md` has the license texts of every library the patched TIC-80 build contains (Lua, libpng, zlib, giflib, zip, sokol, clay, jsmn, argparse, blip_buf) with their upstream commits; `NOTICE.md` explains them. **blip_buf is LGPL 2.1** and is statically linked into the wasm, so its unmodified source and license are now bundled in `third_party/blip-buf/`, with a note on how to modify it and rebuild.
- The release zip now includes `THIRD_PARTY_LICENSES.md`, `CHANGELOG.md` and `third_party/`.

### Fixed
- Side-scrolling template: pressing Z sometimes did not jump.
- Dev terminal: an old cartridge came back and the graphics turned green; keys other than the arrows did not work.
- Templates' graphics were all a green square (the cartridge is now read back and verified when it is made).
- Work terminals overlapped each other (default layout now 6.5 m apart); desks were not removed when the resource stopped.
- "Found a company" at the registration terminal did nothing (a function that does not exist on the client was used).

## [0.5.0] - 2026-12-05

### Added
- **Ready for distribution**: schema migrations; framework / inventory bridges with automatic selection (Qbox, plus experimental QBCore / ESX / standalone); intervals and distances collected in the config; ROMs stored in the database; admin tools, an audit log, a webhook, exports and events; `ox_target` is optional (the `E` key is used without it); Japanese / English texts; `install/`, README, NOTICE, a release zip; MIT license.
- **Kana in TIC-80**: a modified TIC-80 v1.4.1 build lets you type hiragana / katakana in the code editor and `print` them in 8x8 Misaki Font glyphs (see `NOTICE.md`, `tools/tic80/`).
- **Templates** (base games by genre) and a **tutorial** so a new project can start from a genre.
- **Power switch** on the handheld and the work terminals, and an emergency power-off (hold `E`) when a cartridge freezes (infinite loops are handled).
- **Shop-like handling** with standard features: a company stash (`ox_inventory`), empty cartridges / floppies made at the standard crafting bench, cartridges burned at the dev terminal from materials and a fee, a company-founding fee and place, selling through the standard shops; a guide for getting the developer job at the city hall (`qbx_cityhall`).
- Terminal locations: defaults in the config (standard map) and an admin command to place them in the game (saved in the database); server-load measures (faster base64, large data in chunks, limits on heavy work).
- Floppies can be renamed and erased (the empty floppy comes back with `ReturnOnDelete`).

## [0.1.0 - 0.4.x] - 2026-12-04 to 2026-12-05 (early development)

- First version: TIC-80 (web build) running in the NUI; cartridges saved to and loaded from the server.
- A handheld body of its own design (mint colour, not a Game Boy look), a "holding the handheld with both hands" motion (typing-on-a-phone animation, chosen by gender) with calibration tools; the radar is hidden while it is open.
- **Game companies and collaborative projects**: companies, members, invitations, edit locks, history, the cartridge's author = the company; role-specific parts (code / art & map / music) with a locked screen per role; role-specific work terminals, floppies (work files), the project's `main`, burning to cartridges, copying a project.
