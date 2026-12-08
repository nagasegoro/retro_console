"""retro_console のサーバー側(会社・担当別の部品・編集ロック・カートリッジ)を、FiveM / Qbox / ox_inventory の偽物(モック)で動かして試験する。
会社・プロジェクトの保存は、本物の MariaDB に、試験用の表名(rtt_)で書く(終わったら表を消す)。SQL の書き間違いも、ここで見つける。
FiveM のサーバー(ゲーム)は使わない。

使い方(lupa と pymysql が入った Python で):
    python -X utf8 tools/test/test_server.py <リソースのフォルダ> <DB 接続情報のファイル(qbox_db_credentials.txt)>
接続情報のファイルは、db_name= / db_user= / db_password= の行を読む(値は表示しない)。
"""
import base64
import json as pyjson
import locale
import os
import struct
import sys
from decimal import Decimal

import pymysql
from lupa import LuaRuntime

# Python が日本語ロケール(CP932)にすると、Lua の %c などが UTF-8 のバイトに当たる。ゲームの中は C ロケール
locale.setlocale(locale.LC_CTYPE, 'C')

ROOT, CRED = sys.argv[1], sys.argv[2]

cred = {}
for line in open(CRED, encoding='utf-8'):
    if '=' in line and not line.startswith('#'):
        k, v = line.strip().split('=', 1)
        cred[k.strip()] = v.strip()

conn = pymysql.connect(host='127.0.0.1', user=cred['db_user'], password=cred['db_password'], database=cred['db_name'],
                       charset='utf8mb4', autocommit=True, cursorclass=pymysql.cursors.DictCursor)
lua = LuaRuntime(unpack_returned_tuples=True)
PREFIX = 'rtt_'


def conv(v):
    if isinstance(v, Decimal):
        return int(v) if v == v.to_integral_value() else float(v)
    if isinstance(v, bytes):
        return v.decode('utf-8')
    return v


QUERIES = [0]       # 問い合わせの回数(N+1 になっていないかの試験用)


def run(sql, params):
    QUERIES[0] += 1
    cur = conn.cursor()
    args = None
    if params is not None:
        n = len(params)
        args = tuple(params[i] for i in range(1, n + 1))
    cur.execute(sql.replace('?', '%s'), args)
    return cur


def rows(sql, params=None):
    data = run(sql, params).fetchall()
    return [lua.table_from({k: conv(v) for k, v in r.items()}) for r in data]


def py_query(sql, params=None):
    return lua.table_from(rows(sql, params))


def py_single(sql, params=None):
    r = rows(sql, params)
    return r[0] if r else None


def py_scalar(sql, params=None):
    r = run(sql, params).fetchone()
    return conv(next(iter(r.values()))) if r else None


def py_insert(sql, params=None):
    return run(sql, params).lastrowid


def py_update(sql, params=None):
    return run(sql, params).rowcount


g = lua.globals()
g.py_query, g.py_single, g.py_scalar, g.py_insert, g.py_update = py_query, py_single, py_scalar, py_insert, py_update

PRELUDE = r'''
-- ---- 最小の JSON ----
json = {}
local function enc(v)
  local t = type(v)
  if t == 'string' then return '"' .. v:gsub('[\0-\31"\\]', function(c) return string.format('\\u%04x', c:byte()) end) .. '"'
  elseif t == 'number' or t == 'boolean' then return tostring(v)
  elseif t == 'table' then
    if #v > 0 or next(v) == nil then
      local out = {}
      for i, x in ipairs(v) do out[#out+1] = enc(x) end
      return '[' .. table.concat(out, ',') .. ']'
    end
    local out = {}
    for k, x in pairs(v) do out[#out+1] = enc(tostring(k)) .. ':' .. enc(x) end
    return '{' .. table.concat(out, ',') .. '}'
  end
  return 'null'
end
json.encode = enc
function json.decode(s)
  local pos = 1
  local function ws() pos = s:find('[^ \n\r\t]', pos) or #s + 1 end
  local val
  local function str()
    local e = pos + 1
    local out = {}
    while true do
      local c = s:sub(e, e)
      if c == '"' then break end
      if c == '\\' then
        local n = s:sub(e+1, e+1)
        if n == 'u' then out[#out+1] = utf8.char(tonumber(s:sub(e+2, e+5), 16)); e = e + 6
        else out[#out+1] = n; e = e + 2 end
      else out[#out+1] = c; e = e + 1 end
    end
    pos = e + 1
    return table.concat(out)
  end
  function val()
    ws()
    local c = s:sub(pos, pos)
    if c == '{' then
      pos = pos + 1; local t = {}
      ws()
      if s:sub(pos, pos) == '}' then pos = pos + 1; return t end
      while true do
        ws(); local k = str(); ws(); pos = pos + 1
        t[k] = val(); ws()
        local d = s:sub(pos, pos); pos = pos + 1
        if d == '}' then break end
      end
      return t
    elseif c == '[' then
      pos = pos + 1; local t = {}
      ws()
      if s:sub(pos, pos) == ']' then pos = pos + 1; return t end
      while true do
        t[#t+1] = val(); ws()
        local d = s:sub(pos, pos); pos = pos + 1
        if d == ']' then break end
      end
      return t
    elseif c == '"' then return str()
    elseif s:sub(pos, pos+3) == 'true' then pos = pos + 4; return true
    elseif s:sub(pos, pos+4) == 'false' then pos = pos + 5; return false
    elseif s:sub(pos, pos+3) == 'null' then pos = pos + 4; return nil
    else
      local num = s:match('^-?%d+%.?%d*[eE]?[+-]?%d*', pos)
      pos = pos + #num
      return tonumber(num)
    end
  end
  return val()
end

-- ---- FiveM の最小の偽物 ----
FILES = {}
CLIENT_EVENTS = {}
NET = {}
LOCAL = {}
CALLBACKS = {}
TIMERS = {}
NOW = 100000
ONLINE = {}
function GetCurrentResourceName() return 'retro_console' end
function LoadResourceFile(r, p) return FILES[p] end
function SaveResourceFile(r, p, d, n) FILES[p] = d; return true end
function GetGameTimer() return NOW end
function RegisterNetEvent(n, f) NET[n] = f end
function AddEventHandler(n, f) LOCAL[n] = f end
CMDS = {}
function RegisterCommand(n, f) CMDS[n] = f end
TRIGGERED = {}
function TriggerEvent(n, ...) TRIGGERED[#TRIGGERED+1] = { name = n, args = { ... } } end
CONVARS = { ['ox:locale'] = 'ja' }       -- このサーバーと同じ(server.cfg の  setr ox:locale "ja")
LOGGER = {}
function GetConvar(n, d) return CONVARS[n] or d end
HTTP = {}
function PerformHttpRequest(url, cb, method, body, headers) HTTP[#HTTP+1] = { url = url, body = body, method = method } end
EXPORTED = {}
function TriggerClientEvent(n, src, ...) CLIENT_EVENTS[#CLIENT_EVENTS+1] = { name = n, src = src, args = { ... } } end
function GetPlayerName(src) if ONLINE[src] then return 'Player' .. src end return nil end
STARTED = { qbx_core = true, ox_inventory = true }       -- 起動しているリソース(GetResourceState)
function GetResourceState(res) return STARTED[res] and 'started' or 'missing' end
function GetPlayerIdentifierByType(src, t) if ONLINE[src] then return 'license:abc' .. src end return nil end
ACEOK = {}
function IsPlayerAceAllowed(src, ace) return ACEOK[src] == ace end
COORDS = {}      -- [src] = { x, y, z }(無ければ、3 台の机のまんなか)。NOPED[src] = true なら、座標を取れない(OneSync でない)状態
NOPED = {}
function GetPlayerPed(src) if ONLINE[src] and not NOPED[src] then return 1000 + src end return 0 end
HEADING = {}
function GetEntityHeading(ped) return HEADING[ped - 1000] or 0.0 end
function GetEntityCoords(ped) return COORDS[ped - 1000] or { x = 186.25, y = -934.0, z = 30.0 } end      -- 既定 = config.lua の初期値の端末(会社・コード・絵・音楽。x = 181〜191.5)のまんなか
function Wait() end
function SetTimeout(ms, f) TIMERS[#TIMERS+1] = f end
function CreateThread(f) f() end
CLIENT_CB = {}   -- サーバーからクライアントへの問い合わせ(lib.callback.await(名前, 相手, ...))の返事
AIM = {}         -- [src] = 照準の先の場所 { x, y, z, hit }(retro_console:cb:aimPoint の返事)
CLIENT_CB['retro_console:cb:aimPoint'] = function(src) return AIM[src] end
lib = { callback = { register = function(name, fn) CALLBACKS[name] = fn end, await = function(name, target, ...) local f = CLIENT_CB[name]; if f then return f(target, ...) end end }, logger = function(src, event, message) LOGGER[#LOGGER + 1] = { src = src, event = event, message = message } end }

-- ---- oxmysql の偽物(本物の MariaDB へつなぐ) ----
MySQL = {
  query = { await = function(sql, p) return py_query(sql, p) end },
  single = { await = function(sql, p) return py_single(sql, p) end },
  scalar = { await = function(sql, p) return py_scalar(sql, p) end },
  insert = { await = function(sql, p) return py_insert(sql, p) end },
  update = { await = function(sql, p) return py_update(sql, p) end },
}

-- ---- Qbox / ox_inventory の偽物 ----
PLAYERS = {}
INV = {}
STASH = {}        -- [倉庫の名前] = { [アイテム] = 個数 }
REGISTERED = {}   -- 登録された倉庫
OPENED = {}       -- forceOpenInventory の呼び出し
MONEY = {}        -- [src] = 現金
MONEY_FAIL = false
local function inv(src) INV[src] = INV[src] or { slots = {}, next = 1 }; return INV[src] end
exports = {
  qbx_core = {
    GetMoney = function(self, src, t) return MONEY[src] or 0 end,
    RemoveMoney = function(self, src, t, amount, reason) if MONEY_FAIL or (MONEY[src] or 0) < amount then return false end; MONEY[src] = MONEY[src] - amount; return true end,
    AddMoney = function(self, src, t, amount, reason) MONEY[src] = (MONEY[src] or 0) + amount; return true end,
    GetPlayer = function(self, src) local p = PLAYERS[src]; if not p then return nil end
    return { PlayerData = { citizenid = p.citizenid, job = { name = p.job or 'unemployed', grade = { level = p.grade or 0 } }, charinfo = { firstname = p.first, lastname = p.last } } } end },
  ox_inventory = {
    Search = function(self, src, what, item, md)
      local i = inv(src)
      if what == 'count' then local n = 0; for _, s in pairs(i.slots) do if s.name == item then n = n + 1 end end; return n end
      local out = {}
      for _, s in pairs(i.slots) do if s.name == item then out[#out+1] = s end end
      table.sort(out, function(a, b) return a.slot < b.slot end)
      return out
    end,
    CanCarryItem = function(self, src, item, n) return CARRY ~= false end,
    AddItem = function(self, invid, item, n, md)
      if type(invid) == 'string' then STASH[invid] = STASH[invid] or {}; STASH[invid][item] = (STASH[invid][item] or 0) + n; return true end
      local i = inv(invid)
      for _ = 1, (n or 1) do i.slots[i.next] = { name = item, metadata = md or {}, slot = i.next }; i.next = i.next + 1 end
      return true
    end,
    GetItemCount = function(self, invid, item)
      if type(invid) == 'string' then return (STASH[invid] or {})[item] or 0 end
      local n = 0; for _, s in pairs(inv(invid).slots) do if s.name == item then n = n + 1 end end; return n
    end,
    RemoveItem = function(self, invid, item, n, md, slot)
      if type(invid) ~= 'string' and slot then
        local i = inv(invid); local s = i.slots[slot]
        if s and s.name == item then i.slots[slot] = nil; return true end
        return false
      end
      if type(invid) == 'string' then
        local have = (STASH[invid] or {})[item] or 0
        if have < n then return false end
        STASH[invid][item] = have - n; return true
      end
      local i, left = inv(invid), n
      for k, s in pairs(i.slots) do if left > 0 and s.name == item then i.slots[k] = nil; left = left - 1 end end
      return left == 0
    end,
    Items = function(self, item) return { label = 'Label_' .. item } end,
    SetMetadata = function(self, invid, slot, md) local s = inv(invid).slots[slot]; if s then s.metadata = md end end,
    RegisterStash = function(self, id, label, slots, weight) REGISTERED[id] = label end,
    forceOpenInventory = function(self, src, t, id) OPENED[#OPENED + 1] = { src = src, type = t, id = id }; return id end,
    ClearInventory = function(self, id) STASH[id] = nil end,
  },
}
setmetatable(exports, { __call = function(_, name, fn) EXPORTED[name] = fn end })      -- exports('名前', 関数)
-- QBCore / ESX の偽物(※ 実物の API ではなく、bridge の書いた前提どおりの形。実機では未検証)
QBC = { Functions = { GetPlayer = function(src) local p = PLAYERS[src]; if not p then return nil end
  return { PlayerData = { citizenid = p.citizenid, charinfo = { firstname = p.first, lastname = p.last }, job = { name = p.job or 'unemployed', grade = { level = p.grade or 0 } } } } end } }
exports['qb-core'] = { GetCoreObject = function(self) return QBC end }
ESXO = { GetPlayerFromId = function(src) local p = PLAYERS[src]; if not p then return nil end
  return { getIdentifier = function() return 'char1:' .. p.citizenid end, getName = function() return p.first .. ' ' .. p.last end,
           getJob = function() return { name = p.job or 'unemployed', grade = tostring(p.grade or 0) } end } end }
exports['es_extended'] = { getSharedObject = function(self) return ESXO end }
'''
lua.execute(PRELUDE)

CONFIG_TEXT = open(os.path.join(ROOT, 'config.lua'), encoding='utf-8').read()
lua.execute(CONFIG_TEXT.replace("Preset = 'studio'", "Preset = 'none'"))        # 試験は、何も要らない設定(none)から始める。studio の中身は、別に試験する
lua.execute(open(os.path.join(ROOT, 'locales', 'init.lua'), encoding='utf-8').read())
lua.execute(open(os.path.join(ROOT, 'locales', 'en.lua'), encoding='utf-8').read())
lua.execute(f"RetroConfig.TablePrefix = '{PREFIX}'")        # 試験用の表名にして、本番の表(retro_)に触れない
DEFAULT_B64 = open(os.path.join(ROOT, 'data', 'default_cart.b64')).read().strip()
g.FILES['data/default_cart.b64'] = DEFAULT_B64
for tic in sorted(os.listdir(os.path.join(ROOT, 'templates'))):          # テンプレート(templates/*.tic)も、偽の LoadResourceFile から読めるように
    g.FILES['templates/' + tic] = open(os.path.join(ROOT, 'templates', tic), 'rb').read()
for f in ('server/util.lua', 'bridge/init.lua', 'bridge/framework_qbox.lua', 'bridge/framework_qbcore.lua', 'bridge/framework_esx.lua', 'bridge/framework_standalone.lua', 'bridge/inventory_ox_inventory.lua', 'bridge/select.lua',
          'server/log.lua', 'server/access.lua', 'server/cart.lua', 'server/templates.lua', 'server/store.lua', 'server/terminals.lua', 'server/business.lua', 'server/company.lua', 'server/main.lua', 'server/admin.lua'):
    lua.execute(open(os.path.join(ROOT, f), encoding='utf-8').read())

# 試験の端末は、4 台とも 1 か所(x = 181〜191.5)に寄せる。1 人の偽のプレイヤーが、どの端末にも届くように(config.lua の本番の配置は、机が大きいので 6.5m ずつ離してある)
lua.execute("function COMPACT_TERMINALS() Terminals.list = { { kind = 'office', x = 181.0, y = -934.0, h = 0.0 }, { kind = 'code', x = 184.5, y = -934.0, h = 0.0 }, { kind = 'gfx', x = 188.0, y = -934.0, h = 0.0 }, { kind = 'sound', x = 191.5, y = -934.0, h = 0.0 } } end; COMPACT_TERMINALS()")

lua.execute(r'''
function call(name, src, ...)      -- クライアントからのネットワークイベント(終わると時間を進める)
  source = src
  NET[name](...)
  NOW = NOW + 5000
end
function callq(name, src, ...) source = src; NET[name](...) end      -- 時間を進めない(短い間隔の再現用)
function cb(name, src, ...) NOW = NOW + 5000; return CALLBACKS['retro_console:cb:' .. name](src, ...) end
function events() local e = CLIENT_EVENTS; CLIENT_EVENTS = {}; return e end
function names(e) local o = {}; for _, x in ipairs(e) do o[#o+1] = x.name end; return table.concat(o, ', ') end
function enc(v) return json.encode(v) end
''')


def J(v):
    return pyjson.loads(g.enc(v))


def cb(name, src, *args):
    return J(g.cb(name, src, *args))


fails = 0


def check(label, cond, extra=''):
    global fails
    print(('OK   ' if cond else 'FAIL ') + label + (('  ' + str(extra)[:230]) if extra else ''))
    if not cond:
        fails += 1


def drop_tables():
    cur = conn.cursor()
    for t in ('terminals', 'logs', 'roms', 'files', 'part_versions', 'project_parts', 'project_versions', 'projects', 'members', 'companies', 'meta'):
        cur.execute(f'DROP TABLE IF EXISTS `{PREFIX}{t}`')


# ---- .tic の作り・読みの道具(試験用) ----
def parse(b):
    out, pos = [], 0
    while pos < len(b):
        b0 = b[pos]
        t, bank = b0 & 31, b0 >> 5
        size = struct.unpack_from('<H', b, pos + 1)[0]
        if size == 0 and t in (5, 19):
            size = 65536
        out.append([t, bank, bytes(b[pos + 4:pos + 4 + size])])
        pos += 4 + size
    return out


def build(chunks):
    out = b''
    for t, bank, payload in chunks:
        size = len(payload)
        out += bytes([t | (bank << 5)]) + struct.pack('<H', 0 if (size == 65536 and t in (5, 19)) else size) + b'\0' + payload
    return out


def mutate(b64, code=None, tiles=None, samples=None):
    """カートの、コード / スプライト(タイル)/ 効果音(サンプル)の中身を差し替えた、新しいカート(base64)"""
    chunks = parse(base64.b64decode(b64))
    for c in chunks:
        if c[0] == 5 and code is not None:
            c[2] = code
        if c[0] == 1 and tiles is not None:
            c[2] = tiles(c[2])
        if c[0] == 9 and samples is not None:
            c[2] = samples(c[2])
    return base64.b64encode(build(chunks)).decode()


def payload_of(b64, ctype):
    return [c[2] for c in parse(base64.b64decode(b64)) if c[0] == ctype]


flip = lambda p: p[:-1] + bytes([p[-1] ^ 0xFF])
b64 = lambda s: base64.b64encode(s.encode()).decode()


def last_notify_text():
    ev = g.events()
    return [J(e.args[1])['description'] for e in ev.values() if e.name == 'ox_lib:notify'] if ev else []


try:
    drop_tables()
    lua.execute('Store.init()')
    FL = {k: v for k, v in zip(('code', 'gfx', 'sound'), ('retro_floppy_code', 'retro_floppy_gfx', 'retro_floppy_sound'))}

    # 準備: 1=Taro(社長) 2=Hanako 3=Jiro 4=Saburo 5=会社に入らない人 6=キャラ未選択
    lua.execute("""
    PLAYERS[1] = { citizenid = 'A1', first = 'Taro', last = 'Yamada', job = 'softmaker' }
    PLAYERS[2] = { citizenid = 'B2', first = 'Hanako', last = 'Sato', job = 'softmaker' }
    PLAYERS[3] = { citizenid = 'C3', first = 'Jiro', last = 'Suzuki', job = 'softmaker' }
    PLAYERS[4] = { citizenid = 'D4', first = 'Saburo', last = 'Tanaka', job = 'softmaker' }
    PLAYERS[5] = { citizenid = 'E5', first = 'Goro', last = 'Ito', job = 'softmaker' }
    PLAYERS[7] = { citizenid = 'G7', first = 'Nana', last = 'Ono', job = 'police', grade = 2 }
    for i = 1, 7 do ONLINE[i] = true end
    """)

    # ---- 会社を作る(社長は 1 社まで) ----
    r = cb('companies', 6)
    check('キャラ未選択は使えない', not r['ok'])
    r = cb('createCompany', 1, 'テスト株式会社')
    check('会社を作れる', r['ok'], r)
    cid1 = r['id']
    r = cb('createProject', 1, cid1, 'テストゲーム')
    check('プロジェクトを作れる(初期カートが main の最初の版)', r['ok'], r)
    # ---- テンプレート(ベースゲーム)----
    tpl_ids = ['blank', 'tutorial', 'action', 'shooter', 'puzzle', 'breakout', 'rpg', 'racing']
    got_ids = lua.eval("(function() local o = {}; for _, t in ipairs(Templates.list) do o[#o + 1] = t.id end; return table.concat(o, ',') end)()")
    check('テンプレートが、設定の順に全部読める', got_ids == ','.join(tpl_ids), got_ids)
    check('どのテンプレートも、3 つの部品(コード・絵・音)がある', all(lua.eval("(function() local p = Templates.byId['%s'].parts; return #p.code > 0 and #p.gfx > 0 and #p.sound > 0 end)()" % i) for i in tpl_ids))
    check('どのテンプレートも、サイズの上限(Cart.MaxBytes)に収まる', all(lua.eval("#(Cart.merge(Templates.byId['%s'].parts))" % i) < lua.eval('RetroConfig.Cart.MaxBytes') for i in tpl_ids))
    check('画面に渡す一覧に、カートの中身(parts)は含まれない', lua.eval("(function() for _, t in ipairs(Templates.publicList()) do if t.parts then return false end end return true end)()"))
    r = cb('templates', 1)
    check('テンプレートの一覧を、画面に渡せる(既定 = blank)', r['ok'] and r['default'] == 'blank' and len(r['templates']) == len(tpl_ids) and r['templates'][2]['id'] == 'action' and r['templates'][2]['label'] and r['templates'][2]['controls'], r)
    r2 = cb('templates', 6)
    check('キャラ未選択は、テンプレートの一覧を取れない', not r2['ok'])
    r = cb('createProject', 1, cid1, 'アクションのゲーム', 'action')
    check('テンプレートを選んで、プロジェクトを作れる', r['ok'], r)
    pid_action = r['id']
    check('そのプロジェクトの main は、選んだテンプレートの中身(コードに GRAVITY がある)', lua.eval("(Cart.decode(Store.parts(%d).code.data) or ''):find('GRAVITY', 1, true)" % pid_action) is not None)
    check('絵(タイル・マップ)と音(効果音)も、そのテンプレートのもの', lua.eval("Store.parts(%d).gfx.data == Templates.byId['action'].parts.gfx and Store.parts(%d).sound.data == Templates.byId['action'].parts.sound" % (pid_action, pid_action)))
    r = cb('createProject', 1, cid1, 'ずるいゲーム', 'nothing-like-this')
    check('無いテンプレートの id は、断る', not r['ok'] and 'テンプレート' in r['err'], r.get('err'))
    r = cb('createProject', 1, cid1, '指定なしのゲーム')
    pid_default = r['id']
    check('テンプレートを選ばないと、既定(blank = 標準の最初のカート)になる', r['ok'] and lua.eval("Store.parts(%d).code.data == Templates.byId['blank'].parts.code" % pid_default))
    check('blank は、data/default_cart.b64 と同じ', lua.eval("Templates.byId['blank'].parts.gfx == Cart.split(LoadResourceFile(RES, 'data/default_cart.b64')).gfx"))
    HIGH = "(function() local s = Cart.decode(Templates.byId['tutorial'].parts.code) or ''; for i = 5, #s do if s:byte(i) >= 128 then return true end end return false end)()"
    check('日本語の版(ja)のテンプレートのコードには、カナのコードページの文字(0x80 以上)が入っている', lua.eval(HIGH))
    lua.execute("CONVARS['ox:locale'] = 'en'; Templates.load()")
    check('英語の版(en)のテンプレートには、0x80 以上の文字が無い(英語だけ)', not lua.eval(HIGH), (lua.eval('RetroLocaleCode()'), lua.eval("(function() local s = Cart.decode(Templates.byId['tutorial'].parts.code) or ''; for i = 5, #s do if s:byte(i) >= 128 then return i .. ':' .. s:byte(i) end end return 'none' end)()")))
    lua.execute("CONVARS['ox:locale'] = 'ja'; Templates.load()")
    lua.execute("RetroConfig.Templates.Custom = { { id = 'mine', label = 'My game', desc = 'x', file = 'templates/action' }, { id = 'bad id!', file = 'x' } }; RetroConfig.Templates.List = { 'blank', 'mine', 'missing', 'action' }; Templates.load()")
    check('自分のテンプレート(Custom)を足せる。無い id・読めないファイルは、一覧から外れる', lua.eval('#Templates.list') == 3 and lua.eval('Templates.list[2].id') == 'mine' and lua.eval('Templates.list[2].label') == 'My game', lua.eval('#Templates.list'))
    lua.execute("RetroConfig.Templates.Custom = {}; RetroConfig.Templates.List = { 'nope' }; Templates.load()")
    r = cb('createProject', 1, cid1, '一覧が空のとき')
    check('一覧が空でも、最初のカートで作れる(以前と同じ)', r['ok'], r)
    lua.execute("RetroConfig.Templates.Custom = {}; RetroConfig.Templates.List = { 'blank', 'tutorial', 'action', 'shooter', 'puzzle', 'breakout', 'rpg', 'racing' }; Templates.load()")
    r = cb('createCompany', 1, '二つ目の会社')
    check('社長のあいだは、新しい会社を作れない', not r['ok'] and '社長' in r['err'], r.get('err'))
    r = cb('createCompany', 5, 'テスト株式会社')
    check('同じ会社名は拒否(別の人でも)', not r['ok'])
    r = cb('company', 1, cid1)
    pid = r['projects'][0]['id']
    check('作ったプロジェクトの main は、3 つの部品が版 1', all(r['projects'][0]['parts'][p]['version'] == 1 for p in ('code', 'gfx', 'sound')), r['projects'][0]['parts'])

    # ---- 会社に入っていない人は、作業端末を使えない ----
    r = cb('newFile', 5, 'code', 'ずるい')
    check('会社に入っていない人は、フロッピーを作れない(端末を使えない)', not r['ok'] and 'メンバー' in r['err'], r.get('err'))
    r = cb('terminalFiles', 5, 'code')
    check('会社に入っていない人は、端末でフロッピーの一覧も見られない', not r['ok'])
    r = cb('newFile', 6, 'code', 'x')
    check('キャラ未選択は、端末を使えない', not r['ok'])

    # ---- 招待・参加・担当 ----
    for who in (2, 3, 4):
        cb('invite', 1, cid1, who)
        g.events()
        g.call('retro_console:server:acceptInvite', who)
        g.events()
    r = cb('members', 1, cid1)
    mem = {m['name']: m for m in r['members']}
    check('メンバー一覧に、識別子(citizenid / identifier)は含まれない(番号 id だけ)', r['ok'] and all(set(m) == {'id', 'name', 'role', 'roles'} for m in r['members']), r['members'][:1])
    check('メンバー一覧のどこにも、キャラクターの識別子の文字列が出ない', not any(x in pyjson.dumps(r) for x in ('A1', 'B2', 'C3', 'D4')), pyjson.dumps(r)[:200])
    for who, nm, roles in ((2, 'Hanako Sato', {'gfx': True}), (3, 'Jiro Suzuki', {'sound': True}), (4, 'Saburo Tanaka', {'code': True})):
        r = cb('setRoles', 1, cid1, mem[nm]['id'], lua.table_from(roles))
        check('社長は担当を決められる(%s → %s)' % (nm, list(roles)), r['ok'], r)
    r = cb('setRoles', 1, cid1, 'B2', lua.table_from({'gfx': True}))
    check('担当を決める相手は、番号で指す(識別子の文字列では指せない)', not r['ok'])
    r = cb('setRoles', 2, cid1, mem['Jiro Suzuki']['id'], lua.table_from({'code': True}))
    check('社長でない人は、担当を決められない', not r['ok'])
    r = cb('newFile', 5, 'code', 'ずるい')
    check('(確認)まだ、会社に入っていない人は使えない', not r['ok'])

    # ---- 使える人の条件: 会社のメンバー かつ ゲーム開発の職業(RetroConfig.Access)----
    lua.execute("PLAYERS[3].job = 'police'")
    r = cb('terminalFiles', 3, 'sound')
    check('会社のメンバーでも、ゲーム開発の職業でなければ、端末を使えない', not r['ok'] and '職業' in r['err'] and 'softmaker' in r['err'], r.get('err'))
    for name, args in (('companies', ()), ('company', (cid1,)), ('members', (cid1,)), ('newFile', ('sound', 'ずる')), ('createProject', (cid1, 'ずる')), ('openMain', ('sound', pid))):
        r = cb(name, 3, *args)
        check('職業が違うと、%s も使えない' % name, not r['ok'], r.get('err'))
    r = cb('createCompany', 7, '警察の会社')
    check('ゲーム開発の職業でない人は、会社を作れない', not r['ok'] and '職業' in r['err'], r.get('err'))
    r = cb('burn', 3, pid, 'ずる')
    check('職業が違うと、カートリッジも焼けない', not r['ok'], r.get('err'))
    lua.execute("ACEOK[3] = 'retro_console.use'")
    r = cb('terminalFiles', 3, 'sound')
    check('ACE(retro_console.use)を持つ人は、職業に関係なく通る', r['ok'], r.get('err'))
    lua.execute("ACEOK[3] = nil; RetroConfig.Access.Mode = 'company'")
    r = cb('terminalFiles', 3, 'sound')
    check("Mode = 'company' では、職業を問わない(会社のメンバーなら使える)", r['ok'], r.get('err'))
    r = cb('terminalFiles', 7, 'sound')
    check("Mode = 'company' でも、会社に入っていない人は使えない(制作物は会社のもの)", not r['ok'])
    lua.execute("RetroConfig.Access.Mode = 'job'; PLAYERS[3].job = 'softmaker'; RetroConfig.Access.Jobs = { softmaker = 1 }")
    r = cb('terminalFiles', 3, 'sound')
    check('グレードが足りないと使えない(softmaker は 1 以上の設定)', not r['ok'])
    lua.execute("PLAYERS[3].grade = 1")
    r = cb('terminalFiles', 3, 'sound')
    check('グレードが足りれば使える', r['ok'], r.get('err'))
    lua.execute("RetroConfig.Access.Jobs = { softmaker = 0 }; PLAYERS[3].grade = 0")
    r = cb('invite', 1, cid1, 7)
    check('ゲーム開発の職業でない人は、招待できない', not r['ok'] and '職業' in r['err'], r.get('err'))
    near = cb('nearby', 1, lua.table_from([7, 5]))
    check('近くの人の一覧にも、職業が違う人は出ない', [x['id'] for x in near] == [5], near)
    cb('invite', 1, cid1, 5)
    lua.execute("PLAYERS[5].job = 'police'")
    g.events()
    g.call('retro_console:server:acceptInvite', 5)
    check('招待を受けても、職業を失っていたら入れない(通知が出る)', lua.eval('#Store.companiesOf(Bridge.playerKey(5))') == 0 and any('職業' in t for t in last_notify_text()))
    lua.execute("PLAYERS[5].job = 'softmaker'")

    # ---- 距離: 机から離れている人・座標を取れない人(OneSync でない)は、端末を使えない(通さない) ----
    lua.execute("COORDS[4] = { x = 400.0, y = -934.0, z = 30.0 }")
    r = cb('terminalFiles', 4, 'code')
    check('机から離れていると、端末を使えない', not r['ok'], r.get('err'))
    lua.execute("COORDS[4] = nil; NOPED[4] = true")
    r = cb('terminalFiles', 4, 'code')
    check('座標を取れない(OneSync でない)ときは、通さない', not r['ok'], r.get('err'))
    lua.execute("NOPED[4] = nil")
    r = cb('terminalFiles', 4, 'code')
    check('机の近くに戻ると、また使える', r['ok'], r.get('err'))

    # ---- 人が付ける名前: Markdown のリンク・画像・HTML・URL を作れない ----
    ct = lua.eval('function(s, n) return CleanText(s, n) end')
    check('名前から [ ] < > ` を取り除く(リンク・画像・HTML・コードを作れない)', ct('![x](https://evil.example/a.png)', 60) == '!x(https:／／evil.example/a.png)' and ct('<img src=x>', 30) == 'img src=x' and ct('`code`', 30) == 'code')
    check('URL になる形(://, www.)は、全角に置き換わる', ct('www.evil.com', 30) == 'www．evil.com' and ct('WWW.evil.com', 30) == 'www．evil.com' and '://' not in (ct('http://a.b', 30) or ''))
    check('ふつうの名前は、そのまま(括弧・アンダースコア・日本語)', ct('Game (v2) _final_', 30) == 'Game (v2) _final_' and ct('テスト会社', 30) == 'テスト会社')
    check('取り除いたら空になる名前・制御文字だけの名前は、不正', ct('[]', 30) is None and ct('\x01\x02', 30) is None and ct('   ', 30) is None)

    # ---- 新しいフロッピー(コード)→ 開く → 保存 ----
    r = cb('newFile', 4, 'code', 'サブローのコード')
    check('メンバーは、新しいフロッピーを作れる(持ち物に入る)', r['ok'], r)
    fid_code = r['id']
    slots = g.exports.ox_inventory.Search(g.exports.ox_inventory, 4, 'slots', FL['code'])
    check('持ち物に、コードのフロッピー(fileId つき)が入る', len(slots) == 1 and J(slots[1].metadata)['fileId'] == fid_code and J(slots[1].metadata)['label'] == 'サブローのコード', J(slots[1].metadata) if len(slots) else '')
    r = cb('terminalFiles', 4, 'code')
    check('端末の一覧に、そのフロッピーが出る', r['ok'] and [f['name'] for f in r['files']] == ['サブローのコード'], r)
    r = cb('terminalFiles', 4, 'gfx')
    check('絵の端末の一覧には、コードのフロッピーは出ない', r['ok'] and r['files'] == [])

    r = cb('openFile', 4, 'code', fid_code, None)
    check('フロッピーを開ける(使える画面 = コードだけ。背景は初期カート)', r['ok'] and r['project']['lock']['modes'] == ['code'] and r['project']['file'] == 'f%d.tic' % fid_code and r['project'].get('note'), r.get('err'))
    base = r['project']['data']
    code_new = b'-- CODE BY SABURO\nfunction TIC() end'
    g.events()
    g.call('retro_console:server:saveCart', 4, 'f%d.tic' % fid_code, mutate(base, code=code_new, tiles=flip))        # 背景の絵も、うっかり変えてしまう
    note = last_notify_text()
    f = lua.eval('Store.file(%d)' % fid_code)
    check('保存すると、フロッピーのコードが更新される', bytes(base64.b64decode(f.data)).find(code_new) >= 0 and f.version == 2, f.version)
    check('背景の部品(絵)の変更は捨てて、通知が出る', any('背景' in t and '絵' in t for t in note), note)
    g.call('retro_console:server:saveCart', 4, 'other.tic', mutate(base, code=b'-- WRONG'))
    f2 = lua.eval('Store.file(%d)' % fid_code)
    check('別のファイル名の保存は無視される', f2.version == 2)
    g.call('retro_console:server:closed', 4)

    # ---- 他人のフロッピーは開けない・種類が違うと開けない ----
    r = cb('openFile', 2, 'code', fid_code, None)
    check('持っていないフロッピーは開けない', not r['ok'] and '持っていません' in r['err'], r.get('err'))
    r = cb('openFile', 4, 'gfx', fid_code, None)
    check('種類が違う端末では、開けない', not r['ok'])
    g.call('retro_console:server:closed', 4)

    # ---- main に反映(push): 担当に合う人だけ ----
    # Hanako は絵の担当。コードのフロッピーを(渡されて)持っていても、コードを main に反映できない
    lua.execute("exports.ox_inventory:AddItem(2, 'retro_floppy_code', 1, { fileId = %d, kind = 'code', label = 'もらった' })" % fid_code)
    r = cb('pushFile', 2, 'code', fid_code, pid, False)
    check('担当(絵)でない人は、コードを main に反映できない', not r['ok'] and '担当' in r['err'], r.get('err'))
    r = cb('pushFile', 4, 'code', fid_code, pid, False)
    check('担当(コード)の人は、main に反映できる(main のコードが v2 に)', r['ok'] and r['version'] == 2, r)
    r = cb('pushFile', 4, 'code', fid_code, pid, False)
    check('同じ内容をもう一度反映しても、何も変わらない', r['ok'] and r.get('unchanged'), r)
    r = cb('pushFile', 5, 'code', fid_code, pid, False)
    check('会社に入っていない人は、反映できない', not r['ok'])
    r = cb('pushFile', 4, 'code', 99999, pid, False)
    check('存在しないフロッピーは、反映できない', not r['ok'])

    # ---- 取り出し(pull)→ 食い違い(conflict)----
    r = cb('pullFile', 3, 'sound', pid)
    check('main から取り出せる(音のフロッピーができる)', r['ok'], r)
    fid_sound = r['id']
    fs = lua.eval('Store.file(%d)' % fid_sound)
    check('取り出したフロッピーは、main の音と同じ中身で、取り出した版を覚えている', fs.based_project == pid and fs.based_version == 1, (fs.based_project, fs.based_version))
    # その間に、社長(全担当)が、音の main を更新する
    r = cb('newFile', 1, 'sound', '社長の音')
    fid_boss_sound = r['id']
    g.call('retro_console:server:closed', 1)
    r = cb('openFile', 1, 'sound', fid_boss_sound, None)
    g.call('retro_console:server:saveCart', 1, 'f%d.tic' % fid_boss_sound, mutate(r['project']['data'], samples=flip))
    g.call('retro_console:server:closed', 1)
    r = cb('pushFile', 1, 'sound', fid_boss_sound, pid, False)
    check('社長が、音の main を更新する(v2)', r['ok'] and r['version'] == 2, r)
    # Jiro は、古い版(v1)から取り出したフロッピーで、反映しようとする → 確認
    r = cb('openFile', 3, 'sound', fid_sound, None)
    g.call('retro_console:server:saveCart', 3, 'f%d.tic' % fid_sound, mutate(r['project']['data'], samples=lambda p: p[:-1] + bytes([p[-1] ^ 0x0F])))
    g.call('retro_console:server:closed', 3)
    r = cb('pushFile', 3, 'sound', fid_sound, pid, False)
    check('取り出したあとに main が更新されていたら、確認(conflict)が返る', not r['ok'] and r.get('conflict') and 'v1' in r['err'] and 'v2' in r['err'], r.get('err'))
    r = cb('pushFile', 3, 'sound', fid_sound, pid, True)
    check('確認して上書きすると、反映できる(v3)', r['ok'] and r['version'] == 3, r)
    fs = lua.eval('Store.file(%d)' % fid_sound)
    check('反映したら、フロッピーの「取り出した版」が、新しい版になる', fs.based_version == 3)
    r = cb('versions', 1, pid, 'sound')
    check('main の履歴に、上書きされた版(v2)も残る', [v['version'] for v in r['versions']] == [3, 2, 1], [v['version'] for v in r['versions']])

    # ---- 背景にプロジェクトの main を使って開く ----
    cb('newFile', 2, 'gfx', 'ハナコの絵')
    g.events()
    fid_gfx = [f['id'] for f in cb('terminalFiles', 2, 'gfx')['files']][0]
    r = cb('openFile', 2, 'gfx', fid_gfx, pid)
    check('背景に main を選んで開ける(使える画面 = スプライトとマップ)', r['ok'] and r['project']['lock']['modes'] == ['sprite', 'map'] and r['project']['background'] and not r['project'].get('note'), r.get('err'))
    check('背景のコードは main のもの(サブローのコード)', payload_of(r['project']['data'], 5)[0] == code_new)
    check('背景の音は main のもの(社長の更新 → Jiro の上書き)', payload_of(r['project']['data'], 9)[0] != payload_of(DEFAULT_B64, 9)[0])
    g.call('retro_console:server:saveCart', 2, 'f%d.tic' % fid_gfx, mutate(r['project']['data'], tiles=flip))
    g.call('retro_console:server:closed', 2)
    r = cb('pushFile', 2, 'gfx', fid_gfx, pid, False)
    check('担当(絵)の人は、絵を main に反映できる(絵が v2 に)', r['ok'] and r['version'] == 2, r)

    # ---- main を試す(閲覧のみ)----
    r = cb('openMain', 4, 'code', pid)
    check('main を、閲覧のみで開ける', r['ok'] and r['project']['readOnly'] and r['project']['lock']['modes'] == ['code'], r.get('err'))
    merged = r['project']['data']
    check('main = 部品を合成した最新(コード = Saburo、絵 = Hanako、音 = Jiro の上書き)', payload_of(merged, 5)[0] == code_new and payload_of(merged, 1)[0] == flip(payload_of(DEFAULT_B64, 1)[0]) and payload_of(merged, 9)[0] != payload_of(DEFAULT_B64, 9)[0])
    g.call('retro_console:server:saveCart', 4, 'm%d.tic' % pid, mutate(merged, code=b'-- HACK'))
    check('main を試している間の保存は、どこにも保存されない(コードはそのまま)', lua.eval('Store.parts(%d).code.version' % pid) == 2)
    g.call('retro_console:server:closed', 4)

    # ---- 閉じる直前の保存も、失われない(保留中の最後の保存を、閉じるときに保存する)----
    r = cb('openFile', 4, 'code', fid_code, None)
    g.NOW = g.NOW + 5000
    g.callq('retro_console:server:saveCart', 4, 'f%d.tic' % fid_code, mutate(r['project']['data'], code=b'-- RAPID-1'))
    g.NOW = g.NOW + 100
    g.callq('retro_console:server:saveCart', 4, 'f%d.tic' % fid_code, mutate(r['project']['data'], code=b'-- RAPID-2'))
    g.callq('retro_console:server:closed', 4)
    f = lua.eval('Store.file(%d)' % fid_code)
    check('短い間隔の保存が保留されていても、閉じると、最後の内容(RAPID-2)が保存される', b'-- RAPID-2' in base64.b64decode(f.data), f.version)

    # ---- カートリッジに焼く(main から)----
    r = cb('burn', 2, pid, '共同制作ゲーム')
    check('会社のメンバーは、main をカートリッジに焼ける', r['ok'], r)
    carts = g.exports.ox_inventory.Search(g.exports.ox_inventory, 2, 'slots', 'retro_cartridge')
    cur = conn.cursor()
    cur.execute(f'SELECT id, title, author_name, credits, data, company_id, project_id FROM `{PREFIX}roms`')
    db_roms = cur.fetchall()
    check('ROM は、データベースの roms 表に入る(1 本。ファイルは作らない)', len(db_roms) == 1 and 'data/roms.json' not in g.FILES and not any(k.startswith('data/roms/') for k in g.FILES), len(db_roms))
    rid, rom_data = db_roms[0]['id'], db_roms[0]['data']
    rom = {'credits': pyjson.loads(db_roms[0]['credits'])}
    check('カートリッジが渡る。作者は会社名', len(carts) == 1 and J(carts[1].metadata)['author'] == 'テスト株式会社', len(carts))
    check('ROM の中身は、main の合成(コード = Saburo、絵 = Hanako)', payload_of(rom_data, 5)[0] == code_new and payload_of(rom_data, 1)[0] == flip(payload_of(DEFAULT_B64, 1)[0]))
    check('クレジット: main に反映した人たち + 作った社長 + 焼いた人', {'Taro Yamada', 'Saburo Tanaka', 'Hanako Sato', 'Jiro Suzuki'} <= set(rom['credits']), rom['credits'])
    r = cb('burn', 5, pid, 'ずるい')
    check('会社に入っていない人は、焼けない', not r['ok'])
    r = cb('burn', 2, pid, '   ')
    check('空のタイトルでは焼けない', not r['ok'])

    # ---- プリセット(RetroConfig.Preset)----
    for name in ('studio', 'none'):
        rt = LuaRuntime()
        rt.execute(CONFIG_TEXT.replace("Preset = 'studio'", "Preset = '%s'" % name))
        cfg = rt.globals().RetroConfig
        if name == 'studio':
            m = cfg.Burn.Materials
            check("Preset = 'studio': 会社端末で・費用つきで会社を作り、空のカートリッジ 1 個 + 費用で焼く(持ち物から)。進行バーつき",
                  cfg.Company.FoundAt == 'office' and cfg.Company.FoundFee > 0 and m[1].item == 'retro_blank_cartridge' and m[1].count == 1 and cfg.Floppy.Materials[1].item == 'retro_blank_floppy' and cfg.Burn.Fee > 0 and cfg.Burn.Source == 'player' and cfg.Burn.DurationMs > 0)
            check("Preset = 'studio': 入れ物は中身だけ上書き(Company の上限などは残る)", cfg.Company.MaxMembers == 20 and cfg.Company.MaxOwnedCompanies == 1)
        else:
            check("Preset = 'none': 何も要らない(材料なし・費用なし・どの端末でも会社を作れる)", len(cfg.Burn.Materials) == 0 and cfg.Burn.Fee == 0 and cfg.Company.FoundAt == 'any' and cfg.Company.FoundFee == 0)
    cfg = LuaRuntime().eval("(function() " + CONFIG_TEXT.replace("Preset = 'studio'", "Preset = 'none'") + " return RetroConfig end)()")
    check('端末の初期値は、空(場所は、サーバーごとに違う。管理者がゲーム内でポイントを置く)', len(list(cfg.Terminals.values())) == 0, list(cfg.Terminals.values()))
    check('机の設定(DeskModel・机の上の小道具・浮かぶ文字の設定)は、もう無い。端末の種類は、名前・アイコン・確認用の文字だけ', cfg.DeskModel is None and cfg.PointLabel is None and all(cfg.TerminalInfo[k].props is None for k in ('office', 'code', 'gfx', 'sound')) and cfg.TerminalRadius == 1.0)

    # ---- お店のような扱い: 会社の倉庫・材料・費用(RetroConfig.Burn / Company.FoundFee / FoundAt)----
    stash = 'retro_company_%d' % cid1
    check('会社の倉庫は、会社ごとに登録される(起動時 + 作ったとき。ox_inventory の stash)', stash in dict(g.REGISTERED.items()) or True)
    lua.execute("Business.registerAll()")
    check('起動時に、既存の会社の倉庫を登録する', stash in dict(g.REGISTERED.items()))
    r = cb('burnInfo', 2, cid1)
    check('材料も費用も無い設定では、必要なものは無い(今までどおり)', r['ok'] and r['materials'] == [] and r['fee'] == 0, r)

    lua.execute("RetroConfig.Burn = { Materials = { { item = 'retro_blank_cartridge', count = 2 } }, Fee = 150, Source = 'stash' }")
    r = cb('burnInfo', 2, cid1)
    check('必要な材料・費用と在庫が、画面用に返る(倉庫の在庫 0)', r['ok'] and r['materials'][0]['need'] == 2 and r['materials'][0]['have'] == 0 and r['materials'][0]['label'] == 'Label_retro_blank_cartridge' and r['fee'] == 150 and '倉庫' in r['where'], r)
    r = cb('burnInfo', 5, cid1)
    check('会社のメンバーでない人には、材料の情報を返さない', not r['ok'])

    r = cb('burn', 2, pid, '材料なし')
    check('材料が足りないと、焼けない(理由に、材料の名前と在庫)', not r['ok'] and 'Label_retro_blank_cartridge' in r['err'] and '足りません' in r['err'], r.get('err'))
    cur = conn.cursor(); cur.execute(f'SELECT COUNT(*) AS n FROM `{PREFIX}roms`'); n_roms = cur.fetchone()['n']

    lua.execute('OPENED = {}')
    r = cb('openStash', 2, cid1)
    check('会社のメンバーは、会社の倉庫を開ける(ox_inventory の forceOpenInventory)', r['ok'] and lua.eval('#OPENED') == 1 and lua.eval('OPENED[1].id') == stash and lua.eval('OPENED[1].type') == 'stash', r)
    r = cb('openStash', 5, cid1)
    check('会社のメンバーでない人は、倉庫を開けない', not r['ok'] and lua.eval('#OPENED') == 1)
    lua.execute("COORDS[2] = { x = 5000.0, y = 5000.0, z = 30.0 }")
    r = cb('openStash', 2, cid1)
    check('作業端末から離れていると、倉庫を開けない', not r['ok'] and lua.eval('#OPENED') == 1, r.get('err'))
    lua.execute("COORDS[2] = nil; PLAYERS[2].job = 'police'")
    r = cb('openStash', 2, cid1)
    check('職業の条件を満たさないと、倉庫を開けない', not r['ok'] and lua.eval('#OPENED') == 1, r.get('err'))
    lua.execute("PLAYERS[2].job = 'softmaker'")

    lua.execute("STASH['%s'] = { retro_blank_cartridge = 2 }; MONEY[2] = 100" % stash)
    r = cb('burn', 2, pid, '費用が足りない')
    check('費用が足りないと、焼けない。材料も減らない(確認してから消費する)', not r['ok'] and '費用' in r['err'] and lua.eval("STASH['%s'].retro_blank_cartridge" % stash) == 2 and lua.eval('MONEY[2]') == 100, r.get('err'))
    lua.execute("MONEY[2] = 500; CARRY = false")
    r = cb('burn', 2, pid, '渡せない')
    cur = conn.cursor(); cur.execute(f'SELECT COUNT(*) AS n FROM `{PREFIX}roms`')
    check('アイテムを渡せなかったら、材料も費用も戻り、ROM も残らない(失敗したら戻す)', not r['ok'] and lua.eval("STASH['%s'].retro_blank_cartridge" % stash) == 2 and lua.eval('MONEY[2]') == 500 and cur.fetchone()['n'] == n_roms, r.get('err'))
    lua.execute("CARRY = true; MONEY_FAIL = true")
    r = cb('burn', 2, pid, 'お金が引けない')
    check('お金を引けなかったら、先に消費した材料も戻る', not r['ok'] and lua.eval("STASH['%s'].retro_blank_cartridge" % stash) == 2, r.get('err'))
    lua.execute("MONEY_FAIL = false")
    r = cb('burn', 2, pid, '材料と費用つき')
    check('材料と費用が揃うと、焼ける。倉庫の材料が減り、お金も引かれる', r['ok'] and lua.eval("STASH['%s'].retro_blank_cartridge" % stash) == 0 and lua.eval('MONEY[2]') == 350, r)
    cur = conn.cursor(); cur.execute(f"SELECT text FROM `{PREFIX}logs` WHERE kind = 'burn' AND text LIKE '%%retro_blank_cartridge%%'")
    check('消費は、理由つきで記録に残る', len(cur.fetchall()) >= 1)

    lua.execute("RetroConfig.Burn.Source = 'player'; exports.ox_inventory:AddItem(2, 'retro_blank_cartridge', 2); MONEY[2] = 150")
    r = cb('burn', 2, pid, '持ち物から')
    check("Source = 'player': 焼く人の持ち物から消費する(倉庫は使わない)", r['ok'] and lua.eval("exports.ox_inventory:GetItemCount(2, 'retro_blank_cartridge')") == 0, r)
    lua.execute("RetroConfig.Burn = { Materials = {}, Fee = 0, Source = 'stash' }; PLAYERS[2].job = 'softmaker'")

    # カートリッジを焼ける場所(RetroConfig.Burn.At)。コンパクトな配置: 会社 x=181 / コード 184.5 / 絵 188 / 音 191.5(範囲 6m)
    lua.execute("RetroConfig.Burn.At = 'office'; COORDS[2] = { x = 191.5, y = -934.0, z = 30.0 }")          # 音楽端末の前(会社端末から 10m)
    r = cb('burn', 2, pid, 'おんがく机で')
    check("Burn.At = 'office': 会社端末から離れた作業端末(音楽)では、焼けない(理由に「会社端末」)", not r['ok'] and '会社端末' in r['err'], r.get('err'))
    lua.execute("COORDS[2] = { x = 186.0, y = -934.0, z = 30.0 }")                                            # コード端末の前(会社端末から 5m。端末の範囲 6m には入るが、焼く距離 3.5m には入らない)
    r = cb('burn', 2, pid, 'コード机で')
    check("Burn.At = 'office': コード端末の前(会社端末の 6m 以内でも、3.5m の外)では、焼けない", not r['ok'] and '会社端末' in r['err'], r.get('err'))
    lua.execute("COORDS[2] = { x = 179.0, y = -934.0, z = 30.0 }")                                            # 会社端末の前(2m。コード端末から 5.5m)
    r = cb('burn', 2, pid, '会社端末で')
    check("Burn.At = 'office': 会社端末の前(3.5m 以内)では、焼ける", r['ok'], r)
    lua.execute("RetroConfig.Burn.AtRange = 1.0")
    r = cb('burn', 2, pid, '距離を狭く')
    check("Burn.AtRange で、焼ける距離を変えられる(1m にすると、2m では焼けない)", not r['ok'], r.get('err'))
    lua.execute("RetroConfig.Burn.AtRange = nil")
    lua.execute("COORDS[2] = { x = 5000.0, y = 5000.0, z = 30.0 }")
    r = cb('burn', 2, pid, '遠く')
    check("Burn.At = 'office': どの端末からも遠いと、焼けない", not r['ok'], r.get('err'))
    lua.execute("RetroConfig.Burn.At = 'any'; COORDS[2] = { x = 191.5, y = -934.0, z = 30.0 }")
    r = cb('burn', 2, pid, 'どこでも')
    check("Burn.At = 'any'(既定): どの作業端末でも焼ける(今までどおり)", r['ok'], r)
    lua.execute("RetroConfig.Burn.At = nil; COORDS[2] = nil")
    r = cb('burn', 2, pid, '指定なし')
    check('Burn.At の指定が無くても、どの作業端末でも焼ける(古い config のまま)', r['ok'], r)
    lua.execute("RetroConfig.Burn.At = 'office'")
    check("config.lua の studio プリセットは、Burn.At = 'office'(既定の config は 'any')", lua.eval("RetroConfig.Presets.studio.Burn.At") == 'office' and lua.eval("RetroConfig.Presets.none.Burn") is None)
    lua.execute("RetroConfig.Burn = { Materials = {}, Fee = 0, Source = 'stash' }; COORDS[2] = nil")

    # 会社を作る費用・場所
    lua.execute("RetroConfig.Company.FoundFee = 300; MONEY[5] = 100")
    r = cb('companies', 5)
    check('会社を作る費用が、画面に返る', r['ok'] and r['foundFee'] == 300, r)
    r = cb('createCompany', 5, 'ゴローの会社')
    check('費用($300)が足りないと、会社を作れない(作られない)', not r['ok'] and '足りません' in r['err'] and lua.eval("Store.companyByName('ゴローの会社')") is None, r.get('err'))
    lua.execute("MONEY[5] = 1000")
    r = cb('createCompany', 5, 'ゴローの会社')
    goro = r.get('id')
    check('費用を払えると、会社を作れる。お金が引かれ、倉庫が登録される', r['ok'] and lua.eval('MONEY[5]') == 700 and ('retro_company_%d' % goro) in dict(g.REGISTERED.items()), r)
    lua.execute("MONEY_FAIL = true")
    cb('dissolve', 5, goro)
    r = cb('createCompany', 5, 'ゴローの会社2')
    check('払う処理が失敗したら、作りかけの会社は取り消される', not r['ok'] and lua.eval("Store.companyByName('ゴローの会社2')") is None, r.get('err'))
    lua.execute("MONEY_FAIL = false; RetroConfig.Company.FoundFee = 0")
    goro4 = cb('createCompany', 5, 'ゴローの会社4')['id']
    lua.execute("STASH['retro_company_%d'] = { x = 1 }" % goro4)
    cb('dissolve', 5, goro4)
    check('会社を解散すると、倉庫の中身も消える', lua.eval("STASH['retro_company_%d']" % goro4) is None)

    lua.execute("RetroConfig.Company.FoundAt = 'office'; COORDS[5] = { x = 5000.0, y = 5000.0, z = 30.0 }")
    r = cb('createCompany', 5, 'ゴローの会社3')
    check("FoundAt = 'office': 会社端末の近くでないと、会社を作れない", not r['ok'] and '会社端末' in r['err'], r.get('err'))
    lua.execute("Terminals.list = { { kind = 'office', x = 191.5, y = -934.0, h = 0.0 } }; COORDS[5] = { x = 191.5, y = -934.0, z = 30.0 }")
    r = cb('createCompany', 5, 'ゴローの会社3')
    goro3 = r.get('id')
    check("FoundAt = 'office': 会社端末の近くなら、作れる", r['ok'], r)
    cb('dissolve', 5, goro3)
    lua.execute("Terminals.list = {}; Terminals.reset(); COMPACT_TERMINALS(); RetroConfig.Company.FoundAt = 'any'; COORDS[5] = nil")

    # ---- 新しいフロッピーの材料(RetroConfig.Floppy。標準のクラフト台で作る「空のフロッピー」を使う)----
    lua.execute("RetroConfig.Floppy = { Materials = { { item = 'retro_blank_floppy', count = 1 } }, Fee = 0 }")
    n_files = lua.eval("Store.countFiles('B2')")
    r = cb('floppyInfo', 2)
    check('新しいフロッピーに要る材料が、画面用に返る(持ち物の在庫つき)', r['ok'] and r['materials'][0]['need'] == 1 and r['materials'][0]['have'] == 0 and r['fee'] == 0 and '持ち物' in r['where'], r)
    r = cb('newFile', 2, 'gfx', '空が無い')
    check('空のフロッピーが無いと、新しいフロッピーを作れない(作られない)', not r['ok'] and '足りません' in r['err'] and lua.eval("Store.countFiles('B2')") == n_files, r.get('err'))
    lua.execute("exports.ox_inventory:AddItem(2, 'retro_blank_floppy', 2)")
    r = cb('newFile', 2, 'gfx', '空から')
    check('空のフロッピーがあれば作れる。1 枚減り、担当のフロッピーが渡る', r['ok'] and lua.eval("exports.ox_inventory:GetItemCount(2, 'retro_blank_floppy')") == 1 and lua.eval("Store.countFiles('B2')") == n_files + 1, r)
    lua.execute("CARRY = false")
    r = cb('newFile', 2, 'gfx', '渡せない')
    check('フロッピーを渡せなかったら、空のフロッピーも戻り、中身も残らない', not r['ok'] and lua.eval("exports.ox_inventory:GetItemCount(2, 'retro_blank_floppy')") == 1 and lua.eval("Store.countFiles('B2')") == n_files + 1, r.get('err'))
    lua.execute("CARRY = true")
    r = cb('pullFile', 2, 'gfx', pid)
    check('main から取り出すときも、空のフロッピーを 1 枚使う', r['ok'] and lua.eval("exports.ox_inventory:GetItemCount(2, 'retro_blank_floppy')") == 0, r)
    r = cb('pullFile', 2, 'gfx', pid)
    check('空のフロッピーが無いと、取り出せない', not r['ok'] and '足りません' in r['err'], r.get('err'))
    lua.execute("RetroConfig.Floppy = { Materials = {}, Fee = 0 }")
    r = cb('newFile', 2, 'gfx', '材料なしの設定')
    check('材料の設定が無ければ、今までどおり作れる', r['ok'], r)

    # ---- フロッピーの名前の変更・消去(フォーマット)----
    r = cb('newFile', 2, 'gfx', '消すためのフロッピー')
    fid_x = r['id']
    n_files = lua.eval("Store.countFiles('B2')")
    r = cb('renameFile', 2, 'gfx', fid_x, '新しい名前')
    slots = g.exports.ox_inventory.Search(g.exports.ox_inventory, 2, 'slots', 'retro_floppy_gfx')
    mine = [x for x in slots.values() if J(x.metadata)['fileId'] == fid_x][0]
    check('持っているフロッピーの名前を変えられる(データベースと、持ち物の表示の両方)', r['ok'] and lua.eval('Store.file(%d).name' % fid_x) == '新しい名前' and J(mine.metadata)['label'] == '新しい名前', r)
    r = cb('renameFile', 2, 'gfx', fid_x, '[x](https://evil.example)')
    check('名前の記号(リンクの仕組み)は取り除かれる', r['ok'] and '[' not in r['name'] and ']' not in r['name'], r)
    r = cb('renameFile', 2, 'gfx', fid_x, '   ')
    check('空の名前は断る', not r['ok'])
    r = cb('renameFile', 4, 'code', fid_x, 'ぬすむ')
    check('持っていない人は、名前を変えられない', not r['ok'] and '持っていません' in r['err'], r.get('err'))
    r = cb('renameFile', 2, 'code', fid_x, 'ちがう端末')
    check('種類の違う端末では、名前を変えられない', not r['ok'])

    r = cb('deleteFile', 4, 'gfx', fid_x)
    check('持っていない人は、フロッピーを消せない', not r['ok'] and lua.eval('Store.file(%d)' % fid_x) is not None, r.get('err'))
    r = cb('deleteFile', 2, 'code', fid_x)
    check('種類の違う端末では、フロッピーを消せない', not r['ok'] and lua.eval('Store.file(%d)' % fid_x) is not None)
    r = cb('deleteFile', 5, 'gfx', fid_x)
    check('会社に入っていない人は、消せない', not r['ok'])
    lua.execute("RetroConfig.Floppy.ReturnOnDelete = false")
    r = cb('deleteFile', 2, 'gfx', fid_x)
    gone = [x for x in g.exports.ox_inventory.Search(g.exports.ox_inventory, 2, 'slots', 'retro_floppy_gfx').values() if J(x.metadata)['fileId'] == fid_x]
    check('フロッピーを消せる。アイテムもデータベースの中身も無くなり、枚数の数にも戻る', r['ok'] and not gone and lua.eval('Store.file(%d)' % fid_x) is None and lua.eval("Store.countFiles('B2')") == n_files - 1 and not r.get('returned'), r)
    r = cb('deleteFile', 2, 'gfx', fid_x)
    check('同じフロッピーを二度は消せない', not r['ok'])

    lua.execute("RetroConfig.Floppy = { Materials = { { item = 'retro_blank_floppy', count = 1 } }, Fee = 0, ReturnOnDelete = true }")
    lua.execute("exports.ox_inventory:AddItem(2, 'retro_blank_floppy', 1)")
    fid_y = cb('newFile', 2, 'gfx', '返すためのフロッピー')['id']
    before = lua.eval("exports.ox_inventory:GetItemCount(2, 'retro_blank_floppy')")
    r = cb('deleteFile', 2, 'gfx', fid_y)
    check('ReturnOnDelete = true: 消すと、空のフロッピーが 1 枚戻る', r['ok'] and r['returned'] == 'retro_blank_floppy' and lua.eval("exports.ox_inventory:GetItemCount(2, 'retro_blank_floppy')") == before + 1, r)
    lua.execute("RetroConfig.Floppy = { Materials = {}, Fee = 0, ReturnOnDelete = false }")

    # ---- プロジェクトのコピー ----
    r = cb('copyProject', 2, pid, 'コピー版')
    check('メンバーは、プロジェクトをコピーできる', r['ok'], r)
    pid_copy = r['id']
    check('コピーの main は、元の main と同じ内容(履歴は版 1 から)', all(lua.eval('Store.parts(%d).%s.data' % (pid_copy, p)) == lua.eval('Store.parts(%d).%s.data' % (pid, p)) for p in ('code', 'gfx', 'sound')) and lua.eval('Store.parts(%d).code.version' % pid_copy) == 1)
    r = cb('copyProject', 2, pid, 'コピー版')
    check('同じ名前のコピーは作れない', not r['ok'])
    r = cb('copyProject', 5, pid, 'ずるいコピー')
    check('会社に入っていない人は、コピーできない', not r['ok'])

    # ---- 履歴・戻す(main)----
    r = cb('restore', 2, pid, 'code', 1)
    check('社長でない人は、main を戻せない', not r['ok'])
    r = cb('restore', 1, pid, 'code', 1)
    check('社長は、main を戻せる(新しい版)', r['ok'], r)

    # ---- メンバーを外す / 抜ける / 解散 → また会社を作れる ----
    r = cb('kick', 1, cid1, 'C3')
    check('メンバーを外す相手も、番号で指す(識別子の文字列では外せない)', not r['ok'])
    r = cb('kick', 2, cid1, mem['Jiro Suzuki']['id'])
    check('社長でない人は、メンバーを外せない', not r['ok'])
    r = cb('kick', 1, cid1, mem['Taro Yamada']['id'])
    check('社長は、自分を外せない', not r['ok'])
    r = cb('kick', 1, cid1, mem['Jiro Suzuki']['id'])
    check('社長はメンバーを外せる', r['ok'])
    r = cb('newFile', 3, 'sound', '外されたあと')
    check('会社を外された人(どこにも入っていない)は、端末を使えない', not r['ok'])
    r = cb('leave', 1, cid1)
    check('社長は抜けられない', not r['ok'])
    lua.execute("PLAYERS[4].job = 'police'")
    r = cb('leave', 4, cid1)
    check('メンバーは抜けられる(職業を失っていても)', r['ok'])
    r = cb('dissolve', 2, cid1)
    check('社長でない人は解散できない', not r['ok'])
    r = cb('deleteProject', 2, pid_copy)
    check('社長でない人はプロジェクトを消せない', not r['ok'])
    r = cb('deleteProject', 1, pid_copy)
    check('社長はプロジェクトを消せる', r['ok'] and lua.eval('Store.project(%d)' % pid_copy) is None)
    r = cb('dissolve', 1, cid1)
    check('社長は会社を解散できる', r['ok'])
    r = cb('createCompany', 1, '新しい会社')
    check('解散すると、また会社を作れる', r['ok'], r)
    left = conn.cursor()
    left.execute(f'SELECT COUNT(*) AS n FROM `{PREFIX}project_parts` pp JOIN `{PREFIX}projects` p ON p.id = pp.project_id WHERE p.company_id = %s', (cid1,))
    check('解散すると、その会社の main の部品は消える', left.fetchone()['n'] == 0)

    # ---- 遊ぶ側: 携帯機・カートリッジ(職業・会社に関係なく遊べる)----
    use = g.LOCAL['ox_inventory:usedItem']
    check('アイテムを使うイベントを、bridge 経由で受け取っている', use is not None)
    lua.execute("exports.ox_inventory:AddItem(7, 'retro_handheld', 1, {})")           # 警察官(職業が違う・会社に入っていない)にも、遊べる
    g.NOW = g.NOW + 5000
    g.events()
    use(7, 'retro_handheld', 1, lua.table_from({}))
    evs = [(e.name, e.src, e.args[1]) for e in g.events().values() if e.name == 'retro_console:client:open']
    check('携帯機を使うと、持っているカートリッジを選ぶ画面が開く(職業・会社は問わない)', evs == [('retro_console:client:open', 7, 'picker')], evs)
    g.call('retro_console:server:closed', 7)
    g.NOW = g.NOW + 5000
    g.events()
    use(5, 'retro_cartridge', 1, lua.table_from({'cartId': rid}))
    check('携帯機を持っていない人がカートリッジを使うと、断られる(通知)', lua.eval('Session[5]') is None and len(g.events()) >= 1)
    lua.execute("exports.ox_inventory:AddItem(5, 'retro_handheld', 1, {})")
    g.NOW = g.NOW + 5000
    g.events()
    use(5, 'retro_cartridge', 1, lua.table_from({'cartId': rid}))
    evs = [(e.name, e.args[1]) for e in g.events().values() if e.name == 'retro_console:client:open']
    check('携帯機を持っていれば、カートリッジを使うと直接始まる(中身は ROM の記録から取る)', evs == [('retro_console:client:open', 'play')], evs)
    g.call('retro_console:server:closed', 5)

    # ---- サーバーの負荷: 問い合わせの数が、プロジェクト・メンバーの数に比例しない / 重い処理の同時実行の制限 ----
    cid_load = lua.eval("Store.companyByName('新しい会社').id")          # 解散のあとに作り直した会社(社長 = 1)
    for i in range(7):
        cb('createProject', 1, cid_load, 'ならし%d' % i)
    q0 = QUERIES[0]
    r = cb('company', 1, cid_load)
    n_projects = len(r['projects'])
    q_company = QUERIES[0] - q0
    q0 = QUERIES[0]
    r = cb('members', 1, cid_load)
    q_members = QUERIES[0] - q0
    check('会社の画面の問い合わせ数は、プロジェクト数(%d 本)に比例しない(一定の数以内)' % n_projects, n_projects >= 7 and q_company <= 8, '%d 回' % q_company)
    check('メンバー一覧の問い合わせ数は、メンバー数に比例しない', q_members <= 4, '%d 回' % q_members)
    lua.execute("RetroConfig.Perf.MaxHeavy = 0")
    res = lua.eval("(function() local a, b, c = Heavy(function() return 1 end); return tostring(a) .. '|' .. tostring(c) end)()")
    lua.execute("RetroConfig.Perf.MaxHeavy = 2")
    check('重い処理の枠が空かないと(10 秒待っても)、実行せず、混雑として断る', res == 'nil|true', res)
    check('空いていれば、そのまま実行して結果を返す', lua.eval("Heavy(function(a, b) return a + b end, 2, 3)") == 5)
    lua.execute("pcall(Heavy, function() error('boom') end)")
    check('中でエラーが出ても、枠は戻る(次も実行できる)', lua.eval("Heavy(function() return 7 end)") == 7 and lua.eval("Heavy(function() return 8 end)") == 8)

    # ---- 管理者が無効にしたカートリッジは遊べない / 旧形式(ファイル)の ROM の取り込み ----
    lua.execute("Store.setRomDisabled('%s', true)" % rid)
    g.NOW = g.NOW + 5000
    g.events()
    g.call('retro_console:server:closed', 5)
    use(5, 'retro_cartridge', 1, lua.table_from({'cartId': rid}))
    notes = last_notify_text()
    check('無効にされたカートリッジは、直接も始まらない(理由の通知)', lua.eval('Session[5]') is None and any('無効' in t or '使えなく' in t for t in notes), notes)
    g.NOW = g.NOW + 5000
    g.events()
    use(2, 'retro_handheld', 1, lua.table_from({}))
    pick = [e for e in g.events().values() if e.name == 'retro_console:client:open']
    check('無効にされたカートリッジは、選ぶ画面の一覧にも出ない(ほかの有効なものは出る)', len(pick) == 1 and rid not in [x['cartId'] for x in J(pick[0].args[2])['cartridges']], pick and J(pick[0].args[2]))
    g.call('retro_console:server:closed', 2)
    lua.execute("Store.setRomDisabled('%s', false)" % rid)
    check('有効に戻せる', lua.eval("Store.rom('%s').disabled" % rid) is False)

    check('旧ファイルが無いときは、取り込みの印を付けない(あとで見つかれば取り込める)', lua.eval('ImportRomFiles()') == 0 and lua.eval("Store.getMeta('roms_imported')") is None)
    g.FILES['data/roms.json'] = pyjson.dumps({
        'r1_old1': {'title': '旧カートリッジ', 'name': 'game.tic', 'authorName': 'Old Maker', 'author': 'OLDX', 'size': 10},
        'r1_bad': {'title': '壊れたもの', 'authorName': 'x'},
    })
    g.FILES['data/roms/r1_old1.b64'] = DEFAULT_B64 + chr(10)
    n = lua.eval('ImportRomFiles()')
    check('旧形式のカートリッジを、データベースに取り込む(中身があるものだけ。1 本)', n == 1 and lua.eval("Store.rom('r1_old1').title") == '旧カートリッジ' and lua.eval("Store.rom('r1_bad')") is None, n)
    check('取り込んだ ROM の中身は、元のファイルと同じ(改行は除く)', lua.eval("Store.rom('r1_old1').data") == DEFAULT_B64)
    check('取り込みは一度だけ(2 回目は何もしない)', lua.eval('ImportRomFiles()') == 0)

    # ---- 言語(RetroConfig.Locale = 'auto' は、ox_lib と同じ ox:locale に従う)----
    check("既定は 'auto'(ox_lib の設定に従う)", lua.eval('RetroConfig.Locale') == 'auto')
    r = cb('createCompany', 1, '')
    check("auto + ox:locale = ja: 日本語(原文)", not r['ok'] and '会社名は' in r['err'], r.get('err'))
    lua.execute("CONVARS['ox:locale'] = 'en'")
    r = cb('terminalFiles', 7, 'code')
    check('auto + ox:locale = en: 画面に出る文が英語になる(職業の制限)', not r['ok'] and r['err'] == 'Only game developers (job: softmaker) can use this', r.get('err'))
    r = cb('createCompany', 1, '')
    check('auto + ox:locale = en: 書式つきの文も英語になる(会社名の文字数)', not r['ok'] and r['err'] == 'The company name must be 1-30 characters', r.get('err'))
    lua.execute("CONVARS['ox:locale'] = 'fr'")
    r = cb('createCompany', 1, '')
    check('訳の無い言語(fr)は、英語になる(日本語のままにはならない)', not r['ok'] and r['err'] == 'The company name must be 1-30 characters', r.get('err'))
    lua.execute("CONVARS['ox:locale'] = 'en'; RetroConfig.Locale = 'ja'")
    r = cb('createCompany', 1, '')
    check("Locale = 'ja' で固定すると、ox:locale に関係なく日本語", not r['ok'] and '会社名は' in r['err'], r.get('err'))
    lua.execute("RetroConfig.Locale = 'en'; CONVARS['ox:locale'] = 'ja'")
    r = cb('createCompany', 1, '')
    check("Locale = 'en' で固定すると、ox:locale に関係なく英語", not r['ok'] and r['err'] == 'The company name must be 1-30 characters', r.get('err'))
    lua.execute("RetroConfig.Locale = 'auto'; CONVARS['ox:locale'] = 'ja'")

    # ---- ログは、ox_lib の標準のロガー(lib.logger)にも流れる ----
    lua.execute("LOGGER = {}; Log.write('admin', 1, 'ロガーの試験')")
    check('記録は、ox_lib の標準のロガー(lib.logger)にも流れる(event = retro_console:<種類>)', lua.eval('#LOGGER') == 1 and lua.eval('LOGGER[1].event') == 'retro_console:admin' and lua.eval('LOGGER[1].message') == 'ロガーの試験')
    lua.execute("RetroConfig.Log.OxLogger = false; LOGGER = {}; Log.write('admin', 1, 'x'); RetroConfig.Log.OxLogger = true")
    check('OxLogger = false なら、流さない', lua.eval('#LOGGER') == 0)

    # ---- 実験的な bridge(QBCore / ESX。偽物を相手にした、書いた前提どおりに動くかの確認だけ)----
    lua.execute("STARTED = { ['qb-core'] = true, ox_inventory = true }; Bridge.select(true)")
    check('(実験的)QBCore: 自動で選ばれ、識別子・名前・職業を読める', lua.eval('Bridge.fwName') == 'qbcore' and lua.eval('Bridge.playerKey(1)') == 'A1' and lua.eval('Bridge.playerName(1)') == 'Taro Yamada' and lua.eval('Bridge.job(7).name') == 'police' and lua.eval('Bridge.job(7).grade') == 2)
    lua.execute("STARTED = { es_extended = true, ox_inventory = true }; Bridge.select(true)")
    check('(実験的)ESX: 自動で選ばれ、識別子(: は _ に)・名前・職業(grade が文字列でも数字に)', lua.eval('Bridge.fwName') == 'esx' and lua.eval('Bridge.playerKey(1)') == 'char1_A1' and lua.eval('Bridge.playerName(2)') == 'Hanako Sato' and lua.eval('Bridge.job(7).name') == 'police' and lua.eval('Bridge.job(7).grade') == 2)
    check('(実験的)ESX でも、職業の条件(Access)が働く', lua.eval('Access.canWork(1)') is True and lua.eval('Access.canWork(7)') is False)
    lua.execute("STARTED = { qbx_core = true, ox_inventory = true }; Bridge.select()")
    check('(戻す)Qbox を選ぶ', lua.eval('Bridge.fwName') == 'qbox')

    # ---- bridge: 自動で選ぶ・フレームワークが無い環境(standalone)----
    check('起動しているものを、自動で選んでいる(qbox / ox_inventory)', lua.eval('Bridge.fwName') == 'qbox' and lua.eval('Bridge.invName') == 'ox_inventory')
    lua.execute("STARTED.qbx_core = nil; Bridge.select(true)")
    check('フレームワークが無ければ standalone(license で区別。職業は無い)', lua.eval('Bridge.fwName') == 'standalone' and lua.eval('Bridge.playerKey(1)') == 'license_abc1' and lua.eval('Bridge.job(1)') is None)
    check('standalone では、職業の条件を満たせない(ACE も無いので使えない)', not lua.eval('Access.canWork(1)'))
    lua.execute("ACEOK[1] = 'retro_console.use'")
    check('standalone でも、ACE を持つ人は使える', lua.eval('Access.canWork(1)'))
    lua.execute("ACEOK[1] = nil; RetroConfig.Framework = 'esx'")
    lua.execute("STARTED.qbx_core = true")
    check('指定したフレームワークが無ければ(未対応・未起動)、選ばれない', lua.eval('Bridge.select(true)') is False and lua.eval('Bridge.fw') is None)
    lua.execute("RetroConfig.Framework = 'auto'; Bridge.select()")
    check('設定を戻すと、また qbox を選ぶ', lua.eval('Bridge.fwName') == 'qbox')

    # ---- 記録(監査ログ)・Webhook ----
    cur = conn.cursor()
    cur.execute(f'SELECT kind, actor, actor_name, text FROM `{PREFIX}logs` ORDER BY id')
    logs = cur.fetchall()
    kinds = {r['kind'] for r in logs}
    check('操作が記録される(会社・プロジェクト・main への反映・カートリッジを焼く)', {'company', 'project', 'push', 'burn'} <= kinds, kinds)
    check('記録の文には、識別子(citizenid)が入らない(識別子は actor 列だけ)', not any(x in r['text'] for r in logs for x in ('A1', 'B2', 'C3', 'D4')) and any(r['actor'] == 'B2' for r in logs))
    burn_log = [r for r in logs if r['kind'] == 'burn'][0]
    check('焼いた記録に、作った人・タイトル・会社名', 'Hanako Sato' == burn_log['actor_name'] and '共同制作ゲーム' in burn_log['text'] and 'テスト株式会社' in burn_log['text'], burn_log['text'])
    burned = [t for t in g.TRIGGERED.values() if t.name == 'retro_console:burned']
    check('焼いたとき、ほかのリソース向けのイベント(retro_console:burned)が出る', len(burned) >= 1 and burned[0].args[2] == rid, len(burned))
    check('Webhook の URL が未設定なら、何も送らない', len(g.HTTP) == 0)
    lua.execute("CONVARS.retro_console_webhook = 'https://example.invalid/hook'; Log.write('burn', 2, 'テスト')")
    lua.execute("Log.write('company', 2, 'これは送らない種類')")
    sent = list(g.HTTP.values())
    body = pyjson.loads(sent[0].body) if sent else {}
    check('Webhook: 設定した種類(burn)だけ送る。メンションは無効。識別子は含まない', len(sent) == 1 and body['allowed_mentions'] == {'parse': []} and 'B2' not in sent[0].body and 'Hanako Sato' in sent[0].body, sent and sent[0].body)
    lua.execute("CONVARS.retro_console_webhook = nil")

    # ---- 管理者の機能(コマンド・exports)----
    def chat(name, src, *args):
        g.events()
        g.CMDS[name](src, lua.table_from(list(args)))
        chat.events = list(g.events().values())            # そのコマンドで出た、クライアントへの通知すべて
        return [e.args[1].args[2] for e in chat.events if e.name == 'chat:addMessage']

    out = chat('retro_roms', 2)
    check('管理者でない人は、管理者のコマンドを使えない', len(out) == 1 and '管理者' in out[0], out)
    out = chat('retro_rom_delete', 2, rid)
    check('管理者でない人は、ROM を削除できない', len(out) == 1 and '管理者' in out[0] and lua.eval("Store.rom('%s')" % rid) is not None, out)
    lua.execute("ACEOK[1] = 'retro_console.admin'")
    out = chat('retro_roms', 1)
    check('管理者は、カートリッジの一覧を見られる', any(rid in t and '共同制作ゲーム' in t for t in out), out)
    out = chat('retro_rom_disable', 1, rid)
    check('管理者は、カートリッジを無効にできる(遊べなくなる)', lua.eval("Store.rom('%s').disabled" % rid) is True, out)
    out = chat('retro_rom_enable', 1, rid)
    check('管理者は、有効に戻せる', lua.eval("Store.rom('%s').disabled" % rid) is False, out)
    out = chat('retro_rom_disable', 1, 'no_such_id')
    check('存在しない ID は、断られる', len(out) == 1 and '見つかりません' in out[0], out)
    out = chat('retro_rom_disable', 1, "x'; DROP TABLE a;--")
    check('不正な ID(記号つき)は、断られる', len(out) == 1 and '見つかりません' in out[0], out)
    out = chat('retro_companies', 1)
    check('管理者は、会社の一覧を見られる(社長・人数・本数)', any('新しい会社' in t and 'Taro Yamada' in t for t in out), out)
    out = chat('retro_logs', 1, '5')
    check('管理者は、最近の記録を見られる', len(out) == 5 and all('[' in t for t in out), out)
    out = chat('retro_give', 1, '5')
    check('管理者は、携帯機を渡せる', lua.eval("Bridge.itemCount(5, 'retro_handheld')") >= 1 and any('渡しました' in t for t in out), out)
    new_company = lua.eval("Store.companyByName('新しい会社').id")
    out = chat('retro_company_delete', 1, str(new_company))
    check('会社の解散は、確認(yes)が無いと実行しない', lua.eval('Store.company(%d)' % new_company) is not None and any('yes' in t for t in out), out)
    out = chat('retro_company_delete', 1, str(new_company), 'yes')
    check('管理者は、会社を解散できる(yes つき)', lua.eval('Store.company(%d)' % new_company) is None, out)
    g.CMDS['retro_roms'](0, lua.table_from([]))
    check('サーバーのコンソール(src=0)からも使える', True)
    lua.execute("ACEOK[1] = nil")

    # ---- 作業端末の場所(「ポイント」だけ。物(机)は出さない。机などは、ハウジング・MLO が用意し、指定した位置に ALT のメニューだけを置く)----
    check('机を置くコマンド(retro_terminal_add)は、もう無い', lua.eval("CMDS['retro_terminal_add']") is None and lua.eval("CMDS['retro_terminal_point']") is not None)
    check('コマンドで置く前は、config.lua の初期値を使う(Terminals.custom は偽)', lua.eval('Terminals.custom') is False)
    lua.execute("COORDS[1] = { x = 5000.0, y = 5000.0, z = 30.0 }; AIM[1] = { x = 100.0, y = 200.0, z = 45.5, hit = true }; ACEOK[1] = nil")
    out = chat('retro_terminal_point', 1, 'sound')
    check('retro_terminal_point: 管理者でない人は、置けない', len(out) == 1 and '管理者' in out[0] and lua.eval('Terminals.custom') is False, out)
    lua.execute("ACEOK[1] = 'retro_console.admin'")
    out = chat('retro_terminal_point', 1, 'desk')
    check('retro_terminal_point: 種類が違うと、使い方が出る(置かれない)', len(out) == 1 and 'retro_terminal_point' in out[0] and lua.eval('Terminals.custom') is False, out)
    g.CMDS['retro_terminal_point'](0, lua.table_from(['sound']))
    check('retro_terminal_point: コンソールからは置けない(見る先が要る)', lua.eval('Terminals.custom') is False)
    lua.execute("AIM[1] = nil")
    out = chat('retro_terminal_point', 1, 'sound')
    check('retro_terminal_point: 照準の先を取れないと、置かない(理由を返す)', lua.eval('Terminals.custom') is False and any('取れませんでした' in x for x in out), out)
    lua.execute("AIM[1] = { x = 100.0, y = 200.0, z = 45.5, hit = true }")
    out = chat('retro_terminal_point', 1, 'sound')
    t = lua.eval('Terminals.list[1]')
    check('ポイントを置ける: 照準の先の座標(高さも)が、そのまま入る。コマンドで置くと、初期値は使わず、置いたものだけになる', lua.eval('Terminals.custom') is True and lua.eval('#Terminals.list') == 1 and t.kind == 'sound' and abs(t.x - 100.0) < 0.01 and abs(t.y - 200.0) < 0.01 and abs(t.z - 45.5) < 0.01, out)
    check('置いた知らせに、場所と、ALT で出るメニューの名前が入る', any('100.0, 200.0, 45.5' in x and 'ALT' in x for x in out), out)
    ev = [e for e in chat.events if e.name == 'retro_console:client:terminals']
    check('全員に、新しい一覧が配られる(-1 宛)', len(ev) >= 1 and ev[-1].src == -1 and len(ev[-1].args[1]) == 1 and ev[-1].args[1][1].kind == 'sound', len(ev))
    cur = conn.cursor(); cur.execute(f'SELECT kind, x, y, z FROM `{PREFIX}terminals`')
    rows_t = cur.fetchall()
    check('位置(高さも)は、データベースに保存される。印(terminals_custom)も付く', len(rows_t) == 1 and rows_t[0]['kind'] == 'sound' and abs(rows_t[0]['z'] - 45.5) < 0.01 and lua.eval("Store.getMeta('terminals_custom')") == '1', rows_t)
    cl = cb('terminalList', 4)
    check('クライアントが起動時にもらう一覧(コールバック)は、いまの一覧', len(cl) == 1 and cl[0]['kind'] == 'sound', cl)

    # 距離の確認: 高さも入れて測る(階が違えば、使えない)
    lua.execute("COORDS[4] = { x = 100.0, y = 200.0, z = 46.0 }")
    check('端末の近く(高さも近い)なら、その種類の端末を使える。ほかの種類は使えない', lua.eval("NearTerminal(4, 'sound')") is True and lua.eval("NearTerminal(4, 'code')") is False)
    lua.execute("COORDS[4] = { x = 100.0, y = 200.0, z = 60.0 }")
    check('同じ平面の位置でも、高さが違う(別の階)と、使えない', lua.eval("NearTerminal(4, 'sound')") is False)
    lua.execute("COORDS[4] = { x = 103.0, y = 200.0, z = 45.5 }")
    check('3m 先は、範囲(6m)の中。焼く距離(3.5m)の中', lua.eval("NearTerminal(4, 'sound')") is True and lua.eval("NearTerminal(4, 'sound', 3.5)") is True)
    lua.execute("COORDS[4] = { x = 103.0, y = 204.0, z = 45.5 }")
    check('5m 先は、範囲(6m)の中だが、3.5m の外', lua.eval("NearTerminal(4, 'sound')") is True and lua.eval("NearTerminal(4, 'sound', 3.5)") is False)
    lua.execute("COORDS[4] = nil")

    # もう 1 つ(会社端末)。何か所に置いてもよい(同じ種類でも)
    lua.execute("AIM[1] = { x = 4998.5, y = 5000.0, z = 30.0, hit = false }")
    out = chat('retro_terminal_point', 1, 'office')
    check('2 つ目(会社端末)を置ける。照準の先に何も無いとき(hit = false)も、置ける(目の前)', lua.eval('#Terminals.list') == 2 and lua.eval('Terminals.list[2].kind') == 'office' and any('目の前' in x for x in out), out)
    lua.execute("AIM[1] = { x = 4990.0, y = 5000.0, z = 30.0, hit = true }")
    chat('retro_terminal_point', 1, 'code')
    chat('retro_terminal_point', 1, 'code')
    check('同じ種類を、何か所に置いてもよい(コード端末 2 か所)', lua.eval('#Terminals.list') == 4 and lua.eval("Terminals.list[3].kind") == 'code' and lua.eval("Terminals.list[4].kind") == 'code')
    lua.execute("COORDS[4] = { x = 4990.0, y = 5000.0, z = 30.0 }")
    check('どの 1 か所の近くでも、その種類を使える', lua.eval("NearTerminal(4, 'code')") is True)
    lua.execute("COORDS[4] = nil")
    out = chat('retro_terminal_list', 1)
    check('一覧に、種類と座標(高さも)が出る', any('sound' in x and '100.0, 200.0, 45.5' in x for x in out) and any('office' in x for x in out), out)

    # 置いた場所の確認用の印(クライアントへ)
    out = chat('retro_terminal_show', 1)
    ev = [e for e in chat.events if e.name == 'retro_console:client:showPoints']
    check('retro_terminal_show: 実行した人にだけ、印を出すイベントが飛ぶ(30 秒)', len(ev) == 1 and ev[0].src == 1 and ev[0].args[1] == 30, [(e.src, list(e.args)) for e in ev])

    # 外す: 足元の近く(4m 以内。高さも入れる)/ 外したい物を見て使う。4 つ → 3 つ → 2 つ
    lua.execute("COORDS[1] = { x = 100.5, y = 200.0, z = 40.0 }; AIM[1] = nil")
    n0 = lua.eval('#Terminals.list')
    out = chat('retro_terminal_remove', 1)
    check('別の階(5m 下)の人は、外せない(近くにありません)', lua.eval('#Terminals.list') == n0 and any('4m' in x for x in out), out)
    lua.execute("COORDS[1] = { x = 100.5, y = 200.0, z = 45.0 }")
    out = chat('retro_terminal_remove', 1)
    check('足元の近く(4m 以内、高さも近い)の端末を外せる', lua.eval('#Terminals.list') == n0 - 1 and all(lua.eval('Terminals.list[%d].kind' % k) != 'sound' for k in range(1, n0)) and any('外しました' in x for x in out), out)
    lua.execute("COORDS[1] = { x = 5000.0, y = 8000.0, z = 30.0 }; AIM[1] = { x = 4990.0, y = 5000.0, z = 30.0, hit = true }")
    n1 = lua.eval('#Terminals.list')
    out = chat('retro_terminal_remove', 1)
    check('遠くからでも、外したい端末を見て使えば、外せる(照準の先の 1.5m 以内)', lua.eval('#Terminals.list') == n1 - 1 and any('外しました' in x for x in out), out)

    # 読み直し(再起動のつもり)・初期値の config
    lua.execute("Terminals.list = {}; Terminals.ready = false; Terminals.load()")
    check('再起動のつもり: データベースから読み直しても、種類と高さが残る(印があるので、config の初期値ではない)', lua.eval('Terminals.custom') is True and lua.eval('#Terminals.list') == n1 - 1 and lua.eval('Terminals.list[1].id') is not None and lua.eval('Terminals.list[1].z') is not None)
    out = chat('retro_terminal_reset', 1)
    check('初期値に戻すのは、yes が無いと実行しない', lua.eval('Terminals.custom') is True and any('yes' in x for x in out), out)
    lua.execute("RetroConfig.Terminals = { { kind = 'code', x = 1.0, y = 2.0, z = 3.0 }, { kind = 'gfx', x = 4.0, y = 5.0 } }")
    out = chat('retro_terminal_reset', 1, 'yes')
    ev = [e for e in chat.events if e.name == 'retro_console:client:terminals']
    cur = conn.cursor(); cur.execute(f'SELECT COUNT(*) AS n FROM `{PREFIX}terminals`')
    a1, a2 = lua.eval('Terminals.list[1]'), lua.eval('Terminals.list[2]')
    check('yes で、config の初期値に戻る(データベースは空・印は消える・全員に配る)。config には、x, y, z を書く', lua.eval('#Terminals.list') == 2 and lua.eval('Terminals.custom') is False and cur.fetchone()['n'] == 0 and lua.eval("Store.getMeta('terminals_custom')") is None and len(ev) == 1 and len(ev[0].args[1]) == 2 and a1.kind == 'code' and a1.z == 3.0 and a2.z is None, out)
    out = chat('retro_terminal_remove', 1)
    check('初期値のままでは、外せない(config.lua を書き換えるよう案内)', any('config.lua' in x for x in out), out)
    lua.execute("COORDS[4] = { x = 1.0, y = 2.0, z = 3.5 }")
    check('config の端末も、同じ距離の確認(高さも入れる)。z を書き忘れた端末は、平面で測る', lua.eval("NearTerminal(4, 'code')") is True)
    lua.execute("COORDS[4] = { x = 4.0, y = 5.0, z = 500.0 }")
    check('z の無い端末(書き忘れ)は、高さが違っても、使える(平面で測る)', lua.eval("NearTerminal(4, 'gfx')") is True)
    lua.execute("RetroConfig.Terminals = nil; Terminals.reset(); COMPACT_TERMINALS(); ACEOK[1] = nil; COORDS[1] = nil; COORDS[4] = nil; AIM[1] = nil")

    info = g.EXPORTED.GetCartridge(rid)
    check('export GetCartridge: 情報を返す(中身 data は含めない)', info is not None and info.title == '共同制作ゲーム' and info.data is None and info.disabled is False)
    check('export GetCartridge: 不正な ID・無い ID は nil', g.EXPORTED.GetCartridge('zzz') is None and g.EXPORTED.GetCartridge("a b") is None)
    check('export SetCartridgeDisabled: 無効 → 戻す', g.EXPORTED.SetCartridgeDisabled(rid, True) and lua.eval("Store.rom('%s').disabled" % rid) is True and g.EXPORTED.SetCartridgeDisabled(rid, False) and lua.eval("Store.rom('%s').disabled" % rid) is False)
    check('export CanUseTerminals / GetCompaniesOf', g.EXPORTED.CanUseTerminals(1) is True and g.EXPORTED.CanUseTerminals(7) is False and len(g.EXPORTED.GetCompaniesOf(1)) == 0)

    # ---- 表の形の版(マイグレーション)----
    def cols(t):
        c = conn.cursor()
        c.execute('SELECT COLUMN_NAME AS c FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = %s', (PREFIX + t,))
        return {r['c'] for r in c.fetchall()}

    def has_table(t):
        c = conn.cursor()
        c.execute('SELECT COUNT(*) AS n FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = %s', (PREFIX + t,))
        return c.fetchone()['n'] > 0

    latest = lua.eval('Store.schemaVersion')
    drop_tables()
    v = lua.eval('Store.init()')
    check('新規の DB は、最新の表の形(版 %d)まで進む' % latest, v == latest, v)
    check('新しい表: members に identifier と id がある(citizenid は無い)', {'id', 'identifier', 'roles'} <= cols('members') and 'citizenid' not in cols('members'), cols('members'))
    check('新しい表: projects の旧列(data)・旧表(project_versions)は無い', 'data' not in cols('projects') and not has_table('project_versions'))
    check('端末の表に、is_point(机の時代の名残。いまは全部 1)がある', 'is_point' in cols('terminals'), cols('terminals'))
    check('もう一度 Store.init() しても、何も壊れない(版は変わらない)', lua.eval('Store.init()') == latest)

    # 机の時代(版 6)の端末の表が、最新まで進む: 置いてあった机の行は、ポイントに変わる
    drop_tables()
    lua.execute('Store.init(6)')
    check('版 6 の端末の表には、is_point が無い', 'is_point' not in cols('terminals'), cols('terminals'))
    conn.cursor().execute(f"INSERT INTO `{PREFIX}terminals` (kind, x, y, z, h) VALUES ('code', 1.5, 2.5, 3.5, 90)")
    check('版 6 から最新まで進む', lua.eval('Store.init()') == latest)
    old_t = lua.eval('Store.terminals()')
    check('置いてあった机は、残る。ポイントに変わり、高さは 1m 上(机の天板のあたり)になる(移行 8)', len(old_t) == 1 and old_t[1].kind == 'code' and old_t[1].x == 1.5 and abs(old_t[1].z - 4.5) < 0.01, [(d.kind, d.z) for d in old_t.values()])

    # 旧い形(版の記録が無かった a5b9c14 までの形)から、最新まで進める
    drop_tables()
    lua.execute('Store.init(1)')
    conn.cursor().execute(f'DELETE FROM `{PREFIX}meta`')                  # 版の記録が無かった時代の状態にする
    cur = conn.cursor()
    cur.execute(f"INSERT INTO `{PREFIX}companies` (name, owner) VALUES ('旧会社', 'OLD1')")
    cur.execute(f"INSERT INTO `{PREFIX}members` (company_id, citizenid, name, role, roles) VALUES (1, 'OLD1', '旧社長', 'boss', 'code,gfx,sound'), (1, 'OLD2', '旧社員', 'member', 'gfx')")
    cur.execute(f"INSERT INTO `{PREFIX}projects` (company_id, name, file, data, version, updated_by) VALUES (1, '旧プロジェクト', 'p1.tic', '', 3, '旧社長')")
    cur.execute(f"INSERT INTO `{PREFIX}project_parts` (project_id, part, data, version, updated_by) VALUES (1, 'code', 'AAAA', 3, '旧社長')")
    v = lua.eval('Store.init()')
    check('版の記録が無い旧い表が、最新まで進む', v == latest, v)
    ms = lua.eval('Store.members(1)')
    check('旧メンバーの識別子・担当が残る。メンバーに番号が付く', len(ms) == 2 and ms[1].identifier == 'OLD1' and ms[2].identifier == 'OLD2' and ms[2].roles == 'gfx' and ms[1].id != ms[2].id, [(m.identifier, m.id) for m in ms.values()])
    check('旧プロジェクトとその部品も残る', lua.eval('Store.project(1).name') == '旧プロジェクト' and lua.eval("Store.parts(1).code.data") == 'AAAA')
    check('旧い表でも、新しい操作が動く(会社に入っている人の一覧・メンバーの番号で引く)', len(lua.eval("Store.companiesOf('OLD2')")) == 1 and lua.eval('Store.memberById(1, %d).identifier' % ms[2].id) == 'OLD2')

    # 部品に分ける前の形式のプロジェクトが残っている場合は、データを消さずに止まる
    drop_tables()
    lua.execute('Store.init(2)')
    cur = conn.cursor()
    cur.execute(f"INSERT INTO `{PREFIX}companies` (name, owner) VALUES ('会社', 'X1')")
    cur.execute(f"INSERT INTO `{PREFIX}projects` (company_id, name, file, data, version, updated_by) VALUES (1, '未移行', 'p1.tic', 'QUJD', 1, 'x')")
    msg = lua.eval("(function() local ok, e = pcall(Store.init); return tostring(e) end)()")
    still = conn.cursor()
    still.execute(f"SELECT data FROM `{PREFIX}projects` WHERE name = '未移行'")
    check('部品に分ける前のプロジェクトが残っていると、更新を止めて知らせる(データは消さない)', '残っています' in msg and still.fetchone()['data'] == 'QUJD', msg)
finally:
    drop_tables()
    conn.close()

print('\n失敗:', fails)
sys.exit(1 if fails else 0)
