"""retro_handheld_prop(手に持つ携帯機の小道具)を Blender + Sollumz で作って、CodeWalker 形式の XML(.ydr.xml)に書き出す。
使い方: blender -b -P tools/prop/blender_handheld.py -- <テクスチャのフォルダ> <出力フォルダ>
  テクスチャのフォルダ: tools/prop/make_texture.py の出力(retro_handheld_prop_diff.png)
  出力: <出力フォルダ>/retro_handheld_prop.ydr.xml、bbox.txt(ytyp 用の大きさ)、preview_*.png(目で確認する画像)

デザイン(初代ゲームボーイとは別物にしてある。「風」であって、写しではない):
  横長(14 x 7 x 2 cm)、ミント色の本体、画面は中央、4 色のボタンを菱形に配置、左に十字キー、画面の下に 2 つのつまみ、右下に 3 本の溝。
座標: 原点 = 本体の中心。+X = 横(長辺)、+Y = 奥行き(画面の上側)、+Z = 画面のある面(上)。単位はメートル。
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
TEX_DIR, OUT = Path(argv[0]).resolve(), Path(argv[1]).resolve()
OUT.mkdir(parents=True, exist_ok=True)
NAME = "retro_handheld_prop"

# ---- テクスチャの枠(tools/prop/make_texture.py と同じ) ----
SIZE, CELL = 128, 16
LCD_RECT = (4, 40, 124, 108)
C_MINT, C_MINT_DARK, C_NAVY, C_DPAD, C_CORAL, C_YELLOW, C_SKY, C_CREAM, C_SLIT, C_PILL = range(10)


def cell_uv(i):
    cx, cy = (i % 8) * CELL + CELL / 2, (i // 8) * CELL + CELL / 2
    return (cx / SIZE, 1.0 - cy / SIZE)


# ---- 形の寸法(m) ----
L, W, T = 0.140, 0.070, 0.020          # 本体: 横 x 奥行き x 厚み


def new_part():
    return bmesh.new()


def make_box(bm, cx, cy, cz, sx, sy, sz):
    r = bmesh.ops.create_cube(bm, size=1.0)
    verts = r["verts"]
    bmesh.ops.scale(bm, vec=Vector((sx, sy, sz)), verts=verts)
    bmesh.ops.translate(bm, vec=Vector((cx, cy, cz)), verts=verts)
    return verts


def make_cylinder(bm, cx, cy, cz, radius, height, segments=14):
    r = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segments, radius1=radius, radius2=radius, depth=height)
    verts = r["verts"]
    bmesh.ops.translate(bm, vec=Vector((cx, cy, cz)), verts=verts)
    return verts


def faces_of(verts):
    return list({f for v in verts for f in v.link_faces})


# 面に「色のマス」を割り当てる(UV が 1 点を指す = 単色)。faces は bm の面、col はマスの番号
def paint(bm, faces, col):
    uv = bm.loops.layers.uv.verify()
    u, v = cell_uv(col)

    for f in faces:
        for loop in f.loops:
            loop[uv].uv = (u, v)


# ------------------------------------------------------------------------------------------------
# 形を作る
# ------------------------------------------------------------------------------------------------
bm = new_part()
bm.loops.layers.uv.verify()

# 本体: 角丸の板。角の丸い輪郭(2D)を作り、厚みの分だけ押し出し、上下のふちを小さく丸める
def rounded_rect(w, h, r, n=6):
    pts = []

    for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for i in range(n + 1):
            a = math.radians(a0 + 90.0 * i / n)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))

    return pts


outline = [bm.verts.new((x, y, -T / 2)) for x, y in rounded_rect(L, W, 0.012)]
base_face = bm.faces.new(outline)
ext = bmesh.ops.extrude_face_region(bm, geom=[base_face])
bmesh.ops.translate(bm, vec=Vector((0, 0, T)), verts=[g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)])
bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
body_faces = list(bm.faces)
top = max(body_faces, key=lambda f: f.calc_center_median().z)
bottom = min(body_faces, key=lambda f: f.calc_center_median().z)
rim = list({e for f in (top, bottom) for e in f.edges})
bmesh.ops.bevel(bm, geom=rim, offset=0.0025, segments=2, affect="EDGES")
body_faces = list(bm.faces)
paint(bm, [f for f in body_faces if f.normal.z >= -0.5], C_MINT)
paint(bm, [f for f in body_faces if f.normal.z < -0.5], C_MINT_DARK)
top_z = T / 2

# 画面の枠(ネイビーの板)と、画面(絵)
BZ_W, BZ_H = 0.078, 0.046
bezel = make_box(bm, 0.0, 0.006, top_z + 0.0007, BZ_W, BZ_H, 0.0014)
paint(bm, faces_of(bezel), C_NAVY)
LCD_W, LCD_H = 0.060, 0.034            # 240:136 に近い比(約 1.76)
lcd = make_box(bm, 0.0, 0.006, top_z + 0.0014 + 0.0002, LCD_W, LCD_H, 0.0004)
lcd_faces = faces_of(lcd)
paint(bm, lcd_faces, C_NAVY)
uvl = bm.loops.layers.uv.verify()
lcd_top = max(lcd_faces, key=lambda f: f.normal.z)
x0, y0, x1, y1 = LCD_RECT

for loop in lcd_top.loops:
    fx = (loop.vert.co.x + LCD_W / 2) / LCD_W              # 0..1(左 → 右)
    fy = (loop.vert.co.y - 0.006 + LCD_H / 2) / LCD_H      # 0..1(下 → 上)
    px = x0 + fx * (x1 - x0)
    py = y1 - fy * (y1 - y0)                               # 画像は上が原点
    loop[uvl].uv = (px / SIZE, 1.0 - py / SIZE)

# 十字キー(左): 横棒と縦棒
DPX, DPY = -0.050, -0.004
for sx, sy in ((0.020, 0.0066), (0.0066, 0.020)):
    paint(bm, faces_of(make_box(bm, DPX, DPY, top_z + 0.0016, sx, sy, 0.0032)), C_DPAD)

# ボタン 4 つ(右): 菱形に並べる。色はコーラル・イエロー・スカイ・クリーム
BX, BY, R = 0.050, -0.004, 0.0105
for dx, dy, col in ((R, 0.0, C_CORAL), (0.0, R, C_YELLOW), (-R, 0.0, C_SKY), (0.0, -R, C_CREAM)):
    paint(bm, faces_of(make_cylinder(bm, BX + dx, BY + dy, top_z + 0.0015, 0.0052, 0.0030)), col)

# 画面の下の 2 つのつまみ(横長の丸いボタン)
for sx in (-1, 1):
    paint(bm, faces_of(make_box(bm, sx * 0.014, -0.0285, top_z + 0.0008, 0.016, 0.0052, 0.0016)), C_PILL)

# 右下の溝(3 本。斜め)
for k in range(3):
    s = make_box(bm, 0.037 + k * 0.0075, -0.0268, top_z + 0.0003, 0.0011, 0.011, 0.0006)
    bmesh.ops.rotate(bm, cent=Vector((0.037 + k * 0.0075, -0.0268, top_z)), matrix=__import__("mathutils").Matrix.Rotation(math.radians(-20), 3, "Z"), verts=s)
    paint(bm, faces_of(s), C_SLIT)

for f in bm.faces:
    f.smooth = False

bpy.ops.wm.read_homefile(use_empty=True)        # (ファイルを読み直すと、それ以前に作ったデータは消えるので、メッシュを作る前に)
mesh = bpy.data.meshes.new(NAME)
bm.normal_update()
bm.to_mesh(mesh)
bbox_min = Vector((min(v.co.x for v in bm.verts), min(v.co.y for v in bm.verts), min(v.co.z for v in bm.verts)))
bbox_max = Vector((max(v.co.x for v in bm.verts), max(v.co.y for v in bm.verts), max(v.co.z for v in bm.verts)))
nverts, nfaces = len(bm.verts), len(bm.faces)
bm.free()

# ------------------------------------------------------------------------------------------------
# Sollumz の描画物にする
# ------------------------------------------------------------------------------------------------
SZ = next(k for k in bpy.context.preferences.addons.keys() if k.endswith("sollumz"))
prefs = bpy.context.preferences.addons[SZ].preferences

mesh_obj = bpy.data.objects.new(NAME, mesh)
bpy.context.scene.collection.objects.link(mesh_obj)

import importlib
shader_mod = importlib.import_module(SZ + ".ydr.shader_materials")
mat_mod = importlib.import_module(SZ + ".ydr.operators.materials")
helper = importlib.import_module(SZ + ".tools.drawablehelper")

mat = shader_mod.create_shader("default.sps")
mesh.materials.append(mat)
mat_mod.post_create_shader_update_object(mesh_obj, mat)

img = bpy.data.images.load(str(TEX_DIR / "retro_handheld_prop_diff.png"))
img.name = "retro_handheld_prop_diff"
mat.node_tree.nodes["DiffuseSampler"].image = img
mat.name = NAME

for node in mat.node_tree.nodes:
    if hasattr(node, "texture_properties"):
        node.texture_properties.embedded = False         # 画像は ytd(別ファイル)に入れる

# 頂点色は白(色合いを変えない)
for attr in mesh.color_attributes:
    for d in attr.data:
        d.color = (1.0, 1.0, 1.0, 1.0)

drawable = helper.convert_obj_to_drawable(mesh_obj)
drawable.name = NAME
print("CHK drawable:", drawable.name, "sollum_type", drawable.sollum_type, "children", [c.name for c in drawable.children])
print("CHK mesh: verts", nverts, "faces", nfaces, "uv", [u.name for u in mesh.uv_layers], "colors", [c.name for c in mesh.color_attributes])
print("CHK shader:", mat.shader_properties.filename, "images:", [n.image.name for n in mat.node_tree.nodes if getattr(n, "image", None)])

# ---- 書き出し ----
es = prefs.export_settings
es.target_versions = {"GEN8"}
es.target_formats = {"CWXML"}
es.limit_to_selected = True
es.exclude_skeleton = False
bpy.ops.object.select_all(action="DESELECT")
drawable.select_set(True)
bpy.context.view_layer.objects.active = drawable
print("CHK export:", bpy.ops.sollumz.export_assets(directory=str(OUT)))

(OUT / "bbox.txt").write_text(
    f"{bbox_min.x:.6f} {bbox_min.y:.6f} {bbox_min.z:.6f} {bbox_max.x:.6f} {bbox_max.y:.6f} {bbox_max.z:.6f}\n", encoding="utf-8")

# ---- 確認用の画像(Workbench で、テクスチャつき) ----
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"
sc.display.shading.color_type = "TEXTURE"
sc.render.resolution_x, sc.render.resolution_y = 900, 600
sc.render.film_transparent = False
sc.world = bpy.data.worlds.new("w")
sc.world.color = (0.12, 0.12, 0.14)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.type = "ORTHO"
cam.data.ortho_scale = 0.19

for name, loc, rot in (("top", (0, 0, 0.5), (0, 0, 0)),
                       ("angle", (0.25, -0.35, 0.3), (math.radians(60), 0, math.radians(35))),
                       ("side", (0, -0.5, 0.0), (math.radians(90), 0, 0))):
    cam.location = loc
    cam.rotation_euler = rot
    sc.render.filepath = str(OUT / f"preview_{name}.png")
    bpy.ops.render.render(write_still=True)
    print("CHK preview", name)

print("CHK done")
