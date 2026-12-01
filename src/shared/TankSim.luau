--[[
	TankSim: 水槽の中の動きと、水槽まわりの寸法を計算する（サーバー・クライアント共通）。
	水槽は Config.Tanks に並んでいて、関数はすべて水槽の番号 k（1, 2, 3）を受け取る。

	■ 全員に同じ動きを見せるしくみ
	  - 皿・水流リング・分裂プリズムの位置は「サーバー時刻（workspace:GetServerTimeNow()）だけで決まる式」。
	    サーバーもクライアントも同じ式で計算するので、通信しなくても全員の画面で同じ場所にある。
	  - コインの軌道は、投げた瞬間にサーバーが simulate() で着地まで計算して当たり外れを決め、
	    0.2 秒ごとの位置リスト（track）を全員に送る。クライアントは sample() でなめらかにつないで表示する。
	  - 照準ガイド（Game Pass）は、同じ simulate() をクライアントで先に走らせて予測線を出す。
]]

local Config = require(script.Parent.Config)

local TankSim = {}

export type TrackEvent = { kind: string, t: number, index: number }

export type Track = {
	start: number, -- 投げた時刻からの秒数（分裂したコインはあとから出てくる）
	dt: number, -- points の間隔（秒）
	points: { Vector3 },
	land: number, -- 投げた時刻から着地までの秒数
	landPos: Vector3,
	plate: number?, -- 入った皿（その水槽の Plates の番号）。nil = ハズレ
	events: { TrackEvent },
}

export type Spec = {
	tank: number, -- 水槽の番号
	seed: number,
	x: number,
	z: number,
	t0: number, -- 投げたサーバー時刻
	big: boolean,
}

local COIN = Config.Coin
-- サーバー時刻は 17 億秒くらいの大きな数なので、sin の計算前に引いて小さくする
local EPOCH = 1.7e9

-- ===== 水槽の寸法 =====

function TankSim.count(): number
	return #Config.Tanks
end

function TankSim.def(k: number): any
	return Config.Tanks[k]
end

function TankSim.center(k: number): Vector3
	return Config.Tanks[k].Center
end

function TankSim.radius(k: number): number
	return Config.Tanks[k].Radius
end

function TankSim.floorY(k: number): number
	return Config.Tanks[k].Center.Y + Config.Tank.FloorY
end

function TankSim.topY(k: number): number
	return TankSim.floorY(k) + Config.Tanks[k].Height
end

function TankSim.heightAt(k: number, fraction: number): number
	return TankSim.floorY(k) + Config.Tanks[k].Height * fraction
end

-- デッキの内側・外側の半径
function TankSim.deckRadii(k: number): (number, number)
	local inner = Config.Tanks[k].Radius + Config.Deck.Gap
	return inner, inner + Config.Deck.Width
end

-- らせん階段の内側・外側の半径（デッキの外側にぴったりつながる）
function TankSim.stairRadii(k: number): (number, number)
	local _, deckOuter = TankSim.deckRadii(k)
	local inner = deckOuter + 0.2
	return inner, inner + Config.Stairs.Width
end

-- 地上の観覧位置（らせん階段の外側）
function TankSim.viewRadius(k: number): number
	local _, stairOuter = TankSim.stairRadii(k)
	return stairOuter + Config.Stairs.ViewGap
end

-- 水平方向で、いちばん近い水槽の番号と、その中心からの距離
function TankSim.nearest(pos: Vector3): (number, number)
	local best, bestDist = 1, math.huge
	for k, t in Config.Tanks do
		local d = Vector2.new(pos.X - t.Center.X, pos.Z - t.Center.Z).Magnitude
		if d < bestDist then
			best, bestDist = k, d
		end
	end
	return best, bestDist
end

-- その位置が水槽 k のデッキの上か
function TankSim.onDeck(k: number, pos: Vector3): boolean
	local c = TankSim.center(k)
	local r = Vector2.new(pos.X - c.X, pos.Z - c.Z).Magnitude
	local inner, outer = TankSim.deckRadii(k)
	return pos.Y > TankSim.topY(k) - 2 and r > inner - 3 and r < outer + 3
end

-- いまいるデッキの水槽の番号（デッキにいなければ nil）
function TankSim.deckAt(pos: Vector3): number?
	for k in Config.Tanks do
		if TankSim.onDeck(k, pos) then
			return k
		end
	end
	return nil
end

function TankSim.coinRadius(big: boolean): number
	return COIN.Diameter / 2 * (if big then COIN.BigScale else 1)
end

-- ===== 皿 =====

function TankSim.plates(k: number): { any }
	return Config.Tanks[k].Plates
end

function TankSim.platePos(k: number, i: number, t: number): Vector3
	local c = TankSim.center(k)
	local p = Config.Tanks[k].Plates[i]
	local a = p.orbitSpeed * (t - EPOCH) + p.orbitPhase
	return Vector3.new(c.X + math.cos(a) * p.orbit, TankSim.floorY(k) + Config.PlateHover, c.Z + math.sin(a) * p.orbit)
end

-- 位置 pos に半径 coinR のコインが着地したとき、どの皿に入ったか（重なっていたら総取りの皿を優先）
function TankSim.plateAt(k: number, t: number, pos: Vector3, coinR: number): number?
	local plates = Config.Tanks[k].Plates
	local best: number? = nil
	for i, p in plates do
		local c = TankSim.platePos(k, i, t)
		local dist = Vector2.new(pos.X - c.X, pos.Z - c.Z).Magnitude
		if dist <= p.radius + coinR * COIN.HitFactor then
			if best == nil or (p.takeAll and not plates[best].takeAll) then
				best = i
			end
		end
	end
	return best
end

-- いちばん近い皿のふちまでの距離（入った判定の外側を測る。「SO CLOSE!」用）
function TankSim.nearestPlateGap(k: number, t: number, pos: Vector3, coinR: number): number
	local best = math.huge
	for i, p in Config.Tanks[k].Plates do
		local c = TankSim.platePos(k, i, t)
		local dist = Vector2.new(pos.X - c.X, pos.Z - c.Z).Magnitude
		best = math.min(best, dist - (p.radius + coinR * COIN.HitFactor))
	end
	return best
end

-- ===== 水流リング =====

local function ringAngle(k: number, i: number, t: number): number
	local r = Config.Tanks[k].Rings[i]
	return r.speed * (t - EPOCH) + r.phase
end

function TankSim.ringCenter(k: number, i: number, t: number): Vector3
	local c = TankSim.center(k)
	local r = Config.Tanks[k].Rings[i]
	local a = ringAngle(k, i, t)
	return Vector3.new(c.X + r.orbit * math.cos(a), TankSim.heightAt(k, r.height), c.Z + r.orbit * math.sin(a))
end

-- リングが動いている向き（くぐったコインはこの向きに押し流される）
function TankSim.ringFlow(k: number, i: number, t: number): Vector3
	local r = Config.Tanks[k].Rings[i]
	local a = ringAngle(k, i, t)
	local sign = if r.speed >= 0 then 1 else -1
	return Vector3.new(-math.sin(a), 0, math.cos(a)) * sign
end

-- ===== 分裂プリズム =====

function TankSim.prismCenter(k: number, i: number, t: number): Vector3
	local c = TankSim.center(k)
	local p = Config.Tanks[k].Prisms[i]
	local a = math.rad(p.angle)
	local offset = p.amp * math.sin(p.speed * (t - EPOCH) + p.phase)
	return Vector3.new(c.X + math.cos(a) * offset, TankSim.heightAt(k, p.height), c.Z + math.sin(a) * offset)
end

-- ===== コインの軌道 =====

type CoinState = {
	t: number,
	base: Vector3, -- ゆらゆら（sway）を除いた中心線の位置
	drift: Vector3, -- ランダムな横流れ
	push: Vector3, -- 水流リングの押し流し（だんだん弱まる）
	slowTimer: number,
	sink: number,
	swayAmp: number,
	swayFreq: number,
	swayPhase: number,
	swayAngle: number,
	swaySpin: number,
	flutterPhase: number,
	canSplit: boolean,
	ringsUsed: { [number]: boolean },
	rng: Random,
}

-- 水槽の壁の内側に押し戻す。戻り値: 押し戻した位置, 壁の外向きの向き（はみ出していなければ nil）
local function clampInside(center: Vector3, pos: Vector3, maxR: number): (Vector3, Vector3?)
	local h = Vector3.new(pos.X - center.X, 0, pos.Z - center.Z)
	if h.Magnitude <= maxR then
		return pos, nil
	end
	local n = h.Unit
	return Vector3.new(center.X + n.X * maxR, pos.Y, center.Z + n.Z * maxR), n
end

local function swayOffset(s: CoinState): Vector3
	local amount = s.swayAmp * math.sin(s.swayFreq * s.t + s.swayPhase)
	return Vector3.new(math.cos(s.swayAngle), 0, math.sin(s.swayAngle)) * amount
end

local function lerp(a: number, b: number, f: number): number
	return a + (b - a) * f
end

local function maxRadius(k: number, big: boolean): number
	return Config.Tanks[k].Radius - COIN.WallMargin - TankSim.coinRadius(big)
end

-- 水面のこの位置に投げられるか（はみ出していたら内側に寄せた位置を返す）
function TankSim.clampAim(k: number, x: number, z: number, big: boolean): (number, number)
	local p = clampInside(TankSim.center(k), Vector3.new(x, 0, z), maxRadius(k, big))
	return p.X, p.Z
end

local function newState(spec: Spec, rng: Random): CoinState
	local k = spec.tank
	local start = clampInside(
		TankSim.center(k),
		Vector3.new(spec.x, TankSim.topY(k) - COIN.EnterDepth, spec.z),
		maxRadius(k, spec.big)
	)
	local driftAngle = rng:NextNumber() * math.pi * 2
	return {
		t = 0,
		base = start,
		drift = Vector3.new(math.cos(driftAngle), 0, math.sin(driftAngle)) * rng:NextNumber() * COIN.DriftMax,
		push = Vector3.zero,
		slowTimer = 0,
		sink = lerp(COIN.SinkSpeedMin, COIN.SinkSpeedMax, rng:NextNumber()),
		swayAmp = lerp(COIN.SwayAmpMin, COIN.SwayAmpMax, rng:NextNumber()),
		swayFreq = lerp(COIN.SwayFreqMin, COIN.SwayFreqMax, rng:NextNumber()),
		-- t = 0 で sin = 0 になる位相にして、投げた位置からなめらかに揺れ始める
		swayPhase = if rng:NextNumber() < 0.5 then 0 else math.pi,
		swayAngle = rng:NextNumber() * math.pi * 2,
		swaySpin = (rng:NextNumber() - 0.5) * 0.6,
		flutterPhase = rng:NextNumber() * math.pi * 2,
		canSplit = true,
		ringsUsed = {},
		rng = rng,
	}
end

local function copyState(s: CoinState, rng: Random): CoinState
	local c = table.clone(s)
	c.ringsUsed = table.clone(s.ringsUsed)
	c.rng = rng
	return c
end

-- 1 枚のコインを着地まで進める。分裂したら子コインを queue に積む
local function runTrack(s: CoinState, spec: Spec, queue: { CoinState }, splitSeed: number): Track
	local k = spec.tank
	local tank = Config.Tanks[k]
	local center = tank.Center
	local coinR = TankSim.coinRadius(spec.big)
	local maxR = maxRadius(k, spec.big)
	local dt = COIN.SimStep
	local landY = TankSim.floorY(k) + COIN.Thickness / 2
	local maxSeconds = COIN.MaxSimSeconds * math.max(1, tank.Height / 300)

	local startT = s.t
	local actual = clampInside(center, s.base + swayOffset(s), maxR)
	local points = { actual }
	local events: { TrackEvent } = {}
	local step = 0

	while true do
		local prev = actual
		s.t += dt
		step += 1

		-- 沈む（ゆらぎ + リング通過後はゆっくり）
		local sink = s.sink * (1 + COIN.FlutterAmount * math.sin(COIN.FlutterFreq * s.t + s.flutterPhase))
		if s.slowTimer > 0 then
			sink *= Config.RingSlow
			s.slowTimer -= dt
		end
		local y = s.base.Y - sink * dt

		-- 横に流れる
		local flat = s.base + (s.drift + s.push) * dt
		s.push *= math.exp(-dt / Config.RingPushDecay)
		local clamped, wall = clampInside(center, Vector3.new(flat.X, y, flat.Z), maxR)
		s.base = clamped
		if wall then
			-- 壁に当たったら跳ね返る
			local d = s.drift:Dot(wall)
			if d > 0 then
				s.drift -= wall * (2 * d)
			end
			local p = s.push:Dot(wall)
			if p > 0 then
				s.push -= wall * (2 * p)
			end
		end
		s.swayAngle += s.swaySpin * dt

		actual = clampInside(center, s.base + swayOffset(s), maxR)
		local now = spec.t0 + s.t

		-- 水流リング: 輪の高さを上から下へ通り過ぎた瞬間に、輪の内側にいたら押し流される
		for i, ring in tank.Rings do
			local ringY = TankSim.heightAt(k, ring.height)
			if not s.ringsUsed[i] and prev.Y > ringY and actual.Y <= ringY then
				local c = TankSim.ringCenter(k, i, now)
				if Vector2.new(actual.X - c.X, actual.Z - c.Z).Magnitude <= ring.radius then
					s.ringsUsed[i] = true
					s.push = TankSim.ringFlow(k, i, now) * ring.push
					s.slowTimer = Config.RingSlowSeconds
					table.insert(events, { kind = "ring", t = s.t, index = i })
				end
			end
		end

		-- 分裂プリズム
		if s.canSplit then
			for i, prism in tank.Prisms do
				local prismY = TankSim.heightAt(k, prism.height)
				if prev.Y > prismY and actual.Y <= prismY then
					local c = TankSim.prismCenter(k, i, now)
					if Vector2.new(actual.X - c.X, actual.Z - c.Z).Magnitude <= prism.radius + coinR then
						s.canSplit = false
						local angle = s.rng:NextNumber() * math.pi * 2
						local kick = Vector3.new(math.cos(angle), 0, math.sin(angle)) * Config.PrismKick
						local child = copyState(s, Random.new(splitSeed + #queue + 1))
						s.drift += kick
						child.drift -= kick
						child.swayPhase += math.pi
						table.insert(queue, child)
						table.insert(events, { kind = "split", t = s.t, index = i })
						break
					end
				end
			end
		end

		-- 着地
		if actual.Y <= landY or s.t - startT >= maxSeconds then
			actual = Vector3.new(actual.X, landY, actual.Z)
			table.insert(points, actual)
			local plate = TankSim.plateAt(k, now, actual, coinR)
			return {
				start = startT,
				dt = dt * COIN.SampleEvery,
				points = points,
				land = s.t,
				landPos = actual,
				plate = plate,
				events = events,
			}
		end

		if step % COIN.SampleEvery == 0 then
			table.insert(points, actual)
		end
	end
end

-- 投げたコイン（分裂したら 2 枚）の軌道をすべて計算する。tracks[1] が本体
function TankSim.simulate(spec: Spec): { Track }
	local queue = { newState(spec, Random.new(spec.seed)) }
	local tracks = {}
	local i = 1
	while i <= #queue do
		table.insert(tracks, runTrack(queue[i], spec, queue, spec.seed * 7 + 13))
		i += 1
	end
	return tracks
end

-- track 上の、投げた時刻から tt 秒後の位置（Catmull-Rom 曲線でなめらかにつなぐ）。まだ出ていなければ nil
function TankSim.sample(track: Track, tt: number): Vector3?
	local rel = tt - track.start
	if rel < 0 then
		return nil
	end
	local pts = track.points
	local n = #pts
	local duration = track.land - track.start
	if n < 2 or rel >= duration then
		return pts[n]
	end
	-- 最後の区間だけは間隔が半端（着地の瞬間で終わる）
	local lastUniform = (n - 2) * track.dt
	if rel >= lastUniform then
		local span = duration - lastUniform
		local f = if span > 0 then (rel - lastUniform) / span else 1
		return pts[n - 1]:Lerp(pts[n], f)
	end
	local u = rel / track.dt
	local idx = math.floor(u)
	local f = u - idx
	local p1 = pts[idx + 1]
	local p2 = pts[idx + 2]
	local p0 = pts[idx] or p1
	local p3 = pts[idx + 3] or p2
	local f2 = f * f
	local f3 = f2 * f
	return 0.5
		* ((2 * p1) + (-p0 + p2) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f2 + (-p0 + 3 * p1 - 3 * p2 + p3) * f3)
end

return TankSim
