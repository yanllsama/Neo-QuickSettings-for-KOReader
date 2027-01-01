--[[--
Live Panel Edit Mode toolbar for Neo Quick Settings.
Provides directional move, width/height spans, grouping, Add/Delete buttons/widgets,
multi-step Undo history, Reset, and Save/Cancel actions.

LuaJIT / Lua 5.1 compatible.
@module neo_quicksetting.common.neo_edit_bar
--]]--

local Blitbuffer      = require("ffi/blitbuffer")
local ButtonDialog    = require("ui/widget/buttondialog")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local Font            = require("ui/font")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local InfoMessage     = require("ui/widget/infomessage")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local _               = require("neo_i18n").gettext
local Screen          = Device.screen

local ok_nth, NeoTheme = pcall(require, "common/neo_theme")
if not ok_nth then NeoTheme = nil end

local M = {}

local MAX_UNDO = 15

local function deepcopy(o)
    if type(o) ~= "table" then return o end
    local copy = {}
    for k, v in pairs(o) do
        copy[deepcopy(k)] = deepcopy(v)
    end
    return copy
end

function M.pushUndo(edit_st, config)
    if not edit_st then return end
    edit_st.undo_stack = edit_st.undo_stack or {}
    local snap = {
        order           = deepcopy(edit_st.order or {}),
        wide            = deepcopy(edit_st.wide or {}),
        tall            = deepcopy(edit_st.tall or {}),
        group           = deepcopy(edit_st.group or {}),
        groups          = deepcopy(edit_st.groups or {}),
        grid_pos        = deepcopy(edit_st.grid_pos or {}),
        selected_id     = edit_st.selected_id,
        enabled_widgets = deepcopy(config and config.enabled_widgets or {}),
    }
    table.insert(edit_st.undo_stack, snap)
    if #edit_st.undo_stack > MAX_UNDO then
        table.remove(edit_st.undo_stack, 1)
    end
end

local function popUndo(edit_st, config)
    if not edit_st or type(edit_st.undo_stack) ~= "table" or #edit_st.undo_stack == 0 then
        return false
    end
    local snap = table.remove(edit_st.undo_stack)
    edit_st.order       = snap.order or {}
    edit_st.wide        = snap.wide or {}
    edit_st.tall        = snap.tall or {}
    edit_st.group       = snap.group or {}
    edit_st.groups      = snap.groups or {}
    edit_st.grid_pos    = snap.grid_pos or {}
    edit_st.selected_id = snap.selected_id
    edit_st.group_mode  = false
    edit_st.group_draft = {}
    if config and type(snap.enabled_widgets) == "table" then
        config.enabled_widgets = snap.enabled_widgets
    end
    return true
end

local function findGroupOf(groups_tbl, target_id)
    if type(groups_tbl) ~= "table" or not target_id then return nil, nil end
    for gi, g in ipairs(groups_tbl) do
        if type(g) == "table" then
            for ki, gid in ipairs(g) do
                if gid == target_id then return gi, ki end
            end
        end
    end
    return nil, nil
end

local function removeFromGroups(edit_st, target_id)
    if edit_st.group then edit_st.group[target_id] = nil end
    if type(edit_st.groups) == "table" then
        for gi = #edit_st.groups, 1, -1 do
            local g = edit_st.groups[gi]
            for k = #g, 1, -1 do
                if g[k] == target_id then table.remove(g, k) end
            end
            if #g < 2 then table.remove(edit_st.groups, gi) end
        end
    end
end

function M.build(ctx)
    local touch_menu  = ctx.touch_menu
    local edit_st     = ctx.edit_st
    local config      = ctx.config
    local ctx_key     = ctx.ctx_key
    local button_defs = ctx.button_defs
    local refs        = ctx.refs
    local th          = ctx.theme
    local panel_width = ctx.panel_width
    local inner_width = ctx.inner_width
    local has_any_widget = ctx.has_any_widget
    local saveConfig  = ctx.saveConfig

    if not edit_st or edit_st.active ~= true then return nil end

    local e_th = th or {
        window_bg     = Blitbuffer.COLOR_WHITE,
        card_bg       = Blitbuffer.COLOR_GRAY_E,
        dim_bg        = Blitbuffer.COLOR_LIGHT_GRAY,
        accent_color  = Blitbuffer.COLOR_BLACK,
        border_color  = Blitbuffer.COLOR_DARK_GRAY,
        subtle_border = Blitbuffer.COLOR_LIGHT_GRAY,
        text_color    = Blitbuffer.COLOR_BLACK,
    }
    local bar_gap = Screen:scaleBySize(4)
    local btn_h   = Screen:scaleBySize(38)
    local face_b  = NeoTheme and NeoTheme.getFace(13) or Font:getFace("smallinfofont", 13)
    edit_st.tall  = edit_st.tall or {}
    edit_st.wide  = edit_st.wide or {}
    local sel_id  = edit_st.selected_id
    local is_vsl_sel = (sel_id == "__vsl_brightness" or sel_id == "__vsl_warmth")
    local is_wdg_sel = (type(sel_id) == "string" and sel_id:match("^__wdg_") ~= nil)
    local raw_span   = sel_id and edit_st.wide[sel_id]

    local default_wdg_sp = 3
    if is_wdg_sel then
        local ok_w, NeoWidgets = pcall(require, "common/neo_widgets")
        if ok_w and NeoWidgets then
            for _wi, wd in ipairs(NeoWidgets.CATALOG) do
                if wd.id == sel_id then default_wdg_sp = wd.span or 3; break end
            end
        end
    end

    local cur_span = is_wdg_sel
        and math.max(2, math.min(10, tonumber(raw_span) or default_wdg_sp))
        or ((raw_span == true) and 2 or math.max(1, math.min(10, tonumber(raw_span) or 1)))
    local is_w = (not is_vsl_sel) and (cur_span >= 2)
    local cur_tall = is_vsl_sel
        and math.max(2, math.min(4, tonumber(edit_st.tall[sel_id]) or 3))
        or math.max(1, math.min(4, tonumber(edit_st.tall[sel_id]) or 1))
    local is_t = (cur_tall >= 2)
    local in_grp_mode = (edit_st.group_mode == true)
    local draft_n = (type(edit_st.group_draft) == "table") and #edit_st.group_draft or 0
    local sel_gi, sel_ki = findGroupOf(edit_st.groups, sel_id)
    local in_existing_grp = (sel_gi ~= nil)
    local can_undo = (type(edit_st.undo_stack) == "table" and #edit_st.undo_stack > 0)

    local wide_lbl = is_w and ("⬌ " .. tostring(cur_span) .. "x") or ("⬌ " .. _("Wide"))
    local tall_lbl = (is_vsl_sel or is_t) and ("↕ " .. tostring(cur_tall) .. "x") or ("↕ " .. _("Tall"))
    local grp_lbl
    if in_grp_mode then
        grp_lbl = (draft_n >= 2) and ("✓ " .. _("Lock") .. " (" .. tostring(draft_n) .. ")") or ("⊞ " .. _("Cancel"))
    elseif in_existing_grp then
        grp_lbl = "⊞ " .. _("Ungroup")
    else
        grp_lbl = "⊞ " .. _("Group")
    end

    local function moveSelectedDir(dr, dc)
        if not sel_id then return end
        edit_st.grid_pos = edit_st.grid_pos or {}
        local cols = math.max(3, math.min(10, tonumber(config.button_items_per_row) or 8))
        local gi, _ki = findGroupOf(edit_st.groups, sel_id)
        local move_key = gi and ("__grp_" .. tostring(gi)) or sel_id
        local cur = edit_st.grid_pos[move_key]
        if not cur then
            for _i, cell in ipairs(refs.grid_cells or {}) do
                if cell.id == move_key then
                    cur = { r = cell.r, c = cell.c }
                    edit_st.grid_pos[move_key] = cur
                    break
                end
            end
        end
        if not cur then return end
        local item_rsp = (move_key == "__vsl_brightness" or move_key == "__vsl_warmth")
            and math.max(2, math.min(4, tonumber(edit_st.tall and edit_st.tall[move_key]) or 3))
            or math.max(1, math.min(4, tonumber(edit_st.tall and edit_st.tall[move_key]) or 1))
        local max_row_for_item = math.max(1, 4 - item_rsp + 1)
        local nr = math.max(1, math.min(max_row_for_item, cur.r + dr))
        local nc = math.max(1, math.min(cols, cur.c + dc))
        if nr == cur.r and nc == cur.c then return end

        M.pushUndo(edit_st, config)
        local other_key = nil
        for k, p in pairs(edit_st.grid_pos) do
            if k ~= move_key and p and p.r == nr and p.c == nc then
                other_key = k
                break
            end
        end
        if other_key then
            edit_st.grid_pos[other_key] = { r = cur.r, c = cur.c }
        end
        edit_st.grid_pos[move_key] = { r = nr, c = nc }
        local gp = edit_st.grid_pos
        local orig_idx = {}
        for i, id in ipairs(edit_st.order or {}) do orig_idx[id] = i end
        table.sort(edit_st.order, function(a, b)
            local pa, pb = gp[a], gp[b]
            if pa and pb then
                if pa.r ~= pb.r then return pa.r < pb.r end
                if pa.c ~= pb.c then return pa.c < pb.c end
            elseif pa then return true
            elseif pb then return false end
            return (orig_idx[a] or 0) < (orig_idx[b] or 0)
        end)
        touch_menu:updateItems()
    end

    local function openAddDialog()
        local visible_set = {}
        for _i, id in ipairs(edit_st.order or {}) do visible_set[id] = true end

        local hidden_btns = {}
        for _i, id in ipairs(config["button_order_" .. ctx_key] or {}) do
            if not visible_set[id] and button_defs[id] then
                table.insert(hidden_btns, id)
            end
        end
        -- Also include any defined button not yet in order list
        for id, _def in pairs(button_defs) do
            if not visible_set[id] then
                local found = false
                for _i, hid in ipairs(hidden_btns) do
                    if hid == id then found = true; break end
                end
                if not found then table.insert(hidden_btns, id) end
            end
        end

        local ok_w, NeoWidgets = pcall(require, "common/neo_widgets")
        config.enabled_widgets = config.enabled_widgets or {}

        local abd
        local rows = {}

        if ok_w and NeoWidgets then
            table.insert(rows, { {
                text = "── " .. _("Widgets") .. " ──",
                enabled = false,
            } })
            for _wi, wdef in ipairs(NeoWidgets.CATALOG) do
                local wkey = wdef.key
                local wid  = wdef.id
                local is_on = (config.enabled_widgets[wkey] == true)
                table.insert(rows, { {
                    text = (is_on and "✓ " or "+ ") .. _(wdef.name),
                    callback = function()
                        UIManager:close(abd)
                        M.pushUndo(edit_st, config)
                        config.enabled_widgets[wkey] = not is_on
                        if not is_on then
                            edit_st.selected_id = wid
                        elseif edit_st.selected_id == wid then
                            edit_st.selected_id = edit_st.order and edit_st.order[1] or nil
                        end
                        saveConfig()
                        touch_menu:updateItems()
                    end,
                } })
            end
        end

        if #hidden_btns > 0 then
            table.insert(rows, { {
                text = "── " .. _("Hidden Buttons") .. " ──",
                enabled = false,
            } })
            for _i, hid in ipairs(hidden_btns) do
                local btn_id = hid
                local def = button_defs[btn_id]
                local lbl = (config.custom_builtin_labels and config.custom_builtin_labels[btn_id])
                    or (def.label_func and def.label_func())
                    or def.label
                    or btn_id
                table.insert(rows, { {
                    text = "+ " .. tostring(lbl),
                    callback = function()
                        UIManager:close(abd)
                        M.pushUndo(edit_st, config)
                        edit_st.order = edit_st.order or {}
                        table.insert(edit_st.order, btn_id)
                        edit_st.selected_id = btn_id
                        touch_menu:updateItems()
                    end,
                } })
            end
        else
            table.insert(rows, { {
                text = _("All buttons are already visible."),
                enabled = false,
            } })
        end

        table.insert(rows, { {
            text = _("Close"),
            callback = function() UIManager:close(abd) end,
        } })

        abd = ButtonDialog:new{
            modal   = false,
            title   = _("Add Button or Widget"),
            buttons = rows,
        }
        UIManager:show(abd)
    end

    local function deleteSelectedItem()
        if not sel_id then
            UIManager:show(InfoMessage:new{ text = _("Select an item first to remove it."), timeout = 1.5 })
            return
        end
        M.pushUndo(edit_st, config)

        if is_wdg_sel then
            local ok_w, NeoWidgets = pcall(require, "common/neo_widgets")
            if ok_w and NeoWidgets then
                config.enabled_widgets = config.enabled_widgets or {}
                for _wi, wdef in ipairs(NeoWidgets.CATALOG) do
                    if wdef.id == sel_id then
                        config.enabled_widgets[wdef.key] = false
                        break
                    end
                end
            end
            edit_st.wide[sel_id] = nil
            edit_st.tall[sel_id] = nil
            if edit_st.grid_pos then edit_st.grid_pos[sel_id] = nil end
            edit_st.selected_id = edit_st.order and edit_st.order[1] or nil
            saveConfig()
            touch_menu:updateItems()
            return
        end

        if is_vsl_sel then
            if sel_id == "__vsl_brightness" then
                config.show_frontlight = false
            elseif sel_id == "__vsl_warmth" then
                config.show_warmth = false
            end
            edit_st.selected_id = edit_st.order and edit_st.order[1] or nil
            saveConfig()
            touch_menu:updateItems()
            return
        end

        -- Regular button: remove from visible edit order (hides it from the panel)
        for i = #(edit_st.order or {}), 1, -1 do
            if edit_st.order[i] == sel_id then
                table.remove(edit_st.order, i)
            end
        end
        removeFromGroups(edit_st, sel_id)
        edit_st.wide[sel_id] = nil
        edit_st.tall[sel_id] = nil
        if edit_st.grid_pos then edit_st.grid_pos[sel_id] = nil end
        edit_st.selected_id = edit_st.order and edit_st.order[1] or nil
        touch_menu:updateItems()
    end

    local row1_acts = {
        { lbl = "◀", active = false, fn = function() moveSelectedDir(0, -1) end },
        { lbl = "▶", active = false, fn = function() moveSelectedDir(0, 1) end },
        { lbl = "▲", active = false, fn = function() moveSelectedDir(-1, 0) end },
        { lbl = "▼", active = false, fn = function() moveSelectedDir(1, 0) end },
        { lbl = wide_lbl, active = is_w, fn = function()
            if not sel_id or is_vsl_sel then return end
            M.pushUndo(edit_st, config)
            edit_st.group_mode = false
            edit_st.group_draft = {}
            local cols = math.max(3, math.min(10, tonumber(config.button_items_per_row) or 8))
            local max_w = math.min(10, cols)
            if is_wdg_sel then
                local next_span = (cur_span >= max_w) and 2 or (cur_span + 1)
                edit_st.wide[sel_id] = next_span
                if edit_st.grid_pos and edit_st.grid_pos[sel_id] then
                    local max_c = math.max(1, cols - next_span + 1)
                    if edit_st.grid_pos[sel_id].c > max_c then
                        edit_st.grid_pos[sel_id].c = max_c
                    end
                end
                touch_menu:updateItems()
                return
            end
            local next_span = (cur_span >= max_w) and 1 or (cur_span + 1)
            if next_span == 1 then
                edit_st.wide[sel_id] = nil
            else
                edit_st.wide[sel_id] = next_span
                if edit_st.grid_pos and edit_st.grid_pos[sel_id] then
                    local max_c = math.max(1, cols - next_span + 1)
                    if edit_st.grid_pos[sel_id].c > max_c then
                        edit_st.grid_pos[sel_id].c = max_c
                    end
                end
                removeFromGroups(edit_st, sel_id)
            end
            touch_menu:updateItems()
        end },
        { lbl = tall_lbl, active = is_t, fn = function()
            if not sel_id then return end
            M.pushUndo(edit_st, config)
            edit_st.group_mode = false
            edit_st.group_draft = {}
            if is_vsl_sel then
                local next_t = (cur_tall >= 4) and 2 or (cur_tall + 1)
                edit_st.tall[sel_id] = next_t
                if edit_st.grid_pos and edit_st.grid_pos[sel_id] then
                    local max_r = math.max(1, 4 - next_t + 1)
                    if edit_st.grid_pos[sel_id].r > max_r then
                        edit_st.grid_pos[sel_id].r = max_r
                    end
                end
            else
                local next_t = (cur_tall >= 4) and 1 or (cur_tall + 1)
                if next_t == 1 then
                    edit_st.tall[sel_id] = nil
                else
                    edit_st.tall[sel_id] = next_t
                    if edit_st.grid_pos and edit_st.grid_pos[sel_id] then
                        local max_r = math.max(1, 4 - next_t + 1)
                        if edit_st.grid_pos[sel_id].r > max_r then
                            edit_st.grid_pos[sel_id].r = max_r
                        end
                    end
                    removeFromGroups(edit_st, sel_id)
                end
            end
            touch_menu:updateItems()
        end },
        { lbl = grp_lbl, active = in_grp_mode or in_existing_grp, fn = function()
            if in_grp_mode then
                local draft = edit_st.group_draft or {}
                if #draft >= 2 then
                    M.pushUndo(edit_st, config)
                    local chosen = {}
                    for _i, did in ipairs(draft) do
                        chosen[did] = true
                        edit_st.group[did] = nil
                    end
                    edit_st.groups = edit_st.groups or {}
                    for gi = #edit_st.groups, 1, -1 do
                        local g = edit_st.groups[gi]
                        for k = #g, 1, -1 do
                            if chosen[g[k]] then table.remove(g, k) end
                        end
                        if #g < 2 then table.remove(edit_st.groups, gi) end
                    end
                    table.insert(edit_st.groups, deepcopy(draft))
                end
                edit_st.group_mode = false
                edit_st.group_draft = {}
                touch_menu:updateItems()
            elseif in_existing_grp then
                local bd
                bd = ButtonDialog:new{
                    modal = false,
                    title = _("Ungroup"),
                    buttons = {
                        { {
                            text = _("Remove from group"),
                            callback = function()
                                UIManager:close(bd)
                                M.pushUndo(edit_st, config)
                                local g = edit_st.groups and edit_st.groups[sel_gi]
                                if g and sel_ki then
                                    table.remove(g, sel_ki)
                                    if #g < 2 then table.remove(edit_st.groups, sel_gi) end
                                end
                                if edit_st.group then edit_st.group[sel_id] = nil end
                                touch_menu:updateItems()
                            end,
                        } },
                        { {
                            text = _("Dissolve group"),
                            callback = function()
                                UIManager:close(bd)
                                M.pushUndo(edit_st, config)
                                if edit_st.groups and sel_gi then
                                    table.remove(edit_st.groups, sel_gi)
                                end
                                edit_st.group = {}
                                touch_menu:updateItems()
                            end,
                        } },
                        { {
                            text = _("New group"),
                            callback = function()
                                UIManager:close(bd)
                                edit_st.swap_mode = false
                                edit_st.group_mode = true
                                edit_st.group_draft = sel_id and { sel_id } or {}
                                touch_menu:updateItems()
                            end,
                        } },
                        { {
                            text = _("Cancel"),
                            callback = function() UIManager:close(bd) end,
                        } },
                    },
                }
                UIManager:show(bd, "ui")
            else
                edit_st.swap_mode = false
                edit_st.group_mode = true
                edit_st.group_draft = sel_id and { sel_id } or {}
                touch_menu:updateItems()
            end
        end },
    }

    local row2_acts = {
        { lbl = "+ " .. _("Add"), active = false, fn = openAddDialog },
        { lbl = "− " .. _("Delete"), active = false, fn = deleteSelectedItem },
        { lbl = "↶", active = can_undo, fn = function()
            if popUndo(edit_st, config) then
                saveConfig()
                touch_menu:updateItems()
            end
        end },
        { lbl = "↺", active = false, fn = function()
            M.pushUndo(edit_st, config)
            edit_st.wide = {}
            edit_st.tall = {}
            edit_st.group = {}
            edit_st.groups = {}
            edit_st.grid_pos = {}
            edit_st.group_mode = false
            edit_st.group_draft = {}
            edit_st.swap_mode = false
            local def_ord = {}
            for _i, id in ipairs(config["button_order_" .. ctx_key] or {}) do
                if config["show_buttons_" .. ctx_key][id] and button_defs[id] then
                    table.insert(def_ord, id)
                end
            end
            if #def_ord > 0 then
                edit_st.order = def_ord
                edit_st.selected_id = def_ord[1]
            end
            touch_menu:updateItems()
        end },
        { lbl = "✓ " .. _("Save"), active = true, fn = function()
            local bd
            local function syncOrderToPluginSettings()
                local ord_key = "button_order_" .. ctx_key
                local show_key = "show_buttons_" .. ctx_key
                local cur_order = config[ord_key] or {}
                local cur_show = config[show_key] or {}
                local new_order = {}
                local in_edit = {}
                for _i, id in ipairs(edit_st.order or {}) do
                    if not in_edit[id] then
                        table.insert(new_order, id)
                        in_edit[id] = true
                        cur_show[id] = true
                    end
                end
                for _i, id in ipairs(cur_order) do
                    if not in_edit[id] then
                        table.insert(new_order, id)
                        in_edit[id] = true
                        cur_show[id] = false
                    end
                end
                config[ord_key] = new_order
                config[show_key] = cur_show
            end

            local slot_rows = {}
            table.insert(slot_rows, { {
                text = _("Save to Current Theme (Order & Icons)"),
                callback = function()
                    UIManager:close(bd)
                    syncOrderToPluginSettings()
                    if config.slider_layout == "vertical_grid" or has_any_widget then
                        config.vslider_grid_pos = deepcopy(edit_st.grid_pos or {})
                        config.vslider_wide     = deepcopy(edit_st.wide or {})
                        config.vslider_tall     = deepcopy(edit_st.tall or {})
                    end
                    config.panel_layout = edit_st.base_layout or config.panel_layout or "classic"
                    touch_menu._neo_edit = nil
                    saveConfig()
                    touch_menu:updateItems()
                    UIManager:show(InfoMessage:new{ text = _("Saved!"), timeout = 1.2 })
                end,
            } })

            config.custom_layouts = config.custom_layouts or {}
            -- Dynamic slot count: starts at 5, auto-opens +1 empty slot when all are filled (up to 10)
            local visible_slots = 5
            for s = 5, 9 do
                local all_filled = true
                for k = 1, s do
                    if not config.custom_layouts["custom_" .. tostring(k)] then
                        all_filled = false
                        break
                    end
                end
                if all_filled then
                    visible_slots = s + 1
                else
                    break
                end
            end

            for s = 1, visible_slots do
                local slot_num = s
                local skey = "custom_" .. tostring(slot_num)
                local existing = config.custom_layouts[skey]
                local cur_name = (existing and existing.name and existing.name ~= "")
                    and existing.name
                    or (_("Custom Layout ") .. tostring(slot_num))
                local stitle = cur_name .. (existing and (" (" .. _("Saved") .. ")") or (" (" .. _("Empty") .. ")"))
                table.insert(slot_rows, { {
                    text = stitle,
                    callback = function()
                        UIManager:close(bd)
                        local InputDialog = require("ui/widget/inputdialog")
                        local name_dlg
                        name_dlg = InputDialog:new{
                            title      = _("Name Custom Layout"),
                            input      = cur_name,
                            input_hint = _("Custom Layout ") .. tostring(slot_num),
                            buttons    = {{
                                { text = _("Cancel"), callback = function() UIManager:close(name_dlg) end },
                                {
                                    text     = _("Save"),
                                    is_enter = true,
                                    callback = function()
                                        local entered = name_dlg:getInputValue()
                                        UIManager:close(name_dlg)
                                        if not entered or entered:match("^%s*$") then
                                            entered = _("Custom Layout ") .. tostring(slot_num)
                                        end
                                        syncOrderToPluginSettings()
                                        config.custom_layouts[skey] = {
                                            name        = entered,
                                            base_layout = edit_st.base_layout,
                                            order       = deepcopy(edit_st.order),
                                            wide        = deepcopy(edit_st.wide),
                                            tall        = deepcopy(edit_st.tall or {}),
                                            widgets     = deepcopy(config.enabled_widgets or {}),
                                            group       = {},
                                            groups      = deepcopy(edit_st.groups or {}),
                                            grid_pos    = deepcopy(edit_st.grid_pos or {}),
                                        }
                                        config.panel_layout = skey
                                        touch_menu._neo_edit = nil
                                        saveConfig()
                                        touch_menu:updateItems()
                                        UIManager:show(InfoMessage:new{ text = _("Saved!"), timeout = 1.2 })
                                    end,
                                },
                            }},
                        }
                        UIManager:show(name_dlg)
                        name_dlg:onShowKeyboard()
                    end,
                } })
            end
            table.insert(slot_rows, { {
                text = _("Cancel"),
                callback = function() UIManager:close(bd) end,
            } })
            bd = ButtonDialog:new{
                modal = false,
                title = _("Save Layout"),
                buttons = slot_rows,
            }
            UIManager:show(bd)
        end },
        { lbl = "✕ " .. _("Cancel"), active = false, fn = function()
            touch_menu._neo_edit = nil
            touch_menu:updateItems()
        end },
    }

    local function buildBtnRow(list)
        local r = HorizontalGroup:new{ align = "center" }
        local cnt = #list
        local bw = math.floor((inner_width - bar_gap * (cnt - 1)) / math.max(1, cnt))
        for i, act in ipairs(list) do
            local tw = TextWidget:new{
                text      = act.lbl,
                face      = face_b,
                fgcolor   = e_th.text_color,
                bold      = act.active,
                max_width = bw - Screen:scaleBySize(6),
            }
            local pill = FrameContainer:new{
                width      = bw,
                height     = btn_h,
                radius     = Screen:scaleBySize(10),
                bordersize = act.active and Screen:scaleBySize(2) or 1,
                color      = act.active and e_th.accent_color or e_th.border_color,
                background = act.active and e_th.dim_bg or e_th.card_bg,
                padding    = 0,
                CenterContainer:new{ dimen = Geom:new{ w = bw - 4, h = btn_h - 4 }, tw },
            }
            table.insert(refs.buttons, { widget = pill, circle = pill, callback = act.fn })
            table.insert(r, pill)
            if i < cnt then table.insert(r, HorizontalSpan:new{ width = bar_gap }) end
        end
        return r
    end

    local row_gap = Screen:scaleBySize(6)
    local bar_vg = VerticalGroup:new{
        align = "center",
        buildBtnRow(row1_acts),
        VerticalSpan:new{ width = row_gap },
        buildBtnRow(row2_acts),
    }
    return CenterContainer:new{
        dimen = Geom:new{ w = panel_width, h = btn_h * 2 + row_gap + Screen:scaleBySize(8) },
        bar_vg,
    }
end

return M
