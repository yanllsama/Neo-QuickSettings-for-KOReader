local UIManager = require("ui/uimanager")
local InfoMessage = require("ui/widget/infomessage")
local _ = require("neo_i18n").gettext

local IncognitoMode = {
    is_active = false,
    _patched = false,
    _stats_patched = false,
}

local function patchStatisticsClass(stats_tbl)
    if type(stats_tbl) ~= "table" or stats_tbl.__neo_incognito_patched then return false end
    stats_tbl.__neo_incognito_patched = true
    local function guard(method_name)
        local orig = stats_tbl[method_name]
        if type(orig) == "function" then
            stats_tbl[method_name] = function(this, ...)
                if IncognitoMode.is_active then return end
                return orig(this, ...)
            end
        end
    end
    guard("insertDB")
    guard("onPageUpdate")
    guard("onAnnotationsModified")
    return true
end

local function ensureStatisticsPatched()
    if IncognitoMode._stats_patched then return end
    -- 1. Try already-loaded statistics plugin class directly without re-scanning plugins
    local stats_mod = package.loaded["plugins/statistics.koplugin/main"]
    if type(stats_mod) == "table" and patchStatisticsClass(stats_mod) then
        IncognitoMode._stats_patched = true
        return
    end
    -- 2. Try active ReaderUI instance's statistics module
    if UIManager and UIManager._window_stack then
        for i = #UIManager._window_stack, 1, -1 do
            local w = UIManager._window_stack[i] and UIManager._window_stack[i].widget
            if w and type(w.statistics) == "table" then
                local mt = getmetatable(w.statistics)
                local target = (mt and type(mt.__index) == "table") and mt.__index or w.statistics
                if patchStatisticsClass(target) then
                    IncognitoMode._stats_patched = true
                    return
                end
            end
        end
    end
    -- 3. Safe require fallback
    local ok_st, stats_cls = pcall(require, "plugins/statistics.koplugin/main")
    if ok_st and type(stats_cls) == "table" and patchStatisticsClass(stats_cls) then
        IncognitoMode._stats_patched = true
    end
end

function IncognitoMode:patch()
    if not self._patched then
        self._patched = true

        -- 1. Block ReadHistory (Prevents book from showing in History)
        local ok_rh, ReadHistory = pcall(require, "readhistory")
        if ok_rh and ReadHistory and type(ReadHistory.addItem) == "function" then
            local orig_addItem = ReadHistory.addItem
            ReadHistory.addItem = function(this, ...)
                if IncognitoMode.is_active then return end
                return orig_addItem(this, ...)
            end
        end

        -- 2. Block DocSettings flush (Prevents saving page position, progress, etc.)
        local ok_ds, DocSettings = pcall(require, "docsettings")
        if ok_ds and DocSettings and type(DocSettings.flush) == "function" then
            local orig_flush = DocSettings.flush
            DocSettings.flush = function(this, ...)
                if IncognitoMode.is_active then return end
                return orig_flush(this, ...)
            end
        end
    end

    -- 3. Block Statistics (may be loaded only after a book opens, so retry until patched)
    ensureStatisticsPatched()
end

function IncognitoMode:toggle()
    self:patch()
    self.is_active = not self.is_active

    if self.is_active then
        UIManager:show(InfoMessage:new{ text = _("Incognito Mode Enabled."), timeout = 3 })
    else
        UIManager:show(InfoMessage:new{ text = _("Incognito Mode Disabled."), timeout = 2 })
    end
end

function IncognitoMode:isActive()
    return self.is_active
end

return IncognitoMode
