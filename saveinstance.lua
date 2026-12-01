local Params = {
	RepoURL = "https://raw.githubusercontent.com/imanonce299-ops/UniversalSynSaveInstance/12b32d616706b16da063025b3111f778c6845065/",
	SSI = "saveinstance",
}
local synsaveinstance = loadstring(game:HttpGet(Params.RepoURL .. Params.SSI .. ".luau", true), Params.SSI)()
return function(Options)
	synsaveinstance(Options)
end
