-- Детерминированный хеш состояния: тесты детерминизма и проверка рассинхрона в P2P (V2).

local M = {}

local function serialize(v, out)
	local t = type(v)
	if t == "table" then
		local keys = {}
		for k in pairs(v) do keys[#keys + 1] = k end
		table.sort(keys, function(a, b)
			local ta, tb = type(a), type(b)
			if ta ~= tb then return ta < tb end
			return a < b
		end)
		out[#out + 1] = "{"
		for _, k in ipairs(keys) do
			out[#out + 1] = tostring(k)
			out[#out + 1] = "="
			serialize(v[k], out)
			out[#out + 1] = ";"
		end
		out[#out + 1] = "}"
	else
		out[#out + 1] = tostring(v)
	end
end

function M.serialize(v)
	local out = {}
	serialize(v, out)
	return table.concat(out)
end

-- djb2 по модулю 2^32 без битовых операций (Lua 5.1)
function M.of(v)
	local s = M.serialize(v)
	local h = 5381
	for i = 1, #s do
		h = (h * 33 + s:byte(i)) % 4294967296
	end
	return h
end

return M
