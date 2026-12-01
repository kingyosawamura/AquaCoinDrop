--[[
	CoinService: コインの投下・水中落下・着地判定・ジャックポット（総取り）。水槽ごとに JACKPOT を持つ。

	■ 流れ
	  1. クライアントが「水面のこの位置に投げる」と送る（Action "throw"）
	  2. サーバーが、どの水槽のデッキにいるか・コインを持っているかを確かめ、投下コインを使う
	     （使う枚数 = 枚数 × 1 日 10 回を超えたら 2 倍 × 水槽のコスト倍率）
	  3. TankSim.simulate() で着地までの軌道（分裂したら 2 本）と当たり外れを計算し、全員に配信
	  4. 着地の時刻になったら判定: 中央の皿 = その水槽の底の全コインを総取り / まわりの皿 = 決まった枚数 /
	     外れ = 底に積み上がる
	  投げたあとはワープしない（らせん階段で歩いて降りるか、デッキのワープパッドで降りる）。

	■ JACKPOT の枚数
	  ReplicatedStorage.State.Jackpot1 / Jackpot2 / Jackpot3（IntValue）に置く → 全員の画面に届く。
	  フィーバー（中央の皿で総取り）の終わる時刻は State.Fever1 / 2 / 3（NumberValue）。
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local Format = require(ReplicatedStorage.Shared.Format)
local TankSim = require(ReplicatedStorage.Shared.TankSim)
local PlayerData = require(script.Parent.PlayerData)
local MonetizationService = require(script.Parent.MonetizationService)
local Cosmetics = require(script.Parent.Cosmetics)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local State = ReplicatedStorage:WaitForChild("State")
local CoinLaunched = Remotes:WaitForChild("CoinLaunched") :: RemoteEvent
local CoinLanded = Remotes:WaitForChild("CoinLanded") :: RemoteEvent
local JackpotEvent = Remotes:WaitForChild("Jackpot") :: RemoteEvent
local NotifyEvent = Remotes:WaitForChild("Notify") :: RemoteEvent

local CoinService = {}

type CoinRecord = {
	id: number,
	tank: number,
	ownerId: number,
	owner: string,
	t0: number,
	big: boolean,
	tracks: { TankSim.Track },
	pending: number, -- まだ着地していない track の数
	won: boolean,
}

type TankState = {
	pool: number,
	pile: { BasePart },
	jackpotValue: IntValue,
	feverValue: NumberValue,
}

local TANK = Config.Tank
local JACKPOT = Config.Jackpot

local world: any = nil
local tanks: { TankState } = {}
local active: { [number]: CoinRecord } = {}
local activeCount: { [Player]: number } = {}
local lastThrow: { [Player]: number } = {}
local aimSeeds: { [Player]: number } = {}
local nextId = 0
local rng = Random.new()

-- ===== 底のコインの山 =====

local function randomFloorPoint(k: number): Vector3
	local c = TankSim.center(k)
	local r = (TankSim.radius(k) - 3) * math.sqrt(rng:NextNumber())
	local a = rng:NextNumber() * math.pi * 2
	return Vector3.new(c.X + math.cos(a) * r, TankSim.floorY(k), c.Z + math.sin(a) * r)
end

local function addPileCoin(k: number, at: Vector3?)
	local state = tanks[k]
	if #state.pile >= JACKPOT.MaxPileParts then
		return
	end
	local pos = at or randomFloorPoint(k)
	local coin = Instance.new("Part")
	coin.Name = "PileCoin"
	coin.Shape = Enum.PartType.Cylinder
	coin.Size = Vector3.new(Config.Coin.Thickness, Config.Coin.Diameter, Config.Coin.Diameter)
	coin.Anchored = true
	coin.CanCollide = false
	coin.CanQuery = false
	coin.CanTouch = false
	coin.CastShadow = false
	coin.Material = Enum.Material.Neon
	coin.Color = Config.Coin.Color:Lerp(Config.Coin.PileHighlight, rng:NextNumber() * 0.6)
	local y = TankSim.floorY(k) + Config.Coin.Thickness / 2 + rng:NextNumber() * 0.5
	-- 円柱の軸（X）を縦にして寝かせ、少しだけ傾ける
	coin.CFrame = CFrame.new(pos.X, y, pos.Z)
		* CFrame.Angles(0, rng:NextNumber() * math.pi * 2, 0)
		* CFrame.Angles((rng:NextNumber() - 0.5) * 0.4, 0, math.rad(90) + (rng:NextNumber() - 0.5) * 0.4)
	coin.Parent = world.tanks[k].pileFolder
	table.insert(state.pile, coin)
end

local function rebuildPile(k: number)
	local state = tanks[k]
	for _, p in state.pile do
		p:Destroy()
	end
	table.clear(state.pile)
	for _ = 1, math.min(state.pool, JACKPOT.MaxPileParts) do
		addPileCoin(k, nil)
	end
end

local function setPool(k: number, n: number)
	local state = tanks[k]
	state.pool = n
	state.jackpotValue.Value = n
	local text = Format.number(n)
	world.tanks[k].signLabel.Text = "JACKPOT " .. text
	world.jackpotLabels[k].Text = TankSim.def(k).name .. "   " .. text
end

-- ===== 照準ガイド（Game Pass） =====
-- 次に投げるコインの乱数の種を先に決めてクライアントに渡しておくと、クライアントで同じ軌道を予測できる

local function newSeed(): number
	return rng:NextInteger(1, 2 ^ 30)
end

function CoinService.aimSeed(player: Player): number?
	if not MonetizationService.hasPass(player, "AimGuide") then
		return nil
	end
	if not aimSeeds[player] then
		aimSeeds[player] = newSeed()
	end
	return aimSeeds[player]
end

-- ===== 着地 =====

local function notify(player: Player, text: string)
	NotifyEvent:FireClient(player, text)
end

-- 当たり・リング通過などを、ミッションやランキングに知らせるためのしくみ
type WinInfo = { player: Player, amount: number, plate: any, taken: number, tank: number }
local winCallbacks: { (WinInfo) -> () } = {}
local eventCallbacks: { (Player, string, number) -> () } = {}

function CoinService.onWin(cb: (WinInfo) -> ())
	table.insert(winCallbacks, cb)
end

-- kind: "drops"（投げた枚数）/ "ring" / "split"
function CoinService.onCoinEvent(cb: (Player, string, number) -> ())
	table.insert(eventCallbacks, cb)
end

local function fireEvent(player: Player, kind: string, n: number)
	for _, cb in eventCallbacks do
		task.spawn(cb, player, kind, n)
	end
end

local function fireWin(info: WinInfo)
	for _, cb in winCallbacks do
		task.spawn(cb, info)
	end
end

local function finishTrack(rec: CoinRecord, index: number)
	local k = rec.tank
	local state = tanks[k]
	local track = rec.tracks[index]
	rec.pending -= 1
	local owner = Players:GetPlayerByUserId(rec.ownerId)
	local canWin = owner ~= nil and PlayerData.isLoaded(owner)

	-- リング通過・分裂の回数（ミッション用）
	if owner then
		for _, ev in track.events do
			fireEvent(owner, ev.kind, 1)
		end
	end

	local plateIndex = track.plate
	local plate = if plateIndex then TankSim.plates(k)[plateIndex] else nil

	if plate and canWin and plate.takeAll and not rec.won then
		-- 中央の皿: その水槽の底のコインを全部回収（1 回の投下で総取りは 1 回まで）
		local player = owner :: Player
		rec.won = true
		local taken = state.pool
		local amount = Economy.payout(taken, plate, rec.big)
		local newTitle = false
		PlayerData.update(player, function(d)
			d.prize += amount
			d.totalPrize += amount
			d.wins += 1
			d.bestWin = math.max(d.bestWin, amount)
			if not d.cosmetics.owned[Config.JackpotTitle] then
				Cosmetics.grant(d, Config.JackpotTitle)
				newTitle = true
			end
		end)
		if newTitle then
			Cosmetics.apply(player)
		end
		state.feverValue.Value = workspace:GetServerTimeNow() + TANK.FeverSeconds
		JackpotEvent:FireAllClients({
			tank = k,
			ownerId = rec.ownerId,
			owner = rec.owner,
			kind = plate.kind,
			takeAll = true,
			mult = if rec.big then JACKPOT.BigRewardMult else 1,
			taken = taken,
			amount = amount,
			pos = track.landPos,
			newTitle = newTitle,
		})
		print(string.format("[Jackpot] %s took the %s jackpot: %d -> %d", rec.owner, TankSim.def(k).name, taken, amount))
		fireWin({ player = player, amount = amount, plate = plate, taken = taken, tank = k })
		setPool(k, TankSim.def(k).JackpotInitial)
		rebuildPile(k)
	elseif plate and canWin and not plate.takeAll then
		-- まわりの皿: 決まった枚数（底のコインはそのまま）
		local player = owner :: Player
		local amount = Economy.payout(state.pool, plate, rec.big)
		PlayerData.update(player, function(d)
			d.prize += amount
			d.totalPrize += amount
			d.bestWin = math.max(d.bestWin, amount)
		end)
		JackpotEvent:FireAllClients({
			tank = k,
			ownerId = rec.ownerId,
			owner = rec.owner,
			kind = plate.kind,
			takeAll = false,
			mult = if rec.big then JACKPOT.BigRewardMult else 1,
			taken = plate.fixed,
			amount = amount,
			pos = track.landPos,
			newTitle = false,
		})
		fireWin({ player = player, amount = amount, plate = plate, taken = plate.fixed, tank = k })
	else
		-- ハズレ: 底に積み上がって JACKPOT が増える
		local add = if rec.big then JACKPOT.BigMissAdd else JACKPOT.MissAdd
		setPool(k, state.pool + add)
		addPileCoin(k, track.landPos)
		for _ = 2, add do
			addPileCoin(k, track.landPos + Vector3.new(rng:NextNumber() * 4 - 2, 0, rng:NextNumber() * 4 - 2))
		end
		local gap = TankSim.nearestPlateGap(k, rec.t0 + track.land, track.landPos, TankSim.coinRadius(rec.big))
		CoinLanded:FireAllClients({
			id = rec.id,
			tank = k,
			index = index,
			ownerId = rec.ownerId,
			pos = track.landPos,
			add = add,
			nearMiss = gap <= Config.NearMissMargin,
		})
	end

	if rec.pending <= 0 then
		active[rec.id] = nil
		if owner and activeCount[owner] then
			activeCount[owner] = math.max(0, activeCount[owner] - 1)
		end
	end
end

-- ===== 投下 =====

-- いま立っているデッキの水槽の番号（いなければ nil）
local function deckOf(player: Player): number?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		return nil
	end
	return TankSim.deckAt(root.Position)
end

local function isNumber(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) < 1e6
end

-- クライアントへ送る形（当たり外れの結果は送らない）
function CoinService.payload(rec: CoinRecord)
	local tracks = {}
	for _, t in rec.tracks do
		table.insert(tracks, {
			start = t.start,
			dt = t.dt,
			points = t.points,
			land = t.land,
			landPos = t.landPos,
			events = t.events,
		})
	end
	local result: { [string]: any } = {
		id = rec.id,
		tank = rec.tank,
		ownerId = rec.ownerId,
		owner = rec.owner,
		t0 = rec.t0,
		big = rec.big,
		tracks = tracks,
	}
	return result
end

-- 1 枚分の軌道を計算して全員に配信し、着地の時刻に判定を予約する
local function launch(player: Player, k: number, x: number, z: number, big: boolean, seed: number, t0: number)
	local spec: TankSim.Spec = { tank = k, seed = seed, x = x, z = z, t0 = t0, big = big }
	local tracks = TankSim.simulate(spec)
	nextId += 1
	local rec: CoinRecord = {
		id = nextId,
		tank = k,
		ownerId = player.UserId,
		owner = player.Name,
		t0 = t0,
		big = big,
		tracks = tracks,
		pending = #tracks,
		won = false,
	}
	active[rec.id] = rec
	activeCount[player] = (activeCount[player] or 0) + 1
	CoinLaunched:FireAllClients(CoinService.payload(rec))
	local wait = t0 - workspace:GetServerTimeNow()
	for i, track in tracks do
		task.delay(math.max(0, wait) + track.land, finishTrack, rec, i)
	end
end

-- 来場者 NPC が投げる見た目だけのコイン（判定しない・JACKPOT に関わらない）
function CoinService.npcThrow(k: number, x: number, z: number)
	local t0 = workspace:GetServerTimeNow()
	local spec: TankSim.Spec = { tank = k, seed = newSeed(), x = x, z = z, t0 = t0, big = false }
	nextId += 1
	local rec: CoinRecord = {
		id = nextId,
		tank = k,
		ownerId = 0,
		owner = "",
		t0 = t0,
		big = false,
		tracks = TankSim.simulate(spec),
		pending = 0,
		won = false,
	}
	local payload = CoinService.payload(rec)
	payload.npc = true
	CoinLaunched:FireAllClients(payload)
end

-- count: 一度に投げる枚数（Config.ThrowCounts のどれか）。超巨大ゴールドコインは 1 枚ずつ
function CoinService.throw(player: Player, x: any, z: any, useGold: any, count: any): (boolean, string?)
	if not isNumber(x) or not isNumber(z) then
		return false, "Invalid aim"
	end
	local data = PlayerData.get(player)
	if not data then
		return false, "Loading..."
	end
	local k = deckOf(player)
	if not k then
		return false, "Go up to a deck first!"
	end
	local now = os.clock()
	if now - (lastThrow[player] or 0) < Config.ThrowCooldown then
		return false, nil
	end
	local big = useGold == true
	local n = if not big and type(count) == "number" and table.find(Config.ThrowCounts, count) then count else 1
	if (activeCount[player] or 0) + n > Config.MaxActiveCoinsPerPlayer then
		return false, "Wait for your coins to land!"
	end
	-- 今日の投入回数（日付が変わっていたら 0 から）
	local today = Economy.dayNumber(os.time())
	local throwsToday = if data.throwDay == today then data.throwsToday else 0
	local cost = Economy.throwCost(n, throwsToday) * TankSim.def(k).CostMult
	if big and data.goldCoins <= 0 then
		return false, "No Giant Gold Coins left"
	elseif not big and data.tokens < cost then
		if data.tokens <= 0 then
			return false, "Out of Drop Coins! Claim rewards or get more in the store"
		end
		return false, string.format("This drop costs %d Drop Coins (you have %d)", cost, data.tokens)
	end
	lastThrow[player] = now

	PlayerData.update(player, function(d)
		if big then
			d.goldCoins -= 1
		else
			d.tokens -= cost
		end
		d.throwDay = today
		d.throwsToday = throwsToday + 1
		d.drops += n
		d.dropsSinceRebirth += n
	end)
	fireEvent(player, "drops", n)

	-- 照準ガイド持ちは、1 枚目に予告していた種を使う（予測線どおりに落ちる）
	local guided = CoinService.aimSeed(player)
	if guided then
		aimSeeds[player] = newSeed()
		PlayerData.update(player, function() end) -- 新しい種をクライアントへ
	end

	local ax, az = TankSim.clampAim(k, x, z, big)
	local t0 = workspace:GetServerTimeNow()
	for i = 1, n do
		local px, pz = ax, az
		if i > 1 then
			-- 2 枚目からは照準のまわりに散らばる
			local angle = (i - 2) / (n - 1) * math.pi * 2 + rng:NextNumber() * 0.5
			px += math.cos(angle) * Config.MultiSpread
			pz += math.sin(angle) * Config.MultiSpread
		end
		local seed = if i == 1 and guided then guided else newSeed()
		launch(player, k, px, pz, big, seed, t0 + (i - 1) * Config.MultiStagger)
	end
	return true, nil
end

-- あとから入ってきた人用: いま水中にあるコインの一覧
function CoinService.activeCoins()
	local list = {}
	for _, rec in active do
		table.insert(list, CoinService.payload(rec))
	end
	return list
end

function CoinService.removePlayer(player: Player)
	activeCount[player] = nil
	lastThrow[player] = nil
	aimSeeds[player] = nil
end

function CoinService.init(w)
	world = w
	for k = 1, TankSim.count() do
		local jackpotValue = Instance.new("IntValue")
		jackpotValue.Name = "Jackpot" .. k
		jackpotValue.Parent = State
		local feverValue = Instance.new("NumberValue")
		feverValue.Name = "Fever" .. k
		feverValue.Parent = State
		tanks[k] = { pool = 0, pile = {}, jackpotValue = jackpotValue, feverValue = feverValue }
		setPool(k, TankSim.def(k).JackpotInitial)
		rebuildPile(k)
	end
	MonetizationService.onPassGranted(function(player, key)
		if key == "AimGuide" then
			notify(player, "Aim Guide ON - your predicted path shows on the deck")
		end
	end)
end

return CoinService
