local Params = {
	RepoURL = "https://raw.githubusercontent.com/imanonce299-ops/UniversalSynSaveInstance/0e0d3d0d64f4127e8fff551a638c1f49d8e9aa5e/",
	SSI = "saveinstance",
}
local synsaveinstance = loadstring(game:HttpGet(Params.RepoURL .. Params.SSI .. ".luau", true), Params.SSI)()
return function(Options)
	synsaveinstance(Options)
end
