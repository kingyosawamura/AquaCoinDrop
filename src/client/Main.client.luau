--[[
	クライアントの入口。サーバーからのイベントを受けて HUD・カメラ・演出を切り替える。
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local TankSim = require(ReplicatedStorage.Shared.TankSim)
local Effects = require(script.Parent.Effects)
local Hud = require(script.Parent.Hud)
local TankView = require(script.Parent.TankView)
require(script.Parent.AquariumView)
require(script.Parent.NpcAnimator)
local AimController = require(script.Parent.AimController)
local Guide = require(script.Parent.Guide)
local Music = require(script.Parent.Music)

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ActionFunction = Remotes:WaitForChild("Action") :: RemoteFunction

local GOLD = Color3.fromRGB(255, 210, 60)
local RING_COLOR = Config.Tanks[1].Plates[2].color -- まわりの皿の色（ピンク）

-- ===== サーバーからの知らせ =====

local firstSync = true

local function onSync(snap: any)
	Hud.applySync(snap)
	Guide.applySync(snap)
	if firstSync then
		firstSync = false
		task.delay(1.5, Hud.openDailyIfReady)
	end
end

(Remotes:WaitForChild("Sync") :: RemoteEvent).OnClientEvent:Connect(onSync);

Hud.onMusicToggle(Music.setEnabled)

-- 自分のコインが着地したらポチャン
TankView.onOwnLanding(function(pos)
	Effects.playAt("Plop", pos)
end);

(Remotes:WaitForChild("Notify") :: RemoteEvent).OnClientEvent:Connect(function(text)
	Hud.toast(text, GOLD)
	Effects.arpeggio()
	Effects.coinBurst()
end);

(Remotes:WaitForChild("CoinLaunched") :: RemoteEvent).OnClientEvent:Connect(function(payload)
	TankView.addCoin(payload)
end);

(Remotes:WaitForChild("CoinLanded") :: RemoteEvent).OnClientEvent:Connect(function(data)
	Effects.playAt("Miss", data.pos)
	Effects.ring(data.pos + Vector3.new(0, 0.5, 0), Color3.fromRGB(255, 220, 120), 10)
	if data.ownerId == player.UserId then
		if data.nearMiss then
			Hud.popup("SO CLOSE!", Color3.fromRGB(255, 170, 90), 80)
			Effects.floatText(data.pos + Vector3.new(0, 4, 0), "SO CLOSE!", Color3.fromRGB(255, 170, 90), 1.6)
		else
			Hud.popup(string.format("MISS... JACKPOT +%d", data.add), Color3.fromRGB(180, 220, 255), 60)
		end
		Effects.shake(Config.Shake.Land)
	end
end);

(Remotes:WaitForChild("Jackpot") :: RemoteEvent).OnClientEvent:Connect(function(data)
	local pos = data.pos :: Vector3
	local mine = data.ownerId == player.UserId
	local multText = if data.mult > 1 then string.format(" (x%d GIANT COIN)", data.mult) else ""

	if not data.takeAll then
		-- まわりの皿: +30 枚
		Effects.burst(pos + Vector3.new(0, 2, 0), RING_COLOR, 60, 1.6)
		Effects.ring(pos + Vector3.new(0, 1, 0), RING_COLOR, 18)
		Effects.floatText(pos + Vector3.new(0, 4, 0), "+" .. Format.number(data.amount), RING_COLOR, 1.6)
		Effects.playAt("Ring", pos, 1.3)
		if mine then
			Hud.popup("+" .. Format.number(data.amount) .. " PRIZE COINS!" .. multText, RING_COLOR, 70)
			Effects.arpeggio()
			Effects.coinShower(Config.Audio.ShowerClinks // 2, Config.Audio.ShowerSeconds * 0.6)
			Effects.shake(Config.Shake.Throw)
		end
		return
	end

	-- 中央の皿: 総取り。皿の上から光る粒が吹き上がり、水槽が黄金に光る
	Effects.burst(pos + Vector3.new(0, 2, 0), GOLD, 140, 2)
	Effects.burst(pos + Vector3.new(0, 8, 0), Color3.new(1, 1, 1), 80, 1.6)
	Effects.ring(pos + Vector3.new(0, 1, 0), GOLD, 50)
	Effects.floatText(pos + Vector3.new(0, 6, 0), "JACKPOT!", GOLD, 2.2)
	Effects.playAt("Jackpot", pos)
	Effects.play("Fever")

	if mine then
		Hud.popup("JACKPOT!", GOLD, 110)
		task.delay(0.6, function()
			Hud.popup(
				string.format("ALL %s COINS = +%s PRIZE COINS%s", Format.number(data.taken), Format.number(data.amount), multText),
				GOLD,
				56
			)
		end)
		if data.newTitle then
			task.delay(2.4, function()
				Hud.popup("JACKPOT LEGEND title unlocked!", Color3.fromRGB(255, 150, 255), 60)
			end)
		end
		Effects.fanfare()
		Effects.coinShower(Config.Audio.ShowerClinks, Config.Audio.ShowerSeconds)
		task.delay(0.8, Effects.coinShower, Config.Audio.ShowerClinks, Config.Audio.ShowerSeconds)
		Effects.shake(Config.Shake.Jackpot)
		Effects.flash(GOLD, 0.6)
		Effects.kickFov(12)
		Effects.coinBurst()
	else
		Hud.banner(string.format("%s took the JACKPOT! +%s", tostring(data.owner), Format.number(data.amount)), GOLD)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - pos).Magnitude < 160 then
			Effects.shake(Config.Shake.NearJackpot)
		end
	end
end)

-- ===== 地上 / デッキ の切り替え =====

local currentMode = ""
local currentDeck = 0
local currentTank = 0

RunService.Heartbeat:Connect(function()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	-- いちばん近い水槽（画面上の JACKPOT 表示はこの水槽のもの）
	local nearest = TankSim.nearest(root.Position)
	if nearest ~= currentTank then
		currentTank = nearest
		Hud.setTank(nearest)
	end
	-- どれかのデッキの上にいるか
	local deck = TankSim.deckAt(root.Position)
	local newMode = if deck then "deck" else "floor"
	if newMode ~= currentMode or (deck or 0) ~= currentDeck then
		currentMode = newMode
		currentDeck = deck or 0
		Hud.setMode(newMode)
		AimController.setActive(deck ~= nil, deck)
		Guide.setOnDeck(deck ~= nil)
	end
end)

-- 沈んでいる自分のコインの「あと何 m・何秒」を画面右に出す。
-- 着地 3 秒前からは 1 秒ごとにピッと鳴らす。BGM の盛り上がりもここで決める
local lastCountdown = -1
task.spawn(function()
	while true do
		task.wait(0.15)
		local list = TankView.myCoins()
		Hud.setCoinTracker(list)
		local first = list[1]
		if first and first.eta <= Config.Audio.CountdownSeconds and first.eta > 0 then
			local sec = math.ceil(first.eta)
			if sec ~= lastCountdown then
				lastCountdown = sec
				Effects.play("Countdown", 1 + (Config.Audio.CountdownSeconds - sec) * 0.25)
			end
		elseif not first then
			lastCountdown = -1
		end
		-- BGM: 自分のコインが沈んでいる → 2 / デッキにいる → 1 / それ以外 → 0
		Music.setExcitement(if first then 2 elseif currentDeck ~= 0 then 1 else 0)
		-- いちばん近い水槽がフィーバー中なら、BGM のアルペジオが倍速になる
		local feverValue = ReplicatedStorage.State:FindFirstChild("Fever" .. math.max(currentTank, 1))
		Music.setFever(feverValue ~= nil and workspace:GetServerTimeNow() < (feverValue :: NumberValue).Value)
	end
end)

-- FOV キック（当たったときに一瞬視野が広がる）
local BASE_FOV = workspace.CurrentCamera.FieldOfView
RunService.RenderStepped:Connect(function()
	workspace.CurrentCamera.FieldOfView = BASE_FOV + Effects.getFovKick()
end)

-- ===== 起動時 =====

-- 最初の状態をもらう（Sync イベントより先に UI ができていない場合の保険）
task.spawn(function()
	for _ = 1, 10 do
		local ok, snap = ActionFunction:InvokeServer("sync")
		if ok and snap then
			onSync(snap)
			break
		end
		task.wait(1)
	end
end)

-- あとから入ったときも、いま水中にあるコインを表示する
task.spawn(function()
	local ok, list = ActionFunction:InvokeServer("coins")
	if ok and type(list) == "table" then
		for _, payload in list do
			TankView.addCoin(payload)
		end
	end
end)
