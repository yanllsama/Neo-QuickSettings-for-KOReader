local M = {}

function M.deepcopy(value)
    if type(value) ~= "table" then
        return value
    end
    local result = {}
    for k, v in pairs(value) do
        result[M.deepcopy(k)] = M.deepcopy(v)
    end
    return result
end

function M.resolveLocalIcon(icons_dir, name)
    if not icons_dir or not name then return nil end
    local lfs = require("libs/libkoreader-lfs")
    for _i, ext in ipairs({ ".svg", ".png" }) do
        local p = icons_dir .. name .. ext
        if lfs.attributes(p, "mode") == "file" then return p end
    end
    -- Support zipped subfolders like Dark_icons.zip or packs/oneui_line.zip
    local top_dir, sub_name = name:match("^([^/]+)/(.+)$")
    if top_dir and sub_name then
        local ok_nt, NeoTheme = pcall(require, "common/neo_theme")
        if ok_nt and NeoTheme and NeoTheme.extractZipToCache then
            local zip_p = icons_dir .. top_dir .. ".zip"
            if lfs.attributes(zip_p, "mode") == "file" then
                local cdir = NeoTheme.extractZipToCache(zip_p, "dirs/" .. top_dir)
                if cdir then
                    for _i, ext in ipairs({ ".svg", ".png" }) do
                        local cp = cdir .. "/" .. sub_name .. ext
                        if lfs.attributes(cp, "mode") == "file" then return cp end
                    end
                end
            else
                -- Nested zip: e.g. packs/<pack_id>/<icon>
                local sub_dir, leaf = sub_name:match("^([^/]+)/(.+)$")
                if sub_dir and leaf then
                    local nested_zip = icons_dir .. top_dir .. "/" .. sub_dir .. ".zip"
                    if lfs.attributes(nested_zip, "mode") == "file" then
                        local cdir = NeoTheme.extractZipToCache(nested_zip, top_dir .. "/" .. sub_dir)
                        if cdir then
                            for _i, ext in ipairs({ ".svg", ".png" }) do
                                local cp = cdir .. "/" .. leaf .. ext
                                if lfs.attributes(cp, "mode") == "file" then return cp end
                            end
                        end
                    end
                end
            end
        end
    end
    return nil
end

function M.getUserIconsDir()
    local ok, DataStorage = pcall(require, "datastorage")
    if not ok or not DataStorage then return nil end
    return DataStorage:getDataDir() .. "/icons/"
end

local _custom_icons_enabled
function M.isCustomIconsEnabled()
    if _custom_icons_enabled ~= nil then return _custom_icons_enabled end
    _custom_icons_enabled = false
    pcall(function()
        if G_reader_settings and G_reader_settings:isTrue("neo_qs_custom_icons_enabled") then
            _custom_icons_enabled = true
        end
    end)
    return _custom_icons_enabled
end

function M.resolveIcon(plugin_icons_dir, name)
    if not name then return nil end
    if plugin_icons_dir then
        local p = M.resolveLocalIcon(plugin_icons_dir, name)
        if p then return p end
        p = M.resolveLocalIcon(plugin_icons_dir .. "default_ico/", name)
        if p then return p end
    end
    local ok, lfs = pcall(require, "libs/libkoreader-lfs")
    if ok and lfs then
        local builtin_dir = lfs.currentdir() .. "/resources/icons/mdlight/"
        local p = M.resolveLocalIcon(builtin_dir, name)
        if p then return p end
    end
    return nil
end

function M.registerPluginIcons(icons_dir, icons, copy_to_user_dir, prefer_plugin)
    if not icons_dir or type(icons) ~= "table" then return end
    pcall(function()
        local lfs = require("libs/libkoreader-lfs")
        local user_icons_dir = (not prefer_plugin) and M.isCustomIconsEnabled() and M.getUserIconsDir() or nil

        if copy_to_user_dir then
            pcall(function()
                local DataStorage = require("datastorage")
                local ffiutil = require("ffi/util")
                local dest_icons_dir = DataStorage:getDataDir() .. "/icons"
                if lfs.attributes(dest_icons_dir, "mode") ~= "directory" then
                    lfs.mkdir(dest_icons_dir)
                end
                for name, filename in pairs(icons) do
                    local ext = filename:match("%.[^%.]+$") or ".svg"
                    local dst = dest_icons_dir .. "/" .. name .. ext
                    if lfs.attributes(dst, "mode") ~= "file" then
                        local src = icons_dir .. filename
                        if lfs.attributes(src, "mode") == "file" then
                            ffiutil.copyFile(src, dst)
                        end
                    end
                end
            end)
        end

        local iw = require("ui/widget/iconwidget")
        local iw_init = rawget(iw, "init")
        if type(iw_init) ~= "function" then return end
        local icons_path, icons_dirs
        for i = 1, 64 do
            local uname, uval = debug.getupvalue(iw_init, i)
            if uname == nil then break end
            if uname == "ICONS_PATH" and type(uval) == "table" then
                icons_path = uval
            elseif uname == "ICONS_DIRS" and type(uval) == "table" then
                icons_dirs = uval
            end
            if icons_path and icons_dirs then break end
        end
        if icons_dirs and copy_to_user_dir then
            pcall(function()
                local DataStorage = require("datastorage")
                local user_dir = DataStorage:getDataDir() .. "/icons"
                local found = false
                for _i, d in ipairs(icons_dirs) do
                    if d == user_dir then found = true; break end
                end
                if not found then table.insert(icons_dirs, 1, user_dir) end
            end)
        end
        if not icons_path then return end
        for name, filename in pairs(icons) do
            if prefer_plugin or not icons_path[name] then
                local user_p = user_icons_dir and M.resolveLocalIcon(user_icons_dir, name) or nil
                if user_p then
                    icons_path[name] = user_p
                else
                    local p = icons_dir .. filename
                    if lfs.attributes(p, "mode") == "file" then
                        icons_path[name] = p
                    end
                end
            end
        end
    end)
end

local _picker_list_cache = {}

function M.clearIconPickerCache()
    _picker_list_cache = {}
end

function M.getDeletedIcons()
    if not G_reader_settings then return {} end
    local tbl = G_reader_settings:readSetting("neo_qs_deleted_icons")
    return (type(tbl) == "table") and tbl or {}
end

function M.markIconDeleted(icon_name)
    if not icon_name or icon_name == "" or not G_reader_settings then return end
    local tbl = M.getDeletedIcons()
    tbl[icon_name] = true
    G_reader_settings:saveSetting("neo_qs_deleted_icons", tbl)
    M.clearIconPickerCache()
end

function M.markFolderDeleted(rel_dir)
    if not rel_dir or rel_dir == "" or not G_reader_settings then return end
    local clean = rel_dir:gsub("^/+", ""):gsub("/+$", "")
    local tbl = M.getDeletedIcons()
    tbl["__dir__:" .. clean] = true
    G_reader_settings:saveSetting("neo_qs_deleted_icons", tbl)
    M.clearIconPickerCache()
end

function M.hasDeletedIcons()
    local tbl = M.getDeletedIcons()
    return next(tbl) ~= nil
end

function M.restoreAllDeletedIcons()
    if not G_reader_settings then return end
    G_reader_settings:saveSetting("neo_qs_deleted_icons", {})
    M.clearIconPickerCache()
end

local function isIconOrParentDeleted(deleted_map, rel_name)
    if not deleted_map or not rel_name then return false end
    if deleted_map[rel_name] then return true end
    local path = rel_name
    while true do
        local parent = path:match("^(.+)/[^/]+$")
        if not parent then break end
        if deleted_map["__dir__:" .. parent] then return true end
        path = parent
    end
    return false
end

function M.getIconPickerList(plugin_root, excluded)
    local cache_key = tostring(plugin_root or "") .. ":" .. tostring(excluded ~= nil)
    if not excluded and _picker_list_cache[cache_key] then
        return _picker_list_cache[cache_key]
    end
    local ok, lfs = pcall(require, "libs/libkoreader-lfs")
    if not ok or not lfs then return {} end
    local deleted_map = M.getDeletedIcons()
    local seen = {}
    local all  = {}
    local function addDir(dir, filter)
        if not dir then return end
        dir = dir:match("^(.*[^/])/*$") or dir
        if lfs.attributes(dir, "mode") ~= "directory" then return end

        local ok_nt, NeoTheme = pcall(require, "common/neo_theme")
        local extract_zip = (ok_nt and NeoTheme and NeoTheme.extractZipToCache) or nil

        local function traverse(current_dir, rel_path)
            local entries = {}
            local subdirs = {}
            for f in lfs.dir(current_dir) do
                if f ~= "." and f ~= ".." and not f:match("^%._") and f ~= ".DS_Store" and f ~= ".temp_search" then
                    local full_path = current_dir .. "/" .. f
                    local mode = lfs.attributes(full_path, "mode")
                    if mode == "directory" then
                        table.insert(subdirs, { path = full_path, rel = rel_path .. f .. "/" })
                    elseif mode == "file" and f:match("%.zip$") and extract_zip then
                        local base = f:gsub("%.zip$", "")
                        local cache_sub = (rel_path ~= "" and (rel_path .. base) or ("dirs/" .. base)):gsub("/+$", "")
                        local cdir = extract_zip(full_path, cache_sub)
                        if cdir then
                            table.insert(subdirs, { path = cdir, rel = rel_path .. base .. "/" })
                        end
                    elseif mode == "file" and (f:match("%.svg$") or f:match("%.png$")) and not f:match("%.bak%.svg$") and not f:match("%.bak%.png$") then
                        local name = rel_path .. f:gsub("%.svg$", ""):gsub("%.png$", "")
                        if not seen[name] and (not filter or not filter[name]) and not isIconOrParentDeleted(deleted_map, name) then
                            table.insert(entries, { name = name, file = full_path })
                        end
                    end
                end
            end
            table.sort(entries, function(a, b) return a.name < b.name end)
            for _i, item in ipairs(entries) do
                seen[item.name] = true
                table.insert(all, item)
            end
            table.sort(subdirs, function(a, b) return a.rel < b.rel end)
            for _i, sd in ipairs(subdirs) do
                traverse(sd.path, sd.rel)
            end
        end

        traverse(dir, "")
    end
    -- Strictly list ONLY icons inside this plugin's own icons/ folder (never koreader/icons/)
    addDir(plugin_root and plugin_root .. "/icons", excluded)
    if not excluded then
        _picker_list_cache[cache_key] = all
    end
    return all
end

return M
