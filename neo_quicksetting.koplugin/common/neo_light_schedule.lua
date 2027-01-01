--[[--
Time-based Automatic Day/Night frontlight schedule for Neo Quick Settings.
When enabled, automatically applies Day or Night brightness & warmth on
document open according to the user's configured hours.

LuaJIT / Lua 5.1 compatible.
@module neo_quicksetting.common.neo_light_schedule
--]]--

local Device = require("device")

local M = {}

local _last_applied_period = nil

function M.getPeriod(day_hour, night_hour, now_hour)
    local h = now_hour or tonumber(os.date("%H")) or 12
    local d = tonumber(day_hour) or 7
    local n = tonumber(night_hour) or 21
    if h >= n or h < d then
        return "night"
    end
    return "day"
end

function M.applyIfNeeded(config, force)
    if not config or not config.auto_light_schedule then return false end
    if not Device:hasFrontlight() then return false end
    local powerd = Device:getPowerDevice()
    if not powerd then return false end

    local period = M.getPeriod(config.auto_light_day_hour or 7, config.auto_light_night_hour or 21)
    if (not force) and _last_applied_period == period then
        return false
    end
    _last_applied_period = period

    local fl_pct = (period == "night") and 10 or 55
    local nl_pct = (period == "night") and 80 or 15
    pcall(function()
        local fl_max = powerd.fl_max or 100
        powerd:setIntensity(math.floor(fl_max * fl_pct / 100 + 0.5))
        if Device:hasNaturalLight() then
            local nl_min = powerd.fl_warmth_min or 0
            local nl_max = powerd.fl_warmth_max or 100
            local nl_val = math.floor(nl_min + (nl_max - nl_min) * nl_pct / 100 + 0.5)
            powerd:setWarmth(powerd:fromNativeWarmth(nl_val))
        end
    end)
    return true, period
end

function M.resetSession()
    _last_applied_period = nil
end

return M
