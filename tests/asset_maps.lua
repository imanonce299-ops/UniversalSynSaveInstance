-- Run from the repository root: lua tests/asset_maps.lua
local file = assert(io.open("saveinstance.luau", "rb"))
local implementation = file:read("*a")
file:close()
local helper = assert(implementation:match("%-%- BEGIN SAVE TOOLS(.-)%-%- END SAVE TOOLS"))
	.. assert(implementation:match("%-%- BEGIN ASSET CONTENT MAP(.-)%-%- END ASSET CONTENT MAP"))
local maps, tools = assert(load(helper .. "\nreturn AssetMaps, SaveTools"))()
local checks = 0
local function equal(actual, expected)
	checks = checks + 1
	assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
end
local function fails(callback)
	equal(pcall(callback), false)
end
local function wire(map)
	local sbuf = { parts = {} }
	function sbuf:writeu8(value)
		self.parts[#self.parts + 1] = string.char(value)
	end
	function sbuf:writeu32(value)
		self.parts[#self.parts + 1] = string.pack("<I4", value)
	end
	function sbuf:writeLenString(value)
		self.parts[#self.parts + 1] = string.pack("<I4", #value) .. value
	end
	maps.writeBinary(sbuf, map)
	return table.concat(sbuf.parts)
end
local empty = wire(maps.normalize({}))
equal(empty, "\2" .. string.rep("\0", 8)) -- Independent rbx-dom empty-map fixture.
equal(maps.present(maps.normalize(empty)), false)
local key, payload = "L3;0,0,0;N4", "VXFG\0\255"
local map = maps.normalize({ [key] = payload })
local encoded = wire(map)
equal(
	encoded,
	"\2" .. string.pack("<I8", 1) .. string.pack("<I4", #key) .. key .. string.pack("<I4", #payload) .. payload
)
equal(maps.normalize(encoded).entries[1].data, payload)
equal(maps.normalize(encoded).entries[1].key, key)
local bundle = maps.normalize({ bundleAssetId = "9223372036854775807" })
equal(bundle.bundleAssetId, "9223372036854775807")
equal(wire(bundle):sub(1, 1), "\1")
equal(maps.normalize(wire(bundle)).bundleAssetId, bundle.bundleAssetId)
equal(maps.normalize({ bundleAssetId = "0000" }).bundleAssetId, nil)
local both = maps.normalize({ bundleAssetId = "42", entries = { { key = key, data = payload } } })
equal(wire(both):byte(), 3)
equal(maps.normalize(wire(both)).entries[1].data, payload)
equal(maps.normalize({ b = "2", a = "1" }).entries[1].key, "a")
for _, raw in ipairs({
	"\4",
	"\2",
	encoded:sub(1, -2),
	encoded .. "junk",
	{ bundleAssetId = "abc" },
	{ bundleAssetId = "9223372036854775808" },
	{ bundleAssetId = 9007199254740992 },
	{ entries = { { key = "same", data = "a" }, { key = "same", data = "b" } } },
	{ a = {} },
}) do
	fails(function()
		maps.normalize(raw)
	end)
end
local decodedJSON = maps.normalize('[{"key":"test","data":"base64"}]', function()
	return { { key = "test", data = "base64" } }
end, function(value)
	equal(value, "base64")
	return payload
end)
equal(decodedJSON.entries[1].data, payload)
local xml, tag = maps.writeXML(map, function(entries)
	equal(entries[1].key, key)
	equal(entries[1].data, "encoded-payload")
	return "JSON<&>"
end, function(value)
	equal(value, payload)
	return "encoded-payload"
end)
equal(tag, "AssetContentMap")
equal(xml, "JSON&lt;&amp;&gt;")
equal(
	maps.writeXML(maps.normalize({}), function()
		error("No JSON needed")
	end, function() end),
	"[]"
)
fails(function()
	maps.writeXML(bundle, function() end, function() end)
end)
fails(function()
	maps.writeXML(both, function() end, function() end)
end)

-- The fragment archive must preserve arbitrary bytes, split large source
-- constants, and delay loading payload modules until ReadBase64 is called.
local blob = string.rep("A", 140000)
local archive = maps.archive(maps.normalize({ [key] = blob }), function(value)
	return value
end)
equal(#archive.children[1].children, 4)
local payloadLoads = 0
local function materialize(descriptor)
	local children = {}
	for _, child in ipairs(descriptor.children) do
		children[#children + 1] = {
			Name = child.name,
			descriptor = child,
			IsA = function()
				return true
			end,
		}
	end
	local script = {
		GetChildren = function()
			return children
		end,
		FindFirstChild = function(_, name)
			for _, child in ipairs(children) do
				if child.Name == name then
					return child
				end
			end
		end,
	}
	local env = setmetatable({
		script = script,
		require = function(child)
			if child.Name:match("^p%d+$") then
				payloadLoads = payloadLoads + 1
			end
			return materialize(child.descriptor)
		end,
	}, { __index = _G })
	return assert(load(descriptor.source, descriptor.name, "t", env))()
end
local loaded = materialize(archive)
equal(payloadLoads, 0)
equal(loaded.entries[key].bytes, #blob)
equal(loaded.entries[key].checksum, tools.checksum(blob))
equal(loaded.entries[key].ReadBase64(), blob)
equal(payloadLoads, 4)
for _, child in ipairs(archive.children[1].children) do
	equal(#child.source < 61000, true)
end
equal(
	materialize(maps.archive(bundle, function(value)
		return value
	end)).bundleAssetId,
	bundle.bundleAssetId
)
local rawArchive = maps.archive(map, function(value)
	equal(value, payload)
	return "VlhGRwD/"
end)
local rawLoaded = materialize(rawArchive)
equal(rawLoaded.entries[key].Read(), payload)
rawArchive.children[1].children[1].source = 'return "AAAA"'
fails(function()
	rawLoaded.entries[key].Read()
end)
print(("Passed %d expanded terrain map checks"):format(checks))
