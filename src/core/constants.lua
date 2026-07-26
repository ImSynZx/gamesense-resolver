local ffi = require("ffi")

ffi.cdef[[
    typedef struct { float x, y; } vec2_t;
    typedef struct { float x, y, z; } vec3_t;
    typedef struct { float m[3][4]; } matrix3x4_t;

    struct animation_state_t {
        char         _pad0[0x60];
        void*        m_pEntity;
        void*        m_pWeapon;
        void*        m_pLastWeapon;
        float        m_flLastUpdateTime;
        int          m_iLastUpdateFrame;
        float        m_flUpdateDelta;
        float        m_flEyeYaw;
        float        m_flEyePitch;
        float        m_flGoalFeetYaw;
        float        m_flCurrentFeetYaw;
        float        m_flTorsoYaw;
        float        m_flLeanVelocity;
        float        m_flLeanAmount;
        char         _pad1[0x4];
        float        m_flFeetCycle;
        float        m_flFeetYawRate;
        char         _pad2[0x4];
        float        m_flDuckAmount;
        float        m_flLandingDuck;
        char         _pad3[0x4];
        vec3_t       m_vecOrigin;
        vec3_t       m_vecLastOrigin;
        vec3_t       m_vecVelocity;
        char         _pad4[0x4];
        float        m_flSpeed2D;
        float        m_flUpVelocity;
        float        m_flSpeedNormalized;
        float        m_flFeetSpeedForwardsOrSideWays;
        float        m_flFeetSpeedUnknown;
        float        m_flTimeSinceStartedMoving;
        float        m_flTimeSinceStoppedMoving;
        bool         m_bOnGround;
        bool         m_bInHitGroundAnimation;
        char         _pad6[0x2];
        float        m_flJumpToFall;
        float        m_flTimeSinceInAir;
        float        m_flLastOriginZ;
        float        m_flHeadHeight;
        float        m_flStopToFullRunningFraction;
        char         _pad7[0x4];
        float        m_flMagicFraction;
        char         _pad8[0x3C];
        float        m_flWorldForce;
        char         _pad9[0x1CA];
        float        m_flMinBodyYaw;
        float        m_flMaxBodyYaw;
    };

    struct animation_layer_t {
        char         _pad0[0x0C];
        uint32_t     m_nOrder;
        uint32_t     m_nSequence;
        float        m_flPrevCycle;
        float        m_flWeight;
        float        m_flWeightDeltaRate;
        float        m_flPlaybackRate;
        float        m_flCycle;
        void*        m_pOwner;
        char         _pad1[0x4];
    };
]]

local ffi_types = {
    anim_state  = ffi.typeof("struct animation_state_t*"),
    anim_layer  = ffi.typeof("struct animation_layer_t*"),
    void_ptr    = ffi.typeof("void*"),
    uintptr_ptr = ffi.typeof("uintptr_t*"),
    ent_list_fn = ffi.typeof("void*(__thiscall*)(void*,int)")
}

local math_abs   = math.abs
local math_min   = math.min
local math_max   = math.max
local math_sqrt  = math.sqrt
local math_floor = math.floor
local math_sin   = math.sin
local math_cos   = math.cos
local math_exp   = math.exp
local math_deg   = math.deg
local math_rad   = math.rad
local math_atan2 = math.atan2 or function(y, x) return math.atan(y, x) end