--[[
    Grinnelli Designs F-22A Raptor
    Copyright (C) 2024, Joseph Grinnelli
    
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


dofile(LockOn_Options.script_path.."PMFD_CENTER/definitions.lua")
dofile(LockOn_Options.script_path.."fonts.lua")
dofile(LockOn_Options.script_path.."materials.lua")
SetScale(FOV)

local function vertices(object, height, half_or_double)
    local width = height
    
    if half_or_double == true then --
        width = height / 2
    end

    if half_or_double == false then
        width = height * 2
    end

    local half_width = width / 2
    local half_height = height / 2
    local x_positive = half_width
    local x_negative = half_width * -1.0
    local y_positive = half_height
    local y_negative = half_height * -1.0

    object.vertices =
    {
        {x_negative, y_positive},
        {x_positive, y_positive},
        {x_positive, y_negative},
        {x_negative, y_negative}
    }

    object.indices = {0, 1, 2, 2, 3, 0}

    object.tex_coords =
    {
        {0, 0},
        {1, 0},
        {1, 1},
        {0, 1}
    }
end

local IndicationTexturesPath = LockOn_Options.script_path.."../IndicationTextures/"--I dont think this is correct might have to add scripts.

local BGColor  				= {255, 255, 255, 180}--RGBA
local MainColor 			= {255, 255, 255, 255}--RGBA
local GreenColor 		    = {0, 255, 0, 255}--RGBA
local WhiteColor 			= {255, 255, 255, 255}--RGBA
local RedColor 				= {255, 0, 0, 255}--RGBA
local ScreenColor			= {3, 3, 12, 255}--RGBA 5-5-5
local LABLE_TEXT            = MakeMaterial(LockOn_Options.script_path.."../Scripts/IndicationTextures/rdr_frame.dds", GreenColor)--SYSTEM TEST
local MASK_BOX	            = MakeMaterial(LockOn_Options.script_path.."../Scripts/IndicationTextures/mask_box.dds", ScreenColor)--SYSTEM TEST
--------------------------------------------------------------------------------CLIPPING------------------------------------------------------------
    local ClippingPlaneSize = 1.1 --Clipping Masks
    local ClippingWidth 	= 1.1--Clipping Masks

    local PFD_MASK_BASE1 	= MakeMaterial(nil,{255,0,0,255})--Clipping Masks
    local PFD_MASK_BASE2 	= MakeMaterial(nil,{0,255,0,255})--Clipping Masks

    --Clipping Masks
    local total_field_of_view           = CreateElement "ceMeshPoly"
    total_field_of_view.name            = "total_field_of_view"
    total_field_of_view.primitivetype   = "triangles"
    total_field_of_view.vertices        = {
    										{-1 * ClippingWidth,-1 * ClippingPlaneSize},
    										{1 * ClippingWidth,-1 * ClippingPlaneSize},
    										{1 * ClippingWidth,1 * ClippingPlaneSize},
    										{-1 * ClippingWidth,1 * ClippingPlaneSize},										
    									}
    total_field_of_view.material        = PFD_MASK_BASE1
    total_field_of_view.indices         = {0,1,2,2,3,0}
    total_field_of_view.init_pos        = {0, 0, -0.2}
    total_field_of_view.init_rot        = { 0, 0,0} -- degree NOT rad
    total_field_of_view.h_clip_relation = h_clip_relations.REWRITE_LEVEL
    total_field_of_view.level           = 1
    total_field_of_view.collimated      = false
    total_field_of_view.isvisible       = false
    Add(total_field_of_view)
    --Clipping Masks
    local clipPoly               = CreateElement "ceMeshPoly"
    clipPoly.name                = "clipPoly-1"
    clipPoly.primitivetype       = "triangles"
    clipPoly.init_pos            = {0, 0, -0.2}
    clipPoly.init_rot            = { 0, 0 , 0} -- degree NOT rad
    clipPoly.vertices            = {
    								{-1 * ClippingWidth,-1 * ClippingPlaneSize},
    								{1 * ClippingWidth,-1 * ClippingPlaneSize},
    								{1 * ClippingWidth,1 * ClippingPlaneSize},
    								{-1 * ClippingWidth,1 * ClippingPlaneSize},										
    									}
    clipPoly.indices             = {0,1,2,2,3,0}
    clipPoly.material            = PFD_MASK_BASE2
    clipPoly.h_clip_relation     = h_clip_relations.INCREASE_IF_LEVEL
    clipPoly.level               = 1
    clipPoly.collimated          = false
    clipPoly.isvisible           = false
    Add(clipPoly)
--------------------------------------------------------------------------------CLIPPING-END------------------------------
BGROUND                    = CreateElement "ceTexPoly"
BGROUND.name    			= "BG"
BGROUND.material			= MASK_BOX
BGROUND.change_opacity 		= false
BGROUND.collimated 			= false
BGROUND.isvisible 			= true
BGROUND.init_pos 			= {0, 0, 0} --L-R,U-D,F-B
BGROUND.init_rot 			= {0, 0, 0}
BGROUND.element_params 		= {"MFD_OPACITY","PMFD_RDR_PAGE"}--this may not be bneeded check when more pages done for backlight on page 7 SMS fc3 bs
BGROUND.controllers			= {{"opacity_using_parameter",0},{"parameter_in_range",1,0.9,1.1}}--MENU PAGE = 1
BGROUND.level 				= 2
BGROUND.h_clip_relation     = h_clip_relations.COMPARE
vertices(BGROUND,3)
Add(BGROUND)
---------------------------------------------------------------------------RWS-------------------------------------
MODE_TXT 					    = CreateElement "ceStringPoly"
MODE_TXT.name 				    = "menu"
MODE_TXT.material 			    = UFD_GRN
MODE_TXT.value 				    = "MODE"
MODE_TXT.stringdefs 		        = {0.0050, 0.0050, 0.0004, 0.001}
MODE_TXT.alignment 			    = "CenterCenter"
MODE_TXT.formats 			    = {"%s"}
MODE_TXT.h_clip_relation         = h_clip_relations.COMPARE
MODE_TXT.level 				    = 2
MODE_TXT.init_pos 			    = {-0.61,-0.975, 0}
MODE_TXT.init_rot 			    = {0, 0, 0}
MODE_TXT.element_params 	        = {"MFD_OPACITY","PMFD_RDR_PAGE"}
MODE_TXT.controllers		        =   {{"opacity_using_parameter",0},{"parameter_in_range",1,0.9,1.1}}
Add(MODE_TXT)
---------------------------------------------------------------------------TWS-------------------------------------
PULSE_TXT 					    = CreateElement "ceStringPoly"
PULSE_TXT.name 				    = "menu"
PULSE_TXT.material 			    = UFD_GRN
PULSE_TXT.value 				= "PRF"
PULSE_TXT.stringdefs 		    = {0.0050, 0.0050, 0.0004, 0.001}
PULSE_TXT.alignment 			= "CenterCenter"
PULSE_TXT.formats 			    = {"%s"}
PULSE_TXT.h_clip_relation       = h_clip_relations.COMPARE
PULSE_TXT.level 				= 2
PULSE_TXT.init_pos 			    = {-0.30,-0.975, 0}
PULSE_TXT.init_rot 			    = {0, 0, 0}
PULSE_TXT.element_params 	    = {"MFD_OPACITY","PMFD_RDR_PAGE"}
PULSE_TXT.controllers		    =   {{"opacity_using_parameter",0},{"parameter_in_range",1,0.9,1.1}}
Add(PULSE_TXT)
-------------------------------------------------------------------------------------------------------------------
---------------------------------------------------------------------------RWS-------------------------------------
Rpwr_TXT 					    = CreateElement "ceStringPoly"
Rpwr_TXT.name 				    = "menu"
Rpwr_TXT.material 			    = UFD_GRN
Rpwr_TXT.value 				    = "POWER"
Rpwr_TXT.stringdefs 		    = {0.0050, 0.0050, 0.0004, 0.001}
Rpwr_TXT.alignment 			    = "CenterCenter"
Rpwr_TXT.formats 			    = {"%s"}
Rpwr_TXT.h_clip_relation        = h_clip_relations.COMPARE
Rpwr_TXT.level 				    = 2
Rpwr_TXT.init_pos 			    = {0.62,-0.975, 0}
Rpwr_TXT.init_rot 			    = {0, 0, 0}
Rpwr_TXT.element_params 	    = {"MFD_OPACITY","PMFD_RDR_PAGE"}
Rpwr_TXT.controllers		    =   {{"opacity_using_parameter",0},{"parameter_in_range",1,0.9,1.1}}
Add(Rpwr_TXT)
---------------------------------------------------------------------------RWS-------------------------------------
MENUTEXT 					    = CreateElement "ceStringPoly"
MENUTEXT.name 				    = "menu"
MENUTEXT.material 			    = UFD_FONT
MENUTEXT.value 				    = "MENU"
MENUTEXT.stringdefs 		    = {0.0050, 0.0050, 0.0004, 0.001}
MENUTEXT.alignment 			    = "CenterCenter"
MENUTEXT.formats 			    = {"%s"}
MENUTEXT.h_clip_relation        = h_clip_relations.COMPARE
MENUTEXT.level 				    = 2
MENUTEXT.init_pos 			    = {0.01,-0.975, 0}
MENUTEXT.init_rot 			    = {0, 0, 0}
MENUTEXT.element_params 	    = {"MFD_OPACITY","PMFD_RDR_PAGE"}
MENUTEXT.controllers		    =   {{"opacity_using_parameter",0},{"parameter_in_range",1,0.9,1.1}}
Add(MENUTEXT)
----------------------------------------------------------------------------------------------------------------
LBLTXT                      = CreateElement "ceTexPoly"
LBLTXT.name    			    = "BG"
LBLTXT.material			    = LABLE_TEXT
LBLTXT.change_opacity 		= false
LBLTXT.collimated 			= false
LBLTXT.isvisible 			= true
LBLTXT.init_pos 			= {0, 0, 0} --L-R,U-D,F-B
LBLTXT.init_rot 			= {0, 0, 0}
LBLTXT.element_params 		= {"MFD_OPACITY","PMFD_RDR_PAGE"}--this may not be bneeded check when more pages done for backlight on page 7 SMS fc3 bs
LBLTXT.controllers			= {{"opacity_using_parameter",0},{"parameter_in_range",1,0.9,1.1}}--MENU PAGE = 1
LBLTXT.level 				= 2
LBLTXT.h_clip_relation     = h_clip_relations.COMPARE
vertices(LBLTXT,2.1)
Add(LBLTXT)
--------------------------------------------------------------------------------RADAR PICTURE------------------------------
-- Plan view of the tracks from Systems/Radar.lua: heading up, own-ship in the middle, the whole circle around
-- the jet. Rings at the range scale (on the right, between the range arrows) and half of it.

RADAR_PICTURE_MAX_TRACKS = 32 -- must match MAX_TRACKS in Systems/Radar.lua

local PICTURE_RADIUS = 0.8 -- must match PICTURE_RADIUS in Systems/Radar.lua
local PICTURE_LINE   = 0.008
local TRACK_SIZE     = 0.025

local PICTURE_GREEN  = MakeMaterial(nil, GreenColor)
local PICTURE_YELLOW = MakeMaterial(nil, {255, 255, 0, 255})

local function picture_size() return {0.0050, 0.0050, 0.0004, 0.001} end

-- Everything is passed in rather than read back from the element: DCS elements do not return what was assigned
local function add_on_radar_page(element, init_pos, params, controllers)
	element.init_pos        = init_pos or {0, 0, 0}
	element.h_clip_relation = h_clip_relations.COMPARE
	element.level           = 2
	element.element_params  = params or {"MFD_OPACITY", "PMFD_RDR_PAGE"}
	element.controllers     = controllers or {{"opacity_using_parameter", 0}, {"parameter_in_range", 1, 0.9, 1.1}}
	Add(element)
end

local function add_radar_mesh(name, material, vertices_and_indices, params, controllers)
	local mesh         = CreateElement "ceMeshPoly"
	mesh.name          = name
	mesh.primitivetype = "triangles"
	mesh.vertices      = vertices_and_indices[1]
	mesh.indices       = vertices_and_indices[2]
	mesh.material      = material
	add_on_radar_page(mesh, nil, params, controllers)
end

local function add_radar_text(name, value, init_pos, params, controllers, formats)
	local text      = CreateElement "ceStringPoly"
	text.name       = name
	text.material   = UFD_GRN
	text.value      = value
	text.stringdefs = picture_size()
	text.alignment  = "CenterCenter"
	text.formats    = formats or {"%s"}
	add_on_radar_page(text, init_pos, params, controllers)
end

local function ring(radius, width, segments)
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
	return {vertices, indices}
end

local function square_outline(half, width)
	local inner = half - width
	return {
		{{-half, half}, {half, half}, {half, -half}, {-half, -half}, {-inner, inner}, {inner, inner}, {inner, -inner}, {-inner, -inner}},
		{0, 1, 5, 0, 5, 4,  1, 2, 6, 1, 6, 5,  2, 3, 7, 2, 7, 6,  3, 0, 4, 3, 4, 7},
	}
end

local function bar(half_width, half_height)
	return {{{-half_width, half_height}, {half_width, half_height}, {half_width, -half_height}, {-half_width, -half_height}}, {0, 1, 2, 2, 3, 0}}
end

add_radar_mesh("radar_ring_full", PICTURE_GREEN, ring(PICTURE_RADIUS, PICTURE_LINE, 72))
add_radar_mesh("radar_ring_half", PICTURE_GREEN, ring(PICTURE_RADIUS / 2, PICTURE_LINE, 48))
add_radar_mesh("radar_ownship_wings", PICTURE_GREEN, bar(0.04, PICTURE_LINE / 2))
add_radar_mesh("radar_ownship_fuselage", PICTURE_GREEN, bar(PICTURE_LINE / 2, 0.04))

add_radar_text("radar_range", "", {0.90, 0.375, 0}, {"MFD_OPACITY", "PMFD_RDR_PAGE", "RADAR_RANGE_NM"},
	{{"opacity_using_parameter", 0}, {"parameter_in_range", 1, 0.9, 1.1}, {"text_using_parameter", 2, 0}}, {"%.0f"})

-- What the radar is doing: RADAR_PWR from Systems/Radar.lua, RADAR_MODE from avSimpleRadar (1 search, 2 acquiring, 3 tracking)
local STATES = {
	{name = "radar_state_off",  value = "OFF",  power = 0, mode = nil},
	{name = "radar_state_srch", value = "SRCH", power = 1, mode = 1},
	{name = "radar_state_acq",  value = "ACQ",  power = 1, mode = 2},
	{name = "radar_state_stt",  value = "STT",  power = 1, mode = 3},
}
for _, state in ipairs(STATES) do
	local controllers = {{"opacity_using_parameter", 0}, {"parameter_in_range", 1, 0.9, 1.1}, {"parameter_in_range", 2, state.power - 0.1, state.power + 0.1}}
	if state.mode then
		controllers[#controllers + 1] = {"parameter_in_range", 3, state.mode - 0.1, state.mode + 0.1}
	end
	add_radar_text(state.name, state.value, {0, 0.90, 0}, {"MFD_OPACITY", "PMFD_RDR_PAGE", "RADAR_PWR", "RADAR_MODE"}, controllers)
end

-- One symbol per RADAR_SYM_xx_KIND: 1 unknown, a yellow square; 2 IFF friendly, a green circle
local TRACK_SYMBOLS = {
	{kind = 1, material = PICTURE_YELLOW, shape = square_outline(TRACK_SIZE, PICTURE_LINE)},
	{kind = 2, material = PICTURE_GREEN,  shape = ring(TRACK_SIZE, PICTURE_LINE, 16)},
}
for i = 1, RADAR_PICTURE_MAX_TRACKS do
	local prefix = string.format("RADAR_SYM_%02d_", i)
	for _, symbol in ipairs(TRACK_SYMBOLS) do
		add_radar_mesh("radar_track_" .. i .. "_" .. symbol.kind, symbol.material, symbol.shape,
			{"MFD_OPACITY", "PMFD_RDR_PAGE", prefix .. "X", prefix .. "Y", prefix .. "KIND"},
			{
				{"opacity_using_parameter", 0},
				{"parameter_in_range", 1, 0.9, 1.1},
				{"move_left_right_using_parameter", 2, 1, 0},
				{"move_up_down_using_parameter", 3, 1, 0},
				{"parameter_in_range", 4, symbol.kind - 0.1, symbol.kind + 0.1},
			})
	end
end
----------------------------------------------------------------------------------------------------------------

----------------------------------------------------------------------------------------------------------------

----------------------------------------------------------------------------------------------------------------

----------------------------------------------------------------------------------------------------------------

----------------------------------------------------------------------------------------------------------------

----------------------------------------------------------------------------------------------------------------

----------------------------------------------------------------------------------------------------------------

----------------------------------------------------------------------------------------------------------------

----------------------------------------------------------------------------------------------------------------

----------------------------------------------------------------------------------------------------------------

----------------------------------------------------------------------------------------------------------------

----------------------------------------------------------------------------------------------------------------

----------------------------------------------------------------------------------------------------------------
