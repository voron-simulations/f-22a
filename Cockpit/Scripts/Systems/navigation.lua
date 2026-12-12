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

-- Steerpoint navigation for the HSI pages, for Systems/MFD_System.lua. The F-15C avionics used to
-- animate HSI gauge arguments that the pages read; without them the HSI is computed here from the
-- mission route (get_mission_route) and get_base_data().
-- Positions are world metres: x north, z east. Angles are degrees, true, clockwise from north.

local METRES_PER_NM = 1852

-- Which way the HSI symbols turn for a given value: the pages rotate them by -2*pi per unit, which turns
-- the card so the heading is on top when the value is heading/360. If the card turns the wrong way in
-- the cockpit, flipping this flips the card, the bearing pointer and the course arrow together.
local TURN = 1

-- Course deviation at which the bar is fully deflected, like a VOR CDI
local FULL_SCALE_DEG = 10

local MAX_RANGE_NM = 9999

local function wrap360(deg)
	return deg % 360
end

-- (-180, 180]: how far b is clockwise of a
local function difference(a, b)
	local d = (b - a) % 360
	return d > 180 and d - 360 or d
end

local function clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
end

-- get_base_data().getHeading() is radians, counter-clockwise; the NAV readout already shows it this way
function nav_true_heading(get_heading)
	return wrap360(360 - math.deg(get_heading))
end

function nav_bearing(from, to)
	return wrap360(math.deg(math.atan2(to.z - from.z, to.x - from.x)))
end

function nav_distance_nm(from, to)
	local dn, de = to.x - from.x, to.z - from.z
	return math.sqrt(dn * dn + de * de) / METRES_PER_NM
end

-- get_mission_route() waypoints are mission coordinates, where y is east (world z). Anything but a
-- list (a flight without a route) gives no steerpoints.
function nav_steerpoints(route)
	local points = {}
	if type(route) ~= "table" then
		return points
	end
	for i, waypoint in ipairs(route) do
		points[i] = {x = waypoint.x, z = waypoint.y, alt = waypoint.alt, name = waypoint.name}
	end
	return points
end

-- Decimal digits of a whole number, least significant first, each as the tenths the pages expect (7 -> 0.7)
local function digits(number, count)
	local result = {}
	for i = 1, count do
		result[i] = (math.floor(number / 10 ^ (i - 1)) % 10) / 10
	end
	return result
end

-- Values for the HSI page params: card, pointers and the bar as the pages use them, plus range and course digits
function nav_hsi(heading, bearing, distance_nm, course)
	local off_course = difference(course, bearing)
	-- Past the steerpoint the bearing swings behind; measure from the reciprocal so the bar keeps its sense
	local from = math.abs(off_course) > 90
	if from then
		off_course = -difference(course + 180, bearing)
	end
	return {
		compass         = (TURN * heading / 360) % 1,
		bearing_pointer = (TURN * (heading - bearing) / 360) % 1,
		course_pointer  = (TURN * (heading - course) / 360) % 1,
		deviation       = clamp(off_course / FULL_SCALE_DEG, -1, 1),
		mile            = digits(math.min(math.floor(distance_nm + 0.5), MAX_RANGE_NM), 4),
		course          = digits(math.floor(wrap360(course) + 0.5) % 360, 3),
	}
end
