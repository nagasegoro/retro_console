-- retro_console: Qbox の市役所(qbx_cityhall)で、ゲーム開発者の職業に就けるようにする。実機の動作確認は、まだ(ソースで確認: server/main.lua は SetJob(job, 0) を呼ぶ)
-- Let players take the game developer job at the Qbox city hall (qbx_cityhall). Not yet confirmed in game; the source was read: server/main.lua calls SetJob(job, 0).
--
-- qbx_cityhall/config/shared.lua の employment.jobs に 1 行足す。キーは、qbx_core/shared/jobs.lua の職業名(= retro_console の Access.Jobs の名前)。
-- Add one line to employment.jobs in qbx_cityhall/config/shared.lua. The key is the job name from qbx_core/shared/jobs.lua (= the name in Access.Jobs of retro_console).

        softmaker = 'Game Developer',
