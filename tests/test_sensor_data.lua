-- sensor_data.lua: engine RPM in percent, as the systems expect, everything else unchanged
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check = support.check
local function close(a, b) return math.abs(a - b) < 1e-9 end

-- get_base_data() in DCS is userdata exposing functions via its metatable; mimic that with newproxy
local fns = { getEngineLeftRPM = function() return 0.67 end, getEngineRightRPM = function() return 1.1 end, getPitch = function() return 0.25 end }
local base = newproxy(true); getmetatable(base).__index = fns
get_base_data = function() return base end
LockOn_Options = { script_path = root .. "/" }
dofile(root .. "/sensor_data.lua")

local s = get_sensor_data()
check(close(s.getEngineLeftRPM(), 67), "left RPM in percent at idle: " .. s.getEngineLeftRPM())
check(close(s.getEngineRightRPM(), 110), "right RPM in percent at full AB: " .. s.getEngineRightRPM())
check(s.getPitch() == 0.25, "other getters pass through unchanged")
check(s.getEngineLeftRPM() >= 61, "idle RPM clears the generator threshold in Engine_System.lua")
support.finish()
