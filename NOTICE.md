# NOTICE / 表示

## Third-party software / 第三者のソフトウェア

### TIC-80

- Files: `web/tic80.js`, `web/tic80lua.wasm` — **a modified build** of TIC-80 v1.4.1 (Lua only, with the editors). The modification (hiragana / katakana input and display) is the patch `tools/tic80/tic80-v1.4.1-kana8.patch`; how to rebuild: `tools/tic80/README.md`. This is not an official release.
- Source: https://github.com/nesbox/TIC-80 — Homepage: https://tic80.com
- License: MIT, Copyright (c) 2017 Vadim Grigoruk — full text in [`web/TIC-80_LICENSE.txt`](web/TIC-80_LICENSE.txt), which must stay with the files above.
- **Components inside the TIC-80 build.** The build (`tools/tic80/build.sh`, Lua only) uses these third-party sources next to TIC-80: Lua (MIT), libpng (PNG Reference Library License), zlib (zlib License), giflib (MIT-style), zip by kuba-- (MIT-style), sokol (zlib/libpng), clay (zlib/libpng), jsmn (MIT), argparse (MIT) and **blip_buf (GNU LGPL 2.1 or later)**, plus the Emscripten runtime (MIT / UIUC). Their license texts are in [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md). The list comes from the build script and TIC-80's build files, not from a link map of the exact binary; please report any omission.
- **blip_buf is LGPL.** `web/tic80lua.wasm` is statically linked with it. An unmodified copy of its source and the LGPL text are in [`third_party/blip-buf/`](third_party/blip-buf/); the complete source needed to rebuild the player is public (TIC-80 v1.4.1 + `tools/tic80/tic80-v1.4.1-kana8.patch` + `tools/tic80/build.sh`), so you can modify blip_buf and relink. The LGPL applies to blip_buf only; the rest of this resource is MIT.
- `tools/templates/default_lua.tic` is TIC-80's own default cartridge (MIT, (c) Vadim Grigoruk); the templates in `templates/` are made from it by `tools/` scripts. Its default palette SWEETIE-16 is by GrafxKid (free to use, https://lospec.com/palette-list/sweetie-16).

### Misaki Font (美咲フォント) — the kana glyphs of the patched TIC-80

- Used for: the 8x8 hiragana / katakana / punctuation glyph bitmaps in the patched TIC-80 (`web/tic80lua.wasm`; a data table converted from the font by `tools/tic80/kana8/make_kana8.py`; the table is inside `tools/tic80/tic80-v1.4.1-kana8.patch`). The dakuten of a few glyphs was completed (a second dot added) for legibility.
- Source: https://littlelimit.net/misaki.htm — Copyright (C) 2002-2021 Num Kadoma.
- License (from `misaki.txt` in the official archive): *"These fonts are free softwares. Unlimited permission is granted to use, copy, and distribute it, with or without modification, either commercially and noncommercially. THESE FONTS ARE PROVIDED "AS IS" WITHOUT WARRANTY."* (Japanese: 改変の有無に関わらず、商業的な利用であっても、自由に利用、複製、再配布することができます。全て無保証です。)
- The font file itself is not included in this resource; only the converted 1-bit bitmaps of kana and punctuation (no kanji). The same terms are on the official page (https://littlelimit.net/font.htm, "License"); the site states that its license wording follows the M+ FONTS license, and its archive says it builds on other free fonts. Redistribution, with or without modification, is allowed.

## This resource / このリソース

- Name, handheld prop (`stream/`), icons (`assets/icons/`), UI, translations and code: original work of N.GORO & Claude. No trademarked names or Rockstar Games assets are included.
- **License: MIT** — see [`LICENSE`](LICENSE). TIC-80 keeps its own MIT license (above).
- このリソース自体のライセンスは MIT です([`LICENSE`](LICENSE))。TIC-80 は、上の独自の MIT ライセンスのままです。
