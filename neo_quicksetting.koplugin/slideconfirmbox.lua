local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local FrameContainer = require("ui/widget/container/framecontainer")
local InputContainer = require("ui/widget/container/inputcontainer")
local MovableContainer = require("ui/widget/container/movablecontainer")
local TextWidget = require("ui/widget/textwidget")
local Time = require("ui/time")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local HorizontalSpan = require("ui/widget/horizontalspan")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local IconWidget = require("ui/widget/iconwidget")
local Size = require("ui/size")
local Geom = require("ui/geometry")
local Widget = require("ui/widget/widget")
local Font = require("ui/font")
local GestureRange = require("ui/gesturerange")
local Screen = Device.screen
local _ = require("neo_i18n").gettext

-- Progress threshold (78%) after which the 1-second confirmation timer starts.
local CONFIRM_THRESHOLD = 0.78
-- Delay (in seconds) after crossing 78% before the action triggers.
local CONFIRM_DELAY_SEC = 1.0

-- Pacing for live e-ink "fast" waveform updates.
local LIVE_FAST_MS = 20
local LIVE_TAIL_MS = 28

local function nowMs()
    return Time.to_ms(Time.now())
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

local function buildPillInsets(ph)
    local r = ph * 0.5
    local insets = {}
    for row = 0, ph - 1 do
        local dy = (row + 0.5) - r
        if math.abs(dy) < r then
            insets[row] = math.ceil(r - math.sqrt(r * r - dy * dy))
        else
            insets[row] = 0
        end
    end
    return insets
end

local function buildCircleHalfWidths(r)
    local half = {}
    for dy = -r, r do
        half[dy] = math.floor(math.sqrt(r * r - dy * dy) + 0.5)
    end
    return half
end

local function paintPillFast(bb, px, py, pw, ph, insets, color, border_color, border_width)
    if pw <= 0 or ph <= 0 then return end
    local bw = border_width or 0
    for row = 0, ph - 1 do
        local inset = insets[row] or 0
        local rw = pw - 2 * inset
        if rw > 0 then
            local rx = px + inset
            local ry = py + row
            if bw > 0 then
                if row < bw or row >= ph - bw or rw <= 2 * bw then
                    bb:paintRect(rx, ry, rw, 1, border_color)
                else
                    bb:paintRect(rx, ry, bw, 1, border_color)
                    bb:paintRect(rx + rw - bw, ry, bw, 1, border_color)
                    bb:paintRect(rx + bw, ry, rw - 2 * bw, 1, color)
                end
            else
                bb:paintRect(rx, ry, rw, 1, color)
            end
        end
    end
end

local function paintCircleFast(bb, cx, cy, r, half_widths, color)
    for dy = -r, r do
        local w = half_widths[dy]
        if w and w > 0 then
            bb:paintRect(cx - w, cy + dy, w * 2, 1, color)
        end
    end
end

local function isEastish(dir)
    return dir == "east" or dir == "northeast" or dir == "southeast"
end

local SwipeTrack = Widget:extend{
    width = Screen:scaleBySize(314),
    height = Screen:scaleBySize(44),
    progress = 0,
    show_parent = nil,
    confirm_callback = nil,
}

function SwipeTrack:init()
    self.border_w = Screen:scaleBySize(2)
    self.knob_r = math.floor((self.height - Screen:scaleBySize(8)) / 2)
    self.grab_pad = Screen:scaleBySize(24)
    self.range = math.max(1, self.width - self.height)
    self._pill_insets = buildPillInsets(self.height)
    self._knob_half = buildCircleHalfWidths(self.knob_r)

    self.arrow_tw = TextWidget:new{
        text = "»",
        face = Font:getFace("cfont", Screen:scaleBySize(12)),
        fgcolor = Blitbuffer.COLOR_WHITE,
    }
    self.arrow_size = self.arrow_tw:getSize()

    self._dragging = false
    self._grab_x = nil
    self._painted_px = nil
    self._dirty_x0 = nil
    self._dirty_x1 = nil
    self._last_fast_ms = nil
    self._tail_scheduled = false
    self._confirm_timer_armed = false

    self._tail_fn = function()
        self._tail_scheduled = false
        self:_flushFast(nowMs())
    end

    self._confirm_timer_fn = function()
        self._confirm_timer_armed = false
        if self.progress >= CONFIRM_THRESHOLD then
            self._dragging = false
            if self.confirm_callback then
                self.confirm_callback()
            end
        end
    end
end

function SwipeTrack:_armConfirmTimer()
    if not self._confirm_timer_armed then
        self._confirm_timer_armed = true
        UIManager:scheduleIn(CONFIRM_DELAY_SEC, self._confirm_timer_fn)
    end
end

function SwipeTrack:_disarmConfirmTimer()
    if self._confirm_timer_armed then
        UIManager:unschedule(self._confirm_timer_fn)
        self._confirm_timer_armed = false
    end
end

function SwipeTrack:free()
    self:_disarmConfirmTimer()
    if self._tail_scheduled then
        UIManager:unschedule(self._tail_fn)
        self._tail_scheduled = false
    end
    if self.arrow_tw then
        self.arrow_tw:free()
        self.arrow_tw = nil
    end
end

function SwipeTrack:getSize()
    return Geom:new{ w = self.width, h = self.height }
end

function SwipeTrack:_canGrab(pos)
    local d = self.dimen
    if not d or not pos then return false end
    local pad = self.grab_pad
    if pos.y < d.y - pad or pos.y > d.y + d.h + pad then return false end
    local knob_right = d.x + self.height + math.floor(self.progress * self.range + 0.5) + pad
    return pos.x >= d.x - pad and pos.x <= knob_right
end

function SwipeTrack:_progressFor(x)
    local grab_x = self._grab_x or (self.dimen and self.dimen.x) or 0
    local p = (x - grab_x) / self.range
    if p < 0 then p = 0 elseif p > 1 then p = 1 end
    return p
end

function SwipeTrack:_growDirtySpan(old_px, new_px)
    if not self.dimen then return end
    local dx = self.dimen.x
    local p0 = math.min(old_px or 0, new_px or 0)
    local p1 = math.max(old_px or 0, new_px or 0)
    local x0 = dx + math.max(0, p0 - 4)
    local x1 = dx + math.min(self.width, p1 + self.height + 4)
    if not self._dirty_x0 or x0 < self._dirty_x0 then self._dirty_x0 = x0 end
    if not self._dirty_x1 or x1 > self._dirty_x1 then self._dirty_x1 = x1 end
end

function SwipeTrack:_flushFast(now_ms)
    if not self.dimen or not Screen or not Screen.bb then return end
    local px = math.floor(self.progress * self.range + 0.5)
    if px == self._painted_px and not self._dirty_x0 then return end
    self:_growDirtySpan(self._painted_px or px, px)
    self:paintTo(Screen.bb, self.dimen.x, self.dimen.y)
    local x0 = self._dirty_x0 or self.dimen.x
    local x1 = self._dirty_x1 or (self.dimen.x + self.width)
    self._dirty_x0, self._dirty_x1 = nil, nil
    self._last_fast_ms = now_ms or nowMs()
    UIManager:setDirty(nil, "fast", Geom:new{
        x = x0,
        y = self.dimen.y,
        w = math.max(1, x1 - x0),
        h = self.height,
    })
end

function SwipeTrack:_repaintFull(mode)
    if not self.dimen or not Screen or not Screen.bb then return end
    if self._tail_scheduled then
        UIManager:unschedule(self._tail_fn)
        self._tail_scheduled = false
    end
    self._dirty_x0, self._dirty_x1 = nil, nil
    self:paintTo(Screen.bb, self.dimen.x, self.dimen.y)
    self._last_fast_ms = nowMs()
    UIManager:setDirty(nil, mode or "ui", self.dimen)
end

function SwipeTrack:_setProgress(p)
    self.progress = p
    if p >= CONFIRM_THRESHOLD then
        self:_armConfirmTimer()
    else
        self:_disarmConfirmTimer()
    end

    local px = math.floor(p * self.range + 0.5)
    if px == self._painted_px then return end
    self:_growDirtySpan(self._painted_px or px, px)

    local now_ms = nowMs()
    if not self._last_fast_ms or (now_ms - self._last_fast_ms) >= LIVE_FAST_MS then
        if self._tail_scheduled then
            UIManager:unschedule(self._tail_fn)
            self._tail_scheduled = false
        end
        self:_flushFast(now_ms)
    elseif not self._tail_scheduled then
        self._tail_scheduled = true
        local remain_ms = math.max(4, math.min(LIVE_TAIL_MS, LIVE_FAST_MS - (now_ms - self._last_fast_ms)))
        UIManager:scheduleIn(remain_ms / 1000, self._tail_fn)
    end
end

function SwipeTrack:_reset()
    self._dragging = false
    self._grab_x = nil
    self.progress = 0
    self:_disarmConfirmTimer()
    self:_repaintFull("ui")
end

function SwipeTrack:_finishRelease()
    self._dragging = false
    self._grab_x = nil
    if self.progress >= CONFIRM_THRESHOLD then
        -- Passed 78%: keep the 1-second timer armed and snap knob to the right end
        -- so the action fires when the 1-second delay since crossing 78% completes.
        self:_armConfirmTimer()
        self.progress = 1.0
        self:_repaintFull("ui")
    else
        self:_reset()
    end
end

-- Raw touch handlers (zero GestureDetector deadzone / hold delay)
function SwipeTrack:handleRawDown(x, y)
    if not self:_canGrab({ x = x, y = y }) then return false end
    -- If user grabs again while waiting on confirm timer, let them control it
    self._dragging = true
    self._grab_x = x - math.floor(self.progress * self.range + 0.5)
    return true
end

function SwipeTrack:handleRawMove(x, _y)
    if not self._dragging then return false end
    self:_setProgress(self:_progressFor(x))
    return true
end

function SwipeTrack:handleRawUp(x, _y)
    if not self._dragging then return false end
    if x then
        self:_setProgress(self:_progressFor(x))
    end
    self:_finishRelease()
    return true
end

-- Fallback gesture handlers (for non-MT / emulator input)
function SwipeTrack:handlePan(ges)
    if not self.dimen or not ges or not ges.pos then return end
    if not self._dragging then
        local start = ges.start_pos or ges.pos
        if not self:_canGrab(start) then return end
        self._dragging = true
        self._grab_x = start.x - math.floor(self.progress * self.range + 0.5)
    end
    self:_setProgress(self:_progressFor(ges.pos.x))
end

function SwipeTrack:handleRelease(ges)
    if not self._dragging then return end
    if ges and ges.pos then
        self:_setProgress(self:_progressFor(ges.pos.x))
    end
    self:_finishRelease()
end

function SwipeTrack:handleSwipe(ges)
    if not self.dimen or not ges then return end
    if not self._dragging then
        if not (ges.ges == "multiswipe" or isEastish(ges.direction)) then return end
        if not self:_canGrab(ges.pos) then return end
        self._dragging = true
        self._grab_x = ges.pos.x
    end
    local end_x = (ges.end_pos and ges.end_pos.x) or (ges.pos and ges.pos.x)
    if end_x then
        self:_setProgress(math.max(self.progress, self:_progressFor(end_x)))
    end
    self:_finishRelease()
end

function SwipeTrack:paintTo(bb, x, y)
    if self.dimen then
        self.dimen.x, self.dimen.y = x, y
    else
        self.dimen = Geom:new{ x = x, y = y, w = self.width, h = self.height }
    end

    paintPillFast(
        bb, x, y, self.width, self.height,
        self._pill_insets,
        Blitbuffer.COLOR_WHITE, Blitbuffer.COLOR_GRAY, self.border_w
    )

    local px = math.floor(self.progress * self.range + 0.5)
    self._painted_px = px
    local half_h = math.floor(self.height / 2)
    local knob_cx = x + half_h + px
    local fill_width = knob_cx - x
    if fill_width > half_h then
        paintPillFast(
            bb, x, y, fill_width + half_h, self.height,
            self._pill_insets,
            Blitbuffer.COLOR_LIGHT_GRAY, Blitbuffer.COLOR_GRAY, self.border_w
        )
    end

    local knob_cy = y + half_h
    paintCircleFast(bb, knob_cx, knob_cy, self.knob_r, self._knob_half, Blitbuffer.COLOR_BLACK)

    if self.arrow_tw and self.arrow_size then
        self.arrow_tw:paintTo(
            bb,
            knob_cx - math.floor(self.arrow_size.w / 2),
            knob_cy - math.floor(self.arrow_size.h / 2)
        )
    end
end


local SlideConfirmBox = InputContainer:extend{
    modal = true,
    text = _("Swipe to exit"),
    title = "Emin misiniz?",
    icon = "notice-warning",
    margin = Size.margin.default,
    padding = Size.padding.default,
    on_confirm = function() end,
}

function SlideConfirmBox:init()
    if Device:isTouchDevice() then
        local full = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
        local function range(ges) return { GestureRange:new{ ges = ges, range = full } } end
        self.ges_events.TapClose    = range("tap")
        self.ges_events.Pan         = range("pan")
        self.ges_events.PanRelease  = range("pan_release")
        self.ges_events.HoldPan     = range("hold_pan")
        self.ges_events.HoldRelease = range("hold_release")
        self.ges_events.Swipe       = range("swipe")
        self.ges_events.MultiSwipe  = range("multiswipe")
    end
    if Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
    end

    self.track = SwipeTrack:new{
        show_parent = self,
        confirm_callback = function() self:_confirm() end,
    }

    local title_tw = TextWidget:new{
        text = self.title,
        face = Font:getFace("cfont", Screen:scaleBySize(12)),
        bold = true,
    }

    local sub_tw = TextWidget:new{
        text = self.text,
        face = Font:getFace("cfont", Screen:scaleBySize(8)),
        fgcolor = Blitbuffer.COLOR_DARK_GRAY,
    }

    local icon_sz = Screen:scaleBySize(32)
    local icon_w = IconWidget:new{
        file   = self.icon_file or nil,
        icon   = (not self.icon_file) and self.icon or nil,
        width  = self.icon_file and icon_sz or nil,
        height = self.icon_file and icon_sz or nil,
        alpha  = true,
    }

    local content = VerticalGroup:new{
        align = "center",
        HorizontalGroup:new{
            align = "center",
            icon_w,
            HorizontalSpan:new{ width = Size.span.horizontal_default },
            title_tw,
        },
        VerticalSpan:new{ width = Size.padding.default },
        sub_tw,
        VerticalSpan:new{ width = Size.padding.large },
        self.track,
    }

    local frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        radius = Size.radius.window * 2,
        padding = self.padding * 2,
        content,
    }

    self.movable = MovableContainer:new{
        frame,
        unmovable = true,
    }

    self[1] = CenterContainer:new{
        dimen = Screen:getSize(),
        self.movable,
    }
end

-- Raw finger tracking: intercepts kernel MT touch frames before GestureDetector
-- so the knob moves from the very first pixel without PAN_THRESHOLD or hold delays.
function SlideConfirmBox:installRawFinger()
    local gd = Device.input and Device.input.gesture_detector
    if self._raw_installed or not (gd and type(gd.feedEvent) == "function"
            and type(gd.getContact) == "function") then
        return false
    end
    local orig = gd.feedEvent
    local wrapper
    wrapper = function(gd_self, tevs)
        if self._raw_wrapper == wrapper and not self._confirmed then
            local ok, kept = pcall(self.onRawFrame, self, gd_self, tevs)
            if not ok then
                self._raw_wrapper = nil
            elseif kept then
                tevs = kept
            end
        end
        return orig(gd_self, tevs)
    end
    self._raw_gd = gd
    self._raw_own = rawget(gd, "feedEvent")
    self._raw_wrapper = wrapper
    self._raw_installed = wrapper
    self._raw = { kept = {} }
    gd.feedEvent = wrapper

    if type(gd.dropContacts) == "function" then
        local orig_drop = gd.dropContacts
        local drop
        drop = function(gd_self, ...)
            if self._raw_drop == drop and self._raw and self._raw.slot ~= nil then
                self._raw.slot, self._raw.id = nil, nil
                if self.track then self.track:_reset() end
            end
            return orig_drop(gd_self, ...)
        end
        self._raw_drop_own = rawget(gd, "dropContacts")
        self._raw_drop = drop
        gd.dropContacts = drop
    end
    return true
end

function SlideConfirmBox:uninstallRawFinger()
    if not self._raw_installed then return end
    local gd = self._raw_gd
    if gd and rawget(gd, "feedEvent") == self._raw_installed then
        gd.feedEvent = self._raw_own
    end
    if gd and self._raw_drop and rawget(gd, "dropContacts") == self._raw_drop then
        gd.dropContacts = self._raw_drop_own
    end
    self._raw_wrapper = nil
    self._raw_installed = nil
    self._raw_gd = nil
    self._raw = nil
    self._raw_drop = nil
    self._raw_drop_own = nil
end

function SlideConfirmBox:onRawFrame(gd, tevs)
    local r = self._raw
    if not r or not self.track or not self.track.dimen then return nil end
    local strip
    for i = 1, #tevs do
        local tev = tevs[i]
        local slot = tev.slot or 0
        local id = tev.id
        local down = id ~= nil and id >= 0
        if r.slot ~= nil and slot == r.slot then
            if down and id == r.id then
                if tev.x and tev.y then
                    local x, y = rawToScreenXY(tev)
                    if x and y and (x ~= r.x or y ~= r.y) then
                        r.x, r.y = x, y
                        self.track:handleRawMove(x, y)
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
                r.slot, r.id = nil, nil
                self.track:handleRawUp(up_x, up_y)
                if not down then
                    strip = strip or {}
                    strip[i] = true
                end
            end
        elseif r.slot == nil and down and tev.x and tev.y
                and (gd.contact_count or 0) == 0
                and not gd:getContact(slot) then
            local top = UIManager.getTopmostVisibleWidget and UIManager:getTopmostVisibleWidget()
            if not top or top == self then
                local x, y = rawToScreenXY(tev)
                if x and y and self.track:handleRawDown(x, y) then
                    r.slot, r.id, r.x, r.y = slot, id, x, y
                    strip = strip or {}
                    strip[i] = true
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

function SlideConfirmBox:_confirm()
    if self._confirmed then return end
    self._confirmed = true
    self:uninstallRawFinger()
    if self.track then self.track:_disarmConfirmTimer() end
    local on_confirm = self.on_confirm
    UIManager:close(self)
    UIManager:nextTick(function()
        if on_confirm then on_confirm() end
    end)
end

function SlideConfirmBox:onShow()
    self:installRawFinger()
    UIManager:setDirty(self, function()
        return "ui", self.movable.dimen
    end)
end

function SlideConfirmBox:onCloseWidget()
    self:uninstallRawFinger()
    if self.track then self.track:free() end
    if self[1] and self[1].free then self[1]:free() end
    UIManager:setDirty(nil, function()
        return "ui", self.movable.dimen
    end)
end

function SlideConfirmBox:onClose()
    if self._confirmed then return true end
    self._confirmed = true
    self:uninstallRawFinger()
    if self.track then self.track:_disarmConfirmTimer() end
    UIManager:close(self)
    return true
end

function SlideConfirmBox:onTapClose(arg, ges)
    if self._confirmed then return true end
    ges = ges or arg
    if ges and ges.pos and self.movable and self.movable.dimen and ges.pos:notIntersectWith(self.movable.dimen) then
        self:onClose()
    end
    return true
end

function SlideConfirmBox:onPan(arg, ges)
    ges = ges or arg
    if not self._confirmed and self.track and ges then self.track:handlePan(ges) end
    return true
end
SlideConfirmBox.onHoldPan = SlideConfirmBox.onPan

function SlideConfirmBox:onPanRelease(arg, ges)
    ges = ges or arg
    if not self._confirmed and self.track then self.track:handleRelease(ges) end
    return true
end
SlideConfirmBox.onHoldRelease = SlideConfirmBox.onPanRelease

function SlideConfirmBox:onSwipe(arg, ges)
    ges = ges or arg
    if not self._confirmed and self.track and ges then self.track:handleSwipe(ges) end
    return true
end
SlideConfirmBox.onMultiSwipe = SlideConfirmBox.onSwipe

return SlideConfirmBox
