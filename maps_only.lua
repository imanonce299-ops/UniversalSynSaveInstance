-- Native terrain stays in Workspace. No extra terrain-data or nil-instance modules.
local exporter = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/imanonce299-ops/UniversalSynSaveInstance/4c960fc636b32a782f6c529540d2466c23939cca/saveinstance.luau",
    true
), "saveinstance")()

return exporter({
    workspace,
    game:GetService("Lighting"),
    game:GetService("MaterialService"),
}, {
    IsModel = false,
    Binary = true,
    FilePath = "MapOnly_" .. game.PlaceId .. "_" .. os.time(),
    NilInstances = false,
    SaveTerrainData = false,
    SaveReport = false,
    Decompile = false,
    SaveBytecode = false,
    RecoverScriptsFromAssets = false,
    scriptcache = false,
    Resume = false,
    AntiIdle = false,
    IgnoreList = {
        Script = true,
        LocalScript = true,
        ModuleScript = true,
        Folder = { "Nil Instances" },
    },
})
