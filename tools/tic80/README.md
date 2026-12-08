# The patched TIC-80 (kana input and display)

`web/tic80.js` + `web/tic80lua.wasm` are **TIC-80 v1.4.1 (MIT) with a patch** — they are not the official release files.
The same two files run the work terminals (editors) and the handheld (player). TIC-80 is built **Lua-only**, with the editors
(1.4 MB instead of the 12 MB the full official build needs).

## What the patch does

| | |
|---|---|
| **Typing kana** | The editor accepts hiragana, katakana, full-width letters/digits and half-width katakana. It is the browser's IME that composes; `web/retro.js` hands only the **committed** text to TIC-80 (a hidden input field takes the IME, see "IME" below). Kanji and emoji are dropped (a toast says so). |
| **Showing kana** | `print()` draws the kana of the code page below with 8x8 glyphs (Misaki Gothic). `print("こんにちは", x, y, color)` just works; `font()` is unchanged (it draws the cartridge's own sprites). |
| **Code editor** | The lines are **9 px** apart (TIC-80 uses 7), and a line is measured in pixels: the system font keeps its 6 px cells, kana take 8 px. Cursor, selection, mouse clicks and scrolling follow. The system font sits one row lower than kana so that mixed text shares a middle line. |
| **Clipboard** | Copy converts the code page to UTF-8, paste converts UTF-8 (kana, full-width, half-width) to the code page. |

## The code page (what the strings in a cartridge contain)

Kana are **one byte each, 0x80-0xFF** — the old-game way (the code is not UTF-8; Lua strings take any bytes). The table is in
[`kana8/kana8_codepage.md`](kana8/kana8_codepage.md) (preview: [`kana8/kana8_preview.png`](kana8/kana8_preview.png)).

- 128 slots: hiragana (basic 46 + small ぁぃぅぇぉっゃゅょゎ), katakana (basic 46 + small ァィゥェォッャュョヮ ヵヶ), `ー、。「」・゛゜`, and `♪♥★○●■`.
- **Voiced kana are two bytes**: the base kana + the dakuten byte `0xF8` (゛) or handakuten `0xF9` (゜). They are *drawn as one character* (が = か + ゛), but
  the cursor takes an invisible step between the two, and Backspace removes the mark first (が → か).
- `print` + `string.len` etc. see bytes: `#"こんにちは"` is 5; a voiced kana counts 2.
- From outside Lua: `kana8/kana8.py` (`encode(text)`) makes code-page bytes; `tools/make_tic.py` puts a source file with such bytes into a cartridge.

## IME (in `web/retro.js`)

TIC-80 reads only the character of a key press (`keypress`); it cannot see an IME's composing text. So `#ime-sink` (an invisible `<textarea>`) takes the focus
when the work terminal's screen is focused. The browser runs the IME there. On `compositionend`, `retro.js` sends each committed character to TIC-80 as a
`keypress` (about 50 characters/second — TIC-80 reads one per frame). Keys pressed *while composing* (Enter to commit, Space, arrows) are not passed to TIC-80,
otherwise committing would insert a newline.

**Verified in headless Edge** (`tools/browser_test/probe_ime.js`, `probe_kana8_edit.js`). **Not verified in FiveM's own browser (CEF) with a real IME — needs a check in game.**

## Rebuilding

`bash tools/tic80/build.sh` (needs the Emscripten SDK, cmake, ninja; see the header of the script). It clones TIC-80 v1.4.1, applies
[`tic80-v1.4.1-kana8.patch`](tic80-v1.4.1-kana8.patch), builds the same configuration as TIC-80's own per-language player, and copies the result to `web/`.

The patch touches seven files of TIC-80 and adds three:

- `src/core/draw.c` — `print` draws the kana (`drawText`).
- `src/studio/editors/code.c` — line height, pixel-based columns, widths, mouse, scrolling, cursor.
- `src/system/sokol/main.c` — typed Unicode → code page; the clipboard conversion.
- `src/studio/studio.c`, `studio.h`, `studiomenu.c`, `studiomenu.h` — two startup options for the work terminals: `--lockbar` hides the menu bar's editor switcher (first title) and the TIC-80 menu, so a role-limited terminal cannot leave its editors with the mouse *or* with the keyboard (an open menu is navigated with Left/Right); the editor's own EDIT and MENU stay (MENU holds the editor's tools, e.g. PLAY TRACK in the music editor). With `--lockbar`, ESC in an editor no longer opens the console (it still closes an open menu or the find bar, and ends a run), so the page can pass ESC through. `--editor=<code|sprite|map|sfx|music>` makes the first `edit` command open that editor, so a terminal starts in its own editor instead of the code editor.
- new: `src/kana8.h`, `src/kana8_data.inl` (glyph tables, generated), `src/system/sokol/kana8_map.inl` (Unicode map, generated).

The generated tables come from [`kana8/make_kana8.py`](kana8/make_kana8.py) (needs Pillow and the Misaki TTF from <https://littlelimit.net/misaki.htm>; the TTF is not
in this repository, only the converted bitmaps). To change the code page or a glyph, edit the script, run it, copy the three generated files over the ones in the patch
(or regenerate the patch), and rebuild.

## Licenses

TIC-80: MIT, © Vadim Grigoruk (`web/TIC-80_LICENSE.txt`). Misaki Gothic: © 2002-2021 Num Kadoma, free to use, copy, modify and redistribute (see `NOTICE.md`). The build also contains libraries by other authors, one under the **LGPL** (blip_buf): see `THIRD_PARTY_LICENSES.md` and `third_party/blip-buf/`.
The patch and the generator are part of this resource (MIT, see `LICENSE`).
