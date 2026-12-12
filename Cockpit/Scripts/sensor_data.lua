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

-- Without FC3 avionics, get_base_data() passes the EFM's ED_FM_ENGINE_*_RPM through as-is:
-- a fraction of max (0.67 idle, 1.1 full AB). The cockpit Lua was written against the FC3
-- avionics, which reported percent, so convert here once rather than at every call site.
local RPM_FRACTION_TO_PERCENT = 100

function get_sensor_data()
	local base = get_base_data()
	return setmetatable({
		getEngineLeftRPM  = function() return base.getEngineLeftRPM()  * RPM_FRACTION_TO_PERCENT end,
		getEngineRightRPM = function() return base.getEngineRightRPM() * RPM_FRACTION_TO_PERCENT end,
	}, { __index = base })
end
