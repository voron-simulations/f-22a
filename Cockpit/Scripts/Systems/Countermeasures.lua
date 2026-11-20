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

-- Stock DCS command ids, so the default "Countermeasures" bindings keep working
local DropSnar      = 77  -- Countermeasures Continuously Dispense (toggle)
local DropSnarOnce  = 176 -- Countermeasures Release
local DropFlareOnce = 357 -- Countermeasures Flares Dispense
local DropChaffOnce = 358 -- Countermeasures Chaff Dispense

-- Two entries in chaff_flare_dispenser (F-22A.lua); avSimpleWeaponSystem indices are zero-based
local DISPENSER_COUNT  = 2
local PROGRAM_INTERVAL = 1.0 -- seconds between salvos of the continuous program

-- Cockpit args the CWS used to drive; Avionics.lua maps them to CHAFF_LIGHT/FLARE_LIGHT
local CHAFF_LIGHT_ARG = 254
local FLARE_LIGHT_ARG = 255

local MAIN_POWER = get_param_handle("MAIN_POWER")

local weapon_system
local main_panel
local next_dispenser  = 0
local program_active  = false
local program_elapsed = 0

dev:listen_command(DropSnar)
dev:listen_command(DropSnarOnce)
dev:listen_command(DropFlareOnce)
dev:listen_command(DropChaffOnce)

local function has_power()
	return MAIN_POWER:get() == 1
end

local function take_dispenser()
	local dispenser = next_dispenser
	next_dispenser = (next_dispenser + 1) % DISPENSER_COUNT
	return dispenser
end

local function drop_chaff()
	if weapon_system:get_chaff_count() > 0 then
		weapon_system:drop_chaff(1, take_dispenser())
	end
end

local function drop_flare()
	if weapon_system:get_flare_count() > 0 then
		weapon_system:drop_flare(1, take_dispenser())
	end
end

local function drop_salvo()
	drop_chaff()
	drop_flare()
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
	if command == DropChaffOnce then
		drop_chaff()
	elseif command == DropFlareOnce then
		drop_flare()
	elseif command == DropSnarOnce then
		drop_salvo()
	elseif command == DropSnar then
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
