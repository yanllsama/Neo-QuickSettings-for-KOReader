--[[--
Export & Import configuration module for Neo Quick Settings.
Allows transferring layouts, custom buttons, favorite groups, icon assignments,
and slider/theme preferences between e-reader devices via a single portable file.

LuaJIT / Lua 5.1 compatible.
@module neo_quicksetting.common.neo_backup
--]]--

local ConfirmBox  = require("ui/widget/confirmbox")
local DataStorage = require("datastorage")
local InfoMessage = require("ui/widget/infomessage")
local UIManager   = require("ui/uimanager")
local lfs         = require("libs/libkoreader-lfs")
local _           = require("neo_i18n").gettext

local M = {}

local BACKUP_DIR_NAME = "neo_quicksetting_backups"

local function ensureDir(path)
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

function M.getBackupDir()
    return DataStorage:getSettingsDir() .. "/" .. BACKUP_DIR_NAME
end

local function serializeLua(val, indent)
    indent = indent or ""
    local tv = type(val)
    if tv == "number" then
        return tostring(val)
    elseif tv == "boolean" then
        return val and "true" or "false"
    elseif tv == "string" then
        return string.format("%q", val)
    elseif tv == "table" then
        local next_indent = indent .. "  "
        local parts = { "{\n" }
        -- Deterministic key ordering
        local keys = {}
        for k in pairs(val) do
            if type(k) == "string" or type(k) == "number" then
                table.insert(keys, k)
            end
        end
        table.sort(keys, function(a, b)
            local ta, tb = type(a), type(b)
            if ta ~= tb then return ta < tb end
            return a < b
        end)
        for _i, k in ipairs(keys) do
            local v = val[k]
            local sv = serializeLua(v, next_indent)
            if sv then
                local sk
                if type(k) == "number" then
                    sk = "[" .. tostring(k) .. "]"
                else
                    sk = "[" .. string.format("%q", k) .. "]"
                end
                table.insert(parts, next_indent .. sk .. " = " .. sv .. ",\n")
            end
        end
        table.insert(parts, indent .. "}")
        return table.concat(parts)
    end
    return nil
end

function M.exportConfig(config)
    local dir = M.getBackupDir()
    if not ensureDir(dir) then
        return nil, _("Could not create backup folder.")
    end
    local stamp = os.date("%Y%m%d_%H%M%S")
    local filename = "neo_qs_backup_" .. stamp .. ".lua"
    local fullpath = dir .. "/" .. filename
    local payload = {
        format_version = 1,
        exported_at = os.date("%Y-%m-%d %H:%M:%S"),
        config = config,
    }
    local serialized = "return " .. (serializeLua(payload, "") or "{}") .. "\n"
    local f, err = io.open(fullpath, "wb")
    if not f then
        return nil, tostring(err)
    end
    f:write(serialized)
    f:close()
    return fullpath, filename
end

function M.listBackups()
    local dir = M.getBackupDir()
    local list = {}
    if lfs.attributes(dir, "mode") ~= "directory" then
        return list
    end
    for entry in lfs.dir(dir) do
        if entry:match("%.lua$") then
            local p = dir .. "/" .. entry
            local attr = lfs.attributes(p)
            if attr and attr.mode == "file" then
                table.insert(list, {
                    name = entry,
                    path = p,
                    mtime = attr.modification or 0,
                    size = attr.size or 0,
                })
            end
        end
    end
    table.sort(list, function(a, b) return a.mtime > b.mtime end)
    return list
end

function M.loadBackupFile(filepath)
    if not filepath or lfs.attributes(filepath, "mode") ~= "file" then
        return nil, _("Backup file not found.")
    end
    -- Safe sandboxed load (no globals/io/os access inside backup data file)
    local chunk, err
    if setfenv then
        chunk, err = loadfile(filepath)
        if chunk then setfenv(chunk, {}) end
    else
        chunk, err = loadfile(filepath, "t", {})
    end
    if not chunk then
        return nil, tostring(err)
    end
    local ok, data = pcall(chunk)
    if not ok or type(data) ~= "table" then
        return nil, _("Invalid backup file.")
    end
    local cfg = (type(data.config) == "table") and data.config or data
    if type(cfg) ~= "table" then
        return nil, _("Backup contains no valid settings.")
    end
    return cfg, data.exported_at
end

function M.buildMenuItems(getConfigFn, applyImportedConfigFn)
    return {
        {
            text = _("Export Settings & Layouts"),
            callback = function()
                local cfg = getConfigFn()
                local fullpath, info = M.exportConfig(cfg)
                if fullpath then
                    UIManager:show(InfoMessage:new{
                        text = _("Backup exported successfully!") .. "\n\n" .. fullpath,
                        timeout = 4,
                    })
                else
                    UIManager:show(InfoMessage:new{
                        text = _("Export failed: ") .. tostring(info),
                        timeout = 4,
                    })
                end
            end,
        },
        {
            text = _("Import Settings & Layouts"),
            sub_item_table_func = function()
                local backups = M.listBackups()
                if #backups == 0 then
                    return {
                        {
                            text = _("No backups found in settings/neo_quicksetting_backups"),
                            enabled = false,
                        },
                    }
                end
                local items = {}
                for _bi, bk in ipairs(backups) do
                    local bk_ref = bk
                    table.insert(items, {
                        text = bk_ref.name .. " (" .. tostring(math.max(1, math.floor(bk_ref.size / 1024 + 0.5))) .. " KB)",
                        callback = function()
                            UIManager:show(ConfirmBox:new{
                                text = _("Import this backup and replace current layouts and settings?") .. "\n\n" .. bk_ref.name,
                                ok_text = _("Import"),
                                cancel_text = _("Cancel"),
                                ok_callback = function()
                                    local imported, err = M.loadBackupFile(bk_ref.path)
                                    if not imported then
                                        UIManager:show(InfoMessage:new{
                                            text = _("Import failed: ") .. tostring(err),
                                            timeout = 4,
                                        })
                                        return
                                    end
                                    applyImportedConfigFn(imported)
                                    UIManager:show(InfoMessage:new{
                                        text = _("Backup imported successfully!"),
                                        timeout = 2.5,
                                    })
                                end,
                            })
                        end,
                    })
                end
                return items
            end,
        },
    }
end

return M
