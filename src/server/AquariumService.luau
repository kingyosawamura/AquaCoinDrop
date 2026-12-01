--[[
	AquariumService: 水槽の魚・底のオブジェ（全サーバー共通）と、歴代アクアリウム貢献者ボード。

	■ 全サーバー共通のしくみ
	  - 水槽の中身は DataStore の 1 つのキー（Config.AquariumKey）にまとめて保存する
	  - 放流したら UpdateAsync で書き込み → MessagingService で他のサーバーへ「変わったよ」と知らせる
	  - 知らせが届かなかったときのために、Config.AquariumPollInterval 秒ごとにも読み直す
	  - 魚・オブジェは放流先の水槽（tank = 水槽の番号）を持つ。古いデータで tank が無いものはメインの水槽（1）
	  - 魚は水槽ごとに最大 30 匹（超えたら古い順に消える）・72 時間で消える。オブジェは水槽ごとに 12 スロット・24 時間
	  - 中身は JSON にして ReplicatedStorage.State.Aquarium に置く → クライアントが魚を描いて泳がせる

	■ 貢献者ボード
	  OrderedDataStore に「ユーザー ID → 放流数」を記録し、上位をボードに表示する（永続）。

	■ Studio で API が使えないとき
	  そのサーバーの中だけで動く「保存なしモード」になる。
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)

local AquariumValue = ReplicatedStorage:WaitForChild("State"):WaitForChild("Aquarium") :: StringValue

local AquariumService = {}

export type FishEntry = { id: string, uid: number, name: string, sp: string, t: number, tank: number? }
export type OrnamentEntry = { id: string, uid: number, name: string, kind: string, slot: number, t: number, tank: number? }
type TankState = { fish: { FishEntry }, orn: { OrnamentEntry } }

local IS_STUDIO = RunService:IsStudio()

local state: TankState = { fish = {}, orn = {} }
local store: DataStore? = nil
local ordered: OrderedDataStore? = nil
local world: any = nil

-- 保存なしモード用の貢献者記録
local localContrib: { [number]: number } = {}
local nameCache: { [number]: string } = {}

do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.AquariumStoreName)
	end)
	if ok then
		store = result
	end
	local ok2, result2 = pcall(function()
		return DataStoreService:GetOrderedDataStore(Config.ContributorStoreName)
	end)
	if ok2 then
		ordered = result2
	end
end

-- ===== 状態の整理 =====

local function sanitize(raw: any): TankState
	if type(raw) ~= "table" then
		return { fish = {}, orn = {} }
	end
	return {
		fish = if type(raw.fish) == "table" then raw.fish else {},
		orn = if type(raw.orn) == "table" then raw.orn else {},
	}
end

-- 期限切れを取り除く。戻り値: 何か消えたか
local function prune(s: TankState, now: number): boolean
	local changed = false
	for i = #s.fish, 1, -1 do
		if now - (tonumber(s.fish[i].t) or 0) >= Config.FishLifetime then
			table.remove(s.fish, i)
			changed = true
		end
	end
	for i = #s.orn, 1, -1 do
		if now - (tonumber(s.orn[i].t) or 0) >= Config.OrnamentLifetime then
			table.remove(s.orn, i)
			changed = true
		end
	end
	-- 水槽ごとに最大 MaxFish 匹（古い魚から消える）
	local counts: { [number]: number } = {}
	for i = #s.fish, 1, -1 do
		local k = tonumber(s.fish[i].tank) or 1
		counts[k] = (counts[k] or 0) + 1
		if counts[k] > Config.MaxFish then
			table.remove(s.fish, i)
			changed = true
		end
	end
	return changed
end

local function tankOf(entry: any): number
	return tonumber(entry.tank) or 1
end

local function publishLocal()
	AquariumValue.Value = HttpService:JSONEncode(state)
end

local function broadcast()
	task.spawn(function()
		pcall(function()
			MessagingService:PublishAsync(Config.AquariumTopic, "changed")
		end)
	end)
end

-- Studio で API が使えないときは保存なしモードに切り替える
local function handleStoreError(err: any)
	warn("[Aquarium] DataStore error:", err)
	if IS_STUDIO and store then
		warn("[Aquarium] Studio: running the shared aquarium without saves")
		store = nil
		ordered = nil
	end
end

-- 最新の状態を読み直す（UpdateAsync で nil を返すと、書き込まずに最新の値だけ読める）
local function reload()
	local s = store
	if not s then
		return
	end
	local latest: any = nil
	local ok, err = pcall(function()
		s:UpdateAsync(Config.AquariumKey, function(old)
			latest = old
			return nil
		end)
	end)
	if not ok then
		handleStoreError(err)
		return
	end
	state = sanitize(latest)
	prune(state, os.time())
	publishLocal()
end

-- 書き換え（DataStore があれば UpdateAsync、なければメモリ上だけ）。
-- fn が false を返したら書き込みを中止する。戻り値: 成功したか
local function mutate(fn: (TankState) -> boolean): boolean
	local s = store
	if not s then
		local copy = sanitize(HttpService:JSONDecode(HttpService:JSONEncode(state)))
		prune(copy, os.time())
		if not fn(copy) then
			return false
		end
		state = copy
		publishLocal()
		return true
	end

	local result: TankState? = nil
	local ok, err = pcall(function()
		s:UpdateAsync(Config.AquariumKey, function(old)
			local copy = sanitize(old)
			prune(copy, os.time())
			if not fn(copy) then
				result = copy
				return nil
			end
			result = copy
			return copy
		end)
	end)
	if not ok then
		handleStoreError(err)
		if not store then
			return mutate(fn) -- 保存なしモードでやり直す
		end
		return false
	end
	if result then
		state = result
		publishLocal()
	end
	return true
end

-- ===== 貢献者ボード =====

local function nameOf(userId: number): string
	if nameCache[userId] then
		return nameCache[userId]
	end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		nameCache[userId] = p.Name
		return p.Name
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok and type(name) == "string" then name else ("User " .. userId)
	nameCache[userId] = result
	return result
end

local function drawBoard(entries: { { uid: number, count: number } })
	local list = world.contributorList :: Frame
	for _, child in list:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	if #entries == 0 then
		local l = Instance.new("TextLabel")
		l.Size = UDim2.fromScale(1, 0.12)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		l.TextColor3 = Color3.fromRGB(200, 230, 255)
		l.Text = "Be the first to release a fish!"
		l.Parent = list
		return
	end
	local rankColors = { Color3.fromRGB(255, 215, 80), Color3.fromRGB(220, 230, 240), Color3.fromRGB(230, 150, 90) }
	for rank, e in entries do
		local l = Instance.new("TextLabel")
		l.LayoutOrder = rank
		l.Size = UDim2.fromScale(1, 1 / Config.ContributorBoardSize)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextColor3 = rankColors[rank] or Color3.fromRGB(200, 240, 255)
		l.TextStrokeTransparency = 0.5
		l.Text = string.format("#%d  %s  -  %s fish", rank, nameOf(e.uid), Format.number(e.count))
		l.Parent = list
	end
end

local function refreshBoard()
	local entries = {}
	local o = ordered
	if o then
		local ok, err = pcall(function()
			local pages = o:GetSortedAsync(false, Config.ContributorBoardSize)
			for _, item in pages:GetCurrentPage() do
				local uid = tonumber(item.key)
				if uid then
					table.insert(entries, { uid = uid, count = item.value })
				end
			end
		end)
		if not ok then
			handleStoreError(err)
		end
	end
	if not ordered then
		for uid, count in localContrib do
			table.insert(entries, { uid = uid, count = count })
		end
		table.sort(entries, function(a, b)
			return a.count > b.count
		end)
		while #entries > Config.ContributorBoardSize do
			table.remove(entries)
		end
	end
	drawBoard(entries)
end

local function recordContribution(player: Player)
	nameCache[player.UserId] = player.Name
	localContrib[player.UserId] = (localContrib[player.UserId] or 0) + 1
	local o = ordered
	if o then
		local ok, err = pcall(function()
			o:IncrementAsync(tostring(player.UserId), 1)
		end)
		if not ok then
			warn("[Aquarium] Contributor increment failed:", err)
		end
	end
	task.spawn(refreshBoard)
end

-- ===== 公開 API =====

function AquariumService.addFish(player: Player, species: string, tank: number): boolean
	local entry: FishEntry = {
		id = HttpService:GenerateGUID(false),
		uid = player.UserId,
		name = player.Name,
		sp = species,
		t = os.time(),
		tank = tank,
	}
	local ok = mutate(function(s)
		table.insert(s.fish, entry)
		prune(s, os.time()) -- その水槽の魚が多すぎたら古い順に消える
		return true
	end)
	if ok then
		broadcast()
		recordContribution(player)
	end
	return ok
end

-- 戻り値: 成功したか, 失敗理由
function AquariumService.addOrnament(player: Player, kind: string, tank: number): (boolean, string?)
	local reason: string? = nil
	local ok = mutate(function(s)
		local used = {}
		local earliest = math.huge
		for _, o in s.orn do
			if tankOf(o) == tank then
				used[o.slot] = true
				earliest = math.min(earliest, (tonumber(o.t) or 0) + Config.OrnamentLifetime)
			end
		end
		for slot = 1, Config.OrnamentSlots do
			if not used[slot] then
				table.insert(s.orn, {
					id = HttpService:GenerateGUID(false),
					uid = player.UserId,
					name = player.Name,
					kind = kind,
					slot = slot,
					t = os.time(),
					tank = tank,
				})
				reason = nil
				return true
			end
		end
		reason = "All decor spots are taken. Next one frees in " .. Format.duration(earliest - os.time())
		return false
	end)
	if ok and reason == nil then
		broadcast()
		return true, nil
	end
	return false, reason or "The tank is busy, try again"
end

function AquariumService.init(w)
	world = w
	publishLocal()
	task.spawn(function()
		reload()
		refreshBoard()
	end)

	-- 他のサーバーで放流されたら読み直す
	task.spawn(function()
		local ok, err = pcall(function()
			MessagingService:SubscribeAsync(Config.AquariumTopic, function()
				task.delay(1, reload)
			end)
		end)
		if not ok then
			warn("[Aquarium] MessagingService unavailable:", err)
		end
	end)

	-- 定期的に読み直す・期限切れを消す・ボードを更新する
	task.spawn(function()
		local lastPoll = os.clock()
		local lastBoard = os.clock()
		while true do
			task.wait(10)
			if prune(state, os.time()) then
				publishLocal()
			end
			if os.clock() - lastPoll >= Config.AquariumPollInterval then
				lastPoll = os.clock()
				reload()
			end
			if os.clock() - lastBoard >= Config.ContributorRefreshInterval then
				lastBoard = os.clock()
				refreshBoard()
			end
		end
	end)
end

return AquariumService
