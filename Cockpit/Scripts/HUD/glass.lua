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

-- Where the HUD combiner is, shared by device_init.lua (indicator frame) and HUD/page.lua (glass mask).
-- Cockpit coordinates in metres: x forward, y up, z right; origin at the cockpit model origin.

-- Measured from the HUD_GLASS mesh in Shape/Cockpit_F-22A.EDM (its pilot-side face; the pane is flat)
-- by tools/edm/hud_glass.py, which prints these values; tools/edm/test_edm.py checks they still match
HUD_GLASS = {
	center = {0.7994, -0.1172, 0.0},
	-- Degrees about the lateral axis; negative leans the top toward the pilot (same sign as the F-16's -51)
	tilt = -13.96,
	-- Convex outline in the glass plane, metres from center: {right, up the pane}. Simplified to 1 mm.
	outline = {
		{-0.0987, -0.0052},
		{-0.0974, -0.0319},
		{-0.0952, -0.0447},
		{-0.0855, -0.0804},
		{-0.0696, -0.1144},
		{-0.0636, -0.1202},
		{-0.0583, -0.1218},
		{ 0.0583, -0.1218},
		{ 0.0652, -0.1191},
		{ 0.0696, -0.1144},
		{ 0.0765, -0.1016},
		{ 0.0894, -0.0690},
		{ 0.0974, -0.0319},
		{ 0.0987, -0.0052},
		{ 0.0968,  0.0212},
		{ 0.0920,  0.0461},
		{ 0.0846,  0.0691},
		{ 0.0768,  0.0870},
		{ 0.0685,  0.0989},
		{ 0.0579,  0.1078},
		{ 0.0453,  0.1128},
		{ 0.0357,  0.1137},
		{-0.0406,  0.1135},
		{-0.0539,  0.1099},
		{-0.0652,  0.1023},
		{-0.0768,  0.0870},
		{-0.0886,  0.0579},
		{-0.0948,  0.0338},
	},
}

-- The model has no HUD connectors. The ICP display's form a vertical plane facing the pilot, which is
-- the orientation a collimator frame needs, so the HUD borrows them and moves the plane to the glass.
HUD_FRAME = {
	connectors = {"ICP_DISPLAY_CENTER", "ICP_DISPLAY_BOTTOM", "ICP_DISPLAY_RIGHT"},
	center     = {0.6717, -0.2475, 0.0335}, -- ICP_DISPLAY_CENTER, from the same EDM
}

-- Keeps the mask just in front of the glass so the two never fight for the same depth
local Z_FIGHT_CLEARANCE = 0.003

-- Indicator geometry correction: sx_l moves the frame along its normal (positive = forward), as the
-- F-16's sx_l = -0.13 does to put its HUD frame exactly where its glass crosses eye level.
-- The in-plane offset is applied by the page instead (hud_glass_offset), in page units whose axes are certain.
function hud_frame_shift()
	return {sx_l = HUD_GLASS.center[1] - HUD_FRAME.center[1] - Z_FIGHT_CLEARANCE}
end

-- Glass centre relative to the frame centre, in the frame plane: metres right, metres up
function hud_glass_offset()
	return HUD_GLASS.center[3] - HUD_FRAME.center[3], HUD_GLASS.center[2] - HUD_FRAME.center[2]
end
