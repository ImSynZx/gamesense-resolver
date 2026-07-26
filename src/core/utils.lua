function normalizeYaw(yaw)
    return (yaw + 180) % 360 - 180
end

local bit = require("bit")
local ffi_sec_ok, ffi_sec = pcall(require, "ffi")

local entity_get_local_player = entity.get_local_player
local entity_get_players = entity.get_players
local entity_is_alive = entity.is_alive
local entity_is_dormant = entity.is_dormant
local entity_get_prop = entity.get_prop
local entity_get_steam64 = entity.get_steam64
local entity_get_player_weapon = entity.get_player_weapon
local entity_get_classname = entity.get_classname

local frametimes = {}
local ft_index = 0
local ft_count = 0
local last_var_frame = -1
local cached_variance = 0

local active = false
local printColoredConsole = nil
local clanActive = false
local shot_state = { hit_log_tick = 0, fire_tick = 0, hit_dedup = {} }
local aimbot_data = {}
local bullet_impacts
local screen_logs = {}
local EnemyRecords = {}
local original_mindam = nil
local original_hitchance = nil
local original_multipoint_scale = nil

local ref_mp, ref_mp_hk, ref_mp_scale
for _, tab in ipairs({"RAGE", "Rage"}) do
    for _, name in ipairs({"Multi-point", "Multi-point scale"}) do
        local ok, r1, r2, r3 = pcall(ui.reference, tab, "Aimbot", name)
        if ok and (r3 or r1) then
            ref_mp, ref_mp_hk, ref_mp_scale = r1, r2, r3 or r1
            break
        end
    end
    if ref_mp_scale then break end
end


local user_label, discordBtn
local menu = {}
local tab_items = {
    [1] = "Resolver",
    [3] = "Visuals",
    [5] = "Auto Buy",
    [7] = "Miscellaneous",
    [8] = "Other",
    [10] = "Configs"
}
local tab_select

function getClientVar()
    if not globals or not globals.framecount or not globals.frametime then return 0 end
    local frame = globals.framecount()
    if not frame then return cached_variance or 0 end
    if frame == last_var_frame then
        return cached_variance or 0
    end
    last_var_frame = frame

    local ft = globals.frametime() or 0.015
    ft_index = (ft_index % 64) + 1
    frametimes[ft_index] = ft
    if ft_count < 64 then ft_count = ft_count + 1 end

    local sum = 0
    for i = 1, ft_count do sum = sum + (frametimes[i] or 0) end
    local mean = sum / math.max(1, ft_count)

    local sum_sq = 0
    for i = 1, ft_count do sum_sq = sum_sq + ((frametimes[i] or 0) - mean)^2 end
    local variance = sum_sq / math.max(1, ft_count)
    cached_variance = variance * 1000
    return cached_variance
end

local NS_CONFIG = {
    FFI = {
        ANIM_STATE_OFFSET = 0x9960,
        ANIM_LAYERS_OFFSET = 0x2690,
        VTABLE_INDEX = 3,
        state_offsets = { 0x9960, 0x94B0, 0x3914, 0x9964 },
        layers_offsets = { 0x2690, 0x2980, 0x2990 },
        state_offset_found = false,
        layers_offset_found = false
    },
    Limits = {
        MAX_PLAYERS = 64
    },
    Tolerances = {
        COLLISION_THRESHOLD = 0.95,
        JITTER_THRESHOLD = -50,
        SPIN_ANGLE_DELTA = 4
    }
}

local consts = {
    FFI_ANIM_STATE_OFFSET = NS_CONFIG.FFI.ANIM_STATE_OFFSET,
    FFI_ANIM_LAYERS_OFFSET = NS_CONFIG.FFI.ANIM_LAYERS_OFFSET,
    FFI_VTABLE_INDEX = NS_CONFIG.FFI.VTABLE_INDEX,
    MAX_PLAYERS = NS_CONFIG.Limits.MAX_PLAYERS
}

local math_abs = math.abs
local math_min = math.min
local math_max = math.max
local math_sqrt = math.sqrt
local math_floor = math.floor
local math_sin = math.sin
local math_cos = math.cos
local math_exp = math.exp
local math_deg = math.deg
local math_rad = math.rad
local math_atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

function safeAddr(ptr)
    if not ptr or ptr == nil then return nil end
    local ok, raw = pcall(function() return tonumber(ffi.cast("uintptr_t", ptr)) end)
    return (ok and raw and raw > 0x1000 and raw < 0x7FFFFFFFFFFF) and raw or nil
end

function safeReadPtr(ent_ptr, offset, ctype)
    local addr = safeAddr(ent_ptr)
    if not addr then return nil end
    local target_addr = addr + offset
    if target_addr <= 0x1000 or target_addr >= 0x7FFFFFFFFFFF then return nil end
    local ptr_to_addr = ffi.cast("uintptr_t*", target_addr)
    if ptr_to_addr == nil then return nil end
    local ok, val = pcall(function() return tonumber(ptr_to_addr[0]) end)
    if not ok or not val or val <= 0x1000 or val >= 0x7FFFFFFFFFFF then return nil end
    return ffi.cast(ctype, val)
end

function yawDelta(a, b)
    if not a or not b then return 0 end
    return ((a - b + 540) % 360) - 180
end

function clamp(v, l, h) return (v < l and l) or (v > h and h) or v end
function tickInterval() local ti = globals.tickinterval; return (type(ti) == "function" and ti() or ti) or 0.015625 end
function tickCount() local t = globals.tickcount; return (type(t) == "function" and t() or t) or 0 end
function dist2D(ax, ay, bx, by) return math_sqrt((bx-ax)^2 + (by-ay)^2) end

local getEntity do
    local iface = client and client.create_interface and client.create_interface("client.dll", "VClientEntityList003")
    local addr = safeAddr(iface)
    if addr and ffi_types.uintptr_ptr and ffi_types.ent_list_fn and ffi_types.void_ptr then
        local class_ptr = ffi.cast(ffi_types.uintptr_ptr, addr)
        local vtable_addr = class_ptr[0]
        if vtable_addr and vtable_addr > 0x1000 then
            local vtable = ffi.cast(ffi_types.uintptr_ptr, vtable_addr)
            local fn_addr = vtable[consts.FFI_VTABLE_INDEX]
            if fn_addr and fn_addr > 0x1000 then
                local fn = ffi.cast(ffi_types.ent_list_fn, fn_addr)
                local instance = ffi.cast(ffi_types.void_ptr, addr)
                function getEntity(idx)
                    if not idx or type(idx) ~= "number" then return nil end
                    local ent = fn(instance, idx)
                    return ent ~= nil and safeAddr(ent) and ent or nil
                end
            else
                function getEntity() return nil end
            end
        else
            function getEntity() return nil end
        end
    else
        function getEntity() return nil end
    end
end

local getNetChannelInfo do
    local class_ptr = ffi.typeof('void***')
    local engine_client = client.create_interface("engine.dll", "VEngineClient014")
    if engine_client then
        local engine_client_cast = ffi.cast(class_ptr, engine_client)
        local get_channel = ffi.cast("void*(__thiscall*)(void*)", engine_client_cast[0][78])
        local netc_float = ffi.typeof("float(__thiscall*)(void*, int)")
        local netc_int = ffi.typeof("int(__thiscall*)(void*, int)")
        local netc_bool = ffi.typeof("bool(__thiscall*)(void*, int, int)")

        local cached_net_info = { ping = 0, avg_ping = 0, seq = 0, valid = false }

        function getNetChannelInfo()
            local ok, res = pcall(function()
                if not safeAddr(engine_client_cast) or not safeAddr(engine_client_cast[0]) then return nil end
                local chan = get_channel(engine_client_cast)
                if not chan or safeAddr(chan) == nil then return nil end
                local chan_cast = ffi.cast(class_ptr, chan)
                if not chan_cast or safeAddr(chan_cast[0]) == nil then return nil end
                
                local get_latency = ffi.cast(netc_float, chan_cast[0][9])
                local get_avg_latency = ffi.cast(netc_float, chan_cast[0][10])
                local get_seq_nr = ffi.cast(netc_int, chan_cast[0][16])
                local is_valid_packet = ffi.cast(netc_bool, chan_cast[0][17])

                local seq = get_seq_nr(chan, 1)
                local ping = get_latency(chan, 0)
                local avg_ping = get_avg_latency(chan, 0)
                local valid = false
                seq = tonumber(seq)
                if is_valid_packet and seq and type(seq) == "number" then
                    local seq_num = math.floor(seq)
                    local ok_v, res_v = pcall(is_valid_packet, chan, 1, seq_num - 1)
                    valid = ok_v and (res_v == true or res_v == 1 or res_v == 0) or false
                end

                cached_net_info.ping = (ping or 0) * 1000
                cached_net_info.avg_ping = (avg_ping or 0) * 1000
                cached_net_info.seq = seq or 0
                cached_net_info.valid = valid

                return cached_net_info
            end)
            return ok and res or nil
        end
    else
        function getNetChannelInfo() return nil end
    end
end

function getSafety(target, boosted)
    local ok_plist, plist_safety = pcall(plist.get, target, 'Override safe point')
    if not ok_plist then plist_safety = nil end

    local prefer = ref_safe_cb and ui.get(ref_safe_cb) or false
    local force = (ref_safe_hk and ui.get(ref_safe_hk)) or plist_safety == 'On'
    local ui_safety = { prefer, force }

    if not boosted then
        return -1
    end

    if plist_safety == 'Off' or not (ui_safety[1] or ui_safety[2]) then
        return 0
    end

    return ui_safety[2] and 2 or (ui_safety[1] and 1 or 0)
end

local lpState = { ex = 0, ey = 0, ez = 0, vx = 0, vy = 0, sp = 0, maxs = 250, yaw = 0 }

function trace(from_x, from_y, from_z, to_x, to_y, to_z, skip_ent)
    local fraction, ent = client.trace_line(skip_ent, from_x, from_y, from_z, to_x, to_y, to_z)
    if fraction ~= nil then
        return fraction, ent
    end
    return 1.0, -1
end

local cachedTrace

function updateFreestand(p)
    local lp = entity.get_local_player()
    if not lp or not entity.is_alive(lp) then
        p.la_dir = 0
        return
    end

    local lx, ly, lz = lpState.ex, lpState.ey, lpState.ez
    local ex, ey, ez = p.ox, p.oy, p.oz + 64

    local yaw = math_atan2(ly - ey, lx - ex)

    local right_x = ex + math_cos(yaw + math_rad(90)) * 30
    local right_y = ey + math_sin(yaw + math_rad(90)) * 30

    local left_x = ex + math_cos(yaw - math_rad(90)) * 30
    local left_y = ey + math_sin(yaw - math_rad(90)) * 30

    local trace_left_fraction = cachedTrace(lx, ly, lz, left_x, left_y, ez, lp)
    local trace_right_fraction = cachedTrace(lx, ly, lz, right_x, right_y, ez, lp)

    if trace_left_fraction == trace_right_fraction then
        p.la_dir = 0
    elseif trace_left_fraction < trace_right_fraction then
        p.la_dir = -1
    else
        p.la_dir = 1
    end
end

function printColoredConsole(...)
    if is_style_enabled and not is_style_enabled("Console") then return end
    local args = {...}
    local count = #args
    for i = 1, count do
        local segment = args[i]
        local r, g, b, text = segment[1], segment[2], segment[3], segment[4]
        if i ~= count then
            text = text .. "\0"
        end
        client.color_log(r, g, b, text)
    end
end

function is_event_enabled(event_name)
    if not menu or not menu.logs or not ui.get(menu.logs) then return false end
    local selected = ui.get(menu.log_events) or {}
    for i = 1, #selected do
        if selected[i] == event_name then return true end
    end
    return false
end

function is_style_enabled(style_name)
    if not menu or not menu.logs or not ui.get(menu.logs) then return false end
    local selected = ui.get(menu.log_styles) or {}
    for i = 1, #selected do
        if selected[i] == style_name then return true end
    end
    return false
end

function vectorAngles(dx, dy, dz)
    local yaw, pitch
    if dy == 0 and dx == 0 then
        yaw = 0
        if dz > 0 then
            pitch = 270
        else
            pitch = 90
        end
    else
        yaw = math_deg(math_atan2(dy, dx))
        if yaw < 0 then yaw = yaw + 360 end
        
        local dist = math_sqrt(dx*dx + dy*dy)
        pitch = math_deg(math_atan2(-dz, dist))
        if pitch < 0 then pitch = pitch + 360 end
    end
    return pitch, yaw
end

function getWeaponInaccuracy(weapon_ptr)
    local native_inacc = client.inaccuracy and client.inaccuracy()
    if native_inacc then return native_inacc end

    if not weapon_ptr or not ffi or not safeAddr(weapon_ptr) then return 0 end
    local ok, res = pcall(function()
        local wpn_class = ffi.cast("void***", weapon_ptr)
        if not wpn_class or safeAddr(wpn_class[0]) == nil then return 0 end
        local get_inaccuracy = ffi.cast("float(__thiscall*)(void*)", wpn_class[0][483])
        return get_inaccuracy(weapon_ptr)
    end)
    return ok and res or 0
end

function getWeaponSpread(weapon_ptr)
    local native_spread = client.spread and client.spread()
    if native_spread then return native_spread end

    if not weapon_ptr or not ffi or not safeAddr(weapon_ptr) then return 0 end
    local ok, res = pcall(function()
        local wpn_class = ffi.cast("void***", weapon_ptr)
        if not wpn_class or safeAddr(wpn_class[0]) == nil then return 0 end
        local get_spread = ffi.cast("float(__thiscall*)(void*)", wpn_class[0][484])
        return get_spread(weapon_ptr)
    end)
    return ok and res or 0
end

function guessMissReason(lp, vict, shot, stale)
    if not entity.is_alive(vict) then
        return "death", {150, 150, 150}
    end
    
    local eye_x, eye_y, eye_z
    if type(shot) == "table" and shot.eye_x then
        eye_x, eye_y, eye_z = shot.eye_x, shot.eye_y, shot.eye_z
    else
        eye_x, eye_y, eye_z = client.eye_position()
    end
    
    local tx, ty, tz = entity.get_prop(vict, "m_vecOrigin")
    if eye_x and tx then
        local frac, trace_ent = cachedTrace(eye_x, eye_y, eye_z, tx, ty, tz + 64, lp)
        if frac < 0.97 and trace_ent ~= vict then
            return "obstruction", {255, 120, 0}
        end
    end
    
    local hc = 0
    if type(shot) == "table" then
        hc = shot.hc or shot.hit_chance or 0
    elseif type(shot) == "number" then
        hc = shot
    end
    
    if hc >= 75 then
        return "resolver", {255, 200, 0}
    elseif hc > 0 then
        return "spread", {255, 80, 80}
    end
    
    return "unknown", {180, 180, 180}
end

function validatePredictedPosition(p, dest_x, dest_y, horizon)
    local ti = tickInterval()
    local dt = ti * horizon

    local max_speed = 320
    local max_displacement = max_speed * dt + 5.0

    local dx = dest_x - p.ox
    local dy = dest_y - p.oy
    local dist = math_sqrt(dx*dx + dy*dy)

    if dist > max_displacement then
        return false
    end

    local accel = math_abs(p.prev_acceleration or 0)
    if accel > 1200 then
        return false
    end

    local vx, vy = p.vel.x or 0, p.vel.y or 0
    local speed = math_sqrt(vx*vx + vy*vy)
    if speed > 10 and dist > 1 then
        local dot = (dx * vx + dy * vy) / (dist * speed)
        if dot < -0.5 then
            return false
        end
    end

    return true
end