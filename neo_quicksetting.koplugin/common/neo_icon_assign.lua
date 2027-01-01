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
local RightContainer  = require("ui/widget/container/rightcontainer")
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
Modern, KOStyle-themed modal dialog for assigning an icon to a button.
opts = {
    plugin_root    = string,
    icon_name      = string,
    icon_file      = string or nil,
    items          = array of {
        id             = string,
        label          = string,
        category       = "custom" | "favorite" | "builtin",
        category_label = string,
        cur_icon       = string or nil,
        cur_icon_file  = string or nil,
        on_assign      = function(),
    },
}
]]
local function showIconAssignDialog(opts)
    local items = opts and opts.items or {}
    if #items == 0 then return nil end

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
    local tab_h    = Screen:scaleBySize(36)
    local per_page = math.max(4, math.min(7, math.floor((sh * 0.72 - Screen:scaleBySize(200)) / (row_h + 1))))

    local title_face = NeoTheme and NeoTheme.getFace(20) or Font:getFace("smallinfofont", 20)
    local sub_face   = NeoTheme and NeoTheme.getFace(14) or Font:getFace("x_smallinfofont", 14)
    local row_face   = NeoTheme and NeoTheme.getFace(18) or Font:getFace("smallinfofont", 18)
    local tab_face   = NeoTheme and NeoTheme.getFace(15) or Font:getFace("smallinfofont", 15)

    local cats = {
        { id = "all",      label = _("All") },
        { id = "custom",   label = _("Custom") },
        { id = "favorite", label = _("Favorite") },
        { id = "builtin",  label = _("Built-in") },
    }

    local state = {
        cat  = "all",
        page = 1,
    }

    local AssignDlg = InputContainer:extend{
        modal = false,
    }

    local dlg
    local function closeDlg()
        if dlg then
            UIManager:close(dlg)
            UIManager:setDirty("all", "ui")
        end
    end

    local function getFilteredItems()
        if state.cat == "all" then return items end
        local out = {}
        for _i, it in ipairs(items) do
            if it.category == state.cat then
                table.insert(out, it)
            end
        end
        return out
    end

    local function makeTapBox(w, h, widget, on_tap, radius, border_sz, border_color, bg_color)
        local Box = InputContainer:extend{}
        function Box:init()
            self.dimen = Geom:new{ w = w, h = h }
            self.ges_events = {
                TapBox = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } },
            }
            self[1] = FrameContainer:new{
                width      = w,
                height     = h,
                radius     = radius or 0,
                bordersize = border_sz or 0,
                color      = border_color or div_c,
                background = bg_color or win_bg,
                padding    = 0,
                CenterContainer:new{
                    dimen = Geom:new{ w = math.max(1, w - (border_sz or 0) * 2), h = math.max(1, h - (border_sz or 0) * 2) },
                    widget,
                },
            }
        end
        function Box:onTapBox()
            if on_tap then on_tap() end
            return true
        end
        return Box:new{}
    end

    local function buildContent()
        local vg = VerticalGroup:new{ align = "center" }

        -- 1. Header card with selected icon preview + title + close button
        local prev_sz = Screen:scaleBySize(38)
        local prev_ico = IconWidget:new{
            file   = opts.icon_file or nil,
            icon   = (not opts.icon_file) and (opts.icon_name or "button") or nil,
            width  = prev_sz,
            height = prev_sz,
            alpha  = true,
        }
        local prev_box = FrameContainer:new{
            width      = Screen:scaleBySize(48),
            height     = Screen:scaleBySize(48),
            radius     = btn_rad,
            bordersize = 1,
            color      = div_c,
            background = win_bg,
            padding    = 0,
            CenterContainer:new{
                dimen = Geom:new{ w = Screen:scaleBySize(46), h = Screen:scaleBySize(46) },
                prev_ico,
            },
        }

        local close_sz = Screen:scaleBySize(36)
        local close_btn = makeTapBox(
            close_sz, close_sz,
            IconWidget:new{ icon = "close", width = Screen:scaleBySize(20), height = Screen:scaleBySize(20), alpha = true },
            closeDlg,
            math.floor(close_sz / 2), 1, div_c, win_bg
        )

        local short_name = (opts.icon_name or ""):match("([^/]+)$") or (opts.icon_name or "")
        local text_col_w = inner_w - Screen:scaleBySize(24) - Screen:scaleBySize(48) - close_sz - Screen:scaleBySize(20)
        local title_vg = VerticalGroup:new{
            align = "left",
            TextWidget:new{
                text      = _("Assign Icon To:"),
                face      = title_face,
                fgcolor   = txt_c,
                bold      = true,
                max_width = text_col_w,
            },
            TextWidget:new{
                text      = short_name,
                face      = sub_face,
                fgcolor   = muted_c,
                max_width = text_col_w,
            },
        }

        local header_hg = HorizontalGroup:new{
            align = "center",
            prev_box,
            HorizontalSpan:new{ width = Screen:scaleBySize(10) },
            LeftContainer:new{
                dimen = Geom:new{ w = text_col_w, h = Screen:scaleBySize(48) },
                title_vg,
            },
            HorizontalSpan:new{ width = Screen:scaleBySize(10) },
            close_btn,
        }

        local header_frame = FrameContainer:new{
            width          = inner_w,
            bordersize     = 1,
            color          = div_c,
            radius         = btn_rad,
            background     = card_bg,
            padding_top    = Screen:scaleBySize(10),
            padding_bottom = Screen:scaleBySize(10),
            padding_left   = Screen:scaleBySize(10),
            padding_right  = Screen:scaleBySize(10),
            header_hg,
        }
        table.insert(vg, header_frame)
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(10) })

        -- 2. Category filter pills
        local cat_gap = Screen:scaleBySize(6)
        local cat_w = math.floor((inner_w - cat_gap * (#cats - 1)) / #cats)
        local cat_row = HorizontalGroup:new{ align = "center" }
        for i, c in ipairs(cats) do
            local is_active = (state.cat == c.id)
            local c_tw = TextWidget:new{
                text      = c.label,
                face      = tab_face,
                fgcolor   = is_active and acc_txt or txt_c,
                bold      = is_active,
                max_width = cat_w - Screen:scaleBySize(8),
            }
            local pill = makeTapBox(
                cat_w, tab_h, c_tw,
                function()
                    if state.cat ~= c.id then
                        state.cat = c.id
                        state.page = 1
                        if dlg and dlg.rebuild then dlg:rebuild() end
                    end
                end,
                math.floor(tab_h / 2),
                1,
                is_active and accent_c or div_c,
                is_active and accent_c or card_bg
            )
            table.insert(cat_row, pill)
            if i < #cats then
                table.insert(cat_row, HorizontalSpan:new{ width = cat_gap })
            end
        end
        table.insert(vg, cat_row)
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(10) })

        -- 3. Filtered button list
        local filtered = getFilteredItems()
        local total_pages = math.max(1, math.ceil(#filtered / per_page))
        if state.page > total_pages then state.page = total_pages end
        if state.page < 1 then state.page = 1 end

        local start_i = (state.page - 1) * per_page + 1
        local end_i   = math.min(#filtered, start_i + per_page - 1)
        local cur_ico_sz = Screen:scaleBySize(26)
        local badge_w_max = Screen:scaleBySize(84)

        if #filtered == 0 then
            table.insert(vg, CenterContainer:new{
                dimen = Geom:new{ w = inner_w, h = row_h * 2 },
                TextWidget:new{
                    text    = _("No buttons available."),
                    face    = row_face,
                    fgcolor = muted_c,
                },
            })
        else
            for idx = start_i, end_i do
                local it = filtered[idx]
                local cur_ico = IconWidget:new{
                    file   = it.cur_icon_file or nil,
                    icon   = (not it.cur_icon_file) and (it.cur_icon or "button") or nil,
                    width  = cur_ico_sz,
                    height = cur_ico_sz,
                    alpha  = true,
                }
                local badge_tw = TextWidget:new{
                    text    = it.category_label or "",
                    face    = sub_face,
                    fgcolor = muted_c,
                }
                local b_pad = Screen:scaleBySize(8)
                local b_w = math.min(badge_w_max, badge_tw:getSize().w + b_pad * 2)
                local b_h = badge_tw:getSize().h + Screen:scaleBySize(6)
                local badge = FrameContainer:new{
                    width      = b_w,
                    height     = b_h,
                    radius     = math.floor(b_h / 2),
                    bordersize = 1,
                    color      = div_c,
                    background = card_bg,
                    padding    = 0,
                    CenterContainer:new{
                        dimen = Geom:new{ w = b_w - 2, h = b_h - 2 },
                        badge_tw,
                    },
                }
                local chev_tw = TextWidget:new{ text = "›", face = title_face, fgcolor = muted_c }
                local right_w = b_w + chev_tw:getSize().w + Screen:scaleBySize(14)
                local left_ico_w = cur_ico_sz + Screen:scaleBySize(12)
                local lbl_w = math.max(Screen:scaleBySize(60), inner_w - left_ico_w - right_w - Screen:scaleBySize(12))

                local row_hg = HorizontalGroup:new{
                    align = "center",
                    CenterContainer:new{
                        dimen = Geom:new{ w = left_ico_w, h = row_h },
                        cur_ico,
                    },
                    LeftContainer:new{
                        dimen = Geom:new{ w = lbl_w, h = row_h },
                        TextWidget:new{
                            text      = it.label or it.id or "",
                            face      = row_face,
                            fgcolor   = txt_c,
                            max_width = lbl_w - Screen:scaleBySize(6),
                        },
                    },
                    RightContainer:new{
                        dimen = Geom:new{ w = right_w, h = row_h },
                        HorizontalGroup:new{
                            align = "center",
                            badge,
                            HorizontalSpan:new{ width = Screen:scaleBySize(8) },
                            chev_tw,
                        },
                    },
                }

                local RowBtn = InputContainer:extend{}
                function RowBtn:init()
                    self.dimen = Geom:new{ w = inner_w, h = row_h }
                    self.ges_events = {
                        TapRow = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } },
                    }
                    self[1] = FrameContainer:new{
                        width         = inner_w,
                        height        = row_h,
                        bordersize    = 0,
                        padding       = 0,
                        padding_left  = Screen:scaleBySize(4),
                        padding_right = Screen:scaleBySize(4),
                        background    = win_bg,
                        row_hg,
                    }
                end
                function RowBtn:onTapRow()
                    closeDlg()
                    if it.on_assign then it.on_assign() end
                    return true
                end

                table.insert(vg, RowBtn:new{})
                if idx < end_i then
                    table.insert(vg, LineWidget:new{
                        background = div_c,
                        dimen = Geom:new{ w = inner_w, h = 1 },
                    })
                end
            end
        end

        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(12) })

        -- 4. Footer: pagination + Cancel
        local nav_btn_w = Screen:scaleBySize(46)
        local cancel_w  = math.max(Screen:scaleBySize(100), math.floor(inner_w * 0.32))
        local page_info_w = inner_w - nav_btn_w * 2 - cancel_w - Screen:scaleBySize(18)

        local prev_btn = makeTapBox(
            nav_btn_w, foot_h,
            TextWidget:new{
                text    = "‹",
                face    = title_face,
                fgcolor = (state.page > 1) and txt_c or muted_c,
            },
            function()
                if state.page > 1 then
                    state.page = state.page - 1
                    if dlg and dlg.rebuild then dlg:rebuild() end
                end
            end,
            btn_rad, 1, div_c, card_bg
        )

        local next_btn = makeTapBox(
            nav_btn_w, foot_h,
            TextWidget:new{
                text    = "›",
                face    = title_face,
                fgcolor = (state.page < total_pages) and txt_c or muted_c,
            },
            function()
                if state.page < total_pages then
                    state.page = state.page + 1
                    if dlg and dlg.rebuild then dlg:rebuild() end
                end
            end,
            btn_rad, 1, div_c, card_bg
        )

        local page_lbl = CenterContainer:new{
            dimen = Geom:new{ w = math.max(Screen:scaleBySize(48), page_info_w), h = foot_h },
            TextWidget:new{
                text    = tostring(state.page) .. " / " .. tostring(total_pages),
                face    = tab_face,
                fgcolor = txt_c,
                bold    = true,
            },
        }

        local cancel_btn = makeTapBox(
            cancel_w, foot_h,
            TextWidget:new{
                text    = _("Cancel"),
                face    = row_face,
                fgcolor = txt_c,
            },
            closeDlg,
            btn_rad, 1, div_c, win_bg
        )

        table.insert(vg, HorizontalGroup:new{
            align = "center",
            prev_btn,
            HorizontalSpan:new{ width = Screen:scaleBySize(4) },
            page_lbl,
            HorizontalSpan:new{ width = Screen:scaleBySize(4) },
            next_btn,
            HorizontalSpan:new{ width = Screen:scaleBySize(10) },
            cancel_btn,
        })

        return FrameContainer:new{
            width      = dlg_w,
            background = win_bg,
            color      = brd_c,
            bordersize = brd_sz,
            radius     = win_rad,
            padding    = pad,
            vg,
        }
    end

    function AssignDlg:init()
        self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
        self.ges_events = {
            TapOutside = {
                GestureRange:new{ ges = "tap", range = self.dimen },
            },
        }
        if Device:hasKeys() then
            self.key_events = {
                Close = { { Device.input.group.Back } },
            }
        end
        self._frame = buildContent()
        self[1] = CenterContainer:new{
            dimen = self.dimen,
            self._frame,
        }
    end

    function AssignDlg:rebuild()
        self._frame = buildContent()
        self[1] = CenterContainer:new{
            dimen = self.dimen,
            self._frame,
        }
        UIManager:setDirty("all", "ui")
    end

    function AssignDlg:onClose()
        closeDlg()
        return true
    end

    function AssignDlg:onTapOutside(_, ges)
        if ges and ges.pos and self._frame and self._frame.dimen then
            if not ges.pos:intersectWith(self._frame.dimen) then
                return self:onClose()
            end
        end
        return false
    end

    dlg = AssignDlg:new{}
    UIManager:show(dlg, "ui")
    return dlg
end

return showIconAssignDialog
