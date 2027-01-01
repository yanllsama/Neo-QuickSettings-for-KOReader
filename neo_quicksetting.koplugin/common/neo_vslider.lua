local Blitbuffer = require("ffi/blitbuffer")
local Device     = require("device")
local Geom       = require("ui/geometry")
local Math       = require("optmath")
local Time       = require("ui/time")
local UIManager  = require("ui/uimanager")
local Screen     = Device.screen

local noop = function() end

-- Display & hardware PWM pacing (mirrors v2.49 proven fluency engine — DO NOT MODIFY)
local LIVE_FAST_MS = 20
local LIVE_TAIL_MS = 28
local HW_SYNC_MS   = 45

local S1  = math.max(1, Screen:scaleBySize(1))
local S2  = Screen:scaleBySize(2)
local S3  = Screen:scaleBySize(3)
local S4  = Screen:scaleBySize(4)
local S6  = Screen:scaleBySize(6)
local S10 = Screen:scaleBySize(10)
local S14 = Screen:scaleBySize(14)

local function nowMs()
    return Time.to_ms(Time.now())
end

local _v_insets_cache = {}
local function getVerticalCapInsets(r)
    local cached = _v_insets_cache[r]
    if cached then return cached end
    cached = {}
    for i = 0, r - 1 do
        local dy = r - (i + 0.5)
        if dy > 0 and dy < r then
            cached[i] = math.ceil(r - math.sqrt(r * r - dy * dy))
        else
            cached[i] = 0
        end
    end
    _v_insets_cache[r] = cached
    return cached
end

local _circle_cache = {}
local function getCircleHalf(r)
    local c = _circle_cache[r]
    if c then return c end
    c = {}
    for row = -r, r do
        c[row] = math.floor(math.sqrt(r * r - row * row) + 0.5)
    end
    _circle_cache[r] = c
    return c
end

local function paintCircle(bb, cx, cy, r, color)
    if r <= 0 then return end
    local hw = getCircleHalf(r)
    for row = -r, r do
        local h = hw[row]
        if h and h > 0 then
            bb:paintRect(cx - h, cy + row, h * 2, 1, color)
        end
    end
end

-- Per-row contrast helper: white on dark fill, black on light background
local function rowColor(py, fill_top_y)
    return (py >= fill_top_y) and Blitbuffer.COLOR_WHITE or Blitbuffer.COLOR_BLACK
end

-- Crisp iOS-style Sun icon (Brightness) with per-row auto-contrast
local function paintSunIcon(bb, cx, cy, r, fill_top_y)
    local core_r = math.max(3, math.floor(r * 0.40))
    local hw = getCircleHalf(core_r)
    for row = -core_r, core_r do
        local h = hw[row]
        if h and h > 0 then
            local py = cy + row
            bb:paintRect(cx - h, py, h * 2, 1, rowColor(py, fill_top_y))
        end
    end
    local ray_in  = core_r + math.max(2, S2)
    local ray_out = r
    local thick   = math.max(2, S2)
    local half_t  = math.floor(thick / 2)
    -- Vertical top & bottom rays (per-row contrast)
    for py = cy - ray_out, cy - ray_in - 1 do
        bb:paintRect(cx - half_t, py, thick, 1, rowColor(py, fill_top_y))
    end
    for py = cy + ray_in, cy + ray_out - 1 do
        bb:paintRect(cx - half_t, py, thick, 1, rowColor(py, fill_top_y))
    end
    -- Horizontal left & right rays
    for dy = -half_t, thick - half_t - 1 do
        local py = cy + dy
        local c = rowColor(py, fill_top_y)
        bb:paintRect(cx - ray_out, py, ray_out - ray_in, 1, c)
        bb:paintRect(cx + ray_in,  py, ray_out - ray_in, 1, c)
    end
    -- 4 clean diagonal dots/rays
    local d_mid = math.floor((ray_in + ray_out) * 0.5 * 0.72)
    local d_sz  = math.max(2, S2)
    local d_h   = math.floor(d_sz / 2)
    local offs = { { d_mid, -d_mid }, { -d_mid, -d_mid }, { d_mid, d_mid }, { -d_mid, d_mid } }
    for i = 1, 4 do
        local ox, oy = offs[i][1], offs[i][2]
        local py = cy + oy - d_h
        bb:paintRect(cx + ox - d_h, py, d_sz, d_sz, rowColor(py, fill_top_y))
    end
end

-- Crisp Crescent Moon icon (Warmth) drawn without erasing background fill, with per-row auto-contrast
local function paintWarmthIcon(bb, cx, cy, r, fill_top_y)
    local outer_r = math.max(5, math.floor(r * 0.85))
    local cut_r   = math.max(4, math.floor(outer_r * 0.78))
    local cut_x   = cx + math.floor(outer_r * 0.44)
    local cut_y   = cy - math.floor(outer_r * 0.26)
    local o_hw = getCircleHalf(outer_r)
    local c_hw = getCircleHalf(cut_r)
    for row = -outer_r, outer_r do
        local oh = o_hw[row]
        if oh and oh > 0 then
            local py = cy + row
            local lx = cx - oh
            local rx = cx + oh
            local col = rowColor(py, fill_top_y)
            local crow = py - cut_y
            local ch = (crow >= -cut_r and crow <= cut_r) and c_hw[crow] or nil
            if ch and ch > 0 then
                local clx = cut_x - ch
                local crx = cut_x + ch
                if clx > lx then
                    bb:paintRect(lx, py, math.min(rx, clx) - lx, 1, col)
                end
                if crx < rx then
                    bb:paintRect(math.max(lx, crx), py, rx - math.max(lx, crx), 1, col)
                end
            else
                bb:paintRect(lx, py, rx - lx, 1, col)
            end
        end
    end
    -- Small warm accent dot
    local dot_x = cx + math.floor(outer_r * 0.52)
    local dot_y = cy - math.floor(outer_r * 0.50)
    bb:paintRect(dot_x - 1, dot_y - 1, math.max(2, S2), math.max(2, S2), rowColor(dot_y, fill_top_y))
end

-- Paint a full-bleed rounded vertical capsule (light gray unfilled top + solid black bottom fill)
local function paintFullBleedCapsule(bb, tx, ty, tw, th, r, fill_h, empty_color, fill_color)
    if tw <= 0 or th <= 0 then return end
    if fill_h < 0 then fill_h = 0 elseif fill_h > th then fill_h = th end
    local rad = math.max(1, math.min(r, math.floor(tw * 0.5), math.floor(th * 0.5)))
    local insets = getVerticalCapInsets(rad)
    local fill_top = ty + th - fill_h
    for py = ty, ty + th - 1 do
        local dist_top = py - ty
        local dist_bot = (ty + th - 1) - py
        local inset = 0
        if dist_top < rad then
            inset = math.max(inset, insets[dist_top] or 0)
        end
        if dist_bot < rad then
            inset = math.max(inset, insets[dist_bot] or 0)
        end
        local rw = tw - 2 * inset
        if rw > 0 then
            local c = (py >= fill_top) and fill_color or empty_color
            bb:paintRect(tx + inset, py, rw, 1, c)
        end
    end
    return fill_top
end

local NeoVSlider = {}
NeoVSlider.__index = NeoVSlider

function NeoVSlider:new(o)
    local obj = setmetatable(o or {}, self)
    obj.width        = obj.width or Screen:scaleBySize(64)
    obj.height       = obj.height or Screen:scaleBySize(240)
    obj.dimen        = Geom:new{ w = obj.width, h = obj.height }
    obj.kind         = obj.kind or "brightness"
    obj.vstyle       = obj.vstyle or "ios_capsule"
    obj.value_min    = obj.value_min or 0
    obj.value_max    = obj.value_max or 100
    obj._value       = math.max(obj.value_min, math.min(obj.value_max, Math.round(obj.value or obj.value_min)))
    obj._painted_val = obj._value
    obj._dirty_min_v = obj._value
    obj._dirty_max_v = obj._value
    obj._hit_pad_x   = S6
    obj._hit_pad_y   = S6
    obj.card_bg      = Blitbuffer.COLOR_WHITE
    obj.border_color = obj.border_color or Blitbuffer.COLOR_DARK_GRAY
    obj.fill_color   = obj.fill_color or Blitbuffer.COLOR_BLACK
    obj.border_size  = obj.border_size or S1
    return obj
end

function NeoVSlider:getSize()
    return self.dimen
end

function NeoVSlider:handleEvent(_event)
    return false
end

function NeoVSlider:_trackRect()
    local x = (self.dimen and self.dimen.x) or 0
    local y = (self.dimen and self.dimen.y) or 0
    local w = self.width
    local h = self.height
    local tw
    if self.vstyle == "minimal_bar" then
        tw = math.max(Screen:scaleBySize(26), math.floor(w * 0.52))
    else
        tw = math.max(Screen:scaleBySize(40), w - S4)
    end
    local tx = x + math.floor((w - tw) / 2)
    return tx, y + S2, tw, math.max(Screen:scaleBySize(60), h - S4)
end

function NeoVSlider:_yToValue(abs_y)
    local _tx, ty, _tw, th = self:_trackRect()
    local pad = S4
    local y_top = ty + pad
    local y_bot = ty + th - pad
    local frac = (y_bot - abs_y) / math.max(1, y_bot - y_top)
    if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
    return math.max(self.value_min,
           math.min(self.value_max,
           Math.round(self.value_min + frac * (self.value_max - self.value_min))))
end

function NeoVSlider:_recordDirtyValue(v)
    if not self._dirty_min_v or v < self._dirty_min_v then self._dirty_min_v = v end
    if not self._dirty_max_v or v > self._dirty_max_v then self._dirty_max_v = v end
end

function NeoVSlider:getValue()
    return self._value
end

function NeoVSlider:setValue(v)
    local clamped = math.max(self.value_min, math.min(self.value_max, Math.round(v)))
    self:_recordDirtyValue(self._value)
    self:_recordDirtyValue(clamped)
    self._value = clamped
end

function NeoVSlider:applyPosition(abs_y, force_cb)
    local new_val = self:_yToValue(abs_y)
    if new_val ~= self._value then
        self:_recordDirtyValue(self._value)
        self:_recordDirtyValue(new_val)
        self._value = new_val
        if self.on_change then self.on_change(new_val) end
    elseif force_cb and self.on_change then
        self.on_change(self._value)
    end
end

function NeoVSlider:consumeDirtyDimen()
    if not self.dimen or not self.dimen.x or not self.dimen.w or self.dimen.w <= 0 then
        return self.dimen
    end
    local tx, ty, tw, th = self:_trackRect()
    local range = self.value_max - self.value_min
    if range <= 0 then return self.dimen end
    local v_min = math.min(self._dirty_min_v or self._value, self._painted_val or self._value, self._value)
    local v_max = math.max(self._dirty_max_v or self._value, self._painted_val or self._value, self._value)
    self._dirty_min_v = self._value
    self._dirty_max_v = self._value

    local f0 = math.max(0, math.min(1, (v_min - self.value_min) / range))
    local f1 = math.max(0, math.min(1, (v_max - self.value_min) / range))
    local pad_y = Screen:scaleBySize(22)
    local y_top = math.max(ty, math.floor(ty + th * (1 - f1)) - pad_y)
    local y_bot = math.min(ty + th, math.ceil(ty + th * (1 - f0)) + pad_y)
    if y_bot <= y_top then
        return Geom:new{ x = tx, y = ty, w = tw, h = th }
    end
    return Geom:new{
        x = tx,
        y = y_top,
        w = tw,
        h = y_bot - y_top,
    }
end

function NeoVSlider:hitTest(pos, pad_x, pad_y)
    local d = self.dimen
    if not d or not d.x or not d.y or not pos then return false end
    local px = pad_x or self._hit_pad_x or 0
    local py = pad_y or self._hit_pad_y or 0
    return pos.x >= d.x - px and pos.x <= d.x + d.w + px
       and pos.y >= d.y - py and pos.y <= d.y + d.h + py
end

function NeoVSlider:_paintBottomIcon(bb, tx, ty, tw, th, fill_top_y)
    local ico_r = math.max(Screen:scaleBySize(8), math.min(Screen:scaleBySize(12), math.floor(tw * 0.24)))
    local cx = tx + math.floor(tw / 2)
    local cy = ty + th - ico_r - Screen:scaleBySize(10)
    if self.kind == "warmth" then
        paintWarmthIcon(bb, cx, cy, ico_r, fill_top_y)
    else
        paintSunIcon(bb, cx, cy, ico_r, fill_top_y)
    end
end

function NeoVSlider:paintTrackOnly(bb)
    local tx, ty, tw, th = self:_trackRect()
    local range = self.value_max - self.value_min
    local perc = range > 0 and (self._value - self.value_min) / range or 0

    -- 1. Segmented Vertical (10 crisp pure-white/black blocks so e-ink A2 fast mode always clears cleanly)
    if self.vstyle == "segmented" then
        local r = math.min(Screen:scaleBySize(16), math.floor(tw * 0.36))
        bb:paintRect(self.dimen.x, self.dimen.y, self.width, self.height, self.card_bg)
        bb:paintRoundedRect(tx, ty, tw, th, self.card_bg, r)
        local pad = S4
        local ico_zone = Screen:scaleBySize(32)
        local seg_area_h = math.max(Screen:scaleBySize(40), th - pad * 2 - ico_zone)
        local segments = 10
        local gap = S3
        local seg_h = math.max(4, math.floor((seg_area_h - gap * (segments - 1)) / segments))
        local active_n = Math.round(perc * segments)
        local sw = tw - pad * 2
        local seg_r = math.max(2, math.min(S4, math.floor(seg_h * 0.4)))
        local base_y = ty + th - pad - ico_zone
        for i = 1, segments do
            local sy = base_y - i * seg_h - (i - 1) * gap
            local is_on = (perc > 0 and i <= active_n)
            if is_on then
                bb:paintRoundedRect(tx + pad, sy, sw, seg_h, self.fill_color, seg_r)
            else
                bb:paintRoundedRect(tx + pad, sy, sw, seg_h, Blitbuffer.COLOR_WHITE, seg_r)
                bb:paintBorder(tx + pad, sy, sw, seg_h, S1, Blitbuffer.COLOR_DARK_GRAY, seg_r)
            end
        end
        self:_paintBottomIcon(bb, tx, ty, tw, th, ty + th + 10)
        bb:paintBorder(tx, ty, tw, th, self.border_size, self.border_color, r)
        self._painted_val = self._value
        return
    end

    -- 2. Vertical Knob (Classic Neo style vertical rail + circular knob + bottom icon)
    if self.vstyle == "vertical_knob" then
        local x = self.dimen.x
        local y = self.dimen.y
        local w = self.width
        local h = self.height
        bb:paintRect(x, y, w, h, self.card_bg)
        local ico_zone = Screen:scaleBySize(30)
        local knob_r = math.min(Screen:scaleBySize(13), math.floor(w * 0.24))
        local rail_top = ty + knob_r + S2
        local rail_bot = ty + th - ico_zone - knob_r
        local rail_h = math.max(Screen:scaleBySize(30), rail_bot - rail_top)
        local cx = x + math.floor(w / 2)
        local rail_w = math.max(2, S2)
        local fill_w = math.max(6, S6)
        local knob_y = math.floor(rail_bot - perc * rail_h)

        -- Thin dark track
        bb:paintRect(cx - math.floor(rail_w / 2), rail_top, rail_w, rail_h, Blitbuffer.COLOR_DARK_GRAY)
        -- Thick black active fill from bottom to knob
        local fh = rail_bot - knob_y
        if fh > 0 then
            bb:paintRoundedRect(cx - math.floor(fill_w / 2), knob_y, fill_w, fh, self.fill_color, math.floor(fill_w / 2))
        end
        -- Crisp circular knob with white halo
        paintCircle(bb, cx, knob_y, knob_r, self.card_bg)
        paintCircle(bb, cx, knob_y, math.max(2, knob_r - S2), self.fill_color)
        self:_paintBottomIcon(bb, tx, ty, tw, th, ty + th + 10)
        if self.border_size >= Screen:scaleBySize(2) then
            bb:paintBorder(tx, ty, tw, th, self.border_size, self.border_color, S10)
        end
        self._painted_val = self._value
        return
    end

    -- 3. Minimal Bar (Slim full-pill vertical bar, pure white empty + solid black fill + auto-contrast bottom icon)
    if self.vstyle == "minimal_bar" then
        local r = math.floor(tw * 0.5)
        bb:paintRect(self.dimen.x, self.dimen.y, self.width, self.height, self.card_bg)
        local inner_h = math.ceil(th * perc)
        local fill_top = paintFullBleedCapsule(bb, tx, ty, tw, th, r, inner_h, Blitbuffer.COLOR_WHITE, self.fill_color)
        self:_paintBottomIcon(bb, tx, ty, tw, th, fill_top)
        bb:paintBorder(tx, ty, tw, th, math.max(S1, self.border_size), self.border_color, r)
        self._painted_val = self._value
        return
    end

    -- 4. Default "ios_capsule": Pure white unfilled top + solid black fill (guarantees 100% clean A2 fast e-ink erase)
    local r = math.min(Screen:scaleBySize(16), math.floor(tw * 0.36))
    bb:paintRect(self.dimen.x, self.dimen.y, self.width, self.height, self.card_bg)
    local inner_h = math.ceil(th * perc)
    local fill_top = paintFullBleedCapsule(bb, tx, ty, tw, th, r, inner_h, Blitbuffer.COLOR_WHITE, self.fill_color)
    self:_paintBottomIcon(bb, tx, ty, tw, th, fill_top)
    bb:paintBorder(tx, ty, tw, th, math.max(S1, self.border_size), self.border_color, r)
    self._painted_val = self._value
end

function NeoVSlider:paintTo(bb, x, y)
    self.dimen.x = x
    self.dimen.y = y
    self:paintTrackOnly(bb)
end

-- Raw touch handlers (plug directly into NeoSlider.installRawFinger!)
function NeoVSlider:handleRawDown(x, y)
    if not self:hitTest({ x = x, y = y }) then return false end
    self._dragging = true
    self:applyPosition(y, true)
    return true
end

function NeoVSlider:handleRawMove(_x, y)
    if not self._dragging then return false end
    self:applyPosition(y)
    return true
end

function NeoVSlider:handleRawUp(_x, y, show_parent, dirty_dimen)
    if not self._dragging then return false end
    self._dragging = false
    if y then
        self:applyPosition(y, true)
    elseif self.on_change then
        self.on_change(self._value)
    end
    if not self.on_change and show_parent then
        UIManager:setDirty(show_parent, "ui", dirty_dimen)
    end
    return true
end

-- Fallback gesture handlers
function NeoVSlider:handleTap(ges)
    if not self:hitTest(ges and ges.pos) then return false end
    self:applyPosition(ges.pos.y, true)
    return true
end

function NeoVSlider:handlePan(ges)
    if not ges or not ges.pos then return false end
    if self._dragging then
        self:applyPosition(ges.pos.y)
        return true
    end
    local start_pos = ges.start_pos or ges.pos
    if not (self:hitTest(start_pos) or self:hitTest(ges.pos)) then return false end
    self._dragging = true
    self:applyPosition(ges.pos.y)
    return true
end

function NeoVSlider:handlePanRelease(ges, show_parent, dirty_dimen)
    if not self._dragging then return false end
    self._dragging = false
    if ges and ges.pos then
        self:applyPosition(ges.pos.y, true)
    elseif self.on_change then
        self.on_change(self._value)
    end
    if not self.on_change and show_parent then
        UIManager:setDirty(show_parent, "ui", dirty_dimen)
    end
    return true
end

function NeoVSlider:handleSwipe(ges, show_parent, dirty_dimen)
    if not ges then return false end
    if not self._dragging and not self:hitTest(ges.pos) then return false end
    self._dragging = false
    local end_y = (ges.end_pos and ges.end_pos.y) or (ges.pos and ges.pos.y)
    if end_y then
        self:applyPosition(end_y, true)
    elseif self.on_change then
        self.on_change(self._value)
    end
    if not self.on_change and show_parent then
        UIManager:setDirty(show_parent, "ui", dirty_dimen)
    end
    return true
end

function NeoVSlider:handleMultiSwipe(ges, show_parent, dirty_dimen)
    if not self._dragging then return false end
    self._dragging = false
    local end_y = (ges and ges.end_pos and ges.end_pos.y) or (ges and ges.pos and ges.pos.y)
    if end_y then
        self:applyPosition(end_y, true)
    elseif self.on_change then
        self.on_change(self._value)
    end
    if not self.on_change and show_parent then
        UIManager:setDirty(show_parent, "ui", dirty_dimen)
    end
    return true
end

-- Factory that wires a NeoVSlider to KOReader's powerd with v2.49-identical fluency pacing
function NeoVSlider.buildGridWidget(kind, opts)
    local powerd      = opts.powerd
    local refs        = opts.refs
    local show_parent = opts.show_parent
    local is_edit     = opts.edit_mode == true
    local is_selected = opts.selected == true
    local th          = opts.theme

    local is_bright = (kind == "brightness")
    local st = {
        min = is_bright and powerd.fl_min or powerd.fl_warmth_min,
        max = is_bright and powerd.fl_max or powerd.fl_warmth_max,
        cur = is_bright and powerd:frontlightIntensity() or powerd:toNativeWarmth(powerd:frontlightWarmth()),
    }

    local vsl = NeoVSlider:new{
        width        = opts.width,
        height       = opts.height,
        kind         = kind,
        vstyle       = opts.vstyle or "ios_capsule",
        value        = st.cur,
        value_min    = st.min,
        value_max    = st.max,
        border_color = is_selected and ((th and th.accent_color) or Blitbuffer.COLOR_BLACK)
            or ((th and th.border_color) or Blitbuffer.COLOR_DARK_GRAY),
        border_size  = is_selected and Screen:scaleBySize(3) or S1,
        show_parent  = show_parent,
    }

    if is_edit then
        return vsl
    end

    local disposed = false
    local sync_scheduled = false
    local function syncPowerdState()
        sync_scheduled = false
        if powerd.updateResumeFrontlightState then powerd:updateResumeFrontlightState() end
        if powerd.stateChanged then powerd:stateChanged() end
    end
    local function scheduleStateSync()
        if sync_scheduled then UIManager:unschedule(syncPowerdState) end
        sync_scheduled = true
        UIManager:scheduleIn(0.25, syncPowerdState)
    end

    local function setHwQuiet(v)
        local orig_sc = powerd.stateChanged
        local orig_ur = powerd.updateResumeFrontlightState
        powerd.stateChanged = noop
        powerd.updateResumeFrontlightState = noop
        if is_bright then
            if v ~= powerd:frontlightIntensity() then
                pcall(powerd.setIntensity, powerd, v)
            end
        else
            pcall(powerd.setWarmth, powerd, powerd:fromNativeWarmth(v))
        end
        powerd.stateChanged = orig_sc
        powerd.updateResumeFrontlightState = orig_ur
    end

    local last_hw_ms = nil
    local hw_tail_scheduled = false
    local function flushHw()
        hw_tail_scheduled = false
        last_hw_ms = nowMs()
        setHwQuiet(st.cur)
    end

    local function applyHw(v, immediate)
        if immediate then
            if hw_tail_scheduled then
                UIManager:unschedule(flushHw)
                hw_tail_scheduled = false
            end
            last_hw_ms = nowMs()
            setHwQuiet(v)
            return
        end
        local now_ms = nowMs()
        if not last_hw_ms or (now_ms - last_hw_ms) >= HW_SYNC_MS then
            if hw_tail_scheduled then
                UIManager:unschedule(flushHw)
                hw_tail_scheduled = false
            end
            last_hw_ms = now_ms
            setHwQuiet(v)
        elseif not hw_tail_scheduled then
            hw_tail_scheduled = true
            local wait_ms = math.max(8, HW_SYNC_MS - (now_ms - last_hw_ms))
            UIManager:scheduleIn(wait_ms / 1000, flushHw)
        end
    end

    local tail_scheduled = false
    local pending_mode   = "fast"
    local last_fast_ms   = nil

    local function paintNow(mode)
        tail_scheduled = false
        if disposed then return end
        last_fast_ms = nowMs()
        vsl:setValue(st.cur)
        if vsl.dimen and vsl.dimen.x and vsl.dimen.w and vsl.dimen.w > 0 and Screen and Screen.bb then
            -- Full narrow vertical bar dimen (~60px wide) is tiny (<0.6% screen) and guarantees zero stuck black pixels at any height (2/3/4)
            vsl:paintTrackOnly(Screen.bb)
            UIManager:setDirty(nil, mode or "fast", vsl.dimen)
        elseif show_parent then
            UIManager:setDirty(show_parent, "ui", vsl.dimen)
        end
    end

    local function paintTail()
        paintNow(pending_mode)
    end

    local function updateLive(mode, immediate)
        if disposed then return end
        pending_mode = mode or "fast"
        if immediate then
            if tail_scheduled then
                UIManager:unschedule(paintTail)
                tail_scheduled = false
            end
            paintNow(pending_mode)
            return
        end
        local now_ms = nowMs()
        if not last_fast_ms or (now_ms - last_fast_ms) >= LIVE_FAST_MS then
            if tail_scheduled then
                UIManager:unschedule(paintTail)
                tail_scheduled = false
            end
            paintNow(pending_mode)
        elseif not tail_scheduled then
            tail_scheduled = true
            local remain_ms = math.max(4, math.min(LIVE_TAIL_MS, LIVE_FAST_MS - (now_ms - last_fast_ms)))
            UIManager:scheduleIn(remain_ms / 1000, paintTail)
        end
    end

    vsl.on_change = function(v)
        local is_dragging = vsl._dragging
        if v ~= st.cur then
            st.cur = v
            applyHw(v, not is_dragging)
        elseif not is_dragging then
            applyHw(st.cur, true)
        end
        if is_dragging then
            if sync_scheduled then
                UIManager:unschedule(syncPowerdState)
                sync_scheduled = false
            end
            updateLive("fast", false)
        else
            updateLive("ui", true)
            scheduleStateSync()
        end
    end

    local function cleanup()
        disposed = true
        if tail_scheduled then UIManager:unschedule(paintTail); tail_scheduled = false end
        if hw_tail_scheduled then UIManager:unschedule(flushHw); hw_tail_scheduled = false; setHwQuiet(st.cur) end
        if sync_scheduled then UIManager:unschedule(syncPowerdState); sync_scheduled = false; syncPowerdState() end
    end

    if refs then
        refs.sliders = refs.sliders or {}
        table.insert(refs.sliders, { slider = vsl })
        refs.cleanups = refs.cleanups or {}
        table.insert(refs.cleanups, cleanup)
    end

    return vsl
end

return NeoVSlider
