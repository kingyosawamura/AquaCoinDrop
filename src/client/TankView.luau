--[[
	TankView: 3 つの水槽の中で動くもの（皿・水流リング・分裂プリズム・沈んでいくコイン・水面・海藻・気泡）を自分の画面に描く。
	位置はすべて TankSim の式とサーバー時刻から計算するので、全員の画面でそろう。
	（サーバーが毎フレーム位置を送るとカクカクするため、描画はクライアントで行う）
	水槽ごとのパーツは workspace.AquaWorld.Tank1 / Tank2 / Tank3 にある。
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local TankSim = require(ReplicatedStorage.Shared.TankSim)
local Effects = require(script.Parent.Effects)

local player = Players.LocalPlayer
local State = ReplicatedStorage:WaitForChild("State")

local TankView = {}

local folder = Instance.new("Folder")
folder.Name = "ACD_TankView"
folder.Parent = workspace

local FX = Config.GimmickFx
local GLINT = Config.Glint
local SURF = Config.Tank.Surface
local SEA = Config.Seabed
local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- 円柱の軸（X）を縦にする

local function visual(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local parent = props.Parent
	for k, v in props do
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	p.Parent = parent or folder
	return p
end

local function label(adornee: BasePart, text: string, color: Color3, offsetY: number, width: number?)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(width or 160, 36)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.MaxDistance = 400
	gui.LightInfluence = 0
	local l = Instance.new("TextLabel")
	l.Name = "Text"
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	l.TextStrokeTransparency = 0
	l.Parent = gui
	gui.Parent = adornee
	return gui
end

-- ===== 水槽ごとの部品 =====

type PlateView = { disc: Part, rim: Part, light: PointLight, gui: BillboardGui }
type RingView = { parts: { Part }, offsets: { CFrame } }
type Blade = { part: BasePart, base: CFrame, half: number, phase: number }

type TankViewState = {
	plates: { PlateView },
	rings: { RingView },
	prisms: { Part },
	ringFlash: { [number]: number }, -- リング番号 → 光り始めた時刻
	prismFlash: { [number]: number },
	jackpot: IntValue,
	fever: NumberValue,
	feverWasOn: boolean,
	water: BasePart?,
	surface: BasePart?,
	surfaceBase: CFrame?,
	lights: { PointLight },
	pile: Instance?,
	seaweed: { Blade },
	vents: { ParticleEmitter },
}

local RING_SEGMENTS = 20
local tanks: { TankViewState } = {}

for k = 1, TankSim.count() do
	local def = TankSim.def(k)
	local plates: { PlateView } = {}
	for i, p in def.Plates do
		local rim = visual({
			Name = "PlateRim" .. k .. "_" .. i,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.5, p.radius * 2 + 1, p.radius * 2 + 1),
			Material = Enum.Material.Neon,
			Color = p.color,
		})
		local disc = visual({
			Name = "Plate" .. k .. "_" .. i,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.7, p.radius * 2, p.radius * 2),
			Material = Enum.Material.Metal,
			Color = p.color:Lerp(Color3.new(0, 0, 0), 0.25),
			Reflectance = 0.3,
		})
		local light = Instance.new("PointLight")
		light.Range = p.radius * 3 + 8
		light.Brightness = 2
		light.Color = p.color
		light.Parent = rim
		local gui = label(rim, p.label, p.color, 3, if p.takeAll then 170 else 110)
		plates[i] = { disc = disc, rim = rim, light = light, gui = gui }
	end

	local rings: { RingView } = {}
	for i, r in def.Rings do
		local parts, offsets = {}, {}
		local seg = 2 * math.pi * r.radius / RING_SEGMENTS + 0.3
		for s = 0, RING_SEGMENTS - 1 do
			local a = s / RING_SEGMENTS * math.pi * 2
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			table.insert(parts, visual({
				Name = "Ring" .. k .. "_" .. i,
				Size = Vector3.new(seg, 0.8, 0.8),
				Material = Enum.Material.Neon,
				Color = r.color,
				Transparency = if s % 2 == 0 then 0 else 0.4,
			}))
			table.insert(offsets, CFrame.lookAt(dir * r.radius, dir * r.radius + dir))
		end
		rings[i] = { parts = parts, offsets = offsets }
	end

	local prisms: { Part } = {}
	for i, p in def.Prisms do
		local part = visual({
			Name = "Prism" .. k .. "_" .. i,
			Size = Vector3.one * p.radius * 1.3,
			Material = Enum.Material.Neon,
			Transparency = 0.25,
			Color = Color3.fromRGB(200, 255, 255),
		})
		label(part, "x2", Color3.fromRGB(255, 255, 255), p.radius + 1, 60)
		local light = Instance.new("PointLight")
		light.Range = 18
		light.Brightness = 2
		light.Parent = part
		prisms[i] = part
	end

	tanks[k] = {
		plates = plates,
		rings = rings,
		prisms = prisms,
		ringFlash = {},
		prismFlash = {},
		jackpot = State:WaitForChild("Jackpot" .. k) :: IntValue,
		fever = State:WaitForChild("Fever" .. k) :: NumberValue,
		feverWasOn = false,
		water = nil,
		surface = nil,
		surfaceBase = nil,
		lights = {},
		pile = nil,
		seaweed = {},
		vents = {},
	}
end

-- サーバーが作ったパーツ（水・水面・明かり・海底・底のコインの山）を探す
task.spawn(function()
	local worldFolder = workspace:WaitForChild("AquaWorld", 30)
	if not worldFolder then
		return
	end
	for k, state in tanks do
		local tankFolder = worldFolder:WaitForChild("Tank" .. k, 30)
		if tankFolder then
			state.water = tankFolder:WaitForChild("Water", 30) :: BasePart?
			local surf = tankFolder:WaitForChild("WaterSurface", 30) :: BasePart?
			if surf then
				state.surface = surf
				state.surfaceBase = surf.CFrame
			end
			state.pile = tankFolder:WaitForChild("CoinPile", 30)
			for _, d in tankFolder:GetChildren() do
				if string.sub(d.Name, 1, 9) == "TankLight" then
					local light = d:FindFirstChildOfClass("PointLight")
					if light then
						table.insert(state.lights, light)
					end
				end
			end
			local seabed = tankFolder:WaitForChild("Seabed", 30)
			if seabed then
				for _, d in seabed:GetChildren() do
					if d.Name == "Seaweed" and d:IsA("BasePart") then
						table.insert(state.seaweed, {
							part = d,
							base = d.CFrame,
							half = d.Size.Y / 2,
							phase = (d:GetAttribute("Phase") :: number?) or 0,
						})
					elseif d.Name == "BubbleVent" then
						local e = d:FindFirstChildOfClass("ParticleEmitter")
						if e then
							table.insert(state.vents, e)
						end
					end
				end
			end
		end
	end
end)

function TankView.jackpot(k: number): number
	return tanks[k].jackpot.Value
end

function TankView.jackpotValue(k: number): IntValue
	return tanks[k].jackpot
end

-- ===== 沈んでいくコイン =====

type CoinTrackView = {
	data: any,
	part: Part?,
	landed: boolean,
	nextEvent: number,
	nextGlint: number,
}

type CoinView = {
	payload: any,
	tracks: { CoinTrackView },
	mine: boolean,
	remaining: number,
}

local coins: { [number]: CoinView } = {}
local landCallbacks: { (any) -> () } = {}

-- 自分のコインが着地しそうなとき・着地したときに呼ばれる（効果音用）
function TankView.onOwnLanding(cb: (any) -> ())
	table.insert(landCallbacks, cb)
end

local function makeCoinPart(payload: any): Part
	local scale = if payload.big then Config.Coin.BigScale else 1
	local d = Config.Coin.Diameter * scale
	local mine = payload.ownerId == player.UserId
	local coin = visual({
		Name = "FallingCoin",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(Config.Coin.Thickness * scale, d, d),
		Material = Enum.Material.Neon,
		-- 自分のコインは自分の画面だけ別の色（ミントグリーン）で見える
		Color = if mine then Config.Coin.MineColor elseif payload.big then Config.Coin.BigColor else Config.Coin.Color,
	})
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, d * 0.4, 0)
	a0.Parent = coin
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -d * 0.4, 0)
	a1.Parent = coin
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.8
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Transparency = NumberSequence.new(0.3, 1)
	trail.Color = ColorSequence.new(coin.Color, Color3.fromRGB(200, 240, 255))
	trail.Parent = coin
	-- 来場者 NPC のコインには名前を出さない
	if not payload.npc then
		label(coin, if mine then "YOU" else payload.owner, if mine then Color3.fromRGB(120, 255, 160) else Color3.new(1, 1, 1), d * 0.5 + 1.5, 140)
	end
	return coin
end

function TankView.addCoin(payload: any)
	if coins[payload.id] or not tanks[payload.tank] then
		return
	end
	local view: CoinView = {
		payload = payload,
		tracks = {},
		mine = payload.ownerId == player.UserId,
		remaining = #payload.tracks,
	}
	for _, t in payload.tracks do
		table.insert(view.tracks, {
			data = t,
			part = nil,
			landed = false,
			nextEvent = 1,
			nextGlint = os.clock() + GLINT.FallingMin + math.random() * (GLINT.FallingMax - GLINT.FallingMin),
		})
	end
	coins[payload.id] = view
end

-- 自分のコインで、まだ沈んでいるものの「底までの高さ」と「着地までの秒数」
function TankView.myCoins(): { { height: number, eta: number, tank: number } }
	local list = {}
	local now = workspace:GetServerTimeNow()
	for _, view in coins do
		if view.mine then
			local k = view.payload.tank
			local tt = now - view.payload.t0
			for _, tv in view.tracks do
				if not tv.landed then
					local pos = TankSim.sample(tv.data, tt)
					if pos then
						table.insert(list, { height = pos.Y - TankSim.floorY(k), eta = tv.data.land - tt, tank = k })
					end
				end
			end
		end
	end
	table.sort(list, function(a, b)
		return a.eta < b.eta
	end)
	return list
end

local function onEvent(view: CoinView, ev: any, pos: Vector3)
	local k = view.payload.tank
	local def = TankSim.def(k)
	local now = workspace:GetServerTimeNow()
	if ev.kind == "ring" then
		local ring = def.Rings[ev.index]
		local center = TankSim.ringCenter(k, ev.index, now)
		local flow = TankSim.ringFlow(k, ev.index, now)
		tanks[k].ringFlash[ev.index] = os.clock()
		-- リングと同じ大きさの衝撃波 + 大きな光の粒 + 流れの向きに飛ぶ粒 + 文字
		Effects.ring(center, ring.color, ring.radius * 2 + 8)
		Effects.ring(center, Color3.new(1, 1, 1), ring.radius * 2 + 16)
		Effects.burst(pos, ring.color, FX.BurstCount, FX.BurstSize)
		Effects.stream(pos, flow, ring.color, FX.StreamCount, FX.StreamSpeed, FX.BurstSize * 0.7)
		Effects.floatText(pos + Vector3.new(0, 3, 0), "CURRENT!", ring.color, FX.TextSeconds)
		Effects.playAt("Ring", pos)
		if view.mine then
			Effects.shake(Config.Shake.Throw)
		end
	elseif ev.kind == "split" then
		tanks[k].prismFlash[ev.index] = os.clock()
		local color = Color3.fromRGB(220, 255, 255)
		Effects.ring(pos, color, 20)
		Effects.burst(pos, color, FX.BurstCount, FX.BurstSize)
		Effects.burst(pos, Color3.fromHSV(math.random(), 0.6, 1), FX.BurstCount // 2, FX.BurstSize)
		Effects.floatText(pos + Vector3.new(0, 3, 0), "x2!", Color3.fromRGB(255, 255, 150), FX.TextSeconds)
		Effects.playAt("Split", pos)
		if view.mine then
			Effects.shake(Config.Shake.Throw)
		end
	end
end

local function updateCoins(now: number)
	for id, view in coins do
		local tt = now - view.payload.t0
		for _, tv in view.tracks do
			if not tv.landed then
				local t = tv.data
				local pos = TankSim.sample(t, tt)
				if pos then
					local part = tv.part
					if not part then
						part = makeCoinPart(view.payload)
						tv.part = part
						if tt - t.start < 1 and t.start == 0 then
							Effects.playAt("Splash", pos)
							Effects.ring(pos, Color3.fromRGB(200, 240, 255), 14)
						end
					end
					-- ゆらゆら傾きながらくるくる回る（見た目だけ）
					local wob = tt * 2.1 + id
					local coinPart = part :: Part
					coinPart.CFrame = CFrame.new(pos)
						* CFrame.Angles(0, tt * 1.4 + id, 0)
						* CFrame.Angles(0.7 * math.sin(wob), 0, 0.5 * math.cos(wob * 0.8))
						* FLAT
					-- ときどきキランと光る
					if os.clock() >= tv.nextGlint then
						tv.nextGlint = os.clock() + GLINT.FallingMin + math.random() * (GLINT.FallingMax - GLINT.FallingMin)
						Effects.glint(coinPart, coinPart.Size.Y * GLINT.SizeScale, GLINT.Color, GLINT.Seconds)
					end
					-- 途中の出来事（リング通過・分裂）
					while tv.nextEvent <= #t.events and t.events[tv.nextEvent].t <= tt do
						onEvent(view, t.events[tv.nextEvent], pos)
						tv.nextEvent += 1
					end
				end
				if tt >= t.land then
					tv.landed = true
					view.remaining -= 1
					if tv.part then
						tv.part:Destroy()
						tv.part = nil
					end
					Effects.burst(t.landPos + Vector3.new(0, 1, 0), Color3.fromRGB(255, 220, 120), 20)
					if view.mine then
						for _, cb in landCallbacks do
							task.spawn(cb, t.landPos)
						end
					end
				end
			end
		end
		if view.remaining <= 0 then
			coins[id] = nil
		end
	end
end

-- ===== 水面の波紋・きらめき、底のコインのキラン、気泡の口 =====

local function randomSurfacePoint(k: number, margin: number): Vector3
	local c = TankSim.center(k)
	local r = (TankSim.radius(k) - margin) * math.sqrt(math.random())
	local a = math.random() * math.pi * 2
	return Vector3.new(c.X + math.cos(a) * r, TankSim.topY(k), c.Z + math.sin(a) * r)
end

-- 水面の波紋（うすい光の輪がゆっくり広がって消える）
local function ripple(k: number)
	local p = randomSurfacePoint(k, 6)
	local size = SURF.RippleSizeMin + math.random() * (SURF.RippleSizeMax - SURF.RippleSizeMin)
	local disc = visual({
		Name = "Ripple",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.05, 1, 1),
		CFrame = CFrame.new(p.X, p.Y - SURF.Depth + 0.15, p.Z) * FLAT,
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(220, 250, 255),
		Transparency = 0.7,
	})
	local tween = TweenService:Create(disc, TweenInfo.new(SURF.RippleSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.05, size, size),
		Transparency = 1,
	})
	tween.Completed:Once(function()
		disc:Destroy()
	end)
	tween:Play()
end

-- 水面のきらめき（小さな光の点がキランと光る）
local function surfaceGlint(k: number)
	local p = randomSurfacePoint(k, 4)
	local spot = visual({ Name = "SurfaceGlint", Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(p + Vector3.new(0, 0.2, 0)) })
	Effects.glint(spot, 2 + math.random() * 2, Color3.new(1, 1, 1), 0.5)
	task.delay(0.6, function()
		spot:Destroy()
	end)
end

-- カメラから近い水槽ほど、演出を細かく出す
local function nearCamera(k: number, distance: number): boolean
	local c = TankSim.center(k)
	local cam = workspace.CurrentCamera.CFrame.Position
	return Vector2.new(cam.X - c.X, cam.Z - c.Z).Magnitude < distance
end

task.spawn(function()
	local nextRipple, nextGlint, nextVent, nextPile = 0, 0, 0, 0
	while true do
		task.wait(0.05)
		local t = os.clock()
		for k, state in tanks do
			if nearCamera(k, 400) then
				if t >= nextRipple then
					ripple(k)
				end
				if t >= nextGlint then
					surfaceGlint(k)
				end
				if t >= nextVent and #state.vents > 0 then
					state.vents[math.random(1, #state.vents)]:Emit(SEA.VentBurst)
				end
				-- 底に溜まっているコインも、ときどきどれか 1 枚がキランと光る
				local pile = state.pile
				if t >= nextPile and pile then
					local list = pile:GetChildren()
					if #list > 0 then
						local coin = list[math.random(1, #list)]
						local cam = workspace.CurrentCamera
						if coin:IsA("BasePart") and (coin.Position - cam.CFrame.Position).Magnitude < GLINT.PileMaxDistance then
							Effects.glint(coin, coin.Size.Y * GLINT.SizeScale, GLINT.Color, GLINT.Seconds)
						end
					end
				end
			end
		end
		if t >= nextRipple then
			nextRipple = t + SURF.RippleInterval
		end
		if t >= nextGlint then
			nextGlint = t + SURF.GlintInterval
		end
		if t >= nextVent then
			nextVent = t + SEA.VentIntervalMin + math.random() * (SEA.VentIntervalMax - SEA.VentIntervalMin)
		end
		if t >= nextPile then
			nextPile = t + GLINT.PileInterval
		end
	end
end)

-- ===== 毎フレーム =====

local function flashAmount(map: { [number]: number }, i: number, clock: number): number
	local started = map[i]
	if not started then
		return 0
	end
	local t = (clock - started) / FX.FlashSeconds
	if t >= 1 then
		map[i] = nil
		return 0
	end
	return math.sin(t * math.pi)
end

RunService.Heartbeat:Connect(function()
	local now = workspace:GetServerTimeNow()
	local clock = os.clock()

	for k, state in tanks do
		local def = TankSim.def(k)

		for i, view in state.plates do
			local p = def.Plates[i]
			local pos = TankSim.platePos(k, i, now)
			local yaw = CFrame.Angles(0, clock * 0.5, 0)
			view.disc.CFrame = CFrame.new(pos + Vector3.new(0, 0.1, 0)) * yaw * FLAT
			view.rim.CFrame = CFrame.new(pos) * yaw * FLAT
			if p.takeAll then
				-- 中央の皿は脈打って目立たせる
				local pulse = 0.5 + 0.5 * math.sin(clock * 4)
				view.rim.Color = p.color:Lerp(Color3.new(1, 1, 1), pulse * 0.6)
				view.light.Brightness = 2 + pulse * 3
			end
		end

		for i, view in state.rings do
			local ring = def.Rings[i]
			local center = TankSim.ringCenter(k, i, now)
			local base = CFrame.new(center) * CFrame.Angles(0, clock * 0.8 * (if ring.speed >= 0 then -1 else 1), 0)
			-- コインがくぐった直後は、白く光ってふくらむ
			local flash = flashAmount(state.ringFlash, i, clock)
			local grow = 1 + FX.FlashScale * flash
			local color = ring.color:Lerp(Color3.new(1, 1, 1), flash * 0.8)
			for s, part in view.parts do
				local offset = view.offsets[s]
				part.CFrame = base * (offset - offset.Position) + base:VectorToWorldSpace(offset.Position * grow)
				part.Color = color
			end
		end

		for i, part in state.prisms do
			local center = TankSim.prismCenter(k, i, now)
			local flash = flashAmount(state.prismFlash, i, clock)
			local spin = clock * (1 + flash * 4)
			part.CFrame = CFrame.new(center) * CFrame.Angles(spin * 0.9, spin * 1.3, math.rad(45))
			part.Size = Vector3.one * def.Prisms[i].radius * 1.3 * (1 + 0.5 * flash)
			part.Color = Color3.fromHSV((clock * 0.3 + i * 0.4) % 1, 0.35 * (1 - flash), 1)
		end

		-- JACKPOT が増えるほど、水が金色を帯びて明かりが強くなる
		local glow = Config.JackpotGlow
		local level = math.clamp((state.jackpot.Value - def.JackpotInitial) / glow.Full, 0, 1)
		for _, light in state.lights do
			light.Brightness = Config.Tank.LightBrightness * (1 + glow.LightBoost * level)
		end

		-- フィーバー（中央の皿で総取り）: 水槽が黄金に光る
		local w = state.water
		if w then
			local feverOn = now < state.fever.Value
			if feverOn then
				local pulse = 0.5 + 0.5 * math.sin(clock * 6)
				w.Color = def.WaterColor:Lerp(Config.Tank.FeverColor, 0.6 + 0.4 * pulse)
				w.Transparency = def.WaterTransparency - 0.1 * pulse
			else
				w.Color = def.WaterColor:Lerp(glow.Color, glow.WaterMix * level)
				if state.feverWasOn then
					w.Transparency = def.WaterTransparency
				end
			end
			state.feverWasOn = feverOn
		end

		-- 水面をゆっくり上下にゆらす
		local sp, sb = state.surface, state.surfaceBase
		if sp and sb then
			sp.CFrame = sb + Vector3.new(0, math.sin(clock * 1.3 + k) * SURF.BobAmount, 0)
		end
		-- 海藻・チューブワームを根元を中心にゆらゆら揺らす
		for _, blade in state.seaweed do
			local sway = math.sin(clock * 1.1 + blade.phase) * SEA.SeaweedSway
			local pivot = blade.base * CFrame.new(0, -blade.half, 0)
			blade.part.CFrame = pivot * CFrame.Angles(sway, 0, sway * 0.6) * CFrame.new(0, blade.half, 0)
		end
	end

	updateCoins(now)
end)

return TankView
