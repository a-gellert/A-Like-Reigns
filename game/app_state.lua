-- Разделяемое состояние приложения (shared_state = 1: модуль общий для всех скриптов).
-- Владелец — main.script; экраны читают match, stage, progress и пишут прогресс через persist().
local M = {
	screen = "boot",
	stage_no = 1,
	stage = nil,
	setup = nil,
	match = nil,
	seed = nil,
	progress = nil,
	report = nil,        -- итог последнего боя для экрана результата
	draft_stage = 1,     -- этап, к которому собирают отряд
	paused = false,
	-- пауза складывается из независимых причин: "ad" (реклама), "host" (площадка), "focus" (вкладка скрыта), "menu"
	pause_reasons = {},
}

-- заменяются в main.script
function M.persist(flush) end
function M.now() return os.time() end

-- включить/снять одну причину паузы; paused = есть хоть одна причина
function M.set_pause(reason, on)
	M.pause_reasons[reason] = on and true or nil
	M.paused = next(M.pause_reasons) ~= nil
	return M.paused
end

function M.is_paused_by(reason)
	return M.pause_reasons[reason] == true
end

return M
