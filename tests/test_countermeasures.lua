-- Systems/Countermeasures.lua: chaff/flare dispensing from the WEAPON_SYSTEM device's cartridges
local root = arg[1]
local support = dofile((arg[0]:match("^(.*[/\\])") or "") .. "support.lua")
local check = support.check

-- Commands bound in Input/F-22A (see test_input.lua)
local CHAFF, FLARE, SALVO, PROGRAM = 10160, 10161, 10162, 10163
local GUN_ON, GUN_OFF, PICKLE_ON, PICKLE_OFF = 84, 85, 350, 351
local CHAFF_LIGHT_ARG, FLARE_LIGHT_ARG = 254, 255

local function new_env(chaff, flare, power)
	local env = setmetatable({}, {__index = _G})
	local drops, listened, args = {}, {}, {}
	local params = {MAIN_POWER = power}
	local dev = {listen_command = function(_, c) listened[c] = true end}
	-- The cartridges belong to the weapon system (avSimpleWeaponSystem)
	local weapon_system = {
		get_chaff_count = function() return chaff end,
		get_flare_count = function() return flare end,
		-- A dispenser index is recorded when one is passed
		drop_chaff = function(_, n, d) chaff = chaff - n; drops[#drops + 1] = "C" .. (d or "") end,
		drop_flare = function(_, n, d) flare = flare - n; drops[#drops + 1] = "F" .. (d or "") end,
	}
	local main_panel = {set_argument_value = function(_, arg, v) args[arg] = v end}
	env.LockOn_Options = {script_path = root .. "/"}
	env.GetSelf = function() return dev end
	env.make_default_activity = function() end
	env.get_param_handle = function(name) return {get = function() return params[name] end, set = function(_, v) params[name] = v end} end
	env.dofile = function(path) local f = assert(loadfile(path)); setfenv(f, env); f() end
	local f = assert(loadfile(root .. "/Systems/Countermeasures.lua")); setfenv(f, env); f()
	env.GetDevice = function(id)
		if id == 0 then return main_panel end
		assert(id == env.devices.WEAPON_SYSTEM, "unexpected GetDevice(" .. tostring(id) .. ")")
		return weapon_system
	end
	env.post_initialize()
	return {env = env, drops = drops, listened = listened, params = params, args = args}
end

local function join(t) return table.concat(t, ",") end

do local a = new_env(10, 10, 1)
	check(a.listened[CHAFF] and a.listened[FLARE] and a.listened[SALVO] and a.listened[PROGRAM], "listens to the F-22A countermeasure commands")
	check(not (a.listened[GUN_ON] or a.listened[GUN_OFF] or a.listened[PICKLE_ON] or a.listened[PICKLE_OFF]),
		"leaves gun and pickle commands to the weapon system")
end
do local a = new_env(10, 10, 0)
	a.env.SetCommand(CHAFF, 1); a.env.SetCommand(FLARE, 1); a.env.SetCommand(SALVO, 1)
	check(#a.drops == 0, "nothing dispensed without main power")
end
do local a = new_env(10, 10, 1)
	a.env.SetCommand(CHAFF, 1); a.env.SetCommand(FLARE, 1); a.env.SetCommand(SALVO, 1)
	-- Without a dispenser they came out behind the jet. Flares sent to dispenser 0 never came out:
	-- chaff is loaded there, flares in dispenser 1.
	check(join(a.drops) == "C0,F1,C0,F1", "chaff, flare and salvo drop one each, chaff from dispenser 0, flares from 1: " .. join(a.drops))
end
do local a = new_env(0, 5, 1)
	a.env.SetCommand(CHAFF, 1); a.env.SetCommand(SALVO, 1); a.env.update()
	check(join(a.drops) == "F1", "empty chaff skipped, flare still released: " .. join(a.drops))
end
do local a = new_env(10, 10, 1)
	a.env.SetCommand(PROGRAM, 1)
	for _ = 1, 50 do a.env.update() end -- 2.5 s
	check(#a.drops == 6, "continuous program: 3 salvos in 2.5 s, got " .. #a.drops / 2)
	a.env.SetCommand(PROGRAM, 1)
	for _ = 1, 50 do a.env.update() end
	check(#a.drops == 6, "continuous program stops on second toggle")
end
do local a = new_env(10, 10, 1)
	a.env.SetCommand(PROGRAM, 1); a.env.update()
	a.env.SetCommand(CHAFF, 1)
	for _ = 1, 20 do a.env.update() end -- 1 s: the next salvo
	check(join(a.drops) == "C0,F1,C0,C0,F1", "a single chaff during the program leaves its salvos whole: " .. join(a.drops))
end
do local a = new_env(10, 10, 1)
	a.env.SetCommand(PROGRAM, 1); a.env.update(); a.params.MAIN_POWER = 0
	for _ = 1, 50 do a.env.update() end
	a.params.MAIN_POWER = 1
	for _ = 1, 50 do a.env.update() end
	check(#a.drops == 2, "power loss cancels the program (no auto-resume)")
end
do local a = new_env(1, 1, 1)
	a.env.SetCommand(PROGRAM, 1)
	for _ = 1, 100 do a.env.update() end
	check(#a.drops == 2, "program stops when both are used up")
end
do local a = new_env(1, 2, 1)
	a.env.update()
	check(a.args[CHAFF_LIGHT_ARG] == 0 and a.args[FLARE_LIGHT_ARG] == 0, "cockpit lights off while cartridges remain")
	a.env.SetCommand(CHAFF, 1); a.env.update()
	check(a.args[CHAFF_LIGHT_ARG] == 1 and a.args[FLARE_LIGHT_ARG] == 0, "chaff light on once chaff is used up")
end
support.finish()
