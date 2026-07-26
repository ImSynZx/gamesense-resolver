bullet_impacts = { index = 1, max = 64 }
do
    local impacts = bullet_impacts
    for i = 1, impacts.max do
        impacts[i] = { tick = 0, eye_x = 0, eye_y = 0, eye_z = 0, x = 0, y = 0, z = 0 }
    end

    impacts.get_inaccuracy = function(aim_eye_x, aim_eye_y, aim_eye_z, aim_shot_x, aim_shot_y, aim_shot_z, tick)
        local spread_angle = -1
        local best_diff = 9999
        for i = 1, impacts.max do
            local impact = impacts[i]
            if impact.tick > 0 then
                local tick_diff = math_abs(impact.tick - tick)
                if tick_diff <= 4 then
                    local aim_pitch, aim_yaw = vectorAngles(
                        aim_shot_x - aim_eye_x, 
                        aim_shot_y - aim_eye_y, 
                        aim_shot_z - aim_eye_z
                    )
                    local shot_pitch, shot_yaw = vectorAngles(
                        impact.x - impact.eye_x, 
                        impact.y - impact.eye_y, 
                        impact.z - impact.eye_z
                    )
                    
                    local diff_pitch = (aim_pitch - shot_pitch + 180) % 360 - 180
                    local diff_yaw = (aim_yaw - shot_yaw + 180) % 360 - 180
                    
                    local current_spread = math_sqrt(diff_pitch*diff_pitch + diff_yaw*diff_yaw)
                    if current_spread < 10.0 and tick_diff < best_diff then
                        best_diff = tick_diff
                        spread_angle = current_spread
                    end
                end
            end
        end
        return spread_angle
    end
end

function classifyMissReason(reason, shot_data)
    local aim_data = shot_data and shot_data.aim_data or nil
    local r = type(reason) == "string" and reason or "unknown"
    local rl = r:lower()

    local tick = aim_data and (aim_data.tick or (aim_data.original and aim_data.original.tick))
    if aim_data and aim_data.eye_x and aim_data.shot_x and tick then
        local spread_angle = bullet_impacts.get_inaccuracy(aim_data.eye_x, aim_data.eye_y, aim_data.eye_z, aim_data.shot_x, aim_data.shot_y, aim_data.shot_z, tick)
        if spread_angle and spread_angle >= 0 then
            aim_data.spread_angle = spread_angle
        end
    end

    if rl:find("predict") or rl:find("unreg") then
        return "prediction", "prediction error"
    elseif rl:find("death") or rl:find("dead") or rl:find("died") then
        return "death", "death"
    elseif rl:find("occlud") or rl:find("wall") or rl:find("obstruct") or rl:find("block") then
        return "obstruction", "occluded"
    end

    if aim_data and aim_data.spread_angle and aim_data.inaccuracy and aim_data.spread then
        local max_inaccuracy = aim_data.inaccuracy + aim_data.spread
        local max_inaccuracy_deg = math_deg(math_atan2(max_inaccuracy, 1))
        if aim_data.spread_angle < max_inaccuracy_deg then
            return "resolver", "resolver"
        else
            return "spread", "spread"
        end
    end

    if rl == "spread" then
        return "spread", "spread"
    elseif rl == "resolver" or rl:find("resolver") or rl:find("resolve") or rl:find("correction") or rl:find("desync") or rl:find("angle") then
        return "resolver", "resolver"
    end

    return "unknown", r
end

local clantag_last = ""
local last_clantag_tick = 0

local set_clan_tag_ffi
pcall(function()
    if client.find_signature and ffi then
        local sig = client.find_signature("engine.dll", "\x53\x56\x57\x8B\xDA\x8B\xF9\xFF\x15")
        if sig then
            set_clan_tag_ffi = ffi.cast("void(__fastcall*)(const char*, const char*)", sig)
        end
    end
end)

local function setClanTagNative(tag)
    tag = tag or ""
    if client.set_clan_tag then
        pcall(client.set_clan_tag, tag, tag)
        pcall(client.set_clan_tag, tag)
    end
    if set_clan_tag_ffi then
        pcall(set_clan_tag_ffi, tag, tag)
    end
end

function drawClantag(force)
    local want = clanActive
    if not want then
        if clantag_last ~= "" then
            clantag_last = ""
            setClanTagNative("")
        end
        return
    end

    local tick = globals.tickcount()
    if not force and (tick - last_clantag_tick < 24) then
        return
    end
    last_clantag_tick = tick

    local mode = ui.get(menu.clantag_mode) or "NightSense"
    local base_text = "nightsense"
    if mode == "Custom" then
        base_text = ui.get(menu.clantag_text) or ""
        if base_text == "" then base_text = "custom" end
    end

    local effect = ui.get(menu.clantag_effect) or "Static"
    local animated_tag = base_text
    local len = #base_text
    local anim_idx = math.floor(tick / 24)

    if effect == "Static" then
        animated_tag = base_text
    elseif effect == "Scroll" then
        local shift = anim_idx % (len + 1)
        animated_tag = base_text:sub(shift + 1) .. base_text:sub(1, shift)
    elseif effect == "Typewriter" then
        local total_steps = len * 2 + 6
        local progress = anim_idx % total_steps
        if progress < len then
            animated_tag = base_text:sub(1, progress + 1)
        elseif progress < len + 4 then
            animated_tag = base_text
        elseif progress < len * 2 + 4 then
            local chars_to_show = len - (progress - (len + 4))
            animated_tag = base_text:sub(1, chars_to_show)
        else
            animated_tag = " "
        end
    elseif effect == "Blink" then
        if anim_idx % 2 == 0 then
            animated_tag = base_text
        else
            animated_tag = " "
        end
    elseif effect == "Wave Highlight" then
        local shift = (anim_idx % len) + 1
        local left = base_text:sub(1, shift - 1):lower()
        local middle = base_text:sub(shift, shift):upper()
        local right = base_text:sub(shift + 1):lower()
        animated_tag = left .. middle .. right
    elseif effect == "Matrix Glitch" then
        local chars = {"@", "#", "$", "%", "&", "x", "*", "?", "!"}
        local glitch_pos = (anim_idx % len) + 1
        local r_char = chars[(anim_idx % #chars) + 1]
        animated_tag = base_text:sub(1, glitch_pos - 1) .. r_char .. base_text:sub(glitch_pos + 1)
    elseif effect == "Star Rotation" then
        local symbols = {"*", "+", "-", "=", "~", "/", "\\", "|"}
        local sym = symbols[(anim_idx % #symbols) + 1]
        animated_tag = sym .. " " .. base_text .. " " .. sym
    elseif effect == "Word Switcher" then
        local words = {
            base_text,
            base_text:sub(1, math.floor(len/2)),
            base_text:sub(math.floor(len/2) + 1),
            base_text:upper(),
            base_text:lower()
        }
        animated_tag = words[(anim_idx % #words) + 1]
    elseif effect == "Slide Loop" then
        local pad = "    "
        local full = pad .. base_text .. pad
        local shift = anim_idx % (len + 4)
        animated_tag = full:sub(shift + 1, shift + len)
    elseif effect == "Heartbeat Pulse" then
        local pulses = {
            base_text,
            "~ " .. base_text .. " ~",
            "♥ " .. base_text .. " ♥",
            "  " .. base_text .. "  "
        }
        animated_tag = pulses[(anim_idx % #pulses) + 1]
    elseif effect == "Arrow Sweep" then
        local arrows = {
            "> " .. base_text .. " <",
            ">> " .. base_text .. " <<",
            ">>> " .. base_text .. " <<<",
            " >> " .. base_text .. " << ",
            "  > " .. base_text .. " <  "
        }
        animated_tag = arrows[(anim_idx % #arrows) + 1]
    elseif effect == "Loading Spinner" then
        local spinners = {"|", "/", "-", "\\"}
        local sp = spinners[(anim_idx % #spinners) + 1]
        animated_tag = "[" .. sp .. "] " .. base_text
    elseif effect == "Snake Slide" then
        local pos = (anim_idx % (len + 2))
        local s = ""
        for i = 1, len do
            if i == pos then
                s = s .. "~"
            else
                s = s .. base_text:sub(i, i)
            end
        end
        animated_tag = s
    elseif effect == "Block Expansion" then
        local step = anim_idx % (len + 1)
        local s = ""
        for i = 1, len do
            if i <= step then
                s = s .. base_text:sub(i, i)
            else
                s = s .. "_"
            end
        end
        animated_tag = s
    end

    animated_tag = animated_tag:sub(1, 15)

    if not force and clantag_last == animated_tag then return end
    clantag_last = animated_tag
    setClanTagNative(animated_tag)
end
function onCreateMove(cmd)
    active = ui.get(menu.res_mode)
    local clantag_active = hasOption("Clantag")
    if clantag_active ~= clanActive then
        clanActive = clantag_active
        drawClantag(true)
    else drawClantag(false) end

    local lp = entity.get_local_player()
    if not lp or not entity.is_alive(lp) then return end

    local tc = tickCount()
    for idx, p in pairs(EnemyRecords) do
        if p.pending_shots and #p.pending_shots > 0 then
            local is_alive = entity.is_alive(idx)
            for j = #p.pending_shots, 1, -1 do
                local shot = p.pending_shots[j]
                local elapsed = tc - shot.tick
                if elapsed > 32 then
                    local last_hit = shot_state.hit_dedup[idx]
                    local hit_recently = last_hit and (tc - last_hit <= 32)
                    if not hit_recently then
                        if is_event_enabled("Aimbot") or is_event_enabled("Damage dealt") then
                            local target_name = entity.get_player_name(idx) or "enemy"
                            local distance = 0
                            local lx, ly, lz = entity.get_prop(lp, "m_vecOrigin")
                            local tx, ty, tz = entity.get_prop(idx, "m_vecOrigin")
                            if lx and tx then
                                local dx, dy, dz = lx - tx, ly - ty, lz - tz
                                distance = math.floor(math.sqrt(dx*dx + dy*dy + dz*dz) * 0.0254 + 0.5)
                            end
                            local category, friendly_reason
                            if not is_alive then
                                category, friendly_reason = "death", "death"
                            else
                                category, friendly_reason = classifyMissReason("unknown", { hc = shot.hc, aim_data = shot })
                                if (category == "unknown" or friendly_reason == "unknown") and lp then
                                    local guessed_reason, guessed_color = guessMissReason(lp, idx, shot)
                                    category = guessed_reason
                                    friendly_reason = guessed_reason
                                end
                            end
                            local r, g, b = 180, 180, 180
                            if friendly_reason == "event timeout" then
                                r, g, b = 150, 150, 150
                            elseif friendly_reason == "prediction error" then
                                r, g, b = 100, 180, 255
                            elseif category == "spread" or friendly_reason == "spread" then
                                if shot.spread_angle and shot.spread_angle >= 0 then
                                    friendly_reason = string.format("spread (%.2f°)", shot.spread_angle)
                                else
                                    friendly_reason = "spread"
                                end
                                r, g, b = 255, 80, 80
                            elseif category == "death" or friendly_reason == "death" then
                                friendly_reason = "death"
                                r, g, b = 150, 150, 150
                            elseif category == "resolver" or friendly_reason == "resolver" then
                                friendly_reason = "resolver"
                                r, g, b = 255, 200, 0
                            elseif category == "obstruction" or friendly_reason == "obstruction" then
                                friendly_reason = "obstruction"
                                r, g, b = 255, 120, 0
                            else
                                friendly_reason = "unknown"
                                r, g, b = 180, 180, 180
                            end

                            local side_str = shot.side == -1 and "L" or (shot.side == 1 and "R" or "0")
                            local delta_str = string.format("%d°", math_floor(0.5 + shot.delta))
                            local roll_str = shot.roll ~= 0 and string.format(" ~ roll: %d°", shot.roll) or ""
                            local res_info = ""
                            if shot.side ~= 0 then
                                res_info = string.format("%s [%s] (%s)%s", shot.source or "unknown", side_str, delta_str, roll_str)
                            end

                            formatMissLog(target_name, nil, friendly_reason, {r, g, b}, res_info, shot.hc, shot.bt, distance, shot)
                        end
                    end
                    aimbot_data[shot.id] = nil
                    table.remove(p.pending_shots, j)
                end
            end
        end
    end

    local ok_vel, vx, vy, vz = pcall(entity.get_prop, lp, "m_vecVelocity")
    vx = ok_vel and vx or 0
    vy = ok_vel and vy or 0
    vz = ok_vel and vz or 0

    local ok_origin, ox, oy, oz = pcall(entity.get_prop, lp, "m_vecOrigin")
    ox = ok_origin and ox or 0
    oy = ok_origin and oy or 0
    oz = ok_origin and oz or 0

    local eye_x, eye_y, eye_z = client.eye_position()
    if eye_x then
        lpState.ex, lpState.ey, lpState.ez = eye_x, eye_y, eye_z
    else
        lpState.ex, lpState.ey, lpState.ez = ox, oy, oz + 64
    end
    lpState.vx, lpState.vy, lpState.sp = vx, vy, math_sqrt(vx*vx + vy*vy)
    lpState.maxs = math_max(entity.get_prop(lp, "m_flMaxspeed") or 250, 1)
    local cam_a, cam_b = nil, nil
    if client.camera_angles then cam_a, cam_b = client.camera_angles() end
    lpState.yaw = cam_b or cam_a or entity.get_prop(lp, "m_angEyeAngles[1]") or 0

    local is_firing = false
    local weapon_ent = entity.get_player_weapon(lp)
    if weapon_ent then
        local next_attack = entity.get_prop(weapon_ent, "m_flNextPrimaryAttack") or 0
        local server_time = (entity.get_prop(lp, "m_nTickBase") or 0) * globals.tickinterval()
        local clip = entity.get_prop(weapon_ent, "m_iClip1") or -1
        if clip > 0 and (bit.band(cmd.buttons, 1) ~= 0) and (server_time >= next_attack) then
            is_firing = true
        end
    end

    local mindam_override_active = ui.get(menu.mindam_override) and ui.get(menu.mindam_override_hk)
    local ok_md, ref_mindam = pcall(ui.reference, "Rage", "Aimbot", "Minimum damage")
    if ok_md and ref_mindam then
        if mindam_override_active then
            if not original_mindam then
                original_mindam = ui.get(ref_mindam)
            end
            ui.set(ref_mindam, ui.get(menu.mindam_override_val))
        else
            if original_mindam then
                ui.set(ref_mindam, original_mindam)
                original_mindam = nil
            end
        end
    end

    local target = client.current_threat()
    if target and entity.is_enemy(target) then
        local p = EnemyRecords[target]
        if p then
            pcall(plist.set, target, "Force body aim", p._baim_wanted == true)
            pcall(plist.set, target, "Override safe point", p._safe_wanted and "On" or "Default")
        end
    end

    local adaptive_mp_active = ui.get(menu.adaptive_multipoint) == true
    if ref_mp_scale then
        local target = client.current_threat()
        
        if original_multipoint_scale and (not adaptive_mp_active or not target or not entity.is_enemy(target)) then
            ui.set(ref_mp_scale, original_multipoint_scale)
            original_multipoint_scale = nil
        end
        
        if adaptive_mp_active and target and entity.is_enemy(target) then
            local p = EnemyRecords[target]
            if p then
                if not original_multipoint_scale then
                    original_multipoint_scale = ui.get(ref_mp_scale)
                end
                
                local base_scale = original_multipoint_scale or ui.get(ref_mp_scale)
                
                local confidence = p._pred_confidence or 100
                local speed = p.speed or 0
                local is_volatile = p.is_defensive_aa or (p.lc_state and p.lc_state > 1) or p._exploit
                
                local scale_factor = 1.0
                if is_volatile then
                    scale_factor = 0.70
                elseif speed > 180 then
                    scale_factor = 0.75
                elseif confidence < 45 then
                    scale_factor = 0.80
                elseif speed > 50 then
                    scale_factor = 0.85
                end
                
                local scale = math.max(30, math.min(100, math.floor(base_scale * scale_factor)))
                ui.set(ref_mp_scale, scale)
            end
        end
    end

    local dt_recharge_enabled = ui.get(menu.dt_recharge)
    
    local weapon_ent = entity.get_player_weapon(lp)
    local is_shootable = false
    if weapon_ent and weapon_ent ~= 0 then
        local raw_idx = entity.get_prop(weapon_ent, "m_iItemDefinitionIndex")
        if raw_idx then
            local wpn_idx = bit.band(raw_idx, 0xFFFF)
            local is_knife = (wpn_idx == 59 or wpn_idx == 74 or (wpn_idx >= 500 and wpn_idx <= 525))
            local is_grenade_or_bomb = (wpn_idx == 31 or (wpn_idx >= 43 and wpn_idx <= 49))
            if not is_knife and not is_grenade_or_bomb then
                is_shootable = true
            end
        end
    end

    local user_has_dt = ref_dt_cb and ref_dt_hk and ui.get(ref_dt_cb) and ui.get(ref_dt_hk) and is_shootable
    NS_Prediction.dt_state.user_has_dt = user_has_dt
    local tick = globals.tickcount()
    local tickrate = math.floor(1 / globals.tickinterval() + 0.5)
    local charge_increment = 64 / tickrate

    local next_attack = weapon_ent and entity.get_prop(weapon_ent, "m_flNextPrimaryAttack") or 0
    local server_time = (entity.get_prop(lp, "m_nTickBase") or 0) * globals.tickinterval()
    local clip = weapon_ent and entity.get_prop(weapon_ent, "m_iClip1") or 0
    local in_reload = weapon_ent and (entity.get_prop(weapon_ent, "m_bInReload") ~= 0) or false
    local can_fire = server_time >= next_attack and clip > 0 and not in_reload

    if not user_has_dt then
        NS_Prediction.dt_state.charge = 0
        NS_Prediction.dt_state.last_weapon = nil
    else
        if weapon_ent ~= NS_Prediction.dt_state.last_weapon then
            NS_Prediction.dt_state.charge = 0
            NS_Prediction.dt_state.last_weapon = weapon_ent
        end

        local is_firing_now = is_firing or (globals.realtime() - local_last_fire_time <= 0.05)
        if is_firing_now then
            NS_Prediction.dt_state.charge = 0
            NS_Prediction.dt_state.last_fire_tick = tick
        elseif not NS_Prediction.dt_state.toggle_state then
            NS_Prediction.dt_state.charge = 0
        else
            NS_Prediction.dt_state.charge = math.min(16, NS_Prediction.dt_state.charge + charge_increment)
        end
    end

    local is_holding_attack = (bit.band(cmd.buttons, 1) ~= 0)
    if dt_recharge_enabled and user_has_dt and not is_holding_attack then
        local recharge_threshold = 14
        local recharge_needed = NS_Prediction.dt_state.charge < recharge_threshold
        
        if recharge_needed then
            local ticks_since_fire = tick - NS_Prediction.dt_state.last_fire_tick
            local ticks_since_teleport = tick - NS_Prediction.dt_state.last_defensive_tick
            local trigger_recharge = false
            local ticks_since_recharge = tick - NS_Prediction.dt_state.last_recharge_tick
            
            if ticks_since_fire >= 4 and ticks_since_fire <= 8 and ticks_since_recharge > 16 then
                trigger_recharge = true
            elseif ticks_since_teleport >= 2 and ticks_since_teleport <= 6 and ticks_since_recharge > 16 then
                trigger_recharge = true
            elseif ticks_since_recharge > 64 and NS_Prediction.dt_state.charge < 10 then
                trigger_recharge = true
            end
            
            if trigger_recharge then
                NS_Prediction.forceRecharge()
            end
        end
    end

    local ok_hc, ref_hitchance = pcall(ui.reference, "Rage", "Aimbot", "Minimum hit chance")
    if ok_hc and ref_hitchance then
        if ui.get(menu.spread_optimizer) then
            local flags = entity.get_prop(lp, "m_fFlags") or 0
            local is_on_ground = bit.band(flags, 1) ~= 0
            
            if is_on_ground then
                local velocity_modifier = entity.get_prop(lp, "m_flVelocityModifier") or 1.0
                local wpn_ptr = getEntity(weapon_ent)
                local inaccuracy = 0
                if wpn_ptr then
                    inaccuracy = getWeaponInaccuracy(wpn_ptr) or 0
                end
                
                local raw_idx = entity.get_prop(weapon_ent, "m_iItemDefinitionIndex")
                local wpn_idx = raw_idx and bit.band(raw_idx, 0xFFFF) or 0
                
                local standing_inaccuracy = 0.015
                if wpn_idx == 9 or wpn_idx == 40 then
                    standing_inaccuracy = 0.004
                elseif wpn_idx == 11 or wpn_idx == 38 then
                    standing_inaccuracy = 0.008
                elseif wpn_idx == 1 or wpn_idx == 64 then
                    standing_inaccuracy = 0.012
                end
                
                local ratio = inaccuracy / standing_inaccuracy
                local is_inaccurate = ratio > 1.25 or velocity_modifier < 0.95
                
                if is_inaccurate then
                    if not original_hitchance then
                        original_hitchance = ui.get(ref_hitchance)
                    end
                    
                    local base_hc = original_hitchance or ui.get(ref_hitchance)
                    local extra_hc = 0
                    if ratio > 1.25 then
                        extra_hc = math.min(12, math.floor((ratio - 1.25) * 4.5))
                    end
                    
                    if velocity_modifier < 0.95 then
                        extra_hc = extra_hc + math.floor((1.0 - velocity_modifier) * 80)
                    end
                    
                    local target_hc = base_hc + math.min(15, extra_hc)
                    target_hc = math.max(base_hc, math.min(99, target_hc))
                    
                    ui.set(ref_hitchance, target_hc)
                else
                    if original_hitchance then
                        ui.set(ref_hitchance, original_hitchance)
                        original_hitchance = nil
                    end
                end
            else
                if original_hitchance then
                    ui.set(ref_hitchance, original_hitchance)
                    original_hitchance = nil
                end
            end
        else
            if original_hitchance then
                ui.set(ref_hitchance, original_hitchance)
                original_hitchance = nil
            end
        end
    end
end

local hitgroup_names = {
    [0] = "generic",
    [1] = "head",
    [2] = "chest",
    [3] = "stomach",
    [4] = "left arm",
    [5] = "right arm",
    [6] = "left leg",
    [7] = "right leg",
    [10] = "gear"
}

function onAimFire(d)
    if isBanned then return end
    shot_state.fire_tick = globals.tickcount()
    if not d or type(d.target) ~= "number" then return end
    local history = math.max(0, globals.tickcount() - d.tick)
    local p = getSlot(d.target)
    if not p then return end
    p.last_shot_fire_tick = globals.tickcount()

    local activeState = "standing"
    if p then
        local is_standing, is_moving, is_peeking, is_choking = NS_Prediction.getTargetState(p)
        if is_peeking then
            activeState = "peek"
        elseif is_moving then
            activeState = "moving"
        elseif is_choking then
            activeState = "choking"
        elseif is_standing then
            activeState = "standing"
        end
    end

    local conf_snapshot = {}
    for k, v in pairs(p.last_reported_confidences) do
        conf_snapshot[k] = v
    end

    local server_tc = 0
    if globals.servertickcount then
        server_tc = globals.servertickcount()
    elseif globals.tickcount then
        server_tc = globals.tickcount()
    end

    local eye_x, eye_y, eye_z = client.eye_position()
    local inaccuracy = 0
    local spread = 0
    local lp_ent = entity.get_local_player()
    if lp_ent then
        local wpn = entity.get_player_weapon(lp_ent)
        if wpn and wpn > 0 then
            local wpn_ptr = getEntity(wpn)
            if wpn_ptr then
                inaccuracy = getWeaponInaccuracy(wpn_ptr) or 0
                spread = getWeaponSpread(wpn_ptr) or 0
            end
        end
    end

    local shot = {
        id = d.id,
        side = p.rs,
        delta = p.rd,
        roll = p.rr or 0,
        conf = p.rc,
        tick = d.tick or tickCount(),
        source = p._arb_source or "unknown",
        state = activeState,
        confidences = conf_snapshot,
        hc = d.hit_chance or 0,
        bt = history,
        eye_x = eye_x,
        eye_y = eye_y,
        eye_z = eye_z,
        shot_x = d.x,
        shot_y = d.y,
        shot_z = d.z,
        inaccuracy = inaccuracy,
        spread = spread
    }
    table.insert(p.pending_shots, shot)
    if #p.pending_shots > 8 then
        table.remove(p.pending_shots, 1)
    end

    aimbot_data[d.id] = {
        original = d,
        history = history,
        server_tick = server_tc,
        resolved_by = p._arb_source or "unknown",
        dropped_packets = {},
        self_choke = globals.chokedcommands(),
        velocity_modifier = entity.get_prop(entity.get_local_player(), "m_flVelocityModifier") or 1.0,
        total_hits = entity.get_prop(entity.get_local_player(), "m_totalHitsOnServer") or 0,
        boosted = d.boosted,
        handle_time = globals.realtime(),
        safety = getSafety(d.target, d.boosted),
        eye_x = eye_x,
        eye_y = eye_y,
        eye_z = eye_z,
        shot_x = d.x,
        shot_y = d.y,
        shot_z = d.z,
        inaccuracy = inaccuracy,
        spread = spread
    }
end

function onAimHit(d)
    if isBanned then return end
    if not d or type(d.target) ~= "number" then return end
    local p = getSlot(d.target)

    local shot = nil
    if active then
        p.prediction_misses = 0

        if not p.learning then p.learning = {} end
        p.learning.hit_streak = (p.learning.hit_streak or 0) + 1

        shot = popPendingShot(p, d.id)
        if shot then
            p.last_bt_ticks = shot.bt
            processShotFeedback(p, true, d.damage, shot)
            if shot.side then
                p.learning.successful_sides[shot.side] = (p.learning.successful_sides[shot.side] or 0) + 1
                local outcome = p.resolver_memory.shot_outcome
                outcome.total_shots_resolved = outcome.total_shots_resolved + 1
                outcome.hits_per_side[shot.side] = outcome.hits_per_side[shot.side] + 1
            end
            if d.hitgroup then
                p.learning.favored_hitgroups[d.hitgroup] = (p.learning.favored_hitgroups[d.hitgroup] or 0) + 1
            end
        end
    else
        shot = popPendingShot(p, d.id)
    end
    if not is_event_enabled("Damage dealt") then 
        aimbot_data[d.id] = nil
        return 
    end
    local last_hit_tick = shot_state.hit_dedup[d.target]
    if last_hit_tick and math.abs(globals.tickcount() - last_hit_tick) <= 1 then
        aimbot_data[d.id] = nil
        return
    end
    shot_state.hit_log_tick = globals.tickcount()
    shot_state.hit_dedup[d.target] = globals.tickcount()
    local aim_data = aimbot_data[d.id]
    local hc = d.hit_chance or 0
    if aim_data then
        if aim_data.original then
            hc = aim_data.original.hit_chance or hc
        elseif aim_data.hc then
            hc = aim_data.hc or hc
        end
    end
    local bt = d.backtrack or 0
    if aim_data then
        if aim_data.history then
            bt = aim_data.history or bt
        elseif aim_data.bt then
            bt = aim_data.bt or bt
        end
    end
    local hitgroup_name = hitgroup_names[d.hitgroup] or "generic"
    local aimed_group_id = aim_data and aim_data.original and aim_data.original.hitgroup
    local aimed_group_name = aimed_group_id and hitgroup_names[aimed_group_id] or nil

    local mismatch_str = ""
    if aim_data and aim_data.original and aimed_group_name and aimed_group_name ~= "" then
        local aimed_dmg = aim_data.original.damage
        local hg_diff = hitgroup_name ~= aimed_group_name
        local dmg_diff = aimed_dmg and (d.damage ~= aimed_dmg)
        if hg_diff or dmg_diff then
            local diff_parts = {}
            if dmg_diff then table.insert(diff_parts, "dmg: " .. tostring(aimed_dmg)) end
            if hg_diff then table.insert(diff_parts, "hitgroup: " .. aimed_group_name) end
            mismatch_str = " | mismatch: [ " .. table.concat(diff_parts, " | ") .. " ]"
        end
    end

    local res_info = "unknown"
    if shot then
        local side_str = shot.side == -1 and "L" or (shot.side == 1 and "R" or "0")
        local delta_str = string.format("%d°", math_floor(0.5 + shot.delta))
        local roll_str = shot.roll ~= 0 and string.format(" ~ roll: %d°", shot.roll) or ""

        local extra_flags = {}
        if aim_data and aim_data.original then
            if aim_data.original.teleported then table.insert(extra_flags, "teleport") end
            if aim_data.original.extrapolated then table.insert(extra_flags, "extrap") end
            if aim_data.original.high_priority then table.insert(extra_flags, "on-shot") end
        end
        local flags_str = #extra_flags > 0 and (" (" .. table.concat(extra_flags, ", ") .. ")") or ""

        if shot.side == 0 then
            res_info = ""
        else
            res_info = string.format("%s [%s] (%s)%s%s", shot.source, side_str, delta_str, roll_str, flags_str)
        end
    else
        res_info = aim_data and aim_data.resolved_by or "unknown"
        if res_info == 0 or res_info == "0" or res_info == "unknown" then
            if p.rs == 0 then
                res_info = ""
            else
                res_info = string.format("fallback [%s] (%d°)", p.rs == -1 and "L" or "R", p.rd)
            end
        end
    end

    if mismatch_str ~= "" then
        res_info = res_info .. mismatch_str
    end

    local target_name = entity.get_player_name(d.target) or "enemy"
    local hp_left = math_max(0, entity.get_prop(d.target, "m_iHealth") or 0)

    local hitgroup_str = hitgroup_name
    local damage_str = tostring(d.damage or 0)

    local local_player = entity.get_local_player()
    local distance = 0
    local ping = 0
    local weapon_name = "unknown"

    if local_player and d.target then
        local lx, ly, lz = entity.get_prop(local_player, "m_vecOrigin")
        local tx, ty, tz = entity.get_prop(d.target, "m_vecOrigin")
        if lx and tx then
            local dx, dy, dz = lx - tx, ly - ty, lz - tz
            distance = math.floor(math.sqrt(dx*dx + dy*dy + dz*dz) * 0.0254 + 0.5)
        end
        local resource = entity.get_player_resource()
        if resource then
            ping = entity.get_prop(resource, "m_iPing", local_player) or 0
        end
        local weapon_ent = entity.get_player_weapon(local_player)
        if weapon_ent then
            local classname = entity.get_classname(weapon_ent)
            if classname then
                weapon_name = classname:gsub("CWeapon", ""):gsub("C", ""):lower()
            end
        end
    end

    formatHitLog(target_name, hitgroup_str, damage_str, hp_left, res_info, hc, bt, distance, aim_data)
    aimbot_data[d.id] = nil
end

function onAimMiss(d)
    if isBanned or not d or type(d.target) ~= "number" then return end
    
    local d_copy = {
        id = d.id,
        target = d.target,
        reason = d.reason,
        hitgroup = d.hitgroup,
        hit_chance = d.hit_chance,
        backtrack = d.backtrack
    }

    client.delay_call(0.01, function()
        local p = getSlot(d_copy.target)
        if not p then return end

        local shot = popPendingShot(p, d_copy.id)
        local aim_data = shot or aimbot_data[d_copy.id]
        local shot_hc = aim_data and aim_data.hc or (d_copy.hit_chance or 0)
        local category, friendly_reason = classifyMissReason(d_copy.reason, { hc = shot_hc, aim_data = aim_data })

        local lp = entity.get_local_player()
        if (category == "unknown" or friendly_reason == "unknown") and lp then
            local guessed_reason, guessed_color = guessMissReason(lp, d_copy.target, aim_data)
            category = guessed_reason
            friendly_reason = guessed_reason
        end

        if active then
            if not p.learning then p.learning = {} end
            p.learning.hit_streak = 0

            if category == "prediction" or category == "extrapolation failure" then
                if shot_hc < 85 then
                    p.prediction_misses = (p.prediction_misses or 0) + 1
                    p._pred_confidence = math_max(50, (p._pred_confidence or 100) - 5)
                end
            elseif category == "resolver" then
                p.prediction_misses = 0
            end

            if shot then
                p.last_bt_ticks = shot.bt
            end

            if category == "resolver" then
                if shot then
                    processShotFeedback(p, false, 0, shot)
                    if shot.side then
                        p.learning.successful_sides[shot.side] = math.max(0, (p.learning.successful_sides[shot.side] or 0) - 1)
                        local outcome = p.resolver_memory.shot_outcome
                        outcome.total_shots_resolved = outcome.total_shots_resolved + 1
                        outcome.misses_per_side[shot.side] = outcome.misses_per_side[shot.side] + 1
                    end
                end
            end
        else
            if shot then
                p.last_bt_ticks = shot.bt
            end
        end

        if not is_event_enabled("Aimbot") and not is_event_enabled("Damage dealt") then 
            aimbot_data[d_copy.id] = nil
            return 
        end

        local hc = d_copy.hit_chance or 0
        if aim_data then
            if aim_data.original then
                hc = aim_data.original.hit_chance or hc
            elseif aim_data.hc then
                hc = aim_data.hc or hc
            end
        end
        local bt = d_copy.backtrack or 0
        if aim_data then
            if aim_data.history then
                bt = aim_data.history or bt
            elseif aim_data.bt then
                bt = aim_data.bt or bt
            end
        end
        local res_info = "unknown"

        if shot then
            local side_str = shot.side == -1 and "L" or (shot.side == 1 and "R" or "0")
            local delta_str = string.format("%d°", math_floor(0.5 + shot.delta))
            local roll_str = shot.roll ~= 0 and string.format(" ~ roll: %d°", shot.roll) or ""

            local extra_flags = {}
            if aim_data and aim_data.original then
                if aim_data.original.teleported then table.insert(extra_flags, "teleport") end
                if aim_data.original.extrapolated then table.insert(extra_flags, "extrap") end
                if aim_data.original.high_priority then table.insert(extra_flags, "on-shot") end
            end
            local flags_str = #extra_flags > 0 and (" (" .. table.concat(extra_flags, ", ") .. ")") or ""

            if shot.side == 0 then
                res_info = ""
            else
                res_info = string.format("%s [%s] (%s)%s%s", shot.source, side_str, delta_str, roll_str, flags_str)
            end
        else
            res_info = aim_data and aim_data.resolved_by or "unknown"
            if res_info == 0 or res_info == "0" or res_info == "unknown" then
                if p.rs == 0 then
                    res_info = ""
                else
                    res_info = string.format("fallback [%s] (%d°)", p.rs == -1 and "L" or "R", p.rd)
                end
            end
        end

        local target_name = entity.get_player_name(d_copy.target) or "enemy"
        local hitgroup_str = hitgroup_names[d_copy.hitgroup] or "generic"
        local r, g, b = 180, 180, 180
        local lp = entity.get_local_player()

        if friendly_reason == "event timeout" then
            r, g, b = 150, 150, 150
        elseif friendly_reason == "damage rejection" then
            r, g, b = 255, 120, 0
        elseif friendly_reason == "prediction error" then
            r, g, b = 100, 180, 255
        elseif category == "spread" or friendly_reason == "spread" then
            if aim_data and aim_data.spread_angle and aim_data.spread_angle >= 0 then
                friendly_reason = string.format("spread (%.2f°)", aim_data.spread_angle)
            else
                friendly_reason = "spread"
            end
            r, g, b = 255, 80, 80
        elseif category == "death" or friendly_reason == "death" then
            friendly_reason = "death"
            r, g, b = 150, 150, 150
        elseif category == "resolver" or friendly_reason == "resolver" then
            friendly_reason = "resolver"
            r, g, b = 255, 200, 0
        elseif category == "invalid record" or friendly_reason == "invalid record" then
            friendly_reason = "invalid record"
            r, g, b = 150, 150, 150
        elseif category == "extrapolation failure" or friendly_reason == "extrapolation failure" then
            friendly_reason = "extrapolation failure"
            r, g, b = 180, 100, 255
        elseif category == "obstruction" or friendly_reason == "obstruction" then
            friendly_reason = "obstruction"
            r, g, b = 255, 120, 0
        elseif category == "unknown" or friendly_reason == "unknown" then
            if lp then
                local guessed_reason, guessed_color = guessMissReason(lp, d_copy.target, hc)
                friendly_reason = guessed_reason
                r, g, b = guessed_color[1], guessed_color[2], guessed_color[3]
            else
                friendly_reason = "unknown"
            end
        end

        local distance = 0
        if lp and d_copy.target then
            local lx, ly, lz = entity.get_prop(lp, "m_vecOrigin")
            local tx, ty, tz = entity.get_prop(d_copy.target, "m_vecOrigin")
            if lx and tx then
                distance = math.floor(math.sqrt((lx - tx)^2 + (ly - ty)^2 + (lz - tz)^2) * 0.0254 + 0.5)
            end
        end

        formatMissLog(target_name, hitgroup_str, friendly_reason, {r, g, b}, res_info, hc, bt, distance, aim_data)
        aimbot_data[d_copy.id] = nil
    end)
end

function onPlayerHurt(e)
    if isBanned then return end
    if not e then return end
    local lp = entity.get_local_player()
    if not lp or client.userid_to_entindex(e.attacker) ~= lp then return end
    local vict = client.userid_to_entindex(e.userid)
    if not vict then return end
    local last_hit_tick = shot_state.hit_dedup[vict]
    if last_hit_tick and math.abs(globals.tickcount() - last_hit_tick) <= 8 then
        return
    end
    local p = getSlot(vict)
    if active then
        p.prediction_misses = 0
        p.misses = 0
        p.first_missed_side = nil
    end

    if is_event_enabled("Damage dealt") then
        shot_state.hit_log_tick = globals.tickcount()
        shot_state.hit_dedup[vict] = globals.tickcount()

        local target_name = entity.get_player_name(vict) or "enemy"
        local hitgroup_name = hitgroup_names[e.hitgroup] or "generic"
        local hp_left = math.max(0, e.health or 0)
        local damage_str = tostring(e.dmg_health or 0)

        local distance = 0
        local lx, ly, lz = entity.get_prop(lp, "m_vecOrigin")
        local tx, ty, tz = entity.get_prop(vict, "m_vecOrigin")
        if lx and tx then
            local dx, dy, dz = lx - tx, ly - ty, lz - tz
            distance = math.floor(math.sqrt(dx*dx + dy*dy + dz*dz) * 0.0254 + 0.5)
        end

        local shot = nil
        if p.pending_shots and #p.pending_shots > 0 then
            shot = table.remove(p.pending_shots, 1)
        end

        local bt = shot and shot.bt or 0
        local hc = shot and shot.hc or 0
        local aim_data = shot and aimbot_data[shot.id]

        local res_info = ""
        if shot then
            local side_str = shot.side == -1 and "L" or (shot.side == 1 and "R" or "0")
            local delta_str = string.format("%d°", math_floor(0.5 + shot.delta))
            local roll_str = shot.roll ~= 0 and string.format(" ~ roll: %d°", shot.roll) or ""

            local extra_flags = {}
            if aim_data and aim_data.original then
                if aim_data.original.teleported then table.insert(extra_flags, "teleport") end
                if aim_data.original.extrapolated then table.insert(extra_flags, "extrap") end
                if aim_data.original.high_priority then table.insert(extra_flags, "on-shot") end
            end
            local flags_str = #extra_flags > 0 and (" (" .. table.concat(extra_flags, ", ") .. ")") or ""

            if shot.side ~= 0 then
                res_info = string.format("%s [%s] (%s)%s%s", shot.source, side_str, delta_str, roll_str, flags_str)
            end
        else
            res_info = aim_data and aim_data.resolved_by or "unknown"
            if res_info == 0 or res_info == "0" or res_info == "unknown" then
                if p.rs == 0 then
                    res_info = ""
                else
                    res_info = string.format("fallback [%s] (%d°)", p.rs == -1 and "L" or "R", p.rd)
                end
            end
        end

        formatHitLog(target_name, hitgroup_name, damage_str, hp_left, res_info, hc, bt, distance, aim_data)
    end
end

function onPlayerDeath(e)
    if isBanned then return end
    if not e then return end
    local lp = entity.get_local_player()
    if not lp then return end

    local attacker = client.userid_to_entindex(e.attacker)
    local victim = client.userid_to_entindex(e.userid)
    if victim == lp then
        for idx, p in pairs(EnemyRecords) do
            p.pending_shots = {}
        end
        for k in pairs(aimbot_data) do
            aimbot_data[k] = nil
        end
        return
    end

    if victim and victim ~= lp then
        local p = EnemyRecords[victim]
        if p and p.pending_shots and #p.pending_shots > 0 then
            if is_event_enabled("Aimbot") or is_event_enabled("Damage dealt") then
                local target_name = entity.get_player_name(victim) or "enemy"
                local distance = 0
                local lx, ly, lz = entity.get_prop(lp, "m_vecOrigin")
                local tx, ty, tz = entity.get_prop(victim, "m_vecOrigin")
                if lx and tx then
                    distance = math.floor(math.sqrt((lx - tx)^2 + (ly - ty)^2 + (lz - tz)^2) * 0.0254 + 0.5)
                end
                for j = 1, #p.pending_shots do
                    local shot = p.pending_shots[j]
                    formatMissLog(target_name, nil, "death", {150, 150, 150}, "", shot.hc, shot.bt, distance, shot)
                    aimbot_data[shot.id] = nil
                end
            end
            p.pending_shots = {}
        end
    end

    if attacker == lp and victim ~= lp then
        if ui.get(menu.kill_effect) then
            kill_effect_time = globals.realtime()
        end

        local chat_active = hasOption("Killsay")
        if chat_active then
            local phrase = killsayPhrases[math.random(1, #killsayPhrases)]
            pcall(client.exec, "say " .. phrase)
        end
    end
end

function handleAutoBuy(retries)
    if not ui.get(menu.autobuy) then return end

    local lp = entity.get_local_player()
    if not lp then return end
    local cash = entity.get_prop(lp, "m_iAccount") or 0

    retries = retries or 0

    local is_pistol_round = (cash == 800 or cash == 1000)

    if not is_pistol_round and ui.get(menu.autobuy_only16k) and cash < 15900 then
        if retries < 5 then
            client.delay_call(0.1, function()
                handleAutoBuy(retries + 1)
            end)
        end
        return
    end

    local pistol_only = ui.get(menu.autobuy_pistol_round) and is_pistol_round

    local main = ui.get(menu.autobuy_main)
    if not pistol_only and main ~= "None" then
        if main == "Auto-Sniper" then
            client.exec("buy scar20; buy g3sg1")
        elseif main == "SSG 08" then
            client.exec("buy ssg08")
        elseif main == "AWP" then
            client.exec("buy awp")
        elseif main == "AK-47 / M4" then
            client.exec("buy ak47; buy m4a1")
        end
    end

    local sec = ui.get(menu.autobuy_sec)
    if sec ~= "None" then
        if sec == "Desert Eagle / Revolver" then
            client.exec("buy deagle; buy revolver")
        elseif sec == "Dual Berettas" then
            client.exec("buy elite")
        elseif sec == "P250" then
            client.exec("buy p250")
        elseif sec == "Five-SeveN / Tec-9" then
            client.exec("buy fiveseven; buy tec9")
        end
    end

    if not pistol_only then
        local utils = ui.get(menu.autobuy_extras) or {}
        local has_util = function(val)
            for i=1, #utils do if utils[i] == val then return true end end
            return false
        end
        if has_util("Armor") then
            client.exec("buy vesthelm; buy vest")
        end
        if has_util("Zeus x27") then
            client.exec("buy taser")
        end
        if has_util("Defuse Kit") then
            client.exec("buy defuser")
        end
        if has_util("HE Grenade") then
            client.exec("buy hegrenade")
        end
        if has_util("Smoke Grenade") then
            client.exec("buy smokegrenade")
        end
        if has_util("Molotov") then
            client.exec("buy molotov; buy incgrenade")
        end
        if has_util("Flashbang") then
            client.exec("buy flashbang")
        end
    end
end

function onItemPurchase(e)
    if not e then return end
    local lp = entity.get_local_player()
    if not lp then return end
    local buyer = client.userid_to_entindex(e.userid)
    if buyer == lp then
        if is_event_enabled("Purchase") then
            local item = tostring(e.weapon or "unknown")
            local segments = {
                {r = 0, g = 200, b = 100, text = "[NightSense] "},
                {r = 255, g = 255, b = 255, text = "Purchased "},
                {r = 255, g = 220, b = 100, text = item}
            }
            logEvent(segments)
        end
    end
end

function onRoundStart()
    if isBanned then return end
    pcall(saveAllProfiles)
    for i in pairs(EnemyRecords) do delSlot(i) end
    for k in pairs(aimbot_data) do aimbot_data[k] = nil end
    active = ui.get(menu.res_mode)
    clanActive = hasOption("Clantag")
    clantag_last = ""
    drawClantag(true)
    client.delay_call(0.15, handleAutoBuy)
end

function onPlayerDisconnect(e)
    if isBanned then return end
    local i = type(e) == "number" and e or nil
    if type(e) == "table" then i = e.index or e.entindex or (e.userid and client.userid_to_entindex(e.userid)) end
    if i then 
        pcall(saveAllProfiles)
        delSlot(i) 
    end
end

function setEventSafe(name, cb)
    if not client or type(client.set_event_callback) ~= "function" then return end

    if _G.nightsense_hooks_wrapped then
        pcall(client.set_event_callback, name, cb)
    else
        local wrapped_cb = function(ev)
            local status, err = xpcall(function() return cb(ev) end, tostring)

            if not status then
                pcall(client.color_log, 255, 100, 100, string.format("[NightSense Error in Event '%s']: %s", name, tostring(err)))
                if name ~= "paint" and name ~= "paint_ui" then
                    pcall(function()
                        if addScreenLog then
                            addScreenLog({
                                {r = 255, g = 100, b = 100, text = "[NightSense Error] "},
                                {r = 255, g = 255, b = 255, text = tostring(err):gsub("\n", " "):sub(1, 70)}
                            })
                        end
                    end)
                end
            end
        end

        pcall(client.set_event_callback, name, wrapped_cb)
    end
end

function onPreRender()
    if not active then return end
    local lp = entity_get_local_player()
    if not lp then return end
    for idx, p in pairs(EnemyRecords) do
        if idx ~= lp and entity_is_alive(idx) and not entity_is_dormant(idx) then
            local ent = getEntity(idx)
            if ent then
                local anim = safeReadPtr(ent, consts.FFI_ANIM_STATE_OFFSET, ffi_types.anim_state)
                if anim then
                    local resolved_yaw = p.resolved_yaw_visual or normalizeYaw((p.eyeYaw or p.prev_eye_yaw or 0) + (p.rs or 0) * (p.rd or 0))
                    anim.m_flGoalFeetYaw = resolved_yaw
                    anim.m_flCurrentFeetYaw = resolved_yaw
                end
            end
        end
    end
end

ui.set(menu.logs, true)
setEventSafe("paint", onPaint)
setEventSafe("pre_render", onPreRender)
setEventSafe("setup_command", onCreateMove)
setEventSafe("aim_fire", onAimFire)
setEventSafe("aim_hit", onAimHit)
setEventSafe("aim_miss", onAimMiss)
setEventSafe("player_hurt", onPlayerHurt)
setEventSafe("player_death", onPlayerDeath)
setEventSafe("round_start", onRoundStart)
setEventSafe("player_disconnect", onPlayerDisconnect)
setEventSafe("weapon_fire", onWeaponFire)
setEventSafe("item_purchase", onItemPurchase)
setEventSafe("bullet_impact", handle_bullet_impact)

pcall(client.set_event_callback, "shutdown", function()
    pcall(saveAllProfiles)
    set_aspect_ratio(0)
    if original_multipoint_scale and ref_mp_scale then
        pcall(ui.set, ref_mp_scale, original_multipoint_scale)
    end
    if plist and plist.set then
        local players = entity.get_players(true)
        if players then
            for i = 1, #players do
                pcall(plist.set, players[i], "Correction active", true)
            end
        end
    end
    if original_ui then
        ui.new_checkbox = original_ui.new_checkbox
        ui.new_slider = original_ui.new_slider
        ui.new_combobox = original_ui.new_combobox
        ui.new_listbox = original_ui.new_listbox
        ui.new_multiselect = original_ui.new_multiselect
        ui.new_label = original_ui.new_label
        ui.new_button = original_ui.new_button
        ui.new_hotkey = original_ui.new_hotkey
        ui.new_color_picker = original_ui.new_color_picker
        ui.new_textbox = original_ui.new_textbox
        ui.set_visible = original_ui.set_visible
    end
    if _G.nightsense_other_controls and original_ui and original_ui.set_visible then
        for i = 1, #_G.nightsense_other_controls do
            local ctrl = _G.nightsense_other_controls[i]
            local wanted = true
            if _G.nightsense_other_wanted_visibility and _G.nightsense_other_wanted_visibility[ctrl] ~= nil then
                wanted = _G.nightsense_other_wanted_visibility[ctrl]
            end
            pcall(original_ui.set_visible, ctrl, wanted)
        end
    end
end)

local _netUpdateBusy = false
setEventSafe("net_update_start", function()
    if _netUpdateBusy then return end
    _netUpdateBusy = true

    local net = getNetChannelInfo()
    if net and not net.valid then
        for id, ad in pairs(aimbot_data) do
            if not ad.dropped_packets then ad.dropped_packets = {} end
            table.insert(ad.dropped_packets, net.seq)
        end
    end

    if not active then
        _netUpdateBusy = false
        return
    end

    local lp = entity_get_local_player()
    local enemies = entity_get_players(true)
    local count = 0
    for i = 1, #enemies do
        local enemy = enemies[i]
        if enemy ~= lp and entity_is_alive(enemy) and not entity_is_dormant(enemy) then
            count = count + 1
            local p = getSlot(enemy)
            if count <= 5 then
                updatePlayer(p)
            else
                decaySlot(p)
            end
        end
    end
    _netUpdateBusy = false
end)

clanActive = hasOption("Clantag")
drawClantag(true)