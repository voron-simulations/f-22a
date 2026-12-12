-- Systems/Weapon_System.lua: the gun trigger hands fire/cease-fire to avSimpleWeaponSystem
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check = support.check

local params, listened, dispatched = {}, {}, {}
local function stub() return 0 end
local base_data = setmetatable({}, {__index = function() return stub end})
local dev = setmetatable({listen_command = function(_, c) if c ~= nil then listened[c] = true end end}, {__index = function() return stub end})
local env = setmetatable({}, {__index = function(_, k) local v = _G[k]; if v ~= nil then return v end; return stub end})
env.LockOn_Options = {script_path = root .. "/", init_conditions = {birth_place = "GROUND_HOT"}}
env.dofile = function(path) local f = assert(loadfile(path)); setfenv(f, env); f() end
env.get_base_data = function() return base_data end
env.get_param_handle = function(name) return {get = function() return params[name] or 0 end, set = function(_, v) params[name] = v end} end
env.GetSelf = function() return dev end
env.dispatch_action = function(_, c) dispatched[#dispatched + 1] = c end
local f = assert(loadfile(root .. "/Systems/Weapon_System.lua")); setfenv(f, env); f()
env.post_initialize()
params.MAIN_POWER = 1

local function count(c) local n = 0; for _, d in ipairs(dispatched) do if d == c then n = n + 1 end end; return n end
local function run(n) for _ = 1, n do env.update() end end
-- The cockpit switch command sets the position (see test_master_arm.lua); a ground start begins SAFE
local MASTER_ARM_SWITCH = 3001

check(not listened[84] and not listened[85], "weapon system leaves the stock fire commands (84/85) to avSimpleWeaponSystem")

env.SetCommand(MASTER_ARM_SWITCH, 1)    -- master arm on
env.SetCommand(10022, 1); run(50)        -- second detent held for 50 updates
check(count(84) == 1, "one fire command per trigger pull, got " .. count(84))
env.SetCommand(10022, 1); run(5)         -- second detent released
check(count(85) == 1, "one cease-fire command on release, got " .. count(85))

dispatched = {}
env.SetCommand(10022, 1); run(5); env.SetCommand(MASTER_ARM_SWITCH, 0); run(5) -- master arm off mid-burst
check(count(84) == 1 and count(85) == 1, "master arm off stops the gun")
env.SetCommand(10022, 1); run(5)
check(count(84) == 1, "no fire with master arm off")

support.finish()
