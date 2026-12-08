# Third-party licenses / 第三者のライセンス

`web/tic80.js` + `web/tic80lua.wasm` are **TIC-80 v1.4.1 (MIT, (c) 2017-2026 Vadim Grigoruk) with a patch** (see [`NOTICE.md`](NOTICE.md), [`web/TIC-80_LICENSE.txt`](web/TIC-80_LICENSE.txt)).
They are built Lua-only with `tools/tic80/build.sh`, which pulls exactly these third-party sources next to TIC-80: argparse, blip-buf, clay, giflib, jsmn, libpng, lua, sokol, zip, zlib.
The texts below are copied from those projects at the commits pinned by TIC-80 v1.4.1. This list comes from the build script and TIC-80's build files, not from a link map of the exact binary; if you find an omission, please report it.

このリソースの `web/tic80.js` と `web/tic80lua.wasm` は、TIC-80 v1.4.1(MIT)に、パッチを当てたものです。ビルド(`tools/tic80/build.sh`)は、TIC-80 のほかに、次の第三者のソースを使います。ライセンスの文は、TIC-80 v1.4.1 が固定している版(コミット)から、写したものです。

| Component | Used for | License | Source (commit) |
|---|---|---|---|
| Lua | the Lua scripting language that runs the games | Lua license (MIT) | https://github.com/lua/lua (`75ea9ccbea7c`) |
| libpng | PNG images (screenshots / covers) | PNG Reference Library License version 2 | https://github.com/glennrp/libpng (`ed217e3e601d`) |
| zlib | compression (cartridge data) | zlib License | https://github.com/madler/zlib (`51b7f2abdade`) |
| giflib | GIF recording | MIT-style (see text) | https://github.com/nesbox/giflib (`1aa11b06d002`) |
| zip (kuba--/zip) | reading / writing zip data | MIT-style (see text) | https://github.com/kuba--/zip (`296ff2421b6b`) |
| sokol | the window / graphics / audio layer in the browser | zlib/libpng license | https://github.com/floooh/sokol (`2e75443dbd49`) |
| clay | UI layout used by the studio | zlib/libpng license | https://github.com/nicbarker/clay (`e6cc36941ab2`) |
| jsmn | JSON tokenizer | MIT | https://github.com/zserge/jsmn (`25647e692c79`) |
| argparse (cofyc/argparse) | command-line options | MIT | https://github.com/cofyc/argparse (`0d5f5d0745df`) |
| **blip_buf** | sound synthesis | **GNU LGPL 2.1 or later** | https://github.com/nesbox/blip-buf (`330226d9b55e`) |
| Emscripten runtime | the JavaScript glue (`tic80.js`) and the C library inside the wasm | MIT / University of Illinois-NCSA, plus the licenses of the libraries it bundles (musl, libc++, ...) | https://github.com/emscripten-core/emscripten/blob/main/LICENSE |
| Misaki Font | kana glyph bitmaps | free software (see below) | https://littlelimit.net/misaki.htm |
| TIC-80 default cartridge | `tools/templates/default_lua.tic` (the starting cartridge the templates are made from) | TIC-80 (MIT); its default palette SWEETIE-16 is by GrafxKid (free to use) | https://tic80.com , https://lospec.com/palette-list/sweetie-16 |

## blip_buf -- GNU Lesser General Public License

`web/tic80lua.wasm` is statically linked with **blip_buf** (Shay Green), which is licensed under the **GNU LGPL version 2.1 or later**.
- The library's unmodified source and the full license text are in [`third_party/blip-buf/`](third_party/blip-buf/) (`license.txt`, `PROVENANCE.txt`).
- You may modify the library and relink: the complete source needed to rebuild the player is public (TIC-80 v1.4.1, [`tools/tic80/tic80-v1.4.1-kana8.patch`](tools/tic80/tic80-v1.4.1-kana8.patch), [`tools/tic80/build.sh`](tools/tic80/build.sh)). Reverse engineering for debugging such modifications is permitted.
- The rest of this resource is MIT; the LGPL applies to blip_buf only.

## Lua -- Lua license (MIT)

Source: https://github.com/lua/lua at `75ea9ccbea7c4886f30da147fb67b693b2624c26`

```text
Copyright (C) 1994-2020 Lua.org, PUC-Rio.

Permission is hereby granted, free of charge, to any person obtaining
a copy of this software and associated documentation files (the
"Software"), to deal in the Software without restriction, including
without limitation the rights to use, copy, modify, merge, publish,
distribute, sublicense, and/or sell copies of the Software, and to
permit persons to whom the Software is furnished to do so, subject to
the following conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY
CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,
TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE
SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

## libpng -- PNG Reference Library License version 2

Source: https://github.com/glennrp/libpng at `ed217e3e601d8e462f7fd1e04bed43ac42212429`

```text
COPYRIGHT NOTICE, DISCLAIMER, and LICENSE
=========================================

PNG Reference Library License version 2
---------------------------------------

 * Copyright (c) 1995-2024 The PNG Reference Library Authors.
 * Copyright (c) 2018-2024 Cosmin Truta.
 * Copyright (c) 2000-2002, 2004, 2006-2018 Glenn Randers-Pehrson.
 * Copyright (c) 1996-1997 Andreas Dilger.
 * Copyright (c) 1995-1996 Guy Eric Schalnat, Group 42, Inc.

The software is supplied "as is", without warranty of any kind,
express or implied, including, without limitation, the warranties
of merchantability, fitness for a particular purpose, title, and
non-infringement.  In no event shall the Copyright owners, or
anyone distributing the software, be liable for any damages or
other liability, whether in contract, tort or otherwise, arising
from, out of, or in connection with the software, or the use or
other dealings in the software, even if advised of the possibility
of such damage.

Permission is hereby granted to use, copy, modify, and distribute
this software, or portions hereof, for any purpose, without fee,
subject to the following restrictions:

 1. The origin of this software must not be misrepresented; you
    must not claim that you wrote the original software.  If you
    use this software in a product, an acknowledgment in the product
    documentation would be appreciated, but is not required.

 2. Altered source versions must be plainly marked as such, and must
    not be misrepresented as being the original software.

 3. This Copyright notice may not be removed or altered from any
    source or altered source distribution.


PNG Reference Library License version 1 (for libpng 0.5 through 1.6.35)
-----------------------------------------------------------------------

libpng versions 1.0.7, July 1, 2000, through 1.6.35, July 15, 2018 are
Copyright (c) 2000-2002, 2004, 2006-2018 Glenn Randers-Pehrson, are
derived from libpng-1.0.6, and are distributed according to the same
disclaimer and license as libpng-1.0.6 with the following individuals
added to the list of Contributing Authors:

    Simon-Pierre Cadieux
    Eric S. Raymond
    Mans Rullgard
    Cosmin Truta
    Gilles Vollant
    James Yu
    Mandar Sahastrabuddhe
    Google Inc.
    Vadim Barkov

and with the following additions to the disclaimer:

    There is no warranty against interference with your enjoyment of
    the library or against infringement.  There is no warranty that our
    efforts or the library will fulfill any of your particular purposes
    or needs.  This library is provided with all faults, and the entire
    risk of satisfactory quality, performance, accuracy, and effort is
    with the user.

Some files in the "contrib" directory and some configure-generated
files that are distributed with libpng have other copyright owners, and
are released under other open source licenses.

libpng versions 0.97, January 1998, through 1.0.6, March 20, 2000, are
Copyright (c) 1998-2000 Glenn Randers-Pehrson, are derived from
libpng-0.96, and are distributed according to the same disclaimer and
license as libpng-0.96, with the following individuals added to the
list of Contributing Authors:

    Tom Lane
    Glenn Randers-Pehrson
    Willem van Schaik

libpng versions 0.89, June 1996, through 0.96, May 1997, are
Copyright (c) 1996-1997 Andreas Dilger, are derived from libpng-0.88,
and are distributed according to the same disclaimer and license as
libpng-0.88, with the following individuals added to the list of
Contributing Authors:

    John Bowler
    Kevin Bracey
    Sam Bushell
    Magnus Holmgren
    Greg Roelofs
    Tom Tanner

Some files in the "scripts" directory have other copyright owners,
but are released under this license.

libpng versions 0.5, May 1995, through 0.88, January 1996, are
Copyright (c) 1995-1996 Guy Eric Schalnat, Group 42, Inc.

For the purposes of this copyright and license, "Contributing Authors"
is defined as the following set of individuals:

    Andreas Dilger
    Dave Martindale
    Guy Eric Schalnat
    Paul Schmidt
    Tim Wegner

The PNG Reference Library is supplied "AS IS".  The Contributing
Authors and Group 42, Inc. disclaim all warranties, expressed or
implied, including, without limitation, the warranties of
merchantability and of fitness for any purpose.  The Contributing
Authors and Group 42, Inc. assume no liability for direct, indirect,
incidental, special, exemplary, or consequential damages, which may
result from the use of the PNG Reference Library, even if advised of
the possibility of such damage.

Permission is hereby granted to use, copy, modify, and distribute this
source code, or portions hereof, for any purpose, without fee, subject
to the following restrictions:

 1. The origin of this source code must not be misrepresented.

 2. Altered versions must be plainly marked as such and must not
    be misrepresented as being the original source.

 3. This Copyright notice may not be removed or altered from any
    source or altered source distribution.

The Contributing Authors and Group 42, Inc. specifically permit,
without fee, and encourage the use of this source code as a component
to supporting the PNG file format in commercial products.  If you use
this source code in a product, acknowledgment is not required but would
be appreciated.
```

## zlib -- zlib License

Source: https://github.com/madler/zlib at `51b7f2abdade71cd9bb0e7a373ef2610ec6f9daf`

```text
Copyright notice:

 (C) 1995-2022 Jean-loup Gailly and Mark Adler

  This software is provided 'as-is', without any express or implied
  warranty.  In no event will the authors be held liable for any damages
  arising from the use of this software.

  Permission is granted to anyone to use this software for any purpose,
  including commercial applications, and to alter it and redistribute it
  freely, subject to the following restrictions:

  1. The origin of this software must not be misrepresented; you must not
     claim that you wrote the original software. If you use this software
     in a product, an acknowledgment in the product documentation would be
     appreciated but is not required.
  2. Altered source versions must be plainly marked as such, and must not be
     misrepresented as being the original software.
  3. This notice may not be removed or altered from any source distribution.

  Jean-loup Gailly        Mark Adler
  jloup@gzip.org          madler@alumni.caltech.edu
```

## giflib -- MIT-style (see text)

Source: https://github.com/nesbox/giflib at `1aa11b06d0025eda77b56aec8254130654d4397b`

```text
The GIFLIB distribution is Copyright (c) 1997  Eric S. Raymond

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```

## zip (kuba--/zip) -- MIT-style (see text)

Source: https://github.com/kuba--/zip at `296ff2421b6bdb82575dd943fb8b5d7d5d443903`

```text
All Rights Reserved.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```

## sokol -- zlib/libpng license

Source: https://github.com/floooh/sokol at `2e75443dbd4940b5aa8d76a8e479f8e4b270b9a3`

```text
zlib/libpng license

Copyright (c) 2018 Andre Weissflog

This software is provided 'as-is', without any express or implied warranty.
In no event will the authors be held liable for any damages arising from the
use of this software.

Permission is granted to anyone to use this software for any purpose,
including commercial applications, and to alter it and redistribute it
freely, subject to the following restrictions:

    1. The origin of this software must not be misrepresented; you must not
    claim that you wrote the original software. If you use this software in a
    product, an acknowledgment in the product documentation would be
    appreciated but is not required.

    2. Altered source versions must be plainly marked as such, and must not
    be misrepresented as being the original software.

    3. This notice may not be removed or altered from any source
    distribution.
```

## clay -- zlib/libpng license

Source: https://github.com/nicbarker/clay at `e6cc36941ab2af5d81107617039d6f527a1c660b`

```text
zlib/libpng license

Copyright (c) 2024 Nic Barker

This software is provided 'as-is', without any express or implied warranty.
In no event will the authors be held liable for any damages arising from the
use of this software.

Permission is granted to anyone to use this software for any purpose,
including commercial applications, and to alter it and redistribute it
freely, subject to the following restrictions:

    1. The origin of this software must not be misrepresented; you must not
    claim that you wrote the original software. If you use this software in a
    product, an acknowledgment in the product documentation would be
    appreciated but is not required.

    2. Altered source versions must be plainly marked as such, and must not
    be misrepresented as being the original software.

    3. This notice may not be removed or altered from any source
    distribution.
```

## jsmn -- MIT

Source: https://github.com/zserge/jsmn at `25647e692c7906b96ffd2b05ca54c097948e879c`

```text
Copyright (c) 2010 Serge A. Zaitsev

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```

## argparse (cofyc/argparse) -- MIT

Source: https://github.com/cofyc/argparse at `0d5f5d0745df14a3f373f7eed85bf524714f4524`

```text
The MIT License (MIT)

Copyright (c) 2012-2013 Yecheng Fu <cofyc.jackson@gmail.com>

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```

## Misaki Font (美咲フォント) -- kana glyph bitmaps

Copyright (C) 2002-2021 Num Kadoma. https://littlelimit.net/misaki.htm (license section: https://littlelimit.net/font.htm). The font file is not included; only 1-bit bitmaps of kana and punctuation converted from it (`tools/tic80/kana8/make_kana8.py`; the tables are in `tools/tic80/tic80-v1.4.1-kana8.patch`). The site states that its license wording follows the M+ FONTS license.

```text
These fonts are free software.
Unlimited permission is granted to use, copy, and distribute them, with or without modification, either commercially or noncommercially.
THESE FONTS ARE PROVIDED "AS IS" WITHOUT WARRANTY.
```
