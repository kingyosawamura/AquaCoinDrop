--[[
	SeabedBuilder: 水槽の底の飾り（すべてパーツで作る。見た目だけで、当たり判定には関わらない）。
	水槽のテーマ（Config.Tanks の Theme）ごとに中身が変わる。
	  reef（CORAL REEF）: 横倒しに沈んだ海賊船・ふたの開いた宝箱・岩・樽・海藻
	  deep（DEEP SEA）: 暗い岩・光るサンゴ・チューブワーム
	  royal（ROYAL PALACE）: 崩れた大理石の柱・王冠・宝箱の山
	どのテーマでも、気泡の出る口（BubbleVent）を置く（クライアントがときどきポコポコと気泡を出す）。
	海藻（Seaweed）はクライアントでゆらゆら揺らす。
	中央の皿とまわりの皿の通り道には置かない。
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local TankSim = require(ReplicatedStorage.Shared.TankSim)

local SeabedBuilder = {}

local SEA = Config.Seabed
-- いま飾っている水槽（build のたびに入れ替える）
local tankK = 1
local CENTER = Vector3.zero
local TANK_R = 45
local CLEAR = 20 -- 中心からこの距離以内には置かない

local function visual(parent: Instance, props: { [string]: any }): BasePart
	local className = props.ClassName or "Part"
	local p = Instance.new(className) :: BasePart
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		if k ~= "ClassName" then
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end

-- 気泡の出る口（中身は TankView がときどき Emit する）
local function vent(parent: Instance, pos: Vector3)
	local v = visual(parent, { Name = "BubbleVent", Size = Vector3.one, CFrame = CFrame.new(pos), Transparency = 1 })
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.EmissionDirection = Enum.NormalId.Top
	e.Speed = NumberRange.new(10, 18)
	e.SpreadAngle = Vector2.new(12, 12)
	e.Lifetime = NumberRange.new(4, 7)
	e.Acceleration = Vector3.new(0, 4, 0)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 1.1),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.9, 0.4),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.LightEmission = 0.6
	e.Color = ColorSequence.new(Color3.fromRGB(210, 250, 255))
	e.Parent = v
end

local function floorPoint(angleDeg: number, radius: number, lift: number?): Vector3
	local a = math.rad(angleDeg)
	return Vector3.new(CENTER.X + math.cos(a) * radius, TankSim.floorY(tankK) + (lift or 0), CENTER.Z + math.sin(a) * radius)
end

-- ===== 沈没船 =====
local function buildShip(parent: Instance)
	local cfg = SEA.Ship
	local pos = floorPoint(cfg.Angle, cfg.Radius, -cfg.Sink)
	local a = math.rad(cfg.Angle)
	-- 船の長さの向きを水槽の壁に沿わせ、横に傾けて砂に埋まった感じにする
	local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
	local base = CFrame.lookAt(pos, pos + tangent) * CFrame.Angles(0, 0, math.rad(cfg.Tilt))
	local len = cfg.Length
	local wood, dark = SEA.WoodColor, SEA.WoodDark

	-- 船底と両側の板（Z が船の長さの向き）
	visual(parent, { Size = Vector3.new(3, 1.5, len), CFrame = base * CFrame.new(0, 0.75, 0), Color = dark, Material = Enum.Material.Wood })
	for _, side in { -1, 1 } do
		visual(parent, {
			Size = Vector3.new(0.8, 4.5, len),
			CFrame = base * CFrame.new(side * 2.6, 2.6, 0) * CFrame.Angles(0, 0, math.rad(-side * 14)),
			Color = wood,
			Material = Enum.Material.Wood,
		})
		-- 大砲
		for k = -1, 1 do
			visual(parent, {
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(2.2, 0.8, 0.8),
				CFrame = base * CFrame.new(side * 3.4, 3, k * len * 0.25),
				Color = Color3.fromRGB(35, 35, 40),
				Material = Enum.Material.Metal,
			})
		end
	end
	-- 甲板
	visual(parent, { Size = Vector3.new(5, 0.5, len * 0.85), CFrame = base * CFrame.new(0, 4.2, -len * 0.05), Color = wood, Material = Enum.Material.Wood })
	-- へさき（くさび形）
	visual(parent, {
		ClassName = "WedgePart",
		Size = Vector3.new(5.2, 5, 6),
		CFrame = base * CFrame.new(0, 2.6, -len / 2 - 3) * CFrame.Angles(0, math.rad(180), 0),
		Color = wood,
		Material = Enum.Material.Wood,
	})
	-- 船尾の部屋と窓の明かり
	visual(parent, { Size = Vector3.new(5.4, 6, 5), CFrame = base * CFrame.new(0, 5.5, len / 2 - 2.5), Color = dark, Material = Enum.Material.Wood })
	for _, x in { -1.4, 1.4 } do
		local win = visual(parent, {
			Size = Vector3.new(1, 1.2, 0.2),
			CFrame = base * CFrame.new(x, 6, len / 2 + 0.05),
			Color = Color3.fromRGB(255, 200, 90),
			Material = Enum.Material.Neon,
		})
		local light = Instance.new("PointLight")
		light.Range = 14
		light.Brightness = 1.5
		light.Color = Color3.fromRGB(255, 190, 90)
		light.Parent = win
	end
	-- 折れたマストと破れた帆
	local mastBase = base * CFrame.new(0, 4.4, -len * 0.1)
	visual(parent, {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(cfg.MastHeight, 1, 1),
		CFrame = mastBase * CFrame.Angles(0, 0, math.rad(90)) * CFrame.new(cfg.MastHeight / 2, 0, 0),
		Color = dark,
		Material = Enum.Material.Wood,
	})
	visual(parent, {
		Size = Vector3.new(7, 0.6, 0.6),
		CFrame = mastBase * CFrame.new(0, cfg.MastHeight * 0.7, 0),
		Color = dark,
		Material = Enum.Material.Wood,
	})
	visual(parent, {
		Size = Vector3.new(6, 5, 0.15),
		CFrame = mastBase * CFrame.new(0.5, cfg.MastHeight * 0.7 - 2.8, 0.3) * CFrame.Angles(0, 0, math.rad(8)),
		Color = Color3.fromRGB(225, 215, 190),
		Transparency = 0.25,
		Material = Enum.Material.Fabric,
	})
	-- 折れて砂に刺さったマストの先
	visual(parent, {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(8, 0.9, 0.9),
		CFrame = base * CFrame.new(-6, 1.5, len * 0.15) * CFrame.Angles(0, math.rad(30), math.rad(20)),
		Color = dark,
		Material = Enum.Material.Wood,
	})
	-- 船の穴からこぼれた金貨
	for k = 1, 8 do
		visual(parent, {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, 2.4, 2.4),
			CFrame = base * CFrame.new(-4 - (k % 3), 0.3 + (k % 2) * 0.2, -len * 0.2 + k * 1.3) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Config.Coin.Color,
			Material = Enum.Material.Neon,
		})
	end
	vent(parent, (base * CFrame.new(0, 3, 0)).Position)
	vent(parent, (base * CFrame.new(0, 6, len / 2 - 2)).Position)
end

-- ===== 宝箱（ふたが開いて金色に光る） =====
local function buildChest(parent: Instance, angleDeg: number, radius: number, yaw: number)
	local pos = floorPoint(angleDeg, radius, -0.3)
	local base = CFrame.new(pos) * CFrame.Angles(0, math.rad(yaw), math.rad(6))
	visual(parent, { Size = Vector3.new(5, 3, 3.4), CFrame = base * CFrame.new(0, 1.5, 0), Color = SEA.WoodColor, Material = Enum.Material.Wood })
	visual(parent, { Size = Vector3.new(5.3, 0.35, 3.6), CFrame = base * CFrame.new(0, 2.2, 0), Color = Color3.fromRGB(200, 160, 60), Material = Enum.Material.Metal })
	visual(parent, {
		Size = Vector3.new(5.2, 0.8, 3.6),
		CFrame = base * CFrame.new(0, 3.9, 1.6) * CFrame.Angles(math.rad(-60), 0, 0),
		Color = SEA.WoodDark,
		Material = Enum.Material.Wood,
	})
	local glow = visual(parent, {
		Size = Vector3.new(4.4, 0.6, 2.8),
		CFrame = base * CFrame.new(0, 3.05, 0),
		Color = Color3.fromRGB(255, 200, 70),
		Material = Enum.Material.Neon,
	})
	local light = Instance.new("PointLight")
	light.Range = 16
	light.Brightness = 2.5
	light.Color = Color3.fromRGB(255, 200, 80)
	light.Parent = glow
	for k = 1, 6 do
		visual(parent, {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.35, 1.6, 1.6),
			CFrame = base * CFrame.new(-2 + k * 0.6, 0.2, -2.4 - (k % 2) * 0.8) * CFrame.Angles(0, 0, math.rad(85)),
			Color = Config.Coin.Color,
			Material = Enum.Material.Neon,
		})
	end
	vent(parent, (base * CFrame.new(0, 3.5, 0)).Position)
end

local function randomSpot(rng: Random, margin: number): (number, number)
	local angle = rng:NextNumber() * 360
	local r = CLEAR + rng:NextNumber() * math.max(1, TANK_R - margin - CLEAR)
	return angle, r
end

local function rocks(folder: Folder, rng: Random, count: number, color: Color3, ventChance: number)
	for _ = 1, count do
		local angle, r = randomSpot(rng, 4)
		local size = 2 + rng:NextNumber() * 4
		visual(folder, {
			Name = "Rock",
			Size = Vector3.new(size * 1.4, size, size * 1.1),
			CFrame = CFrame.new(floorPoint(angle, r, size * 0.25))
				* CFrame.Angles(rng:NextNumber(), rng:NextNumber() * 6, rng:NextNumber()),
			Color = color:Lerp(Color3.new(0, 0, 0), rng:NextNumber() * 0.3),
			Material = Enum.Material.Slate,
		})
		if rng:NextNumber() < ventChance then
			vent(folder, floorPoint(angle, r, size * 0.6))
		end
	end
end

-- 海藻（細長いパーツ。TankView が根元を中心にゆらゆら揺らす）
local function seaweed(folder: Folder, rng: Random, count: number, color: Color3, neon: boolean)
	for _ = 1, count do
		local angle, r = randomSpot(rng, 3)
		local root = floorPoint(angle, r)
		for k = 1, 3 do
			local h = 5 + rng:NextNumber() * 9
			local offset = Vector3.new(rng:NextNumber() * 2 - 1, 0, rng:NextNumber() * 2 - 1)
			local blade = visual(folder, {
				Name = "Seaweed",
				Size = Vector3.new(0.6, h, 0.3),
				CFrame = CFrame.new(root + offset + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, rng:NextNumber() * 6, 0),
				Color = color:Lerp(Color3.new(1, 1, 1), (k - 1) * 0.15),
				Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			})
			blade:SetAttribute("Phase", rng:NextNumber() * math.pi * 2)
		end
	end
end

-- reef: 沈没船・宝箱・岩・樽・海藻
local function buildReef(folder: Folder, rng: Random)
	buildShip(folder)
	for _, c in SEA.Chests do
		buildChest(folder, c.angle, c.radius, c.yaw)
	end
	rocks(folder, rng, SEA.RockCount, SEA.RockColor, 0.4)
	for _ = 1, SEA.BarrelCount do
		local angle, r = randomSpot(rng, 4)
		visual(folder, {
			Name = "Barrel",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(3, 2.2, 2.2),
			CFrame = CFrame.new(floorPoint(angle, r, 1)) * CFrame.Angles(0, rng:NextNumber() * 6, 0),
			Color = SEA.WoodColor,
			Material = Enum.Material.Wood,
		})
	end
	seaweed(folder, rng, SEA.SeaweedCount, SEA.SeaweedColor, false)
end

-- deep: 暗い岩・光るサンゴ・チューブワーム
local function buildDeep(folder: Folder, rng: Random)
	rocks(folder, rng, SEA.RockCount, Color3.fromRGB(40, 40, 55), 0.5)
	for i = 1, SEA.GlowCoralCount do
		local angle, r = randomSpot(rng, 3)
		local color = SEA.GlowColors[(i - 1) % #SEA.GlowColors + 1]
		local base = floorPoint(angle, r)
		for k = 1, 4 do
			local h = 2 + rng:NextNumber() * 4
			local tilt = CFrame.Angles(rng:NextNumber() * 0.8 - 0.4, rng:NextNumber() * 6, rng:NextNumber() * 0.8 - 0.4)
			visual(folder, {
				Name = "GlowCoral",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(h, 0.5, 0.5),
				CFrame = CFrame.new(base) * tilt * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
				Color = color,
				Material = Enum.Material.Neon,
			})
			if k == 1 then
				local tip = visual(folder, {
					Name = "GlowTip",
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * 1.1,
					CFrame = CFrame.new(base) * tilt * CFrame.new(0, h, 0),
					Color = color,
					Material = Enum.Material.Neon,
				})
				local light = Instance.new("PointLight")
				light.Range = 10
				light.Brightness = 1.5
				light.Color = color
				light.Parent = tip
			end
		end
	end
	-- チューブワーム（白い筒 + 赤い先っぽ。ゆらゆら揺れる）
	for _ = 1, SEA.TubeCount do
		local angle, r = randomSpot(rng, 3)
		local root = floorPoint(angle, r)
		for _ = 1, 5 do
			local h = 3 + rng:NextNumber() * 5
			local offset = Vector3.new(rng:NextNumber() * 2.4 - 1.2, 0, rng:NextNumber() * 2.4 - 1.2)
			local tube = visual(folder, {
				Name = "Seaweed",
				Size = Vector3.new(0.5, h, 0.5),
				CFrame = CFrame.new(root + offset + Vector3.new(0, h / 2, 0)),
				Color = Color3.fromRGB(235, 235, 240),
				Material = Enum.Material.SmoothPlastic,
			})
			tube:SetAttribute("Phase", rng:NextNumber() * math.pi * 2)
		end
		vent(folder, root + Vector3.new(0, 2, 0))
	end
end

-- royal: 崩れた大理石の柱・王冠・宝箱の山
local function buildRoyal(folder: Folder, rng: Random)
	for i = 1, SEA.ColumnCount do
		local angle = (i - 1) / SEA.ColumnCount * 360 + rng:NextNumber() * 20
		local r = TANK_R * (0.7 + rng:NextNumber() * 0.2)
		local standing = rng:NextNumber() < 0.5
		local h = if standing then 8 + rng:NextNumber() * 10 else 10
		local base = floorPoint(angle, r)
		local cf = if standing
			then CFrame.new(base + Vector3.new(0, h / 2, 0))
			else CFrame.new(base + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, rng:NextNumber() * 6, math.rad(90))
		visual(folder, {
			Name = "Column",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(h, 2.4, 2.4),
			CFrame = cf * CFrame.Angles(0, 0, if standing then math.rad(90) else 0),
			Color = SEA.MarbleColor,
			Material = Enum.Material.Marble,
		})
		-- 柱の金の飾り
		visual(folder, {
			Size = Vector3.new(3.2, 0.6, 3.2),
			CFrame = CFrame.new(base + Vector3.new(0, 0.3, 0)),
			Color = SEA.GoldColor,
			Material = Enum.Material.Neon,
		})
		if standing then
			visual(folder, {
				Size = Vector3.new(3.2, 0.6, 3.2),
				CFrame = CFrame.new(base + Vector3.new(0, h, 0)),
				Color = SEA.GoldColor,
				Material = Enum.Material.Neon,
			})
		end
	end
	for _ = 1, SEA.RoyalChestCount do
		local angle, r = randomSpot(rng, 6)
		buildChest(folder, angle, r, rng:NextNumber() * 360)
	end
	-- 王冠（金の輪 + とがった飾り + 宝石）
	for _ = 1, SEA.CrownCount do
		local angle, r = randomSpot(rng, 5)
		local base = floorPoint(angle, r, 0.6)
		visual(folder, {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1.2, 3, 3),
			CFrame = CFrame.new(base) * CFrame.Angles(0, 0, math.rad(90)),
			Color = SEA.GoldColor,
			Material = Enum.Material.Neon,
		})
		for k = 0, 4 do
			local a = k / 5 * math.pi * 2
			visual(folder, {
				ClassName = "WedgePart",
				Size = Vector3.new(0.3, 1.2, 0.8),
				CFrame = CFrame.new(base + Vector3.new(math.cos(a) * 1.3, 1.1, math.sin(a) * 1.3)) * CFrame.Angles(0, -a, 0),
				Color = SEA.GoldColor,
				Material = Enum.Material.Neon,
			})
		end
		local gem = visual(folder, {
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.9,
			CFrame = CFrame.new(base + Vector3.new(0, 0.6, 1.45)),
			Color = Color3.fromRGB(255, 40, 80),
			Material = Enum.Material.Neon,
		})
		local light = Instance.new("PointLight")
		light.Range = 10
		light.Color = Color3.fromRGB(255, 200, 80)
		light.Parent = gem
		vent(folder, base + Vector3.new(0, 1, 0))
	end
	rocks(folder, rng, math.floor(SEA.RockCount / 2), Color3.fromRGB(120, 100, 140), 0.3)
end

function SeabedBuilder.build(parent: Instance, k: number)
	local def = TankSim.def(k)
	tankK = k
	CENTER = def.Center
	TANK_R = def.Radius
	-- 皿の通り道（いちばん外側を回る皿の軌道 + 皿の大きさ + 余白）
	local orbit = 0
	for _, plate in def.Plates do
		orbit = math.max(orbit, plate.orbit + plate.radius)
	end
	CLEAR = orbit + SEA.ClearMargin

	local folder = Instance.new("Folder")
	folder.Name = "Seabed"
	folder.Parent = parent
	local rng = Random.new(SEA.Seed + k)

	if def.Theme == "deep" then
		buildDeep(folder, rng)
	elseif def.Theme == "royal" then
		buildRoyal(folder, rng)
	else
		buildReef(folder, rng)
	end
end

return SeabedBuilder
