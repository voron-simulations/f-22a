-- device_init.lua and entry.lua: the F-22A flies on its own avionics, without the F-15C's (FC3)
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check = support.check

local function has(list, value)
	for _, v in ipairs(list) do if v == value then return true end end
	return false
end

---------------------------------------------------------------- device_init.lua
local env = setmetatable({}, {__index = _G})
env.LockOn_Options = {script_path = root .. "/", common_script_path = "COMMON/"}
env.mount_vfs_texture_archives = function() end
env.dofile = function(path)
	if path:sub(1, #"COMMON/") == "COMMON/" then return end -- DCS's own scripts
	local f = assert(loadfile(path)); setfenv(f, env); f()
end
env.dofile(root .. "/device_init.lua")

check(not has(env.attributes, "support_for_cws"), "F-15C avionics not requested (no support_for_cws)")
local function creator(name) return env.creators[env.devices[name]] or {} end
check(creator("WEAPON_SYSTEM")[1] == "avSimpleWeaponSystem", "WEAPON_SYSTEM is an avSimpleWeaponSystem (gun, stores, cartridges)")
check(creator("COUNTERMEASURES")[1] == "avLuaDevice", "COUNTERMEASURES is a plain avLuaDevice using WEAPON_SYSTEM's cartridges")
check(creator("RWR")[1] == "avSimpleRWR", "RWR is an avSimpleRWR")
check(creator("RADAR")[1] == "avSimpleRadar", "RADAR is an avSimpleRadar")
check(creator("SIMPLE_ELECTRIC_SYSTEM")[1] == "avSimpleElectricSystem", "an avSimpleElectricSystem, which avSimpleRadar needs to transmit")
check(env.devices.RADAR > env.devices.RWR and env.devices.SIMPLE_ELECTRIC_SYSTEM > env.devices.RWR,
	"new devices come after the existing ones, so clickable ids stay put")
local hud = false
for _, indicator in ipairs(env.indicators) do
	if indicator[2]:find("HUD/init.lua", 1, true) then hud = true end
end
check(hud, "HUD indicator registered")
local ids, unique = {}, true
for name, id in pairs(env.devices) do
	if ids[id] then unique = false end
	ids[id] = name
end
check(unique, "device ids are unique")

---------------------------------------------------------------- entry.lua
local calls, fm = {}, nil
local entry_env = setmetatable({}, {__index = function(_, k)
	local v = _G[k]
	if v ~= nil then return v end
	return function() end -- DCS plugin API not under test
end})
entry_env.current_mod_path = "MOD"
entry_env.dofile = function() end
entry_env._ = function(s) return s end
entry_env.make_flyable = function(_, _, f) calls[#calls + 1] = "make_flyable"; fm = f end
entry_env.MAC_flyable = function(_, _, f) calls[#calls + 1] = "MAC_flyable"; fm = f end
local entry = assert(loadfile(root .. "/../../entry.lua")); setfenv(entry, entry_env); entry()
check(table.concat(calls, ",") == "make_flyable", "entry.lua registers with make_flyable only: " .. table.concat(calls, ","))
check(fm ~= nil and fm.old == nil, "flight model borrows no FC3 avionics (no old = N)")

support.finish()
