--[[
	Config: ゲームの数値をすべてここにまとめる（コードに数値を直書きしない）。
	単位は stud（1 stud ≒ 0.28 m）。座標の原点は水槽の中心の真下（地上フロア）。
]]

local Config = {}

-- ===== セーブ =====
Config.DataStoreName = "AquaCoinDrop_Player_v1"
Config.AquariumStoreName = "AquaCoinDrop_Aquarium_v1"
Config.AquariumKey = "tank"
Config.ContributorStoreName = "AquaCoinDrop_Contributors_v1"
Config.AquariumTopic = "AquaCoinDrop_Aquarium" -- MessagingService（他サーバーへ「水槽が変わった」と知らせる）
Config.AutosaveInterval = 60
Config.SessionLockStaleSeconds = 1800
Config.LoadRetries = 6
Config.LoadRetryDelay = 3
Config.SaveRetries = 4
Config.MaxStoredReceipts = 60
Config.AquariumPollInterval = 60 -- 他サーバーの放流を拾うための定期読み込み
Config.ContributorRefreshInterval = 60
Config.ContributorBoardSize = 15

-- ===== 操作 =====
Config.ActionCooldown = 0.25
Config.ThrowCooldown = 1.0
Config.MaxActiveCoinsPerPlayer = 3
Config.WarpDelay = 0.5 -- 投げてから地上へワープするまでの秒数
Config.LobbyWalkSpeed = 20

-- ===== 水槽 =====
Config.Tank = {
	Center = Vector3.new(0, 0, 0),
	Radius = 45,
	FloorY = 4, -- 水槽の底（皿やコインが乗る面）の高さ
	Height = 300, -- 水の高さ（約 84 m）
	PedestalRadius = 52,
	WaterColor = Color3.fromRGB(70, 200, 255),
	WaterTransparency = 0.7,
	-- 水の外側のガラスの筒（縦の枠と、光の映り込みの筋でガラスの面を見せる）
	Glass = {
		Thickness = 0.6, -- 水の外側にどれだけ厚くするか
		Color = Color3.fromRGB(200, 240, 255),
		Transparency = 0.82,
		Reflectance = 0.3,
		FrameCount = 12, -- 縦の枠の本数
		FrameWidth = 0.9,
		FrameColor = Color3.fromRGB(170, 230, 255),
		StreakCount = 24, -- 映り込みの白い筋の本数
		StreakWidths = { 0.5, 1.4, 0.8 },
		StreakTransparency = 0.8,
	},
	LightColor = Color3.fromRGB(110, 225, 255), -- 水槽の中の明かり
	LightBrightness = 3,
	LightRange = 70,
	FeverColor = Color3.fromRGB(255, 200, 40),
	FeverSeconds = 10,
	BubbleRate = 25,
}

-- ===== 投下デッキ（水槽のてっぺんを一周する足場） =====
Config.Deck = {
	InnerRadius = 46,
	OuterRadius = 62,
	Segments = 48,
	Thickness = 2,
	RailHeight = 10, -- ジャンプで越えられない高さ
	Color = Color3.fromRGB(60, 110, 160),
	ArriveAngle = 90, -- エレベーターで着く位置（度。90 = +Z 側 = スポーン側）
	DownPadAngle = 0, -- 地上へ戻るパッドの位置（度）
}

-- ===== 地上フロアの配置 =====
Config.Lobby = {
	-- スポーン地点（水槽のすぐ前の床）。default.project.json の LobbySpawn の Position と同じ値にしておく
	Spawn = Vector3.new(0, 0, 88),
	UpPad = Vector3.new(30, 0, 76), -- デッキへ上がるワープパッド（スポーンの右前）
	PadSize = Vector3.new(14, 1, 14),
	ViewRadius = 60, -- 投げたあとにワープする観覧位置（水槽の中心からの距離）
	ShopBooth = Vector3.new(-34, 0, 98),
	JackpotBoard = Vector3.new(-78, 0, 48),
	ContributorBoard = Vector3.new(78, 0, 48),
	BoardSize = Vector2.new(44, 30),
}

-- ===== コイン =====
Config.Coin = {
	Diameter = 3,
	Thickness = 0.5,
	BigScale = math.sqrt(3), -- 超巨大ゴールドコイン（面積 3 倍）
	EnterDepth = 3, -- 水面からこの深さで沈み始める
	SinkSpeedMin = 12, -- stud/秒（300 stud を約 15〜25 秒）
	SinkSpeedMax = 17,
	FlutterAmount = 0.3, -- 沈む速さのゆらぎ
	FlutterFreq = 1.7,
	SwayAmpMin = 3, -- 左右ゆらゆら（math.sin）の振れ幅
	SwayAmpMax = 7,
	SwayFreqMin = 0.9,
	SwayFreqMax = 1.6,
	DriftMax = 2.5, -- ランダムな横流れ
	WallMargin = 3,
	SimStep = 1 / 30,
	SampleEvery = 6, -- 6 ステップ（0.2 秒）ごとに位置を記録してクライアントへ送る
	MaxSimSeconds = 45,
	HitFactor = 0.6, -- 皿の半径 + コインの半径 × これ 以内なら「入った」
	Color = Color3.fromRGB(255, 205, 70),
	BigColor = Color3.fromRGB(255, 160, 20),
}

-- ===== ジャックポット =====
Config.Jackpot = {
	Initial = 200, -- 最初から底に沈んでいる枚数
	MissAdd = 1, -- 外れたコイン 1 枚で増える枚数
	BigMissAdd = 3, -- 外れた超巨大コイン
	MaxPileParts = 320, -- 底に見せるコインパーツの上限（多すぎると重いので）
	BigRewardMult = 3, -- 超巨大コインで当てたときの倍率
}

-- ===== 底の皿（底をゆっくり動く） =====
-- 位置 = 中心 + (ampX × sin(freqX × t + phaseX), ampZ × sin(freqZ × t + phaseZ))
Config.Plates = {
	{
		kind = "silver",
		radius = 5,
		mult = 1,
		color = Color3.fromRGB(220, 230, 240),
		ampX = 22,
		ampZ = 18,
		freqX = 0.11,
		freqZ = 0.17,
		phaseX = 0,
		phaseZ = 1.3,
	},
	{
		kind = "silver",
		radius = 5,
		mult = 1,
		color = Color3.fromRGB(220, 230, 240),
		ampX = 18,
		ampZ = 22,
		freqX = 0.15,
		freqZ = 0.09,
		phaseX = 2.6,
		phaseZ = 4.0,
	},
	{
		kind = "gold",
		radius = 3,
		mult = 2,
		color = Color3.fromRGB(255, 200, 40),
		ampX = 24,
		ampZ = 24,
		freqX = 0.21,
		freqZ = 0.13,
		phaseX = 4.2,
		phaseZ = 0.4,
	},
	{
		kind = "rainbow",
		radius = 1.5,
		mult = 5,
		color = Color3.fromRGB(255, 255, 255),
		ampX = 20,
		ampZ = 20,
		freqX = 0.29,
		freqZ = 0.23,
		phaseX = 1.0,
		phaseZ = 3.1,
		-- 低確率出現: CycleSeconds ごとに抽選し、当たった回だけ VisibleSeconds 秒あらわれる
		cycleSeconds = 75,
		visibleSeconds = 25,
		chance = 0.35,
	},
}
-- 2 つの面が同じ高さで重なると、描画がちらつく（Z ファイティング）。少しずらす量
Config.SurfaceGap = 0.06
Config.PlateHover = 0.8 -- 皿が底からどれだけ浮いているか
Config.TopBlockerHeight = 60 -- 水槽の真上に入れないようにする見えない壁の高さ
Config.RainbowTitle = "rainbow_legend"

-- ===== 水中ギミック =====
-- 水流リング: 円を描いて動き、くぐったコインを流れの向きに押し流す
Config.Rings = {
	{ height = 0.75, radius = 11, orbit = 20, speed = 0.22, phase = 0, push = 9, color = Color3.fromRGB(0, 255, 220) },
	{ height = 0.5, radius = 12, orbit = 16, speed = -0.3, phase = 2.1, push = 10, color = Color3.fromRGB(80, 160, 255) },
	{ height = 0.27, radius = 10, orbit = 22, speed = 0.18, phase = 4.0, push = 8, color = Color3.fromRGB(170, 110, 255) },
}
Config.RingSlow = 0.55 -- リングを通ってしばらくは沈む速さがこの倍率になる
Config.RingSlowSeconds = 1.5
Config.RingPushDecay = 2.0 -- 押し流す力が弱まるまでの秒数

-- ×2 分裂プリズム: 往復して動き、通ったコインが 2 枚に分かれる（1 枚のコインにつき 1 回まで）
Config.Prisms = {
	{ height = 0.62, radius = 4.5, amp = 26, speed = 0.27, phase = 0, angle = 30 },
	{ height = 0.38, radius = 4.5, amp = 24, speed = 0.33, phase = 1.7, angle = 120 },
}
Config.PrismKick = 4 -- 分裂したコインが左右に離れる速さ

-- リング通過・分裂の演出
Config.GimmickFx = {
	FlashSeconds = 0.8, -- リングが白く光ってふくらむ時間
	FlashScale = 0.35, -- ふくらむ量（1 + これ）
	BurstCount = 70,
	BurstSize = 2.4, -- 遠く（地上）からでも見える大きさの粒
	StreamCount = 40, -- 流れの向きに飛ぶ粒
	StreamSpeed = 30,
	TextSeconds = 1.4,
}

-- ===== 投下コインの配布 =====
Config.FirstPlayTokens = 10
Config.DailyTokens = 10
Config.StreakEvery = 3 -- 連続ログインがこの日数に達するごとに
Config.StreakBonus = 20
Config.PlayTimeRewards = {
	{ minutes = 5, tokens = 2 },
	{ minutes = 15, tokens = 3 },
	{ minutes = 30, tokens = 5 },
	{ minutes = 60, tokens = 10 },
}

-- ===== 転生（累計の投下回数で転生 → 配布コインが永続 +20%） =====
Config.RebirthDropsBase = 30 -- 必要投下回数 = 30 × (転生回数 + 1)
Config.RebirthBonusStep = 0.2

-- ===== 景品交換ショップ（景品コインで交換） =====
Config.MaxFish = 30
Config.FishLifetime = 72 * 3600
Config.OrnamentLifetime = 24 * 3600
Config.OrnamentSlots = 12
Config.OrnamentRingRadius = 38

Config.FishOrder = { "tetra", "clown", "angel", "koi", "manta" }
Config.Fish = {
	tetra = { name = "Neon Tetra", price = 100, size = 2.2, body = Color3.fromRGB(60, 200, 255), fin = Color3.fromRGB(255, 60, 90) },
	clown = { name = "Clownfish", price = 180, size = 2.8, body = Color3.fromRGB(255, 120, 30), fin = Color3.fromRGB(255, 255, 255) },
	angel = { name = "Angelfish", price = 350, size = 3.6, body = Color3.fromRGB(255, 230, 120), fin = Color3.fromRGB(80, 80, 120) },
	koi = { name = "Golden Koi", price = 800, size = 4.6, body = Color3.fromRGB(255, 190, 40), fin = Color3.fromRGB(255, 90, 40) },
	manta = { name = "Rainbow Manta", price = 2000, size = 7, body = Color3.fromRGB(150, 90, 255), fin = Color3.fromRGB(0, 255, 220) },
}
Config.FishSwim = {
	MinY = 0.12, -- 水槽の高さに対する割合
	MaxY = 0.9,
	SpeedMin = 0.05, -- 1 秒あたりの回転（ラジアン）
	SpeedMax = 0.12,
	TailSpeed = 9,
}

Config.OrnamentOrder = { "coral", "chest", "torii", "castle" }
Config.Ornaments = {
	coral = { name = "Coral", price = 200, color = Color3.fromRGB(255, 90, 140) },
	chest = { name = "Treasure Chest", price = 400, color = Color3.fromRGB(200, 130, 50) },
	torii = { name = "Torii Gate", price = 500, color = Color3.fromRGB(230, 50, 40) },
	castle = { name = "Neon Castle", price = 700, color = Color3.fromRGB(120, 90, 255) },
}

-- コスメ（一度交換すればずっと使える。カテゴリごとに 1 つ装備）
Config.CosmeticOrder = {
	"aura_aqua",
	"aura_gold",
	"aura_pink",
	"trail_bubble",
	"trail_rainbow",
	"title_diver",
	"title_master",
	"title_king",
}
Config.Cosmetics = {
	aura_aqua = { kind = "aura", name = "Aqua Aura", price = 500, color = Color3.fromRGB(0, 230, 255) },
	aura_gold = { kind = "aura", name = "Gold Aura", price = 900, color = Color3.fromRGB(255, 200, 40) },
	aura_pink = { kind = "aura", name = "Sakura Aura", price = 700, color = Color3.fromRGB(255, 120, 200) },
	trail_bubble = { kind = "trail", name = "Bubble Trail", price = 400, color = Color3.fromRGB(150, 230, 255) },
	trail_rainbow = { kind = "trail", name = "Rainbow Trail", price = 1200, color = Color3.fromRGB(255, 255, 255), rainbow = true },
	title_diver = { kind = "title", name = "Coin Diver", price = 300, color = Color3.fromRGB(120, 220, 255) },
	title_master = { kind = "title", name = "Tank Master", price = 800, color = Color3.fromRGB(120, 255, 170) },
	title_king = { kind = "title", name = "Jackpot King", price = 1500, color = Color3.fromRGB(255, 210, 60) },
	-- レインボー皿で当てたときだけ手に入る限定称号（price = 0 はショップに出さない）
	rainbow_legend = { kind = "title", name = "RAINBOW LEGEND", price = 0, color = Color3.fromRGB(255, 255, 255), rainbow = true },
}

-- ===== 演出 =====
-- 幻想的な水族館: 夕暮れのあとの青紫の空 + 明るめの環境光 + 強めのブルーム
Config.Lighting = {
	ClockTime = 19.2,
	GeographicLatitude = 30,
	Brightness = 3,
	ExposureCompensation = 0.5, -- 画面全体の明るさ
	EnvironmentDiffuseScale = 1,
	EnvironmentSpecularScale = 1,
	Ambient = Color3.fromRGB(110, 140, 190),
	OutdoorAmbient = Color3.fromRGB(140, 175, 225),
	Atmosphere = {
		Density = 0.3,
		Color = Color3.fromRGB(140, 205, 255),
		Decay = Color3.fromRGB(90, 80, 200),
		Glare = 0.4,
		Haze = 1.2,
	},
	Bloom = { Intensity = 1.2, Size = 32, Threshold = 0.85 },
	ColorCorrection = {
		Brightness = 0.05,
		Contrast = 0.1,
		Saturation = 0.25,
		TintColor = Color3.fromRGB(225, 240, 255),
	},
}

-- 広場の飾り（すべてパーツとパーティクル）
Config.Decor = {
	-- 宙に浮かぶクラゲのような光る玉
	OrbCount = 16,
	OrbRadiusMin = 80, -- 水槽の中心からの距離
	OrbRadiusMax = 150,
	OrbHeightMin = 14,
	OrbHeightMax = 34,
	OrbSizeMin = 3,
	OrbSizeMax = 6,
	OrbColors = {
		Color3.fromRGB(110, 230, 255),
		Color3.fromRGB(255, 140, 220),
		Color3.fromRGB(170, 130, 255),
		Color3.fromRGB(120, 255, 200),
	},
	OrbLightRange = 32,
	OrbLightBrightness = 2,
	-- 床の光る輪（水槽の中心からの半径）
	FloorRings = { 70, 96, 128, 165 },
	FloorRingColor = Color3.fromRGB(90, 220, 255),
	-- 空中を漂う光の粒（プランクトン）
	PlanktonArea = Vector3.new(360, 60, 360),
	PlanktonHeight = 32,
	PlanktonRate = 60,
	PlanktonColor = Color3.fromRGB(170, 240, 255),
	-- 台座のまわりから水槽を照らす明かり
	BaseLightCount = 8,
	BaseLightColor = Color3.fromRGB(120, 220, 255),
	BaseLightBrightness = 4,
	BaseLightRange = 45,
}

Config.Shake = {
	Duration = 0.6,
	Throw = 0.15,
	Land = 0.1,
	Jackpot = 0.8,
	NearJackpot = 0.35,
}

return Config
