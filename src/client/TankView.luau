--[[
	TankView: 水槽の中で動くもの（皿・水流リング・分裂プリズム・沈んでいくコイン）を自分の画面に描く。
	位置はすべて TankSim の式とサーバー時刻から計算するので、全員の画面でそろう。
	（サーバーが毎フレーム位置を送るとカクカクするため、描画はクライアントで行う）
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local TankSim = require(ReplicatedStorage.Shared.TankSim)
local Effects = require(script.Parent.Effects)

local player = Players.LocalPlayer
local State = ReplicatedStorage:WaitForChild("State")
local FeverValue = State:WaitForChild("FeverUntil") :: NumberValue

local TankView = {}

local folder = Instance.new("Folder")
folder.Name = "ACD_TankView"
folder.Parent = workspace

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

local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- 円柱の軸（X）を縦にする

-- ===== 皿 =====

type PlateView = { disc: Part, rim: Part, light: PointLight, gui: BillboardGui }
local plates: { PlateView } = {}

for i, p in Config.Plates do
	local rim = visual({
		Name = "PlateRim" .. i,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.5, p.radius * 2 + 1, p.radius * 2 + 1),
		Material = Enum.Material.Neon,
		Color = p.color,
	})
	local disc = visual({
		Name = "Plate" .. i,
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
	local text = if p.mult > 1 then string.upper(p.kind) .. " x" .. p.mult else "SILVER"
	local gui = label(rim, text, p.color, 3, 150)
	table.insert(plates, { disc = disc, rim = rim, light = light, gui = gui })
end

-- ===== 水流リング =====

local RING_SEGMENTS = 20
type RingView = { parts: { Part }, offsets: { CFrame } }
local rings: { RingView } = {}

for i, r in Config.Rings do
	local parts, offsets = {}, {}
	local seg = 2 * math.pi * r.radius / RING_SEGMENTS + 0.3
	for k = 0, RING_SEGMENTS - 1 do
		local a = k / RING_SEGMENTS * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		table.insert(parts, visual({
			Name = "Ring" .. i,
			Size = Vector3.new(seg, 0.8, 0.8),
			Material = Enum.Material.Neon,
			Color = r.color,
			Transparency = if k % 2 == 0 then 0 else 0.4,
		}))
		table.insert(offsets, CFrame.lookAt(dir * r.radius, dir * r.radius + dir))
	end
	rings[i] = { parts = parts, offsets = offsets }
end

-- ===== 分裂プリズム =====

local prisms: { Part } = {}
for i, p in Config.Prisms do
	local part = visual({
		Name = "Prism" .. i,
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

-- ===== 沈んでいくコイン =====

type CoinTrackView = {
	data: any,
	part: Part?,
	landed: boolean,
	nextEvent: number,
}

type CoinView = {
	payload: any,
	tracks: { CoinTrackView },
	mine: boolean,
	remaining: number,
}

local coins: { [number]: CoinView } = {}

local function makeCoinPart(payload: any): Part
	local scale = if payload.big then Config.Coin.BigScale else 1
	local d = Config.Coin.Diameter * scale
	local coin = visual({
		Name = "FallingCoin",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(Config.Coin.Thickness * scale, d, d),
		Material = Enum.Material.Neon,
		Color = if payload.big then Config.Coin.BigColor else Config.Coin.Color,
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
	local mine = payload.ownerId == player.UserId
	label(coin, if mine then "YOU" else payload.owner, if mine then Color3.fromRGB(120, 255, 160) else Color3.new(1, 1, 1), d * 0.5 + 1.5, 140)
	return coin
end

function TankView.addCoin(payload: any)
	if coins[payload.id] then
		return
	end
	local view: CoinView = {
		payload = payload,
		tracks = {},
		mine = payload.ownerId == player.UserId,
		remaining = #payload.tracks,
	}
	for _, t in payload.tracks do
		table.insert(view.tracks, { data = t, part = nil, landed = false, nextEvent = 1 })
	end
	coins[payload.id] = view
end

local FX = Config.GimmickFx
local ringFlash: { [number]: number } = {} -- リング番号 → 光り始めた時刻
local prismFlash: { [number]: number } = {}

local function onEvent(view: CoinView, ev: any, pos: Vector3)
	local now = workspace:GetServerTimeNow()
	if ev.kind == "ring" then
		local ring = Config.Rings[ev.index]
		local center = TankSim.ringCenter(ev.index, now)
		local flow = TankSim.ringFlow(ev.index, now)
		ringFlash[ev.index] = os.clock()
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
		prismFlash[ev.index] = os.clock()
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
				end
			end
		end
		if view.remaining <= 0 then
			coins[id] = nil
		end
	end
end

-- ===== 毎フレーム =====

local water: BasePart? = nil
task.spawn(function()
	local worldFolder = workspace:WaitForChild("AquaWorld", 30)
	water = worldFolder and worldFolder:WaitForChild("Water", 30) :: BasePart?
end)

local feverWasOn = false

RunService.Heartbeat:Connect(function()
	local now = workspace:GetServerTimeNow()
	local clock = os.clock()

	for i, view in plates do
		local p = Config.Plates[i]
		local pos = TankSim.platePos(i, now)
		local visible, fade = TankSim.plateVisible(i, now)
		local scale = if visible then fade else 0
		local yaw = CFrame.Angles(0, clock * 0.5, 0)
		view.disc.CFrame = CFrame.new(pos + Vector3.new(0, 0.1, 0)) * yaw * FLAT
		view.rim.CFrame = CFrame.new(pos) * yaw * FLAT
		view.disc.Transparency = 1 - scale
		view.rim.Transparency = 1 - scale
		view.light.Enabled = scale > 0
		view.gui.Enabled = scale > 0
		if p.kind == "rainbow" then
			local c = Color3.fromHSV((clock * 0.4) % 1, 0.8, 1)
			view.rim.Color = c
			view.light.Color = c
			local t = view.gui:FindFirstChild("Text") :: TextLabel?
			if t then
				t.TextColor3 = c
			end
		end
	end

	for i, view in rings do
		local ring = Config.Rings[i]
		local center = TankSim.ringCenter(i, now)
		local base = CFrame.new(center) * CFrame.Angles(0, clock * 0.8 * (if ring.speed >= 0 then -1 else 1), 0)
		-- コインがくぐった直後は、白く光ってふくらむ
		local flash = 0
		local started = ringFlash[i]
		if started then
			local t = (clock - started) / FX.FlashSeconds
			if t >= 1 then
				ringFlash[i] = nil
			else
				flash = math.sin(t * math.pi)
			end
		end
		local grow = 1 + FX.FlashScale * flash
		local color = ring.color:Lerp(Color3.new(1, 1, 1), flash * 0.8)
		for k, part in view.parts do
			local offset = view.offsets[k]
			part.CFrame = base * (offset - offset.Position) + base:VectorToWorldSpace(offset.Position * grow)
			part.Color = color
		end
	end

	for i, part in prisms do
		local center = TankSim.prismCenter(i, now)
		local flash = 0
		local started = prismFlash[i]
		if started then
			local t = (clock - started) / FX.FlashSeconds
			if t >= 1 then
				prismFlash[i] = nil
			else
				flash = math.sin(t * math.pi)
			end
		end
		local spin = clock * (1 + flash * 4)
		part.CFrame = CFrame.new(center) * CFrame.Angles(spin * 0.9, spin * 1.3, math.rad(45))
		part.Size = Vector3.one * Config.Prisms[i].radius * 1.3 * (1 + 0.5 * flash)
		part.Color = Color3.fromHSV((clock * 0.3 + i * 0.4) % 1, 0.35 * (1 - flash), 1)
	end

	updateCoins(now)

	-- フィーバー（ゴールド皿）: 水槽が黄金に光る
	local w = water
	if w then
		local feverOn = now < FeverValue.Value
		if feverOn then
			local pulse = 0.5 + 0.5 * math.sin(clock * 6)
			w.Color = Config.Tank.WaterColor:Lerp(Config.Tank.FeverColor, 0.6 + 0.4 * pulse)
			w.Transparency = Config.Tank.WaterTransparency - 0.1 * pulse
		elseif feverWasOn then
			w.Color = Config.Tank.WaterColor
			w.Transparency = Config.Tank.WaterTransparency
		end
		feverWasOn = feverOn
	end
end)

return TankView
