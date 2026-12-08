-- title: palette test
-- 色見本(静止画)。カートの分割・合成の前後で、パレット(DEFAULT の展開)が同じ色になるかを、画面の画素で比べるための試験用
function TIC()
  cls(0)
  for i = 0, 15 do rect(i * 15, 0, 15, 90, i) end
  for i = 0, 15 do spr(i, i * 15, 100, 0) end
  print("PALETTE TEST", 80, 125, 12)
end
