local build_light_slider = require("modules/menu/patches/light_slider")
local _ = require("neo_i18n").gettext

local function build_brightness_slider(touch_menu, opts)
    return build_light_slider(touch_menu, opts, {
        title            = _("Brightness"),
        ref_progress     = "fl_progress",
        ref_state        = "fl_state",
        ref_setter       = "setBrightness",
        allow_repeat_min = true,
        get_min          = function(powerd) return powerd.fl_min end,
        get_max          = function(powerd) return powerd.fl_max end,
        get_cur          = function(powerd) return powerd:frontlightIntensity() end,
        set_hw           = function(powerd, v)
            if v ~= powerd:frontlightIntensity() then
                powerd:setIntensity(v)
            end
        end,
    })
end

return build_brightness_slider
