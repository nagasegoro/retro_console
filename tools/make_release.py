"""配布用の zip を作る(他のサーバー管理者に渡す形)。

使い方: python -I -X utf8 tools/make_release.py
- 出力: work/retro_console-<version>.zip(中のフォルダ名は retro_console/)。
- 入れるもの: 動かすのに要るファイル(fxmanifest・config・bridge・client・server・web(改造版 TIC-80 の wasm を含む)・stream・install・assets・README・NOTICE)と、tools/tic80(TIC-80 のパッチと作り方)。
- 入れないもの: 試験・開発用の道具(tools/ のうち tic80/ 以外)、作業用(work/・carts_src/)、実行時のデータ(data/roms.json などの旧ファイル・carts)、.git。
- fxmanifest.lua の files {} に書いたファイルが、ぜんぶ存在することを確かめる。無ければ中止する(TIC-80 を取得していない、など)。
"""
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
manifest = (ROOT / "fxmanifest.lua").read_text(encoding="utf-8")
version = re.search(r"^version\s+'([^']+)'", manifest, re.M).group(1)

include = [
    "fxmanifest.lua", "config.lua", "README.md", "README.ja.md", "NOTICE.md", "LICENSE", "THIRD_PARTY_LICENSES.md", "CHANGELOG.md",
    "data/default_cart.b64",
]
# tools/tic80 = TIC-80 に当てたパッチと作り方(改造版を配るので、ソース(パッチ)も一緒に付ける)
include += [str(p.relative_to(ROOT)).replace("\\", "/") for d in ("bridge", "client", "server", "locales", "stream", "install", "assets", "web", "templates", "tools/tic80", "tools/templates", "third_party")
            for p in sorted((ROOT / d).rglob("*")) if p.is_file() and "__pycache__" not in p.parts and p.suffix != ".pyc"]

# files { } に書いたファイルが、ぜんぶ入っているか
block = re.search(r"^files\s*\{(.*?)^\}", manifest, re.S | re.M).group(1)
listed = re.findall(r"'([^']+)'", re.sub(r"--.*", "", block))
missing = [f for f in listed + ["stream/retro_handheld_prop.ytyp"] if f not in include]

if missing:
    sys.exit(f"fxmanifest.lua に書いてあるファイルが見つかりません: {missing}\n(TIC-80 のファイルは python tools/fetch_tic80.py で取得します)")

out_dir = ROOT / "work"
out_dir.mkdir(exist_ok=True)
out = out_dir / f"retro_console-{version}.zip"

with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for rel in include:
        z.write(ROOT / rel, f"retro_console/{rel}")

total = sum((ROOT / r).stat().st_size for r in include)
print(f"書き出し: {out}  {out.stat().st_size / 1e6:.1f} MB(展開後 {total / 1e6:.1f} MB、{len(include)} ファイル)")
