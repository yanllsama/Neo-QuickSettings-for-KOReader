local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local Font            = require("ui/font")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local IconWidget      = require("ui/widget/iconwidget")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local LineWidget      = require("ui/widget/linewidget")
local TextWidget      = require("ui/widget/textwidget")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local Screen          = Device.screen

local ok_nt, NeoTheme = pcall(require, "common/neo_theme")
if not ok_nt then NeoTheme = nil end
local ok_vs, NeoVSlider = pcall(require, "common/neo_vslider")
if not ok_vs then NeoVSlider = nil end
local ok_wdg, NeoWidgets = pcall(require, "common/neo_widgets")
if not ok_wdg then NeoWidgets = nil end

-- Lightweight exact-position canvas so 1x3 vertical sliders sit cleanly alongside 3 rows of icons
local FreeGridCanvas = {}
FreeGridCanvas.__index = FreeGridCanvas
function FreeGridCanvas:new(o)
    local obj = setmetatable(o or {}, self)
    obj.items = obj.items or {}
    obj.dimen = Geom:new{ w = obj.width or 0, h = obj.height or 0 }
    return obj
end
function FreeGridCanvas:getSize()
    return self.dimen
end
function FreeGridCanvas:handleEvent(_event)
    return false
end
function FreeGridCanvas:paintTo(bb, x, y)
    self.dimen.x = x
    self.dimen.y = y
    for i = 1, #self.items do
        local it = self.items[i]
        if it.widget and it.widget.paintTo then
            it.widget:paintTo(bb, x + it.dx, y + it.dy)
        end
    end
end

local M = {}

local LAYOUT_LIST = {
    { id = "classic",         name = "Classic (Default)",        locked = true },
    { id = "clean_dashboard", name = "Clean Dashboard" },
    { id = "reading_hub",     name = "Reading Hub" },
    { id = "compact_cards",   name = "Compact Cards" },
}

local THEME_PRESETS = {
    classic         = { widgets = {}, wide_n = 0, group_n = 0 },
    clean_dashboard = { widgets = { clock_battery = true, daily_stats = true }, wide_n = 0, group_n = 0 },
    reading_hub     = { widgets = { current_book = true, daily_stats = true, timer = true }, wide_n = 0, group_n = 0 },
    compact_cards   = { widgets = { last_highlight = true, clock_battery = true, timer = true }, wide_n = 0, group_n = 0 },
}

-- Hand-crafted, zero-gap symmetrical 2D blueprint coordinates for each ready-made theme
local function buildPresetCoords(layout_id, cols, has_vslider)
    local eff_cols = has_vslider and math.max(4, cols - 2) or cols
    local left_w = math.min(4, math.max(2, math.floor(eff_cols / 2)))
    local right_w = math.max(2, eff_cols - left_w)
    local rc = left_w + 1

    if layout_id == "clean_dashboard" or layout_id == "minimal_clean" or layout_id == "ios_cc" then
        return {
            __wdg_clock_battery = { r = 1, c = 1,  span = left_w,  row_span = 1 },
            __wdg_daily_stats   = { r = 1, c = rc, span = right_w, row_span = 1 },
        }
    elseif layout_id == "reading_hub" or layout_id == "bento_tablet" or layout_id == "futuristic_hud" then
        return {
            __wdg_current_book = { r = 1, c = 1,  span = left_w,  row_span = 2 },
            __wdg_daily_stats  = { r = 1, c = rc, span = right_w, row_span = 1 },
            __wdg_timer        = { r = 2, c = rc, span = right_w, row_span = 1 },
        }
    elseif layout_id == "compact_cards" or layout_id == "oneui_deck" or layout_id == "retro_os" or layout_id == "minimal_simple" then
        return {
            __wdg_last_highlight = { r = 1, c = 1,  span = left_w,  row_span = 2 },
            __wdg_clock_battery  = { r = 1, c = rc, span = right_w, row_span = 1 },
            __wdg_timer          = { r = 2, c = rc, span = right_w, row_span = 1 },
        }
    end
    return nil
end

function M.listLayouts()
    return LAYOUT_LIST
end

function M.getPresetWidgets(layout_id)
    local p = THEME_PRESETS[layout_id] or THEME_PRESETS.classic
    local copy = {}
    for k, v in pairs(p.widgets) do
        if v then copy[k] = true end
    end
    return copy
end

local function getSpan(wide_map, id, _is_widget)
    local v = wide_map and wide_map[id]
    if v == true then return 2 end
    local n = tonumber(v) or 1
    if n < 1 then return 1 elseif n > 10 then return 10 end
    return math.floor(n)
end

local function getRowSpan(tall_map, id, is_vslider)
    local v = tall_map and tall_map[id]
    local n = tonumber(v)
    if is_vslider then
        n = n or 3
        if n < 2 then return 2 elseif n > 4 then return 4 end
        return math.floor(n)
    end
    n = n or 1
    if n < 1 then return 1 elseif n > 4 then return 4 end
    return math.floor(n)
end

local function normalizeGroups(groups_arr, legacy_group_map)
    local out = {}
    if type(groups_arr) == "table" and #groups_arr > 0 then
        for _i, g in ipairs(groups_arr) do
            if type(g) == "table" and #g >= 2 then
                local clean = {}
                for _i, id in ipairs(g) do
                    if type(id) == "string" and #clean < 6 then
                        table.insert(clean, id)
                    end
                end
                if #clean >= 2 then
                    table.insert(out, clean)
                end
            end
        end
    elseif type(legacy_group_map) == "table" and next(legacy_group_map) ~= nil then
        local clean = {}
        for id, flag in pairs(legacy_group_map) do
            if flag and #clean < 6 then
                table.insert(clean, id)
            end
        end
        if #clean >= 2 then
            table.insert(out, clean)
        end
    end
    return out
end

local function draftIndexOf(draft, id)
    if type(draft) ~= "table" then return nil end
    for i, did in ipairs(draft) do
        if did == id then return i end
    end
    return nil
end

-- ============================================================================
-- TILE BUILDERS
-- ============================================================================
local function makeIconWidget(resolveIcon, icon_name, size, active, dim, allow_invert)
    local icon_path = resolveIcon(icon_name)
    local should_invert = active and allow_invert
    local icon_w = IconWidget:new{
        file   = icon_path or nil,
        icon   = (not icon_path) and icon_name or nil,
        width  = size,
        height = size,
        alpha  = not should_invert,
        dim    = dim or nil,
    }
    if should_invert then
        icon_w:_render()
        if icon_w._bb then
            local orig_bb = icon_w._bb
            local bb_copy = orig_bb:copy()
            bb_copy:invertRect(0, 0, bb_copy:getWidth(), bb_copy:getHeight())
            if icon_w._bb_disposable then orig_bb:free() end
            icon_w._bb = bb_copy
            icon_w._bb_disposable = true
        end
    end
    return icon_w
end

local function makeHeroTile(ctx, entry, tile_w, tile_h, radius, border_sz)
    local def = entry.def
    local label_text = ctx.getLabel(entry)
    local active = ctx.isActive(entry)
    local disabled = ctx.isDisabled(entry)
    local icon_name = ctx.getIcon(entry)
    local th = ctx.theme
    local use_color = ctx.use_color_active

    local ico_sz = math.max(Screen:scaleBySize(24), math.floor(tile_h * math.min(0.72, ctx.icon_scale or 0.65)))
    local icon_w = makeIconWidget(ctx.resolveIcon, icon_name, ico_sz, active and not disabled, disabled, not use_color)

    local bg = (active and not disabled)
        and (use_color and th.dim_bg or th.accent_color)
        or th.card_bg
    local fg = (active and not disabled and not use_color) and th.accent_text or th.text_color
    local brd_c = (active and not disabled) and th.accent_color or th.border_color
    local eff_brd = border_sz

    local draft_idx = ctx.edit_mode and draftIndexOf(ctx.edit_group_draft, entry.id) or nil
    if ctx.edit_mode then
        local is_sel = (ctx.edit_selected_id == entry.id)
        if draft_idx or is_sel then
            bg = th.dim_bg
            fg = th.text_color
            brd_c = th.accent_color
            eff_brd = Screen:scaleBySize(3)
        end
    end

    local disp_label = draft_idx and (tostring(draft_idx) .. ". " .. label_text) or label_text
    local tw = TextWidget:new{
        text      = disp_label,
        face      = ctx.hero_font,
        fgcolor   = fg,
        bold      = (active and not disabled) or (ctx.edit_mode and (draft_idx or ctx.edit_selected_id == entry.id)),
        max_width = math.max(Screen:scaleBySize(40), tile_w - ico_sz - Screen:scaleBySize(26)),
    }

    local inner = HorizontalGroup:new{
        align = "center",
        HorizontalSpan:new{ width = Screen:scaleBySize(10) },
        icon_w,
        HorizontalSpan:new{ width = Screen:scaleBySize(10) },
        tw,
    }

    local box = FrameContainer:new{
        width      = tile_w,
        height     = tile_h,
        radius     = radius,
        bordersize = eff_brd,
        color      = brd_c,
        background = bg,
        padding    = 0,
        LeftContainer:new{
            dimen = Geom:new{ w = tile_w - eff_brd * 2, h = tile_h - eff_brd * 2 },
            inner,
        },
    }

    ctx.registerButton(box, box, def, disabled, entry.id)
    return box
end

local function makeTile(ctx, entry, btn_w, btn_h, radius, border_sz, show_label, is_retro)
    local def = entry.def
    local label_text = ctx.getLabel(entry)
    local active = ctx.isActive(entry)
    local disabled = ctx.isDisabled(entry)
    local icon_name = ctx.getIcon(entry)
    local th = ctx.theme
    local use_color = ctx.use_color_active

    local inner_min = math.max(12, math.min(btn_w, btn_h) - border_sz * 2 - 2)
    local ico_sz = math.min(inner_min, math.floor(math.min(btn_w, btn_h) * ctx.icon_scale))
    local icon_w = makeIconWidget(ctx.resolveIcon, icon_name, ico_sz, active and not disabled, disabled, not use_color)

    local bg
    if active and not disabled then
        bg = use_color and th.dim_bg or th.accent_color
    elseif disabled then
        bg = th.dim_bg
    else
        bg = (border_sz == 0) and nil or th.card_bg
    end
    local brd_c = (active and not disabled) and th.accent_color or th.border_color
    local eff_brd = (active and not disabled and use_color) and math.max(Screen:scaleBySize(2), border_sz) or border_sz

    local draft_idx = ctx.edit_mode and draftIndexOf(ctx.edit_group_draft, entry.id) or nil
    if ctx.edit_mode then
        if draft_idx or ctx.edit_selected_id == entry.id then
            bg = th.dim_bg
            brd_c = th.accent_color
            eff_brd = Screen:scaleBySize(3)
        elseif eff_brd == 0 then
            eff_brd = 1
            brd_c = th.subtle_border
        end
    end

    local tile_box = FrameContainer:new{
        width      = btn_w,
        height     = btn_h,
        radius     = radius,
        bordersize = eff_brd,
        color      = brd_c,
        background = bg,
        padding    = 0,
        CenterContainer:new{
            dimen = Geom:new{ w = btn_w - eff_brd * 2, h = btn_h - eff_brd * 2 },
            icon_w,
        },
    }

    local visual = tile_box
    if is_retro then
        visual = FrameContainer:new{
            bordersize     = 0,
            padding        = 0,
            padding_right  = Screen:scaleBySize(2),
            padding_bottom = Screen:scaleBySize(2),
            background     = th.border_color,
            tile_box,
        }
    end

    local label_w = nil
    local disp_label = draft_idx and ("[" .. tostring(draft_idx) .. "] " .. label_text) or label_text
    if (show_label and ctx.show_labels) or draft_idx then
        label_w = TextWidget:new{
            text      = disp_label,
            face      = ctx.label_font,
            fgcolor   = th.text_color,
            bold      = (draft_idx ~= nil),
            max_width = btn_w + Screen:scaleBySize(4),
        }
    end

    local group = VerticalGroup:new{
        align = "center",
        visual,
        label_w and VerticalSpan:new{ width = Screen:scaleBySize(2) } or nil,
        label_w,
    }
    ctx.registerButton(group, tile_box, def, disabled, entry.id)
    return group
end

local makeGridRows

local function buildGroupCard(ctx, g_entries, card_w, radius, border_sz, is_retro)
    local th = ctx.theme
    local cpad = Screen:scaleBySize(6)
    local brd = 1
    local max_sp = 1
    local total_u = 0
    for _i, ge in ipairs(g_entries) do
        local sp = getSpan(ctx.wide_buttons, ge.id)
        if sp > max_sp then max_sp = sp end
        total_u = total_u + sp
    end
    local gcols = math.max(max_sp, (total_u <= 2) and 2 or ((total_u <= 4) and 2 or 3))
    local card_inner_w = math.max(Screen:scaleBySize(80), card_w - cpad * 2 - brd * 2)
    local tile_sz = math.min(Screen:scaleBySize(56), math.floor((card_inner_w - Screen:scaleBySize(6) * (gcols - 1)) / gcols))
    tile_sz = math.max(Screen:scaleBySize(36), tile_sz)
    local inner_grid = makeGridRows(ctx, g_entries, gcols, card_inner_w, tile_sz, radius, border_sz, false, is_retro, true, false)
    return FrameContainer:new{
        width      = card_w,
        radius     = is_retro and 0 or Screen:scaleBySize(12),
        bordersize = brd,
        color      = th.border_color,
        background = th.card_bg,
        padding    = cpad,
        inner_grid,
    }
end

makeGridRows = function(ctx, entries, cols, avail_w, max_btn_sz, radius, border_sz, show_label, is_retro, use_spans, allow_free_grid)
    local vg = VerticalGroup:new{ align = "center" }
    local gap = (cols >= 9) and Screen:scaleBySize(4) or Screen:scaleBySize(6)
    local total_units = 0
    local has_vslider = false
    local has_tall_item = false
    local max_item_rsp = 1
    for _i, e in ipairs(entries) do
        local sp = (e.is_group or e.is_widget) and math.min(cols, e.span or 2)
            or (use_spans and math.min(cols, getSpan(ctx.wide_buttons, e.id)) or 1)
        local rsp = (e.is_group or e.is_widget) and (e.row_span or 1)
            or (e.is_vslider and getRowSpan(ctx.tall_buttons, e.id, true) or getRowSpan(ctx.tall_buttons, e.id, false))
        if e.is_vslider or e.is_widget then has_vslider = true end
        if rsp > 1 then has_tall_item = true end
        if rsp > max_item_rsp then max_item_rsp = rsp end
        total_units = total_units + sp * rsp
    end
    local rows_needed = math.max(max_item_rsp, math.ceil(total_units / cols))
    local use_free_grid = allow_free_grid and (has_vslider or has_tall_item or ctx.edit_mode or (type(ctx.grid_pos) == "table" and next(ctx.grid_pos) ~= nil))

    -- Build 2D cell matrix when Free Grid is active
    if use_free_grid then
        local gpos = ctx.grid_pos or {}
        local cell_map = {} -- cell_map[r][c] = { entry=e, span=sp, row_span=rsp, is_head=true } or { occupied=true }
        local max_r = rows_needed

        local function canPlace(r, c, sp, rsp)
            rsp = rsp or 1
            if r < 1 or c < 1 or (c + sp - 1) > cols then return false end
            for rr = r, r + rsp - 1 do
                local rm = cell_map[rr]
                if rm then
                    for k = c, c + sp - 1 do
                        if rm[k] then return false end
                    end
                end
            end
            return true
        end

        local function occupy(r, c, sp, rsp, entry)
            rsp = rsp or 1
            for rr = r, r + rsp - 1 do
                cell_map[rr] = cell_map[rr] or {}
                for k = c, c + sp - 1 do
                    if rr == r and k == c then
                        cell_map[rr][k] = { entry = entry, span = sp, row_span = rsp, is_head = true }
                    else
                        cell_map[rr][k] = { occupied = true, head_id = entry.id }
                    end
                end
            end
            if (r + rsp - 1) > max_r then max_r = r + rsp - 1 end
        end

        -- First pass: place entries that already have valid saved (r, c) coordinates
        local unplaced = {}
        local unplaced_vsl = {}
        for _i, entry in ipairs(entries) do
            local sp = (entry.is_group or entry.is_widget) and math.min(cols, entry.span or 2)
                or (use_spans and math.min(cols, getSpan(ctx.wide_buttons, entry.id)) or 1)
            local rsp = (entry.is_group or entry.is_widget) and (entry.row_span or 1)
                or (entry.is_vslider and getRowSpan(ctx.tall_buttons, entry.id, true) or getRowSpan(ctx.tall_buttons, entry.id, false))
            local p = gpos[entry.id]
            if p and p.r and p.c and canPlace(p.r, p.c, sp, rsp) then
                occupy(p.r, p.c, sp, rsp, entry)
            elseif entry.is_vslider then
                table.insert(unplaced_vsl, { entry = entry, span = sp, row_span = rsp })
            else
                table.insert(unplaced, { entry = entry, span = sp, row_span = rsp })
            end
        end

        -- Place unplaced 1x3 vertical sliders on the rightmost columns by default
        for idx, item in ipairs(unplaced_vsl) do
            local placed = false
            local pref_c = math.max(1, cols - (#unplaced_vsl - idx))
            if canPlace(1, pref_c, item.span, item.row_span) then
                occupy(1, pref_c, item.span, item.row_span, item.entry)
                if ctx.grid_pos then ctx.grid_pos[item.entry.id] = { r = 1, c = pref_c } end
                placed = true
            end
            if not placed then
                for r = 1, max_r + 2 do
                    for c = cols - item.span + 1, 1, -1 do
                        if canPlace(r, c, item.span, item.row_span) then
                            occupy(r, c, item.span, item.row_span, item.entry)
                            if ctx.grid_pos then ctx.grid_pos[item.entry.id] = { r = r, c = c } end
                            placed = true
                            break
                        end
                    end
                    if placed then break end
                end
            end
        end

        -- Second pass: auto-place remaining entries into the first free slot
        for _i, item in ipairs(unplaced) do
            local placed = false
            for r = 1, max_r + 4 do
                for c = 1, cols - item.span + 1 do
                    if canPlace(r, c, item.span, item.row_span) then
                        occupy(r, c, item.span, item.row_span, item.entry)
                        if ctx.grid_pos then
                            ctx.grid_pos[item.entry.id] = { r = r, c = c }
                        end
                        placed = true
                        break
                    end
                end
                if placed then break end
            end
        end

        -- In Edit Mode, show 1 extra empty row (up to 4 rows total) so user can drag anywhere freely
        local display_rows = max_r
        if ctx.edit_mode and display_rows < 4 then
            display_rows = display_rows + 1
        end

        local cap_sz = max_btn_sz or ctx.default_btn_size or Screen:scaleBySize(64)
        if display_rows >= 4 then
            cap_sz = math.min(cap_sz, math.floor(cap_sz * 0.85))
        elseif display_rows == 3 then
            cap_sz = math.min(cap_sz, math.floor(cap_sz * 0.92))
        end
        local btn_w = math.min(cap_sz, math.floor((avail_w - gap * (cols - 1)) / cols))
        local btn_h = btn_w
        local th = ctx.theme
        local slot_face = NeoTheme and NeoTheme.getFace(16) or Font:getFace("smallinfofont", 16)
        local row_h_est = (show_label and ctx.show_labels) and (btn_h + Screen:scaleBySize(22)) or btn_h
        local row_gap = Screen:scaleBySize(6)

        -- Use exact 2D FreeGridCanvas whenever multi-row vertical sliders or tall buttons are present
        if has_vslider or has_tall_item then
            local total_w = cols * btn_w + (cols - 1) * gap
            local total_h = display_rows * row_h_est + math.max(0, display_rows - 1) * row_gap
            local canvas_items = {}
            for r = 1, display_rows do
                for c = 1, cols do
                    local cell = cell_map[r] and cell_map[r][c]
                    local dx = (c - 1) * (btn_w + gap)
                    local dy = (r - 1) * (row_h_est + row_gap)
                    if cell and cell.is_head then
                        local sp = cell.span
                        local rsp = cell.row_span or 1
                        local rad = (radius == "circle") and math.floor(btn_w / 2) or radius
                        local tile
                        if cell.entry.is_vslider and NeoVSlider then
                            local vsl_h = rsp * row_h_est + (rsp - 1) * row_gap
                            tile = NeoVSlider.buildGridWidget(cell.entry.vslider_kind, {
                                width       = btn_w,
                                height      = vsl_h,
                                vstyle      = ctx.vslider_style or "ios_capsule",
                                powerd      = ctx.powerd,
                                refs        = ctx.refs,
                                show_parent = ctx.show_parent,
                                edit_mode   = ctx.edit_mode,
                                selected    = (ctx.edit_mode and ctx.edit_selected_id == cell.entry.id),
                                theme       = th,
                            })
                            if ctx.edit_mode then
                                ctx.registerButton(tile, tile, {}, false, cell.entry.id)
                            end
                        elseif cell.entry.is_widget and NeoWidgets then
                            local wdg_w = sp * btn_w + (sp - 1) * gap
                            local wdg_h = rsp * row_h_est + (rsp - 1) * row_gap
                            local wcard, wtap, wswipe = NeoWidgets.buildWidget(cell.entry.id, wdg_w, wdg_h, ctx)
                            tile = wcard
                            if tile then
                                if ctx.edit_mode then
                                    ctx.registerButton(tile, tile, {}, false, cell.entry.id)
                                else
                                    if wtap and ctx.registerWidgetTap then
                                        ctx.registerWidgetTap(tile, wtap)
                                    end
                                    if wswipe and ctx.registerWidgetSwipe then
                                        ctx.registerWidgetSwipe(tile, wswipe)
                                    end
                                end
                            end
                        elseif cell.entry.is_group then
                            local grp_w = sp * btn_w + (sp - 1) * gap
                            tile = buildGroupCard(ctx, cell.entry.entries, grp_w, rad, border_sz, is_retro)
                        elseif sp >= 2 then
                            local tile_w = sp * btn_w + (sp - 1) * gap
                            local tile_h = (rsp >= 2) and (rsp * row_h_est + (rsp - 1) * row_gap) or btn_h
                            tile = makeHeroTile(ctx, cell.entry, tile_w, tile_h, math.min(rad, Screen:scaleBySize(14)), border_sz)
                        else
                            local lbl_extra = (show_label and ctx.show_labels) and Screen:scaleBySize(22) or 0
                            local tile_h = (rsp >= 2) and math.max(btn_h, rsp * row_h_est + (rsp - 1) * row_gap - lbl_extra) or btn_h
                            local eff_rad = (rsp >= 2 and radius == "circle") and Screen:scaleBySize(16) or rad
                            tile = makeTile(ctx, cell.entry, btn_w, tile_h, eff_rad, border_sz, show_label, is_retro)
                        end
                        if tile then
                            table.insert(canvas_items, { widget = tile, dx = dx, dy = dy })
                            if ctx.registerGridCell then
                                ctx.registerGridCell(r, c, cell.entry.id, tile, sp)
                            end
                        end
                    elseif not (cell and cell.occupied) and ctx.edit_mode then
                        local empty_box = FrameContainer:new{
                            width      = btn_w,
                            height     = btn_h,
                            radius     = (radius == "circle") and math.floor(btn_w / 2) or math.min(radius or 0, Screen:scaleBySize(10)),
                            bordersize = 1,
                            color      = th.subtle_border,
                            background = th.window_bg,
                            padding    = 0,
                            CenterContainer:new{
                                dimen = Geom:new{ w = math.max(1, btn_w - 2), h = math.max(1, btn_h - 2) },
                                TextWidget:new{ text = "+", face = slot_face, fgcolor = th.text_muted },
                            },
                        }
                        table.insert(canvas_items, { widget = empty_box, dx = dx, dy = dy })
                        if ctx.registerGridCell then
                            ctx.registerGridCell(r, c, nil, empty_box, 1)
                        end
                    end
                end
            end
            return FreeGridCanvas:new{ width = total_w, height = total_h, items = canvas_items }
        end

        for r = 1, display_rows do
            local row = HorizontalGroup:new{ align = "top" }
            local c = 1
            while c <= cols do
                local cell = cell_map[r] and cell_map[r][c]
                if cell and cell.is_head then
                    local sp = cell.span
                    local rad = (radius == "circle") and math.floor(btn_w / 2) or radius
                    local tile
                    if cell.entry.is_group then
                        local grp_w = sp * btn_w + (sp - 1) * gap
                        tile = buildGroupCard(ctx, cell.entry.entries, grp_w, rad, border_sz, is_retro)
                    elseif sp >= 2 then
                        local tile_w = sp * btn_w + (sp - 1) * gap
                        tile = makeHeroTile(ctx, cell.entry, tile_w, btn_h, math.min(rad, Screen:scaleBySize(14)), border_sz)
                    else
                        tile = makeTile(ctx, cell.entry, btn_w, btn_h, rad, border_sz, show_label, is_retro)
                    end
                    table.insert(row, tile)
                    if ctx.registerGridCell then
                        ctx.registerGridCell(r, c, cell.entry.id, tile, sp)
                    end
                    c = c + sp
                    if c <= cols then table.insert(row, HorizontalSpan:new{ width = gap }) end
                elseif cell and cell.occupied then
                    c = c + 1
                else
                    -- Empty grid cell: visible "+" drop target in Edit Mode, clean blank space in normal mode
                    if ctx.edit_mode then
                        local empty_box = FrameContainer:new{
                            width      = btn_w,
                            height     = btn_h,
                            radius     = (radius == "circle") and math.floor(btn_w / 2) or math.min(radius or 0, Screen:scaleBySize(10)),
                            bordersize = 1,
                            color      = th.subtle_border,
                            background = th.window_bg,
                            padding    = 0,
                            CenterContainer:new{
                                dimen = Geom:new{ w = math.max(1, btn_w - 2), h = math.max(1, btn_h - 2) },
                                TextWidget:new{ text = "+", face = slot_face, fgcolor = th.text_muted },
                            },
                        }
                        local holder = CenterContainer:new{
                            dimen = Geom:new{ w = btn_w, h = row_h_est },
                            empty_box,
                        }
                        table.insert(row, holder)
                        if ctx.registerGridCell then
                            ctx.registerGridCell(r, c, nil, empty_box, 1)
                        end
                    else
                        table.insert(row, HorizontalSpan:new{ width = btn_w })
                    end
                    c = c + 1
                    if c <= cols then table.insert(row, HorizontalSpan:new{ width = gap }) end
                end
            end
            table.insert(vg, row)
            if r < display_rows then
                table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(6) })
            end
        end
        return vg
    end

    -- Responsive height cap so large button counts NEVER clip the bottom border
    local cap_sz = max_btn_sz or ctx.default_btn_size or Screen:scaleBySize(64)
    if rows_needed >= 4 then
        cap_sz = math.min(cap_sz, math.floor(cap_sz * 0.85))
    elseif rows_needed == 3 then
        cap_sz = math.min(cap_sz, math.floor(cap_sz * 0.92))
    end
    local btn_w = math.min(cap_sz, math.floor((avail_w - gap * (cols - 1)) / cols))
    local btn_h = btn_w

    -- Pack entries into rows respecting exact 1 / 2 / 3 unit spans
    local rows = {}
    local cur_row, cur_units = {}, 0
    for _i, entry in ipairs(entries) do
        local sp = use_spans and math.min(cols, getSpan(ctx.wide_buttons, entry.id)) or 1
        if #cur_row > 0 and (cur_units + sp) > cols then
            table.insert(rows, cur_row)
            cur_row, cur_units = {}, 0
        end
        table.insert(cur_row, { entry = entry, span = sp })
        cur_units = cur_units + sp
    end
    if #cur_row > 0 then table.insert(rows, cur_row) end

    for r_idx, r_items in ipairs(rows) do
        local row = HorizontalGroup:new{ align = "top" }
        for j, it in ipairs(r_items) do
            local r = (radius == "circle") and math.floor(btn_w / 2) or radius
            if it.span >= 2 then
                local tile_w = it.span * btn_w + (it.span - 1) * gap
                local tile_r = (radius == "circle") and math.floor(btn_h / 2) or radius
                table.insert(row, makeHeroTile(ctx, it.entry, tile_w, btn_h, tile_r, math.max(1, border_sz)))
            else
                table.insert(row, makeTile(ctx, it.entry, btn_w, btn_h, r, border_sz, show_label, is_retro))
            end
            if j < #r_items then
                table.insert(row, HorizontalSpan:new{ width = gap })
            end
        end
        table.insert(vg, CenterContainer:new{
            dimen = Geom:new{ w = avail_w, h = row:getSize().h },
            row,
        })
        if r_idx < #rows then
            table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        end
    end
    return vg
end

-- Exact group geometry with 2x1 / 3x1 span preservation & distinct bold group frame:
local function buildLockedGroupsRow(ctx, groups_entries, avail_w, radius, border_sz, is_retro)
    if #groups_entries == 0 then return nil end
    local th = ctx.theme
    local gap = Screen:scaleBySize(8)
    local cpad = Screen:scaleBySize(8)
    local brd = Screen:scaleBySize(2)
    local vg = VerticalGroup:new{ align = "center" }
    local row = HorizontalGroup:new{ align = "center" }
    local row_w = 0

    for idx, g_entries in ipairs(groups_entries) do
        local n = #g_entries
        local max_sp = 1
        local total_u = 0
        for _i, ge in ipairs(g_entries) do
            local sp = getSpan(ctx.wide_buttons, ge.id)
            if sp > max_sp then max_sp = sp end
            total_u = total_u + sp
        end
        local base_cols = (total_u <= 2) and 2 or ((total_u <= 4) and 2 or 3)
        local gcols = math.max(max_sp, base_cols)
        local tile_sz = (total_u <= 4) and Screen:scaleBySize(56) or Screen:scaleBySize(50)
        local tgap = Screen:scaleBySize(6)
        local card_inner_w = gcols * tile_sz + (gcols - 1) * tgap
        local max_card_inner = math.max(tile_sz * 2, avail_w - cpad * 2 - brd * 2)
        if card_inner_w > max_card_inner then
            card_inner_w = max_card_inner
        end
        local card_w = card_inner_w + cpad * 2 + brd * 2

        if row_w > 0 and (row_w + gap + card_w) > avail_w then
            table.insert(vg, CenterContainer:new{ dimen = Geom:new{ w = avail_w, h = row:getSize().h }, row })
            table.insert(vg, VerticalSpan:new{ width = gap })
            row = HorizontalGroup:new{ align = "center" }
            row_w = 0
        end

        local inner_grid = makeGridRows(ctx, g_entries, gcols, card_inner_w, tile_sz, radius, border_sz, false, is_retro, true, false)
        local card = FrameContainer:new{
            width      = card_w,
            radius     = is_retro and 0 or Screen:scaleBySize(14),
            bordersize = brd,
            color      = th.text_color,
            background = th.card_bg,
            padding    = cpad,
            inner_grid,
        }
        if row_w > 0 then
            table.insert(row, HorizontalSpan:new{ width = gap })
            row_w = row_w + gap
        end
        table.insert(row, card)
        row_w = row_w + card_w
    end

    if #row > 0 then
        table.insert(vg, CenterContainer:new{ dimen = Geom:new{ w = avail_w, h = row:getSize().h }, row })
    end
    return vg
end

-- Helper: extract locked groups (2..6 items each) and remaining ungrouped entries
local function splitByLockedGroups(entries, groups_arr, legacy_group_map)
    local by_id = {}
    for _i, e in ipairs(entries) do
        by_id[e.id] = e
    end
    local norm_groups = normalizeGroups(groups_arr, legacy_group_map)
    local grouped_ids = {}
    local groups_entries = {}
    for _i, g_ids in ipairs(norm_groups) do
        local ge = {}
        for _i, id in ipairs(g_ids) do
            if by_id[id] and not grouped_ids[id] then
                table.insert(ge, by_id[id])
                grouped_ids[id] = true
            end
        end
        if #ge >= 2 then
            table.insert(groups_entries, ge)
        else
            for _i, e in ipairs(ge) do grouped_ids[e.id] = nil end
        end
    end
    local rest = {}
    for _i, e in ipairs(entries) do
        if not grouped_ids[e.id] then
            table.insert(rest, e)
        end
    end
    return groups_entries, rest
end

-- Helper: partition entries using user's Edit Mode selections (wide_buttons & group_buttons)
local function partitionByUserConfig(entries, wide_map, group_map, default_group_n, default_wide_n)
    local has_custom_wide = wide_map and next(wide_map) ~= nil
    local has_custom_grp  = group_map and next(group_map) ~= nil
    local grp, wide, rest = {}, {}, {}

    if has_custom_wide or has_custom_grp then
        for _i, e in ipairs(entries) do
            if has_custom_grp and group_map[e.id] then
                table.insert(grp, e)
            elseif has_custom_wide and wide_map[e.id] then
                table.insert(wide, e)
            else
                table.insert(rest, e)
            end
        end
    else
        for i, e in ipairs(entries) do
            if i <= default_group_n then
                table.insert(grp, e)
            elseif i <= default_group_n + default_wide_n then
                table.insert(wide, e)
            else
                table.insert(rest, e)
            end
        end
    end
    return grp, wide, rest
end

-- ============================================================================
-- MASTER BUILDER FOR ALL 7 LAYOUTS (Classic + 6 Structural Layouts)
-- Supports locked multi-select groups (2=horiz, 3-4=square, 5-6=rect)
-- and exact 1 / 2 / 3-unit wide button spans.
-- ============================================================================
function M.buildPanel(layout_id, ctx)
    local th = ctx.theme
    local pw = ctx.panel_width
    local iw = ctx.inner_width
    local sh = Screen:getHeight()
    local entries = ctx.visible_buttons
    local panel = VerticalGroup:new{ align = "center" }

    local has_locked_groups = (type(ctx.groups) == "table" and #ctx.groups > 0)
        or (type(ctx.group_buttons) == "table" and next(ctx.group_buttons) ~= nil)
    local use_spans = (ctx.wide_buttons ~= nil and next(ctx.wide_buttons) ~= nil)
    local user_cols = math.max(3, math.min(10, tonumber(ctx.items_per_row) or 8))
    -- Never auto-group ungrouped buttons! Only user-created groups are ever grouped.
    local eff_groups_in = ctx.groups

    local locked_groups, rest_entries = splitByLockedGroups(entries, eff_groups_in, ctx.group_buttons)
    local has_vgrid_sliders = (ctx.slider_layout == "vertical_grid") and (NeoVSlider ~= nil)
    local active_widgets = {}
    if NeoWidgets and type(ctx.enabled_widgets) == "table" then
        for _i, wdef in ipairs(NeoWidgets.CATALOG) do
            if ctx.enabled_widgets[wdef.key] then
                table.insert(active_widgets, wdef)
            end
        end
    end
    local has_widgets = (#active_widgets > 0)
    local groups_in_grid = (has_vgrid_sliders or has_widgets or ctx.edit_mode or (type(ctx.grid_pos) == "table" and next(ctx.grid_pos) ~= nil))

    -- Place groups, optional 1x3 vertical sliders, and enabled v3.00 widgets directly inside the Free Grid
    if (groups_in_grid and #locked_groups > 0) or has_vgrid_sliders or has_widgets then
        local combined = {}
        if has_vgrid_sliders then
            if ctx.show_frontlight and Device:hasFrontlight() then
                table.insert(combined, {
                    id           = "__vsl_brightness",
                    is_vslider   = true,
                    vslider_kind = "brightness",
                    span         = 1,
                    row_span     = getRowSpan(ctx.tall_buttons, "__vsl_brightness", true),
                })
            end
            if ctx.show_warmth and Device:hasNaturalLight() then
                table.insert(combined, {
                    id           = "__vsl_warmth",
                    is_vslider   = true,
                    vslider_kind = "warmth",
                    span         = 1,
                    row_span     = getRowSpan(ctx.tall_buttons, "__vsl_warmth", true),
                })
            end
        end
        for _i, wdef in ipairs(active_widgets) do
            local w_sp = math.min(user_cols, (ctx.wide_buttons and tonumber(ctx.wide_buttons[wdef.id])) or wdef.span)
            local w_rsp = (ctx.tall_buttons and tonumber(ctx.tall_buttons[wdef.id])) or wdef.row_span
            table.insert(combined, {
                id        = wdef.id,
                is_widget = true,
                span      = math.max(2, math.min(10, w_sp)),
                row_span  = math.max(1, math.min(4, w_rsp)),
            })
        end
        for gi, g_entries in ipairs(locked_groups) do
            local max_sp = 1
            local total_u = 0
            for _i, ge in ipairs(g_entries) do
                local sp = getSpan(ctx.wide_buttons, ge.id)
                if sp > max_sp then max_sp = sp end
                total_u = total_u + sp
            end
            local g_span = math.max(2, max_sp, (total_u > 4) and 3 or 2)
            local g_cols = math.max(max_sp, (total_u <= 2) and 2 or ((total_u <= 4) and 2 or 3))
            local g_row_span = (total_u > g_cols) and 2 or 1
            table.insert(combined, {
                id        = "__grp_" .. tostring(gi),
                is_group  = true,
                group_idx = gi,
                entries   = g_entries,
                span      = g_span,
                row_span  = g_row_span,
            })
        end
        for _i, re in ipairs(rest_entries) do
            table.insert(combined, re)
        end

        -- Apply hand-crafted 2D blueprint coordinates when user hasn't manually positioned items yet
        local has_user_gpos = (type(ctx.grid_pos) == "table" and next(ctx.grid_pos) ~= nil)
        if not has_user_gpos then
            local bp = buildPresetCoords(layout_id, user_cols, has_vgrid_sliders)
            if bp then
                ctx.grid_pos = {}
                for _i, item in ipairs(combined) do
                    local spec = bp[item.id]
                    if spec then
                        ctx.grid_pos[item.id] = { r = spec.r, c = spec.c }
                        if spec.span and not (ctx.wide_buttons and ctx.wide_buttons[item.id]) then
                            item.span = math.min(user_cols, spec.span)
                        end
                        if spec.row_span and not (ctx.tall_buttons and ctx.tall_buttons[item.id]) then
                            item.row_span = spec.row_span
                        end
                    end
                end
            end
        end
        rest_entries = combined
    end

    local function appendLockedGroupsIfAny(target_w, radius, border_sz, is_retro)
        if (not groups_in_grid) and #locked_groups > 0 then
            local grow = buildLockedGroupsRow(ctx, locked_groups, target_w, radius, border_sz, is_retro)
            if grow then
                table.insert(panel, CenterContainer:new{ dimen = Geom:new{ w = pw, h = grow:getSize().h }, grow })
                table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(8) })
            end
        end
    end

    local user_cols = math.max(3, math.min(10, tonumber(ctx.items_per_row) or 8))
    local classic_btn_sz = ctx.default_btn_size or Screen:scaleBySize(64)

    -- ------------------------------------------------------------------------
    -- 0. CLASSIC (used when editing Classic or viewing a Classic-based custom slot)
    -- ------------------------------------------------------------------------
    if layout_id == "classic" then
        table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(8) })
        appendLockedGroupsIfAny(iw, "circle", 1, false)
        if #rest_entries > 0 then
            local cols = user_cols
            local grid = makeGridRows(ctx, rest_entries, cols, iw, classic_btn_sz, "circle", 1, true, false, use_spans, true)
            table.insert(panel, CenterContainer:new{ dimen = Geom:new{ w = pw, h = grid:getSize().h }, grid })
            table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(8) })
        end
        ctx.appendStandardSlidersOrFav(panel)
        return panel
    end

    -- ------------------------------------------------------------------------
    -- 1. CLEAN DASHBOARD / READING HUB / COMPACT CARDS (Rounded card grid)
    -- ------------------------------------------------------------------------
    if layout_id == "clean_dashboard" or layout_id == "reading_hub" or layout_id == "compact_cards"
            or layout_id == "minimal_clean" or layout_id == "ios_cc" then
        table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        appendLockedGroupsIfAny(iw, Screen:scaleBySize(10), 1, false)
        if #rest_entries > 0 then
            local cpad = Screen:scaleBySize(8)
            local cols = user_cols
            local grid = makeGridRows(ctx, rest_entries, cols, iw - cpad * 2 - 4, classic_btn_sz, Screen:scaleBySize(10), 1, true, false, use_spans, true)
            local card = FrameContainer:new{
                width      = iw,
                radius     = Screen:scaleBySize(12),
                bordersize = 1,
                color      = th.subtle_border,
                background = th.window_bg,
                padding    = cpad,
                grid,
            }
            table.insert(panel, card)
            table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        end
        ctx.appendStandardSlidersOrFav(panel)
        return panel
    end

    -- ------------------------------------------------------------------------
    -- 2. ONE UI DECK (Recent Books + Light Presets + 2x1 Hero Pills + Circular Grid)
    -- ------------------------------------------------------------------------
    if layout_id == "oneui_deck" then
        table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        appendLockedGroupsIfAny(iw, "circle", 1, false)
        if #rest_entries > 0 then
            local cpad = Screen:scaleBySize(8)
            local cols = user_cols
            local grid = makeGridRows(ctx, rest_entries, cols, iw - cpad * 2 - 4, classic_btn_sz, "circle", 1, true, false, use_spans, true)
            local card = FrameContainer:new{
                width      = iw,
                radius     = Screen:scaleBySize(14),
                bordersize = 1,
                color      = th.subtle_border,
                background = th.window_bg,
                padding    = cpad,
                grid,
            }
            table.insert(panel, card)
            table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        end
        ctx.appendStandardSlidersOrFav(panel)
        return panel
    end

    -- ------------------------------------------------------------------------
    -- 3. BENTO TABLET (Tight 2-Row Bento Mosaic: Recent Books + 2x2 Group + Stats/Timer)
    -- ------------------------------------------------------------------------
    if layout_id == "bento_tablet" then
        table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        appendLockedGroupsIfAny(iw, Screen:scaleBySize(12), 1, false)
        if #rest_entries > 0 then
            local cols = user_cols
            local grid = makeGridRows(ctx, rest_entries, cols, iw, classic_btn_sz, Screen:scaleBySize(10), 1, true, false, use_spans, true)
            table.insert(panel, CenterContainer:new{ dimen = Geom:new{ w = pw, h = grid:getSize().h }, grid })
            table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        end
        ctx.appendStandardSlidersOrFav(panel)
        return panel
    end

    -- ------------------------------------------------------------------------
    -- 4. FUTURISTIC HUD (Clean angular cyber modules — NO header box!)
    -- ------------------------------------------------------------------------
    if layout_id == "futuristic_hud" then
        table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(8) })
        appendLockedGroupsIfAny(iw, Screen:scaleBySize(2), Screen:scaleBySize(2), false)
        if #rest_entries > 0 then
            local cols = user_cols
            local grid = makeGridRows(ctx, rest_entries, cols, iw, classic_btn_sz, Screen:scaleBySize(2), Screen:scaleBySize(2), true, false, use_spans, true)
            table.insert(panel, CenterContainer:new{ dimen = Geom:new{ w = pw, h = grid:getSize().h }, grid })
            table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        end
        ctx.appendStandardSlidersOrFav(panel)
        return panel
    end

    -- ------------------------------------------------------------------------
    -- 5. RETRO 90s OS (0px corners, 3D beveled shadow tiles)
    -- ------------------------------------------------------------------------
    if layout_id == "retro_os" then
        table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(8) })
        appendLockedGroupsIfAny(iw, 0, Screen:scaleBySize(2), true)
        if #rest_entries > 0 then
            local cols = user_cols
            local grid = makeGridRows(ctx, rest_entries, cols, iw, classic_btn_sz, 0, Screen:scaleBySize(2), true, true, use_spans, true)
            table.insert(panel, CenterContainer:new{ dimen = Geom:new{ w = pw, h = grid:getSize().h }, grid })
            table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        end
        ctx.appendStandardSlidersOrFav(panel)
        return panel
    end

    -- ------------------------------------------------------------------------
    -- 6. SIMPLE (Pure E-Ink — borderless, airy, thin 1px hairline divider)
    -- ------------------------------------------------------------------------
    if layout_id == "minimal_simple" or layout_id == "minimal_zen" then
        table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(10) })
        appendLockedGroupsIfAny(iw, "circle", 0, false)
        if #rest_entries > 0 then
            local cols = user_cols
            local grid = makeGridRows(ctx, rest_entries, cols, iw, classic_btn_sz, "circle", 0, true, false, use_spans, true)
            table.insert(panel, CenterContainer:new{ dimen = Geom:new{ w = pw, h = grid:getSize().h }, grid })
        end
        table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(10) })
        table.insert(panel, LineWidget:new{
            background = th.subtle_border,
            dimen = Geom:new{ w = math.floor(iw * 0.85), h = 1 },
        })
        table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(6) })
        ctx.appendStandardSlidersOrFav(panel)
        return panel
    end

    return nil
end

return M
