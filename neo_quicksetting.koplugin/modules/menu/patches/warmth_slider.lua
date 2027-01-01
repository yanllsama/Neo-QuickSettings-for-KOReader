local build_light_slider = require("modules/menu/patches/light_slider")
local _ = require("neo_i18n").gettext

local function build_warmth_slider(touch_menu, opts)
    return build_light_slider(touch_menu, opts, {
        title            = _("Warmth"),
        ref_progress     = "nl_progress",
        ref_state        = "nl_state",
        ref_setter       = "setWarmth",
        allow_repeat_min = false,
        get_min          = function(powerd) return powerd.fl_warmth_min end,
        get_max          = function(powerd) return powerd.fl_warmth_max end,
        get_cur          = function(powerd) return powerd:toNativeWarmth(powerd:frontlightWarmth()) end,
        set_hw           = function(powerd, v)
            powerd:setWarmth(powerd:fromNativeWarmth(v))
        end,
    })
end

return build_warmth_slider
