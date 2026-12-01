--[[
	AimController: 投下デッキでの照準と投下。
	  - マウス（スマホはタップ位置）の先の「水面」に照準の輪を出す
	  - クリック / タップでその位置にコインを投げる（サーバーが確認して 1 枚消費）
	  - 照準ガイド（Game Pass）持ちは、TankSim で軌道を先に計算して予測線と着地点を表示する
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local TankSim = require(ReplicatedStorage.Shared.TankSim)
local Effects = require(script.Parent.Effects)
local Hud = require(script.Parent.Hud)

local player = Players.LocalPlayer
local ActionFunction = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Action") :: RemoteFunction

local AimController = {}

local tankK = 1 -- いま立っているデッキの水槽
local GUIDE_DOTS = 60
local GUIDE_INTERVAL = 0.15

local active = false
local aimPoint: Vector3? = nil
local throwing = false
local lastThrowClock = 0

local folder = Instance.new("Folder")
folder.Name = "ACD_Aim"
folder.Parent = workspace

local function visual(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = folder
	return p
end

local FLAT = CFrame.Angles(0, 0, math.rad(90))

local marker = visual({
	Name = "AimMarker",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(0.3, 4, 4),
	Color = Color3.fromRGB(120, 255, 200),
	Transparency = 1,
})
local markerInner = visual({
	Name = "AimDot",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(0.35, 1.2, 1.2),
	Color = Color3.new(1, 1, 1),
	Transparency = 1,
})
local beamTop = Instance.new("Attachment")
beamTop.Parent = marker
local beam = Instance.new("Beam")
beam.Attachment0 = beamTop
beam.Width0 = 0.4
beam.Width1 = 0.4
beam.FaceCamera = true
beam.LightEmission = 1
beam.Color = ColorSequence.new(Color3.fromRGB(120, 255, 200))
beam.Transparency = NumberSequence.new(0.2, 0.9)
beam.Enabled = false
beam.Parent = marker

-- まとめて投げるときの、2 枚目以降が入るあたりの小さな印
local extraMarkers: { Part } = {}
for i = 1, 4 do
	extraMarkers[i] = visual({
		Name = "AimExtra",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 1.6, 1.6),
		Color = Color3.fromRGB(120, 255, 200),
		Transparency = 1,
	})
end

-- 予測線の点
local dots: { Part } = {}
for i = 1, GUIDE_DOTS do
	dots[i] = visual({
		Name = "GuideDot",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.7,
		Color = Color3.fromRGB(150, 255, 220),
		Transparency = 1,
	})
end
local landMarker = visual({
	Name = "GuideLand",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(0.3, 3.5, 3.5),
	Color = Color3.fromRGB(255, 255, 255),
	Transparency = 1,
})

local function hideGuide()
	for _, d in dots do
		d.Transparency = 1
	end
	landMarker.Transparency = 1
end

local function hideMarker()
	marker.Transparency = 1
	markerInner.Transparency = 1
	for _, m in extraMarkers do
		m.Transparency = 1
	end
	beam.Enabled = false
	hideGuide()
end

-- 画面の点 → 水面（y = 水槽のてっぺん）との交点
local function rayToSurface(ray: Ray): Vector3?
	local dir = ray.Direction
	if dir.Y >= -0.01 then
		return nil
	end
	local center = TankSim.center(tankK)
	local topY = TankSim.topY(tankK)
	local aimRadius = TankSim.radius(tankK) - 4
	local t = (topY - ray.Origin.Y) / dir.Y
	local hit = ray.Origin + dir * t
	local flat = Vector3.new(hit.X - center.X, 0, hit.Z - center.Z)
	if flat.Magnitude > aimRadius then
		-- 少しはみ出しただけなら内側に寄せる
		if flat.Magnitude > aimRadius + 12 then
			return nil
		end
		flat = flat.Unit * aimRadius
	end
	return Vector3.new(center.X + flat.X, topY, center.Z + flat.Z)
end

local function throwAt(point: Vector3)
	if throwing or os.clock() - lastThrowClock < Config.ThrowCooldown then
		return
	end
	throwing = true
	lastThrowClock = os.clock()
	task.spawn(function()
		local ok, msg = ActionFunction:InvokeServer(
			"throw",
			point.X,
			point.Z,
			{ gold = Hud.isGoldSelected(), count = Hud.getThrowCount() }
		)
		throwing = false
		if ok then
			Effects.play("Throw")
			Effects.shake(Config.Shake.Throw)
		elseif msg then
			Hud.toast(msg, Color3.fromRGB(255, 90, 90))
			Effects.play("Error")
		end
	end)
end

-- ===== 予測線（照準ガイド） =====

local lastGuide = 0

local function updateGuide(point: Vector3)
	local snap = Hud.getSnap()
	if not snap or not snap.aimSeed or not (snap.passes and snap.passes.AimGuide) then
		hideGuide()
		return
	end
	if os.clock() - lastGuide < GUIDE_INTERVAL then
		return
	end
	lastGuide = os.clock()
	local big = Hud.isGoldSelected()
	local tracks = TankSim.simulate({
		tank = tankK,
		seed = snap.aimSeed,
		x = point.X,
		z = point.Z,
		t0 = workspace:GetServerTimeNow() + player:GetNetworkPing(),
		big = big,
	})
	local main = tracks[1]
	local pts = main.points
	local step = math.max(1, math.floor(#pts / GUIDE_DOTS))
	local n = 0
	for i = 1, #pts, step do
		n += 1
		if n > GUIDE_DOTS then
			break
		end
		dots[n].Position = pts[i]
		dots[n].Transparency = 0.2
	end
	for i = n + 1, GUIDE_DOTS do
		dots[i].Transparency = 1
	end
	local hit = main.plate ~= nil
	landMarker.CFrame = CFrame.new(main.landPos + Vector3.new(0, 0.4, 0)) * FLAT
	landMarker.Color = if hit then Color3.fromRGB(80, 255, 120) else Color3.fromRGB(255, 120, 120)
	landMarker.Transparency = 0.1
end

-- ===== 入力 =====

local function onTap(screenPos: Vector2)
	if not active then
		return
	end
	local ray = workspace.CurrentCamera:ScreenPointToRay(screenPos.X, screenPos.Y)
	local point = rayToSurface(ray)
	if point then
		aimPoint = point
		throwAt(point)
	end
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		onTap(Vector2.new(input.Position.X, input.Position.Y))
	end
end)

UserInputService.TouchTapInWorld:Connect(function(position, processedByUI)
	if not processedByUI then
		onTap(position)
	end
end)

-- tank: 立っているデッキの水槽の番号
function AimController.setActive(on: boolean, tank: number?)
	active = on
	if tank then
		tankK = tank
	end
	if not on then
		aimPoint = nil
		hideMarker()
	end
end

RunService.RenderStepped:Connect(function()
	if not active then
		return
	end
	local point = aimPoint
	-- マウスがあるときはマウスの先を追う（タッチ端末は最後にタップした位置）
	if UserInputService.MouseEnabled then
		local m = UserInputService:GetMouseLocation()
		point = rayToSurface(workspace.CurrentCamera:ViewportPointToRay(m.X, m.Y))
		aimPoint = point
	end
	if not point then
		hideMarker()
		return
	end
	local pulse = 1 + 0.15 * math.sin(os.clock() * 6)
	local size = (if Hud.isGoldSelected() then Config.Coin.Diameter * Config.Coin.BigScale else Config.Coin.Diameter) + 1.5
	marker.Size = Vector3.new(0.3, size * pulse, size * pulse)
	marker.CFrame = CFrame.new(point + Vector3.new(0, 0.2, 0)) * FLAT
	marker.Color = if Hud.isGoldSelected() then Config.Coin.BigColor else Color3.fromRGB(120, 255, 200)
	marker.Transparency = 0.3
	markerInner.CFrame = CFrame.new(point + Vector3.new(0, 0.3, 0)) * FLAT
	markerInner.Transparency = 0
	local n = if Hud.isGoldSelected() then 1 else Hud.getThrowCount()
	for i, m in extraMarkers do
		if i <= n - 1 then
			local angle = (i - 1) / (n - 1) * math.pi * 2 + os.clock() * 0.8
			local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * Config.MultiSpread
			m.CFrame = CFrame.new(point + offset + Vector3.new(0, 0.25, 0)) * FLAT
			m.Transparency = 0.35
		else
			m.Transparency = 1
		end
	end
	updateGuide(point)
end)

return AimController
