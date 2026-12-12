-- Systems/navigation.lua and the HSI pages it drives through Systems/MFD_System.lua: steerpoints from the
-- mission route, in place of the F-15C HSI gauges the FC3 avionics used to animate
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check, near = support.check, support.near

local NM = 1852

---------------------------------------------------------------- navigation.lua (pure)
local nav = setmetatable({}, {__index = _G})
local f = assert(loadfile(root .. "/Systems/navigation.lua")); setfenv(f, nav); f()

check(near(nav.nav_true_heading(0), 0) and near(nav.nav_true_heading(math.pi / 2), 270) and near(nav.nav_true_heading(-math.pi / 2), 90),
	"heading as the NAV readout shows it: 360 - getHeading() in degrees")
local origin = {x = 0, z = 0}
check(near(nav.nav_bearing(origin, {x = 10, z = 0}), 0) and near(nav.nav_bearing(origin, {x = 0, z = 10}), 90)
	and near(nav.nav_bearing(origin, {x = -10, z = 0}), 180) and near(nav.nav_bearing(origin, {x = 0, z = -10}), 270),
	"bearing: x is north, z is east")
check(near(nav.nav_distance_nm(origin, {x = 3 * NM, z = 4 * NM}), 5), "distance in nautical miles")

local route = {{x = 100, y = 200, alt = 0, name = "start"}, {x = 300, y = 400, alt = 1000}}
local points = nav.nav_steerpoints(route)
check(#points == 2 and points[1].x == 100 and points[1].z == 200 and points[2].z == 400, "route waypoints: mission y is world z (east)")
check(#nav.nav_steerpoints(nil) == 0 and #nav.nav_steerpoints(0) == 0, "no route, no steerpoints")

local h = nav.nav_hsi(90, 90, 123.4, 45)
check(near(h.compass, 0.75), "heading 090: card turned a quarter, E on top (direction checked in flight)")
check(near(h.bearing_pointer, 0), "steerpoint dead ahead: bearing pointer up")
check(near(nav.nav_hsi(90, 180, 1, 0).bearing_pointer, 0.25), "steerpoint on the right: pointer a quarter turn the other way from the card")
check(near(nav.nav_hsi(0, 45, 1, 45).course_pointer, nav.nav_hsi(0, 45, 1, 45).bearing_pointer), "course arrow and bearing pointer agree when on course")
for _, case in ipairs({{0, 0}, {90, 30}, {200, 350}, {359, 1}}) do
	local hdg, brg = case[1], case[2]
	local v = nav.nav_hsi(hdg, brg, 1, 0)
	check(near((v.compass + brg / 360) % 1, v.bearing_pointer % 1), string.format("pointer sits on the card's %03d at heading %03d", brg, hdg))
end
check(near(h.mile[4], 0) and near(h.mile[3], 0.1) and near(h.mile[2], 0.2) and near(h.mile[1], 0.3), "123.4 NM shows 0123")
check(near(nav.nav_hsi(0, 0, 12345, 0).mile[4], 0.9) and near(nav.nav_hsi(0, 0, 12345, 0).mile[1], 0.9), "range caps at 9999")
check(near(h.course[3], 0) and near(h.course[2], 0.4) and near(h.course[1], 0.5), "course 045 shows 045")
check(near(nav.nav_hsi(0, 0, 1, 359.7).course[3], 0) and near(nav.nav_hsi(0, 0, 1, 359.7).course[1], 0), "course 359.7 rounds to 000")

-- Course 360 into a steerpoint at the origin
local function deviation(north, east)
	local from = {x = north, z = east}
	return nav.nav_hsi(0, nav.nav_bearing(from, origin), 1, 360).deviation
end
check(deviation(-10 * NM, -0.5 * NM) > 0, "inbound, left of course: bar right")
check(deviation(-10 * NM, 0.5 * NM) < 0, "inbound, right of course: bar left")
check(deviation(10 * NM, -0.5 * NM) > 0, "outbound past the steerpoint, left of course: still bar right")
check(near(deviation(-10 * NM, -5 * NM), 1), "full deflection beyond 10 degrees")
check(near(deviation(-10 * NM, 0), 0), "on course: centred")

---------------------------------------------------------------- MFD_System drives the HSI
local params, dispatched = {}, {}
local position = {x = 0, y = 1000, z = 0}
local heading = 0
local function stub() return 0 end
local base_data = setmetatable({
	getSelfCoordinates = function() return position.x, position.y, position.z end,
	getHeading = function() return heading end,
}, {__index = function() return stub end})
local env = setmetatable({}, {__index = function(_, k) local v = _G[k]; if v ~= nil then return v end; return stub end})
env.LockOn_Options = {script_path = root .. "/", init_conditions = {birth_place = "AIR_HOT"}}
env.dofile = function(path) local g = assert(loadfile(path)); setfenv(g, env); g() end
env.get_base_data = function() return base_data end
env.get_param_handle = function(name) return {get = function() return params[name] or 0 end, set = function(_, v) params[name] = v end} end
local listened = {}
env.GetSelf = function() return setmetatable({listen_command = function(_, c) listened[c] = true end}, {__index = function() return stub end}) end
env.dispatch_action = function(_, c) dispatched[#dispatched + 1] = c end
env.get_mission_route = function()
	return {
		{x = 0, y = 0, alt = 0},           -- 1: start
		{x = 10 * NM, y = 0, alt = 3000},  -- 2: 10 NM north
		{x = 10 * NM, y = 10 * NM, alt = 3000}, -- 3: then 10 NM east
	}
end
local g = assert(loadfile(root .. "/Systems/MFD_System.lua")); setfenv(g, env); g()
env.post_initialize()
params.MAIN_POWER = 1
env.update()

local NEXT, PREV = 102, 1315
check(listened[NEXT] and listened[PREV], "MFD system takes the steerpoint commands the ICP and HSI OSBs send")
check(near(params.MILE_2, 0.1) and near(params.MILE_1, 0), "starts on steerpoint 2: 10 NM")
check(near(params.HSI_WP_POINTER, 0) and near(params.HSI_COMPASS, 0), "heading north, steerpoint ahead")
heading = -math.pi / 2 -- 090
env.update()
check(near(params.HSI_COMPASS, 0.75) and near(params.HSI_WP_POINTER, 0.75), "heading 090: card and pointer turn together, pointer shows 000 on the card")
env.SetCommand(NEXT, 1); env.update()
check(near(params.COURSE_2, 0.9) and near(params.COURSE_1, 0), "steerpoint 3: course 090 along the leg from steerpoint 2")
check(near(params.MILE_2, 0.1) and near(params.MILE_1, 0.4), "steerpoint 3: 14 NM")
env.SetCommand(NEXT, 1); env.update()
check(near(params.MILE_1, 0) and near(params.MILE_2, 0), "past the last steerpoint wraps to 1, under the aircraft")
env.SetCommand(PREV, 1); env.update()
check(near(params.COURSE_2, 0.9), "previous goes back to steerpoint 3")
check(params.ILS_FLAG == 0 and params.ILS_NAV == 0, "ILS stays off: NAV mode, no warning flag")

---------------------------------------------------------------- HSI pages: every element on the screen
for _, mfd in ipairs({"MFD_LEFT", "MFD_CENTER", "MFD_RIGHT"}) do
	local CreateElement, Add, elements = support.dcs_elements()
	local penv = setmetatable({}, {__index = function(_, k) local v = _G[k]; if v ~= nil then return v end; return function() return {} end end})
	penv.LockOn_Options = {script_path = root .. "/", common_script_path = "COMMON/"}
	penv.dofile = function() end -- definitions, fonts, materials: DCS and mod globals
	penv.h_clip_relations = setmetatable({}, {__index = function(_, k) return k end})
	penv.CreateElement, penv.Add = CreateElement, Add
	local page = assert(loadfile(root .. "/" .. mfd .. "/hsi_page.lua")); setfenv(page, penv); page()
	local outside = {}
	for _, e in ipairs(elements) do
		local pos = e.init_pos
		if type(pos) == "table" and (math.abs(pos[1] or 0) > 1.5 or math.abs(pos[2] or 0) > 1.5) then
			outside[#outside + 1] = tostring(e.name) .. "=" .. tostring(e.value)
		end
	end
	check(#elements > 50 and #outside == 0, mfd .. ": no HSI element placed off the screen " .. table.concat(outside, " "))
end

support.finish()
