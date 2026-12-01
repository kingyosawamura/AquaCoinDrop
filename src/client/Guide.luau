--[[
	Guide: 初めての人への案内（まだ 1 枚も投げていない間だけ表示）。
	  - 地上: 自分の足元からワープパッドまで光る道しるべ（Beam）と、パッドの上の「GO UP HERE」
	  - デッキ: 水面の上に「CLICK THE WATER!」
	1 枚投げたら（drops が 1 以上になったら）消える。
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local TankSim = require(ReplicatedStorage.Shared.TankSim)

local player = Players.LocalPlayer

local Guide = {}

local CYAN = Color3.fromRGB(120, 255, 230)

local function anchorPart(name: string, pos: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one
	p.Position = pos
	p.Parent = workspace
	return p
end

local function sign(parent: BasePart, text: string): (BillboardGui, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(320, 80)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 1000
	gui.LightInfluence = 0
	gui.Enabled = false
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = CYAN
	l.TextStrokeTransparency = 0
	l.Parent = gui
	gui.Parent = parent
	return gui, l
end

-- パッドの上の看板と、道しるべの行き先
-- 道しるべは地面すれすれだと地面と重なってちらつくので、胸の高さに浮かせる
local padAnchor = anchorPart("ACD_GuidePad", Config.Tanks[1].UpPad + Vector3.new(0, 4, 0))
local padSign = sign(padAnchor, "▼ GO UP HERE ▼")
local padAttachment = Instance.new("Attachment")
padAttachment.Parent = padAnchor

-- 水面の上の看板
local main = TankSim.center(1)
local waterAnchor = anchorPart("ACD_GuideWater", Vector3.new(main.X, TankSim.topY(1) + 10, main.Z))
local waterSign = sign(waterAnchor, "CLICK THE WATER! ▼")

-- 道しるべ（キャラの足元 → パッド）
local beam = Instance.new("Beam")
beam.Attachment1 = padAttachment
beam.Width0 = 1.2
beam.Width1 = 2.5
beam.FaceCamera = true
beam.LightEmission = 1
beam.Segments = 20
beam.Color = ColorSequence.new(CYAN)
beam.Enabled = false
beam.Parent = padAnchor

local footAttachment: Attachment? = nil
local active = true
local onDeck = false

local function hookCharacter(char: Model)
	local root = char:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if root then
		local a = Instance.new("Attachment")
		a.Name = "ACD_GuideFoot"
		a.Position = Vector3.new(0, 1, 0)
		a.Parent = root
		footAttachment = a
		beam.Attachment0 = a
	end
end
player.CharacterAdded:Connect(hookCharacter)
if player.Character then
	task.spawn(hookCharacter, player.Character)
end

-- サーバーの同期データを受け取って、案内を出すか決める
function Guide.applySync(snap: any)
	active = snap.drops == 0
end

function Guide.setOnDeck(deck: boolean)
	onDeck = deck
end

RunService.RenderStepped:Connect(function()
	local showFloor = active and not onDeck and footAttachment ~= nil
	local showDeck = active and onDeck
	beam.Enabled = showFloor
	padSign.Enabled = showFloor
	waterSign.Enabled = showDeck
	if showFloor or showDeck then
		-- ふわふわ点滅・上下に揺れる
		local pulse = 0.5 + 0.5 * math.sin(os.clock() * 5)
		beam.Transparency = NumberSequence.new(0.1 + 0.4 * pulse, 0.6)
		padSign.StudsOffset = Vector3.new(0, 2 + math.sin(os.clock() * 3), 0)
		waterSign.StudsOffset = Vector3.new(0, math.sin(os.clock() * 3), 0)
	end
end)

return Guide
