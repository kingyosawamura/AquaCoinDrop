--[[
	Economy: 配布コイン・転生・報酬の計算（サーバー・クライアント共通）。
	表示（クライアント）と判定（サーバー）で同じ式を使うためにここにまとめる。
]]

local Config = require(script.Parent.Config)
local Monetization = require(script.Parent.Monetization)

local Economy = {}

-- UTC の日番号（os.time() の日付差分でデイリー・連続ログインを判定する）
function Economy.dayNumber(unixTime: number): number
	return math.floor(unixTime / 86400)
end

-- 転生に必要な累計投下回数（前回の転生から数える）
function Economy.rebirthDrops(rebirths: number): number
	return Config.RebirthDropsBase * (rebirths + 1)
end

-- 転生ボーナス: 配布コインの倍率（1 回ごとに +20%）
function Economy.bonusMultiplier(rebirths: number): number
	return 1 + rebirths * Config.RebirthBonusStep
end

-- 次に受け取る連続ログイン日数
function Economy.nextStreak(lastDailyDay: number, streak: number, today: number): number
	if lastDailyDay == today - 1 then
		return streak + 1
	end
	return 1
end

-- デイリーボーナスの内訳（基本 10 枚 + 3 日ごとに +20 枚、転生ボーナス、2 倍パス）
function Economy.dailyTokens(streak: number, rebirths: number, hasPass: boolean?): (number, boolean)
	local base = Config.DailyTokens
	local streakHit = streak > 0 and streak % Config.StreakEvery == 0
	if streakHit then
		base += Config.StreakBonus
	end
	local amount = math.floor(base * Economy.bonusMultiplier(rebirths))
	if hasPass then
		amount *= Monetization.DailyPassMultiplier
	end
	return amount, streakHit
end

function Economy.playTimeTokens(index: number, rebirths: number): number
	local reward = Config.PlayTimeRewards[index]
	return math.floor(reward.tokens * Economy.bonusMultiplier(rebirths))
end

-- その日のミッション（日番号から決まる。全員同じ）
function Economy.todayMissions(day: number): { string }
	local pool = table.clone(Config.MissionOrder)
	local picked = {}
	local seed = (day * 48271 + 7) % 2147483647
	for _ = 1, math.min(Config.MissionsPerDay, #pool) do
		seed = (seed * 48271) % 2147483647
		local index = seed % #pool + 1
		table.insert(picked, table.remove(pool, index) :: string)
	end
	return picked
end

-- 今日すでに throwsToday 回投げているとき、count 枚投げるのに使う投下コイン
-- （1 日 10 回までは 1 枚につき 1 枚、11 回目からは倍）
function Economy.throwCost(count: number, throwsToday: number): number
	local mult = if throwsToday >= Config.DailyThrows then Config.OverLimitCostMult else 1
	return count * mult
end

-- 皿に入ったときの獲得枚数
--   中央の皿: 底の枚数すべて / まわりの皿: 決まった枚数（30 枚）
--   超巨大ゴールドコインなら、どちらも 3 倍
function Economy.payout(pool: number, plate: any, big: boolean): number
	local base = if plate.takeAll then pool else (plate.fixed or 0)
	local m = if big then Config.Jackpot.BigRewardMult else 1
	return math.floor(base * m)
end

return Economy
