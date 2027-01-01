local FileManagerMenu = require("apps/filemanager/filemanagermenu")
local ReaderMenu = require("apps/reader/modules/readermenu")
local ReaderConfig = require("apps/reader/modules/readerconfig")
local UIManager = require("ui/uimanager")
local InfoMessage = require("ui/widget/infomessage")
local _ = require("neo_i18n").gettext

local FocusMode = {
    is_active = false,
    _patched = false,
    menu_instances = setmetatable({}, { __mode = "k" })
}

local blocked_exact = {
    ["filebrowser"] = true,
    ["file browser"] = true,
    ["settings"] = true,
    ["setting"] = true,
    ["tools"] = true,
    ["search"] = true,
    ["menu"] = true,
    ["navi"] = true,
}

local blocked_contains = {
    "filebrowser", "setting", "tools", "search", "menu", "typeset", 
    "display", "book", "status", "frontlight", "network", "screen", "navigation"
}

local allow_exact = {
    ["quicksettings"] = true,
    ["quick settings"] = true,
    ["neo_quicksetting"] = true,
    ["neo_quicksettings"] = true,
    ["neo quick settings"] = true,
}

local function normalize(value)
    if type(value) ~= "string" then return nil end
    local s = value:lower():gsub("%s+", " ")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    return s
end

local function tab_values(tab)
    if type(tab) ~= "table" then return {} end
    local values = {}
    local function push(v)
        if type(v) == "string" then
            local n = normalize(v)
            if n and n ~= "" then table.insert(values, n) end
        end
    end
    push(tab.text)
    if type(tab.text_func) == "function" then
        local ok, text = pcall(tab.text_func)
        if ok and type(text) == "string" then push(text) end
    end
    push(tab.name)
    push(tab.id)
    push(tab.icon)
    return values
end

local function should_keep_tab(tab)
    if not FocusMode.is_active then return true end
    local values = tab_values(tab)
    if #values == 0 then return true end
    for _i, value in ipairs(values) do
        if allow_exact[value] then return true end
    end
    for _i, value in ipairs(values) do
        if blocked_exact[value] then return false end
        for _j, token in ipairs(blocked_contains) do
            if value:find(token, 1, true) then return false end
        end
    end
    return true
end

local function tab_index(tab_item_table, target)
    for index, tab in ipairs(tab_item_table) do
        if tab == target then return index end
    end
end

local function hide_blocked_tabs(self)
    local tab_item_table = self.tab_item_table
    if type(tab_item_table) ~= "table" then return end

    local removed = self._focus_mode_removed_tabs
    if type(removed) ~= "table" then
        removed = {}
        self._focus_mode_removed_tabs = removed
    end
    local known = {}
    for _i, entry in ipairs(removed) do known[entry.tab] = true end

    local snapshot = {}
    for _i, tab in ipairs(tab_item_table) do snapshot[#snapshot + 1] = tab end
    for index, tab in ipairs(snapshot) do
        -- File manager tab is not strictly excluded here unlike zen_mode,
        -- because neo_quicksetting doesn't replace it completely. 
        if not should_keep_tab(tab) and not known[tab] then
            local before
            for next_index = index + 1, #snapshot do
                if should_keep_tab(snapshot[next_index]) then
                    before = snapshot[next_index]
                    break
                end
            end
            removed[#removed + 1] = { tab = tab, before = before }
            known[tab] = true
        end
    end

    for index = #tab_item_table, 1, -1 do
        if not should_keep_tab(tab_item_table[index]) then
            table.remove(tab_item_table, index)
        end
    end
end

local function restore_blocked_tabs(self)
    local tab_item_table = self.tab_item_table
    local removed = self._focus_mode_removed_tabs
    if type(tab_item_table) ~= "table" or type(removed) ~= "table" then return end

    for _i, entry in ipairs(removed) do
        if not tab_index(tab_item_table, entry.tab) then
            local before_index = entry.before and tab_index(tab_item_table, entry.before)
            if before_index then
                table.insert(tab_item_table, before_index, entry.tab)
            else
                table.insert(tab_item_table, entry.tab)
            end
        end
    end
    self._focus_mode_removed_tabs = nil
end

local function sync_menu(self)
    if not self then return end
    FocusMode.menu_instances[self] = true
    if FocusMode.is_active then
        hide_blocked_tabs(self)
    else
        restore_blocked_tabs(self)
    end
end

local function ensure_menu_items(self)
    if type(self.menu_items) ~= "table" then
        self.menu_items = {}
    end
    if not self.menu_items["KOMenu:menu_buttons"] then
        self.menu_items["KOMenu:menu_buttons"] = {}
    end
end

function FocusMode:patch_menus()
    if self._patched then return end
    self._patched = true

    local orig_fm_setUpdateItemTable = FileManagerMenu.setUpdateItemTable
    FileManagerMenu.setUpdateItemTable = function(this)
        ensure_menu_items(this)
        orig_fm_setUpdateItemTable(this)
        this._focus_mode_removed_tabs = nil
        sync_menu(this)
    end

    local orig_reader_setUpdateItemTable = ReaderMenu.setUpdateItemTable
    ReaderMenu.setUpdateItemTable = function(this)
        ensure_menu_items(this)
        orig_reader_setUpdateItemTable(this)
        this._focus_mode_removed_tabs = nil
        sync_menu(this)
    end

    local orig_fm_onShowMenu = FileManagerMenu.onShowMenu
    FileManagerMenu.onShowMenu = function(this, ...)
        if this.tab_item_table == nil then this:setUpdateItemTable() end
        sync_menu(this)
        return orig_fm_onShowMenu(this, ...)
    end

    local orig_reader_onShowMenu = ReaderMenu.onShowMenu
    ReaderMenu.onShowMenu = function(this, ...)
        if this.tab_item_table == nil then this:setUpdateItemTable() end
        sync_menu(this)
        return orig_reader_onShowMenu(this, ...)
    end

    local orig_onShowConfigMenu = ReaderConfig.onShowConfigMenu
    ReaderConfig.onShowConfigMenu = function(this)
        if FocusMode.is_active then
            return -- Block bottom menu
        end
        return orig_onShowConfigMenu(this)
    end
end

function FocusMode:refresh_menus()
    for menu in pairs(self.menu_instances) do
        sync_menu(menu)
    end
end

function FocusMode:toggle(ui, touch_menu)
    self:patch_menus()
    self.is_active = not self.is_active
    if ui and ui.menu then
        self.menu_instances[ui.menu] = true
    end
    self:refresh_menus()

    if self.is_active then
        UIManager:show(InfoMessage:new{
            text = _("Focus Mode Enabled."),
            timeout = 2,
        })
    else
        UIManager:show(InfoMessage:new{
            text = _("Focus Mode Disabled."),
            timeout = 2,
        })
    end
end

function FocusMode:isActive()
    return self.is_active
end

return FocusMode
