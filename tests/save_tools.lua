-- Run from the repository root: lua tests/save_tools.lua
local file = assert(io.open("saveinstance.luau", "rb"))
local implementation = file:read("*a")
file:close()
local helper = assert(implementation:match("%-%- BEGIN SAVE TOOLS(.-)%-%- END SAVE TOOLS"))
local tools = assert(load(helper .. "\nreturn SaveTools"))()
local checks = 0
local function equal(actual, expected)
	checks = checks + 1
	assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
end
local function fails(callback)
	equal(pcall(callback), false)
end
local function u32(value)
	return string.pack("<I4", value)
end
local function frame(name, data, compressed, rawSize)
	return name .. u32(compressed and #data or 0) .. u32(rawSize or #data) .. u32(0) .. data
end
local binary = "<roblox!\137\255\r\n\26\n\0\0"
	.. u32(0)
	.. u32(0)
	.. string.rep("\0", 8)
	.. frame("PRNT", "\0" .. u32(0))
	.. frame("END\0", "</roblox>")
equal(tools.checksum("Wikipedia"), "11e60398") -- Independent Adler-32 test vector.
equal(tools.checksum({ "Wiki", "pedia" }), "11e60398")
local readerPieces={binary:sub(1,18),binary:sub(19,45),binary:sub(46)}
local function reader(index)return readerPieces[index]end
equal(tools.checksum(reader),tools.checksum(binary))
equal(tools.validateOutput(reader,true).bytes,#binary)
local validation = tools.validateOutput({ binary:sub(1, 3), "", binary:sub(4, 37), binary:sub(38) }, true)
equal(validation.bytes, #binary)
equal(validation.instances, 0)
equal(validation.structurePassed, true)
for _, data in ipairs({
	"",
	binary:sub(1, -2),
	"x" .. binary:sub(2),
	binary .. "junk",
	binary:sub(1, 16) .. u32(1) .. binary:sub(21),
	binary:sub(1, 32) .. frame("END\0", "</roblox>"),
}) do
	fails(function()
		tools.validateOutput({ data }, true)
	end)
end
local xml =
	'<roblox version="4"><Item class="ModuleScript" referent="0"><Properties><ProtectedString name="Source"><![CDATA[return "<&>"\n]]></ProtectedString></Properties></Item></roblox>'
equal(tools.validateOutput({ xml:sub(1, 9), xml:sub(10) }, false).instances, 1)
equal(
	tools.validateOutput({ "<?xml version='1.0'?><!-- note --><roblox version='4'><null/></roblox>" }, false).structurePassed,
	true
)
equal(
	tools.validateOutput({ '<roblox version="4"><string name="x > y">&lt;</string></roblox>' }, false).structurePassed,
	true
)
for _, data in ipairs({
	'<roblox version="4">',
	"<root/>",
	'<roblox version="3"/>',
	'<roblox version="4"><Item></roblox>',
	'<roblox version="4"/>junk',
	'<!DOCTYPE roblox><roblox version="4"/>',
	'<roblox version="4"><![CDATA[broken</roblox>',
}) do
	fails(function()
		tools.validateOutput({ data }, false)
	end)
end

local report = tools.report(42)
local object = {}
report:Count("savedScripts", object)
report:Count("savedScripts", object)
equal(report.data.counts.savedScripts, 1)
for index = 1, 150 do
	report:Count("unreadableProperties", nil, "property " .. index)
end
equal(report.data.counts.unreadableProperties, 150)
equal(#report.data.samples.unreadableProperties, 100)
report:Warn("missing API")
equal(report.data.warnings[1], "missing API")
report:Warn("missing API")
equal(#report.data.warnings, 1)
report:Count("skippedPropertyValues", nil, "ignored field", 12)
equal(report.data.counts.skippedPropertyValues, 12)

-- Codec substitution keeps these tests independent of Roblox HttpService.
-- Every encode/decode deep-copies data, as a real JSON roundtrip does.
local documents, serial = {}, 0
local function clone(value)
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, item in pairs(value) do
		result[key] = clone(item)
	end
	return result
end
local function encode(value)
	serial = serial + 1
	local id = "document" .. serial
	documents[id] = clone(value)
	return id
end
local function decode(value)
	return clone(assert(documents[value], "Corrupted JSON"))
end
local files, appends, injectFailure = {}, 0, false
local fs = {}
function fs.write(path, data)
	files[path] = data
end
function fs.read(path)
	return assert(files[path], "File missing: " .. path)
end
function fs.exists(path)
	return files[path] ~= nil
end
function fs.remove(path)
	files[path] = nil
end
function fs.append(path, data)
	if path == "result.rbxl" then
		appends = appends + 1
		if injectFailure and appends == 2 then
			files[path] = (files[path] or "") .. data:sub(1, 4)
			error("Interrupted writer")
		end
	end
	files[path] = (files[path] or "") .. data
end
local journal = tools.stageOutput(fs, "cache/", "cache/pointer", encode, { binary }, {
	placeId = 42,
	id = "job_1",
	path = "result.rbxl",
	binary = true,
	segmentSize = 13,
	report = report.data,
})
equal(journal.status, "ready")
equal(#journal.parts > 1, true)
equal(files["result.rbxl"], nil)
injectFailure = true
fails(function()
	tools.resumeOutput(fs, "cache/", "cache/pointer", encode, journal)
end)
equal(#files["result.rbxl"], 17)
equal(tools.loadJournal(fs, "cache/pointer", decode, 42).status, "writing")
injectFailure = false
local recovered = tools.loadJournal(fs, "cache/pointer", decode, 42)
local verified, prefix = tools.resumeOutput(fs, "cache/", "cache/pointer", encode, recovered)
equal(prefix, 1)
equal(files["result.rbxl"], binary)
equal(verified.readback, "verified")
equal(tools.loadJournal(fs, "cache/pointer", decode, 42), nil)
tools.cleanJournal(fs, "cache/", "cache/pointer", recovered)
equal(fs.exists("cache/pointer"), false)
equal(fs.exists("cache/OUTPUT_42_job_1_1.part"), false)

local corrupt = tools.stageOutput(fs, "cache/", "cache/pointer", encode, { binary }, {
	placeId = 42,
	id = "bad",
	path = "result.rbxl",
	binary = true,
	segmentSize = 20,
})
files[tools.partPath("cache/", corrupt, 2)] = "damaged"
files["result.rbxl"] = "leave existing destination unchanged"
fails(function()
	tools.resumeOutput(fs, "cache/", "cache/pointer", encode, corrupt)
end)
equal(files["result.rbxl"], "leave existing destination unchanged")
fails(function()
	tools.loadJournal(fs, "cache/pointer", decode, 999)
end)
fails(function()
	tools.partPath("cache/", { id = "../escape", placeId = 42 }, 1)
end)

-- A writer that silently corrupts output must never pass readback validation.
local corruptFS = clone(fs)
corruptFS.append = function(path, data)
	files[path] = (files[path] or "") .. data .. "x"
end
local forCorruptWriter = tools.stageOutput(fs, "cache/", "cache/pointer", encode, { binary }, {
	placeId = 42,
	id = "corrupt_writer",
	path = "new.rbxl",
	binary = true,
})
fails(function()
	tools.resumeOutput(corruptFS, "cache/", "cache/pointer", encode, forCorruptWriter)
end)
equal(forCorruptWriter.status, "writing")

local noAppend = clone(fs)
noAppend.append = nil
local oneShot = tools.stageOutput(noAppend, "cache/", "cache/pointer", encode, { xml }, {
	placeId = 42,
	id = "xml",
	path = "result.rbxlx",
	binary = false,
	segmentSize = 31,
})
equal(tools.resumeOutput(noAppend, "cache/", "cache/pointer", encode, oneShot).readback, "verified")
equal(files["result.rbxlx"], xml)
local badJournalFS = clone(fs)
badJournalFS.write = function(path, data)
	files[path] = path == "cache/bad-pointer" and data .. "damaged" or data
end
fails(function()
	tools.stageOutput(badJournalFS, "cache/", "cache/bad-pointer", encode, { binary }, {
		placeId = 42, id = "bad_journal", path = "never-written.rbxl", binary = true,
	})
end)
equal(files["never-written.rbxl"], nil)

local warnings = {}
local function b64(value)
	return "encoded:" .. value
end
local cache = tools.scriptCache(fs, "cache/source.jsonl", encode, decode, b64, function(text)
	warnings[#warnings + 1] = text
end)
equal(cache:Get("bytecodeA"), nil)
equal(cache:Put("bytecodeA", "return 42"), true)
equal(cache:Get("bytecodeA"), "return 42")
local restarted = tools.scriptCache(fs, "cache/source.jsonl", encode, decode, b64)
equal(restarted:Get("bytecodeA"), "return 42")
equal(restarted:Get("other bytecode"), nil)
files["cache/source.jsonl"] = files["cache/source.jsonl"] .. "partial record"
local repaired = tools.scriptCache(fs, "cache/source.jsonl", encode, decode, b64, function(text)
	warnings[#warnings + 1] = text
end)
equal(repaired:Get("bytecodeA"), "return 42")
equal(#warnings, 1)
equal(files["cache/source.jsonl"]:sub(-1), "\n")
equal(repaired:Put("bytecodeB", "return 99"), true)
equal(tools.scriptCache(fs, "cache/source.jsonl", encode, decode, b64):Get("bytecodeB"), "return 99")
-- A cache record whose source checksum fails is discarded.
local invalid = encode({ version = 1, bytecode = b64("bad"), source = "wrong", hash = "00000000" })
files["cache/source.jsonl"] = files["cache/source.jsonl"] .. invalid .. "\n"
equal(tools.scriptCache(fs, "cache/source.jsonl", encode, decode, b64):Get("bad"), nil)

-- Exercise the real decompiler branch, including a failed first attempt, a
-- successful retry, a cache hit, and reuse after reloading the disk checkpoint.
local decompileBranch =
	assert(implementation:match("(if not OPTIONS.Decompile then.-)\n\tlocal RecoverScriptsFromAssets"))
local calls = 0
local script = {
	Name = "Fixture",
	bytecode = "fixture bytecode",
	GetFullName = function()
		return "Fixture"
	end,
}
local scriptReport = tools.report(42)
local function openCache()
	return tools.scriptCache(fs, "cache/retry.jsonl", encode, decode, b64)
end
local env = setmetatable({
	OPTIONS = { Decompile = true, DecompileTimeout = 1 },
	ScriptCache = true,
	ldeccache = {},
	persistentSourceCache = openCache(),
	report = scriptReport,
	reportPath = function()
		return "Fixture"
	end,
	loadstring = load,
	getbytecode = function(object)
		return true, object.bytecode
	end,
	decompile = function()
		calls = calls + 1
		if calls == 1 then
			error("first attempt interrupted")
		end
		return "return 123"
	end,
	makeTimeoutHandler = function(_, callback)
		return function(...)
			return pcall(callback, ...)
		end
	end,
	run_with_loading = function(_, _, _, callback, ...)
		return callback(...)
	end,
}, { __index = _G })
local function openDecompiler()
	return assert(load(decompileBranch .. "\nreturn ldecompile", "decompile-branch", "t", env))()
end
local decompiler = openDecompiler()
equal(decompiler(script):find("Failed to decompile", 1, true) ~= nil, true)
equal(env.ldeccache[script.bytecode], nil)
equal(fs.exists("cache/retry.jsonl"), false)
equal(decompiler(script), "return 123")
equal(calls, 2)
equal(decompiler(script), "return 123")
equal(calls, 2)
env.ldeccache = {}
env.persistentSourceCache = openCache()
decompiler = openDecompiler()
equal(decompiler(script), "return 123")
equal(calls, 2)
equal(scriptReport.data.counts.resumedSources, 1)
script.bytecode = "changed bytecode"
equal(decompiler(script), "return 123")
equal(calls, 3)
script.bytecode = "invalid syntax bytecode"
env.decompile = function()
	calls = calls + 1
	return "return ???"
end
decompiler = openDecompiler()
equal(decompiler(script), "return ???")
equal(env.ldeccache[script.bytecode], nil)
equal(env.persistentSourceCache:Get(script.bytecode), nil)
equal(decompiler(script), "return ???")
equal(calls, 5)
equal(scriptReport.data.counts.scriptSyntaxErrors, 1)
print(("Passed %d save report, validation, and recovery checks"):format(checks))
