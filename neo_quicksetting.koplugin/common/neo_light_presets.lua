--[[--
Modern card-grid Light Presets dialog for Neo Quick Settings.
Offers 8 curated e-reader lighting presets + user-saved custom presets
("+ Save Current", long-press custom preset to delete), active-state
highlighting, and instant live application without closing the window.
Automatically adapts for devices without natural light (warmth).

LuaJIT / Lua 5.1 compatible.
@module neo_quicksetting.common.neo_light_presets
--]]--

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local ConfirmBox      = require("ui/widget/confirmbox")
local Device          = require("device")
local Font            = require("ui/font")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local GestureRange    = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local InfoMessage     = require("ui/widget/infomessage")
local InputContainer  = require("ui/widget/container/inputcontainer")
local InputDialog     = require("ui/widget/inputdialog")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local RightContainer  = require("ui/widget/container/rightcontainer")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local _               = require("neo_i18n").gettext
local Screen          = Device.screen

local ok_nth, NeoTheme = pcall(require, "common/neo_theme")
if not ok_nth then NeoTheme = nil end

local M = {}

local SETTING_CUSTOM_PRESETS = "neo_qs_custom_light_presets"

M.PRESETS = {
    { id = "off",        icon = "○", name = "Off",           fl = 0,   nl = 0  },
    { id = "pitch_dark", icon = "●", name = "Pitch Dark",    fl = 3,   nl = 90 },
    { id = "night",      icon = "☾", name = "Night Reading", fl = 10,  nl = 80 },
    { id = "evening",    icon = "◐", name = "Cozy Evening",  fl = 25,  nl = 60 },
    { id = "sunset",     icon = "◑", name = "Sunset",        fl = 40,  nl = 45 },
    { id = "indoor",     icon = "☀", name = "Indoor",        fl = 55,  nl = 25 },
    { id = "daylight",   icon = "☼", name = "Daylight",      fl = 75,  nl = 10 },
    { id = "bright_sun", icon = "✦", name = "Bright Sun",    fl = 100, nl = 0  },
}

function M.getCustomPresets()
    if not G_reader_settings then return {} end
    local tbl = G_reader_settings:readSetting(SETTING_CUSTOM_PRESETS)
    return (type(tbl) == "table") and tbl or {}
end

function M.saveCustomPresets(list)
    if not G_reader_settings then return end
    G_reader_settings:saveSetting(SETTING_CUSTOM_PRESETS, list or {})
end

function M.getAllPresets()
    local out = {}
    for _i, p in ipairs(M.PRESETS) do
        table.insert(out, p)
    end
    for idx, cp in ipairs(M.getCustomPresets()) do
        if type(cp) == "table" and cp.name then
            table.insert(out, {
                id        = cp.id or ("custom_" .. tostring(idx)),
                icon      = "★",
                name      = cp.name,
                fl        = tonumber(cp.fl) or 0,
                nl        = tonumber(cp.nl) or 0,
                is_custom = true,
                custom_idx = idx,
            })
        end
    end
    return out
end

function M.apply(powerd, preset, touch_menu)
    if not powerd or not preset then return end
    local has_nl = Device:hasNaturalLight()
    pcall(function()
        local fl_max = powerd.fl_max or 100
        local fl_val = math.floor(fl_max * (preset.fl or 0) / 100 + 0.5)
        powerd:setIntensity(fl_val)
        if has_nl and preset.nl ~= nil then
            local nl_min = powerd.fl_warmth_min or 0
            local nl_max = powerd.fl_warmth_max or 100
            local nl_val = math.floor(nl_min + (nl_max - nl_min) * preset.nl / 100 + 0.5)
            powerd:setWarmth(powerd:fromNativeWarmth(nl_val))
        end
    end)
    if touch_menu and touch_menu.updateItems then
        touch_menu:updateItems()
    end
end

function M.show(powerd, touch_menu, override_fl_pct, override_nl_pct)
    local has_nl = Device:hasNaturalLight()
    local th = NeoTheme and NeoTheme.get and NeoTheme.get() or nil
    local win_bg   = (th and th.window_bg)     or Blitbuffer.COLOR_WHITE
    local card_bg  = (th and th.card_bg)       or Blitbuffer.COLOR_GRAY_E
    local acc_c    = (th and th.accent_color)  or Blitbuffer.COLOR_BLACK
    local brd_c    = (th and th.border_color)  or Blitbuffer.COLOR_DARK_GRAY
    local sub_brd  = (th and th.subtle_border) or Blitbuffer.COLOR_LIGHT_GRAY
    local txt_c    = (th and th.text_color)    or Blitbuffer.COLOR_BLACK
    local muted_c  = (th and th.text_muted)    or Blitbuffer.COLOR_DARK_GRAY
    local win_rad  = (th and th.window_radius) or Screen:scaleBySize(14)
    local card_rad = (th and th.btn_radius)    or Screen:scaleBySize(12)

    local cur_fl_pct = override_fl_pct
    local cur_nl_pct = override_nl_pct
    if cur_fl_pct == nil or (has_nl and cur_nl_pct == nil) then
        pcall(function()
            if powerd then
                if cur_fl_pct == nil then
                    local fl_max = math.max(1, powerd.fl_max or 100)
                    cur_fl_pct = math.floor((powerd:frontlightIntensity() or 0) * 100 / fl_max + 0.5)
                end
                if has_nl and cur_nl_pct == nil then
                    local nl_min = powerd.fl_warmth_min or 0
                    local nl_max = math.max(nl_min + 1, powerd.fl_warmth_max or 100)
                    local raw_nl = powerd:toNativeWarmth(powerd:frontlightWarmth()) or nl_min
                    cur_nl_pct = math.floor((raw_nl - nl_min) * 100 / (nl_max - nl_min) + 0.5)
                end
            end
        end)
    end
    cur_fl_pct = tonumber(cur_fl_pct) or 0
    cur_nl_pct = tonumber(cur_nl_pct) or 0

    local all_presets = M.getAllPresets()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local dlg_w  = math.min(math.floor(sw * 0.88), Screen:scaleBySize(560))
    local pad    = Screen:scaleBySize(14)
    local gap    = Screen:scaleBySize(10)
    local inner_w = dlg_w - pad * 2 - 4
    local card_w = math.floor((inner_w - gap) / 2)
    local card_h = Screen:scaleBySize(60)

    local f_title = NeoTheme and NeoTheme.getFace(19) or Font:getFace("smallinfofont", 19)
    local f_name  = NeoTheme and NeoTheme.getFace(15) or Font:getFace("smallinfofont", 15)
    local f_sub   = NeoTheme and NeoTheme.getFace(13) or Font:getFace("x_smallinfofont", 13)
    local f_btn   = NeoTheme and NeoTheme.getFace(15) or Font:getFace("smallinfofont", 15)

    local dlg
    local hit_cards = {}

    local title_tw = TextWidget:new{
        text    = _("Quick Light Presets"),
        face    = f_title,
        fgcolor = txt_c,
        bold    = true,
    }
    local cur_info_str = has_nl
        and string.format("☀ %d%%  ·  ☾ %d%%", cur_fl_pct, cur_nl_pct)
        or  string.format("☀ %d%%", cur_fl_pct)
    local sub_tw = TextWidget:new{
        text    = cur_info_str,
        face    = f_sub,
        fgcolor = muted_c,
    }
    local hdr_h = math.max(title_tw:getSize().h, sub_tw:getSize().h) + Screen:scaleBySize(4)
    local header = HorizontalGroup:new{
        align = "center",
        LeftContainer:new{
            dimen = Geom:new{ w = math.floor(inner_w * 0.62), h = hdr_h },
            title_tw,
        },
        RightContainer:new{
            dimen = Geom:new{ w = inner_w - math.floor(inner_w * 0.62), h = hdr_h },
            sub_tw,
        },
    }

    local grid_vg = VerticalGroup:new{ align = "center" }
    for r = 1, #all_presets, 2 do
        local row_hg = HorizontalGroup:new{ align = "center" }
        for c = 0, 1 do
            local p = all_presets[r + c]
            if p then
                local is_active = math.abs(cur_fl_pct - p.fl) <= 3
                    and ((not has_nl) or math.abs(cur_nl_pct - p.nl) <= 8)
                local fg_main = is_active and Blitbuffer.COLOR_WHITE or txt_c
                local fg_sub  = is_active and Blitbuffer.COLOR_LIGHT_GRAY or muted_c
                local disp_name = p.is_custom and p.name or _(p.name)

                local name_tw = TextWidget:new{
                    text      = p.icon .. "  " .. disp_name,
                    face      = f_name,
                    fgcolor   = fg_main,
                    bold      = true,
                    max_width = card_w - Screen:scaleBySize(16),
                }
                local detail_txt = has_nl
                    and string.format("☀ %d%%   ☾ %d%%", p.fl, p.nl)
                    or  string.format("☀ %d%%", p.fl)
                local det_tw = TextWidget:new{
                    text      = detail_txt,
                    face      = f_sub,
                    fgcolor   = fg_sub,
                    max_width = card_w - Screen:scaleBySize(16),
                }

                local card = FrameContainer:new{
                    width      = card_w,
                    height     = card_h,
                    radius     = card_rad,
                    bordersize = is_active and Screen:scaleBySize(2) or 1,
                    color      = is_active and acc_c or sub_brd,
                    background = is_active and acc_c or card_bg,
                    padding    = 0,
                    CenterContainer:new{
                        dimen = Geom:new{ w = card_w - 4, h = card_h - 4 },
                        VerticalGroup:new{
                            align = "center",
                            name_tw,
                            VerticalSpan:new{ width = Screen:scaleBySize(3) },
                            det_tw,
                        },
                    },
                }
                local orig_paint = card.paintTo
                card.paintTo = function(self, bb, x, y)
                    self._px = x
                    self._py = y
                    return orig_paint(self, bb, x, y)
                end
                table.insert(hit_cards, { widget = card, preset = p })
                table.insert(row_hg, card)
                if c == 0 then
                    table.insert(row_hg, HorizontalSpan:new{ width = gap })
                end
            end
        end
        table.insert(grid_vg, row_hg)
        if r + 2 <= #all_presets then
            table.insert(grid_vg, VerticalSpan:new{ width = gap })
        end
    end

    local btn_h = Screen:scaleBySize(40)
    local save_w = math.floor((inner_w - gap) * 0.58)
    local close_w = inner_w - gap - save_w

    local save_btn = FrameContainer:new{
        width      = save_w,
        height     = btn_h,
        radius     = card_rad,
        bordersize = 1,
        color      = acc_c,
        background = card_bg,
        padding    = 0,
        CenterContainer:new{
            dimen = Geom:new{ w = save_w - 4, h = btn_h - 4 },
            TextWidget:new{ text = "+ " .. _("Save Current"), face = f_btn, fgcolor = txt_c, bold = true, max_width = save_w - 12 },
        },
    }
    local orig_sb_paint = save_btn.paintTo
    save_btn.paintTo = function(self, bb, x, y)
        self._px = x
        self._py = y
        return orig_sb_paint(self, bb, x, y)
    end

    local close_btn = FrameContainer:new{
        width      = close_w,
        height     = btn_h,
        radius     = card_rad,
        bordersize = 1,
        color      = brd_c,
        background = win_bg,
        padding    = 0,
        CenterContainer:new{
            dimen = Geom:new{ w = close_w - 4, h = btn_h - 4 },
            TextWidget:new{ text = _("Close"), face = f_btn, fgcolor = txt_c, bold = true },
        },
    }
    local orig_cb_paint = close_btn.paintTo
    close_btn.paintTo = function(self, bb, x, y)
        self._px = x
        self._py = y
        return orig_cb_paint(self, bb, x, y)
    end

    local footer_row = HorizontalGroup:new{
        align = "center",
        save_btn,
        HorizontalSpan:new{ width = gap },
        close_btn,
    }

    local body = VerticalGroup:new{
        align = "center",
        header,
        VerticalSpan:new{ width = Screen:scaleBySize(12) },
        grid_vg,
        VerticalSpan:new{ width = Screen:scaleBySize(12) },
        footer_row,
    }

    local win_frame = FrameContainer:new{
        width      = dlg_w,
        radius     = win_rad,
        bordersize = Screen:scaleBySize(2),
        color      = brd_c,
        background = win_bg,
        padding    = pad,
        body,
    }
    local orig_wf_paint = win_frame.paintTo
    win_frame.paintTo = function(self, bb, x, y)
        self._px = x
        self._py = y
        return orig_wf_paint(self, bb, x, y)
    end

    local function closeAndRefresh()
        if dlg then
            UIManager:close(dlg)
        end
        if touch_menu and touch_menu.updateItems then
            touch_menu:updateItems()
        end
        UIManager:setDirty("all", "ui")
    end

    -- Proper InputContainer subclass with modal = true and ges_events defined BEFORE init()
    -- so all taps/holds are captured by this dialog and never bleed through to TouchMenu behind it!
    local PresetDlg = InputContainer:extend{
        modal = true,
        dimen = Geom:new{ w = sw, h = sh },
    }

    function PresetDlg:init()
        self.ges_events = {
            TapLightPreset = {
                GestureRange:new{ ges = "tap", range = Geom:new{ x = 0, y = 0, w = sw, h = sh } },
            },
            HoldLightPreset = {
                GestureRange:new{ ges = "hold", range = Geom:new{ x = 0, y = 0, w = sw, h = sh } },
            },
        }
        self[1] = CenterContainer:new{
            dimen = Geom:new{ w = sw, h = sh },
            win_frame,
        }
        if self.initGesListener then
            self:initGesListener()
        end
    end

    function PresetDlg:onHoldLightPreset(_arg, ges)
        if not ges or not ges.pos then return true end
        local px, py = ges.pos.x, ges.pos.y
        for _i, hc in ipairs(hit_cards) do
            local w = hc.widget
            if hc.preset.is_custom and w._px and w._py
                    and px >= w._px and px <= w._px + card_w
                    and py >= w._py and py <= w._py + card_h then
                local c_idx = hc.preset.custom_idx
                local c_name = hc.preset.name
                UIManager:show(ConfirmBox:new{
                    text = _("Delete this light preset?") .. "\n\n" .. c_name,
                    ok_text = _("Delete"),
                    cancel_text = _("Cancel"),
                    ok_callback = function()
                        local list = M.getCustomPresets()
                        if c_idx and list[c_idx] then
                            table.remove(list, c_idx)
                            M.saveCustomPresets(list)
                        end
                        UIManager:close(dlg)
                        M.show(powerd, touch_menu, cur_fl_pct, cur_nl_pct)
                    end,
                })
                return true
            end
        end
        return true
    end

    function PresetDlg:onTapLightPreset(_arg, ges)
        if not ges or not ges.pos then return true end
        local px, py = ges.pos.x, ges.pos.y
        -- 1. Preset cards: apply live immediately, keep dialog on top with updated header & dark active card
        for _i, hc in ipairs(hit_cards) do
            local w = hc.widget
            if w._px and w._py and px >= w._px and px <= w._px + card_w and py >= w._py and py <= w._py + card_h then
                M.apply(powerd, hc.preset, nil)
                UIManager:close(dlg)
                M.show(powerd, touch_menu, hc.preset.fl, hc.preset.nl)
                return true
            end
        end
        -- 2. "+ Save Current" button
        if save_btn._px and save_btn._py and px >= save_btn._px and px <= save_btn._px + save_w
                and py >= save_btn._py and py <= save_btn._py + btn_h then
            local list = M.getCustomPresets()
            if #list >= 6 then
                UIManager:show(InfoMessage:new{ text = _("Maximum 6 custom light presets reached."), timeout = 2 })
                return true
            end
            -- Close modal preset dialog first so InputDialog + virtual keyboard always appear on top
            UIManager:close(dlg)
            local name_dlg
            local function reopenPresets()
                UIManager:nextTick(function()
                    M.show(powerd, touch_menu, cur_fl_pct, cur_nl_pct)
                end)
            end
            name_dlg = InputDialog:new{
                title      = _("Save Light Preset"),
                input_hint = _("My Preset"),
                buttons    = {{
                    {
                        text = _("Cancel"),
                        callback = function()
                            UIManager:close(name_dlg)
                            reopenPresets()
                        end,
                    },
                    {
                        text     = _("Save"),
                        is_enter = true,
                        callback = function()
                            local val = name_dlg:getInputValue()
                            UIManager:close(name_dlg)
                            if not val or val:match("^%s*$") then
                                val = _("Custom") .. " " .. tostring(#list + 1)
                            end
                            table.insert(list, {
                                id   = "custom_" .. tostring(os.time()),
                                name = val,
                                fl   = cur_fl_pct,
                                nl   = cur_nl_pct,
                            })
                            M.saveCustomPresets(list)
                            reopenPresets()
                        end,
                    },
                }},
            }
            UIManager:show(name_dlg)
            name_dlg:onShowKeyboard()
            return true
        end
        -- 3. Close button
        if close_btn._px and close_btn._py and px >= close_btn._px and px <= close_btn._px + close_w
                and py >= close_btn._py and py <= close_btn._py + btn_h then
            closeAndRefresh()
            return true
        end
        -- 4. Tap outside the dialog frame -> close cleanly
        local wf_sz = win_frame:getSize()
        if wf_sz then
            local wf_x = win_frame._px or math.floor((sw - wf_sz.w) / 2)
            local wf_y = win_frame._py or math.floor((sh - wf_sz.h) / 2)
            if px < wf_x or px > wf_x + wf_sz.w or py < wf_y or py > wf_y + wf_sz.h then
                closeAndRefresh()
                return true
            end
        else
            closeAndRefresh()
        end
        return true
    end

    dlg = PresetDlg:new{}
    UIManager:show(dlg, "ui")
end

return M
