--[[--
Single-mode switchable Brightness / Warmth slider wrapper for Neo Quick Settings.
Uses the exact existing fluent light_slider engine untouched, adding a sleek
segmented toggle pill (Brightness <-> Warmth) on the right of the slider header
and long-press quick light presets (Off / Night / Evening / Day).

Only active on devices with natural light (Device:hasNaturalLight()).
LuaJIT / Lua 5.1 compatible.
@module neo_quicksetting.modules.menu.patches.combined_slider
--]]--

local Blitbuffer      = require("ffi/blitbuffer")
local ButtonDialog    = require("ui/widget/buttondialog")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local Font            = require("ui/font")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local RightContainer  = require("ui/widget/container/rightcontainer")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local build_brightness_slider = require("modules/menu/patches/brightness_slider")
local build_warmth_slider     = require("modules/menu/patches/warmth_slider")
local _               = require("neo_i18n").gettext
local Screen          = Device.screen

local ok_nth, NeoTheme = pcall(require, "common/neo_theme")
if not ok_nth then NeoTheme = nil end

local ok_lp, NeoLightPresets = pcall(require, "common/neo_light_presets")
if not ok_lp then NeoLightPresets = nil end

local M = {}

local function openQuickLightPresets(powerd, touch_menu)
    if NeoLightPresets and NeoLightPresets.show then
        NeoLightPresets.show(powerd, touch_menu)
        return
    end
end

function M.build(touch_menu, slider_opts, config, saveConfigFn)
    -- Strict hardware guard: never show switchable mode on devices without warmth
    if not Device:hasNaturalLight() then
        return build_brightness_slider(touch_menu, slider_opts)
    end

    local active_tab = touch_menu._neo_light_tab or (config and config.last_light_tab) or "brightness"
    if active_tab ~= "brightness" and active_tab ~= "warmth" then
        active_tab = "brightness"
    end
    touch_menu._neo_light_tab = active_tab

    local is_bright = (active_tab == "brightness")
    local inner_w   = slider_opts.inner_width
    local refs      = slider_opts.refs
    local powerd    = slider_opts.powerd
    local th        = NeoTheme and NeoTheme.get and NeoTheme.get() or nil

    local acc_c  = (th and th.accent_color) or Blitbuffer.COLOR_BLACK
    local brd_c  = (th and th.border_color) or Blitbuffer.COLOR_DARK_GRAY
    local bg_c   = Blitbuffer.COLOR_WHITE
    local txt_c  = (th and th.text_color) or Blitbuffer.COLOR_BLACK

    local seg_h  = Screen:scaleBySize(32)
    local seg_w  = Screen:scaleBySize(54)
    local rad    = Screen:scaleBySize(8)
    local face_s = NeoTheme and NeoTheme.getFace(15) or Font:getFace("smallinfofont", 15)
    local face_l = NeoTheme and NeoTheme.getFace(15) or Font:getFace("smallinfofont", 15)

    local function makeSeg(lbl, active, target_tab)
        local tw = TextWidget:new{
            text    = lbl,
            face    = face_s,
            fgcolor = active and Blitbuffer.COLOR_WHITE or txt_c,
            bold    = active,
        }
        local box = FrameContainer:new{
            width      = seg_w,
            height     = seg_h,
            radius     = rad,
            bordersize = 1,
            color      = active and acc_c or brd_c,
            background = active and acc_c or bg_c,
            padding    = 0,
            CenterContainer:new{
                dimen = Geom:new{ w = seg_w - 2, h = seg_h - 2 },
                tw,
            },
        }
        if refs and refs.buttons then
            table.insert(refs.buttons, {
                widget   = box,
                circle   = box,
                callback = function()
                    if touch_menu._neo_light_tab ~= target_tab then
                        touch_menu._neo_light_tab = target_tab
                        if config then config.last_light_tab = target_tab end
                        if saveConfigFn then saveConfigFn() end
                        touch_menu:updateItems()
                    end
                end,
                hold_callback = function()
                    openQuickLightPresets(powerd, touch_menu)
                end,
            })
        end
        return box
    end

    local b_seg = makeSeg("☀", is_bright, "brightness")
    local w_seg = makeSeg("☾", not is_bright, "warmth")
    local switch_grp = HorizontalGroup:new{
        align = "center",
        b_seg,
        HorizontalSpan:new{ width = Screen:scaleBySize(3) },
        w_seg,
    }
    local sw_w = switch_grp:getSize().w

    -- Left hint label (tapping or holding opens Quick Light Presets)
    local mode_lbl_txt = is_bright and _("Brightness") or _("Warmth")
    local preset_pill_tw = TextWidget:new{
        text    = mode_lbl_txt .. " ▾",
        face    = face_l,
        fgcolor = txt_c,
        bold    = true,
    }
    local preset_pill = FrameContainer:new{
        bordersize     = 0,
        background     = bg_c,
        padding_left   = Screen:scaleBySize(4),
        padding_right  = Screen:scaleBySize(6),
        padding_top    = Screen:scaleBySize(4),
        padding_bottom = Screen:scaleBySize(4),
        preset_pill_tw,
    }
    if refs and refs.buttons then
        table.insert(refs.buttons, {
            widget        = preset_pill,
            circle        = preset_pill,
            callback      = function() openQuickLightPresets(powerd, touch_menu) end,
            hold_callback = function() openQuickLightPresets(powerd, touch_menu) end,
        })
    end

    local left_w = math.max(Screen:scaleBySize(80), inner_w - sw_w - Screen:scaleBySize(8))
    local header_row = HorizontalGroup:new{
        align = "center",
        LeftContainer:new{
            dimen = Geom:new{ w = left_w, h = seg_h },
            preset_pill,
        },
        RightContainer:new{
            dimen = Geom:new{ w = sw_w + Screen:scaleBySize(8), h = seg_h },
            switch_grp,
        },
    }

    -- Delegate actual slider rendering 100% to the untouched fluent slider builders
    local active_slider_group = is_bright
        and build_brightness_slider(touch_menu, slider_opts)
        or build_warmth_slider(touch_menu, slider_opts)

    return VerticalGroup:new{
        align = "center",
        VerticalSpan:new{ width = Screen:scaleBySize(3) },
        header_row,
        active_slider_group,
    }
end

return M
