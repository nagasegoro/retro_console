"""テンプレート(ベースゲーム)のカートリッジ(.tic)を作る部品。ブラウザ不要。

カートの形(TIC-80 v1.4.1 の src/cart.c で確認済み。server/cart.lua の冒頭にも説明): 「チャンク」の並び。1 つ = 見出し 4 バイト + 中身。
  見出し: byte0 = (バンク << 5) | 種類、byte1-2 = 中身のバイト数(リトルエンディアン)、byte3 = 0。末尾の 0 は省いて保存する(TIC-80 もそうしている)。
  種類: 1 = TILES(タイル 256 枚 × 32 バイト) / 4 = MAP(240×136 バイト) / 5 = CODE / 6 = FLAGS(512 バイト) / 9 = SAMPLES(効果音 64 個 × 66 バイト)
        14 = MUSIC(トラック 8 本 × 51 バイト) / 15 = PATTERNS(パターン 60 個 × 64 行 × 3 バイト) / 17 = DEFAULT(「パレット = Sweetie16、波形 = 初期値」の印)

ここで作るもの(絵はすべて、このリソースのために描いた、オリジナルの絵):
  tiles    : { 番号: 8 行の文字列 }。1 文字 = 色(0-9 a-f。'.' = 0 = すきま)。左上が (0,0)。
  map_rows : 文字の並び + 凡例(文字 → タイル番号)
  sfx(...) : 効果音 1 つぶん(66 バイト)
  music    : 簡単な曲(トラック + パターン)
コード: src/<id>.lua。行頭が `--ja ` の行は日本語の版だけ、`--en ` の行は英語の版だけに残る(その印は取る)。日本語は、ひらがな・カタカナ・記号・英数字だけ
  (TIC-80 のエディタは漢字を出せない)。使えない字があると、ここで止まる。
"""
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'tic80' / 'kana8'))
from kana8 import encode_char  # noqa: E402

T_TILES, T_MAP, T_CODE, T_FLAGS, T_SAMPLES, T_MUSIC, T_PATTERNS, T_DEFAULT = 1, 4, 5, 6, 9, 14, 15, 17


def chunk(typ, data, bank=0):
    data = bytes(data)

    if typ != T_CODE:
        data = data.rstrip(b'\0')       # 末尾の 0 は省く(TIC-80 と同じ)。0 バイトになる部品は、書かない

        if not data:
            return b''

    if len(data) > 65535:
        raise ValueError('chunk %d too big: %d' % (typ, len(data)))

    return bytes([typ | (bank << 5), len(data) & 255, len(data) >> 8, 0]) + data


# ---- 絵 ----------------------------------------------------------------------------------------------------------------

def _px(c):
    return 0 if c == '.' else int(c, 16)


def tile_bytes(rows):
    assert len(rows) == 8 and all(len(r) == 8 for r in rows), rows
    out = []

    for r in rows:
        for x in range(0, 8, 2):
            out.append(_px(r[x]) | (_px(r[x + 1]) << 4))      # 左のドットが、下位 4 ビット

    return bytes(out)


def tiles_chunk(tiles):
    data = bytearray(256 * 32)

    for idx, rows in tiles.items():
        assert 0 <= idx < 256
        data[idx * 32:idx * 32 + 32] = tile_bytes(rows)

    return chunk(T_TILES, data)


def sprite_block(art, w, h):
    """w×h タイル(1 タイル 8x8)の絵(文字の並び。幅 w*8、高さ h*8)を、タイルの列(左上から右へ、下へ)に切る"""
    assert len(art) == h * 8 and all(len(r) == w * 8 for r in art), (len(art), [len(r) for r in art])
    return [[row[tx * 8:tx * 8 + 8] for row in art[ty * 8:ty * 8 + 8]] for ty in range(h) for tx in range(w)]


def flags_chunk(flags):
    data = bytearray(512)

    for idx, v in flags.items():
        data[idx] = v

    return chunk(T_FLAGS, data)


def map_chunk(rows, legend, origin=(0, 0)):
    """rows = 文字列のリスト(1 文字 = 1 マス)。legend = { 文字: タイル番号 }。' ' や未登録の文字 = 0"""
    data = bytearray(240 * 136)
    ox, oy = origin

    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            data[(oy + y) * 240 + ox + x] = legend.get(ch, 0)

    return chunk(T_MAP, data)


# ---- 音 ----------------------------------------------------------------------------------------------------------------

def sfx(volumes, wave=0, pitches=None, chords=None, note=0, octave=4, speed=0, loops=None):
    """効果音 1 つ(66 バイト)。volumes = 30 コマぶんの音量(0-15。短ければ 0 で埋める)。pitches = 各コマの音程のずれ(-8..7)。
    note = 0(ド)..11、octave = 0..7。loops = { 'volume': (開始, 長さ), ... }(省略可)"""
    data = bytearray(66)
    n = len(volumes)

    for i in range(30):
        v = volumes[i] if i < n else 0
        p = (pitches[i] if pitches and i < len(pitches) else 0) & 15
        c = chords[i] if chords and i < len(chords) else 0
        data[i * 2] = (v & 15) | ((wave & 15) << 4)
        data[i * 2 + 1] = (c & 15) | (p << 4)

    data[60] = (octave & 7) | ((speed & 7) << 4)
    data[61] = note & 15

    for k, key in enumerate(('wave', 'volume', 'chord', 'pitch')):
        if loops and key in loops:
            start, size = loops[key]
            data[62 + k] = (start & 15) | ((size & 15) << 4)

    return bytes(data)


def samples_chunk(samples):
    data = bytearray(64 * 66)

    for idx, s in samples.items():
        assert len(s) == 66
        data[idx * 66:idx * 66 + 66] = s

    return chunk(T_SAMPLES, data)


NOTE_NAMES = {'C': 0, 'C#': 1, 'D': 2, 'D#': 3, 'E': 4, 'F': 5, 'F#': 6, 'G': 7, 'G#': 8, 'A': 9, 'A#': 10, 'B': 11}


def _note(text):
    """'C-4' / 'F#3' → (note 0-11, octave)。'---' = 休み(None)"""
    if text in ('---', '...', ''):
        return None

    name = text[:-1].rstrip('-')
    return NOTE_NAMES[name], int(text[-1])


def music_chunks(tracks, patterns):
    """patterns = { 番号(1-60): [64 行。(音 'C-4', 効果音の番号) か None] }
    tracks = { 0-7: { 'frames': [[ch0, ch1, ch2, ch3 のパターン番号(0 = なし)] × 最大 16], 'tempo': 150, 'speed': 6, 'rows': 64 } }"""
    pat = bytearray(60 * 64 * 3)

    for pno, rows in patterns.items():
        assert 1 <= pno <= 60 and len(rows) <= 64
        base = (pno - 1) * 64 * 3

        for r, row in enumerate(rows):
            if row is None:
                continue

            text, sfx_id = row
            n = _note(text)
            b = base + r * 3

            if n is None:                       # 休み
                pat[b] = 1                      # NoteStop
                continue

            note, octave = n
            pat[b] = 4 + note                   # NoteStart + 半音
            pat[b + 1] = ((sfx_id >> 5) & 1) << 7
            pat[b + 2] = (sfx_id & 31) | ((octave & 7) << 5)

    trk = bytearray(8 * 51)

    for tno, t in tracks.items():
        b = tno * 51

        for f, chans in enumerate(t['frames']):
            v = 0

            for c, p in enumerate(chans):
                v |= (p & 63) << (6 * c)

            trk[b + f * 3:b + f * 3 + 3] = v.to_bytes(3, 'little')

        trk[b + 48] = (t.get('tempo', 150) - 150) & 255          # 150 からの差
        trk[b + 49] = (64 - t.get('rows', 64)) & 255              # 64 行からの差
        trk[b + 50] = (t.get('speed', 6) - 6) & 255               # 6 からの差

    return chunk(T_PATTERNS, pat) + chunk(T_MUSIC, trk)


# ---- 曲を作る(コード進行と音階から、ベース・伴奏・メロディの 3 パート)------------------------------------------------------

NOTE_LIST = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']
SCALES = {'major': [0, 2, 4, 5, 7, 9, 11], 'minor': [0, 2, 3, 5, 7, 8, 10]}

LEAD, BASS, ARP = 8, 9, 10          # 曲に使う楽器(効果音の番号)

INSTRUMENTS = {
    LEAD: sfx([11, 11, 10, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1], wave=0),
    BASS: sfx([13, 13, 12, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2], wave=1),
    ARP: sfx([7, 6, 5, 4, 3, 2, 1], wave=0),
}


def _name(semitone, octave):
    octave += semitone // 12
    return '%s%s%d' % (NOTE_LIST[semitone % 12], '' if '#' in NOTE_LIST[semitone % 12] else '-', octave)


def tune(seed, root='C', mode='major', prog=(0, 4, 5, 3), rows=32, tempo=150, speed=6, lead_octave=5, busy=0.55):
    """簡単な曲。prog = 和音の進行(音階の何番目か。0 = 1 番目)。1 つの和音が 1 つのパターン(rows 行)。戻り値 = music_chunks に渡す (tracks, patterns)。
    seed が同じなら、いつも同じ曲になる。busy = メロディの音の多さ(0〜1)"""
    import random
    rng = random.Random(seed)
    scale = SCALES[mode]
    root_semi = NOTE_NAMES[root]
    patterns, frames = {}, []

    for f, deg in enumerate(prog):
        chord_root = root_semi + scale[deg % 7]
        triad = [chord_root, root_semi + scale[(deg + 2) % 7] + (12 if scale[(deg + 2) % 7] < scale[deg % 7] else 0), root_semi + scale[(deg + 4) % 7] + (12 if scale[(deg + 4) % 7] < scale[deg % 7] else 0)]
        bass, arp, lead = [None] * rows, [None] * rows, [None] * rows
        step = rows // 8

        for i in range(0, rows, step * 2):                         # ベース: 1 拍ごとに、和音の根っこ(ときどき 5 度)
            bass[i] = (_name(chord_root, 2), BASS)
            if i + step < rows:
                bass[i + step] = (_name(triad[2] if rng.random() < 0.3 else chord_root, 2), BASS)

        for i in range(0, rows, max(1, step // 2)):               # 伴奏: 和音の音を、順番に
            arp[i] = (_name(triad[(i // max(1, step // 2)) % 3], 4), ARP)

        pool = [root_semi + sc + 12 * o for o in (0, 1) for sc in scale] + triad
        cur = triad[0] + 12
        for i in range(0, rows, step // 2 if step >= 2 else 1):
            if rng.random() < busy:
                options = sorted(pool, key=lambda n: abs(n - cur) + rng.random() * 4)[:4]
                cur = rng.choice(options)
                lead[i] = (_name(cur, lead_octave - 1), LEAD)
        lead[0] = (_name(triad[rng.randrange(3)] + 12, lead_octave - 1), LEAD)

        base = f * 3 + 1
        patterns[base], patterns[base + 1], patterns[base + 2] = bass, arp, lead
        frames.append([base, base + 1, base + 2, 0])

    return {0: {'frames': frames, 'tempo': tempo, 'speed': speed, 'rows': rows}}, patterns


# ---- コード ------------------------------------------------------------------------------------------------------------

MAX_PX = 226          # コードエディタの 1 行の幅(240 - 左の余白 7 より、すこし小さく)。英数字 6 ドット、カナ 8 ドット、タブ 4 マス = 24 ドット


def _text_px(text):
    w = 0

    for ch in text:
        if ch == chr(9):
            w += 24
            continue

        b = encode_char(ch)

        if len(b) == 1 and b[0] >= 0x80:
            w += 0 if b[0] in (0xF8, 0xF9) else 8       # 濁点・半濁点は、直前の字に重ねて描く
        elif len(b) == 2:
            w += 8
        else:
            w += 6

    return w


def wrap_comment(line):
    """説明(コメント)だけの行が、エディタの幅より長いとき、空白のところで折り返す(続きの行にも、同じ字下げと「-- 」をつける)。コードの行は、そのまま"""
    stripped = line.lstrip()

    if not stripped.startswith('--') or _text_px(line) <= MAX_PX:
        return [line]

    indent = line[:len(line) - len(stripped)]
    body = stripped[2:]
    lead = body[:len(body) - len(body.lstrip(' '))]           # 「--」のあとの空白(そろえ方)
    words = body.lstrip(' ').split(' ')

    if len(words) < 2:
        return [line]

    head = indent + '--' + lead
    cont = indent + '--' + (' ' if lead == '' else lead)
    lines, cur = [], head

    for w in words:
        trial = cur + ('' if cur in (head, cont) else ' ') + w

        if _text_px(trial) > MAX_PX and cur not in (head, cont):
            lines.append(cur)
            cur = cont + w
        else:
            cur = trial

    lines.append(cur)
    return lines


def code_bytes(source, lang, name):
    """言語ごとの行を選ぶ。日本語の字は、カナのコードページ(0x80-0xFF)にする。使えない字があれば止まる。
      `--ja 文` / `--en 文`(行頭か、字下げのあと): その言語の版だけに残る(印は取る)
      `コード  --ja -- 説明` / `コード  --en -- 説明`: 行の終わりの説明。その言語の版には「コード  -- 説明」、別の言語の版には「コード」だけ"""
    out = bytearray()

    for no, line in enumerate(source.splitlines(), 1):
        m = re.match(r'^(\s*)--(ja|en) (.*)$', line)

        if m:
            if m.group(2) != lang:
                continue

            line = m.group(1) + m.group(3)
        else:
            m = re.match(r'^(.*\S)\s+--(ja|en) (.*)$', line)

            if m:
                line = m.group(1) + ('  ' + m.group(3) if m.group(2) == lang else '')

        for ch in line:
            if not encode_char(ch):
                raise ValueError('%s:%d: 使えない字「%s」(U+%04X)。TIC-80 に出せるのは、ひらがな・カタカナ・記号・英数字だけです: %s' % (name, no, ch, ord(ch), line))

        for piece in wrap_comment(line):
            for ch in piece:
                out += bytes(encode_char(ch))

            out += b'\n'

    return bytes(out)


def read_chunks(cart):
    """カートのバイト列 → [(種類, バンク, 中身)]"""
    out, pos = [], 0

    while pos + 4 <= len(cart):
        size = cart[pos + 1] | (cart[pos + 2] << 8)

        if (cart[pos] & 31) in (T_CODE, 19) and size == 0:
            size = 65536

        out.append((cart[pos] & 31, cart[pos] >> 5, cart[pos + 4:pos + 4 + size]))
        pos += 4 + size

    return out


def verify(cart, tiles, map_rows, legend):
    """作ったカートを読み戻して、絵(タイル)・マップ・コードが、元の指定どおりに入っているか確かめる。違えば止まる(同じ名前の部品を上書きして、全部のドットが同じ色になった、のような取り違えを防ぐ)"""
    by = {t: d for t, _, d in read_chunks(cart)}

    if tiles:
        data = by.get(T_TILES, b'')

        for idx, rows in tiles.items():
            got = data[idx * 32:idx * 32 + 32].ljust(32, b'\0')

            if got != tile_bytes(rows):
                raise ValueError('タイル %d が、元の絵と違います(カートに入った絵が壊れています)' % idx)

            decoded = ['%x%x' % ((got[y * 4 + x] & 15), (got[y * 4 + x] >> 4)) for y in range(8) for x in range(4)]
            flat = ''.join(decoded)
            want = ''.join(('0' if c == '.' else c.lower()) for r in rows for c in r)

            if flat != want:
                raise ValueError('タイル %d: 読み戻した絵が、元と違います' % idx)

    if map_rows:
        data = by.get(T_MAP, b'').ljust(240 * 136, b'\0')

        for y, row in enumerate(map_rows):
            for x, ch in enumerate(row):
                if data[y * 240 + x] != (legend or {}).get(ch, 0):
                    raise ValueError('マップの (%d, %d) が、元と違います' % (x, y))

    if T_CODE not in by or len(by[T_CODE]) == 0:
        raise ValueError('コードが入っていません')


def build(tpl_id, lua_path, tiles=None, tile_map=None, map_rows=None, legend=None, flags=None, samples=None, music=None, langs=('ja', 'en')):
    """src/<id>.lua と絵・音から、言語ごとのカートを作って、{ 'ja': bytes, 'en': bytes } で返す"""
    source = Path(lua_path).read_text(encoding='utf-8')
    base = chunk(T_DEFAULT, b'\1')           # 空のまま書くと、0 バイトで消える。印だけ置く
    base = bytes([T_DEFAULT, 0, 0, 0])
    body = b''

    if tiles:
        body += tiles_chunk(tiles)

    if map_rows:
        body += map_chunk(map_rows, legend or {})

    if flags:
        body += flags_chunk(flags)

    if samples:
        body += samples_chunk(samples)

    if music:
        body += music_chunks(*music)

    carts = {}

    for lang in langs:
        code = code_bytes(source, lang, Path(lua_path).name)

        if len(code) > 65535:
            raise ValueError('%s: コードが大きすぎます(%d バイト)' % (tpl_id, len(code)))

        carts[lang] = base + body + chunk(T_CODE, code)
        verify(carts[lang], tiles, map_rows, legend)

    return carts
