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

-- 総取りの獲得枚数 = 底の枚数 × 皿の倍率 × （超巨大コインなら 3）
function Economy.payout(pool: number, plateMult: number, big: boolean): number
	local m = plateMult
	if big then
		m *= Config.Jackpot.BigRewardMult
	end
	return math.floor(pool * m)
end

return Economy
