--[[--
Four Favorite Group presentation modes for Neo Quick Settings:
  1. dock    - Sleek rounded capsule dock at the bottom of the panel
  2. popover - Compact iOS/Android folder bubble (title + clean mini grid)
  3. tabbed  - Tabbed favorites card to switch between multiple groups in 1 tap
  4. modal   - Centered spacious Folder window overlay

LuaJIT / Lua 5.1 compatible.
@module neo_quicksetting.common.neo_favorites_ui
--]]--

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local Font            = require("ui/font")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local GestureRange    = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local InputContainer  = require("ui/widget/container/inputcontainer")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local _               = require("neo_i18n").gettext
local Screen          = Device.screen

local ok_nth, NeoTheme = pcall(require, "common/neo_theme")
if not ok_nth then NeoTheme = nil end

local M = {}

M.STYLES = {
    { id = "dock",    name = "Capsule Dock" },
    { id = "popover", name = "Folder Bubble" },
    { id = "tabbed",  name = "Tabbed Card" },
}

-- Build inline panel widget for dock / popover / tabbed styles
function M.buildInline(style_id, ctx)
    local fav_rows     = ctx.fav_row_groups
    local panel_width  = ctx.panel_width
    local inner_width  = ctx.inner_width
    local th           = ctx.theme or (NeoTheme and NeoTheme.get and NeoTheme.get()) or {}
    local active_fg    = ctx.active_fg
    local all_groups   = ctx.all_groups or {}
    local touch_menu   = ctx.touch_menu
    local refs         = ctx.refs

    if not fav_rows or #fav_rows == 0 then return nil end

    local win_bg  = th.window_bg     or Blitbuffer.COLOR_WHITE
    local card_bg = th.card_bg       or Blitbuffer.COLOR_GRAY_E
    local acc_c   = th.accent_color  or Blitbuffer.COLOR_BLACK
    local brd_c   = th.border_color  or Blitbuffer.COLOR_DARK_GRAY
    local sub_brd = th.subtle_border or Blitbuffer.COLOR_LIGHT_GRAY
    local txt_c   = th.text_color    or Blitbuffer.COLOR_BLACK
    local f_tab   = NeoTheme and NeoTheme.getFace(14) or Font:getFace("smallinfofont", 14)

    -- Mode 1: Capsule Dock (sleek rounded pill bar)
    if style_id == "dock" then
        local vg = VerticalGroup:new{ align = "center" }
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        for _i, r_group in ipairs(fav_rows) do
            table.insert(vg, CenterContainer:new{
                dimen = Geom:new{ w = inner_width - Screen:scaleBySize(16), h = r_group:getSize().h },
                r_group,
            })
            table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        end
        return FrameContainer:new{
            width      = inner_width,
            radius     = Screen:scaleBySize(22),
            bordersize = Screen:scaleBySize(2),
            color      = brd_c,
            background = card_bg,
            padding    = Screen:scaleBySize(4),
            vg,
        }
    end

    -- Mode 2: Folder Bubble (compact header + soft rounded bubble card, sized to fit rows with zero overflow)
    if style_id == "popover" then
        local title_txt = (active_fg and active_fg.label and active_fg.label ~= "")
            and active_fg.label or _("Favorites")
        local max_row_w = 0
        for _i, r_group in ipairs(fav_rows) do
            local rw = r_group:getSize().w
            if rw > max_row_w then max_row_w = rw end
        end
        local pad_h = Screen:scaleBySize(10)
        local bubble_w = math.min(inner_width, math.max(max_row_w + pad_h * 2 + 4, math.floor(inner_width * 0.72)))
        local content_w = math.max(max_row_w, bubble_w - pad_h * 2 - 4)
        local vg = VerticalGroup:new{ align = "center" }
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        table.insert(vg, TextWidget:new{
            text    = title_txt,
            face    = f_tab,
            fgcolor = txt_c,
            bold    = true,
        })
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        for _i, r_group in ipairs(fav_rows) do
            table.insert(vg, CenterContainer:new{
                dimen = Geom:new{ w = content_w, h = r_group:getSize().h },
                r_group,
            })
            table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        end
        return FrameContainer:new{
            width      = math.max(bubble_w, content_w + pad_h * 2 + 4),
            radius     = Screen:scaleBySize(16),
            bordersize = Screen:scaleBySize(2),
            color      = acc_c,
            background = win_bg,
            padding    = Screen:scaleBySize(4),
            vg,
        }
    end

    -- Mode 3: Tabbed Card (pill tabs at top to switch between favorite groups in 1 tap)
    local vg = VerticalGroup:new{ align = "center" }
    if #all_groups >= 1 then
        local tab_row = HorizontalGroup:new{ align = "center" }
        local tab_gap = Screen:scaleBySize(6)
        local tab_h   = Screen:scaleBySize(30)
        for idx, g in ipairs(all_groups) do
            local gid = g.id
            local is_cur = (active_fg and active_fg.id == gid)
            local lbl = (g.label and g.label ~= "") and g.label or (_("Group") .. " " .. tostring(idx))
            local tw = TextWidget:new{
                text      = lbl,
                face      = f_tab,
                fgcolor   = is_cur and Blitbuffer.COLOR_WHITE or txt_c,
                bold      = is_cur,
                max_width = Screen:scaleBySize(110),
            }
            local pill = FrameContainer:new{
                height         = tab_h,
                radius         = Screen:scaleBySize(14),
                bordersize     = 1,
                color          = is_cur and acc_c or sub_brd,
                background     = is_cur and acc_c or card_bg,
                padding_left   = Screen:scaleBySize(10),
                padding_right  = Screen:scaleBySize(10),
                padding_top    = 0,
                padding_bottom = 0,
                CenterContainer:new{
                    dimen = Geom:new{ w = tw:getSize().w + Screen:scaleBySize(4), h = tab_h - 2 },
                    tw,
                },
            }
            if refs and refs.buttons then
                table.insert(refs.buttons, {
                    widget   = pill,
                    circle   = pill,
                    callback = function()
                        if touch_menu and touch_menu.neo_active_favorite_group ~= gid then
                            touch_menu.neo_active_favorite_group = gid
                            touch_menu:updateItems()
                        end
                    end,
                })
            end
            table.insert(tab_row, pill)
            if idx < #all_groups then
                table.insert(tab_row, HorizontalSpan:new{ width = tab_gap })
            end
        end
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        table.insert(vg, tab_row)
    end
    table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(8) })
    for _i, r_group in ipairs(fav_rows) do
        table.insert(vg, CenterContainer:new{
            dimen = Geom:new{ w = inner_width - Screen:scaleBySize(16), h = r_group:getSize().h },
            r_group,
        })
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(8) })
    end
    return FrameContainer:new{
        width      = inner_width,
        radius     = th.window_radius or Screen:scaleBySize(14),
        bordersize = th.border_size or Screen:scaleBySize(2),
        color      = brd_c,
        background = win_bg,
        padding    = Screen:scaleBySize(6),
        vg,
    }
end

-- Mode 4: Centered Folder Window overlay (opens independently in the center of the screen)
function M.showModal(fg, entries, makeRowGroupFn, touch_menu, btn_size, per_row)
    if not fg or not entries or #entries == 0 then return end
    local th = NeoTheme and NeoTheme.get and NeoTheme.get() or {}
    local win_bg  = th.window_bg    or Blitbuffer.COLOR_WHITE
    local brd_c   = th.border_color or Blitbuffer.COLOR_DARK_GRAY
    local txt_c   = th.text_color   or Blitbuffer.COLOR_BLACK
    local win_rad = th.window_radius or Screen:scaleBySize(16)
    local f_title = NeoTheme and NeoTheme.getFace(19) or Font:getFace("smallinfofont", 19)

    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local dlg_w  = math.min(math.floor(sw * 0.88), Screen:scaleBySize(620))
    local pad    = Screen:scaleBySize(14)
    local cols   = math.max(3, math.min(6, per_row or 4))

    local dlg
    local hit_btns = {}

    local rows_vg = VerticalGroup:new{ align = "center" }
    local cur = {}
    for idx, e in ipairs(entries) do
        table.insert(cur, e)
        if #cur == cols or idx == #entries then
            local row_w = makeRowGroupFn(cur, btn_size, function(widget, def)
                local orig_paint = widget.paintTo
                widget.paintTo = function(self, bb, x, y)
                    self._px = x
                    self._py = y
                    return orig_paint(self, bb, x, y)
                end
                table.insert(hit_btns, { widget = widget, def = def })
            end)
            table.insert(rows_vg, row_w)
            if idx < #entries then
                table.insert(rows_vg, VerticalSpan:new{ width = Screen:scaleBySize(10) })
            end
            cur = {}
        end
    end

    local title_txt = (fg.label and fg.label ~= "") and fg.label or _("Favorites")
    local win_frame = FrameContainer:new{
        width      = dlg_w,
        radius     = win_rad,
        bordersize = Screen:scaleBySize(2),
        color      = brd_c,
        background = win_bg,
        padding    = pad,
        VerticalGroup:new{
            align = "center",
            TextWidget:new{ text = title_txt, face = f_title, fgcolor = txt_c, bold = true },
            VerticalSpan:new{ width = Screen:scaleBySize(12) },
            rows_vg,
        },
    }

    dlg = InputContainer:new{
        dimen = Geom:new{ w = sw, h = sh },
        CenterContainer:new{
            dimen = Geom:new{ w = sw, h = sh },
            win_frame,
        },
    }
    dlg.ges_events = {
        TapFavModal = {
            GestureRange:new{ ges = "tap", range = Geom:new{ x = 0, y = 0, w = sw, h = sh } },
        },
    }
    dlg.onTapFavModal = function(_self, _arg, ges)
        if not ges or not ges.pos then return true end
        local px, py = ges.pos.x, ges.pos.y
        for _i, hb in ipairs(hit_btns) do
            local w = hb.widget
            local sz = w.getSize and w:getSize() or w.dimen
            if w._px and w._py and sz and px >= w._px and px <= w._px + sz.w and py >= w._py and py <= w._py + sz.h then
                UIManager:close(dlg)
                if hb.def and hb.def.callback then
                    hb.def.callback(touch_menu)
                end
                return true
            end
        end
        UIManager:close(dlg)
        return true
    end

    UIManager:show(dlg)
end

return M
