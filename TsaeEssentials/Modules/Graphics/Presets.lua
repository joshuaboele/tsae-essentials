-- What the two presets set. Edit the values here.
local _, ns = ...

-- balanced and maxfps are what the two buttons set. min and max only show you what the
-- game's own menu allows, nothing reads them. Your PC may not support the highest value.
ns.GraphicsSettings = {
    -- World
    { name = "graphicsShadowQuality",            min = 0, max = 5,      balanced = 3,       maxfps = 0       },
    { name = "graphicsLiquidDetail",             min = 0, max = 3,      balanced = 2,       maxfps = 0       },
    { name = "graphicsPBRLiquidDetail",          min = 0, max = 2,      balanced = 2,       maxfps = 0       },
    { name = "graphicsLightMode",                min = 0, max = 3,      balanced = 2,       maxfps = 0       }, -- only with secondary lighting
    { name = "graphicsParticleDensity",          min = 0, max = 5,      balanced = 4,       maxfps = 3       },
    { name = "graphicsSSAO",                     min = 0, max = 4,      balanced = 3,       maxfps = 0       },
    { name = "graphicsDepthEffects",             min = 0, max = 3,      balanced = 3,       maxfps = 0       },
    { name = "graphicsComputeEffects",           min = 0, max = 4,      balanced = 3,       maxfps = 0       },
    { name = "graphicsOutlineMode",              min = 0, max = 2,      balanced = 2,       maxfps = 2       },
    { name = "graphicsTextureResolution",        min = 0, max = 2,      balanced = 2,       maxfps = 2       },
    { name = "graphicsSpellDensity",             min = 0, max = 2,      balanced = 0,       maxfps = 0       },
    { name = "graphicsProjectedTextures",        min = 0, max = 1,      balanced = 1,       maxfps = 1       },
    { name = "graphicsViewDistance",             min = 0, max = 9,      balanced = 5,       maxfps = 0       }, -- the menu shows these three one higher
    { name = "graphicsEnvironmentDetail",        min = 0, max = 9,      balanced = 5,       maxfps = 0       },
    { name = "graphicsGroundClutter",            min = 0, max = 9,      balanced = 5,       maxfps = 0       },

    -- Raids and battlegrounds. Max FPS turns the separate set off.
    { name = "RAIDsettingsEnabled",              min = 0, max = 1,      balanced = 1,       maxfps = 0       },
    { name = "raidGraphicsShadowQuality",        min = 0, max = 5,      balanced = 2,       maxfps = 0       },
    { name = "raidGraphicsLiquidDetail",         min = 0, max = 3,      balanced = 2,       maxfps = 0       },
    { name = "raidGraphicsPBRLiquidDetail",      min = 0, max = 2,      balanced = 1,       maxfps = 0       },
    { name = "raidGraphicsLightMode",            min = 0, max = 3,      balanced = 2,       maxfps = 0       }, -- only with secondary lighting
    { name = "raidGraphicsParticleDensity",      min = 0, max = 5,      balanced = 4,       maxfps = 3       },
    { name = "raidGraphicsSSAO",                 min = 0, max = 4,      balanced = 2,       maxfps = 0       },
    { name = "raidGraphicsDepthEffects",         min = 0, max = 3,      balanced = 2,       maxfps = 0       },
    { name = "raidGraphicsComputeEffects",       min = 0, max = 4,      balanced = 2,       maxfps = 0       },
    { name = "raidGraphicsOutlineMode",          min = 0, max = 2,      balanced = 2,       maxfps = 2       },
    { name = "raidGraphicsTextureResolution",    min = 0, max = 2,      balanced = 2,       maxfps = 2       },
    { name = "raidGraphicsSpellDensity",         min = 0, max = 2,      balanced = 0,       maxfps = 0       },
    { name = "raidGraphicsProjectedTextures",    min = 0, max = 1,      balanced = 1,       maxfps = 1       },
    { name = "raidGraphicsViewDistance",         min = 0, max = 9,      balanced = 0,       maxfps = 0       }, -- the menu shows these three one higher
    { name = "raidGraphicsEnvironmentDetail",    min = 0, max = 9,      balanced = 0,       maxfps = 0       },
    { name = "raidGraphicsGroundClutter",        min = 0, max = 9,      balanced = 0,       maxfps = 0       },

    -- Display
    { name = "renderScale",                                             balanced = 1,       maxfps = 1       }, -- 1 is 100%. Range: /dump GetMinRenderScale(), GetMaxRenderScale()
    { name = "vsync",                            min = 0, max = 1,      balanced = 0,       maxfps = 0       },
    { name = "MSAAQuality",                                             balanced = 0,       maxfps = 0       }, -- 0 is off. Other values: /dump MultiSampleAntiAliasingSupported()
    { name = "LowLatencyMode",                   min = 0, max = 5,      balanced = 4,       maxfps = 4       }, -- 0 auto, 1 off, 2 built-in, 3 Reflex, 4 Reflex + Boost, 5 Intel XeLL
    { name = "ffxAntiAliasingMode",              min = 0, max = 4,      balanced = 4,       maxfps = 0       }, -- 0 off, 1 FXAA low, 2 FXAA high, 3 CMAA, 4 CMAA 2
    { name = "Gamma",                            min = 0.3, max = 2.8,  balanced = 1.1,     maxfps = 1.1     },
    { name = "gxMaxFrameLatency",                min = 2, max = 3,      balanced = 2,       maxfps = 2       }, -- 2 is triple buffering off, 3 is on
    { name = "textureFilteringMode",             min = 0, max = 5,      balanced = 5,       maxfps = 5       }, -- 0 bilinear, 1 trilinear, 2 to 5 are 2x to 16x anisotropic
    { name = "shadowrt",                         min = 0, max = 3,      balanced = 0,       maxfps = 0       }, -- ray traced shadows, 0 is off
    { name = "ResampleQuality",                  min = 0, max = 3,      balanced = 3,       maxfps = 3       }, -- 0 point, 1 bilinear, 2 bicubic, 3 FSR
    { name = "ResampleSharpness",                min = 0, max = 2,      balanced = 0.2,     maxfps = 0.2     }, -- 0 is the sharpest. The menu shows 2 minus this
    { name = "ResampleAlwaysSharpen",                                   balanced = 1,       maxfps = 1       }, -- range unknown, probably 0 or 1
    { name = "physicsLevel",                     min = 0, max = 2,      balanced = 1,       maxfps = 1       }, -- 0 none, 1 only you, 2 you and NPCs
    { name = "gxapi",                                                   balanced = "d3d12", maxfps = "d3d12" }, -- names, not numbers: /dump GetGraphicsAPIs()

    -- Frame rate limits
    { name = "useMaxFPS",                        min = 0, max = 1,      balanced = 1,       maxfps = 1       },
    { name = "maxFPS",                           min = 8, max = 200,    balanced = 200,     maxfps = 300     }, -- the menu's range, a higher value may work
    { name = "useTargetFPS",                     min = 0, max = 1,      balanced = 0,       maxfps = 0       },
    { name = "useMaxFPSBk",                      min = 0, max = 1,      balanced = 1,       maxfps = 1       },
    { name = "maxFPSBk",                         min = 8, max = 200,    balanced = 60,      maxfps = 60      }, -- the menu's range, a higher value may work
    { name = "maxFPSLoading",                                           balanced = 30,      maxfps = 30      }, -- range unknown
}

-- What it takes for these to work. The game's menu restarts the graphics for the
-- first two. We leave that to the next start of the game: saved values are only
-- written on a normal exit, so a crash during that restart would lose them.
ns.GraphicsFollowUp = {
    gxapi = "game",
    gxMaxFrameLatency = "game",
    physicsLevel = "game",
    vsync = "window",
}

function ns.GetGraphicsPresetValue(setting, preset)
    local value = setting[preset]
    -- With secondary lighting the game's list has no "Disabled", so every level sits one lower.
    if setting.name:find("ParticleDensity") and C_VideoOptions.IsSecondaryLightingSupported() then
        return math.max(value - 1, 0)
    end
    return value
end

-- Settings that only some hardware has, by the end of their name.
local HARDWARE = {
    PBRLiquidDetail = "IsPBRWaterSupported",
    LightMode = "IsSecondaryLightingSupported",
    SpellDensity = "IsSpellVisualDensitySystemSupported",
    OutlineMode = "IsOutlineModeSupported",
}
local CHECKED = { LowLatencyMode = true, textureFilteringMode = true, shadowrt = true }

-- Asks the game, the way its own menu does, whether this PC can use the value.
function ns.IsGraphicsValueSupported(name, value)
    if name == "gxapi" then
        for _, api in ipairs({ GetGraphicsAPIs() }) do
            if api:lower() == value then
                return true
            end
        end
        return false
    end

    -- Both functions return the number of a reason when it can't.
    local reason
    local quality = name:match("^graphics(.+)") or name:match("^raidGraphics(.+)")
    if quality then
        if HARDWARE[quality] and not C_VideoOptions[HARDWARE[quality]]() then
            return false
        end
        reason = IsGraphicsSettingValueSupported(name, value, name:find("^raid") ~= nil)
    elseif CHECKED[name] then
        reason = IsGraphicsCVarValueSupported(name, value)
    end
    return reason == nil or reason == 0
end
