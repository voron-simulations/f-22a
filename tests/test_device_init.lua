-- device_init.lua: our RWR device is registered while the F-15C avionics (FC3) stay loaded
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check = support.check

local env = setmetatable({}, {__index = _G})
env.LockOn_Options = {script_path = root .. "/", common_script_path = "COMMON/"}
env.mount_vfs_texture_archives = function() end
env.dofile = function(path)
	if path:sub(1, #"COMMON/") == "COMMON/" then return end -- DCS's own scripts
	local f = assert(loadfile(path)); setfenv(f, env); f()
end
env.dofile(root .. "/device_init.lua")

local function has(list, value)
	for _, v in ipairs(list) do if v == value then return true end end
	return false
end

check(has(env.attributes, "support_for_cws"), "F-15C avionics still requested (support_for_cws)")
local rwr = env.creators[env.devices.RWR]
check(rwr ~= nil and rwr[1] == "avSimpleRWR", "RWR device is an avSimpleRWR")
check(rwr ~= nil and rwr[2]:find("Systems/RWR.lua", 1, true) ~= nil, "RWR device runs Systems/RWR.lua")
local ids = {}
local unique = true
for name, id in pairs(env.devices) do
	if ids[id] then unique = false end
	ids[id] = name
end
check(unique, "device ids are unique")

support.finish()
