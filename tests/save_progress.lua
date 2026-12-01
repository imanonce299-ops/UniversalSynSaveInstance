-- Run from the repository root: lua tests/save_progress.lua
local file = assert(io.open("saveinstance.luau", "rb"))
local source = file:read("*a")
file:close()
local helper = assert(source:match("%-%- BEGIN SAVE PROGRESS(.-)%-%- END SAVE PROGRESS"))
local create = assert(load(helper .. "\nreturn createSaveProgress"))()
local now, bytes, yields, checks = 0, 0, 0, 0
local frames = {}
local function equal(actual, expected)
	checks = checks + 1
	assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
end
local progress = create(function()
	return now
end, function(state, size)
	frames[#frames + 1] = { phase = state.phase, detail = state.detail, values = state.values, bytes = size }
end, function()
	yields = yields + 1
end, function()
	return bytes
end)
progress:SetPhase("Encoding binary", "", true)
bytes = 32
progress:Refresh(true)
equal(frames[#frames].bytes, 32)

-- Reproduce the reported freeze: only the header has been emitted, while
-- properties continue to be read and encoded into deferred PROP chunks.
for index = 1, 20 do
	now = index * 0.26
	progress:Step("Part.Size")
	if index == 5 then
		bytes = bytes + 2048
	end -- A queued PROP; no emit() call.
	progress:Refresh(false)
end
equal(progress.values, 20)
equal(frames[#frames].bytes, 2080)
equal(frames[#frames].values, 20)
equal(frames[#frames].detail, "Part.Size")
equal(yields >= 20, true)

-- Rendering is throttled independently of the property count.
local rendersBefore = #frames
for _ = 1, 10000 do
	progress:Step()
end
equal(#frames, rendersBefore)
equal(progress.values, 10020)
now = now + 0.26
bytes = 1024 * 1024
progress:Refresh(false)
equal(frames[#frames].bytes, 1024 * 1024)
equal(frames[#frames].values, 10020)

progress:SetPhase("Copying all terrain", "native snapshot", true)
equal(frames[#frames].phase, "Copying all terrain")
equal(frames[#frames].detail, "native snapshot")
progress:SetPhase("Reading terrain", "2/10 native chunks; 5 voxel blocks", true)
equal(frames[#frames].phase, "Reading terrain")
equal(frames[#frames].detail, "2/10 native chunks; 5 voxel blocks")
progress:SetPhase("Collecting instances", nil, true)
equal(frames[#frames].detail, "")

-- Old ten-second values are capped; hiding UI must not disable responsiveness.
local silentYields = 0
local silent = create(function()
	return now
end, function() end, function()
	silentYields = silentYields + 1
end, function()
	return bytes
end, 10)
now = now + 1
silent:Refresh(false)
equal(silentYields, 1)
now = now + 10
silent:Refresh(false)
equal(silentYields, 2)
local quietYields,quietRenders=0,0
local quiet=create(function()return now end,function()quietRenders=quietRenders+1 end,
    function()quietYields=quietYields+1 end,function()return 0 end)
for _=1,100 do now=now+0.01;quiet:Refresh(false) end
equal(quietYields,100)
equal(quietRenders<=5,true)
print(("Passed %d save progress checks"):format(checks))
