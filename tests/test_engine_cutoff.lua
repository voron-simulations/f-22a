-- Systems/Engine_System.lua: "Throttle - OFF/IDLE" sets a position like the F-16C's binding:
-- held is OFF, released is IDLE, the same on every kind of start
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check = support.check

local L_CUTOFF, R_CUTOFF = 10028, 10029
local L_START, L_STOP, R_START, R_STOP = 311, 313, 312, 314
local OFF, IDLE = 0, 1 -- value_down and value_up of the binding

local function spawn(birth_place, left_rpm_fraction)
	local params, dispatched = {}, {}
	local rpm = {left = left_rpm_fraction, right = left_rpm_fraction}
	local function stub() return 0 end
	local base_data = setmetatable({
		getEngineLeftRPM  = function() return rpm.left end,
		getEngineRightRPM = function() return rpm.right end,
	}, {__index = function() return stub end})
	local env = setmetatable({}, {__index = function(_, k) local v = _G[k]; if v ~= nil then return v end; return stub end})
	env.LockOn_Options = {script_path = root .. "/", init_conditions = {birth_place = birth_place}}
	env.dofile = function(path) local f = assert(loadfile(path)); setfenv(f, env); f() end
	env.get_base_data = function() return base_data end
	env.get_param_handle = function(name) return {get = function() return params[name] or 0 end, set = function(_, v) params[name] = v end} end
	env.GetSelf = function() return setmetatable({listen_command = function() end}, {__index = function() return stub end}) end
	env.dispatch_action = function(_, command) dispatched[#dispatched + 1] = command end
	local silent = setmetatable({is_playing = function() return false end}, {__index = function() return stub end})
	env.get_clickable_element_reference = function() return {update = function() end} end
	env.create_sound_host = function() return {create_sound = function() return silent end} end
	local f = assert(loadfile(root .. "/Systems/Engine_System.lua")); setfenv(f, env); f()
	env.post_initialize()
	env.update()
	local a = {rpm = rpm}
	function a.send(command, value) dispatched = {}; env.SetCommand(command, value); env.update(); return dispatched end
	function a.lever(side) return params[side .. "_THROTTLE_CUT"] end
	return a
end

local function has(list, value)
	for _, v in ipairs(list) do if v == value then return true end end
	return false
end

do local a = spawn("AIR_HOT", 0.9) -- engines running, levers at IDLE or above
	check(a.lever("L") == 1, "air start: left lever starts at IDLE")
	a.send(2005, 1) -- left throttle to idle: below, OFF/IDLE is refused with it forward
	local sent = a.send(L_CUTOFF, IDLE)
	check(not has(sent, L_STOP) and a.lever("L") == 1, "air start: IDLE when already at IDLE leaves the engine running")
	sent = a.send(L_CUTOFF, OFF)
	check(has(sent, L_STOP) and a.lever("L") == 0, "air start: holding the binding is OFF, the engine stops")
	sent = a.send(L_CUTOFF, IDLE)
	check(has(sent, L_START) and a.lever("L") == 1, "air start: releasing it is IDLE, a windmilling engine relights")
end
do local a = spawn("GROUND_COLD", 0) -- engines off, levers at OFF, no APU
	check(a.lever("L") == 0, "ramp start: left lever starts at OFF")
	local sent = a.send(L_CUTOFF, OFF)
	check(not has(sent, L_START) and not has(sent, L_STOP) and a.lever("L") == 0, "ramp start: holding the binding is OFF, as on an air start (nothing to do)")
	sent = a.send(L_CUTOFF, IDLE)
	check(not has(sent, L_START) and not has(sent, L_STOP) and a.lever("L") == 1, "ramp start: releasing it moves the lever to IDLE; no start without the APU")
	sent = a.send(L_CUTOFF, IDLE)
	check(not has(sent, L_START) and not has(sent, L_STOP) and a.lever("L") == 1, "a repeated IDLE changes nothing")
	sent = a.send(L_CUTOFF, OFF)
	check(has(sent, L_STOP) and a.lever("L") == 0, "ramp start: OFF from IDLE stops")
end
do local a = spawn("GROUND_HOT", 0.7)
	local sent = a.send(R_CUTOFF, OFF)
	check(has(sent, R_STOP) and a.lever("R") == 0 and a.lever("L") == 1, "right binding works the same, and only on the right engine")
end

-- The lever only reaches OFF/IDLE with the throttle within 5% of idle. Throttle commands as RAPTOR.cpp takes them:
-- axes run 1 (idle) to -1 (max), keyboard commands step 0.75% of the travel.
local AXIS_BOTH, AXIS_L, AXIS_R = 2004, 2005, 2006
local KEY_L_UP, KEY_L_DOWN, KEY_BOTH_UP, KEY_BOTH_DOWN = 161, 162, 1032, 1033
local function axis(fraction) return 1 - 2 * fraction end

do local a = spawn("AIR_HOT", 0.9) -- the EFM flies an air start at 70% until the throttle moves
	local sent = a.send(L_CUTOFF, OFF)
	check(not has(sent, L_STOP) and a.lever("L") == 1, "air start: OFF refused at 70% throttle")
	a.send(AXIS_L, axis(0.06))
	sent = a.send(L_CUTOFF, OFF)
	check(not has(sent, L_STOP) and a.lever("L") == 1, "OFF refused at 6% throttle")
	a.send(AXIS_L, axis(0.04))
	sent = a.send(L_CUTOFF, OFF)
	check(has(sent, L_STOP) and a.lever("L") == 0, "OFF accepted at 4% throttle")
	a.send(AXIS_L, axis(0.5))
	sent = a.send(L_CUTOFF, IDLE)
	check(not has(sent, L_START) and a.lever("L") == 0, "IDLE refused with the throttle forward: the lever stays at OFF")
	a.send(AXIS_L, axis(0))
	sent = a.send(L_CUTOFF, IDLE)
	check(has(sent, L_START) and a.lever("L") == 1, "IDLE accepted once the throttle is back at idle")
end
do local a = spawn("GROUND_HOT", 0.7)
	a.send(AXIS_BOTH, axis(0.3))
	local sent = a.send(R_CUTOFF, OFF)
	check(not has(sent, R_STOP) and a.lever("R") == 1, "the common throttle axis moves the right throttle")
	a.send(AXIS_R, axis(0))
	sent = a.send(R_CUTOFF, OFF)
	check(has(sent, R_STOP) and a.lever("R") == 0, "right OFF/IDLE follows the right throttle only")
	sent = a.send(L_CUTOFF, OFF)
	check(not has(sent, L_STOP) and a.lever("L") == 1, "left throttle still forward: left OFF refused")
end
do local a = spawn("GROUND_HOT", 0.7)
	for _ = 1, 7 do a.send(KEY_L_UP, 1) end -- 5.25%
	local sent = a.send(L_CUTOFF, OFF)
	check(not has(sent, L_STOP), "keyboard throttle: OFF refused past 5%")
	a.send(KEY_L_DOWN, 1)                     -- 4.5%
	sent = a.send(L_CUTOFF, OFF)
	check(has(sent, L_STOP), "keyboard throttle: OFF accepted back within 5%")
	for _ = 1, 7 do a.send(KEY_BOTH_UP, 1) end
	sent = a.send(R_CUTOFF, OFF)
	check(not has(sent, R_STOP), "keyboard throttle for both engines moves the right throttle")
	for _ = 1, 200 do a.send(KEY_BOTH_DOWN, 1) end -- held well past idle, which must not bank travel below it
	a.send(KEY_BOTH_UP, 1)
	sent = a.send(R_CUTOFF, OFF)
	check(has(sent, R_STOP), "keyboard throttle stops at idle")
end

---------------------------------------------------------------- Input/F-22A bindings
for _, kind in ipairs({"joystick", "keyboard"}) do
	-- Same stand-ins for DCS's input API as test_input.lua
	local env = setmetatable({}, {__index = function(_, k)
		if type(k) == "string" and k:find("^iCommand") then return 1000000 + #k end
		return _G[k]
	end})
	env._ = function(s) return s end
	env.external_profile = function() return {keyCommands = {}, axisCommands = {}} end
	env.join = function(to, from) for _, v in ipairs(from) do table.insert(to, v) end return to end
	env.ignore_features = function() end
	local f = assert(loadfile(root .. "/../../Input/F-22A/" .. kind .. "/default.lua")); setfenv(f, env)
	local profile = f()
	local found = {}
	for _, binding in ipairs(profile.keyCommands or {}) do
		if binding.down == L_CUTOFF or binding.down == R_CUTOFF then
			found[#found + 1] = binding
		end
	end
	local ok = #found == 2
	for _, b in ipairs(found) do
		ok = ok and b.up == b.down and b.value_down == OFF and b.value_up == IDLE
	end
	check(ok, kind .. ": both OFF/IDLE bindings send OFF when pressed and IDLE when released")
end

support.finish()
