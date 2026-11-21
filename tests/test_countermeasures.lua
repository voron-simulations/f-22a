-- Systems/Countermeasures.lua: chaff/flare commands, dispensers, cockpit lights and the continuous program
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check = support.check

local function new_env(chaff, flare, power)
	local env = {}
	local drops, args, listened = {}, {}, {}
	local params = { MAIN_POWER = power }
	local ws = {
		get_chaff_count = function(self) return chaff end,
		get_flare_count = function(self) return flare end,
		drop_chaff = function(self, n, d) chaff = chaff - n; drops[#drops+1] = "C" .. d end,
		drop_flare = function(self, n, d) flare = flare - n; drops[#drops+1] = "F" .. d end,
	}
	local panel = { set_argument_value = function(self, a, v) args[a] = v end }
	setmetatable(env, {__index = _G})
	env.LockOn_Options = { script_path = root .. "/" }
	env.GetSelf = function() return { listen_command = function(self, c) listened[c] = true end } end
	env.make_default_activity = function() end
	env.get_param_handle = function(name) return { get = function() return params[name] end, set = function(_, v) params[name] = v end } end
	env.dofile = function(path) local f = assert(loadfile(path)); setfenv(f, env); f() end
	local devices_ref
	env.GetDevice = function(id) if id == 0 then return panel elseif id == env.devices.WEAPON_SYSTEM then return ws end error("unexpected device " .. tostring(id)) end
	local f = assert(loadfile(root .. "/Systems/Countermeasures.lua")); setfenv(f, env); f()
	env.post_initialize()
	return env, drops, args, listened, params
end

local function join(t) return table.concat(t, ",") end

do local env, drops, _, listened = new_env(10, 10, 0)
	check(listened[77] and listened[176] and listened[357] and listened[358], "listens to stock CM commands")
	env.SetCommand(358, 1); env.SetCommand(357, 1); env.SetCommand(176, 1)
	check(#drops == 0, "nothing dispensed without main power")
end
do local env, drops = new_env(10, 10, 1)
	env.SetCommand(358, 1); env.SetCommand(357, 1); env.SetCommand(176, 1)
	check(join(drops) == "C0,F1,C0,F1", "chaff/flare/salvo alternate dispensers: " .. join(drops))
end
do local env, drops, args = new_env(0, 5, 1)
	env.SetCommand(358, 1); env.SetCommand(176, 1); env.update()
	check(join(drops) == "F0", "empty chaff skipped, flare still released: " .. join(drops))
	check(args[254] == 1 and args[255] == 0, "chaff light on when empty, flare light off")
end
do local env, drops = new_env(10, 10, 1)
	env.SetCommand(77, 1)
	for _ = 1, 50 do env.update() end -- 2.5 s
	check(#drops == 6, "continuous program: 3 salvos in 2.5 s, got " .. #drops / 2)
	env.SetCommand(77, 1)
	for _ = 1, 50 do env.update() end
	check(#drops == 6, "continuous program stops on second toggle")
end
do local env, drops, _, _, params = new_env(10, 10, 1)
	env.SetCommand(77, 1); env.update(); params.MAIN_POWER = 0
	for _ = 1, 50 do env.update() end
	params.MAIN_POWER = 1
	for _ = 1, 50 do env.update() end
	check(#drops == 2, "power loss cancels the program (no auto-resume)")
end
do local env, drops = new_env(1, 1, 1)
	env.SetCommand(77, 1)
	for _ = 1, 100 do env.update() end
	check(#drops == 2, "program stops when both are used up")
end
support.finish()
