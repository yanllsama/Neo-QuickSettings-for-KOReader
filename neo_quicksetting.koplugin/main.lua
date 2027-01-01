
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local NeoQuickSettings

local NeoCaptureState = {
    cb = nil,
    path = {},
    active = false
}

local DataStorage     = require("datastorage")

local _src = debug.getinfo(1, "S").source or ""
local _plugin_root = (_src:sub(1,1) == "@") and _src:sub(2):match("^(.*)[/\\][^/\\]+$") or nil
if _plugin_root and _plugin_root:sub(1,1) ~= "/" and not _plugin_root:match("^%a:") then
    local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
    local cwd = ok_lfs and lfs and lfs.currentdir()
    if cwd then _plugin_root = cwd .. "/" .. _plugin_root end
end

local _orig_pkg_path = package.path
if _plugin_root then
    package.path = _plugin_root .. "/?.lua;" .. package.path
end

local Blitbuffer      = require("ffi/blitbuffer")
local BD              = require("ui/bidi")
local Button          = require("ui/widget/button")
local CenterContainer = require("ui/widget/container/centercontainer")
local datetime        = require("datetime")
local Device          = require("device")
local Event           = require("ui/event")
local Font            = require("ui/font")
local FocusManager    = require("ui/widget/focusmanager")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local GestureRange    = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local IconWidget      = require("ui/widget/iconwidget")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local NetworkMgr      = require("ui/network/manager")
local ConfirmBox      = require("ui/widget/confirmbox")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local Dispatcher      = require("dispatcher")
local logger          = require("logger")
local neo_i18n        = require("neo_i18n")
local _               = neo_i18n.gettext
local C_              = neo_i18n.pgettext
local Screen          = Device.screen

local NeoSlider       = require("common/neo_slider")
local utils           = require("common/utils")
local SlideConfirmBox = require("slideconfirmbox")
local build_brightness_slider = require("modules/menu/patches/brightness_slider")
local build_warmth_slider     = require("modules/menu/patches/warmth_slider")
local ok_cs, CombinedSlider   = pcall(require, "modules/menu/patches/combined_slider")
if not ok_cs then CombinedSlider = nil end

local ok_eb, NeoEditBar = pcall(require, "common/neo_edit_bar")
if not ok_eb then NeoEditBar = nil end

local ok_bk, NeoBackup = pcall(require, "common/neo_backup")
if not ok_bk then NeoBackup = nil end

local ok_fs, NeoFooterShortcut = pcall(require, "common/neo_footer_shortcut")
if not ok_fs then NeoFooterShortcut = nil end

local ok_fav, NeoFavoritesUI = pcall(require, "common/neo_favorites_ui")
if not ok_fav then NeoFavoritesUI = nil end

local ok_lp, NeoLightPresets = pcall(require, "common/neo_light_presets")
if not ok_lp then NeoLightPresets = nil end

local ok_ls, NeoLightSchedule = pcall(require, "common/neo_light_schedule")
if not ok_ls then NeoLightSchedule = nil end

local ok_nt, NeoToggle = pcall(require, "common/neo_toggle")
if not ok_nt then NeoToggle = nil end

local ok_nth, NeoTheme = pcall(require, "common/neo_theme")
if not ok_nth then NeoTheme = nil end

local ok_be, showStandaloneEditor = pcall(require, "common/neo_button_editor")
if not ok_be then showStandaloneEditor = nil end

local ok_ia, showIconAssignDialog = pcall(require, "common/neo_icon_assign")
if not ok_ia then showIconAssignDialog = nil end

local ok_nl, NeoLayouts = pcall(require, "common/neo_layouts")
if not ok_nl then NeoLayouts = nil end

local ok_fm_mod, FocusMode = pcall(require, "modules/focus_mode")
if not ok_fm_mod then FocusMode = nil end

local ok_im_mod, IncognitoMode = pcall(require, "modules/incognito_mode")
if not ok_im_mod then IncognitoMode = nil end

local ok_lf, library_font = pcall(require, "common/library_font")
if not ok_lf then
    library_font = {
        getFontName = function() return "cfont" end,
        getFace     = function(sz) return Font:getFace("cfont", math.max(1, math.floor(sz))) end,
    }
end

local icon_picker_err = ""
local ok_ip, showIconPickerDialog = pcall(require, "common/neo_icon_picker")
if not ok_ip then
    icon_picker_err = tostring(showIconPickerDialog)
    logger.err("Failed to load neo_icon_picker:", showIconPickerDialog)
    showIconPickerDialog = nil
end

-- Restore global package.path and clear our local module entries so other plugins never collide
package.path = _orig_pkg_path
for _i, mod_name in ipairs({
    "neo_i18n",
    "slideconfirmbox",
    "common/utils",
    "common/library_font",
    "common/neo_slider",
    "common/neo_pager",
    "common/neo_toggle",
    "common/neo_theme",
    "common/neo_button_editor",
    "common/neo_icon_assign",
    "common/neo_layouts",
    "common/neo_icon_picker",
    "modules/focus_mode",
    "modules/incognito_mode",
    "modules/menu/patches/light_slider",
    "modules/menu/patches/brightness_slider",
    "modules/menu/patches/warmth_slider",
}) do
    package.loaded[mod_name] = nil
end

local _icons_dir = _plugin_root and (_plugin_root .. "/icons/") or nil
if _icons_dir then
    utils.registerPluginIcons(_icons_dir, {
        neo               = "neo.svg",
        quick_exit_new    = "quick_exit_new.svg",
        quick_restart_new = "quick_restart_new.svg",
        power             = "power.svg",
    }, false, true)
end

local _settings_path = DataStorage:getSettingsDir() .. "/neo_quicksettings.lua"
local LuaSettings = require("luasettings")
local _settings = LuaSettings:open(_settings_path)

local config_defaults = {
        ["auto_light_day_hour"] = 7,
        ["auto_light_night_hour"] = 21,
        ["auto_light_schedule"] = false,
        ["button_items_per_row"] = 10,
        ["button_order"] = {
            [1] = "wifi",
            [2] = "filebrowserplus",
            [3] = "rotate",
            [4] = "restart",
            [5] = "exit",
            [6] = "sleep",
            [7] = "night",
            [8] = "favgrp_1",
            [9] = "settings",
            [10] = "focus",
            [11] = "incognito",
            [12] = "screenshot",
            [13] = "ssh",
            [14] = "localsend",
            [15] = "search",
            [16] = "kosync",
            [17] = "bluetooth",
            [18] = "streak",
            [19] = "opds",
            [20] = "stats_progress",
            [21] = "stats_calendar",
            [22] = "battery_stats",
            [23] = "bookfusion",
        },
        ["button_order_home"] = {
            [1] = "wifi",
            [2] = "filebrowserplus",
            [3] = "rotate",
            [4] = "restart",
            [5] = "exit",
            [6] = "sleep",
            [7] = "night",
            [8] = "favgrp_1",
            [9] = "settings",
            [10] = "incognito",
            [11] = "bluetooth",
            [12] = "screenshot",
            [13] = "ssh",
            [14] = "localsend",
            [15] = "search",
            [16] = "kosync",
            [17] = "streak",
            [18] = "opds",
            [19] = "stats_progress",
            [20] = "stats_calendar",
            [21] = "battery_stats",
            [22] = "bookfusion",
            [23] = "focus",
        },
        ["button_order_reader"] = {
            [1] = "wifi",
            [2] = "focus",
            [3] = "restart",
            [4] = "incognito",
            [5] = "settings",
            [6] = "favgrp_1",
            [7] = "filebrowserplus",
            [8] = "night",
            [9] = "screenshot",
            [10] = "exit",
            [11] = "rotate",
            [12] = "sleep",
            [13] = "ssh",
            [14] = "localsend",
            [15] = "search",
            [16] = "kosync",
            [17] = "bluetooth",
            [18] = "streak",
            [19] = "opds",
            [20] = "stats_progress",
            [21] = "stats_calendar",
            [22] = "battery_stats",
            [23] = "bookfusion",
        },
        ["button_style"] = "borderless",
        ["icon_pack"] = "auto",
        ["panel_layout"] = "classic",
        ["custom_layouts"] = {},
        ["custom_builtin_icons"] = {},
        ["custom_builtin_labels"] = {},
        ["custom_buttons"] = {},
        ["enabled_widgets"] = {},
        ["favorite_groups"] = {
            [1] = {
                ["buttons"] = {},
                ["icon"] = "Star",
                ["id"] = "favgrp_1",
                ["label"] = "Fav",
                ["title"] = "Favorite Buttons",
            },
        },
        ["favorite_view_style"] = "tabbed",
        ["hidden_builtin_layouts"] = {},
        ["icon_scale_level"] = 2,
        ["label_size"] = 2,
        ["last_h_slider_layout"] = "compact",
        ["light_slider_mode"] = "single",
        ["next_custom_id"] = 1,
        ["next_fav_id"] = 2,
        ["open_by_default"] = true,
        ["rotate_orientations"] = {
            ["down"] = false,
            ["left"] = false,
            ["right"] = true,
            ["up"] = true,
        },
        ["row_count"] = 4,
        ["show_buttons"] = {
            ["battery_stats"] = false,
            ["bluetooth"] = false,
            ["bookfusion"] = false,
            ["exit"] = true,
            ["favgrp_1"] = true,
            ["filebrowserplus"] = false,
            ["focus"] = false,
            ["incognito"] = false,
            ["kosync"] = false,
            ["localsend"] = false,
            ["night"] = true,
            ["opds"] = false,
            ["restart"] = true,
            ["rotate"] = true,
            ["screenshot"] = false,
            ["search"] = false,
            ["settings"] = true,
            ["sleep"] = true,
            ["ssh"] = false,
            ["stats_calendar"] = false,
            ["stats_progress"] = false,
            ["streak"] = false,
            ["wifi"] = true,
        },
        ["show_buttons_home"] = {
            ["battery_stats"] = false,
            ["bluetooth"] = false,
            ["bookfusion"] = false,
            ["exit"] = true,
            ["favgrp_1"] = true,
            ["filebrowserplus"] = false,
            ["focus"] = false,
            ["incognito"] = false,
            ["kosync"] = false,
            ["localsend"] = false,
            ["night"] = true,
            ["opds"] = false,
            ["restart"] = true,
            ["rotate"] = true,
            ["screenshot"] = false,
            ["search"] = false,
            ["settings"] = true,
            ["sleep"] = true,
            ["ssh"] = false,
            ["stats_calendar"] = false,
            ["stats_progress"] = false,
            ["streak"] = false,
            ["wifi"] = true,
        },
        ["show_buttons_reader"] = {
            ["battery_stats"] = false,
            ["bluetooth"] = false,
            ["bookfusion"] = false,
            ["exit"] = false,
            ["favgrp_1"] = false,
            ["filebrowserplus"] = false,
            ["focus"] = true,
            ["incognito"] = true,
            ["kosync"] = false,
            ["localsend"] = false,
            ["night"] = false,
            ["opds"] = false,
            ["restart"] = true,
            ["rotate"] = false,
            ["screenshot"] = false,
            ["search"] = false,
            ["settings"] = true,
            ["sleep"] = false,
            ["ssh"] = false,
            ["stats_calendar"] = false,
            ["stats_progress"] = false,
            ["streak"] = false,
            ["wifi"] = true,
        },
        ["show_clock_shortcut"] = true,
        ["show_frontlight"] = true,
        ["show_info_header"] = false,
        ["show_minmax_buttons"] = true,
        ["show_warmth"] = true,
        ["slider_layout"] = "compact",
        ["slider_style"] = "neo",
        ["toast_position"] = "top_right",
        ["user_builtin_buttons"] = {},
        ["vslider_style"] = "ios_capsule",
}

local config

local function deepcopy(o)
    if type(o) ~= "table" then return o end
    local c = {}
    for k, v in pairs(o) do c[deepcopy(k)] = deepcopy(v) end
    return c
end

local config_backup = nil
local function loadConfig()
    config = _settings:readSetting("config") or {}
    if config.two_rows ~= nil then
        if config.row_count == nil then
            config.row_count = config.two_rows and 2 or 1
        end
        config.two_rows = nil
    end
    for k, v in pairs(config_defaults) do
        if config[k] == nil then config[k] = deepcopy(v) end
    end
    -- Migration to Profiles
    if config.show_buttons and config.show_buttons["lockdown"] ~= nil then
        config.show_buttons["lockdown"] = nil
    end
    if config.button_order then
        local new_order = {}
        for _i, id in ipairs(config.button_order) do
            if id ~= "lockdown" then table.insert(new_order, id) end
        end
        config.button_order = new_order
    end

    if config.show_buttons and not config.show_buttons_reader then
        config.show_buttons_reader = deepcopy(config.show_buttons)
        config.show_buttons_home = deepcopy(config.show_buttons)
    end
    if config.button_order and not config.button_order_reader then
        config.button_order_reader = deepcopy(config.button_order)
        config.button_order_home = deepcopy(config.button_order)
    end
    -- Scrub lockdown from already-migrated profiles just in case
    if config.show_buttons_reader then config.show_buttons_reader["lockdown"] = nil; config.show_buttons_reader["read_goal_pages"] = nil; config.show_buttons_reader["read_goal_time"] = nil end
    if config.show_buttons_home then config.show_buttons_home["lockdown"] = nil; config.show_buttons_home["read_goal_pages"] = nil; config.show_buttons_home["read_goal_time"] = nil end
    
    local function scrubLockdown(order_tbl)
        if not order_tbl then return nil end
        local res = {}
        for _i, id in ipairs(order_tbl) do
            if id ~= "lockdown" and id ~= "read_goal_pages" and id ~= "read_goal_time" then table.insert(res, id) end
        end
        return res
    end
    config.button_order_reader = scrubLockdown(config.button_order_reader)
    config.button_order_home = scrubLockdown(config.button_order_home)

    config.show_buttons = nil
    config.button_order = nil


    -- Force decouple in case lua serialized them as the same reference!
    config.show_buttons_reader = deepcopy(config.show_buttons_reader)
    config.show_buttons_home = deepcopy(config.show_buttons_home)
    config.button_order_reader = deepcopy(config.button_order_reader)
    config.button_order_home = deepcopy(config.button_order_home)
    if type(config.show_buttons_reader) ~= "table" then config.show_buttons_reader = deepcopy(config_defaults.show_buttons) end
    if type(config.show_buttons_home) ~= "table" then config.show_buttons_home = deepcopy(config_defaults.show_buttons) end
    if type(config.button_order_reader) ~= "table" then config.button_order_reader = deepcopy(config_defaults.button_order) end
    if type(config.button_order_home) ~= "table" then config.button_order_home = deepcopy(config_defaults.button_order) end

    for k, v in pairs(config_defaults.show_buttons) do
        if config.show_buttons_reader[k] == nil then config.show_buttons_reader[k] = v end
        if config.show_buttons_home[k] == nil then config.show_buttons_home[k] = v end
    end

    -- Ensure both reader and home profiles have all default, custom, user_builtin and favorite buttons synced
    if type(config.custom_buttons) ~= "table" then config.custom_buttons = {} end
    if type(config.custom_builtin_icons) ~= "table" then config.custom_builtin_icons = {} end
    if type(config.custom_builtin_labels) ~= "table" then config.custom_builtin_labels = {} end
    if type(config.user_builtin_buttons) ~= "table" then config.user_builtin_buttons = {} end
    if type(config.favorite_groups) ~= "table" then config.favorite_groups = {} end
    if config.custom_switch_states ~= nil then config.custom_switch_states = nil end

    for _i, prof in ipairs({ "reader", "home" }) do
        local sb = config["show_buttons_" .. prof]
        local bo = config["button_order_" .. prof]
        local in_order = {}
        for _i, id in ipairs(bo) do in_order[id] = true end
        for _i, id in ipairs(config_defaults.button_order) do
            if not in_order[id] then
                table.insert(bo, id)
                in_order[id] = true
            end
        end
        for _i, arr in ipairs({ config.custom_buttons, config.user_builtin_buttons, config.favorite_groups }) do
            for _i, item in ipairs(arr) do
                if type(item.id) == "string" then
                    if sb[item.id] == nil then sb[item.id] = true end
                    if not in_order[item.id] then
                        table.insert(bo, item.id)
                        in_order[item.id] = true
                    end
                end
            end
        end
    end
end

local buildSettingsMenuItems
local createQuickSettingsPanel
local openCustomButtonEditor
local openFavoriteGroupEditor

-- Icon path cache: resolveIcon() does lfs stat on every call — cache results per icon name
local _icon_path_cache = {}
local _last_effective_pack = nil

local function clearNeoIconCache(active_tm)
    _icon_path_cache = {}
    _last_effective_pack = nil
    if NeoTheme then
        NeoTheme.clearCache()
        if _plugin_root then
            NeoTheme.syncTabIcon(_plugin_root, config and config.icon_pack, active_tm)
        end
    end
end

local function resolveIconCached(icon_name)
    if not icon_name or icon_name == "" then
        icon_name = "button"
    end
    local eff_pack = NeoTheme and NeoTheme.getEffectivePackId(config and config.icon_pack) or "default"
    if eff_pack ~= _last_effective_pack then
        _icon_path_cache = {}
        _last_effective_pack = eff_pack
        if NeoTheme and _plugin_root then
            NeoTheme.syncTabIcon(_plugin_root, config and config.icon_pack)
        end
    end
    if _icon_path_cache[icon_name] ~= nil then return _icon_path_cache[icon_name] or nil end
    local pack_path = NeoTheme and _plugin_root and NeoTheme.resolvePackIcon(_plugin_root, icon_name, config and config.icon_pack) or nil
    if pack_path then
        _icon_path_cache[icon_name] = pack_path
        return pack_path
    end
    if (icon_name == "neo" or icon_name == "neo/neo_new") and NeoTheme and _plugin_root then
        local tab_path = NeoTheme.syncTabIcon(_plugin_root, config and config.icon_pack)
        if tab_path then
            _icon_path_cache[icon_name] = tab_path
            return tab_path
        end
    end
    local path = _icons_dir and utils.resolveIcon(_icons_dir, icon_name) or false
    -- Guarantee every button always receives a valid default icon if missing
    if not path and icon_name ~= "button" then
        path = (NeoTheme and _plugin_root and NeoTheme.resolvePackIcon(_plugin_root, "button", config and config.icon_pack))
            or (_icons_dir and utils.resolveIcon(_icons_dir, "button"))
            or false
    end
    _icon_path_cache[icon_name] = path
    return path or nil
end

-- Flag: custom button_defs need rebuilding on next panel creation
local _button_defs_dirty = true

local function saveConfig()
    -- Avoid double-serializing legacy alias keys
    config.show_buttons = nil
    config.button_order = nil
    _settings:saveSetting("config", config)
    _settings:flush()
    _button_defs_dirty = true
    if UIManager and UIManager._window_stack then
        UIManager:scheduleIn(0, function()
            if not UIManager._window_stack then return end
            for i = #UIManager._window_stack, 1, -1 do
                local entry = UIManager._window_stack[i]
                local win = entry and entry.widget
                if win and type(win.updateItems) == "function"
                        and win.item_table and win.item_table.panel then
                    win:updateItems(1)
                    break
                end
            end
        end)
    end
end

loadConfig()
if NeoTheme and _plugin_root then
    NeoTheme.installTabIconGuard(_plugin_root, function() return config and config.icon_pack end)
    NeoTheme.syncTabIcon(_plugin_root, config and config.icon_pack)
end

-- Separate caches for ReaderUI and FileManager
local _cached_reader_ui = nil
local _cached_fm_ui = nil
local _is_in_reader = false

local function getMainUI()
    -- Prefer active ReaderUI from window stack or cache
    if UIManager and UIManager._window_stack then
        for i = #UIManager._window_stack, 1, -1 do
            local w = UIManager._window_stack[i] and UIManager._window_stack[i].widget
            if w and w.name == "ReaderUI" and w.menu then
                _cached_reader_ui = w
                return w
            end
        end
    end
    if _cached_reader_ui and _cached_reader_ui.menu then
        return _cached_reader_ui
    end
    if _cached_fm_ui and _cached_fm_ui.menu then
        return _cached_fm_ui
    end
    return nil
end

local function schedulePanelRefresh(touch_menu, delay)
    UIManager:scheduleIn(delay, function()
        if touch_menu and touch_menu._qs_refs
                and touch_menu.item_table and touch_menu.item_table.panel then
            touch_menu:updateItems(1)
        end
    end)
end

local function showPluginMissingMessage(text)
    local InfoMessage = require("ui/widget/infomessage")
    UIManager:show(InfoMessage:new{ text = text })
end

local function showTopRightToast(msg)
    local UIManager = require("ui/uimanager")
    UIManager:scheduleIn(0.3, function()
        local TextBoxWidget = require("ui/widget/textboxwidget")
        local FrameContainer = require("ui/widget/container/framecontainer")
        local CustomPositionContainer = require("ui/widget/container/custompositioncontainer")
        local Size = require("ui/size")
        local Screen = require("device").screen
        local InputContainer = require("ui/widget/container/inputcontainer")
        local Blitbuffer = require("ffi/blitbuffer")
        
        local TextWidget = require("ui/widget/textwidget")
        local th = NeoTheme and NeoTheme.get() or nil
        local face = NeoTheme and NeoTheme.getFace(20) or require("ui/font"):getFace("infofont")
        local max_line_w = 0
        for line in msg:gmatch("[^\r\n]+") do
            local tw = TextWidget:new{ text = line, face = face }
            local lw = tw:getSize().w
            tw:free()
            if lw > max_line_w then max_line_w = lw end
        end
        local max_w = math.floor(Screen:getWidth() * 0.65)
        local final_w = math.min(max_line_w, max_w)
        
        local text_box = TextBoxWidget:new{
            text = msg,
            face = face,
            fgcolor = (th and th.text_color) or Blitbuffer.COLOR_BLACK,
            width = final_w,
            alignment = "center",
        }
        
        local frame = FrameContainer:new{
            margin = 0,
            padding = Size.padding.large,
            background = (th and th.window_bg) or Blitbuffer.COLOR_WHITE,
            color = (th and th.border_color) or Blitbuffer.COLOR_BLACK,
            bordersize = (th and th.border_size) or Size.border.default,
            radius = (th and th.window_radius) or Size.radius.window,
            text_box
        }
        
        local gap = math.floor(Screen:getWidth() * 0.03)
        local gap_container = require("ui/widget/container/widgetcontainer"):extend{
            getSize = function(this)
                local s = this[1]:getSize()
                return require("ui/geometry"):new{ w = s.w + gap*2, h = s.h + gap*2 }
            end,
            paintTo = function(this, b, x, y)
                this[1]:paintTo(b, x + gap, y + gap)
            end
        }
        local padded_frame = gap_container:new{ frame }
        
        local pos = config and config.toast_position or "center"
        local v_pos, h_pos = 0.5, 0.5
        if pos == "top" then v_pos = 0.0; h_pos = 0.5
        elseif pos == "bottom" then v_pos = 1.0; h_pos = 0.5
        elseif pos == "top_right" then v_pos = 0.0; h_pos = 1.0
        elseif pos == "bottom_right" then v_pos = 1.0; h_pos = 1.0
        elseif pos == "top_left" then v_pos = 0.0; h_pos = 0.0
        elseif pos == "bottom_left" then v_pos = 1.0; h_pos = 0.0
        end
        
        local align = CustomPositionContainer:new{
            vertical_position = v_pos,
            horizontal_position = h_pos,
            dimen = Screen:getSize(),
            widget = padded_frame
        }
        
        local Toast = InputContainer:extend{
            modal = false,
        }
        function Toast:init()
            self[1] = align
            self.dimen = Screen:getSize()
        end
        function Toast:paintTo(b, x, y)
            self[1]:paintTo(b, x, y)
        end
        function Toast:onShow()
            UIManager:scheduleIn(3.0, function()
                UIManager:close(self)
            end)
        end
        function Toast:onIgnoreTouchInput(toggle)
            return true
        end
        
        UIManager:show(Toast:new{})
    end)
end

local function isReadingActive()
    local UIManager = require("ui/uimanager")
    if not UIManager._window_stack then return false end
    if NeoQuickSettings._is_suspended then return false end
    
    local reader_idx = 0
    
    for i = 1, #UIManager._window_stack do
        local w = UIManager._window_stack[i].widget
        if w then
            local name = tostring(w.name or "")
            local id = tostring(w.id or "")
            if name == "ReaderUI" or id == "ReaderUI" then
                reader_idx = i
                break
            end
        end
    end
    
    if reader_idx == 0 then return false end
    
    local reader_ui = UIManager._window_stack[reader_idx].widget
    
    -- Check KOReader's internal menu states
    if reader_ui and type(reader_ui.ui) == "table" then
        if reader_ui.ui.menu and reader_ui.ui.menu.show_menu then return false end
        if reader_ui.ui.dictionary and reader_ui.ui.dictionary.show then return false end
        if reader_ui.ui.toc and reader_ui.ui.toc.show then return false end
        if reader_ui.ui.bookmark and reader_ui.ui.bookmark.show then return false end
    end
    
    local has_menu = false
    
    for i = reader_idx + 1, #UIManager._window_stack do
        local w = UIManager._window_stack[i].widget
        if w then
            local name = tostring(w.name or ""):lower()
            local id = tostring(w.id or ""):lower()
            local title = tostring(w.title or w.title_text or ""):lower()
            
            -- Ignore known transparent overlays
            if name:match("bookends") or id:match("bookends") or name:match("halo") then
                -- skip this harmless overlay
            else
                -- Is this unknown widget a menu?
                
                -- 1. Keyword check
                if name:match("menu") or id:match("menu") or title:match("menu") or
                   name:match("dialog") or id:match("dialog") or
                   name:match("box") or id:match("box") or
                   name:match("popup") or id:match("popup") or
                   name:match("manager") or id:match("manager") or
                   name:match("settings") or id:match("settings") or
                   name:match("dict") or id:match("dict") or
                   name:match("keyboard") or id:match("keyboard") or
                   name:match("simpleui") or id:match("simpleui") or
                   name:match("bento") or id:match("bento") then
                    has_menu = true
                end
                
                -- 2. Property check
                if w.menu_items or w.items or w.buttons or w.dim ~= nil or w.show_menu then
                    has_menu = true
                end
                
                -- 3. Visual & Structure check (The Ultimate Catch-All for SimpleUI and Unknown Menus)
                -- If it has a background color, it blocks the screen -> Menu
                if w.background or w.bg_color then
                    has_menu = true
                end
                -- If it contains child widgets (buttons, icons, layouts), it's a UI Container -> Menu
                -- Pure gesture overlays have no children.
                if w[1] ~= nil then
                    has_menu = true
                end
            end
        end
    end
    
    return not has_menu
end

local function getActiveReaderUI()
    local UIManager = require("ui/uimanager")
    if UIManager._window_stack then
        for i = 1, #UIManager._window_stack do
            local w = UIManager._window_stack[i].widget
            if w and w.name == "ReaderUI" then
                return w
            end
        end
    end
    return nil
end

local button_defs
button_defs = {
    wifi = {
        icon  = "quick_wifi_new",
        label = C_("Wi-Fi"),
        label_func  = function()
            if NetworkMgr:isWifiOn() then
                local net = NetworkMgr.getCurrentNetwork and NetworkMgr:getCurrentNetwork()
                if net and net.ssid then return net.ssid end
            end
            return C_("Wi-Fi")
        end,
        active_func = function() return NetworkMgr:isWifiOn() end,
        callback = function(touch_menu)
            if NetworkMgr:isWifiOn() then
                NetworkMgr:toggleWifiOff()
            else
                NetworkMgr:toggleWifiOn()
            end
            schedulePanelRefresh(touch_menu, 1)
        end,
    },
    night = {
        icon  = "quick_nightmode_new",
        label = C_("Night"),
        active_func = function() return G_reader_settings:isTrue("night_mode") end,
        callback = function(touch_menu)
            local night_mode = G_reader_settings:isTrue("night_mode")
            Screen:toggleNightMode()
            UIManager:ToggleNightMode(not night_mode)
            G_reader_settings:saveSetting("night_mode", not night_mode)
            touch_menu:updateItems(1)
            UIManager:setDirty("all", "full")
        end,
    },
    rotate = {
        icon  = "quick_rotate_new",
        label = C_("Rotate"),
        callback = function()
            local rots = config.rotate_orientations
            if type(rots) ~= "table" then
                UIManager:broadcastEvent(Event:new("IterateRotation"))
                return
            end
            -- KOReader rotation modes: 0=Up (Portrait), 1=Right (CW), 2=Down (Inverted), 3=Left (CCW)
            local ordered = {
                { key = "up",    mode = 0 },
                { key = "right", mode = 1 },
                { key = "down",  mode = 2 },
                { key = "left",  mode = 3 },
            }
            local enabled_modes = {}
            for _i, r in ipairs(ordered) do
                if rots[r.key] ~= false then
                    table.insert(enabled_modes, r.mode)
                end
            end
            if #enabled_modes < 2 then
                UIManager:broadcastEvent(Event:new("IterateRotation"))
                return
            end
            local cur_mode = Screen:getRotationMode()
            local next_mode = enabled_modes[1]
            for idx, m in ipairs(enabled_modes) do
                if m == cur_mode then
                    next_mode = enabled_modes[(idx % #enabled_modes) + 1]
                    break
                end
            end
            UIManager:broadcastEvent(Event:new("SetRotationMode", next_mode))
        end,
    },
    sleep = {
        icon  = "quick_sleep_new",
        label = C_("Sleep"),
        callback = function()
            if Device:canSuspend() then
                UIManager:broadcastEvent(Event:new("RequestSuspend"))
            elseif Device:canPowerOff() then
                UIManager:broadcastEvent(Event:new("RequestPowerOff"))
            end
        end,
    },
    restart = {
        icon  = "quick_restart_new",
        label = C_("Restart"),
        callback = function()
            local ic = (config.custom_builtin_icons and config.custom_builtin_icons.restart) or "quick_restart_new"
            UIManager:show(SlideConfirmBox:new{
                title     = _("Restart?"),
                text      = _("Swipe to restart"),
                icon      = "quick_restart",
                icon_file = resolveIconCached(ic),
                on_confirm = function()
                    UIManager:broadcastEvent(Event:new("Restart"))
                end,
            })
        end,
    },
    exit = {
        icon  = "quick_exit_new",
        label = C_("Exit"),
        callback = function()
            local ic = (config.custom_builtin_icons and config.custom_builtin_icons.exit) or "quick_exit_new"
            UIManager:show(SlideConfirmBox:new{
                title     = _("Exit?"),
                text      = _("Swipe to exit"),
                icon      = "quick_exit",
                icon_file = resolveIconCached(ic),
                on_confirm = function()
                    UIManager:broadcastEvent(Event:new("Exit"))
                end,
            })
        end,
    },
    search = {
        icon  = "quick_search_new",
        label = C_("Search"),
        callback = function()
            UIManager:broadcastEvent(Event:new("ShowFileSearch"))
        end,
    },
    screenshot = {
        icon  = "fluent--screenshot-28-filled",
        label = C_("Screenshot"),
        callback = function(touch_menu)
            touch_menu:closeMenu()
            UIManager:scheduleIn(0.3, function()
                UIManager:broadcastEvent(Event:new("Screenshot"))
            end)
        end,
    },
    kosync = {
        icon  = "mdi--book-sync",
        label = C_("Sync"),
        callback = function(touch_menu)
            touch_menu:closeMenu()
            UIManager:broadcastEvent(Event:new("KOSyncPullProgress"))
            UIManager:scheduleIn(1, function()
                UIManager:broadcastEvent(Event:new("KOSyncPushProgress"))
            end)
        end,
    },
    filebrowserplus = {
        icon  = "mdi--cellphone-wireless",
        label = C_("FileBrowser+"),
        active_func = function()
            local ok, fb = pcall(require, "plugins/filebrowserplus.koplugin/main")
            return ok and fb and fb.isRunning and fb:isRunning() or false
        end,
        callback = function(touch_menu)
            local handled = UIManager:broadcastEvent(Event:new("ToggleFilebrowserPlusServer"))
            if not handled then
                showPluginMissingMessage(_("FileBrowser+ plugin is not installed."))
                return
            end
            schedulePanelRefresh(touch_menu, 1.5)
        end,
    },
    ssh = {
        icon  = "network_intelligence_new",
        label = C_("SSH"),
        active_func = function()
            local ok, ssh = pcall(require, "plugins/ssh.koplugin/main")
            return ok and ssh and ssh.isRunning and ssh:isRunning() or false
        end,
        callback = function(touch_menu)
            local handled = UIManager:broadcastEvent(Event:new("ToggleSshServer"))
            if not handled then
                showPluginMissingMessage(_("SSH plugin is not enabled."))
                return
            end
            schedulePanelRefresh(touch_menu, 1.5)
        end,
    },
    bluetooth = {
        icon  = "LineiconsBluetoothLogo",
        label = C_("Bluetooth"),
        callback = function(touch_menu)
            touch_menu:closeMenu()
            local handled = UIManager:broadcastEvent(Event:new("ToggleBluetooth"))
            if not handled then
                showPluginMissingMessage(_("Bluetooth is not supported on this device."))
            end
        end,
    },
    streak = {
        icon = "quick_streak_new",
        label = C_("Streak"),
        callback = function(touch_menu)
            if touch_menu and touch_menu.closeMenu then touch_menu:closeMenu() end
            local handled = UIManager:broadcastEvent(Event:new("ShowReadingStreakCalendar"))
            if not handled then
                UIManager:broadcastEvent(Event:new("ShowCalendarView"))
            end
        end,
    },
    opds = {
        icon = "quick_opds_new",
        label = C_("OPDS"),
        callback = function()
            UIManager:broadcastEvent(Event:new("ShowOPDSCatalog"))
        end,
    },
    stats_progress = {
        icon = "quick_stats_progress_new",
        label = C_("Progress"),
        callback = function(touch_menu)
            touch_menu:closeMenu()
            UIManager:broadcastEvent(Event:new("ShowReaderProgress"))
        end,
    },
    stats_calendar = {
        icon = "quick_stats_calendar_new",
        label = C_("Calendar"),
        callback = function(touch_menu)
            touch_menu:closeMenu()
            UIManager:broadcastEvent(Event:new("ShowCalendarView"))
        end,
    },
    battery_stats = {
        icon = "quick_battery_new",
        label = C_("Battery"),
        callback = function(touch_menu)
            touch_menu:closeMenu()
            UIManager:broadcastEvent(Event:new("ShowBatteryStatistics"))
        end,
    },
    localsend = {
        icon = "pepicons-pop--cellphone-loop",
        label = C_("LocalSend"),
        callback = function(touch_menu)
            local handled = UIManager:broadcastEvent(Event:new("ToggleLocalSend"))
            if not handled then
                showPluginMissingMessage(_("LocalSend plugin is not installed."))
                return
            end
            schedulePanelRefresh(touch_menu, 1.5)
        end,
    },
    bookfusion = {
        icon = "quick_cloud_new",
        label = C_("BookFusion"),
        callback = function(touch_menu)
            touch_menu:closeMenu()
            local ui = getMainUI()
            if ui and ui.bookfusion then
                if ui.bookfusion.bf_settings and ui.bookfusion.bf_settings.isLoggedIn and ui.bookfusion.bf_settings:isLoggedIn() then
                    ui.bookfusion:onSearchBooks()
                else
                    ui.bookfusion:onLinkDevice()
                end
                return
            end
            showPluginMissingMessage(C_("BookFusion plugin is not installed."))
        end,
    },
    focus = {
        icon = "quick_lockdown",
        label = C_("Focus Mode"),
        active_func = function()
            return FocusMode ~= nil and FocusMode:isActive() or false
        end,
        callback = function(touch_menu)
            if FocusMode then
                local ui = getMainUI()
                if ui then
                    FocusMode:toggle(ui, touch_menu)
                    if touch_menu and touch_menu.closeMenu then
                        touch_menu:closeMenu()
                    end
                else
                    showTopRightToast(_("No supported screen found for Focus Mode."))
                end
            else
                showPluginMissingMessage(_("Focus Mode module could not be loaded."))
            end
        end,
    },
    incognito = {
        icon = "quick_incognito",
        label = C_("Incognito Mode"),
        active_func = function()
            return IncognitoMode ~= nil and IncognitoMode:isActive() or false
        end,
        callback = function(touch_menu)
            if IncognitoMode then
                IncognitoMode:toggle()
                if touch_menu and touch_menu.updateItems then
                    touch_menu:updateItems(touch_menu.page or 1)
                end
            end
        end,
    },

}

local _editing_profile = "reader"


local function executeCustomButtonAction(cb_action)
    if type(cb_action) ~= "table" or not next(cb_action) then
        return false
    end
    if cb_action.neo_menu_path then
        local main_ui = _cached_reader_ui or _cached_fm_ui or getMainUI()
        local reader_menu = main_ui and main_ui.menu
        if not reader_menu then
            local InfoMessage = require("ui/widget/infomessage")
            UIManager:show(InfoMessage:new{ text = _("Could not find KOReader menu. Please open a book first."), timeout = 4 })
            return false
        end
        if not reader_menu.tab_item_table then
            reader_menu:setUpdateItemTable()
        end
        local current_table = {}
        for _i, tab in ipairs(reader_menu.tab_item_table or {}) do
            if type(tab) == "table" then
                if tab.sub_item_table then
                    for _i, item in ipairs(tab.sub_item_table) do
                        table.insert(current_table, item)
                    end
                elseif tab.sub_item_table_func then
                    if tab.id ~= "neo_quicksettings" then
                        local ok, items = pcall(tab.sub_item_table_func)
                        if ok and type(items) == "table" then
                            for _i, item in ipairs(items) do
                                table.insert(current_table, item)
                            end
                        end
                    end
                else
                    for _i, item in ipairs(tab) do
                        if type(item) == "table" then
                            table.insert(current_table, item)
                        end
                    end
                end
            end
        end

        local function showNativeMenu(title, items)
            local Menu   = require("ui/widget/menu")
            local Size   = require("ui/size")
            local SCR    = require("device").screen
            local scr_w  = SCR:getWidth()
            local scr_h  = SCR:getHeight()
            local menu_items = {}
            for _i, it in ipairs(items) do
                local it_text = it.text or (it.text_func and it.text_func()) or ""
                if it_text ~= "" then
                    local has_sub = it.sub_item_table or it.sub_item_table_func
                    table.insert(menu_items, {
                        text      = it_text .. (has_sub and " ▶" or ""),
                        _neo_item = it,
                    })
                end
            end
            if #menu_items == 0 then return end
            local m
            m = Menu:new{
                title          = title,
                item_table     = menu_items,
                width          = math.floor(scr_w * 0.85),
                height         = math.floor(scr_h * 0.85),
                items_per_page = 12,
                onMenuChoice   = function(_mi, choice)
                    UIManager:close(m)
                    local orig = choice._neo_item
                    if not orig then return end
                    if orig.sub_item_table or orig.sub_item_table_func then
                        local sub = orig.sub_item_table or orig.sub_item_table_func()
                        local sub_title = orig.text or (orig.text_func and orig.text_func()) or ""
                        showNativeMenu(sub_title, sub)
                    else
                        local exec_cb = (orig.callback_func and orig.callback_func()) or orig.callback
                        if exec_cb then
                            local dummy = { closeMenu = function() end, updateItems = function() end }
                            exec_cb(dummy)
                        end
                    end
                end,
            }
            if m[1] then m[1].radius = Size.radius.window end
            local mx = math.floor((scr_w - m.dimen.w) / 2)
            local my = math.floor((scr_h - m.dimen.h) / 2)
            UIManager:show(m, nil, nil, mx, my)
        end

        for i, p_text in ipairs(cb_action.neo_menu_path) do
            local found = nil
            for _i, item in ipairs(current_table) do
                local itext = item.text or (item.text_func and item.text_func())
                if itext == p_text then found = item; break end
            end
            if found then
                if i == #cb_action.neo_menu_path then
                    if cb_action.neo_is_submenu then
                        local sub = found.sub_item_table
                                 or (found.sub_item_table_func and found.sub_item_table_func())
                        if sub then
                            local label = found.text or (found.text_func and found.text_func()) or p_text
                            showNativeMenu(label, sub)
                        end
                    else
                        local exec_cb = (found.callback_func and found.callback_func()) or found.callback
                        if exec_cb then
                            local dummy_menu = { closeMenu = function() end, updateItems = function() end }
                            exec_cb(dummy_menu)
                        end
                    end
                    return true
                else
                    if found.sub_item_table then
                        current_table = found.sub_item_table
                    elseif found.sub_item_table_func then
                        current_table = found.sub_item_table_func()
                    else
                        break
                    end
                end
            else
                local InfoMessage = require("ui/widget/infomessage")
                UIManager:show(InfoMessage:new{ text = _("Menu item not found: ") .. tostring(p_text), timeout = 3 })
                return false
            end
        end
        return false
    else
        Dispatcher:execute(cb_action)
        return true
    end
end

local function registerCustomButtonDispatcher(cb)
    if not cb or type(cb.id) ~= "string" then return nil end
    local action_id = "neo_qs_cb_" .. cb.id
    local title = (cb.label and cb.label ~= "") and ("Neo: " .. cb.label) or ("Neo: " .. cb.id)
    pcall(function()
        Dispatcher:registerAction(action_id, {
            category = "none",
            event    = "NeoRunCustomButton",
            arg      = cb.id,
            title    = title,
            general  = true,
        })
    end)
    return action_id
end

local function registerAllCustomButtonDispatchers()
    if not config then return end
    for _i, arr in ipairs({ config.custom_buttons or {}, config.user_builtin_buttons or {} }) do
        for _i, cb in ipairs(arr) do
            registerCustomButtonDispatcher(cb)
        end
    end
end

local _preview_profile_override = nil

local function getActiveContext()
    if _preview_profile_override == "reader" or _preview_profile_override == "home" then
        return _preview_profile_override
    end
    if _is_in_reader then return "reader" end
    return "home"
end

createQuickSettingsPanel = function(touch_menu)
    
    if touch_menu._neo_just_toggled_group then
        touch_menu._neo_just_toggled_group = false
    else
        touch_menu.neo_active_favorite_group = nil
    end

    local panel_width = (touch_menu._kostyle_active and touch_menu.bar and touch_menu.bar.width)
        or touch_menu.item_width
    local padding     = Screen:scaleBySize(10)
    local inner_width = panel_width - padding * 2
    local powerd      = Device:getPowerDevice()
    local refs        = { buttons = {}, sliders = {}, button_layout_row = {}, cleanups = {} }

    -- Rebuild custom button_defs only when config has changed (dirty flag)
    if _button_defs_dirty then
        _button_defs_dirty = false
        -- Clear previous custom/userbuiltin/favorite entries from button_defs
        for k in pairs(button_defs) do
            if type(k) == "string" and (
                k:sub(1, 3) == "cb_" or
                k:sub(1, 3) == "fg_" or
                k:sub(1, 7) == "favgrp_" or
                k:sub(1, 4) == "ubi_"
            ) then
                button_defs[k] = nil
            end
        end
        -- Wipe icon path cache too since icons may have changed
        _icon_path_cache = {}

        for idx, arr in ipairs({config.custom_buttons, config.user_builtin_buttons}) do
            for idx, cb in ipairs(arr) do
                local cb_action    = cb.action
                local cb_iconstyle = cb.icon_style  -- "default"/nil, "gray", "invert"
                button_defs[cb.id] = {
                    icon       = cb.icon or ("button"),
                    icon_style = cb_iconstyle,
                    label = (cb.label and cb.label ~= "") and cb.label
                        or (cb_action and next(cb_action) and Dispatcher:menuTextFunc(cb_action))
                        or C_("Custom"),
                    callback = function(tm)
                        if tm and tm.closeMenu then tm:closeMenu() end
                        executeCustomButtonAction(cb_action)
                    end,
                }
            end
        end

        for idx, fg in ipairs(config.favorite_groups or {}) do
            local fg_id = fg.id
            button_defs[fg_id] = {
                icon = fg.icon or ("button"),
                label = fg.label or C_("Favorite"),
                active_func = function(tm) return tm and tm.neo_active_favorite_group == fg_id end,
                callback = function(tm)
                    tm._neo_just_toggled_group = true
                    if tm.neo_active_favorite_group == fg_id then
                        tm.neo_active_favorite_group = nil
                    else
                        tm.neo_active_favorite_group = fg_id
                    end
                    tm:updateItems(1)
                end,
            }
        end

        button_defs["settings"] = {
            icon  = "quicksettings_new",
            label = C_("Settings"),
            callback = function(tm)
                if not buildSettingsMenuItems then return end
                _editing_profile = getActiveContext()
                local settings_items = buildSettingsMenuItems()
                if tm.item_table_stack and tm.updateItems then
                    table.insert(tm.item_table_stack, tm.item_table)
                    tm.item_table = settings_items
                    tm:updateItems(1)
                end
            end,
            hold_callback = function(tm)
                -- iOS-style Live On-Panel Edit Mode right on the same screen!
                if not tm then return end
                local cur_lid = config.panel_layout or "classic"
                local slot_data = (config.custom_layouts and cur_lid:match("^custom_%d+$")) and config.custom_layouts[cur_lid] or nil
                local base_l = (slot_data and slot_data.base_layout) or (cur_lid == "classic" and "bento_tablet" or cur_lid)
                if base_l:match("^custom_") then base_l = "bento_tablet" end

                local ctx_key = getActiveContext()
                local ord = {}
                if slot_data and type(slot_data.order) == "table" and #slot_data.order > 0 then
                    for _k, id in ipairs(slot_data.order) do
                        if config["show_buttons_" .. ctx_key][id] and button_defs[id] then
                            table.insert(ord, id)
                        end
                    end
                    local seen = {}
                    for _k, id in ipairs(ord) do seen[id] = true end
                    for _k, id in ipairs(config["button_order_" .. ctx_key] or {}) do
                        if (not seen[id]) and config["show_buttons_" .. ctx_key][id] and button_defs[id] then
                            table.insert(ord, id)
                        end
                    end
                else
                    for _k, id in ipairs(config["button_order_" .. ctx_key] or {}) do
                        if config["show_buttons_" .. ctx_key][id] and button_defs[id] then
                            table.insert(ord, id)
                        end
                    end
                end

                local wide_copy, group_copy, groups_copy = {}, {}, {}
                local src_wide = (slot_data and type(slot_data.wide) == "table") and slot_data.wide
                    or (type(config.vslider_wide) == "table" and config.vslider_wide or nil)
                if src_wide then
                    for k, v in pairs(src_wide) do
                        if v == true then wide_copy[k] = 2
                        elseif tonumber(v) and tonumber(v) >= 2 then
                            wide_copy[k] = math.min(5, math.floor(tonumber(v)))
                        end
                    end
                end
                if slot_data then
                    if type(slot_data.groups) == "table" then
                        for _i, g in ipairs(slot_data.groups) do
                            if type(g) == "table" and #g >= 2 then
                                local gc = {}
                                for _i, gid in ipairs(g) do
                                    if type(gid) == "string" and #gc < 6 then table.insert(gc, gid) end
                                end
                                if #gc >= 2 then table.insert(groups_copy, gc) end
                            end
                        end
                    end
                    for k, v in pairs(slot_data.group or {}) do if v then group_copy[k] = true end end
                end

                local gpos_copy = {}
                local src_gpos = (slot_data and type(slot_data.grid_pos) == "table") and slot_data.grid_pos
                    or (((config.slider_layout == "vertical_grid" or next(config.enabled_widgets or {}) ~= nil) and type(config.vslider_grid_pos) == "table") and config.vslider_grid_pos or nil)
                if src_gpos then
                    for k, p in pairs(src_gpos) do
                        if type(p) == "table" and p.r and p.c then
                            gpos_copy[k] = { r = p.r, c = p.c }
                        end
                    end
                end

                local tall_copy = {}
                local src_tall = (slot_data and type(slot_data.tall) == "table") and slot_data.tall
                    or ((config.slider_layout == "vertical_grid" and type(config.vslider_tall) == "table") and config.vslider_tall or nil)
                if src_tall then
                    for k, v in pairs(src_tall) do
                        local n = tonumber(v)
                        if n and n >= 2 then tall_copy[k] = math.min(4, math.floor(n)) end
                    end
                end

                tm._neo_edit = {
                    active      = true,
                    base_layout = base_l,
                    order       = ord,
                    wide        = wide_copy,
                    tall        = tall_copy,
                    group       = group_copy,
                    groups      = groups_copy,
                    grid_pos    = gpos_copy,
                    group_mode  = false,
                    group_draft = {},
                    selected_id = ord[1],
                    swap_mode   = false,
                }
                if tm.updateItems then tm:updateItems() end
            end,
        }
    end
    
    touch_menu._neo_enter_edit_mode = button_defs.settings and button_defs.settings.hold_callback or nil
    local edit_st = touch_menu._neo_edit
    local in_edit_mode = (edit_st ~= nil and edit_st.active == true)
    local raw_layout = config.panel_layout or "classic"
    local custom_slot = (not in_edit_mode) and config.custom_layouts and raw_layout:match("^custom_%d+$") and config.custom_layouts[raw_layout] or nil

    local visible_buttons = {}
    local ctx_key = getActiveContext()
    if in_edit_mode and edit_st.order then
        for idx, id in ipairs(edit_st.order) do
            if button_defs[id] then
                table.insert(visible_buttons, { id = id, def = button_defs[id] })
            end
        end
    elseif custom_slot and type(custom_slot.order) == "table" and #custom_slot.order > 0 then
        local seen = {}
        for idx, id in ipairs(custom_slot.order) do
            if config["show_buttons_" .. ctx_key][id] and button_defs[id] then
                table.insert(visible_buttons, { id = id, def = button_defs[id] })
                seen[id] = true
            end
        end
        for idx, id in ipairs(config["button_order_" .. ctx_key]) do
            if (not seen[id]) and config["show_buttons_" .. ctx_key][id] and button_defs[id] then
                table.insert(visible_buttons, { id = id, def = button_defs[id] })
            end
        end
    else
        for idx, id in ipairs(config["button_order_" .. ctx_key]) do
            if config["show_buttons_" .. ctx_key][id] and button_defs[id] then
                table.insert(visible_buttons, { id = id, def = button_defs[id] })
            end
        end
    end

    local num_buttons      = #visible_buttons
    local ico_lvl          = tonumber(config.icon_scale_level) or 1
    local btn_size_map     = { [1] = 64, [2] = 68, [3] = 74, [4] = 84, [5] = 96 }
    local scale_map        = { [1] = 0.48, [2] = 0.62, [3] = 0.76, [4] = 0.90, [5] = 1.00 }
    local default_btn_size = Screen:scaleBySize(btn_size_map[ico_lvl] or 64)
    local icon_scale       = scale_map[ico_lvl] or 0.48
    local base_label_size = Font.sizemap and Font.sizemap["xx_smallinfofont"] or 18
    local user_level = config.label_size
    if user_level == "normal" or user_level == nil then user_level = 5 end
    if user_level == "small" then user_level = 3 end
    if user_level == "large" then user_level = 7 end
    if type(user_level) == "number" then
        base_label_size = base_label_size + (user_level - 5) * 2
    end
    local label_font = library_font.getFace(math.max(8, base_label_size))
    local normal_border   = 1

    local th = NeoTheme and NeoTheme.get() or nil
    local use_color_active = (th and th.is_color) or (NeoTheme and NeoTheme.isColorPack(config.icon_pack))

    local function makeActionButton(icon_name, label_text, active, dim, btn_size)
        local icon_size = math.min(math.max(12, btn_size - 4), math.floor(btn_size * icon_scale))
        local icon_path = resolveIconCached(icon_name)
        local should_invert = active and (not use_color_active)
        local icon_w = IconWidget:new{
            file   = icon_path or nil,
            icon   = (not icon_path) and icon_name or nil,
            width  = icon_size,
            height = icon_size,
            alpha  = not should_invert,
            dim    = dim or nil,
        }
        if should_invert then
            icon_w:_render()
            if icon_w._bb then
                local orig_bb = icon_w._bb
                local bb_copy = orig_bb:copy()
                bb_copy:invertRect(0, 0, bb_copy:getWidth(), bb_copy:getHeight())
                if icon_w._bb_disposable then
                    orig_bb:free()
                end
                icon_w._bb = bb_copy
                icon_w._bb_disposable = true
            end
        end
        
        local border = active and (use_color_active and Screen:scaleBySize(2) or 0) or normal_border
        local border_c = active and ((th and th.accent_color) or Blitbuffer.COLOR_BLACK)
            or ((th and th.border_color) or Blitbuffer.COLOR_DARK_GRAY)
        local bg
        if active then
            bg = use_color_active and ((th and th.dim_bg) or Blitbuffer.COLOR_LIGHT_GRAY)
                or ((th and th.accent_color) or Blitbuffer.COLOR_BLACK)
        elseif dim then
            bg = (th and th.dim_bg) or Blitbuffer.COLOR_LIGHT_GRAY
        else
            bg = (th and th.card_bg) or Blitbuffer.COLOR_WHITE
        end
        local corner_r = math.floor(btn_size / 2)

        if config.button_style == "rounded_square" then
            corner_r = (th and th.btn_radius) or math.floor(btn_size / 4)
        elseif config.button_style == "borderless" then
            if not active then
                border = 0
                bg = nil
            end
        end

        local circle = FrameContainer:new{
            width      = btn_size,
            height     = btn_size,
            radius     = corner_r,
            bordersize = border,
            bordercolor= border_c,
            color      = border_c,
            background = bg,
            padding    = 0,
            CenterContainer:new{
                dimen = Geom:new{
                    w = btn_size - border * 2,
                    h = btn_size - border * 2,
                },
                icon_w,
            },
        }
        local label_w = nil
        if config.label_size ~= "hidden" then
            label_w = TextWidget:new{
                text      = label_text,
                face      = label_font,
                fgcolor   = (th and th.text_color) or Blitbuffer.COLOR_BLACK,
                max_width = btn_size + Screen:scaleBySize(4),
            }
        end
        local group = VerticalGroup:new{
            align = "center",
            circle,
            label_w and VerticalSpan:new{ width = Screen:scaleBySize(2) } or nil,
            label_w,
        }
        return group, circle
    end

    local main_cols_est = math.max(3, math.min(10, tonumber(config.button_items_per_row) or 8))
    local main_gap_est  = (main_cols_est >= 9) and Screen:scaleBySize(4) or Screen:scaleBySize(6)
    local main_btn_size_est = math.min(
        default_btn_size,
        math.max(Screen:scaleBySize(32), math.floor((inner_width - main_gap_est * (main_cols_est - 1)) / main_cols_est))
    )

    local function makeRowGroup(row_entries, forced_btn_size)
        local row_group = HorizontalGroup:new{ align = "center" }
        local n = #row_entries
        if n > 0 then
            local btn_size = forced_btn_size or default_btn_size
            if n * btn_size > inner_width then
                btn_size = math.max(Screen:scaleBySize(32), math.floor(inner_width / n))
            end
            local btn_gap = math.max(0, math.floor(
                (inner_width - n * btn_size) / math.max(n - 1, 1)
            ))
            for i, entry in ipairs(row_entries) do
                local def        = entry.def
                local label_text = (config.custom_builtin_labels and config.custom_builtin_labels[entry.id]) or (def.label_func and def.label_func()) or def.label
                local active     = def.active_func   and def.active_func(touch_menu) or false
                local disabled   = def.disabled_func and def.disabled_func() or false
                local icon_name   = (config.custom_builtin_icons and config.custom_builtin_icons[entry.id]) or def.icon
                local btn_widget, btn_circle = makeActionButton(
                    icon_name, label_text, active and not disabled, disabled, btn_size
                )
                table.insert(refs.buttons, {
                    widget       = btn_widget,
                    circle       = btn_circle,
                    callback     = not disabled and function() def.callback(touch_menu) end or nil,
                    hold_callback= def.hold_callback and function() def.hold_callback(touch_menu) end or nil,
                })
                table.insert(refs.button_layout_row, btn_circle)
                table.insert(row_group, btn_widget)
                if i < n and btn_gap > 0 then
                    table.insert(row_group, HorizontalSpan:new{ width = btn_gap })
                end
            end
        end
        return row_group
    end

    local row_entries = {}
    local current_entries = {}
    for i, entry in ipairs(visible_buttons) do
        table.insert(current_entries, entry)
        if #current_entries == (config.button_items_per_row or 8) then
            table.insert(row_entries, current_entries)
            current_entries = {}
        end
    end
    if #current_entries > 0 then
        table.insert(row_entries, current_entries)
    end
    
    local active_layout = in_edit_mode and edit_st.base_layout
        or (custom_slot and custom_slot.base_layout)
        or raw_layout
    if active_layout:match("^custom_") then active_layout = "classic" end
    local is_vgrid_sliders = (config.slider_layout == "vertical_grid")
    local has_any_widget = false
    if type(config.enabled_widgets) == "table" then
        for _k, v in pairs(config.enabled_widgets) do
            if v then has_any_widget = true; break end
        end
    end
    local is_custom_layout = ((active_layout ~= "classic") or in_edit_mode or custom_slot ~= nil or is_vgrid_sliders or has_any_widget) and (NeoLayouts ~= nil)

    local row_groups = {}
    if not is_custom_layout then
        for idx, entries in ipairs(row_entries) do
            table.insert(row_groups, makeRowGroup(entries))
        end
    end

    local medium_size     = Font.sizemap and Font.sizemap["ffont"] or 24
    local medium_font     = library_font.getFace(medium_size)
    local small_btn_size  = Screen:scaleBySize(14)
    local small_btn_width = Screen:scaleBySize(56)
    local slider_gap      = Screen:scaleBySize(4)
    local cap_label_w     = Screen:scaleBySize(28)   -- matches cap_font text
    local show_min_max = (config.show_minmax_buttons == true or config.show_minmax_buttons == nil)
    local slider_width    = inner_width
                            - 2 * small_btn_width   -- minus/plus buttons
                            - 2 * slider_gap        -- gaps beside slider
    if show_min_max then
        slider_width = slider_width - 2 * cap_label_w - 2 * Screen:scaleBySize(2)
    end
    local show_parent     = touch_menu.show_parent

    -- Compute one shared prefix width for Brightness & Warmth so compact rows align pixel-for-pixel
    local compact_face = (NeoTheme and NeoTheme.getFace) and NeoTheme.getFace(15) or medium_font
    local b_lbl_sample = TextWidget:new{ text = _("Brightness"), face = compact_face, bold = true }
    local w_lbl_sample = TextWidget:new{ text = _("Warmth"), face = compact_face, bold = true }
    local compact_prefix_w = math.min(
        Screen:scaleBySize(104),
        math.max(b_lbl_sample:getSize().w, w_lbl_sample:getSize().w) + Screen:scaleBySize(6)
    )
    b_lbl_sample:free()
    w_lbl_sample:free()

    local valid_slider_styles = {
        neo = true, progress_bar = true, fluid_pill = true, outline = true,
        fader = true, stepped_bars = true, notched = true,
    }
    local eff_slider_style = valid_slider_styles[config.slider_style] and config.slider_style or "neo"

    local slider_opts = {
        inner_width      = inner_width,
        slider_width     = slider_width,
        show_min_max     = show_min_max,
        small_btn_width  = small_btn_width,
        slider_gap       = slider_gap,
        medium_font      = medium_font,
        small_btn_size   = small_btn_size,
        cap_label_w      = cap_label_w,
        compact_prefix_w = compact_prefix_w,
        powerd           = powerd,
        slider_style     = eff_slider_style,
        slider_layout    = config.slider_layout or "normal",
        refs             = refs,
    }

    -- Hide horizontal sliders while live edit mode or vertical grid slider mode is active
    local hide_sliders = in_edit_mode or is_vgrid_sliders
    local use_single_light_switch = (not hide_sliders)
        and CombinedSlider ~= nil
        and Device:hasFrontlight()
        and Device:hasNaturalLight()
        and config.show_frontlight
        and config.show_warmth
        and config.light_slider_mode == "single"

    local fl_group = VerticalGroup:new{ align = "center" }
    local warmth_group = VerticalGroup:new{ align = "center" }
    if use_single_light_switch then
        fl_group = CombinedSlider.build(touch_menu, slider_opts, config, saveConfig)
    else
        if (not hide_sliders) and config.show_frontlight and Device:hasFrontlight() then
            fl_group = build_brightness_slider(touch_menu, slider_opts)
        end
        if (not hide_sliders) and config.show_warmth and Device:hasNaturalLight() then
            warmth_group = build_warmth_slider(touch_menu, slider_opts)
        end
    end

    local fav_row_groups = {}
    local active_fg_id = touch_menu.neo_active_favorite_group
    if active_fg_id then
        local fg = nil
        for idx, group in ipairs(config.favorite_groups or {}) do
            if group.id == active_fg_id then
                fg = group
                break
            end
        end
        if fg and fg.buttons then
            local fav_visible = {}
            for idx, id in ipairs(fg.buttons) do
                if button_defs[id] then
                    table.insert(fav_visible, { id = id, def = button_defs[id] })
                end
            end
            
            local fav_row_entries = {}
            local current_entries = {}
            for i, entry in ipairs(fav_visible) do
                table.insert(current_entries, entry)
                if #current_entries == (config.fav_button_items_per_row or 8) then
                    table.insert(fav_row_entries, current_entries)
                    current_entries = {}
                end
            end
            if #current_entries > 0 then
                table.insert(fav_row_entries, current_entries)
            end
            for idx, entries in ipairs(fav_row_entries) do
                table.insert(fav_row_groups, makeRowGroup(entries, main_btn_size_est))
            end
        end
    end

    local function buildLiveEditBar()
        if not in_edit_mode or not NeoEditBar then return nil end
        return NeoEditBar.build({
            touch_menu     = touch_menu,
            edit_st        = edit_st,
            config         = config,
            ctx_key        = ctx_key,
            button_defs    = button_defs,
            refs           = refs,
            theme          = th,
            panel_width    = panel_width,
            inner_width    = inner_width,
            has_any_widget = has_any_widget,
            saveConfig     = saveConfig,
        })
    end

    local function appendStandardSlidersOrFav(target_panel)
        if in_edit_mode then
            local ebar = buildLiveEditBar()
            if ebar then
                table.insert(target_panel, VerticalSpan:new{ width = Screen:scaleBySize(4) })
                table.insert(target_panel, ebar)
            end
            return
        end
        if #fav_row_groups > 0 then
            table.insert(target_panel, VerticalSpan:new{ width = Screen:scaleBySize(8) })
            local active_fg_obj = nil
            for _i, g in ipairs(config.favorite_groups or {}) do
                if g.id == active_fg_id then active_fg_obj = g; break end
            end
            local fav_style = config.favorite_view_style or "dock"
            local fav_widget = NeoFavoritesUI and NeoFavoritesUI.buildInline and NeoFavoritesUI.buildInline(fav_style, {
                fav_row_groups = fav_row_groups,
                panel_width    = panel_width,
                inner_width    = inner_width,
                theme          = th,
                active_fg      = active_fg_obj,
                all_groups     = config.favorite_groups or {},
                touch_menu     = touch_menu,
                refs           = refs,
            })
            if fav_widget then
                table.insert(target_panel, fav_widget)
            end
        else
            if #fl_group > 0 then table.insert(target_panel, fl_group) end
            if #warmth_group > 0 then table.insert(target_panel, warmth_group) end
        end
    end

    -- Built-in 7 themes stay 100% PURE (empty wide/group/groups); ONLY live edit mode or custom_1..5 slots use custom settings!
    local eff_wide   = in_edit_mode and edit_st.wide
        or (custom_slot and custom_slot.wide)
        or ((is_vgrid_sliders or has_any_widget) and config.vslider_wide)
        or {}
    local eff_tall   = in_edit_mode and (edit_st.tall or {})
        or (custom_slot and custom_slot.tall)
        or (is_vgrid_sliders and config.vslider_tall)
        or {}
    local eff_group  = in_edit_mode and edit_st.group  or (custom_slot and custom_slot.group)  or {}
    local eff_groups = in_edit_mode and edit_st.groups or (custom_slot and custom_slot.groups) or {}
    local eff_gpos   = in_edit_mode and edit_st.grid_pos
        or (custom_slot and custom_slot.grid_pos)
        or ((is_vgrid_sliders or has_any_widget) and config.vslider_grid_pos)
        or nil

    refs.grid_cells = {}
    refs.widget_taps = {}
    refs.widget_swipes = {}
    if is_custom_layout then
        local custom_panel = NeoLayouts.buildPanel(active_layout, {
            theme              = th or {
                window_bg = Blitbuffer.COLOR_WHITE,
                card_bg = Blitbuffer.COLOR_GRAY_E,
                accent_color = Blitbuffer.COLOR_BLACK,
                accent_text = Blitbuffer.COLOR_WHITE,
                border_color = Blitbuffer.COLOR_DARK_GRAY,
                subtle_border = Blitbuffer.COLOR_LIGHT_GRAY,
                text_color = Blitbuffer.COLOR_BLACK,
                dim_bg = Blitbuffer.COLOR_LIGHT_GRAY,
            },
            use_color_active   = use_color_active,
            panel_width        = panel_width,
            inner_width        = inner_width,
            items_per_row      = config.button_items_per_row or 8,
            visible_buttons    = visible_buttons,
            wide_buttons       = eff_wide,
            tall_buttons       = eff_tall,
            group_buttons      = eff_group,
            groups             = eff_groups,
            grid_pos           = eff_gpos,
            edit_mode          = in_edit_mode,
            edit_selected_id   = in_edit_mode and edit_st.selected_id or nil,
            edit_group_draft   = (in_edit_mode and edit_st.group_mode) and edit_st.group_draft or nil,
            registerGridCell   = function(r, c, id, widget, span)
                table.insert(refs.grid_cells, { r = r, c = c, id = id, widget = widget, span = span or 1 })
            end,
            icon_scale         = icon_scale,
            default_btn_size   = default_btn_size,
            label_font         = label_font,
            hero_font          = library_font.getFace(math.max(14, base_label_size + 2)),
            show_labels        = (config.label_size ~= "hidden"),
            show_frontlight    = config.show_frontlight,
            show_warmth        = config.show_warmth,
            slider_layout      = config.slider_layout or "normal",
            vslider_style      = config.vslider_style or "ios_capsule",
            enabled_widgets    = config.enabled_widgets or {},
            touch_menu         = touch_menu,
            registerWidgetTap  = function(widget, cb)
                table.insert(refs.widget_taps, { widget = widget, callback = cb })
            end,
            registerWidgetSwipe = function(widget, cb)
                table.insert(refs.widget_swipes, { widget = widget, on_swipe = cb })
            end,
            has_fav_open       = (#fav_row_groups > 0),
            powerd             = powerd,
            show_parent        = touch_menu.show_parent,
            refs               = refs,
            resolveIcon        = resolveIconCached,
            getLabel           = function(entry)
                local def = entry.def
                return (config.custom_builtin_labels and config.custom_builtin_labels[entry.id]) or (def.label_func and def.label_func()) or def.label
            end,
            isActive           = function(entry)
                return entry.def.active_func and entry.def.active_func(touch_menu) or false
            end,
            isDisabled         = function(entry)
                return entry.def.disabled_func and entry.def.disabled_func() or false
            end,
            getIcon            = function(entry)
                return (config.custom_builtin_icons and config.custom_builtin_icons[entry.id]) or entry.def.icon
            end,
            registerButton     = function(widget, circle, def, disabled, btn_id)
                if in_edit_mode and btn_id then
                    table.insert(refs.buttons, {
                        widget = widget,
                        circle = circle,
                        callback = function()
                            if edit_st.group_mode then
                                edit_st.group_draft = edit_st.group_draft or {}
                                local found_i
                                for i, did in ipairs(edit_st.group_draft) do
                                    if did == btn_id then found_i = i; break end
                                end
                                if found_i then
                                    table.remove(edit_st.group_draft, found_i)
                                elseif #edit_st.group_draft < 6 then
                                    table.insert(edit_st.group_draft, btn_id)
                                else
                                    local InfoMessage = require("ui/widget/infomessage")
                                    UIManager:show(InfoMessage:new{ text = _("Max 6 buttons per group"), timeout = 1.2 })
                                end
                                edit_st.selected_id = (edit_st.selected_id == btn_id) and nil or btn_id
                                touch_menu:updateItems()
                                return
                            end
                            if edit_st.swap_mode and edit_st.selected_id and edit_st.selected_id ~= btn_id then
                                local id_a, id_b = edit_st.selected_id, btn_id
                                local i1, i2
                                for i, id in ipairs(edit_st.order) do
                                    if id == id_a then i1 = i end
                                    if id == id_b then i2 = i end
                                end
                                if i1 and i2 then
                                    edit_st.order[i1], edit_st.order[i2] = edit_st.order[i2], edit_st.order[i1]
                                end
                                if type(edit_st.groups) == "table" then
                                    local ga, ka, gb, kb
                                    for gi, g in ipairs(edit_st.groups) do
                                        for ki, gid in ipairs(g) do
                                            if gid == id_a then ga, ka = gi, ki end
                                            if gid == id_b then gb, kb = gi, ki end
                                        end
                                    end
                                    if ga and gb then
                                        edit_st.groups[ga][ka], edit_st.groups[gb][kb] = edit_st.groups[gb][kb], edit_st.groups[ga][ka]
                                    elseif ga then
                                        edit_st.groups[ga][ka] = id_b
                                    elseif gb then
                                        edit_st.groups[gb][kb] = id_a
                                    end
                                end
                                edit_st.swap_mode = false
                            end
                            edit_st.selected_id = (edit_st.selected_id == btn_id) and nil or btn_id
                            touch_menu:updateItems()
                        end,
                    })
                else
                    table.insert(refs.buttons, {
                        widget        = widget,
                        circle        = circle,
                        callback      = not disabled and function() def.callback(touch_menu) end or nil,
                        hold_callback = def.hold_callback and function() def.hold_callback(touch_menu) end or nil,
                    })
                end
                table.insert(refs.button_layout_row, circle)
            end,
            appendStandardSlidersOrFav = appendStandardSlidersOrFav,
        })
        if custom_panel then
            touch_menu._qs_refs = refs
            return custom_panel
        end
    end

    local panel = VerticalGroup:new{
        align = "center",
        VerticalSpan:new{ width = Screen:scaleBySize(8) },
    }


    for idx, r_group in ipairs(row_groups) do
        table.insert(panel, CenterContainer:new{
            dimen = Geom:new{ w = panel_width, h = r_group:getSize().h },
            r_group,
        })
        table.insert(panel, VerticalSpan:new{ width = Screen:scaleBySize(8) })
    end
    
    appendStandardSlidersOrFav(panel)

    touch_menu._qs_refs = refs
    touch_menu._qs_ctx_key = ctx_key
    return panel
end

local function cleanupPanelRefs(touch_menu)
    local refs = touch_menu and touch_menu._qs_refs
    if refs and refs.cleanups then
        for _i, fn in ipairs(refs.cleanups) do
            pcall(fn)
        end
        refs.cleanups = nil
    end
end

local function findGridCellAt(refs, pos)
    if not refs or not refs.grid_cells or not pos or not pos.x or not pos.y then return nil end
    local pad = Screen:scaleBySize(6)
    for _i, cell in ipairs(refs.grid_cells) do
        local d = cell.widget and cell.widget.dimen
        if d and d.x and d.y and d.w and d.h then
            if pos.x >= d.x - pad and pos.x <= d.x + d.w + pad
               and pos.y >= d.y - pad and pos.y <= d.y + d.h + pad then
                return cell
            end
        end
    end
    return nil
end

local function rebuildEditOrderFromGrid(edit_st)
    if not edit_st or type(edit_st.order) ~= "table" or type(edit_st.grid_pos) ~= "table" then return end
    local gp = edit_st.grid_pos
    local orig_idx = {}
    for i, id in ipairs(edit_st.order) do orig_idx[id] = i end
    table.sort(edit_st.order, function(a, b)
        local pa, pb = gp[a], gp[b]
        if pa and pb then
            if pa.r ~= pb.r then return pa.r < pb.r end
            if pa.c ~= pb.c then return pa.c < pb.c end
        elseif pa then
            return true
        elseif pb then
            return false
        end
        return (orig_idx[a] or 0) < (orig_idx[b] or 0)
    end)
end

local function applyGridDragOrDrop(touch_menu, src_id, target_cell)
    local edit_st = touch_menu and touch_menu._neo_edit
    if not edit_st or not edit_st.active or not src_id or not target_cell then return false end
    edit_st.grid_pos = edit_st.grid_pos or {}
    local cols = math.max(3, math.min(10, tonumber(config.button_items_per_row) or 8))
    local sp_v = edit_st.wide and edit_st.wide[src_id]
    local src_span = (sp_v == true) and 2 or math.max(1, math.min(cols, tonumber(sp_v) or 1))

    if not target_cell.id then
        -- Drop into an empty grid cell!
        local tc = math.min(target_cell.c, math.max(1, cols - src_span + 1))
        local tr = target_cell.r
        local item_rsp = (src_id == "__vsl_brightness" or src_id == "__vsl_warmth")
            and math.max(2, math.min(4, tonumber(edit_st.tall and edit_st.tall[src_id]) or 3))
            or math.max(1, math.min(3, tonumber(edit_st.tall and edit_st.tall[src_id]) or 1))
        if item_rsp > 1 then
            tr = math.max(1, math.min(math.max(1, 4 - item_rsp + 1), tr))
        end
        edit_st.grid_pos[src_id] = { r = tr, c = tc }
        rebuildEditOrderFromGrid(edit_st)
        edit_st.selected_id = src_id
        touch_menu:updateItems()
        return true
    elseif target_cell.id ~= src_id then
        -- Swap positions with target button!
        local dst_id = target_cell.id
        local old_src = edit_st.grid_pos[src_id]
        local old_dst = edit_st.grid_pos[dst_id] or { r = target_cell.r, c = target_cell.c }
        if old_src then
            edit_st.grid_pos[src_id] = { r = old_dst.r, c = old_dst.c }
            edit_st.grid_pos[dst_id] = { r = old_src.r, c = old_src.c }
        else
            edit_st.grid_pos[src_id] = { r = old_dst.r, c = old_dst.c }
        end
        -- Also swap in flat order list so both representations stay aligned
        local si, di
        for i, id in ipairs(edit_st.order or {}) do
            if id == src_id then si = i elseif id == dst_id then di = i end
        end
        if si and di then
            edit_st.order[si], edit_st.order[di] = edit_st.order[di], edit_st.order[si]
        end
        rebuildEditOrderFromGrid(edit_st)
        edit_st.selected_id = src_id
        touch_menu:updateItems()
        return true
    end
    return false
end

local function handlePanelGesture(touch_menu, ges, is_hold)
    local refs = touch_menu._qs_refs
    if not refs then return false end

    if not is_hold then
        for idx, sr in ipairs(refs.sliders or {}) do
            if sr.slider:handleTap(ges) then return true end
        end
        for idx, wt in ipairs(refs.widget_taps or {}) do
            local d = wt.widget and wt.widget.dimen
            if d and ges and ges.pos and ges.pos:intersectWith(d) then
                if wt.callback then wt.callback(ges) end
                return true
            end
        end
    end

    for idx, btn_ref in ipairs(refs.buttons) do
        local hit = (btn_ref.widget and btn_ref.widget.dimen and ges.pos:intersectWith(btn_ref.widget.dimen))
                 or (btn_ref.circle and btn_ref.circle.dimen and ges.pos:intersectWith(btn_ref.circle.dimen))
        if hit then
            if is_hold and btn_ref.hold_callback then
                btn_ref.hold_callback()
                return true
            elseif not is_hold and btn_ref.callback then
                btn_ref.callback()
                return true
            end
            return true  -- swallow
        end
    end

    -- In Edit Mode: tapping an empty "+" grid cell either moves the selected item there OR opens "+ Add Icon" if nothing is selected
    local edit_st = touch_menu._neo_edit
    if (not is_hold) and edit_st and edit_st.active and ges and ges.pos then
        local cell = findGridCellAt(refs, ges.pos)
        if cell and not cell.id then
            if edit_st.selected_id then
                return applyGridDragOrDrop(touch_menu, edit_st.selected_id, cell)
            else
                local in_ord = {}
                for _i, oid in ipairs(edit_st.order or {}) do in_ord[oid] = true end
                local hidden_rows = {}
                local add_bd
                local ButtonDialog = require("ui/widget/buttondialog")
                local ctx_key = touch_menu._neo_edit_ctx_key or (touch_menu._qs_ctx_key or "fm")
                local full_order = config["button_order_" .. ctx_key] or config.button_order_fm or {}
                for _i, bid in ipairs(full_order) do
                    if not in_ord[bid] and button_defs[bid] then
                        local b_id = bid
                        local lbl = (config.custom_builtin_labels and config.custom_builtin_labels[b_id])
                            or (button_defs[b_id].label_func and button_defs[b_id].label_func())
                            or button_defs[b_id].label or b_id
                        table.insert(hidden_rows, { {
                            text = "+ " .. lbl,
                            callback = function()
                                UIManager:close(add_bd)
                                edit_st.order = edit_st.order or {}
                                table.insert(edit_st.order, b_id)
                                edit_st.grid_pos = edit_st.grid_pos or {}
                                edit_st.grid_pos[b_id] = { r = cell.r, c = cell.c }
                                edit_st.selected_id = b_id
                                touch_menu:updateItems()
                            end,
                        } })
                    end
                end
                if #hidden_rows == 0 then
                    local InfoMessage = require("ui/widget/infomessage")
                    UIManager:show(InfoMessage:new{ text = _("All buttons are already on the panel."), timeout = 1.5 })
                    return true
                end
                table.insert(hidden_rows, { {
                    text = _("Cancel"),
                    callback = function() UIManager:close(add_bd) end,
                } })
                add_bd = ButtonDialog:new{
                    modal = false,
                    title = _("Add Icon to Slot"),
                    buttons = hidden_rows,
                }
                UIManager:show(add_bd)
                return true
            end
        end
    end
    return false
end


local function getMaxButtons()
    return 4 * (config.button_items_per_row or 8)
end

local function countEnabledButtons()
    local n = 0
    for idx, v in pairs(config["show_buttons_" .. _editing_profile]) do
        if v then n = n + 1 end
    end
    return n
end

local function iconShortName(name)
    if not name then return "" end
    return name:gsub("^quick_", ""):gsub("^tab_", ""):gsub("^lookup_", "")
end

local _cached_dispatcher_actions = nil
local function scanDispatcherActions()
    if _cached_dispatcher_actions then
        return _cached_dispatcher_actions
    end
    local ok_d, Dispatcher = pcall(require, "dispatcher")
    if not ok_d or not Dispatcher then return {} end
    pcall(function() Dispatcher:init() end)
    local settingsList, dispatcher_menu_order
    pcall(function()
        local fn_idx = 1
        while true do
            local name, val = debug.getupvalue(Dispatcher.registerAction, fn_idx)
            if not name then break end
            if name == "settingsList"          then settingsList          = val end
            if name == "dispatcher_menu_order" then dispatcher_menu_order = val end
            fn_idx = fn_idx + 1
        end
    end)
    if type(settingsList) ~= "table" then return {} end
    local order = (type(dispatcher_menu_order) == "table" and dispatcher_menu_order)
        or (function()
            local t = {}
            for k in pairs(settingsList) do t[#t+1] = k end
            table.sort(t)
            return t
        end)()
    local results = {}
    for _i, action_id in ipairs(order) do
        local def = settingsList[action_id]
        if type(def) == "table" and def.title and def.category == "none"
                and (def.condition == nil or def.condition == true) then
            results[#results + 1] = { id = action_id, title = tostring(def.title) }
        end
    end
    table.sort(results, function(a, b) return a.title < b.title end)
    _cached_dispatcher_actions = results
    return results
end


local function saveConfigAndRefresh()
    saveConfig()
end

local function addButtonToAllProfiles(btn_id, visible_in_editing)
    for _i, prof in ipairs({ "reader", "home" }) do
        local bo_key = "button_order_" .. prof
        local sb_key = "show_buttons_" .. prof
        config[bo_key] = config[bo_key] or {}
        config[sb_key] = config[sb_key] or {}
        local exists = false
        for _i, id in ipairs(config[bo_key]) do
            if id == btn_id then exists = true; break end
        end
        if not exists then table.insert(config[bo_key], btn_id) end
        if prof == _editing_profile then
            config[sb_key][btn_id] = (visible_in_editing ~= false)
        elseif config[sb_key][btn_id] == nil then
            config[sb_key][btn_id] = false
        end
    end
end

local function removeButtonFromAllProfiles(btn_id)
    for _i, prof in ipairs({ "reader", "home" }) do
        local bo_key = "button_order_" .. prof
        local sb_key = "show_buttons_" .. prof
        if config[sb_key] then config[sb_key][btn_id] = nil end
        if config[bo_key] then
            local new_order = {}
            for _i, id in ipairs(config[bo_key]) do
                if id ~= btn_id then table.insert(new_order, id) end
            end
            config[bo_key] = new_order
        end
    end
end

local buildCustomButtonsList

local function buildCustomButtonSubItems(cb)
    if not config_backup then config_backup = deepcopy(config) end
    local T = require("ffi/util").template
    local InfoMessage = require("ui/widget/infomessage")
    local items = {}

    table.insert(items, {
        text = C_("✓ Save changes"),
        separator = true,
        keep_menu_open = true,
        callback = function(tm)
            config_backup = nil
            saveConfigAndRefresh()
            UIManager:show(InfoMessage:new{
                text    = C_("Saved!"),
                timeout = 1.2,
            })
            if tm and tm.item_table_stack and #tm.item_table_stack > 0 then
                table.remove(tm.item_table_stack)
                tm.item_table = buildCustomButtonsList()
                tm:updateItems(1)
            elseif tm and tm.updateItems then
                tm:updateItems(tm.page or 1)
            end
        end,
    })
    table.insert(items, {
        text = C_("← Discard"),
        separator = true,
        keep_menu_open = true,
        callback = function(tm)
            if config_backup then
                config = deepcopy(config_backup)
                config_backup = nil
                saveConfig()
            end
            if tm and tm.item_table_stack and #tm.item_table_stack > 0 then
                table.remove(tm.item_table_stack)
                tm.item_table = buildCustomButtonsList()
                tm:updateItems(1)
            elseif tm and tm.updateItems then
                tm.item_table = buildCustomButtonsList()
                tm:updateItems(1)
            end
        end,
    })

    local ok_disp, Disp = pcall(require, "dispatcher")
    if ok_disp and Disp then
        table.insert(items, {
            text_func = function()
                local txt = C_("Action: None")
                if cb.action and next(cb.action) then
                    if cb.action.neo_menu_path then
                        -- Show the last element of the captured path as action name
                        local path = cb.action.neo_menu_path
                        local label = path[#path] or "?"
                        local arrow = cb.action.neo_is_submenu and " ▶" or ""
                        txt = T(C_("Action: %1"), _("Menu: ") .. label .. arrow)
                    else
                        txt = T(C_("Action: %1"), Disp:menuTextFunc(cb.action))
                    end
                end
                return txt
            end,
            sub_item_table_func = function()
                local sub = {}
                
                table.insert(sub, {
                    text = _("Select from KOReader menu (Capture Mode)"),
                    callback = function(tm)
                        NeoCaptureState.cb = cb
                        NeoCaptureState.path = {}
                        NeoCaptureState.active = true
                        tm:closeMenu()
                        if NeoQuickSettings and NeoQuickSettings.closeMenu then
                            NeoQuickSettings:closeMenu()
                        end
                        local main_ui = getMainUI()
                        if main_ui and main_ui.menu and main_ui.menu.onShowMenu then
                            UIManager:scheduleIn(0.5, function()
                                main_ui.menu:onShowMenu()
                            end)
                        end
                        local InfoMessage = require("ui/widget/infomessage")
                        UIManager:show(InfoMessage:new{ text = _("Navigate to your desired option and Long Press it!"), timeout = 4 })
                    end,
                })

                table.insert(sub, {
                    text = C_("Categorized (KOReader native)"),
                    sub_item_table_func = function()
                        local dispatch_items = {}
                        local caller = setmetatable({}, {
                            __newindex = function(t, k, v)
                                if k == "updated" and v then
                                    _button_defs_dirty = true
                                else
                                    rawset(t, k, v)
                                end
                            end,
                            __index = function() return nil end,
                        })
                        Disp:addSubMenu(caller, dispatch_items, cb, "action")
                        return dispatch_items
                    end,
                    keep_menu_open = true,
                })
                
                local sys_actions = scanDispatcherActions()
                if #sys_actions > 0 then
                    local sys_items = {}
                    for idx, a in ipairs(sys_actions) do
                        table.insert(sys_items, {
                            text = a.title,
                            checked_func = function()
                                return cb.action and cb.action[a.id] == true
                            end,
                            callback = function()
                                cb.action = { [a.id] = true }
                                local InfoMessage = require("ui/widget/infomessage")
                                UIManager:show(InfoMessage:new{ text = C_("Saved!"), timeout = 1 })
                            end,
                        })
                    end
                    table.insert(sub, {
                        text = C_("System Actions (SimpleUI style)"),
                        sub_item_table = sys_items,
                        keep_menu_open = true,
                    })
                end
                
                table.insert(sub, {
                    text = C_("Clear action"),
                    separator = true,
                    callback = function()
                        cb.action = nil
                        local InfoMessage = require("ui/widget/infomessage")
                        UIManager:show(InfoMessage:new{ text = C_("Action cleared!"), timeout = 1 })
                    end,
                })
                
                return sub
            end,
            keep_menu_open = true,
        })
    end

    table.insert(items, {
        text_func = function()
            return T(C_("Icon: %1"), iconShortName(cb.icon or ("button")))
        end,
        keep_menu_open = true,
        callback = function(tm)
            if showIconPickerDialog and _plugin_root then
                local icon_list = utils.getIconPickerList(_plugin_root)
                if #icon_list > 0 then
                    showIconPickerDialog(_plugin_root, icon_list, cb.icon, function(name)
                        cb.icon = name
                        if tm and tm.updateItems then tm:updateItems(tm.page or 1) end
                    end)
                    return
                end
            end
            UIManager:show(require("ui/widget/infomessage"):new{
                text = (icon_picker_err ~= "") and ("Error: " .. icon_picker_err) or C_("No icons found."), timeout = 5,
            })
        end,
    })
    table.insert(items, {
        text_func = function()
            local lbl = (cb.label and cb.label ~= "") and cb.label or C_("(auto)")
            return T(C_("Label: %1"), lbl)
        end,
        keep_menu_open = true,
        callback = function(tm)
            local InputDialog = require("ui/widget/inputdialog")
            local dialog
            dialog = InputDialog:new{
                title       = C_("Button label"),
                input       = cb.label or "",
                input_hint  = C_("Leave empty to use action title"),
                buttons = {{
                    { text = C_("Cancel"), callback = function() UIManager:close(dialog) end },
                    {
                        text = C_("Set"),
                        is_enter_default = true,
                        callback = function()
                            local txt = dialog:getInputText()
                            cb.label = (txt and txt ~= "") and txt or nil
                            saveConfig()
                            registerCustomButtonDispatcher(cb)
                            UIManager:close(dialog)
                            if tm and tm.updateItems then tm:updateItems(tm.page or 1) end
                        end,
                    },
                }},
            }
            UIManager:show(dialog)
            dialog:onShowKeyboard()
        end,
    })

    table.insert(items, {
        text = _("Visible in Quick Settings"),
        checked_func = function() return config["show_buttons_" .. _editing_profile][cb.id] == true end,
        ios_toggle = true,
        keep_menu_open = true,
        callback = function(tm)
            config["show_buttons_" .. _editing_profile][cb.id] = not config["show_buttons_" .. _editing_profile][cb.id]
            _button_defs_dirty = true
            if tm and tm.updateItems then tm:updateItems(tm.page or 1) end
        end,
    })

    table.insert(items, {
        text = C_("Export to SimpleUI"),
        separator = true,
        keep_menu_open = true,
        callback = function(tm)
            local InfoMessage = require("ui/widget/infomessage")
            if type(cb.action) ~= "table" or not next(cb.action) then
                UIManager:show(InfoMessage:new{ text = _("Please assign an action to this button first."), timeout = 2 })
                return
            end
            local ok, SUIConfig = pcall(require, "infra/sui_config")
            if not ok then ok, SUIConfig = pcall(require, "sui_config") end
            if ok and SUIConfig then
                local new_id = SUIConfig.nextCustomQAId()
                local list = SUIConfig.getCustomQAList()
                table.insert(list, new_id)
                SUIConfig.saveCustomQAList(list)
                
                -- Resolve a guaranteed-valid KOReader Dispatcher action ID for SimpleUI.
                -- Captured menu items (neo_menu_path) or multi-key actions get a dedicated
                -- Neo Dispatcher action (neo_qs_cb_<id>) so SimpleUI never fails with an unknown action!
                local META_KEYS = {
                    type = true,
                    neo_menu_path = true,
                    neo_is_submenu = true,
                    settings_order = true,
                    arg = true,
                }
                local da_action = nil
                if cb.action.neo_menu_path then
                    da_action = registerCustomButtonDispatcher(cb)
                else
                    local native_keys = {}
                    for k, v in pairs(cb.action) do
                        if v and not META_KEYS[k] and type(k) == "string" then
                            table.insert(native_keys, k)
                        end
                    end
                    if #native_keys == 1 and cb.action[native_keys[1]] == true then
                        da_action = native_keys[1]
                    else
                        da_action = registerCustomButtonDispatcher(cb)
                    end
                end
                
                local final_label = cb.label
                if not final_label or final_label == "" then
                    if cb.action.neo_menu_path then
                        final_label = cb.action.neo_menu_path[#cb.action.neo_menu_path]
                    elseif cb.action and next(cb.action) then
                        local ok_d, Disp = pcall(require, "dispatcher")
                        if ok_d then final_label = Disp:menuTextFunc(cb.action) end
                    end
                end
                if not final_label or final_label == "" then final_label = C_("Exported Action") end
                
                local final_icon = cb.icon
                if final_icon then
                    local ok_qa, QA = pcall(require, "features/sui_quickactions")
                    if not ok_qa then ok_qa, QA = pcall(require, "sui_quickactions") end
                    if ok_qa and QA and QA.getIconsDir then
                        local dest_dir = QA.getIconsDir()
                        local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
                        if ok_lfs and lfs and lfs.attributes(dest_dir, "mode") == "directory" then
                            local src_path = resolveIconCached(final_icon) or final_icon
                            if not string.find(src_path, "/") then
                                src_path = utils.resolveIcon(_icons_dir, final_icon)
                            end
                            if src_path and lfs.attributes(src_path, "mode") == "file" then
                                local fname = src_path:match("([^/]+)$") or final_icon
                                if not fname:match("%.svg$") and not fname:match("%.png$") then
                                    fname = fname .. ".svg"
                                end
                                local dest_path = dest_dir .. "/" .. fname
                                local f_in = io.open(src_path, "rb")
                                if f_in then
                                    local content = f_in:read("*a")
                                    f_in:close()
                                    local f_out = io.open(dest_path, "wb")
                                    if f_out then
                                        f_out:write(content)
                                        f_out:close()
                                        final_icon = dest_path
                                    end
                                end
                            end
                        end
                    end
                end
                
                SUIConfig.saveCustomQAConfig(new_id, final_label, nil, nil, final_icon, nil, nil, da_action)
                saveConfig()
                
                local ok_qa, QA = pcall(require, "features/sui_quickactions")
                if not ok_qa then ok_qa, QA = pcall(require, "sui_quickactions") end
                if ok_qa and QA and QA.invalidateCustomQACache then QA.invalidateCustomQACache() end
                
                local plugin = package.loaded["simpleui"]
                if plugin and plugin._rebuildAllNavbars then plugin:_rebuildAllNavbars() end
                
                local ok_hs, HS = pcall(require, "screens/sui_homescreen")
                if not ok_hs then ok_hs, HS = pcall(require, "sui_homescreen") end
                if ok_hs and HS and HS._instance and type(HS._instance._refreshImmediate) == "function" then HS._instance:_refreshImmediate(false) end

                UIManager:show(InfoMessage:new{ text = C_("Successfully exported to SimpleUI!"), timeout = 2 })
            else
                UIManager:show(InfoMessage:new{ text = C_("SimpleUI plugin not found or not active."), timeout = 2 })
            end
        end,
    })

    table.insert(items, {
        text = _("Convert to Fixed Button"),
        separator = true,
        callback = function(tm)
            local ConfirmBox = require("ui/widget/confirmbox")
            UIManager:show(ConfirmBox:new{
                            text = _("Are you sure you want to convert this custom button to a fixed button?\n\nIt will be moved from the custom buttons menu to the fixed buttons list."),
                ok_text = C_("Yes"),
                cancel_text = C_("Cancel"),
                ok_callback = function()
                    table.insert(config.user_builtin_buttons, cb)
                    local new_customs = {}
                    for idx, cbtn in ipairs(config.custom_buttons) do
                        if cbtn.id ~= cb.id then table.insert(new_customs, cbtn) end
                    end
                    config.custom_buttons = new_customs
                    
                    local new_order = {}
                    for idx, id in ipairs(config["button_order_" .. _editing_profile]) do
                        if id ~= cb.id then table.insert(new_order, id) end
                    end
                    table.insert(new_order, cb.id)
                    config["button_order_" .. _editing_profile] = new_order
                    
                    saveConfigAndRefresh()
                end,
            })
        end,
    })

    table.insert(items, {
        text      = C_("Remove this button"),
        separator = true,
        keep_menu_open = true,
        callback = function(tm)
            config_backup = nil
            for i = #config.custom_buttons, 1, -1 do
                if config.custom_buttons[i].id == cb.id then
                    table.remove(config.custom_buttons, i)
                    break
                end
            end
            removeButtonFromAllProfiles(cb.id)
            button_defs[cb.id] = nil
            saveConfig()
            UIManager:show(require("ui/widget/infomessage"):new{
                text = C_("Button removed."), timeout = 2,
            })
            if tm and tm.item_table_stack and #tm.item_table_stack > 0 then
                tm.item_table_stack[#tm.item_table_stack] = buildCustomButtonsList()
            end
            if tm and tm.backToUpperMenu then tm:backToUpperMenu() end
        end,
    })

    return items
end

local buildFavoriteGroupEditor
local buildFavoriteGroupsManager

buildFavoriteGroupEditor = function(fg)
    if not config_backup then config_backup = deepcopy(config) end
    local items = {}
    local InputDialog = require("ui/widget/inputdialog")
    local InfoMessage = require("ui/widget/infomessage")
    table.insert(items, {
        text = _("✓ Save changes"),
        separator = true,
        keep_menu_open = true,
        callback = function(tm)
            config_backup = nil
            saveConfigAndRefresh()
            UIManager:show(InfoMessage:new{
                text    = _("Saved!"),
                timeout = 1.2,
            })
            if tm and tm.item_table_stack and #tm.item_table_stack > 0 then
                table.remove(tm.item_table_stack)
                tm.item_table = buildFavoriteGroupsManager()
                tm:updateItems(1)
            elseif tm and tm.updateItems then
                tm:updateItems(tm.page or 1)
            end
        end,
    })
    table.insert(items, {
        text = _("← Discard"),
        separator = true,
        keep_menu_open = true,
        callback = function(tm)
            if config_backup then
                config = deepcopy(config_backup)
                config_backup = nil
                saveConfig()
            end
            if tm and tm.item_table_stack and #tm.item_table_stack > 0 then
                table.remove(tm.item_table_stack)
                tm.item_table = buildFavoriteGroupsManager()
                tm:updateItems(1)
            elseif tm and tm.updateItems then
                tm.item_table = buildFavoriteGroupsManager()
                tm:updateItems(1)
            end
        end,
    })

    
    table.insert(items, {
        text_func = function() return _("Name: ") .. (fg.label or C_("Favorite")) end,
        keep_menu_open = true,
        callback = function(tm)
            local dialog
            dialog = InputDialog:new{
                title = _("Enter Button Name"),
                input = fg.label or "",
                buttons = {{
                    {
                        text = C_("Cancel"),
                        id = "close",
                        callback = function() UIManager:close(dialog) end,
                    },
                    {
                        text = C_("Save"),
                        callback = function()
                            fg.label = dialog:getInputText()
                            if tm and tm.updateItems then tm:updateItems(tm.page or 1) end
                            UIManager:close(dialog)
                        end,
                    },
                }},
            }
            UIManager:show(dialog)
            dialog:onShowKeyboard()
        end,
    })



    table.insert(items, {
        text_func = function() return _("Icon: ") .. (fg.icon or ("button")) end,
        keep_menu_open = true,
        callback = function(tm)
            if showIconPickerDialog and _plugin_root then
                local icon_list = utils.getIconPickerList(_plugin_root)
                if #icon_list > 0 then
                    showIconPickerDialog(_plugin_root, icon_list, fg.icon, function(icon_name)
                        fg.icon = icon_name
                        if config.custom_builtin_icons then config.custom_builtin_icons[fg.id] = nil end
                        if tm and tm.updateItems then tm:updateItems(tm.page or 1) end
                    end)
                    return
                end
            end
            UIManager:show(InfoMessage:new{ text = (icon_picker_err ~= "") and ("Error: " .. icon_picker_err) or "Icon manager not found.", timeout = 2 })
        end,
    })

    table.insert(items, {
        text = _("Visible in Quick Settings"),
        checked_func = function() return config["show_buttons_" .. _editing_profile][fg.id] == true end,
        ios_toggle = true,
        keep_menu_open = true,
        callback = function(tm)
            config["show_buttons_" .. _editing_profile][fg.id] = not config["show_buttons_" .. _editing_profile][fg.id]
            _button_defs_dirty = true
            if tm and tm.updateItems then tm:updateItems(tm.page or 1) end
        end,
    })

    table.insert(items, {
        text = _("Add/Remove Buttons"),
        sub_item_table_func = function()
            local btn_items = {}
            if not fg.buttons then fg.buttons = {} end
            
            local function hasButton(id)
                for idx, b in ipairs(fg.buttons) do
                    if b == id then return true end
                end
                return false
            end
            
            local function toggleButton(id)
                if hasButton(id) then
                    for i, b in ipairs(fg.buttons) do
                        if b == id then table.remove(fg.buttons, i); break end
                    end
                else
                    table.insert(fg.buttons, id)
                end
            end
            
            local all_available = {}
            for k, def in pairs(button_defs) do
                if k ~= "settings" and not k:match("^favgrp_") then
                    table.insert(all_available, { id = k, label = def.label or k })
                end
            end
            table.sort(all_available, function(a, b) return a.label < b.label end)
            
            for idx, btn in ipairs(all_available) do
                table.insert(btn_items, {
                    text = btn.label,
            checked_func = function() return hasButton(btn.id) end,
        ios_toggle = true,
        keep_menu_open = true,
                    callback = function(tm)
                        toggleButton(btn.id)
                        if tm and tm.updateItems then tm:updateItems(tm.page or 1) end
                    end,
                })
            end
            return btn_items
        end,
    })

    table.insert(items, {
        text = _("Change Order (Drag & Drop)"),
        separator = true,
        keep_menu_open = true,
        callback = function(tm)
            if not fg.buttons or #fg.buttons == 0 then
                UIManager:show(require("ui/widget/infomessage"):new{ text = _("No buttons added yet."), timeout = 2 })
                return
            end
            local showOrderDialog = require("common/neo_order_dialog")
            local sort_items = {}
            for idx, id in ipairs(fg.buttons) do
                local def = button_defs[id]
                local label = (def and def.label) or id
                local ico_name = (config.custom_builtin_icons and config.custom_builtin_icons[id]) or (def and def.icon)
                local ico_file = (ico_name and NeoTheme and _plugin_root) and NeoTheme.resolvePackIcon(_plugin_root, ico_name, config.icon_pack) or nil
                table.insert(sort_items, { text = label, key = id, icon_name = ico_name, icon_file = ico_file })
            end
            showOrderDialog({
                title = C_("Arrange buttons"),
                items = sort_items,
                on_save = function(new_order)
                    fg.buttons = new_order
                    saveConfigAndRefresh()
                end,
            })
        end,
    })

    table.insert(items, {
        text = _("Delete this Favorite Button"),
        separator = true,
        keep_menu_open = true,
        callback = function(tm)
            local ConfirmBox = require("ui/widget/confirmbox")
            UIManager:show(ConfirmBox:new{
                text = _("Are you sure you want to delete this favorite button?"),
                ok_text = _("Yes, Delete"),
                cancel_text = C_("Cancel"),
                ok_callback = function()
                    config_backup = nil
                    for i, grp in ipairs(config.favorite_groups) do
                        if grp.id == fg.id then
                            table.remove(config.favorite_groups, i)
                            break
                        end
                    end
                    removeButtonFromAllProfiles(fg.id)
                    button_defs[fg.id] = nil
                    
                    saveConfigAndRefresh()
                    
                    if tm and tm.item_table_stack and #tm.item_table_stack > 0 then
                        tm.item_table_stack[#tm.item_table_stack] = buildFavoriteGroupsManager()
                    end
                    if tm and tm.backToUpperMenu then tm:backToUpperMenu() end
                end,
            })
        end,
    })

    return items
end

openFavoriteGroupEditor = function(fg, parent_tm)
    if not showStandaloneEditor then return false end
    if not config_backup then config_backup = deepcopy(config) end
    local InfoMessage = require("ui/widget/infomessage")
    local InputDialog = require("ui/widget/inputdialog")
    local ConfirmBox  = require("ui/widget/confirmbox")

    showStandaloneEditor({
        plugin_root = _plugin_root,
        title = fg.label or _("Favorite Buttons"),
        rows_func = function(refresh, closeDlg)
            local rows = {}
            table.insert(rows, {
                text_func = function() return _("Name: ") .. (fg.label or C_("Favorite")) end,
                on_tap = function()
                    local dialog
                    dialog = InputDialog:new{
                        title = _("Enter Button Name"),
                        input = fg.label or "",
                        buttons = {{
                            { text = C_("Cancel"), callback = function() UIManager:close(dialog) end },
                            {
                                text = C_("Save"),
                                is_enter_default = true,
                                callback = function()
                                    fg.label = dialog:getInputText()
                                    UIManager:close(dialog)
                                    refresh()
                                end,
                            },
                        }},
                    }
                    UIManager:show(dialog)
                    dialog:onShowKeyboard()
                end,
            })
            table.insert(rows, {
                text_func = function() return _("Icon: ") .. iconShortName(fg.icon or "button") end,
                icon_path = resolveIconCached(fg.icon or "button"),
                on_tap = function()
                    if showIconPickerDialog and _plugin_root then
                        local icon_list = utils.getIconPickerList(_plugin_root)
                        if #icon_list > 0 then
                            showIconPickerDialog(_plugin_root, icon_list, fg.icon, function(name)
                                fg.icon = name
                                refresh()
                            end)
                        end
                    end
                end,
            })
            table.insert(rows, {
                text = _("Visible in Quick Settings"),
                checked_func = function() return config["show_buttons_" .. _editing_profile][fg.id] == true end,
                on_tap = function()
                    config["show_buttons_" .. _editing_profile][fg.id] = not config["show_buttons_" .. _editing_profile][fg.id]
                    _button_defs_dirty = true
                    refresh()
                end,
            })
            table.insert(rows, {
                text_func = function() return _("Select Buttons Inside") .. " (" .. tostring(#(fg.buttons or {})) .. ")" end,
                on_tap = function()
                    local sub = buildFavoriteGroupEditor(fg)
                    for _i, it in ipairs(sub) do
                        if it.sub_item_table_func then
                            local list = it.sub_item_table_func()
                            local Menu = require("ui/widget/menu")
                            local Size = require("ui/size")
                            local sw, sh = Screen:getWidth(), Screen:getHeight()
                            local m
                            m = Menu:new{
                                title = _("Select Buttons Inside"),
                                width = math.floor(sw * 0.84),
                                height = math.floor(sh * 0.78),
                                is_popout = true,
                                item_table = list,
                                onMenuChoice = function(_self, choice)
                                    if choice.callback then choice.callback() end
                                    m:switchItemTable(nil, it.sub_item_table_func())
                                    refresh()
                                end,
                            }
                            if m[1] then m[1].radius = Size.radius.window end
                            local mx = math.floor((sw - m.dimen.w) / 2)
                            local my = math.floor((sh - m.dimen.h) / 2)
                            UIManager:show(m, "ui", nil, mx, my)
                            break
                        end
                    end
                end,
            })
            table.insert(rows, {
                text = _("Delete Favorite Menu"),
                danger = true,
                on_tap = function()
                    UIManager:show(ConfirmBox:new{
                        text = _("Delete this favorite menu?"),
                        ok_text = _("Delete"),
                        cancel_text = _("Cancel"),
                        ok_callback = function()
                            for i, g in ipairs(config.favorite_groups or {}) do
                                if g.id == fg.id then table.remove(config.favorite_groups, i); break end
                            end
                            removeButtonFromAllProfiles(fg.id)
                            config_backup = nil
                            saveConfigAndRefresh()
                            closeDlg()
                            if parent_tm and parent_tm.updateItems then
                                parent_tm.item_table = buildFavoriteGroupsManager()
                                parent_tm:updateItems(1)
                            end
                        end,
                    })
                end,
            })
            return rows
        end,
        on_apply = function()
            config_backup = nil
            saveConfigAndRefresh()
            UIManager:show(InfoMessage:new{ text = _("Saved!"), timeout = 1.2 })
            if parent_tm and parent_tm.updateItems then
                parent_tm.item_table = buildFavoriteGroupsManager()
                parent_tm:updateItems(1)
            end
        end,
        on_cancel = function()
            if config_backup then
                config = deepcopy(config_backup)
                config_backup = nil
                saveConfig()
            end
            if parent_tm and parent_tm.updateItems then
                parent_tm.item_table = buildFavoriteGroupsManager()
                parent_tm:updateItems(1)
            end
        end,
    })
    return true
end

openCustomButtonEditor = function(cb, parent_tm)
    if not showStandaloneEditor then return false end
    if not config_backup then config_backup = deepcopy(config) end
    local InfoMessage = require("ui/widget/infomessage")

    showStandaloneEditor({
        plugin_root = _plugin_root,
        title = (cb.label and cb.label ~= "") and cb.label or C_("Custom button"),
        rows_func = function(refresh, closeDlg)
            local sub_items = buildCustomButtonSubItems(cb)
            local rows = {}
            for _i, it in ipairs(sub_items) do
                local t = (it.text_func and it.text_func()) or it.text or ""
                if t ~= C_("✓ Save changes") and t ~= C_("← Discard") then
                    local is_icon = t:find("Icon:", 1, true) or t:find("Simge:", 1, true)
                    table.insert(rows, {
                        text = t,
                        icon_path = is_icon and resolveIconCached(cb.icon or "button") or nil,
                        checked_func = it.checked_func,
                        on_tap = function()
                            if it.sub_item_table_func then
                                local sub_list = it.sub_item_table_func()
                                local ButtonDialog = require("ui/widget/buttondialog")
                                local bd
                                local b_rows = {}
                                for _i, sit in ipairs(sub_list) do
                                    local stxt = (sit.text_func and sit.text_func()) or sit.text or ""
                                    if stxt ~= "" then
                                        table.insert(b_rows, { {
                                            text = stxt,
                                            callback = function()
                                                UIManager:close(bd)
                                                if sit.callback then
                                                    closeDlg()
                                                    local dummy_tm = parent_tm or { closeMenu = function() end, updateItems = function() end }
                                                    sit.callback(dummy_tm)
                                                elseif sit.sub_item_table or sit.sub_item_table_func then
                                                    local Menu = require("ui/widget/menu")
                                                    local Size = require("ui/size")
                                                    local sw, sh = Screen:getWidth(), Screen:getHeight()
                                                    local root_list = sit.sub_item_table_func and sit.sub_item_table_func() or sit.sub_item_table
                                                    local menu_stack = {}
                                                    local m
                                                    local function withBackItem(tbl, has_parent)
                                                        if not has_parent then return tbl end
                                                        local out = {
                                                            {
                                                                text = "← " .. _("Back"),
                                                                is_neo_back = true,
                                                                separator = true,
                                                            },
                                                        }
                                                        for _i, row_item in ipairs(tbl) do
                                                            table.insert(out, row_item)
                                                        end
                                                        return out
                                                    end
                                                    m = Menu:new{
                                                        title = stxt,
                                                        width = math.floor(sw * 0.84),
                                                        height = math.floor(sh * 0.78),
                                                        is_popout = true,
                                                        item_table = root_list,
                                                        onMenuChoice = function(_m, ch)
                                                            if ch.is_neo_back then
                                                                local prev = table.remove(menu_stack)
                                                                if prev then
                                                                    m:switchItemTable(prev.title, withBackItem(prev.items, #menu_stack > 0))
                                                                end
                                                                return
                                                            end
                                                            if ch.sub_item_table or ch.sub_item_table_func then
                                                                local sub_tbl = ch.sub_item_table_func and ch.sub_item_table_func() or ch.sub_item_table
                                                                if type(sub_tbl) == "table" and #sub_tbl > 0 then
                                                                    table.insert(menu_stack, {
                                                                        title = m.title or stxt,
                                                                        items = m.item_table or root_list,
                                                                    })
                                                                    local ch_title = (ch.text_func and ch.text_func()) or ch.text or stxt
                                                                    m:switchItemTable(ch_title, withBackItem(sub_tbl, true))
                                                                    return
                                                                end
                                                            end
                                                            if ch.callback then ch.callback() end
                                                            UIManager:close(m)
                                                            refresh()
                                                        end,
                                                    }
                                                    if m[1] then m[1].radius = Size.radius.window end
                                                    local mx = math.floor((sw - m.dimen.w) / 2)
                                                    local my = math.floor((sh - m.dimen.h) / 2)
                                                    UIManager:show(m, "ui", nil, mx, my)
                                                end
                                            end,
                                        } })
                                    end
                                end
                                bd = ButtonDialog:new{ title = t, buttons = b_rows }
                                UIManager:show(bd, "ui")
                                UIManager:setDirty("all", "ui")
                            elseif it.callback then
                                local dummy_tm = {
                                    page = 1,
                                    updateItems = function() refresh() end,
                                    backToUpperMenu = function() closeDlg() end,
                                    closeMenu = function() closeDlg() end,
                                    item_table_stack = parent_tm and parent_tm.item_table_stack or {},
                                }
                                it.callback(dummy_tm)
                                if it.checked_func then refresh() end
                            end
                        end,
                    })
                end
            end
            return rows
        end,
        on_apply = function()
            config_backup = nil
            registerCustomButtonDispatcher(cb)
            saveConfigAndRefresh()
            UIManager:show(InfoMessage:new{ text = C_("Saved!"), timeout = 1.2 })
            if parent_tm and parent_tm.updateItems then
                parent_tm.item_table = buildCustomButtonsList()
                parent_tm:updateItems(1)
            end
        end,
        on_cancel = function()
            if config_backup then
                config = deepcopy(config_backup)
                config_backup = nil
                saveConfig()
            end
            if parent_tm and parent_tm.updateItems then
                parent_tm.item_table = buildCustomButtonsList()
                parent_tm:updateItems(1)
            end
        end,
    })
    return true
end


buildFavoriteGroupsManager = function()
    local items = {}

    table.insert(items, {
        text = _("Buttons Per Row for Favorites"),
        sub_item_table_func = function()
            local inner_items = {}
            for i = 4, 10 do
                table.insert(inner_items, {
                    text = tostring(i) .. " Buttons",
                    checked_func = function() return (config.fav_button_items_per_row or 8) == i end,
                    callback = function()
                        config.fav_button_items_per_row = i
                        saveConfigAndRefresh()
                    end,
                })
            end
            return inner_items
        end,
    })


    table.insert(items, {
        text = _("Create New Favorite Menu"),
        separator = true,
        keep_menu_open = true,
        callback = function(tm)
            if not config_backup then config_backup = deepcopy(config) end
            config.next_fav_id = (config.next_fav_id or 0) + 1
            local new_fg = {
                id = "favgrp_" .. tostring(config.next_fav_id),
                label = "New Favorite " .. tostring(config.next_fav_id),
                title = _("Favorite Buttons"),
                icon = "button",
                buttons = {},
            }
            if not config.favorite_groups then config.favorite_groups = {} end
            table.insert(config.favorite_groups, new_fg)
            addButtonToAllProfiles(new_fg.id, true)
            if not openFavoriteGroupEditor(new_fg, tm) then
                if tm and tm.item_table_stack then
                    table.insert(tm.item_table_stack, tm.item_table)
                    tm.item_table = buildFavoriteGroupEditor(new_fg)
                    tm:updateItems(1)
                end
            end
        end,
    })

    if config.favorite_groups then
        for idx, fg in ipairs(config.favorite_groups) do
            local fg_ref = fg
            table.insert(items, {
                text_func = function()
                    return fg_ref.label or fg_ref.id
                end,
                keep_menu_open = true,
                callback = function(tm)
                    if not openFavoriteGroupEditor(fg_ref, tm) then
                        if tm and tm.item_table_stack then
                            table.insert(tm.item_table_stack, tm.item_table)
                            tm.item_table = buildFavoriteGroupEditor(fg_ref)
                            tm:updateItems(1)
                        end
                    end
                end,
            })
        end
    end

    return items
end


buildCustomButtonsList = function()
    local items = {}

    table.insert(items, {
        text = C_("Add custom button"),
        keep_menu_open = true,
        callback = function(tm)
            if not config_backup then config_backup = deepcopy(config) end
            config.next_custom_id = (config.next_custom_id or 0) + 1
            local btn_id = "cb_" .. tostring(config.next_custom_id)
            local new_cb = {
                id     = btn_id,
                label  = nil,
                icon   = "button",
                action = {},
            }
            table.insert(config.custom_buttons, new_cb)
            addButtonToAllProfiles(btn_id, true)
            if not openCustomButtonEditor(new_cb, tm) then
                if tm then
                    tm.item_table = buildCustomButtonsList()
                    local sub = buildCustomButtonSubItems(new_cb)
                    if #sub > 0 then
                        table.insert(tm.item_table_stack, tm.item_table)
                        tm.item_table = sub
                        tm:updateItems(1)
                    end
                end
            end
        end,
    })

    for idx, cb in ipairs(config.custom_buttons) do
        local cb_ref = cb
        table.insert(items, {
            text_func = function()
                if cb_ref.label and cb_ref.label ~= "" then return cb_ref.label end
                if cb_ref.action and next(cb_ref.action) then
                    local ok_d, D = pcall(require, "dispatcher")
                    if ok_d then return D:menuTextFunc(cb_ref.action) end
                end
                return C_("Custom button")
            end,
            keep_menu_open = true,
            callback = function(tm)
                if not openCustomButtonEditor(cb_ref, tm) then
                    if tm and tm.item_table_stack then
                        table.insert(tm.item_table_stack, tm.item_table)
                        tm.item_table = buildCustomButtonSubItems(cb_ref)
                        tm:updateItems(1)
                    end
                end
            end,
        })
    end

    return items
end

buildSettingsMenuItems = function()
    
    local T = require("ffi/util").template  -- luacheck: ignore

    local builtin_buttons = {
        { key = "wifi",       label = C_("Wi-Fi") },
        { key = "night",      label = C_("Night Mode") },
        { key = "rotate",     label = C_("Rotate") },
        { key = "sleep",      label = C_("Sleep") },
        { key = "restart",    label = C_("Restart") },
        { key = "exit",       label = C_("Exit") },
        { key = "search",     label = C_("Search") },
        { key = "screenshot", label = C_("Screenshot") },
        { key = "kosync",     label = C_("KOSync") },
        { key = "bluetooth",  label = C_("Bluetooth") },
        { key = "filebrowserplus", label = C_("FileBrowser+") },
        { key = "ssh",        label = C_("SSH") },
        { key = "streak",     label = C_("Streak") },
        { key = "opds",       label = C_("OPDS") },
        { key = "stats_progress", label = C_("Progress") },
        { key = "stats_calendar", label = C_("Calendar") },
        { key = "battery_stats",  label = C_("Battery") },
        { key = "localsend",  label = C_("LocalSend") },
        { key = "bookfusion", label = C_("BookFusion") },
        { key = "focus",      label = C_("Focus Mode") },
        { key = "incognito",  label = C_("Incognito Mode") },

        { key = "settings",   label = C_("Settings") },
    }
    if config.user_builtin_buttons then
        for idx, ub in ipairs(config.user_builtin_buttons) do
            table.insert(builtin_buttons, { key = ub.id, label = ub.label or C_("Custom"), is_user_builtin = true })
        end
    end
    if config.favorite_groups then
        for idx, fg in ipairs(config.favorite_groups) do
            table.insert(builtin_buttons, { key = fg.id, label = fg.label or C_("Favorite"), is_favorite_group = true })
        end
    end

    local function getButtonLabel(id)
        if config.custom_builtin_labels and config.custom_builtin_labels[id] and config.custom_builtin_labels[id] ~= "" then
            return config.custom_builtin_labels[id]
        end
        if button_defs and button_defs[id] then
            local def = button_defs[id]
            if def.label_func then return def.label_func() end
            if def.label then return def.label end
        end
        for idx, cb in ipairs(config.custom_buttons) do
            if cb.id == id then
                if cb.label and cb.label ~= "" then return cb.label end
                if cb.action and next(cb.action) then
                    local ok, D = pcall(require, "dispatcher")
                    if ok then return D:menuTextFunc(cb.action) end
                end
                return C_("Custom button")
            end
        end
        return id
    end

    local button_toggle_items = {}
    for idx, btn in ipairs(builtin_buttons) do
        local key = btn.key
        table.insert(button_toggle_items, {
            text = btn.label,
            checked_func = function() return config["show_buttons_" .. _editing_profile][key] == true end,
            enabled_func = function()
                return config["show_buttons_" .. _editing_profile][key] == true
                    or countEnabledButtons() < getMaxButtons()
            end,
            ios_toggle = true,
            keep_menu_open = true,
            callback = function()
                config["show_buttons_" .. _editing_profile][key] = not config["show_buttons_" .. _editing_profile][key]
                saveConfigAndRefresh()
            end,
        })
    end

    for idx, cb in ipairs(config.custom_buttons) do
        local key = cb.id
        table.insert(button_toggle_items, {
            text_func = function()
                return getButtonLabel(key)
            end,
            checked_func = function() return config["show_buttons_" .. _editing_profile][key] == true end,
            enabled_func = function()
                return config["show_buttons_" .. _editing_profile][key] == true
                    or countEnabledButtons() < getMaxButtons()
            end,
            ios_toggle = true,
            keep_menu_open = true,
            callback = function()
                config["show_buttons_" .. _editing_profile][key] = not config["show_buttons_" .. _editing_profile][key]
                saveConfigAndRefresh()
            end,
        })
    end

    local function buildBuiltinButtonEditor()
        local T = require("ffi/util").template
        local items = {}
        for idx, btn in ipairs(builtin_buttons) do
            local key = btn.key
            table.insert(items, {
                text_func = function()
                    local clabel = (config.custom_builtin_labels and config.custom_builtin_labels[key]) or btn.label
                    local cicon = (config.custom_builtin_icons and config.custom_builtin_icons[key]) or key
                    return T(_("%1 (Icon: %2)"), clabel, iconShortName(cicon))
                end,
                keep_menu_open = true,
                sub_item_table_func = function()
                    local sub = {}
                    table.insert(sub, {
                        text = _("Change Name"),
                        callback = function(tm)
                            local InputDialog = require("ui/widget/inputdialog")
                            local current_label = (config.custom_builtin_labels and config.custom_builtin_labels[key]) or btn.label
                            local dialog
                            dialog = InputDialog:new{
                                title = T(_("Rename: %1"), btn.label),
                                input = current_label,
                                buttons = {{
                                    { text = C_("Cancel"), callback = function() UIManager:close(dialog) end },
                                    {
                                        text = C_("Reset"),
                                        callback = function()
                                            if config.custom_builtin_labels then config.custom_builtin_labels[key] = nil end
                                            saveConfigAndRefresh()
                                            UIManager:close(dialog)
                                        end,
                                    },
                                    {
                                        text = C_("Save"),
                                        is_enter_default = true,
                                        callback = function()
                                            local text = dialog:getInputText()
                                            if text and text ~= "" then
                                                if not config.custom_builtin_labels then config.custom_builtin_labels = {} end
                                                config.custom_builtin_labels[key] = text
                                            else
                                                if config.custom_builtin_labels then config.custom_builtin_labels[key] = nil end
                                            end
                                            saveConfigAndRefresh()
                                            UIManager:close(dialog)
                                        end,
                                    },
                                }},
                            }
                            UIManager:show(dialog)
                            dialog:onShowKeyboard()
                        end
                    })
                    table.insert(sub, {
                        text = _("Change Icon"),
                        keep_menu_open = true,
                        callback = function(tm)
                            if showIconPickerDialog and _plugin_root then
                                local icon_list = utils.getIconPickerList(_plugin_root)
                                if #icon_list > 0 then
                                    local current_icon = (config.custom_builtin_icons and config.custom_builtin_icons[key]) or key
                                    showIconPickerDialog(_plugin_root, icon_list, current_icon, function(new_icon)
                                        if not config.custom_builtin_icons then config.custom_builtin_icons = {} end
                                        config.custom_builtin_icons[key] = new_icon
                                        saveConfigAndRefresh()
                                    end)
                                    return
                                end
                            end
                            UIManager:show(require("ui/widget/infomessage"):new{
                                text = (icon_picker_err ~= "") and ("Error: " .. icon_picker_err) or C_("No icons found."), timeout = 5,
                            })
                        end
                    })
                    if btn.is_user_builtin then
                        table.insert(sub, {
                    text = _("Delete this Built-in Button"),
                            separator = true,
                            callback = function(tm)
                                local ConfirmBox = require("ui/widget/confirmbox")
                                UIManager:show(ConfirmBox:new{
                                    text = _("Are you sure you want to completely delete this built-in button?"),
                                    ok_text = _("Yes, Delete"),
                                    cancel_text = C_("Cancel"),
                                    ok_callback = function()
                                        local new_user_builtin = {}
                                        for idx, ub in ipairs(config.user_builtin_buttons or {}) do
                                            if ub.id ~= key then table.insert(new_user_builtin, ub) end
                                        end
                                        config.user_builtin_buttons = new_user_builtin
                                        removeButtonFromAllProfiles(key)
                                        if config.custom_builtin_labels then config.custom_builtin_labels[key] = nil end
                                        if config.custom_builtin_icons then config.custom_builtin_icons[key] = nil end
                                        
                                        saveConfigAndRefresh()
                                        if tm and tm.item_table_stack and #tm.item_table_stack > 0 then
                                            tm.item_table_stack[#tm.item_table_stack] = buildBuiltinButtonEditor()
                                        end
                                        if tm and tm.backToUpperMenu then tm:backToUpperMenu() end
                                    end,
                                })
                            end
                        })
                    end
                    return sub
                end
            })
        end
        table.insert(items, {
            text = _("Reset All Names and Icons"),
            separator = true,
            callback = function(tm)
                config.custom_builtin_labels = {}
                config.custom_builtin_icons = {}
                saveConfigAndRefresh()
            end,
        })
        return items
    end

        local buttons_section = {
        {
        text_func = function()
            return _("Editing Profile: ") .. (_editing_profile == "reader" and _("In Book") or _("In Main Menu"))
        end,
        bold = true,
        separator = true,
        keep_menu_open = true,
        callback = function(tm)
            _editing_profile = (_editing_profile == "reader") and "home" or "reader"
            _preview_profile_override = _editing_profile
            if tm and tm.updateItems then
                tm:updateItems(tm.page or 1)
            end
        end,
    },

    {
            text = _("Add/Remove Buttons"),
            sub_item_table_func = function()
            return {
                
                
                    {
                        text = _("Show / Hide Buttons"),
                        sub_item_table_func = function()
                            return button_toggle_items
                        end
                    },
                    {
                        text = _("Change Order (Drag & Drop)"),
                        callback = function(tm)
                            local showOrderDialog = require("common/neo_order_dialog")
                            local items = {}
                            for idx, id in ipairs(config["button_order_" .. _editing_profile]) do
                                if config["show_buttons_" .. _editing_profile][id] then
                                    local def = button_defs[id]
                                    local ico_name = (config.custom_builtin_icons and config.custom_builtin_icons[id]) or (def and def.icon)
                                    local ico_file = (ico_name and NeoTheme and _plugin_root) and NeoTheme.resolvePackIcon(_plugin_root, ico_name, config.icon_pack) or nil
                                    table.insert(items, { text = getButtonLabel(id), key = id, icon_name = ico_name, icon_file = ico_file })
                                end
                            end
                            showOrderDialog({
                                title = C_("Arrange buttons"),
                                items = items,
                                on_save = function(visible_order)
                                    local new_order = {}
                                    local seen = {}
                                    for idx, id in ipairs(visible_order) do
                                        table.insert(new_order, id)
                                        seen[id] = true
                                    end
                                    for idx, id in ipairs(config["button_order_" .. _editing_profile]) do
                                        if not seen[id] then table.insert(new_order, id) end
                                    end
                                    config["button_order_" .. _editing_profile] = new_order
                                    saveConfigAndRefresh()
                                end,
                            })
                        end
                    },
                }
            end
        },
        {
            text = _("Edit Built-in Buttons"),
            sub_item_table_func = function()
                return buildBuiltinButtonEditor()
            end
        },
        {
            text = _("Add / Manage Custom Buttons"),
            sub_item_table_func = function()
                return buildCustomButtonsList()
            end
        },
        {
            text = _("Add / Manage Favorite Buttons"),
            sub_item_table_func = function()
                return buildFavoriteGroupsManager()
            end
        },
        {
            text = _("Button Appearance Options"),
            sub_item_table_func = function()
            return {
                
                
                    {
                        text = _("Buttons Per Row"),
                        sub_item_table_func = function()
                            local items = {}
                            for i = 4, 10 do
                                table.insert(items, {
                                    text = tostring(i) .. " Buttons",
                                    checked_func = function() return (config.button_items_per_row or 8) == i end,
                                    callback = function()
                                        config.button_items_per_row = i
                                        saveConfigAndRefresh()
                                    end,
                                })
                            end
                            return items
                        end,
                    },
                    {
                        text = _("Favorite Style"),
                        sub_item_table_func = function()
                            local f_items = {}
                            local styles = (NeoFavoritesUI and NeoFavoritesUI.STYLES) or {
                                { id = "dock",    name = "Capsule Dock" },
                                { id = "popover", name = "Folder Bubble" },
                                { id = "tabbed",  name = "Tabbed Card" },
                            }
                            for _si, st in ipairs(styles) do
                                local sid = st.id
                                table.insert(f_items, {
                                    text = _(st.name),
                                    radio = true,
                                    checked_func = function() return (config.favorite_view_style or "dock") == sid end,
                                    callback = function()
                                        config.favorite_view_style = sid
                                        saveConfigAndRefresh()
                                    end,
                                })
                            end
                            return f_items
                        end,
                    },
                    {
                        text = C_("Icon size"),
                        sub_item_table_func = function()
                            return {
                                { text = C_("1 (Small)"), checked_func = function() return (config.icon_scale_level or 1) == 1 end, callback = function() config.icon_scale_level = 1; saveConfigAndRefresh() end },
                                { text = C_("2 (Medium)"), checked_func = function() return config.icon_scale_level == 2 end, callback = function() config.icon_scale_level = 2; saveConfigAndRefresh() end },
                                { text = C_("3 (Large)"), checked_func = function() return config.icon_scale_level == 3 end, callback = function() config.icon_scale_level = 3; saveConfigAndRefresh() end },
                                { text = C_("4 (Extra Large)"), checked_func = function() return config.icon_scale_level == 4 end, callback = function() config.icon_scale_level = 4; saveConfigAndRefresh() end },
                                { text = C_("5 (Huge)"), checked_func = function() return config.icon_scale_level == 5 end, callback = function() config.icon_scale_level = 5; saveConfigAndRefresh() end },
                            }
                        end,
                    },
                    {
                        text = C_("Button style"),
                        sub_item_table_func = function()
            return {
                
                
                                { text = C_("Circle"), checked_func = function() return config.button_style == "circle" end, callback = function() config.button_style = "circle"; saveConfig() end },
                                { text = C_("Rounded square"), checked_func = function() return config.button_style == "rounded_square" end, callback = function() config.button_style = "rounded_square"; saveConfig() end },
                                { text = C_("Borderless"), checked_func = function() return config.button_style == "borderless" end, callback = function() config.button_style = "borderless"; saveConfig() end },
                            }
                        end,
                    },
                    {
                        text = C_("Label size"),
                        sub_item_table_func = function()
                            local items = {}
                            for i = 1, 7 do
                                local label = tostring(i)
                                if i == 5 then label = label .. " (" .. C_("Default") .. ")" end
                                table.insert(items, {
                                    text = label,
                                    checked_func = function()
                                        local val = config.label_size
                                        if val == "normal" or val == nil then val = 5 end
                                        if val == "small" then val = 3 end
                                        if val == "large" then val = 7 end
                                        return val == i
                                    end,
                                    callback = function() config.label_size = i; saveConfig() end,
                                })
                            end
                            table.insert(items, { text = C_("Hidden"), checked_func = function() return config.label_size == "hidden" end, callback = function() config.label_size = "hidden"; saveConfig() end })

                            return items
                        end,
                    },
                }
            end,
        },
                {
            text = _("Icon Manager"),
            keep_menu_open = true,
            callback = function(tm)
                if showIconPickerDialog and _plugin_root then
                    local icon_list = utils.getIconPickerList(_plugin_root)
                    showIconPickerDialog(_plugin_root, icon_list, nil, function(icon_path)
                        local assign_items = {}
                        local InfoMessage = require("ui/widget/infomessage")

                        -- Custom Buttons
                        for _idx, cb in ipairs(config.custom_buttons or {}) do
                            local cb_ref = cb
                            local cur_ic = cb_ref.icon or "button"
                            table.insert(assign_items, {
                                id             = cb_ref.id,
                                label          = getButtonLabel(cb_ref.id),
                                category       = "custom",
                                category_label = _("Custom"),
                                cur_icon       = cur_ic,
                                cur_icon_file  = resolveIconCached(cur_ic),
                                on_assign      = function()
                                    cb_ref.icon = icon_path
                                    clearNeoIconCache(tm)
                                    saveConfigAndRefresh()
                                    UIManager:show(InfoMessage:new{ text = _("Icon applied!"), timeout = 2 })
                                end,
                            })
                        end
                        -- Favorite Groups
                        for _idx, fg in ipairs(config.favorite_groups or {}) do
                            local fg_ref = fg
                            local cur_ic = fg_ref.icon or "button"
                            table.insert(assign_items, {
                                id             = fg_ref.id,
                                label          = getButtonLabel(fg_ref.id),
                                category       = "favorite",
                                category_label = _("Favorite"),
                                cur_icon       = cur_ic,
                                cur_icon_file  = resolveIconCached(cur_ic),
                                on_assign      = function()
                                    fg_ref.icon = icon_path
                                    if config.custom_builtin_icons then
                                        config.custom_builtin_icons[fg_ref.id] = nil
                                    end
                                    clearNeoIconCache(tm)
                                    saveConfigAndRefresh()
                                    UIManager:show(InfoMessage:new{ text = _("Icon applied!"), timeout = 2 })
                                end,
                            })
                        end
                        -- Built-in
                        for _idx, btn in ipairs(builtin_buttons or {}) do
                            if not btn.is_favorite_group then
                                local bkey = btn.key
                                local def_ic = (button_defs and button_defs[bkey] and button_defs[bkey].icon) or bkey
                                local cur_ic = (config.custom_builtin_icons and config.custom_builtin_icons[bkey]) or def_ic
                                table.insert(assign_items, {
                                    id             = bkey,
                                    label          = getButtonLabel(bkey),
                                    category       = "builtin",
                                    category_label = _("Built-in"),
                                    cur_icon       = cur_ic,
                                    cur_icon_file  = resolveIconCached(cur_ic),
                                    on_assign      = function()
                                        if not config.custom_builtin_icons then config.custom_builtin_icons = {} end
                                        config.custom_builtin_icons[bkey] = icon_path
                                        clearNeoIconCache(tm)
                                        saveConfigAndRefresh()
                                        UIManager:show(InfoMessage:new{ text = _("Icon applied!"), timeout = 2 })
                                    end,
                                })
                            end
                        end

                        if #assign_items == 0 then
                            UIManager:show(InfoMessage:new{ text = _("No buttons available."), timeout = 2 })
                            return
                        end

                        if showIconAssignDialog then
                            showIconAssignDialog({
                                plugin_root = _plugin_root,
                                icon_name   = icon_path,
                                icon_file   = resolveIconCached(icon_path),
                                items       = assign_items,
                            })
                        end
                    end)
                end
            end,
        },
    }

    local slider_items = {}
    table.insert(slider_items, {
        text = _("Widgets"),
        sub_item_table_func = function()
            local ok_w, NeoWidgets = pcall(require, "common/neo_widgets")
            if not ok_w or not NeoWidgets then return {} end
            config.enabled_widgets = config.enabled_widgets or {}
            local w_items = {}
            for _wi, wdef in ipairs(NeoWidgets.CATALOG) do
                local wkey = wdef.key
                table.insert(w_items, {
                    text = _(wdef.name),
                    checked_func = function() return config.enabled_widgets[wkey] == true end,
                    ios_toggle = true,
                    keep_menu_open = true,
                    callback = function()
                        config.enabled_widgets[wkey] = not config.enabled_widgets[wkey]
                        saveConfigAndRefresh()
                    end,
                })
            end
            return w_items
        end,
    })
    local buildSliderViewItems
    buildSliderViewItems = function()
            local is_vertical = (config.slider_layout == "vertical_grid")
            local function refreshParentSliderView(tm)
                if tm and tm.item_table_stack and #tm.item_table_stack > 0 then
                    local old_parent = tm.item_table_stack[#tm.item_table_stack]
                    local updated_parent = buildSliderViewItems()
                    updated_parent.title = (type(old_parent) == "table" and old_parent.title) or _("Slider View")
                    tm.item_table_stack[#tm.item_table_stack] = updated_parent
                end
            end
            local view_items = {
                {
                    text = _("Slider Orientation"),
                    sub_item_table_func = function()
                        return {
                            {
                                text = _("Horizontal"),
                                radio = true,
                                checked_func = function() return config.slider_layout ~= "vertical_grid" end,
                                callback = function(tm)
                                    config.slider_layout = config.last_h_slider_layout or "normal"
                                    saveConfigAndRefresh()
                                    refreshParentSliderView(tm)
                                end,
                            },
                            {
                                text = _("Vertical in Grid"),
                                radio = true,
                                checked_func = function() return config.slider_layout == "vertical_grid" end,
                                callback = function(tm)
                                    if config.slider_layout and config.slider_layout ~= "vertical_grid" then
                                        config.last_h_slider_layout = config.slider_layout
                                    end
                                    config.slider_layout = "vertical_grid"
                                    saveConfigAndRefresh()
                                    refreshParentSliderView(tm)
                                end,
                            },
                        }
                    end,
                },
            }

            if is_vertical then
                -- Only vertical slider styles are shown when Vertical mode is active
                table.insert(view_items, {
                    text = _("Vertical Slider Style"),
                    sub_item_table_func = function()
                        return {
                            {
                                text = _("iOS Capsule"),
                                radio = true,
                                checked_func = function()
                                    local cur_vs = config.vslider_style
                                    return cur_vs == nil or cur_vs == "ios_capsule" or (cur_vs ~= "minimal_bar" and cur_vs ~= "segmented" and cur_vs ~= "vertical_knob")
                                end,
                                callback = function() config.vslider_style = "ios_capsule"; saveConfigAndRefresh() end,
                            },
                            { text = _("Minimal Bar"), radio = true, checked_func = function() return config.vslider_style == "minimal_bar" end, callback = function() config.vslider_style = "minimal_bar"; saveConfigAndRefresh() end },
                            { text = _("Segmented Vertical"), radio = true, checked_func = function() return config.vslider_style == "segmented" end, callback = function() config.vslider_style = "segmented"; saveConfigAndRefresh() end },
                            { text = _("Classic Vertical Knob"), radio = true, checked_func = function() return config.vslider_style == "vertical_knob" end, callback = function() config.vslider_style = "vertical_knob"; saveConfigAndRefresh() end },
                        }
                    end,
                })
            else
                -- Only horizontal layouts (3), horizontal styles (7), and Min/Max are shown when Horizontal mode is active
                table.insert(view_items, {
                    text = _("Slider Layout"),
                    sub_item_table_func = function()
                        return {
                            { text = _("Compact"), radio = true, checked_func = function() return config.slider_layout == "compact" end, callback = function() config.slider_layout = "compact"; config.last_h_slider_layout = "compact"; saveConfigAndRefresh() end },
                            { text = _("Normal"), radio = true, checked_func = function() return (config.slider_layout or "normal") == "normal" end, callback = function() config.slider_layout = "normal"; config.last_h_slider_layout = "normal"; saveConfigAndRefresh() end },
                            { text = _("Spacious"), radio = true, checked_func = function() return config.slider_layout == "spacious" end, callback = function() config.slider_layout = "spacious"; config.last_h_slider_layout = "spacious"; saveConfigAndRefresh() end },
                        }
                    end,
                })
                table.insert(view_items, {
                    text = _("Slider Style"),
                    sub_item_table_func = function()
                        return {
                            {
                                text = _("Neo (Rounded Knob)"),
                                radio = true,
                                checked_func = function()
                                    local cur_st = config.slider_style
                                    return cur_st == nil or cur_st == "neo" or (cur_st ~= "progress_bar" and cur_st ~= "fluid_pill" and cur_st ~= "outline" and cur_st ~= "fader" and cur_st ~= "stepped_bars" and cur_st ~= "notched")
                                end,
                                callback = function() config.slider_style = "neo"; saveConfigAndRefresh() end,
                            },
                            { text = _("Progress Bar"), radio = true, checked_func = function() return config.slider_style == "progress_bar" end, callback = function() config.slider_style = "progress_bar"; saveConfigAndRefresh() end },
                            { text = _("Fluid Pill"), radio = true, checked_func = function() return config.slider_style == "fluid_pill" end, callback = function() config.slider_style = "fluid_pill"; saveConfigAndRefresh() end },
                            { text = _("Outline"), radio = true, checked_func = function() return config.slider_style == "outline" end, callback = function() config.slider_style = "outline"; saveConfigAndRefresh() end },
                            { text = _("Fader"), radio = true, checked_func = function() return config.slider_style == "fader" end, callback = function() config.slider_style = "fader"; saveConfigAndRefresh() end },
                            { text = _("Stepped Bars"), radio = true, checked_func = function() return config.slider_style == "stepped_bars" end, callback = function() config.slider_style = "stepped_bars"; saveConfigAndRefresh() end },
                            { text = _("Notched Bar"), radio = true, checked_func = function() return config.slider_style == "notched" end, callback = function() config.slider_style = "notched"; saveConfigAndRefresh() end },
                        }
                    end,
                })
                table.insert(view_items, {
                    text = _("Show Min/Max Buttons"),
                    checked_func = function() return config.show_minmax_buttons ~= false end,
                    ios_toggle = true,
                    keep_menu_open = true,
                    callback = function()
                        config.show_minmax_buttons = (config.show_minmax_buttons == false)
                        saveConfigAndRefresh()
                    end,
                })
                if Device:hasNaturalLight() then
                    table.insert(view_items, {
                        text = _("Light / Warmth Mode"),
                        sub_item_table_func = function()
                            return {
                                {
                                    text = _("Dual (Separate Sliders)"),
                                    radio = true,
                                    checked_func = function() return (config.light_slider_mode or "dual") ~= "single" end,
                                    callback = function()
                                        config.light_slider_mode = "dual"
                                        saveConfigAndRefresh()
                                    end,
                                },
                                {
                                    text = _("Single (Switch & Light Presets)"),
                                    radio = true,
                                    checked_func = function() return config.light_slider_mode == "single" end,
                                    callback = function()
                                        config.light_slider_mode = "single"
                                        saveConfigAndRefresh()
                                    end,
                                },
                            }
                        end,
                    })
                end
                if Device:hasFrontlight() and NeoLightSchedule then
                    table.insert(view_items, {
                        text = _("Auto Day/Night Light"),
                        separator = true,
                        checked_func = function() return config.auto_light_schedule == true end,
                        ios_toggle = true,
                        keep_menu_open = true,
                        callback = function()
                            config.auto_light_schedule = not config.auto_light_schedule
                            NeoLightSchedule.resetSession()
                            if config.auto_light_schedule then
                                NeoLightSchedule.applyIfNeeded(config, true)
                            end
                            saveConfigAndRefresh()
                        end,
                    })
                    table.insert(view_items, {
                        text_func = function()
                            return _("Auto Light Hours") .. string.format(" (%02d:00 / %02d:00)",
                                tonumber(config.auto_light_day_hour) or 7,
                                tonumber(config.auto_light_night_hour) or 21)
                        end,
                        sub_item_table_func = function()
                            local h_items = {}
                            for _hi, nh in ipairs({ 19, 20, 21, 22, 23 }) do
                                local nh_val = nh
                                table.insert(h_items, {
                                    text = _("Night starts at ") .. string.format("%02d:00", nh_val),
                                    radio = true,
                                    checked_func = function() return (tonumber(config.auto_light_night_hour) or 21) == nh_val end,
                                    callback = function()
                                        config.auto_light_night_hour = nh_val
                                        NeoLightSchedule.resetSession()
                                        saveConfigAndRefresh()
                                    end,
                                })
                            end
                            for _di, dh in ipairs({ 6, 7, 8, 9 }) do
                                local dh_val = dh
                                table.insert(h_items, {
                                    text = _("Day starts at ") .. string.format("%02d:00", dh_val),
                                    separator = (dh_val == 6),
                                    radio = true,
                                    checked_func = function() return (tonumber(config.auto_light_day_hour) or 7) == dh_val end,
                                    callback = function()
                                        config.auto_light_day_hour = dh_val
                                        NeoLightSchedule.resetSession()
                                        saveConfigAndRefresh()
                                    end,
                                })
                            end
                            return h_items
                        end,
                    })
                end
            end
            return view_items
    end
    table.insert(slider_items, {
        text = _("Slider View"),
        sub_item_table_func = buildSliderViewItems,
    })
    local advanced_settings_item = {
        text = _("Advanced Settings"),
        sub_item_table_func = function()
            local adv = {
                {
                    text = C_("Show brightness slider"),
                    checked_func = function() return config.show_frontlight == true end,
                    ios_toggle = true,
                    keep_menu_open = true,
                    callback = function()
                        config.show_frontlight = not config.show_frontlight
                        saveConfigAndRefresh()
                    end,
                },
            }
            if Device:hasNaturalLight() then
                table.insert(adv, {
                    text = C_("Show warmth slider"),
                    checked_func = function() return config.show_warmth == true end,
                    ios_toggle = true,
                    keep_menu_open = true,
                    callback = function()
                        config.show_warmth = not config.show_warmth
                        saveConfigAndRefresh()
                    end,
                })
            end
            table.insert(adv, {
                text = _("Show as default tab when menu opens"),
                checked_func = function() return config.open_by_default == true end,
                ios_toggle = true,
                keep_menu_open = true,
                callback = function()
                    config.open_by_default = not config.open_by_default
                    saveConfigAndRefresh()
                end,
            })
            table.insert(adv, {
                text = _("Show shortcut button"),
                checked_func = function() return config.show_clock_shortcut ~= false end,
                ios_toggle = true,
                keep_menu_open = true,
                callback = function()
                    config.show_clock_shortcut = (config.show_clock_shortcut == false)
                    saveConfigAndRefresh()
                end,
            })
            table.insert(adv, {
                text = _("Screen Orientation"),
                separator = true,
                sub_item_table_func = function()
                    config.rotate_orientations = config.rotate_orientations or { up = true, down = true, right = true, left = true }
                    local rots = config.rotate_orientations
                    local function countEnabled()
                        local n = 0
                        for _i, k in ipairs({ "up", "down", "right", "left" }) do
                            if rots[k] ~= false then n = n + 1 end
                        end
                        return n
                    end
                    local function makeDirItem(key, title)
                        return {
                            text = title,
                            checked_func = function() return rots[key] ~= false end,
                            ios_toggle = true,
                            keep_menu_open = true,
                            callback = function()
                                local is_on = (rots[key] ~= false)
                                if is_on and countEnabled() <= 2 then
                                    local InfoMessage = require("ui/widget/infomessage")
                                    UIManager:show(InfoMessage:new{
                                        text = _("At least 2 orientations must remain enabled."),
                                        timeout = 2,
                                    })
                                    return
                                end
                                rots[key] = not is_on
                                saveConfigAndRefresh()
                            end,
                        }
                    end
                    return {
                        makeDirItem("up",    _("Up (Portrait)")),
                        makeDirItem("down",  _("Down (Inverted Portrait)")),
                        makeDirItem("right", _("Right (Landscape)")),
                        makeDirItem("left",  _("Left (Inverted Landscape)")),
                    }
                end,
            })
            return adv
        end,
    }

    local style_menu_item = {
        text = _("Style"),
        sub_item_table_func = function()
            return {
                {
                    text_func = function()
                        local cur_id = config.panel_layout or "classic"
                        local cur_name = cur_id
                        local s_num = cur_id:match("^custom_(%d+)$")
                        if s_num then
                            local slot = config.custom_layouts and config.custom_layouts[cur_id]
                            cur_name = (slot and slot.name and slot.name ~= "") and slot.name or (_("Custom Layout ") .. s_num)
                        elseif NeoLayouts then
                            for _i, l in ipairs(NeoLayouts.listLayouts()) do
                                if l.id == cur_id then cur_name = _(l.name); break end
                            end
                        end
                        return T(_("Panel theme: %1"), cur_name)
                    end,
                    sub_item_table_func = function()
                        local l_items = {}
                        local layouts = NeoLayouts and NeoLayouts.listLayouts() or {}
                        config.hidden_builtin_layouts = config.hidden_builtin_layouts or {}
                        for _i, l in ipairs(layouts) do
                            local lid = l.id
                            local is_locked = (lid == "classic" or l.locked == true)
                            if is_locked or not config.hidden_builtin_layouts[lid] then
                                local entry = {
                                    text = _(l.name),
                                    radio = true,
                                    checked_func = function() return (config.panel_layout or "classic") == lid end,
                                    keep_menu_open = true,
                                    callback = function(tm)
                                        config.panel_layout = lid
                                        if NeoLayouts and NeoLayouts.getPresetWidgets then
                                            config.enabled_widgets = NeoLayouts.getPresetWidgets(lid)
                                        else
                                            config.enabled_widgets = {}
                                        end
                                        config.vslider_grid_pos = {}
                                        config.vslider_wide = {}
                                        config.vslider_tall = {}
                                        saveConfigAndRefresh()
                                        if tm and tm.updateItems then tm:updateItems(tm.page or 1) end
                                    end,
                                }
                                -- Long-press to delete any non-Classic style (Classic can NEVER be deleted)
                                if not is_locked then
                                    entry.hold_callback = function(tm)
                                        UIManager:show(ConfirmBox:new{
                                            text = _("Delete this style?") .. "\n\n" .. _(l.name),
                                            ok_text = _("Delete"),
                                            cancel_text = _("Cancel"),
                                            ok_callback = function()
                                                config.hidden_builtin_layouts[lid] = true
                                                if config.panel_layout == lid then
                                                    config.panel_layout = "classic"
                                                    config.enabled_widgets = {}
                                                end
                                                saveConfigAndRefresh()
                                                if tm and tm.updateItems then tm:updateItems(tm.page or 1) end
                                            end,
                                        })
                                    end
                                end
                                table.insert(l_items, entry)
                            end
                        end

                        config.custom_layouts = config.custom_layouts or {}
                        local visible_slots = 5
                        for s = 5, 9 do
                            local all_filled = true
                            for k = 1, s do
                                if not config.custom_layouts["custom_" .. tostring(k)] then
                                    all_filled = false
                                    break
                                end
                            end
                            if all_filled then visible_slots = s + 1 else break end
                        end

                        for s = 1, visible_slots do
                            local slot_num = s
                            local skey = "custom_" .. tostring(slot_num)
                            local saved = config.custom_layouts[skey]
                            local disp_name = (saved and saved.name and saved.name ~= "")
                                and saved.name
                                or (_("Custom Layout ") .. tostring(slot_num))
                            local c_entry = {
                                text = disp_name .. (saved and "" or (" (" .. _("Empty") .. ")")),
                                separator = (slot_num == 1),
                                radio = true,
                                enabled = (saved ~= nil),
                                checked_func = function() return config.panel_layout == skey end,
                                keep_menu_open = true,
                                callback = function(tm)
                                    if config.custom_layouts[skey] then
                                        config.panel_layout = skey
                                        config.enabled_widgets = deepcopy(config.custom_layouts[skey].widgets or {})
                                        saveConfigAndRefresh()
                                        if tm and tm.updateItems then tm:updateItems(tm.page or 1) end
                                    end
                                end,
                            }
                            if saved then
                                c_entry.hold_callback = function(tm)
                                    UIManager:show(ConfirmBox:new{
                                        text = _("Delete this custom layout?") .. "\n\n" .. disp_name,
                                        ok_text = _("Delete"),
                                        cancel_text = _("Cancel"),
                                        ok_callback = function()
                                            config.custom_layouts[skey] = nil
                                            if config.panel_layout == skey then
                                                config.panel_layout = "classic"
                                                config.enabled_widgets = {}
                                            end
                                            saveConfigAndRefresh()
                                            if tm and tm.updateItems then tm:updateItems(tm.page or 1) end
                                        end,
                                    })
                                end
                            end
                            table.insert(l_items, c_entry)
                        end
                        if next(config.hidden_builtin_layouts or {}) ~= nil then
                            table.insert(l_items, {
                                text = _("Restore Hidden Styles"),
                                separator = true,
                                keep_menu_open = true,
                                callback = function(tm)
                                    config.hidden_builtin_layouts = {}
                                    saveConfigAndRefresh()
                                    local InfoMessage = require("ui/widget/infomessage")
                                    UIManager:show(InfoMessage:new{ text = _("All built-in styles restored."), timeout = 1.5 })
                                    if tm and tm.updateItems then tm:updateItems(1) end
                                end,
                            })
                        end
                        return l_items
                    end,
                },
                {
                    text_func = function()
                        local cur_id = config.icon_pack or "auto"
                        local cur_name = cur_id
                        if NeoTheme then
                            for _i, p in ipairs(NeoTheme.listPacks()) do
                                if p.id == cur_id then cur_name = p.name; break end
                            end
                        end
                        return T(_("Icon pack: %1"), cur_name)
                    end,
                    sub_item_table_func = function()
                        local pack_items = {}
                        local packs = NeoTheme and NeoTheme.listPacks() or {}
                        for _i, p in ipairs(packs) do
                            local pid = p.id
                            table.insert(pack_items, {
                                text = p.name,
                                radio = true,
                                checked_func = function() return (config.icon_pack or "auto") == pid end,
                                keep_menu_open = true,
                                callback = function(tm)
                                    config.icon_pack = pid
                                    clearNeoIconCache(tm)
                                    saveConfigAndRefresh()
                                    if tm and tm.updateItems then tm:updateItems(tm.page or 1) end
                                end,
                            })
                        end
                        return pack_items
                    end,
                },
                {
                    text = _("Layout Edit Mode (Hold Settings button)"),
                    separator = true,
                    keep_menu_open = true,
                    callback = function(tm)
                        if tm and tm.switchMenuTab then
                            tm:switchMenuTab(1)
                            if button_defs and button_defs.settings and button_defs.settings.hold_callback then
                                button_defs.settings.hold_callback(tm)
                            end
                        end
                    end,
                },
                {
                    text = _("Restore Deleted Icons"),
                    enabled_func = function() return utils and utils.hasDeletedIcons and utils.hasDeletedIcons() end,
                    keep_menu_open = true,
                    callback = function()
                        if utils and utils.restoreAllDeletedIcons then
                            utils.restoreAllDeletedIcons()
                            clearNeoIconCache()
                            local InfoMessage = require("ui/widget/infomessage")
                            UIManager:show(InfoMessage:new{ text = _("Deleted icons restored."), timeout = 1.5 })
                        end
                    end,
                },
            }
        end,
    }

    local root = {
        {
            text = C_("Buttons"),
            sub_item_table = buttons_section,
        },
        style_menu_item,
    }
    for idx, item in ipairs(slider_items) do
        table.insert(root, item)
    end
    table.insert(root, advanced_settings_item)
    if NeoBackup and type(NeoBackup.buildMenuItems) == "function" then
        table.insert(root, {
            text = _("Backup & Transfer"),
            sub_item_table_func = function()
                return NeoBackup.buildMenuItems(
                    function() return config end,
                    function(imported)
                        for k, v in pairs(imported) do
                            config[k] = deepcopy(v)
                        end
                        clearNeoIconCache()
                        registerAllCustomButtonDispatchers()
                        saveConfigAndRefresh()
                    end
                )
            end,
        })
    end
    local ok_upd, NeoUpdater = pcall(require, "common/neo_updater")
    if ok_upd and NeoUpdater and type(NeoUpdater.buildMenuItem) == "function" then
        if #root > 0 then
            root[#root].separator = true
        end
        table.insert(root, NeoUpdater.buildMenuItem(_plugin_root, _))
    end
    return root
end

local function applyTouchMenuPatches()
    local TouchMenu = require("ui/widget/touchmenu")
    if TouchMenu.__neo_qs_patched then return end
    TouchMenu.__neo_qs_patched = true
    
    local TouchMenuItem = nil
    local function findTouchMenuItem(func, depth)
        if depth > 10 or not func then return end
        for i = 1, 100 do
            local name, value = debug.getupvalue(func, i)
            if name == nil then break end
            if name == "TouchMenuItem" and type(value) == "table" then
                TouchMenuItem = value
                return true
            elseif type(value) == "function" then
                if findTouchMenuItem(value, depth + 1) then return true end
            end
        end
    end
    findTouchMenuItem(TouchMenu.updateItems, 1)
    
    if TouchMenuItem and not TouchMenuItem.__neo_ios_toggle_patched then
        TouchMenuItem.__neo_ios_toggle_patched = true
        local orig_mi_init = TouchMenuItem.init
        function TouchMenuItem:init()
            orig_mi_init(self)
            if self.item and self.item.ios_toggle and self.item.checked_func and NeoToggle then
                local CenterContainer = require("ui/widget/container/centercontainer")
                local HorizontalSpan = require("ui/widget/horizontalspan")
                local Size = require("ui/size")
                local Geom = require("ui/geometry")
                
                local toggle = NeoToggle:new{
                    value_func = function() return self.item.checked_func() == true end,
                }
                local toggle_size = toggle:getSize()
                local text_w = self.item_frame[1][2]
                local orig_left_w = self.item_frame[1][1] and self.item_frame[1][1]:getSize().w or Size.padding.default
                
                if text_w then
                    self.item_frame[1][1] = HorizontalSpan:new{ width = orig_left_w }
                    self.item_frame[1][2] = text_w
                    self.item_frame[1][3] = HorizontalSpan:new{ width = math.max(0, self.dimen.w - text_w:getSize().w - toggle_size.w - orig_left_w - Size.padding.default * 2) }
                    self.item_frame[1][4] = CenterContainer:new{
                        dimen = Geom:new{ w = toggle_size.w },
                        toggle,
                    }
                    self.item_frame[1]._size = nil
                    self.item_frame[1]:getSize()
                end
            end
        end

        local orig_mi_onTapSelect = TouchMenuItem.onTapSelect
        function TouchMenuItem:onTapSelect(arg, ges)
            local res = orig_mi_onTapSelect(self, arg, ges)
            if self.item and self.item.ios_toggle and self.dimen then
                UIManager:setDirty(self.menu or self.show_parent or "ui", function()
                    return "ui", self.dimen
                end)
            end
            return res
        end
    end

    local orig_onMenuSelect = TouchMenu.onMenuSelect
    TouchMenu.onMenuSelect = function(self, item, tap_on_checkmark)
        if NeoCaptureState and NeoCaptureState.active then
            local text = item.text or (item.text_func and item.text_func())
            if text and (item.sub_item_table or item.sub_item_table_func) then
                table.insert(NeoCaptureState.path, text)
            end
        end
        return orig_onMenuSelect(self, item, tap_on_checkmark)
    end

    local orig_backToUpperMenu = TouchMenu.backToUpperMenu
    TouchMenu.backToUpperMenu = function(self, no_close)
        if NeoCaptureState and NeoCaptureState.active and #NeoCaptureState.path > 0 then
            table.remove(NeoCaptureState.path)
        end
        return orig_backToUpperMenu(self, no_close)
    end

    local orig_onMenuHold = TouchMenu.onMenuHold
    TouchMenu.onMenuHold = function(self, item, text_truncated)
        if NeoCaptureState and NeoCaptureState.active then
            local text = item.text or (item.text_func and item.text_func())
            if text then
                local full_path = {}
                for _i, p in ipairs(NeoCaptureState.path) do table.insert(full_path, p) end
                table.insert(full_path, text)
                
                local is_submenu = (item.sub_item_table ~= nil) or (item.sub_item_table_func ~= nil)
                local cb = NeoCaptureState.cb
                local target_cb = cb
                if cb then
                    cb.action = {
                        neo_menu_path  = full_path,
                        neo_is_submenu = is_submenu or nil,
                    }
                    if not cb.label or cb.label == "" then
                        cb.label = text .. (is_submenu and " ▶" or "")
                    end
                    registerCustomButtonDispatcher(cb)
                    saveConfig()
                else
                    -- Create new button using config directly (same as manual button creation)
                    config.next_custom_id = (config.next_custom_id or 0) + 1
                    local btn_id = "cb_" .. tostring(config.next_custom_id)
                    local new_cb = {
                        id     = btn_id,
                        label  = text .. (is_submenu and " ▶" or ""),
                        icon   = "button",
                        action = {
                            type           = "koreader_menu",
                            neo_menu_path  = full_path,
                            neo_is_submenu = is_submenu or nil,
                        },
                    }
                    -- custom_buttons is an array (list) in this plugin
                    config.custom_buttons = config.custom_buttons or {}
                    table.insert(config.custom_buttons, new_cb)
                    addButtonToAllProfiles(btn_id, true)
                    registerCustomButtonDispatcher(new_cb)
                    saveConfig()
                    target_cb = new_cb
                end
                
                NeoCaptureState.active = false
                NeoCaptureState.cb = nil
                NeoCaptureState.path = {}
                
                self:closeMenu()
                local InfoMessage = require("ui/widget/infomessage")
                UIManager:show(InfoMessage:new{ text = _("Action captured successfully!"), timeout = 1.5 })
                -- Return directly to the standalone custom button editor
                if target_cb then
                    UIManager:scheduleIn(0.25, function()
                        if openCustomButtonEditor and openCustomButtonEditor(target_cb, nil) then
                            return
                        end
                        local main_ui = getMainUI()
                        local menu_obj = main_ui and main_ui.menu
                        if menu_obj and menu_obj.onShowMenu then
                            menu_obj:onShowMenu()
                            local tm = menu_obj.menu_container and menu_obj.menu_container[1]
                            if tm and tm.switchMenuTab then
                                local sub_items = buildCustomButtonSubItems(target_cb)
                                tm.item_table_stack = { buildSettingsMenuItems() }
                                tm.item_table = sub_items
                                tm:updateItems(1)
                            end
                        end
                    end)
                end
                return true
            end
        end
        return orig_onMenuHold(self, item, text_truncated)
    end

    local orig_closeMenu = TouchMenu.closeMenu
    TouchMenu.closeMenu = function(self, ...)
        _preview_profile_override = nil
        self._neo_edit = nil
        cleanupPanelRefs(self)
        self._qs_refs = nil
        NeoSlider.uninstallRawFinger(self)
        if orig_closeMenu then return orig_closeMenu(self, ...) end
    end

    local orig_onCloseWidget = TouchMenu.onCloseWidget
    TouchMenu.onCloseWidget = function(self, ...)
        _preview_profile_override = nil
        self._neo_edit = nil
        cleanupPanelRefs(self)
        self._qs_refs = nil
        NeoSlider.uninstallRawFinger(self)
        if orig_onCloseWidget then return orig_onCloseWidget(self, ...) end
    end

    local orig_onClose = TouchMenu.onClose
    TouchMenu.onClose = function(self)
        _preview_profile_override = nil
        self._neo_edit = nil
        cleanupPanelRefs(self)
        self._qs_refs = nil
        NeoSlider.uninstallRawFinger(self)
        if NeoCaptureState and NeoCaptureState.active then
            NeoCaptureState.active = false
            NeoCaptureState.cb = nil
            NeoCaptureState.path = {}
            local InfoMessage = require("ui/widget/infomessage")
            UIManager:show(InfoMessage:new{ text = _("Capture cancelled."), timeout = 2 })
        end
        if orig_onClose then return orig_onClose(self) end
    end

    local orig_init = TouchMenu.init
    function TouchMenu:init()
        -- Always reset profile preview override on fresh menu open
        _preview_profile_override = nil
        _editing_profile = getActiveContext()
        if NeoTheme and _plugin_root then
            NeoTheme.syncTabIcon(_plugin_root, config and config.icon_pack)
        end
        if not self._kostyle_live_reinit then
            if config.open_by_default then
                self.last_index = 1
            elseif not self.last_index or self.last_index == 1 then
                self.last_index = 2
            end
        end
        orig_init(self)
        if NeoFooterShortcut and config and config.show_clock_shortcut ~= false then
            self._neo_footer_injected = nil
            local shortcut_icon = resolveIconCached("quicksettings_new") or resolveIconCached("neo")
            NeoFooterShortcut.inject(self, {
                enabled   = true,
                icon_file = shortcut_icon,
                on_tap    = function()
                    if self.item_table_stack then
                        self.item_table_stack = { self.item_table }
                    end
                    self.item_table = buildSettingsMenuItems()
                    self:updateItems(1)
                end,
                on_hold   = function()
                    if self.switchMenuTab then
                        self:switchMenuTab(1)
                    end
                    if self._neo_enter_edit_mode then
                        self._neo_enter_edit_mode(self)
                    end
                end,
            })
        end
        local sw = Screen:getWidth()
        local sh = Screen:getHeight()
        local full_range = Geom:new{ x=0, y=0, w=sw, h=sh }
        self.ges_events.HoldCloseAllMenus = {
            GestureRange:new{ ges = "hold",         range = full_range }
        }
        self.ges_events.PanCloseAllMenus = {
            GestureRange:new{ ges = "pan",          range = full_range }
        }
        self.ges_events.HoldPanCloseAllMenus = {
            GestureRange:new{ ges = "hold_pan",     range = full_range }
        }
        self.ges_events.PanReleaseCloseAllMenus = {
            GestureRange:new{ ges = "pan_release",  range = full_range }
        }
        self.ges_events.HoldReleaseCloseAllMenus = {
            GestureRange:new{ ges = "hold_release", range = full_range }
        }
        self.ges_events.MultiSwipe = {
            GestureRange:new{ ges = "multiswipe",   range = full_range }
        }
    end

    local orig_updateItems = TouchMenu.updateItems
    function TouchMenu:updateItems(target_page, target_item_id)
        if not self.item_table or not self.item_table.panel then
            cleanupPanelRefs(self)
            self._qs_refs = nil
            NeoSlider.uninstallRawFinger(self)
            return orig_updateItems(self, target_page, target_item_id)
        end

        cleanupPanelRefs(self)

        if not self._qs_refs then
            self._qs_slider_locked = true
            UIManager:scheduleIn(0.05, function() self._qs_slider_locked = false end)
        end
        if self._neo_get_raw_sliders then
            NeoSlider.installRawFinger(self, self._neo_get_raw_sliders, self._neo_can_raw_slider)
        end

        local old_selected
        if self.selected then
            old_selected = { x = self.selected.x, y = self.selected.y }
        end

        self.item_group:clear()
        self.layout = {}
        table.insert(self.item_group, self.bar)
        table.insert(self.layout, self.bar.icon_widgets)

        local panel_fn = self.item_table.panel
        local ok, panel = pcall(panel_fn, self)
        if ok and panel then
            table.insert(self.item_group, panel)
        else
            logger.err("Neo QS panel error:", panel)
            table.insert(self.item_group, TextWidget:new{
                text = "Panel error: " .. tostring(panel),
                face = Font:getFace("cfont", 16),
            })
        end

        local qs_refs = self._qs_refs
        if qs_refs and qs_refs.button_layout_row and #qs_refs.button_layout_row > 0 then
            table.insert(self.layout, qs_refs.button_layout_row)
        end

        table.insert(self.item_group, self.footer_top_margin)
        table.insert(self.item_group, self.footer)
        self.page_info_text:setText("")
        if self._kostyle_page_pill then
            self._kostyle_page_pill.bordersize = 0
            if self._kostyle_theme and self._kostyle_theme.window_bg then
                self._kostyle_page_pill.background = self._kostyle_theme.window_bg
            end
        end
        self.page_info_left_chev:showHide(false)
        self.page_info_right_chev:showHide(false)
        self.page_info_left_chev:enableDisable(false)
        self.page_info_right_chev:enableDisable(false)
        
        local time_info_txt = datetime.secondsToHour(os.time(), G_reader_settings:isTrue("twelve_hour_clock"))
        local powerd = Device:getPowerDevice()
        if Device:hasBattery() then
            local batt_lvl = powerd:getCapacity()
            if self._kostyle_active then
                -- Keep KOStyle's compact width so theme button + clock/battery never overflow right edge
                time_info_txt = BD.wrap(time_info_txt) .. " " .. BD.wrap(batt_lvl .. "%")
            else
                local batt_symbol = powerd:getBatterySymbol(powerd:isCharged(), powerd:isCharging(), batt_lvl)
                time_info_txt = BD.wrap(time_info_txt) .. " " .. BD.wrap("⌁") .. BD.wrap(batt_symbol) ..  BD.wrap(batt_lvl .. "%")
                if Device:hasAuxBattery() and powerd:isAuxBatteryConnected() then
                    local aux_batt_lvl = powerd:getAuxCapacity()
                    local aux_batt_symbol = powerd:getBatterySymbol(powerd:isAuxCharged(), powerd:isAuxCharging(), aux_batt_lvl)
                    time_info_txt = time_info_txt .. " " .. BD.wrap("+") .. BD.wrap(aux_batt_symbol) ..  BD.wrap(aux_batt_lvl .. "%")
                end
            end
        end
        if self.time_info and self.time_info.setText then
            self.time_info:setText(time_info_txt)
        end

        local old_dimen = self.dimen:copy()
        if self._kostyle_active then
            self.dimen.w = (self.screen_size and self.screen_size.w) or self.width
            self.dimen.h = (self.menu_frame and self.menu_frame.getSize)
                and self.menu_frame:getSize().h
                or (self.item_group:getSize().h + self.bordersize * 2 + self.padding)
        else
            self.dimen.w = self.width
            self.dimen.h = self.item_group:getSize().h + self.bordersize * 2 + self.padding
        end

        if old_selected then
            local row = self.layout[old_selected.y]
            if row and row[old_selected.x] then
                self:moveFocusTo(old_selected.x, old_selected.y, 0)
            else
                self:moveFocusTo(self.cur_tab, 1, FocusManager.NOT_FOCUS)
            end
        else
            self:moveFocusTo(self.cur_tab, 1, FocusManager.NOT_FOCUS)
        end

        local keep_bg = old_dimen and self.dimen.h >= old_dimen.h
        local in_edit = (self._neo_edit and self._neo_edit.active == true)
        local need_flash = (not in_edit) and (self.is_fresh or (not keep_bg))
        if self._kostyle_tab_switched then
            self._kostyle_tab_switch_cnt = (self._kostyle_tab_switch_cnt or 0) + 1
            if self._kostyle_tab_switch_cnt >= 4 then
                need_flash = true
                self._kostyle_tab_switch_cnt = 0
            end
            self._kostyle_tab_switched = false
        end
        local stack = UIManager._window_stack
        local is_top = true
        if stack and #stack > 0 then
            local top_w = stack[#stack] and stack[#stack].widget
            if top_w and top_w ~= self and top_w ~= self.show_parent then
                is_top = false
            end
        end
        local dirty_target = is_top and ((self.is_fresh or keep_bg) and self.show_parent or "all") or "all"
        UIManager:setDirty(dirty_target, function()
            local refresh_dimen = old_dimen and old_dimen:combine(self.dimen) or self.dimen
            local refresh_type = "ui"
            if need_flash and is_top then
                refresh_type = "flashui"
                self.is_fresh = false
            end
            return refresh_type, refresh_dimen
        end)
    end

    local orig_onTap = TouchMenu.onTapCloseAllMenus
    function TouchMenu:onTapCloseAllMenus(arg, ges_ev)
        if self._qs_refs and self.item_table and self.item_table.panel then
            if handlePanelGesture(self, ges_ev, false) then return true end
        end
        return orig_onTap(self, arg, ges_ev)
    end

    function TouchMenu:onHoldCloseAllMenus(arg, ges_ev)
        if NeoFooterShortcut and NeoFooterShortcut.handleHold(self, ges_ev) then
            return true
        end
        if self._qs_refs and self.item_table and self.item_table.panel then
            handlePanelGesture(self, ges_ev, true)
        end
        return true
    end

    NeoSlider.installTouchMenuHooks(TouchMenu, {
        in_panel_mode = function(tm)
            return tm._qs_refs ~= nil
               and tm.item_table ~= nil
               and tm.item_table.panel ~= nil
        end,
        get_sliders = function(tm)
            local refs = tm._qs_refs
            if not refs then return {} end
            local sliders = {}
            for idx, sr in ipairs(refs.sliders or {}) do
                table.insert(sliders, sr.slider)
            end
            return sliders
        end,
        is_locked           = function(tm) return tm._qs_slider_locked end,
        pan_fallback        = function(tm, ges)
            local edit_st = tm._neo_edit
            if not (edit_st and edit_st.active and tm._qs_refs) then return false end
            if not tm._neo_drag_id then
                local start_cell = findGridCellAt(tm._qs_refs, (ges and (ges.start_pos or ges.pos)) or nil)
                if start_cell and start_cell.id then
                    tm._neo_drag_id = start_cell.id
                    edit_st.selected_id = start_cell.id
                end
            end
            return true -- prevent TouchMenu close while dragging in Edit Mode
        end,
        pan_release_fallback = function(tm, ges)
            local edit_st = tm._neo_edit
            if not (edit_st and edit_st.active and tm._qs_refs) then return false end
            local drag_id = tm._neo_drag_id
            tm._neo_drag_id = nil
            if drag_id and ges and ges.pos then
                local target_cell = findGridCellAt(tm._qs_refs, ges.pos)
                if target_cell then
                    applyGridDragOrDrop(tm, drag_id, target_cell)
                end
            end
            return true
        end,
        swipe_fallback      = function(tm, ges)
            local edit_st = tm._neo_edit
            if edit_st and edit_st.active and tm._qs_refs and ges then
                local drag_id = tm._neo_drag_id
                tm._neo_drag_id = nil
                local start_pos = ges.pos
                local end_pos = ges.end_pos or ges.pos
                if not drag_id and start_pos then
                    local sc = findGridCellAt(tm._qs_refs, start_pos)
                    if sc and sc.id then drag_id = sc.id end
                end
                if drag_id and end_pos then
                    local tc = findGridCellAt(tm._qs_refs, end_pos)
                    if tc and applyGridDragOrDrop(tm, drag_id, tc) then
                        return true
                    end
                end
                return true
            end
            -- Check swipeable widgets (e.g. Recent Books finger swipe!)
            if tm._qs_refs and ges and ges.pos then
                for _i, ws in ipairs(tm._qs_refs.widget_swipes or {}) do
                    local d = ws.widget and ws.widget.dimen
                    if d and ges.pos:intersectWith(d) then
                        if ws.on_swipe and ws.on_swipe(ges.direction) then
                            return true
                        end
                    end
                end
            end
            handlePanelGesture(tm, ges, false)
        end,
        multiswipe_fallback = function(tm, ges) handlePanelGesture(tm, ges, false) end,
    })

    local orig_switchMenuTab = TouchMenu.switchMenuTab
    function TouchMenu:switchMenuTab(tab_num)
        orig_switchMenuTab(self, tab_num)
        if config.open_by_default then
            self.last_index = 1
        end
    end

    local orig_onClose = TouchMenu.onCloseWidget
    function TouchMenu:onCloseWidget()
        cleanupPanelRefs(self)
        NeoSlider.uninstallRawFinger(self)
        self._qs_refs = nil
        self._qs_opening_pan = false
        config_backup = nil
        if orig_onClose then orig_onClose(self) end
    end

    local orig_onPrevPage = TouchMenu.onPrevPage
    if orig_onPrevPage then
        function TouchMenu:onPrevPage()
            if self.item_table and self.item_table.panel then return true end
            return orig_onPrevPage(self)
        end
    end
    local orig_onNextPage = TouchMenu.onNextPage
    if orig_onNextPage then
        function TouchMenu:onNextPage()
            if self.item_table and self.item_table.panel then return true end
            return orig_onNextPage(self)
        end
    end
end

local quick_settings_tab = {
    id      = "neo_quicksettings",
    icon    = "neo",
    remember = false,
    panel   = createQuickSettingsPanel,
            sub_item_table_func = buildSettingsMenuItems,
}

local _plugin_folder = _src:match("([^/]+)%.koplugin/main%.lua$") or "neo_quicksetting"
NeoQuickSettings = WidgetContainer:extend{
    name    = _plugin_folder,
    version = 1,
}


local _kostyle_subscribed = false
function NeoQuickSettings:init()
    if not _kostyle_subscribed then
        local api = NeoTheme and NeoTheme.getKOStyleAPI and NeoTheme.getKOStyleAPI()
        if api and type(api.onChange) == "function" then
            _kostyle_subscribed = true
            api.onChange(function()
                clearNeoIconCache()
            end)
        end
    end
    local Dispatcher = require("dispatcher")
    if self.onDispatcherRegisterActions then self:onDispatcherRegisterActions() end
    -- Cache UI reference: distinguish ReaderUI (has document) from FileManager
    if self.ui then
        -- ReaderUI always has 'file' or 'view' (ReaderView), FileManager has 'path'
        if self.ui.document ~= nil or self.ui.file ~= nil or self.ui.view ~= nil then
            _cached_reader_ui = self.ui
        else
            _cached_fm_ui = self.ui
        end
    end
    applyTouchMenuPatches()
    local ok_upd, NeoUpdater = pcall(require, "common/neo_updater")
    if ok_upd and NeoUpdater and type(NeoUpdater.scheduleAutoCheck) == "function" then
        NeoUpdater.scheduleAutoCheck(_plugin_root, C_)
    end

    -- Helper: check if this plugin is enabled in plugin manager
    local function isPluginEnabled()
        local ok_pm, PluginLoader = pcall(require, "pluginloader")
        if ok_pm and PluginLoader and PluginLoader.enabled_plugins then
            return PluginLoader.enabled_plugins[_plugin_folder] ~= false
        end
        -- Fallback: check the plugin settings file
        local ok_ds, DataStorage2 = pcall(require, "datastorage")
        if ok_ds then
            local ok_ls, LuaSettings2 = pcall(require, "luasettings")
            if ok_ls then
                local plugins_settings_path = DataStorage2:getSettingsDir() .. "/plugins.lua"
                local ok_open, ps = pcall(function() return LuaSettings2:open(plugins_settings_path) end)
                if ok_open and ps then
                    local disabled = ps:readSetting("disabled_plugins") or {}
                    return disabled[_plugin_folder] ~= true
                end
            end
        end
        return true -- assume enabled if can't check
    end

    local function injectTab(menu_class)
        if not menu_class or menu_class.__neo_qs_tab_injected then return end
        menu_class.__neo_qs_tab_injected = true
        local orig = menu_class.setUpdateItemTable
        menu_class.setUpdateItemTable = function(m_self)
            orig(m_self)
            -- Remove any previously injected tab first
            if type(m_self.tab_item_table) == "table" then
                for i = #m_self.tab_item_table, 1, -1 do
                    if m_self.tab_item_table[i].id == "neo_quicksettings" then
                        table.remove(m_self.tab_item_table, i)
                        break
                    end
                end
                -- Only re-inject if plugin is still enabled
                if isPluginEnabled() then
                    table.insert(m_self.tab_item_table, 1, quick_settings_tab)
                end
            end
            
            if m_self.menu_items and isPluginEnabled() then
                if m_self.menu_items.exit and type(m_self.menu_items.exit.callback) == "function" and not m_self.menu_items.exit.__neo_patched then
                    m_self.menu_items.exit.__neo_patched = true
                    m_self.menu_items.exit.callback = function()
                        local ic = (config.custom_builtin_icons and config.custom_builtin_icons.exit) or "quick_exit_new"
                        UIManager:show(SlideConfirmBox:new{
                            title     = _("Exit?"),
                            text      = _("Swipe to exit"),
                            icon      = "quick_exit",
                            icon_file = resolveIconCached(ic),
                            on_confirm = function() UIManager:broadcastEvent(Event:new("Exit")) end
                        })
                    end
                end

                if m_self.menu_items.restart_koreader and type(m_self.menu_items.restart_koreader.callback) == "function" and not m_self.menu_items.restart_koreader.__neo_patched then
                    m_self.menu_items.restart_koreader.__neo_patched = true
                    m_self.menu_items.restart_koreader.callback = function()
                        local ic = (config.custom_builtin_icons and config.custom_builtin_icons.restart) or "quick_restart_new"
                        UIManager:show(SlideConfirmBox:new{
                            title     = _("Restart?"),
                            text      = _("Swipe to start"),
                            icon      = "quick_restart",
                            icon_file = resolveIconCached(ic),
                            on_confirm = function() UIManager:broadcastEvent(Event:new("Restart")) end
                        })
                    end
                end

                if m_self.menu_items.poweroff and type(m_self.menu_items.poweroff.callback) == "function" and not m_self.menu_items.poweroff.__neo_patched then
                    m_self.menu_items.poweroff.__neo_patched = true
                    m_self.menu_items.poweroff.callback = function()
                        UIManager:show(SlideConfirmBox:new{
                            title     = _("Power off?"),
                            text      = _("Swipe to exit"),
                            icon      = "quick_exit",
                            icon_file = resolveIconCached("power"),
                            on_confirm = function() UIManager:nextTick(UIManager.poweroff_action) end
                        })
                    end
                end

                if m_self.menu_items.reboot and type(m_self.menu_items.reboot.callback) == "function" and not m_self.menu_items.reboot.__neo_patched then
                    m_self.menu_items.reboot.__neo_patched = true
                    m_self.menu_items.reboot.callback = function()
                        local ic = (config.custom_builtin_icons and config.custom_builtin_icons.restart) or "quick_restart_new"
                        UIManager:show(SlideConfirmBox:new{
                            title     = _("Reboot device?"),
                            text      = _("Swipe to start"),
                            icon      = "quick_restart",
                            icon_file = resolveIconCached(ic),
                            on_confirm = function() UIManager:nextTick(UIManager.reboot_action) end
                        })
                    end
                end
            end
        end
    end

    local ok_fm, FileManagerMenu = pcall(require, "apps/filemanager/filemanagermenu")
    if ok_fm then injectTab(FileManagerMenu) end

    local ok_rm, ReaderMenu = pcall(require, "apps/reader/modules/readermenu")
    if ok_rm then injectTab(ReaderMenu) end

    -- Do NOT inject into menu_order tables - KOReader manages those via registerToMainMenu

    if self.ui and self.ui.menu and self.ui.menu.registerToMainMenu then
        self.ui.menu:registerToMainMenu(self)
    end
end

function NeoQuickSettings:onFlushSettings()
    saveConfig()
end

function NeoQuickSettings:addToMainMenu(menu_items)
    -- Use the actual plugin folder name as key so disable works correctly
    menu_items[_plugin_folder] = {
        text = C_("Neo Quick Settings"),
        sub_item_table_func = function()
            return buildSettingsMenuItems()
        end,
    }
end


function NeoQuickSettings:onDispatcherRegisterActions()
    local Dispatcher = require("dispatcher")
    Dispatcher:registerAction("neo_capture_menu_action", { category="none", event="NeoCaptureMenuItem", title=_("Capture Menu Item (Neo)"), general=true })
    Dispatcher:registerAction("neo_open_light_presets", { category="none", event="NeoOpenLightPresets", title=_("Neo Quick Settings: Open Light Presets"), general=true })
    Dispatcher:registerAction("neo_open_edit_mode", { category="none", event="NeoOpenEditMode", title=_("Neo Quick Settings: Open Edit Mode"), general=true })
    registerAllCustomButtonDispatchers()
    -- Sync tab icon on startup and listen for KOStyle icon pack / theme changes
    clearNeoIconCache()
    if NeoTheme and _plugin_root then
        UIManager:scheduleIn(0, function()
            NeoTheme.ensureTabIconGuard()
            NeoTheme.syncTabIcon(_plugin_root, config and config.icon_pack)
        end)
    end
    local ks_api = NeoTheme and NeoTheme.getKOStyleAPI()
    if ks_api and type(ks_api.onChange) == "function" then
        ks_api.onChange(function()
            clearNeoIconCache()
        end)
    end
end

function NeoQuickSettings:onNeoRunCustomButton(btn_id)
    if not btn_id or not config then return false end
    for _i, arr in ipairs({ config.custom_buttons or {}, config.user_builtin_buttons or {} }) do
        for _i, cb in ipairs(arr) do
            if cb.id == btn_id and cb.action then
                return executeCustomButtonAction(cb.action)
            end
        end
    end
    return false
end

function NeoQuickSettings:onNeoCaptureMenuItem()
    NeoCaptureState.active = true
    NeoCaptureState.path = {}
    NeoCaptureState.cb = nil -- flag to indicate creating a new button
    local InfoMessage = require("ui/widget/infomessage")
    UIManager:show(InfoMessage:new{ text = _("Navigate to any KOReader menu and LONG PRESS an item!"), timeout = 4 })
    return true
end

function NeoQuickSettings:onNeoOpenLightPresets()
    if NeoLightPresets and NeoLightPresets.show then
        NeoLightPresets.show(Device:getPowerDevice(), nil)
        return true
    end
    return false
end

function NeoQuickSettings:onNeoOpenEditMode()
    local main_ui = getMainUI()
    local menu_obj = main_ui and main_ui.menu
    if menu_obj and menu_obj.onShowMenu then
        menu_obj:onShowMenu()
        local tm = menu_obj.menu_container and menu_obj.menu_container[1]
        if tm then
            if tm.switchMenuTab then tm:switchMenuTab(1) end
            if tm._neo_enter_edit_mode then
                tm._neo_enter_edit_mode(tm)
            end
            return true
        end
    end
    return false
end

function NeoQuickSettings:onReaderReady()
    _is_in_reader = true
    if NeoLightSchedule and config then
        NeoLightSchedule.applyIfNeeded(config)
    end
end

function NeoQuickSettings:onCloseDocument()
    _is_in_reader = false
    _cached_reader_ui = nil
    local ok_w, NeoWidgets = pcall(require, "common/neo_widgets")
    if ok_w and NeoWidgets and NeoWidgets.onCloseDocument then
        NeoWidgets.onCloseDocument()
    end
end

return NeoQuickSettings
