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

local ok_tg, NeoToggle = pcall(require, "common/neo_toggle")
if not ok_tg then NeoToggle = nil end

--[[
Standalone, KOStyle-themed modal editor dialog for Custom Buttons & Favorite Groups.
-- Bottom bar: Left = Cancel (cancel icon), Right = Apply (apply icon).
opts = {
    plugin_root = string,
    title       = string,
    rows_func   = function(refresh_fn, close_fn) -> array of {
        text         = string or nil,
        text_func    = function() -> string,
        sub_text     = string or nil,
        icon_path    = string or nil,
        checked_func = function() -> bool (renders iOS toggle),
        on_tap       = function(refresh_fn, close_fn),
        danger       = bool,
    },
    on_apply    = function(),
    on_cancel   = function(),
}
]]
local function showStandaloneEditor(opts)
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local th = NeoTheme and NeoTheme.get() or nil
    local win_bg   = (th and th.window_bg)     or Blitbuffer.COLOR_WHITE
    local card_bg  = (th and th.card_bg)       or Blitbuffer.COLOR_GRAY_E
    local accent_c = (th and th.accent_color)  or Blitbuffer.COLOR_BLACK
    local brd_c    = (th and th.border_color)  or Blitbuffer.COLOR_BLACK
    local div_c    = (th and th.subtle_border) or Blitbuffer.COLOR_LIGHT_GRAY
    local txt_c    = (th and th.text_color)    or Blitbuffer.COLOR_BLACK
    local muted_c  = (th and th.text_muted)    or Blitbuffer.COLOR_DARK_GRAY
    local win_rad  = (th and th.window_radius) or Size.radius.window
    local btn_rad  = (th and th.btn_radius)    or Screen:scaleBySize(10)
    local brd_sz   = (th and th.border_size)   or Screen:scaleBySize(2)

    local pad      = Screen:scaleBySize(14)
    local dlg_w    = math.floor(sw * 0.84)
    local inner_w  = dlg_w - pad * 2 - brd_sz * 2
    local row_h    = Screen:scaleBySize(52)
    local foot_h   = Screen:scaleBySize(50)
    local ico_sz   = Screen:scaleBySize(24)

    local title_face = NeoTheme and NeoTheme.getFace(21) or Font:getFace("smallinfofont", 21)
    local row_face   = NeoTheme and NeoTheme.getFace(18) or Font:getFace("smallinfofont", 18)
    local btn_face   = NeoTheme and NeoTheme.getFace(17) or Font:getFace("smallinfofont", 17)

    local apply_ico_path  = opts.plugin_root and (opts.plugin_root .. "/icons/ui_apply.svg") or nil
    local cancel_ico_path = opts.plugin_root and (opts.plugin_root .. "/icons/ui_cancel.svg") or nil

    local EditorDlg = InputContainer:extend{
        modal = false,
    }

    local dlg
    local function closeDlg()
        if dlg then
            UIManager:close(dlg)
            UIManager:setDirty("all", "ui")
        end
    end

    local function buildContent()
        local vg = VerticalGroup:new{ align = "center" }

        -- Header bar
        local header_tw = TextWidget:new{
            text      = opts.title or _("Edit"),
            face      = title_face,
            fgcolor   = txt_c,
            bold      = true,
            max_width = inner_w - Screen:scaleBySize(16),
        }
        local header_frame = FrameContainer:new{
            width      = inner_w,
            bordersize = 0,
            radius     = btn_rad,
            background = card_bg,
            padding_top    = Screen:scaleBySize(10),
            padding_bottom = Screen:scaleBySize(10),
            padding_left   = Screen:scaleBySize(12),
            padding_right  = Screen:scaleBySize(12),
            CenterContainer:new{
                dimen = Geom:new{ w = inner_w - Screen:scaleBySize(24), h = header_tw:getSize().h },
                header_tw,
            },
        }
        table.insert(vg, header_frame)
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(10) })

        -- Interactive option rows
        local rows = opts.rows_func and opts.rows_func(function()
            if dlg and dlg.rebuild then dlg:rebuild() end
        end, closeDlg) or {}

        for idx, r in ipairs(rows) do
            local label_str = (r.text_func and r.text_func()) or r.text or ""
            local right_w = nil
            local right_width = 0

            if r.checked_func and NeoToggle then
                right_w = NeoToggle:new{
                    value_func = function() return r.checked_func() == true end,
                }
                right_width = right_w:getSize().w + Screen:scaleBySize(8)
            elseif r.icon_path then
                right_w = IconWidget:new{
                    file   = r.icon_path,
                    width  = Screen:scaleBySize(30),
                    height = Screen:scaleBySize(30),
                    alpha  = true,
                }
                right_width = Screen:scaleBySize(38)
            else
                right_w = TextWidget:new{
                    text    = "›",
                    face    = title_face,
                    fgcolor = muted_c,
                }
                right_width = right_w:getSize().w + Screen:scaleBySize(8)
            end

            local tw = TextWidget:new{
                text      = label_str,
                face      = row_face,
                fgcolor   = r.danger and muted_c or txt_c,
                max_width = math.max(Screen:scaleBySize(80), inner_w - right_width - Screen:scaleBySize(16)),
            }

            local row_hg = HorizontalGroup:new{
                align = "center",
                LeftContainer:new{
                    dimen = Geom:new{ w = inner_w - right_width - Screen:scaleBySize(8), h = row_h },
                    tw,
                },
                RightContainer:new{
                    dimen = Geom:new{ w = right_width, h = row_h },
                    right_w,
                },
            }

            local RowWidget = InputContainer:extend{}
            function RowWidget:init()
                self.dimen = Geom:new{ w = inner_w, h = row_h }
                self.ges_events = {
                    TapRow = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } },
                }
                self[1] = FrameContainer:new{
                    width      = inner_w,
                    height     = row_h,
                    bordersize = 0,
                    padding    = 0,
                    padding_left  = Screen:scaleBySize(4),
                    padding_right = Screen:scaleBySize(4),
                    background = win_bg,
                    row_hg,
                }
            end
            function RowWidget:onTapRow()
                if r.on_tap then
                    r.on_tap(function()
                        if dlg and dlg.rebuild then dlg:rebuild() end
                    end, closeDlg)
                end
                return true
            end

            table.insert(vg, RowWidget:new{})
            if idx < #rows then
                table.insert(vg, LineWidget:new{
                    background = div_c,
                    dimen = Geom:new{ w = inner_w, h = 1 },
                })
            end
        end

        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(14) })

        -- Bottom Action Bar: Left = Cancel, Right = Apply
        local btn_gap = Screen:scaleBySize(12)
        local half_w  = math.floor((inner_w - btn_gap) / 2)

        local function makeActionBtn(label, ico_path, is_primary, on_click)
            local content = HorizontalGroup:new{ align = "center" }
            if ico_path then
                table.insert(content, IconWidget:new{
                    file   = ico_path,
                    width  = ico_sz,
                    height = ico_sz,
                    alpha  = true,
                })
                table.insert(content, HorizontalSpan:new{ width = Screen:scaleBySize(8) })
            end
            table.insert(content, TextWidget:new{
                text    = label,
                face    = btn_face,
                fgcolor = txt_c,
                bold    = is_primary,
            })

            local Btn = InputContainer:extend{}
            function Btn:init()
                self.dimen = Geom:new{ w = half_w, h = foot_h }
                self.ges_events = {
                    TapBtn = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } },
                }
                self[1] = FrameContainer:new{
                    width      = half_w,
                    height     = foot_h,
                    bordersize = is_primary and Screen:scaleBySize(2) or 1,
                    color      = is_primary and accent_c or div_c,
                    radius     = btn_rad,
                    background = is_primary and card_bg or win_bg,
                    padding    = 0,
                    CenterContainer:new{
                        dimen = Geom:new{ w = half_w - Screen:scaleBySize(4), h = foot_h - Screen:scaleBySize(4) },
                        content,
                    },
                }
            end
            function Btn:onTapBtn()
                if on_click then on_click() end
                return true
            end
            return Btn:new{}
        end

        local cancel_btn = makeActionBtn(_("Cancel"), cancel_ico_path, false, function()
            if opts.on_cancel then opts.on_cancel() end
            closeDlg()
        end)
        local apply_btn = makeActionBtn(_("Apply"), apply_ico_path, true, function()
            if opts.on_apply then opts.on_apply() end
            closeDlg()
        end)

        table.insert(vg, HorizontalGroup:new{
            align = "center",
            cancel_btn,
            HorizontalSpan:new{ width = btn_gap },
            apply_btn,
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

    function EditorDlg:init()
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

    function EditorDlg:rebuild()
        self._frame = buildContent()
        self[1] = CenterContainer:new{
            dimen = self.dimen,
            self._frame,
        }
        -- Only repaint full stack so any sub-dialog open above EditorDlg stays on top
        local stack = UIManager._window_stack
        if stack and #stack > 0 then
            for i = #stack, 1, -1 do
                local w = stack[i] and stack[i].widget
                if w and not w.invisible then
                    if w == self then
                        UIManager:setDirty(self, "ui")
                    else
                        UIManager:setDirty("all", "ui")
                    end
                    return
                end
            end
        end
        UIManager:setDirty("all", "ui")
    end

    function EditorDlg:onClose()
        if opts.on_cancel then opts.on_cancel() end
        closeDlg()
        return true
    end

    function EditorDlg:onTapOutside(_, ges)
        if ges and ges.pos and self._frame and self._frame.dimen then
            if not ges.pos:intersectWith(self._frame.dimen) then
                return self:onClose()
            end
        end
        return false
    end

    dlg = EditorDlg:new{}
    UIManager:show(dlg, "ui")
    return dlg
end

return showStandaloneEditor
