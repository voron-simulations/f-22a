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

-- RWR page shared by all three MFDs: screen background, MENU label (OSB 1), range rings,
-- own-ship cross and one letter per threat, positioned by Systems/RWR.lua.
-- Expects the MFD's definitions, fonts and materials loaded and SetScale(FOV), like every MFD page.

RWR_SCOPE_MAX_SYMBOLS = 10 -- must match MaxThreats in Systems/RWR.lua

-- Outer ring matches SCOPE_R_MAX in Systems/RWR.lua; inner ring is half of it
local OUTER_RING_R  = 0.8
local INNER_RING_R  = 0.4
local LINE_WIDTH    = 0.012
local RING_SEGMENTS = 64

-- Same sizes and positions as the labels on the other MFD pages
-- Functions, not shared tables: every element gets its own copy (see add_rwr_page)
local function LABEL_SIZE()  return {0.0050, 0.0050, 0.0004, 0.001} end
local function SYMBOL_SIZE() return {0.0060, 0.0060, 0.0004, 0.001} end
local function OSB_1_POS()   return {-0.565, 0.92, 0} end

local ScreenColor = {3, 3, 12, 255} -- same unlit-screen color as the other MFD pages
local SCREEN = MakeMaterial(LockOn_Options.script_path.."../Scripts/IndicationTextures/mask_box.dds", ScreenColor)
local LINES  = MakeMaterial(nil, {0, 255, 0, 255})

-- One font per RWR_SYM_xx_SIGNAL value: search, lock, launch
local SIGNAL_FONTS = {
	[1] = UFD_GRN,
	[2] = UFD_YEL,
	[3] = UFD_RED,
}

local function annulus(radius, width, segments)
	local vertices, indices = {}, {}
	local inner, outer = radius - width / 2, radius + width / 2
	for k = 0, segments - 1 do
		local a = 2 * math.pi * k / segments
		vertices[#vertices + 1] = {inner * math.sin(a), inner * math.cos(a)}
		vertices[#vertices + 1] = {outer * math.sin(a), outer * math.cos(a)}
		local i0, o0 = 2 * k, 2 * k + 1
		local i1, o1 = (2 * k + 2) % (2 * segments), (2 * k + 3) % (2 * segments)
		for _, index in ipairs({i0, o0, o1, i0, o1, i1}) do
			indices[#indices + 1] = index
		end
	end
	return vertices, indices
end

local function rectangle(half_width, half_height)
	return {
		{-half_width,  half_height},
		{ half_width,  half_height},
		{ half_width, -half_height},
		{-half_width, -half_height},
	}, {0, 1, 2, 2, 3, 0}
end

-- Stencil setup shared by the MFD pages: everything after this draws at level 2, inside the screen
local function add_clipping_masks()
	local vertices, indices = rectangle(1.1, 1.1)

	local total_field_of_view           = CreateElement "ceMeshPoly"
	total_field_of_view.name            = "total_field_of_view"
	total_field_of_view.primitivetype   = "triangles"
	total_field_of_view.vertices        = vertices
	total_field_of_view.indices         = indices
	total_field_of_view.material        = MakeMaterial(nil, {255, 0, 0, 255})
	total_field_of_view.init_pos        = {0, 0, 0}
	total_field_of_view.h_clip_relation = h_clip_relations.REWRITE_LEVEL
	total_field_of_view.level           = 1
	total_field_of_view.collimated      = false
	total_field_of_view.isvisible       = false
	Add(total_field_of_view)

	local clip_poly           = CreateElement "ceMeshPoly"
	clip_poly.name            = "clipPoly-1"
	clip_poly.primitivetype   = "triangles"
	clip_poly.vertices        = vertices
	clip_poly.indices         = indices
	clip_poly.material        = MakeMaterial(nil, {0, 255, 0, 255})
	clip_poly.init_pos        = {0, 0, 0}
	clip_poly.h_clip_relation = h_clip_relations.INCREASE_IF_LEVEL
	clip_poly.level           = 1
	clip_poly.collimated      = false
	clip_poly.isvisible       = false
	Add(clip_poly)
end

-- page_param: the MFD's page-selected param (e.g. "LMFD_RWR_PAGE"), so the page only draws when selected
function add_rwr_page(page_param)
	-- Same visibility rule as every other element on the MFD pages, built fresh for every element
	local function page_params()
		return {"MFD_OPACITY", page_param}
	end
	local function page_controllers()
		return {{"opacity_using_parameter", 0}, {"parameter_in_range", 1, 0.9, 1.1}}
	end

	-- Everything is passed in rather than read back from the element: DCS elements do not return what
	-- was assigned (reading element_params gives a string), so "element.x or default" always kept the
	-- placeholder and left the whole page ungated, drawn over every other page.
	local function add_on_page(element, init_pos, params, controllers)
		element.init_pos        = init_pos or {0, 0, 0}
		element.h_clip_relation = h_clip_relations.COMPARE
		element.level           = 2
		element.element_params  = params or page_params()
		element.controllers     = controllers or page_controllers()
		Add(element)
	end

	-- Takes the shape builder's (vertices, indices) pair as the trailing arguments
	local function add_mesh(name, material, vertices, indices)
		local mesh         = CreateElement "ceMeshPoly"
		mesh.name          = name
		mesh.primitivetype = "triangles"
		mesh.vertices      = vertices
		mesh.indices       = indices
		mesh.material      = material
		add_on_page(mesh)
	end

	add_clipping_masks()

	-- Opaque background so nothing from the cockpit model shows through the screen
	local screen          = CreateElement "ceTexPoly"
	screen.name           = "rwr_screen"
	screen.material       = SCREEN
	screen.change_opacity = false
	screen.vertices, screen.indices = rectangle(1.5, 1.5)
	screen.tex_coords     = {{0, 0}, {1, 0}, {1, 1}, {0, 1}}
	add_on_page(screen)

	local menu_label      = CreateElement "ceStringPoly"
	menu_label.name       = "rwr_menu"
	menu_label.material   = UFD_FONT
	menu_label.value      = "MENU"
	menu_label.stringdefs = LABEL_SIZE()
	menu_label.alignment  = "CenterCenter"
	menu_label.formats    = {"%s"}
	add_on_page(menu_label, OSB_1_POS())

	add_mesh("rwr_outer_ring", LINES, annulus(OUTER_RING_R, LINE_WIDTH, RING_SEGMENTS))
	add_mesh("rwr_inner_ring", LINES, annulus(INNER_RING_R, LINE_WIDTH, RING_SEGMENTS))
	add_mesh("rwr_ownship_wings", LINES, rectangle(0.05, LINE_WIDTH / 2))
	add_mesh("rwr_ownship_fuselage", LINES, rectangle(LINE_WIDTH / 2, 0.05))

	for i = 1, RWR_SCOPE_MAX_SYMBOLS do
		local prefix = string.format("RWR_SYM_%02d_", i)
		for signal, font in pairs(SIGNAL_FONTS) do
			local symbol          = CreateElement "ceStringPoly"
			symbol.name           = prefix .. signal
			symbol.material       = font
			symbol.stringdefs     = SYMBOL_SIZE()
			symbol.alignment      = "CenterCenter"
			symbol.formats        = {"%s"}
			add_on_page(symbol, nil,
				{"MFD_OPACITY", page_param, prefix .. "X", prefix .. "Y", prefix .. "SIGNAL", prefix .. "TEXT"},
				{
					{"opacity_using_parameter", 0},
					{"parameter_in_range", 1, 0.9, 1.1},
					{"move_left_right_using_parameter", 2, 1, 0},
					{"move_up_down_using_parameter", 3, 1, 0},
					{"parameter_in_range", 4, signal - 0.1, signal + 0.1},
					{"text_using_parameter", 5, 0},
				})
		end
	end
end
