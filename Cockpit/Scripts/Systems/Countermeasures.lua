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

-- Chaff/flare dispensing, previously done by the F-15C avionics (CWS).
-- The cartridges themselves are owned by the WEAPON_SYSTEM device (avSimpleWeaponSystem).

dofile(LockOn_Options.script_path.."devices.lua")

local dev = GetSelf()

local update_time_step = 0.05
make_default_activity(update_time_step)

-- Our own commands, bound in Input/F-22A under the stock "Countermeasures" names
local CHAFF   = 10160
local FLARE   = 10161
local SALVO   = 10162
local PROGRAM = 10163

local PROGRAM_INTERVAL = 1.0 -- seconds between salvos of the continuous program

-- Cockpit args the CWS used to drive; Avionics.lua maps them to CHAFF_LIGHT/FLARE_LIGHT
local CHAFF_LIGHT_ARG = 254
local FLARE_LIGHT_ARG = 255

local MAIN_POWER = get_param_handle("MAIN_POWER")

local weapon_system
local main_panel
local program_active  = false
local program_elapsed = 0

for _, command in ipairs({CHAFF, FLARE, SALVO, PROGRAM}) do
	dev:listen_command(command)
end

local function has_power()
	return MAIN_POWER:get() == 1
end

-- Zero-based indices into chaff_flare_dispenser in F-22A.lua: chaff right and left, then flares right
-- and left. Without an index the cartridges came out behind the jet; a dispenser only gives what DCS
-- loaded into it (flares sent to the chaff dispenser never came out).
local CHAFF_DISPENSERS = {0, 1}
local FLARE_DISPENSERS = {2, 3}
local next_chaff = 1

local function drop_chaff()
	if weapon_system:get_chaff_count() > 0 then
		weapon_system:drop_chaff(1, CHAFF_DISPENSERS[next_chaff])
		next_chaff = next_chaff % #CHAFF_DISPENSERS + 1
	end
end

-- Two at a time, one each side, as the original addon did on the F-15C avionics
local function drop_flares()
	for _, dispenser in ipairs(FLARE_DISPENSERS) do
		if weapon_system:get_flare_count() > 0 then
			weapon_system:drop_flare(1, dispenser)
		end
	end
end

local function drop_salvo()
	drop_chaff()
	drop_flares()
end

function post_initialize()
	-- Resolved here, not at load time, because other devices may not exist yet while this script loads
	weapon_system = GetDevice(devices.WEAPON_SYSTEM)
	main_panel    = GetDevice(0)
end

function SetCommand(command, value)
	if not has_power() then
		return
	end
	if command == CHAFF then
		drop_chaff()
	elseif command == FLARE then
		drop_flares()
	elseif command == SALVO then
		drop_salvo()
	elseif command == PROGRAM then
		program_active = not program_active
		-- First salvo goes out on the next update rather than one interval later
		program_elapsed = PROGRAM_INTERVAL
	end
end

function update()
	local chaff = weapon_system:get_chaff_count()
	local flare = weapon_system:get_flare_count()
	-- Lit when used up, which shows the X over the box on the BAY page
	main_panel:set_argument_value(CHAFF_LIGHT_ARG, chaff > 0 and 0 or 1)
	main_panel:set_argument_value(FLARE_LIGHT_ARG, flare > 0 and 0 or 1)

	if not program_active then
		return
	end
	if not has_power() or (chaff == 0 and flare == 0) then
		program_active = false
		return
	end
	program_elapsed = program_elapsed + update_time_step
	if program_elapsed >= PROGRAM_INTERVAL then
		program_elapsed = 0
		drop_salvo()
	end
end
