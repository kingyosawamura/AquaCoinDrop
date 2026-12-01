--[[
	MonetizationService: Game Pass の所持確認と Developer Product の購入処理。

	■ ProcessReceipt のルール（Roblox 公式の推奨どおり）
	  1. 同じ購入（PurchaseId）は 2 回付与しない → セーブデータにレシートを記録
	  2. 付与した結果の保存に成功してから PurchaseGranted を返す
	  3. 保存に失敗したら付与を取り消して NotProcessedYet を返す（Roblox が後で再送してくれる）
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Monetization = require(ReplicatedStorage.Shared.Monetization)
local PlayerData = require(script.Parent.PlayerData)

local MonetizationService = {}

local owned: { [Player]: { [string]: boolean } } = {}
local passKeyById: { [number]: string } = {}
local productKeyById: { [number]: string } = {}
local passCallbacks: { (Player, string) -> () } = {}

for key, pass in Monetization.GamePasses do
	if pass.id ~= 0 then
		passKeyById[pass.id] = key
	end
end
for key, product in Monetization.Products do
	if product.id ~= 0 then
		productKeyById[product.id] = key
	end
end

local function notify(player: Player, text: string)
	(ReplicatedStorage.Remotes:FindFirstChild("Notify") :: RemoteEvent):FireClient(player, text)
end

function MonetizationService.hasPass(player: Player, key: string): boolean
	local set = owned[player]
	return set ~= nil and set[key] == true
end

function MonetizationService.ownedPasses(player: Player): { [string]: boolean }
	return table.clone(owned[player] or {})
end

-- パスを手に入れたときに呼ばれる（照準ガイドの種を配るなど）
function MonetizationService.onPassGranted(cb: (Player, string) -> ())
	table.insert(passCallbacks, cb)
end

local function grantPass(player: Player, key: string)
	owned[player] = owned[player] or {}
	owned[player][key] = true
	for _, cb in passCallbacks do
		task.spawn(cb, player, key)
	end
	PlayerData.update(player, function() end) -- クライアントに同期
end

function MonetizationService.loadPlayer(player: Player)
	local set = {}
	owned[player] = set
	for key, pass in Monetization.GamePasses do
		if pass.id ~= 0 then
			local ok, has = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.id)
			end)
			if ok then
				set[key] = has
			else
				warn("[Monetization] Pass check failed:", key, has)
			end
		end
	end
end

function MonetizationService.removePlayer(player: Player)
	owned[player] = nil
end

-- 商品をセーブデータに反映する。戻り値: 取り消し関数（失敗なら nil）
local function applyProduct(player: Player, key: string, purchaseId: string): (() -> ())?
	local product = Monetization.Products[key]
	if not product or not PlayerData.isLoaded(player) then
		return nil
	end
	local tokens = product.tokens or 0
	local gold = product.goldCoins or 0
	PlayerData.update(player, function(d)
		d.tokens += tokens
		d.goldCoins += gold
		PlayerData.recordReceipt(d, purchaseId)
	end)
	return function()
		PlayerData.update(player, function(d)
			d.tokens = math.max(0, d.tokens - tokens)
			d.goldCoins = math.max(0, d.goldCoins - gold)
			PlayerData.forgetReceipt(d, purchaseId)
		end)
	end
end

local function processReceipt(info): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if not player or not PlayerData.isLoaded(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local data = PlayerData.get(player) :: PlayerData.Data
	local purchaseId = tostring(info.PurchaseId)
	if data.receipts[purchaseId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted -- 付与済み
	end

	local key = productKeyById[info.ProductId]
	if not key then
		warn("[Monetization] Unknown product id:", info.ProductId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local undo = applyProduct(player, key, purchaseId)
	if not undo then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not PlayerData.saveNow(player) then
		undo()
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	notify(player, "Thanks! " .. Monetization.Products[key].name .. " received")
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

MarketplaceService.ProcessReceipt = processReceipt

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
	local key = passKeyById[passId]
	if purchased and key and owned[player] then
		grantPass(player, key)
		notify(player, "Thanks! " .. Monetization.GamePasses[key].name .. " unlocked")
	end
end)

-- Studio 専用: ID 未設定（0）のままでも購入の流れをテストできる。本番サーバーでは常に拒否
function MonetizationService.simulate(player: Player, kind: any, key: any): (boolean, string)
	if not RunService:IsStudio() then
		return false, "Not available"
	end
	if kind == "pass" and type(key) == "string" and Monetization.GamePasses[key] then
		grantPass(player, key)
		return true, "[Studio] " .. Monetization.GamePasses[key].name .. " unlocked"
	elseif kind == "product" and type(key) == "string" and Monetization.Products[key] then
		if applyProduct(player, key, "studio-" .. os.clock()) then
			return true, "[Studio] " .. Monetization.Products[key].name .. " received"
		end
	end
	return false, "Invalid item"
end

return MonetizationService
