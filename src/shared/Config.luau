--[[
	Config: ゲームの数値をすべてここにまとめる（コードに数値を直書きしない）。
	単位は stud（1 stud ≒ 0.28 m）。座標の原点はメインの水槽（CORAL REEF）の中心の真下（地上フロア）。
	水槽は Config.Tanks に 3 つ並んでいて、ゲーム中は番号（1, 2, 3）で呼ぶ。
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
Config.LobbyWalkSpeed = 20

-- ===== 水槽（3 つ共通の見た目） =====
Config.Tank = {
	FloorY = 4, -- 水槽の底（皿やコインが乗る面）の高さ
	PedestalExtra = 7, -- 台座の半径 = 水槽の半径 + これ
	-- 水の外側のガラスの筒（縦の枠と、光の映り込みの筋でガラスの面を見せる）
	Glass = {
		Thickness = 0.6, -- 水の外側にどれだけ厚くするか
		Color = Color3.fromRGB(200, 240, 255),
		Transparency = 0.82,
		Reflectance = 0.3,
		FrameCount = 12, -- 縦の枠の本数
		FrameWidth = 0.9,
		StreakCount = 24, -- 映り込みの白い筋の本数
		StreakWidths = { 0.5, 1.4, 0.8 },
		StreakTransparency = 0.8,
	},
	LightBrightness = 3,
	LightRange = 70,
	FeverColor = Color3.fromRGB(255, 200, 40),
	FeverSeconds = 10,
	BubbleRate = 12,
	-- 水面（薄い板 + 光の波紋 + きらめき）
	Surface = {
		Depth = 0.35, -- 水の上端からどれだけ下に張るか
		Transparency = 0.55,
		Reflectance = 0.25,
		BobAmount = 0.15, -- 上下のゆれ
		RippleInterval = 0.3, -- この秒数ごとに波紋が 1 つ広がる（水槽ごと）
		RippleSizeMin = 6,
		RippleSizeMax = 18,
		RippleSeconds = 2.2,
		GlintInterval = 0.25,
	},
}

local COIN_DIAMETER = 3 -- コインの直径（Config.Coin.Diameter と同じ。皿の大きさの基準）

-- 皿の並び: 中央に赤い総取りの皿（直径 = コイン 1.5 枚分）、まわりをピンクの皿 3 枚（直径 = コイン 2 枚分）が回る
local function plateSet(orbit: number, orbitSpeed: number, fixed: number)
	local plates = {
		{
			kind = "center",
			label = "JACKPOT",
			takeAll = true, -- 底のコインを全部回収
			radius = COIN_DIAMETER * 1.5 / 2,
			color = Color3.fromRGB(255, 40, 50), -- 赤
			orbit = 0,
			orbitSpeed = 0,
			orbitPhase = 0,
		},
	}
	for k = 0, 2 do
		table.insert(plates, {
			kind = "ring",
			label = "+" .. fixed,
			fixed = fixed, -- 決まった枚数をもらえる
			radius = COIN_DIAMETER,
			color = Color3.fromRGB(255, 120, 200), -- ピンク
			orbit = orbit,
			orbitSpeed = orbitSpeed,
			orbitPhase = k * math.pi * 2 / 3,
		})
	end
	return plates
end

-- 3 つの水槽。番号の順（1 = メイン）
--   Rings: 水流リング（円を描いて動き、くぐったコインを流れの向きに押し流す）
--   Prisms: ×2 分裂プリズム（往復して動き、通ったコインが 2 枚に分かれる）
--   CostMult: 1 枚投げるのに使う投下コインの倍率 / JackpotInitial: 底に最初から沈んでいる枚数
Config.Tanks = {
	{
		id = "coral",
		name = "CORAL REEF",
		Theme = "reef", -- 沈没船・宝箱・海藻
		Center = Vector3.new(0, 0, 0),
		Radius = 45,
		Height = 300, -- 約 84 m
		WaterColor = Color3.fromRGB(70, 200, 255),
		WaterTransparency = 0.7,
		SurfaceColor = Color3.fromRGB(170, 240, 255),
		FloorColor = Color3.fromRGB(78, 66, 48), -- 暗めの砂でコインを目立たせる
		LightColor = Color3.fromRGB(110, 225, 255),
		FrameColor = Color3.fromRGB(170, 230, 255),
		CostMult = 1,
		JackpotInitial = 200,
		Plates = plateSet(13, 0.12, 30),
		Rings = {
			{ height = 0.75, radius = 11, orbit = 20, speed = 0.22, phase = 0, push = 9, color = Color3.fromRGB(0, 255, 220) },
			{ height = 0.5, radius = 12, orbit = 16, speed = -0.3, phase = 2.1, push = 10, color = Color3.fromRGB(80, 160, 255) },
			{ height = 0.27, radius = 10, orbit = 22, speed = 0.18, phase = 4.0, push = 8, color = Color3.fromRGB(170, 110, 255) },
		},
		Prisms = {
			{ height = 0.62, radius = 4.5, amp = 26, speed = 0.27, phase = 0, angle = 30 },
			{ height = 0.38, radius = 4.5, amp = 24, speed = 0.33, phase = 1.7, angle = 120 },
		},
		UpPad = Vector3.new(30, 0.05, 82), -- 地上のワープパッド（地面と面が重ならないよう少し浮かせる）
		FacingAngle = 90, -- スポーンのある方角（度）。デッキの到着位置・階段の入口・看板の向き
		StairTurns = 3, -- らせん階段の巻き数
	},
	{
		id = "deep",
		name = "DEEP SEA",
		Theme = "deep", -- 光るサンゴ・暗い岩・チューブワーム
		Center = Vector3.new(-210, 0, -40),
		Radius = 32,
		Height = 400, -- 細くて高い: 長く落ちる
		WaterColor = Color3.fromRGB(25, 55, 140),
		WaterTransparency = 0.62,
		SurfaceColor = Color3.fromRGB(90, 140, 255),
		FloorColor = Color3.fromRGB(28, 28, 42),
		LightColor = Color3.fromRGB(120, 100, 255),
		FrameColor = Color3.fromRGB(150, 110, 255),
		CostMult = 1,
		JackpotInitial = 200,
		Plates = plateSet(10, 0.22, 30), -- まわりの皿が速く回る
		Rings = {
			{ height = 0.85, radius = 8, orbit = 12, speed = 0.4, phase = 0, push = 11, color = Color3.fromRGB(0, 255, 240) },
			{ height = 0.68, radius = 8, orbit = 14, speed = -0.45, phase = 1.3, push = 12, color = Color3.fromRGB(120, 140, 255) },
			{ height = 0.5, radius = 9, orbit = 10, speed = 0.5, phase = 2.6, push = 12, color = Color3.fromRGB(200, 90, 255) },
			{ height = 0.33, radius = 8, orbit = 13, speed = -0.38, phase = 3.9, push = 11, color = Color3.fromRGB(0, 200, 255) },
			{ height = 0.17, radius = 8, orbit = 11, speed = 0.42, phase = 5.2, push = 10, color = Color3.fromRGB(255, 100, 220) },
		},
		Prisms = {
			{ height = 0.75, radius = 4, amp = 16, speed = 0.4, phase = 0, angle = 0 },
			{ height = 0.45, radius = 4, amp = 15, speed = 0.45, phase = 1.2, angle = 60 },
			{ height = 0.25, radius = 4, amp = 16, speed = 0.5, phase = 2.4, angle = 120 },
		},
		UpPad = Vector3.new(-140, 0.05, 44),
		FacingAngle = 31,
		StairTurns = 4,
	},
	{
		id = "royal",
		name = "ROYAL PALACE",
		Theme = "royal", -- 崩れた柱・王冠・宝箱の山
		Center = Vector3.new(210, 0, -40),
		Radius = 58,
		Height = 170, -- 太くて低い: すぐ結果が出る
		WaterColor = Color3.fromRGB(150, 210, 255),
		WaterTransparency = 0.72,
		SurfaceColor = Color3.fromRGB(255, 240, 190),
		FloorColor = Color3.fromRGB(60, 30, 85),
		LightColor = Color3.fromRGB(255, 215, 140),
		FrameColor = Color3.fromRGB(255, 210, 90),
		CostMult = 2, -- 高級: 1 枚投げるのに 2 枚
		JackpotInitial = 500,
		Plates = plateSet(18, 0.1, 60), -- まわりの皿は +60
		Rings = {
			{ height = 0.5, radius = 13, orbit = 24, speed = 0.15, phase = 0, push = 7, color = Color3.fromRGB(255, 220, 120) },
		},
		Prisms = {
			{ height = 0.7, radius = 5, amp = 30, speed = 0.2, phase = 0, angle = 45 },
		},
		UpPad = Vector3.new(140, 0.05, 44),
		FacingAngle = 149,
		StairTurns = 2,
	},
}

-- ===== 投下デッキ（水槽のてっぺんを一周する足場） =====
Config.Deck = {
	Gap = 1, -- 内側の半径 = 水槽の半径 + これ
	Width = 16, -- 外側の半径 = 内側 + これ
	Segments = 48,
	Thickness = 2,
	RailHeight = 10, -- ジャンプで越えられない高さ
	Color = Color3.fromRGB(60, 110, 160),
}

-- ===== らせん階段（地上からデッキの外側まで、水槽のまわりを巻くゆるやかな坂） =====
Config.Stairs = {
	Width = 8,
	Thickness = 1,
	SegmentsPerTurn = 48,
	RailHeight = 3, -- 見た目のガラスの手すり
	ColliderHeight = 9, -- 透明な当たり判定（ジャンプで越えられない）
	Color = Color3.fromRGB(70, 120, 175),
	EdgeColor = Color3.fromRGB(120, 230, 255),
	PillarEvery = 8, -- この段数ごとに支柱
	TopOpening = 18, -- デッキ側の手すりを開けておく角度（度）
	ViewGap = 6, -- 観覧位置 = 階段の外側 + これ
}

-- ===== 地上フロアの配置 =====
Config.Lobby = {
	-- スポーン地点（水槽のすぐ前の床）。default.project.json の LobbySpawn の Position と同じ値にしておく
	Spawn = Vector3.new(0, 0, 88),
	PadSize = Vector3.new(14, 1, 14),
	ShopBooth = Vector3.new(-34, 0, 104),
	JackpotBoard = Vector3.new(-84, 0, 64), -- 3 つの水槽の JACKPOT 一覧
	ContributorBoard = Vector3.new(84, 0, 64),
	RecentBoard = Vector3.new(-120, 0, 112), -- 最近の当たり（全サーバー）
	BestBoard = Vector3.new(120, 0, 112), -- いちばん大きく当てた人のランキング（全サーバー）
	BoardSize = Vector2.new(44, 30),
}

-- ===== コイン =====
Config.Coin = {
	Diameter = COIN_DIAMETER,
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
	Color = Color3.fromRGB(255, 170, 45), -- 少しオレンジ寄りの金色
	MineColor = Color3.fromRGB(90, 255, 170), -- 自分が投げたコインは、自分の画面ではこの色に見える
	PileHighlight = Color3.fromRGB(255, 200, 110), -- 底のコインの色のばらつき
	BigColor = Color3.fromRGB(255, 140, 20),
}

-- ===== ジャックポット（水槽ごとに別。最初の枚数は Config.Tanks の JackpotInitial） =====
Config.Jackpot = {
	MissAdd = 1, -- 外れたコイン 1 枚で増える枚数
	BigMissAdd = 3, -- 外れた超巨大コイン
	MaxPileParts = 320, -- 底に見せるコインパーツの上限（多すぎると重いので）
	BigRewardMult = 3, -- 超巨大コインで当てたときの倍率
}

Config.JackpotTitle = "jackpot_legend" -- 中央の皿で当てたときにもらえる限定称号
Config.NearMissMargin = 3 -- 皿のふちからこの距離以内に落ちたら「SO CLOSE!」

-- ===== 海底の飾り（見た目だけ。水槽のテーマごと） =====
Config.Seabed = {
	Seed = 77, -- 毎回同じ配置にする
	ClearRadius = 20, -- 皿の通り道には何も置かない（まわりの皿の軌道 + この余白）
	ClearMargin = 6,
	WoodColor = Color3.fromRGB(95, 62, 38),
	WoodDark = Color3.fromRGB(60, 40, 26),
	RockColor = Color3.fromRGB(85, 95, 105),
	SeaweedColor = Color3.fromRGB(40, 150, 80),
	-- reef（CORAL REEF）
	Ship = { Angle = 210, Radius = 30, Length = 22, Tilt = 22, Sink = 1.2, MastHeight = 16 },
	Chests = {
		{ angle = 40, radius = 30, yaw = 20 },
		{ angle = 120, radius = 34, yaw = -40 },
		{ angle = 300, radius = 28, yaw = 70 },
	},
	RockCount = 12,
	BarrelCount = 4,
	SeaweedCount = 14,
	SeaweedSway = 0.18, -- 揺れる角度（ラジアン）
	VentIntervalMin = 1.5, -- どこかの口からポコポコと気泡が出る間隔
	VentIntervalMax = 4,
	VentBurst = 14,
	-- deep（DEEP SEA）: 光るサンゴとチューブワーム
	GlowCoralCount = 16,
	GlowColors = { Color3.fromRGB(0, 255, 230), Color3.fromRGB(190, 90, 255), Color3.fromRGB(80, 140, 255) },
	TubeCount = 10,
	-- royal（ROYAL PALACE）: 崩れた大理石の柱・王冠・宝箱
	ColumnCount = 8,
	MarbleColor = Color3.fromRGB(235, 230, 245),
	GoldColor = Color3.fromRGB(255, 205, 70),
	RoyalChestCount = 5,
	CrownCount = 3,
}

-- 2 つの面が同じ高さで重なると、描画がちらつく（Z ファイティング）。少しずらす量
Config.SurfaceGap = 0.06
Config.PlateHover = 0.8 -- 皿が底からどれだけ浮いているか
Config.TopBlockerHeight = 60 -- 水槽の真上に入れないようにする見えない壁の高さ

-- ===== 水中ギミック =====
-- ===== 水中ギミック（共通の数値。リングとプリズムの一覧は Config.Tanks） =====
Config.RingSlow = 0.55 -- リングを通ってしばらくは沈む速さがこの倍率になる
Config.RingSlowSeconds = 1.5
Config.RingPushDecay = 2.0 -- 押し流す力が弱まるまでの秒数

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
Config.MaxFish = 30 -- 水槽ごと
Config.FishLifetime = 72 * 3600
Config.OrnamentLifetime = 24 * 3600
Config.OrnamentSlots = 12 -- 水槽ごと
Config.OrnamentRingFrac = 0.84 -- 飾りを置く円の半径 = 水槽の半径 × これ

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
	AreaBand = 45, -- 歩き回る範囲（どれかの水槽の観覧位置から、外側へこの幅）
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

-- ===== 音 =====
Config.Audio = {
	-- アップロードした BGM の曲（Creator Dashboard でアップロードした音声の ID）。
	-- 例: "rbxassetid://1234567890"。空のときは、標準の電子音でプログラム演奏する BGM になる
	MainTrack = "rbxassetid://114321444413172", -- AquaCoinDrop Main BGM（Suno・有料プランで作成）
	MainTrackVolume = 0.5,
	FeverPlaybackSpeed = 1.06, -- フィーバー中は曲を少しだけ速く・高くして盛り上げる
	MusicVolume = 0.4, -- BGM 全体の音量
	Bpm = 128,
	Transpose = 0, -- BGM 全体の音の高さ（半音）
	CountdownSeconds = 3, -- 自分のコインが着地するこの秒数前から、1 秒ごとにピッと鳴らす
	ShowerClinks = 24, -- ジャックポットでジャラジャラ鳴るチャリンの数
	ShowerSeconds = 1.4,
	TickInterval = 0.05, -- 数字が増えるときのチチチの間隔
}

Config.Shake = {
	Duration = 0.6,
	Throw = 0.15,
	Land = 0.1,
	Jackpot = 0.8,
	NearJackpot = 0.35,
}

return Config
