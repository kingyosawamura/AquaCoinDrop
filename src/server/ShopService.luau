--[[
	ShopService: 景品交換所（景品コインで魚・底のオブジェ・コスメと交換）。
	コインを先に引いてから水槽に書き込み、書き込みに失敗したら返金する。
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local TankSim = require(ReplicatedStorage.Shared.TankSim)
local PlayerData = require(script.Parent.PlayerData)
local AquariumService = require(script.Parent.AquariumService)
local Cosmetics = require(script.Parent.Cosmetics)
local Missions = require(script.Parent.Missions)

local ShopService = {}

local busy: { [Player]: boolean } = {}

local function charge(player: Player, price: number): boolean
	local data = PlayerData.get(player)
	if not data or data.prize < price then
		return false
	end
	PlayerData.update(player, function(d)
		d.prize -= price
	end)
	return true
end

local function refund(player: Player, price: number)
	PlayerData.update(player, function(d)
		d.prize += price
	end)
end

-- tank: 魚・オブジェを入れる水槽の番号
function ShopService.buy(player: Player, category: any, key: any, tank: any): (boolean, string)
	if type(key) ~= "string" then
		return false, "Invalid item"
	end
	local k = if type(tank) == "number" and Config.Tanks[tank] then tank else 1
	local tankName = TankSim.def(k).name
	if busy[player] then
		return false, "Please wait..."
	end
	local data = PlayerData.get(player)
	if not data then
		return false, "Loading..."
	end

	if category == "fish" then
		local def = Config.Fish[key]
		if not def then
			return false, "Invalid item"
		end
		if not charge(player, def.price) then
			return false, "Not enough Prize Coins"
		end
		busy[player] = true
		local ok = AquariumService.addFish(player, key, k)
		busy[player] = nil
		if not ok then
			refund(player, def.price)
			return false, "The tank is busy, try again"
		end
		local completed = false
		PlayerData.update(player, function(d)
			d.fishReleased += 1
			local isNew = (d.fishBook[key] or 0) == 0
			d.fishBook[key] = (d.fishBook[key] or 0) + 1
			-- 図鑑: 全種類そろったら称号
			if isNew and not d.cosmetics.owned[Config.CollectorTitle] then
				local all = true
				for _, species in Config.FishOrder do
					if (d.fishBook[species] or 0) == 0 then
						all = false
					end
				end
				if all then
					Cosmetics.grant(d, Config.CollectorTitle)
					completed = true
				end
			end
		end)
		Missions.add(player, "fish", 1)
		if completed then
			Cosmetics.apply(player)
			return true, "Fish Book complete! Title \"Aquarium Collector\" unlocked!"
		end
		return true, "Your " .. def.name .. " is swimming in " .. tankName .. "!"
	elseif category == "ornament" then
		local def = Config.Ornaments[key]
		if not def then
			return false, "Invalid item"
		end
		if not charge(player, def.price) then
			return false, "Not enough Prize Coins"
		end
		busy[player] = true
		local ok, reason = AquariumService.addOrnament(player, key, k)
		busy[player] = nil
		if not ok then
			refund(player, def.price)
			return false, reason or "Try again"
		end
		return true, def.name .. " placed at the bottom of " .. tankName .. "!"
	elseif category == "cosmetic" then
		local def = Config.Cosmetics[key]
		if not def or def.price <= 0 then
			return false, "Invalid item"
		end
		if data.cosmetics.owned[key] then
			return ShopService.equip(player, key)
		end
		if not charge(player, def.price) then
			return false, "Not enough Prize Coins"
		end
		PlayerData.update(player, function(d)
			Cosmetics.grant(d, key)
		end)
		Cosmetics.apply(player)
		return true, def.name .. " unlocked & equipped!"
	end
	return false, "Invalid item"
end

-- 装備の切り替え（装備中のものを押すと外す）
function ShopService.equip(player: Player, key: any): (boolean, string)
	local data = PlayerData.get(player)
	local def = type(key) == "string" and Config.Cosmetics[key]
	if not data or not def then
		return false, "Invalid item"
	end
	if not data.cosmetics.owned[key] then
		return false, "You don't own this yet"
	end
	local slots = data.cosmetics :: any
	local equipping = slots[def.kind] ~= key
	PlayerData.update(player, function(d)
		(d.cosmetics :: any)[def.kind] = if equipping then key else ""
	end)
	Cosmetics.apply(player)
	return true, if equipping then def.name .. " equipped" else def.name .. " removed"
end

function ShopService.removePlayer(player: Player)
	busy[player] = nil
end

return ShopService
