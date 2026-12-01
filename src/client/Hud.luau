--[[
	Hud: 画面 UI をすべてコードで生成する（画像アセットなし。UICorner + UIStroke + UIGradient + 絵文字）。
	  - 上: JACKPOT（金色のパネル。数字がカウントアップする）
	  - 左上: 所持コイン 3 種（投下コイン / 超巨大ゴールドコイン + 使うスイッチ / 景品コイン）
	  - 左: メニュー（デイリー / ギフト / 転生 / 交換所 / ストア）
	  - 下: デッキへ / 地上へ ボタンと操作説明
	  - お知らせ（下からスライド）・大きな文字（ポップアップ）・他プレイヤーの当たり速報（バナー）

	■ 見た目の作り方
	  - パネル: 縦グラデーション + 上半分の白い「つや」 + 光る縁（縁にもグラデーションを付けてゆっくり回す）
	  - ボタン: 押すと縮み、マウスを乗せると少し大きくなる
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local Format = require(ReplicatedStorage.Shared.Format)
local Monetization = require(ReplicatedStorage.Shared.Monetization)
local Effects = require(script.Parent.Effects)

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local State = ReplicatedStorage:WaitForChild("State")
local ActionFunction = Remotes:WaitForChild("Action") :: RemoteFunction
-- 水槽ごとの JACKPOT（サーバーが State.Jackpot1 / 2 / 3 を作る）
local jackpotValues: { IntValue } = {}
for k = 1, #Config.Tanks do
	jackpotValues[k] = State:WaitForChild("Jackpot" .. k) :: IntValue
end
local currentTank = 1 -- 画面に出す水槽（いちばん近い水槽）

local Hud = {}

local FONT = Enum.Font.FredokaOne
local THEME = {
	PanelTop = Color3.fromRGB(30, 110, 170),
	PanelBottom = Color3.fromRGB(10, 30, 70),
	Stroke = Color3.fromRGB(140, 235, 255),
	StrokeAlt = Color3.fromRGB(200, 150, 255),
	Gold = Color3.fromRGB(255, 200, 60),
	Green = Color3.fromRGB(50, 205, 120),
	Red = Color3.fromRGB(255, 80, 100),
	Purple = Color3.fromRGB(150, 90, 255),
	Blue = Color3.fromRGB(40, 140, 255),
	Cyan = Color3.fromRGB(0, 190, 225),
	Pink = Color3.fromRGB(255, 100, 180),
	Teal = Color3.fromRGB(60, 230, 200),
	Grey = Color3.fromRGB(95, 110, 130),
	SubText = Color3.fromRGB(185, 225, 255),
	Text = Color3.new(1, 1, 1),
}

local snap: any = nil
local refreshCountButtonsRef: (() -> ())? = nil -- 投げる枚数パネルの更新（あとで作る）
local syncClock = os.clock()
local goldSelected = false
local mode = "floor"

-- 縁のグラデーション（毎フレーム回して光が流れて見えるようにする）
local spinningGradients: { UIGradient } = {}

-- ===== 部品を作るヘルパー =====

local function new(className: string, props: { [string]: any }): any
	local inst = Instance.new(className)
	local parent = props.Parent
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	inst.Parent = parent
	return inst
end

local function darker(c: Color3, f: number): Color3
	return Color3.new(c.R * f, c.G * f, c.B * f)
end

local function lighter(c: Color3, f: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), f)
end

-- 角丸 + 縦グラデーション + つや + 光る縁
local function decorate(obj: GuiObject, top: Color3, bottom: Color3, stroke: Color3, radius: number?, glow: boolean?)
	obj.BackgroundColor3 = Color3.new(1, 1, 1) -- UIGradient が色を掛け算するので白にしておく
	obj.BorderSizePixel = 0
	local corner = UDim.new(0, radius or 14)
	new("UICorner", { CornerRadius = corner, Parent = obj })
	local s = new("UIStroke", {
		Color = Color3.new(1, 1, 1),
		Thickness = if glow then 3 else 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = obj,
	})
	local sg = new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, stroke),
			ColorSequenceKeypoint.new(0.5, lighter(stroke, 0.7)),
			ColorSequenceKeypoint.new(1, stroke),
		}),
		Parent = s,
	})
	if glow then
		table.insert(spinningGradients, sg)
	end
	new("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = 90, Parent = obj })
	-- 上半分のつや
	local gloss = new("Frame", {
		Name = "Gloss",
		Size = UDim2.new(1, -6, 0.45, 0),
		Position = UDim2.fromOffset(3, 3),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.82,
		BorderSizePixel = 0,
		ZIndex = obj.ZIndex,
		Active = false,
		Parent = obj,
	})
	new("UICorner", { CornerRadius = corner, Parent = gloss })
	new("UIGradient", {
		Transparency = NumberSequence.new(0, 1),
		Rotation = 90,
		Parent = gloss,
	})
end

local function panel(props: { [string]: any }, glow: boolean?): Frame
	local f = new("Frame", props)
	decorate(f, THEME.PanelTop, THEME.PanelBottom, THEME.Stroke, 18, glow)
	return f
end

local function label(props: { [string]: any }): TextLabel
	props.BackgroundTransparency = 1
	props.Font = props.Font or FONT
	props.TextColor3 = props.TextColor3 or THEME.Text
	props.TextStrokeTransparency = props.TextStrokeTransparency or 0.5
	props.TextStrokeColor3 = props.TextStrokeColor3 or Color3.fromRGB(0, 20, 50)
	if props.TextScaled == nil then
		props.TextScaled = true
	end
	return new("TextLabel", props)
end

local function setButtonColor(btn: GuiObject, color: Color3)
	local grad = btn:FindFirstChildOfClass("UIGradient")
	local stroke = btn:FindFirstChildOfClass("UIStroke")
	if grad then
		grad.Color = ColorSequence.new(lighter(color, 0.15), darker(color, 0.55))
	end
	local sg = stroke and stroke:FindFirstChildOfClass("UIGradient")
	if sg then
		local edge = darker(color, 0.4)
		sg.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, edge),
			ColorSequenceKeypoint.new(0.5, lighter(color, 0.5)),
			ColorSequenceKeypoint.new(1, edge),
		})
	end
end

local function addPressAnimation(btn: GuiButton)
	local scale = new("UIScale", { Parent = btn })
	local hovering = false
	btn.MouseEnter:Connect(function()
		hovering = true
		Effects.play("Hover")
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1.06 }):Play()
	end)
	btn.MouseLeave:Connect(function()
		hovering = false
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play()
	end)
	btn.MouseButton1Down:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.06), { Scale = 0.9 }):Play()
	end)
	btn.MouseButton1Up:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Scale = if hovering then 1.06 else 1 })
			:Play()
	end)
end

local function button(props: { [string]: any }, color: Color3): TextButton
	props.Font = FONT
	props.TextScaled = true
	props.TextColor3 = THEME.Text
	props.TextStrokeTransparency = 0.3
	props.TextStrokeColor3 = darker(color, 0.3)
	props.AutoButtonColor = false
	local btn = new("TextButton", props)
	decorate(btn, color, darker(color, 0.55), darker(color, 0.4), 14)
	setButtonColor(btn, color)
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		Parent = btn,
	})
	addPressAnimation(btn)
	return btn
end

-- 丸いアイコン（絵文字 or 文字）
local function iconCircle(parent: GuiObject, size: number, color: Color3, glyph: string, pos: UDim2, anchor: Vector2?): Frame
	local c = new("Frame", {
		AnchorPoint = anchor or Vector2.new(0, 0.5),
		Position = pos,
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = (parent :: GuiObject).ZIndex + 1,
		Parent = parent,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = c })
	new("UIGradient", { Color = ColorSequence.new(lighter(color, 0.35), darker(color, 0.7)), Rotation = 90, Parent = c })
	new("UIStroke", { Color = lighter(color, 0.6), Thickness = 2, Parent = c })
	label({
		Size = UDim2.fromScale(0.8, 0.8),
		Position = UDim2.fromScale(0.1, 0.1),
		Text = glyph,
		ZIndex = c.ZIndex + 1,
		Parent = c,
	})
	return c
end

local function badge(parent: GuiObject): Frame
	local b = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0, 6),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = THEME.Red,
		Visible = false,
		ZIndex = 8,
		Parent = parent,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = b })
	new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Parent = b })
	label({ Size = UDim2.fromScale(1, 1), Text = "!", ZIndex = 9, Parent = b })
	return b
end

-- 数字をなめらかにカウントアップして表示する
type Counter = { set: (number) -> () }
local function counter(target: TextLabel, suffix: string?): Counter
	local value = new("NumberValue", { Value = 0 })
	local tween: Tween? = nil
	local lastShown = 0
	local lastTick = 0
	value.Changed:Connect(function(v)
		local shown = math.floor(v + 0.5)
		target.Text = Format.number(shown) .. (suffix or "")
		-- 数字が増えている間はチチチと鳴らす
		if shown > lastShown and os.clock() - lastTick >= Config.Audio.TickInterval then
			lastTick = os.clock()
			Effects.play("Tick", 1 + math.random() * 0.2)
		end
		lastShown = shown
	end)
	target.Text = "0" .. (suffix or "")
	return {
		set = function(n: number)
			if tween then
				tween:Cancel()
			end
			local diff = math.abs(n - value.Value)
			local t = TweenService:Create(
				value,
				TweenInfo.new(math.clamp(diff / 400, 0.2, 1.2), Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Value = n }
			)
			tween = t
			t:Play()
		end,
	}
end

-- サーバーに操作を送り、結果をお知らせに出す
local function act(action: string, a: any?, b: any?, c: any?): boolean
	Effects.play("Click")
	local ok, msg = ActionFunction:InvokeServer(action, a, b, c)
	if msg then
		Hud.toast(msg, if ok then THEME.Green else THEME.Red)
	end
	if ok then
		Effects.arpeggio()
	else
		Effects.play("Error")
	end
	return ok == true
end

-- ===== 画面の土台 =====

local gui = new("ScreenGui", {
	Name = "AquaCoinDropHud",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = player:WaitForChild("PlayerGui"),
})
local root = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = gui })
-- 画面が小さい端末（スマホ）では全体を縮小する
local rootScale = new("UIScale", { Parent = root })
local function updateScale()
	local vp = workspace.CurrentCamera.ViewportSize
	rootScale.Scale = math.clamp(math.min(vp.X / 1200, vp.Y / 780), 0.5, 1)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
updateScale()

-- ===== お知らせ・ポップアップ・バナー =====

local toastHolder = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -160),
	Size = UDim2.fromOffset(560, 220),
	BackgroundTransparency = 1,
	ZIndex = 30,
	Parent = root,
})
new("UIListLayout", {
	VerticalAlignment = Enum.VerticalAlignment.Bottom,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	Padding = UDim.new(0, 6),
	Parent = toastHolder,
})

function Hud.toast(text: string, color: Color3?)
	local c = color or THEME.Stroke
	local holder = new("Frame", { Size = UDim2.fromOffset(540, 46), BackgroundTransparency = 1, Parent = toastHolder })
	local f = new("Frame", {
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 30,
		Parent = holder,
	})
	decorate(f, Color3.fromRGB(20, 60, 110), Color3.fromRGB(8, 22, 50), c, 23)
	local dot = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = c,
		ZIndex = 31,
		Parent = f,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = dot })
	label({
		Size = UDim2.new(1, -54, 1, -12),
		Position = UDim2.fromOffset(38, 6),
		Text = text,
		ZIndex = 31,
		Parent = f,
	})
	TweenService:Create(f, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Position = UDim2.fromOffset(0, 0) }):Play()
	task.delay(3, function()
		local tween = TweenService:Create(f, TweenInfo.new(0.25), { Position = UDim2.fromOffset(0, 40) })
		tween:Play()
		tween.Completed:Wait()
		holder:Destroy()
	end)
end

function Hud.popup(text: string, color: Color3, size: number?)
	local l = label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.fromOffset(800, size or 80),
		TextColor3 = color,
		TextStrokeTransparency = 0,
		TextStrokeColor3 = darker(color, 0.25),
		Text = text,
		ZIndex = 40,
		Parent = root,
	})
	new("UIGradient", {
		Color = ColorSequence.new(Color3.new(1, 1, 1), lighter(color, 0.2)),
		Rotation = 90,
		Parent = l,
	})
	local scale = new("UIScale", { Scale = 0.3, Parent = l })
	TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(2.2, function()
		TweenService:Create(l, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		TweenService:Create(scale, TweenInfo.new(0.5), { Scale = 1.15 }):Play()
		task.wait(0.5)
		l:Destroy()
	end)
end

local bannerFrame = panel({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, -90),
	Size = UDim2.fromOffset(640, 58),
	ZIndex = 35,
	Parent = root,
}, true)
iconCircle(bannerFrame, 40, THEME.Gold, "🏆", UDim2.new(0, 10, 0.5, 0))
local bannerLabel = label({
	Size = UDim2.new(1, -76, 1, -14),
	Position = UDim2.fromOffset(62, 7),
	Text = "",
	ZIndex = 36,
	Parent = bannerFrame,
})
local bannerToken = 0

function Hud.banner(text: string, color: Color3)
	bannerToken += 1
	local token = bannerToken
	bannerLabel.Text = text
	bannerLabel.TextColor3 = color
	TweenService:Create(bannerFrame, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, 0, 0, 132) })
		:Play()
	task.delay(4.5, function()
		if token == bannerToken then
			TweenService:Create(bannerFrame, TweenInfo.new(0.3), { Position = UDim2.new(0.5, 0, 0, -90) }):Play()
		end
	end)
end

-- ===== JACKPOT（上） =====

local jackpotPanel = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 8),
	Size = UDim2.fromOffset(380, 112),
	Parent = root,
})
decorate(jackpotPanel, Color3.fromRGB(150, 95, 10), Color3.fromRGB(60, 30, 5), THEME.Gold, 22, true)
iconCircle(jackpotPanel, 64, THEME.Gold, "💰", UDim2.new(0, 14, 0.5, 0))
iconCircle(jackpotPanel, 64, THEME.Gold, "💰", UDim2.new(1, -14, 0.5, 0), Vector2.new(1, 0.5))
label({
	Position = UDim2.new(0, 90, 0, 8),
	Size = UDim2.new(1, -180, 0, 28),
	Text = "★ JACKPOT ★",
	TextColor3 = Color3.fromRGB(255, 225, 120),
	TextStrokeColor3 = Color3.fromRGB(80, 40, 0),
	Parent = jackpotPanel,
})
local jackpotLabel = label({
	Position = UDim2.new(0, 90, 0, 36),
	Size = UDim2.new(1, -180, 0, 52),
	Text = "0",
	TextColor3 = Color3.fromRGB(255, 250, 210),
	TextStrokeTransparency = 0,
	TextStrokeColor3 = Color3.fromRGB(90, 45, 0),
	Parent = jackpotPanel,
})
local jackpotTankLabel = label({
	Position = UDim2.new(0, 90, 1, -26),
	Size = UDim2.new(1, -180, 0, 18),
	Text = Config.Tanks[1].name,
	TextColor3 = Color3.fromRGB(255, 220, 150),
	TextStrokeTransparency = 0.8,
	Parent = jackpotPanel,
})
local jackpotScale = new("UIScale", { Parent = jackpotPanel })
local jackpotCounter = counter(jackpotLabel)

local lastJackpot: { number } = {}

-- いま見ている水槽の JACKPOT を表示する
local function showJackpot(pop: boolean)
	jackpotCounter.set(jackpotValues[currentTank].Value)
	jackpotTankLabel.Text = Config.Tanks[currentTank].name
	if pop then
		jackpotScale.Scale = 1.1
		TweenService:Create(jackpotScale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
end

for k, value in jackpotValues do
	lastJackpot[k] = value.Value
	value.Changed:Connect(function(n)
		-- 区切りの枚数を超えたらお知らせ（どの水槽でも）
		for _, milestone in Config.JackpotMilestones do
			if lastJackpot[k] < milestone and n >= milestone then
				Hud.banner(
					string.format("%s JACKPOT reached %s coins!", Config.Tanks[k].name, Format.number(milestone)),
					THEME.Gold
				)
				Effects.play("Fever", 0.8)
			end
		end
		lastJackpot[k] = n
		if k == currentTank then
			showJackpot(true)
		end
	end)
end
showJackpot(false)

-- いちばん近い水槽が変わったら呼ぶ（JACKPOT 表示と投下コストがその水槽のものになる）
local refreshCostRef: (() -> ())? = nil
function Hud.setTank(k: number)
	if Config.Tanks[k] and k ~= currentTank then
		currentTank = k
		showJackpot(true)
		if refreshCostRef then
			refreshCostRef()
		end
	end
end

-- ===== BGM のオン・オフ（右上） =====

local musicToggleCallback: ((boolean) -> ())? = nil
local musicOn = true
local musicButton = button({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 14),
	Size = UDim2.fromOffset(110, 44),
	Text = "🔊 BGM",
	Parent = root,
}, THEME.Blue)
musicButton.Activated:Connect(function()
	musicOn = not musicOn
	musicButton.Text = if musicOn then "🔊 BGM" else "🔇 BGM"
	setButtonColor(musicButton, if musicOn then THEME.Blue else THEME.Grey)
	Effects.play("Click")
	if musicToggleCallback then
		musicToggleCallback(musicOn)
	end
end)

function Hud.onMusicToggle(cb: (boolean) -> ())
	musicToggleCallback = cb
end

-- ===== 所持コイン（左上） =====

local wallet = new("Frame", {
	Position = UDim2.fromOffset(14, 14),
	Size = UDim2.fromOffset(280, 176),
	BackgroundTransparency = 1,
	Parent = root,
})
new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = wallet })

local function walletChip(order: number, color: Color3, glyph: string, title: string): (Frame, TextLabel)
	local chip = new("Frame", { LayoutOrder = order, Size = UDim2.fromOffset(280, 52), Parent = wallet })
	decorate(chip, Color3.fromRGB(25, 85, 140), Color3.fromRGB(10, 30, 65), color, 26)
	iconCircle(chip, 42, color, glyph, UDim2.new(0, 6, 0.5, 0))
	label({
		Position = UDim2.fromOffset(56, 5),
		Size = UDim2.fromOffset(130, 15),
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = lighter(color, 0.4),
		TextStrokeTransparency = 0.8,
		Parent = chip,
	})
	local value = label({
		Position = UDim2.fromOffset(56, 19),
		Size = UDim2.fromOffset(130, 28),
		Text = "0",
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = chip,
	})
	return chip, value
end

local tokensChip, tokensLabel = walletChip(1, Config.Coin.Color, "🎫", "DROP COINS")
local goldChip, goldLabel = walletChip(2, Config.Coin.BigColor, "🌟", "GIANT GOLD")
local _, prizeLabel = walletChip(3, THEME.Teal, "💎", "PRIZE COINS")
local tokensCounter = counter(tokensLabel)
local goldCounter = counter(goldLabel)
local prizeCounter = counter(prizeLabel)

-- 投下コインの「＋」（ストアを開く）
local getMore = button({
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0),
	Size = UDim2.fromOffset(40, 36),
	Text = "+",
	Parent = tokensChip,
}, THEME.Green)

-- 超巨大ゴールドコインを使うスイッチ
local switchTrack = new("TextButton", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -10, 0.5, 0),
	Size = UDim2.fromOffset(74, 32),
	Text = "",
	AutoButtonColor = false,
	BackgroundColor3 = THEME.Grey,
	Parent = goldChip,
})
new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = switchTrack })
new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Transparency = 0.4, Parent = switchTrack })
local switchText = label({
	Size = UDim2.new(1, -36, 1, 0),
	Position = UDim2.fromOffset(32, 0),
	Text = "OFF",
	ZIndex = switchTrack.ZIndex + 1,
	Parent = switchTrack,
})
local switchKnob = new("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 3, 0.5, 0),
	Size = UDim2.fromOffset(26, 26),
	BackgroundColor3 = Color3.new(1, 1, 1),
	ZIndex = switchTrack.ZIndex + 2,
	Parent = switchTrack,
})
new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = switchKnob })

local function refreshGoldToggle()
	local has = snap ~= nil and snap.goldCoins > 0
	if not has then
		goldSelected = false
	end
	local info = TweenInfo.new(0.18, Enum.EasingStyle.Quad)
	TweenService:Create(switchTrack, info, { BackgroundColor3 = if goldSelected then THEME.Gold else THEME.Grey }):Play()
	TweenService:Create(switchKnob, info, {
		Position = if goldSelected then UDim2.new(1, -29, 0.5, 0) else UDim2.new(0, 3, 0.5, 0),
	}):Play()
	switchText.Text = if goldSelected then "ON" else "OFF"
	switchText.Position = if goldSelected then UDim2.fromOffset(4, 0) else UDim2.fromOffset(32, 0)
end

switchTrack.Activated:Connect(function()
	Effects.play("Click")
	if not snap or snap.goldCoins <= 0 then
		Hud.toast("Get a Giant Gold Coin in the STORE!", THEME.Gold)
		goldSelected = false
	else
		goldSelected = not goldSelected
	end
	refreshGoldToggle()
	if refreshCountButtonsRef then
		refreshCountButtonsRef()
	end
end)

function Hud.isGoldSelected(): boolean
	return goldSelected
end

-- ===== 下のボタン =====

local bottomBar = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -18),
	Size = UDim2.fromOffset(600, 124),
	BackgroundTransparency = 1,
	Parent = root,
})
local hintPill = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0),
	Size = UDim2.fromOffset(520, 40),
	BackgroundColor3 = Color3.fromRGB(5, 20, 45),
	BackgroundTransparency = 0.35,
	Parent = bottomBar,
})
new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = hintPill })
new("UIStroke", { Color = THEME.Stroke, Thickness = 1.5, Transparency = 0.4, Parent = hintPill })
local hintLabel = label({
	Size = UDim2.new(1, -30, 1, -10),
	Position = UDim2.fromOffset(15, 5),
	Text = "",
	Parent = hintPill,
})
local mainButton = button({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 1),
	Size = UDim2.fromOffset(300, 70),
	Text = "▲ GO TO DECK",
	Parent = bottomBar,
}, THEME.Cyan)

mainButton.Activated:Connect(function()
	Effects.play("Warp")
	if mode == "deck" then
		ActionFunction:InvokeServer("toFloor")
	else
		ActionFunction:InvokeServer("toDeck")
	end
end)

-- 自分のコインの追跡（沈んでいる間だけ、画面の右に「あと何 m・何秒」）
local trackerPanel = panel({
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -16, 0.45, 0),
	Size = UDim2.fromOffset(230, 60),
	Visible = false,
	Parent = root,
})
label({
	Position = UDim2.fromOffset(12, 6),
	Size = UDim2.new(1, -24, 0, 22),
	Text = "YOUR COINS",
	TextColor3 = THEME.Gold,
	Parent = trackerPanel,
})
local trackerRows: { TextLabel } = {}
for i = 1, Config.CoinTrackerMax do
	trackerRows[i] = label({
		Position = UDim2.fromOffset(14, 30 + (i - 1) * 26),
		Size = UDim2.new(1, -28, 0, 22),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
		Parent = trackerPanel,
	})
end

function Hud.setCoinTracker(list: { { height: number, eta: number, tank: number } })
	local n = math.min(#list, Config.CoinTrackerMax)
	trackerPanel.Visible = n > 0
	trackerPanel.Size = UDim2.fromOffset(230, 40 + n * 26)
	for i, row in trackerRows do
		local item = list[i]
		if item and i <= n then
			row.Visible = true
			row.Text = string.format(
				"💰 %dm  ↓  %.1fs",
				math.floor(item.height * Config.MetersPerStud + 0.5),
				math.max(0, item.eta)
			)
		else
			row.Visible = false
		end
	end
end

-- 一度に投げる枚数（デッキにいるときだけ表示）
local throwCount = Config.ThrowCounts[1]
local countPanel = panel({
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -16, 1, -20),
	Size = UDim2.fromOffset(260, 150),
	Visible = false,
	Parent = root,
})
-- 今日の投入回数と、次に使う投下コイン
local throwsLabel = label({
	Position = UDim2.fromOffset(12, 92),
	Size = UDim2.new(1, -24, 0, 22),
	Text = "",
	Parent = countPanel,
})
local costLabel = label({
	Position = UDim2.fromOffset(12, 116),
	Size = UDim2.new(1, -24, 0, 22),
	Text = "",
	TextColor3 = THEME.SubText,
	Parent = countPanel,
})
label({
	Position = UDim2.fromOffset(12, 6),
	Size = UDim2.new(1, -24, 0, 24),
	Text = "COINS PER DROP",
	TextColor3 = THEME.SubText,
	Parent = countPanel,
})
local countRow = new("Frame", {
	Position = UDim2.fromOffset(12, 36),
	Size = UDim2.new(1, -24, 0, 50),
	BackgroundTransparency = 1,
	Parent = countPanel,
})
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 8),
	Parent = countRow,
})
local countButtons: { [number]: TextButton } = {}
local function refreshCountButtons()
	for n, b in countButtons do
		setButtonColor(b, if n == throwCount then THEME.Gold else THEME.Grey)
	end
	local used = if snap then snap.throwsToday or 0 else 0
	local over = used >= Config.DailyThrows
	throwsLabel.Text = string.format("Drops today: %d / %d", used, Config.DailyThrows)
	throwsLabel.TextColor3 = if over then THEME.Red else THEME.Text
	if goldSelected then
		costLabel.Text = "Uses 1 Giant Gold Coin"
		costLabel.TextColor3 = THEME.Gold
	else
		local cost = Economy.throwCost(throwCount, used) * Config.Tanks[currentTank].CostMult
		costLabel.Text = if over
			then string.format("x%d COST! Uses %d Drop Coins", Config.OverLimitCostMult, cost)
			else string.format("Uses %d Drop Coin%s", cost, if cost == 1 then "" else "s")
		costLabel.TextColor3 = if over then THEME.Red else THEME.SubText
	end
end
for _, n in Config.ThrowCounts do
	local b = button({
		Size = UDim2.new(1 / #Config.ThrowCounts, -6, 1, 0),
		Text = "x" .. n,
		Parent = countRow,
	}, THEME.Grey)
	b.Activated:Connect(function()
		Effects.play("Click")
		throwCount = n
		refreshCountButtons()
	end)
	countButtons[n] = b
end
refreshCountButtons()
refreshCountButtonsRef = refreshCountButtons
refreshCostRef = refreshCountButtons

function Hud.getThrowCount(): number
	return throwCount
end

function Hud.setMode(newMode: string)
	mode = newMode
	countPanel.Visible = newMode == "deck"
	if newMode == "deck" then
		hintLabel.Text = "👆 Click / tap the water to drop a coin!"
		mainButton.Text = "▼ GO DOWN"
		setButtonColor(mainButton, THEME.Pink)
		mainButton.Size = UDim2.fromOffset(220, 54)
	else
		hintLabel.Text = "🐠 Go up to the deck and drop a coin into the tank!"
		mainButton.Text = "▲ GO TO DECK"
		setButtonColor(mainButton, THEME.Cyan)
		mainButton.Size = UDim2.fromOffset(300, 70)
	end
end
Hud.setMode("floor")

-- ===== メニューとパネル =====

local panels: { [string]: Frame } = {}
local openName: string? = nil

local dimmer = new("TextButton", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(0, 10, 30),
	BackgroundTransparency = 1,
	Text = "",
	AutoButtonColor = false,
	Visible = false,
	ZIndex = 9,
	Parent = gui,
})

local function closePanels()
	for _, p in panels do
		p.Visible = false
	end
	openName = nil
	dimmer.Visible = false
end

local function openPanel(name: string)
	if openName == name then
		closePanels()
		return
	end
	closePanels()
	local p = panels[name]
	if p then
		p.Visible = true
		openName = name
		dimmer.Visible = true
		dimmer.BackgroundTransparency = 1
		TweenService:Create(dimmer, TweenInfo.new(0.2), { BackgroundTransparency = 0.55 }):Play()
		local scale = p:FindFirstChildOfClass("UIScale")
		if scale then
			scale.Scale = 0.8
			TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
	end
end

dimmer.Activated:Connect(closePanels)

local function makePanel(name: string, icon: string, title: string, size: Vector2, accent: Color3): Frame
	local p = panel({
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.fromOffset(size.X, size.Y),
		Visible = false,
		ZIndex = 10,
		Parent = root,
	}, true)
	new("UIScale", { Parent = p })
	-- ヘッダー帯
	local header = new("Frame", {
		Size = UDim2.new(1, 0, 0, 58),
		ZIndex = 11,
		Parent = p,
	})
	decorate(header, accent, darker(accent, 0.55), lighter(accent, 0.3), 18)
	iconCircle(header, 42, accent, icon, UDim2.new(0, 10, 0.5, 0))
	label({
		Position = UDim2.fromOffset(62, 9),
		Size = UDim2.new(1, -130, 0, 40),
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeColor3 = darker(accent, 0.3),
		ZIndex = 12,
		Parent = header,
	})
	local close = button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(42, 42),
		Text = "✕",
		ZIndex = 12,
		Parent = header,
	}, THEME.Red)
	close.Activated:Connect(function()
		Effects.play("Click")
		closePanels()
	end)
	panels[name] = p
	return p
end

-- 左のメニュー（絵文字アイコン付きの四角いボタン）
local menu = new("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 14, 0.62, 0),
	Size = UDim2.fromOffset(180, 390),
	BackgroundTransparency = 1,
	Parent = root,
})
new("UIGridLayout", {
	CellSize = UDim2.fromOffset(84, 84),
	CellPadding = UDim2.fromOffset(10, 10),
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = menu,
})

local menuOrder = 0
local function menuButton(icon: string, text: string, color: Color3, panelName: string): Frame
	menuOrder += 1
	local b = new("TextButton", { LayoutOrder = menuOrder, Text = "", AutoButtonColor = false, Parent = menu })
	decorate(b, color, darker(color, 0.5), lighter(color, 0.3), 18)
	addPressAnimation(b)
	label({
		Position = UDim2.fromScale(0.15, 0.06),
		Size = UDim2.fromScale(0.7, 0.58),
		Text = icon,
		ZIndex = b.ZIndex + 1,
		Parent = b,
	})
	label({
		Position = UDim2.new(0, 4, 0.66, 0),
		Size = UDim2.new(1, -8, 0.28, 0),
		Text = text,
		TextStrokeColor3 = darker(color, 0.3),
		TextStrokeTransparency = 0.2,
		ZIndex = b.ZIndex + 1,
		Parent = b,
	})
	b.Activated:Connect(function()
		Effects.play("Click")
		openPanel(panelName)
	end)
	return badge(b)
end

local dailyBadge = menuButton("📅", "DAILY", THEME.Gold, "Daily")
local giftBadge = menuButton("🎁", "GIFTS", THEME.Green, "Gifts")
local rebirthBadge = menuButton("🔄", "REBIRTH", THEME.Purple, "Rebirth")
local missionBadge = menuButton("📋", "MISSIONS", THEME.Teal, "Missions")
menuButton("📖", "BOOK", THEME.Cyan, "Book")
menuButton("🐠", "SHOP", THEME.Pink, "Shop")
menuButton("🛒", "STORE", THEME.Blue, "Store")

getMore.Activated:Connect(function()
	Effects.play("Click")
	openPanel("Store")
end)

function Hud.openShop()
	if openName ~= "Shop" then
		openPanel("Shop")
	end
end

-- 中身の行（角丸の半透明の帯）
local function rowFrame(parent: Instance, props: { [string]: any }): Frame
	props.BackgroundColor3 = Color3.fromRGB(5, 25, 55)
	props.BackgroundTransparency = 0.25
	props.ZIndex = 11
	props.Parent = parent
	local f = new("Frame", props)
	new("UICorner", { CornerRadius = UDim.new(0, 14), Parent = f })
	new("UIStroke", { Color = THEME.Stroke, Transparency = 0.7, Thickness = 1.5, Parent = f })
	return f
end

-- ----- デイリー -----

local dailyPanel = makePanel("Daily", "📅", "DAILY LOGIN BONUS", Vector2.new(500, 360), THEME.Gold)
local dailyInfo = label({
	Position = UDim2.fromOffset(20, 70),
	Size = UDim2.new(1, -40, 0, 34),
	Text = "",
	ZIndex = 11,
	Parent = dailyPanel,
})
local streakDots: { Frame } = {}
for i = 1, Config.StreakEvery do
	local d = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, (i - (Config.StreakEvery + 1) / 2) * 130, 0, 112),
		Size = UDim2.fromOffset(112, 92),
		ZIndex = 11,
		Parent = dailyPanel,
	})
	decorate(d, THEME.Grey, darker(THEME.Grey, 0.6), darker(THEME.Grey, 0.4), 16)
	label({
		Position = UDim2.fromScale(0.2, 0.05),
		Size = UDim2.fromScale(0.6, 0.45),
		Text = if i == Config.StreakEvery then "🎉" else "🎫",
		ZIndex = 12,
		Parent = d,
	})
	label({
		Position = UDim2.new(0, 4, 0.52, 0),
		Size = UDim2.new(1, -8, 0.42, 0),
		Text = if i == Config.StreakEvery then "DAY " .. i .. "\n+" .. Config.StreakBonus .. " BONUS" else "DAY " .. i,
		ZIndex = 12,
		Parent = d,
	})
	streakDots[i] = d
end
label({
	Position = UDim2.fromOffset(20, 216),
	Size = UDim2.new(1, -40, 0, 24),
	Text = string.format(
		"+%d Drop Coins every day. Every %d days in a row: +%d more!",
		Config.DailyTokens,
		Config.StreakEvery,
		Config.StreakBonus
	),
	TextColor3 = THEME.SubText,
	ZIndex = 11,
	Parent = dailyPanel,
})
local dailyButton = button({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -20),
	Size = UDim2.fromOffset(280, 64),
	Text = "CLAIM",
	ZIndex = 11,
	Parent = dailyPanel,
}, THEME.Green)
dailyButton.Activated:Connect(function()
	if snap and snap.dailyReady then
		act("claimDaily")
	end
end)

-- ----- プレイ時間報酬 -----

local giftPanel = makePanel("Gifts", "🎁", "PLAYTIME GIFTS", Vector2.new(500, 380), THEME.Green)
type GiftRow = { button: TextButton, info: TextLabel }
local giftRows: { GiftRow } = {}
for i, reward in Config.PlayTimeRewards do
	local row = rowFrame(giftPanel, {
		Position = UDim2.fromOffset(20, 72 + (i - 1) * 74),
		Size = UDim2.new(1, -40, 0, 64),
	})
	iconCircle(row, 44, THEME.Green, "⏰", UDim2.new(0, 10, 0.5, 0))
	label({
		Position = UDim2.fromOffset(64, 8),
		Size = UDim2.fromOffset(110, 48),
		Text = reward.minutes .. " MIN",
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = row,
	})
	local info = label({
		Position = UDim2.fromOffset(170, 14),
		Size = UDim2.fromOffset(120, 36),
		Text = "",
		TextColor3 = Config.Coin.Color,
		ZIndex = 12,
		Parent = row,
	})
	local b = button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(140, 48),
		Text = "",
		ZIndex = 12,
		Parent = row,
	}, THEME.Green)
	b.Activated:Connect(function()
		act("claimPlaytime", i)
	end)
	giftRows[i] = { button = b, info = info }
end

-- ----- 転生 -----

local rebirthPanel = makePanel("Rebirth", "🔄", "REBIRTH", Vector2.new(500, 360), THEME.Purple)
local rebirthInfo = label({
	Position = UDim2.fromOffset(20, 70),
	Size = UDim2.new(1, -40, 0, 70),
	Text = "",
	ZIndex = 11,
	Parent = rebirthPanel,
})
local barBack = new("Frame", {
	Position = UDim2.fromOffset(30, 156),
	Size = UDim2.new(1, -60, 0, 34),
	BackgroundColor3 = Color3.fromRGB(5, 15, 35),
	ZIndex = 11,
	Parent = rebirthPanel,
})
new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = barBack })
new("UIStroke", { Color = THEME.Purple, Thickness = 2, Parent = barBack })
local barFill = new("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Color3.new(1, 1, 1),
	ZIndex = 12,
	Parent = barBack,
})
new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = barFill })
new("UIGradient", { Color = ColorSequence.new(THEME.Pink, THEME.Purple), Parent = barFill })
local barText = label({ Size = UDim2.fromScale(1, 1), Text = "", ZIndex = 13, Parent = barBack })
label({
	Position = UDim2.fromOffset(20, 200),
	Size = UDim2.new(1, -40, 0, 44),
	Text = "Drop coins to fill the bar. Each rebirth boosts ALL free Drop Coin rewards forever!",
	TextColor3 = THEME.SubText,
	ZIndex = 11,
	Parent = rebirthPanel,
})
local rebirthButton = button({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -20),
	Size = UDim2.fromOffset(280, 64),
	Text = "REBIRTH",
	ZIndex = 11,
	Parent = rebirthPanel,
}, THEME.Purple)
rebirthButton.Activated:Connect(function()
	if act("rebirth") then
		Effects.shake(Config.Shake.Jackpot)
		Effects.flash(THEME.Purple, 0.5)
	end
end)

-- ----- 毎日のミッション -----

local missionPanel = makePanel("Missions", "📋", "DAILY MISSIONS", Vector2.new(560, 380), THEME.Teal)
type MissionRow = { text: TextLabel, fill: Frame, count: TextLabel, button: TextButton, id: string? }
local missionRows: { MissionRow } = {}
for i = 1, Config.MissionsPerDay do
	local row = rowFrame(missionPanel, {
		Position = UDim2.fromOffset(20, 72 + (i - 1) * 88),
		Size = UDim2.new(1, -40, 0, 78),
	})
	local text = label({
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -190, 0, 30),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = row,
	})
	local back = new("Frame", {
		Position = UDim2.fromOffset(14, 46),
		Size = UDim2.new(1, -190, 0, 20),
		BackgroundColor3 = Color3.fromRGB(5, 15, 35),
		ZIndex = 12,
		Parent = row,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = back })
	local fill = new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = THEME.Teal,
		ZIndex = 13,
		Parent = back,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = fill })
	local count = label({ Size = UDim2.fromScale(1, 1), Text = "", ZIndex = 14, Parent = back })
	local b = button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(150, 52),
		Text = "",
		ZIndex = 12,
		Parent = row,
	}, THEME.Grey)
	local entry: MissionRow = { text = text, fill = fill, count = count, button = b, id = nil }
	b.Activated:Connect(function()
		if entry.id then
			act("claimMission", entry.id)
		end
	end)
	missionRows[i] = entry
end
label({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.new(1, -40, 0, 24),
	Text = "New missions every day!",
	TextColor3 = THEME.SubText,
	ZIndex = 11,
	Parent = missionPanel,
})

local function refreshMissions()
	if not snap or not snap.missions then
		return
	end
	local anyReady = false
	for i, row in missionRows do
		local m = snap.missions[i]
		row.id = if m then m.id else nil
		row.text.Parent.Visible = m ~= nil
		if m then
			row.text.Text = m.text
			row.fill.Size = UDim2.fromScale(m.progress / m.goal, 1)
			row.count.Text = string.format("%d / %d", m.progress, m.goal)
			if m.claimed then
				row.button.Text = "✓ DONE"
				setButtonColor(row.button, THEME.Grey)
			elseif m.progress >= m.goal then
				row.button.Text = "🎫 +" .. m.reward
				setButtonColor(row.button, THEME.Green)
				anyReady = true
			else
				row.button.Text = "🎫 +" .. m.reward
				setButtonColor(row.button, THEME.Grey)
			end
		end
	end
	missionBadge.Visible = anyReady
end

-- ----- 魚の図鑑 -----

local bookPanel = makePanel("Book", "📖", "FISH BOOK", Vector2.new(640, 420), THEME.Cyan)
local bookGrid = new("Frame", {
	Position = UDim2.fromOffset(20, 72),
	Size = UDim2.new(1, -40, 0, 250),
	BackgroundTransparency = 1,
	ZIndex = 11,
	Parent = bookPanel,
})
new("UIGridLayout", {
	CellSize = UDim2.fromOffset(110, 150),
	CellPadding = UDim2.fromOffset(10, 10),
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = bookGrid,
})
local bookProgress = label({
	Position = UDim2.fromOffset(20, 336),
	Size = UDim2.new(1, -40, 0, 30),
	Text = "",
	ZIndex = 11,
	Parent = bookPanel,
})
label({
	Position = UDim2.fromOffset(20, 368),
	Size = UDim2.new(1, -40, 0, 24),
	Text = "Release every kind of fish to get the \"Aquarium Collector\" title!",
	TextColor3 = THEME.SubText,
	ZIndex = 11,
	Parent = bookPanel,
})
type BookCard = { icon: Frame, name: TextLabel, count: TextLabel }
local bookCards: { [string]: BookCard } = {}
local BOOK_ICON = { tetra = "🐟", clown = "🐠", angel = "🐠", koi = "🐟", manta = "🐋" }
for i, key in Config.FishOrder do
	local def = Config.Fish[key]
	local card = new("Frame", { LayoutOrder = i, ZIndex = 12, Parent = bookGrid })
	decorate(card, Color3.fromRGB(25, 70, 125), Color3.fromRGB(10, 28, 60), def.body, 14)
	local icon = iconCircle(card, 60, def.body, BOOK_ICON[key] or "🐟", UDim2.new(0.5, 0, 0, 10), Vector2.new(0.5, 0))
	local name = label({
		Position = UDim2.fromOffset(6, 78),
		Size = UDim2.new(1, -12, 0, 30),
		Text = "???",
		TextWrapped = true,
		ZIndex = 13,
		Parent = card,
	})
	local count = label({
		Position = UDim2.fromOffset(6, 112),
		Size = UDim2.new(1, -12, 0, 24),
		Text = "",
		TextColor3 = THEME.SubText,
		ZIndex = 13,
		Parent = card,
	})
	bookCards[key] = { icon = icon, name = name, count = count }
end

local function refreshBook()
	local book = if snap and snap.fishBook then snap.fishBook else {}
	local found = 0
	for key, card in bookCards do
		local n = book[key] or 0
		local def = Config.Fish[key]
		if n > 0 then
			found += 1
			card.name.Text = def.name
			card.count.Text = "Released x" .. n
			card.icon.BackgroundTransparency = 0
		else
			card.name.Text = "???"
			card.count.Text = "Not found yet"
			card.icon.BackgroundTransparency = 0.7
		end
	end
	bookProgress.Text = string.format("Collected %d / %d kinds", found, #Config.FishOrder)
end

-- ----- 景品交換ショップ -----

local shopPanel = makePanel("Shop", "🐠", "PRIZE EXCHANGE", Vector2.new(760, 520), THEME.Pink)
local shopPrize = label({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -20, 0, 70),
	Size = UDim2.fromOffset(280, 32),
	Text = "",
	TextXAlignment = Enum.TextXAlignment.Right,
	TextColor3 = THEME.Teal,
	ZIndex = 11,
	Parent = shopPanel,
})
local tabBar = new("Frame", {
	Position = UDim2.fromOffset(18, 68),
	Size = UDim2.new(1, -320, 0, 40),
	BackgroundTransparency = 1,
	ZIndex = 11,
	Parent = shopPanel,
})
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), Parent = tabBar })
-- 魚・オブジェを入れる水槽を選ぶ
local shopTank = 1
local tankBar = new("Frame", {
	Position = UDim2.fromOffset(18, 116),
	Size = UDim2.new(1, -36, 0, 38),
	BackgroundTransparency = 1,
	ZIndex = 11,
	Parent = shopPanel,
})
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 8),
	VerticalAlignment = Enum.VerticalAlignment.Center,
	Parent = tankBar,
})
label({ Size = UDim2.fromOffset(110, 30), Text = "RELEASE INTO:", TextColor3 = THEME.SubText, ZIndex = 12, Parent = tankBar })
local tankButtons: { TextButton } = {}
local shopScroll = new("ScrollingFrame", {
	Position = UDim2.fromOffset(18, 162),
	Size = UDim2.new(1, -36, 1, -178),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 8,
	ScrollBarImageColor3 = THEME.Stroke,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	ZIndex = 11,
	Parent = shopPanel,
})
new("UIGridLayout", {
	CellSize = UDim2.fromOffset(168, 190),
	CellPadding = UDim2.fromOffset(12, 12),
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = shopScroll,
})
new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), Parent = shopScroll })

local shopTab = "fish"
local tabButtons: { [string]: TextButton } = {}
local renderShop: () -> ()

for k, def in Config.Tanks do
	local b = button({ Size = UDim2.fromOffset(170, 36), Text = def.name, ZIndex = 12, Parent = tankBar }, THEME.Grey)
	b.Activated:Connect(function()
		Effects.play("Click")
		shopTank = k
		renderShop()
	end)
	tankButtons[k] = b
end

for _, def in { { "fish", "🐟 FISH" }, { "ornament", "🏰 DECOR" }, { "cosmetic", "✨ STYLE" } } do
	local key = def[1]
	local b = button({ Size = UDim2.fromOffset(128, 40), Text = def[2], ZIndex = 12, Parent = tabBar }, THEME.Grey)
	b.Activated:Connect(function()
		Effects.play("Click")
		shopTab = key
		renderShop()
	end)
	tabButtons[key] = b
end

local FISH_ICON = { tetra = "🐟", clown = "🐠", angel = "🐠", koi = "🐟", manta = "🐋" }
local ORNAMENT_ICON = { coral = "🌸", chest = "💰", torii = "⛩️", castle = "🏰" }
local COSMETIC_ICON = { aura = "✨", trail = "💫", title = "🏷️" }

local function shopCard(
	order: number,
	icon: string,
	title: string,
	desc: string,
	color: Color3,
	buttonText: string,
	buttonColor: Color3,
	onClick: () -> ()
)
	local card = new("Frame", { LayoutOrder = order, ZIndex = 12, Parent = shopScroll })
	decorate(card, Color3.fromRGB(25, 70, 125), Color3.fromRGB(10, 28, 60), color, 16)
	iconCircle(card, 60, color, icon, UDim2.new(0.5, 0, 0, 10), Vector2.new(0.5, 0))
	label({
		Position = UDim2.fromOffset(8, 76),
		Size = UDim2.new(1, -16, 0, 24),
		Text = title,
		ZIndex = 13,
		Parent = card,
	})
	label({
		Position = UDim2.fromOffset(8, 102),
		Size = UDim2.new(1, -16, 0, 32),
		Text = desc,
		TextColor3 = THEME.SubText,
		TextWrapped = true,
		TextStrokeTransparency = 0.9,
		ZIndex = 13,
		Parent = card,
	})
	local b = button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -20, 0, 42),
		Text = buttonText,
		ZIndex = 13,
		Parent = card,
	}, buttonColor)
	b.Activated:Connect(onClick)
end

local function priceText(price: number): string
	return "💎 " .. Format.number(price)
end

renderShop = function()
	for key, b in tabButtons do
		setButtonColor(b, if key == shopTab then THEME.Pink else THEME.Grey)
	end
	-- 水槽の選択は、魚とオブジェのときだけ
	tankBar.Visible = shopTab ~= "cosmetic"
	for k, b in tankButtons do
		setButtonColor(b, if k == shopTank then Config.Tanks[k].FrameColor else THEME.Grey)
	end
	for _, child in shopScroll:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local prize = if snap then snap.prize else 0
	if shopTab == "fish" then
		for i, key in Config.FishOrder do
			local def = Config.Fish[key]
			shopCard(
				i,
				FISH_ICON[key] or "🐟",
				def.name,
				"Swims 3 days in " .. Config.Tanks[shopTank].name,
				def.body,
				priceText(def.price),
				if prize >= def.price then THEME.Green else THEME.Grey,
				function()
					act("buy", "fish", key, shopTank)
				end
			)
		end
	elseif shopTab == "ornament" then
		for i, key in Config.OrnamentOrder do
			local def = Config.Ornaments[key]
			shopCard(
				i,
				ORNAMENT_ICON[key] or "🏰",
				def.name,
				"Decorates " .. Config.Tanks[shopTank].name .. " for 24h",
				def.color,
				priceText(def.price),
				if prize >= def.price then THEME.Green else THEME.Grey,
				function()
					act("buy", "ornament", key, shopTank)
				end
			)
		end
	else
		local cos = if snap then snap.cosmetics else { owned = {}, aura = "", trail = "", title = "" }
		local order = 0
		local keys = table.clone(Config.CosmeticOrder)
		-- ショップで買えない限定称号は、持っているときだけ並べる
		for key, def in Config.Cosmetics do
			if def.price == 0 and cos.owned[key] then
				table.insert(keys, key)
			end
		end
		for _, key in keys do
			local def = Config.Cosmetics[key]
			order += 1
			local owned = cos.owned[key] == true
			local equipped = cos[def.kind] == key
			local text, color
			if equipped then
				text, color = "EQUIPPED", THEME.Pink
			elseif owned then
				text, color = "EQUIP", THEME.Blue
			else
				text, color = priceText(def.price), if prize >= def.price then THEME.Green else THEME.Grey
			end
			local kindName = if def.kind == "aura" then "Head aura" elseif def.kind == "trail" then "Trail" else "Title"
			shopCard(order, COSMETIC_ICON[def.kind] or "✨", def.name, kindName, def.color, text, color, function()
				if owned then
					act("equip", key)
				else
					act("buy", "cosmetic", key)
				end
			end)
		end
	end
end

-- ----- Robux ストア -----

local storePanel = makePanel("Store", "🛒", "STORE", Vector2.new(740, 500), THEME.Blue)
local storeList = new("ScrollingFrame", {
	Position = UDim2.fromOffset(18, 72),
	Size = UDim2.new(1, -36, 1, -88),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 8,
	ScrollBarImageColor3 = THEME.Stroke,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	ZIndex = 11,
	Parent = storePanel,
})
new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = storeList })
new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), Parent = storeList })

type StoreRow = { button: TextButton, kind: string, key: string }
local storeRows: { StoreRow } = {}

local STORE_ICON = { Tokens10 = "🎫", Tokens50 = "💰", GoldCoin = "🌟", DailyX2 = "📅", AimGuide = "🎯" }

local function buyItem(kind: string, key: string)
	Effects.play("Click")
	local item = if kind == "pass" then Monetization.GamePasses[key] else Monetization.Products[key]
	if item.id == 0 then
		if RunService:IsStudio() then
			act("simulatePurchase", kind, key)
		else
			Hud.toast("Coming soon!", THEME.Gold)
		end
		return
	end
	if kind == "pass" then
		MarketplaceService:PromptGamePassPurchase(player, item.id)
	else
		MarketplaceService:PromptProductPurchase(player, item.id)
	end
end

local function storeRow(order: number, kind: string, key: string, item: any)
	local accent = if kind == "pass" then THEME.Purple else THEME.Gold
	local row = new("Frame", {
		LayoutOrder = order,
		Size = UDim2.new(1, -14, 0, 84),
		ZIndex = 12,
		Parent = storeList,
	})
	decorate(row, Color3.fromRGB(25, 70, 125), Color3.fromRGB(10, 28, 60), accent, 16)
	iconCircle(row, 60, accent, STORE_ICON[key] or "⭐", UDim2.new(0, 12, 0.5, 0))
	label({
		Position = UDim2.fromOffset(86, 10),
		Size = UDim2.new(1, -280, 0, 32),
		Text = item.name .. (if kind == "pass" then "  [PASS]" else ""),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 13,
		Parent = row,
	})
	label({
		Position = UDim2.fromOffset(86, 44),
		Size = UDim2.new(1, -280, 0, 26),
		Text = item.description,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = THEME.SubText,
		TextStrokeTransparency = 0.9,
		ZIndex = 13,
		Parent = row,
	})
	local b = button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(170, 56),
		Text = item.priceLabel,
		ZIndex = 13,
		Parent = row,
	}, THEME.Green)
	b.Activated:Connect(function()
		if kind == "pass" and snap and snap.passes[key] then
			return
		end
		buyItem(kind, key)
	end)
	table.insert(storeRows, { button = b, kind = kind, key = key })
end

do
	local order = 0
	for _, key in Monetization.ProductOrder do
		order += 1
		storeRow(order, "product", key, Monetization.Products[key])
	end
	for _, key in Monetization.PassOrder do
		order += 1
		storeRow(order, "pass", key, Monetization.GamePasses[key])
	end
end

-- 交換所の ProximityPrompt（サーバーが作る）を押したらショップを開く
task.spawn(function()
	local worldFolder = workspace:WaitForChild("AquaWorld", 30)
	local counterPart = worldFolder and worldFolder:WaitForChild("ShopCounter", 30)
	local prompt = counterPart and counterPart:WaitForChild("ShopPrompt", 30) :: ProximityPrompt?
	if prompt then
		prompt.Triggered:Connect(function()
			Hud.openShop()
		end)
	end
end)

-- ===== 同期データの反映 =====

local function refreshTimers()
	if not snap then
		return
	end
	local elapsed = os.clock() - syncClock

	-- デイリー
	local nextDay = snap.nextDailyStreak
	dailyInfo.Text = if snap.dailyReady
		then string.format("Day %d reward: +%d Drop Coins", nextDay, snap.nextDailyAmount)
		else string.format("Streak: %d day(s). Next bonus in %s", snap.streak, Format.clock(snap.secondsToNextDay - elapsed))
	local cycleDay = ((if snap.dailyReady then nextDay else snap.streak) - 1) % Config.StreakEvery + 1
	for i, d in streakDots do
		local current = snap.dailyReady and i == cycleDay
		local reached = if snap.dailyReady then i < cycleDay else i <= cycleDay
		local color = if current then THEME.Gold elseif reached then THEME.Green else THEME.Grey
		local grad = d:FindFirstChildOfClass("UIGradient")
		if grad then
			grad.Color = ColorSequence.new(lighter(color, 0.15), darker(color, 0.55))
		end
	end
	dailyButton.Text = if snap.dailyReady then "CLAIM" else "⏳ " .. Format.clock(snap.secondsToNextDay - elapsed)
	setButtonColor(dailyButton, if snap.dailyReady then THEME.Green else THEME.Grey)
	dailyBadge.Visible = snap.dailyReady

	-- プレイ時間報酬
	local played = snap.playSeconds + elapsed
	local anyGift = false
	for i, row in giftRows do
		local reward = Config.PlayTimeRewards[i]
		local amount = Economy.playTimeTokens(i, snap.rebirths)
		row.info.Text = "🎫 +" .. amount
		local claimed = snap.playClaimed[tostring(i)] == true
		local left = reward.minutes * 60 - played
		if claimed then
			row.button.Text = "✓ CLAIMED"
			setButtonColor(row.button, THEME.Grey)
		elseif left <= 0 then
			row.button.Text = "CLAIM"
			setButtonColor(row.button, THEME.Green)
			anyGift = true
		else
			row.button.Text = Format.clock(left)
			setButtonColor(row.button, THEME.Grey)
		end
	end
	giftBadge.Visible = anyGift
end

function Hud.applySync(newSnap: any)
	local prevPrize = if snap then snap.prize else nil
	snap = newSnap
	syncClock = os.clock()
	tokensCounter.set(snap.tokens)
	goldCounter.set(snap.goldCoins)
	prizeCounter.set(snap.prize)
	shopPrize.Text = "💎 " .. Format.number(snap.prize)
	refreshGoldToggle()
	refreshCountButtons()

	-- 転生
	local need = snap.rebirthNeed
	local progress = math.min(snap.dropsSinceRebirth, need)
	TweenService:Create(barFill, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(progress / need, 1) })
		:Play()
	barText.Text = string.format("%d / %d drops", progress, need)
	rebirthInfo.Text = string.format(
		"Rebirths: %d\nFree coin bonus: +%d%%  →  +%d%%",
		snap.rebirths,
		math.floor((snap.bonusMult - 1) * 100 + 0.5),
		math.floor((snap.nextBonusMult - 1) * 100 + 0.5)
	)
	local ready = snap.dropsSinceRebirth >= need
	setButtonColor(rebirthButton, if ready then THEME.Purple else THEME.Grey)
	rebirthBadge.Visible = ready

	for _, row in storeRows do
		if row.kind == "pass" then
			local has = snap.passes[row.key] == true
			row.button.Text = if has then "✓ OWNED" else Monetization.GamePasses[row.key].priceLabel
			setButtonColor(row.button, if has then THEME.Grey else THEME.Green)
		end
	end

	if openName == "Shop" or prevPrize ~= snap.prize then
		renderShop()
	end
	refreshMissions()
	refreshBook()
	refreshTimers()
end

function Hud.getSnap(): any
	return snap
end

function Hud.openDailyIfReady()
	if snap and snap.dailyReady and openName == nil then
		openPanel("Daily")
	end
end

-- 1 秒ごとにカウントダウンを進める
task.spawn(function()
	while true do
		task.wait(1)
		refreshTimers()
	end
end)

-- 光る縁をゆっくり回す・地上では「デッキへ」ボタンをふわふわ脈打たせる
local clock = 0
RunService.RenderStepped:Connect(function(dt)
	clock += dt
	local rot = (clock * 60) % 360
	for _, g in spinningGradients do
		g.Rotation = rot
	end
	local s = mainButton:FindFirstChildOfClass("UIScale")
	if s and mode == "floor" and s.Scale > 0.95 and s.Scale < 1.05 then
		s.Scale = 1 + 0.035 * math.sin(clock * 4)
	end
end)

renderShop()

return Hud
