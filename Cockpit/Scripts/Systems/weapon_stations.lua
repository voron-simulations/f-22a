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

-- Which station a bay selection releases next, for Systems/Weapon_System.lua.
-- Stations are avSimpleWeaponSystem's zero-based numbers: pylon N in F-22A.lua is station N-1.

-- BAY_STATION values, set by the bay selection in Systems/MFD_System.lua
BAY_LEFT, BAY_CENTER, BAY_RIGHT, BAY_ALL = 1, 2, 3, 4

-- Release order per selection. The main bay alternates sides to keep the load balanced; side bays
-- empty before the wing pylon on the same side. Station 5 (centreline smoke/IRST) is never released.
local RELEASE_ORDER = {
	[BAY_LEFT]   = {0, 1},
	[BAY_CENTER] = {2, 8, 3, 7, 4, 6},
	[BAY_RIGHT]  = {10, 9},
	[BAY_ALL]    = {2, 8, 3, 7, 4, 6, 0, 10, 1, 9},
}

-- Weapon bay door draw argument per station; wing pylons have none
local DOOR_ARG = {[0] = 601, [2] = 600, [3] = 600, [4] = 600, [6] = 600, [7] = 600, [8] = 600, [10] = 602}

-- wsTypes.lua: wsType_Weapon, and the weapon kinds a pickle releases (not tanks, smoke or pods)
local WS_WEAPON = 4
local WS_MISSILE, WS_BOMB, WS_ROCKET = 4, 5, 7
local RELEASABLE = {[WS_MISSILE] = true, [WS_BOMB] = true, [WS_ROCKET] = true}

local function releasable(info)
	return info ~= nil and info.count ~= nil and info.count > 0 and info.weapon ~= nil
		and info.weapon.level1 == WS_WEAPON and RELEASABLE[info.weapon.level2] == true
end

-- Next station with something to release for the bay selection, or nil
function next_release_station(weapon_system, bay)
	for _, station in ipairs(RELEASE_ORDER[bay] or {}) do
		if releasable(weapon_system:get_station_info(station)) then
			return station
		end
	end
	return nil
end

function station_is_missile(weapon_system, station)
	local info = station and weapon_system:get_station_info(station)
	return releasable(info) and info.weapon.level2 == WS_MISSILE
end

-- Door draw argument to wait for before releasing from the station, or nil if it has no door
function station_door_arg(station)
	return DOOR_ARG[station]
end
