function getDisplayPing()
    local pr = entity.get_player_resource()
    local lp = entity.get_local_player()
    if pr and lp then
        local ping = entity.get_prop(pr, "m_iPing", lp)
        if ping and ping > 0 then return ping end
    end
    if client and client.get_latency then
        local ok, raw = pcall(client.get_latency)
        if ok and raw then return math_floor(0.5 + (raw * 1000)) end
    end
    return 0
end

local function setPlistCommon(idx, corr_active, override_aa)
    if not plist or not plist.set then return end
    plist.set(idx, "Correction active", corr_active)
    plist.set(idx, "Override anti-aim correction", override_aa)
    if corr_active then
        plist.set(idx, "Force body yaw", false)
        plist.set(idx, "Force body yaw value", 0)
    end
    plist.set(idx, "Force left", false)
    plist.set(idx, "Force right", false)
    plist.set(idx, "Force resolver", false)
    plist.set(idx, "Resolver override", false)
    plist.set(idx, "Force yaw", false)
    plist.set(idx, "Override safe point", "Default")
    plist.set(idx, "Force body aim", false)
    plist.set(idx, "Prefer body aim", false)
    plist.set(idx, "Custom hitboxes", false)
    plist.set(idx, "Forced hitbox", "Default")
end

function resetPlist(idx)
    setPlistCommon(idx, false, true)
end

function restorePlist(idx)
    setPlistCommon(idx, true, false)
end

local function createObsEntry()
    return {
        tick = 0, sim_time = 0, eye_yaw = 0, goal_feet_yaw = 0, current_feet_yaw = 0, desync_delta = 0,
        layer_weight_3 = 0, layer_rate_3 = 0, layer_cycle_3 = 0,
        layer_weight_6 = 0, layer_rate_6 = 0, layer_cycle_6 = 0,
        layer_weight_11 = 0, layer_rate_11 = 0, layer_cycle_11 = 0,
        pos = {x = 0, y = 0, z = 0}, vel = {x = 0, y = 0, z = 0},
        speed = 0, accel = 0, jerk = 0, move_yaw = 0,
        on_ground = true, duck_amount = 0, choke = 0, ping = 0, tick_drift = 0,
        last_shot_time = 0, is_firing = false, exploit_status = 0
    }
end

function newSlot(idx)
    local p = {
        id = idx,
        prev_speed = 0,
        prev_eye_yaw = 0,
        prev_eye_pitch = 0,
        eyeYaw = 0, eyePitch = 0,
        simTime = 0, oldSim = 0, choke = 0, speed = 0,
        gd = true, duck = 0, hp = 100,
        ox = 0, oy = 0, oz = 0,
        vel = {x=0, y=0, z=0},
        smoothed_vel = {x=0, y=0, z=0},
        desync_limit = 58,
        stateSmoothing = 0.15,

        baselineWeights = {
            animation = 1.0, movement = 1.0, network = 1.0,
            temporal = 1.0, behavioral = 1.0, exploit = 1.0
        },
        evalStats = {
            last_eval_time = 0, total_shots = 0, hits = 0,
            misses = 0, resolver_misses = 0, correct_sides = 0
        },

        behavior = { last_flick_tick = 0 },
        last_reported_confidences = { animation = 0.5, motion = 0.5, trajectory = 0.5, behavior = 0.5 },
        flick = false, flick_side = 0, flick_conf = 0,
        lc = false, lc_break_side = 0, lc_break_delta = 0, lc_break_conf = 0,
        _exploit = false, _exploit_conf = 0,
        hitCount = 0, misses = 0, prediction_misses = 0, _pred_confidence = 100,
        rs = 0, rc = 100, rd = 0, rr = 0,
        adaptive_brute = {
            angles = {-58, -35, -15, 0, 15, 35, 58},
            confidence = { [-58] = 0.5, [-35] = 0.5, [-15] = 0.5, [0] = 0.5, [15] = 0.5, [35] = 0.5, [58] = 0.5 },
            hits = { [-58] = 0, [-35] = 0, [-15] = 0, [0] = 0, [15] = 0, [35] = 0, [58] = 0 },
            misses = { [-58] = 0, [-35] = 0, [-15] = 0, [0] = 0, [15] = 0, [35] = 0, [58] = 0 },
            blacklisted_until = { [-58] = 0, [-35] = 0, [-15] = 0, [0] = 0, [15] = 0, [35] = 0, [58] = 0 },
            sorted_sequence = {-58, -35, -15, 0, 15, 35, 58},
            cooldown_until = 0, last_angle = 0, last_resolve_tick = 0, last_calc_speed = -1
        },
        _baim_wanted = false, _safe_wanted = false,
        pred_vel = {x=0, y=0, z=0}, pred_acc = {x=0, y=0, z=0}, pred_jerk = {x=0, y=0, z=0},
        jerk_scale = 1.0,
        _pred_branch_err = {0, 0, 0}, _pred_branch_last = nil, _pred_err_consecutive = 0,
        
        resolver_lock = { locked_side = 0, locked_delta = 0, locked_conf = 0.5, lock_ticks_remaining = 0 },
        stability_score = 1.0, consecutive_stable_ticks = 0,
        early_fire_allowed = false, instant_fire_state = false,
    
        pre_lock = { side = 0, delta = 0, conf = 0.5, cached_tick = 0 },
        
        resolver_memory = {
            animation = { layer3_avg_weight = 0.5, layer6_avg_weight = 0.5, last_feet_yaw_delta = 0 },
            movement = { avg_speed = 0, speed_patterns = {}, velocity_changes = 0 },
            peek = { peek_count = 0, last_peek_tick = 0, preferred_peek_side = 0 },
            exploit = { last_shift_tick = 0, last_shift_size = 0, burst_patterns_count = 0 },
            shot_outcome = { total_shots_resolved = 0, hits_per_side = { [-1] = 0, [0] = 0, [1] = 0 }, misses_per_side = { [-1] = 0, [0] = 0, [1] = 0 } }
        },

        resolver_votes = { chosen_side = 0, chosen_delta = 0, chosen_conf = 0.5 },
        delay_shot_predictor = { predicted_fire_tick = 0, is_baiting = false, dt_ready_tick = 0 },
        fake_flick_classifier = { classification = "None", confidence = 0.5 },
        fake_walk_classifier = { is_fake_walking = false, confidence = 0, slow_motion_ratio = 0 },
        pitch_classifier = { state = "Normal", pitch_anomaly = false, confidence = 0.5 },
        anim_trends = { layer3_weight_delta = 0, layer6_weight_delta = 0, layer11_cycle_delta = 0 },

        advanced_exploit_detector = {
            defensive_aa = false, fake_velocity = false, choke_burst = false, teleport_jump = false, fake_stop = false
        },

        enemy_archetype = "Static", archetype_confidence = 1.0,
        pending_shots = {},
        learning = {
            successful_sides = { [-1] = 0, [0] = 0, [1] = 0 },
            last_peek_time = 0, peek_duration_avg = 6, fake_duck_history = false,
            body_update_ticks = {}, favored_hitgroups = {}
        }
    }

    p.obs_history = {}
    for i = 1, 64 do
        p.obs_history[i] = createObsEntry()
    end
    p.obs_index = 0
    p._last_roll = 0
    return p
end

local NS_Prediction = { NS_EnemyProfiles = {} }

NS_Prediction.dt_state = {
    charge = 0,
    last_fire_tick = 0,
    last_defensive_tick = 0,
    toggle_state = true,
    last_recharge_tick = 0,
    user_wanted_dt = true,
    active_target = nil,
    last_score = 0,
    last_weapon = nil
}

NS_Prediction.forceRecharge = function()
    local tick = globals.tickcount()
    if tick - NS_Prediction.dt_state.last_recharge_tick > 16 then
        NS_Prediction.dt_state.last_recharge_tick = tick
    end
end

NS_Prediction.shouldBlockDT = function(lp, weapon_ent, can_fire, inaccuracy)
    if not weapon_ent or weapon_ent == 0 then return true end
    if not can_fire then return true end
    
    local in_reload = entity.get_prop(weapon_ent, "m_bInReload")
    if in_reload and in_reload ~= 0 then return true end
    
    local clip = entity.get_prop(weapon_ent, "m_iClip1")
    if clip == 0 then return true end
    
    local raw_idx = entity.get_prop(weapon_ent, "m_iItemDefinitionIndex")
    local wpn_idx = raw_idx and bit.band(raw_idx, 0xFFFF) or 0
    local max_inaccuracy = 0.08
    if wpn_idx == 9 or wpn_idx == 40 then
        max_inaccuracy = 0.015
    elseif wpn_idx == 11 or wpn_idx == 38 then
        max_inaccuracy = 0.03
    end
    
    return inaccuracy > max_inaccuracy
end



NS_Prediction.PeekEngine = {}
function NS_Prediction.PeekEngine.predictPeek(p)
    if not p.obs_history or p.obs_index == 0 then
        p.peek_probability = 0
        p.peek_tick_prediction = 0
        p.peek_confidence = 0.5
        p.peek_side = 0
        p.swing_type = "Holding"
        return
    end

    local cur = NS_Prediction.getHistoryOffset(p, 1)
    local prev = NS_Prediction.getHistoryOffset(p, 2)
    if not cur or not prev then
        p.peek_probability = 0
        p.peek_tick_prediction = 0
        p.peek_confidence = 0.5
        p.peek_side = 0
        p.swing_type = "Holding"
        return
    end

    local speed = cur.speed or 0
    local prev_speed = prev.speed or 0
    local accel = cur.accel or 0
    local move_yaw = cur.move_yaw or 0

    local lp = entity.get_local_player()
    local lp_x, lp_y, lp_z = 0, 0, 0
    if lp then
        lp_x, lp_y, lp_z = entity.get_prop(lp, "m_vecOrigin")
    end
    
    local dx = cur.pos.x - (lp_x or 0)
    local dy = cur.pos.y - (lp_y or 0)
    local dist = math_sqrt(dx*dx + dy*dy)
    
    local vel_toward = 0
    if dist > 0 and cur.vel then
        vel_toward = (-dx * (cur.vel.x or 0) + -dy * (cur.vel.y or 0)) / dist
    end

    local is_moving_toward = vel_toward > 30
    local is_accelerating = accel > 150

    local swing = "Holding"
    local prob = 0.0
    local side = 0

    local move_delta = yawDelta(move_yaw, p.eyeYaw or 0)
    if speed > 130 then
        if math_abs(move_delta) > 75 then
            swing = "Wide Swing"
            prob = 0.85
        else
            swing = "Swing Peek"
            prob = 0.75
        end
    elseif speed > 30 then
        if math_abs(move_delta) > 90 then
            swing = "Jiggle Peek"
            prob = 0.60
        else
            swing = "Micro Peek"
            prob = 0.50
        end
    elseif speed < 5 and prev_speed > 40 then
        swing = "Retreat"
        prob = 0.15
    end

    if p._exploit and speed > 80 then
        swing = "Exploit Swing"
        prob = 0.90
    end

    if swing == "Holding" and speed < 5 then
        prob = 0.05
    end

    if speed > 10 then
        side = move_delta > 0 and 1 or -1
    end

    local ticks_to_peek = 0
    if prob > 0.4 and speed > 10 then
        local time_to_peek = math_max(0.01, (120 - vel_toward) / math_max(accel, 100))
        ticks_to_peek = clamp(math_floor(time_to_peek / tickInterval() + 0.5), 1, 16)
    end

    local predicted_visible = false
    if lp and speed > 10 and cur.vel then
        local eye_x, eye_y, eye_z = client.eye_position()
        local test_ticks = ticks_to_peek > 0 and ticks_to_peek or 4
        local T = test_ticks * tickInterval()
        local T2 = T * T
        local T3 = T2 * T
        local jps = 1.0
        local grav_z = cur.on_ground and 0 or (-0.5 * 800 * T2)
        
        local b1x = cur.pos.x + p.pred_vel.x * T
        local b1y = cur.pos.y + p.pred_vel.y * T
        local b1z = cur.pos.z + p.pred_vel.z * T + grav_z
        
        local b2x = cur.pos.x + p.pred_vel.x*T + 0.5*(p.pred_acc.x or 0)*T2 + (1/6)*(p.pred_jerk.x or 0)*T3*jps
        local b2y = cur.pos.y + p.pred_vel.y*T + 0.5*(p.pred_acc.y or 0)*T2 + (1/6)*(p.pred_jerk.y or 0)*T3*jps
        local b2z = cur.pos.z + p.pred_vel.z*T + 0.5*(p.pred_acc.z or 0)*T2 + (1/6)*(p.pred_jerk.z or 0)*T3*jps + grav_z
        
        local friction = cur.on_ground and 4.0 or 0.0
        if cur.duck_amount > 0.4 then friction = friction + 2.0 end
        local decay = math.max(0, 1.0 - friction * T * 0.5)
        local b3x = cur.pos.x + p.pred_vel.x * T * decay
        local b3y = cur.pos.y + p.pred_vel.y * T * decay
        local b3z = cur.pos.z + p.pred_vel.z * T * decay + grav_z
        
        if p._pred_branch_last then
            local bl = p._pred_branch_last
            local actual_x, actual_y, actual_z = cur.pos.x, cur.pos.y, cur.pos.z
            local be = p._pred_branch_err
            for bi = 1, 3 do
                if bl[bi] then
                    local err = math_sqrt((bl[bi][1]-actual_x)^2 + (bl[bi][2]-actual_y)^2 + (bl[bi][3]-actual_z)^2)
                    be[bi] = be[bi] + 0.25 * (err - be[bi])
                end
            end
        end
        if not p._pred_branch_last then
            p._pred_branch_last = {
                {b1x, b1y, b1z},
                {b2x, b2y, b2z},
                {b3x, b3y, b3z},
            }
        else
            local bl = p._pred_branch_last
            bl[1][1], bl[1][2], bl[1][3] = b1x, b1y, b1z
            bl[2][1], bl[2][2], bl[2][3] = b2x, b2y, b2z
            bl[3][1], bl[3][2], bl[3][3] = b3x, b3y, b3z
        end
        
        local px, py, pz
        local is_peeking = swing ~= "Holding" and swing ~= "Retreat"
        local stopping = speed < 10 and (p.prev_speed or 0) > 60
        
        if stopping then
            px, py, pz = cur.pos.x, cur.pos.y, cur.pos.z
        elseif is_peeking then
            px, py, pz = b2x, b2y, b2z
        else
            local be = p._pred_branch_err
            local best_bi = 1
            local best_err = be[1]
            if be[2] < best_err * 0.92 then best_bi = 2; best_err = be[2] end
            if be[3] < best_err * 0.92 then best_bi = 3; best_err = be[3] end
            
            if best_bi == 1 then
                px, py, pz = b1x, b1y, b1z
            elseif best_bi == 2 then
                px, py, pz = b2x, b2y, b2z
            else
                px, py, pz = b3x, b3y, b3z
            end
        end
        
        local f0, trace_ent0 = trace(cur.pos.x, cur.pos.y, cur.pos.z + 36, px, py, pz + 36, lp)
        if f0 < 0.95 then
            local safe = f0 * 0.88
            px = cur.pos.x + (px - cur.pos.x) * safe
            py = cur.pos.y + (py - cur.pos.y) * safe
            pz = cur.pos.z + (pz - cur.pos.z) * safe
        end

        local is_valid_pos = validatePredictedPosition(p, px, py, test_ticks)
        if not is_valid_pos then
            px = cur.pos.x + (px - cur.pos.x) * 0.5
            py = cur.pos.y + (py - cur.pos.y) * 0.5
        end
        
        p.pred_pos = { x = px, y = py, z = pz }
        
        local frac, trace_ent = trace(eye_x, eye_y, eye_z, px, py, pz + 64, lp)
        if frac > 0.97 or trace_ent == p.id then
            predicted_visible = true
            prob = math_max(prob, 0.92)
        end
    end

    p.peek_probability = prob
    p.peek_tick_prediction = ticks_to_peek
    p.peek_confidence = clamp(0.5 + prob * 0.4 + (is_accelerating and 0.1 or 0) + (predicted_visible and 0.08 or 0), 0.1, 0.99)
    p.peek_side = side
    p.swing_type = swing
    p.predicted_peek_visible = predicted_visible
end

NS_Prediction.ExploitEngine = {}
function NS_Prediction.ExploitEngine.predictExploit(p)
    if not p.obs_history or p.obs_index == 0 then
        p.exploit_readiness = false
        p.exploit_probability = 0
        p.exploit_confidence = 0.5
        p.exploit_window_prediction = 0
        return
    end

    local cur = NS_Prediction.getHistoryOffset(p, 1)
    local prev = NS_Prediction.getHistoryOffset(p, 2)
    if not cur or not prev then
        p.exploit_readiness = false
        p.exploit_probability = 0
        p.exploit_confidence = 0.5
        p.exploit_window_prediction = 0
        return
    end

    local choke = cur.choke or 0
    local dt = cur.sim_time - prev.sim_time

    local recharge = false
    local low_choke_streak = 0
    for i = 1, 8 do
        local h = NS_Prediction.getHistoryOffset(p, i)
        if h and h.choke <= 1 then
            low_choke_streak = low_choke_streak + 1
        end
    end
    if low_choke_streak >= 6 then
        recharge = true
    end

    local usage_prob = 0.0
    if p._exploit then
        usage_prob = 0.95
    elseif choke > 12 then
        usage_prob = 0.80
    elseif choke > 4 then
        usage_prob = 0.40
    end

    local window = 0
    if recharge then
        window = clamp(16 - choke, 1, 16)
    end

    p.exploit_readiness = (choke >= 12 or p._exploit) and not recharge
    p.exploit_probability = usage_prob
    p.exploit_confidence = clamp(0.5 + (choke / 28), 0.1, 0.99)
    p.exploit_window_prediction = window
end

NS_Prediction.ShotTimingEngine = {}
function NS_Prediction.ShotTimingEngine.predictShotTiming(p)
    local ping = 0.03
    if p.obs_history and p.obs_index > 0 then
        local h = p.obs_history[p.obs_index]
        if h and h.ping and h.ping > 0 then
            ping = h.ping
        end
    end
    local local_ping = client.latency() or 0.03
    
    local tick_rate = 1 / tickInterval()
    local arrival_tick = globals.tickcount() + math_floor((local_ping + ping) * tick_rate + 0.5)

    local optimal_offset = 0
    if p.swing_type == "Jiggle Peek" or p.swing_type == "Micro Peek" then
        if p.peek_probability and p.peek_probability > 0.5 then
            optimal_offset = p.peek_tick_prediction or 0
        end
    elseif p.swing_type == "Wide Swing" or p.swing_type == "Swing Peek" then
        optimal_offset = math_max(0, (p.peek_tick_prediction or 1) - 1)
    end
    
    if p.is_yaw_jittering then
        optimal_offset = optimal_offset + 1
    end

    p.optimal_shot_tick = globals.tickcount() + optimal_offset
end

NS_Prediction.ForceShootEngine = {}
function NS_Prediction.ForceShootEngine.calculateShotScore(p)
    if p.early_fire_allowed or p.instant_fire_state then
        p.optimal_shot_tick = globals.tickcount()
        p.shot_score = 100
        return 100
    end

    local res_conf = (p.rc or 50) / 100
    local pred_conf = (p._pred_confidence or 100) / 100
    local peek_prob = p.peek_probability or 0
    local exploit_prob = p.exploit_probability or 0
    
    local cur_tick = globals.tickcount()
    local opt_tick = p.optimal_shot_tick or cur_tick
    local opportunity = 1.0 - math_min(1.0, math_abs(cur_tick - opt_tick) / 8)

    local raw_score = (res_conf * 0.3) + (pred_conf * 0.2) + (peek_prob * 0.2) + (exploit_prob * 0.1) + (opportunity * 0.2)
    local score = clamp(math_floor(raw_score * 100), 0, 100)

    p.shot_score = score
    return score
end

function NS_Prediction.resetHistoryBuffer(p)
    p.obs_index = 0
    if p.obs_history then
        for i = 1, 64 do
            p.obs_history[i] = createObsEntry()
        end
    end
end

function NS_Prediction.getHistoryOffset(p, index)
    local idx = p.obs_index - index + 1
    if idx <= 0 then idx = idx + 64 end
    return p.obs_history[idx]
end

function NS_Prediction.recordObservation(p, ent)
    local simTime = entity.get_prop(p.id, "m_flSimulationTime") or 0
    if simTime == p.last_recorded_simtime then return end
    p.last_recorded_simtime = simTime

    p.obs_index = (p.obs_index % 64) + 1
    local obs = p.obs_history[p.obs_index]
    if not obs then return end

    local current_tick = globals.tickcount() or 0
    obs.tick = current_tick
    obs.sim_time = simTime

    obs.eye_yaw = p.eyeYaw or 0
    obs.goal_feet_yaw = p.goalFeetYaw or 0
    obs.current_feet_yaw = p.currentFeetYaw or 0
    obs.desync_delta = yawDelta(obs.eye_yaw, obs.goal_feet_yaw)

    local layers = p.cached_layers
    if layers then
        local l3 = layers[3]
        if l3 then
            obs.layer_weight_3 = l3.m_flWeight or 0
            obs.layer_rate_3 = l3.m_flPlaybackRate or 0
            obs.layer_cycle_3 = l3.m_flCycle or 0
        end
        local l6 = layers[6]
        if l6 then
            obs.layer_weight_6 = l6.m_flWeight or 0
            obs.layer_rate_6 = l6.m_flPlaybackRate or 0
            obs.layer_cycle_6 = l6.m_flCycle or 0
        end
        local l11 = layers[11]
        if l11 then
            obs.layer_weight_11 = l11.m_flWeight or 0
            obs.layer_rate_11 = l11.m_flPlaybackRate or 0
            obs.layer_cycle_11 = l11.m_flCycle or 0
        end
    end

    obs.pos.x = p.ox or 0
    obs.pos.y = p.oy or 0
    obs.pos.z = p.oz or 0
    
    if not p.smoothed_vel then p.smoothed_vel = {x=0, y=0, z=0} end
    local smooth_factor = 0.25
    p.smoothed_vel.x = p.smoothed_vel.x + smooth_factor * ((p.vel.x or 0) - p.smoothed_vel.x)
    p.smoothed_vel.y = p.smoothed_vel.y + smooth_factor * ((p.vel.y or 0) - p.smoothed_vel.y)
    p.smoothed_vel.z = p.smoothed_vel.z + smooth_factor * ((p.vel.z or 0) - p.smoothed_vel.z)

    obs.vel.x = p.smoothed_vel.x
    obs.vel.y = p.smoothed_vel.y
    obs.vel.z = p.smoothed_vel.z
    
    local raw_speed = math_sqrt(p.smoothed_vel.x^2 + p.smoothed_vel.y^2)
    p.speed = raw_speed
    obs.speed = raw_speed

    local dt = simTime - (p.oldSim or 0)
    local prev_idx = p.obs_index - 1
    if prev_idx <= 0 then prev_idx = 64 end
    local prev_obs = p.obs_history[prev_idx]

    local pprev_idx = p.obs_index - 2
    if pprev_idx <= 0 then pprev_idx = pprev_idx + 64 end
    local pprev_obs = p.obs_history[pprev_idx]

    if dt > 0 and dt < 1.0 then
        if prev_obs and prev_obs.sim_time > 0 then
            local iti = 1.0 / dt
            local acc_x = (p.vel.x - prev_obs.vel.x) * iti
            local acc_y = (p.vel.y - prev_obs.vel.y) * iti
            local acc_z = (p.vel.z - prev_obs.vel.z) * iti
            
            p.prev_acceleration = math_sqrt(acc_x*acc_x + acc_y*acc_y + acc_z*acc_z)
            p.pred_acc = { x = acc_x, y = acc_y, z = acc_z }

            if pprev_obs and pprev_obs.sim_time > 0 then
                local prev_dt = prev_obs.sim_time - pprev_obs.sim_time
                if prev_dt > 0 then
                    local prev_acc_x = (prev_obs.vel.x - pprev_obs.vel.x) / prev_dt
                    local prev_acc_y = (prev_obs.vel.y - pprev_obs.vel.y) / prev_dt
                    local prev_acc_z = (prev_obs.vel.z - pprev_obs.vel.z) / prev_dt
                    
                    local jerk_x = (acc_x - prev_acc_x) * iti
                    local jerk_y = (acc_y - prev_acc_y) * iti
                    local jerk_z = (acc_z - prev_acc_z) * iti
                    
                    p.prev_jerk = math_sqrt(jerk_x*jerk_x + jerk_y*jerk_y + jerk_z*jerk_z)
                    p.pred_jerk = { x = jerk_x, y = jerk_y, z = jerk_z }
                else
                    p.prev_jerk = 0
                    p.pred_jerk = { x = 0, y = 0, z = 0 }
                end
            else
                p.prev_jerk = 0
                p.pred_jerk = { x = 0, y = 0, z = 0 }
            end
        else
            p.prev_acceleration = 0
            p.pred_acc = { x = 0, y = 0, z = 0 }
            p.prev_jerk = 0
            p.pred_jerk = { x = 0, y = 0, z = 0 }
        end
    else
        p.prev_acceleration = p.prev_acceleration or 0
        p.pred_acc = p.pred_acc or { x = 0, y = 0, z = 0 }
        p.prev_jerk = p.prev_jerk or 0
        p.pred_jerk = p.pred_jerk or { x = 0, y = 0, z = 0 }
    end

    if not p.pred_vel then p.pred_vel = { x = p.smoothed_vel.x, y = p.smoothed_vel.y, z = p.smoothed_vel.z } end
    local vel_alpha = 0.35
    p.pred_vel.x = p.pred_vel.x + vel_alpha * (p.smoothed_vel.x - p.pred_vel.x)
    p.pred_vel.y = p.pred_vel.y + vel_alpha * (p.smoothed_vel.y - p.pred_vel.y)
    p.pred_vel.z = p.pred_vel.z + vel_alpha * (p.smoothed_vel.z - p.pred_vel.z)

    obs.accel = p.prev_acceleration
    obs.jerk = p.prev_jerk

    local dx, dy = obs.vel.x, obs.vel.y
    obs.move_yaw = math_deg(math_atan2(dy, dx))
    obs.on_ground = p.gd or false
    obs.duck_amount = p.duck or 0

    obs.choke = p.choke or 0
    local pr = entity.get_player_resource()
    local opp_ping = 0
    if pr and pr > 0 then
        opp_ping = (entity.get_prop(pr, "m_iPing", p.id) or 0) / 1000
    end
    obs.ping = opp_ping
    
    local ping_ticks = math_floor((client.latency() or 0) / tickInterval() + 0.5)
    local opp_ticks = math_floor((opp_ping or 0) / tickInterval() + 0.5)
    obs.tick_drift = current_tick - (simTime / tickInterval() + ping_ticks + opp_ticks)

    local active_weapon = entity.get_player_weapon(p.id)
    local is_firing = false
    if active_weapon and active_weapon > 0 then
        local last_shot = entity.get_prop(active_weapon, "m_fLastShotTime") or 0
        obs.last_shot_time = last_shot
        is_firing = (globals.curtime() - last_shot) < tickInterval()
    else
        obs.last_shot_time = 0
    end
    obs.is_firing = is_firing
    obs.exploit_status = p._exploit and (p._exploit_conf or 0.5) or 0
end

NS_Prediction.slotPool = {}

function NS_Prediction.getSlotFromPool(idx)
    local p = table.remove(NS_Prediction.slotPool)
    if not p then
        p = newSlot(idx)
    else
        p.id = idx
        p.prev_speed = 0
        p.prev_eye_yaw = 0
        p.prev_eye_pitch = 0
        p.eyeYaw = 0
        p.eyePitch = 0
        p.simTime = 0
        p.oldSim = 0
        p.choke = 0
        p.speed = 0
        p.gd = true
        p.duck = 0
        p.hp = 100
        p.ox, p.oy, p.oz = 0, 0, 0
        p.vel.x, p.vel.y, p.vel.z = 0, 0, 0
        if not p.smoothed_vel then p.smoothed_vel = {x=0, y=0, z=0} end
        p.smoothed_vel.x, p.smoothed_vel.y, p.smoothed_vel.z = 0, 0, 0
        p.flick = false
        p.flick_side = 0
        p.flick_conf = 0
        p.lc = false
        p.lc_break_side = 0
        p.lc_break_delta = 0
        p.lc_break_conf = 0
        p._exploit = false
        p._exploit_conf = 0
        p.hitCount = 0
        p.misses = 0
        p.prediction_misses = 0
        p._pred_confidence = 100
        p.rs, p.rc, p.rd, p.rr = 0, 0, 0, 0
        p._last_side = 0
        p._last_resolved_side = 0
        p._last_resolved_delta = 0
        p._last_resolved_tick = 0
        p._shot_pending = false
        p.la_dir = 0
        p._arb_source = "unknown"
        p.pending_shots = {}
        p.learning = {
            successful_sides = { [-1] = 0, [0] = 0, [1] = 0 },
            last_peek_time = 0,
            peek_duration_avg = 6,
            fake_duck_history = false,
            body_update_ticks = {},
            favored_hitgroups = {}
        }
        p.desync_limit = 58
        p.stateSmoothing = 0.15


        p.baselineWeights.animation = 1.0
        p.baselineWeights.movement = 1.0
        p.baselineWeights.network = 1.0
        p.baselineWeights.temporal = 1.0
        p.baselineWeights.behavioral = 1.0
        p.baselineWeights.exploit = 1.0

        p.evalStats.last_eval_time = 0
        p.evalStats.total_shots = 0
        p.evalStats.hits = 0
        p.evalStats.misses = 0
        p.evalStats.resolver_misses = 0
        p.evalStats.correct_sides = 0



        NS_Prediction.resetHistoryBuffer(p)

        p.behavior.last_flick_tick = 0
        p.behavior.last_yaw_changes = nil
        p.last_reported_confidences.animation = 0.5
        p.last_reported_confidences.motion = 0.5
        p.last_reported_confidences.trajectory = 0.5
        p.last_reported_confidences.behavior = 0.5
        p._last_roll = 0
    end
    return p
end

function NS_Prediction.releaseSlotToPool(p)
    if #NS_Prediction.slotPool < 32 then
        table.insert(NS_Prediction.slotPool, p)
    end
end

function getSlot(idx)
    local p = EnemyRecords[idx]
    if not p then
        p = NS_Prediction.getSlotFromPool(idx)
        EnemyRecords[idx] = p
    end
    return p
end

function delSlot(idx)
    local p = EnemyRecords[idx]
    if p then
        restorePlist(idx)
        NS_Prediction.releaseSlotToPool(p)
        EnemyRecords[idx] = nil
    end
end

function decaySlot(p)
    p._shot_pending = false
    p.pending_shots = {}
    p.hitCount = 0
    p.misses = 0
    p.rs, p.rc, p.rd, p.rr = 0, 100, 0, 0
    p.desync_limit = 58
    if p.adaptive_brute then
        p.adaptive_brute.cooldown_until = 0
        p.adaptive_brute.last_angle = 0
        p.adaptive_brute.last_resolve_tick = 0
        for i = 1, #p.adaptive_brute.angles do
            local ang = p.adaptive_brute.angles[i]
            p.adaptive_brute.confidence[ang] = 0.5
            p.adaptive_brute.hits[ang] = 0
            p.adaptive_brute.misses[ang] = 0
            p.adaptive_brute.blacklisted_until[ang] = 0
        end
        p.adaptive_brute.sorted_sequence = {-58, -35, -15, 0, 15, 35, 58}
    end
end