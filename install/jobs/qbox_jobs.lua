-- retro_console: Qbox(qbx_core)の職業の例。qbx_core/shared/jobs.lua の、テーブルの中に追加してください。(実機で動作確認済みの形)
-- Example job for Qbox: add it inside the table in qbx_core/shared/jobs.lua.
-- 職業名(softmaker)は、retro_console/config.lua の Access.Jobs と同じにする。グレードは数字(retro_console は、設定した数字以上を許可する)。
-- Keep the job name (softmaker) in sync with Access.Jobs in retro_console/config.lua. The numeric grade is the minimum grade allowed.
-- 職業のグレードと、retro_console の会社の担当(コード/絵/音)は別のものです。 / Job grades are separate from the company roles (code / art / music).
--
-- 付与: ゲーム内の管理者コマンド /setjob <プレイヤーID> softmaker 0

	['softmaker'] = {
		label = 'Game Developer',
		defaultDuty = true,
		offDutyPay = false,
		grades = {
			[0] = { name = 'Trainee', payment = 50 },
			[1] = { name = 'Programmer', payment = 75 },
			[2] = { name = 'Director', payment = 100 },
			[3] = { name = 'President', isboss = true, bankAuth = true, payment = 150 },
		},
	},
