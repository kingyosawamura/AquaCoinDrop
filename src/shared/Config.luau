--[[
	Config: ゲームの数値をすべてここにまとめる（コードに数値を直書きしない）。
	単位は stud（1 stud ≒ 0.28 m）。座標の原点は水槽の中心の真下（地上フロア）。
]]

local Config = {}

Config.MetersPerStud = 0.28 -- 画面に「何 m」と出すときの換算（Roblox 公式の目安）
Config.CoinTrackerMax = 5 -- 画面右に並べる自分のコインの数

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
Config.BestWinStoreName = "AquaCoinDrop_BestWin_v1" -- OrderedDataStore（1 回で獲得した最大の景品コイン）
Config.WinsTopic = "AquaCoinDrop_Wins" -- MessagingService（当たりを全サーバーに知らせる）
Config.RecentBoardSize = 8
Config.BestBoardSize = 10
Config.BestRefreshInterval = 60

-- ===== 操作 =====
Config.ActionCooldown = 0.25
Config.ThrowCooldown = 1.0
Config.MaxActiveCoinsPerPlayer = 10
Config.ThrowCounts = { 1, 3, 5 } -- 一度に投げられる枚数（デッキで選ぶ。最大 5 枚）
Config.DailyThrows = 10 -- 1 日にふつうのコストで投入できる回数（まとめて投げても 1 回と数える）
Config.OverLimitCostMult = 2 -- 11 回目からは、使う投下コインがこの倍数になる
Config.MultiSpread = 3.5 -- まとめて投げたコインが照準のまわりに散らばる半径
Config.MultiStagger = 0.12 -- まとめて投げたコインが 1 枚ずつ入る間隔（秒）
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
	RecentBoard = Vector3.new(-104, 0, 0), -- 最近の当たり（全サーバー）
	BestBoard = Vector3.new(104, 0, 0), -- いちばん大きく当てた人のランキング（全サーバー）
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
	SwayAmpMin = 2, -- 左右ゆらゆら（math.sin）の振れ幅
	SwayAmpMax = 5,
	SwayFreqMin = 0.9,
	SwayFreqMax = 1.6,
	DriftMax = 0.8, -- ランダムな横流れ（小さいほど狙ったところに落ちる）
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

-- ===== 底の皿 =====
-- 中央の皿（直径 = コイン 1.5 枚分）に入ると、底に溜まっている全コインを総取り。
-- まわりの 3 枚（直径 = コイン 2 枚分）は中央のまわりをゆっくり回っていて、入ると +30 枚。
-- 位置 = 水槽の中心 + 半径 orbit の円の上（角度 = orbitSpeed × 時刻 + orbitPhase）
Config.Plates = {
	{
		kind = "center",
		label = "JACKPOT",
		takeAll = true, -- 底のコインを全部回収
		radius = Config.Coin.Diameter * 1.5 / 2,
		color = Color3.fromRGB(255, 205, 60),
		orbit = 0,
		orbitSpeed = 0,
		orbitPhase = 0,
	},
	{
		kind = "ring",
		label = "+30",
		fixed = 30, -- 決まった枚数をもらえる
		radius = Config.Coin.Diameter,
		color = Color3.fromRGB(120, 230, 255),
		orbit = 13,
		orbitSpeed = 0.12,
		orbitPhase = 0,
	},
	{
		kind = "ring",
		label = "+30",
		fixed = 30,
		radius = Config.Coin.Diameter,
		color = Color3.fromRGB(120, 230, 255),
		orbit = 13,
		orbitSpeed = 0.12,
		orbitPhase = math.pi * 2 / 3,
	},
	{
		kind = "ring",
		label = "+30",
		fixed = 30,
		radius = Config.Coin.Diameter,
		color = Color3.fromRGB(120, 230, 255),
		orbit = 13,
		orbitSpeed = 0.12,
		orbitPhase = math.pi * 4 / 3,
	},
}
Config.JackpotTitle = "jackpot_legend" -- 中央の皿で当てたときにもらえる限定称号
Config.NearMissMargin = 3 -- 皿のふちからこの距離以内に落ちたら「SO CLOSE!」

-- 2 つの面が同じ高さで重なると、描画がちらつく（Z ファイティング）。少しずらす量
Config.SurfaceGap = 0.06
Config.PlateHover = 0.8 -- 皿が底からどれだけ浮いているか
Config.TopBlockerHeight = 60 -- 水槽の真上に入れないようにする見えない壁の高さ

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

-- ===== 毎日のミッション（日付ごとに MissionsPerDay 個を選ぶ。全員同じ） =====
Config.MissionsPerDay = 3
Config.MissionOrder = { "drop5", "drop15", "ring3", "split1", "plate1", "fish1", "play10", "drop30" }
Config.MissionDefs = {
	drop5 = { id = "drop5", kind = "drops", goal = 5, reward = 3, text = "Drop 5 coins" },
	drop15 = { id = "drop15", kind = "drops", goal = 15, reward = 6, text = "Drop 15 coins" },
	drop30 = { id = "drop30", kind = "drops", goal = 30, reward = 10, text = "Drop 30 coins" },
	ring3 = { id = "ring3", kind = "ring", goal = 3, reward = 4, text = "Send coins through rings 3 times" },
	split1 = { id = "split1", kind = "split", goal = 1, reward = 4, text = "Split a coin with a prism" },
	plate1 = { id = "plate1", kind = "plateWins", goal = 1, reward = 6, text = "Land a coin on any plate" },
	fish1 = { id = "fish1", kind = "fish", goal = 1, reward = 5, text = "Release a fish into the tank" },
	play10 = { id = "play10", kind = "minutes", goal = 10, reward = 3, text = "Play for 10 minutes" },
}

-- 魚の図鑑: 全種類を放流するともらえる称号
Config.CollectorTitle = "title_collector"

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
	-- 以下は price = 0: ショップでは買えない限定称号（手に入れたらショップの STYLE に出る）
	jackpot_legend = { kind = "title", name = "JACKPOT LEGEND", price = 0, color = Color3.fromRGB(255, 255, 255), rainbow = true },
	title_collector = { kind = "title", name = "Aquarium Collector", price = 0, color = Color3.fromRGB(120, 255, 230) },
}

-- JACKPOT が増えるほど水槽が金色に明るくなる（初期枚数 + Full で最大）
Config.JackpotGlow = {
	Full = 800,
	Color = Color3.fromRGB(255, 225, 140),
	WaterMix = 0.35, -- 水の色をどこまで金色に寄せるか
	LightBoost = 1.5, -- 水槽の明かりの明るさを最大で (1 + これ) 倍
}
Config.JackpotMilestones = { 500, 1000, 2000, 5000 } -- この枚数を超えたらお知らせ

-- 水中のコインのキラン（反射のきらめき）
Config.Glint = {
	FallingMin = 1.2, -- 沈んでいるコイン: この秒数の間でランダムに光る
	FallingMax = 3.5,
	PileInterval = 0.25, -- 底のコイン: この秒数ごとにどれか 1 枚が光る
	PileMaxDistance = 380, -- カメラからこれより遠い底のコインは光らせない
	SizeScale = 2.4, -- 星の大きさ（コインの直径 × これ）
	Seconds = 0.45,
	Color = Color3.fromRGB(255, 255, 230),
}

-- 来場者 NPC（にぎやかさの演出。本物のプレイヤーのふりはしない: 名前なし・当たり判定やランキングに関わらない）
Config.Npc = {
	Count = 8,
	WalkSpeed = 9,
	AreaMin = 62, -- 歩き回る範囲（水槽の中心からの距離）
	AreaMax = 140,
	IdleMin = 2,
	IdleMax = 6,
	ThrowChance = 0.3, -- 行動を選ぶたびに、デッキへ上がってコインを投げる確率
	LookUpChance = 0.35, -- 水槽のそばで見上げる確率
	DeckStay = 3,
	WatchMin = 6,
	WatchMax = 12,
	CheerSeconds = 3,
	CheerRadius = 200,
	SkinColors = {
		Color3.fromRGB(255, 220, 185),
		Color3.fromRGB(240, 195, 150),
		Color3.fromRGB(200, 150, 110),
		Color3.fromRGB(150, 105, 75),
	},
	ShirtColors = {
		Color3.fromRGB(60, 170, 255),
		Color3.fromRGB(255, 110, 150),
		Color3.fromRGB(255, 200, 70),
		Color3.fromRGB(110, 220, 140),
		Color3.fromRGB(170, 120, 255),
		Color3.fromRGB(255, 140, 70),
		Color3.fromRGB(240, 240, 250),
	},
	PantsColors = {
		Color3.fromRGB(40, 50, 80),
		Color3.fromRGB(70, 60, 50),
		Color3.fromRGB(30, 30, 35),
		Color3.fromRGB(80, 100, 140),
	},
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
