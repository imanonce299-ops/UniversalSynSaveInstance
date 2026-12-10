-- Run from the repository root: lua tests/source_formatter.lua
local file = assert(io.open("saveinstance.luau", "rb"))
local implementation = file:read("*a")
file:close()
local helper = assert(implementation:match("%-%- BEGIN SOURCE FORMATTER(.-)%-%- END SOURCE FORMATTER"))
local warnings = 0
local env = setmetatable({
	warn = function()
		warnings = warnings + 1
	end,
}, { __index = _G })
local format, apply = assert(load(helper .. "\nreturn formatLuauSource, formatScriptSource", "formatter", "t", env))()
local checks = 0
local function equal(actual, expected)
	checks = checks + 1
	if actual ~= expected then
		error(("check %d:\nexpected %s\nreceived %s"):format(checks, tostring(expected), tostring(actual)))
	end
end
local function fixture(input, expected)
	local output = format(input)
	equal(output, expected)
	equal(format(output), output) -- Formatting must be idempotent.
end

fixture(
	"if ready then\nprint('ok')\nelseif other then\nwork()\nelse\nstop()\nend\n",
	"if ready then\n\tprint('ok')\nelseif other then\n\twork()\nelse\n\tstop()\nend\n"
)
fixture(
	"local function run()\nfor i = 1, 3 do\nrepeat\nstep()\nuntil done\nend\nend",
	"local function run()\n\tfor i = 1, 3 do\n\t\trepeat\n\t\t\tstep()\n\t\tuntil done\n\tend\nend"
)
fixture("local x = {\nfoo = {\n1,\n},\n}\n", "local x = {\n\tfoo = {\n\t\t1,\n\t},\n}\n")
fixture(
	"if x then\n-- end then repeat function {\nprint(\"end\", 'else')\nend",
	"if x then\n\t-- end then repeat function {\n\tprint(\"end\", 'else')\nend"
)
fixture(
	"if x then\nlocal s = [==[\n  keep this\n]==]\n--[=[\n  end\n]=]\nrun()\nend",
	"if x then\n\tlocal s = [==[\n  keep this\n]==]\n\t--[=[\n  end\n]=]\n\trun()\nend"
)
fixture("if x then\nlocal s = 'a\\\n  b'\nend", "if x then\n\tlocal s = 'a\\\n  b'\nend")
fixture("if x then\r\n  run()\r\n\r\nend\r\n", "if x then\r\n\trun()\r\n\r\nend\r\n")
fixture("local f = function()\nreturn {\n1,\n}\nend", "local f = function()\n\treturn {\n\t\t1,\n\t}\nend")
fixture("local x = if ready then 1 else 2\nprint(x)", "local x = if ready then 1 else 2\nprint(x)")
fixture("local s = `hello {if x then `a` else `b`}`", "local s = `hello {if x then `a` else `b`}`")
fixture("if x then\nprint(x)", "if x then\nprint(x)")
fixture("local s = [=[unfinished", "local s = [=[unfinished")
fixture("local s = 'unfinished", "local s = 'unfinished")
fixture("if x then run() end", "if x then\n\trun()\nend")
fixture("", "")
fixture(" \t\n", "\n")

fixture("local x=1;local y=x+2;print(x,y)", "local x = 1;\nlocal y = x + 2;\nprint(x, y)")
fixture("if x then run() else stop() end", "if x then\n\trun()\nelse\n\tstop()\nend")
fixture("local x=1e+3;local y=0x1p-2;local z=.5", "local x = 1e+3;\nlocal y = 0x1p-2;\nlocal z = .5")
fixture("local x=a-b;local y=-1;local z=a- -b", "local x = a - b;\nlocal y = -1;\nlocal z = a - -b")
fixture("local x=1\nif x then\nrun()\nend", "local x = 1\n\nif x then\n\trun()\nend")
fixture("local x=1\r\nif x then run() end", "local x = 1\r\n\r\nif x then\r\n\trun()\r\nend")
fixture("call(a,b); -- keep this comment\nnext()", "call(a, b); -- keep this comment\nnext()")
fixture("local s='a=b;c+d';local t=[=[x=y;end]=]", "local s = 'a=b;c+d';\nlocal t = [=[x=y;end]=]")
fixture("local x=1 -- x=y;a+b\nreturn x", "local x = 1 -- x=y;a+b\n\nreturn x")
fixture("for i=1,3 do work(i) end", "for i = 1, 3 do\n\twork(i)\nend")
fixture("repeat work() until done", "repeat\n\twork()\nuntil done")
fixture("local x=f(a;b)", "local x = f(a;b)") -- Never split a semicolon inside parentheses.

-- Compare execution before/after reflow, including chained calls and closures.
fixture("local x=(a)and(b)or(c)", "local x = (a) and (b) or (c)")
fixture("local x:number=1e-3\nx+=2\nx//=3", "local x:number = 1e-3\nx += 2\nx //= 3")
fixture("local x=a::number\nif x<2 then run() end", "local x = a::number\n\nif x < 2 then\n\trun()\nend")
fixture(
	"return function(u1)\nlocal u3=u1.PlayerData.completedEvents;\nreturn u3\nend",
	"return function(u1)\n\tlocal u3 = u1.PlayerData.completedEvents;\n\n\treturn u3\nend"
)
for _, input in ipairs({
	"local a=1e+3;local b=2;return a+b,b-a,-b",
	"local x=1;local f=function() return x end;return f()",
	"local t={a=1;b=2};return t.a,t.b",
	"local t={};for i=1,3 do t[i]=i*2 end;return t[1],t[3]",
	"local x=0;repeat x=x+1 until x==3;return x",
	"local function f() return function(x) return x end end;return f()(42)",
	"local s='x=y;end';local t=[=[a=b]=];return s,t",
}) do
	local expected = table.pack(assert(load(input))())
	local formatted = format(input)
	local actual = table.pack(assert(load(formatted))())
	equal(actual.n, expected.n)
	for index = 1, expected.n do
		equal(actual[index], expected[index])
	end
	equal(format(formatted), formatted)
end

local original = "if x then\nrun()\nend"
equal(apply(original, false), original)
equal(apply(original, true), "if x then\n\trun()\nend")
local instance = {}
equal(apply("local x=1;print(x)", true, instance), "local x = 1\nprint(x)")
equal(
	apply(original, function(source, object)
		equal(source, original)
		equal(object, instance)
		return "-- custom\n" .. source
	end, instance),
	"-- custom\n" .. original
)
for _, callback in ipairs({
	function()
		error("formatter failed")
	end,
	function()
		return nil
	end,
	function()
		return {}
	end,
	function()
		return ""
	end,
	"invalid option",
}) do
	equal(apply(original, callback, instance), original)
end
equal(apply("end", true), "end") -- Unbalanced input falls back safely.
equal(warnings, 5) -- Unsupported block layout is a safe skip, not an exception.

-- Exercise the actual source selection path, shared by XML and binary serialization.
local sourceFor = assert(
	implementation:match("(local function sourceFor%(instance, ldIgnoring%).-)\n\tlocal function replaceClassName")
)
local sourceEnv = setmetatable({
	report = { Count = function() end },
	reportPath = function()
		return "test script"
	end,
	SourceCache = { [instance] = "-- user source\n" },
	OPTIONS = { FormatSource = true },
	RecoverScriptsFromAssets = false,
	Enum = { RunContext = { Server = "Server", Client = "Client" } },
	index = function(object, key)
		return object[key]
	end,
	ldecompile = function()
		return original
	end,
	formatScriptSource = apply,
}, { __index = _G })
instance.LinkedSource = ""
instance.IsA = function(_, name)
	return name == "ModuleScript"
end
local selectSource = assert(load(sourceFor .. "\nreturn sourceFor", "sourceFor", "t", sourceEnv))()
equal(selectSource(instance, true), "-- Ignored")
equal(selectSource(instance), "-- user source\n") -- Comment-only cached source remains valid.
sourceEnv.SourceCache = false
local exported = selectSource(instance)
equal(exported:sub(-#"if x then\n\trun()\nend"), "if x then\n\trun()\nend")
sourceEnv.OPTIONS.FormatSource = false
equal(selectSource(instance):sub(-#"if x then\n\trun()\nend"), "if x then\n\trun()\nend")
sourceEnv.OPTIONS.FormatSource = true
sourceEnv.SaveBytecode = function()
	return "--[=[\n  bytecode end then\n]=]\n"
end
equal(selectSource(instance):find("bytecode end then", 1, true), nil)

local function guess(input)
	return apply(input, false, nil, true)
end
local function renameFixture(input, expected)
	equal(guess(input), expected)
	equal(guess(expected), expected)
end
renameFixture(
	"local u3 = context.PlayerData.completedEvents; return u3",
	"local completedEvents = context.PlayerData.completedEvents; return completedEvents"
)
renameFixture("local u4; u4 = context.NPCChat; return u4", "local npcChat; npcChat = context.NPCChat; return npcChat")
renameFixture(
	'local v6 = context.Utilities.createSound("Ambient", {}); return v6',
	'local ambientSound = context.Utilities.createSound("Ambient", {}); return ambientSound'
)
renameFixture(
	'local u11 = game:GetService("RunService"); return u11',
	'local runService = game:GetService("RunService"); return runService'
)
renameFixture(
	"return function(u11) local a = u11.Utilities; local b = u11.PlayerData; return u11 end",
	"return function(gameContext) local a = gameContext.Utilities; local b = gameContext.PlayerData; return gameContext end"
)
renameFixture(
	"local u11 = obj.Health; return {u11 = u11, text = 'u11'} -- u11\n",
	"local health = obj.Health; return {u11 = health, text = 'u11'}  \n"
)
renameFixture(
	"local u11 = obj.Health; local function f(u11) return u11 end; return u11, f(2)",
	"local health = obj.Health; local function f(argument) return argument end; return health, f(2)"
)
renameFixture(
	"local u11 = obj.Health; do local u11 = obj.Speed; print(u11) end; return u11",
	"local health = obj.Health; do local speed = obj.Speed; print(speed) end; return health"
)
renameFixture(
	"local u11 = obj.Health; local function f() return u11 end; return f()",
	"local health = obj.Health; local function f() return health end; return f()"
)
renameFixture(
	"local u11 = obj.Health; local u11 = u11 + 1; return u11",
	"local health = obj.Health; local value = health + 1; return value"
)
renameFixture(
	"local health = 1; local u11 = obj.Health; return health, u11",
	"local health = 1; local health2 = obj.Health; return health, health2"
)
renameFixture("local u11 = obj.Health; return health, u11", "local health2 = obj.Health; return health, health2")
renameFixture("local u11 = obj.Health; u11 = obj.Speed; return u11", "local value = obj.Health; value = obj.Speed; return value")
renameFixture(
	"local u11 = obj.Health; local u2 = obj.Health; return u11, u2",
	"local health = obj.Health; local health2 = obj.Health; return health, health2"
)
renameFixture("local u11: number = obj.Health; return u11", "local health: number = obj.Health; return health")
renameFixture("local u11 = obj.Health; return `value {u11}`", "local health = obj.Health; return `value {health}`")
renameFixture(
	"local u11 = if ready then obj.Health else obj.Speed; return u11",
    "local value = if ready then obj.Health else obj.Speed; return value"
)
renameFixture("local u11 = obj.Health; broken(", "local u11 = obj.Health; broken(")
renameFixture(
	"local u11 = obj.Health; return { [u11] = obj.u11, u11 = 'u11' }",
	"local health = obj.Health; return { [health] = obj.u11, u11 = 'u11' }"
)
renameFixture(
	"local u5; return { _init = function(u11) u5 = u11.EventManager.makeTouchEvent end, run = function() return u5 end }",
	"local makeTouchEvent; return { _init = function(argument) makeTouchEvent = argument.EventManager.makeTouchEvent end, run = function() return makeTouchEvent end }"
)
renameFixture(
	"local u11 = obj.Health; local u2 = obj.Health; return health2, u11, u2",
	"local health = obj.Health; local health3 = obj.Health; return health2, health, health3"
)
renameFixture(
	"local u11 = Instance.new('Part'); u11.Parent = workspace; return u11",
	"local part = Instance.new('Part'); part.Parent = workspace; return part"
)
renameFixture("local u11 = obj.Health\nu11 += 1\nreturn u11", "local health = obj.Health\nhealth += 1\nreturn health")
renameFixture(
	"local u11 = obj.Health; for u11, v1 in values do print(u11, v1) end; return u11",
	"local health = obj.Health; for key, item in values do print(key, item) end; return health"
)

renameFixture(
	"local u11 = obj.Health; return 0xE+u11, 0xbe-u11",
	"local health = obj.Health; return 0xE+health, 0xbe-health"
)
for _, input in ipairs({
	"local obj={Health=4}; local u11=obj.Health; return 0xE+u11,0xbe-u11,1e+3+u11,0x1p+2+u11",
	"local obj={Health=4}; local u11=obj.Health; local function f() return u11 end; return f()",
	"local obj={Health=4,Speed=9}; local u11=obj.Health; do local u11=obj.Speed; assert(u11==9) end; return u11",
	"local obj={Health=4}; local u11=obj.Health; local u11=u11+1; return u11",
	"local obj={Health=4}; local health=7; local u11=obj.Health; return health,u11",
	"local obj={Health=4}; local u11=obj.Health; local function f(u11) return u11 end; return u11,f(9)",
	"local obj={Health=4}; local u11=obj.Health; for u11=1,3 do assert(u11<4) end; return u11",
	"local obj={Health=4}; repeat local u11=obj.Health until u11==4; return true",
	"local obj={Health=4}; local u11=obj.Health; local t={}; function t:f(u11) return self,u11 end; return select(2,t:f(u11))",
	"local obj={Health=4}; local u11=obj.Health; local function u2(n) if n==0 then return u11 end; return u2(n-1) end; return u2(3)",
	"local obj={Health=4}; local u11=obj.Health; return function() return u11 end",
	"local obj={Health=4,Speed=9}; local u11=obj.Health; if true then local u11=obj.Speed; assert(u11==9) elseif false then local u11=obj.Speed end; return u11",
	"local obj={Health=4}; local health=10; local u11=obj.Health; local function f(health) return u11+health end; return f(2),health",
	"local obj={Health=4}; local u11=obj.Health; local function f() local u11=u11+1; return function() return u11 end end; return f()(),u11",
	"local obj={Health=4}; local u11=obj.Health; return ({u11=u11}).u11",
}) do
	local expected = table.pack(assert(load(input))())
	local renamed = guess(input)
	local actual = table.pack(assert(load(renamed))())
	equal(actual.n, expected.n)
	for index = 1, expected.n do
		if type(expected[index]) == "function" then
			equal(actual[index](), expected[index]())
		else
			equal(actual[index], expected[index])
		end
	end
	equal(guess(renamed), renamed)
end

equal(apply("local u11=obj.Health;return u11", true, nil, true), "local health = obj.Health\n\nreturn health")
equal(
	apply("local u11=obj.Health;return u11", function(text)
		return "-- custom\n" .. text
	end, nil, true),
	"-- custom\nlocal health=obj.Health;return health"
)
sourceEnv.SaveBytecode = false
sourceEnv.OPTIONS.FormatSource = false
sourceEnv.OPTIONS.GuessVariableNames = true
sourceEnv.ldecompile = function()
	return "local u3=context.PlayerData.completedEvents; return u3"
end
assert(
	selectSource(instance):find(
		"local completedEvents = context.PlayerData.completedEvents\n\nreturn completedEvents",
		1,
		true
	)
)
sourceEnv.SourceCache = { [instance] = "local u3=context.PlayerData.completedEvents; return u3" }
equal(selectSource(instance), "local completedEvents = context.PlayerData.completedEvents\n\nreturn completedEvents")
equal(sourceEnv.SourceCache[instance], "local u3=context.PlayerData.completedEvents; return u3")

local supplied = sourceEnv.SourceCache[instance]
local expectedOutput = "local completedEvents = context.PlayerData.completedEvents\n\nreturn completedEvents"
for _, options in ipairs({
	{},
	{ FormatSource = false, GuessVariableNames = false },
	{ FormatSource = true, GuessVariableNames = false },
	{ FormatSource = false, GuessVariableNames = true },
	{
		FormatSource = function()
			error("Custom formatter must be ignored")
		end,
		GuessVariableNames = false,
	},
}) do
	sourceEnv.OPTIONS = options
	equal(selectSource(instance), expectedOutput)
	equal(sourceEnv.SourceCache[instance], supplied)
	sourceEnv.SourceCache = false
	equal(selectSource(instance):sub(-#expectedOutput), expectedOutput)
	sourceEnv.SourceCache = { [instance] = supplied }
end

local annotated = apply("--!strict\nlocal u3 = context.PlayerData.completedEvents; return u3", false, nil, true, true)
equal(annotated:sub(1, 10), "--!strict\n")
equal(
	annotated:find("-- USSI inference: u3 -> completedEvents; original declaration line 2; heuristic name", 1, true)
		~= nil,
	true
)
equal(annotated:find("local completedEvents = context.PlayerData.completedEvents", 1, true) ~= nil, true)
equal(apply(annotated, false, nil, true, true), annotated)
local shadowAnnotated =
	apply("local u11=obj.Health; do local u11=obj.Speed; print(u11) end; return u11", false, nil, true, true)
equal(shadowAnnotated:find("u11 -> health", 1, true) ~= nil, true)
equal(shadowAnnotated:find("u11 -> speed", 1, true) ~= nil, true)
local semantic = "local obj={Health=4};local u11=obj.Health;local function f()return u11 end;return f()"
equal(assert(load(apply(semantic, true, nil, true, true)))(), assert(load(semantic))())

-- Screenshot-style typed constructor, context capture, and dot receiver.
local screenshot = [[-- Decompiled header
return function(u1) -- Line: 22
    local u2 = {};
    u2.__index = u2;
    function u2.new(p6: table) -- Line: 42
        -- upvalues: u1 (copy), u2 (copy)
        local surfaceGui = p6.surfaceGui;
        local v7 = u1.InputManager.createContext("BoardFocusView", {});
        local u8 = setmetatable({_surfaceGui = surfaceGui}, u2);
        return u8;
    end;
    function u2.Open(u9) -- Line: 87
        if u9._open then return end;
        u9._open = true;
    end;
    return u2;
end]]
local readable = apply(screenshot, true, {Name = "BoardFocusView"}, true)
for _, expected in ipairs({"return function(_p)", "local boardFocusView = {}", "function boardFocusView.new(options: table)",
    "_p.InputManager.createContext", "local instance = setmetatable", "function boardFocusView.Open(controller)", "controller._open"}) do
    equal(readable:find(expected, 1, true) ~= nil, true)
end
for _, unwanted in ipairs({"Decompiled header", "Line:", "upvalues:", "USSI inference:"}) do
    equal(readable:find(unwanted, 1, true), nil)
end
equal(apply(readable, true, {Name = "BoardFocusView"}, true), readable)
local namedFunction = guess("local function u4() -- Line: 1, Name: refreshView\n return 7 end; return u4()")
equal(namedFunction:find("local function refreshView()", 1, true) ~= nil, true)
equal(namedFunction:find("Line:", 1, true), nil)
equal(assert(load(namedFunction))(), 7)
local exportedFunction = guess("local function u4() return 7 end; local api={Refresh=u4}; return api.Refresh()")
equal(exportedFunction, "local function refresh() return 7 end; local api={Refresh=refresh}; return api.Refresh()")
equal(assert(load(exportedFunction))(), 7)
local assignedFunction = guess("local u4=function() return 8 end; local api={}; api.Refresh=u4; return api.Refresh()")
equal(assignedFunction, "local refresh=function() return 8 end; local api={}; api.Refresh=refresh; return api.Refresh()")
equal(assert(load(assignedFunction))(), 8)
local captured = "return function(u1) local function f() return u1.Value end; do local u1=3; assert(u1==3) end; return f() end"
local capturedOutput = guess(captured)
equal(capturedOutput:find("return function(_p)", 1, true) ~= nil, true)
equal(assert(load(capturedOutput))()({Value=12}), assert(load(captured))()({Value=12}))
local colliding = guess("local _p=3; return function(u1) return u1.Value+_p end")
equal(colliding:find("function(_p2)", 1, true) ~= nil, true)
equal(assert(load(colliding))()({Value=12}), 15)
local literal = apply('-- header\n--!strict\nlocal text="-- Line: 42"; local block=[=[-- upvalues: u1]=]; -- useful body comment\nreturn text,block', true, nil, true)
equal(literal:find('--!strict', 1, true) == 1, true)
equal(literal:find('"-- Line: 42"', 1, true) ~= nil, true)
equal(literal:find('[=[-- upvalues: u1]=]', 1, true) ~= nil, true)
equal(literal:find('-- useful body comment', 1, true), nil)
equal(apply("-- Decompilation failed", true, nil, true), "-- Decompilation failed")
renameFixture("local u1: number; u1 = obj.Health; print(u1)", "local _p: number; _p = obj.Health; print(_p)")
renameFixture("return function(p1: {surfaceGui: SurfaceGui, count: number?}) return p1.surfaceGui end",
    "return function(argument: {surfaceGui: SurfaceGui, count: number?}) return argument.surfaceGui end")
-- Unsupported type expressions must leave every binding unchanged.
renameFixture("local u1=obj.Health; local p1: typeof(u1)=u1; return p1", "local u1=obj.Health; local p1: typeof(u1)=u1; return p1")
-- Strip ordinary comments at every depth, even when templates prevent formatting.
local noisy = [[-- header
local text = `literal -- upvalues: keep {if true then `nested {"-- keep"}` else "}"}`
local function work() -- Line: 42, Name: work
    -- Upvalues : u5 (ref), u1 (copy)
    -- unrelated decompiler note
    local value = 1--[=[arbitrary block comment]=]+2
    return text, value -- trailing metadata
end
return work()]]
local clean = apply(noisy, true, nil, true)
for _, unwanted in ipairs({"-- header", "-- Line:", "-- Upvalues", "unrelated decompiler", "arbitrary block", "trailing metadata"}) do
    equal(clean:find(unwanted, 1, true), nil)
end
equal(clean:find('`literal -- upvalues: keep {if true then `nested {"-- keep"}` else "}"}`', 1, true) ~= nil, true)
equal(apply(clean, true, nil, true), clean)
local withoutComments = apply("--!strict\nlocal x=1--[=[noise]=]+2; -- note\nreturn x", false, nil, true)
equal(withoutComments:find("--!strict", 1, true) == 1, true)
equal(assert(load(withoutComments))(), 3)
equal(apply("-- Upvalues : no executable source", true, nil, true), "-- Upvalues : no executable source")
-- Uninitialized/ambiguous bindings still receive readable, scope-safe fallback names.
renameFixture("local v7; return v7", "local value; return value")
renameFixture("local v7, v8; return v7,v8", "local value, value2; return value,value2")
renameFixture("local value=1; local v7; return value,v7", "local value=1; local value2; return value,value2")
renameFixture("local v7; return value,v7", "local value2; return value,value2")
renameFixture("local v7=obj.Health; v7=obj.Speed; return v7", "local value=obj.Health; value=obj.Speed; return value")
renameFixture("local function v7(p2) return p2 end; return v7(3)", "local function callback(argument) return argument end; return callback(3)")
renameFixture("local v7=true; local v8=3; local v9='hello'; local v10={}; return v7,v8,v9,v10",
    "local flag=true; local numberValue=3; local text='hello'; local data={}; return flag,numberValue,text,data")
renameFixture("local v7=compute(); return v7", "local result=compute(); return result")
renameFixture("for v7=1,3 do print(v7) end", "for index=1,3 do print(index) end")
renameFixture("for v7,v8 in pairs(data) do print(v7,v8) end", "for key,item in pairs(data) do print(key,item) end")
renameFixture("local u1=obj.Health; return u1", "local _p=obj.Health; return _p")
renameFixture("local function run(u1) return function() return u1 end end; return run(4)()",
    "local function run(_p) return function() return _p end end; return run(4)()")
renameFixture("local u1=1; do local u1=2; print(u1) end; return u1", "local _p=1; do local _p2=2; print(_p2) end; return _p")
renameFixture("local _p=4; local u1=3; return _p,u1", "local _p=4; local _p2=3; return _p,_p2")
-- A free global or a public key called u1 is not the same thing as a local binding.
renameFixture("local v7=u1.Value; return {u1=v7, text='u1 v7'}", "local value=u1.Value; return {u1=value, text='u1 v7'}")
for _, sample in ipairs({
    "local v7; local function v8() return v7 end; v7=8; return v8()",
    "local v7=4; do local v7=v7+1; assert(v7==5) end; return v7",
    "local v7=4; local function v8(v7) return v7+1 end; return v7,v8(8)",
    "local v7=0; for v8=1,4 do v7=v7+v8 end; return v7",
    "local u1=4; local function f(u1) return function() return u1 end end; return u1,f(8)()",
    "local v7=2; repeat local v8=v7+1; v7=v8 until v8==5; return v7",
}) do
    local output = guess(sample)
    local expected, actual = table.pack(assert(load(sample))()), table.pack(assert(load(output))())
    equal(actual.n, expected.n)
    for index=1,expected.n do equal(actual[index],expected[index]) end
    equal(output:find("v%d+"),nil)
    equal(output:find("u1"),nil)
    equal(guess(output), output)
end
renameFixture("local v7 = if ready then obj.Health else other.Health; return v7", "local health = if ready then obj.Health else other.Health; return health")
renameFixture("return function(u1) local v7 = if u1.Ready then u1.Value elseif u1.Other then 2 else 3; return v7 end",
    "return function(_p) local value = if _p.Ready then _p.Value elseif _p.Other then 2 else 3; return value end")
renameFixture("local function v7(p2: number): number return p2 end; return v7(3)",
    "local function callback(argument: number): number return argument end; return callback(3)")
-- Descriptive inference continues through templates instead of falling back for the module.
renameFixture("local v7=obj.Health; return `value {v7}`", "local health=obj.Health; return `value {health}`")
renameFixture("local v7=Create('Frame')({Name='BagMenu'}); return v7", "local bagMenu=Create('Frame')({Name='BagMenu'}); return bagMenu")
renameFixture("local v7=context.RoundedFrame:new({}); local t={}; t.hpbar=v7; return v7", "local hpbar=context.RoundedFrame:new({}); local t={}; t.hpbar=hpbar; return hpbar")
renameFixture("local v7=Create('ImageLabel')({}); local t={}; t.selectionGui=v7; return v7", "local selectionGui=Create('ImageLabel')({}); local t={}; t.selectionGui=selectionGui; return selectionGui")
renameFixture("local v7=partyData[index]; return v7", "local partyMember=partyData[index]; return partyMember")
renameFixture("local Color3_fromRGB_ret=Color3.fromRGB(236,204,39); return Color3_fromRGB_ret", "local yellowColor=Color3.fromRGB(236,204,39); return yellowColor")
renameFixture("local v7=context.Network:get('PDS ', 'getParty'); return v7", "local partyResponse=context.Network:get('PDS ', 'getParty'); return partyResponse")
local siblings=guess("local function a(p7) return p7.Value end; local function b(p8) return p8.Value end; return a,b")
equal(siblings,"local function a(argument) return argument.Value end; local function b(argument) return argument.Value end; return a,b")
local left,right=assert(load(siblings))()
equal(left({Value=3}),3); equal(right({Value=4}),4)
local lexical="local v7=1; local function f() local v8=2; return v7,v8 end; return f()"
local expectedA,expectedB=assert(load(lexical))()
local actualA,actualB=assert(load(guess(lexical)))()
equal(actualA,expectedA); equal(actualB,expectedB)
renameFixture("local Color3_fromRGB_ret=Color3.fromRGB(236,204,39); local v7=Color3_fromRGB_ret; return v7",
    "local yellowColor=Color3.fromRGB(236,204,39); local yellowColor2=yellowColor; return yellowColor2")
renameFixture("local v7; local v8=v7; return v8", "local value; local value2=value; return value2")
fixture("local x=if ready then 1 else 2;print(x)", "local x = if ready then 1 else 2;\nprint(x)")
fixture("if ready then\nlocal text=`hello {name}`;print(text)\nend",
    "if ready then\n\tlocal text = `hello {name}`;\n\tprint(text)\nend")
fixture("local text=`line one\n  keep literal indentation\nlast`;print(text)",
    "local text = `line one\n  keep literal indentation\nlast`;\nprint(text)")
renameFixture("local v7={type='Call'}; if type(v7)=='table' then return v7.type end", "local data={type='Call'}; if type(data)=='table' then return data.type end")
renameFixture("local v7=obj.type; return v7", "local value=obj.type; return value")
renameFixture("local v7={export=3}; return v7.export", "local data={export=3}; return data.export")
renameFixture("for _,v in pairs(items) do local u7=v; print(u7) end", "for _,v in pairs(items) do local item=v; print(item) end")
renameFixture("local u3={continue=function() return 3 end}; return u3.continue()", "local data={continue=function() return 3 end}; return data.continue()")
equal(apply("local x=1;local y=2;return x+y;",true),"local x = 1\nlocal y = 2\n\nreturn x + y")
equal(apply("local t={1;2;};return t[2];",true):find(";",1,true),nil)
equal(apply(";;;",true),"")
print(("Passed %d source formatter and name guessing checks"):format(checks))
