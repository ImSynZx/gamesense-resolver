local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local math_sqrt = math.sqrt

local night_frametimes = {}
local night_ft_index = 0
local night_ft_count = 0
local last_night_fps_update = 0
local cached_night_fps = 0
local cached_night_low99 = 0
local cached_frametime_ms = 0

local is_dragging = false
local drag_offset_x = 0
local drag_offset_y = 0

local function updateNightFpsMetrics()
    local cur_time = globals.realtime()
    local ft = globals.absoluteframetime() or 0.015
    if ft > 0.0001 then
        night_ft_index = (night_ft_index % 64) + 1
        night_frametimes[night_ft_index] = ft
        if night_ft_count < 64 then
            night_ft_count = night_ft_count + 1
        end
    end

    if cur_time - last_night_fps_update >= 0.12 then
        last_night_fps_update = cur_time
        cached_night_fps = math_floor(0.5 + 1 / math_max(ft, 0.0001))
        cached_frametime_ms = ft * 1000

        local max_ft = 0.0001
        for i = 1, night_ft_count do
            local f = night_frametimes[i] or 0.015
            if f > max_ft then
                max_ft = f
            end
        end
        cached_night_low99 = math_floor(0.5 + 1 / math_max(max_ft, 0.0001))
    end
end

-- Custom Vector Icons
local function drawGraphIcon(x, y, r, g, b, a)
    renderer.line(x, y + 6, x + 3, y + 2, r, g, b, a)
    renderer.line(x + 3, y + 2, x + 6, y + 5, r, g, b, a)
    renderer.line(x + 6, y + 5, x + 10, y + 1, r, g, b, a)
    renderer.line(x + 8, y + 1, x + 10, y + 1, r, g, b, a)
    renderer.line(x + 10, y + 1, x + 10, y + 3, r, g, b, a)
end

local function drawChainIcon(x, y, r, g, b, a)
    renderer.rectangle(x, y + 2, 5, 2, r, g, b, a)
    renderer.rectangle(x + 5, y + 4, 5, 2, r, g, b, a)
    renderer.rectangle(x + 3, y + 3, 4, 1, r, g, b, a)
end

local function drawSpeedIcon(x, y, r, g, b, a)
    renderer.line(x, y + 7, x + 10, y + 7, r, g, b, a)
    renderer.line(x, y + 7, x + 5, y + 1, r, g, b, a)
    renderer.line(x + 5, y + 1, x + 10, y + 7, r, g, b, a)
    renderer.line(x + 5, y + 7, x + 7, y + 3, r, g, b, a)
end

local function drawKDIcon(x, y, r, g, b, a)
    renderer.line(x + 1, y + 1, x + 9, y + 9, r, g, b, a)
    renderer.line(x + 9, y + 1, x + 1, y + 9, r, g, b, a)
    renderer.rectangle(x + 4, y + 4, 3, 3, r, g, b, a)
end

local function drawClockIcon(x, y, r, g, b, a)
    renderer.rectangle(x + 1, y + 1, 8, 8, r, g, b, math_floor(a * 0.3))
    renderer.line(x + 1, y + 1, x + 9, y + 1, r, g, b, a)
    renderer.line(x + 1, y + 9, x + 9, y + 9, r, g, b, a)
    renderer.line(x + 1, y + 1, x + 1, y + 9, r, g, b, a)
    renderer.line(x + 9, y + 1, x + 9, y + 9, r, g, b, a)
    renderer.line(x + 5, y + 5, x + 5, y + 2, r, g, b, a)
    renderer.line(x + 5, y + 5, x + 7, y + 5, r, g, b, a)
end

local function getMousePos()
    if ui.mouse_position then
        return ui.mouse_position()
    elseif client.mouse_position then
        return client.mouse_position()
    end
    return 0, 0
end

local function isLmbPressed()
    if ui.key_state then
        return ui.key_state(1)
    elseif client.key_state then
        return client.key_state(1)
    end
    return false
end

function drawNightMetrics()
    if not menu or not menu.arc_metrics then return end
    if not ui.get(menu.arc_metrics) then return end

    -- AUTO DISABLE CS:GO NET_GRAPH (No manual click required)
    pcall(function()
        if cvar and cvar.net_graph then
            cvar.net_graph:set_int(0)
        end
        if client and client.exec then
            client.exec("net_graph 0")
        end
    end)

    updateNightFpsMetrics()

    local selected_elements = (menu.arc_metrics_display and ui.get(menu.arc_metrics_display)) or {
        "FPS", "99% Low", "Ping", "Ticks", "Loss / Choke"
    }

    local function hasElem(elem)
        for i = 1, #selected_elements do
            if selected_elements[i] == elem then return true end
        end
        return false
    end

    local show_fps = hasElem("FPS")
    local show_low99 = hasElem("99% Low")
    local show_frametime = hasElem("Frame Time")
    local show_ping = hasElem("Ping")
    local show_jitter = hasElem("Jitter")
    local show_ticks = hasElem("Ticks")
    local show_loss = hasElem("Loss / Choke")
    local show_speed = hasElem("Speed")
    local show_kd = hasElem("K/D Ratio")
    local show_clock = hasElem("Clock")
    local show_ip = hasElem("Server IP")

    local fps = cached_night_fps
    local low99 = cached_night_low99
    local ft_ms = cached_frametime_ms
    local ping = (getDisplayPing and getDisplayPing()) or 0

    local loss, choke = 0, 0
    if getLossChoke then
        loss, choke = getLossChoke()
    end

    local ti = tickInterval and tickInterval() or 0.015625
    local tick_ms = math_max(1, math_floor(ti * 1000 + 0.5))
    local ticks = math_max(1, math_floor((ping / tick_ms) + 0.5))
    local tickrate = math_floor(1 / ti + 0.5)

    -- Speed Telemetry
    local speed = 0
    local lp = entity.get_local_player()
    if lp and entity.is_alive(lp) then
        local vx, vy = entity.get_prop(lp, "m_vecVelocity")
        if vx and vy then
            speed = math_floor(math_sqrt(vx * vx + vy * vy) + 0.5)
        end
    end

    -- K/D Telemetry
    local kills, deaths = 0, 0
    local pr = entity.get_player_resource()
    if pr and lp then
        kills = entity.get_prop(pr, "m_iKills", lp) or 0
        deaths = entity.get_prop(pr, "m_iDeaths", lp) or 0
    end
    local kd_ratio = deaths > 0 and (kills / deaths) or kills

    -- Clock & Server Telemetry
    local clock_str = os.date("%H:%M:%S")
    local server_ip = (client.ip and client.ip()) or "Localhost"

    -- Threshold Colors
    local col_cyan_r, col_cyan_g, col_cyan_b = 30, 165, 230
    local col_muted_r, col_muted_g, col_muted_b = 145, 155, 170
    local col_val_r, col_val_g, col_val_b = 220, 225, 235

    -- FPS status color
    local fps_r, fps_g, fps_b = 100, 220, 140
    if fps < 60 then
        fps_r, fps_g, fps_b = 240, 80, 80
    elseif fps < 120 then
        fps_r, fps_g, fps_b = 240, 200, 80
    end

    -- Ping status color
    local ping_r, ping_g, ping_b = 100, 220, 140
    if ping > 90 then
        ping_r, ping_g, ping_b = 240, 80, 80
    elseif ping > 40 then
        ping_r, ping_g, ping_b = 240, 200, 80
    end

    -- Loss status color
    local loss_r, loss_g, loss_b = col_val_r, col_val_g, col_val_b
    if loss > 0 or choke > 0 then
        loss_r, loss_g, loss_b = 240, 90, 90
    end

    -- Format Row 1: Performance (FPS, 99% Low, Frame Time)
    local l1_lbl = show_fps and "fps: " or ""
    local l1_fps = show_fps and tostring(fps) or ""
    local l1_mid = show_low99 and (show_fps and " (99%: " or "99%: ") or ""
    local l1_low = show_low99 and tostring(low99) or ""
    local l1_ft = show_frametime and string.format(" [%.1fms]", ft_ms) or ""
    local l1_end = (show_fps and show_low99) and ")" or ""

    -- Format Row 2: Network (Ping, Jitter, Ticks, Loss/Choke)
    local l2_lbl = show_ping and "ping: " or ""
    local l2_ping = show_ping and string.format("%dms", ping) or ""
    local l2_jit = show_jitter and string.format(" ±%.1fms", getClientVar and getClientVar() or 0) or ""
    local l2_ticks = show_ticks and string.format(" (%dt / %dt)", ticks, tickrate) or ""
    local l2_loss_lbl = show_loss and ((show_ping or show_ticks) and " loss: " or "loss: ") or ""
    local l2_loss_val = show_loss and string.format("%d%% (%d%%)", loss, choke) or ""

    -- Format Row 3: Gameplay & Environment (Speed, K/D, Clock, IP)
    local l3_spd_lbl = show_speed and "speed: " or ""
    local l3_spd_val = show_speed and string.format("%d u/s", speed) or ""
    local l3_kd_lbl = show_kd and (show_speed and "  kd: " or "kd: ") or ""
    local l3_kd_val = show_kd and string.format("%d/%d (%.2f)", kills, deaths, kd_ratio) or ""
    local l3_clk = show_clock and string.format("  [%s]", clock_str) or ""
    local l3_ip = show_ip and string.format("  srv: %s", server_ip) or ""

    local has_row1 = show_fps or show_low99 or show_frametime
    local has_row2 = show_ping or show_jitter or show_ticks or show_loss
    local has_row3 = show_speed or show_kd or show_clock or show_ip

    local row1_w = (has_row1 and 18 or 0) + renderer.measure_text("", l1_lbl) + renderer.measure_text("", l1_fps)
                  + renderer.measure_text("", l1_mid) + renderer.measure_text("", l1_low) + renderer.measure_text("", l1_ft) + renderer.measure_text("", l1_end)

    local row2_w = (has_row2 and 18 or 0) + renderer.measure_text("", l2_lbl) + renderer.measure_text("", l2_ping)
                  + renderer.measure_text("", l2_jit) + renderer.measure_text("", l2_ticks) + renderer.measure_text("", l2_loss_lbl) + renderer.measure_text("", l2_loss_val)

    local row3_w = (has_row3 and 18 or 0) + renderer.measure_text("", l3_spd_lbl) + renderer.measure_text("", l3_spd_val)
                  + renderer.measure_text("", l3_kd_lbl) + renderer.measure_text("", l3_kd_val) + renderer.measure_text("", l3_clk) + renderer.measure_text("", l3_ip)

    local title_icon = "▲"
    local title_text = " NightSense Metrics"
    local menu_open = ui.is_menu_open and ui.is_menu_open()
    local drag_hint = menu_open and "  [ ≡ Drag ]" or ""

    local icon_w = renderer.measure_text("b", title_icon)
    local title_w = renderer.measure_text("", title_text)
    local hint_w = renderer.measure_text("", drag_hint)

    local active_rows = (has_row1 and 1 or 0) + (has_row2 and 1 or 0) + (has_row3 and 1 or 0)
    local max_content_w = math_max(130, math_max(row1_w, math_max(row2_w, row3_w)))
    local card_w = max_content_w + 16
    local card_h = active_rows == 3 and 52 or (active_rows == 2 and 36 or (active_rows == 1 and 22 or 16))

    -- Screen Positioning & Drag Logic
    local sw, sh = client.screen_size()
    local pos_preset = (menu.arc_metrics_pos and ui.get(menu.arc_metrics_pos)) or "Custom (Draggable)"

    local cur_x = (menu.arc_metrics_x and ui.get(menu.arc_metrics_x)) or 25
    local cur_y = (menu.arc_metrics_y and ui.get(menu.arc_metrics_y)) or 40

    if pos_preset == "Top left" then
        cur_x, cur_y = 25, 40
    elseif pos_preset == "Top right" then
        cur_x, cur_y = sw - card_w - 25, 40
    elseif pos_preset == "Bottom left" then
        cur_x, cur_y = 25, sh - card_h - 45
    elseif pos_preset == "Bottom center" then
        cur_x, cur_y = math_floor((sw - card_w) / 2), sh - card_h - 45
    elseif pos_preset == "Bottom right" then
        cur_x, cur_y = sw - card_w - 25, sh - card_h - 45
    end

    -- Dragging Handler
    if menu_open then
        local mx, my = getMousePos()
        local lmb = isLmbPressed()

        local is_hovered = mx >= cur_x - 5 and mx <= cur_x + card_w + 5 and my >= cur_y - 24 and my <= cur_y + card_h + 5

        if lmb then
            if not is_dragging and is_hovered then
                is_dragging = true
                drag_offset_x = mx - cur_x
                drag_offset_y = my - cur_y
            end
        else
            is_dragging = false
        end

        if is_dragging then
            cur_x = clamp(mx - drag_offset_x, 5, math_max(10, sw - card_w - 5))
            cur_y = clamp(my - drag_offset_y, 25, math_max(10, sh - card_h - 5))

            if menu.arc_metrics_x then ui.set(menu.arc_metrics_x, math_floor(cur_x)) end
            if menu.arc_metrics_y then ui.set(menu.arc_metrics_y, math_floor(cur_y)) end
            if menu.arc_metrics_pos then ui.set(menu.arc_metrics_pos, "Custom (Draggable)") end
        end
    else
        is_dragging = false
    end

    local x, y = cur_x, cur_y

    -- Render Title ABOVE / OUTSIDE container
    renderer.text(x, y - 18, col_cyan_r, col_cyan_g, col_cyan_b, 255, "b", 0, title_icon)
    renderer.text(x + icon_w, y - 18, 185, 195, 205, 255, "", 0, title_text)

    if menu_open then
        local drag_col_r, drag_col_g, drag_col_b = is_dragging and 30 or 120, is_dragging and 200 or 140, is_dragging and 255 or 160
        renderer.text(x + icon_w + title_w, y - 18, drag_col_r, drag_col_g, drag_col_b, 220, "", 0, drag_hint)
    end

    -- Render Premium Glassmorphic Card Container
    renderer.rectangle(x, y, card_w, card_h, 18, 20, 26, 185) -- Base dark background
    renderer.rectangle(x, y, card_w, 2, col_cyan_r, col_cyan_g, col_cyan_b, 200) -- Cyan top glow accent bar

    -- Subtle border frame
    local border_alpha = (menu_open and is_dragging) and 220 or 120
    local border_r, border_g, border_b = (menu_open and is_dragging) and col_cyan_r or 45, (menu_open and is_dragging) and col_cyan_g or 52, (menu_open and is_dragging) and col_cyan_b or 62
    renderer.rectangle(x, y + card_h - 1, card_w, 1, border_r, border_g, border_b, border_alpha)
    renderer.rectangle(x, y + 2, 1, card_h - 2, border_r, border_g, border_b, border_alpha)
    renderer.rectangle(x + card_w - 1, y + 2, 1, card_h - 2, border_r, border_g, border_b, border_alpha)

    local cur_y = y + 4

    -- Row 1: Performance Metrics
    if has_row1 then
        drawGraphIcon(x + 7, cur_y + 2, col_cyan_r, col_cyan_g, col_cyan_b, 255)
        local cx = x + 23

        if show_fps then
            renderer.text(cx, cur_y, col_muted_r, col_muted_g, col_muted_b, 255, "", 0, l1_lbl)
            cx = cx + renderer.measure_text("", l1_lbl)
            renderer.text(cx, cur_y, fps_r, fps_g, fps_b, 255, "", 0, l1_fps)
            cx = cx + renderer.measure_text("", l1_fps)
        end

        if show_low99 then
            renderer.text(cx, cur_y, col_muted_r, col_muted_g, col_muted_b, 255, "", 0, l1_mid)
            cx = cx + renderer.measure_text("", l1_mid)
            renderer.text(cx, cur_y, col_cyan_r, col_cyan_g, col_cyan_b, 255, "", 0, l1_low)
            cx = cx + renderer.measure_text("", l1_low)
            if l1_end ~= "" then
                renderer.text(cx, cur_y, col_muted_r, col_muted_g, col_muted_b, 255, "", 0, l1_end)
                cx = cx + renderer.measure_text("", l1_end)
            end
        end

        if show_frametime then
            renderer.text(cx, cur_y, col_muted_r, col_muted_g, col_muted_b, 230, "", 0, l1_ft)
        end

        cur_y = cur_y + 16
    end

    -- Row 2: Network Telemetry
    if has_row2 then
        drawChainIcon(x + 7, cur_y + 2, col_cyan_r, col_cyan_g, col_cyan_b, 255)
        local cx = x + 23

        if show_ping then
            renderer.text(cx, cur_y, col_muted_r, col_muted_g, col_muted_b, 255, "", 0, l2_lbl)
            cx = cx + renderer.measure_text("", l2_lbl)
            renderer.text(cx, cur_y, ping_r, ping_g, ping_b, 255, "", 0, l2_ping)
            cx = cx + renderer.measure_text("", l2_ping)
        end

        if show_jitter then
            renderer.text(cx, cur_y, col_muted_r, col_muted_g, col_muted_b, 220, "", 0, l2_jit)
            cx = cx + renderer.measure_text("", l2_jit)
        end

        if show_ticks then
            renderer.text(cx, cur_y, col_val_r, col_val_g, col_val_b, 255, "", 0, l2_ticks)
            cx = cx + renderer.measure_text("", l2_ticks)
        end

        if show_loss then
            renderer.text(cx, cur_y, col_muted_r, col_muted_g, col_muted_b, 255, "", 0, l2_loss_lbl)
            cx = cx + renderer.measure_text("", l2_loss_lbl)
            renderer.text(cx, cur_y, loss_r, loss_g, loss_b, 255, "", 0, l2_loss_val)
        end

        cur_y = cur_y + 16
    end

    -- Row 3: Gameplay & Session Telemetry
    if has_row3 then
        if show_speed then
            drawSpeedIcon(x + 7, cur_y + 2, col_cyan_r, col_cyan_g, col_cyan_b, 255)
        elseif show_kd then
            drawKDIcon(x + 7, cur_y + 2, col_cyan_r, col_cyan_g, col_cyan_b, 255)
        else
            drawClockIcon(x + 7, cur_y + 2, col_cyan_r, col_cyan_g, col_cyan_b, 255)
        end

        local cx = x + 23

        if show_speed then
            renderer.text(cx, cur_y, col_muted_r, col_muted_g, col_muted_b, 255, "", 0, l3_spd_lbl)
            cx = cx + renderer.measure_text("", l3_spd_lbl)
            renderer.text(cx, cur_y, col_val_r, col_val_g, col_val_b, 255, "", 0, l3_spd_val)
            cx = cx + renderer.measure_text("", l3_spd_val)
        end

        if show_kd then
            renderer.text(cx, cur_y, col_muted_r, col_muted_g, col_muted_b, 255, "", 0, l3_kd_lbl)
            cx = cx + renderer.measure_text("", l3_kd_lbl)
            renderer.text(cx, cur_y, col_val_r, col_val_g, col_val_b, 255, "", 0, l3_kd_val)
            cx = cx + renderer.measure_text("", l3_kd_val)
        end

        if show_clock then
            renderer.text(cx, cur_y, col_muted_r, col_muted_g, col_muted_b, 220, "", 0, l3_clk)
            cx = cx + renderer.measure_text("", l3_clk)
        end

        if show_ip then
            renderer.text(cx, cur_y, col_muted_r, col_muted_g, col_muted_b, 220, "", 0, l3_ip)
        end
    end
end

drawArcMetrics = drawNightMetrics
