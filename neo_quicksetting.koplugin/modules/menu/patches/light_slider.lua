local Blitbuffer      = require("ffi/blitbuffer")
local Button          = require("ui/widget/button")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local TextWidget      = require("ui/widget/textwidget")
local Time            = require("ui/time")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local NeoSlider       = require("common/neo_slider")
local library_font    = require("common/library_font")
local Screen          = Device.screen

local noop = function() end

-- Display & hardware PWM pacing (v2.49 proven fluency engine — DO NOT MODIFY)
local LIVE_FAST_MS = 20
local LIVE_TAIL_MS = 28
local HW_SYNC_MS   = 45

local function nowMs()
    return Time.to_ms(Time.now())
end

local function suppressButtonFlash(btn)
    if not btn then return end
    btn.onTapSelectButton = function(self)
        if (self.enabled or self.allow_tap_when_disabled) and self.callback then
            self.callback()
        end
        return true
    end
end

local function build_light_slider(touch_menu, opts, adapter)
    local inner_width     = opts.inner_width
    local slider_width    = opts.slider_width
    local small_btn_width = opts.small_btn_width
    local slider_gap      = opts.slider_gap
    local medium_font     = opts.medium_font
    local small_btn_size  = opts.small_btn_size
    local cap_label_w     = opts.cap_label_w or small_btn_width
    local powerd          = opts.powerd
    local refs            = opts.refs
    local show_parent     = touch_menu.show_parent
    local layout_mode     = opts.slider_layout or "normal"
    if layout_mode ~= "compact" and layout_mode ~= "normal" and layout_mode ~= "spacious" then
        layout_mode = "normal"
    end
    local is_compact  = (layout_mode == "compact")
    local is_spacious = (layout_mode == "spacious")

    local st = {
        min = adapter.get_min(powerd),
        max = adapter.get_max(powerd),
        cur = adapter.get_cur(powerd),
    }

    local ok_nt, NeoTheme = pcall(require, "common/neo_theme")
    local th = (ok_nt and NeoTheme and NeoTheme.get) and NeoTheme.get() or nil
    -- Pure white card background ensures 100% clean A2/fast e-ink erasing (zero number overlap)
    local card_bg  = Blitbuffer.COLOR_WHITE
    local border_c = (th and th.border_color) or Blitbuffer.COLOR_DARK_GRAY
    local text_c   = (th and th.text_color) or Blitbuffer.COLOR_BLACK

    local title_face
    if is_compact then
        title_face = (ok_nt and NeoTheme and NeoTheme.getFace) and NeoTheme.getFace(15) or medium_font
    elseif is_spacious then
        title_face = medium_font
    else
        title_face = (ok_nt and NeoTheme and NeoTheme.getFace) and NeoTheme.getFace(16) or medium_font
    end

    local prefix_text = is_compact and adapter.title or (adapter.title .. ": ")
    local drag_prefix = TextWidget:new{ text = prefix_text, face = title_face, fgcolor = text_c, bold = true }
    local drag_prefix_w
    if is_compact then
        drag_prefix_w = opts.compact_prefix_w or math.min(Screen:scaleBySize(96), drag_prefix:getSize().w + Screen:scaleBySize(6))
    else
        drag_prefix_w = drag_prefix:getSize().w
    end
    local last_num_str = tostring(st.cur)
    local drag_num = TextWidget:new{ text = last_num_str, face = title_face, fgcolor = text_c, bold = true }
    local max_sample_str = tostring(math.max(100, st.max or 100))
    local max_num_sample = TextWidget:new{ text = max_sample_str, face = title_face, bold = true }
    local drag_max_num_w = max_num_sample:getSize().w + Screen:scaleBySize(4)
    max_num_sample:free()
    local drag_ref_w = drag_prefix_w + drag_max_num_w
    local label_h = math.max(drag_prefix:getSize().h, drag_num:getSize().h)
    local num_box = LeftContainer:new{
        dimen = Geom:new{ w = drag_max_num_w, h = label_h },
        drag_num,
    }
    -- Capture exact painted coordinates so fast-mode partial redraws never drift or overlap
    local orig_num_paint = num_box.paintTo
    num_box.paintTo = function(self, bb, x, y)
        self._paint_x = x
        self._paint_y = y
        return orig_num_paint(self, bb, x, y)
    end

    local card_pad_h = is_spacious and Screen:scaleBySize(12) or Screen:scaleBySize(10)
    local card_pad_v = is_compact and Screen:scaleBySize(3)
        or (is_spacious and Screen:scaleBySize(10) or Screen:scaleBySize(6))
    local card_radius = is_spacious and Screen:scaleBySize(14) or Screen:scaleBySize(12)
    local card_inner_w = inner_width - (card_pad_h * 2) - 2

    local btn_w_eff, gap_eff, eff_slider_w
    if is_compact then
        btn_w_eff = math.min(small_btn_width, Screen:scaleBySize(34))
        gap_eff = math.min(slider_gap, Screen:scaleBySize(6))
        local extra_mm = opts.show_min_max and (cap_label_w * 2 + Screen:scaleBySize(4)) or 0
        local avail_sl_w = card_inner_w - drag_prefix_w - drag_max_num_w - (btn_w_eff * 2) - (gap_eff * 4) - extra_mm
        eff_slider_w = math.max(Screen:scaleBySize(110), math.min(slider_width, avail_sl_w))
    else
        btn_w_eff = math.min(small_btn_width, Screen:scaleBySize(44))
        gap_eff = slider_gap
        local extra_mm = opts.show_min_max and (cap_label_w * 2 + Screen:scaleBySize(4)) or 0
        local avail_sl_w = card_inner_w - (btn_w_eff * 2) - (gap_eff * 2) - extra_mm
        eff_slider_w = math.max(Screen:scaleBySize(140), math.min(slider_width, avail_sl_w))
    end

    local progress = NeoSlider:new{
        width         = eff_slider_w,
        value         = st.cur,
        value_min     = st.min,
        value_max     = st.max,
        knob_bg_color = card_bg,
        show_parent   = show_parent,
        style         = opts.slider_style,
    }

    local slider_row
    local disposed = false

    local sync_scheduled = false
    local function syncPowerdState()
        sync_scheduled = false
        if powerd.updateResumeFrontlightState then
            powerd:updateResumeFrontlightState()
        end
        if powerd.stateChanged then
            powerd:stateChanged()
        end
    end

    local function scheduleStateSync()
        if sync_scheduled then
            UIManager:unschedule(syncPowerdState)
        end
        sync_scheduled = true
        UIManager:scheduleIn(0.25, syncPowerdState)
    end

    local function setHwQuiet(v)
        local orig_sc = powerd.stateChanged
        local orig_ur = powerd.updateResumeFrontlightState
        powerd.stateChanged = noop
        powerd.updateResumeFrontlightState = noop
        pcall(adapter.set_hw, powerd, v)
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
        progress:setValue(st.cur)
        local cur_str = tostring(st.cur)
        local num_changed = (cur_str ~= last_num_str)
        if num_changed then
            last_num_str = cur_str
            drag_num:setText(cur_str)
        end
        if progress.dimen and progress.dimen.x and progress.dimen.w and progress.dimen.w > 0 and Screen and Screen.bb then
            local sx = progress.dimen.x
            local sy = progress.dimen.y
            local sw = progress.dimen.w
            local sh = progress.dimen.h
            local s_dirty = (mode == "fast") and progress:consumeDirtyDimen() or progress.dimen
            progress:paintTo(Screen.bb, sx, sy)

            local num_x = num_box._paint_x
            local label_y = num_box._paint_y
            if not (num_x and label_y) then
                if num_box.dimen and num_box.dimen.x and num_box.dimen.y then
                    num_x   = num_box.dimen.x
                    label_y = num_box.dimen.y
                else
                    local row_h = slider_row and slider_row:getSize().h or sh
                    local row_top = sy - math.floor((row_h - sh) / 2)
                    label_y = row_top - label_h
                    num_x   = sx + math.floor((sw - drag_ref_w) / 2) + drag_prefix_w
                end
            end

            if num_changed or mode ~= "fast" then
                Screen.bb:paintRect(num_x, label_y, drag_max_num_w, label_h, card_bg)
                drag_num:paintTo(Screen.bb, num_x, label_y)
                if is_compact then
                    UIManager:setDirty(nil, mode or "fast", s_dirty)
                    UIManager:setDirty(nil, mode or "fast", Geom:new{
                        x = num_x,
                        y = label_y,
                        w = drag_max_num_w,
                        h = label_h,
                    })
                else
                    local x0 = math.min(s_dirty.x, num_x)
                    local x1 = math.max(s_dirty.x + s_dirty.w, num_x + drag_max_num_w)
                    local y0 = math.min(sy, label_y)
                    local y1 = math.max(sy + sh, label_y + label_h)
                    UIManager:setDirty(nil, mode or "fast", Geom:new{
                        x = x0,
                        y = y0,
                        w = x1 - x0,
                        h = y1 - y0,
                    })
                end
            else
                UIManager:setDirty(nil, mode or "fast", s_dirty)
            end
        else
            UIManager:setDirty(show_parent, "ui", touch_menu.dimen)
        end
    end

    local function paintTail()
        paintNow(pending_mode)
    end

    local function updateSliderAndLabel(mode, immediate)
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

    local function setValue(v)
        v = math.max(st.min, math.min(st.max, v))
        if v == st.cur and not (adapter.allow_repeat_min and v == st.min) then
            return
        end
        st.cur = v
        if st.cur > st.min then st.prev_non_min = st.cur end
        applyHw(v, true)
        updateSliderAndLabel("fast", true)
        scheduleStateSync()
    end

    st.prev_non_min = st.cur > st.min and st.cur or math.min(st.max, st.min + 1)

    progress.on_change = function(v)
        local is_dragging = progress._dragging
        if v ~= st.cur then
            st.cur = v
            if st.cur > st.min then st.prev_non_min = st.cur end
            applyHw(v, not is_dragging)
        elseif not is_dragging then
            applyHw(st.cur, true)
        end
        if is_dragging then
            if sync_scheduled then
                UIManager:unschedule(syncPowerdState)
                sync_scheduled = false
            end
            updateSliderAndLabel("fast", false)
        else
            updateSliderAndLabel("ui", true)
            scheduleStateSync()
        end
    end

    local font_name = library_font.getFontName()
    local minus_btn = Button:new{
        text           = "−",
        text_font_face = font_name,
        text_font_size = is_compact and math.min(small_btn_size, 18) or small_btn_size,
        text_font_bold = true,
        width          = btn_w_eff,
        bordersize     = 0,
        show_parent    = show_parent,
        callback       = function() setValue(st.cur - 1) end,
    }
    local plus_btn = Button:new{
        text           = "＋",
        text_font_face = font_name,
        text_font_size = is_compact and math.min(small_btn_size, 18) or small_btn_size,
        text_font_bold = true,
        width          = btn_w_eff,
        bordersize     = 0,
        show_parent    = show_parent,
        callback       = function() setValue(st.cur + 1) end,
    }

    local cap_h = label_h
    local min_btn, max_btn
    if opts.show_min_max then
        min_btn = Button:new{
            text           = "min",
            text_font_face = font_name,
            text_font_size = 12,
            text_font_bold = false,
            width          = cap_label_w,
            bordersize     = 0,
            show_parent    = show_parent,
            callback       = function() setValue(st.min) end,
        }
        max_btn = Button:new{
            text           = "max",
            text_font_face = font_name,
            text_font_size = 12,
            text_font_bold = false,
            width          = cap_label_w,
            bordersize     = 0,
            show_parent    = show_parent,
            callback       = function() setValue(st.max) end,
        }
        cap_h = math.max(label_h, min_btn:getSize().h)
    end

    suppressButtonFlash(minus_btn)
    suppressButtonFlash(plus_btn)
    if minus_btn.frame then minus_btn.frame.background = card_bg end
    if plus_btn.frame then plus_btn.frame.background = card_bg end
    if opts.show_min_max then
        suppressButtonFlash(min_btn)
        suppressButtonFlash(max_btn)
        if min_btn and min_btn.frame then min_btn.frame.background = card_bg end
        if max_btn and max_btn.frame then max_btn.frame.background = card_bg end
    end

    local card_content
    if is_compact then
        -- Compact single-row modern card: [Title]  [min]  −  [Slider]  +  [max]  [Value]
        local row_items = { align = "center" }
        table.insert(row_items, LeftContainer:new{
            dimen = Geom:new{ w = drag_prefix_w, h = label_h },
            drag_prefix,
        })
        table.insert(row_items, HorizontalSpan:new{ width = gap_eff })
        if opts.show_min_max then
            table.insert(row_items, CenterContainer:new{
                dimen = Geom:new{ w = cap_label_w, h = cap_h },
                min_btn,
            })
            table.insert(row_items, HorizontalSpan:new{ width = Screen:scaleBySize(2) })
        end
        table.insert(row_items, minus_btn)
        table.insert(row_items, HorizontalSpan:new{ width = gap_eff })
        table.insert(row_items, progress)
        table.insert(row_items, HorizontalSpan:new{ width = gap_eff })
        table.insert(row_items, plus_btn)
        if opts.show_min_max then
            table.insert(row_items, HorizontalSpan:new{ width = Screen:scaleBySize(2) })
            table.insert(row_items, CenterContainer:new{
                dimen = Geom:new{ w = cap_label_w, h = cap_h },
                max_btn,
            })
        end
        table.insert(row_items, HorizontalSpan:new{ width = gap_eff })
        table.insert(row_items, num_box)
        slider_row = HorizontalGroup:new(row_items)
        card_content = slider_row
    else
        -- Normal & Spacious modern 2-row card: centered title + value above full-width slider row
        local label_group = HorizontalGroup:new{
            drag_prefix,
            num_box,
        }
        local cap_row = CenterContainer:new{
            dimen = Geom:new{ w = card_inner_w, h = label_h },
            label_group,
        }
        local row_items = { align = "center" }
        if opts.show_min_max then
            table.insert(row_items, CenterContainer:new{
                dimen = Geom:new{ w = cap_label_w, h = cap_h },
                min_btn,
            })
            table.insert(row_items, HorizontalSpan:new{ width = Screen:scaleBySize(2) })
        end
        table.insert(row_items, minus_btn)
        table.insert(row_items, HorizontalSpan:new{ width = gap_eff })
        table.insert(row_items, progress)
        table.insert(row_items, HorizontalSpan:new{ width = gap_eff })
        table.insert(row_items, plus_btn)
        if opts.show_min_max then
            table.insert(row_items, HorizontalSpan:new{ width = Screen:scaleBySize(2) })
            table.insert(row_items, CenterContainer:new{
                dimen = Geom:new{ w = cap_label_w, h = cap_h },
                max_btn,
            })
        end
        slider_row = HorizontalGroup:new(row_items)
        card_content = VerticalGroup:new{
            align = "center",
            cap_row,
            VerticalSpan:new{ width = is_spacious and Screen:scaleBySize(4) or Screen:scaleBySize(1) },
            slider_row,
        }
    end

    local function cleanup()
        disposed = true
        if tail_scheduled then
            UIManager:unschedule(paintTail)
            tail_scheduled = false
        end
        if hw_tail_scheduled then
            UIManager:unschedule(flushHw)
            hw_tail_scheduled = false
            setHwQuiet(st.cur)
        end
        if sync_scheduled then
            UIManager:unschedule(syncPowerdState)
            sync_scheduled = false
            syncPowerdState()
        end
    end

    refs[adapter.ref_progress] = progress
    refs[adapter.ref_state]    = st
    refs[adapter.ref_setter]   = setValue
    table.insert(refs.sliders, { slider = progress })
    refs.cleanups = refs.cleanups or {}
    table.insert(refs.cleanups, cleanup)

    local card = FrameContainer:new{
        width          = inner_width,
        radius         = card_radius,
        bordersize     = 1,
        color          = border_c,
        background     = card_bg,
        padding        = 0,
        padding_left   = card_pad_h,
        padding_right  = card_pad_h,
        padding_top    = card_pad_v,
        padding_bottom = card_pad_v,
        card_content,
    }

    local top_sp = is_compact and Screen:scaleBySize(3)
        or (is_spacious and Screen:scaleBySize(8) or Screen:scaleBySize(4))
    local bot_sp = is_compact and Screen:scaleBySize(2)
        or (is_spacious and Screen:scaleBySize(4) or Screen:scaleBySize(2))

    local group = VerticalGroup:new{ align = "center" }
    table.insert(group, VerticalSpan:new{ width = top_sp })
    table.insert(group, card)
    table.insert(group, VerticalSpan:new{ width = bot_sp })
    return group
end

return build_light_slider
