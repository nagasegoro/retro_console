-- title:  sound test
-- author: retro_console
-- desc:   音の確認用。Z / X キーや矢印キーで、効果音(ビープ音)が鳴る
-- script: lua

local log = {}
local t = 0

local function beep(note, label)
  sfx(0, note, 24, 0, 12)
  log[#log + 1] = label
  if #log > 6 then table.remove(log, 1) end
end

function TIC()
  cls(1)
  print("SOUND TEST", 84, 6, 12)
  print("Z: beep C  X: beep E", 52, 20, 13)
  print("UP/DOWN/LEFT/RIGHT: other notes", 28, 30, 13)
  if btnp(4) then beep("C-5", "Z -> C") end
  if btnp(5) then beep("E-5", "X -> E") end
  if btnp(0) then beep("G-5", "UP -> G") end
  if btnp(1) then beep("C-4", "DOWN -> low C") end
  if btnp(2) then beep("A-4", "LEFT -> A") end
  if btnp(3) then beep("D-5", "RIGHT -> D") end
  for i, s in ipairs(log) do print(s, 90, 50 + i * 10, 14) end
  t = t + 1
  print("frame " .. t, 2, 128, 15)
end
