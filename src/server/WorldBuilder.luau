--[[
	WorldBuilder: フィールドをすべてスクリプトで生成する（外部アセットなし）。
	  - 3 つの超巨大円柱水槽（Config.Tanks）: 水・水面・ガラス・ネオンの縁・明かり・気泡・海底の飾り
	  - 水槽ごとに: 投下デッキ（足場 + 手すり）、らせん階段、地上のワープパッド / デッキの戻りパッド、名前の看板
	  - 広場: JACKPOT 一覧・歴代アクアリウム貢献者・最近のジャックポット・いちばん大きく当てた人のボード、景品交換所、飾り
	水槽ごとのパーツは workspace.AquaWorld.Tank1 / Tank2 / Tank3 フォルダに入れる（クライアントもこの名前で探す）。

	■ 手すりや水槽の壁について
	  見た目のガラスは CanCollide / CanQuery をオフにして、当たり判定は完全に透明な別パーツにしている。
	  （半透明のパーツに当たり判定があると、カメラがそこで止まってキャラに寄ってしまうため）
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local TankSim = require(ReplicatedStorage.Shared.TankSim)
local SeabedBuilder = require(script.Parent.SeabedBuilder)

local WorldBuilder = {}

export type TankWorld = {
	folder: Folder,
	water: BasePart,
	pileFolder: Folder,
	upPad: BasePart,
	downPad: BasePart,
	deckArrive: CFrame, -- ワープパッドでデッキに着く位置
	floorArrive: CFrame, -- デッキの戻りパッドで地上に着く位置（観覧位置）
	signLabel: TextLabel, -- 水槽の前の看板の JACKPOT 表示
}

export type World = {
	folder: Folder,
	tanks: { TankWorld },
	jackpotLabels: { TextLabel }, -- 広場の JACKPOT 一覧ボードの行（水槽ごと）
	contributorList: Frame,
	recentList: Frame,
	bestList: Frame,
}

local TANK = Config.Tank
local DECK = Config.Deck
local STAIRS = Config.Stairs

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

local function angleDiff(a: number, b: number): number
	local d = (a - b) % (math.pi * 2)
	if d > math.pi then
		d -= math.pi * 2
	end
	return d
end

-- 水平な輪を、短い箱を並べて作る。skip(角度) が true の場所には置かない
local function ring(
	parent: Instance,
	center: Vector3,
	radius: number,
	y: number,
	width: number,
	height: number,
	segments: number,
	props: { [string]: any },
	solid: boolean?,
	skip: ((number) -> boolean)?
)
	local seg = 2 * math.pi * radius / segments + 0.4
	for k = 0, segments - 1 do
		local a = (k + 0.5) / segments * math.pi * 2
		if skip and skip(a) then
			continue
		end
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local pos = Vector3.new(center.X, y, center.Z) + dir * radius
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

local function textLabel(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextStrokeTransparency = 0
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

local function billboard(adornee: BasePart, text: string, color: Color3, offsetY: number)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(260, 60)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 250
	gui.LightInfluence = 0
	textLabel(gui, { Size = UDim2.fromScale(1, 1), Text = text, TextColor3 = color })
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

-- 看板（SurfaceGui）を作る。前面は target の方向を向く。戻り値: 看板, 中身を入れる Frame
local function board(
	parent: Instance,
	name: string,
	pos: Vector3,
	target: Vector3,
	title: string,
	color: Color3,
	size: Vector2?
): (Part, Frame)
	local s = size or Config.Lobby.BoardSize
	local center = pos + Vector3.new(0, s.Y / 2 + 3, 0)
	local p = part({
		Name = name,
		Size = Vector3.new(s.X, s.Y, 1.5),
		CFrame = CFrame.lookAt(center, Vector3.new(target.X, center.Y, target.Z)),
		Color = Color3.fromRGB(10, 18, 34),
		Parent = parent,
	})
	-- 枠のネオン
	for _, side in { -1, 1 } do
		visual({
			Size = Vector3.new(0.8, s.Y + 1, 1.8),
			CFrame = p.CFrame * CFrame.new(side * s.X / 2, 0, 0),
			Color = color,
			Material = Enum.Material.Neon,
			Parent = parent,
		})
		visual({
			Size = Vector3.new(s.X + 1, 0.8, 1.8),
			CFrame = p.CFrame * CFrame.new(0, side * s.Y / 2, 0),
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

	textLabel(gui, {
		Size = UDim2.fromScale(1, 0.22),
		Text = title,
		TextColor3 = color,
		TextStrokeTransparency = 0.3,
	})

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromScale(0.04, 0.24)
	body.Size = UDim2.fromScale(0.92, 0.72)
	body.BackgroundTransparency = 1
	body.Parent = gui
	return p, body
end

-- ===== 水槽 =====

local function buildTank(folder: Folder, k: number): BasePart
	local def = TankSim.def(k)
	local center = def.Center
	local radius = def.Radius
	local floorY = TankSim.floorY(k)
	local topY = TankSim.topY(k)
	local height = def.Height
	local midY = (floorY + topY) / 2
	local gap = Config.SurfaceGap
	local pedestalR = radius + TANK.PedestalExtra

	-- 台座（上の面は砂の面より少し下げて、同じ高さに 2 つの面が重ならないようにする）
	local pedestalTop = floorY - gap * 3
	part({
		Name = "Pedestal",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(pedestalTop - center.Y, pedestalR * 2, pedestalR * 2),
		CFrame = cylinderCFrame(Vector3.new(center.X, (center.Y + pedestalTop) / 2, center.Z)),
		Color = Color3.fromRGB(25, 35, 60),
		Parent = folder,
	})
	ring(folder, center, pedestalR, center.Y + floorY - 0.2, 1, 0.6, 64, {
		Color = def.FrameColor,
		Material = Enum.Material.Neon,
	})

	-- 水槽の底（砂）
	visual({
		Name = "TankFloor",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, radius * 2, radius * 2),
		CFrame = cylinderCFrame(Vector3.new(center.X, floorY - 0.3, center.Z)),
		Color = def.FloorColor,
		Material = Enum.Material.Sand,
		Parent = folder,
	})

	-- 水（見た目だけ）。底は砂の面より少し上から始める（同じ高さだとちらつくため）
	local waterBottom = floorY + gap
	local waterHeight = topY - waterBottom
	local water = visual({
		Name = "Water",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(waterHeight, radius * 2, radius * 2),
		CFrame = cylinderCFrame(Vector3.new(center.X, waterBottom + waterHeight / 2, center.Z)),
		Color = def.WaterColor,
		Transparency = def.WaterTransparency,
		Material = Enum.Material.SmoothPlastic,
		CastShadow = false,
		Parent = folder,
	})

	-- 水面（水の上端のすぐ下に張る薄い板。クライアントが上下にゆらし、波紋ときらめきを足す）
	local surf = TANK.Surface
	visual({
		Name = "WaterSurface",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, radius * 2 - 0.4, radius * 2 - 0.4),
		CFrame = cylinderCFrame(Vector3.new(center.X, topY - surf.Depth, center.Z)),
		Color = def.SurfaceColor,
		Transparency = surf.Transparency,
		Reflectance = surf.Reflectance,
		Material = Enum.Material.Glass,
		CastShadow = false,
		Parent = folder,
	})

	-- ガラスの筒（水の外側）
	local glass = TANK.Glass
	local glassR = radius + glass.Thickness
	visual({
		Name = "Glass",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(waterHeight, glassR * 2, glassR * 2),
		CFrame = cylinderCFrame(Vector3.new(center.X, waterBottom + waterHeight / 2, center.Z)),
		Color = glass.Color,
		Transparency = glass.Transparency,
		Reflectance = glass.Reflectance,
		Material = Enum.Material.Glass,
		CastShadow = false,
		Parent = folder,
	})
	-- 縦の枠
	for i = 0, glass.FrameCount - 1 do
		local a = i / glass.FrameCount * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local pos = Vector3.new(center.X, waterBottom + waterHeight / 2, center.Z) + dir * (glassR + 0.2)
		visual({
			Name = "GlassFrame",
			Size = Vector3.new(glass.FrameWidth, waterHeight, 0.5),
			CFrame = CFrame.lookAt(pos, pos + dir),
			Color = def.FrameColor,
			Material = Enum.Material.Neon,
			Transparency = 0.35,
			Parent = folder,
		})
	end
	-- 光の映り込みの筋（白い半透明の細い帯。太さと長さを変えてガラスらしく見せる）
	for i = 0, glass.StreakCount - 1 do
		local a = (i + 0.37) / glass.StreakCount * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local width = glass.StreakWidths[i % #glass.StreakWidths + 1]
		local h = waterHeight * (0.55 + 0.4 * ((i * 7) % 5) / 4)
		local y = waterBottom + waterHeight / 2 + ((i * 13) % 7 - 3) * waterHeight * 0.05
		local pos = Vector3.new(center.X, y, center.Z) + dir * (glassR + 0.1)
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
	local colliderR = radius + glass.Thickness + 1
	part({
		Name = "TankCollider",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, colliderR * 2, colliderR * 2),
		CFrame = cylinderCFrame(Vector3.new(center.X, midY, center.Z)),
		Transparency = 1,
		CanQuery = false,
		Parent = folder,
	})

	-- 水槽の真上に入れないようにする見えない壁（水面からデッキの手すりより高くまで）
	local blockerHeight = Config.TopBlockerHeight
	local deckInner = TankSim.deckRadii(k)
	part({
		Name = "TopBlocker",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(blockerHeight, deckInner * 2, deckInner * 2),
		CFrame = cylinderCFrame(Vector3.new(center.X, topY + blockerHeight / 2, center.Z)),
		Transparency = 1,
		CanQuery = false,
		Parent = folder,
	})

	-- ネオンの縁（上・下・途中）
	for _, frac in { 0, 0.25, 0.5, 0.75, 1 } do
		ring(folder, center, glassR + 0.4, floorY + height * frac, 0.6, if frac == 0 or frac == 1 then 1.2 else 0.5, 64, {
			Color = def.FrameColor,
			Material = Enum.Material.Neon,
		})
	end

	-- 気泡（底から立ちのぼる）
	local side = radius * 1.35
	local emitterPart = visual({
		Name = "Bubbles",
		Size = Vector3.new(side, 1, side),
		CFrame = CFrame.new(center.X, floorY + 1, center.Z),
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
			CFrame = CFrame.new(center.X, floorY + height * frac, center.Z),
			Transparency = 1,
			Parent = folder,
		})
		local light = Instance.new("PointLight")
		light.Range = TANK.LightRange
		light.Brightness = TANK.LightBrightness
		light.Color = def.LightColor
		light.Parent = holder
	end

	-- 台座のまわりから水槽を照らす明かり
	local decor = Config.Decor
	for i = 1, decor.BaseLightCount do
		local a = (i - 0.5) / decor.BaseLightCount * math.pi * 2
		local holder = visual({
			Name = "BaseLight",
			Size = Vector3.new(2, 1, 2),
			CFrame = CFrame.new(center.X + math.cos(a) * (pedestalR + 1.5), 0.5, center.Z + math.sin(a) * (pedestalR + 1.5)),
			Color = def.FrameColor,
			Material = Enum.Material.Neon,
			Parent = folder,
		})
		local light = Instance.new("PointLight")
		light.Range = decor.BaseLightRange
		light.Brightness = decor.BaseLightBrightness
		light.Color = def.FrameColor
		light.Parent = holder
	end

	return water
end

-- ===== デッキ =====

local function buildDeck(folder: Folder, k: number): (BasePart, CFrame)
	local def = TankSim.def(k)
	local center = def.Center
	local topY = TankSim.topY(k)
	local inner, outer = TankSim.deckRadii(k)
	local mid = (inner + outer) / 2
	local segments = math.max(DECK.Segments, math.floor(outer * 0.8))
	local facing = math.rad(def.FacingAngle)
	local opening = math.rad(STAIRS.TopOpening)

	-- 足場（短い板を一周並べる）
	ring(folder, center, mid, topY - DECK.Thickness / 2, outer - inner, DECK.Thickness, segments, {
		Color = DECK.Color,
		Material = Enum.Material.SmoothPlastic,
	}, true)
	-- 足場のふちのネオン
	ring(folder, center, outer - 0.6, topY + 0.05, 0.8, 0.1, segments, {
		Color = def.FrameColor,
		Material = Enum.Material.Neon,
	})

	-- らせん階段が着く場所（外側の手すりを開けておく）
	local function stairOpening(a: number): boolean
		local d = angleDiff(a, facing)
		return d > -opening and d < math.rad(3)
	end

	-- 手すり: 見た目のガラス + 上のネオン + 透明な当たり判定
	for _, info in { { r = inner + 0.5, skip = nil }, { r = outer - 0.3, skip = stairOpening } } do
		local h = DECK.RailHeight
		ring(folder, center, info.r, topY + h / 2, 0.4, h, segments, {
			Color = Color3.fromRGB(170, 230, 255),
			Transparency = 0.85,
			Material = Enum.Material.Glass,
			CastShadow = false,
		}, false, info.skip)
		ring(folder, center, info.r, topY + h, 0.6, 0.4, segments, {
			Color = def.FrameColor,
			Material = Enum.Material.Neon,
		}, false, info.skip)
		ring(folder, center, info.r, topY + h / 2, 1, h, segments, {
			Transparency = 1,
			CanQuery = false,
		}, true, info.skip)
	end

	-- デッキの照明
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		local holder = visual({
			Size = Vector3.new(1, 1, 1),
			CFrame = CFrame.new(center.X + math.cos(a) * mid, topY + 8, center.Z + math.sin(a) * mid),
			Transparency = 1,
			Parent = folder,
		})
		local light = Instance.new("PointLight")
		light.Range = 30
		light.Brightness = 1
		light.Color = def.LightColor
		light.Parent = holder
	end

	-- 地上へ戻るパッド（到着位置の反対側）
	local downA = facing + math.pi
	local downPos = Vector3.new(center.X + math.cos(downA) * mid, topY + 0.1, center.Z + math.sin(downA) * mid)
	local downPad = pad(folder, "DownPad", CFrame.new(downPos), "DOWN TO FLOOR", Color3.fromRGB(255, 120, 200))

	-- ワープパッドで着く位置（水槽の中心を向く）
	local arriveA = facing + math.rad(12)
	local arrivePos = Vector3.new(center.X + math.cos(arriveA) * mid, topY + 4, center.Z + math.sin(arriveA) * mid)
	local arrive = CFrame.lookAt(arrivePos, Vector3.new(center.X, arrivePos.Y, center.Z))
	return downPad, arrive
end

-- ===== らせん階段 =====
-- 地上（入口は FacingAngle の方角）から水槽のまわりを StairTurns 回巻いて、デッキの外側（同じ方角）に着く

local function buildStairs(folder: Folder, k: number)
	local def = TankSim.def(k)
	local center = def.Center
	local topY = TankSim.topY(k)
	local inner, outer = TankSim.stairRadii(k)
	local mid = (inner + outer) / 2
	local width = outer - inner
	local turns = def.StairTurns
	local count = turns * STAIRS.SegmentsPerTurn
	local startA = math.rad(def.FacingAngle)
	local total = turns * math.pi * 2
	local opening = math.rad(STAIRS.TopOpening)

	local stairs = Instance.new("Folder")
	stairs.Name = "Stairs"
	stairs.Parent = folder

	local function pointAt(i: number): Vector3
		local a = startA + total * i / count
		return Vector3.new(center.X + math.cos(a) * mid, center.Y + (topY - center.Y) * i / count, center.Z + math.sin(a) * mid)
	end

	for i = 0, count - 1 do
		local p0, p1 = pointAt(i), pointAt(i + 1)
		local midPoint = (p0 + p1) / 2
		local length = (p1 - p0).Magnitude
		-- -Z が上り方向。上の面が p0→p1 の線にそろうよう、厚みの半分だけ下げる
		local cf = CFrame.lookAt(midPoint, p1) * CFrame.new(0, -STAIRS.Thickness / 2, 0)
		part({
			Name = "Step",
			Size = Vector3.new(width, STAIRS.Thickness, length + 0.6),
			CFrame = cf,
			Color = STAIRS.Color,
			Parent = stairs,
		})

		-- どちらの横が外側か（右方向が水槽の中心から離れる向きなら右が外側）
		local radial = Vector3.new(midPoint.X - center.X, 0, midPoint.Z - center.Z).Unit
		local outerSign = if cf.RightVector:Dot(radial) > 0 then 1 else -1
		local nearTop = (total * (i + 1) / count) > total - opening

		for _, sideSign in { outerSign, -outerSign } do
			local isOuter = sideSign == outerSign
			-- てっぺん近くの内側（デッキ側）は、デッキへ入れるように開けておく
			if not isOuter and nearTop then
				continue
			end
			local railCf = cf * CFrame.new(sideSign * (width / 2 - 0.2), STAIRS.Thickness / 2, 0)
			if isOuter then
				visual({
					Size = Vector3.new(0.3, STAIRS.RailHeight, length + 0.6),
					CFrame = railCf * CFrame.new(0, STAIRS.RailHeight / 2, 0),
					Color = Color3.fromRGB(170, 230, 255),
					Transparency = 0.85,
					Material = Enum.Material.Glass,
					CastShadow = false,
					Parent = stairs,
				})
			end
			visual({
				Size = Vector3.new(0.5, 0.35, length + 0.6),
				CFrame = railCf * CFrame.new(0, if isOuter then STAIRS.RailHeight else 0.2, 0),
				Color = STAIRS.EdgeColor,
				Material = Enum.Material.Neon,
				Parent = stairs,
			})
			part({
				Size = Vector3.new(0.8, STAIRS.ColliderHeight, length + 0.6),
				CFrame = railCf * CFrame.new(0, STAIRS.ColliderHeight / 2, 0),
				Transparency = 1,
				CanQuery = false,
				Parent = stairs,
			})
		end

		-- 支柱
		if i % STAIRS.PillarEvery == 0 and midPoint.Y > 4 then
			local pillarH = midPoint.Y - STAIRS.Thickness
			visual({
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(pillarH, 1.2, 1.2),
				CFrame = cylinderCFrame(Vector3.new(midPoint.X, pillarH / 2, midPoint.Z)),
				Color = Color3.fromRGB(40, 60, 90),
				Parent = stairs,
			})
		end
	end

	-- てっぺんの行き止まり（その先の空中に出ないようにする壁）
	local top = pointAt(count)
	local before = pointAt(count - 1)
	local endCf = CFrame.lookAt(top, top + (top - before).Unit)
	part({
		Name = "StairEnd",
		Size = Vector3.new(width, STAIRS.ColliderHeight, 1),
		CFrame = endCf * CFrame.new(0, STAIRS.ColliderHeight / 2, -0.5),
		Transparency = 1,
		CanQuery = false,
		Parent = stairs,
	})
end

-- ===== 水槽の前の看板（名前・JACKPOT・コスト） =====

local function buildSign(folder: Folder, k: number): TextLabel
	local def = TankSim.def(k)
	local a = math.rad(def.FacingAngle + 28)
	local r = TankSim.viewRadius(k) + 6
	local pos = Vector3.new(def.Center.X + math.cos(a) * r, 0, def.Center.Z + math.sin(a) * r)
	local target = pos + Vector3.new(math.cos(a), 0, math.sin(a)) * 10
	local _, body = board(folder, "TankSign", pos, target, def.name, def.FrameColor, Vector2.new(30, 16))
	local count = textLabel(body, {
		Name = "Jackpot",
		Size = UDim2.fromScale(1, 0.6),
		Text = "JACKPOT 0",
		TextColor3 = Color3.fromRGB(255, 240, 150),
	})
	textLabel(body, {
		Position = UDim2.fromScale(0, 0.62),
		Size = UDim2.fromScale(1, 0.36),
		Text = string.format("Cost x%d  |  side plates +%d", def.CostMult, def.Plates[2].fixed),
		TextColor3 = Color3.fromRGB(200, 230, 255),
	})
	return count
end

-- ===== 広場の飾り: 光る玉（クラゲ）・床の光る輪・漂う光の粒 =====

local function buildDecor(folder: Folder)
	local cfg = Config.Decor
	local rng = Random.new(2024) -- 毎回同じ配置にする
	local origin = Config.Tanks[1].Center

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
			CFrame = CFrame.new(origin.X + math.cos(a) * r, h, origin.Z + math.sin(a) * r),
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
		ring(folder, origin, r, 0.05, 0.8, 0.1, math.max(48, math.floor(r * 0.8)), {
			Color = cfg.FloorRingColor,
			Material = Enum.Material.Neon,
			Transparency = 0.3,
		})
	end

	local plankton = visual({
		Name = "Plankton",
		Size = cfg.PlanktonArea,
		CFrame = CFrame.new(origin.X, cfg.PlanktonHeight, origin.Z),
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

	local tanks: { TankWorld } = {}
	for k = 1, TankSim.count() do
		local def = TankSim.def(k)
		local tankFolder = Instance.new("Folder")
		tankFolder.Name = "Tank" .. k
		tankFolder.Parent = folder

		local water = buildTank(tankFolder, k)
		SeabedBuilder.build(tankFolder, k)
		local downPad, arrive = buildDeck(tankFolder, k)
		buildStairs(tankFolder, k)
		local upPad = pad(
			tankFolder,
			"UpPad",
			CFrame.new(def.UpPad + Vector3.new(0, Config.Lobby.PadSize.Y / 2, 0)),
			"UP TO " .. def.name,
			def.FrameColor
		)
		local signLabel = buildSign(tankFolder, k)

		-- 地上の観覧位置（らせん階段の外側。ワープパッドに触れないよう、正面から 35 度ずらす。水槽の中心を向く）
		local fa = math.rad(def.FacingAngle - 35)
		local vr = TankSim.viewRadius(k)
		local floorPos = Vector3.new(def.Center.X + math.cos(fa) * vr, 4, def.Center.Z + math.sin(fa) * vr)
		local floorArrive = CFrame.lookAt(floorPos, Vector3.new(def.Center.X, floorPos.Y, def.Center.Z))

		local pileFolder = Instance.new("Folder")
		pileFolder.Name = "CoinPile"
		pileFolder.Parent = tankFolder

		tanks[k] = {
			folder = tankFolder,
			water = water,
			pileFolder = pileFolder,
			upPad = upPad,
			downPad = downPad,
			deckArrive = arrive,
			floorArrive = floorArrive,
			signLabel = signLabel,
		}
	end

	local spawnPos = Config.Lobby.Spawn
	-- 3 つの水槽の JACKPOT 一覧
	local _, jackpotBody =
		board(folder, "JackpotBoard", Config.Lobby.JackpotBoard, spawnPos, "JACKPOTS", Color3.fromRGB(255, 210, 60))
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = jackpotBody
	local jackpotLabels = {}
	for k = 1, TankSim.count() do
		local def = TankSim.def(k)
		jackpotLabels[k] = textLabel(jackpotBody, {
			LayoutOrder = k,
			Size = UDim2.fromScale(1, 1 / TankSim.count()),
			Text = def.name .. "  0",
			TextColor3 = def.FrameColor,
		})
	end

	local _, contributorBody = board(
		folder,
		"ContributorBoard",
		Config.Lobby.ContributorBoard,
		spawnPos,
		"AQUARIUM HALL OF FAME",
		Color3.fromRGB(0, 230, 200)
	)
	local contribLayout = Instance.new("UIListLayout")
	contribLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contribLayout.Parent = contributorBody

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

	folder.Parent = workspace

	return {
		folder = folder,
		tanks = tanks,
		jackpotLabels = jackpotLabels,
		contributorList = contributorBody,
		recentList = recentBody,
		bestList = bestBody,
	}
end

return WorldBuilder
