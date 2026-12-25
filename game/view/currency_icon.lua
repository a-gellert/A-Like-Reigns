-- Значок валюты площадки на кнопке цены. Адрес картинки даёт SDK (Яндекс требует показывать её рядом с ценой).
-- Картинка не загрузилась — остаётся цена с названием валюты.
local W = require("game.view.widgets")

local M = {}

local cache = {} -- [url] = { w, h, type, buffer } | false | "wait"
local waiting = {}

local function fetch(url, on_done)
	local got = cache[url]
	if got == false then return end
	if type(got) == "table" then on_done(got); return end
	waiting[url] = waiting[url] or {}
	table.insert(waiting[url], on_done)
	if got == "wait" then return end
	cache[url] = "wait"
	local full = url:sub(1, 2) == "//" and "https:" .. url or url
	http.request(full, "GET", function(_, _, r)
		local ok, img = pcall(function() return r.status == 200 and image.load(r.response, true) or nil end)
		cache[url] = ok and img or false
		for _, fn in ipairs(waiting[url]) do if cache[url] then fn(cache[url]) end end
		waiting[url] = nil
	end)
end

-- поставить значок перед ценой на кнопке b
function M.attach(self, b, item, w, h)
	if not item.image or item.image == "" or not http or not image then return end
	fetch(item.image, function(img)
		local ok = pcall(function()
			self.currency_tex = self.currency_tex or {}
			local id = "currency"
			if not self.currency_tex[item.image] then
				if next(self.currency_tex) then gui.delete_texture(id) end
				self.currency_tex = { [item.image] = gui.new_texture(id, img.width, img.height, img.type, img.buffer) }
			end
			local size = h * 0.44
			local value = item.value and W.num(item.value) or item.price
			W.set_text(b.label, value)
			local tw = math.min(W.text_width(value, 30), w - size - 40)
			gui.set_position(b.label, vmath.vector3(size * 0.6, gui.get_position(b.label).y, 0))
			local n = W.box(b.holder, -tw / 2 - 4, h * 0.03, size, size)
			gui.set_texture(n, id)
		end)
		if not ok then cache[item.image] = false end
	end)
end

return M
