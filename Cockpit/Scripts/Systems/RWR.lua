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

-- Radar warning receiver, replacing the display of the F-15C TEWS that comes with the FC3 avionics (CWS).
-- avSimpleRWR detects emitters and publishes RWR_CONTACT_xx_* params; this script turns
-- them into the RWR_SYM_xx_* symbols drawn by RWR/mfd_page.lua on the MFD RWR pages.

-- avSimpleRWR reads these globals when the device is created; device_timer_dt also paces update()
device_timer_dt     = 0.1
MaxThreats          = 10 -- must match RWR_SCOPE_MAX_SYMBOLS in RWR/mfd_page.lua
EmitterLiveTime     = 7.0
RWR_detection_coeff = 0.85

-- Four 120 degree antennas cover the whole horizon. Body axes: x forward, y up, z right, so
-- positive azimuth is to the right. Positions approximate the F-22 nose and tail.
eyes = {
	{ position = {x =  8.0, y = 0.0, z =  0.4}, orientation = {azimuth = math.rad(45),   elevation = 0}, field_of_view = math.rad(120) },
	{ position = {x =  8.0, y = 0.0, z = -0.4}, orientation = {azimuth = math.rad(-45),  elevation = 0}, field_of_view = math.rad(120) },
	{ position = {x = -8.0, y = 0.5, z =  2.0}, orientation = {azimuth = math.rad(135),  elevation = 0}, field_of_view = math.rad(120) },
	{ position = {x = -8.0, y = 0.5, z = -2.0}, orientation = {azimuth = math.rad(-135), elevation = 0}, field_of_view = math.rad(120) },
}

-- Scope radii in MFD page units (SetScale(FOV)): strong (close) emitters plot near own-ship, weak ones at the edge
local SCOPE_R_MAX = 0.8
local SCOPE_R_MIN = 0.15
-- avSimpleRWR keeps a contact for EmitterLiveTime; stop plotting it sooner once it goes quiet
local STALE_AFTER = 3.0

-- RWR_SYM_xx_SIGNAL reuses avSimpleRWR's SIGNAL values (1 search, 2 lock, 3 launch); 0 hides the slot
local SIGNAL_HIDDEN = 0

-- avSimpleRWR GENERAL_TYPE values
local TYPE_LETTER = {
	[0] = "E", -- early warning radar
	[1] = "A", -- aircraft
	[2] = "S", -- surface (SAM/AAA)
	[3] = "N", -- ship
}
local UNKNOWN_LETTER = "U"

local MAIN_POWER = get_param_handle("MAIN_POWER")

local function handles(prefix, names)
	local result = {}
	for key, suffix in pairs(names) do
		result[key] = get_param_handle(prefix .. suffix)
	end
	return result
end

local contacts = {}
local symbols  = {}
for i = 1, MaxThreats do
	contacts[i] = handles(string.format("RWR_CONTACT_%02d_", i),
		{azimuth = "AZIMUTH", power = "POWER", signal = "SIGNAL", general_type = "GENERAL_TYPE", time = "TIME"})
	symbols[i] = handles(string.format("RWR_SYM_%02d_", i),
		{x = "X", y = "Y", signal = "SIGNAL", text = "TEXT"})
end

local function scope_position(azimuth, power)
	local strength = math.max(0, math.min(1, power))
	local radius = SCOPE_R_MAX - strength * (SCOPE_R_MAX - SCOPE_R_MIN)
	return radius * math.sin(azimuth), radius * math.cos(azimuth)
end

local function is_live(contact)
	return contact.power:get() > 0 and contact.time:get() < STALE_AFTER
end

local function plot(symbol, contact)
	local x, y = scope_position(contact.azimuth:get(), contact.power:get())
	symbol.x:set(x)
	symbol.y:set(y)
	symbol.text:set(TYPE_LETTER[contact.general_type:get()] or UNKNOWN_LETTER)
	symbol.signal:set(contact.signal:get())
end

function post_initialize()
	for i = 1, MaxThreats do
		symbols[i].signal:set(SIGNAL_HIDDEN)
	end
end

function update()
	local powered = MAIN_POWER:get() == 1
	for i = 1, MaxThreats do
		if powered and is_live(contacts[i]) then
			plot(symbols[i], contacts[i])
		else
			symbols[i].signal:set(SIGNAL_HIDDEN)
		end
	end
end
