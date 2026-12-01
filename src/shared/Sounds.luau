--[[
	Sounds: 効果音の定義。

	"rbxasset://sounds/..." は Roblox クライアントに最初から同梱されている標準サウンド。
	アップロード不要・審査不要で、PC / スマホ / 家庭用機のどれでも鳴る。
	PlaybackSpeed（ピッチ）と Echo / Chorus / Distortion を重ねてシンセ風にしている。
]]

local BLIP = "rbxasset://sounds/volume_slider.ogg"
local BOOM = "rbxasset://sounds/impact_explosion_03.mp3"
local THUD = "rbxasset://sounds/action_jump_land.mp3"

export type SoundDef = {
	id: string,
	volume: number,
	speed: number,
	synth: boolean?, -- Echo + Chorus を付ける
	distort: boolean?, -- Distortion を付ける
}

local Sounds: { [string]: SoundDef } = {
	Throw = { id = BLIP, volume = 0.8, speed = 1.8, synth = true },
	Splash = { id = THUD, volume = 0.7, speed = 1.4, synth = true },
	Warp = { id = BLIP, volume = 0.7, speed = 0.7, synth = true },
	Ring = { id = BLIP, volume = 0.6, speed = 1.3, synth = true },
	Split = { id = BLIP, volume = 0.7, speed = 2.4, synth = true },
	Miss = { id = THUD, volume = 0.8, speed = 0.7, distort = true },
	Jackpot = { id = BOOM, volume = 0.9, speed = 1.2, synth = true },
	Fever = { id = BOOM, volume = 0.8, speed = 1.6, synth = true },
	Click = { id = BLIP, volume = 0.4, speed = 1.0 },
	Error = { id = BLIP, volume = 0.6, speed = 0.5, distort = true },
	Coin = { id = BLIP, volume = 0.7, speed = 1.0, synth = true }, -- アルペジオ用
}

-- 報酬獲得時のアルペジオ（ド・ミ・ソ・ド の比率）
local ARPEGGIO = { 1.0, 1.26, 1.5, 2.0 }

return {
	defs = Sounds,
	arpeggio = ARPEGGIO,
}
