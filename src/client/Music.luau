--[[
	Music: BGM をプログラムで鳴らす（音素材のアップロードなし。標準の電子音の高さを変えて演奏する）。

	■ 曲のしくみ
	  テンポ Config.Audio.Bpm、16 分音符ごとに 1 ステップ。4 小節（64 ステップ）でひとまわり。
	  コード進行は Ⅰ → Ⅴ → Ⅵm → Ⅳ（明るくて気持ちいい定番の進行）。
	  楽器（パート）は盛り上がり度 excitement で増える:
	    0: キック + アルペジオ（いつも）
	    1: + ハイハット（デッキにいるとき）
	    2: + ベース + メロディ（自分のコインが沈んでいるとき）
	  フィーバー中はアルペジオが倍の速さになる。

	■ 音の高さ
	  PlaybackSpeed を 2^(半音 / 12) 倍にすると、半音ずつ高くなる。

	■ アップロードした曲を使うとき
	  Config.Audio.MainTrack に ID（"rbxassetid://数字"）を書くと、プログラム演奏の代わりにその曲をループ再生する。
	  フィーバー中は曲を少し速くする。
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Shared.Config)
local SoundsModule = require(ReplicatedStorage.Shared.Sounds)

local Music = {}

local AUDIO = Config.Audio
local STEP_SECONDS = 60 / AUDIO.Bpm / 4

local group = Instance.new("SoundGroup")
group.Name = "ACD_Music"
group.Volume = AUDIO.MusicVolume
group.Parent = SoundService

-- 楽器ごとに Sound をいくつか用意して、順番に使い回す（毎回作ると重いので）
type Voice = { sounds: { Sound }, index: number, baseSpeed: number }
local voices: { [string]: Voice } = {}

local function makeVoice(name: string, count: number)
	local def = SoundsModule.defs[name]
	local list = {}
	for i = 1, count do
		local s = Instance.new("Sound")
		s.Name = name .. i
		s.SoundId = def.id
		s.Volume = def.volume
		s.SoundGroup = group
		if def.synth then
			local echo = Instance.new("EchoSoundEffect")
			echo.Delay = 0.12
			echo.Feedback = 0.3
			echo.WetLevel = -10
			echo.Parent = s
		end
		if def.distort then
			local dist = Instance.new("DistortionSoundEffect")
			dist.Level = 0.3
			dist.Parent = s
		end
		s.Parent = group
		table.insert(list, s)
	end
	voices[name] = { sounds = list, index = 0, baseSpeed = def.speed }
end

makeVoice("MusicLead", 4)
makeVoice("MusicArp", 6)
makeVoice("MusicBass", 3)
makeVoice("MusicKick", 3)
makeVoice("MusicHat", 4)

local enabled = true
local excitement = 0
local fever = false

-- アップロードした曲（あればプログラム演奏の代わりに流す）
local track: Sound? = nil
if AUDIO.MainTrack ~= "" then
	local s = Instance.new("Sound")
	s.Name = "MainTrack"
	s.SoundId = AUDIO.MainTrack
	s.Volume = AUDIO.MainTrackVolume
	s.Looped = true
	s.SoundGroup = group
	s.Parent = group
	s:Play()
	track = s
end

local function note(voiceName: string, semitone: number, volumeMul: number?)
	local v = voices[voiceName]
	v.index = v.index % #v.sounds + 1
	local s = v.sounds[v.index]
	s.PlaybackSpeed = v.baseSpeed * 2 ^ (semitone / 12)
	local def = SoundsModule.defs[voiceName]
	s.Volume = def.volume * (volumeMul or 1)
	s.TimePosition = 0
	s:Play()
end

-- コード（ルートの半音・長調か短調か）: C / G / Am / F
local CHORDS = {
	{ root = 0, minor = false },
	{ root = 7, minor = false },
	{ root = 9, minor = true },
	{ root = 5, minor = false },
}
-- アルペジオの並び（コードの何番目の音か。1 = ルート, 2 = 3 度, 3 = 5 度, 4 = オクターブ上）
local ARP_PATTERN = { 1, 2, 3, 4, 3, 2, 1, 2, 3, 4, 3, 2, 3, 4, 3, 2 }
-- メロディ（4 小節 × 16 ステップ。nil は休み。数字はコードのルートからの半音）
local LEAD: { [number]: number } = {
	[1] = 12,
	[4] = 16,
	[7] = 19,
	[9] = 16,
	[11] = 14,
	[13] = 12,
	[17] = 14,
	[20] = 19,
	[23] = 23,
	[25] = 19,
	[29] = 17,
	[33] = 16,
	[36] = 19,
	[39] = 24,
	[41] = 19,
	[44] = 16,
	[49] = 12,
	[52] = 14,
	[55] = 17,
	[57] = 21,
	[61] = 19,
	[63] = 17,
}

local function chordTone(chord: any, index: number): number
	local third = if chord.minor then 3 else 4
	local tones = { 0, third, 7, 12 }
	return chord.root + tones[index]
end

local step = 0
local nextTime = os.clock()

RunService.Heartbeat:Connect(function()
	if not enabled or track then
		nextTime = os.clock()
		return
	end
	local now = os.clock()
	-- 遅れていても一度に大量に鳴らさない（最大 2 ステップぶんだけ追いつく）
	if now - nextTime > STEP_SECONDS * 2 then
		nextTime = now
	end
	while now >= nextTime do
		local inBar = step % 16
		local bar = (step // 16) % #CHORDS
		local chord = CHORDS[bar + 1]
		local octave = AUDIO.Transpose

		-- キック: 1 拍ごと
		if inBar % 4 == 0 then
			note("MusicKick", 0)
		end
		-- アルペジオ: 8 分音符ごと（フィーバー中は 16 分音符ごと）
		if fever or inBar % 2 == 0 then
			local idx = ARP_PATTERN[inBar + 1]
			note("MusicArp", octave + chordTone(chord, idx), if inBar % 4 == 0 then 1 else 0.75)
		end
		-- ハイハット: 裏拍
		if excitement >= 1 and inBar % 4 == 2 then
			note("MusicHat", 0)
		end
		-- ベース + メロディ
		if excitement >= 2 then
			if inBar == 0 or inBar == 6 or inBar == 8 or inBar == 14 then
				note("MusicBass", octave - 12 + chord.root)
			end
			local lead = LEAD[step % 64 + 1]
			if lead then
				note("MusicLead", octave + lead)
			end
		end

		step += 1
		nextTime += STEP_SECONDS
	end
end)

function Music.setEnabled(on: boolean)
	enabled = on
	group.Volume = if on then AUDIO.MusicVolume else 0
end

function Music.isEnabled(): boolean
	return enabled
end

-- 0 = 静か / 1 = デッキにいる / 2 = 自分のコインが沈んでいる
function Music.setExcitement(level: number)
	excitement = level
end

function Music.setFever(on: boolean)
	fever = on
	if track then
		track.PlaybackSpeed = if on then AUDIO.FeverPlaybackSpeed else 1
	end
end

return Music
