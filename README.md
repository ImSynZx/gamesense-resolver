<div align="center">

# 🌙 NightSense - Advanced Resolver System

[![Gamesense](https://img.shields.io/badge/Platform-Gamesense-purple.svg?style=flat-square)](https://gamesense.pub)
[![Status](https://img.shields.io/badge/Status-Undetected-brightgreen.svg?style=flat-square)](#)
[![Discord](https://img.shields.io/badge/Discord-Join%20Community-5865F2.svg?style=flat-square&logo=discord)](https://discord.gg/kg6udfrA3p)

*Next-Gen Resolver System for Gamesense (Skeet) - Real-Time Desync Decoding & Hitbox Optimization*

[💬 Join Discord](https://discord.gg/kg6udfrA3p) • [📥 Setup Guide](#-setup--usage)

---

</div>

## 🗺️ Resolver Engine Pipeline (Roadmap)

The 5-stage anti-aim resolution pipeline of **NightSense Resolver**, tracing data from direct memory reads to final target execution:

```mermaid
flowchart LR
    A["1. Data Ingestion\n(AnimState / Layers / Netprops)"] --> B["2. Movement Analysis\n(Speed / Air / Duck / Swing)"]
    B --> C["3. Desync & Jitter Resolver\n(12-Tick History / EyeYaw Delta)"]
    C --> D["4. Lag Compensation\n(Ping / Choke / Latency Extrapolation)"]
    D --> E["5. Execution & Hitbox Lock\n(Target Angle / Confidence Adaptation)"]
```

---

## 🎯 Mechanics & Real-World Effectiveness

### 1. Data Ingestion
- **Mechanism**: Directly reads CStruct pointers (`anim_state` and `anim_layer`) from memory using LuaJIT FFI to query real-time values (`m_flEyeYaw`, `m_flGoalFeetYaw`, `m_flFeetYawRate`, `m_flLeanAmount`)
- **Effectiveness**: Eliminates standard Netprop update latency, capturing the exact target posture instantly

### 2. Movement Analysis
- **Mechanism**: Classifies target movement states based on 2D velocity and lean factors (Standing, Slowwalk, Airborne, Swing/Peek)
- **Effectiveness**: Prevents resolver desync miscalculations during rapid posture transitions (e.g., standing to moving or jumping mid-combat)

### 3. Desync & Anti-Aim Jitter Resolution
- **Mechanism**: Analyzes a 12-tick rolling history of `eyeYaw` delta changes. Detects randomized sign changes (Jitter AA) and sudden angular flicks
- **Effectiveness**: Fully counters complex fake desync angles by calculating exact rotations rather than relying on random brute-forcing

### 4. Lag Compensation
- **Mechanism**: Computes total network round-trip delay (Client Ping + Opponent Ping + Choked Ticks + Latency Jitter Variance) to derive dynamic `Adaptive Prediction Ticks`
- **Effectiveness**: Resolves target positions accurately under heavy fake lag or lag compensation breaks (LC Break)

### 5. Execution & Hitbox Lock
- **Mechanism**: Calculates optimal target angles while dynamically adjusting target priority based on `Prediction Confidence`
- **Effectiveness**: Maximizes hitrate in head-on HVH engagements while maintaining flawless 100% FPS smoothness

---

## 🔄 Automatic Update System (Auto-Stream)

- NightSense streams module code dynamically from the server upon execution
- Whenever new features or patches are released, **simply click Load again in-game**
- **No need to re-download the loader file** when updates occur

---

## 📥 Setup & Usage

1. **Download Loader**:
   - Join the official **NightSense Discord** to obtain the official loader:  
     👉 **[Click here to join NightSense Discord](https://discord.gg/kg6udfrA3p)**
   - Download **`$ [ Nightsense ] Loader.lua`**
   - *(Developers can write a custom loader script connecting to their own endpoint if desired)*

2. **Install & Run**:
   - Copy **`$ [ Nightsense ] Loader.lua`** into your Gamesense Lua folder
   - Open the game -> Gamesense Menu -> Navigate to the **LUA** tab
   - Select **`$ [ Nightsense ] Loader.lua`** and click **Load**
   - The NightSense interface will automatically initialize within the LUA tab

---

<div align="center">

*NightSense Project © 2026. Join our [Discord Community](https://discord.gg/kg6udfrA3p) for support*

</div>
