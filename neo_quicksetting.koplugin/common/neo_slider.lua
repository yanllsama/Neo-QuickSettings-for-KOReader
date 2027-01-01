local Blitbuffer = require("ffi/blitbuffer")
local Device     = require("device")
local Geom       = require("ui/geometry")
local Math       = require("optmath")
local UIManager  = require("ui/uimanager")
local Screen     = Device.screen

-- Pre-scaled constants to avoid repeated Screen:scaleBySize calls inside paintTo loops
local S1  = math.max(1, Screen:scaleBySize(1))
local S2  = Screen:scaleBySize(2)
local S3  = Screen:scaleBySize(3)
local S4  = Screen:scaleBySize(4)
local S5  = Screen:scaleBySize(5)
local S6  = Screen:scaleBySize(6)
local S8  = Screen:scaleBySize(8)
local S10 = Screen:scaleBySize(10)
local S12 = Screen:scaleBySize(12)
local S14 = Screen:scaleBySize(14)
local S16 = Screen:scaleBySize(16)
local S20 = Screen:scaleBySize(20)
local S24 = Screen:scaleBySize(24)
local S28 = Screen:scaleBySize(28)

local _pill_insets_cache = {}
local function getPillInsets(ph)
    local cached = _pill_insets_cache[ph]
    if cached then return cached end
    local r = ph * 0.5
    cached = {}
    for row = 0, ph - 1 do
        local dy = (row + 0.5) - r
        if math.abs(dy) < r then
            cached[row] = math.ceil(r - math.sqrt(r * r - dy * dy))
        else
            cached[row] = 0
        end
    end
    _pill_insets_cache[ph] = cached
    return cached
end

local _circle_half_cache = {}
local function getCircleHalfWidths(r)
    local cached = _circle_half_cache[r]
    if cached then return cached end
    cached = {}
    for row = -r, r do
        cached[row] = math.floor(math.sqrt(r * r - row * row) + 0.5)
    end
    _circle_half_cache[r] = cached
    return cached
end

local function paintPill(bb, px, py, pw, ph, color)
    if pw <= 0 or ph <= 0 then return end
    if pw >= ph then
        local insets = getPillInsets(ph)
        for row = 0, ph - 1 do
            local inset = insets[row] or 0
            local rw = pw - 2 * inset
            if rw > 0 then
                bb:paintRect(px + inset, py + row, rw, 1, color)
            end
        end
    else
        local r = pw * 0.5
        for row = 0, ph - 1 do
            local dy = (row + 0.5) - ph * 0.5
            local inset = 0
            if math.abs(dy) < r then
                inset = math.ceil(r - math.sqrt(r * r - dy * dy))
            end
            local rw = pw - 2 * inset
            if rw > 0 then
                bb:paintRect(px + inset, py + row, rw, 1, color)
            end
        end
    end
end

local function paintCircle(bb, cx, cy, r, color)
    if r <= 0 then return end
    local half_widths = getCircleHalfWidths(r)
    for row = -r, r do
        local half = half_widths[row]
        if half and half > 0 then
            bb:paintRect(cx - half, cy + row, half * 2, 1, color)
        end
    end
end

local function rawToScreenXY(tev)
    local x, y = tev.x, tev.y
    if not (x and y) then return nil, nil end
    local rot = Screen.getTouchRotation and Screen:getTouchRotation()
             or (Screen.getRotationMode and Screen:getRotationMode())
             or 0
    if rot == Screen.DEVICE_ROTATED_CLOCKWISE then
        x, y = Screen:getWidth() - y, x
    elseif rot == Screen.DEVICE_ROTATED_UPSIDE_DOWN then
        x, y = Screen:getWidth() - x, Screen:getHeight() - y
    elseif rot == Screen.DEVICE_ROTATED_COUNTER_CLOCKWISE then
        x, y = y, Screen:getHeight() - x
    end
    return x, y
end

local function isTopWindow(widget)
    local stack = UIManager._window_stack
    if not stack or #stack == 0 then return true end
    local parent = widget.show_parent or widget
    for i = #stack, 1, -1 do
        local w = stack[i] and stack[i].widget
        if w and not w.invisible then
            if w == widget or w == parent then
                return true
            end
            if w.modal ~= false then
                return false
            end
        end
    end
    return false
end


local NeoSlider = {}
NeoSlider.__index = NeoSlider

function NeoSlider:new(o)
    local obj = setmetatable(o or {}, self)
    obj.style         = obj.style         or "neo"
    obj.track_height  = obj.track_height  or S1
    obj.fill_height   = obj.fill_height   or S6
    obj.knob_radius   = obj.knob_radius   or Screen:scaleBySize(16.5)
    obj.fill_color    = obj.fill_color    or Blitbuffer.COLOR_BLACK
    obj.track_color   = obj.track_color   or obj.fill_color
    obj.knob_color    = obj.knob_color    or Blitbuffer.COLOR_BLACK
    obj.knob_bg_color = obj.knob_bg_color or Blitbuffer.COLOR_WHITE
    local knob_d      = obj.knob_radius * 2
    obj.height        = knob_d + S6
    obj.dimen         = Geom:new{ w = obj.width or 0, h = obj.height }
    obj._hit_pad_x    = S2
    obj._hit_pad_y    = S8
    obj._value        = math.max(obj.value_min,
                        math.min(obj.value_max,
                        Math.round(obj.value or obj.value_min)))
    obj._painted_value = obj._value
    obj._dirty_min_val = obj._value
    obj._dirty_max_val = obj._value
    return obj
end


function NeoSlider:_trackBounds()
    local r = self.knob_radius
    return r, (self.width or 0) - r
end

function NeoSlider:_valueToX(v)
    local x0, x1 = self:_trackBounds()
    local range  = self.value_max - self.value_min
    if range == 0 then return x0 end
    return x0 + (v - self.value_min) / range * (x1 - x0)
end

function NeoSlider:_xToValue(local_x)
    local x0, x1 = self:_trackBounds()
    local frac   = (local_x - x0) / math.max(1, x1 - x0)
    if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
    return math.max(self.value_min,
           math.min(self.value_max,
           Math.round(self.value_min + frac * (self.value_max - self.value_min))))
end


function NeoSlider:getValue()
    return self._value
end

function NeoSlider:_recordDirtyValue(v)
    if not self._dirty_min_val or v < self._dirty_min_val then
        self._dirty_min_val = v
    end
    if not self._dirty_max_val or v > self._dirty_max_val then
        self._dirty_max_val = v
    end
end

function NeoSlider:setValue(v)
    local clamped = math.max(self.value_min,
                    math.min(self.value_max, Math.round(v)))
    self:_recordDirtyValue(self._value)
    self:_recordDirtyValue(clamped)
    self._value = clamped
end

function NeoSlider:applyPosition(abs_x, force_cb)
    self._prev_knob_abs_x = self:_knobAbsX()
    local local_x = abs_x - (self.dimen and self.dimen.x or 0)
    local new_val = self:_xToValue(local_x)
    if new_val ~= self._value then
        self:_recordDirtyValue(self._value)
        self:_recordDirtyValue(new_val)
        self._value = new_val
        if self.on_change then self.on_change(new_val) end
    elseif force_cb and self.on_change then
        self.on_change(self._value)
    end
end

-- Returns the tight horizontal dirty region covering all value changes since last flush
function NeoSlider:consumeDirtyDimen()
    if not self.dimen or not self.dimen.x or not self.dimen.w or self.dimen.w <= 0 then
        return self.dimen
    end
    local sx = self.dimen.x
    local sw = self.dimen.w
    local range = self.value_max - self.value_min
    if range <= 0 then return self.dimen end

    local v_min = math.min(
        self._dirty_min_val or self._value,
        self._painted_value or self._value,
        self._value
    )
    local v_max = math.max(
        self._dirty_max_val or self._value,
        self._painted_value or self._value,
        self._value
    )
    self._dirty_min_val = self._value
    self._dirty_max_val = self._value

    local f0 = math.max(0, math.min(1, (v_min - self.value_min) / range))
    local f1 = math.max(0, math.min(1, (v_max - self.value_min) / range))
    local pad = math.ceil(self.knob_radius * 1.25) + S24
    local x0 = math.max(sx, sx + math.floor(f0 * sw) - pad)
    local x1 = math.min(sx + sw, sx + math.ceil(f1 * sw) + pad)
    if x1 <= x0 then
        return self.dimen
    end
    return Geom:new{
        x = x0,
        y = self.dimen.y,
        w = x1 - x0,
        h = self.dimen.h,
    }
end

function NeoSlider:dirtyDimen()
    return self:consumeDirtyDimen()
end

function NeoSlider:hitTest(pos, pad_x, pad_y)
    local d = self.dimen
    if not d or not d.x or not d.y or not pos then return false end
    local px = pad_x or self._hit_pad_x or 0
    local py = pad_y or self._hit_pad_y or 0
    return pos.x >= d.x - px and pos.x <= d.x + d.w + px
       and pos.y >= d.y - py and pos.y <= d.y + d.h + py
end

function NeoSlider:getSize()
    return self.dimen
end


function NeoSlider:paintTo(bb, x, y)
    self.dimen.x = x
    self.dimen.y = y
    self._painted_value = self._value

    local w = self.width or 0
    local h = self.height

    if self.style == "progress_bar" or self.style == "notched" or self.style == "square_notched" then
        bb:paintRect(x, y, w, h, self.knob_bg_color)
        local r = math.max(0, math.floor(h / 2))
        local border_sz = S1
        local range = self.value_max - self.value_min

        if self.style == "notched" or self.style == "square_notched" then
            local is_square = (self.style == "square_notched")
            local segments = 25
            if range > 0 and range <= 35 then segments = range end
            local gap = is_square and 0 or S3
            local block_w = math.floor((w - gap * (segments - 1)) / segments)
            local block_r = is_square and 0 or math.max(0, math.min(r, math.floor(block_w / 2)))
            local perc = range > 0 and (self._value - self.value_min) / range or 0
            local active_segments = math.floor(perc * segments + 0.5)
            local iy = math.floor(y)
            local step_x = block_w + gap

            for i = 1, segments do
                local bx = math.floor(x + (i - 1) * step_x)
                local color = (i <= active_segments) and self.fill_color or self.knob_bg_color
                if is_square then
                    bb:paintRect(bx, iy, block_w, h, color)
                    bb:paintBorder(bx, iy, block_w, h, border_sz, Blitbuffer.COLOR_DARK_GRAY, 0)
                else
                    bb:paintRoundedRect(bx, iy, block_w, h, color, block_r)
                    bb:paintBorder(bx, iy, block_w, h, border_sz, Blitbuffer.COLOR_DARK_GRAY, block_r)
                end
            end
            return
        end

        bb:paintRoundedRect(x, y, w, h, self.knob_bg_color, r)
        bb:paintBorder(x, y, w, h, border_sz, Blitbuffer.COLOR_DARK_GRAY, r)

        local m_h = S2
        local m_v = S2
        local fill_x = x + m_h + border_sz
        local fill_y = y + m_v + border_sz
        local fill_width = w - 2 * (m_h + border_sz)
        local fill_height = h - 2 * (m_v + border_sz)

        if fill_width > 0 and fill_height > 0 then
            local perc = range > 0 and (self._value - self.value_min) / range or 0
            local inner_w = math.ceil(fill_width * perc)
            if inner_w > 0 then
                local ix = math.floor(fill_x)
                local iy = math.floor(fill_y)
                if inner_w >= fill_height then
                    local fill_r = math.max(0, math.floor(fill_height / 2))
                    bb:paintRoundedRect(ix, iy, inner_w, fill_height, self.fill_color, fill_r)
                else
                    local insets = getPillInsets(fill_height)
                    for row = 0, fill_height - 1 do
                        local inset = insets[row] or 0
                        local rw = inner_w - inset
                        if rw > 0 then
                            bb:paintRect(ix + inset, iy + row, rw, 1, self.fill_color)
                        end
                    end
                end
            end
        end
        return
    end

    local th = self.track_height
    local r  = math.floor(self.knob_radius + 0.5)
    local track_cy = math.floor(y + h / 2)
    local track_y  = track_cy - math.floor(th / 2)
    local fh     = self.fill_height
    local fill_y = track_cy - math.floor(fh / 2)
    local knob_x = math.floor(x + self:_valueToX(self._value))
    local range  = self.value_max - self.value_min
    local frac   = range > 0 and (self._value - self.value_min) / range or 0
    local fill_w = Math.round(frac * w)

    if self.style == "outline" then
        bb:paintRect(x, y, w, h, self.knob_bg_color)
        local border_sz = S2
        local track_h = S8
        local track_r = math.floor(track_h / 2)
        local ty = track_cy - track_r
        bb:paintBorder(x, ty, w, track_h, border_sz, self.track_color, track_r)
        if fill_w > 0 then
            if fill_w >= track_h then
                bb:paintRoundedRect(x, ty, fill_w, track_h, self.fill_color, track_r)
            else
                local insets = getPillInsets(track_h)
                for row = 0, track_h - 1 do
                    local inset = insets[row] or 0
                    local rw = fill_w - inset
                    if rw > 0 then
                        bb:paintRect(x + inset, ty + row, rw, 1, self.fill_color)
                    end
                end
            end
        end
        if not self.hide_knob then
            paintCircle(bb, knob_x, track_cy, r, self.track_color)
            paintCircle(bb, knob_x, track_cy, r - border_sz, self.knob_bg_color)
        end
        return
    end

    if self.style == "fader" then
        bb:paintRect(x, y, w, h, self.knob_bg_color)
        paintPill(bb, x, track_y, w, th, self.track_color)
        local fader_fill_w = math.max(0, knob_x - x)
        if frac > 0 and fader_fill_w > 0 then
            paintPill(bb, x, fill_y, fader_fill_w, fh, self.fill_color)
        end
        if not self.hide_knob then
            local fader_w = S8
            local fader_h = r * 2
            local fx = knob_x - math.floor(fader_w / 2)
            local fy = track_cy - r
            bb:paintRoundedRect(fx, fy, fader_w, fader_h, self.knob_color, math.floor(fader_w / 2))
        end
        return
    end

    if self.style == "dots" then
        bb:paintRect(x, y, w, h, self.knob_bg_color)
        local dot_r = S2
        local gap = S12
        local segments = math.max(1, math.floor(w / gap))
        local spacing = w / segments
        for i = 0, segments do
            local dx = math.floor(x + i * spacing)
            paintCircle(bb, dx, track_cy, dot_r, Blitbuffer.COLOR_DARK_GRAY)
        end
        if fill_w > 0 then
            paintPill(bb, x, fill_y, fill_w, fh, self.fill_color)
        end
        if not self.hide_knob then
            paintCircle(bb, knob_x, track_cy, r, self.knob_bg_color)
            paintCircle(bb, knob_x, track_cy, r - S2, self.knob_color)
        end
        return
    end

    if self.style == "pearls" then
        bb:paintRect(x, y, w, h, self.knob_bg_color)
        paintPill(bb, x, track_y, w, th, self.track_color)
        local pearl_r = S5
        local border_sz = S1
        local span = math.max(1, w - pearl_r * 2)
        local segments = math.max(1, math.floor(span / S14))
        local spacing = span / segments
        local active_count = Math.round(frac * segments)
        for i = 0, segments do
            local dx = math.floor(x + pearl_r + i * spacing)
            paintCircle(bb, dx, track_cy, pearl_r, self.track_color)
            if not (frac > 0 and i <= active_count) then
                paintCircle(bb, dx, track_cy, pearl_r - border_sz, self.knob_bg_color)
            end
        end
        return
    end

    if self.style == "cyber" then
        bb:paintRect(x, y, w, h, self.knob_bg_color)
        local dash_w = S2
        local gap = S4
        local step = dash_w + gap
        local segments = math.max(1, math.floor(w / step))
        local ty = track_cy - math.floor(th / 2)
        for i = 0, segments do
            local dx = math.floor(x + i * step)
            bb:paintRect(dx, ty, dash_w, th, Blitbuffer.COLOR_DARK_GRAY)
        end
        if fill_w > 0 then
            local f_segments = math.floor(fill_w / step)
            for i = 0, f_segments do
                local dx = math.floor(x + i * step)
                bb:paintRect(dx, fill_y, dash_w, fh, self.fill_color)
            end
        end
        if not self.hide_knob then
            local kw = r
            local kh = r * 2
            local cx = knob_x - math.floor(kw / 2)
            local cy = track_cy - math.floor(kh / 2)
            bb:paintBorder(cx, cy, kw, kh, S2, self.knob_color, 0)
            bb:paintRect(cx + S2, cy + S2, kw - S4, kh - S4, self.knob_bg_color)
        end
        return
    end

    if self.style == "retro" then
        bb:paintRect(x, y, w, h, self.knob_bg_color)
        local th_retro = S10
        local track_y_retro = track_cy - math.floor(th_retro / 2)

        bb:paintRect(x, track_y_retro, w, th_retro, Blitbuffer.COLOR_DARK_GRAY)
        bb:paintRect(x, track_y_retro + S2, w, th_retro - S4, self.knob_bg_color)

        if fill_w > 0 then
            bb:paintRect(x, track_y_retro + S2, fill_w, th_retro - S4, self.fill_color)
        end

        if not self.hide_knob then
            local kw = S20
            local kh = math.floor(r * 2.2)
            local cx = knob_x - math.floor(kw / 2)
            local cy = track_cy - math.floor(kh / 2)

            bb:paintRect(cx, cy, kw, kh, self.knob_bg_color)
            bb:paintBorder(cx, cy, kw, kh, S2, self.knob_color, 0)

            local grip_gap = S4
            local grip_x = cx + math.floor(kw / 2) - grip_gap
            local grip_y = cy + S5
            local grip_h = kh - S10
            local grip_w = S2

            bb:paintRect(grip_x, grip_y, grip_w, grip_h, self.knob_color)
            bb:paintRect(grip_x + grip_gap, grip_y, grip_w, grip_h, self.knob_color)
            bb:paintRect(grip_x + grip_gap * 2, grip_y, grip_w, grip_h, self.knob_color)
        end
        return
    end

    if self.style == "split_rail" then
        bb:paintRect(x, y, w, h, self.knob_bg_color)
        local rail_gap = S8
        local t1_y = track_cy - math.floor(rail_gap / 2) - th
        local t2_y = track_cy + math.floor(rail_gap / 2)
        paintPill(bb, x, t1_y, w, th, self.track_color)
        paintPill(bb, x, t2_y, w, th, self.track_color)

        if fill_w > 0 then
            local block_y = t1_y + th
            local block_h = t2_y - block_y
            bb:paintRect(x, block_y, fill_w, block_h, self.fill_color)
        end
        if not self.hide_knob then
            paintCircle(bb, knob_x, track_cy, r, self.track_color)
            paintCircle(bb, knob_x, track_cy, r - S2, self.knob_bg_color)
            paintCircle(bb, knob_x, track_cy, S3, self.knob_color)
        end
        return
    end

    if self.style == "stepped_bars" then
        bb:paintRect(x, y, w, h, self.knob_bg_color)
        local gap = S6
        local min_h = S4
        local max_h = h
        local step_w = S4
        local num_bars = math.max(1, math.floor((w - step_w) / gap))
        local active_bars = Math.round(frac * num_bars)
        local bottom_y = track_cy + math.floor(max_h / 2)
        local span_h = max_h - min_h

        for i = 0, num_bars do
            local bx = math.floor(x + i * gap)
            local bar_h = math.floor(min_h + (i / num_bars) * span_h)
            local by = bottom_y - bar_h
            local is_filled = (frac > 0 and i <= active_bars)
            local c = is_filled and self.fill_color or Blitbuffer.COLOR_DARK_GRAY
            bb:paintRect(bx, by, step_w, bar_h, c)
        end
        return
    end

    if self.style == "fluid_pill" then
        bb:paintRect(x, y, w, h, self.knob_bg_color)
        local pill_h = S24
        local pill_r = math.floor(pill_h / 2)
        local py = track_cy - pill_r

        paintPill(bb, x, py, w, pill_h, Blitbuffer.COLOR_WHITE)
        bb:paintBorder(x, py, w, pill_h, S1, Blitbuffer.COLOR_DARK_GRAY, pill_r)
        if fill_w > 0 then
            local fw = math.max(fill_w, pill_h)
            paintPill(bb, x, py, math.min(w, fw), pill_h, self.fill_color)
        end
        return
    end

    if self.style == "battery" then
        bb:paintRect(x, y, w, h, self.knob_bg_color)
        local bw = w - S8
        local bh = S20
        local by = track_cy - math.floor(bh / 2)

        bb:paintBorder(x, by, bw, bh, S2, self.track_color, S2)
        bb:paintRect(x + bw, track_cy - math.floor(S10 / 2), S6, S10, self.track_color)

        if fill_w > 0 then
            local cell_gap = S4
            local cell_w = S8
            local step = cell_w + cell_gap
            local num_cells = math.floor(fill_w / step)
            local max_cx = x + bw - S2
            local cy = by + S3
            local ch = bh - S6
            for i = 0, num_cells do
                local cx = math.floor(x + S4 + i * step)
                if cx + cell_w <= max_cx then
                    bb:paintRect(cx, cy, cell_w, ch, self.fill_color)
                end
            end
        end
        return
    end

    if self.style == "piano" then
        bb:paintRect(x, y, w, h, self.knob_bg_color)
        local key_w = S12
        local key_h = S28
        local black_key_w = S6
        local black_key_h = S16
        local py = track_cy - math.floor(key_h / 2)

        local num_keys = math.max(1, math.floor(w / key_w))
        local active_keys = Math.round(frac * num_keys)
        local total_w = num_keys * key_w

        if active_keys > 0 then
            bb:paintRect(x, py, math.min(total_w, active_keys * key_w), key_h, Blitbuffer.COLOR_DARK_GRAY)
        end
        bb:paintBorder(x, py, total_w, key_h, S1, self.track_color, 0)
        for i = 1, num_keys - 1 do
            bb:paintRect(x + i * key_w, py, S1, key_h, self.track_color)
        end

        local half_bkw = math.floor(black_key_w / 2)
        for i = 0, num_keys - 2 do
            local note = i % 7
            if note ~= 2 and note ~= 6 then
                local bkx = x + (i + 1) * key_w - half_bkw
                bb:paintRect(bkx, py, black_key_w, black_key_h, self.track_color)
            end
        end
        return
    end

    -- Default "neo" style
    bb:paintRect(x, y, w, h, self.knob_bg_color)
    paintPill(bb, x, track_y, w, th, self.track_color)
    if fill_w > 0 then
        paintPill(bb, x, fill_y, fill_w, fh, self.fill_color)
    end
    if not self.hide_knob then
        paintCircle(bb, knob_x, track_cy, r, self.knob_bg_color)
        paintCircle(bb, knob_x, track_cy, r - S2, self.knob_color)
    end
end


function NeoSlider:_knobAbsX()
    return math.floor((self.dimen and self.dimen.x or 0) + self:_valueToX(self._value))
end

function NeoSlider:_isNearKnob(abs_x)
    return math.abs(abs_x - self:_knobAbsX()) <= self.knob_radius * 1.5
end


-- Raw touch handlers (zero GestureDetector deadzone / hold delay)
function NeoSlider:handleRawDown(x, y)
    if not self:hitTest({ x = x, y = y }) then return false end
    self._dragging = true
    self.hide_knob = false
    if self.style == "neo" or self.style == "outline" or self.style == "fader"
            or self.style == "dots" or self.style == "cyber"
            or self.style == "retro" or self.style == "split_rail" then
        if self:_isNearKnob(x) then
            self._grab_offset_x = x - self:_knobAbsX()
        else
            self._grab_offset_x = 0
            self:applyPosition(x, true)
        end
    else
        self._grab_offset_x = 0
        self:applyPosition(x, true)
    end
    return true
end

function NeoSlider:handleRawMove(x, _y)
    if not self._dragging then return false end
    self:applyPosition(x - (self._grab_offset_x or 0))
    return true
end

function NeoSlider:handleRawUp(x, _y, show_parent, dirty_dimen)
    if not self._dragging then return false end
    self._dragging = false
    self.hide_knob = false
    local adj_x = x and (x - (self._grab_offset_x or 0)) or nil
    self._grab_offset_x = nil
    if adj_x then
        self:applyPosition(adj_x, true)
    elseif self.on_change then
        self.on_change(self._value)
    end
    if not self.on_change and show_parent then
        UIManager:setDirty(show_parent, "ui", dirty_dimen)
    end
    return true
end


-- Fallback gesture handlers (for non-MT / emulator input)
function NeoSlider:handleTap(ges)
    if not self:hitTest(ges and ges.pos) then return false end
    self:applyPosition(ges.pos.x, true)
    return true
end

function NeoSlider:handlePan(ges)
    if not ges or not ges.pos then return false end
    if self._dragging then
        self:applyPosition(ges.pos.x)
        return true
    end
    local start_pos = ges.start_pos or ges.pos
    if not (self:hitTest(start_pos) or self:hitTest(ges.pos)) then return false end
    local dir = ges.direction
    if dir == "north" or dir == "south" then
        local rel = ges.relative
        if not rel or math.abs(rel.y or 0) > math.abs(rel.x or 0) * 2 then
            return false
        end
    end
    self._dragging = true
    self.hide_knob = false
    self:applyPosition(ges.pos.x)
    return true
end

function NeoSlider:handlePanRelease(ges, show_parent, dirty_dimen)
    if not self._dragging then return false end
    self._dragging = false
    self.hide_knob = false
    self._grab_offset_x = nil
    if ges and ges.pos then
        self:applyPosition(ges.pos.x, true)
    elseif self.on_change then
        self.on_change(self._value)
    end
    if not self.on_change and show_parent then
        UIManager:setDirty(show_parent, "ui", dirty_dimen)
    end
    return true
end

local function isHorizontalish(dir)
    return dir == "east" or dir == "west"
        or dir == "northeast" or dir == "northwest"
        or dir == "southeast" or dir == "southwest"
end

local function hSign(dir)
    if dir == "east" or dir == "northeast" or dir == "southeast" then
        return 1
    end
    return -1
end

function NeoSlider:handleSwipe(ges, show_parent, dirty_dimen)
    if not ges then return false end
    local was_dragging = self._dragging
    if not was_dragging then
        if not isHorizontalish(ges.direction) then return false end
        if not self:hitTest(ges.pos) then return false end
    end
    self._dragging = false
    self.hide_knob = false
    self._grab_offset_x = nil
    local end_x = (ges.end_pos and ges.end_pos.x)
               or (ges.pos and (ges.pos.x + hSign(ges.direction) * (ges.distance or 0)))
    if end_x then
        self:applyPosition(end_x, true)
    elseif self.on_change then
        self.on_change(self._value)
    end
    if not self.on_change and show_parent then
        UIManager:setDirty(show_parent, "ui", dirty_dimen)
    end
    return true
end

function NeoSlider:handleMultiSwipe(ges, show_parent, dirty_dimen)
    if not self._dragging then return false end
    self._dragging = false
    self.hide_knob = false
    self._grab_offset_x = nil
    local end_x = (ges and ges.end_pos and ges.end_pos.x)
               or (ges and ges.pos and ges.pos.x)
    if end_x then
        self:applyPosition(end_x, true)
    elseif self.on_change then
        self.on_change(self._value)
    end
    if not self.on_change and show_parent then
        UIManager:setDirty(show_parent, "ui", dirty_dimen)
    end
    return true
end

-- Attach raw finger tracking to a host widget (TouchMenu or NeoSliderDialog).
-- Intercepts kernel MT touch frames before GestureDetector when a finger lands directly on a NeoSlider.
function NeoSlider.installRawFinger(host, get_sliders, can_active)
    local gd = Device.input and Device.input.gesture_detector
    if host._neo_raw_installed or not (gd and type(gd.feedEvent) == "function"
            and type(gd.getContact) == "function") then
        return false
    end

    local function onRawFrame(gd_self, tevs)
        local r = host._neo_raw
        if not r then return nil end
        local strip
        for i = 1, #tevs do
            local tev = tevs[i]
            local slot = tev.slot or 0
            local id = tev.id
            local down = id ~= nil and id >= 0
            if r.slot ~= nil and slot == r.slot then
                if down and id == r.id then
                    if tev.x and tev.y and r.slider then
                        local x, y = rawToScreenXY(tev)
                        if x and y and (x ~= r.x or y ~= r.y) then
                            r.x, r.y = x, y
                            r.slider:handleRawMove(x, y)
                        end
                    end
                    strip = strip or {}
                    strip[i] = true
                else
                    local up_x, up_y = r.x, r.y
                    if tev.x and tev.y then
                        local x, y = rawToScreenXY(tev)
                        if x and y then up_x, up_y = x, y end
                    end
                    local sl = r.slider
                    r.slot, r.id, r.slider = nil, nil, nil
                    if sl then
                        sl:handleRawUp(up_x, up_y, host.show_parent or host, host.dimen)
                    end
                    if not down then
                        strip = strip or {}
                        strip[i] = true
                    end
                end
            elseif r.slot == nil and down and tev.x and tev.y
                    and (gd_self.contact_count or 0) == 0
                    and not gd_self:getContact(slot) then
                if (not can_active or can_active(host)) and isTopWindow(host) then
                    local x, y = rawToScreenXY(tev)
                    if x and y then
                        local sliders = get_sliders(host)
                        for idx = 1, #sliders do
                            local sl = sliders[idx]
                            if sl and sl:handleRawDown(x, y) then
                                r.slot, r.id, r.x, r.y, r.slider = slot, id, x, y, sl
                                strip = strip or {}
                                strip[i] = true
                                break
                            end
                        end
                    end
                end
            end
        end
        if not strip then return nil end
        local kept = r.kept
        for k = #kept, 1, -1 do kept[k] = nil end
        for i = 1, #tevs do
            if not strip[i] then
                kept[#kept + 1] = tevs[i]
            end
        end
        return kept
    end

    local orig = gd.feedEvent
    local wrapper
    wrapper = function(gd_self, tevs)
        if host._neo_raw_wrapper == wrapper then
            local ok, kept = pcall(onRawFrame, gd_self, tevs)
            if not ok then
                host._neo_raw_wrapper = nil
            elseif kept then
                tevs = kept
            end
        end
        return orig(gd_self, tevs)
    end

    host._neo_raw_gd = gd
    host._neo_raw_own = rawget(gd, "feedEvent")
    host._neo_raw_wrapper = wrapper
    host._neo_raw_installed = wrapper
    host._neo_raw = { kept = {} }
    gd.feedEvent = wrapper

    if type(gd.dropContacts) == "function" then
        local orig_drop = gd.dropContacts
        local drop
        drop = function(gd_self, ...)
            if host._neo_raw_drop == drop and host._neo_raw and host._neo_raw.slot ~= nil then
                local sl = host._neo_raw.slider
                host._neo_raw.slot, host._neo_raw.id, host._neo_raw.slider = nil, nil, nil
                if sl then
                    sl:handleRawUp(nil, nil, host.show_parent or host, host.dimen)
                end
            end
            return orig_drop(gd_self, ...)
        end
        host._neo_raw_drop_own = rawget(gd, "dropContacts")
        host._neo_raw_drop = drop
        gd.dropContacts = drop
    end
    return true
end

function NeoSlider.uninstallRawFinger(host)
    if not host or not host._neo_raw_installed then return end
    local gd = host._neo_raw_gd
    if host._neo_raw and host._neo_raw.slot ~= nil then
        local sl = host._neo_raw.slider
        host._neo_raw.slot, host._neo_raw.id, host._neo_raw.slider = nil, nil, nil
        if sl then
            pcall(sl.handleRawUp, sl, nil, nil, host.show_parent or host, host.dimen)
        end
    end
    if gd and rawget(gd, "feedEvent") == host._neo_raw_installed then
        gd.feedEvent = host._neo_raw_own
    end
    if gd and host._neo_raw_drop and rawget(gd, "dropContacts") == host._neo_raw_drop then
        gd.dropContacts = host._neo_raw_drop_own
    end
    host._neo_raw_wrapper = nil
    host._neo_raw_installed = nil
    host._neo_raw_gd = nil
    host._neo_raw = nil
    host._neo_raw_drop = nil
    host._neo_raw_drop_own = nil
end

function NeoSlider.installTouchMenuHooks(TouchMenu, opts)
    local in_panel   = opts.in_panel_mode
    local get_sl     = opts.get_sliders
    local is_locked  = opts.is_locked
    local pan_fb     = opts.pan_fallback
    local pan_rel_fb = opts.pan_release_fallback
    local swipe_fb   = opts.swipe_fallback
    local mswipe_fb  = opts.multiswipe_fallback

    TouchMenu._neo_can_raw_slider = function(tm)
        return in_panel(tm) and not is_locked(tm)
    end
    TouchMenu._neo_get_raw_sliders = get_sl

    function TouchMenu:onPanCloseAllMenus(arg, ges_ev)
        if not in_panel(self) then return end
        if is_locked(self) then
            self._qs_opening_pan = true
            return
        end
        self._qs_opening_pan = false
        for _i, sl in ipairs(get_sl(self)) do
            if sl:handlePan(ges_ev) then return true end
        end
        if pan_fb and pan_fb(self, ges_ev) then return true end
    end
    TouchMenu.onHoldPanCloseAllMenus = TouchMenu.onPanCloseAllMenus

    function TouchMenu:onPanReleaseCloseAllMenus(arg, ges_ev)
        if not in_panel(self) then return end
        if is_locked(self) or self._qs_opening_pan then
            self._qs_opening_pan = false
            return
        end
        for _i, sl in ipairs(get_sl(self)) do
            if sl:handlePanRelease(ges_ev, self.show_parent, self.dimen) then return true end
        end
        if pan_rel_fb and pan_rel_fb(self, ges_ev) then return true end
    end
    TouchMenu.onHoldReleaseCloseAllMenus = TouchMenu.onPanReleaseCloseAllMenus

    local orig_onSwipe = TouchMenu.onSwipe
    function TouchMenu:onSwipe(arg, ges_ev)
        if in_panel(self) then
            if not is_locked(self) then
                for _i, sl in ipairs(get_sl(self)) do
                    if sl:handleSwipe(ges_ev, self.show_parent, self.dimen) then return true end
                end
                if swipe_fb then swipe_fb(self, ges_ev) end
            end
            return true
        end
        if orig_onSwipe then return orig_onSwipe(self, arg, ges_ev) end
    end

    local orig_onMultiSwipe = TouchMenu.onMultiSwipe
    function TouchMenu:onMultiSwipe(arg, ges_ev)
        if in_panel(self) then
            for _i, sl in ipairs(get_sl(self)) do
                if sl:handleMultiSwipe(ges_ev, self.show_parent, self.dimen) then return true end
            end
            if mswipe_fb then mswipe_fb(self, ges_ev) end
            return true
        end
        if orig_onMultiSwipe then return orig_onMultiSwipe(self, arg, ges_ev) end
    end
end

function NeoSlider:handleEvent(_event)
    return false
end

return NeoSlider
