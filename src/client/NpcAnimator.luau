--[[
	NpcAnimator: 来場者 NPC の手足を動かす（自分の画面だけで計算。アニメーションのアセットは使わない）。
	  - 歩いているとき: 腕と脚を交互に振る
	  - 見上げているとき（LookUp 属性）: 頭を上に向ける
	  - コインを投げた直後（Throw 属性が変わったとき）: 右腕を振り上げる
	  - ジャックポットのとき（CheerUntil 属性が変わったとき）: 両手を上げて振る
	Motor6D.Transform は、関節を C0 の位置を中心に回すための値。
]]

local RunService = game:GetService("RunService")

local NpcAnimator = {}

local THROW_SECONDS = 0.6
local CHEER_SECONDS = 3

type Rig = {
	root: BasePart,
	neck: Motor6D?,
	leftShoulder: Motor6D?,
	rightShoulder: Motor6D?,
	leftHip: Motor6D?,
	rightHip: Motor6D?,
	phase: number,
	-- 属性が「変わった」瞬間を、この画面の時計で覚えておく
	throwValue: any,
	throwAt: number,
	cheerValue: any,
	cheerAt: number,
}

local rigs: { [Model]: Rig } = {}

local function findMotor(model: Model, name: string): Motor6D?
	local m = model:FindFirstChild(name, true)
	return if m and m:IsA("Motor6D") then m else nil
end

local function addRig(model: Model)
	local root = model:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not root then
		return
	end
	rigs[model] = {
		root = root,
		neck = findMotor(model, "Neck"),
		leftShoulder = findMotor(model, "Left Shoulder"),
		rightShoulder = findMotor(model, "Right Shoulder"),
		leftHip = findMotor(model, "Left Hip"),
		rightHip = findMotor(model, "Right Hip"),
		phase = math.random() * math.pi * 2,
		-- 入ったときにすでに付いていた属性では動かさない
		throwValue = model:GetAttribute("Throw"),
		throwAt = -100,
		cheerValue = model:GetAttribute("CheerUntil"),
		cheerAt = -100,
	}
end

task.spawn(function()
	local folder = workspace:WaitForChild("AquaNpcs", 30)
	if not folder then
		return
	end
	folder.ChildAdded:Connect(function(child)
		if child:IsA("Model") then
			task.spawn(addRig, child)
		end
	end)
	folder.ChildRemoved:Connect(function(child)
		rigs[child :: Model] = nil
	end)
	for _, child in folder:GetChildren() do
		if child:IsA("Model") then
			task.spawn(addRig, child)
		end
	end
end)

local function setAngle(motor: Motor6D?, x: number, z: number?)
	if motor then
		motor.Transform = CFrame.Angles(x, 0, z or 0)
	end
end

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for model, rig in rigs do
		if not model.Parent then
			rigs[model] = nil
			continue
		end
		local v = rig.root.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		local walk = math.clamp(speed / 8, 0, 1)
		local swing = math.sin(t * 9 + rig.phase) * 0.9 * walk
		local breathe = math.sin(t * 1.5 + rig.phase) * 0.04

		local throwValue = model:GetAttribute("Throw")
		if throwValue ~= rig.throwValue then
			rig.throwValue = throwValue
			rig.throwAt = t
		end
		local cheerValue = model:GetAttribute("CheerUntil")
		if cheerValue ~= rig.cheerValue then
			rig.cheerValue = cheerValue
			rig.cheerAt = t
		end
		local throwT = t - rig.throwAt

		if t - rig.cheerAt < CHEER_SECONDS then
			local wave = math.sin(t * 10 + rig.phase) * 0.3
			setAngle(rig.leftShoulder, math.pi * 0.95 + wave, -0.2)
			setAngle(rig.rightShoulder, math.pi * 0.95 - wave, 0.2)
		elseif throwT < THROW_SECONDS then
			setAngle(rig.leftShoulder, -swing + breathe)
			setAngle(rig.rightShoulder, 2.6 * math.sin(throwT / THROW_SECONDS * math.pi))
		else
			setAngle(rig.leftShoulder, -swing + breathe)
			setAngle(rig.rightShoulder, swing + breathe)
		end
		setAngle(rig.leftHip, swing)
		setAngle(rig.rightHip, -swing)
		setAngle(rig.neck, if model:GetAttribute("LookUp") then 0.7 else breathe)
	end
end)

return NpcAnimator
