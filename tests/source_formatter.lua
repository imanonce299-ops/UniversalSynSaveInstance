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
fixture("if x then run() end", "if x then run() end")
fixture("", "")
fixture(" \t\n", "\n")

local original = "if x then\nrun()\nend"
equal(apply(original, false), original)
equal(apply(original, true), "if x then\n\trun()\nend")
local instance = {}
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
equal(warnings, 6)

-- Exercise the actual source selection path, shared by XML and binary serialization.
local sourceFor = assert(
	implementation:match("(local function sourceFor%(instance, ldIgnoring%).-)\n\tlocal function replaceClassName")
)
local sourceEnv = setmetatable({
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
equal(selectSource(instance), "-- user source\n") -- Explicit SourceCache stays as-is.
sourceEnv.SourceCache = false
local exported = selectSource(instance)
equal(exported:sub(-#"if x then\n\trun()\nend"), "if x then\n\trun()\nend")
sourceEnv.OPTIONS.FormatSource = false
equal(selectSource(instance):sub(-#original), original)
sourceEnv.OPTIONS.FormatSource = true
sourceEnv.SaveBytecode = function()
	return "--[=[\n  bytecode end then\n]=]\n"
end
assert(selectSource(instance):find("--[=[\n  bytecode end then\n]=]\n", 1, true))

print(("Passed %d source formatter checks"):format(checks))
