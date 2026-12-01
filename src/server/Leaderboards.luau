--[[
	Leaderboards: 「最近の当たり」ボードと「いちばん大きく当てた人」ランキング（どちらも全サーバー共通）。

	■ 最近の当たり（RECENT JACKPOTS）
	  中央の皿で総取りしたら、MessagingService で全サーバーに知らせる。
	  各サーバーは届いた当たりを新しい順に Config.RecentBoardSize 件まで表示する。

	■ いちばん大きく当てた人（BIGGEST WINS）
	  1 回で獲得した景品コインの最大値を OrderedDataStore に記録し、上位を表示する（永続）。

	Studio で API が使えないときは、そのサーバーの中だけで動く。
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)

local Leaderboards = {}

type RecentEntry = { id: string, name: string, amount: number, t: number, tank: string? }

local IS_STUDIO = RunService:IsStudio()
local world: any = nil
local recent: { RecentEntry } = {}
local seenIds: { [string]: boolean } = {}
local localBest: { [number]: number } = {}
local nameCache: { [number]: string } = {}
local ordered: OrderedDataStore? = nil

do
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(Config.BestWinStoreName)
	end)
	if ok then
		ordered = result
	end
end

local function line(parent: Frame, order: number, text: string, color: Color3, rows: number)
	local l = Instance.new("TextLabel")
	l.LayoutOrder = order
	l.Size = UDim2.fromScale(1, 1 / rows)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.5
	l.Text = text
	l.Parent = parent
end

local function clear(frame: Frame)
	for _, child in frame:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
end

local function ago(seconds: number): string
	if seconds < 60 then
		return "just now"
	elseif seconds < 3600 then
		return string.format("%dm ago", seconds // 60)
	elseif seconds < 86400 then
		return string.format("%dh ago", seconds // 3600)
	end
	return string.format("%dd ago", seconds // 86400)
end

local function drawRecent()
	local frame = world.recentList :: Frame
	clear(frame)
	local rows = Config.RecentBoardSize
	if #recent == 0 then
		line(frame, 1, "No jackpots yet - be the first!", Color3.fromRGB(200, 230, 255), rows)
		return
	end
	local now = os.time()
	for i, e in recent do
		line(
			frame,
			i,
			string.format("%s  +%s  %s (%s)", e.name, Format.number(e.amount), e.tank or "", ago(now - e.t)),
			if i == 1 then Color3.fromRGB(255, 220, 120) else Color3.fromRGB(220, 240, 255),
			rows
		)
	end
end

local function addRecent(e: RecentEntry)
	if seenIds[e.id] then
		return
	end
	seenIds[e.id] = true
	table.insert(recent, 1, e)
	while #recent > Config.RecentBoardSize do
		table.remove(recent)
	end
	drawRecent()
end

local function nameOf(userId: number): string
	if nameCache[userId] then
		return nameCache[userId]
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok and type(name) == "string" then name else ("User " .. userId)
	nameCache[userId] = result
	return result
end

local function refreshBest()
	local entries = {}
	local o = ordered
	if o then
		local ok, err = pcall(function()
			local pages = o:GetSortedAsync(false, Config.BestBoardSize)
			for _, item in pages:GetCurrentPage() do
				local uid = tonumber(item.key)
				if uid then
					table.insert(entries, { uid = uid, amount = item.value })
				end
			end
		end)
		if not ok then
			warn("[Leaderboards] Best wins unavailable:", err)
			if IS_STUDIO then
				ordered = nil
			end
		end
	end
	if not ordered then
		for uid, amount in localBest do
			table.insert(entries, { uid = uid, amount = amount })
		end
		table.sort(entries, function(a, b)
			return a.amount > b.amount
		end)
		while #entries > Config.BestBoardSize do
			table.remove(entries)
		end
	end

	local frame = world.bestList :: Frame
	clear(frame)
	local rows = Config.BestBoardSize
	if #entries == 0 then
		line(frame, 1, "Win prize coins to get on the board!", Color3.fromRGB(200, 230, 255), rows)
		return
	end
	local colors = { Color3.fromRGB(255, 215, 80), Color3.fromRGB(220, 230, 240), Color3.fromRGB(230, 150, 90) }
	for rank, e in entries do
		line(
			frame,
			rank,
			string.format("#%d  %s  -  %s", rank, nameOf(e.uid), Format.number(e.amount)),
			colors[rank] or Color3.fromRGB(200, 240, 255),
			rows
		)
	end
end

-- 当たったときに呼ぶ。jackpot = 中央の皿で総取りしたか
function Leaderboards.recordWin(player: Player, amount: number, jackpot: boolean, tankName: string?)
	nameCache[player.UserId] = player.Name
	local uid = player.UserId

	-- 自己ベストを更新したときだけ書き込む
	if amount > (localBest[uid] or 0) then
		localBest[uid] = amount
		local o = ordered
		if o then
			task.spawn(function()
				local ok, err = pcall(function()
					o:UpdateAsync(tostring(uid), function(old)
						if type(old) == "number" and old >= amount then
							return nil
						end
						return amount
					end)
				end)
				if not ok then
					warn("[Leaderboards] Best win save failed:", err)
				end
				refreshBest()
			end)
		else
			task.spawn(refreshBest)
		end
	end

	if jackpot then
		local entry: RecentEntry = {
			id = HttpService:GenerateGUID(false),
			name = player.Name,
			amount = amount,
			t = os.time(),
			tank = tankName,
		}
		addRecent(entry)
		task.spawn(function()
			pcall(function()
				MessagingService:PublishAsync(Config.WinsTopic, HttpService:JSONEncode(entry))
			end)
		end)
	end
end

function Leaderboards.init(w)
	world = w
	drawRecent()
	task.spawn(refreshBest)

	-- ほかのサーバーの当たりを受け取る
	task.spawn(function()
		local ok, err = pcall(function()
			MessagingService:SubscribeAsync(Config.WinsTopic, function(message)
				local okDecode, e = pcall(function()
					return HttpService:JSONDecode(message.Data)
				end)
				if okDecode and type(e) == "table" and type(e.id) == "string" and type(e.name) == "string" then
					addRecent({
						id = e.id,
						name = e.name,
						amount = tonumber(e.amount) or 0,
						t = tonumber(e.t) or os.time(),
						tank = if type(e.tank) == "string" then e.tank else nil,
					})
				end
			end)
		end)
		if not ok then
			warn("[Leaderboards] MessagingService unavailable:", err)
		end
	end)

	-- 「〇分前」の表示とランキングを定期的に更新
	task.spawn(function()
		local lastBest = os.clock()
		while true do
			task.wait(30)
			drawRecent()
			if os.clock() - lastBest >= Config.BestRefreshInterval then
				lastBest = os.clock()
				refreshBest()
			end
		end
	end)
end

return Leaderboards
