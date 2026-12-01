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
local JackpotValue = State:WaitForChild("Jackpot") :: IntValue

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
	local gui = label(rim, p.label, p.color, 3, if p.takeAll then 170 else 110)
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
	nextGlint: number,
}

type CoinView = {
	payload: any,
	tracks: { CoinTrackView },
	mine: boolean,
	remaining: number,
}

local coins: { [number]: CoinView } = {}
local GLINT = Config.Glint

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
	-- 来場者 NPC のコインには名前を出さない
	if not payload.npc then
		label(coin, if mine then "YOU" else payload.owner, if mine then Color3.fromRGB(120, 255, 160) else Color3.new(1, 1, 1), d * 0.5 + 1.5, 140)
	end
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

local FX = Config.GimmickFx
local ringFlash: { [number]: number } = {} -- リング番号 → 光り始めた時刻
local prismFlash: { [number]: number } = {}

-- 自分のコインで、まだ沈んでいるものの「底までの高さ」と「着地までの秒数」
function TankView.myCoins(): { { height: number, eta: number } }
	local list = {}
	local now = workspace:GetServerTimeNow()
	for _, view in coins do
		if view.mine then
			local tt = now - view.payload.t0
			for _, tv in view.tracks do
				if not tv.landed then
					local pos = TankSim.sample(tv.data, tt)
					if pos then
						table.insert(list, { height = pos.Y - TankSim.floorY(), eta = tv.data.land - tt })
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
				end
			end
		end
		if view.remaining <= 0 then
			coins[id] = nil
		end
	end
end

-- 底に溜まっているコインも、ときどきどれか 1 枚がキランと光る
task.spawn(function()
	local worldFolder = workspace:WaitForChild("AquaWorld", 30)
	local pile = worldFolder and worldFolder:WaitForChild("CoinPile", 30)
	if not pile then
		return
	end
	while true do
		task.wait(GLINT.PileInterval)
		local list = pile:GetChildren()
		if #list > 0 then
			local coin = list[math.random(1, #list)]
			local cam = workspace.CurrentCamera
			if coin:IsA("BasePart") and (coin.Position - cam.CFrame.Position).Magnitude < GLINT.PileMaxDistance then
				Effects.glint(coin, coin.Size.Y * GLINT.SizeScale, GLINT.Color, GLINT.Seconds)
			end
		end
	end
end)

-- ===== 毎フレーム =====

local water: BasePart? = nil
local tankLights: { PointLight } = {}
task.spawn(function()
	local worldFolder = workspace:WaitForChild("AquaWorld", 30)
	water = worldFolder and worldFolder:WaitForChild("Water", 30) :: BasePart?
	if worldFolder then
		for _, d in worldFolder:GetChildren() do
			if string.sub(d.Name, 1, 9) == "TankLight" then
				local light = d:FindFirstChildOfClass("PointLight")
				if light then
					table.insert(tankLights, light)
				end
			end
		end
	end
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
		if p.takeAll then
			-- 中央の皿は金色に脈打って目立たせる
			local pulse = 0.5 + 0.5 * math.sin(clock * 4)
			view.rim.Color = p.color:Lerp(Color3.new(1, 1, 1), pulse * 0.6)
			view.light.Brightness = 2 + pulse * 3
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

	-- JACKPOT が増えるほど、水が金色を帯びて明かりが強くなる
	local glow = Config.JackpotGlow
	local level = math.clamp((JackpotValue.Value - Config.Jackpot.Initial) / glow.Full, 0, 1)
	for _, light in tankLights do
		light.Brightness = Config.Tank.LightBrightness * (1 + glow.LightBoost * level)
	end

	-- フィーバー（中央の皿で総取り）: 水槽が黄金に光る
	local w = water
	if w then
		local feverOn = now < FeverValue.Value
		if feverOn then
			local pulse = 0.5 + 0.5 * math.sin(clock * 6)
			w.Color = Config.Tank.WaterColor:Lerp(Config.Tank.FeverColor, 0.6 + 0.4 * pulse)
			w.Transparency = Config.Tank.WaterTransparency - 0.1 * pulse
		else
			w.Color = Config.Tank.WaterColor:Lerp(glow.Color, glow.WaterMix * level)
			if feverWasOn then
				w.Transparency = Config.Tank.WaterTransparency
			end
		end
		feverWasOn = feverOn
	end
end)

return TankView
