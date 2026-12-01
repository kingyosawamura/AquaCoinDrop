--[[
	PlayerData: セーブデータの読み込み・保存・セッションロック。

	■ セッションロックとは
	  同じプレイヤーが「サーバー A から抜けた直後にサーバー B に入る」と、A の保存が終わる前に
	  B が古いデータを読んでしまい、進行が巻き戻る（＝アイテム増殖などのバグの原因）。
	  そこで保存データに「今このサーバー(JobId)が使用中」という印 lock を書き込み、
	  他のサーバーはロックが外れる（または古くなる）まで読み込みを待つ。

	■ 保存の流れ
	  - 入室時: UpdateAsync でロックを取得しながら読み込む（ロック中ならリトライ）
	  - 60 秒ごと: 自動セーブ（ロックの時刻も更新 = 生きている印）
	  - 退室時 / サーバー終了時: 保存してロックを解除
	  - 失敗時: 指数バックオフで再試行。最後まで失敗したら警告を出す

	■ Studio での動作
	  API アクセスがオフ / 未公開の場所では、保存なしモード（その回だけの記録）で動く。
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)

export type Cosmetics = {
	owned: { [string]: boolean },
	aura: string, -- 装備中のキー（"" = なし）
	trail: string,
	title: string,
}

export type Data = {
	tokens: number, -- 投下コイン（プレイチケット）
	goldCoins: number, -- 超巨大ゴールドコイン（課金）の所持数
	prize: number, -- 景品コイン（総取りで獲得。ショップで使う）
	totalPrize: number, -- 累計獲得した景品コイン
	bestWin: number,
	wins: number,
	drops: number, -- 累計投下枚数
	throwDay: number, -- throwsToday を数えている日（UTC の日番号）
	throwsToday: number, -- 今日の投入回数
	dropsSinceRebirth: number,
	rebirths: number,
	fishReleased: number,
	fishBook: { [string]: number }, -- 図鑑: 種類ごとの放流数
	missionDay: number,
	missionProgress: { [string]: number },
	missionClaimed: { [string]: boolean },
	cosmetics: Cosmetics,
	-- デイリー
	streak: number,
	lastDailyDay: number,
	-- プレイ時間報酬（その日の分）
	playDay: number,
	playSeconds: number,
	playClaimed: { [string]: boolean },
	receipts: { [string]: boolean },
	receiptOrder: { string },
}

type Profile = {
	data: Data,
	persistent: boolean, -- DataStore に保存するか
	saving: boolean,
	lockLost: boolean,
}

local DEFAULT: Data = {
	tokens = Config.FirstPlayTokens, -- 初回プレイ時に 10 枚
	goldCoins = 0,
	prize = 0,
	totalPrize = 0,
	bestWin = 0,
	wins = 0,
	drops = 0,
	throwDay = -1,
	throwsToday = 0,
	dropsSinceRebirth = 0,
	rebirths = 0,
	fishReleased = 0,
	fishBook = {},
	missionDay = -1,
	missionProgress = {},
	missionClaimed = {},
	cosmetics = { owned = {}, aura = "", trail = "", title = "" },
	streak = 0,
	lastDailyDay = -1,
	playDay = -1,
	playSeconds = 0,
	playClaimed = {},
	receipts = {},
	receiptOrder = {},
}

local SCHEMA_VERSION = 1
local IS_STUDIO = RunService:IsStudio()
local JOB_ID = (game.JobId ~= "" and game.JobId) or ("studio-" .. HttpService:GenerateGUID(false))

local PlayerData = {}

local profiles: { [Player]: Profile } = {}
local changedCallbacks: { (Player) -> () } = {}

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[PlayerData] DataStore unavailable, running without saves:", result)
	end
end

-- ===== ユーティリティ =====

local function deepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value :: any do
		out[k] = deepCopy(v)
	end
	return out :: any
end

-- 保存データに無い項目を既定値で埋める（アップデートで項目が増えても壊れない）
local function fill(data: { [string]: any }, template: { [string]: any })
	for k, v in template do
		if data[k] == nil or type(data[k]) ~= type(v) then
			data[k] = deepCopy(v)
		elseif type(v) == "table" and next(v) ~= nil then
			fill(data[k], v) -- levels のような中身のある表は中まで埋める
		end
	end
end

local function reconcile(data: { [string]: any }): Data
	fill(data, DEFAULT :: any)
	return data :: any
end

local function migrate(record: any): { [string]: any }
	if type(record) ~= "table" then
		return {}
	end
	return record
end

local function keyFor(player: Player): string
	return "u_" .. player.UserId
end

local function isLockedByOther(lock: any): boolean
	if type(lock) ~= "table" or lock.job == JOB_ID then
		return false
	end
	-- Studio のテストセッションどうしはロックを奪ってよい（Play を止めてすぐ再開するため）
	if IS_STUDIO and type(lock.job) == "string" and string.sub(lock.job, 1, 7) == "studio-" then
		return false
	end
	return os.time() - (tonumber(lock.t) or 0) < Config.SessionLockStaleSeconds
end

local function fireChanged(player: Player)
	for _, cb in changedCallbacks do
		task.spawn(cb, player)
	end
end

local function refresh(player: Player)
	local profile = profiles[player]
	local stats = player:FindFirstChild("leaderstats")
	if not profile or not stats then
		return
	end
	local data = profile.data;
	-- 桁が大きくなるので、景品コインは短縮表記の文字列で表示する
	(stats:FindFirstChild("Prize") :: StringValue).Value = Format.number(data.prize);
	(stats:FindFirstChild("Wins") :: IntValue).Value = data.wins;
	(stats:FindFirstChild("Rebirths") :: IntValue).Value = data.rebirths
end

-- ===== 読み込み =====

-- 戻り値: data（nil なら失敗）, 失敗理由, 保存なしモードにすべきか
local function loadFromStore(player: Player): (any, string?, boolean)
	for attempt = 1, Config.LoadRetries do
		local loaded = nil
		local locked = false
		local ok, err = pcall(function()
			(store :: DataStore):UpdateAsync(keyFor(player), function(old)
				loaded = nil
				locked = false
				local record = migrate(old)
				if isLockedByOther(record.lock) then
					locked = true
					return nil -- 書き込まずに中止
				end
				record.lock = { job = JOB_ID, t = os.time() }
				record.v = SCHEMA_VERSION
				loaded = record.data or {}
				return record
			end)
		end)

		if ok and not locked then
			return loaded, nil, false
		end
		if not ok then
			warn(string.format("[PlayerData] Load attempt %d failed for %s: %s", attempt, player.Name, tostring(err)))
			if IS_STUDIO then
				-- Studio で API アクセスがオフのときなど。保存なしで遊べるようにする
				return nil, tostring(err), true
			end
		else
			warn(string.format("[PlayerData] %s is locked by another server, retrying (%d)", player.Name, attempt))
		end
		if player.Parent == nil then
			return nil, "left", false
		end
		task.wait(Config.LoadRetryDelay)
	end
	return nil, "session locked or DataStore unavailable", false
end

-- ===== 保存 =====

local function save(player: Player, release: boolean): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	if not profile.persistent then
		return true
	end
	if profile.lockLost then
		return false
	end

	while profile.saving do
		task.wait()
	end
	profile.saving = true

	local snapshot = deepCopy(profile.data)
	local success = false
	for attempt = 1, Config.SaveRetries do
		local lost = false
		local ok, err = pcall(function()
			(store :: DataStore):UpdateAsync(keyFor(player), function(old)
				lost = false
				local record = migrate(old)
				if isLockedByOther(record.lock) then
					lost = true
					return nil
				end
				record.data = snapshot
				record.v = SCHEMA_VERSION
				record.lock = if release then nil else { job = JOB_ID, t = os.time() }
				return record
			end)
		end)
		if ok then
			if lost then
				-- 別サーバーにロックを奪われた = こちらのデータは古い。上書きしない
				warn("[PlayerData] Session lock lost for", player.Name, "- not overwriting")
				profile.lockLost = true
			else
				success = true
			end
			break
		end
		warn(string.format("[PlayerData] Save attempt %d failed for %s: %s", attempt, player.Name, tostring(err)))
		task.wait(2 ^ attempt)
	end

	profile.saving = false
	return success
end

-- ===== 公開 API =====

function PlayerData.load(player: Player): boolean
	local data: Data
	local persistent = false

	if store then
		local loaded, err, fallback = loadFromStore(player)
		if loaded ~= nil then
			data = reconcile(loaded)
			persistent = true
		elseif fallback then
			warn("[PlayerData] Studio: running without saves for", player.Name)
			data = deepCopy(DEFAULT)
		else
			if player.Parent then
				player:Kick("Your save data could not be loaded (" .. tostring(err) .. "). Please rejoin in a minute.")
			end
			return false
		end
	else
		data = deepCopy(DEFAULT)
	end

	profiles[player] = { data = data, persistent = persistent, saving = false, lockLost = false }

	-- 読み込み中に退室していたら、ロックだけ解除して終わる
	if player.Parent == nil then
		save(player, true)
		profiles[player] = nil
		return false
	end

	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	for _, def in { { "Prize", "StringValue" }, { "Wins", "IntValue" }, { "Rebirths", "IntValue" } } do
		local v = Instance.new(def[2])
		v.Name = def[1]
		v.Parent = stats
	end
	stats.Parent = player

	refresh(player)
	fireChanged(player)
	return true
end

function PlayerData.isLoaded(player: Player): boolean
	return profiles[player] ~= nil
end

function PlayerData.get(player: Player): Data?
	local profile = profiles[player]
	return profile and profile.data
end

-- データを書き換えるときは必ずこれを通す（表示更新とクライアント同期が自動で走る）
function PlayerData.update(player: Player, fn: (Data) -> ())
	local profile = profiles[player]
	if not profile then
		return
	end
	fn(profile.data)
	refresh(player)
	fireChanged(player)
end

function PlayerData.onChanged(cb: (Player) -> ())
	table.insert(changedCallbacks, cb)
end

-- 課金処理など「保存が成功したことを確認したい」とき用
function PlayerData.saveNow(player: Player): boolean
	return save(player, false)
end

-- レシートを記録（古いものから捨てる）
function PlayerData.recordReceipt(data: Data, purchaseId: string)
	data.receipts[purchaseId] = true
	table.insert(data.receiptOrder, purchaseId)
	while #data.receiptOrder > Config.MaxStoredReceipts do
		local oldest = table.remove(data.receiptOrder, 1)
		if oldest then
			data.receipts[oldest] = nil
		end
	end
end

function PlayerData.forgetReceipt(data: Data, purchaseId: string)
	data.receipts[purchaseId] = nil
	local i = table.find(data.receiptOrder, purchaseId)
	if i then
		table.remove(data.receiptOrder, i)
	end
end

function PlayerData.remove(player: Player)
	if profiles[player] then
		save(player, true)
		profiles[player] = nil
	end
end

-- サーバー終了時（BindToClose）。全員分を並列で保存し、終わるまで待つ（最大 25 秒）
function PlayerData.saveAll()
	local pending = 0
	for player in profiles do
		pending += 1
		task.spawn(function()
			save(player, true)
			pending -= 1
		end)
	end
	local deadline = os.clock() + 25
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end

-- 自動セーブ
task.spawn(function()
	while true do
		task.wait(Config.AutosaveInterval)
		for player, profile in profiles do
			if profile.persistent then
				task.spawn(save, player, false)
			end
		end
	end
end)

return PlayerData
