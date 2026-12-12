-- Systems/Weapon_System.lua: pickle releases the next weapon of the selected bay once its doors are open
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check = support.check

local AIM9X   = {level1 = 4, level2 = 4, level3 = 7, level4 = 136}
local AIM120  = {level1 = 4, level2 = 4, level3 = 7, level4 = 106}
local TANK    = {level1 = 1, level2 = 3, level3 = 43, level4 = 104}
local SMOKE   = {level1 = 4, level2 = 15, level3 = 50, level4 = 0}
local NOTHING = {level1 = 0, level2 = 0, level3 = 0, level4 = 0}

-- Zero-based stations, as avSimpleWeaponSystem numbers them (pylon N is station N-1)
local function loadout()
	return {
		[0] = {weapon = AIM9X, count = 1},  -- left side bay
		[1] = {weapon = TANK, count = 1},   -- left wing
		[2] = {weapon = AIM120, count = 1}, [3] = {weapon = AIM120, count = 1}, [4] = {weapon = AIM120, count = 1},
		[5] = {weapon = SMOKE, count = 1},  -- centreline
		[6] = {weapon = AIM120, count = 1}, [7] = {weapon = AIM120, count = 1}, [8] = {weapon = AIM120, count = 1},
		[9] = {weapon = NOTHING, count = 0}, -- right wing, empty
		[10] = {weapon = AIM9X, count = 1}, -- right side bay
	}
end

local function new_aircraft(on_ground)
	local params, args, launched, selected = {}, {}, {}, {}
	local stations = loadout()
	local function stub() return 0 end
	local base_data = setmetatable({
		getNoseLandingGearDown = function() return on_ground and 1 or 0 end,
	}, {__index = function() return stub end})
	local dev = setmetatable({
		listen_command = function() end,
		get_station_info = function(_, i) local s = stations[i]; return {weapon = s.weapon, count = s.count, CLSID = ""} end,
		launch_station = function(_, i)
			launched[#launched + 1] = {station = i, doors = {args[600] or 0, args[601] or 0, args[602] or 0}}
			stations[i].count = stations[i].count - 1
		end,
		select_station = function(_, i) selected[#selected + 1] = i end,
	}, {__index = function() return stub end})
	local env = setmetatable({}, {__index = function(_, k) local v = _G[k]; if v ~= nil then return v end; return stub end})
	env.LockOn_Options = {script_path = root .. "/", init_conditions = {birth_place = "GROUND_HOT"}}
	env.dofile = function(path) local f = assert(loadfile(path)); setfenv(f, env); f() end
	env.get_base_data = function() return base_data end
	env.get_param_handle = function(name) return {get = function() return params[name] or 0 end, set = function(_, v) params[name] = v end} end
	env.GetSelf = function() return dev end
	env.get_aircraft_draw_argument_value = function(a) return args[a] or 0 end
	env.set_aircraft_draw_argument_value = function(a, v) args[a] = v end
	env.get_aircraft_property = function() return 1 end
	env.dispatch_action = function() end
	local f = assert(loadfile(root .. "/Systems/Weapon_System.lua")); setfenv(f, env); f()
	env.post_initialize()
	params.MAIN_POWER, params.BAY_STATION = 1, 2
	local aircraft = {env = env, params = params, args = args, launched = launched, selected = selected}
	function aircraft.run(n) for _ = 1, n do env.update() end end
	function aircraft.pickle() env.SetCommand(10026, 1); env.SetCommand(10026, 1) end -- binding sends press and release
	-- The cockpit switch command sets the position (see test_master_arm.lua); a ground start begins SAFE
	function aircraft.arm() env.SetCommand(3001, 1) end
	function aircraft.bay(b) params.BAY_STATION = b; aircraft.run(1) end
	return aircraft
end

local function stations_launched(a) local out = {} for _, l in ipairs(a.launched) do out[#out + 1] = l.station end return table.concat(out, ",") end

do local a = new_aircraft(false)
	a.pickle(); a.run(100)
	check(#a.launched == 0, "nothing released with master arm off")
	a.arm()
	a.bay(1)
	check(a.selected[#a.selected] == 0, "left side bay AIM-9X selected for its seeker")
	check(a.params.HUD_IR_SEEKER == 1, "HUD shows the IR seeker with a side bay AIM-9 selected")

	a.pickle(); a.run(100)
	check(stations_launched(a) == "0", "a tapped pickle releases one missile from the left side bay: " .. stations_launched(a))
	check(a.launched[1] and a.launched[1].doors[2] >= 0.9, "only once the left side bay doors are open")
	check((a.args[601] or 0) <= 0.05, "doors close again after release")
	a.pickle(); a.run(100)
	check(#a.launched == 1, "the left wing fuel tank is never released")

	a.bay(2)
	check(a.params.HUD_IR_SEEKER == 0, "no IR seeker with the main bay selected")
	for _ = 1, 6 do a.pickle(); a.run(100) end
	check(stations_launched(a) == "0,2,8,3,7,4,6", "main bay alternates left and right, never the centreline smoke: " .. stations_launched(a))
	check(a.launched[2] and a.launched[2].doors[1] >= 0.9, "main bay releases wait for the main bay doors")
	a.pickle(); a.run(100)
	check(#a.launched == 7, "empty main bay: pickle does nothing more")

	a.bay(3)
	a.env.SetCommand(350, 1); a.env.SetCommand(351, 1); a.run(100) -- stock "weapon release" binding
	check(stations_launched(a):sub(-2) == "10", "stock weapon release binding works too, right side bay")
end

do local a = new_aircraft(true)
	a.arm(); a.bay(2)
	a.pickle(); a.run(100)
	check(#a.launched == 0, "nothing released on the ground")
end

do local a = new_aircraft(false)
	a.arm(); a.bay(4)
	for _ = 1, 9 do a.pickle(); a.run(100) end
	check(stations_launched(a) == "2,8,3,7,4,6,0,10", "all bays: main bay first, then side bays: " .. stations_launched(a))
end

support.finish()
