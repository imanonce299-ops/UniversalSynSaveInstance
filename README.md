# UniversalSynSaveInstance

# Loadstring

The terrain and live progress changes are currently on the PR branch. This loader
runs that branch directly; a loader pointing at `main` will use the old version
until the PR is merged.

```lua
local Params = {
 RepoURL = "https://raw.githubusercontent.com/imanonce299-ops/UniversalSynSaveInstance/codex/luau-source-formatter/",
 SSI = "saveinstance",
}
local synsaveinstance = loadstring(game:HttpGet(Params.RepoURL .. Params.SSI .. ".luau", true), Params.SSI)()
local Options = {} -- Documentation here https://luau.github.io/UniversalSynSaveInstance/api/SynSaveInstance
synsaveinstance(Options)
```

The status label shows the current stage (terrain copying/indexing/reading,
instance collection, or property encoding). During encoding it reports the
current property, processed value count, and actual bytes assembled so far.
It refreshes during property reads and queued PROP construction, independently
of final chunk emission, so it does not remain on the initial 32-byte header.
The label reserves enough width for these details. Uninterruptible engine calls
can still pause updates until the call returns.

## Nil instances

`NilInstances` is always enabled, including model saves. `NilInstances = false`,
case variations, and the `SaveNil` / `SaveNilInstances` aliases cannot disable it.
Parentless objects are included in the `Nil Instances` container when the executor
provides `getnilinstances`. This also enables the existing non-creatable-instance
handling. Temporary terrain snapshots stay under `TerrainData` and are excluded
from this second container.

## Luau source formatting

Source formatting and inferred variable names are always enabled for binary and
XML saves. No options are required:

```lua
synsaveinstance({})
```

`FormatSource` and `GuessVariableNames` remain recognized for compatibility, but
all supplied values are ignored, including `false` and custom formatter functions.
The exported copy is processed even when it comes from `SourceCache`; cached
source values are never modified.

The built-in formatter adds:

- Tab indentation for nested blocks and tables.
- Spaces around assignments and operators, and after commas.
- Line breaks between semicolon-separated statements and around inline blocks.
- Blank lines before functions, control flow, and return sections.

For example, `local x=1;print(x)` becomes:

```lua
local x = 1;
print(x)
```

Formatting preserves token spelling, literal contents, block comments, and CRLF
line endings. Name guessing only replaces resolved variable identifiers. Semicolons stay in place to preserve statement boundaries. This is
not a full parser: it does not wrap long expressions or expand every form of
minified code. Scripts with backtick interpolation, ambiguous conditional
expressions, or unbalanced blocks are preserved unchanged.

### Guessed variable names

Generated `uN`/`vN` local variables and parameters receive descriptive guesses
when the source provides enough clues. This always runs before formatting.

Examples of inference:

- `local u3 = context.PlayerData.completedEvents` → `completedEvents`
- `u4 = context.NPCChat` → `npcChat`
- `local v6 = context.Utilities.createSound("Ambient", {})` → `ambientSound`
- A parameter used to access multiple context members such as `Utilities` and
  `PlayerData` → `gameContext`

The renamer resolves lexical bindings, including closures, local shadowing,
loop variables, and repeat/until scopes. It updates declarations and references
while preserving property names, table field names, strings, and comments.
Names already used by a local or global get a numeric suffix to avoid collisions.
Conflicting clues or a lack of clues leave a variable unchanged.

These are inferred labels, not recovered original names. A limited parser supports
common decompiled Lua/Luau statements, generalized iteration, and compound
assignments. Unsupported syntax (including type annotations, type assertions,
generic functions, conditional expressions, and backtick interpolation) leaves
**all names in that script** unchanged. Explicit `SourceCache` entries pass
through the same readability pass on export. The supplied `SourceCache` and shared
decompiler cache remain unchanged.

To run the formatter checks from the repository root:

```sh
lua tests/source_formatter.lua
```



## Terrain data ModuleScript

Every save includes a `TerrainData` ModuleScript by default, in both XML and
binary output. The exporter copies `workspace.Terrain.MaxExtents`, so it needs
no guessed map bounds and does not crop terrain to nearby parts. Set
`SaveTerrainData = false` to skip this additional export.

The module contains a `NativeTerrain` snapshot and small child ModuleScripts
named `chunk1`, `chunk2`, etc. Requiring the parent exposes the example structure:

```lua
local module = game:FindFirstChild("TerrainData", true)
local terrainData = require(module)
local voxels = terrainData.chunk1 and terrainData.chunk1.voxels
-- voxels.min, voxels.size, voxels.materials, voxels.count, voxels.sum,
-- voxels.slices, voxels.sequence
print(terrainData.metadata)
```

`min` and `size` are **cell coordinates**, with four studs per cell. Each entry
in `sequence` selects one reusable X slice; cells within a slice advance through
Z, then Y. `0x345` means 345 zero values, not hexadecimal. A nonzero packed value
uses `(materialIndex - 1) * 256 + occupancyByte`; `materials` contains base material
names and occupancy is quantized to 0–255. `count` is the number of occupied solid
cells and `sum` is the sum of their occupancy bytes. Water uses a separate
`voxels.liquid` stream with its own slices, sequence, count, and sum, preserving
water alongside partially occupied solids. Empty blocks are omitted.

To decode one table for the public voxel API:

```lua
local region, channels = terrainData.DecodeChunk("chunk1")
-- Explicitly apply this one chunk if desired:
-- workspace.Terrain:WriteVoxelChannels(region, 4, channels)
```

`terrainData.Restore(workspace.Terrain)` explicitly pastes the full native snapshot
at its original location, including empty cells. **It overwrites terrain across
the original full extents.** Merely requiring the module does not change terrain.
The native snapshot keeps its original voxel bytes without the tables' occupancy
quantization; the tables use base material names rather than custom slot indices.

Automatic table discovery currently requires executor access to the hidden
`SmoothGrid` property and its version-one sparse chunk format. The snapshot is
captured independently. Expanded terrain asset maps are not yet supported by this
exporter. Unsupported formats or failed reads set
`metadata.chunkDataComplete = false`, leave no misleading partial chunk tables,
and record `metadata.issue`. `metadata.nativeSnapshotVerified` separately reports
whether the native snapshot's voxel bytes could be read for serialization;
`Restore` refuses an unverified snapshot. Check both status fields instead of
assuming an empty chunk table means the world has no terrain.

Only terrain available to the running process can be captured. A streaming client
cannot include terrain that has never loaded or has streamed out. For complete
place coverage, export where all terrain is available (for example, the server).
The exporter never teleports players or guesses unobserved terrain.

Terrain checks: `lua tests/terrain_export.lua`. Progress checks: `lua tests/save_progress.lua`. The sparse index format references
[the independent SmoothGrid investigation](https://github.com/TamedTornado/RobloxToolchain/blob/master/docs/terrain-format.md);
terrain API contracts follow [Roblox's Terrain documentation](https://create.roblox.com/docs/reference/engine/classes/Terrain).

# 💖 Support Us & Our Work

<a href='https://ko-fi.com/M4M1JNH5G' target='_blank'><img height='36' style='border:0px;height:36px;' src='https://storage.ko-fi.com/cdn/kofi2.png?v=3' border='0' alt='Buy Me a Coffee at ko-fi.com' title='KO-FI' /></a>
[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/M4M1JNH5G "KO-FI")
<br />
[![ko-fi](https://user-images.githubusercontent.com/95628489/231759262-25661006-b7ca-4967-a79d-2b465cd9575a.png)](https://ko-fi.com/M4M1JNH5G "KO-FI QR-CODE")

# DISCORD SERVER:<br />

<https://discord.com/invite/wx4ThpAsmw> **/** <https://discord.gg/wx4ThpAsmw><br />
[<img src="https://discordapp.com/api/guilds/1022465460517740654/widget.png?style=banner2" alt="Our Official Discord Server!"></img>](https://discord.com/invite/wx4ThpAsmw)<br />

