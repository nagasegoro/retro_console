-- retro_console / server / access.lua
-- 「作る側(作業端末・会社・フロッピー・main・カートリッジを焼く)」を使える人の条件。サーバーだけが判断する(画面の側の確認は信用しない)。
--
-- 制作物(会社のデータ)は、その会社のメンバーだけが触れる(company.lua が、すべての操作でメンバーかどうかを調べる)。それに加えて、ここで「使える人」を絞る:
--   RetroConfig.Access.Mode = 'job'      … ゲーム開発の職業(Jobs に書いた職業・グレード以上)の人だけ。既定
--                             'company'  … 職業は問わない(会社のメンバーなら誰でも)
--   RetroConfig.Access.Ace              … この ACE を持つ人は、職業に関係なく通す(職業の無い環境(standalone)では、これで許可する)
-- 遊ぶ側(携帯機・カートリッジを使う)は、この条件の対象外(カートリッジは、持っている人なら誰でも遊べる)。
-- 職業のグレードと、会社の「担当」(コード / 絵 / 音楽)は、別のもの。担当は会社のメンバーごとに、社長が決める。

Access = {}

-- 使える人か
function Access.canWork(src)
    local A = RetroConfig.Access or {}

    if A.Mode == 'company' then
        return true
    end

    if A.Ace and A.Ace ~= '' and IsPlayerAceAllowed(src, A.Ace) then
        return true
    end

    local job = Bridge.job(src)
    local need = job and (A.Jobs or {})[job.name]

    return need ~= nil and (job.grade or 0) >= need
end

-- 使えないときに、画面に出す文
function Access.denyText()
    local names = {}

    for name in pairs((RetroConfig.Access or {}).Jobs or {}) do
        names[#names + 1] = name
    end

    table.sort(names)
    return (_U('ゲーム開発の職業(%s)の人だけが使えます')):format(table.concat(names, ' / '))
end
