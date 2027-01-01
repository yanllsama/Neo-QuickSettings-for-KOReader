local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local Font            = require("ui/font")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local GestureRange    = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local IconWidget      = require("ui/widget/iconwidget")
local InputContainer  = require("ui/widget/container/inputcontainer")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local LineWidget      = require("ui/widget/linewidget")
local Size            = require("ui/size")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local _               = require("neo_i18n").gettext
local Screen          = Device.screen

local ok_nt, NeoTheme = pcall(require, "common/neo_theme")
if not ok_nt then NeoTheme = nil end

--[[
Modern, KOStyle-themed modal dialog for reordering buttons.
opts = {
    title       = string,
    items       = array of { key = string, text = string, icon_name = string|nil, icon_file = string|nil },
    on_save     = function(new_order_keys),
}
]]
local function showOrderDialog(opts)
    local src_items = opts and opts.items or {}
    if #src_items == 0 then return nil end

    -- Work on a local copy until user taps Save
    local items = {}
    for i, it in ipairs(src_items) do
        items[i] = {
            key       = it.key,
            text      = it.text or it.key,
            icon_name = it.icon_name,
            icon_file = it.icon_file,
        }
    end

    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local th = NeoTheme and NeoTheme.get() or nil
    local win_bg   = (th and th.window_bg)     or Blitbuffer.COLOR_WHITE
    local card_bg  = (th and th.card_bg)       or Blitbuffer.COLOR_GRAY_E
    local sel_bg   = (th and th.dim_bg)        or Blitbuffer.COLOR_LIGHT_GRAY
    local accent_c = (th and th.accent_color)  or Blitbuffer.COLOR_BLACK
    local acc_txt  = (th and th.accent_text)   or Blitbuffer.COLOR_WHITE
    local brd_c    = (th and th.border_color)  or Blitbuffer.COLOR_BLACK
    local div_c    = (th and th.subtle_border) or Blitbuffer.COLOR_LIGHT_GRAY
    local txt_c    = (th and th.text_color)    or Blitbuffer.COLOR_BLACK
    local muted_c  = (th and th.text_muted)    or Blitbuffer.COLOR_DARK_GRAY
    local win_rad  = (th and th.window_radius) or Size.radius.window
    local btn_rad  = (th and th.btn_radius)    or Screen:scaleBySize(10)
    local brd_sz   = (th and th.border_size)   or Screen:scaleBySize(2)

    local pad      = Screen:scaleBySize(14)
    local dlg_w    = math.floor(sw * 0.86)
    local inner_w  = dlg_w - pad * 2 - brd_sz * 2
    local row_h    = Screen:scaleBySize(52)
    local foot_h   = Screen:scaleBySize(46)
    local per_page = math.max(5, math.min(8, math.floor((sh * 0.72 - Screen:scaleBySize(190)) / (row_h + Screen:scaleBySize(6)))))

    local title_face = NeoTheme and NeoTheme.getFace(20) or Font:getFace("smallinfofont", 20)
    local label_face = NeoTheme and NeoTheme.getFace(16) or Font:getFace("smallinfofont", 16)
    local small_face = NeoTheme and NeoTheme.getFace(13) or Font:getFace("smallinfofont", 13)
    local btn_face   = NeoTheme and NeoTheme.getFace(15) or Font:getFace("smallinfofont", 15)

    local cur_page = 1
    local selected_idx = nil

    local OrderDialog = InputContainer:extend{
        name = "neo_order_dialog",
        covers_fullscreen = true,
    }

    local dlg

    local function makeTapBox(widget, on_tap)
        local box = InputContainer:new{
            dimen = widget:getSize(),
            widget,
        }
        box.ges_events = {
            TapBox = { GestureRange:new{ ges = "tap", range = function() return box.dimen end } },
        }
        function box:onTapBox()
            if on_tap then on_tap() end
            return true
        end
        return box
    end

    local function makeActionBtn(label, w, h, filled, disabled, on_tap)
        local bg = disabled and win_bg or (filled and accent_c or card_bg)
        local fg = disabled and div_c or (filled and acc_txt or txt_c)
        local bc = disabled and div_c or (filled and accent_c or brd_c)
        local tw = TextWidget:new{
            text    = label,
            face    = btn_face,
            fgcolor = fg,
            bold    = filled,
        }
        local frame = FrameContainer:new{
            width      = w,
            height     = h,
            radius     = btn_rad,
            bordersize = 1,
            color      = bc,
            background = bg,
            padding    = 0,
            CenterContainer:new{
                dimen = Geom:new{ w = math.max(1, w - 2), h = math.max(1, h - 2) },
                tw,
            },
        }
        if disabled then return frame end
        return makeTapBox(frame, on_tap)
    end

    local function moveItem(from_idx, to_idx)
        if from_idx < 1 or from_idx > #items or to_idx < 1 or to_idx > #items or from_idx == to_idx then
            return
        end
        local item = table.remove(items, from_idx)
        table.insert(items, to_idx, item)
        selected_idx = to_idx
        cur_page = math.floor((to_idx - 1) / per_page) + 1
        dlg:rebuild()
    end

    local function swapItems(i1, i2)
        if i1 < 1 or i1 > #items or i2 < 1 or i2 > #items or i1 == i2 then return end
        items[i1], items[i2] = items[i2], items[i1]
        selected_idx = nil
        dlg:rebuild()
    end

    function OrderDialog:rebuild()
        local total_pages = math.max(1, math.ceil(#items / per_page))
        if cur_page > total_pages then cur_page = total_pages end
        if cur_page < 1 then cur_page = 1 end

        local vg = VerticalGroup:new{ align = "center" }

        -- Header
        local close_w = Screen:scaleBySize(38)
        local title_w = inner_w - close_w - Screen:scaleBySize(8)
        local title_txt = (opts.title or _("Arrange buttons")) .. " (" .. tostring(#items) .. ")"
        local hdr = HorizontalGroup:new{
            align = "center",
            LeftContainer:new{
                dimen = Geom:new{ w = title_w, h = Screen:scaleBySize(38) },
                TextWidget:new{
                    text      = title_txt,
                    face      = title_face,
                    fgcolor   = txt_c,
                    bold      = true,
                    max_width = title_w,
                },
            },
            HorizontalSpan:new{ width = Screen:scaleBySize(8) },
            makeActionBtn("✕", close_w, Screen:scaleBySize(36), false, false, function()
                UIManager:close(dlg)
            end),
        }
        table.insert(vg, hdr)
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        table.insert(vg, LineWidget:new{ background = div_c, dimen = Geom:new{ w = inner_w, h = 1 } })
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(8) })

        -- Rows for current page
        local start_i = (cur_page - 1) * per_page + 1
        local end_i   = math.min(#items, start_i + per_page - 1)
        local ctrl_w  = Screen:scaleBySize(38)
        local ctrl_h  = Screen:scaleBySize(36)
        local ctrl_g  = Screen:scaleBySize(5)
        local num_w   = Screen:scaleBySize(30)
        local ico_box = Screen:scaleBySize(34)
        local ico_sz  = Screen:scaleBySize(22)
        local text_w  = math.max(
            Screen:scaleBySize(80),
            inner_w - num_w - ico_box - (ctrl_w * 3) - (ctrl_g * 2) - Screen:scaleBySize(34)
        )

        for idx = start_i, end_i do
            local it = items[idx]
            local is_sel = (selected_idx == idx)
            local r_bg = is_sel and sel_bg or win_bg
            local r_bc = is_sel and accent_c or div_c
            local r_bs = is_sel and Screen:scaleBySize(2) or 1

            local num_badge = FrameContainer:new{
                width      = num_w,
                height     = num_w,
                radius     = math.floor(num_w / 2),
                bordersize = 0,
                background = is_sel and accent_c or card_bg,
                padding    = 0,
                CenterContainer:new{
                    dimen = Geom:new{ w = num_w, h = num_w },
                    TextWidget:new{
                        text    = tostring(idx),
                        face    = small_face,
                        fgcolor = is_sel and acc_txt or txt_c,
                        bold    = true,
                    },
                },
            }

            local ico_w = nil
            if it.icon_file or it.icon_name then
                local ok_i, iw = pcall(IconWidget.new, IconWidget, {
                    file   = it.icon_file or nil,
                    icon   = (not it.icon_file) and it.icon_name or nil,
                    width  = ico_sz,
                    height = ico_sz,
                    alpha  = true,
                })
                if ok_i and iw then ico_w = iw end
            end
            local ico_holder = CenterContainer:new{
                dimen = Geom:new{ w = ico_box, h = ico_box },
                ico_w or HorizontalSpan:new{ width = 1 },
            }

            local lbl_btn = makeTapBox(LeftContainer:new{
                dimen = Geom:new{ w = text_w, h = row_h - Screen:scaleBySize(8) },
                TextWidget:new{
                    text      = it.text,
                    face      = label_face,
                    fgcolor   = txt_c,
                    bold      = is_sel,
                    max_width = text_w,
                },
            }, function()
                if selected_idx == nil then
                    selected_idx = idx
                    dlg:rebuild()
                elseif selected_idx == idx then
                    selected_idx = nil
                    dlg:rebuild()
                else
                    swapItems(selected_idx, idx)
                end
            end)

            local btn_top = makeActionBtn("⤒", ctrl_w, ctrl_h, false, idx == 1, function()
                moveItem(idx, 1)
            end)
            local btn_up = makeActionBtn("▲", ctrl_w, ctrl_h, false, idx == 1, function()
                moveItem(idx, idx - 1)
            end)
            local btn_dn = makeActionBtn("▼", ctrl_w, ctrl_h, false, idx == #items, function()
                moveItem(idx, idx + 1)
            end)

            local row_inner = HorizontalGroup:new{
                align = "center",
                HorizontalSpan:new{ width = Screen:scaleBySize(6) },
                num_badge,
                HorizontalSpan:new{ width = Screen:scaleBySize(6) },
                ico_holder,
                HorizontalSpan:new{ width = Screen:scaleBySize(6) },
                lbl_btn,
                HorizontalSpan:new{ width = Screen:scaleBySize(6) },
                btn_top,
                HorizontalSpan:new{ width = ctrl_g },
                btn_up,
                HorizontalSpan:new{ width = ctrl_g },
                btn_dn,
                HorizontalSpan:new{ width = Screen:scaleBySize(6) },
            }

            local row_card = FrameContainer:new{
                width      = inner_w,
                height     = row_h,
                radius     = btn_rad,
                bordersize = r_bs,
                color      = r_bc,
                background = r_bg,
                padding    = 0,
                CenterContainer:new{
                    dimen = Geom:new{ w = math.max(1, inner_w - r_bs * 2), h = math.max(1, row_h - r_bs * 2) },
                    row_inner,
                },
            }
            table.insert(vg, row_card)
            if idx < end_i then
                table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(5) })
            end
        end

        -- Pagination bar if needed
        if total_pages > 1 then
            table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(8) })
            local pg_btn_w = Screen:scaleBySize(54)
            local pg_lbl_w = inner_w - pg_btn_w * 2 - Screen:scaleBySize(16)
            local pager = HorizontalGroup:new{
                align = "center",
                makeActionBtn("‹", pg_btn_w, Screen:scaleBySize(36), false, cur_page <= 1, function()
                    cur_page = cur_page - 1
                    dlg:rebuild()
                end),
                HorizontalSpan:new{ width = Screen:scaleBySize(8) },
                CenterContainer:new{
                    dimen = Geom:new{ w = pg_lbl_w, h = Screen:scaleBySize(36) },
                    TextWidget:new{
                        text    = tostring(cur_page) .. " / " .. tostring(total_pages),
                        face    = small_face,
                        fgcolor = muted_c,
                        bold    = true,
                    },
                },
                HorizontalSpan:new{ width = Screen:scaleBySize(8) },
                makeActionBtn("›", pg_btn_w, Screen:scaleBySize(36), false, cur_page >= total_pages, function()
                    cur_page = cur_page + 1
                    dlg:rebuild()
                end),
            }
            table.insert(vg, pager)
        end

        -- Footer (Cancel / Save)
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(10) })
        table.insert(vg, LineWidget:new{ background = div_c, dimen = Geom:new{ w = inner_w, h = 1 } })
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(10) })

        local act_gap = Screen:scaleBySize(10)
        local act_w = math.floor((inner_w - act_gap) / 2)
        local footer = HorizontalGroup:new{
            align = "center",
            makeActionBtn(_("Cancel"), act_w, foot_h, false, false, function()
                UIManager:close(dlg)
            end),
            HorizontalSpan:new{ width = act_gap },
            makeActionBtn("✓ " .. _("Save"), act_w, foot_h, true, false, function()
                local keys = {}
                for i, it in ipairs(items) do
                    keys[i] = it.key
                end
                UIManager:close(dlg)
                if opts.on_save then opts.on_save(keys) end
            end),
        }
        table.insert(vg, footer)

        local frame = FrameContainer:new{
            width      = dlg_w,
            radius     = win_rad,
            bordersize = brd_sz,
            color      = brd_c,
            background = win_bg,
            padding    = pad,
            vg,
        }
        self._frame = frame
        self[1] = CenterContainer:new{
            dimen = Geom:new{ w = sw, h = sh },
            frame,
        }
        UIManager:setDirty(self, "ui")
    end

    dlg = OrderDialog:new{
        dimen = Geom:new{ w = sw, h = sh },
    }
    dlg.ges_events = {
        TapClose = {
            GestureRange:new{ ges = "tap", range = Geom:new{ x = 0, y = 0, w = sw, h = sh } },
        },
    }
    function dlg:onTapClose(_arg, ges)
        if self._frame and self._frame.dimen and ges and ges.pos then
            if not ges.pos:intersectWith(self._frame.dimen) then
                UIManager:close(self)
                return true
            end
        end
        return false
    end

    dlg:rebuild()
    UIManager:show(dlg)
    return dlg
end

return showOrderDialog
