-- Systems/RWR.lua threat symbols and the RWR page on all three MFDs
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check, near, dcs_elements = support.check, support.near, support.dcs_elements
local function close(a, b) return math.abs(a - b) < 1e-6 end

---------------------------------------------------------------- RWR device
local params = {}
local env = setmetatable({}, {__index = _G})
env.LockOn_Options = {script_path = root .. "/"}
env.get_param_handle = function(name) return {get = function() return params[name] or 0 end, set = function(_, v) params[name] = v end} end
local f = assert(loadfile(root .. "/Systems/RWR.lua")); setfenv(f, env); f()
check(env.MaxThreats == 10 and #env.eyes == 4 and env.device_timer_dt > 0, "avSimpleRWR config globals present")

local function contact(i, az, power, signal, gtype, time)
	local p = string.format("RWR_CONTACT_%02d_", i)
	params[p .. "AZIMUTH"], params[p .. "POWER"], params[p .. "SIGNAL"], params[p .. "GENERAL_TYPE"], params[p .. "TIME"] = az, power, signal, gtype, time
end
local function sym(i, k) return params[string.format("RWR_SYM_%02d_", i) .. k] end

env.post_initialize()
check(sym(1, "SIGNAL") == 0 and sym(10, "SIGNAL") == 0, "all symbols hidden after init")

contact(1, 0, 0.0001, 1, 1, 0.5)          -- weak aircraft dead ahead, search
contact(2, math.pi / 2, 1, 2, 2, 0.5)     -- strong SAM on the right, lock
contact(3, math.pi, 0.5, 3, 3, 0.5)       -- ship behind, launch
contact(4, 0, 0.5, 1, 7, 0.5)             -- unknown general type
contact(5, 0, 0.5, 1, 1, 5.0)             -- stale
contact(6, 0, 0, 1, 1, 0.5)               -- no power -> empty slot

params.MAIN_POWER = 0; env.update()
check(sym(1, "SIGNAL") == 0, "nothing plotted without main power")

params.MAIN_POWER = 1; env.update()
check(close(sym(1, "X"), 0) and math.abs(sym(1, "Y") - 0.8) < 1e-3, "weak contact ahead plots at top edge")
check(sym(1, "TEXT") == "A" and sym(1, "SIGNAL") == 1, "aircraft letter A, search")
check(close(sym(2, "X"), 0.15) and close(sym(2, "Y"), 0), "strong contact on the right plots right near centre")
check(sym(2, "TEXT") == "S" and sym(2, "SIGNAL") == 2, "surface letter S, lock")
check(close(sym(3, "X"), 0) and close(sym(3, "Y"), -0.475), "contact behind plots below centre")
check(sym(3, "TEXT") == "N" and sym(3, "SIGNAL") == 3, "ship letter N, launch")
check(sym(4, "TEXT") == "U", "unknown type letter U")
check(sym(5, "SIGNAL") == 0, "stale contact hidden")
check(sym(6, "SIGNAL") == 0, "empty slot hidden")

---------------------------------------------------------------- RWR page on every MFD
for _, mfd in ipairs({{"MFD_LEFT", "LMFD_RWR_PAGE"}, {"MFD_CENTER", "CMFD_RWR_PAGE"}, {"MFD_RIGHT", "RMFD_RWR_PAGE"}}) do
	local folder, page_param = mfd[1], mfd[2]
	local CreateElement, Add, elements = dcs_elements()
	local penv = setmetatable({}, {__index = _G})
	penv.LockOn_Options = {script_path = root .. "/", common_script_path = "COMMON/"}
	-- Only the shared page builder is real; definitions/fonts/materials are DCS/mod globals, stubbed below
	penv.dofile = function(path) if path:find("RWR/mfd_page.lua", 1, true) then local h = assert(loadfile(path)); setfenv(h, penv); h() end end
	penv.SetScale = function() end
	penv.FOV = "FOV"
	penv.h_clip_relations = {COMPARE = "COMPARE", REWRITE_LEVEL = "REWRITE", INCREASE_IF_LEVEL = "INCREASE"}
	penv.MakeMaterial = function(tex, color) return {color = color} end
	penv.UFD_GRN, penv.UFD_YEL, penv.UFD_RED, penv.UFD_FONT = "GRN", "YEL", "RED", "WHITE"
	penv.CreateElement = CreateElement
	penv.Add = Add
	local g = assert(loadfile(root .. "/" .. folder .. "/rwr_page.lua")); setfenv(g, penv); g()

	local symbols, meshes_ok, all_paged, menu = 0, true, true, false
	for _, e in ipairs(elements) do
		if e.kind == "ceStringPoly" and e.name:find("^RWR_SYM_") then symbols = symbols + 1 end
		if e.kind == "ceMeshPoly" or e.kind == "ceTexPoly" then
			if type(e.indices) ~= "table" or type(e.vertices) ~= "table" or #e.indices % 3 ~= 0 then meshes_ok = false
			else for _, idx in ipairs(e.indices) do if idx < 0 or idx >= #e.vertices then meshes_ok = false end end end
		end
		if e.level == 2 and e.element_params[2] ~= page_param then all_paged = false end
		if e.value == "MENU" then menu = true end
	end
	check(symbols == 30, folder .. ": 3 colour variants x 10 symbols, got " .. symbols)
	check(meshes_ok, folder .. ": every mesh has valid vertices/indices")
	check(all_paged, folder .. ": every visible element is gated on " .. page_param)
	check(menu, folder .. ": MENU label present")
	check(penv.RWR_SCOPE_MAX_SYMBOLS == env.MaxThreats, folder .. ": scope slots match RWR MaxThreats")
end

support.finish()
