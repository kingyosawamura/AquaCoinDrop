--[[
	AquariumView: 景品で放流された魚と、底のオブジェを自分の画面に描く。
	  - 中身はサーバーが ReplicatedStorage.State.Aquarium に JSON で置いている
	  - 魚はパーツの組み合わせ + 尾びれアニメーション。頭上に放流したプレイヤーのユーザー名
	  - 泳ぐ道すじは魚の ID とサーバー時刻だけで決まるので、全員の画面で同じ場所を泳ぐ
]]

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local TankSim = require(ReplicatedStorage.Shared.TankSim)

local AquariumValue = ReplicatedStorage:WaitForChild("State"):WaitForChild("Aquarium") :: StringValue

local AquariumView = {}

-- 魚・オブジェの放流先の水槽（古いデータで tank が無いものはメインの水槽）
local function tankOf(entry: any): number
	local k = tonumber(entry.tank) or 1
	return if Config.Tanks[k] then k else 1
end
local SWIM = Config.FishSwim

local folder = Instance.new("Folder")
folder.Name = "ACD_Aquarium"
folder.Parent = workspace

local function visual(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

-- 楕円体（SpecialMesh の Sphere はスクリプトだけで作れる。画像やモデルは不要）
local function ellipsoid(parent: Instance, size: Vector3, color: Color3, material: Enum.Material?): Part
	local p = visual(parent, { Size = size, Color = color, Material = material or Enum.Material.SmoothPlastic })
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

local function nameTag(adornee: BasePart, text: string, color: Color3, offsetY: number): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(170, 30)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.MaxDistance = 400 -- 地上から水槽のてっぺん付近の魚まで見えるように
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
	return l
end

-- 文字列 → 数（魚ごとに違う泳ぎ方を決めるため）
local function hashString(s: string): number
	local h = 7
	for i = 1, #s do
		h = (h * 31 + string.byte(s, i)) % 2147483647
	end
	return h
end

-- ===== 魚 =====

type FishView = {
	model: Model,
	body: Part,
	tail: Part,
	fins: { { part: Part, offset: CFrame } },
	size: number,
	tank: number,
	theta0: number,
	speed: number,
	radius: number,
	yMid: number,
	yAmp: number,
	phase: number,
}

local fishViews: { [string]: FishView } = {}

local function buildFish(entry: any): FishView?
	local def = Config.Fish[entry.sp]
	if not def then
		return nil
	end
	local s = def.size
	local model = Instance.new("Model")
	model.Name = "Fish_" .. entry.sp
	local manta = entry.sp == "manta"

	-- 体（-Z が前）
	local bodySize = if manta then Vector3.new(s * 1.1, s * 0.18, s * 0.7) else Vector3.new(s * 0.32, s * 0.55, s)
	local body = ellipsoid(model, bodySize, def.body, Enum.Material.Neon)
	body.Name = "Body"
	model.PrimaryPart = body

	local fins = {}
	-- 目
	if not manta then
		for _, side in { -1, 1 } do
			local eye = ellipsoid(model, Vector3.one * s * 0.12, Color3.new(0.05, 0.05, 0.08))
			table.insert(fins, { part = eye, offset = CFrame.new(side * s * 0.14, s * 0.08, -s * 0.33) })
		end
		-- 背びれ
		local dorsal = visual(model, { Size = Vector3.new(s * 0.05, s * 0.3, s * 0.3), Color = def.fin, Material = Enum.Material.Neon })
		table.insert(fins, { part = dorsal, offset = CFrame.new(0, s * 0.3, s * 0.05) * CFrame.Angles(math.rad(45), 0, 0) })
		-- しま模様（クマノミなど）
		if entry.sp == "clown" then
			for _, z in { -0.18, 0.12 } do
				local stripe = ellipsoid(model, Vector3.new(s * 0.34, s * 0.5, s * 0.09), def.fin)
				table.insert(fins, { part = stripe, offset = CFrame.new(0, 0, s * z) })
			end
		end
	else
		-- マンタの翼の先
		for _, side in { -1, 1 } do
			local wing = visual(model, { Size = Vector3.new(s * 0.45, s * 0.05, s * 0.3), Color = def.fin, Material = Enum.Material.Neon })
			table.insert(fins, { part = wing, offset = CFrame.new(side * s * 0.6, 0, s * 0.05) * CFrame.Angles(0, math.rad(45 * side), 0) })
		end
	end

	-- 尾びれ（ひし形の板を後ろで左右に振る）
	local tail = visual(model, {
		Name = "Tail",
		Size = if manta then Vector3.new(s * 0.04, s * 0.04, s * 0.8) else Vector3.new(s * 0.05, s * 0.4, s * 0.4),
		Color = def.fin,
		Material = Enum.Material.Neon,
	})

	local light = Instance.new("PointLight")
	light.Range = s * 2 + 4
	light.Brightness = 1
	light.Color = def.body
	light.Parent = body

	nameTag(body, entry.name, Color3.new(1, 1, 1), s * 0.5 + 1.2)
	model.Parent = folder

	local h = hashString(tostring(entry.id))
	local r01 = function(k: number): number
		return ((h * (k * 2 + 1) * 48271) % 2147483647) / 2147483647
	end
	return {
		model = model,
		body = body,
		tail = tail,
		fins = fins,
		size = s,
		tank = tankOf(entry),
		theta0 = r01(1) * math.pi * 2,
		speed = (SWIM.SpeedMin + (SWIM.SpeedMax - SWIM.SpeedMin) * r01(2)) * (if r01(3) < 0.5 then -1 else 1),
		radius = 8 + (TankSim.radius(tankOf(entry)) - 16) * r01(4),
		yMid = SWIM.MinY + (SWIM.MaxY - SWIM.MinY) * r01(5),
		yAmp = 0.04 + 0.06 * r01(6),
		phase = r01(7) * math.pi * 2,
	}
end

local function fishPos(v: FishView, t: number): Vector3
	local c = TankSim.center(v.tank)
	local theta = v.theta0 + v.speed * t
	local r = math.clamp(v.radius + 4 * math.sin(t * 0.13 + v.phase), 6, TankSim.radius(v.tank) - 6)
	local frac = math.clamp(v.yMid + v.yAmp * math.sin(t * 0.07 + v.phase), SWIM.MinY, SWIM.MaxY)
	return Vector3.new(c.X + math.cos(theta) * r, TankSim.heightAt(v.tank, frac), c.Z + math.sin(theta) * r)
end

-- ===== 底のオブジェ =====

type OrnamentView = { model: Model, tag: TextLabel, entry: any }
local ornamentViews: { [string]: OrnamentView } = {}

local function slotCFrame(slot: number, k: number): CFrame
	local c = TankSim.center(k)
	local ringR = TankSim.radius(k) * Config.OrnamentRingFrac
	local a = (slot - 0.5) / Config.OrnamentSlots * math.pi * 2
	local pos = Vector3.new(c.X + math.cos(a) * ringR, TankSim.floorY(k), c.Z + math.sin(a) * ringR)
	return CFrame.lookAt(pos, Vector3.new(c.X, pos.Y, c.Z))
end

local function buildOrnament(entry: any): OrnamentView?
	local def = Config.Ornaments[entry.kind]
	if not def then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "Ornament_" .. entry.kind
	local base = slotCFrame(tonumber(entry.slot) or 1, tankOf(entry))
	local top = 6
	local color = def.color

	if entry.kind == "coral" then
		for k = 1, 6 do
			local h = 3 + (k % 3) * 1.5
			local tilt = CFrame.Angles(math.rad((k * 37) % 50 - 25), math.rad(k * 60), math.rad((k * 23) % 40 - 20))
			local branch = visual(model, {
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(h, 0.8, 0.8),
				Color = color:Lerp(Color3.new(1, 1, 1), (k % 3) * 0.15),
				Material = Enum.Material.Neon,
			})
			branch.CFrame = base * tilt * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
			ellipsoid(model, Vector3.one * 1.2, color, Enum.Material.Neon).CFrame = base * tilt * CFrame.new(0, h, 0)
		end
		top = 7
	elseif entry.kind == "chest" then
		visual(model, { Size = Vector3.new(5, 3, 3.4), Color = color, Material = Enum.Material.Wood }).CFrame = base
			* CFrame.new(0, 1.5, 0)
		visual(model, { Size = Vector3.new(5.2, 0.8, 3.6), Color = color:Lerp(Color3.new(0, 0, 0), 0.2), Material = Enum.Material.Wood }).CFrame = base
			* CFrame.new(0, 3.6, 1.2)
			* CFrame.Angles(math.rad(-35), 0, 0)
		visual(model, { Size = Vector3.new(5.3, 0.3, 3.5), Color = Color3.fromRGB(255, 210, 60), Material = Enum.Material.Neon }).CFrame = base
			* CFrame.new(0, 2.4, 0)
		for k = 1, 5 do
			visual(model, {
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.3, 1.2, 1.2),
				Color = Config.Coin.Color,
				Material = Enum.Material.Neon,
			}).CFrame = base * CFrame.new(-1.6 + k * 0.55, 3.1 + (k % 2) * 0.2, -0.3) * CFrame.Angles(0, 0, math.rad(80))
		end
		top = 6
	elseif entry.kind == "torii" then
		for _, side in { -1, 1 } do
			visual(model, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(8, 0.9, 0.9), Color = color }).CFrame = base
				* CFrame.new(side * 2.6, 4, 0)
				* CFrame.Angles(0, 0, math.rad(90))
		end
		visual(model, { Size = Vector3.new(8, 0.8, 1.1), Color = color }).CFrame = base * CFrame.new(0, 8.2, 0)
		visual(model, { Size = Vector3.new(8.8, 0.4, 1.3), Color = Color3.fromRGB(30, 30, 30) }).CFrame = base
			* CFrame.new(0, 8.8, 0)
		visual(model, { Size = Vector3.new(6.4, 0.5, 0.6), Color = color }).CFrame = base * CFrame.new(0, 6.6, 0)
		visual(model, { Size = Vector3.new(0.6, 1.6, 0.7), Color = Color3.fromRGB(255, 220, 120), Material = Enum.Material.Neon }).CFrame = base
			* CFrame.new(0, 7.4, 0)
		top = 10
	else -- castle
		visual(model, { Size = Vector3.new(6, 4, 5), Color = Color3.fromRGB(50, 40, 90) }).CFrame = base * CFrame.new(0, 2, 0)
		for _, off in { Vector3.new(-3, 0, -2.5), Vector3.new(3, 0, -2.5), Vector3.new(-3, 0, 2.5), Vector3.new(3, 0, 2.5) } do
			visual(model, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(7, 1.6, 1.6), Color = Color3.fromRGB(60, 50, 110) }).CFrame = base
				* CFrame.new(off + Vector3.new(0, 3.5, 0))
				* CFrame.Angles(0, 0, math.rad(90))
			visual(model, { Size = Vector3.new(1.7, 1, 1.7), Color = color, Material = Enum.Material.Neon }).CFrame = base
				* CFrame.new(off + Vector3.new(0, 7.4, 0))
				* CFrame.Angles(0, math.rad(45), 0)
		end
		visual(model, { Size = Vector3.new(2.6, 3, 2.6), Color = Color3.fromRGB(60, 50, 110) }).CFrame = base
			* CFrame.new(0, 5.5, 0)
		visual(model, { Size = Vector3.new(1.4, 1.8, 0.2), Color = color, Material = Enum.Material.Neon }).CFrame = base
			* CFrame.new(0, 1.4, -2.55)
		for _, x in { -1.8, 1.8 } do
			visual(model, { Size = Vector3.new(0.8, 0.8, 0.2), Color = Color3.fromRGB(255, 230, 120), Material = Enum.Material.Neon }).CFrame = base
				* CFrame.new(x, 3, -2.55)
		end
		top = 9
	end

	local anchor = visual(model, { Size = Vector3.one, Transparency = 1 })
	anchor.CFrame = base * CFrame.new(0, top, 0)
	local tag = nameTag(anchor, "", Color3.fromRGB(255, 240, 180), 1)
	model.Parent = folder
	return { model = model, tag = tag, entry = entry }
end

-- ===== 状態の反映 =====

local function apply()
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(AquariumValue.Value)
	end)
	if not ok or type(decoded) ~= "table" then
		return
	end
	local fishList = if type(decoded.fish) == "table" then decoded.fish else {}
	local ornList = if type(decoded.orn) == "table" then decoded.orn else {}

	local seen = {}
	for _, entry in fishList do
		local id = tostring(entry.id)
		seen[id] = true
		if not fishViews[id] then
			local v = buildFish(entry)
			if v then
				fishViews[id] = v
			end
		end
	end
	for id, v in fishViews do
		if not seen[id] then
			v.model:Destroy()
			fishViews[id] = nil
		end
	end

	local seenOrn = {}
	for _, entry in ornList do
		local id = tostring(entry.id)
		seenOrn[id] = true
		if not ornamentViews[id] then
			local v = buildOrnament(entry)
			if v then
				ornamentViews[id] = v
			end
		end
	end
	for id, v in ornamentViews do
		if not seenOrn[id] then
			v.model:Destroy()
			ornamentViews[id] = nil
		end
	end
end

AquariumValue.Changed:Connect(apply)
apply()

function AquariumView.fishCount(): number
	local n = 0
	for _ in fishViews do
		n += 1
	end
	return n
end

-- ===== 毎フレーム: 魚を泳がせる =====

local lastTagUpdate = 0

RunService.Heartbeat:Connect(function()
	local t = workspace:GetServerTimeNow() - 1.7e9
	local clock = os.clock()
	for _, v in fishViews do
		local pos = fishPos(v, t)
		local ahead = fishPos(v, t + 0.3)
		if (ahead - pos).Magnitude < 0.01 then
			ahead = pos + Vector3.zAxis
		end
		local bodyCF = CFrame.lookAt(pos, ahead)
		v.body.CFrame = bodyCF
		local swing = math.sin(clock * SWIM.TailSpeed + v.phase) * 0.5
		v.tail.CFrame = bodyCF
			* CFrame.new(0, 0, v.size * 0.45)
			* CFrame.Angles(0, swing, 0)
			* CFrame.new(0, 0, v.size * 0.18)
			* CFrame.Angles(math.rad(45), 0, 0)
		for _, fin in v.fins do
			fin.part.CFrame = bodyCF * fin.offset
		end
	end

	-- オブジェの名札（残り時間）は 1 秒ごとに更新
	if clock - lastTagUpdate >= 1 then
		lastTagUpdate = clock
		local now = workspace:GetServerTimeNow()
		for _, v in ornamentViews do
			local def = Config.Ornaments[v.entry.kind]
			local left = (tonumber(v.entry.t) or 0) + Config.OrnamentLifetime - now
			v.tag.Text = string.format("%s's %s (%s)", tostring(v.entry.name), def.name, Format.duration(left))
		end
	end
end)

return AquariumView
