_G.nightsense_other_controls = _G.nightsense_other_controls or {}
_G.nightsense_other_wanted_visibility = _G.nightsense_other_wanted_visibility or {}
local our_controls = {}

local tab_items = {
    [0] = "Ragebot",
    [1] = "Resolver",
    [2] = "Render",
    [3] = "Visuals",
    [4] = "Auto Buy",
    [5] = "Auto Buy",
    [6] = "Miscellaneous",
    [7] = "Miscellaneous",
    [8] = "Other",
    [9] = "Configs",
    [10] = "Configs"
}
_G.nightsense_tab_items = tab_items

local original_ui = _G.nightsense_original_ui or {
    new_checkbox = ui.new_checkbox,
    new_slider = ui.new_slider,
    new_combobox = ui.new_combobox,
    new_listbox = ui.new_listbox,
    new_multiselect = ui.new_multiselect,
    new_label = ui.new_label,
    new_button = ui.new_button,
    new_hotkey = ui.new_hotkey,
    new_color_picker = ui.new_color_picker,
    new_textbox = ui.new_textbox,
    set_visible = ui.set_visible
}
_G.nightsense_original_ui = original_ui

local our_creation = false
local ui_functions = {
    "new_checkbox", "new_slider", "new_combobox", "new_listbox",
    "new_multiselect", "new_label", "new_button", "new_hotkey", "new_color_picker", "new_textbox"
}

for i = 1, #ui_functions do
    local func_name = ui_functions[i]
    local old_func = original_ui[func_name]
    if old_func then
        ui[func_name] = function(tab, container, name, ...)
            local ctrl = old_func(tab, container, name, ...)
            if ctrl then
                local is_our_ctrl = _G.nightsense_loader_own_creation or _G.nightsense_our_creation or our_creation
                if is_our_ctrl then
                    our_controls[ctrl] = true
                else
                    if tab and tab:upper() == "LUA" then
                        local exists = false
                        for k = 1, #_G.nightsense_other_controls do
                            if _G.nightsense_other_controls[k] == ctrl then exists = true break end
                        end
                        if not exists then
                            table.insert(_G.nightsense_other_controls, ctrl)
                        end
                        if tab_select then
                            local tab_idx = ui.get(tab_select)
                            local current_tab = tab_items[tab_idx] or "-"
                            if current_tab ~= "Other" then
                                pcall(original_ui.set_visible, ctrl, false)
                            end
                        end
                    end
                end
            end
            return ctrl
        end
    end
end

function has_val(tbl, val)
    if not tbl then return false end
    for i = 1, #tbl do
        if tbl[i] == val then return true end
    end
    return false
end

function hasOption(name)
    if name == "Clantag" then
        return menu.clantag and ui.get(menu.clantag) == true
    elseif name == "Watermark" then
        return menu.watermark and ui.get(menu.watermark) == true
    elseif name == "NightSense Metrics" or name == "Night Metrics" or name == "Arc Metrics" then
        return menu.arc_metrics and ui.get(menu.arc_metrics) == true
    elseif name == "Killsay" then
        return menu.killsay and ui.get(menu.killsay) == true
    end
    return false
end

ui.set_visible = function(ctrl, visible)
    if not ctrl then return end
    if _G.nightsense_other_controls and has_val(_G.nightsense_other_controls, ctrl) and not our_controls[ctrl] then
        _G.nightsense_other_wanted_visibility[ctrl] = visible
        if ui and tab_select then
            local tab_idx = ui.get(tab_select)
            local tab = tab_items[tab_idx] or "-"
            if tab ~= "Other" then
                visible = false
            end
        end
    end
    original_ui.set_visible(ctrl, visible)
end
local json = require("json")


local aspect_ratio_cvar_ptr = nil
local ffi_ok, ffi = pcall(require, "ffi")
if ffi_ok then
    pcall(function()
        local cvar_interface = client.create_interface("vstdlib.dll", "VEngineCvar007")
        if cvar_interface then
            local cvar_ptr = ffi.cast("void***", cvar_interface)
            local find_var = ffi.cast("void*(__thiscall*)(void*, const char*)", cvar_ptr[0][16])
            local cv = find_var(cvar_ptr, "r_aspectratio")
            if cv and safeAddr(cv) then
                aspect_ratio_cvar_ptr = ffi.cast("uintptr_t*", cv)
                pcall(function()
                    local flags_ptr = ffi.cast("int*", aspect_ratio_cvar_ptr + 5)
                    if flags_ptr and safeAddr(flags_ptr) then
                        flags_ptr[0] = 0
                    end
                end)
            end
        end
    end)
end

local aspect_ratio_cvar = cvar and cvar.r_aspectratio
function set_aspect_ratio(val)
    if aspect_ratio_cvar_ptr and safeAddr(aspect_ratio_cvar_ptr) then
        pcall(function()
            local raw_parent = safeAddr(aspect_ratio_cvar_ptr) and aspect_ratio_cvar_ptr[7] or nil
            local parent_addr = raw_parent and safeAddr(ffi.cast("void*", raw_parent)) or nil
            if parent_addr then
                local parent_val = ffi.cast("float*", parent_addr + 44)
                parent_val[0] = val
            else
                local base_addr = safeAddr(aspect_ratio_cvar_ptr)
                if base_addr then
                    local val_ptr = ffi.cast("float*", base_addr + 44)
                    val_ptr[0] = val
                end
            end
        end)
    end
    if client and client.set_cvar then
        pcall(client.set_cvar, "r_aspectratio", tostring(val))
    end
    if aspect_ratio_cvar then
        pcall(function() aspect_ratio_cvar:set_value(val) end)
    end
    pcall(client.exec, "r_aspectratio " .. val)
end

local last_applied_aspect_ratio = -1
function update_aspect_ratio_logic()
    local val = 0
    if menu.aspect_ratio_enable and ui.get(menu.aspect_ratio_enable) then
        val = (ui.get(menu.aspect_ratio) or 0) / 100
    end
    if last_applied_aspect_ratio ~= val then
        last_applied_aspect_ratio = val
        set_aspect_ratio(val)
    end
end

local key_groups = {
    ["Ragebot"] = {
        "res_mode", "antidef", "antidef_hk", "fakepitch", "fakepitch_hk", "fakewalk_res", "fakewalk_res_hk", "lethal", "lethal_hk", "peek", "peek_hk",
        "mindam_override", "mindam_override_hk", "mindam_override_val",
        "dt_recharge", "dt_indicator", "dt_indicator_style"
    },
    ["Render"] = {
        "logs", "log_events", "log_styles", "watermark", "watermark_display", "watermark_pos",
        "arc_metrics", "arc_metrics_display", "arc_metrics_pos", "arc_metrics_x", "arc_metrics_y",
        "aspect_ratio_enable", "aspect_ratio_preset", "aspect_ratio",
        "tracers_enable", "tracers_color", "tracers_duration", "tracers_width",
        "kill_effect", "kill_effect_color"
    },
    ["Miscellaneous"] = {
        "clantag", "clantag_mode", "clantag_text", "clantag_effect", "killsay"
    },
    ["Auto Buy"] = {
        "autobuy", "autobuy_main", "autobuy_sec", "autobuy_extras", "autobuy_only16k", "autobuy_pistol_round"
    }
}

function get_active_config_keys()
    local selected = ui.get(menu.cfg_contents) or {}
    local keys = {}
    for i = 1, #selected do
        local group_keys = key_groups[selected[i]]
        if group_keys then
            for j = 1, #group_keys do
                keys[group_keys[j]] = true
            end
        end
    end
    return keys
end

local hotkey_keys = { antidef_hk = true, fakepitch_hk = true, fakewalk_res_hk = true, lethal_hk = true, peek_hk = true, mindam_override_hk = true }

function serialize_configs()
    local data = {}
    local active_keys = get_active_config_keys()
    for key, _ in pairs(active_keys) do
        local ctrl = menu[key]
        if ctrl then
            if hotkey_keys[key] then
                local _, mode = ui.get(ctrl)
                data[key] = { mode or "Toggle" }
            else
                data[key] = { ui.get(ctrl) }
            end
        end
    end
    return data
end

function deserialize_configs(data)
    if not data or type(data) ~= "table" then return end
    local active_keys = get_active_config_keys()
    for key, _ in pairs(active_keys) do
        local ctrl = menu[key]
        if ctrl and data[key] ~= nil then
            if hotkey_keys[key] then
                local mode = data[key][1]
                if type(mode) == "string" then
                    ui.set(ctrl, mode)
                end
            else
                ui.set(ctrl, unpack(data[key]))
            end
        end
    end
    updateSliders()
    update_aspect_ratio_logic()
end

local config_names = {}

function load_config_list()
    config_names = {}
    local raw = database.read("nightsense_config_list")
    if raw and type(raw) == "table" then
        for _, name in ipairs(raw) do
            if type(name) == "string" and name ~= "" then
                table.insert(config_names, name)
            end
        end
    end
    ui.update(menu.cfg_list, config_names)
end

function save_config_list()
    database.write("nightsense_config_list", config_names)
end

function onSaveConfig()
    local idx = ui.get(menu.cfg_list)
    local name = idx and config_names[idx + 1]
    if not name or name == "" then
        printColoredConsole({255, 100, 100, "[NightSense] "}, {255, 255, 255, "Select a config to save."})
        return
    end
    local data = serialize_configs()
    database.write("nightsense_config_" .. name, data)
    printColoredConsole({0, 200, 100, "[NightSense] "}, {255, 255, 255, "Config '" .. name .. "' saved."})
end

function onLoadConfig()
    local idx = ui.get(menu.cfg_list)
    local name = idx and config_names[idx + 1]
    if not name then
        printColoredConsole({255, 100, 100, "[NightSense] "}, {255, 255, 255, "Select a config to load."})
        return
    end
    local data = database.read("nightsense_config_" .. name)
    if data then
        deserialize_configs(data)
        printColoredConsole({0, 200, 100, "[NightSense] "}, {255, 255, 255, "Config '" .. name .. "' loaded."})
    else
        printColoredConsole({255, 100, 100, "[NightSense] "}, {255, 255, 255, "Failed to load config '" .. name .. "'."})
    end
end

function onDeleteConfig()
    local idx = ui.get(menu.cfg_list)
    local name = idx and config_names[idx + 1]
    if not name then
        printColoredConsole({255, 100, 100, "[NightSense] "}, {255, 255, 255, "Select a config to delete."})
        return
    end
    for i, n in ipairs(config_names) do
        if n == name then
            table.remove(config_names, i)
            break
        end
    end
    save_config_list()
    database.write("nightsense_config_" .. name, nil)
    load_config_list()
    printColoredConsole({0, 200, 100, "[NightSense] "}, {255, 255, 255, "Config '" .. name .. "' deleted."})
end

function onConfigListSelect()
    local idx = ui.get(menu.cfg_list)
    if idx and config_names and config_names[idx + 1] then
        ui.set(menu.cfg_name, config_names[idx + 1])
    end
end

_G.nightsense_loader_own_creation = true
_G.nightsense_our_creation = true
our_creation = true
menu.res_mode = ui.new_checkbox("LUA", "A", "NightSense Resolver")
ui.set(menu.res_mode, true)
user_label = ui.new_label("LUA", "B", "Welcome, \aA4E61EFFPlayer")

tab_select = ui.new_listbox("LUA", "B", "\nTab Selection", {
    "\aA4E61EFFRagebot",
    "\aC8C8C8FF- Resolver",
    "\aA4E61EFFRender",
    "\aC8C8C8FF- Visuals & Logs",
    "\aA4E61EFFAuto Buy",
    "\aC8C8C8FF- Auto Buy",
    "\aA4E61EFFMiscellaneous",
    "\aC8C8C8FF- Extras",
    "\aC8C8C8FF- Other Scripts",
    "\aA4E61EFFConfigs",
    "\aC8C8C8FF- Configs"
})
_G.nightsense_tab_select = tab_select

discordBtn = ui.new_button("LUA", "B", "Join Discord", function()
    pcall(function() panorama.loadstring("SteamOverlayAPI.OpenURL('https://discord.gg/kg6udfrA3p')")() end)
end)

menu.antidef = ui.new_checkbox("LUA", "A", "Anti-defensive")
menu.antidef_hk = ui.new_hotkey("LUA", "A", "Anti-defensive", true)
menu.fakepitch = ui.new_checkbox("LUA", "A", "Fake pitch")
menu.fakepitch_hk = ui.new_hotkey("LUA", "A", "Fake pitch", true)
menu.fakewalk_res = ui.new_checkbox("LUA", "A", "Fake walk")
menu.fakewalk_res_hk = ui.new_hotkey("LUA", "A", "Fake walk", true)
menu.lethal = ui.new_checkbox("LUA", "A", "Lethal damage")
menu.lethal_hk = ui.new_hotkey("LUA", "A", "Lethal damage", true)
menu.peek = ui.new_checkbox("LUA", "A", "Quick peek")
menu.peek_hk = ui.new_hotkey("LUA", "A", "Quick peek", true)
menu.mindam_override = ui.new_checkbox("LUA", "A", "Min-damage override")
menu.mindam_override_hk = ui.new_hotkey("LUA", "A", "Min-damage override", true)
menu.mindam_override_val = ui.new_slider("LUA", "A", "↳ Override value", 0, 120, 10, true, "HP")
menu.adaptive_multipoint = ui.new_checkbox("LUA", "A", "Adaptive multi-point scale")

menu.dt_recharge = ui.new_checkbox("LUA", "A", "Double tap recharge")
menu.dt_indicator = ui.new_checkbox("LUA", "A", "↳ DT charge indicator")
menu.dt_indicator_style = ui.new_combobox("LUA", "A", "↳ DT indicator style", "Percentage", "Progress bar")
menu.spread_optimizer = ui.new_checkbox("LUA", "A", "Spread compensation")

menu.logs = ui.new_checkbox("LUA", "A", "Logs")
menu.log_events = ui.new_multiselect("LUA", "A", "↳ Log events", "Damage dealt", "Aimbot", "Purchase")
menu.log_styles = ui.new_multiselect("LUA", "A", "↳ Log styles", "On screen", "Console")
menu.clantag = ui.new_checkbox("LUA", "A", "Clan tag")
menu.clantag_mode = ui.new_combobox("LUA", "A", "↳ Clan tag mode", "NightSense", "Custom")
menu.clantag_text = ui.new_textbox("LUA", "A", "↳ Custom tag text")
menu.clantag_effect = ui.new_combobox("LUA", "A", "↳ Clan tag effect", "Static", "Scroll", "Typewriter", "Blink", "Wave Highlight", "Matrix Glitch", "Star Rotation", "Word Switcher", "Slide Loop", "Heartbeat Pulse", "Arrow Sweep", "Loading Spinner", "Snake Slide", "Block Expansion")
menu.watermark = ui.new_checkbox("LUA", "A", "Watermark")
menu.watermark_display = ui.new_multiselect("LUA", "A", "↳ Watermark display", "Logo", "Username", "FPS", "Ping", "Loss / Choke", "Tickrate", "SV / Var", "Server IP", "Speed", "K/D ratio", "Clock")
menu.watermark_pos = ui.new_combobox("LUA", "A", "↳ Watermark position", "Top right", "Top left", "Bottom")
menu.arc_metrics = ui.new_checkbox("LUA", "A", "NightSense Metrics")
menu.arc_metrics_display = ui.new_multiselect("LUA", "A", "↳ Metrics display", "FPS", "99% Low", "Frame Time", "Ping", "Jitter", "Ticks", "Loss / Choke", "Speed", "K/D Ratio", "Clock", "Server IP")
menu.arc_metrics_pos = ui.new_combobox("LUA", "A", "↳ Position preset", "Custom (Draggable)", "Bottom left", "Bottom center", "Bottom right", "Top left", "Top right")
menu.arc_metrics_x = ui.new_slider("LUA", "A", "↳ Metrics X pos", 0, 3840, 25)
menu.arc_metrics_y = ui.new_slider("LUA", "A", "↳ Metrics Y pos", 0, 2160, 40)
menu.arc_metrics_reset = ui.new_button("LUA", "A", "↳ Reset position", function()
    if menu.arc_metrics_x then ui.set(menu.arc_metrics_x, 25) end
    if menu.arc_metrics_y then ui.set(menu.arc_metrics_y, 40) end
    if menu.arc_metrics_pos then ui.set(menu.arc_metrics_pos, "Custom (Draggable)") end
end)
menu.aspect_ratio_enable = ui.new_checkbox("LUA", "A", "Aspect ratio")
menu.aspect_ratio_preset = ui.new_combobox("LUA", "A", "↳ Aspect ratio presets", "Custom", "Default", "4:3", "16:9", "16:10", "21:9")
menu.aspect_ratio = ui.new_slider("LUA", "A", "↳ Aspect ratio value", 0, 250, 0, true, nil, 0.01)
menu.crosshair_indicator = nil

menu.tracers_enable = ui.new_checkbox("LUA", "A", "Bullet tracers")
menu.tracers_color = ui.new_color_picker("LUA", "A", "Bullet tracers color", 100, 255, 180, 255)
menu.tracers_duration = ui.new_slider("LUA", "A", "↳ Tracer duration", 1, 100, 20, true, "s", 0.1)
menu.tracers_width = ui.new_slider("LUA", "A", "↳ Tracer width", 1, 5, 1, true, "px")

menu.kill_effect = ui.new_checkbox("LUA", "A", "Kill effect")
menu.kill_effect_color = ui.new_color_picker("LUA", "A", "Kill effect color", 100, 255, 180, 50)

menu.killsay = ui.new_checkbox("LUA", "A", "Killsay")

menu.autobuy = ui.new_checkbox("LUA", "A", "Auto buy")
menu.autobuy_main = ui.new_combobox("LUA", "A", "↳ Primary weapon", "None", "Auto-Sniper", "SSG 08", "AWP", "AK-47 / M4")
menu.autobuy_sec = ui.new_combobox("LUA", "A", "↳ Secondary weapon", "None", "Desert Eagle / Revolver", "Dual Berettas", "P250", "Five-SeveN / Tec-9")
menu.autobuy_extras = ui.new_multiselect("LUA", "A", "↳ Utilities", "Armor", "Zeus x27", "Defuse Kit", "HE Grenade", "Smoke Grenade", "Molotov", "Flashbang")
menu.autobuy_only16k = ui.new_checkbox("LUA", "A", "↳ Only buy at $16,000")
menu.autobuy_pistol_round = ui.new_checkbox("LUA", "A", "↳ Pistol round only pistol")

menu.cfg_contents = ui.new_multiselect("LUA", "A", "↳ Config contents", "Ragebot", "Render", "Miscellaneous", "Auto Buy")
menu.cfg_list = ui.new_listbox("LUA", "A", "Configs", {})
menu.cfg_name = ui.new_textbox("LUA", "A", "↳ Config name")
menu.cfg_load = ui.new_button("LUA", "A", "\aA4E61EFFLoad Selected", onLoadConfig)
menu.cfg_save = ui.new_button("LUA", "A", "Save / Overwrite", onSaveConfig)
menu.cfg_delete = ui.new_button("LUA", "A", "Delete Config", onDeleteConfig)

_G.nightsense_loader_own_creation = false
_G.nightsense_our_creation = false
our_creation = false

active = ui.get(menu.res_mode)

function getUIReference(tabs, containers, names)
    for i = 1, #tabs do
        local tab = tabs[i]
        for j = 1, #containers do
            local container = containers[j]
            for k = 1, #names do
                local name = names[k]
                local ok, cb, hk = pcall(ui.reference, tab, container, name)
                if ok and cb then
                    return cb, hk
                end
            end
        end
    end
    return nil, nil
end

local ref_baim_cb, ref_baim_hk = getUIReference({"Rage", "RAGE"}, {"Other", "Aimbot", "Other ESP"}, {"Force body aim", "Body aim", "Baim", "Force BAIM"})
local ref_safe_cb, ref_safe_hk = getUIReference({"Rage", "RAGE"}, {"Aimbot", "Other", "Other ESP"}, {"Force safe points", "Safe points", "Safe points override", "Force safe point"})
local ref_dt_cb, ref_dt_hk = getUIReference({"Rage", "RAGE"}, {"Other", "Aimbot", "Other ESP"}, {"Double tap", "Double Tap", "DT", "Doubletap"})
local ref_hs_cb, ref_hs_hk = getUIReference({"Rage", "RAGE", "AA", "Anti-aim"}, {"Other", "Aimbot", "Other ESP", "Fake angles"}, {"Hide shots", "Hide Shots", "On shot anti-aim", "OSAA"})


menu.tab_handlers = {}
function menu.register_tab(tab_name, handler_func)
    menu.tab_handlers[tab_name] = handler_func
end

menu.register_tab("Resolver", function(on_tab)
    ui.set_visible(menu.res_mode, on_tab)
    ui.set_visible(menu.antidef, on_tab)
    ui.set_visible(menu.antidef_hk, on_tab)
    ui.set_visible(menu.fakepitch, on_tab)
    ui.set_visible(menu.fakepitch_hk, on_tab)
    ui.set_visible(menu.fakewalk_res, on_tab)
    ui.set_visible(menu.fakewalk_res_hk, on_tab)
    ui.set_visible(menu.lethal, on_tab)
    ui.set_visible(menu.lethal_hk, on_tab)
    ui.set_visible(menu.peek, on_tab)
    ui.set_visible(menu.peek_hk, on_tab)
    ui.set_visible(menu.mindam_override, on_tab)
    ui.set_visible(menu.mindam_override_hk, on_tab)
    local override_active = on_tab and (ui.get(menu.mindam_override) == true)
    ui.set_visible(menu.mindam_override_val, override_active)
    ui.set_visible(menu.adaptive_multipoint, on_tab)

    ui.set_visible(menu.dt_recharge, on_tab)
    local dt_recharge_active = on_tab and (ui.get(menu.dt_recharge) == true)
    local show_indicator = dt_recharge_active and (ui.get(menu.dt_indicator) == true)
    ui.set_visible(menu.dt_indicator, dt_recharge_active)
    ui.set_visible(menu.dt_indicator_style, show_indicator)
    ui.set_visible(menu.spread_optimizer, on_tab)
end)

menu.register_tab("Visuals", function(on_tab)
    ui.set_visible(menu.logs, on_tab)
    local logs_active = on_tab and (ui.get(menu.logs) == true)
    ui.set_visible(menu.log_events, logs_active)
    ui.set_visible(menu.log_styles, logs_active)
    ui.set_visible(menu.watermark, on_tab)
    local watermark_active = on_tab and (ui.get(menu.watermark) == true or ui.get(menu.watermark) == 1)
    ui.set_visible(menu.watermark_display, watermark_active)
    ui.set_visible(menu.watermark_pos, watermark_active)
    ui.set_visible(menu.arc_metrics, on_tab)
    local arc_metrics_active = on_tab and (ui.get(menu.arc_metrics) == true or ui.get(menu.arc_metrics) == 1)
    ui.set_visible(menu.arc_metrics_display, arc_metrics_active)
    ui.set_visible(menu.arc_metrics_pos, arc_metrics_active)
    ui.set_visible(menu.arc_metrics_reset, arc_metrics_active)
    if menu.arc_metrics_x then ui.set_visible(menu.arc_metrics_x, false) end
    if menu.arc_metrics_y then ui.set_visible(menu.arc_metrics_y, false) end
    ui.set_visible(menu.aspect_ratio_enable, on_tab)
    local aspect_ratio_active = on_tab and (ui.get(menu.aspect_ratio_enable) == true)
    ui.set_visible(menu.aspect_ratio_preset, aspect_ratio_active)
    ui.set_visible(menu.aspect_ratio, aspect_ratio_active)

    ui.set_visible(menu.tracers_enable, on_tab)
    local tracers_active = on_tab and ui.get(menu.tracers_enable)
    ui.set_visible(menu.tracers_color, tracers_active)
    ui.set_visible(menu.tracers_duration, tracers_active)
    ui.set_visible(menu.tracers_width, tracers_active)

    ui.set_visible(menu.kill_effect, on_tab)
    local kill_effect_active = on_tab and ui.get(menu.kill_effect)
    ui.set_visible(menu.kill_effect_color, kill_effect_active)
end)

menu.register_tab("Miscellaneous", function(on_tab)
    ui.set_visible(menu.clantag, on_tab)
    local clantag_active = on_tab and (ui.get(menu.clantag) == true)
    ui.set_visible(menu.clantag_mode, clantag_active)
    
    local custom_active = clantag_active and (ui.get(menu.clantag_mode) == "Custom")
    ui.set_visible(menu.clantag_text, custom_active)
    ui.set_visible(menu.clantag_effect, clantag_active)
    
    ui.set_visible(menu.killsay, on_tab)
end)

menu.register_tab("Auto Buy", function(on_tab)
    ui.set_visible(menu.autobuy, on_tab)
    local autobuy_active = on_tab and (ui.get(menu.autobuy) == true or ui.get(menu.autobuy) == 1)
    ui.set_visible(menu.autobuy_main, autobuy_active)
    ui.set_visible(menu.autobuy_sec, autobuy_active)
    ui.set_visible(menu.autobuy_extras, autobuy_active)
    ui.set_visible(menu.autobuy_only16k, autobuy_active)
    ui.set_visible(menu.autobuy_pistol_round, autobuy_active)
end)

menu.register_tab("Configs", function(on_tab)
    ui.set_visible(menu.cfg_contents, on_tab)
    ui.set_visible(menu.cfg_list, on_tab)
    ui.set_visible(menu.cfg_name, on_tab)
    ui.set_visible(menu.cfg_load, on_tab)
    ui.set_visible(menu.cfg_save, on_tab)
    ui.set_visible(menu.cfg_delete, on_tab)
end)

function updateSliders()
    ui.set_visible(user_label, true)
    ui.set_visible(discordBtn, true)
    ui.set_visible(tab_select, true)

    local tab_idx = ui.get(tab_select)
    local active_tab = tab_items[tab_idx] or "-"
    _G.nightsense_current_tab = active_tab

    for tab_name, handler in pairs(menu.tab_handlers) do
        local is_active = (active_tab == tab_name)
        if handler then handler(is_active, active_tab) end
    end

    local show_other = (active_tab == "Other")
    if _G.nightsense_other_controls then
        for i = 1, #_G.nightsense_other_controls do
            local ctrl = _G.nightsense_other_controls[i]
            local wanted = true
            if _G.nightsense_other_wanted_visibility and _G.nightsense_other_wanted_visibility[ctrl] ~= nil then
                wanted = _G.nightsense_other_wanted_visibility[ctrl]
            end
            local state = show_other and wanted
            original_ui.set_visible(ctrl, state)
        end
    end
end

function onResolverToggle()
    active = ui.get(menu.res_mode)
    updateSliders()
    if not active then
        for i in pairs(EnemyRecords) do
            if delSlot then delSlot(i) end
        end
    end
end

function onMiscChange()
    clanActive = hasOption("Clantag")
    updateSliders()
    if drawClantag then drawClantag(true) end
end

function onTabSelect()
    local idx = ui.get(tab_select)
    if idx == 0 then
        ui.set(tab_select, 1)
    elseif idx == 2 then
        ui.set(tab_select, 3)
    elseif idx == 4 then
        ui.set(tab_select, 5)
    elseif idx == 6 then
        ui.set(tab_select, 7)
    elseif idx == 9 then
        ui.set(tab_select, 10)
    end
    updateSliders()
end

ui.set_callback(menu.res_mode, onResolverToggle)
ui.set_callback(menu.clantag, onMiscChange)
ui.set_callback(menu.clantag_mode, onMiscChange)
ui.set_callback(menu.clantag_text, onMiscChange)
ui.set_callback(menu.clantag_effect, onMiscChange)
ui.set_callback(menu.watermark, onMiscChange)
ui.set_callback(menu.arc_metrics, onMiscChange)
ui.set_callback(menu.arc_metrics_display, updateSliders)
ui.set_callback(menu.arc_metrics_pos, updateSliders)
ui.set_callback(menu.arc_metrics_auto_netgraph, updateSliders)
ui.set_callback(menu.killsay, onMiscChange)
ui.set_callback(menu.autobuy, updateSliders)
ui.set_callback(menu.autobuy_only16k, updateSliders)
ui.set_callback(menu.autobuy_pistol_round, updateSliders)
ui.set_callback(menu.cfg_load, updateSliders)
ui.set_callback(menu.cfg_save, updateSliders)
ui.set_callback(menu.cfg_delete, updateSliders)
ui.set_callback(menu.watermark_display, updateSliders)
ui.set_callback(menu.kill_effect, updateSliders)
ui.set_callback(menu.aspect_ratio_enable, updateSliders)
ui.set_callback(tab_select, onTabSelect)
ui.set_callback(menu.antidef, updateSliders)
ui.set_callback(menu.lethal, updateSliders)
ui.set_callback(menu.peek, updateSliders)
ui.set_callback(menu.mindam_override, updateSliders)
ui.set_callback(menu.adaptive_multipoint, updateSliders)

ui.set_callback(menu.dt_recharge, updateSliders)
ui.set_callback(menu.dt_indicator, updateSliders)
ui.set_callback(menu.dt_indicator_style, updateSliders)
ui.set_callback(menu.spread_optimizer, updateSliders)

ui.set_callback(menu.logs, updateSliders)
ui.set_callback(menu.log_events, updateSliders)
ui.set_callback(menu.log_styles, updateSliders)
ui.set_callback(menu.cfg_list, onConfigListSelect)
ui.set_callback(menu.cfg_contents, updateSliders)
ui.set_callback(menu.tracers_enable, updateSliders)
ui.set_callback(menu.kill_effect, updateSliders)

local preset_map = {
    ["Default"] = 0,
    ["4:3"] = 133,
    ["16:9"] = 177,
    ["16:10"] = 160,
    ["21:9"] = 233
}

function onPresetChange()
    local mode = ui.get(menu.aspect_ratio_preset)
    if mode and mode ~= "Custom" then
        local val = preset_map[mode]
        if val then
            ui.set(menu.aspect_ratio, val)
        end
    end
    updateSliders()
    update_aspect_ratio_logic()
end

function onSliderChange()
    local val = ui.get(menu.aspect_ratio) or 0
    local matched = false
    for preset_name, preset_val in pairs(preset_map) do
        if preset_val == val then
            ui.set(menu.aspect_ratio_preset, preset_name)
            matched = true
            break
        end
    end
    if not matched then
        ui.set(menu.aspect_ratio_preset, "Custom")
    end
    updateSliders()
    update_aspect_ratio_logic()
end

ui.set_callback(menu.aspect_ratio_enable, function()
    updateSliders()
    update_aspect_ratio_logic()
end)
ui.set_callback(menu.aspect_ratio_preset, onPresetChange)
ui.set_callback(menu.aspect_ratio, onSliderChange)

clanActive = hasOption("Clantag")
ui.set(tab_select, 1)
ui.set(menu.cfg_contents, "Ragebot", "Render", "Miscellaneous", "Auto Buy")
load_config_list()
updateSliders()
if drawClantag then drawClantag(true) end

lpState = { ex = 0, ey = 0, ez = 0, vx = 0, vy = 0, sp = 0, maxs = 250, yaw = 0, hs_yaw = nil, hs_body = nil, hs_ticks = nil, peek_pos = nil, retreat = false, peek_last = false }

if client and client.color_log then
    client.color_log(0, 200, 100, "[NightSense] \0")
    client.color_log(255, 255, 255, "» \0")
    client.color_log(100, 255, 150, "NightSense Loaded Successfully!\n\0")
end

if addScreenLog then
    addScreenLog({
        { r = 0, g = 200, b = 100, text = "[NightSense] " },
        { r = 100, g = 255, b = 150, text = "NightSense Loaded Successfully!" }
    })
end