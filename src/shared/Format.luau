--[[
	Format: 数字と時間の表示。
	100 万未満はカンマ区切り（12,300）、それ以上は 2.4M / 1.5B のように短縮（K 表記は使わない）。
]]

local Format = {}

local SUFFIXES = { "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

local function withCommas(n: number): string
	local out = string.format("%d", n)
	repeat
		local k
		out, k = string.gsub(out, "^(%d+)(%d%d%d)", "%1,%2")
	until k == 0
	return out
end

function Format.number(n: number): string
	if n ~= n then
		return "0"
	end
	if n == math.huge then
		return "∞"
	end
	local sign = n < 0 and "-" or ""
	local a = math.abs(n)
	if a < 1e6 then
		return sign .. withCommas(math.floor(a))
	end
	local tier = math.max(2, math.floor(math.log10(a) / 3))
	local v = a / 10 ^ (tier * 3)
	if v >= 1000 then -- 浮動小数点の誤差対策
		v /= 1000
		tier += 1
	end
	if tier > #SUFFIXES then
		return string.format("%.2e", n)
	end
	local text
	if v >= 100 then
		text = tostring(math.floor(v))
	else
		text = string.format("%.1f", math.floor(v * 10) / 10)
		text = (string.gsub(text, "%.0$", ""))
	end
	return sign .. text .. SUFFIXES[tier]
end

-- 秒 → "1:05:09" / "5:09"
function Format.clock(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local h = seconds // 3600
	local m = (seconds % 3600) // 60
	local s = seconds % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%d:%02d", m, s)
end

-- 秒 → "2d 5h" / "3h 10m" / "12m"（魚やオブジェの残り時間）
function Format.duration(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local d = seconds // 86400
	local h = (seconds % 86400) // 3600
	local m = (seconds % 3600) // 60
	if d > 0 then
		return string.format("%dd %dh", d, h)
	elseif h > 0 then
		return string.format("%dh %dm", h, m)
	end
	return string.format("%dm", math.max(1, m))
end

return Format
