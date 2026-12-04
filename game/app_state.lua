-- Разделяемое состояние приложения (shared_state = 1: модуль общий для всех скриптов).
-- main.script — владелец; экраны читают match/stage/progress.
return {
	screen = "boot",
	stage_no = 1,
	stage = nil,
	setup = nil,
	match = nil,
	seed = nil,
	progress = nil,
	golden_slot = nil,
	last_result = nil,
	paused = false,
}
