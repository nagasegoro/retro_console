"""client/company_ui.lua のメニューの組み立て(テンプレートの選択・チュートリアル)の試験。ox_lib とサーバーの返事は、偽物。
ゲーム内の見た目(ox_lib の画面)は、これでは確かめられない。ここで見るのは、「どんなメニューを出すか」「選んだら、サーバーに何を送るか」。

使い方(lupa の入った Python で):  python -X utf8 tools/test/test_client_menu.py <リソースのフォルダ>
"""
import os
import sys

from lupa import LuaRuntime

ROOT = sys.argv[1]
lua = LuaRuntime()
fails = 0


def check(label, cond, extra=''):
    global fails
    print(('OK   ' if cond else 'FAIL ') + label + (('  ' + str(extra)[:200]) if extra else ''))
    if not cond:
        fails += 1


lua.execute(r'''
RetroConfig = { Locale = 'ja', TerminalInfo = {
  office = { label = '会社端末', floppy = '' },
  code = { label = 'コード端末', floppy = 'コードのフロッピー' },
  gfx = { label = '絵の端末', floppy = '絵のフロッピー' },
  sound = { label = '音楽端末', floppy = '音のフロッピー' },
} }
CONTEXTS, SHOWN, SENT, NOTES, ALERTS, INPUTS = {}, {}, {}, {}, {}, {}
INPUT_ANSWER = { 'マイゲーム' }
CANNED = {}
function RegisterNetEvent() end
function RegisterCommand() end
function AddEventHandler() end
function CreateThread() end
function Wait() end
exports = setmetatable({}, { __index = function() return function() end end })
lib = {
  callback = { await = function(name, delay, ...)
    local short = name:gsub('^retro_console:cb:', '')
    SENT[#SENT + 1] = { name = short, args = table.pack(...) }
    local r = CANNED[short]
    if type(r) == 'function' then return r(...) end
    return r
  end },
  registerContext = function(c) CONTEXTS[c.id] = c end,
  showContext = function(id) SHOWN[#SHOWN + 1] = id end,
  hideContext = function() end,
  inputDialog = function(title, fields) INPUTS[#INPUTS + 1] = { title = title, fields = fields }; return INPUT_ANSWER end,
  alertDialog = function(d) ALERTS[#ALERTS + 1] = d; return 'confirm' end,
  notify = function(n) NOTES[#NOTES + 1] = n end,
}
''')
lua.execute(open(os.path.join(ROOT, 'locales', 'init.lua'), encoding='utf-8').read())
lua.execute(open(os.path.join(ROOT, 'locales', 'en.lua'), encoding='utf-8').read())
lua.execute(open(os.path.join(ROOT, 'client', 'company_ui.lua'), encoding='utf-8').read())
# 厳しい設定: 定義していない名前(global)を使ったら、その場でエラーにする(ゲームでは、これが「何も起きない」になる)
lua.execute("setmetatable(_G, { __index = function(_, k) error('undefined global: ' .. tostring(k), 2) end })")

lua.execute(r'''
CANNED.companies = { ok = true, companies = { { id = 1, name = 'テスト社', role = 'boss' } }, foundFee = 3000, foundAt = 'office' }
CANNED.company = { ok = true, company = { id = 1, name = 'テスト社', role = 'boss', roles = 'code,gfx,sound' }, projects = {}, memberCount = 1 }
CANNED.templates = { ok = true, default = 'blank', templates = {
  { id = 'blank', label = 'からっぽ', desc = 'd1', icon = 'file' },
  { id = 'action', label = 'アクション(横スクロール)', desc = 'd2', icon = 'person-running', controls = '矢印: 動く / Z: ジャンプ' },
  { id = 'rpg', label = 'たんけん(RPG)', desc = 'd3', icon = 'map', controls = '矢印: 歩く' },
} }
CANNED.createProject = { ok = true, id = 5 }
''')

# 会社端末の最初のメニュー = はじめかた / ロム作成メニュー / 会社管理メニュー の 3 つ(この順)。会社の管理とロムは、分かれている
lua.execute("OpenTerminalMenu('office')")
office = lua.eval("CONTEXTS.retro_office")
oopts = list(office.options.values())
check('会社端末の最初のメニューは、はじめかた・ロム作成メニュー・会社管理メニューの 3 つ(この順)', [o.title for o in oopts] == ['はじめかた(チュートリアル)', 'ロム作成メニュー', '会社管理メニュー'], [o.title for o in oopts])
check('いちばん上のメニューなので、戻る先は無い。タイトルは「会社端末」', office.menu is None and office.title == '会社端末', (office.menu, office.title))
check('チュートリアルのアイコン', oopts[0].icon == 'graduation-cap')


def open_manage():
    """会社端末 → 会社管理メニュー を開いて、その選択肢の一覧を返す"""
    lua.execute("OpenTerminalMenu('office')")
    [o for o in list(lua.eval("CONTEXTS.retro_office").options.values()) if o.title == '会社管理メニュー'][0].onSelect()
    return lua.eval("CONTEXTS.retro_manage")


# 会社に入っていない人(はじめて使う人): 「会社をつくる」に、費用($3000)と場所(会社端末)の説明が付く。(chr などの未定義の関数を使っていると、ここでエラー)
lua.execute("CANNED.companies = { ok = true, companies = {}, foundFee = 3000, foundAt = 'office' }")
mg = open_manage()
fresh = list(mg.options.values())
check('会社管理メニューの戻る先は、会社端末のメニュー。タイトルは「会社管理メニュー」', mg.menu == 'retro_office' and mg.title == '会社管理メニュー', (mg.menu, mg.title))
check('会社管理メニューに、チュートリアルやロムの焼く項目は無い(分けた)', not any('チュートリアル' in o.title or '焼' in o.title or 'ロム' in o.title for o in fresh), [o.title for o in fresh])
found = [o for o in fresh if o.title == '会社をつくる'][0]
check('会社をつくる(会社に入っていない人): 費用と場所の説明が、改行つきで付く。選べる', '$3000' in found.description and '会社端末' in found.description and '\n' in found.description and not found.disabled, found.description)
lua.execute("INPUT_ANSWER = { 'あたらしい会社' }; SENT = {}; CANNED.createCompany = { ok = true, id = 9 }")
found.onSelect()
sent = lua.eval("(function() for _, s in ipairs(SENT) do if s.name == 'createCompany' then return s end end end)()")
check('「会社をつくる」を選ぶと、名前の入力欄 → サーバーに createCompany を送る', sent is not None and sent.args[1] == 'あたらしい会社' and lua.eval("INPUTS[#INPUTS].title") == '会社をつくる')
lua.execute("INPUT_ANSWER = { 'マイゲーム' }")
lua.execute("CANNED.companies = { ok = true, companies = { { id = 1, name = 'テスト社', role = 'boss' } }, foundFee = 3000, foundAt = 'office' }")
opts = list(open_manage().options.values())

# チュートリアル(会社端末の最初のメニューから): 4 ページ。「つぎへ」で進み、最後は「とじる」
lua.execute("OpenTerminalMenu('office'); ALERTS = {}")
list(lua.eval("CONTEXTS.retro_office").options.values())[0].onSelect()
alerts = lua.eval('ALERTS')
n = len(alerts)
labels = [alerts[i + 1].labels.confirm for i in range(n)]
check('チュートリアルは 4 ページ。最後のページのボタンだけ「とじる」', n == 4 and labels == ['つぎへ', 'つぎへ', 'つぎへ', 'とじる'], labels)
check('各ページの本文は、空でない(Markdown)', all(len(alerts[i + 1].content) > 20 for i in range(n)))
check('終わると、元のメニュー(会社端末)に戻る', lua.eval("SHOWN[#SHOWN]") == 'retro_office')
check('チュートリアルは、新しい構成(会社管理メニュー・ロム作成メニュー)を案内している', any('ロム作成メニュー' in alerts[i + 1].content for i in range(n)) and any('会社管理メニュー' in alerts[i + 1].content for i in range(n)))
lua.execute("OpenTerminalMenu('office')")
opts = list(open_manage().options.values())


# 会社 → 新しいプロジェクト → テンプレートの一覧
lua.execute("SHOWN = {}; SENT = {}")
company_opt = [o for o in opts if o.title == 'テスト社'][0]
company_opt.onSelect()
comp = lua.eval("CONTEXTS.retro_company")
new_opt = [o for o in comp.options.values() if o.title == '新しいプロジェクト'][0]
new_opt.onSelect()
check('「新しいプロジェクト」で、テンプレートの一覧を出す', lua.eval("SHOWN[#SHOWN]") == 'retro_templates' and any(s['name'] == 'templates' for s in [{'name': lua.eval("SENT[%d].name" % (i + 1))} for i in range(int(lua.eval('#SENT')))]))
tpl = lua.eval("CONTEXTS.retro_templates")
topts = list(tpl.options.values())
check('一覧は、サーバーが返した順・件数どおり', [o.title for o in topts] == ['からっぽ', 'アクション(横スクロール)', 'たんけん(RPG)'], [o.title for o in topts])
check('操作の説明(metadata)は、あるものだけに付く', topts[0].metadata is None and topts[1].metadata[1].value == '矢印: 動く / Z: ジャンプ' and topts[1].metadata[1].label == 'そうさ')
check('戻るボタンは、会社のメニュー', tpl.menu == 'retro_company')

# 選ぶ → 名前を入れる(初期値 = テンプレート名)→ サーバーに、テンプレートの id つきで送る
lua.execute("SENT = {}; INPUTS = {}")
topts[1].onSelect()
inp = lua.eval("INPUTS[1]")
check('名前の入力欄の初期値が、テンプレート名', inp.fields[1].default == 'アクション(横スクロール)', inp.fields[1].default)
sent = lua.eval("(function() for _, s in ipairs(SENT) do if s.name == 'createProject' then return s end end end)()")
check('createProject に、会社・名前・テンプレートの id を送る', sent is not None and sent.args[1] == 1 and sent.args[2] == 'マイゲーム' and sent.args[3] == 'action', (sent.args[1], sent.args[2], sent.args[3]) if sent else None)
check('作れたら、成功の通知を出す', lua.eval("NOTES[#NOTES].type") == 'success')

# テンプレートが 1 つだけのときは、一覧を出さずに、名前を聞く
lua.execute("CANNED.templates = { ok = true, default = 'blank', templates = { { id = 'blank', label = 'からっぽ', desc = 'd', icon = 'file' } } }; SENT = {}; INPUTS = {}; SHOWN = {}")
new_opt.onSelect()
sent = lua.eval("(function() for _, s in ipairs(SENT) do if s.name == 'createProject' then return s end end end)()")
check('1 つだけなら、一覧を出さず、すぐ名前を聞く', lua.eval("#INPUTS") == 1 and sent is not None and sent.args[3] == 'blank' and 'retro_templates' not in [lua.eval("SHOWN[%d]" % (i + 1)) for i in range(int(lua.eval('#SHOWN')))])
# 一覧の取得に失敗したら、通知を出す(例外にならない)
lua.execute("CANNED.templates = { ok = false, err = 'だめ' }; NOTES = {}")
new_opt.onSelect()
check('一覧を取れないときは、理由を通知する', lua.eval("NOTES[1].description") == 'だめ' and lua.eval("NOTES[1].type") == 'error')

# ---- ロム作成メニュー / 焼ける場所(RetroConfig.Burn.At = 'office')----
lua.execute(r"""
CANNED.company = { ok = true, company = { id = 1, name = 'テスト社', role = 'boss', roles = 'code,gfx,sound' }, projects = { { id = 3, name = 'ゲーム', parts = {}, updatedBy = '', ago = 5 } }, memberCount = 1 }
CANNED.floppyInfo = { ok = true, materials = {}, fee = 0, where = '' }
CANNED.burnInfo = { ok = true, materials = { { item = 'retro_blank_cartridge', label = '空のカートリッジ', need = 1, have = 2 } }, fee = 100, where = '持ち物' }
CANNED.burn = { ok = true, title = 'ゲーム' }
CANNED.companies = { ok = true, companies = { { id = 1, name = 'テスト社', role = 'boss' } }, foundFee = 3000, foundAt = 'office' }

local function find(ctx, title) for _, o in pairs(ctx.options) do if o.title == title then return o end end end

-- 作業端末(code / gfx / sound)のメニューにある「ロム作成メニュー」の選択肢
function TERMINAL_ROM(kind)
  OpenTerminalMenu(kind)
  return find(CONTEXTS.retro_terminal, 'ロム作成メニュー')
end

-- kind の端末から、ロム作成メニューを開いて、プロジェクト「テスト社 / ゲーム」の選択肢を返す(開けなければ nil)
function ROM_ENTRY(kind)
  if kind == 'office' then
    OpenTerminalMenu('office')
    find(CONTEXTS.retro_office, 'ロム作成メニュー').onSelect()
  else
    local o = TERMINAL_ROM(kind)
    if o.disabled then return nil end
    o.onSelect()
  end
  return find(CONTEXTS.retro_rom, 'テスト社 / ゲーム')
end
""")

lua.execute("RetroConfig.Burn = { At = 'office' }")
for kind, label in (('code', 'コード端末'), ('gfx', '絵の端末'), ('sound', '音楽端末')):
    o = lua.eval("TERMINAL_ROM('%s')" % kind)
    check("Burn.At = 'office': %sの「ロム作成メニュー」は、選べない(理由の説明つき)" % label, o is not None and o.disabled is True and '会社端末' in o.description, o.description if o else None)
    check("Burn.At = 'office': %sからは、ロム作成メニューを開けない" % label, lua.eval("ROM_ENTRY('%s')" % kind) is None)

e = lua.eval("ROM_ENTRY('office')")
rom = lua.eval("CONTEXTS.retro_rom")
check('会社端末の「ロム作成メニュー」: 説明 → プロジェクトの一覧。戻る先は、会社端末のメニュー', rom.menu == 'retro_office' and rom.title == 'ロム作成メニュー' and list(rom.options.values())[0].readOnly is True, (rom.menu, rom.title))
check("ロム作成メニューのプロジェクトの説明に、必要な材料・費用が出る", e is not None and not e.disabled and '必要' in e.description and '$100' in e.description and '空のカートリッジ' in e.description, e.description if e else None)
lua.execute("SENT = {}; INPUT_ANSWER = { 'ゲーム' }; SHOWN = {}")
e.onSelect()
sent = lua.eval("(function() for _, s in ipairs(SENT) do if s.name == 'burn' then return s end end end)()")
check('選ぶと、タイトルの入力 → サーバーに burn(プロジェクトの id・タイトル)を送る', sent is not None and sent.args[1] == 3 and sent.args[2] == 'ゲーム', sent)
check('焼いたあとは、ロム作成メニューに戻る(続けて焼ける)・成功の通知', lua.eval("SHOWN[#SHOWN]") == 'retro_rom' and lua.eval("NOTES[#NOTES].type") == 'success')

# 焼くのに失敗したときは、理由を通知(例外にならない)
lua.execute("CANNED.burn = { ok = false, err = '材料が足りません' }; NOTES = {}; INPUT_ANSWER = { 'ゲーム' }")
lua.eval("ROM_ENTRY('office')").onSelect()
check('焼けなかったら、理由を通知する', lua.eval("NOTES[#NOTES].description") == '材料が足りません' and lua.eval("NOTES[#NOTES].type") == 'error')
lua.execute("CANNED.burn = { ok = true, title = 'ゲーム' }")

# 会社に入っていない・プロジェクトが無い
lua.execute("CANNED.companies = { ok = true, companies = {}, foundFee = 0, foundAt = 'any' }")
lua.eval("ROM_ENTRY('office')")
titles = [o.title for o in lua.eval("CONTEXTS.retro_rom").options.values()]
check('焼けるプロジェクトが無いときは、案内を出す(会社管理メニューから作る)', '焼けるプロジェクトがありません' in titles, titles)
lua.execute("CANNED.companies = { ok = true, companies = { { id = 1, name = 'テスト社', role = 'boss' } }, foundFee = 3000, foundAt = 'office' }")

# 端末をいったん別のものにしてから、また会社端末を開く: 前の端末の印が残らない(コード端末 → 会社端末 → 音楽端末)
o = lua.eval("(function() local a = ROM_ENTRY('code'); local b = ROM_ENTRY('office'); local c = ROM_ENTRY('sound'); return { a == nil, b ~= nil, c == nil } end)()")
check('端末を切り替えても、その端末の分だけで決まる(コード=開けない → 会社=開ける → 音楽=開けない)', [o[1], o[2], o[3]] == [True, True, True], [o[1], o[2], o[3]])

# プロジェクトの管理(会社管理メニューの中)には、焼く項目は無い
mg = open_manage()
[o for o in mg.options.values() if o.title == 'テスト社'][0].onSelect()
[o for o in lua.eval("CONTEXTS.retro_company").options.values() if o.title == 'ゲーム'][0].onSelect()
ptitles = [o.title for o in lua.eval("CONTEXTS.retro_project").options.values()]
check('プロジェクトの管理は、コピー・履歴・削除だけ(焼く項目は、ロム作成メニューへ移した)', ptitles == ['プロジェクトをコピー', '履歴(main)', 'プロジェクトを削除'], ptitles)

# 作業端末のメニューの並び
lua.execute("OpenTerminalMenu('code')")
tt = [o.title for o in lua.eval("CONTEXTS.retro_terminal").options.values()]
check('作業端末のメニュー: フロッピー操作・main を試す・会社管理メニュー・ロム作成メニュー・はじめかた', tt == ['フロッピーを入れる(作業する)', '新しいフロッピーを作る', 'main から取り出す', 'main を試す(閲覧のみ)', '会社管理メニュー', 'ロム作成メニュー', 'はじめかた(チュートリアル)'], tt)

lua.execute("RetroConfig.Burn = {}")
o = lua.eval("TERMINAL_ROM('code')")
check("Burn.At が無い(既定 'any')と、どの作業端末でも「ロム作成メニュー」を選べて、焼ける", not o.disabled and lua.eval("ROM_ENTRY('code')") is not None)
lua.execute("RetroConfig.Burn = nil")
o = lua.eval("TERMINAL_ROM('sound')")
check('Burn の設定そのものが無い(古い config)でも、エラーにならず、選べる', not o.disabled and lua.eval("ROM_ENTRY('sound')") is not None)

print('\n失敗:', fails)
sys.exit(1 if fails else 0)
