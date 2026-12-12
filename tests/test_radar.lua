-- Systems/Radar.lua (avSimpleRadar) and the picture it draws on the PMFD RADAR page
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check, near, dcs_elements = support.check, support.near, support.dcs_elements

local NM = 1852
local RADAR_ON_OFF, ZOOM_IN, ZOOM_OUT = 86, 103, 104
local HIDDEN, UNKNOWN, FRIENDLY = 0, 1, 2

---------------------------------------------------------------- avSimpleRadar device
local params, listened = {}, {}
local power, power_calls = false, 0
local dev = {
	listen_command = function(_, c) listened[c] = true end,
	set_power      = function(_, on) power = on; power_calls = power_calls + 1 end,
	get_power      = function() return power end,
}
local env = setmetatable({}, {__index = _G})
env.LockOn_Options = {script_path = root .. "/"}
env.get_param_handle = function(name) return {get = function() return params[name] or 0 end, set = function(_, v) params[name] = v end} end
env.GetSelf = function() return dev end
local activity
env.make_default_activity = function(dt) activity = dt end
local logged = {}
env.log = {INFO = "INFO", write = function(_, _, message) logged[#logged + 1] = message end}
local function logged_matching(pattern)
	for _, message in ipairs(logged) do if message:find(pattern) then return true end end
	return false
end
local f = assert(loadfile(root .. "/Systems/Radar.lua")); setfenv(f, env); f()

local p = env.perfomance -- sic: avSimpleRadar's spelling
check(type(p) == "table" and env.device_timer_dt > 0, "avSimpleRadar config globals present")
check(activity == env.device_timer_dt, "update() started at the device timer's rate")
check(p.scan_volume_azimuth >= 2 * math.pi - 1e-6 and p.tracking_azimuth[1] <= -math.pi + 1e-6 and p.tracking_azimuth[2] >= math.pi - 1e-6,
	"all-seeing: scans and tracks all the way round")
check(p.scan_volume_elevation >= math.pi - 1e-6 and p.scan_beam >= p.scan_volume_elevation - 1e-6,
	"all-seeing: straight up to straight down, in one sweep")
check(p.max_available_distance >= 1000 * 1000, "all-seeing: detection range of a big target past 1000 km")
local clutter = p.ground_clutter
local quiet = true
for _, kind in ipairs({"sea", "land", "artificial"}) do
	for _, v in ipairs(clutter[kind]) do quiet = quiet and v == 0 end
end
check(quiet, "no ground clutter returns")

env.post_initialize()
check(listened[RADAR_ON_OFF] and listened[ZOOM_IN] and listened[ZOOM_OUT], "listens to Radar On/Off and display zoom")
check(params.RADAR_PITCH_BANK_STABILIZATION == 1 and params.RADAR_PITCH_STABILIZATION == 1 and params.RADAR_BANK_STABILIZATION == 1,
	"scan stabilised to the horizon, so the picture stays level when manoeuvring")
check(params.IFF_INTERROGATOR_STATUS == 1, "IFF on, so friendlies are marked")

local function slot(i, field) return string.format("RADAR_CONTACT_%02d_", i) .. field end
local function ret(i, az, el, range, age, friendly)
	params[slot(i, "AZIMUTH")], params[slot(i, "ELEVATION")], params[slot(i, "RANGE")] = az, el, range
	params[slot(i, "TIME")], params[slot(i, "FRIENDLY")] = age, friendly or 0
end
local function clear() for i = 1, 900 do params[slot(i, "RANGE")] = nil end end
local function sym(i, k) return params[string.format("RADAR_SYM_%02d_", i) .. k] end
local function shown()
	local list = {}
	for i = 1, 40 do
		if (sym(i, "KIND") or HIDDEN) ~= HIDDEN then list[#list + 1] = {x = sym(i, "X"), y = sym(i, "Y"), kind = sym(i, "KIND")} end
	end
	return list
end

params.MAIN_POWER = 0; env.update()
check(power == false and params.RADAR_PWR == 0, "no main power: radar off")
ret(1, 0, 0, 40 * NM, 0.5)
env.update()
check(#shown() == 0, "nothing drawn with the radar off")

check(logged_matching("^update running") and logged_matching("^set_power%(false%)"), "dcs.log trace: update runs, power asked for")
params.MAIN_POWER = 1; env.update()
check(power == true and params.RADAR_PWR == 1, "main power: radar transmits")
check(logged_matching("^set_power%(true%)") and logged_matching("^get_power gives boolean true"), "dcs.log trace: what avSimpleRadar reports for power")
local calls = power_calls; env.update()
check(power_calls == calls, "power is not set again every update")
check(params.RADAR_RANGE_NM == 80, "starts at 80 NM")

local s = shown()
check(#s == 1 and near(s[1].x, 0) and near(s[1].y, 0.4) and s[1].kind == UNKNOWN, "40 NM dead ahead: halfway up the 80 NM picture, unknown")
clear(); ret(1, math.pi / 2, 0, 20 * NM, 0.5); env.update(); s = shown()
check(#s == 1 and near(s[1].x, 0.2) and near(s[1].y, 0), "positive azimuth plots to the right (sense to check in flight)")
clear(); ret(1, math.pi, 0, 20 * NM, 0.5); env.update(); s = shown()
check(#s == 1 and near(s[1].x, 0) and near(s[1].y, -0.2), "behind plots below own-ship: the whole circle is covered")
clear(); ret(1, 0, math.rad(60), 40 * NM, 0.5); env.update(); s = shown()
check(#s == 1 and near(s[1].y, 0.2), "plan view: a high target plots at its ground distance")
clear(); ret(1, 0, 0, 81 * NM, 0.5); env.update()
check(#shown() == 0, "past the range scale: not drawn")
clear(); ret(1, 0, 0, 40 * NM, 30); env.update()
check(#shown() == 0, "a stale return is dropped")
clear(); ret(1, 0, 0, 40 * NM, -1); env.update()
check(#shown() == 0, "a return timed -1 is dropped: seen in DCS on returns that had stopped updating")
clear(); ret(1, 0, 0, 40 * NM, 0.5, 1); env.update(); s = shown()
check(#s == 1 and s[1].kind == FRIENDLY, "IFF friendly")

-- One aircraft gives a return on every pass of the beam; they must not draw as a formation
clear()
ret(1, 0, 0, 40 * NM, 0.2)
ret(2, 0, 0, 40 * NM - 300, 1.2)        -- same aircraft, a second earlier
ret(3, math.rad(0.3), 0, 40 * NM, 0.6)  -- same aircraft, the other edge of the beam
ret(4, 0, 0, 30 * NM, 0.4)              -- another aircraft 10 NM nearer
ret(7, math.rad(-20), 0, 40 * NM, 0.3)  -- slots need not be consecutive
env.update(); s = shown()
check(#s == 3, "returns of one aircraft merge into one track, separate aircraft stay apart: " .. #s)
local freshest = false
for _, t in ipairs(s) do if near(t.y, 0.4) and near(t.x, 0) then freshest = true end end
check(freshest, "a track sits at its freshest return")

clear()
for i = 1, 40 do ret(i, 0, 0, i * NM, 0.5) end -- 40 aircraft 1 NM apart
env.update(); s = shown()
check(#s == 32 and sym(33, "KIND") == nil, "at most 32 tracks drawn")
local nearest = true
for _, t in ipairs(s) do nearest = nearest and t.y <= 32 / 80 * 0.8 + 1e-6 end
check(nearest, "the nearest tracks win the slots")

-- Range scale: Display Zoom In/Out, as the PMFD range arrows send them
clear(); ret(1, 0, 0, 40 * NM, 0.5)
env.SetCommand(ZOOM_IN, 1); env.update(); s = shown()
check(params.RADAR_RANGE_NM == 40 and #s == 1 and near(s[1].y, 0.8), "zoom in: 40 NM, the same target at the edge")
for _ = 1, 10 do env.SetCommand(ZOOM_IN, 1) end; env.update()
check(params.RADAR_RANGE_NM == 10, "zoom in stops at 10 NM")
for _ = 1, 10 do env.SetCommand(ZOOM_OUT, 1) end; env.update()
check(params.RADAR_RANGE_NM == 320, "zoom out stops at 320 NM")

env.SetCommand(RADAR_ON_OFF, 1); env.update()
check(power == false and params.RADAR_PWR == 0 and #shown() == 0, "Radar On/Off switches it off")
env.SetCommand(RADAR_ON_OFF, 1); env.update()
check(power == true and params.RADAR_PWR == 1, "and on again")
dev.get_power = function() return nil end; env.update()
check(params.RADAR_PWR == 1 and #shown() == 1, "the page follows what was asked for, whatever get_power gives")
check(logged_matching("^get_power gives nil nil"), "an unexpected get_power goes to dcs.log")
dev.get_power = nil; env.update()
check(params.RADAR_PWR == 1 and logged_matching("^get_power gives error"), "a missing get_power is logged, not fatal")
for _ = 1, 100 do env.update() end
check(logged_matching("^mode %d+, %d+ returns, 1 fresh, 1 tracks") and logged_matching("^a return: azimuth 0%.000"),
	"every 10 s dcs.log gets what the radar detects")

---------------------------------------------------------------- avSimpleElectricSystem: the buses avSimpleRadar needs
local switched, bus_log = {}, {}
local eenv = setmetatable({}, {__index = _G})
eenv.GetSelf = function()
	return setmetatable({}, {__index = function(_, name)
		if name:find("^get_") then return function() return 28 end end
		return function(_, on) switched[name] = on end
	end})
end
eenv.make_default_activity = function() end
eenv.log = {INFO = "INFO", write = function(_, _, message) bus_log[#bus_log + 1] = message end}
local g = assert(loadfile(root .. "/Systems/Simple_Electric_System.lua")); setfenv(g, eenv); g()
eenv.post_initialize()
check(switched.AC_Generator_1_on == true and switched.AC_Generator_2_on == true and switched.DC_Battery_on == true,
	"AC generators and DC battery on from the start")
eenv.update(); eenv.update()
check(#bus_log == 1 and bus_log[1] == "buses AC 28/28 DC 28/28", "bus voltages traced to dcs.log once, until they change")

---------------------------------------------------------------- PMFD_System leaves the radar's params alone
do
	local pparams = {RADAR_MODE = 3, RADAR_PWR = 1}
	local function stub() return 0 end
	local penv = setmetatable({}, {__index = function(_, k) local v = _G[k]; if v ~= nil then return v end; return stub end})
	penv.LockOn_Options = {script_path = root .. "/", init_conditions = {birth_place = "AIR_HOT"}}
	penv.dofile = function(path) local h = assert(loadfile(path)); setfenv(h, penv); h() end
	penv.get_base_data = function() return setmetatable({}, {__index = function() return stub end}) end
	penv.get_param_handle = function(name) return {get = function() return pparams[name] or 0 end, set = function(_, v) pparams[name] = v end} end
	penv.GetSelf = function() return setmetatable({}, {__index = function() return stub end}) end
	local h = assert(loadfile(root .. "/Systems/PMFD_System.lua")); setfenv(h, penv); h()
	penv.post_initialize()
	pparams.MAIN_POWER = 1
	penv.update()
	check(pparams.RADAR_MODE == 3 and pparams.RADAR_PWR == 1, "PMFD_System does not overwrite RADAR_MODE (avSimpleRadar's) or RADAR_PWR (Radar.lua's)")
end

---------------------------------------------------------------- PMFD RADAR page
local CreateElement, Add, elements = dcs_elements()
local penv = setmetatable({}, {__index = function(_, k) local v = _G[k]; if v ~= nil then return v end; return function() return {} end end})
penv.LockOn_Options = {script_path = root .. "/", common_script_path = "COMMON/"}
penv.dofile = function() end -- definitions, fonts, materials: DCS and mod globals
penv.h_clip_relations = setmetatable({}, {__index = function(_, k) return k end})
penv.CreateElement, penv.Add = CreateElement, Add
local page = assert(loadfile(root .. "/PMFD_CENTER/radar_page.lua")); setfenv(page, penv); page()

local function has(list, value)
	if type(list) ~= "table" then return false end
	for _, v in ipairs(list) do if v == value then return true end end
	return false
end
local slots, outside, ungated, labels = {}, {}, {}, {}
for _, e in ipairs(elements) do
	local pos = e.init_pos
	if type(pos) == "table" and (math.abs(pos[1] or 0) > 1.5 or math.abs(pos[2] or 0) > 1.5) then
		outside[#outside + 1] = tostring(e.name)
	end
	if type(e.name) == "string" and e.name:find("^radar_") and not has(e.element_params, "PMFD_RDR_PAGE") then
		ungated[#ungated + 1] = e.name
	end
	for i = 1, 40 do
		if has(e.element_params, string.format("RADAR_SYM_%02d_KIND", i)) then slots[i] = (slots[i] or 0) + 1 end
	end
	for _, name in ipairs({"RADAR_RANGE_NM", "RADAR_MODE", "RADAR_PWR"}) do
		if has(e.element_params, name) then labels[name] = true end
	end
end
local all_slots = true
for i = 1, 32 do all_slots = all_slots and slots[i] == 2 end
check(all_slots and slots[33] == nil, "32 track slots, an unknown and a friendly symbol each")
check(#outside == 0, "nothing placed off the screen " .. table.concat(outside, " "))
check(#ungated == 0, "every radar element only draws on the RADAR page " .. table.concat(ungated, " "))
check(labels.RADAR_RANGE_NM and labels.RADAR_MODE and labels.RADAR_PWR, "range scale and radar state shown")

support.finish()
