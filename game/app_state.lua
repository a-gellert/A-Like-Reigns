-- Разделяемое состояние приложения (shared_state = 1: модуль общий для всех скриптов).
-- main.script — владелец; экраны читают match/stage/progress.
local M = {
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
	-- пауза складывается из независимых причин: "ad" (реклама), "focus" (вкладка скрыта), "menu"
	pause_reasons = {},
}

-- включить/снять одну причину паузы; paused = есть хоть одна причина
function M.set_pause(reason, on)
	M.pause_reasons[reason] = on and true or nil
	local any = false
	for _ in pairs(M.pause_reasons) do any = true end
	M.paused = any
	return any
end

function M.is_paused_by(reason)
	return M.pause_reasons[reason] == true
end

return M
