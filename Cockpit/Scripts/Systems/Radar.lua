--[[
    Grinnelli Designs F-22A Raptor
    Copyright (C) 2026, Oleg V. Kozlyuk

    This program is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this program.  If not, see https://www.gnu.org/licenses.
--]]

-- Radar. avSimpleRadar does the detecting and publishes every return as RADAR_CONTACT_xx_*; this script
-- powers it and turns the returns into tracks, drawn as a plan view by PMFD_CENTER/radar_page.lua.
-- For now an all-seeing eye: the whole sphere around the jet, out past any range that matters.
-- It only transmits with Systems/Simple_Electric_System.lua's buses live.

-- avSimpleRadar reads these globals when the device is created
device_timer_dt = 0.1
-- The radar example on the ED forum starts update() this way; device_timer_dt alone may not
make_default_activity(device_timer_dt)

perfomance = { -- sic: avSimpleRadar's spelling
	-- Stabilisation keeps the scan level with the horizon at any attitude
	roll_compensation_limits  = {-math.pi, math.pi},
	pitch_compensation_limits = {-math.pi / 2, math.pi / 2},

	tracking_azimuth   = {-math.pi, math.pi},
	tracking_elevation = {-math.pi / 2, math.pi / 2},

	scan_volume_azimuth   = 2 * math.pi,
	scan_volume_elevation = math.pi,
	-- A beam as tall as the volume sweeps it in one line, and this wide it cannot step past a target
	-- between two updates at scan_speed
	scan_beam  = math.pi,
	scan_speed = 2 * math.pi,

	-- Detection range for a target of 100 m2 or more; avSimpleRadar sees smaller ones nearer
	max_available_distance = 2000 * 1000,
	dead_zone              = 100,

	ground_clutter = { -- spot RCS = A + B * random + C * random: none, the picture is for aircraft
		sea          = {0, 0, 0},
		land         = {0, 0, 0},
		artificial   = {0, 0, 0},
		rays_density = 0.01,
		max_distance = 1852,
	},
}

-- avSimpleRadar's cursor (TDC) settings, not used until the radar can lock
range_scale           = 320 * 1852
TDC_range_carret_size = 5000

local METRES_PER_NM = 1852

-- Names as in command_defs.lua
local PlaneRadarOnOff = 86
local PlaneZoomIn     = 103
local PlaneZoomOut    = 104

-- avSimpleRadar numbers its returns from RADAR_CONTACT_01_ up; the radar example on the ED forum reads this many
local MAX_RETURNS = 900
-- Older returns only repeat where an aircraft was; avSimpleRadar keeps them longer than is useful
local FRESH_S = 3

-- Returns closer than this are one aircraft. Older returns are let further away, as far as two aircraft
-- closing head-on could have moved since.
local MERGE_M     = 500
local CLOSURE_MPS = 700

local MAX_TRACKS      = 32  -- must match RADAR_PICTURE_MAX_TRACKS in PMFD_CENTER/radar_page.lua
local PICTURE_RADIUS  = 0.8 -- page units of the full range scale: the page's outer ring
local RANGE_SCALES_NM = {10, 20, 40, 80, 160, 320}
local DEFAULT_SCALE   = 4

-- RADAR_SYM_xx_KIND, what the page draws in the slot
local KIND_HIDDEN, KIND_UNKNOWN, KIND_FRIENDLY = 0, 1, 2

local dev = GetSelf()

local MAIN_POWER     = get_param_handle("MAIN_POWER")
local RADAR_PWR      = get_param_handle("RADAR_PWR")
local RADAR_RANGE_NM = get_param_handle("RADAR_RANGE_NM")

local function handles(prefix, names)
	local result = {}
	for key, suffix in pairs(names) do
		result[key] = get_param_handle(prefix .. suffix)
	end
	return result
end

local returns, symbols = {}, {}
for i = 1, MAX_RETURNS do
	returns[i] = handles(string.format("RADAR_CONTACT_%02d_", i),
		{azimuth = "AZIMUTH", elevation = "ELEVATION", range = "RANGE", age = "TIME", friendly = "FRIENDLY"})
end
for i = 1, MAX_TRACKS do
	symbols[i] = handles(string.format("RADAR_SYM_%02d_", i), {x = "X", y = "Y", kind = "KIND"})
end

local switched_on = true
local scale       = DEFAULT_SCALE

-- Positions in metres from own-ship, levelled: ahead, right, up
local function fresh_returns()
	local list = {}
	for i = 1, MAX_RETURNS do
		local r = returns[i]
		local range = r.range:get()
		local age = r.age:get()
		-- In DCS returns that had stopped updating read TIME -1, frozen where they were
		if range > 0 and age >= 0 and age <= FRESH_S then
			local azimuth, elevation = r.azimuth:get(), r.elevation:get()
			local ground = range * math.cos(elevation)
			list[#list + 1] = {
				ahead    = ground * math.cos(azimuth),
				right    = ground * math.sin(azimuth),
				up       = range * math.sin(elevation),
				age      = age,
				friendly = r.friendly:get() == 1,
			}
		end
	end
	return list
end

local function distance(a, b)
	local da, dr, du = a.ahead - b.ahead, a.right - b.right, a.up - b.up
	return math.sqrt(da * da + dr * dr + du * du)
end

-- Each track sits at the freshest return of its aircraft
local function fuse(list)
	table.sort(list, function(a, b) return a.age < b.age end)
	local tracks = {}
	for _, r in ipairs(list) do
		local same
		for _, track in ipairs(tracks) do
			if distance(r, track) <= MERGE_M + CLOSURE_MPS * (r.age - track.age) then
				same = track
				break
			end
		end
		if same then
			same.friendly = same.friendly or r.friendly
		else
			tracks[#tracks + 1] = r
		end
	end
	return tracks
end

local function ground_range_sq(track)
	return track.ahead * track.ahead + track.right * track.right
end

local function show(tracks)
	local scale_m = RANGE_SCALES_NM[scale] * METRES_PER_NM
	local in_range = {}
	for _, track in ipairs(tracks) do
		if ground_range_sq(track) <= scale_m * scale_m then
			in_range[#in_range + 1] = track
		end
	end
	table.sort(in_range, function(a, b) return ground_range_sq(a) < ground_range_sq(b) end)
	for i = 1, MAX_TRACKS do
		local track, symbol = in_range[i], symbols[i]
		if track then
			symbol.x:set(track.right / scale_m * PICTURE_RADIUS)
			symbol.y:set(track.ahead / scale_m * PICTURE_RADIUS)
			symbol.kind:set(track.friendly and KIND_FRIENDLY or KIND_UNKNOWN)
		else
			symbol.kind:set(KIND_HIDDEN)
		end
	end
end

function post_initialize()
	dev:listen_command(PlaneRadarOnOff)
	dev:listen_command(PlaneZoomIn)
	dev:listen_command(PlaneZoomOut)

	get_param_handle("RADAR_PITCH_BANK_STABILIZATION"):set(1)
	get_param_handle("RADAR_PITCH_STABILIZATION"):set(1)
	get_param_handle("RADAR_BANK_STABILIZATION"):set(1)
	get_param_handle("IFF_INTERROGATOR_STATUS"):set(1)

	show({})
end

function SetCommand(command, value)
	if command == PlaneRadarOnOff then
		switched_on = not switched_on
	elseif command == PlaneZoomIn then
		scale = math.max(scale - 1, 1)
	elseif command == PlaneZoomOut then
		scale = math.min(scale + 1, #RANGE_SCALES_NM)
	end
end

-- Trace to dcs.log while the radar is being brought up in DCS: that update() runs, what avSimpleRadar
-- reports for its power (get_power is undocumented, hence pcall), and now and then what it detects
local TRACE_EVERY = 100 -- updates, 10 s
local RADAR_MODE = get_param_handle("RADAR_MODE")
local updates, power_text = 0, nil

local function trace(format, ...)
	log.write("F-22A RADAR", log.INFO, string.format(format, ...))
end

local function trace_power()
	local ok, power = pcall(function() return dev:get_power() end)
	local text = ok and (type(power) .. " " .. tostring(power)) or ("error " .. tostring(power))
	if text ~= power_text then
		trace("get_power gives %s", text)
		power_text = text
	end
end

local function trace_picture(fresh, tracks)
	local filled, first = 0, nil
	for i = 1, MAX_RETURNS do
		if returns[i].range:get() > 0 then
			filled = filled + 1
			first = first or returns[i]
		end
	end
	trace("mode %s, %d returns, %d fresh, %d tracks", tostring(RADAR_MODE:get()), filled, #fresh, #tracks)
	if first then
		trace("a return: azimuth %.3f elevation %.3f range %.0f time %.2f friendly %s", first.azimuth:get(),
			first.elevation:get(), first.range:get(), first.age:get(), tostring(first.friendly:get()))
	end
end

local requested -- nil until the first update asks

function update()
	updates = updates + 1
	if updates == 1 then
		trace("update running, MAIN_POWER %s", tostring(MAIN_POWER:get()))
	end
	local wanted = MAIN_POWER:get() == 1 and switched_on
	if wanted ~= requested then
		trace("set_power(%s)", tostring(wanted))
		dev:set_power(wanted)
		requested = wanted
	end
	trace_power()
	RADAR_PWR:set(wanted and 1 or 0)
	RADAR_RANGE_NM:set(RANGE_SCALES_NM[scale])
	local fresh = wanted and fresh_returns() or {}
	local tracks = fuse(fresh)
	if updates % TRACE_EVERY == 0 then
		trace_picture(fresh, tracks)
	end
	show(tracks)
end
