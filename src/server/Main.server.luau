--[[
	サーバーの入口。ワールド生成・プレイヤー管理・ワープパッド・クライアントからの操作受付・状態同期を行う。
]]

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local TankSim = require(ReplicatedStorage.Shared.TankSim)
local LightingSetup = require(script.Parent.LightingSetup)
local WorldBuilder = require(script.Parent.WorldBuilder)
local PlayerData = require(script.Parent.PlayerData)
local MonetizationService = require(script.Parent.MonetizationService)
local Rewards = require(script.Parent.Rewards)
local CoinService = require(script.Parent.CoinService)
local AquariumService = require(script.Parent.AquariumService)
local ShopService = require(script.Parent.ShopService)
local Cosmetics = require(script.Parent.Cosmetics)
local NpcService = require(script.Parent.NpcService)
local Leaderboards = require(script.Parent.Leaderboards)
local Missions = require(script.Parent.Missions)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SyncEvent = Remotes:WaitForChild("Sync") :: RemoteEvent
local ActionFunction = Remotes:WaitForChild("Action") :: RemoteFunction

LightingSetup.apply()

-- プレイヤー同士はぶつからないようにする（デッキが混んでも歩ける）
local PLAYER_GROUP = "Players"
PhysicsService:RegisterCollisionGroup(PLAYER_GROUP)
PhysicsService:CollisionGroupSetCollidable(PLAYER_GROUP, PLAYER_GROUP, false)

local world = WorldBuilder.build()
CoinService.init(world)
AquariumService.init(world)

NpcService.init(world, PLAYER_GROUP)
Leaderboards.init(world)
CoinService.onCoinEvent(function(player, kind, n)
	Missions.add(player, kind, n)
end)
CoinService.onWin(function(info)
	Leaderboards.recordWin(info.player, info.amount, info.plate.takeAll == true)
	Missions.add(info.player, "plateWins", 1)
	if info.plate.takeAll then
		NpcService.cheer(TankSim.platePos(1, workspace:GetServerTimeNow()))
	end
end)

local CENTER = Config.Tank.Center
-- デッキから戻ったときに立つ場所（水槽の正面）
local floorArrivePos = Vector3.new(CENTER.X, 4, CENTER.Z + Config.Lobby.ViewRadius)
local FLOOR_ARRIVE = CFrame.lookAt(floorArrivePos, Vector3.new(CENTER.X, floorArrivePos.Y, CENTER.Z))

-- ===== ワープ =====

local function teleport(player: Player, cf: CFrame)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 then
		return
	end
	-- 何人も同じ場所に重ならないように少しずらす
	local jitter = Vector3.new(math.random() * 6 - 3, 0, math.random() * 4 - 2)
	char:PivotTo(cf + cf:VectorToWorldSpace(jitter))
end

local function toDeck(player: Player)
	teleport(player, world.deckArrive)
end

local function toFloor(player: Player)
	teleport(player, FLOOR_ARRIVE)
end

local padCooldown: { [Player]: number } = {}

local function playerFromHit(hit: BasePart): Player?
	local model = hit:FindFirstAncestorOfClass("Model")
	local player = model and Players:GetPlayerFromCharacter(model)
	local hum = model and model:FindFirstChildOfClass("Humanoid")
	if not player or not hum or hum.Health <= 0 then
		return nil
	end
	return player
end

local function hookPad(padPart: BasePart, action: (Player) -> ())
	padPart.Touched:Connect(function(hit)
		local player = playerFromHit(hit)
		if not player then
			return
		end
		local now = os.clock()
		if now - (padCooldown[player] or 0) < 1.5 then
			return
		end
		padCooldown[player] = now
		action(player)
	end)
end

hookPad(world.upPad, toDeck)
hookPad(world.downPad, toFloor)

-- 水槽の真上に入り込んだ人はデッキへ戻す（見えない壁をすり抜けたときの保険）
task.spawn(function()
	local topY = TankSim.topY()
	local limit = Config.Deck.InnerRadius - 1
	while true do
		task.wait(0.5)
		for _, player in Players:GetPlayers() do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local p = root.Position
				local r = Vector2.new(p.X - CENTER.X, p.Z - CENTER.Z).Magnitude
				if r < limit and p.Y > topY - 10 then
					toDeck(player)
				end
			end
		end
	end
end)

-- ===== クライアントへの状態同期 =====

local function snapshot(player: Player)
	local data = PlayerData.get(player)
	if not data then
		return nil
	end
	local passes = MonetizationService.ownedPasses(player)
	local now = os.time()
	local today = Economy.dayNumber(now)
	local nextStreak = Economy.nextStreak(data.lastDailyDay, data.streak, today)
	local nextDaily = Economy.dailyTokens(nextStreak, data.rebirths, passes.DailyX2)
	return {
		tokens = data.tokens,
		goldCoins = data.goldCoins,
		prize = data.prize,
		totalPrize = data.totalPrize,
		wins = data.wins,
		bestWin = data.bestWin,
		drops = data.drops,
		throwsToday = if data.throwDay == today then data.throwsToday else 0,
		dropsSinceRebirth = data.dropsSinceRebirth,
		rebirths = data.rebirths,
		rebirthNeed = Economy.rebirthDrops(data.rebirths),
		bonusMult = Economy.bonusMultiplier(data.rebirths),
		nextBonusMult = Economy.bonusMultiplier(data.rebirths + 1),
		fishReleased = data.fishReleased,
		fishBook = data.fishBook,
		missions = Missions.snapshot(data),
		cosmetics = data.cosmetics,
		passes = passes,
		aimSeed = CoinService.aimSeed(player),
		streak = data.streak,
		dailyReady = Rewards.isDailyReady(data),
		nextDailyStreak = nextStreak,
		nextDailyAmount = nextDaily,
		secondsToNextDay = 86400 - now % 86400,
		playSeconds = data.playSeconds,
		playClaimed = data.playClaimed,
	}
end

PlayerData.onChanged(function(player)
	local snap = snapshot(player)
	if snap and player.Parent then
		SyncEvent:FireClient(player, snap)
	end
end)

-- ===== クライアントからの操作 =====

local lastAction: { [Player]: number } = {}

local handlers: { [string]: (Player, any, any, any) -> (boolean, string?) } = {
	throw = function(player, x, z, options)
		local opts = if type(options) == "table" then options else {}
		return CoinService.throw(player, x, z, opts.gold, opts.count)
	end,
	toDeck = function(player)
		toDeck(player)
		return true, nil
	end,
	toFloor = function(player)
		toFloor(player)
		return true, nil
	end,
	claimDaily = function(player)
		return Rewards.claimDaily(player)
	end,
	claimMission = function(player, id)
		return Missions.claim(player, id)
	end,
	claimPlaytime = function(player, index)
		return Rewards.claimPlaytime(player, index)
	end,
	rebirth = function(player)
		return Rewards.rebirth(player)
	end,
	buy = function(player, category, key)
		return ShopService.buy(player, category, key)
	end,
	equip = function(player, key)
		return ShopService.equip(player, key)
	end,
	simulatePurchase = function(player, kind, key)
		return MonetizationService.simulate(player, kind, key)
	end,
}

ActionFunction.OnServerInvoke = function(player: Player, action: any, a: any, b: any, c: any)
	if action == "sync" then
		return true, snapshot(player)
	elseif action == "coins" then
		return true, CoinService.activeCoins()
	end
	-- 連打対策
	local now = os.clock()
	if now - (lastAction[player] or 0) < Config.ActionCooldown then
		return false, nil
	end
	lastAction[player] = now

	local handler = type(action) == "string" and handlers[action]
	if not handler then
		return false, "Unknown action"
	end
	if not PlayerData.isLoaded(player) then
		return false, "Loading..."
	end
	return handler(player, a, b, c)
end

-- ===== プレイヤーの出入り =====

local function setGroup(part: Instance)
	if part:IsA("BasePart") then
		part.CollisionGroup = PLAYER_GROUP
	end
end

local function onCharacter(player: Player, char: Model)
	for _, d in char:GetDescendants() do
		setGroup(d)
	end
	char.DescendantAdded:Connect(setGroup)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if hum then
		hum.WalkSpeed = Config.LobbyWalkSpeed
	end
	char:WaitForChild("Head", 10)
	char:WaitForChild("HumanoidRootPart", 10)
	Cosmetics.apply(player)
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(char)
		onCharacter(player, char)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
	MonetizationService.loadPlayer(player)
	if PlayerData.load(player) then
		Cosmetics.apply(player)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do
	task.spawn(onPlayer, p)
end

Players.PlayerRemoving:Connect(function(player)
	lastAction[player] = nil
	padCooldown[player] = nil
	CoinService.removePlayer(player)
	ShopService.removePlayer(player)
	PlayerData.remove(player)
	MonetizationService.removePlayer(player)
end)

game:BindToClose(PlayerData.saveAll)

print("[AquaCoinDrop] Server ready")
