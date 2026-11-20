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

-- HUD, replacing the F-15C HUD that came with the FC3 avionics (CWS)

dofile(LockOn_Options.common_script_path.."devices_defs.lua")

indicator_type = indicator_types.COLLIMATOR
purposes       = {render_purpose.GENERAL, render_purpose.HUD_ONLY_VIEW}

-- Symbology origin on the aircraft boresight, so pitch, AoA and sideslip map directly to mrad offsets.
-- Only the distance is taken from DCS's default.
collimator_default_distance_factor = {auto_collimator_default_distance_factor[1], 0, 0}

local HUD = 1
page_subsets = {
	[HUD] = LockOn_Options.script_path.."HUD/page.lua",
}
pages       = {{HUD}}
init_pageID = HUD
