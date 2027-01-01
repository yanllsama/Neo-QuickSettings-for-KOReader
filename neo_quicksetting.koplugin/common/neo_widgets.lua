local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local Font            = require("ui/font")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local ImageWidget     = require("ui/widget/imagewidget")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local LineWidget      = require("ui/widget/linewidget")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local Screen          = Device.screen

local ok_nt, NeoTheme = pcall(require, "common/neo_theme")
if not ok_nt then NeoTheme = nil end
local ok_tg, NeoToggle = pcall(require, "common/neo_toggle")
if not ok_tg then NeoToggle = nil end
local ok_i18n, NeoI18n = pcall(require, "neo_i18n")
local _ = (ok_i18n and NeoI18n and NeoI18n.gettext) or function(s) return s end

local M = {}

-- Widget catalog (id, display name, default grid span x row_span)
M.CATALOG = {
    { id = "__wdg_recent_books",   key = "recent_books",   name = "Recent Books",       span = 3, row_span = 2 },
    { id = "__wdg_current_book",   key = "current_book",   name = "Currently Reading",  span = 3, row_span = 2 },
    { id = "__wdg_daily_stats",    key = "daily_stats",    name = "Daily Reading Stats", span = 2, row_span = 1 },
    { id = "__wdg_light_presets",  key = "light_presets",  name = "Light Presets",      span = 3, row_span = 1 },
    { id = "__wdg_clock_battery",  key = "clock_battery",  name = "Clock & Battery",    span = 2, row_span = 1 },
    { id = "__wdg_timer",          key = "timer",          name = "Reading Timer",      span = 2, row_span = 1 },
    { id = "__wdg_last_highlight", key = "last_highlight", name = "Last Highlight",      span = 3, row_span = 2 },
    { id = "__wdg_weekly_chart",   key = "weekly_chart",   name = "Weekly Reading Chart",span = 3, row_span = 1 },
}

-- Persistent runtime state across panel refreshes
local _recent_idx = 1
local _current_idx = 1
local _timer_active = false
local _timer_start_ts = nil
local _timer_end_ts = nil
local _timer_task = nil
local _timer_next_alert_min = nil
local _stats_cache = nil

local function isBookOpen()
    local ok_r, ReaderUI = pcall(require, "apps/reader/readerui")
    return ok_r and ReaderUI ~= nil and ReaderUI.instance ~= nil
end

local function loadTimerPrefs()
    local def = { mode = "countdown", countdown_min = 30, countup_interval = 15 }
    if not G_reader_settings then return def end
    local saved = G_reader_settings:readSetting("neo_qs_timer_prefs")
    if type(saved) == "table" then
        def.mode = (saved.mode == "countup") and "countup" or "countdown"
        def.countdown_min = math.max(1, tonumber(saved.countdown_min) or 30)
        def.countup_interval = math.max(1, tonumber(saved.countup_interval) or 15)
    end
    return def
end

local function saveTimerPrefs(prefs)
    if G_reader_settings and type(prefs) == "table" then
        G_reader_settings:saveSetting("neo_qs_timer_prefs", prefs)
    end
end

local function stopTimerInternal()
    if _timer_task then
        pcall(UIManager.unschedule, UIManager, _timer_task)
        _timer_task = nil
    end
    _timer_active = false
    _timer_start_ts = nil
    _timer_end_ts = nil
    _timer_next_alert_min = nil
end

local function startTimerInternal()
    stopTimerInternal()
    if not isBookOpen() then return false end
    local prefs = loadTimerPrefs()
    local now = os.time()
    _timer_active = true
    _timer_start_ts = now
    if prefs.mode == "countdown" then
        local mins = math.max(1, prefs.countdown_min)
        _timer_end_ts = now + mins * 60
        _timer_task = function()
            stopTimerInternal()
            local InfoMessage = require("ui/widget/infomessage")
            UIManager:show(InfoMessage:new{
                text = _("Reading timer finished!"),
                timeout = 4,
            })
        end
        UIManager:scheduleIn(mins * 60, _timer_task)
    else
        local iv = math.max(1, prefs.countup_interval)
        _timer_next_alert_min = iv
        local function scheduleNextTick()
            _timer_task = function()
                if not _timer_active or not isBookOpen() then
                    stopTimerInternal()
                    return
                end
                local elapsed_min = _timer_next_alert_min or iv
                _timer_next_alert_min = elapsed_min + iv
                local InfoMessage = require("ui/widget/infomessage")
                UIManager:show(InfoMessage:new{
                    text = _("Reading time: ") .. tostring(elapsed_min) .. " " .. _("min"),
                    timeout = 3.5,
                })
                scheduleNextTick()
            end
            UIManager:scheduleIn(iv * 60, _timer_task)
        end
        scheduleNextTick()
    end
    return true
end

function M.onCloseDocument()
    stopTimerInternal()
end
local _stats_cache_ts = 0
local _weekly_cache = nil
local _weekly_cache_ts = 0

local function getWeeklyMinutes()
    local now = os.time()
    if _weekly_cache and (now - _weekly_cache_ts) < 30 then
        return _weekly_cache
    end
    local days = {}
    local day_map = {}
    local t = os.date("*t", now)
    local today_start = os.time{ year = t.year, month = t.month, day = t.day, hour = 0, min = 0, sec = 0 }
    for i = 6, 0, -1 do
        local ts = today_start - i * 86400
        local key = os.date("%Y-%m-%d", ts)
        local lbl = os.date("%a", ts):sub(1, 2)
        local entry = { key = key, label = lbl, minutes = 0 }
        table.insert(days, entry)
        day_map[key] = entry
    end
    pcall(function()
        local ok_sq, SQ3 = pcall(require, "lua-ljsqlite3/init")
        if not ok_sq or not SQ3 then
            ok_sq, SQ3 = pcall(require, "libs/libkoreader-sqlite3")
        end
        if not ok_sq or not SQ3 then return end
        local DataStorage = require("datastorage")
        local db_path = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
        local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
        if ok_lfs and lfs.attributes(db_path, "mode") ~= "file" then return end
        local conn = SQ3.open(db_path)
        if not conn then return end
        local stmt = conn:prepare("SELECT strftime('%Y-%m-%d', start_time, 'unixepoch', 'localtime') AS d, COALESCE(SUM(duration), 0) FROM page_stat_data WHERE start_time >= ? GROUP BY d")
        if stmt then
            stmt:bind(today_start - 6 * 86400)
            for r in stmt:rows() do
                local dkey = r[1]
                local mins = math.floor((tonumber(r[2]) or 0) / 60 + 0.5)
                if dkey and day_map[dkey] then
                    day_map[dkey].minutes = mins
                end
            end
            stmt:close()
        end
        conn:close()
    end)
    _weekly_cache = days
    _weekly_cache_ts = now
    return days
end

local function getFace(size)
    if NeoTheme and NeoTheme.getFace then
        return NeoTheme.getFace(size)
    end
    return Font:getFace("smallinfofont", size)
end

local function makeProgressBar(w, h, frac, fg_c)
    local f = math.max(0, math.min(1, frac or 0))
    local fw = math.floor(w * f + 0.5)
    local bar = {
        dimen = Geom:new{ w = w, h = h },
    }
    function bar:getSize() return self.dimen end
    function bar:handleEvent() return false end
    function bar:paintTo(bb, x, y)
        self.dimen.x = x
        self.dimen.y = y
        local r = math.max(1, math.floor(h / 2))
        bb:paintRoundedRect(x, y, w, h, Blitbuffer.COLOR_WHITE, r)
        bb:paintBorder(x, y, w, h, 1, Blitbuffer.COLOR_DARK_GRAY, r)
        if fw >= h then
            bb:paintRoundedRect(x, y, fw, h, fg_c or Blitbuffer.COLOR_BLACK, r)
        elseif fw > 0 then
            bb:paintRect(x + 1, y + 1, math.max(1, fw - 1), math.max(1, h - 2), fg_c or Blitbuffer.COLOR_BLACK)
        end
    end
    return bar
end

-- Helper: get recent books from KOReader's ReadHistory
local function getRecentBooks(max_n)
    max_n = max_n or 10
    local out = {}
    pcall(function()
        local ReadHistory = require("readhistory")
        if ReadHistory and ReadHistory.hist then
            local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
            for _i, item in ipairs(ReadHistory.hist) do
                if item and item.file and not item.dim then
                    local exists = (not ok_lfs) or (lfs.attributes(item.file, "mode") == "file")
                    if exists then
                        table.insert(out, item.file)
                        if #out >= max_n then break end
                    end
                end
            end
        end
    end)
    return out
end

-- Helper: read book metadata + progress + optional cover safely
local function getBookSummary(filepath, cw, ch)
    local info = {
        file    = filepath,
        title   = filepath and (filepath:match("([^/\\]+)$") or filepath):gsub("%.[^%.]+$", "") or _("No book"),
        author  = "",
        percent = 0,
        page    = nil,
        pages   = nil,
        cover   = nil,
    }
    if not filepath then return info end

    pcall(function()
        local DocSettings = require("docsettings")
        local ds = DocSettings:open(filepath)
        if ds then
            local p = ds:readSetting("percent_finished")
            if type(p) == "number" then info.percent = math.max(0, math.min(1, p)) end
            -- Prefer locked physical page count from Physical Page Sync Pro when available
            local sync_enabled = ds:readSetting("yanllsama_sync_enabled")
            local phys_pages = tonumber(ds:readSetting("yanllsama_physical_pages"))
            if sync_enabled ~= false and phys_pages and phys_pages > 0 then
                local total_p = math.floor(phys_pages + 0.5)
                local offset_p = math.floor(tonumber(ds:readSetting("yanllsama_page_offset")) or 0)
                info.pages = total_p
                info.page = math.max(1, math.min(total_p, math.floor(total_p * info.percent + 0.5) + offset_p))
                info.is_physical = true
            else
                local pg = ds:readSetting("doc_pages")
                if type(pg) == "number" and pg > 0 then
                    info.pages = pg
                    info.page = math.max(1, math.min(pg, math.floor(pg * info.percent + 0.5)))
                end
            end
            local props = ds:readSetting("doc_props")
            if type(props) == "table" then
                if props.title and props.title ~= "" then info.title = props.title end
                if props.authors and props.authors ~= "" then info.author = props.authors end
            end
        end
    end)

    if cw and ch and cw > 10 and ch > 10 then
        pcall(function()
            local ok_bim, bim = pcall(require, "bookinfomanager")
            if ok_bim and bim and bim.getBookInfo then
                local bi = bim:getBookInfo(filepath, true)
                if bi then
                    if bi.title and bi.title ~= "" then info.title = bi.title end
                    if bi.authors and bi.authors ~= "" then info.author = bi.authors end
                    if bi.cover_bb then
                        local bw = bi.cover_bb:getWidth()
                        local bh = bi.cover_bb:getHeight()
                        if bw > 0 and bh > 0 then
                            local sf = math.min(cw / bw, ch / bh)
                            info.cover = ImageWidget:new{
                                image          = bi.cover_bb,
                                image_disposable = false,
                                scale_factor   = sf,
                                width          = math.floor(bw * sf),
                                height         = math.floor(bh * sf),
                            }
                        end
                    end
                end
            end
        end)
    end
    return info
end

local function makeCoverBox(cover_w, title, cw, ch, th)
    if cover_w then
        return FrameContainer:new{
            width      = cw,
            height     = ch,
            radius     = Screen:scaleBySize(6),
            bordersize = 1,
            color      = th.border_color,
            background = Blitbuffer.COLOR_WHITE,
            padding    = 0,
            CenterContainer:new{
                dimen = Geom:new{ w = math.max(1, cw - 2), h = math.max(1, ch - 2) },
                cover_w,
            },
        }
    end
    -- Clean typographic placeholder cover
    return FrameContainer:new{
        width      = cw,
        height     = ch,
        radius     = Screen:scaleBySize(6),
        bordersize = 1,
        color      = th.border_color,
        background = th.card_bg,
        padding    = Screen:scaleBySize(3),
        CenterContainer:new{
            dimen = Geom:new{ w = math.max(1, cw - 8), h = math.max(1, ch - 8) },
            TextBoxWidget:new{
                text      = title or "📖",
                face      = getFace(10),
                fgcolor   = th.text_color,
                width     = math.max(16, cw - 8),
                height    = math.max(16, ch - 8),
                alignment = "center",
            },
        },
    }
end

local function openBookFile(filepath, touch_menu, book_title)
    if not filepath then return end
    local ConfirmBox = require("ui/widget/confirmbox")
    local disp_title = (book_title and book_title ~= "")
        and book_title
        or (filepath:match("([^/\\]+)$") or filepath):gsub("%.[^%.]+$", "")
    UIManager:show(ConfirmBox:new{
        text        = _("Open this book?") .. "\n\n" .. disp_title,
        ok_text     = _("Open"),
        cancel_text = _("Cancel"),
        ok_callback = function()
            if touch_menu and touch_menu.onCloseAllMenus then
                pcall(touch_menu.onCloseAllMenus, touch_menu)
            elseif touch_menu then
                pcall(UIManager.close, UIManager, touch_menu.show_parent or touch_menu)
            end
            UIManager:scheduleIn(0.05, function()
                pcall(function()
                    local ReaderUI = require("apps/reader/readerui")
                    if ReaderUI and ReaderUI.showReader then
                        ReaderUI:showReader(filepath)
                    end
                end)
            end)
        end,
    })
end

-- Helper: query today's reading stats + streak from KOReader's statistics.sqlite3 (cached 30s)
local function getDailyStats()
    local now = os.time()
    if _stats_cache and (now - _stats_cache_ts) < 30 then
        return _stats_cache
    end
    local res = { minutes = 0, pages = 0, streak = 0 }
    pcall(function()
        local ok_sq, SQ3 = pcall(require, "lua-ljsqlite3/init")
        if not ok_sq or not SQ3 then
            ok_sq, SQ3 = pcall(require, "libs/libkoreader-sqlite3")
        end
        if not ok_sq or not SQ3 then return end
        local DataStorage = require("datastorage")
        local db_path = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
        local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
        if ok_lfs and lfs.attributes(db_path, "mode") ~= "file" then return end
        local conn = SQ3.open(db_path)
        if not conn then return end
        local t = os.date("*t", now)
        local day_start = os.time{ year = t.year, month = t.month, day = t.day, hour = 0, min = 0, sec = 0 }
        local stmt = conn:prepare("SELECT COALESCE(SUM(duration), 0), COUNT(DISTINCT id_book || ':' || page) FROM page_stat_data WHERE start_time >= ?")
        if stmt then
            stmt:bind(day_start)
            local row = stmt:step()
            if row then
                res.minutes = math.floor((tonumber(row[1]) or 0) / 60 + 0.5)
                res.pages   = tonumber(row[2]) or 0
            end
            stmt:close()
        end
        -- Compute simple streak over last 30 days
        local s_stmt = conn:prepare("SELECT DISTINCT strftime('%Y-%m-%d', start_time, 'unixepoch', 'localtime') AS d FROM page_stat_data WHERE start_time >= ? ORDER BY d DESC")
        if s_stmt then
            s_stmt:bind(day_start - 30 * 86400)
            local days = {}
            for r in s_stmt:rows() do
                if r[1] then days[r[1]] = true end
            end
            s_stmt:close()
            local streak = 0
            local check_ts = day_start
            if not days[os.date("%Y-%m-%d", check_ts)] then
                check_ts = check_ts - 86400
            end
            while days[os.date("%Y-%m-%d", check_ts)] do
                streak = streak + 1
                check_ts = check_ts - 86400
            end
            res.streak = streak
        end
        conn:close()
    end)
    _stats_cache = res
    _stats_cache_ts = now
    return res
end

-- Helper: read latest highlight/annotation from active or most recent book
local function getLastHighlight()
    local books = getRecentBooks(3)
    local fp = books[1]
    if not fp then return nil end
    local found = nil
    pcall(function()
        local DocSettings = require("docsettings")
        local ds = DocSettings:open(fp)
        if not ds then return end
        local annots = ds:readSetting("annotations") or ds:readSetting("bookmarks")
        if type(annots) == "table" and #annots > 0 then
            for i = #annots, 1, -1 do
                local a = annots[i]
                local txt = a and (a.text or a.notes)
                if type(txt) == "string" and txt ~= "" then
                    found = {
                        file    = fp,
                        text    = txt:gsub("%s+", " "),
                        chapter = a.chapter or "",
                        page    = a.pageno or a.page,
                    }
                    break
                end
            end
        end
    end)
    return found
end

local function wrapCard(content, w, h, th, is_selected)
    local brd = is_selected and Screen:scaleBySize(3) or 1
    local bc  = is_selected and th.accent_color or th.border_color
    local bg  = is_selected and th.dim_bg or Blitbuffer.COLOR_WHITE
    return FrameContainer:new{
        width      = w,
        height     = h,
        radius     = Screen:scaleBySize(12),
        bordersize = brd,
        color      = bc,
        background = bg,
        padding    = 0,
        CenterContainer:new{
            dimen = Geom:new{ w = math.max(1, w - brd * 2), h = math.max(1, h - brd * 2) },
            content,
        },
    }
end

-- ============================================================================
-- MASTER WIDGET BUILDER
-- ============================================================================
function M.buildWidget(widget_id, w, h, ctx)
    local th          = ctx.theme
    local is_edit     = ctx.edit_mode == true
    local is_selected = is_edit and (ctx.edit_selected_id == widget_id)
    local pad         = Screen:scaleBySize(8)
    local inner_w     = math.max(40, w - pad * 2 - 4)
    local inner_h     = math.max(30, h - pad * 2 - 4)

    -- 1. RECENT BOOKS (Swipeable carousel with cover + title + % + tap to open)
    if widget_id == "__wdg_recent_books" then
        local books = getRecentBooks(10)
        if #books == 0 then
            local empty = TextWidget:new{ text = _("Recent Books"), face = getFace(14), fgcolor = th.text_muted }
            return wrapCard(empty, w, h, th, is_selected), nil, nil
        end
        if _recent_idx < 1 or _recent_idx > #books then _recent_idx = 1 end
        local fp = books[_recent_idx]
        local ch = math.max(Screen:scaleBySize(44), inner_h - Screen:scaleBySize(6))
        local cw = math.max(Screen:scaleBySize(32), math.min(math.floor(inner_w * 0.34), math.floor(ch * 0.68)))
        local info = getBookSummary(fp, cw, ch)
        local cover_box = makeCoverBox(info.cover, info.title, cw, ch, th)

        local right_w = math.max(40, inner_w - cw - Screen:scaleBySize(8))
        local pct_int = math.floor(info.percent * 100 + 0.5)
        local hdr_str = _("Recent") .. "  ‹ " .. tostring(_recent_idx) .. "/" .. tostring(#books) .. " ›"

        local right_vg = VerticalGroup:new{
            align = "left",
            TextWidget:new{ text = hdr_str, face = getFace(11), fgcolor = th.text_muted, max_width = right_w },
            VerticalSpan:new{ width = Screen:scaleBySize(3) },
            TextWidget:new{ text = info.title, face = getFace(14), fgcolor = th.text_color, bold = true, max_width = right_w },
            (info.author ~= "") and TextWidget:new{ text = info.author, face = getFace(11), fgcolor = th.text_muted, max_width = right_w } or nil,
            VerticalSpan:new{ width = Screen:scaleBySize(6) },
            makeProgressBar(right_w, Screen:scaleBySize(7), info.percent, th.accent_color),
            VerticalSpan:new{ width = Screen:scaleBySize(3) },
            TextWidget:new{
                text      = tostring(pct_int) .. "%" .. (info.pages and (" · " .. tostring(info.page) .. "/" .. tostring(info.pages)) or ""),
                face      = getFace(11),
                fgcolor   = th.text_color,
                bold      = true,
                max_width = right_w,
            },
        }
        local row = HorizontalGroup:new{
            align = "center",
            cover_box,
            HorizontalSpan:new{ width = Screen:scaleBySize(8) },
            LeftContainer:new{ dimen = Geom:new{ w = right_w, h = ch }, right_vg },
        }
        local card = wrapCard(row, w, h, th, is_selected)
        local on_tap = function()
            openBookFile(fp, ctx.touch_menu, info.title)
        end
        local on_swipe = function(dir)
            if #books <= 1 then return false end
            if dir == "west" or dir == "north" then
                _recent_idx = (_recent_idx % #books) + 1
            elseif dir == "east" or dir == "south" then
                _recent_idx = ((_recent_idx - 2) % #books) + 1
            else
                return false
            end
            if ctx.touch_menu and ctx.touch_menu.updateItems then
                ctx.touch_menu:updateItems()
            end
            return true
        end
        return card, on_tap, on_swipe
    end

    -- 2. CURRENTLY READING (Swipeable up/down book card with physical page count)
    if widget_id == "__wdg_current_book" then
        local books = getRecentBooks(10)
        if #books == 0 then
            local empty = TextWidget:new{ text = _("Currently Reading"), face = getFace(14), fgcolor = th.text_muted }
            return wrapCard(empty, w, h, th, is_selected), nil, nil
        end
        if _current_idx < 1 or _current_idx > #books then _current_idx = 1 end
        local fp = books[_current_idx]
        local ch = math.max(Screen:scaleBySize(46), inner_h - Screen:scaleBySize(4))
        local cw = math.max(Screen:scaleBySize(34), math.min(math.floor(inner_w * 0.34), math.floor(ch * 0.68)))
        local info = getBookSummary(fp, cw, ch)
        local cover_box = makeCoverBox(info.cover, info.title, cw, ch, th)
        local right_w = math.max(40, inner_w - cw - Screen:scaleBySize(10))
        local pct_int = math.floor(info.percent * 100 + 0.5)
        local hdr_str = _("Now Reading") .. (#books > 1 and ("  ↕ " .. tostring(_current_idx) .. "/" .. tostring(#books)) or "")
        local page_str
        if info.pages and info.page then
            local left_pg = math.max(0, info.pages - info.page)
            page_str = tostring(pct_int) .. "% · " .. tostring(info.page) .. "/" .. tostring(info.pages) .. " (" .. tostring(left_pg) .. ")"
        else
            page_str = tostring(pct_int) .. "%"
        end

        local right_vg = VerticalGroup:new{
            align = "left",
            TextWidget:new{ text = hdr_str, face = getFace(11), fgcolor = th.text_muted, max_width = right_w },
            VerticalSpan:new{ width = Screen:scaleBySize(2) },
            TextWidget:new{ text = info.title, face = getFace(14), fgcolor = th.text_color, bold = true, max_width = right_w },
            (info.author ~= "") and TextWidget:new{ text = info.author, face = getFace(11), fgcolor = th.text_muted, max_width = right_w } or nil,
            VerticalSpan:new{ width = Screen:scaleBySize(6) },
            makeProgressBar(right_w, Screen:scaleBySize(8), info.percent, th.accent_color),
            VerticalSpan:new{ width = Screen:scaleBySize(3) },
            TextWidget:new{
                text      = page_str,
                face      = getFace(11),
                fgcolor   = th.text_color,
                bold      = true,
                max_width = right_w,
            },
        }
        local row = HorizontalGroup:new{
            align = "center",
            cover_box,
            HorizontalSpan:new{ width = Screen:scaleBySize(10) },
            LeftContainer:new{ dimen = Geom:new{ w = right_w, h = ch }, right_vg },
        }
        local on_tap = function() openBookFile(fp, ctx.touch_menu, info.title) end
        local on_swipe = function(dir)
            if #books <= 1 then return false end
            if dir == "north" or dir == "west" then
                _current_idx = (_current_idx % #books) + 1
            elseif dir == "south" or dir == "east" then
                _current_idx = ((_current_idx - 2) % #books) + 1
            else
                return false
            end
            if ctx.touch_menu and ctx.touch_menu.updateItems then
                ctx.touch_menu:updateItems()
            end
            return true
        end
        return wrapCard(row, w, h, th, is_selected), on_tap, on_swipe
    end

    -- 3. DAILY READING STATS (Today's minutes, pages & streak)
    if widget_id == "__wdg_daily_stats" then
        local st = getDailyStats()
        local vg = VerticalGroup:new{
            align = "center",
            TextWidget:new{
                text      = tostring(st.minutes) .. " " .. _("min") .. " · " .. tostring(st.pages) .. " " .. _("pg"),
                face      = getFace(14),
                fgcolor   = th.text_color,
                bold      = true,
                max_width = inner_w,
            },
            VerticalSpan:new{ width = Screen:scaleBySize(3) },
            TextWidget:new{
                text      = _("Today") .. (st.streak > 0 and (" · 🔥 " .. tostring(st.streak) .. " " .. _("d")) or ""),
                face      = getFace(11),
                fgcolor   = th.text_muted,
                max_width = inner_w,
            },
        }
        local on_tap = function()
            pcall(function()
                local Event = require("ui/event")
                UIManager:broadcastEvent(Event:new("ShowCalendarView"))
            end)
        end
        return wrapCard(vg, w, h, th, is_selected), on_tap, nil
    end

    -- 4. QUICK LIGHT PRESETS (Day / Evening / Night — tap left/mid/right third!)
    if widget_id == "__wdg_light_presets" then
        local presets = {
            { lbl = _("Day"),     fl = 0,  wl = 0  },
            { lbl = _("Evening"), fl = 35, wl = 45 },
            { lbl = _("Night"),   fl = 12, wl = 85 },
        }
        local gap = Screen:scaleBySize(4)
        local pw = math.floor((inner_w - gap * 2) / 3)
        local ph = math.max(Screen:scaleBySize(28), inner_h - Screen:scaleBySize(4))
        local row = HorizontalGroup:new{ align = "center" }
        for i, pr in ipairs(presets) do
            local pill = FrameContainer:new{
                width      = pw,
                height     = ph,
                radius     = Screen:scaleBySize(8),
                bordersize = 1,
                color      = th.subtle_border,
                background = th.card_bg,
                padding    = 0,
                CenterContainer:new{
                    dimen = Geom:new{ w = math.max(1, pw - 2), h = math.max(1, ph - 2) },
                    TextWidget:new{ text = pr.lbl, face = getFace(12), fgcolor = th.text_color, bold = true, max_width = pw - 4 },
                },
            }
            table.insert(row, pill)
            if i < 3 then table.insert(row, HorizontalSpan:new{ width = gap }) end
        end
        local card = wrapCard(row, w, h, th, is_selected)
        local on_tap = function(ges)
            local powerd = ctx.powerd
            if not powerd then return end
            local idx = 1
            if ges and ges.pos and card.dimen and card.dimen.x and card.dimen.w and card.dimen.w > 0 then
                local frac = (ges.pos.x - card.dimen.x) / card.dimen.w
                if frac < 0.333 then idx = 1 elseif frac < 0.666 then idx = 2 else idx = 3 end
            end
            local pr = presets[idx]
            pcall(function()
                if Device:hasFrontlight() then
                    local max_fl = powerd.fl_max or 100
                    powerd:setIntensity(math.floor(max_fl * pr.fl / 100 + 0.5))
                end
                if Device:hasNaturalLight() then
                    powerd:setWarmth(pr.wl)
                end
            end)
            if ctx.touch_menu and ctx.touch_menu.updateItems then
                ctx.touch_menu:updateItems()
            end
        end
        return card, on_tap, nil
    end

    -- 5. CLOCK & BATTERY CARD
    if widget_id == "__wdg_clock_battery" then
        local time_s = os.date("%H:%M")
        local date_s = os.date("%d.%m")
        local batt_s = ""
        pcall(function()
            local powerd = ctx.powerd or Device:getPowerDevice()
            if powerd and powerd.getCapacity then
                local cap = powerd:getCapacity()
                local chg = powerd.isCharging and powerd:isCharging()
                batt_s = (chg and "⚡" or "") .. tostring(cap) .. "%"
            end
        end)
        local vg = VerticalGroup:new{
            align = "center",
            TextWidget:new{ text = time_s, face = getFace(19), fgcolor = th.text_color, bold = true, max_width = inner_w },
            TextWidget:new{
                text      = date_s .. (batt_s ~= "" and (" · " .. batt_s) or ""),
                face      = getFace(11),
                fgcolor   = th.text_muted,
                max_width = inner_w,
            },
        }
        return wrapCard(vg, w, h, th, is_selected), nil, nil
    end

    -- 6. READING TIMER (Book-only; on-widget ON/OFF button + tap for Countdown/Count-Up settings)
    if widget_id == "__wdg_timer" then
        local book_open = isBookOpen()
        if _timer_active and not book_open then
            stopTimerInternal()
        end
        local prefs = loadTimerPrefs()
        local now = os.time()
        local main_s, sub_s

        if _timer_active and book_open then
            if prefs.mode == "countdown" and _timer_end_ts then
                local rem = math.max(0, math.ceil((_timer_end_ts - now) / 60))
                main_s = "⏱ " .. tostring(rem) .. " " .. _("min")
                sub_s  = _("Countdown") .. " · " .. tostring(prefs.countdown_min) .. " " .. _("min")
            else
                local elap = _timer_start_ts and math.max(0, math.floor((now - _timer_start_ts) / 60)) or 0
                main_s = "⏱ +" .. tostring(elap) .. " " .. _("min")
                sub_s  = _("Count Up") .. " · /" .. tostring(prefs.countup_interval) .. " " .. _("min")
            end
        else
            main_s = "⏱ " .. (prefs.mode == "countdown"
                and (tostring(prefs.countdown_min) .. " " .. _("min"))
                or  ("+" .. tostring(prefs.countup_interval) .. " " .. _("min")))
            sub_s = book_open
                and (prefs.mode == "countdown" and _("Countdown") or _("Count Up"))
                or  _("Open a book")
        end

        local tog_btn, tog_w, tog_h
        if NeoToggle then
            tog_btn = NeoToggle:new{
                value_func = function() return _timer_active == true end,
            }
            local tsz = tog_btn:getSize()
            tog_w = tsz.w
            tog_h = tsz.h
        else
            tog_w = Screen:scaleBySize(44)
            tog_h = Screen:scaleBySize(26)
            tog_btn = FrameContainer:new{
                width      = tog_w,
                height     = tog_h,
                radius     = math.floor(tog_h / 2),
                bordersize = 1,
                color      = _timer_active and (th.accent_color or Blitbuffer.COLOR_BLACK) or (th.border_color or Blitbuffer.COLOR_DARK_GRAY),
                background = _timer_active and (th.accent_color or Blitbuffer.COLOR_BLACK) or (th.card_bg or Blitbuffer.COLOR_GRAY_E),
                padding    = 0,
            }
        end
        local left_w = math.max(Screen:scaleBySize(44), inner_w - tog_w - Screen:scaleBySize(6))
        local info_vg = VerticalGroup:new{
            align = "left",
            TextWidget:new{ text = main_s, face = getFace(13), fgcolor = th.text_color, bold = true, max_width = left_w },
            VerticalSpan:new{ width = Screen:scaleBySize(2) },
            TextWidget:new{ text = sub_s, face = getFace(10), fgcolor = th.text_muted, max_width = left_w },
        }
        local orig_tb_paint = tog_btn.paintTo
        tog_btn.paintTo = function(self, bb, x, y)
            self._px = x
            self._py = y
            return orig_tb_paint(self, bb, x, y)
        end

        local row = HorizontalGroup:new{
            align = "center",
            LeftContainer:new{ dimen = Geom:new{ w = left_w, h = math.max(tog_h, info_vg:getSize().h) }, info_vg },
            HorizontalSpan:new{ width = Screen:scaleBySize(6) },
            tog_btn,
        }
        local card = wrapCard(row, w, h, th, is_selected)

        local function openTimerSettings()
            local ButtonDialog = require("ui/widget/buttondialog")
            local InputDialog  = require("ui/widget/inputdialog")
            local InfoMessage  = require("ui/widget/infomessage")
            local cur_p = loadTimerPrefs()
            local bd

            local function applyPrefsAndMaybeRestart(np)
                saveTimerPrefs(np)
                if _timer_active and isBookOpen() then
                    startTimerInternal()
                end
                if ctx.touch_menu and ctx.touch_menu.updateItems then
                    ctx.touch_menu:updateItems()
                end
            end

            local function promptCustomMinutes(title_s, cur_val, on_done)
                local idlg
                idlg = InputDialog:new{
                    title      = title_s,
                    input      = tostring(cur_val),
                    input_type = "number",
                    buttons    = {{
                        { text = _("Cancel"), callback = function() UIManager:close(idlg) end },
                        {
                            text     = _("Save"),
                            is_enter = true,
                            callback = function()
                                local n = math.floor(tonumber(idlg:getInputValue()) or 0)
                                UIManager:close(idlg)
                                if n < 1 or n > 600 then
                                    UIManager:show(InfoMessage:new{ text = _("Enter a value between 1 and 600 minutes."), timeout = 2 })
                                    return
                                end
                                on_done(n)
                            end,
                        },
                    }},
                }
                UIManager:show(idlg)
                idlg:onShowKeyboard()
            end

            local rows = {
                {
                    {
                        text = (cur_p.mode == "countdown" and "✓ " or "") .. _("Countdown"),
                        callback = function()
                            UIManager:close(bd)
                            cur_p.mode = "countdown"
                            applyPrefsAndMaybeRestart(cur_p)
                            openTimerSettings()
                        end,
                    },
                    {
                        text = (cur_p.mode == "countup" and "✓ " or "") .. _("Count Up"),
                        callback = function()
                            UIManager:close(bd)
                            cur_p.mode = "countup"
                            applyPrefsAndMaybeRestart(cur_p)
                            openTimerSettings()
                        end,
                    },
                },
            }

            if cur_p.mode == "countdown" then
                table.insert(rows, {
                    { text = "15 " .. _("min"), callback = function() UIManager:close(bd); cur_p.countdown_min = 15; applyPrefsAndMaybeRestart(cur_p) end },
                    { text = "30 " .. _("min"), callback = function() UIManager:close(bd); cur_p.countdown_min = 30; applyPrefsAndMaybeRestart(cur_p) end },
                    { text = "45 " .. _("min"), callback = function() UIManager:close(bd); cur_p.countdown_min = 45; applyPrefsAndMaybeRestart(cur_p) end },
                    { text = "60 " .. _("min"), callback = function() UIManager:close(bd); cur_p.countdown_min = 60; applyPrefsAndMaybeRestart(cur_p) end },
                })
                table.insert(rows, {
                    {
                        text = _("Enter Duration Manually (min)"),
                        callback = function()
                            UIManager:close(bd)
                            promptCustomMinutes(_("Countdown Duration (minutes)"), cur_p.countdown_min, function(n)
                                cur_p.countdown_min = n
                                applyPrefsAndMaybeRestart(cur_p)
                            end)
                        end,
                    },
                })
            else
                table.insert(rows, {
                    { text = _("Every 15 min"), callback = function() UIManager:close(bd); cur_p.countup_interval = 15; applyPrefsAndMaybeRestart(cur_p) end },
                    { text = _("Every 30 min"), callback = function() UIManager:close(bd); cur_p.countup_interval = 30; applyPrefsAndMaybeRestart(cur_p) end },
                })
                table.insert(rows, {
                    { text = _("Every Hour (60 min)"), callback = function() UIManager:close(bd); cur_p.countup_interval = 60; applyPrefsAndMaybeRestart(cur_p) end },
                    {
                        text = _("Enter Interval Manually (min)"),
                        callback = function()
                            UIManager:close(bd)
                            promptCustomMinutes(_("Alert Interval (minutes)"), cur_p.countup_interval, function(n)
                                cur_p.countup_interval = n
                                applyPrefsAndMaybeRestart(cur_p)
                            end)
                        end,
                    },
                })
            end

            table.insert(rows, {
                {
                    text = _timer_active and _("Turn Timer Off") or _("Turn Timer On"),
                    callback = function()
                        UIManager:close(bd)
                        if _timer_active then
                            stopTimerInternal()
                        elseif not startTimerInternal() then
                            UIManager:show(InfoMessage:new{ text = _("Timer only runs while reading a book."), timeout = 2.5 })
                        end
                        if ctx.touch_menu and ctx.touch_menu.updateItems then
                            ctx.touch_menu:updateItems()
                        end
                    end,
                },
                { text = _("Close"), callback = function() UIManager:close(bd) end },
            })

            bd = ButtonDialog:new{
                modal   = false,
                title   = _("Reading Timer Settings"),
                buttons = rows,
            }
            UIManager:show(bd)
        end

        local on_tap = function(ges)
            -- Check if user tapped the ON/OFF pill on the right of the timer widget
            if ges and ges.pos and tog_btn._px and tog_btn._py then
                local px, py = ges.pos.x, ges.pos.y
                local pad_hit = Screen:scaleBySize(8)
                if px >= (tog_btn._px - pad_hit) and px <= (tog_btn._px + tog_w + pad_hit)
                        and py >= (tog_btn._py - pad_hit) and py <= (tog_btn._py + tog_h + pad_hit) then
                    if _timer_active then
                        stopTimerInternal()
                    elseif not startTimerInternal() then
                        local InfoMessage = require("ui/widget/infomessage")
                        UIManager:show(InfoMessage:new{ text = _("Timer only runs while reading a book."), timeout = 2.5 })
                    end
                    if ctx.touch_menu and ctx.touch_menu.updateItems then
                        ctx.touch_menu:updateItems()
                    end
                    return
                end
            end
            openTimerSettings()
        end

        return card, on_tap, nil
    end

    -- 7. LAST HIGHLIGHT / BOOKMARK CARD (Opens Bookmarks/Notes when a book is open)
    if widget_id == "__wdg_last_highlight" then
        local hl = getLastHighlight()
        local body_w = inner_w
        local body_h = math.max(Screen:scaleBySize(24), inner_h - Screen:scaleBySize(22))
        local quote_s = hl and ('"' .. hl.text .. '"') or _("No highlights yet")
        local meta_s  = (hl and hl.page) and (_("Last Highlight") .. " · p." .. tostring(hl.page)) or _("Last Highlight")
        local vg = VerticalGroup:new{
            align = "left",
            TextWidget:new{ text = meta_s, face = getFace(11), fgcolor = th.text_muted, max_width = body_w },
            VerticalSpan:new{ width = Screen:scaleBySize(4) },
            TextBoxWidget:new{
                text    = quote_s,
                face    = getFace(12),
                fgcolor = th.text_color,
                width   = body_w,
                height  = body_h,
            },
        }
        local on_tap = function()
            if isBookOpen() then
                if ctx.touch_menu and ctx.touch_menu.onCloseAllMenus then
                    pcall(ctx.touch_menu.onCloseAllMenus, ctx.touch_menu)
                elseif ctx.touch_menu then
                    pcall(UIManager.close, UIManager, ctx.touch_menu.show_parent or ctx.touch_menu)
                end
                UIManager:scheduleIn(0.05, function()
                    pcall(function()
                        local Event = require("ui/event")
                        UIManager:broadcastEvent(Event:new("ShowBookmark"))
                    end)
                end)
            else
                local InfoMessage = require("ui/widget/infomessage")
                local msg_txt = hl
                    and (meta_s .. "\n\n" .. '"' .. hl.text .. '"')
                    or  _("No highlights yet")
                UIManager:show(InfoMessage:new{ text = msg_txt })
            end
        end
        return wrapCard(vg, w, h, th, is_selected), on_tap, nil
    end

    -- 8. WEEKLY READING CHART (Last 7 days crisp vertical bar chart)
    if widget_id == "__wdg_weekly_chart" then
        local days = getWeeklyMinutes()
        local max_m = 1
        local total_m = 0
        for _i, d in ipairs(days) do
            total_m = total_m + d.minutes
            if d.minutes > max_m then max_m = d.minutes end
        end
        local hdr_tw = TextWidget:new{
            text      = _("Last 7 Days") .. " · " .. tostring(total_m) .. " " .. _("min"),
            face      = getFace(11),
            fgcolor   = th.text_muted,
            max_width = inner_w,
        }
        local chart_h = math.max(Screen:scaleBySize(24), inner_h - hdr_tw:getSize().h - Screen:scaleBySize(6))
        local chart_w = inner_w
        local bar_accent = th.accent_color or Blitbuffer.COLOR_BLACK
        local chart_widget = {
            dimen = Geom:new{ w = chart_w, h = chart_h },
        }
        function chart_widget:getSize() return self.dimen end
        function chart_widget:handleEvent() return false end
        function chart_widget:paintTo(bb, x, y)
            self.dimen.x = x
            self.dimen.y = y
            local n = #days
            local gap = Screen:scaleBySize(4)
            local bw = math.max(Screen:scaleBySize(6), math.floor((chart_w - gap * (n - 1)) / n))
            local total_w = bw * n + gap * (n - 1)
            local start_x = x + math.floor((chart_w - total_w) / 2)
            local base_y = y + chart_h - 1
            bb:paintRect(start_x, base_y, total_w, 1, Blitbuffer.COLOR_LIGHT_GRAY)
            for idx, d in ipairs(days) do
                local bx = start_x + (idx - 1) * (bw + gap)
                local frac = d.minutes / max_m
                local bh = (d.minutes > 0) and math.max(Screen:scaleBySize(4), math.floor((chart_h - 3) * frac + 0.5)) or Screen:scaleBySize(2)
                local by = base_y - bh
                local col = (d.minutes > 0) and (idx == n and bar_accent or Blitbuffer.COLOR_DARK_GRAY) or Blitbuffer.COLOR_LIGHT_GRAY
                bb:paintRoundedRect(bx, by, bw, bh, col, math.min(3, math.floor(bw / 3)))
            end
        end
        local vg = VerticalGroup:new{
            align = "center",
            hdr_tw,
            VerticalSpan:new{ width = Screen:scaleBySize(4) },
            chart_widget,
        }
        local on_tap = function()
            pcall(function()
                local Event = require("ui/event")
                UIManager:broadcastEvent(Event:new("ShowCalendarView"))
            end)
        end
        return wrapCard(vg, w, h, th, is_selected), on_tap, nil
    end

    return nil, nil, nil
end

return M
