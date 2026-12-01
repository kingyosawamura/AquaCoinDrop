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

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ActionFunction = Remotes:WaitForChild("Action") :: RemoteFunction

local GOLD = Color3.fromRGB(255, 210, 60)
local RING_COLOR = Color3.fromRGB(120, 230, 255)

-- ワープ直後に、カメラをキャラの後ろへ回して水槽の方を向ける。
-- カメラは自由視点（Custom）のままなので、このあとはマウス / 指で自由に動かせる
local function faceTank()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local cam = workspace.CurrentCamera
	if not root or cam.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local center = Config.Tank.Center
	local toTank = Vector3.new(center.X - root.Position.X, 0, center.Z - root.Position.Z)
	if toTank.Magnitude < 0.1 then
		return
	end
	toTank = toTank.Unit
	local camPos = root.Position - toTank * 14 + Vector3.new(0, 5, 0)
	cam.CFrame = CFrame.lookAt(camPos, root.Position + toTank * 20 + Vector3.new(0, 4, 0))
end

local lastOwnLaunch = 0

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

(Remotes:WaitForChild("Notify") :: RemoteEvent).OnClientEvent:Connect(function(text)
	Hud.toast(text, GOLD)
	Effects.arpeggio()
	Effects.coinBurst()
end);

(Remotes:WaitForChild("CoinLaunched") :: RemoteEvent).OnClientEvent:Connect(function(payload)
	TankView.addCoin(payload)
	if payload.ownerId == player.UserId and os.clock() - lastOwnLaunch > 1 then
		lastOwnLaunch = os.clock()
		Effects.play("Warp", 1.2)
		-- ワープしたら一度だけカメラを水槽の方へ向ける（そのあとは自由に動かせる）
		task.delay(Config.WarpDelay + 0.15, faceTank)
	end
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
		Effects.arpeggio()
		task.delay(0.35, Effects.arpeggio)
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

RunService.Heartbeat:Connect(function()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local onDeck = root ~= nil and root.Position.Y > TankSim.topY() - 3
	local newMode = if onDeck then "deck" else "floor"
	if newMode ~= currentMode then
		currentMode = newMode
		Hud.setMode(newMode)
		AimController.setActive(newMode == "deck")
		Guide.setOnDeck(newMode == "deck")
	end
end)

-- 沈んでいる自分のコインの「あと何 m・何秒」を画面右に出す
task.spawn(function()
	while true do
		task.wait(0.15)
		Hud.setCoinTracker(TankView.myCoins())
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
