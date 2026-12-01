-- Run from the repository root: lua tests/terrain_export.lua
local file = assert(io.open("saveinstance.luau", "rb"))
local implementation = file:read("*a")
file:close()
local helper = assert(implementation:match("%-%- BEGIN SAVE TOOLS(.-)%-%- END SAVE TOOLS"))
	.. assert(implementation:match("%-%- BEGIN ASSET CONTENT MAP(.-)%-%- END ASSET CONTENT MAP"))
	.. assert(implementation:match("%-%- BEGIN TERRAIN EXPORT(.-)%-%- END TERRAIN EXPORT"))
local checks = 0
local function equal(actual, expected)
	checks = checks + 1
	assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
end
local vector = {}
vector.__index = vector
local function vec(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z }, vector)
end
vector.__add = function(a, b)
	return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
vector.__sub = function(a, b)
	return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
vector.__div = function(a, b)
	return vec(a.X / b, a.Y / b, a.Z / b)
end
vector.__mul = function(a, b)
	return vec(a.X * b, a.Y * b, a.Z * b)
end
local materials = { Air = { Name = "Air" }, Grass = { Name = "Grass" }, Rock = { Name = "Rock" } }
local env = setmetatable({
	Vector3 = { new = vec },
	Vector3int16 = { new = vec },
	Enum = { Material = materials },
	Region3 = {
		new = function(minimum, maximum)
			return { min = minimum, max = maximum }
		end,
	},
}, { __index = _G })
local regions, encode, toSource, build, rle = assert(
	load(
		helper
			.. "\nreturn terrainChunkRegions, encodeTerrainVoxels, terrainVoxelSource, buildTerrainExport, terrainRLE",
		"terrain-export",
		"t",
		env
	)
)()
local yields = 0
local function yieldIfDue()
	yields = yields + 1
end

-- Independent fixture authoring from the documented wire layout: three signed
-- coordinate deltas interleaved by byte significance, then eight repeated cells.
local function grid(coordinates, record, exponent)
	exponent = exponent or 1
	local pieces, previous = { string.char(1, exponent) }, { 0, 0, 0 }
	for _, coordinate in ipairs(coordinates) do
		local delta = {}
		for axis = 1, 3 do
			delta[axis] = (coordinate[axis] - previous[axis]) % 4294967296
		end
		for _, power in ipairs({ 16777216, 65536, 256, 1 }) do
			for axis = 1, 3 do
				pieces[#pieces + 1] = string.char(math.floor(delta[axis] / power) % 256)
			end
		end
		pieces[#pieces + 1] = record or string.char(130, 2 ^ (exponent * 3) - 1)
		previous = coordinate
	end
	return table.concat(pieces)
end
local raw = grid({ { -2, 1, -1 }, { 7, -5, 2 } })
local decoded = regions(raw, yieldIfDue)
equal(#decoded, 2)
equal(decoded[1].min[1], -2)
equal(decoded[2].min[2], -5)
equal(decoded[1].edge, 2)
equal(#regions(string.char(1, 5), yieldIfDue), 0)
equal(#regions(grid({ { 0, 0, 0 } }, string.char(194, 127, 7)), yieldIfDue), 1)
equal(#regions(grid({ { 0, 0, 0 } }, string.char(194, 127, 0, 42) .. string.char(128, 6)), yieldIfDue), 1)
for _, invalid in ipairs({
	"",
	string.char(2, 5),
	string.char(1, 9),
	raw:sub(1, -2),
	grid({ { 0, 0, 0 } }, string.char(130, 8)),
	grid({ { 0, 0, 0 }, { 0, 0, 0 } }),
}) do
	equal(pcall(regions, invalid, yieldIfDue), false)
end
equal(rle({ 0, 0, 0, 255, 255, 12 }), "0x3,255x2,12")

local function channels(size, empty)
	local result = { SolidMaterial = {}, SolidOccupancy = {}, LiquidOccupancy = {} }
	for x = 1, size.X do
		for _, name in ipairs({ "SolidMaterial", "SolidOccupancy", "LiquidOccupancy" }) do
			result[name][x] = {}
		end
		for y = 1, size.Y do
			for _, name in ipairs({ "SolidMaterial", "SolidOccupancy", "LiquidOccupancy" }) do
				result[name][x][y] = {}
			end
			for z = 1, size.Z do
				result.SolidMaterial[x][y][z] = empty and materials.Air
					or y == 1 and (z == 1 and materials.Grass or materials.Rock)
					or materials.Air
				result.SolidOccupancy[x][y][z] = empty and 0 or y == 1 and (z == 1 and 1 or 0.5) or 0
				result.LiquidOccupancy[x][y][z] = empty and 0 or y == 1 and (z == 1 and 0 or 0.25) or z == 1 and 1 or 0
			end
		end
	end
	return result
end
local input = channels(vec(2, 2, 2))
local encoded = encode(vec(-4, 2, -2), vec(2, 2, 2), input, yieldIfDue)
equal(encoded.materials[1], "Grass")
equal(encoded.materials[2], "Rock")
equal(encoded.count, 4)
equal(encoded.sum, 766)
equal(encoded.slices[1], "255,384,0x2")
equal(#encoded.slices, 1)
equal(encoded.sequence[2], 1)
equal(encoded.liquid.count, 4)
equal(encoded.liquid.sum, 638)
equal(encoded.liquid.slices[1], "0,64,255,0")
local chunk = assert(load(toSource(encoded), "chunk", "t", env))()
equal(chunk.voxels.min.X, -4)
equal(chunk.voxels.slices[1], encoded.slices[1])
equal(encode(vec(0, 0, 0), vec(2, 2, 2), channels(vec(2, 2, 2), true), yieldIfDue).liquid, nil)
input.SolidOccupancy[1][1][1] = 0.00001
equal(encode(vec(0, 0, 0), vec(2, 2, 2), input, yieldIfDue).slices[1]:sub(1, 2), "1,")
input.SolidOccupancy[1][1][1] = 2
equal(pcall(encode, vec(0, 0, 0), vec(2, 2, 2), input, yieldIfDue), false)

local copies, reads, native, pasted = 0, 0, nil, nil
local terrain = { MaxExtents = { Min = vec(-32000, -32000, -32000) } }
function terrain:CopyRegion(extents)
	equal(extents, self.MaxExtents)
	copies = copies + 1
	native = {
		IsA = function()
			return false
		end,
	}
	return native
end
function terrain:ReadVoxelChannels(region, resolution, ids)
	equal(resolution, 4)
	equal(ids[3], "LiquidOccupancy")
	equal((region.max.X - region.min.X) / 4, 2)
	reads = reads + 1
	return channels(vec(2, 2, 2))
end
function terrain:PasteRegion(snapshot, origin, empty)
	pasted = { snapshot = snapshot, origin = origin, empty = empty }
end
local function readHidden(_, property)
	assert(property == "SmoothGrid", "Property unavailable")
	return raw
end
local temporary = {}
local progress = {}
local source, sources, snapshot, issue, snapshotRaw = build(terrain, readHidden, yieldIfDue, function(copy)
	temporary[#temporary + 1] = copy
end, function(phase, detail)
	progress[#progress + 1] = { phase = phase, detail = detail }
end)
equal(progress[1].phase, "Indexing terrain")
equal(progress[#progress].phase, "Reading terrain")
equal(progress[#progress].detail, "2/2 native chunks; 2 voxel blocks")
equal(copies, 1)
equal(reads, 2)
equal(snapshot, native)
equal(snapshotRaw, raw)
equal(temporary[1], native)
equal(issue, nil)
equal(#sources, 2)
equal(pasted, nil) -- Exporting never writes terrain.
local children = { native }
for index, contents in ipairs(sources) do
	children[#children + 1] = {
		Name = "chunk" .. index,
		IsA = function()
			return true
		end,
		source = contents,
	}
end
env.script = {
	GetChildren = function()
		return children
	end,
	FindFirstChild = function(_, name)
		return name == "NativeTerrain" and native or nil
	end,
}
env.require = function(child)
	return assert(load(child.source, child.Name, "t", env))()
end
local data = assert(load(source, "TerrainData", "t", env))()
equal(data.metadata.chunkDataComplete, true)
equal(data.metadata.nativeSnapshotVerified, true)
equal(data.metadata.chunkCount, 2)
equal(data.chunk1.voxels.min.X, -4)
local region, restored = data.DecodeChunk("chunk1")
equal(region.min.X, -16)
equal(region.max.Z, 0)
for x = 1, 2 do
	for y = 1, 2 do
		for z = 1, 2 do
			local original = channels(vec(2, 2, 2))
			equal(restored.SolidMaterial[x][y][z], original.SolidMaterial[x][y][z])
			equal(restored.SolidOccupancy[x][y][z], math.floor(original.SolidOccupancy[x][y][z] * 255 + 0.5) / 255)
			equal(restored.LiquidOccupancy[x][y][z], math.floor(original.LiquidOccupancy[x][y][z] * 255 + 0.5) / 255)
		end
	end
end
data.Restore(terrain)
equal(pasted.snapshot, native)
equal(pasted.origin.X, -32000)
equal(pasted.empty, true)
data.chunk1.voxels.sum = data.chunk1.voxels.sum + 1
equal(pcall(data.DecodeChunk, "chunk1"), false)
data.chunk1.voxels.sum = data.chunk1.voxels.sum - 1
local originalSlice = data.chunk1.voxels.slices[1]
data.chunk1.voxels.slices[1] = "0x99"
equal(pcall(data.DecodeChunk, "chunk1"), false)
data.chunk1.voxels.slices[1] = originalSlice

local previousRead = terrain.ReadVoxelChannels
terrain.ReadVoxelChannels = function(self, ...)
	if reads >= 3 then
		error("second region failed")
	end
	return previousRead(self, ...)
end
local failedSource, failedChunks, _, failedIssue = build(terrain, readHidden, yieldIfDue, function() end)
equal(#failedChunks, 0) -- No misleading partial prefix after an error.
equal(failedIssue:find("second region failed", 1, true) ~= nil, true)
equal(failedSource:find("chunkDataComplete = false", 1, true) ~= nil, true)
local unknownSource, unknownChunks, _, unknownIssue = build(terrain, function(_, property)
	assert(property == "SmoothGrid", "Property unavailable")
	return string.char(2, 5)
end, yieldIfDue, function() end)
equal(#unknownChunks, 0)
equal(unknownIssue:find("Unsupported SmoothGrid version", 1, true) ~= nil, true)
equal(unknownSource:find("nativeSnapshotVerified = true", 1, true) ~= nil, true)
local unavailable, _, _, unavailableIssue = build(terrain, function()
	error("hidden properties unavailable")
end, yieldIfDue, function() end)
equal(unavailable:find("nativeSnapshotVerified = false", 1, true) ~= nil, true)
equal(unavailableIssue ~= nil, true)
equal(yields > 0, true)

local expandedSource, expandedChunks, _, expandedIssue = build(terrain, function(_, property)
	if property == "VoxelGridAssetContentMap" then
		return { example = "rbxassetid://1" }
	end
	return raw
end, yieldIfDue, function() end)
equal(#expandedChunks, 0)
equal(expandedIssue:find("Expanded terrain preserved as native fragments", 1, true) ~= nil, true)
equal(expandedSource:find("nativeSnapshotVerified = true", 1, true) ~= nil, true)

-- Public ReadVoxelChannels works independently of opaque expanded storage.
-- Explicit region coverage is reported, never presented as whole-world coverage.
terrain.ReadVoxelChannels = previousRead
reads = 0
local requested = {
	ExpandToGrid = function(_, resolution)
		equal(resolution, 4)
		return { CFrame = { Position = vec(-12, 12, -4) }, Size = vec(8, 8, 8) }
	end,
}
local expandedMap = { entries = { { key = "L3;0,0,0;N4", data = "VXFG\0\255" } } }
local regionSource, regionChunks, _, regionIssue, _, archive, nativeMap, worldMap, metadata = build(
	terrain,
	function(_, property)
		return property == "VoxelGridAssetContentMap" and expandedMap or raw
	end,
	yieldIfDue,
	function() end,
	nil,
	{
		regions = { requested },
		base64Encode = function(value)
			return value
		end,
	}
)
equal(regionIssue, nil)
equal(#regionChunks, 1)
equal(metadata.chunkDataComplete, true)
equal(metadata.coverage, "requested world-space regions")
equal(metadata.expandedDataPreserved, true)
equal(metadata.fragmentCount, 1)
equal(metadata.nativeSnapshotVerified, true)
equal(archive.name, "ExpandedData")
equal(nativeMap.entries[1].data, "VXFG\0\255")
equal(worldMap.entries[1].key, "L3;0,0,0;N4")
local explicitChunk = assert(load(regionChunks[1], "region-chunk", "t", env))()
equal(explicitChunk.voxels.min.X, -4)
equal(explicitChunk.voxels.min.Y, 2)
equal(reads, 1)
local _, _, _, _, _, bundleArchive, _, bundleMap, bundleMetadata = build(
	terrain,
	function(_, property)
		if property == "VoxelGridAssetContentMap" then
			return { bundleAssetId = "42" }
		end
		return string.char(1, 5)
	end,
	yieldIfDue,
	function() end,
	nil,
	{
		base64Encode = function(value)
			return value
		end,
	}
)
equal(bundleMetadata.expandedReferenceOnly, true)
equal(bundleMetadata.nativeSnapshotVerified, false)
equal(bundleMap.bundleAssetId, "42")
equal(#bundleArchive.children, 0)

-- Optional independent SmoothGrid payload extracted from Rojo's
-- test-projects/terrain/Terrain.rbxmx (fixture not redistributed here).
if arg[1] then
	local fixtureFile = assert(io.open(arg[1], "rb"))
	local fixture = fixtureFile:read("*a")
	fixtureFile:close()
	local indexed = regions(fixture, yieldIfDue)
	equal(#indexed, 16)
	equal(indexed[1].edge, 32)
	equal(indexed[1].min[1], -1)
	equal(indexed[1].min[2], -1)
	equal(indexed[1].min[3], -1)
	equal(indexed[#indexed].min[1], 1)
	equal(indexed[#indexed].min[2], 0)
	equal(indexed[#indexed].min[3], 1)
end

print(("Passed %d terrain export checks"):format(checks))
