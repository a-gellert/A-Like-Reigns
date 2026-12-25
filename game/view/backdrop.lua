-- Фон экрана: JPG из /assets/bg грузится, когда нужен, и растягивается на всё окно вместе с полями.
-- Так в архиве лежат сжатые картинки, а в памяти — только показанные.
local W = require("game.view.widgets")

local M = {}

-- у каждого GUI свои текстуры: self.bg_loaded помнит, что уже загружено
function M.build(self, root, L, name, tint)
	self.bg_loaded = self.bg_loaded or {}
	local id = "bg_" .. name
	if self.bg_loaded[name] == nil then
		local data = sys.load_resource("/assets/bg/" .. name .. ".jpg")
		local img = data and image.load(data)
		self.bg_loaded[name] = img and gui.new_texture(id, img.width, img.height, img.type, img.buffer) and true or false
	end
	local side = math.max(L.window_w, L.window_h) / L.scale * 1.02
	local n = W.box(root, L.vw / 2, L.vh / 2, side, side, W.C.white)
	if self.bg_loaded[name] then
		gui.set_texture(n, id)
		if tint then gui.set_color(n, vmath.vector4(tint[1], tint[2], tint[3], 1)) end
	else
		gui.set_color(n, vmath.vector4(0.10, 0.08, 0.15, 1))
	end
	return n
end

return M
