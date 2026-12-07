local Params = {
	RepoURL = "https://raw.githubusercontent.com/imanonce299-ops/UniversalSynSaveInstance/63e73ec2eb4aad1d808fb0e3d9278b6eb9fc172f/",
	SSI = "saveinstance",
}
local synsaveinstance = loadstring(game:HttpGet(Params.RepoURL .. Params.SSI .. ".luau", true), Params.SSI)()
return function(Options)
	synsaveinstance(Options)
end
