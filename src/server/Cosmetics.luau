--[[
	Cosmetics: 装備中のコスメ（頭上オーラ・トレイル・称号）をキャラに付ける。
	サーバーで付けるので、ほかのプレイヤーからも見える。
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.PlayerData)

local Cosmetics = {}

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
	ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 200, 60)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(90, 255, 120)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(60, 200, 255)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(150, 90, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 90, 200)),
})
Cosmetics.Rainbow = RAINBOW

local function clear(char: Model)
	for _, d in char:GetDescendants() do
		if string.sub(d.Name, 1, 4) == "ACD_" then
			d:Destroy()
		end
	end
end

local function addAura(head: BasePart, def)
	local e = Instance.new("ParticleEmitter")
	e.Name = "ACD_Aura"
	e.LightEmission = 1
	e.Rate = 18
	e.Lifetime = NumberRange.new(0.8, 1.4)
	e.Speed = NumberRange.new(1, 3)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, 4, 0)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Transparency = NumberSequence.new(0.2, 1)
	e.Color = ColorSequence.new(def.color, Color3.new(1, 1, 1))
	e.Parent = head
end

local function addTrail(root: BasePart, def)
	local a0 = Instance.new("Attachment")
	a0.Name = "ACD_TrailTop"
	a0.Position = Vector3.new(0, 0.9, 0)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Name = "ACD_TrailBottom"
	a1.Position = Vector3.new(0, -0.9, 0)
	a1.Parent = root
	local trail = Instance.new("Trail")
	trail.Name = "ACD_Trail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.7
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Color = if def.rainbow then RAINBOW else ColorSequence.new(def.color)
	trail.Parent = root
end

local function addTitle(head: BasePart, def)
	local gui = Instance.new("BillboardGui")
	gui.Name = "ACD_Title"
	gui.Size = UDim2.fromOffset(220, 34)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.MaxDistance = 120
	gui.LightInfluence = 0
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = def.name
	l.TextColor3 = if def.rainbow then Color3.new(1, 1, 1) else def.color
	l.TextStrokeTransparency = 0
	l.Parent = gui
	if def.rainbow then
		local g = Instance.new("UIGradient")
		g.Color = RAINBOW
		g.Parent = l
	end
	gui.Parent = head
end

function Cosmetics.apply(player: Player)
	local data = PlayerData.get(player)
	local char = player.Character
	if not data or not char then
		return
	end
	local head = char:FindFirstChild("Head") :: BasePart?
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	clear(char)
	local equipped = data.cosmetics
	local aura = Config.Cosmetics[equipped.aura]
	local trail = Config.Cosmetics[equipped.trail]
	local title = Config.Cosmetics[equipped.title]
	if head and aura then
		addAura(head, aura)
	end
	if root and trail then
		addTrail(root, trail)
	end
	if head and title then
		addTitle(head, title)
	end
end

-- 手に入れて装備する（ショップ・レインボー皿の限定称号の両方から使う）
function Cosmetics.grant(data: PlayerData.Data, key: string)
	local def = Config.Cosmetics[key]
	if not def then
		return
	end
	data.cosmetics.owned[key] = true;
	(data.cosmetics :: any)[def.kind] = key
end

return Cosmetics
