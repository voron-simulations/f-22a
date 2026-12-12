-- Systems/MFD_System.lua: OSB page switching, including the RWR pages
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check = support.check

local params = {}
local function stub() return 0 end
local base_data = setmetatable({}, {__index = function() return stub end})
local env = setmetatable({}, {__index = function(_, k) local v = _G[k]; if v ~= nil then return v end; return stub end})
env.LockOn_Options = {script_path = root .. "/", init_conditions = {birth_place = "AIR_HOT"}}
env.dofile = function(path) local f = assert(loadfile(path)); setfenv(f, env); f() end
env.get_base_data = function() return base_data end
env.get_param_handle = function(name) return {get = function() return params[name] or 0 end, set = function(_, v) params[name] = v end} end
env.GetSelf = function() return setmetatable({}, {__index = function() return stub end}) end
local dispatched = {}
env.dispatch_action = function(_, command) dispatched[#dispatched + 1] = command end
local f = assert(loadfile(root .. "/Systems/MFD_System.lua")); setfenv(f, env); f()
env.post_initialize()

local function press(cmd) env.SetCommand(cmd, 1); env.update() end
local function only(prefix, page)
	for _, name in ipairs({"MENU", "ENG", "FCS", "FUEL", "ADI", "BAY", "CHECKLIST", "SMS", "HSI", "RWR"}) do
		local v = params[prefix .. "_" .. name .. "_PAGE"] or 0
		if (name == page) ~= (v == 1) then return false, prefix .. "_" .. name .. "_PAGE=" .. v end
	end
	return true
end
local function check_only(prefix, page, msg) local ok, why = only(prefix, page); check(ok, msg .. (why and (" (" .. why .. ")") or "")) end

params.MAIN_POWER = 1
env.update()

-- left: ENG -> MENU (OSB 1) -> RWR (OSB 9) -> MENU (OSB 1)
press(10061); check_only("LMFD", "MENU", "left: OSB 1 from ENG opens MENU")
press(10069); check_only("LMFD", "RWR", "left: OSB 9 on MENU opens RWR")
press(10061); check_only("LMFD", "MENU", "left: OSB 1 on RWR returns to MENU")
press(10073); check_only("LMFD", "SMS", "left: OSB 13 on MENU still opens SMS")

-- center: BAY -> MENU (OSB 1) -> RWR (OSB 13) -> MENU (OSB 1)
press(10111); check_only("CMFD", "MENU", "center: OSB 1 from BAY opens MENU")
press(10123); check_only("CMFD", "RWR", "center: OSB 13 on MENU opens RWR")
press(10111); check_only("CMFD", "MENU", "center: OSB 1 on RWR returns to MENU")

-- right: FUEL -> MENU (OSB 1) -> RWR (OSB 13), screen not masked
press(10091); check_only("RMFD", "MENU", "right: OSB 1 from FUEL opens MENU")
press(10103); check_only("RMFD", "RWR", "right: OSB 13 on MENU opens RWR")
check(params.RMFD_MASK == 0, "right: RWR page keeps the F-15C TEWS behind the screen")
dispatched = {}
press(env.device_commands.Button_35) -- the cockpit OSB 15 click
check(#dispatched == 0, "right: OSB 15 on RWR no longer sends the F-15C TEWS mode key")

-- RWR pages go dark without main power
press(10069) -- left back to RWR? left is on SMS; go via menu
press(10073); press(10069); check_only("LMFD", "RWR", "left: back on RWR via SMS -> MENU -> RWR")
params.MAIN_POWER = 0; params.APU_RPM_STATE = 2; env.update()
check(params.LMFD_RWR_PAGE == 0 and params.CMFD_RWR_PAGE == 0, "RWR pages off without main power")

support.finish()
