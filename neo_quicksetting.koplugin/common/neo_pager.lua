
local Blitbuffer = require("ffi/blitbuffer")
local Font       = require("ui/font")
local IconWidget = require("ui/widget/iconwidget")
local RenderText = require("ui/rendertext")
local Screen     = require("device").screen
local library_font = require("common/library_font")
local ok_nt, NeoTheme = pcall(require, "common/neo_theme")
if not ok_nt then NeoTheme = nil end

local M = {}

local _plugin = nil

function M.setPlugin(p)
    _plugin = p
end

M.BAR_H       = Screen:scaleBySize(5)
M.DOT_DIAM    = Screen:scaleBySize(10)
M.DOT_GAP     = Screen:scaleBySize(12)
M.BAR_PAD     = Screen:scaleBySize(5)
M.CHEV_W      = Screen:scaleBySize(60)
M.PN_ICON_SZ  = Screen:scaleBySize(36)
M.FOOTER_H    = math.max(M.BAR_H, M.DOT_DIAM) + M.BAR_PAD * 2
M.PN_FOOTER_H = math.max(M.FOOTER_H, M.PN_ICON_SZ + Screen:scaleBySize(6))

local TRACK_COLOR = Blitbuffer.COLOR_LIGHT_GRAY
local THUMB_COLOR = Blitbuffer.COLOR_BLACK
local DOT_INACT   = Blitbuffer.COLOR_DARK_GRAY

local _pn_face, _pn_face_key
local _icon_l, _icon_r  -- lazy: only created when page_number style is first painted

local function get_pn_face()
    local base = Font.sizemap and Font.sizemap["xx_smallinfofont"] or 18
    local key = library_font.getFontName() .. ":" .. tostring(base)
    if _pn_face_key ~= key or not _pn_face then
        _pn_face = library_font.getFace(base)
        _pn_face_key = key
    end
    return _pn_face
end

local function get_pn_icons()
    if not _icon_l then
        _icon_l = IconWidget:new{ icon = "chevron.left",  width = M.PN_ICON_SZ, height = M.PN_ICON_SZ }
        _icon_r = IconWidget:new{ icon = "chevron.right", width = M.PN_ICON_SZ, height = M.PN_ICON_SZ }
    end
    return _icon_l, _icon_r
end

local function get_plugin()
    return _plugin or rawget(_G, "__NEO_UI_PLUGIN")
end


function M.getStyle()
    local p = get_plugin()
    if p and type(p.config) == "table" and type(p.config.neo_scroll_bar) == "table" then
        local s = p.config.neo_scroll_bar.style
        if s == "dots" or s == "bar" or s == "page_number" then return s end
    end
    return "bar"
end

function M.getPageFormat()
    local p = get_plugin()
    if p and type(p.config) == "table" and type(p.config.neo_scroll_bar) == "table" then
        return p.config.neo_scroll_bar.page_number_format or "current"
    end
    return "current"
end

function M.getHoldSkip()
    local p = get_plugin()
    if p and type(p.config) == "table" and type(p.config.neo_scroll_bar) == "table" then
        return p.config.neo_scroll_bar.hold_skip or "10"
    end
    return "10"
end

function M.paintPill(bb, px, py, pw, ph, color)
    if pw <= 0 or ph <= 0 then return end
    local r = math.min(pw, ph) / 2.0
    for row = 0, ph - 1 do
        local dy    = (row + 0.5) - (ph * 0.5)
        local inset = 0
        if math.abs(dy) < r then
            inset = math.ceil(r - math.sqrt(r * r - dy * dy))
        end
        local rw = pw - 2 * inset
        if rw > 0 then bb:paintRect(px + inset, py + row, rw, 1, color) end
    end
end

function M.paint(bb, x, y, w, h, cur_page, total_pages)
    if total_pages <= 1 then return end
    local style = M.getStyle()
    local th = NeoTheme and NeoTheme.get() or nil
    local track_c = (th and th.subtle_border) or TRACK_COLOR
    local thumb_c = (th and th.accent_color)  or THUMB_COLOR
    local dot_in  = (th and th.text_muted)    or DOT_INACT
    local txt_c   = (th and th.text_color)    or THUMB_COLOR

    if style == "dots" and total_pages <= 75 then
        local diam = M.DOT_DIAM
        local step = diam + M.DOT_GAP
        if step * total_pages - M.DOT_GAP > w then
            step = math.max(2, math.floor(w / total_pages))
            diam = math.max(1, step - 1)
        end
        local dots_w  = step * (total_pages - 1) + diam
        local start_x = x + math.floor((w - dots_w) / 2)
        local dot_y   = y + math.floor((h - diam) / 2)
        for i = 1, total_pages do
            local color = (i == cur_page) and thumb_c or dot_in
            M.paintPill(bb, start_x + (i - 1) * step, dot_y, diam, diam, color)
        end

    elseif style == "page_number" then
        local pn_face  = get_pn_face()
        local fmt      = M.getPageFormat()
        local text_str = fmt == "total"
            and (tostring(cur_page) .. " / " .. tostring(total_pages))
            or  tostring(cur_page)
        local text_w   = RenderText:sizeUtf8Text(0, 9999, pn_face, text_str, true, false).x
        local face_h   = pn_face.bb_size or pn_face.size or Screen:scaleBySize(10)
        local base_y   = y + math.floor(h / 2 + face_h * 0.25)
        local inner_w  = w - M.CHEV_W * 2
        local text_x   = x + M.CHEV_W + math.floor((inner_w - text_w) / 2)
        RenderText:renderUtf8Text(bb, text_x, base_y, pn_face, text_str, false, false, txt_c)
        local icon_y = y + math.floor((h - M.PN_ICON_SZ) / 2)
        local il, ir = get_pn_icons()
        il:paintTo(bb, x + math.floor((M.CHEV_W - M.PN_ICON_SZ) / 2), icon_y)
        ir:paintTo(bb, x + w - M.CHEV_W + math.floor((M.CHEV_W - M.PN_ICON_SZ) / 2), icon_y)

    else -- "bar" (default)
        M.paintPill(bb, x, y + M.BAR_PAD, w, M.BAR_H, track_c)
        local thumb_w = math.max(M.BAR_H * 2, math.floor(w / total_pages))
        thumb_w       = math.min(thumb_w, w)
        local travel  = w - thumb_w
        local pct     = (cur_page - 1) / math.max(1, total_pages - 1)
        local thumb_x = x + math.floor(pct * travel)
        M.paintPill(bb, thumb_x, y + M.BAR_PAD, thumb_w, M.BAR_H, thumb_c)
    end
end

return M
