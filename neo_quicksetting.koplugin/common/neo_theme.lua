local Blitbuffer = require("ffi/blitbuffer")
local Device     = require("device")
local Font       = require("ui/font")
local Size       = require("ui/size")
local Screen     = Device.screen

local M = {}

local PACK_LIST = {
    { id = "auto",             name = "Auto (Sync with KOStyle)", color = false },
    { id = "default",          name = "Neo Default",              color = false },
    -- 5 Distinct Monochrome packs
    { id = "lucide_clean",     name = "Lucide Clean (B&W)",       color = false },
    { id = "tabler_line",      name = "Tabler Modern (B&W)",      color = false },
    { id = "phosphor_fill",    name = "Phosphor Bold (B&W)",      color = false },
    { id = "material_rounded", name = "Material Rounded (B&W)",   color = false },
    { id = "oneui_line",       name = "One UI Line (B&W)",        color = false },
    -- 3 Distinct Colorful packs
    { id = "solar_color",      name = "Solar Color",              color = true  },
    { id = "color_badges",     name = "Color App Badges",         color = true  },
    { id = "fluent_color",     name = "Fluent Color",             color = true  },
}

-- Map KOStyle's packs to our 8 distinct Neo packs when in "auto" sync mode
local KOSTYLE_TO_NEO_PACK = {
    stock            = "default",
    oneui            = "oneui_line",
    material_rounded = "material_rounded",
    material_sharp   = "lucide_clean",
    material_twotone = "tabler_line",
    solid_glyph      = "phosphor_fill",
    circle_frame     = "material_rounded",
    squircle_frame   = "oneui_line",
    sketch           = "lucide_clean",
    material_color   = "fluent_color",
    color_badges     = "color_badges",
    duotone_color    = "solar_color",
    pastel_color     = "solar_color",
    neon_color       = "color_badges",
    vintage_color    = "fluent_color",
}

-- Map built-in / legacy icon names to semantic pack icon filenames
local SEMANTIC_MAP = {
    ["neo"]                          = "neo",
    ["neo/neo_new"]                  = "neo",
    ["quick_wifi_new"]               = "wifi",
    ["quick_nightmode_new"]          = "night",
    ["quick_rotate_new"]             = "rotate",
    ["quick_sleep_new"]              = "sleep",
    ["quick_restart_new"]            = "restart",
    ["quick_restart"]                = "restart",
    ["quick_exit_new"]               = "exit",
    ["quick_exit"]                   = "exit",
    ["quick_search_new"]             = "search",
    ["fluent--screenshot-28-filled"] = "screenshot",
    ["mdi--book-sync"]               = "kosync",
    ["mdi--cellphone-wireless"]      = "filebrowserplus",
    ["network_intelligence_new"]     = "ssh",
    ["LineiconsBluetoothLogo"]       = "bluetooth",
    ["quick_streak_new"]             = "streak",
    ["quick_opds_new"]               = "opds",
    ["quick_stats_progress_new"]     = "stats_progress",
    ["quick_stats_calendar_new"]     = "stats_calendar",
    ["quick_battery_new"]            = "battery_stats",
    ["pepicons-pop--cellphone-loop"] = "localsend",
    ["quick_cloud_new"]              = "bookfusion",
    ["quick_lockdown"]               = "focus",
    ["quick_incognito"]              = "incognito",
    ["quicksettings_new"]            = "settings",
    ["hugeicons--ai"]                = "settings",
    ["mdi--book-check"]              = "read_goal_pages",
    ["mdi--book-clock"]              = "read_goal_time",
    ["Star"]                         = "favorite",
    ["button"]                       = "button",
    ["power"]                        = "power",
}

local _pack_file_cache = {}
local _zip_dir_cache = {}
local _theme_cache = nil
local _theme_cache_key = nil
local _tab_guard_root = nil
local _tab_guard_pack_fn = nil
local _tab_guard_wrapper = nil

local function ensureDir(path)
    local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
    if not ok_lfs or not lfs then return false end
    if lfs.attributes(path, "mode") == "directory" then return true end
    local cur = ""
    local prefix = path:match("^([A-Za-z]:)") or (path:sub(1, 1) == "/" and "/" or "")
    local rest = path:sub(#prefix + 1)
    cur = prefix
    for part in rest:gmatch("[^/\\]+") do
        cur = (cur == "" or cur == "/") and (cur .. part) or (cur .. "/" .. part)
        if lfs.attributes(cur, "mode") ~= "directory" then
            lfs.mkdir(cur)
        end
    end
    return lfs.attributes(path, "mode") == "directory"
end

function M.getZipCacheBaseDir()
    local ok_ds, DataStorage = pcall(require, "datastorage")
    if ok_ds and DataStorage and DataStorage.getDataDir then
        return DataStorage:getDataDir() .. "/cache/neo_quicksetting"
    end
    return nil
end

-- Extract a .zip icon pack into KOReader's cache dir once (0ms on subsequent runs via .zip_stamp)
function M.extractZipToCache(zip_path, cache_subdir)
    if not zip_path or not cache_subdir then return nil end
    local cache_key = zip_path .. "|" .. cache_subdir
    if _zip_dir_cache[cache_key] ~= nil then
        return _zip_dir_cache[cache_key] or nil
    end

    local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
    if not ok_lfs or not lfs then
        _zip_dir_cache[cache_key] = false
        return nil
    end
    local attr = lfs.attributes(zip_path)
    if not attr or attr.mode ~= "file" then
        _zip_dir_cache[cache_key] = false
        return nil
    end

    local base_dir = M.getZipCacheBaseDir()
    if not base_dir then
        _zip_dir_cache[cache_key] = false
        return nil
    end

    local dest_dir = base_dir .. "/" .. cache_subdir
    local stamp_path = dest_dir .. "/.zip_stamp"
    local expected_stamp = tostring(attr.size or 0) .. ":" .. tostring(attr.modification or 0)

    local sf = io.open(stamp_path, "r")
    if sf then
        local existing = sf:read("*a")
        sf:close()
        if existing == expected_stamp and lfs.attributes(dest_dir, "mode") == "directory" then
            _zip_dir_cache[cache_key] = dest_dir
            return dest_dir
        end
    end

    if not ensureDir(dest_dir) then
        _zip_dir_cache[cache_key] = false
        return nil
    end

    local extracted_any = false
    local ok_arch, Archive = pcall(require, "ffi/archiver")
    if ok_arch and Archive and Archive.Reader then
        local ok_run = pcall(function()
            local reader = Archive.Reader:new()
            if not reader:open(zip_path) then return end
            for entry in reader:iterate() do
                if entry.mode == "file" and type(entry.path) == "string" then
                    local rel = entry.path:gsub("\\", "/"):gsub("^/+", "")
                    if rel ~= "" and not rel:find("%.%.", 1, true)
                            and not rel:match("^__MACOSX/")
                            and (rel:match("%.svg$") or rel:match("%.png$")) then
                        local out_path = dest_dir .. "/" .. rel
                        local parent = out_path:match("^(.+)/[^/]+$")
                        if parent then ensureDir(parent) end
                        local data = reader:extractToMemory(entry.path)
                        if data then
                            local wf = io.open(out_path, "wb")
                            if wf then
                                wf:write(data)
                                wf:close()
                                extracted_any = true
                            end
                        end
                    end
                end
            end
            reader:close()
        end)
        if not ok_run then extracted_any = false end
    end

    if not extracted_any then
        -- Fallback to system unzip if available
        local q_zip = zip_path:gsub('"', '\\"')
        local q_dst = dest_dir:gsub('"', '\\"')
        local ok_cmd = os.execute('unzip -o -q "' .. q_zip .. '" -d "' .. q_dst .. '" >/dev/null 2>&1')
        if ok_cmd == 0 or ok_cmd == true then
            extracted_any = true
        end
    end

    if extracted_any then
        local wf = io.open(stamp_path, "w")
        if wf then
            wf:write(expected_stamp)
            wf:close()
        end
        _zip_dir_cache[cache_key] = dest_dir
        return dest_dir
    end

    _zip_dir_cache[cache_key] = false
    return nil
end

function M.listPacks()
    return PACK_LIST
end

function M.clearCache()
    _pack_file_cache = {}
    _zip_dir_cache = {}
    _theme_cache = nil
    _theme_cache_key = nil
end

function M.getKOStyleAPI()
    local api = rawget(_G, "KOSTYLE_THEME_API")
    if type(api) == "table" and type(api.isEnabled) == "function" then
        local ok, enabled = pcall(api.isEnabled)
        if ok and enabled then
            return api
        end
    end
    return nil
end

function M.get()
    local api = M.getKOStyleAPI()
    if api and type(api.getTheme) == "function" then
        local ok, t = pcall(api.getTheme)
        if ok and type(t) == "table" then
            local is_color = false
            if type(api.isColorActive) == "function" then
                local ok_c, c = pcall(api.isColorActive)
                is_color = (ok_c and c == true)
            end
            local w_bg = t.window_bg or t.bg or Blitbuffer.COLOR_WHITE
            local acc_c = t.accent_color or t.accent or t.tab_active_indicator or Blitbuffer.COLOR_BLACK
            local key = tostring(t.id or t.name or "") .. ":" .. tostring(is_color)
                .. ":" .. tostring(w_bg) .. ":" .. tostring(acc_c)
            if _theme_cache and _theme_cache_key == key then
                return _theme_cache
            end
            _theme_cache_key = key
            _theme_cache = {
                kostyle_active = true,
                is_color       = is_color,
                window_bg      = w_bg,
                card_bg        = t.card_bg or t.bar_bg or t.footer_btn_bg or Blitbuffer.COLOR_GRAY_E,
                accent_color   = acc_c,
                accent_text    = t.accent_text or Blitbuffer.COLOR_WHITE,
                border_color   = t.border_color or Blitbuffer.COLOR_DARK_GRAY,
                subtle_border  = t.divider_color or t.footer_btn_border or Blitbuffer.COLOR_LIGHT_GRAY,
                text_color     = t.text_color or Blitbuffer.COLOR_BLACK,
                text_muted     = t.text_disabled or Blitbuffer.COLOR_DARK_GRAY,
                dim_bg         = t.tab_active_bg or Blitbuffer.COLOR_LIGHT_GRAY,
                window_radius  = t.window_radius or Size.radius.window,
                btn_radius     = t.footer_btn_radius or Screen:scaleBySize(10),
                border_size    = t.window_border_size or t.window_border or Screen:scaleBySize(2),
            }
            return _theme_cache
        end
    end

    if _theme_cache and _theme_cache_key == "default" then
        return _theme_cache
    end
    _theme_cache_key = "default"
    _theme_cache = {
        kostyle_active = false,
        is_color       = false,
        window_bg      = Blitbuffer.COLOR_WHITE,
        card_bg        = Blitbuffer.COLOR_GRAY_E,
        accent_color   = Blitbuffer.COLOR_BLACK,
        accent_text    = Blitbuffer.COLOR_WHITE,
        border_color   = Blitbuffer.COLOR_DARK_GRAY,
        subtle_border  = Blitbuffer.COLOR_LIGHT_GRAY,
        text_color     = Blitbuffer.COLOR_BLACK,
        text_muted     = Blitbuffer.COLOR_DARK_GRAY,
        dim_bg         = Blitbuffer.COLOR_LIGHT_GRAY,
        window_radius  = Size.radius.window,
        btn_radius     = Screen:scaleBySize(10),
        border_size    = Screen:scaleBySize(2),
    }
    return _theme_cache
end

function M.getFace(size, fallback_font_name)
    local sz = math.max(8, math.floor(size or 18))
    local api = M.getKOStyleAPI()
    if api and type(api.getMenuFace) == "function" then
        local ok, f = pcall(api.getMenuFace, sz)
        if ok and f then return f end
    end
    return Font:getFace(fallback_font_name or "cfont", sz)
end

function M.getEffectivePackId(configured_pack_id)
    local pack_id = configured_pack_id or "auto"
    if pack_id == "auto" then
        local api = M.getKOStyleAPI()
        if api and type(api.getIconPack) == "function" then
            local ok, info = pcall(api.getIconPack)
            if ok and type(info) == "table" and info.id then
                return KOSTYLE_TO_NEO_PACK[info.id] or (info.is_color and "material_color" or "material_rounded")
            end
        end
        return "default"
    end
    return pack_id
end

function M.isColorPack(configured_pack_id)
    local eff = M.getEffectivePackId(configured_pack_id)
    for _i, p in ipairs(PACK_LIST) do
        if p.id == eff then
            return p.color == true
        end
    end
    return false
end

function M.getSemanticName(icon_name)
    if type(icon_name) ~= "string" then return nil end
    return SEMANTIC_MAP[icon_name] or icon_name
end

-- Remove all files inside a directory and remove the directory itself
local function removeDirRecursive(dir_path, lfs)
    if lfs.attributes(dir_path, "mode") ~= "directory" then return end
    for entry in lfs.dir(dir_path) do
        if entry ~= "." and entry ~= ".." then
            local p = dir_path .. "/" .. entry
            local m = lfs.attributes(p, "mode")
            if m == "directory" then
                removeDirRecursive(p, lfs)
            elseif m == "file" then
                os.remove(p)
            end
        end
    end
    lfs.rmdir(dir_path)
end

-- Extract ONLY the active pack from single icons/packs.zip into active_<pack_id>/.
-- Unique folder per pack prevents KOReader image-path caching from showing stale icons,
-- while all previous active_* folders are automatically deleted on every pack switch!
function M.extractActivePackFromBundle(bundle_zip, pack_id)
    if not bundle_zip or not pack_id then return nil end
    local cache_key = "bundle:" .. bundle_zip .. "|" .. pack_id
    if _zip_dir_cache[cache_key] ~= nil then
        return _zip_dir_cache[cache_key] or nil
    end

    local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
    if not ok_lfs or not lfs then
        _zip_dir_cache[cache_key] = false
        return nil
    end
    local attr = lfs.attributes(bundle_zip)
    if not attr or attr.mode ~= "file" then
        _zip_dir_cache[cache_key] = false
        return nil
    end

    local base_dir = M.getZipCacheBaseDir()
    if not base_dir then
        _zip_dir_cache[cache_key] = false
        return nil
    end
    ensureDir(base_dir)

    local folder_name = "active_" .. pack_id
    local dest_dir = base_dir .. "/" .. folder_name
    local stamp_path = dest_dir .. "/.active_stamp"
    local expected_stamp = pack_id .. ":" .. tostring(attr.size or 0) .. ":" .. tostring(attr.modification or 0)

    local sf = io.open(stamp_path, "r")
    if sf then
        local existing = sf:read("*a")
        sf:close()
        if existing == expected_stamp and lfs.attributes(dest_dir, "mode") == "directory" then
            _zip_dir_cache[cache_key] = dest_dir
            return dest_dir
        end
    end

    -- Auto-clean any previous active_* pack cache folders so only the active pack lives on disk
    pcall(function()
        for entry in lfs.dir(base_dir) do
            if entry ~= "." and entry ~= ".." and entry ~= folder_name
                    and (entry == "active_pack" or entry:sub(1, 7) == "active_") then
                removeDirRecursive(base_dir .. "/" .. entry, lfs)
            end
        end
    end)

    if not ensureDir(dest_dir) then
        _zip_dir_cache[cache_key] = false
        return nil
    end

    local prefix = pack_id .. "/"
    local extracted_any = false
    local ok_arch, Archive = pcall(require, "ffi/archiver")
    if ok_arch and Archive and Archive.Reader then
        local ok_run = pcall(function()
            local reader = Archive.Reader:new()
            if not reader:open(bundle_zip) then return end
            -- Collect matching entries first (calling extractToMemory inside iterate() seeks and breaks iteration)
            local to_extract = {}
            for entry in reader:iterate() do
                if entry.mode == "file" and type(entry.path) == "string" then
                    local rel = entry.path:gsub("\\", "/"):gsub("^/+", "")
                    if rel:sub(1, #prefix) == prefix then
                        local leaf = rel:sub(#prefix + 1)
                        if leaf ~= "" and not leaf:find("/", 1, true)
                                and (leaf:match("%.svg$") or leaf:match("%.png$")) then
                            table.insert(to_extract, { index = entry.index, path = entry.path, leaf = leaf })
                        end
                    end
                end
            end
            for _i, item in ipairs(to_extract) do
                local data = reader:extractToMemory(item.index)
                if data and #data > 0 then
                    local wf = io.open(dest_dir .. "/" .. item.leaf, "wb")
                    if wf then
                        wf:write(data)
                        wf:close()
                        extracted_any = true
                    end
                end
            end
            reader:close()
        end)
        if not ok_run then extracted_any = false end
    end

    if not extracted_any then
        -- Fallback to system unzip if libarchive extraction failed
        local q_zip = bundle_zip:gsub('"', '\\"')
        local q_dst = dest_dir:gsub('"', '\\"')
        local ok_cmd = os.execute('unzip -o -j -q "' .. q_zip .. '" "' .. pack_id .. '/*" -d "' .. q_dst .. '" >/dev/null 2>&1')
        if ok_cmd == 0 or ok_cmd == true then
            extracted_any = true
        end
    end

    if extracted_any then
        local wf = io.open(stamp_path, "w")
        if wf then
            wf:write(expected_stamp)
            wf:close()
        end
        _zip_dir_cache[cache_key] = dest_dir
        return dest_dir
    end

    _zip_dir_cache[cache_key] = false
    return nil
end

function M.resolvePackIcon(plugin_root, icon_name, configured_pack_id)
    if not plugin_root or not icon_name then return nil end
    local eff_pack = M.getEffectivePackId(configured_pack_id)
    if eff_pack == "default" then
        return nil
    end

    -- Migrate removed legacy pack IDs gracefully
    if eff_pack == "material_sharp" then eff_pack = "lucide_clean"
    elseif eff_pack == "duotone_color" then eff_pack = "solar_color"
    elseif eff_pack == "material_color" then eff_pack = "fluent_color" end

    local semantic = SEMANTIC_MAP[icon_name] or icon_name
    local cache_key = eff_pack .. ":" .. semantic
    local cached = _pack_file_cache[cache_key]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end

    local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
    if not ok_lfs or not lfs then
        _pack_file_cache[cache_key] = false
        return nil
    end

    -- Primary: single unified bundle archive icons/packs.zip (auto-cleaning active_pack cache)
    local bundle_zip = plugin_root .. "/icons/packs.zip"
    if lfs.attributes(bundle_zip, "mode") == "file" then
        local cached_dir = M.extractActivePackFromBundle(bundle_zip, eff_pack)
        if cached_dir then
            local b_svg = cached_dir .. "/" .. semantic .. ".svg"
            if lfs.attributes(b_svg, "mode") == "file" then
                _pack_file_cache[cache_key] = b_svg
                return b_svg
            end
            local b_png = cached_dir .. "/" .. semantic .. ".png"
            if lfs.attributes(b_png, "mode") == "file" then
                _pack_file_cache[cache_key] = b_png
                return b_png
            end
        end
    end

    -- Fallback: legacy per-pack folder or individual zip
    local svg_path = plugin_root .. "/icons/packs/" .. eff_pack .. "/" .. semantic .. ".svg"
    if lfs.attributes(svg_path, "mode") == "file" then
        _pack_file_cache[cache_key] = svg_path
        return svg_path
    end

    local zip_path = plugin_root .. "/icons/packs/" .. eff_pack .. ".zip"
    if lfs.attributes(zip_path, "mode") == "file" then
        local cached_dir = M.extractZipToCache(zip_path, "packs/" .. eff_pack)
        if cached_dir then
            local z_svg = cached_dir .. "/" .. semantic .. ".svg"
            if lfs.attributes(z_svg, "mode") == "file" then
                _pack_file_cache[cache_key] = z_svg
                return z_svg
            end
        end
    end

    _pack_file_cache[cache_key] = false
    return nil
end

local function getDesiredTabIconPath(plugin_root, configured_pack_id)
    if not plugin_root then return nil end
    local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
    local has_lfs = ok_lfs and lfs
    local is_color = M.isColorPack(configured_pack_id)
    local color_path = plugin_root .. "/icons/neo_color.svg"
    local bw_path = plugin_root .. "/icons/neo.svg"
    if is_color and has_lfs and lfs.attributes(color_path, "mode") == "file" then
        return color_path
    elseif has_lfs and lfs.attributes(bw_path, "mode") == "file" then
        return bw_path
    end
    return nil
end

-- Wrap IconWidget.init on the outermost layer so other plugins (e.g. KOStyle)
-- can never overwrite the "neo" tab icon with a generic 4-dot grid on reboot.
function M.ensureTabIconGuard()
    if not _tab_guard_root then return end
    pcall(function()
        local IconWidget = require("ui/widget/iconwidget")
        if _tab_guard_wrapper and rawget(IconWidget, "init") == _tab_guard_wrapper then
            return
        end
        local prev_init = IconWidget.init
        if type(prev_init) ~= "function" then return end
        _tab_guard_wrapper = function(self, ...)
            if self and self.icon == "neo" and not self.image then
                local pack_id = _tab_guard_pack_fn and _tab_guard_pack_fn() or nil
                local desired = getDesiredTabIconPath(_tab_guard_root, pack_id)
                if desired then
                    self.file = desired
                end
            end
            return prev_init(self, ...)
        end
        IconWidget.init = _tab_guard_wrapper
    end)
end

function M.installTabIconGuard(plugin_root, get_pack_id_fn)
    _tab_guard_root = plugin_root
    _tab_guard_pack_fn = get_pack_id_fn
    M.ensureTabIconGuard()
end

-- Always bind the "neo" tab icon strictly from this plugin's own icons/:
-- neo_color.svg for color packs, or original neo.svg otherwise.
function M.syncTabIcon(plugin_root, configured_pack_id, active_tm)
    if not plugin_root then return nil end
    _tab_guard_root = plugin_root
    M.ensureTabIconGuard()
    local chosen = getDesiredTabIconPath(plugin_root, configured_pack_id)
    if not chosen then return nil end

    pcall(function()
        local iw = require("ui/widget/iconwidget")
        local iw_init = rawget(iw, "init")
        if type(iw_init) ~= "function" then return end
        for i = 1, 64 do
            local uname, uval = debug.getupvalue(iw_init, i)
            if uname == nil then break end
            if uname == "ICONS_PATH" and type(uval) == "table" then
                uval["neo"] = chosen
                break
            end
        end
    end)

    -- Refresh any open TouchMenu tab bar widgets immediately so the icon changes live
    pcall(function()
        local UIManager = require("ui/uimanager")
        local seen = {}
        local function refreshBar(win)
            if not win or seen[win] then return end
            seen[win] = true
            local bar = win.bar
            if not (bar and type(bar.icon_widgets) == "table") then return end
            local changed = false
            for idx, ib in ipairs(bar.icon_widgets) do
                local bar_icon = bar.icons and bar.icons[idx]
                if ib and (ib.icon == "neo" or bar_icon == "neo") and ib.image then
                    if ib.image.file ~= chosen then
                        if type(ib.image.free) == "function" then
                            pcall(ib.image.free, ib.image)
                        end
                        ib.image.file = chosen
                        ib.image.image = nil
                        ib.image._bb = nil
                        changed = true
                    end
                end
            end
            if changed then
                UIManager:setDirty(win.show_parent or win, "ui", bar.dimen or win.dimen)
            end
        end

        if active_tm then refreshBar(active_tm) end
        local stack = UIManager._window_stack
        if type(stack) == "table" then
            for i = #stack, 1, -1 do
                local w = stack[i] and stack[i].widget
                if w then
                    refreshBar(w)
                    if w.menu then refreshBar(w.menu) end
                end
            end
        end
    end)

    return chosen
end

return M
