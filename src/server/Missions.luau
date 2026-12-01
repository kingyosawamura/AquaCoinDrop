--[[
	Missions: 毎日のミッション（UTC の日付で毎日 3 つ。達成したら投下コインを受け取れる）。
	  - その日のミッションは Economy.todayMissions(日番号) で決まる（全員同じ）
	  - 進み具合は、コインの投下・リング通過・分裂・皿に入れた・魚の放流の知らせで増える
	  - 「〇分遊ぶ」はプレイ時間報酬と同じ playSeconds から計算する
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local PlayerData = require(script.Parent.PlayerData)

local Missions = {}

local function today(): number
	return Economy.dayNumber(os.time())
end

-- 日付が変わっていたら、進み具合をリセット
local function roll(d: PlayerData.Data)
	local day = today()
	if d.missionDay ~= day then
		d.missionDay = day
		d.missionProgress = {}
		d.missionClaimed = {}
	end
end

local function progressOf(d: PlayerData.Data, def: any): number
	if def.kind == "minutes" then
		local played = if d.playDay == today() then d.playSeconds else 0
		return math.floor(played / 60)
	end
	return d.missionProgress[def.id] or 0
end

-- kind: "drops" / "ring" / "split" / "plateWins" / "fish"
function Missions.add(player: Player, kind: string, n: number)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local touched = false
	for _, id in Economy.todayMissions(today()) do
		local def = Config.MissionDefs[id]
		if def and def.kind == kind then
			touched = true
		end
	end
	if not touched then
		return
	end
	PlayerData.update(player, function(d)
		roll(d)
		for _, id in Economy.todayMissions(today()) do
			local def = Config.MissionDefs[id]
			if def and def.kind == kind and not d.missionClaimed[id] then
				d.missionProgress[id] = math.min(def.goal, (d.missionProgress[id] or 0) + n)
			end
		end
	end)
end

function Missions.claim(player: Player, id: any): (boolean, string)
	local data = PlayerData.get(player)
	if not data or type(id) ~= "string" then
		return false, "Invalid mission"
	end
	local def = Config.MissionDefs[id]
	if not def or not table.find(Economy.todayMissions(today()), id) then
		return false, "Invalid mission"
	end
	roll(data)
	if data.missionClaimed[id] then
		return false, "Already claimed"
	end
	if progressOf(data, def) < def.goal then
		return false, "Not finished yet!"
	end
	PlayerData.update(player, function(d)
		d.missionClaimed[id] = true
		d.tokens += def.reward
	end)
	return true, string.format("Mission complete! +%d Drop Coins", def.reward)
end

-- クライアントに送る形
function Missions.snapshot(data: PlayerData.Data): { any }
	local list = {}
	local sameDay = data.missionDay == today()
	for _, id in Economy.todayMissions(today()) do
		local def = Config.MissionDefs[id]
		if def then
			local progress = if def.kind == "minutes" then progressOf(data, def)
				elseif sameDay then data.missionProgress[id] or 0
				else 0
			table.insert(list, {
				id = id,
				text = def.text,
				goal = def.goal,
				reward = def.reward,
				progress = math.min(progress, def.goal),
				claimed = sameDay and data.missionClaimed[id] == true,
			})
		end
	end
	return list
end

return Missions
