-- retro_console / server / cart.lua
-- TIC-80 のカートリッジ(.tic)を、「担当ごとの部品」に分け、また 1 本に合成する(共同開発で、担当別に保存するため)。
-- ここだけが .tic の中身(チャンク)の形を知っている。他は、base64 の文字列として受け渡すだけ。
--
-- 【.tic の形】(TIC-80 v1.4.1 の src/cart.c で確認)
--   チャンクの並び。1 つのチャンク = 見出し 4 バイト + 中身。
--   見出し: byte0 = 種類(下位 5 ビット) | バンク(上位 3 ビット << 5)、byte1-2 = 中身のサイズ(リトルエンディアン 16 ビット)、byte3 = 予約。
--   サイズ 0 は、種類が CODE(5)/ BINARY(19)のときだけ「65536 バイト」の意味(それ以外は 0 バイト)。
--   保存の順序は、TIC-80 が決めている: バンクごとに [DEFAULT または (PALETTE, WAVEFORM)]、TILES、SPRITES、MAP、SAMPLES、PATTERNS、MUSIC、FLAGS、SCREEN。そのあと BINARY、CODE、LANG。
--   読み込みは、PALETTE と DEFAULT を先に読み、残りは順序に依らない。
--   **DEFAULT(17)** = 「パレットが Sweetie16 で、波形が初期値」のときだけ TIC-80 が書く印(中身なし)。パレット(絵)と波形(音)の両方にまたがるので、
--   分けるときに、明示的な PALETTE / WAVEFORM に展開する(初期値の中身を入れる)。読み込みは、どちらでも同じ結果になる。
--
-- 【担当(部品)】
--   code  = CODE(5) CODE_ZIP(16) BINARY(19) LANG(20) と、その他(0, 7, 8, 11 など)
--   gfx   = TILES(1) SPRITES(2) COVER_DEP(3) MAP(4) FLAGS(6) PALETTE(12) SCREEN(18)
--   sound = SAMPLES(9) WAVEFORM(10) PATTERNS_DEP(13) MUSIC(14) PATTERNS(15)

Cart = {}

Cart.PARTS = { 'code', 'gfx', 'sound' }

Cart.LABEL = { code = _U('コード'), gfx = _U('絵とマップ'), sound = _U('音') }
Cart.ROLE_LABEL = { code = _U('プログラマー'), gfx = _U('グラフィック'), sound = _U('サウンド') }

local TYPE_PART = {
    [1] = 'gfx', [2] = 'gfx', [3] = 'gfx', [4] = 'gfx', [6] = 'gfx', [12] = 'gfx', [18] = 'gfx',
    [9] = 'sound', [10] = 'sound', [13] = 'sound', [14] = 'sound', [15] = 'sound',
    [5] = 'code', [16] = 'code', [19] = 'code', [20] = 'code',
}

local CHUNK_PALETTE, CHUNK_WAVEFORM, CHUNK_DEFAULT = 12, 10, 17

-- DEFAULT の展開に使う初期値(src/cart.c の Sweetie16 と Waveforms。どちらも 48 バイト)
local SWEETIE16 = string.char(0x1a, 0x1c, 0x2c, 0x5d, 0x27, 0x5d, 0xb1, 0x3e, 0x53, 0xef, 0x7d, 0x57, 0xff, 0xcd, 0x75, 0xa7, 0xf0, 0x70, 0x38, 0xb7, 0x64, 0x25, 0x71, 0x79, 0x29, 0x36, 0x6f, 0x3b, 0x5d, 0xc9, 0x41, 0xa6, 0xf6, 0x73, 0xef, 0xf7, 0xf4, 0xf4, 0xf4, 0x94, 0xb0, 0xc2, 0x56, 0x6c, 0x86, 0x33, 0x3c, 0x57)
local WAVEFORMS = string.char(0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0x10, 0x32, 0x54, 0x76, 0x98, 0xba, 0xdc, 0xfe, 0xef, 0xcd, 0xab, 0x89, 0x67, 0x45, 0x23, 0x01, 0x10, 0x32, 0x54, 0x76, 0x98, 0xba, 0xdc, 0xfe, 0x10, 0x32, 0x54, 0x76, 0x98, 0xba, 0xdc, 0xfe)

-- ---- base64(純 Lua。FiveM の Lua にはビット演算がある)---------------------------------------------------------
-- サーバーの負荷を抑えるための作り(2026-12-05。上限(300KB)の作品で、以前の約 4 分の 1 の時間):
--   * 3 バイトごとに文字列を作らず、数字の表にためて、まとめて string.char にする(decode)。
--   * 12 ビット = 2 文字の表(4096 通り)を使い、1 文字ずつの連結をやめる(encode)。
--   * 大きいデータは、SLICE_STEPS 回ごとに Wait(0) で、ほかの処理に順番を譲る(1 回に占有するのは数 ms まで)。
--     ※ イベント・コールバック・スレッドの中で呼ぶこと(Wait は、そこでしか使えない)。小さいデータは、譲らない。

local B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local REV = {}
local E12 = {}                    -- 0..4095 → 2 文字
local byte, char, unpack, concat = string.byte, string.char, table.unpack, table.concat
local SLICE_STEPS = 12288         -- 約 48KB(base64 で 64KB)ごとに順番を譲る

for i = 1, 64 do
    REV[B64:byte(i)] = i - 1
end

REV[61] = 0                       -- '='

for i = 0, 63 do
    for j = 0, 63 do
        E12[i * 64 + j] = B64:sub(i + 1, i + 1) .. B64:sub(j + 1, j + 1)
    end
end

local function yield()
    if Wait then
        Wait(0)
    end
end

-- base64 → バイト列。形式が不正なら nil
function Cart.decode(s)
    if type(s) ~= 'string' or #s == 0 or #s % 4 ~= 0 or s:find('[^%w%+/=]') then
        return nil
    end

    local pad = (s:sub(-2) == '==') and 2 or ((s:sub(-1) == '=') and 1 or 0)
    local out, n, buf, bn, steps = {}, 0, {}, 0, 0

    for i = 1, #s, 4 do
        local a, b, c, d = byte(s, i, i + 3)
        local v = REV[a] << 18 | REV[b] << 12 | REV[c] << 6 | REV[d]
        buf[bn + 1], buf[bn + 2], buf[bn + 3] = v >> 16, (v >> 8) & 255, v & 255
        bn = bn + 3
        steps = steps + 1

        if bn >= 3072 then                          -- 3072 バイトごとに文字列にする
            n = n + 1
            out[n] = char(unpack(buf, 1, bn))
            bn = 0

            if steps >= SLICE_STEPS then
                steps = 0
                yield()
            end
        end
    end

    if bn > 0 then
        n = n + 1
        out[n] = char(unpack(buf, 1, bn))
    end

    local bytes = concat(out)
    return bytes:sub(1, #bytes - pad)
end

-- バイト列 → base64
function Cart.encode(bytes)
    local out, n, steps = {}, 0, 0
    local len = #bytes
    local full = len - len % 3

    for i = 1, full, 3 do
        local a, b, c = byte(bytes, i, i + 2)
        local v = a << 16 | b << 8 | c
        out[n + 1], out[n + 2] = E12[v >> 12], E12[v & 4095]
        n = n + 2
        steps = steps + 1

        if steps >= SLICE_STEPS then
            steps = 0
            yield()
        end
    end

    local rest = len - full

    if rest == 1 then
        local a = byte(bytes, full + 1)
        local v = a << 16
        out[n + 1] = E12[v >> 12]
        out[n + 2] = '=='
    elseif rest == 2 then
        local a, b = byte(bytes, full + 1, full + 2)
        local v = a << 16 | b << 8
        local c3 = (v >> 6) & 63
        out[n + 1] = E12[v >> 12]
        out[n + 2] = B64:sub(c3 + 1, c3 + 1) .. '='
    end

    return concat(out)
end

-- ---- チャンク -----------------------------------------------------------------------------------------------

-- バイト列 → チャンクの配列 { type, bank, size, raw(見出しを含む全体), payload }。壊れていれば nil と理由
function Cart.chunks(bytes)
    local list, pos, len = {}, 1, #bytes

    while pos <= len do
        if pos + 3 > len then
            return nil, _U('見出しが途中で切れています')
        end

        local b0, size = bytes:byte(pos), string.unpack('<I2', bytes, pos + 1)
        local ctype, bank = b0 & 31, b0 >> 5

        if size == 0 and (ctype == 5 or ctype == 19) then
            size = 65536
        end

        if pos + 3 + size > len then
            return nil, _U('中身が途中で切れています')
        end

        list[#list + 1] = { type = ctype, bank = bank, size = size, raw = bytes:sub(pos, pos + 3 + size), payload = bytes:sub(pos + 4, pos + 3 + size) }
        pos = pos + 4 + size
    end

    return list
end

-- 見出しを作る(サイズは 65535 まで。CODE/BINARY の 65536 は 0 で表す)
local function chunkRaw(ctype, bank, payload)
    local size = #payload

    if size == 65536 and (ctype == 5 or ctype == 19) then
        size = 0
    end

    return string.char(ctype | (bank << 5)) .. string.pack('<I2', size) .. string.char(0) .. payload
end

-- ---- 分割・合成 ---------------------------------------------------------------------------------------------

-- 1 本のカートリッジ(base64)を、担当ごとの部品(base64。その担当のチャンクをつないだもの)に分ける。DEFAULT は、PALETTE と WAVEFORM に展開する。
-- 戻り値: { code = b64, gfx = b64, sound = b64 }(チャンクが 1 つも無い担当は '' 空文字列)。壊れていれば nil と理由
function Cart.split(b64)
    local bytes = Cart.decode(b64)

    if not bytes then
        return nil, _U('base64 が不正です')
    end

    local list, why = Cart.chunks(bytes)

    if not list then
        return nil, why
    end

    local parts = { code = {}, gfx = {}, sound = {} }

    for _, c in ipairs(list) do
        if c.type == CHUNK_DEFAULT then
            table.insert(parts.gfx, chunkRaw(CHUNK_PALETTE, c.bank, SWEETIE16))
            table.insert(parts.sound, chunkRaw(CHUNK_WAVEFORM, c.bank, WAVEFORMS))
        else
            local part = TYPE_PART[c.type] or 'code'
            table.insert(parts[part], c.raw)
        end
    end

    local out = {}

    for _, p in ipairs(Cart.PARTS) do
        local joined = table.concat(parts[p])
        out[p] = (#joined > 0) and Cart.encode(joined) or ''
    end

    return out
end

-- 担当ごとの部品(base64)を、1 本のカートリッジ(base64)に合成する。順序は、絵 → 音 → コード(TIC-80 の保存の順序に近い。読み込みは順序に依らない)
function Cart.merge(parts)
    local pieces = {}

    for _, p in ipairs({ 'gfx', 'sound', 'code' }) do
        local data = parts[p]

        if data and data ~= '' then
            local bytes = Cart.decode(data)

            if not bytes then
                return nil, (_U('%s の部品が壊れています')):format(p)
            end

            pieces[#pieces + 1] = bytes
        end
    end

    return Cart.encode(table.concat(pieces))
end

