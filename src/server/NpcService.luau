--[[
	NpcService: 広場をにぎやかにする来場者 NPC。

	■ 方針（大事）
	  本物のプレイヤーのふりはさせない。名前は出さず、当たりの速報・ランキング・JACKPOT には一切関わらない。
	  NPC が投げるコインは見た目だけ（CoinService.npcThrow）。

	■ 体のつくり
	  Part を組み合わせた R6 型の人形（画像やモデルのアセットなし）。
	  関節は Motor6D。手足を振るアニメーションはクライアント（NpcAnimator）が Transform を動かして描く。

	■ 行動
	  歩き回る → ときどき水槽のそばで見上げる → ときどきワープパッドからデッキへ上がってコインを投げる。
	  プレイヤーがジャックポットを当てると、近くの NPC はバンザイして跳ねる。
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local TankSim = require(ReplicatedStorage.Shared.TankSim)
local CoinService = require(script.Parent.CoinService)

local NpcService = {}

local NPC = Config.Npc
local rng = Random.new()
local npcs: { Model } = {}
local world: any = nil
local collisionGroup = "Default"

local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

local function newPart(model: Model, name: string, size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CollisionGroup = collisionGroup
	p.Parent = model
	return p
end

local function joint(name: string, part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame)
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = c0
	m.C1 = c1
	m.Parent = part0
end

local function buildNpc(index: number): Model
	local model = Instance.new("Model")
	model.Name = "Visitor" .. index
	local skin = pick(NPC.SkinColors)
	local shirt = pick(NPC.ShirtColors)
	local pants = pick(NPC.PantsColors)

	local root = newPart(model, "HumanoidRootPart", Vector3.new(2, 2, 1), Color3.new(1, 1, 1))
	root.Transparency = 1
	root.CanCollide = true
	local torso = newPart(model, "Torso", Vector3.new(2, 2, 1), shirt)
	torso.CanCollide = true
	local head = newPart(model, "Head", Vector3.new(2, 1, 1), skin)
	head.CanCollide = true
	local headMesh = Instance.new("SpecialMesh")
	headMesh.MeshType = Enum.MeshType.Head
	headMesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	headMesh.Parent = head
	local leftArm = newPart(model, "Left Arm", Vector3.new(1, 2, 1), skin)
	local rightArm = newPart(model, "Right Arm", Vector3.new(1, 2, 1), skin)
	local leftLeg = newPart(model, "Left Leg", Vector3.new(1, 2, 1), pants)
	local rightLeg = newPart(model, "Right Leg", Vector3.new(1, 2, 1), pants)

	-- 袖（シャツの色）
	for _, arm in { leftArm, rightArm } do
		local sleeve = newPart(model, "Sleeve", Vector3.new(1.05, 0.8, 1.05), shirt)
		local w = Instance.new("WeldConstraint")
		sleeve.CFrame = arm.CFrame * CFrame.new(0, 0.6, 0)
		w.Part0 = arm
		w.Part1 = sleeve
		w.Parent = sleeve
	end

	-- 関節（肩・股は上端を回転の中心にする）
	joint("RootJoint", root, torso, CFrame.new(), CFrame.new())
	joint("Neck", torso, head, CFrame.new(0, 1, 0), CFrame.new(0, -0.5, 0))
	joint("Left Shoulder", torso, leftArm, CFrame.new(-1.5, 1, 0), CFrame.new(0, 1, 0))
	joint("Right Shoulder", torso, rightArm, CFrame.new(1.5, 1, 0), CFrame.new(0, 1, 0))
	joint("Left Hip", torso, leftLeg, CFrame.new(-0.5, -1, 0), CFrame.new(0, 1, 0))
	joint("Right Hip", torso, rightLeg, CFrame.new(0.5, -1, 0), CFrame.new(0, 1, 0))

	-- 目（小さな黒い玉）
	for _, side in { -0.25, 0.25 } do
		local eye = newPart(model, "Eye", Vector3.new(0.18, 0.18, 0.1), Color3.fromRGB(20, 20, 30))
		eye.Shape = Enum.PartType.Ball
		eye.CFrame = head.CFrame * CFrame.new(side, 0.1, -0.6)
		local w = Instance.new("WeldConstraint")
		w.Part0 = head
		w.Part1 = eye
		w.Parent = eye
	end

	-- ときどき帽子をかぶっている
	if rng:NextNumber() < 0.5 then
		local hat = newPart(model, "Hat", Vector3.new(0.6, 1.7, 1.7), pick(NPC.ShirtColors))
		hat.Shape = Enum.PartType.Cylinder
		hat.CFrame = head.CFrame * CFrame.new(0, 0.75, 0) * CFrame.Angles(0, 0, math.rad(90))
		local w = Instance.new("WeldConstraint")
		w.Part0 = head
		w.Part1 = hat
		w.Parent = hat
	end

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R6
	hum.WalkSpeed = NPC.WalkSpeed
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None -- 名前や体力バーは出さない
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.Parent = model

	model.PrimaryPart = root
	return model
end

-- どれかの水槽のまわり（観覧位置から外側の帯）のランダムな地点
local function randomFloorPoint(): Vector3
	local k = rng:NextInteger(1, TankSim.count())
	local c = TankSim.center(k)
	local r = TankSim.viewRadius(k) + rng:NextNumber() * NPC.AreaBand
	local a = rng:NextNumber() * math.pi * 2
	return Vector3.new(c.X + math.cos(a) * r, 3, c.Z + math.sin(a) * r)
end

local function walkTo(hum: Humanoid, target: Vector3)
	hum:MoveTo(target)
	local done = false
	local conn = hum.MoveToFinished:Connect(function()
		done = true
	end)
	local deadline = os.clock() + 12
	while not done and os.clock() < deadline do
		task.wait(0.2)
	end
	conn:Disconnect()
end

local function faceTank(model: Model, k: number)
	local c = TankSim.center(k)
	local root = model.PrimaryPart :: BasePart
	local pos = root.Position
	model:PivotTo(CFrame.lookAt(pos, Vector3.new(c.X, pos.Y, c.Z)))
end

-- いちばん近い水槽のそばで見上げる
local function watchTank(model: Model, hum: Humanoid)
	local root = model.PrimaryPart :: BasePart
	local k = TankSim.nearest(root.Position)
	local c = TankSim.center(k)
	local a = rng:NextNumber() * math.pi * 2
	local r = TankSim.viewRadius(k) + rng:NextNumber() * 8
	walkTo(hum, Vector3.new(c.X + math.cos(a) * r, 3, c.Z + math.sin(a) * r))
	faceTank(model, k)
	model:SetAttribute("LookUp", true)
	task.wait(NPC.WatchMin + (NPC.WatchMax - NPC.WatchMin) * rng:NextNumber())
	model:SetAttribute("LookUp", false)
end

-- いちばん近い水槽のデッキへ上がって、見た目だけのコインを投げ、地上へ戻って見上げる
local function throwCoin(model: Model, hum: Humanoid)
	local root = model.PrimaryPart :: BasePart
	local k = TankSim.nearest(root.Position)
	local c = TankSim.center(k)
	walkTo(hum, world.tanks[k].upPad.Position + Vector3.new(rng:NextNumber() * 6 - 3, 2, rng:NextNumber() * 6 - 3))
	local a = rng:NextNumber() * math.pi * 2
	local inner, outer = TankSim.deckRadii(k)
	local mid = (inner + outer) / 2
	local deckPos = Vector3.new(c.X + math.cos(a) * mid, TankSim.topY(k) + 3, c.Z + math.sin(a) * mid)
	model:PivotTo(CFrame.lookAt(deckPos, Vector3.new(c.X, deckPos.Y, c.Z)))
	task.wait(NPC.DeckStay * (0.5 + rng:NextNumber()))
	model:SetAttribute("Throw", os.clock())
	-- 水面の、自分の前あたりをねらう
	local aimR = rng:NextNumber() * (TankSim.radius(k) - 10)
	local aimA = a + (rng:NextNumber() - 0.5) * 1.2
	CoinService.npcThrow(k, c.X + math.cos(aimA) * aimR, c.Z + math.sin(aimA) * aimR)
	task.wait(NPC.DeckStay)
	local viewPos = Vector3.new(c.X, 4, c.Z)
		+ Vector3.new(math.cos(a), 0, math.sin(a)) * (TankSim.viewRadius(k) + rng:NextNumber() * 6)
	model:PivotTo(CFrame.lookAt(viewPos, Vector3.new(c.X, viewPos.Y, c.Z)))
	model:SetAttribute("LookUp", true)
	task.wait(NPC.WatchMin + (NPC.WatchMax - NPC.WatchMin) * rng:NextNumber())
	model:SetAttribute("LookUp", false)
end

local function runNpc(model: Model)
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	while model.Parent do
		local roll = rng:NextNumber()
		if roll < NPC.ThrowChance then
			throwCoin(model, hum)
		elseif roll < NPC.ThrowChance + NPC.LookUpChance then
			watchTank(model, hum)
		else
			walkTo(hum, randomFloorPoint())
			task.wait(NPC.IdleMin + (NPC.IdleMax - NPC.IdleMin) * rng:NextNumber())
		end
	end
end

-- ジャックポットが出たら、近くの NPC がバンザイして跳ねる
function NpcService.cheer(pos: Vector3)
	for _, model in npcs do
		local root = model.PrimaryPart
		local hum = model:FindFirstChildOfClass("Humanoid")
		if root and hum and (Vector2.new(root.Position.X - pos.X, root.Position.Z - pos.Z)).Magnitude < NPC.CheerRadius then
			model:SetAttribute("CheerUntil", os.clock() + NPC.CheerSeconds)
			task.spawn(function()
				for _ = 1, 3 do
					hum.Jump = true
					task.wait(0.8)
				end
			end)
		end
	end
end

function NpcService.init(w, group: string)
	world = w
	collisionGroup = group -- プレイヤーとぶつからない
	local f = Instance.new("Folder")
	f.Name = "AquaNpcs"
	f.Parent = workspace
	for i = 1, NPC.Count do
		local model = buildNpc(i)
		model:PivotTo(CFrame.new(randomFloorPoint()))
		model.Parent = f
		local root = model.PrimaryPart :: BasePart
		pcall(function()
			root:SetNetworkOwner(nil) -- サーバーが動かす
		end)
		table.insert(npcs, model)
		task.delay(i * 0.7, runNpc, model)
	end
end

return NpcService
