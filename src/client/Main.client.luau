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
local AimController = require(script.Parent.AimController)

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ActionFunction = Remotes:WaitForChild("Action") :: RemoteFunction

local GOLD = Color3.fromRGB(255, 210, 60)
local PLATE_COLORS = {
	silver = Color3.fromRGB(220, 235, 255),
	gold = GOLD,
	rainbow = Color3.fromRGB(255, 120, 230),
}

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

-- ===== サーバーからの知らせ =====

local firstSync = true

local function onSync(snap: any)
	Hud.applySync(snap)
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
	if payload.ownerId == player.UserId then
		Effects.play("Warp", 1.2)
		-- ワープしたら一度だけカメラを水槽の方へ向ける（そのあとは自由に動かせる）
		task.delay(Config.WarpDelay + 0.15, faceTank)
	end
end);

(Remotes:WaitForChild("CoinLanded") :: RemoteEvent).OnClientEvent:Connect(function(data)
	Effects.playAt("Miss", data.pos)
	Effects.ring(data.pos + Vector3.new(0, 0.5, 0), Color3.fromRGB(255, 220, 120), 10)
	if data.ownerId == player.UserId then
		Hud.popup(string.format("MISS... JACKPOT +%d", data.add), Color3.fromRGB(180, 220, 255), 60)
		Effects.shake(Config.Shake.Land)
	end
end);

(Remotes:WaitForChild("Jackpot") :: RemoteEvent).OnClientEvent:Connect(function(data)
	local color = PLATE_COLORS[data.kind] or GOLD
	local pos = data.pos :: Vector3
	-- 総取り: 皿の上から光る粒が吹き上がる
	Effects.burst(pos + Vector3.new(0, 2, 0), color, 120)
	Effects.burst(pos + Vector3.new(0, 6, 0), GOLD, 80)
	Effects.ring(pos + Vector3.new(0, 1, 0), color, 40)
	Effects.playAt("Jackpot", pos)
	if data.kind == "gold" then
		Effects.play("Fever")
	end

	local plateName = string.upper(data.kind)
	if data.ownerId == player.UserId then
		Hud.popup("JACKPOT!", color, 110)
		task.delay(0.6, function()
			Hud.popup(
				string.format("%s x%s  =  +%s PRIZE COINS", Format.number(data.taken), tostring(data.mult), Format.number(data.amount)),
				GOLD,
				60
			)
		end)
		if data.newTitle then
			task.delay(2.4, function()
				Hud.popup("RAINBOW LEGEND title unlocked!", Color3.fromRGB(255, 150, 255), 60)
			end)
		end
		Effects.arpeggio()
		task.delay(0.35, Effects.arpeggio)
		Effects.shake(Config.Shake.Jackpot)
		Effects.flash(color, 0.6)
		Effects.kickFov(12)
		Effects.coinBurst()
	else
		Hud.banner(
			string.format("%s hit the %s PLATE! +%s", tostring(data.owner), plateName, Format.number(data.amount)),
			color
		)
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
