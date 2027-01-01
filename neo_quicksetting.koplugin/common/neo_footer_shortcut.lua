--[[--
Clock-adjacent Neo Quick Settings shortcut button for TouchMenu footer.
Matches the exact frame size, border thickness, padding and radius of the
adjacent KOStyle footer button when active: [KOStyle] [NeoQS] [16:55 99%].
When KOStyle is inactive, places it immediately to the left of the clock.

LuaJIT / Lua 5.1 compatible.
@module neo_quicksetting.common.neo_footer_shortcut
--]]--

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local GestureRange    = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local IconWidget      = require("ui/widget/iconwidget")
local InputContainer  = require("ui/widget/container/inputcontainer")
local Size            = require("ui/size")
local Screen          = Device.screen

local ok_nth, NeoTheme = pcall(require, "common/neo_theme")
if not ok_nth then NeoTheme = nil end

local M = {}

local function makeFooterButton(icon_file, theme, show_parent, on_tap, on_hold, ref_btn)
    local S_2  = Screen:scaleBySize(2)
    local S_5  = Screen:scaleBySize(5)
    local S_6  = Screen:scaleBySize(6)
    local S_10 = Screen:scaleBySize(10)
    local base_icon = (type(DGENERIC_ICON_SIZE) == "number" and DGENERIC_ICON_SIZE) or 48
    local small_sz  = math.floor(Screen:scaleBySize(base_icon) * (ref_btn and 0.64 or 0.44))

    local bg     = (theme and (theme.footer_btn_bg or theme.window_bg)) or Blitbuffer.COLOR_WHITE
    local brd    = (theme and (theme.footer_btn_border or theme.border_color)) or Blitbuffer.COLOR_DARK_GRAY
    local bsize  = (theme and theme.footer_btn_border_size ~= nil) and theme.footer_btn_border_size or Size.line.thin
    local radius = (theme and (theme.footer_btn_radius or theme.btn_radius)) or (ref_btn and S_10 or S_6)

    -- Match exact visual properties of adjacent KOStyle footer button when present
    local target_w, target_h
    if ref_btn and type(ref_btn.getSize) == "function" then
        local rsz = ref_btn:getSize()
        if rsz and rsz.w and rsz.h and rsz.w > 0 and rsz.h > 0 then
            target_w = rsz.w
            target_h = rsz.h
        end
        if type(ref_btn.bordersize) == "number" then bsize = ref_btn.bordersize end
        if type(ref_btn.radius) == "number" then radius = ref_btn.radius end
        if ref_btn.color then brd = ref_btn.color end
        if ref_btn.background then bg = ref_btn.background end
    end

    local iw
    if icon_file then
        iw = IconWidget:new{
            file   = icon_file,
            width  = small_sz,
            height = small_sz,
            alpha  = true,
        }
    else
        iw = IconWidget:new{
            icon   = "appbar.settings",
            width  = small_sz,
            height = small_sz,
            alpha  = true,
        }
    end

    local frame
    if target_w and target_h then
        local inner_w = math.max(small_sz, target_w - bsize * 2)
        local inner_h = math.max(small_sz, target_h - bsize * 2)
        frame = FrameContainer:new{
            bordersize = bsize,
            color      = brd,
            background = bg,
            radius     = radius,
            padding    = 0,
            CenterContainer:new{
                dimen = Geom:new{ w = inner_w, h = inner_h },
                iw,
            },
        }
    else
        frame = FrameContainer:new{
            bordersize     = bsize,
            color          = brd,
            background     = bg,
            radius         = radius,
            padding_top    = S_2,
            padding_bottom = S_2,
            padding_left   = S_5,
            padding_right  = S_5,
            iw,
        }
    end

    local sz = frame:getSize()
    local btn = InputContainer:new{
        dimen       = Geom:new{ w = sz.w, h = sz.h },
        show_parent = show_parent,
        frame,
    }
    -- Capture painted coordinates for reliable hit-testing on hold gestures
    local orig_paint = btn.paintTo
    btn.paintTo = function(self, bb, x, y)
        self._paint_x = x
        self._paint_y = y
        return orig_paint(self, bb, x, y)
    end
    btn.ges_events = {
        TapNeoFooterShortcut = {
            GestureRange:new{
                ges   = "tap",
                range = function() return btn.dimen end,
            },
        },
        HoldNeoFooterShortcut = {
            GestureRange:new{
                ges   = "hold",
                range = function() return btn.dimen end,
            },
        },
    }
    btn.onTapNeoFooterShortcut = function()
        if on_tap then on_tap() end
        return true
    end
    btn.onHoldNeoFooterShortcut = function()
        if on_hold then on_hold() end
        return true
    end
    btn._neo_footer_shortcut = true
    btn._neo_on_hold = on_hold
    btn._neo_on_tap  = on_tap
    return btn
end

function M.handleHold(touch_menu, ges)
    local btn = touch_menu and touch_menu._neo_footer_btn
    if not btn or not ges or not ges.pos then return false end
    local bx = btn._paint_x or (btn.dimen and btn.dimen.x)
    local by = btn._paint_y or (btn.dimen and btn.dimen.y)
    local bw = btn.dimen and btn.dimen.w
    local bh = btn.dimen and btn.dimen.h
    if bx and by and bw and bh then
        local px, py = ges.pos.x, ges.pos.y
        if px >= bx and px <= (bx + bw) and py >= by and py <= (by + bh) then
            if btn._neo_on_hold then
                btn._neo_on_hold()
                return true
            end
        end
    end
    return false
end

function M.inject(touch_menu, opts)
    if not touch_menu or not opts or not opts.enabled then return end
    if touch_menu._neo_footer_injected then return end

    local S_6  = Screen:scaleBySize(6)
    local S_8  = Screen:scaleBySize(8)
    local S_14 = Screen:scaleBySize(14)
    local S_48 = Screen:scaleBySize(48)

    local th = touch_menu._kostyle_theme or (NeoTheme and NeoTheme.get and NeoTheme.get()) or nil

    -- Detect adjacent KOStyle footer button so we match its exact dimensions
    local ref_btn = nil
    if touch_menu._kostyle_active and touch_menu.device_info and type(touch_menu.device_info) == "table" then
        if touch_menu.device_info[1] and touch_menu.device_info[1] ~= touch_menu.time_info then
            ref_btn = touch_menu.device_info[1]
        end
    end

    local neo_btn = makeFooterButton(
        opts.icon_file,
        th,
        touch_menu.show_parent,
        opts.on_tap,
        opts.on_hold,
        ref_btn
    )
    touch_menu._neo_footer_btn = neo_btn

    -- Case 1: Standard KOReader & KOStyle footer structure -> self.device_info = HorizontalGroup{ ..., time_info, ... }
    if touch_menu.device_info and type(touch_menu.device_info) == "table" then
        local di = touch_menu.device_info
        local time_idx = nil
        for i = 1, #di do
            if di[i] == touch_menu.time_info then
                time_idx = i
                break
            end
        end
        if time_idx and time_idx >= 1 then
            table.insert(di, time_idx, HorizontalSpan:new{ width = S_8 })
            table.insert(di, time_idx, neo_btn)
            di._size = nil
            local new_dev_sz = di:getSize()

            if touch_menu.footer and type(touch_menu.footer) == "table" and #touch_menu.footer >= 3 then
                local left_c  = touch_menu.footer[1]
                local mid_c   = touch_menu.footer[2]
                local right_c = touch_menu.footer[3]
                if left_c and mid_c and right_c and left_c.dimen and mid_c.dimen and right_c.dimen then
                    local total_w = left_c.dimen.w + mid_c.dimen.w + right_c.dimen.w
                    local new_h   = math.max(right_c.dimen.h, new_dev_sz.h + S_6)
                    local max_rw  = math.floor(total_w * 0.72)
                    local new_rw  = math.min(max_rw, new_dev_sz.w + S_14)
                    local new_mw  = math.max(S_48, total_w - left_c.dimen.w - new_rw)
                    left_c.dimen.h  = new_h
                    mid_c.dimen.w   = new_mw
                    mid_c.dimen.h   = new_h
                    right_c.dimen.w = new_rw
                    right_c.dimen.h = new_h
                    touch_menu.footer._size = nil
                end
            end
            touch_menu._neo_footer_injected = true
            return
        end
    end

    -- Case 2: Standard KOReader TouchMenu footer -> wrap time_info with [neo_btn, span, time_info]
    if touch_menu.footer and type(touch_menu.footer) == "table" and touch_menu.time_info then
        for i = 1, #touch_menu.footer do
            local child = touch_menu.footer[i]
            if child and type(child) == "table" and child[1] == touch_menu.time_info then
                local grp = HorizontalGroup:new{
                    align = "center",
                    neo_btn,
                    HorizontalSpan:new{ width = S_8 },
                    touch_menu.time_info,
                }
                child[1] = grp
                if child.dimen then
                    local gsz = grp:getSize()
                    local delta_w = math.max(0, gsz.w + S_8 - child.dimen.w)
                    child.dimen.w = math.max(child.dimen.w, gsz.w + S_8)
                    child.dimen.h = math.max(child.dimen.h, gsz.h + S_6)
                    if i >= 2 and touch_menu.footer[i - 1] and touch_menu.footer[i - 1].dimen and delta_w > 0 then
                        touch_menu.footer[i - 1].dimen.w = math.max(S_48, touch_menu.footer[i - 1].dimen.w - delta_w)
                    end
                end
                touch_menu.footer._size = nil
                touch_menu._neo_footer_injected = true
                return
            end
        end
    end
end

return M
