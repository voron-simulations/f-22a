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

-- HUD page: a glass-shaped stencil mask, then collimated symbology drawn only inside it.
-- Symbology is in milliradians from the boresight (+x right, +y up), using the params Systems/Avionics.lua sets.

dofile(LockOn_Options.common_script_path.."elements_defs.lua")
dofile(LockOn_Options.script_path.."fonts.lua")
dofile(LockOn_Options.script_path.."HUD/glass.lua")

SetScale(MILLYRADIANS)

-- Vertices and init_pos are in page units (mrad), but stringdefs and move_* controller gains are in metres
-- in the frame plane (the A-4E moves its gun piper with gain 0.73, its eye-to-HUD distance). This converts.
local METRES_PER_UNIT = GetScale()
local MRAD_PER_DEG    = math.rad(1) * 1000
local MRAD_PER_RAD    = 1000
local METRES_PER_DEG  = MRAD_PER_DEG * METRES_PER_UNIT
local METRES_PER_RAD  = MRAD_PER_RAD * METRES_PER_UNIT

-- Stencil value written inside the glass. Kept clear of the levels the MFD pages use (1, 2, 8-11),
-- in case their masks are still in the stencil where the ladder extends over them.
local CLIP_LEVEL = 20

-- Draws the glass mask outline in magenta, unclipped and through the cockpit, to check its placement
local SHOW_GLASS_OUTLINE = false

local LINE_WIDTH      = 2.5 -- mrad
local HUD_GREEN       = {0, 255, 0, 255}
local LINES           = MakeMaterial(nil, HUD_GREEN)
local FONT            = UFD_GRN
local function TEXT_SIZE()  return {12 * METRES_PER_UNIT, 12 * METRES_PER_UNIT, 1 * METRES_PER_UNIT, 1 * METRES_PER_UNIT} end
local function LABEL_SIZE() return {10 * METRES_PER_UNIT, 10 * METRES_PER_UNIT, 1 * METRES_PER_UNIT, 1 * METRES_PER_UNIT} end

-- Pitch ladder layout, mrad
local LADDER_STEP_DEG   = 5
local RUNG_GAP          = 20  -- half the gap around the centre
local RUNG_LENGTH       = 60
local RUNG_TICK         = 8   -- end ticks point toward the horizon
local HORIZON_HALF_SPAN = 230
local LABEL_CLEARANCE   = 14

---------------------------------------------------------------- mesh builders (vertices, indices)
local function mesh()
	return {vertices = {}, indices = {}}
end

local function add_segment(m, x1, y1, x2, y2, width)
	local dx, dy = x2 - x1, y2 - y1
	local length = math.sqrt(dx * dx + dy * dy)
	local nx, ny = -dy / length * width / 2, dx / length * width / 2
	local base = #m.vertices
	m.vertices[base + 1] = {x1 + nx, y1 + ny}
	m.vertices[base + 2] = {x2 + nx, y2 + ny}
	m.vertices[base + 3] = {x2 - nx, y2 - ny}
	m.vertices[base + 4] = {x1 - nx, y1 - ny}
	for _, i in ipairs({0, 1, 2, 2, 3, 0}) do m.indices[#m.indices + 1] = base + i end
end

local function add_polyline(m, points, width)
	for i = 1, #points - 1 do
		add_segment(m, points[i][1], points[i][2], points[i + 1][1], points[i + 1][2], width)
	end
end

local function add_ring(m, radius, width, segments)
	local base = #m.vertices
	local inner, outer = radius - width / 2, radius + width / 2
	for k = 0, segments - 1 do
		local a = 2 * math.pi * k / segments
		m.vertices[base + 2 * k + 1] = {inner * math.sin(a), inner * math.cos(a)}
		m.vertices[base + 2 * k + 2] = {outer * math.sin(a), outer * math.cos(a)}
		local i0, o0 = 2 * k, 2 * k + 1
		local i1, o1 = (2 * k + 2) % (2 * segments), (2 * k + 3) % (2 * segments)
		for _, i in ipairs({i0, o0, o1, i0, o1, i1}) do m.indices[#m.indices + 1] = base + i end
	end
end

---------------------------------------------------------------- glass mask (frame plane, metres -> units)
local function glass_vertices(grow)
	local vertices = {}
	for i, p in ipairs(HUD_GLASS.outline) do
		vertices[i] = {p[1] * grow / METRES_PER_UNIT, p[2] * grow / METRES_PER_UNIT}
	end
	return vertices
end

local function place_on_glass(element)
	local right, up = hud_glass_offset()
	element.init_pos   = {right / METRES_PER_UNIT, up / METRES_PER_UNIT, 0}
	element.init_rot   = {0, 0, HUD_GLASS.tilt}
	element.collimated = false
end

local function add_glass_mask()
	local outline = glass_vertices(1)
	local vertices, indices = {{0, 0}}, {}
	for i = 1, #outline do
		vertices[i + 1] = outline[i]
		-- fan around the centre vertex, closing back on the first outline point
		for _, index in ipairs({0, i, i % #outline + 1}) do indices[#indices + 1] = index end
	end
	local mask           = CreateElement "ceMeshPoly"
	mask.name            = "hud_glass_mask"
	mask.primitivetype   = "triangles"
	mask.vertices        = vertices
	mask.indices         = indices
	mask.material        = MakeMaterial(nil, {255, 0, 0, 255})
	mask.h_clip_relation = h_clip_relations.REWRITE_LEVEL
	mask.level           = CLIP_LEVEL
	mask.isvisible       = false
	-- Lets the HUD frame and canopy bow hide the glass, as they hide the real one
	mask.z_enabled       = true
	place_on_glass(mask)
	Add(mask)
end

local function add_glass_outline()
	local inner, outer = glass_vertices(1), glass_vertices(1.02)
	local n = #inner
	local vertices, indices = {}, {}
	for i = 1, n do
		vertices[2 * i - 1], vertices[2 * i] = inner[i], outer[i]
		local i0, o0, i1, o1 = 2 * i - 2, 2 * i - 1, (2 * i) % (2 * n), (2 * i + 1) % (2 * n)
		for _, index in ipairs({i0, o0, o1, i0, o1, i1}) do indices[#indices + 1] = index end
	end
	local outline           = CreateElement "ceMeshPoly"
	outline.name            = "hud_glass_outline"
	outline.primitivetype   = "triangles"
	outline.vertices        = vertices
	outline.indices         = indices
	outline.material        = MakeMaterial(nil, {255, 0, 255, 255})
	outline.h_clip_relation = h_clip_relations.NULL
	-- Visible even if misplaced behind the panel: that is when it is needed
	outline.z_enabled       = false
	place_on_glass(outline)
	Add(outline)
end

---------------------------------------------------------------- symbology
-- Every symbol is collimated, clipped to the glass and dark without main power.
-- params/controllers are the symbol's own; param index 0 is MAIN_POWER, so theirs start at 1.
-- Tables are completed before assignment and nothing is read back from the element: DCS elements do
-- not return what was assigned (element_params reads back as a string).
local function add_symbol(element, init_pos, params, controllers)
	local all_params      = {"MAIN_POWER"}
	local all_controllers = {{"parameter_in_range", 0, 0.9, 1.1}}
	for _, p in ipairs(params or {}) do all_params[#all_params + 1] = p end
	for _, c in ipairs(controllers or {}) do all_controllers[#all_controllers + 1] = c end
	element.collimated      = true
	element.blend_mode      = blend_mode.IBM_REGULAR_ADDITIVE_ALPHA
	element.z_enabled       = false
	element.h_clip_relation = h_clip_relations.COMPARE
	element.level           = CLIP_LEVEL
	element.init_pos        = init_pos or {0, 0, 0}
	element.element_params  = all_params
	element.controllers     = all_controllers
	Add(element)
end

local function add_mesh_symbol(name, m, parent, params, controllers)
	local e          = CreateElement "ceMeshPoly"
	e.name           = name
	e.primitivetype  = "triangles"
	e.vertices       = m.vertices
	e.indices        = m.indices
	e.material       = LINES
	e.parent_element = parent
	add_symbol(e, nil, params, controllers)
end

local function add_text(name, value, pos, alignment, size, parent, params, controllers, format)
	local e          = CreateElement "ceStringPoly"
	e.name           = name
	e.material       = FONT
	e.value          = value
	e.stringdefs     = size
	e.alignment      = alignment
	e.formats        = {format or "%s"}
	e.parent_element = parent
	add_symbol(e, pos, params, controllers)
end

local function add_readout(name, param, format, pos, alignment)
	add_text(name, "", pos, alignment, TEXT_SIZE(), nil, {param}, {{"text_using_parameter", 1, 0}}, format)
end

-- Waterline: where the nose points
local function add_boresight()
	local m = mesh()
	add_polyline(m, {{-25, 0}, {-12, 0}, {-6, -8}, {0, 0}, {6, -8}, {12, 0}, {25, 0}}, LINE_WIDTH)
	add_mesh_symbol("hud_boresight", m)
end

-- Horizon and pitch ladder: one root rolled and pitched like the MFD ADI horizon; rungs ride on it
local LADDER = "hud_ladder"
local function add_pitch_ladder()
	local ladder = CreateElement "ceSimple"
	ladder.name  = LADDER
	add_symbol(ladder, nil, {"ADIROLL", "ADIPITCH"}, {
		{"rotate_using_parameter", 1, 1, 0},
		{"move_up_down_using_parameter", 2, -METRES_PER_RAD, 0},
	})

	local horizon = mesh()
	add_segment(horizon, -HORIZON_HALF_SPAN, 0, -RUNG_GAP, 0, LINE_WIDTH)
	add_segment(horizon, RUNG_GAP, 0, HORIZON_HALF_SPAN, 0, LINE_WIDTH)
	add_mesh_symbol("hud_horizon", horizon, LADDER)

	local rungs = mesh()
	local outer = RUNG_GAP + RUNG_LENGTH
	for deg = -90, 90, LADDER_STEP_DEG do
		if deg ~= 0 then
			local y = deg * MRAD_PER_DEG
			local tick = deg > 0 and -RUNG_TICK or RUNG_TICK
			for _, side in ipairs({-1, 1}) do
				if deg > 0 then
					add_segment(rungs, side * RUNG_GAP, y, side * outer, y, LINE_WIDTH)
				else
					-- Below the horizon rungs are dashed, so a glance tells nose-up from nose-down
					local dash = RUNG_LENGTH / 3
					add_segment(rungs, side * RUNG_GAP, y, side * (RUNG_GAP + dash), y, LINE_WIDTH)
					add_segment(rungs, side * (outer - dash), y, side * outer, y, LINE_WIDTH)
				end
				add_segment(rungs, side * outer, y, side * outer, y + tick, LINE_WIDTH)
				add_text(string.format("hud_ladder_%d_%s", deg, side > 0 and "r" or "l"), tostring(math.abs(deg)),
					{side * (outer + LABEL_CLEARANCE), y, 0}, side > 0 and "LeftCenter" or "RightCenter",
					LABEL_SIZE(), LADDER)
			end
		end
	end
	add_mesh_symbol("hud_ladder_rungs", rungs, LADDER)
end

-- Flight path marker: where the aircraft is going, AoA below and sideslip beside the boresight
local function add_flight_path_marker()
	local m = mesh()
	add_ring(m, 7, LINE_WIDTH, 24)
	add_segment(m, -20, 0, -7, 0, LINE_WIDTH)
	add_segment(m, 7, 0, 20, 0, LINE_WIDTH)
	add_segment(m, 0, 7, 0, 15, LINE_WIDTH)
	add_mesh_symbol("hud_fpm", m, nil, {"SLIP", "AOA"}, {
		{"move_left_right_using_parameter", 1, METRES_PER_RAD, 0},
		{"move_up_down_using_parameter", 2, -METRES_PER_DEG, 0},
	})
end

-- AIM-9 seeker: a circle where the selected missile's seeker looks, and a diamond inside it once it
-- has a lock. HUD_IR_SEEKER comes from Systems/Weapon_System.lua, WS_IR_MISSILE_* from avSimpleWeaponSystem.
local IR_SEEKER_RADIUS = 30 -- mrad
local IR_LOCK_SIZE     = 12 -- mrad, half the diamond's diagonal
local function ir_seeker_controllers(first_param)
	return {
		{"parameter_in_range", first_param, 0.9, 1.1},
		{"move_left_right_using_parameter", first_param + 1, METRES_PER_RAD, 0},
		{"move_up_down_using_parameter", first_param + 2, METRES_PER_RAD, 0},
	}
end

local function add_ir_seeker()
	local circle = mesh()
	add_ring(circle, IR_SEEKER_RADIUS, LINE_WIDTH, 32)
	add_mesh_symbol("hud_ir_seeker", circle, nil,
		{"HUD_IR_SEEKER", "WS_IR_MISSILE_TARGET_AZIMUTH", "WS_IR_MISSILE_TARGET_ELEVATION"},
		ir_seeker_controllers(1))

	local diamond = mesh()
	add_polyline(diamond, {{0, IR_LOCK_SIZE}, {IR_LOCK_SIZE, 0}, {0, -IR_LOCK_SIZE}, {-IR_LOCK_SIZE, 0}, {0, IR_LOCK_SIZE}}, LINE_WIDTH)
	local lock_controllers = ir_seeker_controllers(1)
	lock_controllers[#lock_controllers + 1] = {"parameter_in_range", 4, 0.9, 1.1}
	add_mesh_symbol("hud_ir_lock", diamond, nil,
		{"HUD_IR_SEEKER", "WS_IR_MISSILE_TARGET_AZIMUTH", "WS_IR_MISSILE_TARGET_ELEVATION", "WS_IR_MISSILE_LOCK"},
		lock_controllers)
end

add_glass_mask()
if SHOW_GLASS_OUTLINE then add_glass_outline() end
add_boresight()
add_pitch_ladder()
add_flight_path_marker()
add_ir_seeker()
add_readout("hud_heading",  "NAV",     "%03.0f",   {0, 85, 0},      "CenterCenter")
add_readout("hud_airspeed", "IAS",     "%.0f",     {-120, -30, 0},  "RightCenter")
add_readout("hud_altitude", "BAROALT", "%.0f",     {120, -30, 0},   "LeftCenter")
add_readout("hud_mach",     "MACH",    "M %.2f",   {-120, -55, 0},  "RightCenter")
add_readout("hud_g",        "GFORCE",  "G %.1f",   {-120, -80, 0},  "RightCenter")
add_readout("hud_aoa",      "AOA",     "AOA %.1f", {-120, -105, 0}, "RightCenter")
