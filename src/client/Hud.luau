--[[
	Hud: 画面 UI をすべてコードで生成する（画像アセットなし。UICorner + UIStroke + UIGradient）。
	  - 上: JACKPOT 枚数
	  - 左上: 投下コイン / 超巨大ゴールドコイン（使う・使わないの切り替え） / 景品コイン
	  - 左: メニュー（デイリー / プレイ時間報酬 / 転生 / 景品交換所 / ストア）
	  - 下: デッキへ / 地上へ / 観戦をやめる ボタン、デッキでの操作説明
	  - お知らせ（トースト）・大きな文字（ポップアップ）・他プレイヤーの当たり速報（バナー）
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
local JackpotValue = State:WaitForChild("Jackpot") :: IntValue

local Hud = {}

local FONT = Enum.Font.FredokaOne
local THEME = {
	PanelTop = Color3.fromRGB(20, 70, 120),
	PanelBottom = Color3.fromRGB(8, 22, 48),
	Stroke = Color3.fromRGB(120, 230, 255),
	Gold = Color3.fromRGB(255, 200, 60),
	Green = Color3.fromRGB(60, 210, 120),
	Red = Color3.fromRGB(255, 80, 90),
	Purple = Color3.fromRGB(150, 90, 255),
	Blue = Color3.fromRGB(40, 140, 255),
	Cyan = Color3.fromRGB(0, 190, 220),
	Pink = Color3.fromRGB(255, 100, 180),
	Grey = Color3.fromRGB(100, 110, 125),
	Text = Color3.new(1, 1, 1),
}

local snap: any = nil
local syncClock = os.clock()
local goldSelected = false
local mode = "floor"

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

local function decorate(obj: GuiObject, top: Color3, bottom: Color3, stroke: Color3, radius: number?)
	obj.BackgroundColor3 = Color3.new(1, 1, 1) -- UIGradient が色を掛け算するので白にしておく
	new("UICorner", { CornerRadius = UDim.new(0, radius or 14), Parent = obj })
	new("UIStroke", {
		Color = stroke,
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = obj,
	})
	new("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = 90, Parent = obj })
end

local function panel(props: { [string]: any }): Frame
	local f = new("Frame", props)
	decorate(f, THEME.PanelTop, THEME.PanelBottom, THEME.Stroke, 16)
	return f
end

local function label(props: { [string]: any }): TextLabel
	props.BackgroundTransparency = 1
	props.Font = props.Font or FONT
	props.TextColor3 = props.TextColor3 or THEME.Text
	props.TextStrokeTransparency = props.TextStrokeTransparency or 0.4
	if props.TextScaled == nil then
		props.TextScaled = true
	end
	return new("TextLabel", props)
end

local function setButtonColor(btn: GuiObject, color: Color3)
	local grad = btn:FindFirstChildOfClass("UIGradient")
	local stroke = btn:FindFirstChildOfClass("UIStroke")
	if grad then
		grad.Color = ColorSequence.new(color, darker(color, 0.6))
	end
	if stroke then
		stroke.Color = darker(color, 0.45)
	end
end

local function button(props: { [string]: any }, color: Color3): TextButton
	props.Font = FONT
	props.TextScaled = true
	props.TextColor3 = THEME.Text
	props.TextStrokeTransparency = 0.3
	props.AutoButtonColor = false
	local btn = new("TextButton", props)
	decorate(btn, color, darker(color, 0.6), darker(color, 0.45), 12)
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
		PaddingTop = UDim.new(0, 5),
		PaddingBottom = UDim.new(0, 5),
		Parent = btn,
	})
	local scale = new("UIScale", { Parent = btn })
	btn.MouseButton1Down:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.06), { Scale = 0.92 }):Play()
	end)
	btn.MouseButton1Up:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end)
	btn.MouseLeave:Connect(function()
		scale.Scale = 1
	end)
	return btn
end

local function badge(parent: GuiObject): Frame
	local b = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = THEME.Red,
		Visible = false,
		ZIndex = 5,
		Parent = parent,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = b })
	new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Parent = b })
	return b
end

-- サーバーに操作を送り、結果をお知らせに出す
local function act(action: string, a: any?, b: any?): boolean
	Effects.play("Click")
	local ok, msg = ActionFunction:InvokeServer(action, a, b)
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
	rootScale.Scale = math.clamp(math.min(vp.X / 1150, vp.Y / 760), 0.5, 1)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
updateScale()

-- ===== お知らせ・ポップアップ・バナー =====

local toastHolder = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -150),
	Size = UDim2.fromOffset(560, 200),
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
	local f = panel({ Size = UDim2.fromOffset(540, 40), ZIndex = 30, Parent = toastHolder })
	local stroke = f:FindFirstChildOfClass("UIStroke")
	if stroke and color then
		stroke.Color = color
	end
	label({ Size = UDim2.new(1, -20, 1, -8), Position = UDim2.fromOffset(10, 4), Text = text, ZIndex = 31, Parent = f })
	task.delay(3, function()
		local tween = TweenService:Create(f, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
		tween:Play()
		tween.Completed:Wait()
		f:Destroy()
	end)
end

function Hud.popup(text: string, color: Color3, size: number?)
	local l = label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.fromOffset(760, size or 80),
		TextColor3 = color,
		TextStrokeTransparency = 0,
		Text = text,
		ZIndex = 40,
		Parent = root,
	})
	local scale = new("UIScale", { Scale = 0.3, Parent = l })
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(2.2, function()
		TweenService:Create(l, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.wait(0.5)
		l:Destroy()
	end)
end

local bannerFrame = panel({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, -80),
	Size = UDim2.fromOffset(620, 54),
	ZIndex = 35,
	Parent = root,
})
local bannerLabel = label({
	Size = UDim2.new(1, -24, 1, -10),
	Position = UDim2.fromOffset(12, 5),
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
	TweenService:Create(bannerFrame, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, 0, 0, 110) })
		:Play()
	task.delay(4.5, function()
		if token == bannerToken then
			TweenService:Create(bannerFrame, TweenInfo.new(0.3), { Position = UDim2.new(0.5, 0, 0, -80) }):Play()
		end
	end)
end

-- ===== JACKPOT 表示（上） =====

local jackpotPanel = panel({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 10),
	Size = UDim2.fromOffset(300, 86),
	Parent = root,
})
decorate(jackpotPanel, Color3.fromRGB(120, 80, 10), Color3.fromRGB(50, 30, 5), THEME.Gold, 16)
label({
	Size = UDim2.new(1, 0, 0, 26),
	Position = UDim2.fromOffset(0, 4),
	Text = "JACKPOT",
	TextColor3 = THEME.Gold,
	Parent = jackpotPanel,
})
local jackpotLabel = label({
	Size = UDim2.new(1, -20, 0, 50),
	Position = UDim2.fromOffset(10, 30),
	Text = "0",
	TextColor3 = Color3.fromRGB(255, 245, 190),
	TextStrokeTransparency = 0,
	Parent = jackpotPanel,
})
local jackpotScale = new("UIScale", { Parent = jackpotPanel })

local function refreshJackpot()
	jackpotLabel.Text = Format.number(JackpotValue.Value) .. " coins"
	jackpotScale.Scale = 1.12
	TweenService:Create(jackpotScale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end
JackpotValue.Changed:Connect(refreshJackpot)
refreshJackpot()

-- ===== 所持コイン（左上） =====

local walletPanel = panel({
	Position = UDim2.fromOffset(12, 60),
	Size = UDim2.fromOffset(250, 140),
	Parent = root,
})

local function walletRow(y: number, color: Color3, title: string): TextLabel
	local dot = new("Frame", {
		Position = UDim2.fromOffset(12, y + 8),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = color,
		Parent = walletPanel,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = dot })
	new("UIStroke", { Color = darker(color, 0.5), Thickness = 2, Parent = dot })
	label({
		Position = UDim2.fromOffset(42, y + 2),
		Size = UDim2.fromOffset(110, 16),
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(180, 220, 255),
		Parent = walletPanel,
	})
	return label({
		Position = UDim2.fromOffset(42, y + 16),
		Size = UDim2.fromOffset(110, 24),
		Text = "0",
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = walletPanel,
	})
end

local tokensLabel = walletRow(4, Config.Coin.Color, "DROP COINS")
local goldLabel = walletRow(48, Config.Coin.BigColor, "GIANT GOLD")
local prizeLabel = walletRow(92, Color3.fromRGB(120, 255, 230), "PRIZE COINS")

local goldToggle = button({
	Position = UDim2.fromOffset(160, 52),
	Size = UDim2.fromOffset(80, 34),
	Text = "USE: OFF",
	Parent = walletPanel,
}, THEME.Grey)

local function refreshGoldToggle()
	local has = snap ~= nil and snap.goldCoins > 0
	if not has then
		goldSelected = false
	end
	goldToggle.Text = if goldSelected then "USE: ON" else "USE: OFF"
	setButtonColor(goldToggle, if goldSelected then THEME.Gold else THEME.Grey)
end

goldToggle.Activated:Connect(function()
	Effects.play("Click")
	if not snap or snap.goldCoins <= 0 then
		Hud.toast("Get a Giant Gold Coin in the STORE!", THEME.Gold)
		goldSelected = false
	else
		goldSelected = not goldSelected
	end
	refreshGoldToggle()
end)

local getMore = button({
	Position = UDim2.fromOffset(160, 8),
	Size = UDim2.fromOffset(80, 34),
	Text = "+ MORE",
	Parent = walletPanel,
}, THEME.Green)

function Hud.isGoldSelected(): boolean
	return goldSelected
end

-- ===== 下のボタン =====

local bottomBar = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -20),
	Size = UDim2.fromOffset(560, 110),
	BackgroundTransparency = 1,
	Parent = root,
})
local hintLabel = label({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0),
	Size = UDim2.fromOffset(560, 36),
	Text = "",
	TextStrokeTransparency = 0,
	Parent = bottomBar,
})
local mainButton = button({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 1),
	Size = UDim2.fromOffset(260, 62),
	Text = "GO TO DECK",
	Parent = bottomBar,
}, THEME.Cyan)

local exitCamCallback: (() -> ())? = nil

function Hud.onExitCam(cb: () -> ())
	exitCamCallback = cb
end

mainButton.Activated:Connect(function()
	if mode == "cam" then
		Effects.play("Click")
		if exitCamCallback then
			exitCamCallback()
		end
	elseif mode == "deck" then
		Effects.play("Warp")
		ActionFunction:InvokeServer("toFloor")
	else
		Effects.play("Warp")
		ActionFunction:InvokeServer("toDeck")
	end
end)

local pulse = 0
function Hud.setMode(newMode: string)
	mode = newMode
	if newMode == "deck" then
		hintLabel.Text = "Click / tap the water to drop a coin!"
		mainButton.Text = "GO DOWN"
		setButtonColor(mainButton, THEME.Pink)
		mainButton.Size = UDim2.fromOffset(200, 50)
	elseif newMode == "cam" then
		hintLabel.Text = "Watching your coin... (move to look around)"
		mainButton.Text = "STOP WATCHING"
		setButtonColor(mainButton, THEME.Grey)
		mainButton.Size = UDim2.fromOffset(220, 50)
	else
		hintLabel.Text = "Go up to the deck and drop a coin into the tank!"
		mainButton.Text = "GO TO DECK"
		setButtonColor(mainButton, THEME.Cyan)
		mainButton.Size = UDim2.fromOffset(260, 62)
	end
end
Hud.setMode("floor")

-- ===== メニューとパネル =====

local panels: { [string]: Frame } = {}
local openName: string? = nil

local function closePanels()
	for _, p in panels do
		p.Visible = false
	end
	openName = nil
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
		local scale = p:FindFirstChildOfClass("UIScale")
		if scale then
			scale.Scale = 0.85
			TweenService:Create(scale, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
	end
end

local function makePanel(name: string, title: string, size: Vector2): Frame
	local p = panel({
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(size.X, size.Y),
		Visible = false,
		ZIndex = 10,
		Parent = root,
	})
	new("UIScale", { Parent = p })
	label({
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.new(1, -80, 0, 40),
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = THEME.Gold,
		ZIndex = 11,
		Parent = p,
	})
	local close = button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 10),
		Size = UDim2.fromOffset(40, 40),
		Text = "X",
		ZIndex = 11,
		Parent = p,
	}, THEME.Red)
	close.Activated:Connect(function()
		Effects.play("Click")
		closePanels()
	end)
	panels[name] = p
	return p
end

local menu = new("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 12, 0.55, 0),
	Size = UDim2.fromOffset(110, 360),
	BackgroundTransparency = 1,
	Parent = root,
})
new("UIListLayout", { Padding = UDim.new(0, 8), Parent = menu })

local function menuButton(text: string, color: Color3, panelName: string): (TextButton, Frame)
	local b = button({ Size = UDim2.fromOffset(110, 56), Text = text, Parent = menu }, color)
	b.Activated:Connect(function()
		Effects.play("Click")
		openPanel(panelName)
	end)
	return b, badge(b)
end

local _, dailyBadge = menuButton("DAILY", THEME.Gold, "Daily")
local _, giftBadge = menuButton("GIFTS", THEME.Green, "Gifts")
local _, rebirthBadge = menuButton("REBIRTH", THEME.Purple, "Rebirth")
menuButton("SHOP", THEME.Pink, "Shop")
menuButton("STORE", THEME.Blue, "Store")

getMore.Activated:Connect(function()
	Effects.play("Click")
	openPanel("Store")
end)

function Hud.openShop()
	if openName ~= "Shop" then
		openPanel("Shop")
	end
end

-- ----- デイリー -----

local dailyPanel = makePanel("Daily", "DAILY LOGIN BONUS", Vector2.new(460, 330))
local dailyInfo = label({
	Position = UDim2.fromOffset(20, 60),
	Size = UDim2.new(1, -40, 0, 34),
	Text = "",
	ZIndex = 11,
	Parent = dailyPanel,
})
local streakDots: { Frame } = {}
for i = 1, Config.StreakEvery do
	local d = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, (i - (Config.StreakEvery + 1) / 2) * 110, 0, 108),
		Size = UDim2.fromOffset(90, 70),
		ZIndex = 11,
		Parent = dailyPanel,
	})
	decorate(d, THEME.Grey, darker(THEME.Grey, 0.6), darker(THEME.Grey, 0.4), 12)
	label({
		Size = UDim2.new(1, -10, 1, -10),
		Position = UDim2.fromOffset(5, 5),
		Text = if i == Config.StreakEvery then "DAY " .. i .. "\n+" .. Config.StreakBonus .. " BONUS" else "DAY " .. i,
		ZIndex = 12,
		Parent = d,
	})
	streakDots[i] = d
end
label({
	Position = UDim2.fromOffset(20, 186),
	Size = UDim2.new(1, -40, 0, 26),
	Text = string.format("+%d Drop Coins every day. Every %d days in a row: +%d more!", Config.DailyTokens, Config.StreakEvery, Config.StreakBonus),
	TextColor3 = Color3.fromRGB(180, 220, 255),
	ZIndex = 11,
	Parent = dailyPanel,
})
local dailyButton = button({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -18),
	Size = UDim2.fromOffset(260, 60),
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

local giftPanel = makePanel("Gifts", "PLAYTIME GIFTS", Vector2.new(460, 360))
type GiftRow = { button: TextButton, info: TextLabel }
local giftRows: { GiftRow } = {}
for i, reward in Config.PlayTimeRewards do
	local y = 60 + (i - 1) * 70
	local row = new("Frame", {
		Position = UDim2.fromOffset(20, y),
		Size = UDim2.new(1, -40, 0, 60),
		BackgroundColor3 = Color3.fromRGB(10, 30, 60),
		BackgroundTransparency = 0.3,
		ZIndex = 11,
		Parent = giftPanel,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = row })
	label({
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.fromOffset(120, 48),
		Text = reward.minutes .. " MIN",
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = row,
	})
	local info = label({
		Position = UDim2.fromOffset(130, 10),
		Size = UDim2.fromOffset(130, 40),
		Text = "",
		TextColor3 = Config.Coin.Color,
		ZIndex = 12,
		Parent = row,
	})
	local b = button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(140, 46),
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

local rebirthPanel = makePanel("Rebirth", "REBIRTH", Vector2.new(460, 330))
local rebirthInfo = label({
	Position = UDim2.fromOffset(20, 60),
	Size = UDim2.new(1, -40, 0, 70),
	Text = "",
	ZIndex = 11,
	Parent = rebirthPanel,
})
local barBack = new("Frame", {
	Position = UDim2.fromOffset(30, 145),
	Size = UDim2.new(1, -60, 0, 30),
	BackgroundColor3 = Color3.fromRGB(10, 20, 40),
	ZIndex = 11,
	Parent = rebirthPanel,
})
new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = barBack })
local barFill = new("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = THEME.Purple,
	ZIndex = 12,
	Parent = barBack,
})
new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = barFill })
local barText = label({ Size = UDim2.fromScale(1, 1), Text = "", ZIndex = 13, Parent = barBack })
label({
	Position = UDim2.fromOffset(20, 186),
	Size = UDim2.new(1, -40, 0, 40),
	Text = "Drop coins to fill the bar. Each rebirth boosts ALL free Drop Coin rewards forever!",
	TextColor3 = Color3.fromRGB(180, 220, 255),
	ZIndex = 11,
	Parent = rebirthPanel,
})
local rebirthButton = button({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -18),
	Size = UDim2.fromOffset(260, 60),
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

-- ----- 景品交換ショップ -----

local shopPanel = makePanel("Shop", "PRIZE EXCHANGE", Vector2.new(720, 500))
local shopPrize = label({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -60, 0, 14),
	Size = UDim2.fromOffset(260, 30),
	Text = "",
	TextXAlignment = Enum.TextXAlignment.Right,
	TextColor3 = Color3.fromRGB(120, 255, 230),
	ZIndex = 11,
	Parent = shopPanel,
})
local tabBar = new("Frame", {
	Position = UDim2.fromOffset(16, 56),
	Size = UDim2.new(1, -32, 0, 44),
	BackgroundTransparency = 1,
	ZIndex = 11,
	Parent = shopPanel,
})
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), Parent = tabBar })
local shopScroll = new("ScrollingFrame", {
	Position = UDim2.fromOffset(16, 108),
	Size = UDim2.new(1, -32, 1, -124),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 8,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	ZIndex = 11,
	Parent = shopPanel,
})
new("UIGridLayout", {
	CellSize = UDim2.fromOffset(160, 170),
	CellPadding = UDim2.fromOffset(10, 10),
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = shopScroll,
})

local shopTab = "fish"
local tabButtons: { [string]: TextButton } = {}
local renderShop: () -> ()

for _, def in { { "fish", "FISH" }, { "ornament", "DECOR" }, { "cosmetic", "STYLE" } } do
	local key = def[1]
	local b = button({ Size = UDim2.fromOffset(150, 44), Text = def[2], ZIndex = 12, Parent = tabBar }, THEME.Grey)
	b.Activated:Connect(function()
		Effects.play("Click")
		shopTab = key
		renderShop()
	end)
	tabButtons[key] = b
end

local function shopCard(order: number, title: string, desc: string, color: Color3, buttonText: string, buttonColor: Color3, onClick: () -> ())
	local card = new("Frame", { LayoutOrder = order, ZIndex = 12, Parent = shopScroll })
	decorate(card, Color3.fromRGB(20, 50, 90), Color3.fromRGB(10, 25, 50), darker(color, 0.9), 12)
	local icon = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(46, 46),
		BackgroundColor3 = color,
		ZIndex = 13,
		Parent = card,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = icon })
	new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Parent = icon })
	label({
		Position = UDim2.fromOffset(6, 60),
		Size = UDim2.new(1, -12, 0, 24),
		Text = title,
		ZIndex = 13,
		Parent = card,
	})
	label({
		Position = UDim2.fromOffset(6, 84),
		Size = UDim2.new(1, -12, 0, 30),
		Text = desc,
		TextColor3 = Color3.fromRGB(180, 220, 255),
		TextWrapped = true,
		ZIndex = 13,
		Parent = card,
	})
	local b = button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -16, 0, 40),
		Text = buttonText,
		ZIndex = 13,
		Parent = card,
	}, buttonColor)
	b.Activated:Connect(onClick)
end

renderShop = function()
	for key, b in tabButtons do
		setButtonColor(b, if key == shopTab then THEME.Pink else THEME.Grey)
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
			shopCard(i, def.name, "Swims for 3 days with your name", def.body, Format.number(def.price), if prize >= def.price then THEME.Green else THEME.Grey, function()
				act("buy", "fish", key)
			end)
		end
	elseif shopTab == "ornament" then
		for i, key in Config.OrnamentOrder do
			local def = Config.Ornaments[key]
			shopCard(i, def.name, "Decorates the tank floor for 24h", def.color, Format.number(def.price), if prize >= def.price then THEME.Green else THEME.Grey, function()
				act("buy", "ornament", key)
			end)
		end
	else
		local cos = if snap then snap.cosmetics else { owned = {}, aura = "", trail = "", title = "" }
		local order = 0
		local keys = table.clone(Config.CosmeticOrder)
		if cos.owned[Config.RainbowTitle] then
			table.insert(keys, Config.RainbowTitle)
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
				text, color = Format.number(def.price), if prize >= def.price then THEME.Green else THEME.Grey
			end
			local kindName = if def.kind == "aura" then "Head aura" elseif def.kind == "trail" then "Trail" else "Title"
			shopCard(order, def.name, kindName, def.color, text, color, function()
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

local storePanel = makePanel("Store", "STORE", Vector2.new(720, 470))
local storeList = new("ScrollingFrame", {
	Position = UDim2.fromOffset(16, 60),
	Size = UDim2.new(1, -32, 1, -76),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 8,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	ZIndex = 11,
	Parent = storePanel,
})
new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = storeList })

type StoreRow = { button: TextButton, kind: string, key: string }
local storeRows: { StoreRow } = {}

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
	local row = new("Frame", {
		LayoutOrder = order,
		Size = UDim2.new(1, -12, 0, 76),
		ZIndex = 12,
		Parent = storeList,
	})
	decorate(row, Color3.fromRGB(20, 50, 90), Color3.fromRGB(10, 25, 50), THEME.Stroke, 12)
	label({
		Position = UDim2.fromOffset(14, 6),
		Size = UDim2.new(1, -200, 0, 32),
		Text = item.name .. (if kind == "pass" then "  [PASS]" else ""),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 13,
		Parent = row,
	})
	label({
		Position = UDim2.fromOffset(14, 40),
		Size = UDim2.new(1, -200, 0, 26),
		Text = item.description,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(180, 220, 255),
		ZIndex = 13,
		Parent = row,
	})
	local b = button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(160, 52),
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
	local counter = worldFolder and worldFolder:WaitForChild("ShopCounter", 30)
	local prompt = counter and counter:WaitForChild("ShopPrompt", 30) :: ProximityPrompt?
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
	local today = snap.nextDailyStreak
	dailyInfo.Text = if snap.dailyReady
		then string.format("Day %d reward: +%d Drop Coins", today, snap.nextDailyAmount)
		else string.format("Streak: %d day(s). Next bonus in %s", snap.streak, Format.clock(snap.secondsToNextDay - elapsed))
	local cycleDay = ((if snap.dailyReady then today else snap.streak) - 1) % Config.StreakEvery + 1
	for i, d in streakDots do
		local reached = i <= cycleDay and (snap.dailyReady and i < cycleDay or not snap.dailyReady)
		local current = snap.dailyReady and i == cycleDay
		local color = if current then THEME.Gold elseif reached then THEME.Green else THEME.Grey
		local grad = d:FindFirstChildOfClass("UIGradient")
		if grad then
			grad.Color = ColorSequence.new(color, darker(color, 0.6))
		end
	end
	dailyButton.Text = if snap.dailyReady then "CLAIM" else Format.clock(snap.secondsToNextDay - elapsed)
	setButtonColor(dailyButton, if snap.dailyReady then THEME.Green else THEME.Grey)
	dailyBadge.Visible = snap.dailyReady

	-- プレイ時間報酬
	local played = snap.playSeconds + elapsed
	local anyGift = false
	for i, row in giftRows do
		local reward = Config.PlayTimeRewards[i]
		local amount = Economy.playTimeTokens(i, snap.rebirths)
		row.info.Text = "+" .. amount .. " coins"
		local claimed = snap.playClaimed[tostring(i)] == true
		local left = reward.minutes * 60 - played
		if claimed then
			row.button.Text = "CLAIMED"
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
	tokensLabel.Text = Format.number(snap.tokens)
	goldLabel.Text = Format.number(snap.goldCoins)
	prizeLabel.Text = Format.number(snap.prize)
	shopPrize.Text = "Prize Coins: " .. Format.number(snap.prize)
	refreshGoldToggle()

	-- 転生
	local need = snap.rebirthNeed
	local progress = math.min(snap.dropsSinceRebirth, need)
	barFill.Size = UDim2.fromScale(progress / need, 1)
	barText.Text = string.format("%d / %d drops", progress, need)
	rebirthInfo.Text = string.format(
		"Rebirths: %d\nFree coin bonus: +%d%%  ->  +%d%%",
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
			row.button.Text = if has then "OWNED" else Monetization.GamePasses[row.key].priceLabel
			setButtonColor(row.button, if has then THEME.Grey else THEME.Green)
		end
	end

	if openName == "Shop" or prevPrize ~= snap.prize then
		renderShop()
	end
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

-- メインボタンをゆっくり脈打たせる（地上では「デッキへ」を目立たせる）
RunService.RenderStepped:Connect(function(dt)
	pulse += dt
	local s = mainButton:FindFirstChildOfClass("UIScale")
	if s and mode == "floor" and s.Scale > 0.95 then
		s.Scale = 1 + 0.04 * math.sin(pulse * 4)
	end
end)

renderShop()

return Hud
