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

-- DCS only lets avSimpleRadar transmit while an avSimpleElectricSystem has its AC generators and DC battery
-- on. The cockpit's own power logic is Systems/Electrical_System.lua, and Systems/Radar.lua follows its
-- MAIN_POWER, so these buses are simply live from the start.

local electric_system = GetSelf()

function post_initialize()
	electric_system:AC_Generator_1_on(true)
	electric_system:AC_Generator_2_on(true)
	electric_system:DC_Battery_on(true)
end
