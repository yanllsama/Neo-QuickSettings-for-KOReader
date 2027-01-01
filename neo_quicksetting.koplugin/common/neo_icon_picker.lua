
local _          = require("neo_i18n").gettext
local pager      = require("common/neo_pager")
local utils_mod  = require("common/utils")
local ok_nt, NeoTheme = pcall(require, "common/neo_theme")
if not ok_nt then NeoTheme = nil end

local ICONIFY_TONES = {
    { id = "black",    name = "Black (E-Ink Sharp)", color = "#000000" },
    { id = "darkgray", name = "Dark Gray",           color = "#333333" },
    { id = "blue",     name = "Accent Blue (Color)", color = "#2563EB" },
    { id = "green",    name = "Accent Green (Color)",color = "#16A34A" },
    { id = "original", name = "Original Colors",     color = nil       },
}

local function buildSvgFromIconifyData(icon_data, default_w, default_h, tone_color)
    if type(icon_data) ~= "table" or type(icon_data.body) ~= "string" then return nil end
    local left   = icon_data.left or 0
    local top    = icon_data.top or 0
    local width  = icon_data.width or default_w or 24
    local height = icon_data.height or default_h or 24
    local body   = icon_data.body
    if tone_color and tone_color ~= "" then
        body = body:gsub("currentColor", tone_color)
        if not body:find("fill=", 1, true) and not body:find("stroke=", 1, true) then
            body = '<g fill="' .. tone_color .. '">' .. body .. '</g>'
        end
    end
    return string.format(
        '<svg xmlns="http://www.w3.org/2000/svg" width="%s" height="%s" viewBox="%s %s %s %s">%s</svg>',
        tostring(width), tostring(height),
        tostring(left), tostring(top), tostring(width), tostring(height),
        body
    )
end

local function showIconPickerDialog(plugin_root, icons_list, current_icon, on_select)
    local Device     = require("device")
    local Screen     = Device.screen
    local has_color  = Device:hasColorScreen()
    local Geom       = require("ui/geometry")
    local Blitbuffer = require("ffi/blitbuffer")
    local Font       = require("ui/font")
    local Size       = require("ui/size")
    local UIManager  = require("ui/uimanager")
    local IC         = require("ui/widget/container/inputcontainer")
    local CC         = require("ui/widget/container/centercontainer")
    local FC         = require("ui/widget/container/framecontainer")
    local VG         = require("ui/widget/verticalgroup")
    local HG         = require("ui/widget/horizontalgroup")
    local VS         = require("ui/widget/verticalspan")
    local IW         = require("ui/widget/iconwidget")
    local TW         = require("ui/widget/textwidget")
    local logger     = require("logger")

    local th = NeoTheme and NeoTheme.get() or nil
    local win_bg     = (th and th.window_bg)     or Blitbuffer.COLOR_WHITE
    local card_bg    = (th and th.card_bg)       or Blitbuffer.COLOR_GRAY_E
    local sel_bg     = (th and th.dim_bg)        or Blitbuffer.COLOR_LIGHT_GRAY
    local accent_c   = (th and th.accent_color)  or Blitbuffer.COLOR_BLACK
    local brd_c      = (th and th.border_color)  or Blitbuffer.COLOR_BLACK
    local div_c      = (th and th.subtle_border) or Blitbuffer.COLOR_LIGHT_GRAY
    local txt_c      = (th and th.text_color)    or Blitbuffer.COLOR_BLACK
    local muted_c    = (th and th.text_muted)    or Blitbuffer.COLOR_DARK_GRAY
    local win_radius = (th and th.window_radius) or Size.radius.window
    local cell_rad   = (th and th.btn_radius)    or Screen:scaleBySize(10)

    -- Modern rich color palette on color e-ink screens (Kobo Libra Colour, etc.)
    local hdr_bg       = has_color and Blitbuffer.colorFromString("#EEF2FF") or card_bg
    local hdr_brd      = has_color and Blitbuffer.colorFromString("#6366F1") or div_c
    local hdr_txt      = has_color and Blitbuffer.colorFromString("#312E81") or txt_c
    local badge_bg     = has_color and Blitbuffer.colorFromString("#4F46E5") or win_bg
    local badge_txt    = has_color and Blitbuffer.COLOR_WHITE or muted_c
    local dir_bg       = has_color and Blitbuffer.colorFromString("#FFFBEB") or card_bg
    local dir_brd      = has_color and Blitbuffer.colorFromString("#D97706") or div_c
    local search_bg    = has_color and Blitbuffer.colorFromString("#EFF6FF") or card_bg
    local search_brd   = has_color and Blitbuffer.colorFromString("#2563EB") or accent_c
    local search_txt   = has_color and Blitbuffer.colorFromString("#1D4ED8") or accent_c
    local filter_bg    = has_color and Blitbuffer.colorFromString("#F5F3FF") or card_bg
    local filter_brd   = has_color and Blitbuffer.colorFromString("#7C3AED") or div_c
    local filter_txt   = has_color and Blitbuffer.colorFromString("#6D28D9") or txt_c
    local clear_bg     = has_color and Blitbuffer.colorFromString("#F3F4F6") or card_bg
    local del_bg       = has_color and Blitbuffer.colorFromString("#FEF2F2") or card_bg
    local del_brd      = has_color and Blitbuffer.colorFromString("#DC2626") or brd_c
    local del_txt      = has_color and Blitbuffer.colorFromString("#DC2626") or txt_c
    local del_act_bg   = has_color and Blitbuffer.colorFromString("#DC2626") or accent_c
    local del_sel_bg   = has_color and Blitbuffer.colorFromString("#FEE2E2") or sel_bg
    local sel_card_bg  = has_color and Blitbuffer.colorFromString("#ECFDF5") or sel_bg
    local sel_card_brd = has_color and Blitbuffer.colorFromString("#16A34A") or accent_c

    local sw, sh   = Screen:getWidth(), Screen:getHeight()
    local icon_sz  = Screen:scaleBySize(42)
    local label_h  = Screen:scaleBySize(18)
    local cell_pad = Screen:scaleBySize(5)
    local pad      = Screen:scaleBySize(12)
    local brd      = (th and th.border_size) or Screen:scaleBySize(2)
    local span     = Screen:scaleBySize(8)

    local bar_area_h = pager.PN_FOOTER_H + Screen:scaleBySize(12)

    local close_sz  = Screen:scaleBySize(22)
    local close_gap = Screen:scaleBySize(8)
    local hdr_pad_x = Screen:scaleBySize(10)
    local hit_min   = Screen:scaleBySize(44)
    local close_iw  = IW:new{ icon = "close",    width = close_sz, height = close_sz, alpha = true }
    local back_sz   = Screen:scaleBySize(28)
    local back_iw   = IW:new{ icon = "back.top", width = back_sz, height = back_sz, alpha = true }

    local frame_w   = math.floor(sw * 0.88)
    local content_w = frame_w - 2*pad - 2*brd
    local cols      = 5
    local cell_w    = math.floor(content_w / cols)
    local cell_h    = icon_sz + (label_h * 2) + cell_pad * 2 + Screen:scaleBySize(6)

    local count_face = NeoTheme and NeoTheme.getFace(15) or Font:getFace("x_smallinfofont", 15)
    local count_tw = TW:new{ text = "0", face = count_face, fgcolor = badge_txt, bold = has_color }

    local title_text_w = content_w - hdr_pad_x * 2 - back_sz - close_sz - close_gap * 2 - Screen:scaleBySize(48)
    local title_face = NeoTheme and NeoTheme.getFace(20) or Font:getFace("smallinfofont")
    local title_tw = TW:new{
        text      = _("Icons"),
        face      = title_face,
        fgcolor   = hdr_txt,
        bold      = true,
        max_width = math.max(Screen:scaleBySize(80), title_text_w),
    }
    local title_text_h = title_tw:getSize().h
    local title_h      = math.max(close_sz, title_text_h, back_sz) + Screen:scaleBySize(18)

    -- Toolbar row: modern 3-pill bar
    local toolbar_h = Screen:scaleBySize(42)

    local overhead      = 2*pad + 2*brd + title_h + span + toolbar_h + span + span + bar_area_h
    local max_grid_h    = math.max(cell_h, math.floor(sh * 0.82) - overhead)
    local rows_per_page = math.min(5, math.max(1, math.floor(max_grid_h / cell_h)))
    local grid_h        = rows_per_page * cell_h
    local per_page      = cols * rows_per_page

    -- Layout positions
    local frame_h = 2*pad + 2*brd + title_h + span + toolbar_h + span + grid_h + span + bar_area_h
    local frame_x = math.floor((sw - frame_w) / 2)
    local frame_y = math.max(0, math.floor((sh - frame_h) / 2))

    local content_x  = frame_x + brd + pad
    local content_y  = frame_y + brd + pad
    local toolbar_y  = content_y + title_h + span
    local grid_y     = toolbar_y + toolbar_h + span
    local bar_y      = grid_y + grid_h + span

    -- Build tree from icons_list
    local root_node = { dirs = {}, files = {}, path = _("Icons") }
    for _i, item in ipairs(icons_list) do
        local parts = {}
        for part in item.name:gmatch("[^/]+") do
            table.insert(parts, part)
        end
        local curr = root_node
        local current_path = ""
        for i = 1, #parts - 1 do
            local d = parts[i]
            current_path = current_path == "" and d or (current_path .. "/" .. d)
            if not curr.dirs[d] then
                curr.dirs[d] = { dirs = {}, files = {}, path = current_path }
            end
            curr = curr.dirs[d]
        end
        table.insert(curr.files, item)
    end

    local state = {
        current_node = root_node,
        history_stack = {},
        cur_page = 1,
        total_pages = 1,
        page_vgs = {},
        current_items = {},
        active_filter = "",   -- local name filter
        search_status = "",   -- e.g. "36 results | load more"
        search_offset = 0,    -- for load-more
        last_query = "",
        last_prefixes = "",
        last_tone_color = "#000000",
        can_load_more = false,
        delete_mode = false,
        selected_for_delete = {},
    }
    local SEARCH_LIMIT   = 30

    local function countSelectedForDelete()
        local n = 0
        for _k in pairs(state.selected_for_delete) do n = n + 1 end
        return n
    end

    local small_face = NeoTheme and NeoTheme.getFace(15) or Font:getFace("smallinfofont", 15)
    local ui = {}
    ui.search_tw = TW:new{ text = _("Search Online"), face = small_face, fgcolor = search_txt, bold = true }
    ui.filter_tw = TW:new{ text = _("Filter"), face = small_face, fgcolor = filter_txt, bold = has_color }
    ui.clear_tw  = TW:new{ text = _("Clear"), face = small_face, fgcolor = muted_c }
    ui.delete_tw = TW:new{ text = _("Delete"), face = small_face, fgcolor = del_txt, bold = true }
    ui.page_tw   = TW:new{ text = "", face = small_face, fgcolor = txt_c }

    local isz = math.floor(Screen:scaleBySize(20))
    ui.first_btn_tw = IW:new{ file = plugin_root .. "/icons/d-arrow-left.svg", width = isz, height = isz, alpha = true }
    ui.prev_btn_tw = IW:new{ file = plugin_root .. "/icons/tab_left_new.svg", width = isz, height = isz, alpha = true }
    ui.next_btn_tw = IW:new{ file = plugin_root .. "/icons/tab_right_new.svg", width = isz, height = isz, alpha = true }
    ui.last_btn_tw = IW:new{ file = plugin_root .. "/icons/d-arrow-right.svg", width = isz, height = isz, alpha = true }

    -- Pre-compute cell constants once per dialog
    local _cell_margin      = Screen:scaleBySize(6)
    local _cell_brd_sel     = Screen:scaleBySize(2)
    local _radius_cell      = cell_rad
    local _face_xs          = NeoTheme and NeoTheme.getFace(14) or Font:getFace("x_smallinfofont")
    local _max_tw           = cell_w - cell_pad * 2
    local _cell_inner_w     = cell_w - _cell_margin - cell_pad*2 - 2  -- brd=1 for normal
    local _cell_inner_h     = cell_h - _cell_margin - cell_pad*2 - 2
    local _cell_inner_w_sel = cell_w - _cell_margin - cell_pad*2 - 2*_cell_brd_sel
    local _cell_inner_h_sel = cell_h - _cell_margin - cell_pad*2 - 2*_cell_brd_sel

    local _custom_icon_path = utils_mod and utils_mod.resolveIcon(plugin_root .. "/icons/", "custom") or nil

    local _web_icon_path
    do
        local lfs2 = require("libs/libkoreader-lfs")
        local p = plugin_root .. "/icons/web.svg"
        _web_icon_path = (lfs2.attributes(p, "mode") == "file") and p or nil
    end

    local function buildPageVG(p)
        local pv      = VG:new{ align = "left" }
        local start_i = (p - 1) * per_page + 1
        local row_g
        for offset = 0, per_page - 1 do
            local i = start_i + offset
            if i > #state.current_items then break end
            if offset % cols == 0 then
                row_g = HG:new{ align = "top" }
                table.insert(pv, row_g)
            end

            local cell   = state.current_items[i]
            local is_dir = cell.is_dir
            local is_sel = cell.item and (current_icon == cell.item.name)
            local short, icon_w, sub_label

            if cell.is_search or cell.is_filter or cell.is_clear_temp or cell.is_load_more then
                short  = cell.name
                local ico = cell.is_search     and "search"
                         or cell.is_filter     and "resources"
                         or cell.is_load_more  and "refresh"
                         or "close"
                if cell.is_search and _web_icon_path then
                    icon_w = IW:new{ file = _web_icon_path, width = icon_sz, height = icon_sz, alpha = true }
                end
                if not icon_w then
                    icon_w = IW:new{ icon = ico, width = icon_sz, height = icon_sz, alpha = true }
                end
            elseif is_dir then
                short  = cell.name
                local cnt = #cell.node.files
                for _k in pairs(cell.node.dirs) do cnt = cnt + 1 end
                sub_label = "(" .. cnt .. ")"
                icon_w = IW:new{
                    icon   = "appbar.filebrowser",
                    width  = icon_sz, height = icon_sz, alpha = true,
                }
            else
                local name = cell.item.name
                local base = name:match("([^/]+)$") or name
                base = base:gsub("^quick_",""):gsub("^tab_",""):gsub("^lookup_","")
                local set_prefix = name:match("%.temp_search/([^_]+)_")
                short     = base
                sub_label = set_prefix and ("[" .. set_prefix .. "]") or nil
                icon_w = IW:new{
                    file   = cell.item.file or nil,
                    icon   = cell.item.file and nil or name,
                    width  = icon_sz, height = icon_sz, alpha = true,
                }
            end

            local cell_brd = is_sel and _cell_brd_sel or 1
            local is_del_sel = state.delete_mode and cell.item and (state.selected_for_delete[cell.item.name] ~= nil)
            if is_del_sel then
                short = "✓ " .. (short or "")
            end
            local cell_brd_c = is_del_sel and del_brd
                           or is_sel and sel_card_brd
                           or is_dir and dir_brd
                           or            div_c
            local cell_bg  = is_del_sel and del_sel_bg
                         or is_sel  and sel_card_bg
                         or is_dir  and dir_bg
                         or             win_bg
            is_sel = is_sel or is_del_sel

            local inner = VG:new{ align = "center", icon_w }
            table.insert(inner, TW:new{
                text      = short or "",
                face      = _face_xs,
                fgcolor   = txt_c,
                max_width = _max_tw,
            })
            if sub_label then
                table.insert(inner, TW:new{
                    text      = sub_label,
                    face      = _face_xs,
                    max_width = _max_tw,
                    fgcolor   = muted_c,
                })
            end

            local iw = is_sel and _cell_inner_w_sel or _cell_inner_w
            local ih = is_sel and _cell_inner_h_sel or _cell_inner_h
            table.insert(row_g, CC:new{
                dimen = Geom:new{ w = cell_w, h = cell_h },
                FC:new{
                    width      = cell_w - _cell_margin,
                    height     = cell_h - _cell_margin,
                    bordersize = cell_brd,
                    radius     = _radius_cell,
                    color      = cell_brd_c,
                    background = cell_bg,
                    padding    = cell_pad,
                    CC:new{
                        dimen = Geom:new{ w = iw, h = ih },
                        inner,
                    },
                }
            })
        end
        return pv
    end

    local function getPageVG(p)
        if p < 1 or p > state.total_pages then return nil end
        if not state.page_vgs[p] then
            state.page_vgs[p] = buildPageVG(p)
        end
        return state.page_vgs[p]
    end

    local rebuildGrid
    local function clearSearchAndFilter()
        state.active_filter = ""
        local lfs = require("libs/libkoreader-lfs")
        local dest_dir = plugin_root .. "/icons/.temp_search/"
        if lfs.attributes(dest_dir, "mode") == "directory" then
            for file in lfs.dir(dest_dir) do
                if file ~= "." and file ~= ".." then
                    os.remove(dest_dir .. file)
                end
            end
            lfs.rmdir(dest_dir)
        end
        root_node.dirs["Search Results"] = nil
        if state.current_node and state.current_node.name == "Search Results" then
            state.current_node = root_node
            state.history_stack = {}
        end
        state.can_load_more = false
        state.search_status = ""
        state.cur_page = 1
        rebuildGrid()
    end

    -- ── apply local filter to a files list ─────────────────────────────────
    local function applyFilter(files)
        if state.active_filter == "" then return files end
        local q = state.active_filter:lower()
        local out = {}
        for _i, f in ipairs(files) do
            local base = (f.name:match("([^/]+)$") or f.name):lower()
            if base:find(q, 1, true) then
                table.insert(out, f)
            end
        end
        return out
    end

    -- ── rebuild grid ────────────────────────────────────────────────────────
    function rebuildGrid()
        state.current_items = {}

        local dnames = {}
        for k in pairs(state.current_node.dirs) do table.insert(dnames, k) end
        table.sort(dnames)
        for _i, d in ipairs(dnames) do
            table.insert(state.current_items, { is_dir = true, name = d, node = state.current_node.dirs[d] })
        end

        -- apply filter to local files
        local files = applyFilter(state.current_node.files)
        for _i, f in ipairs(files) do
            table.insert(state.current_items, { is_dir = false, item = f })
        end

        -- Load More button inside Search Results
        if state.current_node.name == "Search Results" and state.can_load_more then
            table.insert(state.current_items, { is_load_more = true, name = _("Load More") })
        end

        state.total_pages = math.max(1, math.ceil(math.max(#state.current_items, 1) / per_page))
        if state.cur_page > state.total_pages then state.cur_page = state.total_pages end
        if state.cur_page < 1 then state.cur_page = 1 end

        if state.page_vgs then
            for _i, pv in pairs(state.page_vgs) do pv:free() end
        end
        state.page_vgs = {}

        local heading = state.current_node.path or _("Icons")
        if state.current_node.name == "Search Results" and state.search_status ~= "" then
            heading = heading .. " (" .. state.search_status .. ")"
        end
        title_tw:setText(heading)
        count_tw:setText(tostring(#state.current_items))
        if state.active_filter ~= "" then
            ui.filter_tw:setText(_("Filter") .. ": " .. state.active_filter)
            ui.filter_tw.fgcolor = accent_c
        else
            ui.filter_tw:setText(_("Filter"))
            ui.filter_tw.fgcolor = txt_c
        end
        local has_clearable = (state.active_filter ~= "") or (root_node.dirs["Search Results"] ~= nil)
        ui.clear_tw.fgcolor = has_clearable and txt_c or muted_c
        local del_cnt = countSelectedForDelete()
        if state.delete_mode then
            ui.delete_tw:setText(_("Delete") .. " (" .. tostring(del_cnt) .. ")")
            ui.delete_tw.fgcolor = Blitbuffer.COLOR_WHITE
        else
            ui.delete_tw:setText(_("Delete"))
            ui.delete_tw.fgcolor = del_txt
        end
    end

    rebuildGrid()

    local inner_frame = FC:new{
        width      = frame_w,
        height     = frame_h,
        background = win_bg,
        color      = brd_c,
        bordersize = brd,
        radius     = win_radius,
        padding    = pad,
        VS:new{ height = 0 },
    }

    local dialog

    local function paintBar(bb)
        if state.total_pages <= 1 then return end
        local bw = math.floor(content_w / 5)
        -- Pre-compute sizes once per paint call
        local btn_h   = ui.first_btn_tw:getSize().h
        local btn1_w  = ui.first_btn_tw:getSize().w
        local btn2_w  = ui.prev_btn_tw:getSize().w
        local btn3_w  = ui.next_btn_tw:getSize().w
        local btn4_w  = ui.last_btn_tw:getSize().w
        local cy = bar_y + math.floor((bar_area_h - btn_h) / 2)
        ui.first_btn_tw:paintTo(bb, content_x + math.floor((bw - btn1_w) / 2), cy)
        ui.prev_btn_tw:paintTo(bb,  content_x + bw + math.floor((bw - btn2_w) / 2), cy)

        local page_str = state.cur_page .. " / " .. state.total_pages
        ui.page_tw:setText(page_str)
        local ptw_sz  = ui.page_tw:getSize()
        local pcy = bar_y + math.floor((bar_area_h - ptw_sz.h) / 2)
        local pill_w = math.min(bw - Screen:scaleBySize(6), ptw_sz.w + Screen:scaleBySize(22))
        local pill_h = ptw_sz.h + Screen:scaleBySize(10)
        local pill_x = content_x + 2*bw + math.floor((bw - pill_w) / 2)
        local pill_y = bar_y + math.floor((bar_area_h - pill_h) / 2)
        bb:paintRoundedRect(pill_x, pill_y, pill_w, pill_h, card_bg, math.floor(pill_h / 2))
        bb:paintBorder(pill_x, pill_y, pill_w, pill_h, 1, div_c, math.floor(pill_h / 2))
        ui.page_tw:paintTo(bb, content_x + 2*bw + math.floor((bw - ptw_sz.w) / 2), pcy)

        ui.next_btn_tw:paintTo(bb, content_x + 3*bw + math.floor((bw - btn3_w) / 2), cy)
        ui.last_btn_tw:paintTo(bb, content_x + 4*bw + math.floor((bw - btn4_w) / 2), cy)

        for i=1, 4 do
            local lx = content_x + i*bw
            bb:paintRect(lx, bar_y + 4, 1, bar_area_h - 8, div_c)
        end
    end

    local function goToPage(p)
        if p < 1 or p > state.total_pages then return end
        state.cur_page = p
        UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
    end

    local function goBack()
        if #state.history_stack > 0 then
            state.current_node = table.remove(state.history_stack)
            state.cur_page = 1
            rebuildGrid()
            UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
        end
    end

    local function promptSaveDestination(item)
        local InputDialog = require("ui/widget/inputdialog")
        local InfoMessage = require("ui/widget/infomessage")
        local lfs = require("libs/libkoreader-lfs")

        local dest_dlg
        local default_name = item.file:match("([^/]+)$"):gsub("%.svg$", "")
        dest_dlg = InputDialog:new{
            title       = _("Icon Name (No extension):"),
            input_hint  = _("Ex: my_icon_name"),
            input       = default_name,
            buttons = {{
                { text = _("Cancel"), callback = function() UIManager:close(dest_dlg) end },
                {
                    text = _("Save"),
                    is_enter = true,
                    callback = function()
                        local icon_name = dest_dlg:getInputValue()
                        UIManager:close(dest_dlg)
                        if not icon_name or icon_name == "" then return end
                        icon_name = icon_name:gsub("[^%w_%-]", "")
                        if icon_name == "" then icon_name = default_name end

                        local iconify_dir = plugin_root .. "/icons/iconify/"
                        if lfs.attributes(iconify_dir, "mode") ~= "directory" then
                            lfs.mkdir(iconify_dir)
                        end
                        local new_path = iconify_dir .. icon_name .. ".svg"
                        local rel_name = "iconify/" .. icon_name
                        local ok_mv = os.rename(item.file, new_path)
                        if ok_mv then
                            if state.current_node and state.current_node.files then
                                for i = #state.current_node.files, 1, -1 do
                                    if state.current_node.files[i] == item then
                                        table.remove(state.current_node.files, i)
                                        break
                                    end
                                end
                            end
                            if not root_node.dirs["iconify"] then
                                root_node.dirs["iconify"] = { dirs = {}, files = {}, path = "iconify" }
                            end
                            local ic_node = root_node.dirs["iconify"]
                            local exists_in_ic = false
                            for _i, rf in ipairs(ic_node.files) do
                                if rf.name == rel_name then
                                    rf.file = new_path
                                    exists_in_ic = true
                                    break
                                end
                            end
                            if not exists_in_ic then
                                table.insert(ic_node.files, { name = rel_name, file = new_path })
                                table.sort(ic_node.files, function(a, b) return a.name < b.name end)
                            end
                            if utils_mod and utils_mod.clearIconPickerCache then
                                utils_mod.clearIconPickerCache()
                            end
                            rebuildGrid()
                            UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
                        end
                        UIManager:show(InfoMessage:new{ text = _("Icon saved to Iconify folder."), timeout = 2 })
                    end,
                },
            }},
        }
        UIManager:show(dest_dlg)
        dest_dlg:onShowKeyboard()
    end

    -- ── download icons from Iconify API ─────────────────────────────────────
    local function urlencode(str)
        if str then
            str = str:gsub("\n", "\r\n")
            str = str:gsub("([^%w %-%_%.%~])", function(c)
                return string.format("%%%02X", string.byte(c))
            end)
            str = str:gsub(" ", "%%20")
        end
        return str
    end

    local function doDownload(query, prefixes, offset, append)
        local InfoMessage = require("ui/widget/infomessage")
        local lfs = require("libs/libkoreader-lfs")

        local msg = InfoMessage:new{ text = _("Searching icons… Please wait.") }
        UIManager:show(msg)
        UIManager:forceRePaint()

        UIManager:scheduleIn(0.1, function()
            local ok_run, err_run = pcall(function()
            local ok_http, http = pcall(require, "socket.http")
            if not ok_http then
                UIManager:close(msg)
                UIManager:show(InfoMessage:new{ text = _("HTTP library not found."), timeout = 3 })
                return
            end

            local ltn12      = require("ltn12")
            local json       = require("json")
            local socketutil = require("socketutil")

            local resp = {}
            socketutil:set_timeout(8, 15)
            local q_escaped = urlencode(query)
            local api_url   = "https://api.iconify.design/search?query=" .. q_escaped
                           .. "&limit=" .. SEARCH_LIMIT
                           .. "&start=" .. offset
            if prefixes and prefixes ~= "" then
                api_url = api_url .. "&prefixes=" .. urlencode(prefixes)
            end

            local _dummy, code = http.request{ url = api_url, sink = ltn12.sink.table(resp) }
            socketutil:reset_timeout()

            if code ~= 200 then
                UIManager:close(msg)
                UIManager:show(InfoMessage:new{
                    text    = _("Connection error. Code: ") .. tostring(code),
                    timeout = 3,
                })
                return
            end

            local ok_j, data = pcall(json.decode, table.concat(resp))
            if not ok_j or not data or not data.icons or #data.icons == 0 then
                UIManager:close(msg)
                UIManager:show(InfoMessage:new{ text = _("No icons found for that query."), timeout = 3 })
                return
            end

            local dest_dir = plugin_root .. "/icons/.temp_search/"
            if not append then
                if lfs.attributes(dest_dir, "mode") == "directory" then
                    for file in lfs.dir(dest_dir) do
                        if file ~= "." and file ~= ".." then os.remove(dest_dir .. file) end
                    end
                else
                    lfs.mkdir(dest_dir)
                end
            else
                if lfs.attributes(dest_dir, "mode") ~= "directory" then
                    lfs.mkdir(dest_dir)
                end
            end

            local temp_node = root_node.dirs["Search Results"]
            if not temp_node or not append then
                temp_node = {
                    name  = "Search Results",
                    path  = "Search Results",
                    files = {},
                    dirs  = {},
                }
                root_node.dirs["Search Results"] = temp_node
            end

            local existing = {}
            for _i, ef in ipairs(temp_node.files) do
                existing[ef.file] = true
            end

            local downloaded = 0
            local total      = #data.icons
            local by_prefix  = {}
            local prefix_order = {}

            for _i, icon_id in ipairs(data.icons) do
                local prefix, name = icon_id:match("([^:]+):([^:]+)")
                if prefix and name then
                    local svg_path = dest_dir .. prefix .. "_" .. name .. ".svg"
                    if not existing[svg_path] then
                        if lfs.attributes(svg_path, "mode") == "file" then
                            existing[svg_path] = true
                            table.insert(temp_node.files, {
                                name = ".temp_search/" .. prefix .. "_" .. name,
                                file = svg_path,
                            })
                            downloaded = downloaded + 1
                        else
                            if not by_prefix[prefix] then
                                by_prefix[prefix] = {}
                                table.insert(prefix_order, prefix)
                            end
                            table.insert(by_prefix[prefix], name)
                        end
                    end
                end
            end

            -- Fetch SVGs in batch per prefix (1 HTTP request per icon set instead of 30)
            for _i, prefix in ipairs(prefix_order) do
                local names = by_prefix[prefix]
                local batch_url = "https://api.iconify.design/" .. urlencode(prefix) .. ".json?icons=" .. urlencode(table.concat(names, ","))
                local b_resp = {}
                socketutil:set_timeout(8, 12)
                local _d2, b_code = http.request{ url = batch_url, sink = ltn12.sink.table(b_resp) }
                socketutil:reset_timeout()

                local batch_ok = false
                if b_code == 200 then
                    local ok_b, b_data = pcall(json.decode, table.concat(b_resp))
                    if ok_b and type(b_data) == "table" and type(b_data.icons) == "table" then
                        batch_ok = true
                        local def_w = b_data.width or 24
                        local def_h = b_data.height or 24
                        for _i, name in ipairs(names) do
                            local icon_obj = b_data.icons[name]
                            if not icon_obj and type(b_data.aliases) == "table" and b_data.aliases[name] then
                                local parent_name = b_data.aliases[name].parent
                                if parent_name then icon_obj = b_data.icons[parent_name] end
                            end
                            local svg_str = buildSvgFromIconifyData(icon_obj, def_w, def_h, state.last_tone_color)
                            if svg_str then
                                local svg_path = dest_dir .. prefix .. "_" .. name .. ".svg"
                                local f = io.open(svg_path, "wb")
                                if f then
                                    f:write(svg_str)
                                    f:close()
                                    if not existing[svg_path] then
                                        existing[svg_path] = true
                                        table.insert(temp_node.files, {
                                            name = ".temp_search/" .. prefix .. "_" .. name,
                                            file = svg_path,
                                        })
                                    end
                                    downloaded = downloaded + 1
                                end
                            end
                        end
                    end
                end

                if not batch_ok then
                    logger.warn("neo_icon_picker: batch failed for prefix", prefix, b_code)
                    for _i, name in ipairs(names) do
                        local svg_url  = "https://api.iconify.design/" .. urlencode(prefix) .. "/" .. urlencode(name) .. ".svg"
                        local svg_path = dest_dir .. prefix .. "_" .. name .. ".svg"
                        local f = io.open(svg_path, "wb")
                        if f then
                            socketutil:set_timeout(5, 8)
                            local _dummy2, c2 = http.request{ url = svg_url, sink = ltn12.sink.file(f) }
                            pcall(function() f:close() end)
                            socketutil:reset_timeout()
                            if c2 == 200 then
                                if not existing[svg_path] then
                                    existing[svg_path] = true
                                    table.insert(temp_node.files, {
                                        name = ".temp_search/" .. prefix .. "_" .. name,
                                        file = svg_path,
                                    })
                                end
                                downloaded = downloaded + 1
                            else
                                os.remove(svg_path)
                                logger.warn("neo_icon_picker: download failed", c2, svg_url)
                            end
                        end
                    end
                end
            end

            UIManager:close(msg)

            local api_total = data.total or 0
            state.search_offset  = offset + total
            state.can_load_more  = (state.search_offset < api_total) and (state.search_offset <= 999 - SEARCH_LIMIT)
            state.last_query     = query
            state.last_prefixes  = prefixes

            local loaded_total = #temp_node.files
            state.search_status = string.format(_("%d icons loaded"), loaded_total)

            if downloaded > 0 or append then
                UIManager:show(InfoMessage:new{
                    text    = string.format(_("%d new icons downloaded!"), downloaded),
                    timeout = 2,
                })
            else
                UIManager:show(InfoMessage:new{
                    text    = _("Icons already cached."),
                    timeout = 2,
                })
            end

            if not append then
                table.insert(state.history_stack, state.current_node)
                state.current_node = temp_node
            else
                state.current_node = temp_node
            end
            state.cur_page = 1
            rebuildGrid()
            UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
            end)
            if not ok_run then
                logger.err("neo_icon_picker: search error", err_run)
                pcall(UIManager.close, UIManager, msg)
                UIManager:show(InfoMessage:new{ text = _("Connection error. Code: ") .. "err", timeout = 3 })
            end
        end)
    end

    -- ── source selection → query → download ─────────────────────────────────
    local function triggerSearch()
        local Menu        = require("ui/widget/menu")
        local InputDialog = require("ui/widget/inputdialog")
        local NetworkMgr  = require("ui/network/manager")

        local choices = {
            { text = _("Best Mix (Recommended)"),        id = "lucide,tabler,ph,solar,mdi,material-symbols" },
            { text = _("Lucide Icons (Clean Line)"),      id = "lucide" },
            { text = _("Tabler Icons (Modern Line)"),     id = "tabler" },
            { text = _("Phosphor Icons"),                 id = "ph" },
            { text = _("Solar Icons"),                    id = "solar" },
            { text = _("Fluent Color (Color E-Ink)"),     id = "fluent-color", keep_color = true },
            { text = _("Material Symbols (Google)"),      id = "material-symbols" },
            { text = _("Material Design Icons"),          id = "mdi" },
            { text = _("HugeIcons"),                      id = "hugeicons" },
            { text = _("Remix Icon"),                     id = "ri" },
            { text = _("Font Awesome Solid"),             id = "fa6-solid" },
            { text = _("Fluent UI (Microsoft)"),          id = "fluent" },
            { text = _("All Iconify Sources"),            id = "" },
        }

        local function openQueryDialog(prefixes, tone_color)
            state.last_tone_color = tone_color
            local input_dlg
            input_dlg = InputDialog:new{
                title      = _("Search Iconify (English keyword)"),
                input_hint = "book, wifi, moon, heart, settings…",
                buttons = {{
                    { text = _("Cancel"), callback = function() UIManager:close(input_dlg) end },
                    {
                        text     = _("Search"),
                        is_enter = true,
                        callback = function()
                            local query = input_dlg:getInputValue()
                            UIManager:close(input_dlg)
                            if not query or query == "" then return end
                            NetworkMgr:runWhenOnline(function()
                                doDownload(query, prefixes, 0, false)
                            end)
                        end,
                    },
                }},
            }
            UIManager:show(input_dlg)
            input_dlg:onShowKeyboard()
        end

        local choice_dlg
        choice_dlg = Menu:new{
            title          = _("Iconify: Choose Icon Source"),
            item_table     = choices,
            width          = math.floor(sw * 0.82),
            height         = math.floor(sh * 0.80),
            items_per_page = 13,
            onMenuChoice   = function(_menu_inst, item)
                UIManager:close(choice_dlg)
                local prefixes = item.id
                if item.keep_color then
                    openQueryDialog(prefixes, nil)
                    return
                end
                local ButtonDialog = require("ui/widget/buttondialog")
                local tone_dlg
                local tone_rows = {}
                for _ti, t in ipairs(ICONIFY_TONES) do
                    local t_ref = t
                    table.insert(tone_rows, { {
                        text = _(t_ref.name),
                        callback = function()
                            UIManager:close(tone_dlg)
                            openQueryDialog(prefixes, t_ref.color)
                        end,
                    } })
                end
                table.insert(tone_rows, { {
                    text = _("Cancel"),
                    callback = function() UIManager:close(tone_dlg) end,
                } })
                tone_dlg = ButtonDialog:new{
                    modal   = false,
                    title   = _("Choose Icon Color / Contrast"),
                    buttons = tone_rows,
                }
                UIManager:show(tone_dlg)
            end,
        }
        if choice_dlg[1] then choice_dlg[1].radius = Size.radius.window end
        local x = math.floor((sw - choice_dlg.dimen.w) / 2)
        local y = math.floor((sh - choice_dlg.dimen.h) / 2)
        UIManager:show(choice_dlg, nil, nil, x, y)
    end

    -- ── local filter ─────────────────────────────────────────────────────────
    local function triggerFilter()
        local InputDialog = require("ui/widget/inputdialog")
        local filter_dlg
        filter_dlg = InputDialog:new{
            title      = _("Filter icons by name"),
            input_hint = _("Type to filter…"),
            input      = state.active_filter,
            buttons = {{
                {
                    text     = _("Clear"),
                    callback = function()
                        state.active_filter = ""
                        UIManager:close(filter_dlg)
                        state.cur_page = 1
                        rebuildGrid()
                        UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
                    end,
                },
                {
                    text     = _("Apply"),
                    is_enter = true,
                    callback = function()
                        state.active_filter = filter_dlg:getInputValue() or ""
                        UIManager:close(filter_dlg)
                        state.cur_page = 1
                        rebuildGrid()
                        UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
                    end,
                },
            }},
        }
        UIManager:show(filter_dlg)
        filter_dlg:onShowKeyboard()
    end

    -- ── delete a local or archived icon with confirmation ────────────────────
    local function deleteIconCell(cell)
        local ConfirmBox  = require("ui/widget/confirmbox")
        local InfoMessage = require("ui/widget/infomessage")
        local item        = cell.item
        if not item or not item.name then return end

        local icons_root = plugin_root .. "/icons/"
        local is_direct_file = item.file and (item.file:sub(1, #icons_root) == icons_root)
        local short_name = (item.file and item.file:match("([^/]+)$")) or item.name

        local confirm
        confirm = ConfirmBox:new{
            text    = _("Delete icon?") .. "\n" .. short_name,
            ok_text = _("Delete"),
            ok_callback = function()
                if is_direct_file then
                    pcall(os.remove, item.file)
                else
                    -- Archive-backed icon (zip): mark permanently deleted so it never reappears
                    if utils_mod and utils_mod.markIconDeleted then
                        utils_mod.markIconDeleted(item.name)
                    end
                    if item.file then
                        pcall(os.remove, item.file)
                    end
                end
                for i, f in ipairs(state.current_node.files) do
                    if f == item then
                        table.remove(state.current_node.files, i)
                        break
                    end
                end
                UIManager:show(InfoMessage:new{ text = _("Icon deleted."), timeout = 2 })
                if utils_mod and utils_mod.clearIconPickerCache then
                    utils_mod.clearIconPickerCache()
                end
                state.cur_page = math.min(state.cur_page, math.max(1, math.ceil((#state.current_node.files) / per_page)))
                rebuildGrid()
                UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
            end,
        }
        UIManager:show(confirm)
    end

    -- ── PickerDlg widget ─────────────────────────────────────────────────────
    local PickerDlg = IC:extend{
        modal = false,
    }

    function PickerDlg:init()
        self:_init()
        self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
        self:registerTouchZones({
            {
                id          = "picker_tap",
                ges         = "tap",
                screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
                handler     = function(ges)
                    local fd = inner_frame.dimen
                    if not fd or not ges.pos:intersectWith(fd) then
                        UIManager:close(dialog)
                        return true
                    end
                    local gx, gy = ges.pos.x, ges.pos.y

                    -- Back button (aligned with drawn position + generous hit box)
                    if #state.history_stack > 0 then
                        local back_hit_w = math.max(hit_min, back_sz + hdr_pad_x * 2)
                        if gx >= content_x and gx < content_x + back_hit_w
                           and gy >= content_y and gy < content_y + title_h then
                            goBack()
                            return true
                        end
                    end

                    -- Close button (aligned with drawn position + generous hit box)
                    local close_hit_x = content_x + content_w - math.max(hit_min, close_sz + hdr_pad_x * 2)
                    if gx >= close_hit_x and gx <= content_x + content_w
                       and gy >= content_y and gy < content_y + title_h then
                        UIManager:close(dialog)
                        return true
                    end

                    -- Toolbar (4 pills: Search Online | Filter | Clear | Delete)
                    if gy >= toolbar_y and gy < toolbar_y + toolbar_h then
                        local q = content_w / 4
                        if gx < content_x + q then
                            triggerSearch()
                        elseif gx < content_x + 2 * q then
                            triggerFilter()
                        elseif gx < content_x + 3 * q then
                            clearSearchAndFilter()
                            UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
                        else
                            if not state.delete_mode then
                                state.delete_mode = true
                                state.selected_for_delete = {}
                                rebuildGrid()
                                UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
                            else
                                local cnt = countSelectedForDelete()
                                if cnt == 0 then
                                    state.delete_mode = false
                                    rebuildGrid()
                                    UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
                                else
                                    local ConfirmBox  = require("ui/widget/confirmbox")
                                    local InfoMessage = require("ui/widget/infomessage")
                                    UIManager:show(ConfirmBox:new{
                                        text = _("Selected icons will be deleted. Do you want to continue?") .. " (" .. tostring(cnt) .. ")",
                                        ok_text = _("Yes"),
                                        cancel_text = _("No"),
                                        ok_callback = function()
                                            local icons_root = plugin_root .. "/icons/"
                                            local function purgeNode(node)
                                                if not node then return end
                                                for i = #(node.files or {}), 1, -1 do
                                                    local it = node.files[i]
                                                    if it and state.selected_for_delete[it.name] then
                                                        local is_direct = it.file and (it.file:sub(1, #icons_root) == icons_root)
                                                        if is_direct then
                                                            pcall(os.remove, it.file)
                                                        else
                                                            if utils_mod and utils_mod.markIconDeleted then
                                                                utils_mod.markIconDeleted(it.name)
                                                            end
                                                            if it.file then pcall(os.remove, it.file) end
                                                        end
                                                        table.remove(node.files, i)
                                                    end
                                                end
                                                for _dk, dn in pairs(node.dirs or {}) do
                                                    purgeNode(dn)
                                                end
                                            end
                                            purgeNode(root_node)
                                            state.selected_for_delete = {}
                                            state.delete_mode = false
                                            if utils_mod and utils_mod.clearIconPickerCache then
                                                utils_mod.clearIconPickerCache()
                                            end
                                            rebuildGrid()
                                            UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
                                            UIManager:show(InfoMessage:new{ text = _("Selected icons deleted."), timeout = 2 })
                                        end,
                                    })
                                end
                            end
                        end
                        return true
                    end

                    -- Pager bar
                    if gy >= bar_y and gy < bar_y + bar_area_h then
                        if gx < content_x + content_w / 5 then
                            goToPage(1)
                        elseif gx < content_x + 2 * content_w / 5 then
                            goToPage(state.cur_page - 1)
                        elseif gx >= content_x + 3 * content_w / 5 and gx < content_x + 4 * content_w / 5 then
                            goToPage(state.cur_page + 1)
                        elseif gx >= content_x + 4 * content_w / 5 then
                            goToPage(state.total_pages)
                        end
                        return true
                    end

                    -- Grid
                    local grid_geom = Geom:new{
                        x = content_x, y = grid_y,
                        w = cols * cell_w, h = rows_per_page * cell_h,
                    }
                    if ges.pos:intersectWith(grid_geom) then
                        local col_i = math.floor((gx - content_x) / cell_w)
                        local row_i = math.floor((gy - grid_y) / cell_h)
                        local idx   = (state.cur_page - 1) * per_page + row_i * cols + col_i + 1
                        if idx >= 1 and idx <= #state.current_items then
                            local cell = state.current_items[idx]
                            if cell.is_load_more then
                                local NetworkMgr = require("ui/network/manager")
                                NetworkMgr:runWhenOnline(function()
                                    doDownload(state.last_query, state.last_prefixes, state.search_offset, true)
                                end)
                            elseif cell.is_dir then
                                table.insert(state.history_stack, state.current_node)
                                state.current_node = cell.node
                                state.cur_page = 1
                                rebuildGrid()
                                UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
                            else
                                -- file selected
                                if state.delete_mode and cell.item and cell.item.name then
                                    if state.selected_for_delete[cell.item.name] then
                                        state.selected_for_delete[cell.item.name] = nil
                                    else
                                        state.selected_for_delete[cell.item.name] = cell.item
                                    end
                                    rebuildGrid()
                                    UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
                                elseif state.current_node.name == "Search Results" then
                                    promptSaveDestination(cell.item)
                                else
                                    UIManager:close(dialog)
                                    on_select(cell.item.name)
                                end
                            end
                        end
                    end
                    return true
                end,
            },
            {
                id          = "picker_swipe",
                ges         = "swipe",
                screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
                handler     = function(ges)
                    local dir = ges.direction
                    if dir == "west"  then goToPage(state.cur_page + 1)
                    elseif dir == "east" then goToPage(state.cur_page - 1)
                    else UIManager:close(dialog)
                    end
                    return true
                end,
            },
        })
    end

    -- ── hold on grid cell → delete ────────────────────────────────────────────
    -- We add this AFTER init so it can reference `dialog` once assigned.


    local function rmdir_recursive(path)
        local lfs = require("libs/libkoreader-lfs")
        for file in lfs.dir(path) do
            if file ~= "." and file ~= ".." then
                local f = path .. "/" .. file
                if lfs.attributes(f, "mode") == "directory" then
                    rmdir_recursive(f)
                else
                    os.remove(f)
                end
            end
        end
        lfs.rmdir(path)
    end

    local function deleteDirCell(cell)
        local ConfirmBox  = require("ui/widget/confirmbox")
        local InfoMessage = require("ui/widget/infomessage")
        local lfs         = require("libs/libkoreader-lfs")
        local rel_dir     = (cell.node and cell.node.path) or cell.name
        if not rel_dir or rel_dir == "" then return end
        local target_dir  = plugin_root .. "/icons/" .. rel_dir .. "/"
        local is_real_dir = (lfs.attributes(target_dir, "mode") == "directory")

        local confirm = ConfirmBox:new{
            text    = _("Delete folder and ALL icons inside?\n") .. rel_dir,
            ok_text = _("Delete"),
            ok_callback = function()
                if is_real_dir then
                    rmdir_recursive(target_dir)
                else
                    if utils_mod and utils_mod.markFolderDeleted then
                        utils_mod.markFolderDeleted(rel_dir)
                    end
                end
                if state.current_node and state.current_node.dirs then
                    state.current_node.dirs[cell.name] = nil
                end
                UIManager:show(InfoMessage:new{ text = _("Folder deleted."), timeout = 2 })
                if utils_mod and utils_mod.clearIconPickerCache then
                    utils_mod.clearIconPickerCache()
                end
                state.cur_page = 1
                rebuildGrid()
                UIManager:setDirty(dialog, function() return "ui", dialog.dimen end)
            end,
        }
        UIManager:show(confirm)
    end

    
    local function handleLongPress(cell)
        local lfs = require("libs/libkoreader-lfs")
        local InfoMessage = require("ui/widget/infomessage")
        
        local is_dir = cell.is_dir
        local item = cell.item
        local target_path = ""
        local icons_root = plugin_root .. "/icons/"
        local short_name = ""
        
        if is_dir then
            local rel_dir = (cell.node and cell.node.path) or cell.name
            target_path = icons_root .. rel_dir
            short_name = cell.name
        else
            if not item or not item.name then return end
            target_path = item.file or ""
            short_name = (item.file and item.file:match("([^/]+)$")) or item.name
            -- Archive-backed icon (e.g. KOReader_Icons.zip / Dark_icons.zip / packs.zip): allow direct delete!
            if target_path == "" or target_path:sub(1, #icons_root) ~= icons_root then
                deleteIconCell(cell)
                return
            end
        end
        
        local dir, file = target_path:match("^(.*)/([^/]+)/?$")
        if not dir or not file then return end
        local lock_file = dir .. "/." .. file .. ".lock"
        
        local is_locked = lfs.attributes(lock_file, "mode") == "file"
        
        local ConfirmBox = require("ui/widget/confirmbox")
        local action_dlg
        if is_locked then
            action_dlg = ConfirmBox:new{
                text = short_name .. "\n" .. _("This item is locked."),
                ok_text = _("Unlock"),
                ok_callback = function()
                    os.remove(lock_file)
                    UIManager:show(InfoMessage:new{ text = _("Unlocked"), timeout = 2 })
                end,
            }
        else
            action_dlg = ConfirmBox:new{
                text = short_name,
                ok_text = _("Delete"),
                ok_callback = function()
                    if is_dir then
                        deleteDirCell(cell)
                    else
                        deleteIconCell(cell)
                    end
                end,
                other_buttons = {{
                    {
                        text = _("Lock"),
                        callback = function()
                            UIManager:close(action_dlg)
                            local f = io.open(lock_file, "w")
                            if f then f:close() end
                            UIManager:show(InfoMessage:new{ text = _("Locked"), timeout = 2 })
                        end
                    }
                }},
                other_buttons_first = true,
            }
        end
        UIManager:show(action_dlg)
    end

    local function registerHold(dlg)
        dlg:registerTouchZones({
            {
                id          = "picker_hold",
                ges         = "hold",
                screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
                overrides   = { "picker_tap", "picker_swipe" },
                handler     = function(ges)
                    local fd = inner_frame.dimen
                    if not fd or not ges.pos:intersectWith(fd) then return false end
                    local gx, gy = ges.pos.x, ges.pos.y
                    local grid_geom = Geom:new{
                        x = content_x, y = grid_y,
                        w = cols * cell_w, h = rows_per_page * cell_h,
                    }
                    if ges.pos:intersectWith(grid_geom) then
                        local col_i = math.floor((gx - content_x) / cell_w)
                        local row_i = math.floor((gy - grid_y) / cell_h)
                        local idx   = (state.cur_page - 1) * per_page + row_i * cols + col_i + 1
                        if idx >= 1 and idx <= #state.current_items then
                            local cell = state.current_items[idx]
                            if cell.is_dir and cell.name ~= "Search Results" then
                                handleLongPress(cell)
                                return true
                            elseif not cell.is_dir and cell.item then
                                handleLongPress(cell)
                                return true
                            end
                        end
                    end
                    return false
                end,
            },
        })
    end

    function PickerDlg:paintTo(bb, x, y)
        self.dimen.x = x
        self.dimen.y = y
        inner_frame.dimen = Geom:new{ x = frame_x, y = frame_y, w = frame_w, h = frame_h }
        inner_frame:paintTo(bb, frame_x, frame_y)

        -- Modern rounded header card (colored on color e-ink screens)
        bb:paintRoundedRect(content_x, content_y, content_w, title_h, hdr_bg, cell_rad)
        bb:paintBorder(content_x, content_y, content_w, title_h, 1, hdr_brd, cell_rad)

        -- Title row
        local title_start_x = content_x + hdr_pad_x
        if #state.history_stack > 0 then
            back_iw:paintTo(bb, title_start_x, content_y + math.floor((title_h - back_sz) / 2))
            title_start_x = title_start_x + back_sz + close_gap
        end
        title_tw:paintTo(bb, title_start_x, content_y + math.floor((title_h - title_text_h) / 2))

        local close_x = content_x + content_w - close_sz - hdr_pad_x
        close_iw:paintTo(bb, close_x, content_y + math.floor((title_h - close_sz) / 2))

        local csz = count_tw:getSize()
        local badge_pad_x = Screen:scaleBySize(8)
        local badge_w = csz.w + badge_pad_x * 2
        local badge_h = csz.h + Screen:scaleBySize(6)
        local badge_x = close_x - badge_w - Screen:scaleBySize(10)
        local badge_y = content_y + math.floor((title_h - badge_h) / 2)
        bb:paintRoundedRect(badge_x, badge_y, badge_w, badge_h, badge_bg, math.floor(badge_h / 2))
        bb:paintBorder(badge_x, badge_y, badge_w, badge_h, 1, hdr_brd, math.floor(badge_h / 2))
        count_tw:paintTo(bb, badge_x + badge_pad_x, badge_y + math.floor((badge_h - csz.h) / 2))

        -- Modern 4-pill toolbar container (Search Online | Filter | Clear | Delete)
        local tb_gap = Screen:scaleBySize(5)
        local bw = math.floor((content_w - tb_gap * 3) / 4)
        local tb_r = math.min(math.floor(toolbar_h / 2), cell_rad)
        local cy_s = toolbar_y + math.floor((toolbar_h - ui.search_tw:getSize().h) / 2)
        local cy_f = toolbar_y + math.floor((toolbar_h - ui.filter_tw:getSize().h) / 2)
        local cy_c = toolbar_y + math.floor((toolbar_h - ui.clear_tw:getSize().h) / 2)
        local cy_d = toolbar_y + math.floor((toolbar_h - ui.delete_tw:getSize().h) / 2)

        local p1_x = content_x
        local p2_x = content_x + bw + tb_gap
        local p3_x = content_x + (bw + tb_gap) * 2
        local p4_x = content_x + (bw + tb_gap) * 3
        local p4_w = content_w - (bw + tb_gap) * 3

        bb:paintRoundedRect(p1_x, toolbar_y, bw, toolbar_h, search_bg, tb_r)
        bb:paintBorder(p1_x, toolbar_y, bw, toolbar_h, 1, search_brd, tb_r)
        ui.search_tw:paintTo(bb, p1_x + math.floor((bw - ui.search_tw:getSize().w) / 2), cy_s)

        local filter_active = (state.active_filter ~= "")
        bb:paintRoundedRect(p2_x, toolbar_y, bw, toolbar_h, filter_active and sel_bg or filter_bg, tb_r)
        bb:paintBorder(p2_x, toolbar_y, bw, toolbar_h, 1, filter_active and accent_c or filter_brd, tb_r)
        ui.filter_tw:paintTo(bb, p2_x + math.floor((bw - ui.filter_tw:getSize().w) / 2), cy_f)

        bb:paintRoundedRect(p3_x, toolbar_y, bw, toolbar_h, clear_bg, tb_r)
        bb:paintBorder(p3_x, toolbar_y, bw, toolbar_h, 1, div_c, tb_r)
        ui.clear_tw:paintTo(bb, p3_x + math.floor((bw - ui.clear_tw:getSize().w) / 2), cy_c)

        bb:paintRoundedRect(p4_x, toolbar_y, p4_w, toolbar_h, state.delete_mode and del_act_bg or del_bg, tb_r)
        bb:paintBorder(p4_x, toolbar_y, p4_w, toolbar_h, state.delete_mode and Screen:scaleBySize(2) or 1, del_brd, tb_r)
        ui.delete_tw:paintTo(bb, p4_x + math.floor((p4_w - ui.delete_tw:getSize().w) / 2), cy_d)

        -- Grid
        local cur_pv = getPageVG(state.cur_page)
        if cur_pv then
            cur_pv:paintTo(bb, content_x, grid_y)
        end

        -- Pager
        if state.total_pages > 1 then
            paintBar(bb)
        end
    end

    function PickerDlg:onCloseWidget()
        if state.page_vgs then
            for _i, pv in pairs(state.page_vgs) do
                if pv and pv.free then pv:free() end
            end
            state.page_vgs = {}
        end
        if inner_frame and inner_frame.free then inner_frame:free() end
        if close_iw and close_iw.free then close_iw:free() end
        if back_iw and back_iw.free then back_iw:free() end
        if title_tw and title_tw.free then title_tw:free() end
        if count_tw and count_tw.free then count_tw:free() end
        if ui then
            for _i, w in pairs(ui) do
                if w and w.free then w:free() end
            end
        end
        UIManager:setDirty("all", "ui")
    end

    dialog = PickerDlg:new{}
    registerHold(dialog)
    UIManager:show(dialog, "ui")
end

return showIconPickerDialog
