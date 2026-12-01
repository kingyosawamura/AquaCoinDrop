--[[
	Rewards: デイリーログイン（連続 3 日ごとに追加ボーナス）・プレイ時間報酬・転生。
	すべてサーバーで判定する（クライアントは「押した」と伝えるだけ）。
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local PlayerData = require(script.Parent.PlayerData)
local MonetizationService = require(script.Parent.MonetizationService)

local Rewards = {}

local function today(): number
	return Economy.dayNumber(os.time())
end

-- 日付が変わっていたらプレイ時間報酬をリセット
local function rollPlayDay(data): boolean
	local d = today()
	if data.playDay ~= d then
		data.playDay = d
		data.playSeconds = 0
		data.playClaimed = {}
		return true
	end
	return false
end

function Rewards.isDailyReady(data): boolean
	return today() > data.lastDailyDay
end

function Rewards.claimDaily(player: Player): (boolean, string)
	local data = PlayerData.get(player)
	if not data then
		return false, "Not loaded"
	end
	if not Rewards.isDailyReady(data) then
		return false, "Come back tomorrow!"
	end
	local d = today()
	local streak = Economy.nextStreak(data.lastDailyDay, data.streak, d)
	local amount, streakHit =
		Economy.dailyTokens(streak, data.rebirths, MonetizationService.hasPass(player, "DailyX2"))
	PlayerData.update(player, function(pd)
		pd.streak = streak
		pd.lastDailyDay = d
		pd.tokens += amount
	end)
	local text = string.format("Day %d: +%d Drop Coins", streak, amount)
	if streakHit then
		text ..= string.format(" (%d-day streak bonus!)", Config.StreakEvery)
	end
	return true, text
end

function Rewards.claimPlaytime(player: Player, index: any): (boolean, string)
	local data = PlayerData.get(player)
	local reward = type(index) == "number" and Config.PlayTimeRewards[index]
	if not data or not reward then
		return false, "Invalid reward"
	end
	local key = tostring(index)
	if data.playClaimed[key] then
		return false, "Already claimed"
	end
	if data.playSeconds < reward.minutes * 60 then
		return false, "Keep playing!"
	end
	local amount = Economy.playTimeTokens(index, data.rebirths)
	PlayerData.update(player, function(d)
		d.playClaimed[key] = true
		d.tokens += amount
	end)
	return true, "+" .. amount .. " Drop Coins"
end

function Rewards.rebirth(player: Player): (boolean, string)
	local data = PlayerData.get(player)
	if not data then
		return false, "Not loaded"
	end
	local need = Economy.rebirthDrops(data.rebirths)
	if data.dropsSinceRebirth < need then
		return false, string.format("Drop %d more coins first", need - data.dropsSinceRebirth)
	end
	PlayerData.update(player, function(d)
		d.dropsSinceRebirth = 0
		d.rebirths += 1
	end)
	local bonus = math.floor((Economy.bonusMultiplier(data.rebirths) - 1) * 100 + 0.5)
	return true, string.format("REBIRTH %d! Bonus coins +%d%% forever", data.rebirths, bonus)
end

-- プレイ時間を 1 秒ずつ数える（同期は日付リセット時と報酬受け取り時だけ。表示はクライアントで進める）
task.spawn(function()
	while true do
		task.wait(1)
		for _, player in Players:GetPlayers() do
			local data = PlayerData.get(player)
			if data then
				if rollPlayDay(data) then
					PlayerData.update(player, function() end)
				end
				data.playSeconds += 1
			end
		end
	end
end)

return Rewards
