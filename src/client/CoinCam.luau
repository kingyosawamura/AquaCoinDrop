--[[
	CoinCam: 投げたあと地上へワープしたら、自分のコインを下から見上げて追いかけるカメラ。
	コインが着地して少しするか、キャラを動かす / 「STOP WATCHING」を押すと、ふつうのカメラに戻る。
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Effects = require(script.Parent.Effects)
local TankView = require(script.Parent.TankView)

local player = Players.LocalPlayer

local CoinCam = {}

local CENTER = Config.Tank.Center

local watching: number? = nil
local landedAt: number? = nil
local startedAt = 0
local smoothedTarget: Vector3? = nil
local onStop: (() -> ())? = nil

function CoinCam.isWatching(): boolean
	return watching ~= nil
end

function CoinCam.setOnStop(cb: () -> ())
	onStop = cb
end

function CoinCam.stop()
	if not watching then
		return
	end
	watching = nil
	landedAt = nil
	smoothedTarget = nil
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Custom
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		cam.CameraSubject = hum
	end
	if onStop then
		onStop()
	end
end

function CoinCam.start(coinId: number)
	watching = coinId
	landedAt = nil
	startedAt = os.clock()
	smoothedTarget = nil
	workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
end

RunService:BindToRenderStep("ACD_CoinCam", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local id = watching
	if not id then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		CoinCam.stop()
		return
	end
	-- キャラを動かしたら観戦をやめる（ワープ直後の 1 秒は無視）
	if os.clock() - startedAt > 1 and hum.MoveDirection.Magnitude > 0.1 then
		CoinCam.stop()
		return
	end

	local target, landed = TankView.coinFocus(id)
	if not target then
		CoinCam.stop()
		return
	end
	if landed then
		landedAt = landedAt or os.clock()
		if os.clock() - (landedAt :: number) > Config.CoinCam.LingerSeconds then
			CoinCam.stop()
			return
		end
	end

	local alpha = 1 - math.exp(-dt * Config.CoinCam.Smooth)
	smoothedTarget = if smoothedTarget then smoothedTarget:Lerp(target, alpha) else target
	-- キャラの少し後ろ・上から、水槽の中のコインを見上げる
	local out = Vector3.new(root.Position.X - CENTER.X, 0, root.Position.Z - CENTER.Z)
	out = if out.Magnitude > 0.1 then out.Unit else Vector3.zAxis
	local camPos = root.Position + out * 14 + Vector3.new(0, 7, 0)
	local cam = workspace.CurrentCamera
	cam.CFrame = CFrame.lookAt(camPos + Effects.getShakeOffset(), smoothedTarget :: Vector3)
end)

return CoinCam
