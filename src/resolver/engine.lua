function readAnimStateFields(p, anim)
    p.eyeYaw = anim.m_flEyeYaw
    p.eyePitch = anim.m_flEyePitch
    p.goalFeetYaw = anim.m_flGoalFeetYaw
    p.currentFeetYaw = anim.m_flCurrentFeetYaw
    p.torsoYaw = anim.m_flTorsoYaw
    p.duck = anim.m_flDuckAmount
    p.landingDuck = anim.m_flLandingDuck
    p.gd = anim.m_bOnGround
    p.speed = anim.m_flSpeed2D
    p.vel.x = anim.m_vecVelocity.x
    p.vel.y = anim.m_vecVelocity.y
    p.vel.z = anim.m_vecVelocity.z
    p.ox = anim.m_vecOrigin.x
    p.oy = anim.m_vecOrigin.y
    p.oz = anim.m_vecOrigin.z
    p.leanAmount = anim.m_flLeanAmount or 0
    p.feetYawRate = anim.m_flFeetYawRate or 0
    p.in_hit_ground_anim = anim.m_bInHitGroundAnimation
    p.time_started_moving = anim.m_flTimeSinceStartedMoving or 0
    p.time_stopped_moving = anim.m_flTimeSinceStoppedMoving or 0
    p.feet_side_speed = anim.m_flFeetSpeedForwardsOrSideWays or 0
    p.min_body_yaw = anim.m_flMinBodyYaw or -58.0
    p.max_body_yaw = anim.m_flMaxBodyYaw or 58.0
    p.simTime = entity.get_prop(p.id, "m_flSimulationTime") or anim.m_flLastUpdateTime
    p.desync_deg = math_floor(math_abs(yawDelta(anim.m_flEyeYaw, anim.m_flGoalFeetYaw)) + 0.5)
end

function scanOffsets(ent)
    if NS_CONFIG.FFI.state_offset_found and NS_CONFIG.FFI.layers_offset_found then return end
    local ent_addr = safeAddr(ent)
    if not ent_addr then return end

    if not NS_CONFIG.FFI.state_offset_found then
        for i = 1, #NS_CONFIG.FFI.state_offsets do
            local offset = NS_CONFIG.FFI.state_offsets[i]
            local ptr = safeReadPtr(ent, offset, ffi_types.anim_state)
            if ptr then
                local ok, ent_back = pcall(function() return ptr.m_pEntity end)
                if ok and ent_back then
                    local back_addr = safeAddr(ent_back)
                    if back_addr and math_abs(back_addr - ent_addr) < 32 then
                        consts.FFI_ANIM_STATE_OFFSET = offset
                        NS_CONFIG.FFI.state_offset_found = true
                        break
                    end
                end
            end
        end
    end

    if not NS_CONFIG.FFI.layers_offset_found then
        for i = 1, #NS_CONFIG.FFI.layers_offsets do
            local offset = NS_CONFIG.FFI.layers_offsets[i]
            local ptr = safeReadPtr(ent, offset, ffi_types.anim_layer)
            if ptr then
                local ok, owner = pcall(function() return ptr.m_pOwner end)
                if ok and owner then
                    local owner_addr = safeAddr(owner)
                    if owner_addr and math_abs(owner_addr - ent_addr) < 32 then
                        consts.FFI_ANIM_LAYERS_OFFSET = offset
                        NS_CONFIG.FFI.layers_offset_found = true
                        break
                    end
                end
            end
        end
    end
end

function readAnim(p, ent)
    if not ent or not ffi_types.anim_state then return false end
    scanOffsets(ent)
    local anim = safeReadPtr(ent, consts.FFI_ANIM_STATE_OFFSET, ffi_types.anim_state)
    if not anim then return false end
    
    readAnimStateFields(p, anim)

    if not p.eyeYaw or not p.eyePitch or not p.goalFeetYaw or not p.duck or p.gd == nil or not p.speed or not p.simTime then
        return false
    end
    if p.eyeYaw < -180 or p.eyeYaw > 180 or p.eyePitch < -90 or p.eyePitch > 90 then
        return false
    end
    return true
end

function NS_Prediction.getTargetState(p)
    local is_standing = (p.speed or 0) < 5
    local is_moving = not is_standing
    local is_peeking = false
    if p.swing_type and p.swing_type ~= "Holding" and p.swing_type ~= "Retreat" then
        is_peeking = true
    end
    if p.predicted_peek_visible then
        is_peeking = true
    end
    local is_choking = (p.choke or 0) > 0
    return is_standing, is_moving, is_peeking, is_choking
end

function updateBehaviorProfile(p)
    local dt = p.simTime - (p.oldSim or p.simTime)
    if dt <= 0 then return end
    local yawChange = yawDelta(p.eyeYaw, p.prev_eye_yaw or p.eyeYaw)
    local yawChangeAbs = math_abs(yawChange)

    local ti = tickInterval()
    local tickFactor = math_max(0.2, 0.015625 / ti)

    local currentTick = tickCount()
    local last_yaws = p.behavior.last_yaw_changes
    if not last_yaws then
        last_yaws = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}
        p.behavior.last_yaw_changes = last_yaws
    end
    table.remove(last_yaws, 1)
    table.insert(last_yaws, yawChange)

    local is_jitter = false
    if last_yaws[1] * last_yaws[2] < -250 and last_yaws[2] * last_yaws[3] < -250 then
        if math_abs(last_yaws[1]) > 20 and math_abs(last_yaws[2]) > 20 and math_abs(last_yaws[3]) > 20 then
            is_jitter = true
        end
    end

    local is_aa_flick = false
    if yawChangeAbs > 90 and (last_yaws[2] * yawChange < -1000) then
        is_aa_flick = true
    end

    if is_jitter or is_aa_flick then
        p.behavior.last_flick_tick = currentTick
        p.flick = true
        p.flick_side = yawChange > 0 and 1 or -1
        p.flick_conf = is_jitter and 0.95 or 0.85
    else
        local decayTicks = math_floor(8 * tickFactor + 0.5)
        if currentTick - (p.behavior.last_flick_tick or 0) > decayTicks then
            p.flick = false
            p.flick_side = 0
            p.flick_conf = 0
        end
    end
    p.prev_lby = entity.get_prop(p.id, "m_flLowerBodyYawTarget") or 0
end

local TraceCache_tag = {}
local TraceCache_frac = {}
local TraceCache_ent = {}

cachedTrace = function(from_x, from_y, from_z, to_x, to_y, to_z, skip_ent)
    local cur_tick = globals.tickcount()
    local se = (skip_ent or 0) % 64
    local fx = bit.band(math_floor(from_x * 0.125), 0x3F)
    local fy = bit.band(math_floor(from_y * 0.125), 0x3F)
    local fz = bit.band(math_floor(from_z * 0.125), 0x1F)
    local tx = bit.band(math_floor(to_x * 0.125), 0x3F)
    local ty = bit.band(math_floor(to_y * 0.125), 0x3F)
    local key = fx + bit.lshift(fy, 6) + bit.lshift(fz, 12) + bit.lshift(tx, 17) + bit.lshift(ty, 23)
    if se ~= 0 then key = key + se * 67108864 end
    
    if TraceCache_tag[key] == cur_tick then
        return TraceCache_frac[key], TraceCache_ent[key]
    end
    
    local frac, ent = trace(from_x, from_y, from_z, to_x, to_y, to_z, skip_ent)
    TraceCache_tag[key] = cur_tick
    TraceCache_frac[key] = frac
    TraceCache_ent[key] = ent
    return frac, ent
end

function calculatePredictionConfidence(p)
    local confidence = p._pred_confidence or 100

    local accel = math_abs(p.prev_acceleration or 0)
    local jerk = math_abs(p.prev_jerk or 0)
    local speed_penalty = clamp((accel / 500) * 10 + (jerk / 3000) * 5, 0, 15)

    local choke_jitter = math_abs((p.choke or 0) - (p._last_choked_ticks or p.choke or 0))
    local choke_penalty = clamp(choke_jitter * 5, 0, 10)

    local sim_delta = p._std or tickInterval()
    local expected = tickInterval()
    local sim_irregularity = math_abs(sim_delta - expected)
    local sim_penalty = clamp((sim_irregularity / expected) * 10, 0, 10)

    local miss_penalty = (p.prediction_misses or 0) * 5

    local target_conf = 100 - (speed_penalty + choke_penalty + sim_penalty + miss_penalty)
    if not p.gd then
        target_conf = target_conf - 10
    end
    if p.lc then
        target_conf = target_conf - 5
    end
    target_conf = clamp(target_conf, 40, 100)

    p._pred_confidence = (p._pred_confidence or 100) * 0.85 + target_conf * 0.15
    return p._pred_confidence
end

local ping_history = {}
function getNetworkJitter()
    local current_ping = client.latency() or 0
    table.insert(ping_history, current_ping)
    if #ping_history > 16 then
        table.remove(ping_history, 1)
    end
    if #ping_history < 2 then return 0 end
    local sum = 0
    for i = 1, #ping_history do
        sum = sum + ping_history[i]
    end
    local mean = sum / #ping_history
    local sum_sq = 0
    for i = 1, #ping_history do
        sum_sq = sum_sq + (ping_history[i] - mean)^2
    end
    local variance = sum_sq / #ping_history
    return math_sqrt(variance) * 1000
end

function getAdaptivePredictionTicks(p)
    local ping = client.latency() or 0
    local ti = tickInterval()
    local ping_ticks = math_floor((ping / ti) + 0.5)
    local choked_ticks = p.choke or 0

    local opponent_ping = 0
    local pr = entity.get_player_resource()
    if pr and pr > 0 then
        opponent_ping = (entity.get_prop(pr, "m_iPing", p.id) or 0) / 1000
    end
    local opponent_ticks = math_floor((opponent_ping / ti) + 0.5)

    local base_ticks = ping_ticks + opponent_ticks + choked_ticks + 1

    if not p.gd then
        base_ticks = math_max(2, math_floor(base_ticks * 0.75))
    elseif p.lc or p._exploit then
        base_ticks = math_max(2, math_floor(base_ticks * 0.65))
    end

    local ping_jitter = getNetworkJitter()
    local choke_jitter = math_abs(choked_ticks - (p._last_choked_ticks or choked_ticks))
    p._last_choked_ticks = choked_ticks

    local net_quality = 1.0
    if ping_jitter > 3 then
        net_quality = net_quality - math_min(0.25, (ping_jitter - 3) * 0.02)
    end
    if choke_jitter > 2 then
        net_quality = net_quality - math_min(0.25, choke_jitter * 0.05)
    end
    if ping > 0.080 then
        net_quality = net_quality - math_min(0.3, (ping - 0.080) * 2.0)
    end
    net_quality = clamp(net_quality, 0.3, 1.0)

    local confidence_score = calculatePredictionConfidence(p)
    local final_aggressiveness = net_quality * (0.5 + 0.5 * (confidence_score / 100))
    base_ticks = base_ticks * final_aggressiveness

    p._smoothed_ticks = p._smoothed_ticks or base_ticks
    p._smoothed_ticks = p._smoothed_ticks + (base_ticks - p._smoothed_ticks) * 0.2

    local min_ticks = math_max(1, math_floor(ping_ticks * 0.3))
    local final_ticks = clamp(math_floor(p._smoothed_ticks + 0.5), min_ticks, 16)

    local final_confidence = clamp(confidence_score / 100, 0.0, 1.0)

    return final_ticks, final_confidence
end



function calculateMaxDesyncLimit(p)
    local speed = p.speed or 0
    local duck = p.duck or 0
    local on_ground = p.gd

    if not on_ground then
        return 58.0
    end

    local speed_ratio = clamp(speed / 260.0, 0, 1)
    local limit = 58.0

    if speed > 0.1 then
        limit = 58.0 - (58.0 * speed_ratio * 0.8)
    end

    if duck > 0 then
        local duck_limit = 45.0
        limit = limit * (1.0 - duck) + duck_limit * duck
    end

    if p.max_body_yaw and math_abs(p.max_body_yaw) > 1.0 then
        local eng_max = math_abs(p.max_body_yaw)
        if eng_max >= 10.0 and eng_max <= 60.0 then
            limit = math_min(limit, eng_max)
        end
    end

    if p.min_body_yaw and math_abs(p.min_body_yaw) > 1.0 then
        local eng_min = math_abs(p.min_body_yaw)
        if eng_min >= 10.0 and eng_min <= 60.0 then
            limit = math_min(limit, eng_min)
        end
    end

    if p.eyeYaw and p.goalFeetYaw then
        local feet_delta = math_abs(yawDelta(p.eyeYaw, p.goalFeetYaw))
        if feet_delta > 10 and feet_delta < limit then
            limit = feet_delta
        end
    end

    return clamp(limit, 10.0, 58.0)
end
function NS_Prediction.getAdaptiveServerTimeCompensation(p)
    local ti = tickInterval()
    local ping = client.latency() or 0
    local opp_ping = 0
    local pr = entity.get_player_resource()
    if pr and pr > 0 then
        opp_ping = (entity.get_prop(pr, "m_iPing", p.id) or 0) / 1000
    end
    
    local choke = p.choke or 0
    local interp = 0.03125
    local ping_variance = getNetworkJitter() / 1000
    
    local compensation_time = ping + opp_ping + interp + (choke * ti) + ping_variance
    local compensation_ticks = math_floor((compensation_time / ti) + 0.5)
    
    return clamp(compensation_ticks, 1, 16)
end



function predictAnimData(p, ent, prediction_ticks)
    if not ffi_types.anim_layer then return 0, 0, 0, 0 end
    local layers = p.cached_layers
    if not layers then return 0, 0, 0, 0 end

    local l3 = layers[3]
    local l6 = layers[6]
    if not l3 or not l6 then return 0, 0, 0, 0 end

    local opponent_ping = 0
    local pr = entity.get_player_resource()
    if pr and pr > 0 then
        opponent_ping = (entity.get_prop(pr, "m_iPing", p.id) or 0) / 1000
    end
    local adjusted_ticks = clamp(prediction_ticks, 1, 24)

    local w3, c3, r3 = l3.m_flWeight, l3.m_flCycle, l3.m_flPlaybackRate
    local w6, c6, r6 = l6.m_flWeight, l6.m_flCycle, l6.m_flPlaybackRate

    local ti = tickInterval()
    local pred_c3 = (c3 + r3 * ti * adjusted_ticks) % 1.0
    local pred_c6 = (c6 + r6 * ti * adjusted_ticks) % 1.0

    local w3_rate = l3.m_flWeightDeltaRate or 0
    local speed = p.speed or 0
    local accel = p.prev_acceleration or 0
    if p._exploit then
        accel = 0
    end

    local pred_w3 = clamp(w3 + w3_rate * ti * adjusted_ticks + 0.5 * accel * ti * ti * adjusted_ticks * adjusted_ticks, 0, 1)

    local pred_w6 = w6
    if accel > 0 and not p._exploit then
        local dt = p.simTime - (p.oldSim or p.simTime)
        if dt > 0 then
            local speed_change = (speed - (p.prev_speed or speed)) / dt
            local next_speed = clamp(speed + speed_change * ti * prediction_ticks, 0, 260)
            pred_w6 = clamp(next_speed / 260.0, 0, 1)
        end
    end

    return pred_w3, pred_c3, pred_w6, pred_c6
end



function resolveSideFromAnim(p, ent)
    if p.cached_resolve_side ~= nil then
        return p.cached_resolve_side, p.cached_resolve_conf
    end
    local feet_delta = yawDelta(p.eyeYaw, p.goalFeetYaw)
    local abs_feet = math_abs(feet_delta)
    if p.gd and abs_feet > 15 then
        local side = feet_delta > 0 and -1 or 1
        local confidence = clamp(0.5 + (abs_feet / 60) * 0.49, 0.5, 0.99)
        p.cached_resolve_side = side
        p.cached_resolve_conf = confidence
        return side, confidence
    end

    local pred_ticks = getAdaptivePredictionTicks(p)
    local pred_w3, pred_c3, pred_w6, pred_c6 = predictAnimData(p, ent, pred_ticks)
    if pred_w3 == 0 and pred_c3 == 0 then
        if not ffi_types.anim_layer then 
            p.cached_resolve_side = 0
            p.cached_resolve_conf = 0.5
            return 0, 0.5 
        end
        local layers = p.cached_layers
        if not layers then 
            p.cached_resolve_side = 0
            p.cached_resolve_conf = 0.5
            return 0, 0.5 
        end
        local l3 = layers[3]
        local l6 = layers[6]
        if not l3 or not l6 then 
            p.cached_resolve_side = 0
            p.cached_resolve_conf = 0.5
            return 0, 0.5 
        end
        pred_w3, pred_c3 = l3.m_flWeight, l3.m_flCycle
        pred_w6, pred_c6 = l6.m_flWeight, l6.m_flCycle
    end

    local diff = pred_w3 - pred_w6
    local abs_diff = math_abs(diff)

    local side = 0
    local confidence = 0.50

    if abs_diff > 0.01 then
        side = diff > 0 and -1 or 1
        confidence = clamp(0.5 + abs_diff * 8, 0.5, 0.99)
    else
        local cycle_diff = pred_c3 - pred_c6
        local abs_cycle = math_abs(cycle_diff)
        if abs_cycle > 0.02 then
            side = cycle_diff > 0 and 1 or -1
            confidence = clamp(0.5 + abs_cycle * 3, 0.5, 0.90)
        end
    end

    if side ~= 0 and p.leanAmount and math_abs(p.leanAmount) > 0.15 then
        local lean_side = p.leanAmount > 0 and -1 or 1
        if lean_side == side then
            confidence = clamp(confidence + 0.15, 0.5, 0.99)
        else
            confidence = clamp(confidence - 0.15, 0.5, 0.99)
            if confidence <= 0.55 then
                side = lean_side
                confidence = 0.65
            end
        end
    end

    p.cached_resolve_side = side
    p.cached_resolve_conf = confidence
    return side, confidence
end



function checkTickbase(p)
    local sim = p.simTime
    if sim <= 0 then return end
    local prev_ox, prev_oy, prev_oz = p._prev_ox or p.ox, p._prev_oy or p.oy, p._prev_oz or (p.oz or 0)
    local had_prev = (p._stm or 0) > 0
    p._std = had_prev and sim - p._stm or 0
    p._stm = sim
    local jd = had_prev and dist2D(prev_ox, prev_oy, p.ox, p.oy) or 0
    p._origin_delta = jd
    p.choke = p._std > 0 and clamp(math_floor(p._std / tickInterval() + 0.5) - 1, 0, 16) or 0
    p._prev_ox, p._prev_oy, p._prev_oz = p.ox, p.oy, p.oz or 0
end

function checkExploit(p, idx)
    local tb = entity.get_prop(idx, "m_nTickBase")
    local tb_exploit = false
    if tb then
        local delta = tb - (p._last_tb or tb)
        p._last_tb = tb
        if math_abs(delta) > 12 then tb_exploit = true end
    end
    local sim_anomaly = false
    local std = p._std or 0
    local ti = tickInterval()
    if std > 0 then
        local ticks = math_floor(std / ti + 0.5)
        if ticks > 16 or ticks == 0 then sim_anomaly = true end
    end
    if tb_exploit or sim_anomaly or (p.choke or 0) > 12 then
        p._exploit = true
        p._exploit_conf = clamp((p._exploit_conf or 0) + 0.35, 0, 1)
    else
        p._exploit_conf = clamp((p._exploit_conf or 0) - 0.06, 0, 1)
        if p._exploit_conf <= 0.15 then p._exploit = false end
    end
end

function checkLc(p)
    local dist = p._origin_delta or 0
    if dist < 32 or (p.speed or 0) < 15 then
        p.lc = false
        p.lc_break_conf = 0
        return
    end
    local ti = tickInterval()
    local expected = math_max((p.speed or 0) * ti * (p.choke + 1), 1)
    local score = 0
    if dist >= expected * 1.5 then score = score + 0.55
    elseif dist >= expected then score = score + 0.42 end
    if score >= 0.50 then
        p.lc = true
        p.lc_break_conf = score
        p.lc_break_side = p._last_side ~= 0 and -p._last_side or -1
        p.lc_break_delta = clamp(p.speed * 0.25, 15, p.desync_limit)
    else
        p.lc = false
        p.lc_break_conf = 0
    end
end

function getLethalThreshold()
    local lp = entity.get_local_player()
    if not lp then return 30 end
    local wpn = entity.get_player_weapon(lp)
    if not wpn then return 30 end
    local classname = entity.get_classname(wpn)
    if not classname then return 30 end
    classname = classname:lower()

    if classname:find("awp") then
        return 92
    elseif classname:find("scout") or classname:find("ssg08") then
        return 62
    elseif classname:find("deagle") then
        return 45
    elseif classname:find("revolver") then
        return 65
    elseif classname:find("scar") or classname:find("g3sg1") or classname:find("scar20") then
        return 40
    elseif classname:find("ak47") or classname:find("m4") or classname:find("sg556") or classname:find("aug") then
        return 30
    end
    return 20
end

function applyRes(p, side, conf, delta, roll_val)
    delta = clamp(delta, 15, p.desync_limit)

    p.rs, p.rc, p.rd, p.rr = side, conf * 100, delta, roll_val
    p._last_resolved_side = side
    p._last_resolved_delta = delta

    local ent = getEntity(p.id)
    if ent then
        local anim = safeReadPtr(ent, consts.FFI_ANIM_STATE_OFFSET, ffi_types.anim_state)
        if anim then
            local resolved_yaw = normalizeYaw(p.eyeYaw + side * delta)
            anim.m_flGoalFeetYaw = resolved_yaw
            anim.m_flCurrentFeetYaw = resolved_yaw
            p.resolved_yaw_visual = resolved_yaw
        end
    end

    if plist and plist.set then
        plist.set(p.id, "Force body yaw", true)
        plist.set(p.id, "Force body yaw value", side * delta)
    end

    local baim_active = false
    local antidef_active = ui.get(menu.antidef) and ui.get(menu.antidef_hk)
    local peek_active = ui.get(menu.peek) and ui.get(menu.peek_hk)

    if peek_active then
        baim_active = false
    elseif antidef_active and (p._exploit or p.flick) then
        baim_active = true
    else
        local cb_val = ui.get(menu.lethal)
        local hk_val = ui.get(menu.lethal_hk)
        if cb_val and hk_val then
            local hp_val = entity.get_prop(p.id, "m_iHealth") or p.hp or 100
            local threshold = getLethalThreshold()

            if not p.gd then
                threshold = threshold + 15
            end

            local _, _, is_peeking, _ = NS_Prediction.getTargetState(p)
            if is_peeking then
                threshold = threshold + 10
            end

            if hp_val <= threshold then
                baim_active = true
            end
        end
    end


    local force_safe = false
    local confidence = p._pred_confidence or 100
    local score = p.shot_score or 50
    local hp_val = entity.get_prop(p.id, "m_iHealth") or p.hp or 100
    
    if confidence < 20 or score < 15 then
        force_safe = true
    end

    if p.swing_type == "Wide Swing" or p.swing_type == "Exploit Swing" then
        if score < 60 then
            baim_active = true
        end
    end

    p._baim_wanted = baim_active
    p._safe_wanted = force_safe
end

function popPendingShot(p, shot_id)
    if not p or not p.pending_shots or #p.pending_shots == 0 then return nil end
    if shot_id then
        for idx, shot in ipairs(p.pending_shots) do
            if shot.id == shot_id then
                return table.remove(p.pending_shots, idx)
            end
        end
    end
    return table.remove(p.pending_shots, 1)
end

local NS_EnemyProfiles = {}

function saveAllProfiles()
    for key, profile in pairs(NS_EnemyProfiles) do
        if profile.dirty then
            pcall(database.write, "ns_prof_" .. key, profile)
            profile.dirty = nil
        end
    end
end

function processShotFeedback(p, outcome_hit, damage, shot)
    if not shot then return end
    p._shot_pending = false

    p.evalStats.total_shots = p.evalStats.total_shots + 1
    if outcome_hit then
        p.evalStats.hits = p.evalStats.hits + 1
        p.evalStats.correct_sides = p.evalStats.correct_sides + 1
    else
        p.evalStats.misses = p.evalStats.misses + 1
        p.evalStats.resolver_misses = p.evalStats.resolver_misses + 1
    end

    local steamid = entity.get_steam64 and entity.get_steam64(p.id)
    local name = entity.get_player_name(p.id) or "enemy"
    local profile_key = steamid and tostring(steamid) or name
    p.profile_key = profile_key

    if not NS_EnemyProfiles[profile_key] then
        local loaded = database.read("ns_prof_" .. profile_key)
        if loaded then
            NS_EnemyProfiles[profile_key] = loaded
        else
            NS_EnemyProfiles[profile_key] = {
                total_resolver_shots = 0,
                successful_hits = 0,
                bias_side = 0,
                side_counts = { [-1] = 0, [0] = 0, [1] = 0 },
                side_success_rates = { [-1] = 0.5, [0] = 0.5, [1] = 0.5 },
                preferred_delta = 58,
                last_seen_state = "unknown"
            }
        end
    end
    local profile = NS_EnemyProfiles[profile_key]

    profile.total_resolver_shots = profile.total_resolver_shots + 1
    profile.last_seen_state = shot.state or "unknown"

    if outcome_hit then
        p.desync_limit = clamp(p.desync_limit * 0.9 + shot.delta * 0.1, 15, 60)
        p.hitCount = p.hitCount + 1
        p.misses = 0
        p.prediction_misses = 0
        p.first_missed_side = nil
        p._last_side = shot.side
        p._last_roll = shot.roll
        p.success_side = shot.side
        p.success_delta = shot.delta
        p.success_roll = shot.roll

        profile.successful_hits = profile.successful_hits + 1
        if shot.side then
            profile.side_counts[shot.side] = (profile.side_counts[shot.side] or 0) + 1
            profile.side_success_rates[shot.side] = (profile.side_success_rates[shot.side] or 0.5) * 0.8 + 0.2
        end
        profile.preferred_delta = profile.preferred_delta * 0.9 + shot.delta * 0.1

        if shot.source and p.baselineWeights[shot.source] then
            p.baselineWeights[shot.source] = clamp(p.baselineWeights[shot.source] + 0.15, 0.5, 2.0)
        end
    else
        p.desync_limit = clamp(p.desync_limit + (shot.delta > 35 and -4 or 4), 15, 60)
        p.misses = p.misses + 1
        if p.misses == 1 then
            p.first_missed_side = shot.side
        end
        p.hitCount = 0
        p.failed_combination = {side = shot.side, delta = shot.delta, roll = shot.roll}

        if shot.side then
            profile.side_success_rates[shot.side] = (profile.side_success_rates[shot.side] or 0.5) * 0.8
        end

        if shot.source and p.baselineWeights[shot.source] then
            p.baselineWeights[shot.source] = clamp(p.baselineWeights[shot.source] - 0.20, 0.2, 2.0)
        end
    end

    local left_rate = profile.side_success_rates[-1] or 0.5
    local right_rate = profile.side_success_rates[1] or 0.5
    if math_abs(left_rate - right_rate) > 0.15 then
        profile.bias_side = left_rate > right_rate and -1 or 1
    else
        profile.bias_side = 0
    end

    profile.dirty = true

    if NS_Prediction.AdaptiveEngine and NS_Prediction.AdaptiveEngine.processFeedback then
        NS_Prediction.AdaptiveEngine.processFeedback(p, outcome_hit, shot)
    end
end

NS_Prediction.AdaptiveEngine = {}

function NS_Prediction.AdaptiveEngine.getClosestMicroAngle(target_angle)
    local angles = {-58, -35, -15, 0, 15, 35, 58}
    local best_angle = 0
    local min_diff = 999
    for i = 1, #angles do
        local diff = math_abs(target_angle - angles[i])
        if diff < min_diff then
            min_diff = diff
            best_angle = angles[i]
        end
    end
    return best_angle
end

function NS_Prediction.AdaptiveEngine.sortSequence(p)
    if not p or not p.adaptive_brute then return end
    local ab = p.adaptive_brute
    local cur_tick = globals.tickcount()
    local seq = ab.sorted_sequence

    for i = 1, #seq - 1 do
        for j = i + 1, #seq do
            local a, b = seq[i], seq[j]
            local is_bl_a = (ab.blacklisted_until[a] or 0) > cur_tick
            local is_bl_b = (ab.blacklisted_until[b] or 0) > cur_tick

            local conf_a = is_bl_a and 0.01 or (ab.confidence[a] or 0.5)
            local conf_b = is_bl_b and 0.01 or (ab.confidence[b] or 0.5)

            local swap = false
            if conf_b > conf_a then
                swap = true
            elseif conf_a == conf_b then
                local hits_a = ab.hits[a] or 0
                local hits_b = ab.hits[b] or 0
                if hits_b > hits_a then
                    swap = true
                end
            end

            if swap then
                seq[i], seq[j] = seq[j], seq[i]
            end
        end
    end
end

function NS_Prediction.AdaptiveEngine.processFeedback(p, outcome_hit, shot)
    if not p or not p.adaptive_brute or not shot then return end
    local ab = p.adaptive_brute
    local cur_tick = globals.tickcount()

    local shot_angle = (shot.side or 0) * (shot.delta or 58)
    local micro_angle = NS_Prediction.AdaptiveEngine.getClosestMicroAngle(shot_angle)

    if outcome_hit then
        ab.confidence[micro_angle] = math_min(1.0, (ab.confidence[micro_angle] or 0.5) + 0.25)
        ab.hits[micro_angle] = (ab.hits[micro_angle] or 0) + 1
        ab.misses[micro_angle] = 0
        ab.blacklisted_until[micro_angle] = 0
        ab.cooldown_until = 0
    else
        ab.confidence[micro_angle] = math_max(0.05, (ab.confidence[micro_angle] or 0.5) - 0.20)
        ab.misses[micro_angle] = (ab.misses[micro_angle] or 0) + 1

        if ab.misses[micro_angle] >= 2 then
            ab.blacklisted_until[micro_angle] = cur_tick + 64
        end
        ab.cooldown_until = cur_tick + math_min(4, 2 + (p.misses or 0))
    end

    NS_Prediction.AdaptiveEngine.sortSequence(p)
end

function NS_Prediction.AdaptiveEngine.decayConfidence(p)
    if not p or not p.adaptive_brute then return end
    local ab = p.adaptive_brute
    for i = 1, #ab.angles do
        local ang = ab.angles[i]
        local conf = ab.confidence[ang] or 0.5
        ab.confidence[ang] = conf * 0.999 + 0.5 * 0.001
    end
end

NS_Prediction.Memory = {}
function NS_Prediction.Memory.update(p, ent)
    local anim = p.resolver_memory.animation
    local cur_obs = NS_Prediction.getHistoryOffset(p, 1)
    local prev_obs = NS_Prediction.getHistoryOffset(p, 2)
    if cur_obs then
        anim.layer3_avg_weight = anim.layer3_avg_weight * 0.8 + cur_obs.layer_weight_3 * 0.2
        anim.layer6_avg_weight = anim.layer6_avg_weight * 0.8 + cur_obs.layer_weight_6 * 0.2
        anim.last_feet_yaw_delta = yawDelta(cur_obs.eye_yaw, cur_obs.goal_feet_yaw)
        
        if prev_obs and p.anim_trends then
            p.anim_trends.layer3_weight_delta = cur_obs.layer_weight_3 - prev_obs.layer_weight_3
            p.anim_trends.layer6_weight_delta = cur_obs.layer_weight_6 - prev_obs.layer_weight_6
            p.anim_trends.layer11_cycle_delta = cur_obs.layer_cycle_11 - prev_obs.layer_cycle_11
        end
    end

    local mv = p.resolver_memory.movement
    local speed = p.speed or 0
    mv.avg_speed = mv.avg_speed * 0.95 + speed * 0.05
    if prev_obs and math_abs(speed - prev_obs.speed) > 20 then
        mv.velocity_changes = mv.velocity_changes + 1
    end

    local pk = p.resolver_memory.peek
    if p.swing_type and p.swing_type ~= "Holding" then
        if globals.tickcount() - pk.last_peek_tick > 64 then
            pk.peek_count = pk.peek_count + 1
            pk.last_peek_tick = globals.tickcount()
            pk.preferred_peek_side = p.peek_side
        end
    end

    local exp = p.resolver_memory.exploit
    local choke = p.choke or 0
    if choke > 12 then
        exp.last_shift_tick = globals.tickcount()
        exp.last_shift_size = choke
        exp.burst_patterns_count = exp.burst_patterns_count + 1
    end
end

NS_Prediction.Classifiers = {}
function NS_Prediction.Classifiers.classifyFakeWalk(p)
    local fwc = p.fake_walk_classifier
    if not fwc then return end

    local enabled = menu.fakewalk_res and menu.fakewalk_res_hk and ui.get(menu.fakewalk_res) and ui.get(menu.fakewalk_res_hk)
    if not enabled then
        fwc.is_fake_walking = false
        fwc.confidence = 0
        fwc.slow_motion_ratio = 0
        return
    end

    local speed = p.speed or 0
    local choke = p.choke or 0
    local cur_obs = NS_Prediction.getHistoryOffset(p, 1)
    if not cur_obs then
        fwc.is_fake_walking = false
        fwc.confidence = 0
        return
    end

    local w6 = cur_obs.layer_weight_6 or 0
    local r6 = cur_obs.layer_rate_6 or 0
    local w12 = cur_obs.layer_weight_12 or 0

    local is_fw = false
    local conf = 0.0

    if p.gd and speed > 1.0 and speed < 120.0 then
        local signals = 0
        if choke >= 2 then signals = signals + 1 end
        if w6 > 0.1 and r6 > 0.2 then signals = signals + 1 end
        if w12 > 0.15 then signals = signals + 1 end
        if p.anim_trends and math_abs(p.anim_trends.layer6_weight_delta) > 0.05 then signals = signals + 1 end

        if signals >= 2 then
            is_fw = true
            conf = clamp(0.50 + signals * 0.12, 0.50, 0.95)
        end
    end

    fwc.is_fake_walking = is_fw
    fwc.confidence = conf
    fwc.slow_motion_ratio = clamp(speed / 135.0, 0, 1)
end

function NS_Prediction.Classifiers.classifyPitch(p)
    local pc = p.pitch_classifier
    if not pc then return end

    local enabled = menu.fakepitch and menu.fakepitch_hk and ui.get(menu.fakepitch) and ui.get(menu.fakepitch_hk)
    if not enabled then
        pc.state = "Normal"
        pc.pitch_anomaly = false
        pc.confidence = 0.50
        return
    end

    local pitch = p.eyePitch or 0
    local cur_obs = NS_Prediction.getHistoryOffset(p, 1)
    local prev_obs = NS_Prediction.getHistoryOffset(p, 2)

    local state = "Normal"
    local anomaly = false
    local conf = 0.50

    if pitch < -88.0 then
        state = "Fake Up"
        anomaly = true
        conf = 0.90
    elseif pitch > 88.0 then
        state = "Fake Down"
        anomaly = true
        conf = 0.90
    elseif math_abs(pitch) < 1.0 then
        state = "Zero Pitch"
        anomaly = true
        conf = 0.70
    elseif cur_obs and prev_obs and math_abs(cur_obs.eye_pitch - prev_obs.eye_pitch) > 70 then
        state = "Jitter Pitch"
        anomaly = true
        conf = 0.85
    end

    pc.state = state
    pc.pitch_anomaly = anomaly
    pc.confidence = conf
end

function NS_Prediction.Classifiers.classifyFlick(p)
    local cur = NS_Prediction.getHistoryOffset(p, 1)
    local prev = NS_Prediction.getHistoryOffset(p, 2)
    if not cur or not prev then return end

    local yaw_delta = math_abs(yawDelta(cur.eye_yaw, prev.eye_yaw))
    local f_yaw_delta = math_abs(yawDelta(cur.goal_feet_yaw, prev.goal_feet_yaw))

    local flick_type = "None"
    local conf = 0.5

    if yaw_delta > 35 then
        if f_yaw_delta > 25 then
            flick_type = "Real Flick"
            conf = 0.85
        else
            flick_type = "Fake Flick"
            conf = 0.90
        end

        local tick_diff = globals.tickcount() - (p.behavior.last_flick_tick or 0)
        if tick_diff >= 60 and tick_diff <= 75 then
            flick_type = "LBY Flick"
            conf = 0.95
        end

        local prev2 = NS_Prediction.getHistoryOffset(p, 3)
        if prev2 then
            local prev_yaw_delta = yawDelta(prev.eye_yaw, prev2.eye_yaw)
            local cur_yaw_delta = yawDelta(cur.eye_yaw, prev.eye_yaw)
            if math_abs(prev_yaw_delta) > 30 and (prev_yaw_delta * cur_yaw_delta < 0) then
                flick_type = "Jitter Flick"
                conf = 0.92
            end
        end

        if p.choke > 12 then
            flick_type = "Exploit Flick"
            conf = 0.94
        end

        p.behavior.last_flick_tick = globals.tickcount()
    end

    p.fake_flick_classifier.classification = flick_type
    p.fake_flick_classifier.confidence = conf
end

NS_Prediction.ExploitDetector = {}
function NS_Prediction.ExploitDetector.detect(p, ent)
    local cur = NS_Prediction.getHistoryOffset(p, 1)
    local prev = NS_Prediction.getHistoryOffset(p, 2)
    if not cur or not prev then return end

    local det = p.advanced_exploit_detector

    local sim_delta = cur.sim_time - prev.sim_time
    local expected = tickInterval()
    if sim_delta < 0 or sim_delta > expected * 2 then
        det.teleport_jump = true
    else
        det.teleport_jump = false
    end

    if cur.choke > 14 or (sim_delta < -expected) then
        det.defensive_aa = true
        det.choke_burst = true
    else
        det.defensive_aa = false
        det.choke_burst = false
    end

    local dx = cur.pos.x - prev.pos.x
    local dy = cur.pos.y - prev.pos.y
    local displacement = math_sqrt(dx*dx + dy*dy)
    local calculated_speed = displacement / math_max(0.001, sim_delta)
    if cur.speed > 100 and calculated_speed < 10 then
        det.fake_velocity = true
    else
        det.fake_velocity = false
    end

    if cur.speed < 5 and cur.layer_weight_3 > 0.3 and cur.layer_rate_3 > 0.5 then
        det.fake_stop = true
    else
        det.fake_stop = false
    end
end

function NS_Prediction.ExploitDetector.predictShotTiming(p)
    local cur = NS_Prediction.getHistoryOffset(p, 1)
    if not cur then return end
    
    local next_fire = 0
    local weapon_ent = entity.get_player_weapon(p.id)
    if weapon_ent and weapon_ent > 0 then
        next_fire = entity.get_prop(weapon_ent, "m_flNextPrimaryAttack") or 0
    end
    
    p.optimal_shot_tick = globals.tickcount()
    if p.choke > 12 or p._exploit then
        p.delay_shot_predictor.dt_ready_tick = globals.tickcount() + (16 - p.choke)
    else
        p.delay_shot_predictor.dt_ready_tick = globals.tickcount()
    end
end

NS_Prediction.Responsiveness = {}

function NS_Prediction.Responsiveness.evaluateLock(p)
    local det = p.advanced_exploit_detector
    local exploit_active = det and (det.defensive_aa or det.teleport_jump) or p._exploit
    local is_flicking = p.flick and p.flick_side ~= 0
    
    if exploit_active or is_flicking then
        p.resolver_lock.active = false
        p.resolver_lock.hold_ticks = 0
        return false
    end

    if p.resolver_lock.active then
        return true
    end
    return false
end

function NS_Prediction.Responsiveness.applyLock(p, side, delta, conf)
    local rl = p.resolver_lock
    if not rl.hold_ticks then rl.hold_ticks = 0 end
    if rl.active == nil then rl.active = false end
    
    local conf_thresh = 0.82
    local hold_min = 2
    
    if conf >= conf_thresh and side == rl.locked_side and side ~= 0 then
        rl.hold_ticks = rl.hold_ticks + 1
        if rl.hold_ticks >= hold_min then
            rl.active = true
            rl.locked_delta = delta
            rl.locked_conf = conf
        end
    elseif rl.active then
        local stab = p.stability_score or 0.5
        local break_threshold = 0.45 + stab * 0.25
        if conf < break_threshold or side ~= rl.locked_side then
            rl.hold_ticks = math_max(0, rl.hold_ticks - 2)
            if rl.hold_ticks <= 0 then
                rl.active = false
                rl.hold_ticks = 0
            end
        end
    else
        rl.locked_side = side
        rl.hold_ticks = 0
    end
end

function NS_Prediction.Responsiveness.updateStability(p)
    local cur = NS_Prediction.getHistoryOffset(p, 1)
    local prev = NS_Prediction.getHistoryOffset(p, 2)
    if not cur or not prev then
        p.stability_score = 1.0
        p.consecutive_stable_ticks = 0
        return
    end

    local side_stable = (p.rs == p._last_resolved_side)
    local delta_stable = math_abs((p.rd or 58) - (p._last_resolved_delta or 58)) < 8
    local anim_stable = math_abs(cur.layer_weight_6 - prev.layer_weight_6) < 0.1

    local weight = 0.4 * (side_stable and 1 or 0) + 0.3 * (delta_stable and 1 or 0) + 0.3 * (anim_stable and 1 or 0)
    p.stability_score = p.stability_score * 0.8 + weight * 0.2

    if side_stable and delta_stable then
        p.consecutive_stable_ticks = p.consecutive_stable_ticks + 1
    else
        p.consecutive_stable_ticks = 0
    end
end

function NS_Prediction.Responsiveness.checkEarlyFire(p)
    local flick = p.fake_flick_classifier.classification
    local is_flicking = (flick == "Real Flick" or flick == "Fake Flick" or flick == "LBY Flick" or flick == "Jitter Flick")
    local det = p.advanced_exploit_detector
    local exploit_active = det and (det.defensive_aa or det.teleport_jump) or p._exploit

    local anim_conf = p.resolver_memory.animation.layer6_avg_weight or 0.5
    local chosen_conf = (p.rc or 50) / 100
    
    if p.consecutive_stable_ticks >= 2 and anim_conf >= 0.65 and not is_flicking and (not exploit_active or chosen_conf >= 0.75) then
        p.early_fire_allowed = true
    else
        p.early_fire_allowed = false
    end
end

function NS_Prediction.Responsiveness.checkInstantFire(p)
    local det = p.advanced_exploit_detector
    local has_exploit = det and (det.defensive_aa or det.teleport_jump) or p._exploit
    local speed = p.speed or 0
    local conf = (p.rc or 50) / 100

    if speed < 5 and p.gd and (not has_exploit or conf >= 0.70) then
        p.instant_fire_state = true
    else
        p.instant_fire_state = false
    end
end

function NS_Prediction.Responsiveness.getAdaptiveThreshold(p)
    local det = p.advanced_exploit_detector
    local speed = p.speed or 0

    if det.defensive_aa then
        return 0.90
    elseif det.teleport_jump or p._exploit then
        return 0.85
    elseif speed >= 5 then
        return 0.75
    else
        return 0.65
    end
end

function NS_Prediction.Responsiveness.handlePreLock(p, ent)
    local lp = entity.get_local_player()
    if not lp then return end

    local visible = false
    local eye_x, eye_y, eye_z = client.eye_position()
    local tx, ty, tz = p.ox, p.oy, p.oz
    if eye_x and tx then
        local frac = cachedTrace(eye_x, eye_y, eye_z, tx, ty, tz + 64, lp)
        if frac > 0.97 then
            visible = true
        end
    end

    if not visible and p.peek_probability and p.peek_probability > 0.4 then
        local prior_lock = p.pre_lock
        if globals.tickcount() - prior_lock.cached_tick > 4 then
            local anim_side, anim_conf = resolveSideFromAnim(p, ent)
            prior_lock.side = anim_side ~= 0 and anim_side or (p.la_dir ~= 0 and p.la_dir or -1)
            prior_lock.delta = p.desync_limit
            prior_lock.conf = anim_conf > 0 and anim_conf or 0.65
            prior_lock.cached_tick = globals.tickcount()
        end
    end
end

function calculateLayerScores(p, ent, yaw)
    local ls, rs = 0, 0
    
    if p.la_dir == -1 then
        ls = ls + 30
    elseif p.la_dir == 1 then
        rs = rs + 30
    end
    
    local anim = safeReadPtr(ent, consts.FFI_ANIM_STATE_OFFSET, ffi_types.anim_state)
    if anim then
        local st_gfy = anim.m_flGoalFeetYaw or yaw
        local d = yawDelta(anim.m_flEyeYaw or yaw, st_gfy)
        p.ds = d
        if d > 14 then
            ls = ls + 25
        elseif d < -14 then
            rs = rs + 25
        end
        local torso_div = yawDelta(anim.m_flTorsoYaw or yaw, anim.m_flEyeYaw or yaw)
        if torso_div > 8 then
            ls = ls + 10
        elseif torso_div < -8 then
            rs = rs + 10
        end
        if (anim.m_flLeanAmount or 0) > 0.05 then
            rs = rs + 6
        elseif (anim.m_flLeanAmount or 0) < -0.05 then
            ls = ls + 6
        end
    end
    
    local layers = p.cached_layers
    if layers then
        local l3 = layers[3]
        local l6 = layers[6]
        local l11 = layers[11]
        
        if l3 then
            local w3 = l3.m_flWeight or 0
            if w3 > 0.45 then
                if l3.m_flCycle < 0.5 then
                    ls = ls + 12
                else
                    rs = rs + 12
                end
            end
        end
        
        if l6 and anim then
            local w6 = l6.m_flWeight or 0
            if w6 > 0.25 then
                local dir = yawDelta(anim.m_flTorsoYaw or yaw, yaw)
                if dir > 5 then
                    ls = ls + 8
                elseif dir < -5 then
                    rs = rs + 8
                end
            end
        end
        
        if l11 then
            local w11 = l11.m_flWeight or 0
            if w11 > 0.3 then
                if l11.m_flCycle > 0.5 then
                    rs = rs + 8
                else
                    ls = ls + 8
                end
            end
        end
    end
    
    return ls, rs
end

NS_Prediction.DecisionTree = {}
function NS_Prediction.DecisionTree.resolve(p, ent)
    if p.misses > 0 then
        p.resolver_lock.active = false
        p.resolver_lock.hold_ticks = 0
    end

    if NS_Prediction.Responsiveness.evaluateLock(p) then
        return p.resolver_lock.locked_side, p.resolver_lock.locked_delta, p.resolver_lock.locked_conf, "Resolver-Lock", p.rr or 0
    end

    local side = 0
    local max_limit = clamp(p.desync_limit, 10.0, calculateMaxDesyncLimit(p))
    local delta = max_limit
    local conf = 0.50
    local source = "unknown"
    local roll_val = 0

    local det = p.advanced_exploit_detector
    local lp = entity.get_local_player()
    
    local behind_obstacle = false
    if lp and entity.is_alive(lp) then
        local lx, ly, lz = lpState.ex, lpState.ey, lpState.ez
        local ex, ey, ez = p.ox, p.oy, p.oz + 40
        local center_fraction = cachedTrace(lx, ly, lz, ex, ey, ez, lp)
        if center_fraction < 0.99 then
            behind_obstacle = true
        end
    end
    
    local is_standing = p.speed < 15
    local is_moving = not is_standing
    local is_peeking = p.swing_type and p.swing_type ~= "Holding" and p.swing_type ~= "Retreat"
    if (is_peeking or behind_obstacle) and p.la_dir ~= 0 then
        side = p.la_dir
        delta = max_limit
        conf = 0.85
        source = "Freestand"
    end

    if side == 0 then
        local exploit_active = (det and (det.defensive_aa or det.teleport_jump or det.choke_burst)) or p._exploit
        local is_flicking = p.flick and p.flick_side ~= 0
        if exploit_active or is_flicking then
            local mv_side = 0
            local cur_obs = NS_Prediction.getHistoryOffset(p, 1)
            if cur_obs and cur_obs.vel then
                local move_yaw = math_atan2(cur_obs.vel.y, cur_obs.vel.x) * 180 / 3.14159265
                local move_delta = yawDelta(move_yaw, p.eyeYaw)
                mv_side = move_delta > 0 and -1 or 1
            end
            local def_side = 0
            if is_flicking and p.flick_side ~= 0 then
                def_side = -p.flick_side
            elseif p.la_dir ~= 0 then
                def_side = p.la_dir
            elseif mv_side ~= 0 then
                def_side = -mv_side
            else
                def_side = (p._last_side ~= 0 and -p._last_side) or -1
            end
            side = def_side
            delta = max_limit * 0.85
            conf = 0.75
            source = "Exploit-Defensive"
        end
    end

    if side == 0 and is_standing then
        local lby_target = entity.get_prop(p.id, "m_flLowerBodyYawTarget")
        if lby_target then
            local lby_delta = yawDelta(p.eyeYaw, lby_target)
            local abs_lby = math_abs(lby_delta)
            if abs_lby > 15.0 and (p.time_stopped_moving > 0.22 or (p.last_lby_update_time and (globals.curtime() - p.last_lby_update_time >= 1.1))) then
                side = lby_delta > 0 and -1 or 1
                delta = clamp(abs_lby, 15, max_limit)
                conf = 0.90
                source = "LBY-Update"
            end
        end
    end

    if side == 0 then
        local fwc = p.fake_walk_classifier
        if fwc and fwc.is_fake_walking then
            local anim_side, anim_conf = resolveSideFromAnim(p, ent)
            side = anim_side ~= 0 and anim_side or (p.la_dir ~= 0 and p.la_dir or (p._last_side ~= 0 and -p._last_side or -1))
            delta = clamp(max_limit * 0.90, 15, 58)
            conf = math_max(anim_conf, fwc.confidence or 0.75)
            source = "FakeWalk-Classifier"
        end
    end

    if side == 0 and is_moving then
        local ls, rs = calculateLayerScores(p, ent, p.eyeYaw)
        if math_abs(ls - rs) > 10 then
            side = ls > rs and -1 or 1
            delta = max_limit
            conf = 0.75
            source = "Anim-Movement"
        else
            local cur_obs = NS_Prediction.getHistoryOffset(p, 1)
            if cur_obs and cur_obs.vel then
                local move_yaw = math_atan2(cur_obs.vel.y, cur_obs.vel.x) * 180 / 3.14159265
                local move_delta = yawDelta(move_yaw, p.eyeYaw)
                side = move_delta > 0 and -1 or 1
                delta = max_limit
                conf = 0.65
                source = "Vel-Movement"
            end
        end
    end

    if side == 0 then
        local steamid = entity.get_steam64 and entity.get_steam64(p.id)
        local name = entity.get_player_name(p.id) or "enemy"
        local profile_key = steamid and tostring(steamid) or name
        local profile = NS_EnemyProfiles[profile_key]
        if profile and profile.successful_hits > 0 then
            local best_side = 0
            local max_hits = 0
            for s = -1, 1 do
                if (profile.side_counts[s] or 0) > max_hits then
                    max_hits = profile.side_counts[s]
                    best_side = s
                end
            end
            if best_side ~= 0 and max_hits >= 2 then
                side = best_side
                delta = clamp(profile.preferred_delta, 15, max_limit)
                conf = 0.80
                source = "Historical-Memory"
            end
        end
    end

    if side == 0 or p.misses > 0 then
        if p.adaptive_brute and NS_Prediction.AdaptiveEngine then
            NS_Prediction.AdaptiveEngine.decayConfidence(p)
            local ab = p.adaptive_brute
            local cur_tick = globals.tickcount()
            local cur_flags = (ent and entity.get_prop(ent, "m_fFlags")) or 1
            local in_air = (cur_flags % 2 == 0)
            local is_fast = (p.speed or 0) > 200

            local seq = ab.sorted_sequence or {-58, -35, -15, 0, 15, 35, 58}
            local seq_idx = ((math_max(1, p.misses) - 1) % #seq) + 1
            local chosen_ang = seq[seq_idx] or -58

            if (ab.blacklisted_until[chosen_ang] or 0) > cur_tick then
                for k = 1, #seq do
                    local alt_ang = seq[k]
                    if (ab.blacklisted_until[alt_ang] or 0) <= cur_tick then
                        chosen_ang = alt_ang
                        break
                    end
                end
            end

            local scaled_ang = math_floor(chosen_ang * (max_limit / 58.0) + (chosen_ang >= 0 and 0.5 or -0.5))

            if in_air then
                if math_abs(scaled_ang) > 35 then
                    scaled_ang = scaled_ang > 0 and 15 or -15
                end
                source = string.format("Adaptive-Airborne[%d°]", scaled_ang)
            elseif is_fast then
                if math_abs(scaled_ang) > 45 then
                    scaled_ang = scaled_ang > 0 and 35 or -35
                end
                source = string.format("Adaptive-Fast[%d°]", scaled_ang)
            else
                source = string.format("Adaptive-Micro[%d°]", scaled_ang)
            end

            side = scaled_ang > 0 and 1 or (scaled_ang < 0 and -1 or 0)
            delta = math_abs(scaled_ang)
            if delta == 0 then delta = 15 end
            local conf_score = ab.confidence[chosen_ang] or 0.5
            if in_air then conf_score = conf_score * 0.40
            elseif is_fast then conf_score = conf_score * 0.65 end

            conf = clamp(conf_score + 0.35, 0.50, 0.99)
            ab.last_angle = scaled_ang
        else
            local orig_side = p.first_missed_side
                or (p.failed_combination and p.failed_combination.side)
                or (p._last_side ~= 0 and p._last_side or -1)
            local base_delta = clamp(p.desync_limit, 10.0, calculateMaxDesyncLimit(p))
            local step = p.misses % 6
            side = (step % 2 == 0) and orig_side or -orig_side
            delta = base_delta
            source = string.format("Brute-Step[%d]", step)
            conf = 0.95
        end
    end

    if p.misses == 0 and roll_val == 0 and p.leanAmount and math_abs(p.leanAmount) > 0.15 then
        roll_val = p.leanAmount > 0 and 45 or -45
        source = source .. " [Lean Roll]"
    end

    if side ~= p.rs and side ~= 0 and p.rs ~= 0 then
        if conf < 0.80 and (p.consecutive_stable_ticks or 0) < 2 then
            side = p.rs
            conf = p.rc and (p.rc / 100) or conf
            source = source .. "-Persistence"
        end
    end

    if p.rs == side then
        p.consecutive_stable_ticks = (p.consecutive_stable_ticks or 0) + 1
    else
        p.consecutive_stable_ticks = 0
    end

    NS_Prediction.Responsiveness.applyLock(p, side, delta, conf)

    return side, delta, conf, source, roll_val
end

function updatePlayer(p)
    local ent = getEntity(p.id)
    if not ent then return false end

    local dt_active = ref_dt_hk and ui.get(ref_dt_hk)
    if dt_active and p.last_shot_fire_tick and (globals.tickcount() - p.last_shot_fire_tick < 3) then
        return true
    end

    resetPlist(p.id)
    local simTime = entity.get_prop(p.id, "m_flSimulationTime")
    local cur_flags = entity.get_prop(ent, "m_fFlags") or 0
    local in_air = (cur_flags % 2 == 0)
    local is_still = ((p.speed or 0) < 5) and not in_air
    local sim_changed = (simTime and simTime ~= p.oldSim)

    if is_still and not sim_changed and p._has_updated then
        return true
    end

    if sim_changed or in_air then
        if not readAnim(p, ent) then return false end

        local dt = simTime - (p.oldSim or simTime)
        local current_accel = 0
        if dt > 0 then
            current_accel = (p.speed - (p.prev_speed or p.speed)) / dt
        end

        if p.oldSim and p.oldSim > 0 and dt > 0 then
            local max_speed = 320
            local max_disp = max_speed * dt + 5.0
            local dx = p.ox - (p._prev_ox or p.ox)
            local dy = p.oy - (p._prev_oy or p.oy)
            local disp = math_sqrt(dx*dx + dy*dy)

            if disp > max_disp or math_abs(current_accel) > 2000 or dt > 1.0 or simTime ~= simTime then
                p.oldSim = simTime
                return false
            end
        end

        p.cached_resolve_side = nil
        p.cached_resolve_conf = nil
        p.cached_layers = ffi_types.anim_layer and safeReadPtr(ent, consts.FFI_ANIM_LAYERS_OFFSET, ffi_types.anim_layer) or nil
        
        NS_Prediction.recordObservation(p, ent)
        NS_Prediction.PeekEngine.predictPeek(p)
        NS_Prediction.ExploitEngine.predictExploit(p)
        NS_Prediction.ShotTimingEngine.predictShotTiming(p)
        NS_Prediction.ForceShootEngine.calculateShotScore(p)
        
        NS_Prediction.Memory.update(p, ent)
        NS_Prediction.ExploitDetector.detect(p, ent)
        NS_Prediction.ExploitDetector.predictShotTiming(p)
        NS_Prediction.Classifiers.classifyFlick(p)
        NS_Prediction.Classifiers.classifyFakeWalk(p)
        NS_Prediction.Classifiers.classifyPitch(p)

        NS_Prediction.Responsiveness.updateStability(p)
        NS_Prediction.Responsiveness.checkEarlyFire(p)
        NS_Prediction.Responsiveness.checkInstantFire(p)
        NS_Prediction.Responsiveness.handlePreLock(p, ent)

        updateFreestand(p)

        checkTickbase(p)
        checkExploit(p, p.id)
        checkLc(p)
        updateBehaviorProfile(p)
        p.oldSim = simTime
    end

    local chosen_side, chosen_delta, chosen_conf, resolver_source, roll_val = NS_Prediction.DecisionTree.resolve(p, ent)

    if p.misses == 0 then
        if p._last_side_prediction ~= chosen_side then
            p._side_stable_ticks = 0
            p._last_side_prediction = chosen_side
        else
            p._side_stable_ticks = (p._side_stable_ticks or 0) + 1
        end
    else
        p._side_stable_ticks = 0
        p._last_side_prediction = chosen_side
    end

    if p._last_shot_tick and globals.tickcount() == p._last_shot_tick then
        roll_val = 0
        resolver_source = "On-Shot Override"
    end

    p._arb_source = resolver_source
    applyRes(p, chosen_side, chosen_conf, chosen_delta, roll_val)

    p.prev_ox, p.prev_oy, p.prev_oz = p.ox, p.oy, p.oz
    p.prev_speed = p.speed
    p.prev_eye_yaw = p.eyeYaw
    p.prev_eye_pitch = p.eyePitch
    p.oldSim = p.simTime
    p._has_updated = true
    return true
end