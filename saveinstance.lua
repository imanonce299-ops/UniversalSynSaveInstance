local Params = {
	RepoURL = "https://raw.githubusercontent.com/imanonce299-ops/UniversalSynSaveInstance/4c960fc636b32a782f6c529540d2466c23939cca/",
	SSI = "saveinstance",
}
local synsaveinstance = loadstring(game:HttpGet(Params.RepoURL .. Params.SSI .. ".luau", true), Params.SSI)()
return function(Options)
	synsaveinstance(Options)
end
