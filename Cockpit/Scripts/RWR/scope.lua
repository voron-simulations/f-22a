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

-- RWR scope elements for an MFD page: range rings, own-ship cross and one letter per threat,
-- positioned by Systems/RWR.lua. Expects the page's fonts, clipping masks and SetScale(FOV).

RWR_SCOPE_MAX_SYMBOLS = 10 -- must match MaxThreats in Systems/RWR.lua

-- Outer ring matches SCOPE_R_MAX in Systems/RWR.lua; inner ring is half of it
local OUTER_RING_R  = 0.8
local INNER_RING_R  = 0.4
local LINE_WIDTH    = 0.012
local RING_SEGMENTS = 64

local SYMBOL_SIZE = {0.0060, 0.0060, 0.0004, 0.001}

local LINES = MakeMaterial(nil, {0, 255, 0, 255})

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

-- page_param: the page-selected param (e.g. "RMFD_RWR_PAGE"), so the scope only draws on its page
function add_rwr_scope(page_param)
	-- Same visibility rule as every other element on the MFD pages
	local page_params      = {"MFD_OPACITY", page_param}
	local page_controllers = {{"opacity_using_parameter", 0}, {"parameter_in_range", 1, 0.9, 1.1}}

	local function add_mesh(name, vertices, indices)
		local mesh           = CreateElement "ceMeshPoly"
		mesh.name            = name
		mesh.primitivetype   = "triangles"
		mesh.vertices        = vertices
		mesh.indices         = indices
		mesh.material        = LINES
		mesh.init_pos        = {0, 0, 0}
		mesh.h_clip_relation = h_clip_relations.COMPARE
		mesh.level           = 2
		mesh.element_params  = page_params
		mesh.controllers     = page_controllers
		Add(mesh)
	end

	add_mesh("rwr_outer_ring", annulus(OUTER_RING_R, LINE_WIDTH, RING_SEGMENTS))
	add_mesh("rwr_inner_ring", annulus(INNER_RING_R, LINE_WIDTH, RING_SEGMENTS))
	add_mesh("rwr_ownship_wings", rectangle(0.05, LINE_WIDTH / 2))
	add_mesh("rwr_ownship_fuselage", rectangle(LINE_WIDTH / 2, 0.05))

	for i = 1, RWR_SCOPE_MAX_SYMBOLS do
		local prefix = string.format("RWR_SYM_%02d_", i)
		for signal, font in pairs(SIGNAL_FONTS) do
			local symbol           = CreateElement "ceStringPoly"
			symbol.name            = prefix .. signal
			symbol.material        = font
			symbol.stringdefs      = SYMBOL_SIZE
			symbol.alignment       = "CenterCenter"
			symbol.formats         = {"%s"}
			symbol.init_pos        = {0, 0, 0}
			symbol.h_clip_relation = h_clip_relations.COMPARE
			symbol.level           = 2
			symbol.element_params  = {"MFD_OPACITY", page_param, prefix .. "X", prefix .. "Y", prefix .. "SIGNAL", prefix .. "TEXT"}
			symbol.controllers     = {
				{"opacity_using_parameter", 0},
				{"parameter_in_range", 1, 0.9, 1.1},
				{"move_left_right_using_parameter", 2, 1, 0},
				{"move_up_down_using_parameter", 3, 1, 0},
				{"parameter_in_range", 4, signal - 0.1, signal + 0.1},
				{"text_using_parameter", 5, 0},
			}
			Add(symbol)
		end
	end
end
