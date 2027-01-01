local gettext = require("gettext")

local _src = debug.getinfo(1, "S").source or ""
local _plugin_root = (_src:sub(1, 1) == "@") and _src:sub(2):match("^(.*)[/\\][^/\\]+$") or nil
if _plugin_root and _plugin_root:sub(1, 1) ~= "/" and not _plugin_root:match("^%a:") then
    local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
    local cwd = ok_lfs and lfs and lfs.currentdir()
    if cwd then _plugin_root = cwd .. "/" .. _plugin_root end
end

local I18N = {}
local dict = {}
local ctx_dict = {}
local current_lang = "en"
local last_raw_lang = nil
local manual_override = false

local function getRawSystemLang()
    if type(gettext) == "table" and gettext.current_lang and gettext.current_lang ~= "" then
        return tostring(gettext.current_lang)
    end
    if G_reader_settings and G_reader_settings.readSetting then
        local lang = G_reader_settings:readSetting("language")
        if lang ~= nil and lang ~= "" then
            return tostring(lang)
        end
        return "C"
    end
    return os.getenv("LANG") or "C"
end

local function normalizeLang(lang)
    local l = tostring(lang or ""):lower()
    if l == "" or l == "c" or l == "posix" or l:sub(1, 2) == "en" then
        return "en"
    elseif l:sub(1, 2) == "tr" then return "tr"
    elseif l:sub(1, 2) == "es" then return "es"
    elseif l:sub(1, 2) == "fr" then return "fr"
    elseif l:sub(1, 2) == "de" then return "de"
    elseif l:sub(1, 2) == "zh" then return "zh_CN"
    elseif l:sub(1, 2) == "ja" then return "ja"
    elseif l:sub(1, 2) == "ru" then return "ru"
    elseif l:sub(1, 2) == "it" then return "it"
    elseif l:sub(1, 2) == "pt" then return "pt_BR"
    elseif l:sub(1, 2) == "ko" then return "ko"
    elseif l:sub(1, 2) == "ar" then return "ar"
    elseif l:sub(1, 2) == "hi" then return "hi"
    end
    return "en"
end

local function unescapePo(s)
    return s:gsub("\\([nrt\"\\])", function(c)
        if c == "n" then return "\n"
        elseif c == "r" then return "\r"
        elseif c == "t" then return "\t"
        else return c
        end
    end)
end

local function parsePoFile(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local res = {}
    local res_ctx = {}
    local mode = nil
    local cur_ctx, cur_id, cur_str = nil, nil, nil

    local function commit()
        if cur_id and cur_id ~= "" and cur_str and cur_str ~= "" then
            if cur_ctx and cur_ctx ~= "" then
                res_ctx[cur_ctx .. "\004" .. cur_id] = cur_str
            end
            res[cur_id] = cur_str
        end
        cur_ctx, cur_id, cur_str = nil, nil, nil
    end

    for raw_line in f:lines() do
        local line = raw_line:gsub("\r$", "")
        if line == "" or line:sub(1, 1) == "#" then
            if cur_id ~= nil and cur_str ~= nil then
                commit()
            end
            mode = nil
        else
            local ctx_s = line:match('^msgctxt%s+"(.*)"%s*$')
            local id_s  = line:match('^msgid%s+"(.*)"%s*$')
            local str_s = line:match('^msgstr%s+"(.*)"%s*$')
            local cont  = line:match('^"(.*)"%s*$')

            if ctx_s then
                if cur_id ~= nil and cur_str ~= nil then commit() end
                cur_ctx = unescapePo(ctx_s)
                mode = "ctx"
            elseif id_s then
                if cur_id ~= nil and cur_str ~= nil then commit() end
                cur_id = unescapePo(id_s)
                mode = "id"
            elseif str_s then
                cur_str = unescapePo(str_s)
                mode = "str"
            elseif cont and mode then
                local u = unescapePo(cont)
                if mode == "ctx" then
                    cur_ctx = (cur_ctx or "") .. u
                elseif mode == "id" then
                    cur_id = (cur_id or "") .. u
                elseif mode == "str" then
                    cur_str = (cur_str or "") .. u
                end
            end
        end
    end
    commit()
    f:close()
    return res, res_ctx
end

local function loadDictForLang(lang)
    if not lang or lang == "en" or not _plugin_root then
        return {}, {}
    end
    local candidates = {
        _plugin_root .. "/l10n/" .. lang .. ".po",
        _plugin_root .. "/l10n/" .. lang .. "/LC_MESSAGES/neo_quicksetting.po",
    }
    for _i, path in ipairs(candidates) do
        local d, cd = parsePoFile(path)
        if d then
            return d, cd or {}
        end
    end
    return {}, {}
end

local function ensureSystemLang()
    if manual_override then return end
    local raw = getRawSystemLang()
    if raw ~= last_raw_lang then
        last_raw_lang = raw
        local target = normalizeLang(raw)
        current_lang = target
        dict, ctx_dict = loadDictForLang(target)
    end
end

function I18N.reload(plugin_lang)
    if not plugin_lang or plugin_lang == "system" then
        manual_override = false
        last_raw_lang = nil
        ensureSystemLang()
    else
        manual_override = true
        local target = normalizeLang(plugin_lang)
        current_lang = target
        dict, ctx_dict = loadDictForLang(target)
    end
end

function I18N.getLanguage()
    ensureSystemLang()
    return current_lang
end

-- Initial load strictly from KOReader's active language
ensureSystemLang()

function I18N.gettext(text)
    if type(text) ~= "string" then return text end
    ensureSystemLang()
    if current_lang == "en" then
        return text
    end
    if dict[text] then
        return dict[text]
    end
    if type(gettext) == "table" or type(gettext) == "function" then
        local ok, res = pcall(gettext, text)
        if ok and res then return res end
    end
    return text
end

function I18N.pgettext(ctx, text)
    if text == nil then
        text = ctx
        ctx = nil
    end
    if type(text) ~= "string" then return text end
    ensureSystemLang()
    if current_lang == "en" then
        return text
    end
    if ctx and ctx_dict[ctx .. "\004" .. text] then
        return ctx_dict[ctx .. "\004" .. text]
    end
    if dict[text] then
        return dict[text]
    end
    if type(gettext) == "table" or type(gettext) == "function" then
        local ok, res = pcall(gettext, text)
        if ok and res then return res end
    end
    return text
end

function I18N.ngettext(msgid, msgid_plural, n)
    if gettext.ngettext then
        return gettext.ngettext(msgid, msgid_plural, n)
    end
    return n == 1 and msgid or msgid_plural
end

return I18N
