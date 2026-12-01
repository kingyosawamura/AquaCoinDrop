--[[
	WorldBuilder: フィールドをすべてスクリプトで生成する（外部アセットなし）。
	  - 超巨大円柱水槽（半透明の水 + 底 + ネオンの縁 + 気泡）
	  - 水槽のてっぺんを一周する投下デッキ（足場 + 落下防止の透明手すり）
	  - 地上のワープパッド / デッキの戻りパッド
	  - JACKPOT 看板・歴代アクアリウム貢献者ボード・景品交換所
	  - 幻想的な水族館の飾り（光る玉・床の光る輪・漂う光の粒）

	■ 手すりや水槽の壁について
	  見た目のガラスは CanCollide / CanQuery をオフにして、当たり判定は完全に透明な別パーツにしている。
	  （半透明のパーツに当たり判定があると、カメラがそこで止まってキャラに寄ってしまうため）
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local TankSim = require(ReplicatedStorage.Shared.TankSim)

local WorldBuilder = {}

export type World = {
	folder: Folder,
	water: BasePart,
	pileFolder: Folder,
	upPad: BasePart,
	downPad: BasePart,
	deckArrive: CFrame,
	jackpotLabel: TextLabel,
	contributorList: Frame,
	recentList: Frame,
	bestList: Frame,
}

local TANK = Config.Tank
local DECK = Config.Deck
local CENTER = TANK.Center

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	local parent = props.Parent
	for k, v in props do
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end

-- 見た目だけのパーツ（ぶつからない・レイに当たらない）
local function visual(props: { [string]: any }): Part
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	return part(props)
end

-- 縦向きの円柱（Roblox の Cylinder は X 軸が円柱の軸なので Z 軸まわりに 90 度回す）
local function cylinderCFrame(pos: Vector3): CFrame
	return CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
end

-- 水平な輪を、短い箱を並べて作る
local function ring(
	parent: Instance,
	radius: number,
	y: number,
	width: number,
	height: number,
	segments: number,
	props: { [string]: any },
	solid: boolean?
)
	local seg = 2 * math.pi * radius / segments + 0.4
	for k = 0, segments - 1 do
		local a = (k + 0.5) / segments * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local pos = Vector3.new(CENTER.X, y, CENTER.Z) + dir * radius
		local p = table.clone(props)
		p.Size = Vector3.new(seg, height, width)
		p.CFrame = CFrame.lookAt(pos, pos + dir)
		p.Parent = parent
		if solid then
			part(p)
		else
			visual(p)
		end
	end
end

local function billboard(adornee: BasePart, text: string, color: Color3, offsetY: number)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(260, 60)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 250
	gui.LightInfluence = 0
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	l.TextStrokeTransparency = 0
	l.Parent = gui
	gui.Parent = adornee
end

local function pad(parent: Instance, name: string, cf: CFrame, text: string, color: Color3): Part
	local p = part({
		Name = name,
		Size = Config.Lobby.PadSize,
		CFrame = cf,
		Color = color,
		Material = Enum.Material.Neon,
		CanCollide = true,
		Parent = parent,
	})
	billboard(p, text, color, 6)
	local e = Instance.new("ParticleEmitter")
	e.LightEmission = 1
	e.Rate = 20
	e.Lifetime = NumberRange.new(1, 1.8)
	e.Speed = NumberRange.new(4, 8)
	e.EmissionDirection = Enum.NormalId.Top
	e.Size = NumberSequence.new(0.6, 0)
	e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	e.Parent = p
	return p
end

-- 看板（SurfaceGui）を作る。前面は target の方向を向く
local function board(parent: Instance, name: string, pos: Vector3, target: Vector3, title: string, color: Color3)
	local size = Config.Lobby.BoardSize
	local center = pos + Vector3.new(0, size.Y / 2 + 3, 0)
	local p = part({
		Name = name,
		Size = Vector3.new(size.X, size.Y, 1.5),
		CFrame = CFrame.lookAt(center, Vector3.new(target.X, center.Y, target.Z)),
		Color = Color3.fromRGB(10, 18, 34),
		Parent = parent,
	})
	-- 枠のネオン
	for _, side in { -1, 1 } do
		visual({
			Size = Vector3.new(0.8, size.Y + 1, 1.8),
			CFrame = p.CFrame * CFrame.new(side * size.X / 2, 0, 0),
			Color = color,
			Material = Enum.Material.Neon,
			Parent = parent,
		})
		visual({
			Size = Vector3.new(size.X + 1, 0.8, 1.8),
			CFrame = p.CFrame * CFrame.new(0, side * size.Y / 2, 0),
			Color = color,
			Material = Enum.Material.Neon,
			Parent = parent,
		})
	end
	-- 支柱
	visual({
		Size = Vector3.new(2, 3, 2),
		CFrame = CFrame.new(pos + Vector3.new(0, 1.5, 0)),
		Color = color,
		Material = Enum.Material.Neon,
		Parent = parent,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0
	gui.Parent = p

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.fromScale(1, 0.22)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.TextScaled = true
	titleLabel.Text = title
	titleLabel.TextColor3 = color
	titleLabel.TextStrokeTransparency = 0.3
	titleLabel.Parent = gui

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromScale(0.04, 0.24)
	body.Size = UDim2.fromScale(0.92, 0.72)
	body.BackgroundTransparency = 1
	body.Parent = gui
	return p, body
end

local function buildTank(folder: Folder): BasePart
	local floorY = TankSim.floorY()
	local topY = TankSim.topY()
	local height = TANK.Height
	local midY = (floorY + topY) / 2

	local gap = Config.SurfaceGap

	-- 台座（上の面は砂の面より少し下げて、同じ高さに 2 つの面が重ならないようにする）
	local pedestalTop = floorY - gap * 3
	part({
		Name = "Pedestal",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(pedestalTop - CENTER.Y, TANK.PedestalRadius * 2, TANK.PedestalRadius * 2),
		CFrame = cylinderCFrame(Vector3.new(CENTER.X, (CENTER.Y + pedestalTop) / 2, CENTER.Z)),
		Color = Color3.fromRGB(25, 35, 60),
		Parent = folder,
	})
	ring(folder, TANK.PedestalRadius, CENTER.Y + floorY - 0.2, 1, 0.6, 64, {
		Color = Color3.fromRGB(0, 220, 255),
		Material = Enum.Material.Neon,
	})

	-- 水槽の底（砂）
	visual({
		Name = "TankFloor",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, TANK.Radius * 2, TANK.Radius * 2),
		CFrame = cylinderCFrame(Vector3.new(CENTER.X, floorY - 0.3, CENTER.Z)),
		Color = Color3.fromRGB(220, 200, 150),
		Material = Enum.Material.Sand,
		Parent = folder,
	})

	-- 水（見た目だけ）。底は砂の面より少し上から始める（同じ高さだとちらつくため）
	local waterBottom = floorY + gap
	local waterHeight = topY - waterBottom
	local water = visual({
		Name = "Water",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(waterHeight, TANK.Radius * 2, TANK.Radius * 2),
		CFrame = cylinderCFrame(Vector3.new(CENTER.X, waterBottom + waterHeight / 2, CENTER.Z)),
		Color = TANK.WaterColor,
		Transparency = TANK.WaterTransparency,
		Material = Enum.Material.SmoothPlastic,
		CastShadow = false,
		Parent = folder,
	})

	-- ガラスの筒（水の外側）
	local glass = TANK.Glass
	local glassR = TANK.Radius + glass.Thickness
	visual({
		Name = "Glass",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(waterHeight, glassR * 2, glassR * 2),
		CFrame = cylinderCFrame(Vector3.new(CENTER.X, waterBottom + waterHeight / 2, CENTER.Z)),
		Color = glass.Color,
		Transparency = glass.Transparency,
		Reflectance = glass.Reflectance,
		Material = Enum.Material.Glass,
		CastShadow = false,
		Parent = folder,
	})
	-- 縦の枠
	for k = 0, glass.FrameCount - 1 do
		local a = k / glass.FrameCount * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local pos = Vector3.new(CENTER.X, waterBottom + waterHeight / 2, CENTER.Z) + dir * (glassR + 0.2)
		visual({
			Name = "GlassFrame",
			Size = Vector3.new(glass.FrameWidth, waterHeight, 0.5),
			CFrame = CFrame.lookAt(pos, pos + dir),
			Color = glass.FrameColor,
			Material = Enum.Material.Neon,
			Transparency = 0.35,
			Parent = folder,
		})
	end
	-- 光の映り込みの筋（白い半透明の細い帯。太さと長さを変えてガラスらしく見せる）
	for k = 0, glass.StreakCount - 1 do
		local a = (k + 0.37) / glass.StreakCount * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local width = glass.StreakWidths[k % #glass.StreakWidths + 1]
		local h = waterHeight * (0.55 + 0.4 * ((k * 7) % 5) / 4)
		local y = waterBottom + waterHeight / 2 + ((k * 13) % 7 - 3) * waterHeight * 0.05
		local pos = Vector3.new(CENTER.X, y, CENTER.Z) + dir * (glassR + 0.1)
		visual({
			Name = "GlassStreak",
			Size = Vector3.new(width, h, 0.2),
			CFrame = CFrame.lookAt(pos, pos + dir),
			Color = Color3.new(1, 1, 1),
			Material = Enum.Material.Neon,
			Transparency = glass.StreakTransparency,
			CastShadow = false,
			Parent = folder,
		})
	end

	-- 当たり判定（透明）。地上のプレイヤーが水槽に入り込まないように
	part({
		Name = "TankCollider",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, (TANK.Radius + TANK.Glass.Thickness + 1) * 2, (TANK.Radius + TANK.Glass.Thickness + 1) * 2),
		CFrame = cylinderCFrame(Vector3.new(CENTER.X, midY, CENTER.Z)),
		Transparency = 1,
		CanQuery = false,
		Parent = folder,
	})

	-- 水槽の真上に入れないようにする見えない壁（水面からデッキの手すりより高くまで）
	local blockerHeight = Config.TopBlockerHeight
	part({
		Name = "TopBlocker",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(blockerHeight, Config.Deck.InnerRadius * 2, Config.Deck.InnerRadius * 2),
		CFrame = cylinderCFrame(Vector3.new(CENTER.X, topY + blockerHeight / 2, CENTER.Z)),
		Transparency = 1,
		CanQuery = false,
		Parent = folder,
	})

	-- ネオンの縁（上・下・途中）
	for _, frac in { 0, 0.25, 0.5, 0.75, 1 } do
		ring(folder, TANK.Radius + TANK.Glass.Thickness + 0.4, floorY + height * frac, 0.6, if frac == 0 or frac == 1 then 1.2 else 0.5, 64, {
			Color = Color3.fromRGB(120, 230, 255),
			Material = Enum.Material.Neon,
		})
	end

	-- 気泡（底から立ちのぼる）
	local side = TANK.Radius * 1.35
	local emitterPart = visual({
		Name = "Bubbles",
		Size = Vector3.new(side, 1, side),
		CFrame = CFrame.new(CENTER.X, floorY + 1, CENTER.Z),
		Transparency = 1,
		Parent = folder,
	})
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.EmissionDirection = Enum.NormalId.Top
	bubbles.Rate = TANK.BubbleRate
	bubbles.Speed = NumberRange.new(18, 32)
	bubbles.Lifetime = NumberRange.new(height / 32, height / 22)
	bubbles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(1, 1.4),
	})
	bubbles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.85, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	bubbles.LightEmission = 0.6
	bubbles.Color = ColorSequence.new(Color3.fromRGB(200, 245, 255))
	bubbles.Shape = Enum.ParticleEmitterShape.Box
	bubbles.Parent = emitterPart

	-- 水槽の中の明かり
	for i, frac in { 0.1, 0.4, 0.7, 0.95 } do
		local holder = visual({
			Name = "TankLight" .. i,
			Size = Vector3.new(1, 1, 1),
			CFrame = CFrame.new(CENTER.X, floorY + height * frac, CENTER.Z),
			Transparency = 1,
			Parent = folder,
		})
		local light = Instance.new("PointLight")
		light.Range = TANK.LightRange
		light.Brightness = TANK.LightBrightness
		light.Color = TANK.LightColor
		light.Parent = holder
	end

	return water
end

local function buildDeck(folder: Folder): (BasePart, CFrame)
	local topY = TankSim.topY()
	local inner, outer = DECK.InnerRadius, DECK.OuterRadius
	local mid = (inner + outer) / 2

	-- 足場（短い板を一周並べる）
	ring(folder, mid, topY - DECK.Thickness / 2, outer - inner, DECK.Thickness, DECK.Segments, {
		Color = DECK.Color,
		Material = Enum.Material.SmoothPlastic,
	}, true)
	-- 足場のふちのネオン
	ring(folder, outer - 0.6, topY + 0.05, 0.8, 0.1, DECK.Segments, {
		Color = Color3.fromRGB(0, 220, 255),
		Material = Enum.Material.Neon,
	})

	-- 手すり: 見た目のガラス + 上のネオン + 透明な当たり判定
	for _, r in { inner + 0.5, outer - 0.3 } do
		local h = DECK.RailHeight
		ring(folder, r, topY + h / 2, 0.4, h, DECK.Segments, {
			Color = Color3.fromRGB(170, 230, 255),
			Transparency = 0.85,
			Material = Enum.Material.Glass,
			CastShadow = false,
		})
		ring(folder, r, topY + h, 0.6, 0.4, DECK.Segments, {
			Color = Color3.fromRGB(120, 230, 255),
			Material = Enum.Material.Neon,
		})
		ring(folder, r, topY + h / 2, 1, h, DECK.Segments, {
			Transparency = 1,
			CanQuery = false,
		}, true)
	end

	-- デッキの照明
	for k = 0, 7 do
		local a = k / 8 * math.pi * 2
		local holder = visual({
			Size = Vector3.new(1, 1, 1),
			CFrame = CFrame.new(CENTER.X + math.cos(a) * mid, topY + 8, CENTER.Z + math.sin(a) * mid),
			Transparency = 1,
			Parent = folder,
		})
		local light = Instance.new("PointLight")
		light.Range = 30
		light.Brightness = 1
		light.Color = Color3.fromRGB(150, 220, 255)
		light.Parent = holder
	end

	-- 地上へ戻るパッド
	local downA = math.rad(DECK.DownPadAngle)
	local downPos = Vector3.new(CENTER.X + math.cos(downA) * mid, topY + 0.1, CENTER.Z + math.sin(downA) * mid)
	local downPad = pad(folder, "DownPad", CFrame.new(downPos), "DOWN TO FLOOR", Color3.fromRGB(255, 120, 200))

	-- エレベーターで着く位置（水槽の中心を向く）
	local arriveA = math.rad(DECK.ArriveAngle)
	local arrivePos = Vector3.new(CENTER.X + math.cos(arriveA) * mid, topY + 4, CENTER.Z + math.sin(arriveA) * mid)
	local arrive = CFrame.lookAt(arrivePos, Vector3.new(CENTER.X, arrivePos.Y, CENTER.Z))
	return downPad, arrive
end

-- 幻想的な水族館の飾り: 光る玉（クラゲ）・床の光る輪・漂う光の粒・台座からの明かり
local function buildDecor(folder: Folder)
	local cfg = Config.Decor
	local rng = Random.new(2024) -- 毎回同じ配置にする

	for i = 1, cfg.OrbCount do
		local a = (i - 1) / cfg.OrbCount * math.pi * 2 + rng:NextNumber() * 0.3
		local r = cfg.OrbRadiusMin + (cfg.OrbRadiusMax - cfg.OrbRadiusMin) * rng:NextNumber()
		local h = cfg.OrbHeightMin + (cfg.OrbHeightMax - cfg.OrbHeightMin) * rng:NextNumber()
		local size = cfg.OrbSizeMin + (cfg.OrbSizeMax - cfg.OrbSizeMin) * rng:NextNumber()
		local color = cfg.OrbColors[(i - 1) % #cfg.OrbColors + 1]
		local orb = visual({
			Name = "GlowOrb",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * size,
			CFrame = CFrame.new(CENTER.X + math.cos(a) * r, h, CENTER.Z + math.sin(a) * r),
			Color = color,
			Material = Enum.Material.Neon,
			Transparency = 0.25,
			Parent = folder,
		})
		local light = Instance.new("PointLight")
		light.Range = cfg.OrbLightRange
		light.Brightness = cfg.OrbLightBrightness
		light.Color = color
		light.Parent = orb
		-- クラゲの足のように、下へ光の粒がこぼれる
		local drip = Instance.new("ParticleEmitter")
		drip.EmissionDirection = Enum.NormalId.Bottom
		drip.Rate = 6
		drip.Speed = NumberRange.new(1, 2.5)
		drip.Lifetime = NumberRange.new(2, 3.5)
		drip.SpreadAngle = Vector2.new(15, 15)
		drip.LightEmission = 1
		drip.Size = NumberSequence.new(size * 0.12, 0)
		drip.Transparency = NumberSequence.new(0.2, 1)
		drip.Color = ColorSequence.new(color)
		drip.Parent = orb
	end

	for _, r in cfg.FloorRings do
		ring(folder, r, 0.05, 0.8, 0.1, math.max(48, math.floor(r * 0.8)), {
			Color = cfg.FloorRingColor,
			Material = Enum.Material.Neon,
			Transparency = 0.3,
		})
	end

	local area = cfg.PlanktonArea
	local plankton = visual({
		Name = "Plankton",
		Size = area,
		CFrame = CFrame.new(CENTER.X, cfg.PlanktonHeight, CENTER.Z),
		Transparency = 1,
		Parent = folder,
	})
	local specks = Instance.new("ParticleEmitter")
	specks.Shape = Enum.ParticleEmitterShape.Box
	specks.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	specks.Rate = cfg.PlanktonRate
	specks.Speed = NumberRange.new(0.3, 1)
	specks.SpreadAngle = Vector2.new(180, 180)
	specks.Lifetime = NumberRange.new(8, 14)
	specks.LightEmission = 1
	specks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	specks.Color = ColorSequence.new(cfg.PlanktonColor)
	specks.Parent = plankton

	for k = 1, cfg.BaseLightCount do
		local a = (k - 0.5) / cfg.BaseLightCount * math.pi * 2
		local holder = visual({
			Name = "BaseLight",
			Size = Vector3.new(2, 1, 2),
			CFrame = CFrame.new(
				CENTER.X + math.cos(a) * (TANK.PedestalRadius + 3),
				0.5,
				CENTER.Z + math.sin(a) * (TANK.PedestalRadius + 3)
			),
			Color = cfg.BaseLightColor,
			Material = Enum.Material.Neon,
			Parent = folder,
		})
		local light = Instance.new("PointLight")
		light.Range = cfg.BaseLightRange
		light.Brightness = cfg.BaseLightBrightness
		light.Color = cfg.BaseLightColor
		light.Parent = holder
	end
end

local function buildShop(folder: Folder)
	local pos = Config.Lobby.ShopBooth
	local spawnPos = Config.Lobby.Spawn
	local facing = CFrame.lookAt(pos, Vector3.new(spawnPos.X, pos.Y, spawnPos.Z))
	local counter = part({
		Name = "ShopCounter",
		Size = Vector3.new(16, 4, 4),
		CFrame = facing * CFrame.new(0, 2, 0),
		Color = Color3.fromRGB(40, 30, 80),
		Parent = folder,
	})
	visual({
		Size = Vector3.new(16.4, 0.5, 4.4),
		CFrame = facing * CFrame.new(0, 4.2, 0),
		Color = Color3.fromRGB(255, 200, 60),
		Material = Enum.Material.Neon,
		Parent = folder,
	})
	for _, side in { -1, 1 } do
		part({
			Size = Vector3.new(1, 14, 1),
			CFrame = facing * CFrame.new(side * 7.5, 7, 3),
			Color = Color3.fromRGB(255, 120, 200),
			Material = Enum.Material.Neon,
			Parent = folder,
		})
	end
	local roof = part({
		Name = "ShopRoof",
		Size = Vector3.new(20, 1, 10),
		CFrame = facing * CFrame.new(0, 14.5, 1.5),
		Color = Color3.fromRGB(60, 40, 120),
		Parent = folder,
	})
	billboard(roof, "PRIZE EXCHANGE", Color3.fromRGB(255, 220, 90), 4)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "Open Shop"
	prompt.ObjectText = "Prize Exchange"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter
end

function WorldBuilder.build(): World
	local folder = Instance.new("Folder")
	folder.Name = "AquaWorld"

	local water = buildTank(folder)
	local downPad, arrive = buildDeck(folder)

	local upPad = pad(
		folder,
		"UpPad",
		CFrame.new(Config.Lobby.UpPad + Vector3.new(0, Config.Lobby.PadSize.Y / 2, 0)),
		"UP TO DECK",
		Color3.fromRGB(0, 230, 255)
	)

	local spawnPos = Config.Lobby.Spawn
	local _, jackpotBody =
		board(folder, "JackpotBoard", Config.Lobby.JackpotBoard, spawnPos, "JACKPOT", Color3.fromRGB(255, 210, 60))
	local jackpotLabel = Instance.new("TextLabel")
	jackpotLabel.Name = "Count"
	jackpotLabel.Size = UDim2.fromScale(1, 0.75)
	jackpotLabel.BackgroundTransparency = 1
	jackpotLabel.Font = Enum.Font.FredokaOne
	jackpotLabel.TextScaled = true
	jackpotLabel.TextColor3 = Color3.fromRGB(255, 240, 150)
	jackpotLabel.TextStrokeTransparency = 0
	jackpotLabel.Text = "0"
	jackpotLabel.Parent = jackpotBody
	local sub = Instance.new("TextLabel")
	sub.Position = UDim2.fromScale(0, 0.75)
	sub.Size = UDim2.fromScale(1, 0.22)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.FredokaOne
	sub.TextScaled = true
	sub.TextColor3 = Color3.fromRGB(200, 230, 255)
	sub.Text = "coins at the bottom - land on the CENTER plate to take them ALL!"
	sub.Parent = jackpotBody

	local _, contributorBody = board(
		folder,
		"ContributorBoard",
		Config.Lobby.ContributorBoard,
		spawnPos,
		"AQUARIUM HALL OF FAME",
		Color3.fromRGB(0, 230, 200)
	)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = contributorBody

	-- 最近の当たり / いちばん大きく当てた人（中身は Leaderboards が書く）
	local function listBoard(name: string, pos: Vector3, title: string, color: Color3): Frame
		local _, body = board(folder, name, pos, spawnPos, title, color)
		local list = Instance.new("UIListLayout")
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Parent = body
		return body
	end
	local recentBody = listBoard("RecentBoard", Config.Lobby.RecentBoard, "RECENT JACKPOTS", Color3.fromRGB(255, 150, 220))
	local bestBody = listBoard("BestBoard", Config.Lobby.BestBoard, "BIGGEST WINS", Color3.fromRGB(255, 210, 60))

	buildShop(folder)
	buildDecor(folder)

	local pileFolder = Instance.new("Folder")
	pileFolder.Name = "CoinPile"
	pileFolder.Parent = folder

	folder.Parent = workspace

	return {
		folder = folder,
		water = water,
		pileFolder = pileFolder,
		upPad = upPad,
		downPad = downPad,
		deckArrive = arrive,
		jackpotLabel = jackpotLabel,
		contributorList = contributorBody,
		recentList = recentBody,
		bestList = bestBody,
	}
end

return WorldBuilder
