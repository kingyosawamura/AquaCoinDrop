--[[
	Effects: 効果音・カメラシェイク・パーティクルのバースト（すべてクライアント側だけで再生）。
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local SoundsModule = require(ReplicatedStorage.Shared.Sounds)

local player = Players.LocalPlayer

local Effects = {}

-- ===== 効果音 =====

local soundFolder = Instance.new("Folder")
soundFolder.Name = "ACD_Sounds"
soundFolder.Parent = SoundService

local templates: { [string]: Sound } = {}

for name, def in SoundsModule.defs do
	if def.music then
		continue -- BGM の楽器は Music.luau が使う
	end
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = def.id
	s.Volume = def.volume
	s.PlaybackSpeed = def.speed
	if def.synth then
		local echo = Instance.new("EchoSoundEffect")
		echo.Delay = 0.09
		echo.Feedback = 0.35
		echo.WetLevel = -8
		echo.Parent = s
		local chorus = Instance.new("ChorusSoundEffect")
		chorus.Depth = 0.25
		chorus.Mix = 0.5
		chorus.Rate = 3
		chorus.Parent = s
	end
	if def.distort then
		local dist = Instance.new("DistortionSoundEffect")
		dist.Level = 0.4
		dist.Parent = s
	end
	s.Parent = soundFolder
	templates[name] = s
end

function Effects.play(name: string, speedMul: number?)
	local template = templates[name]
	if not template then
		return
	end
	local s = template:Clone()
	s.PlaybackSpeed = template.PlaybackSpeed * (speedMul or 1)
	s.Parent = soundFolder
	s:Play()
	Debris:AddItem(s, 4)
end

-- 場所つきの効果音（遠いほど小さく聞こえる）
function Effects.playAt(name: string, position: Vector3, speedMul: number?)
	local template = templates[name]
	if not template then
		return
	end
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one
	holder.Position = position
	holder.Parent = workspace
	local s = template:Clone()
	s.PlaybackSpeed = template.PlaybackSpeed * (speedMul or 1)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 30
	s.RollOffMaxDistance = 400
	s.Parent = holder
	s:Play()
	Debris:AddItem(holder, 4)
end

-- ジャラジャラ: チャリンを高さを変えて何回も鳴らす（ジャックポットのコインのシャワー）
function Effects.coinShower(count: number, seconds: number)
	for _ = 1, count do
		task.delay(math.random() * seconds, Effects.play, "Clink", 0.8 + math.random() * 0.7)
	end
end

-- ジャックポットのファンファーレ（ド・ミ・ソ・ド…と駆け上がる）
function Effects.fanfare()
	for i, ratio in SoundsModule.fanfare do
		task.delay((i - 1) * 0.09, Effects.play, "Coin", ratio)
	end
	task.delay(#SoundsModule.fanfare * 0.09, Effects.play, "Coin", 4)
end

-- 報酬獲得時の上昇アルペジオ
function Effects.arpeggio()
	for i, ratio in SoundsModule.arpeggio do
		task.delay((i - 1) * 0.07, Effects.play, "Coin", ratio)
	end
end

-- ===== カメラシェイク =====

local shakeAmount = 0
local shakeOffset = Vector3.zero

function Effects.shake(intensity: number)
	shakeAmount = math.max(shakeAmount, intensity)
end

-- コインカメラ（スクリプトカメラ中）が使う
function Effects.getShakeOffset(): Vector3
	return shakeOffset
end

RunService:BindToRenderStep("ACD_Shake", Enum.RenderPriority.Camera.Value + 2, function(dt)
	if shakeAmount > 0.001 then
		local t = os.clock() * 40
		shakeOffset = Vector3.new(math.noise(t, 0, 0), math.noise(0, t, 0), math.noise(0, 0, t)) * shakeAmount * 2
		-- Duration 秒でおよそ 5% まで減衰する
		shakeAmount *= math.exp(-dt * 3 / Config.Shake.Duration)
	else
		shakeAmount = 0
		shakeOffset = Vector3.zero
	end
	-- 通常カメラのときは Humanoid.CameraOffset で揺らす（カメラスクリプトと競合しない）
	local cam = workspace.CurrentCamera
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and cam.CameraType ~= Enum.CameraType.Scriptable then
		hum.CameraOffset = shakeOffset
	end
end)

-- ===== FOV キック（一瞬カメラの視野が広がって「ドンッ」と感じる） =====

local fovKick = 0

function Effects.kickFov(amount: number)
	fovKick = math.max(fovKick, amount)
end

function Effects.getFovKick(): number
	return fovKick
end

RunService.RenderStepped:Connect(function(dt)
	fovKick *= math.exp(-dt * 6)
end)

-- ===== 画面フラッシュ =====

local flashGui = Instance.new("ScreenGui")
flashGui.Name = "ACD_Flash"
flashGui.IgnoreGuiInset = true
flashGui.ResetOnSpawn = false
flashGui.DisplayOrder = 50
flashGui.Parent = player:WaitForChild("PlayerGui")
local flashFrame = Instance.new("Frame")
flashFrame.Size = UDim2.fromScale(1, 1)
flashFrame.BackgroundTransparency = 1
flashFrame.BorderSizePixel = 0
flashFrame.Parent = flashGui

function Effects.flash(color: Color3, strength: number?)
	flashFrame.BackgroundColor3 = color
	flashFrame.BackgroundTransparency = 1 - (strength or 0.35)
	TweenService:Create(flashFrame, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
end

-- ===== 衝撃波リング =====

function Effects.ring(position: Vector3, color: Color3, maxSize: number?)
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.2
	ring.Size = Vector3.new(0.3, 2, 2)
	-- 円柱の軸（X）を縦にして、水平に広がる輪にする
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	local size = maxSize or 26
	local tween = TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.3, size, size),
		Transparency = 1,
	})
	tween.Completed:Once(function()
		ring:Destroy()
	end)
	tween:Play()
end

-- ===== パーティクル =====

function Effects.burst(position: Vector3, color: Color3, count: number?, size: number?)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Position = position
	anchor.Parent = workspace

	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.LightEmission = 1
	e.Lifetime = NumberRange.new(0.4, 0.9)
	e.Speed = NumberRange.new(12, 28)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 4
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size or 0.9),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	e.Parent = anchor
	e:Emit(count or 30)
	Debris:AddItem(anchor, 2)
end

-- 決まった向きに流れていく粒（水流リングの「流れ」を見せる）
function Effects.stream(position: Vector3, direction: Vector3, color: Color3, count: number, speed: number, size: number)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	-- パーティクルは前面（-Z）から出るので、-Z を流れの向きに合わせる
	anchor.CFrame = CFrame.lookAt(position, position + direction)
	anchor.Parent = workspace

	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.EmissionDirection = Enum.NormalId.Front
	e.LightEmission = 1
	e.Lifetime = NumberRange.new(0.8, 1.4)
	e.Speed = NumberRange.new(speed * 0.6, speed)
	e.SpreadAngle = Vector2.new(25, 25)
	e.Drag = 1.5
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	e.Parent = anchor
	e:Emit(count)
	Debris:AddItem(anchor, 2)
end

-- キラン: パーツの上に星（✦）が一瞬ふくらんで回りながら消える
function Effects.glint(adornee: BasePart, studs: number, color: Color3, seconds: number)
	local gui = Instance.new("BillboardGui")
	gui.Adornee = adornee
	gui.Size = UDim2.fromScale(0, 0)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.MaxDistance = 600
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.Text = "✦"
	l.TextColor3 = color
	l.TextStrokeTransparency = 1
	l.Parent = gui
	gui.Parent = adornee
	local half = TweenInfo.new(seconds / 2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local grow = TweenService:Create(gui, half, { Size = UDim2.fromScale(studs, studs) })
	TweenService:Create(l, TweenInfo.new(seconds), { Rotation = 90 }):Play()
	grow.Completed:Once(function()
		TweenService:Create(gui, TweenInfo.new(seconds / 2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Size = UDim2.fromScale(0, 0),
		}):Play()
	end)
	grow:Play()
	Debris:AddItem(gui, seconds + 0.1)
end

-- 空中に浮かんで消える文字（「CURRENT!」「x2!」など）
function Effects.floatText(position: Vector3, text: string, color: Color3, seconds: number)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Position = position
	anchor.Parent = workspace

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(260, 70)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 600
	gui.LightInfluence = 0
	gui.Parent = anchor
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	l.TextStrokeTransparency = 0
	l.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Scale = 0.4
	scale.Parent = l

	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	TweenService:Create(gui, TweenInfo.new(seconds, Enum.EasingStyle.Quad), { StudsOffset = Vector3.new(0, 8, 0) }):Play()
	task.delay(seconds * 0.6, function()
		TweenService:Create(l, TweenInfo.new(seconds * 0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end)
	Debris:AddItem(anchor, seconds + 0.2)
end

-- 自分のキャラの位置で金色のバースト
function Effects.coinBurst()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		Effects.burst(root.Position + Vector3.new(0, 2, 0), Color3.fromRGB(255, 210, 60), 40)
	end
end

return Effects
