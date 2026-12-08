"""retro_handheld_prop を作って stream/ に置く(全工程)。
  1. テクスチャ(PIL)        tools/prop/make_texture.py
  2. モデル(Blender+Sollumz) tools/prop/blender_handheld.py → .ydr.xml
  3. ytd.xml / ytyp.xml を書く
  4. CodeWalker の xml2bin で、ゲームが読む形式(.ydr .ytd .ytyp)に変換 → stream/
使い方: python -I -X utf8 tools/prop/build_prop.py
前提: Blender 4.2 + Sollumz(fivem_common.md)、xml2bin が使える GiantRobotSkeletonExport.exe(giant_robot/work/tools_bin。CodeWalker.Core を使う
      自作ツール。ライセンスの記載が無いので、実行ファイルは git に入れない。出力の .ydr/.ytd/.ytyp は、こちらが描いた絵・形なので git に入れてよい)。
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
NAME = "retro_handheld_prop"
BLENDER = Path(r"F:\Blender\Blender 4.2\blender.exe")
EXE = ROOT.parent / "giant_robot" / "work" / "tools_bin" / "GiantRobotSkeletonExport.exe"
WORK = ROOT / "work" / "prop"
STREAM = ROOT / "stream"


def run(cmd):
    print(">", " ".join(str(c) for c in cmd))
    subprocess.run([str(c) for c in cmd], check=True)


for need in (BLENDER, EXE):
    if not need.exists():
        sys.exit(f"見つかりません: {need}")

tex, out = WORK / "tex", WORK / "out"
run([sys.executable, "-I", "-X", "utf8", ROOT / "tools/prop/make_texture.py", tex])
run([BLENDER, "-b", "-P", ROOT / "tools/prop/blender_handheld.py", "--", tex, out])

# ---- ytd(テクスチャ辞書): <NAME>.ytd.xml と、同名のフォルダに DDS ----
ytd_dir = WORK / "ytd"
folder = ytd_dir / NAME
folder.mkdir(parents=True, exist_ok=True)
(folder / f"{NAME}_diff.dds").write_bytes((tex / f"{NAME}_diff.dds").read_bytes())
(ytd_dir / f"{NAME}.ytd.xml").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<TextureDictionary>
 <Item>
  <Name>{NAME}_diff</Name>
  <Unk32 value="128" />
  <Usage>DIFFUSE</Usage>
  <UsageFlags>X32, X64, X128, X512, UNK24</UsageFlags>
  <ExtraFlags value="0" />
  <Width value="128" />
  <Height value="128" />
  <MipLevels value="6" />
  <Format>D3DFMT_DXT1</Format>
  <FileName>{NAME}_diff.dds</FileName>
 </Item>
</TextureDictionary>
''', encoding="utf-8")

# ---- ytyp(モデルの登録。これが無いと、CreateObject がモデルを見つけられない) ----
ydr_xml = (out / f"{NAME}.ydr.xml").read_text(encoding="utf-8")


def vec(tag):
    m = re.search(rf'<{tag} x="([-\d.eE]+)" y="([-\d.eE]+)" z="([-\d.eE]+)"', ydr_xml)
    return m.groups()


bb_min, bb_max, centre = vec("BoundingBoxMin"), vec("BoundingBoxMax"), vec("BoundingSphereCenter")
radius = re.search(r'<BoundingSphereRadius value="([-\d.eE]+)"', ydr_xml).group(1)
(WORK / f"{NAME}.ytyp.xml").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<CMapTypes>
  <extensions />
  <archetypes>
    <Item type="CBaseArchetypeDef">
      <lodDist value="100.0" />
      <flags value="32" />
      <specialAttribute value="0" />
      <bbMin x="{bb_min[0]}" y="{bb_min[1]}" z="{bb_min[2]}" />
      <bbMax x="{bb_max[0]}" y="{bb_max[1]}" z="{bb_max[2]}" />
      <bsCentre x="{centre[0]}" y="{centre[1]}" z="{centre[2]}" />
      <bsRadius value="{radius}" />
      <hdTextureDist value="30.0" />
      <name>{NAME}</name>
      <textureDictionary>{NAME}</textureDictionary>
      <clipDictionary />
      <drawableDictionary />
      <physicsDictionary />
      <assetType>ASSET_TYPE_DRAWABLE</assetType>
      <assetName>{NAME}</assetName>
      <extensions />
    </Item>
  </archetypes>
  <name>{NAME}</name>
  <dependencies />
  <compositeEntityTypes />
</CMapTypes>
''', encoding="utf-8")

# ---- 変換 → stream/ ----
STREAM.mkdir(exist_ok=True)
run([EXE, "xml2bin", out / f"{NAME}.ydr.xml", STREAM / f"{NAME}.ydr"])
run([EXE, "xml2bin", ytd_dir / f"{NAME}.ytd.xml", STREAM / f"{NAME}.ytd"])
run([EXE, "xml2bin", WORK / f"{NAME}.ytyp.xml", STREAM / f"{NAME}.ytyp"])

for p in sorted(STREAM.glob(f"{NAME}.*")):
    print("stream/", p.name, p.stat().st_size, "bytes")
