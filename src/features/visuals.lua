function addScreenLog(data, r, g, b)
    if not is_style_enabled("On screen") then return end
    local segments
    if type(data) == "table" then
        segments = {}
        for k, v in ipairs(data) do
            segments[k] = { r = v.r or v[1], g = v.g or v[2], b = v.b or v[3], text = v.text or v[4] }
        end
    else
        segments = { {r = r or 255, g = g or 255, b = b or 255, text = tostring(data)} }
    end

    if segments[1] and (segments[1].text == "[NightSense] " or (type(segments[1].text) == "string" and segments[1].text:find("NightSense"))) then
        table.remove(segments, 1)
    end

    local is_hit = false
    local is_miss = false
    local is_kill = false
    local hitgroup = "generic"

    for j = 1, #segments do
        local text = segments[j].text:lower()
        if text:find("hit ") then
            is_hit = true
        elseif text:find("missed ") then
            is_miss = true
        elseif text:find("killed ") then
            is_kill = true
        end

        if text:find("head") then
            hitgroup = "head"
        elseif text:find("chest") or text:find("stomach") or text:find("body") or text:find("leg") or text:find("arm") or text:find("pelvis") or text:find("neck") then
            hitgroup = "body"
        end
    end

    local icon_type
    local icon_color = {r = 255, g = 255, b = 255}
    if is_kill then
        icon_type = "kill"
        icon_color = {r = 255, g = 80, b = 80}
    elseif is_hit then
        if hitgroup == "head" then
            icon_type = "head"
            icon_color = {r = 0, g = 200, b = 100}
        else
            icon_type = "body"
            icon_color = {r = 0, g = 200, b = 100}
        end
    elseif is_miss then
        icon_type = "miss"
        icon_color = {r = 255, g = 120, b = 80}
    end

    table.insert(screen_logs, {
        segments = segments, 
        time = globals.realtime() + 4.5,
        icon_type = icon_type,
        icon_color = icon_color
    })
    if #screen_logs > 6 then table.remove(screen_logs, 1) end
end
_G.nightsense_add_screen_log = addScreenLog

function logEvent(segments)
    local selected_styles = ui.get(menu.log_styles) or {}
    local print_to_console = is_style_enabled("Console") or #selected_styles == 0
    if print_to_console then
        local count = #segments
        for i = 1, count do
            local seg = segments[i]
            if seg then
                local r = seg.r or seg[1] or 255
                local g = seg.g or seg[2] or 255
                local b = seg.b or seg[3] or 255
                local text = tostring(seg.text or seg[4] or "")
                if i ~= count then
                    text = text .. "\0"
                end
                client.color_log(r, g, b, text)
            end
        end
    end
    if is_style_enabled("On screen") then
        addScreenLog(segments)
    end
end

function formatHitLog(target_name, hitgroup_str, damage_str, hp_left, res_info, hc, bt, distance, aim_data)
    local segments = {
        {0, 200, 100, "[NightSense] "},
        {255, 255, 255, "Hit "},
        {150, 200, 255, target_name},
        {255, 255, 255, " in "},
        {255, 220, 100, hitgroup_str},
        {255, 255, 255, " for "},
        {255, 120, 120, damage_str},
        {255, 255, 255, " dmg ("},
        {180, 255, 180, tostring(hp_left)},
        {255, 255, 255, " hp) ["}
    }
    
    local flag_parts = {}
    if aim_data then
        local self_choke = aim_data.self_choke or 0
        local vel_mod = aim_data.velocity_modifier or 1.0
        local boosted = aim_data.boosted
        if self_choke > 1 then table.insert(flag_parts, "choke") end
        if vel_mod < 1.00 then table.insert(flag_parts, "vel") end
        if boosted then table.insert(flag_parts, "boost") end
    end

    local parts = {}
    if res_info and res_info ~= "" then
        table.insert(parts, {180, 180, 255, res_info})
    end
    if hc then
        table.insert(parts, {255, 255, 255, "hc: " .. string.format("%.0f", hc) .. "%"})
    end
    if bt then
        table.insert(parts, {255, 255, 255, "bt: " .. tostring(bt) .. "t"})
    end
    if distance then
        table.insert(parts, {255, 255, 255, tostring(distance) .. "m"})
    end
    if #flag_parts > 0 then
        table.insert(parts, {255, 200, 100, "flags: " .. table.concat(flag_parts, "+")})
    end

    for i = 1, #parts do
        table.insert(segments, parts[i])
        if i ~= #parts then
            table.insert(segments, {255, 255, 255, " | "})
        end
    end
    table.insert(segments, {255, 255, 255, "]"})
    logEvent(segments)
end

function formatMissLog(target_name, hitgroup_str, reason_str, reason_color, res_info, hc, bt, distance, aim_data)
    local segments = {
        {0, 200, 100, "[NightSense] "},
        {255, 255, 255, "Missed "},
        {150, 200, 255, target_name}
    }
    if hitgroup_str and hitgroup_str ~= "" then
        table.insert(segments, {255, 255, 255, " in "})
        table.insert(segments, {255, 220, 100, hitgroup_str})
    end
    table.insert(segments, {255, 255, 255, " due to "})
    local color = reason_color or {255, 100, 100}
    table.insert(segments, {color[1] or 255, color[2] or 100, color[3] or 100, reason_str or "unknown"})
    table.insert(segments, {255, 255, 255, " ["})

    local flag_parts = {}
    local skip_flags = (reason_str == "obstruction" or reason_str == "death"
        or reason_str == "damage rejection" or reason_str == "event timeout")
    if aim_data and not skip_flags then
        local self_choke = aim_data.self_choke or 0
        local vel_mod = aim_data.velocity_modifier or 1.0
        local boosted = aim_data.boosted
        if self_choke > 1 then table.insert(flag_parts, "choke") end
        if vel_mod < 1.00 then table.insert(flag_parts, "vel") end
        if boosted then table.insert(flag_parts, "boost") end
    end

    local parts = {}
    if res_info and res_info ~= "" then
        table.insert(parts, {180, 180, 255, res_info})
    end
    if hc then
        table.insert(parts, {255, 255, 255, "hc: " .. string.format("%.0f", hc) .. "%"})
    end
    if bt then
        table.insert(parts, {255, 255, 255, "bt: " .. tostring(bt) .. "t"})
    end
    if distance then
        table.insert(parts, {255, 255, 255, tostring(distance) .. "m"})
    end
    if #flag_parts > 0 then
        table.insert(parts, {255, 200, 100, "flags: " .. table.concat(flag_parts, "+")})
    end

    for i = 1, #parts do
        table.insert(segments, parts[i])
        if i ~= #parts then
            table.insert(segments, {255, 255, 255, " | "})
        end
    end
    table.insert(segments, {255, 255, 255, "]"})
    logEvent(segments)
end
local killsayPhrases = {
    "NightSense.",
    "NightSense diff.",
    "NightSense owns.",
    "NightSense > your cfg.",
    "NightSense resolved.",
    "another one.",
    "predictable movement.",
    "unfortunate."
}



function getNetChannel()
    if not client or not client.create_interface then return nil end
    local engine = client.create_interface("engine.dll", "VEngineClient014")
    if not engine or safeAddr(engine) == nil then return nil end
    local ok_net, chan = pcall(function()
        local engine_cast = ffi.cast("void***", engine)
        if not engine_cast or safeAddr(engine_cast[0]) == nil then return nil end
        local get_chan = ffi.cast("void*(__thiscall*)(void*)", engine_cast[0][78])
        return get_chan(engine)
    end)
    if not ok_net or not chan or safeAddr(chan) == nil then return nil end
    local chan_cast = ffi.cast("void***", chan)
    return (chan_cast and safeAddr(chan_cast[0])) and chan_cast or nil
end

local get_avg_loss_fn = nil
local get_avg_choke_fn = nil
local get_address_fn = nil

function getLossChoke()
    local chan = getNetChannel()
    if not chan or safeAddr(chan) == nil or safeAddr(chan[0]) == nil then return 0, 0 end
    if not get_avg_loss_fn then
        local ok1, res1 = pcall(function() return ffi.cast("float(__thiscall*)(void*, int)", chan[0][11]) end)
        local ok2, res2 = pcall(function() return ffi.cast("float(__thiscall*)(void*, int)", chan[0][12]) end)
        if ok1 and ok2 then
            get_avg_loss_fn = res1
            get_avg_choke_fn = res2
        else
            return 0, 0
        end
    end
    local ok_loss, loss = pcall(get_avg_loss_fn, chan, 1)
    local ok_choke, choke = pcall(get_avg_choke_fn, chan, 1)
    return math_floor((ok_loss and loss or 0) * 100 + 0.5), math_floor((ok_choke and choke or 0) * 100 + 0.5)
end

function getServerAddress()
    local chan = getNetChannel()
    if not chan or safeAddr(chan) == nil or safeAddr(chan[0]) == nil then return "menu" end
    if not get_address_fn then
        local ok, res = pcall(function() return ffi.cast("const char*(__thiscall*)(void*)", chan[0][1]) end)
        if ok then
            get_address_fn = res
        else
            return "menu"
        end
    end
    local ok_addr, res = pcall(get_address_fn, chan)
    if not ok_addr or res == nil then return "menu" end
    local ok_str, str = pcall(ffi.string, res)
    if not ok_str then return "menu" end
    return str == "loopback" and "local" or str
end

local latencies = {}
local lat_index = 0
local lat_count = 0
local last_sv_frame = -1
local cached_sv, cached_sv_var = 0, 0
function getServerSv()
    local frame = globals.framecount()
    if frame == last_sv_frame then
        return cached_sv, cached_sv_var
    end
    last_sv_frame = frame

    local lat = client.latency()
    lat_index = (lat_index % 64) + 1
    latencies[lat_index] = lat
    if lat_count < 64 then lat_count = lat_count + 1 end

    local sum = 0
    for i = 1, lat_count do sum = sum + latencies[i] end
    local mean = sum / lat_count

    local sum_sq = 0
    for i = 1, lat_count do sum_sq = sum_sq + (latencies[i] - mean)^2 end
    local variance = sum_sq / lat_count

    local base_sv = 1.0 / math_floor(1 / tickInterval() + 0.5) * 1000
    cached_sv = base_sv
    cached_sv_var = variance * 1000
    return cached_sv, cached_sv_var
end

local last_fps = 0
local last_fps_update = 0

function drawWatermark()
    if not hasOption("Watermark") then return end
    local cur_time = globals.realtime()
    if cur_time - last_fps_update > 0.25 then
        last_fps = math_floor(0.5 + 1 / math_max(globals.absoluteframetime(), 0.0001))
        last_fps_update = cur_time
    end
    local fps = last_fps
    local ping = getDisplayPing()
    local temp_list = {}
    local display = ui.get(menu.watermark_display) or {}
function has(t)
        for i=1, #display do if display[i] == t then return true end end
        return false
    end
    local wmAccent = { r = 0, g = 160, b = 255, a = 255 }
    local wmWhite = { r = 240, g = 240, b = 240, a = 255 }
    local gray_text = { r = 150, g = 150, b = 150, a = 255 }

function drawShadow(x, y, w, h)
        local c = math_floor(0.5 + w * 0.5)
        renderer.gradient(x, y, c, h, 0, 0, 0, 0, 0, 0, 0, 100, true)
        renderer.gradient(x + c, y, c, h, 0, 0, 0, 100, 0, 0, 0, 0, true)
    end
function drawOutline(x, y, w, h)
        local c = math_floor(0.5 + w * 0.5)
        renderer.gradient(x, y, c, 1, 0, 0, 0, 0, 0, 0, 0, 50, true)
        renderer.gradient(x + c, y, c, 1, 0, 0, 0, 50, 0, 0, 0, 0, true)
        renderer.gradient(x, y + h - 1, c, 1, 0, 0, 0, 0, 0, 0, 0, 50, true)
        renderer.gradient(x + c, y + h - 1, c, 1, 0, 0, 0, 50, 0, 0, 0, 0, true)
    end

    if has('Logo') then 
        table.insert(temp_list, { 
            { text = "NIGHT", color = wmAccent, bold = true }, 
            { text = "SENSE", color = wmWhite, bold = true } 
        }) 
    end
    if has('Username') then
        local lp = entity.get_local_player()
        local name = lp and entity.get_player_name(lp) or 'Player'
        table.insert(temp_list, { { text = name, color = wmWhite, bold = true } })
    end
    if has('FPS') then 
        local fps_col = fps < 60 and { r = 255, g = 80, b = 80, a = 255 } or wmWhite
        table.insert(temp_list, { 
            { text = tostring(fps), color = fps_col }, 
            { text = " FPS", color = gray_text } 
        }) 
    end
    if has('Ping') then 
        local ping_col = ping > 100 and { r = 255, g = 80, b = 80, a = 255 } or wmWhite
        table.insert(temp_list, { 
            { text = tostring(ping), color = ping_col }, 
            { text = " PING", color = gray_text } 
        }) 
    end
    if has('Loss / Choke') then
        local loss, choke = getLossChoke()
        local loss_color = loss > 0 and { r = 255, g = 80, b = 80, a = 255 } or wmWhite
        local choke_color = choke > 0 and { r = 255, g = 80, b = 80, a = 255 } or wmWhite
        table.insert(temp_list, {
            { text = tostring(loss) .. "%", color = loss_color },
            { text = " loss  ", color = gray_text },
            { text = tostring(choke) .. "%", color = choke_color },
            { text = " choke", color = gray_text }
        })
    end
    if has('Tickrate') then
        local tickrate = math_floor(1 / tickInterval() + 0.5)
        table.insert(temp_list, { 
            { text = tostring(tickrate), color = wmWhite }, 
            { text = " tick", color = gray_text } 
        })
    end
    if has('SV / Var') then
        local sv_val = getServerSv()
        local cli_var = getClientVar()
        table.insert(temp_list, {
            { text = string.format("%.1f", sv_val), color = wmWhite },
            { text = " ms sv  ", color = gray_text },
            { text = string.format("%.2f", cli_var), color = wmWhite },
            { text = " ms var", color = gray_text }
        })
    end
    if has('Server IP') then
        local addr = getServerAddress()
        table.insert(temp_list, { { text = addr, color = gray_text } })
    end
    if has('Speed') then
        local sp = 0
        local lp = entity.get_local_player()
        if lp then
            local ok, vx, vy = pcall(entity.get_prop, lp, "m_vecVelocity")
            if ok and vx then sp = math_sqrt(vx*vx + vy*vy) end
        end
        table.insert(temp_list, { 
            { text = tostring(math_floor(0.5 + sp)), color = wmWhite }, 
            { text = " SPEED", color = gray_text } 
        })
    end
    if has('K/D ratio') then
        local kd = nil
        local pr = entity.get_player_resource()
        local lp = entity.get_local_player()
        if pr and lp then
            local k = entity.get_prop(pr, "m_iKills", lp) or 0
            local d = entity.get_prop(pr, "m_iDeaths", lp) or 0
            kd = d > 0 and string.format("%.2f", k/d) or tostring(k)
        end
        if kd then 
            table.insert(temp_list, { 
                { text = kd, color = wmWhite }, 
                { text = " K/D", color = gray_text } 
            }) 
        end
    end
    if has('Clock') then
        local hr, mn, sc = client.system_time()
        table.insert(temp_list, { { text = string.format('%02d:%02d:%02d', hr, mn, sc), color = wmWhite } })
    end

    local count = #temp_list
    local max_w = 0
    local divider_str = "    "
    local divider_w = renderer.measure_text("", divider_str)

    for i = 1, count do
        local item = temp_list[i]
        for j = 1, #item do
            max_w = max_w + renderer.measure_text(item[j].bold and "b" or "", item[j].text)
        end
        if i ~= count then
            max_w = max_w + divider_w
        end
    end

    local w = max_w + 20
    local sx, sy = client.screen_size()
    local pos = ui.get(menu.watermark_pos) or "Top right"
    local x, y
    if pos == "Top right" then
        x = sx - w - 10
        y = 10
    elseif pos == "Top left" then
        x = 10
        y = 10
    else
        x = (sx - w) / 2
        y = sy - 25
    end

    drawShadow(x - 10, y, w + 20, 20)
    drawOutline(x - 10, y, w + 20, 20)

    local dx = x
    local dy = y + 10
    local offset = 0

    for i = 1, count do
        local item = temp_list[i]
        for j = 1, #item do
            local seg = item[j]
            renderer.text(dx + offset, dy - 5, seg.color.r, seg.color.g, seg.color.b, seg.color.a or 255, seg.bold and "b" or "", nil, seg.text)
            offset = offset + renderer.measure_text(seg.bold and "b" or "", seg.text)
        end

        if i ~= count then
            local line_x = dx + offset + math_floor(divider_w / 2)
            renderer.rectangle(line_x, y + 6, 1, 8, 255, 255, 255, 40)
            offset = offset + divider_w
        end
    end
end

local indicator_system = {}
indicator_system.registry = {}

function indicator_system.register(label, color, check_fn)
    table.insert(indicator_system.registry, {
        label = label,
        color = color,
        is_active = check_fn
    })
end

function indicator_system.draw(cx, cy, start_y)
    local current_y = start_y or (cy + 30)
    for i = 1, #indicator_system.registry do
        local ind = indicator_system.registry[i]
        if ind.is_active() then
            local label_str = type(ind.label) == "function" and ind.label() or ind.label
            local col = type(ind.color) == "function" and ind.color() or ind.color
            renderer.text(cx, current_y, col.r, col.g, col.b, 255, "c-", 0, label_str)
            current_y = current_y + 11
        end
    end
    return current_y
end

function isHotkeyActive(cb, hk)
    if not cb or not hk then return false end
    local ok1, val1 = pcall(ui.get, cb)
    if not ok1 or not val1 then return false end
    local ok2, active, mode = pcall(ui.get, hk)
    if not ok2 or mode == 0 then return false end 
    return active == true
end

indicator_system.register("ANTI-DEF", {r = 255, g = 107, b = 107}, function()
    return isHotkeyActive(menu.antidef, menu.antidef_hk)
end)

indicator_system.register("F-PITCH", {r = 180, g = 140, b = 255}, function()
    return isHotkeyActive(menu.fakepitch, menu.fakepitch_hk)
end)

indicator_system.register("F-WALK", {r = 255, g = 165, b = 0}, function()
    return isHotkeyActive(menu.fakewalk_res, menu.fakewalk_res_hk)
end)

indicator_system.register("LETHAL", {r = 255, g = 80, b = 80}, function()
    return isHotkeyActive(menu.lethal, menu.lethal_hk)
end)

indicator_system.register("PEEK", {r = 107, g = 255, b = 194}, function()
    return isHotkeyActive(menu.peek, menu.peek_hk)
end)

indicator_system.register("MD-OVR", {r = 255, g = 200, b = 0}, function()
    return isHotkeyActive(menu.mindam_override, menu.mindam_override_hk)
end)

function drawIndicators(cx, cy, start_y)
    if not active then return start_y end
    return indicator_system.draw(cx, cy, start_y)
end

local kill_effect_time = 0
local active_tracers = {}
local last_impact_tick = 0
function handle_bullet_impact(e)
    if not e then return end

    local lp = entity.get_local_player()
    if not lp or not entity.is_alive(lp) then return end

    local shooter = client.userid_to_entindex(e.userid)
    if shooter == lp then
        local tick = globals.tickcount()
        local ex, ey, ez = client.eye_position()
        local impacts = bullet_impacts
        if ex and impacts then
            local index = impacts.index
            local impact = impacts[index]
            impact.tick = tick
            impact.eye_x = ex
            impact.eye_y = ey
            impact.eye_z = ez
            impact.x = e.x
            impact.y = e.y
            impact.z = e.z
            impacts.index = (index % impacts.max) + 1
        end
    end

    if not ui.get(menu.tracers_enable) then return end
    if shooter ~= lp then return end

    local tick = globals.tickcount()
    if tick == last_impact_tick then return end
    last_impact_tick = tick

    local ex, ey, ez = client.eye_position()
    if not ex then return end

    local aa_enabled = false
    local ok_aa, ref_aa = pcall(ui.reference, "AA", "Anti-aimbot angles", "Enabled")
    if ok_aa and ref_aa then
        aa_enabled = ui.get(ref_aa)
    end

    local is_thirdperson = false
    local cx, cy, cz = client.camera_position()
    if ex and cx then
        local dx, dy, dz = ex - cx, ey - cy, ez - cz
        local dist = math.sqrt(dx*dx + dy*dy + dz*dz)
        if dist > 15 then
            is_thirdperson = true
        end
    end

    local sx, sy, sz
    if is_thirdperson then
        local ox, oy, oz = entity.get_origin(lp)
        local vx, vy, vz = entity.get_prop(lp, "m_vecViewOffset")
        if ox and vx then
            sx = ox + vx
            sy = oy + vy
            sz = oz + vz
        else
            sx, sy, sz = ex, ey, ez
        end
    else
        if aa_enabled then
            sx, sy, sz = ex, ey, ez
        else
            local pitch, yaw = client.camera_angles()
            if pitch and yaw then
                local p_rad = math.rad(pitch)
                local y_rad = math.rad(yaw)
                
                local forward_x = math.cos(p_rad) * math.cos(y_rad)
                local forward_y = math.cos(p_rad) * math.sin(y_rad)
                local forward_z = -math.sin(p_rad)
                
                local right_x = math.cos(y_rad + math.pi/2)
                local right_y = math.sin(y_rad + math.pi/2)
                local right_z = 0
                
                local up_x = -math.sin(p_rad) * math.cos(y_rad)
                local up_y = -math.sin(p_rad) * math.sin(y_rad)
                local up_z = -math.cos(p_rad)
                
                sx = ex + forward_x * 24 + right_x * 6.2 + up_x * -5
                sy = ey + forward_y * 24 + right_y * 6.2 + up_y * -5
                sz = ez + forward_z * 24 + right_z * 6.2 + up_z * -5
            else
                sx, sy, sz = ex, ey, ez
            end
        end
    end

    local r, g, b, a = ui.get(menu.tracers_color)
    local duration = (ui.get(menu.tracers_duration) or 20) * 0.1
    local width = ui.get(menu.tracers_width) or 1

    table.insert(active_tracers, {
        start_pos = {x = sx, y = sy, z = sz},
        end_pos = {x = e.x, y = e.y, z = e.z},
        color = {r = r, g = g, b = b, a = a},
        expire_time = globals.realtime() + duration,
        max_duration = duration,
        width = width
    })
end

function render_bullet_tracers()
    if not ui.get(menu.tracers_enable) then 
        active_tracers = {}
        return 
    end

    local now = globals.realtime()
    for i = #active_tracers, 1, -1 do
        local tracer = active_tracers[i]
        if now >= tracer.expire_time then
            table.remove(active_tracers, i)
        else
            local remaining = tracer.expire_time - now
            local age_pct = remaining / tracer.max_duration
            local alpha_pct = 1.0
            if age_pct < 0.25 then
                alpha_pct = age_pct / 0.25
            end

            local final_a = math.floor(tracer.color.a * alpha_pct)
            if final_a > 2 then
                local start_s = {renderer.world_to_screen(tracer.start_pos.x, tracer.start_pos.y, tracer.start_pos.z)}
                local end_s = {renderer.world_to_screen(tracer.end_pos.x, tracer.end_pos.y, tracer.end_pos.z)}

                if start_s[1] and start_s[2] and end_s[1] and end_s[2] then
                    local segments = 8
                    for s = 0, segments - 1 do
                        local pct1 = s / segments
                        local pct2 = (s + 1) / segments

                        local x1 = start_s[1] + (end_s[1] - start_s[1]) * pct1
                        local y1 = start_s[2] + (end_s[2] - start_s[2]) * pct1
                        local x2 = start_s[1] + (end_s[1] - start_s[1]) * pct2
                        local y2 = start_s[2] + (end_s[2] - start_s[2]) * pct2

                        local segment_alpha_factor = math.sin(pct1 * math.pi)
                        local segment_a = math.floor(final_a * segment_alpha_factor)

                        if segment_a > 2 then
                            local w1 = tracer.width + 4
                            for w_offset = -math.floor(w1/2), math.floor(w1/2) do
                                renderer.line(
                                    x1 + w_offset, y1, 
                                    x2 + w_offset, y2, 
                                    tracer.color.r, tracer.color.g, tracer.color.b, math.floor(segment_a * 0.12)
                                )
                            end

                            local w2 = tracer.width + 2
                            for w_offset = -math.floor(w2/2), math.floor(w2/2) do
                                renderer.line(
                                    x1 + w_offset, y1, 
                                    x2 + w_offset, y2, 
                                    tracer.color.r, tracer.color.g, tracer.color.b, math.floor(segment_a * 0.32)
                                )
                            end

                            local w3 = math.max(1, tracer.width)
                            for w_offset = -math.floor(w3/2), math.floor(w3/2) do
                                renderer.line(
                                    x1 + w_offset, y1, 
                                    x2 + w_offset, y2, 
                                    255, 255, 255, segment_a
                                )
                            end
                        end
                    end
                end
            end
        end
    end
end

local local_last_fire_time = 0
function onWeaponFire(e)
    if isBanned then return end
    if not active then return end
    if not e then return end
    local lp = entity.get_local_player()
    if not lp then return end

    local shooter = client.userid_to_entindex(e.userid)
    if shooter == lp then
        local_last_fire_time = globals.realtime()
    else
        if entity.is_enemy(shooter) and entity.is_alive(shooter) then
            local p = getSlot(shooter)
            if p then
                p._last_shot_tick = globals.tickcount()
            end
        end
    end
end

local _paintBusy = false
function onPaint()
    if _paintBusy then return end
    _paintBusy = true
    pcall(update_aspect_ratio_logic)
    local _paint_ok, _paint_err = pcall(function()
    if isBanned then
        local sw, sh = client.screen_size()
        renderer.text(sw / 2, sh / 2 - 100, 255, 120, 120, 255, "c+", 0, "Verification failed")
        renderer.text(sw / 2, sh / 2 - 80, 255, 120, 120, 255, "c+", 0, "Account Banned")
        return
    end

    local lp = entity.get_local_player()
    
function draw_3d_circle(x, y, z, radius, r, g, b, a)
        local last_sx, last_sy = nil, nil
        for i = 0, 360, 18 do
            local rad = math_rad(i)
            local px = x + math_cos(rad) * radius
            local py = y + math_sin(rad) * radius
            local sx, sy = renderer.world_to_screen(px, py, z)
            if sx and sy then
                if last_sx and last_sy then
                    renderer.line(last_sx, last_sy, sx, sy, r, g, b, a)
                end
                last_sx, last_sy = sx, sy
            else
                last_sx, last_sy = nil, nil
            end
        end
    end

    if lpState.peek_pos then
        local pulse = math_floor(math_abs(math_sin(globals.realtime() * 4)) * 150) + 100
        local r, g, b = 107, 255, 194
        if lpState.retreat then
            r, g, b = 255, 107, 107
        end
        draw_3d_circle(lpState.peek_pos.x, lpState.peek_pos.y, lpState.peek_pos.z, 25, r, g, b, pulse)
        draw_3d_circle(lpState.peek_pos.x, lpState.peek_pos.y, lpState.peek_pos.z, 12, r, g, b, math_floor(pulse * 0.5))
    end



    local username = lp and entity.get_player_name(lp) or "Player"
    ui.set(user_label, "Welcome, \aA4E61EFF" .. username)

    if drawClantag then drawClantag(false) end
    local active = ui.get(menu.res_mode)
    if hasOption("Watermark") then drawWatermark() end
    if drawNightMetrics then drawNightMetrics() elseif drawArcMetrics then drawArcMetrics() end
    local sw, sh = client.screen_size()
    local cx, cy = sw / 2, sh / 2
    local current_y = cy + 30

    if ui.get(menu.dt_indicator) and lp and entity.is_alive(lp) and NS_Prediction.dt_state.user_has_dt then
        local charge_ticks = NS_Prediction.dt_state.charge or 0
        local charge_pct = math.min(1, charge_ticks / 16)
        
        local r, g, b = 255, 80, 80
        if charge_pct >= 0.95 then
            r, g, b = 107, 255, 194
        elseif charge_pct >= 0.5 then
            r, g, b = 255, 200, 0
        end
        
        local style = ui.get(menu.dt_indicator_style)
        if style == "Percentage" then
            local text_str = string.format("DT %d%%", math.floor(charge_pct * 100))
            renderer.text(cx, current_y, r, g, b, 255, "c-", 0, text_str)
            current_y = current_y + 12
        else
            local w, h = 55, 4
            local bx = cx - w / 2
            
            renderer.text(cx, current_y, r, g, b, 255, "c-", 0, "DOUBLETAP")
            current_y = current_y + 10
            
            renderer.rectangle(bx - 1, current_y - 1, w + 2, h + 2, 0, 0, 0, 100)
            renderer.rectangle(bx, current_y, w, h, 20, 20, 20, 150)
            
            local fill_w = math.floor(w * charge_pct)
            if fill_w > 0 then
                renderer.rectangle(bx, current_y, fill_w, h, r, g, b, 255)
            end
            current_y = current_y + 12
        end
    end

    if active then
        drawIndicators(cx, cy, current_y)
    end

    if ui.get(menu.kill_effect) and kill_effect_time > 0 then
        local delta = globals.realtime() - kill_effect_time
        if delta < 0.5 then
            local sw, sh = client.screen_size()
            local r, g, b, a = ui.get(menu.kill_effect_color)
            local fade = (0.5 - delta) / 0.5
            local final_a = math.floor(a * fade)
            if final_a > 0 then
                renderer.rectangle(0, 0, sw, sh, r, g, b, final_a)
            end
        else
            kill_effect_time = 0
        end
    end

    render_bullet_tracers()
    if drawMovementNotifs then drawMovementNotifs() end
    if ui.get(menu.logs) then
        local now = globals.realtime()
        local sx, sy = client.screen_size()

        for i = #screen_logs, 1, -1 do
            if now >= screen_logs[i].time then
                table.remove(screen_logs, i)
            end
        end

        local count = #screen_logs
        if count > 0 then
            for idx = 1, count do
                local log = screen_logs[idx]
                local age = now - (log.time - 4.5) 

                local entry_factor = clamp(age / 0.25, 0, 1) 
                local exit_factor = clamp((log.time - now) / 0.35, 0, 1) 

                local entry_factor_eased = 1 - (1 - entry_factor) * (1 - entry_factor) * (1 - entry_factor)
                local exit_factor_eased = exit_factor * exit_factor * (3 - 2 * exit_factor)

                local alpha = math_floor(entry_factor_eased * exit_factor_eased * 255)

                local text_w = 0
                if log.segments then
                    for j = 1, #log.segments do
                        text_w = text_w + renderer.measure_text("", log.segments[j].text)
                    end
                else
                    text_w = renderer.measure_text("", log.text)
                end

                local slide_offset = (1 - entry_factor_eased) * 25
                local current_x = (sx - text_w) / 2 - slide_offset
                local text_y = (sy - 220) - ((count - idx) * 18)

    function drawShadowText(tx, ty, tr, tg, tb, ta, tstr)
                    renderer.text(tx, ty, tr, tg, tb, ta, "d", 0, tstr)
                end

                if log.segments then
                    for j = 1, #log.segments do
                        local seg = log.segments[j]
                        drawShadowText(current_x, text_y, seg.r, seg.g, seg.b, alpha, seg.text)
                        current_x = current_x + renderer.measure_text("", seg.text)
                    end
                else
                    drawShadowText(current_x, text_y, log.r, log.g, log.b, alpha, log.text)
                end
            end
        end
    end
    end)
    _paintBusy = false
    if not _paint_ok then
        pcall(client.color_log, 255, 100, 100, "[NightSense paint error]: " .. tostring(_paint_err))
    end
end