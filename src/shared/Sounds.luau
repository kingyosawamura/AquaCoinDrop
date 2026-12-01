--[[
	Sounds: 効果音と BGM の音の定義。

	"rbxasset://sounds/..." は Roblox クライアントに最初から同梱されている標準サウンド（キャラクター用の音）。
	アップロード不要・審査不要で、PC / スマホ / 家庭用機のどれでも鳴る。
	（Studio のフォルダ content/sounds にある 11 個のうちのいくつかを使っている）
	PlaybackSpeed（ピッチ）と Echo / Chorus / Distortion を重ねてシンセ風にしている。
]]

local BLIP = "rbxasset://sounds/volume_slider.ogg" -- ピッという電子音（音の高さを変えてメロディにも使う）
local BOOM = "rbxasset://sounds/impact_explosion_03.mp3"
local THUD = "rbxasset://sounds/action_jump_land.mp3"
local WATER = "rbxasset://sounds/impact_water.mp3"
local SWIM = "rbxasset://sounds/action_swim.mp3"
local STEP = "rbxasset://sounds/action_footsteps_plastic.mp3"

export type SoundDef = {
	id: string,
	volume: number,
	speed: number,
	synth: boolean?, -- Echo + Chorus を付ける
	distort: boolean?, -- Distortion を付ける
	music: boolean?, -- BGM 用（音量は BGM の音量に従う）
}

local Sounds: { [string]: SoundDef } = {
	Throw = { id = SWIM, volume = 0.8, speed = 1.6 },
	Splash = { id = WATER, volume = 0.9, speed = 1.1 },
	Plop = { id = WATER, volume = 0.5, speed = 1.8 },
	Warp = { id = BLIP, volume = 0.7, speed = 0.7, synth = true },
	Ring = { id = SWIM, volume = 0.7, speed = 1.1, synth = true },
	Split = { id = BLIP, volume = 0.7, speed = 2.4, synth = true },
	Miss = { id = THUD, volume = 0.8, speed = 0.7, distort = true },
	Jackpot = { id = BOOM, volume = 0.9, speed = 1.2, synth = true },
	Fever = { id = BOOM, volume = 0.8, speed = 1.6, synth = true },
	Click = { id = BLIP, volume = 0.4, speed = 1.0 },
	Hover = { id = BLIP, volume = 0.15, speed = 2.2 },
	Error = { id = BLIP, volume = 0.6, speed = 0.5, distort = true },
	Coin = { id = BLIP, volume = 0.7, speed = 1.0, synth = true }, -- アルペジオ用
	Clink = { id = BLIP, volume = 0.45, speed = 2.8, synth = true }, -- チャリン（コインのシャワー）
	Tick = { id = BLIP, volume = 0.25, speed = 3.2 }, -- 数字のカウントアップ
	Countdown = { id = BLIP, volume = 0.6, speed = 1.6, synth = true }, -- 着地前のカウントダウン

	-- BGM の楽器（Music.luau が音の高さを変えて鳴らす）
	MusicLead = { id = BLIP, volume = 0.5, speed = 1.0, synth = true, music = true },
	MusicArp = { id = BLIP, volume = 0.35, speed = 1.0, music = true },
	MusicBass = { id = BLIP, volume = 0.7, speed = 0.5, distort = true, music = true },
	MusicKick = { id = THUD, volume = 0.9, speed = 0.75, music = true },
	MusicHat = { id = STEP, volume = 0.35, speed = 2.6, music = true },
}

-- 報酬獲得時のアルペジオ（ド・ミ・ソ・ド の比率）
local ARPEGGIO = { 1.0, 1.26, 1.5, 2.0 }
-- ジャックポットのファンファーレ（ド・ミ・ソ・ド・ミ・ソ・ド）
local FANFARE = { 1.0, 1.26, 1.5, 2.0, 2.52, 3.0, 4.0 }

return {
	defs = Sounds,
	arpeggio = ARPEGGIO,
	fanfare = FANFARE,
}
