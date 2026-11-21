-- HUD: measured glass data, indicator declaration, collimator init and page elements
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check, near, dcs_elements = support.check, support.near, support.dcs_elements

local function sandbox(extra)
	local env = setmetatable({}, {__index = _G})
	env.LockOn_Options = {script_path = root .. "/", common_script_path = "COMMON/"}
	env.dofile = function(path)
		if path:sub(1, 7) == "COMMON/" then return end -- DCS common scripts: stubbed below
		local h = assert(loadfile(path)); setfenv(h, env); h()
	end
	for k, v in pairs(extra or {}) do env[k] = v end
	return env
end
local function run(env, path) local h = assert(loadfile(root .. "/" .. path)); setfenv(h, env); h(); return env end

---------------------------------------------------------------- measured glass
local g = run(sandbox(), "HUD/glass.lua")
check(type(g.HUD_GLASS) == "table" and type(g.HUD_FRAME) == "table", "glass.lua defines HUD_GLASS and HUD_FRAME")
local glass, frame = g.HUD_GLASS, g.HUD_FRAME
check(near(glass.center[1], 0.7994, 1e-4) and near(glass.center[2], -0.1172, 1e-4) and near(glass.center[3], 0, 1e-4), "glass centre matches the EDM measurement")
check(near(glass.tilt, -13.96, 0.01), "glass tilt matches the EDM measurement (top toward the pilot)")
local inside, n = true, #glass.outline
local turns = {}
for i = 1, n do
	local p, q, r = glass.outline[i], glass.outline[i % n + 1], glass.outline[(i + 1) % n + 1]
	if math.abs(p[1]) > 0.0988 or p[2] < -0.1219 or p[2] > 0.1138 then inside = false end
	local cross = (q[1] - p[1]) * (r[2] - q[2]) - (q[2] - p[2]) * (r[1] - q[1])
	turns[cross > 0 and "left" or "right"] = true
end
local convex = not (turns.left and turns.right) -- a fan from one vertex only covers a convex outline
check(n >= 20 and inside, "outline has the measured extents (" .. n .. " points)")
check(convex, "outline is convex, so a triangle fan covers it")
check(frame.connectors[1] == "ICP_DISPLAY_CENTER" and frame.connectors[2] == "ICP_DISPLAY_BOTTOM" and frame.connectors[3] == "ICP_DISPLAY_RIGHT",
	"frame borrows the ICP display connectors (center, down, right)")

local shift = g.hud_frame_shift()
check(near(shift.sx_l, 0.7994 - 0.6717 - 0.003, 1e-4), "frame pushed forward to just in front of the glass, sx_l=" .. tostring(shift.sx_l))
check(shift.sy_l == nil and shift.sz_l == nil, "in-plane offset is left to the page, not to unverified sy_l/sz_l")
local right, up = g.hud_glass_offset()
check(near(right, -0.0335, 1e-4) and near(up, 0.1303, 1e-4), "glass centre offset from frame centre in the frame plane")

---------------------------------------------------------------- device_init declares the HUD
local denv = sandbox({mount_vfs_texture_archives = function() end})
run(denv, "device_init.lua")
local hud
for _, ind in ipairs(denv.indicators) do if ind[2]:find("HUD/init.lua", 1, true) then hud = ind end end
check(hud ~= nil and hud[1] == "ccIndicator", "device_init declares a ccIndicator for HUD/init.lua")
check(hud and hud[4][1][1] == "ICP_DISPLAY_CENTER" and near(hud[4][2].sx_l, shift.sx_l), "HUD indicator uses the ICP frame and the forward shift")

---------------------------------------------------------------- HUD/init.lua
local ienv = run(sandbox({
	indicator_types = {COMMON = 0, COLLIMATOR = 1},
	render_purpose = {GENERAL = 0, HUD_ONLY_VIEW = 1},
	auto_collimator_default_distance_factor = {3.5, 0.2, 0.1},
}), "HUD/init.lua")
check(ienv.indicator_type == 1, "HUD is a collimator indicator")
local f = ienv.collimator_default_distance_factor
check(f and f[1] == 3.5 and f[2] == 0 and f[3] == 0, "symbology origin on the boresight at DCS's default distance")
local page_file = ienv.page_subsets and ienv.page_subsets[ienv.pages[1][1]]
check(page_file and io.open(page_file) ~= nil, "page subset points to an existing file")

---------------------------------------------------------------- HUD/page.lua
local SCALE = 0.0005 -- metres per page unit; any value works if the page uses GetScale consistently
local CreateElement, Add, elements = dcs_elements()
local penv = sandbox({
	SetScale = function(s) penv_scale = s end,
	GetScale = function() return SCALE end,
	MILLYRADIANS = 2,
	h_clip_relations = {NULL = 0, COMPARE = 1, REWRITE_LEVEL = 2},
	blend_mode = {IBM_NO_WRITECOLOR = 0, IBM_REGULAR_ADDITIVE_ALPHA = 2},
	MakeMaterial = function(tex, color) return {color = color} end,
	MakeFont = function() return "FONT" end,
	CreateElement = CreateElement,
	Add = Add,
})
local scale_set
penv.SetScale = function(s) scale_set = s end
run(penv, page_file:sub(#root + 2))
check(scale_set == 2, "page uses MILLYRADIANS")

local by_name = {}
for _, e in ipairs(elements) do by_name[e.name] = e end
local mask = elements[1]
check(mask.h_clip_relation == 2 and mask.collimated == false and mask.isvisible == false, "first element is an invisible, non-collimated glass mask")
check(mask.z_enabled == true, "glass mask is depth-tested so the cockpit can hide it")
check(mask.init_rot and mask.init_rot[3] == glass.tilt, "glass mask tilted like the glass")
check(near(mask.init_pos[1], right / SCALE, 1e-6) and near(mask.init_pos[2], up / SCALE, 1e-6), "glass mask placed at the glass centre, in page units")
local mesh_ok = #mask.vertices == n + 1 and near(mask.vertices[2][1], glass.outline[1][1] / SCALE) and #mask.indices == 3 * n
check(mesh_ok, "glass mask is a fan over the outline, scaled to page units")

local level = mask.level
local function param_index(e, name) for i, p in ipairs(e.element_params or {}) do if p == name then return i - 1 end end end
local function controller(e, kind, name)
	local idx = param_index(e, name)
	for _, c in ipairs(e.controllers or {}) do if c[1] == kind and c[2] == idx then return c end end
end
local symbology, all_clipped, all_powered, refs_ok, meshes_ok = 0, true, true, true, true
for i, e in ipairs(elements) do
	if i > 1 and e.h_clip_relation ~= 0 then
		symbology = symbology + 1
		if not (e.h_clip_relation == 1 and e.level == level and e.collimated == true) then all_clipped = false; print("  unclipped: " .. tostring(e.name)) end
		local power = controller(e, "parameter_in_range", "MAIN_POWER")
		if not (power and power[3] == 0.9 and power[4] == 1.1) then all_powered = false; print("  unpowered: " .. tostring(e.name)) end
	end
	for _, c in ipairs(e.controllers or {}) do
		if type(c[2]) == "number" and c[1] ~= "opacity_using_parameter" or c[1] == "opacity_using_parameter" then
			if c[2] >= #(e.element_params or {}) then refs_ok = false; print("  bad param ref: " .. tostring(e.name) .. " " .. c[1]) end
		end
	end
	if e.kind == "ceMeshPoly" then
		if type(e.indices) ~= "table" or #e.indices % 3 ~= 0 then meshes_ok = false
		else for _, idx in ipairs(e.indices) do if idx < 0 or idx >= #e.vertices then meshes_ok = false end end end
	end
	if e.parent_element and not by_name[e.parent_element] then refs_ok = false; print("  missing parent: " .. e.parent_element) end
end
local outline_drawn = false
for _, e in ipairs(elements) do if e.name == "hud_glass_outline" then outline_drawn = true end end
check(not outline_drawn, "glass outline debug aid is off (placement confirmed in game)")
check(level ~= nil and symbology > 10, "symbology present (" .. symbology .. " elements)")
check(all_clipped, "all symbology is collimated and clipped to the glass level")
check(all_powered, "all symbology is gated on MAIN_POWER")
check(refs_ok, "controllers reference existing params; parents exist")
check(meshes_ok, "every mesh has valid indices")

local ladder = by_name.hud_ladder
check(ladder and ladder.kind == "ceSimple", "pitch ladder root exists")
local roll = ladder and controller(ladder, "rotate_using_parameter", "ADIROLL")
local pitch = ladder and controller(ladder, "move_up_down_using_parameter", "ADIPITCH")
check(roll and roll[3] == 1, "ladder rolls with ADIROLL like the MFD ADI")
-- Controller moves are metres in the frame plane (A-4E: gain 0.73 = eye-to-HUD distance), not page units
check(pitch and near(pitch[3], -1000 * SCALE, 1e-9), "ladder moves down 1 mrad per mrad of pitch, in metres")
local function label_at(text, deg)
	for _, e in ipairs(elements) do
		if e.value == text and e.parent_element == "hud_ladder" and near(e.init_pos[2], math.rad(deg) * 1000, 0.01) then return true end
	end
end
check(label_at("10", 10) and label_at("10", -10) and label_at("90", 90), "rung labels at their pitch angles, positive and negative")

local fpm = by_name.hud_fpm
check(fpm and near(controller(fpm, "move_up_down_using_parameter", "AOA")[3], -math.rad(1) * 1000 * SCALE, 1e-9), "FPM sits AoA (deg) below the boresight, in metres")
check(fpm and near(controller(fpm, "move_left_right_using_parameter", "SLIP")[3], 1000 * SCALE, 1e-9), "FPM shifts with sideslip (rad), in metres")
check(fpm and fpm.parent_element == nil, "FPM is body-referenced, not on the ladder")

-- AIM-9 seeker, from avSimpleWeaponSystem's WS_IR_MISSILE_* params (radians off the boresight)
for _, name in ipairs({"hud_ir_seeker", "hud_ir_lock"}) do
	local e = by_name[name]
	local shown = e and controller(e, "parameter_in_range", "HUD_IR_SEEKER")
	check(shown and shown[3] == 0.9 and shown[4] == 1.1, name .. " only with an AIM-9 selected")
	check(e and near(controller(e, "move_left_right_using_parameter", "WS_IR_MISSILE_TARGET_AZIMUTH")[3], 1000 * SCALE, 1e-9)
		and near(controller(e, "move_up_down_using_parameter", "WS_IR_MISSILE_TARGET_ELEVATION")[3], 1000 * SCALE, 1e-9),
		name .. " follows the seeker line of sight, in metres")
end
local lock = by_name.hud_ir_lock and controller(by_name.hud_ir_lock, "parameter_in_range", "WS_IR_MISSILE_LOCK")
check(lock and lock[3] == 0.9 and lock[4] == 1.1, "lock cue only while the seeker has a lock")
check(by_name.hud_ir_seeker and controller(by_name.hud_ir_seeker, "parameter_in_range", "WS_IR_MISSILE_LOCK") == nil,
	"seeker circle shows whether locked or not")

for _, p in ipairs({"IAS", "BAROALT", "NAV", "MACH", "GFORCE", "AOA"}) do
	local found = false
	for _, e in ipairs(elements) do if controller(e, "text_using_parameter", p) then found = true end end
	check(found, "readout for " .. p)
end

support.finish()
