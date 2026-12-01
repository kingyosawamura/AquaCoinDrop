--[[
	LightingSetup: Bloom と ColorCorrection をスクリプトで設定する。
	（Lighting はサーバーで変えると全クライアントに反映される）
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local LightingSetup = {}

local function getOrCreate(className: string, name: string): Instance
	local existing = Lighting:FindFirstChild(name)
	if existing and existing:IsA(className) then
		return existing
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = Lighting
	return inst
end

function LightingSetup.apply()
	local cfg = Config.Lighting
	Lighting.ClockTime = cfg.ClockTime
	Lighting.GeographicLatitude = cfg.GeographicLatitude
	Lighting.Brightness = cfg.Brightness
	Lighting.Ambient = cfg.Ambient
	Lighting.OutdoorAmbient = cfg.OutdoorAmbient
	Lighting.ExposureCompensation = cfg.ExposureCompensation
	Lighting.EnvironmentDiffuseScale = cfg.EnvironmentDiffuseScale
	Lighting.EnvironmentSpecularScale = cfg.EnvironmentSpecularScale

	-- 空気の色（遠くが水色にかすむ）
	local atmo = getOrCreate("Atmosphere", "ACD_Atmosphere") :: Atmosphere
	atmo.Density = cfg.Atmosphere.Density
	atmo.Color = cfg.Atmosphere.Color
	atmo.Decay = cfg.Atmosphere.Decay
	atmo.Glare = cfg.Atmosphere.Glare
	atmo.Haze = cfg.Atmosphere.Haze

	local bloom = getOrCreate("BloomEffect", "ACD_Bloom") :: BloomEffect
	bloom.Intensity = cfg.Bloom.Intensity
	bloom.Size = cfg.Bloom.Size
	bloom.Threshold = cfg.Bloom.Threshold

	local cc = getOrCreate("ColorCorrectionEffect", "ACD_ColorCorrection") :: ColorCorrectionEffect
	cc.Brightness = cfg.ColorCorrection.Brightness
	cc.Contrast = cfg.ColorCorrection.Contrast
	cc.Saturation = cfg.ColorCorrection.Saturation
	cc.TintColor = cfg.ColorCorrection.TintColor
end

return LightingSetup
