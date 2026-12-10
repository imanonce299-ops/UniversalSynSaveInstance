# UniversalSynSaveInstance

# Loadstring

This loader runs a fixed version of the exporter, including the terrain and
readability changes on the PR. Its three executable dependency downloads are also
pinned to reviewed commits in repositories owned by `imanonce299-ops`.
See [DEPENDENCIES.md](DEPENDENCIES.md) for the copies and review scope.

Startup resolves explicit API names without searching unrelated global tables or
deliberately overflowing the stack. Missing APIs use existing fallbacks or are
reported as unavailable. Unusual executor aliases that the old scanner guessed
are no longer selected. This change does not establish the cause of a particular
game's kick; reproduce that check in your own Studio test place to diagnose it.

```lua
local Params = {
 RepoURL = "https://raw.githubusercontent.com/imanonce299-ops/UniversalSynSaveInstance/4c960fc636b32a782f6c529540d2466c23939cca/",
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

## Save reports and output validation

Each save embeds a `Workspace.SaveReport` ModuleScript with collection details. File exports
also write `<output path>.report.json` with the **final** result. The most recent
report is available immediately in the executor session:

```lua
local environment = getgenv and getgenv() or _G
local report = environment.USSI.LastReport
print(report.status, report.captureStatus, report.validation.readback)
```

Reports include saved instances/scripts, generated modules, nil instances, cached
and resumed sources, ignored objects/fields, unreadable and dropped property
values, failed decompiles, script syntax errors, unavailable server sources,
terrain coverage/status, and checkpoint problems. Counts remain complete;
example paths/messages are capped at 100 per category to keep reports manageable.
Categories describe encountered events and may overlap. Unknown or never-loaded
objects cannot be counted. `SaveReport = false` disables report artifacts, while
`USSI.LastReport` remains available. Callbacks receive a third `report` argument.

Before delivery, the exporter checks binary headers, chunk boundaries,
class/parent/end framing, or XML tag/CDATA structure, and computes an Adler-32
checksum. File readback must match the expected bytes/checksum before the status
says **Verified file**. This detects truncation and accidental byte corruption;
it is not a cryptographic signature or an engine import test. Compressed payloads
receive framing and byte-integrity checks, not semantic decompression validation.
When `readfile` is unavailable, or the destination is a callback/clipboard, the
report explicitly says `written-unverified` rather than claiming readback passed.
A verified file may still have capture omissions; check `captureStatus`, counts,
warnings, and terrain metadata. Decompiler output is compiled without running it
when `loadstring` is available; syntax errors are retained for inspection and are
not saved as successful decompile checkpoints.

The embedded report is serialized before final file validation, so its validation
state is pending. The sidecar and `USSI.LastReport` contain the final outcome.
Reports use UTC capture/completion timestamps.

## Recovering interrupted saves

`Resume = true` is the default. Successful raw decompiles are checkpointed in
`ussi_cache/SOURCE_<PlaceId>.jsonl`, keyed by exact bytecode. A later run can reuse
that work even after reloading the exporter. Source reuse also requires the executor's
`getscriptbytecode` API; prepared-file recovery does not need it. Failed or syntactically invalid
outputs are not cached as successes, so a fresh capture retries them. Incomplete
or corrupt source records are discarded while valid recent records are retained.
The in-memory checkpoint index retains at most 8 MiB of key/source bytes and 512
entries. The source journal rotates at 16 MiB; older records may need decompiling
again. Entries exceeding the journal budget remain in the exported output but
are not checkpointed. An oversized journal from an older version must still be
read once because executor filesystem APIs do not generally support range reads.

Before writing a file, the exporter stages a complete, validated output snapshot
in local segments and commits a journal whose updates are also readback-checked. If final writing is interrupted, rerun
the same loader: a ready checkpoint for that place is verified and replayed before
collecting a new snapshot. Already-written complete matching segments are reused;
a partially written segment is rewritten. Corrupt segments are rejected before
changing the destination. To recover only a prepared snapshot:

```lua
synsaveinstance({ ResumeOnly = true })
-- With a specific output name:
synsaveinstance({ FilePath = "my-save.rbxl", ResumeOnly = true })
```

`ResumeOnly` errors if no complete checkpoint is ready. `Resume = false` starts a
fresh capture instead of replaying a prior snapshot. An explicit different output
path or incompatible explicitly selected file format also starts a new capture. Automatic replay is disabled for unpublished
places (`PlaceId == 0`) unless a path or `ResumeOnly` is explicitly provided.

A prepared checkpoint is the **original encoded snapshot**, including any source
failures reported in that capture; replay does not merge a new live scene into it.
If interruption happens before staging is complete, the next run rebuilds output
and can still reuse successful source checkpoints. Durable recovery needs
`readfile`, `writefile`, `isfile`, writable `ussi_cache/`, and file output. Without
those capabilities, normal exporting continues with an explicit resume warning.
Only one concurrent save owns the per-place checkpoint. Successful output staging
is cleaned up; without `delfile`, segment contents are blanked and a verified
journal is left behind. Interrupted incomplete staging can leave old segment
files. Source checkpoints remain available for subsequent captures.

## Nil instances

`NilInstances` defaults to enabled, including model saves. Set `NilInstances = false`
to exclude parentless objects. Case variations and the `SaveNil` / `SaveNilInstances`
aliases respect the supplied value.
Parentless objects are included in the `Workspace.Nil Instances` container when the executor
provides `getnilinstances`. This also enables the existing non-creatable-instance
handling. Temporary terrain snapshots stay under `TerrainData` and are excluded
from this second container.

## Luau source formatting

The `maps_only.lua` preset saves Workspace (including native Terrain), Lighting,
and MaterialService as a place file. It excludes scripts, generated TerrainData
modules, generated SaveReport modules, and nil instances. It also ignores existing
folders named `Nil Instances`. `SaveTerrainData = false` disables the extra terrain
archive/modules; it does not disable native Terrain properties. Native terrain
capture still depends on the data available to the client and executor.
The preset starts a fresh snapshot rather than replaying a previous full export.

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
local x = 1
print(x)
```

Formatting preserves token spelling, literal contents, Luau directives, and CRLF
line endings. Name guessing only replaces resolved variable identifiers. Unnecessary statement semicolons are removed, and table-field separators become
commas. A separator is retained before a parenthesized statement when removing
it could merge calls and change behavior. This is
not a full parser: it does not wrap long expressions or expand every form of
minified code. Interpolated strings keep their literal bytes while surrounding code receives
spacing and indentation. Conditional expressions are protected spans during layout
instead of causing the whole script to skip formatting. Their internal structure
is retained; malformed or unrecognized block structure still falls back safely.

### Guessed variable names

Generated `uN`/`vN`/`pN` and call-return labels such as `Color3_fromRGB_ret`
for local variables, parameters, and local functions receive
descriptive guesses when the source provides enough clues. This always runs
before formatting, including supported Luau parameter and local type annotations.
Every resolved local or parameter binding named `u1` becomes `_p` (or `_p2`,
`_p3`, etc. when required to avoid collisions), including all captured references.
When there is no unique descriptive clue, generated bindings still get readable
role-based fallbacks: `value`, `argument`, `callback`, `index`, `key`, `item`,
`flag`, `numberValue`, `text`, `data`, or `result`. An uninitialized `local v7`
therefore becomes `local value`, with a suffix when needed.

Exported scripts omit ordinary comments throughout the source, including headers,
inline line-number metadata, and nested upvalue/decompiler notes. Luau directives,
string literals (including interpolated templates), and comment-only failure
diagnostics remain intact. Template contents remain opaque; comments inside template
expressions are preserved. Raw source caches are unchanged.
`AnnotateGuessedNames` now defaults to `false` for a clean script header. Setting
it to `true` explicitly retains optional inference trace comments.

Local function names can use decompiler `Name:` metadata or the exported field
they are assigned to. Public function/method keys such as `new`, `Open`, and
`Close` stay intact so existing callers keep working. Generated constructor
parameters can become `options`, constructed objects become `instance`, and
module tables used with `setmetatable` use the script's name where valid.
When descriptive inference encounters unsupported grammar, a separate fallback
handles complete `return function(u1) ... end` factories. It renames the outer
parameter and references (including captures and interpolation expressions) without
parsing the body grammar. It chooses one globally unused `_p` spelling throughout
that factory to preserve any same-name shadowing. Original/transformed source is
compiled without execution; ambiguous public keys or type-name collisions are left
unchanged rather than risking a partial edit. Multiple returned expressions are
excluded because a later expression could refer to an unrelated global `u1`.

Examples of inference:

- `local u3 = context.PlayerData.completedEvents` → `completedEvents`
- `u4 = context.NPCChat` → `npcChat`
- `local v6 = context.Utilities.createSound("Ambient", {})` → `ambientSound`
- A parameter used to access multiple context members such as `Utilities` and
  `PlayerData` → `gameContext` (the outer `u1` factory parameter uses `_p`)

The renamer resolves lexical bindings, including closures, local shadowing,
loop variables, and repeat/until scopes. It updates declarations and references
while preserving property names, table field names, and strings.
Names already used by a local or global get a numeric suffix to avoid collisions.
Separate sibling scopes can reuse inferred names; ancestor/descendant scopes keep
distinct names so captures remain correct. Assignment destinations take precedence
over generic constructor names: a frame assigned to `selectionGui` becomes
`selectionGui`, and a rounded frame assigned to `hpbar` becomes `hpbar`. Indexed
collections such as `partyData` and `partyGui` suggest `partyMember` and `partySlot`.
RGB constants receive approximate color labels, and named UI constructors can use
their `Name` property. These are descriptive guesses, not recovered original names.
Conflicting clues or a lack of clues use a neutral fallback rather than retaining
a generated name. Unresolved globals and public keys are preserved.

These are inferred labels, not recovered original names. A limited parser supports
common decompiled Lua/Luau statements, generalized iteration, and compound
assignments. Unsupported syntax (including complex type expressions, type assertions,
generic functions) leaves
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

Automatic slice discovery uses the hidden `SmoothGrid` version-one sparse index.
The exporter also preserves readable expanded terrain `VoxelGridAssetContentMap`
values in the actual file using binary type `0x23`, or inline base64 JSON entries
in XML. Supported executor representations are raw tables, JSON/base64 entries,
and binary wire strings/buffers. Default empty expanded maps are omitted so they cannot replace concrete legacy
voxel grids; exporter-owned snapshots use a separate property bucket.
Binary output also preserves bundle references;
XML rejects maps with bundle references rather than silently dropping them.

Expanded voxel payloads are treated as opaque engine data, including unfamiliar
fragment versions. They are not misinterpreted as legacy cell bytes. When readable,
`TerrainData.ExpandedData` archives the map and exposes lazy fragment readers:

```lua
local expanded = terrainData.ExpandedData
if expanded then
    for key, entry in pairs(expanded.entries) do
        local rawBytes = entry.Read() -- decodes base64, checks byte count/checksum
        -- entry.ReadBase64(), entry.bytes, entry.checksum are also available.
    end
end
```

Payload constants are split into small child modules. Requiring `TerrainData`
loads fragment metadata, not every fragment's byte payload. A reference-only map
retains its `bundleAssetId`; it does not pretend the referenced bytes are local.
Importing a bundle reference still needs access to that bundle. A reference-only
native snapshot is not marked verified unless CopyRegion also exposed concrete
legacy voxel bytes.

For readable voxel tables in expanded terrain, use public voxel reads over
explicit world-space regions:

```lua
synsaveinstance({
    TerrainRegions = {
        Region3.new(Vector3.new(-512, -128, -512), Vector3.new(512, 256, 512)),
    },
})
```

Requested regions are grid-aligned, read in small tiles, and marked with
`metadata.coverage = "requested world-space regions"`; they are not claimed to be
whole-world slice coverage. Full native/map capture still runs separately.

Check `metadata.chunkDataComplete`, `expandedDataPreserved`, `fragmentCount`,
`expandedReferenceOnly`, `nativeSnapshotVerified`, and `issue`. Expanded raw map
preservation can succeed while automatic readable slices remain unavailable.
Unsupported/unreadable data and failed voxel reads are reported, partial slice
tables are cleared, and unverified snapshots cannot be restored through `Restore`.
Neither an empty table nor a valid file checksum proves that inaccessible terrain
was captured. The report records those limitations.

Only terrain available to the running process can be captured. A streaming client
cannot include terrain that has never loaded or has streamed out. For complete
place coverage, export where all terrain is available (for example, the server).
The exporter never teleports players or guesses unobserved terrain.

## Checks

```sh
lua tests/source_formatter.lua
lua tests/terrain_export.lua
lua tests/save_progress.lua
lua tests/save_tools.lua
lua tests/asset_maps.lua
python tests/serializer_integration.py /path/to/luau
python tests/startup_capabilities.py /path/to/luau
python tests/dependency_pins.py
```

The integration test executes the actual binary/XML emitters with Luau's buffer
library, verifies expanded property bytes and deferred report ordering, stages and
recovers actual output, and independently parses XML/binary framing and checksums
with Python. It uses mocked filesystem/JSON/scene inputs and does not engine-load
an exported place. An optional independent Rojo SmoothGrid fixture can be passed
as the first argument to `tests/terrain_export.lua`.

The sparse index references [the independent SmoothGrid investigation](https://github.com/TamedTornado/RobloxToolchain/blob/master/docs/terrain-format.md).
Expanded map wire contracts follow [rbx-dom's binary documentation](https://github.com/rojo-rbx/rbx-dom/blob/master/docs/binary.md#assetcontentmap)
and [XML documentation](https://github.com/rojo-rbx/rbx-dom/blob/master/docs/xml.md#assetcontentmap).
Public voxel API contracts follow [Roblox's Terrain documentation](https://create.roblox.com/docs/reference/engine/classes/Terrain).

# 💖 Support Us & Our Work

<a href='https://ko-fi.com/M4M1JNH5G' target='_blank'><img height='36' style='border:0px;height:36px;' src='https://storage.ko-fi.com/cdn/kofi2.png?v=3' border='0' alt='Buy Me a Coffee at ko-fi.com' title='KO-FI' /></a>
[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/M4M1JNH5G "KO-FI")
<br />
[![ko-fi](https://user-images.githubusercontent.com/95628489/231759262-25661006-b7ca-4967-a79d-2b465cd9575a.png)](https://ko-fi.com/M4M1JNH5G "KO-FI QR-CODE")

# DISCORD SERVER:<br />

<https://discord.com/invite/wx4ThpAsmw> **/** <https://discord.gg/wx4ThpAsmw><br />
[<img src="https://discordapp.com/api/guilds/1022465460517740654/widget.png?style=banner2" alt="Our Official Discord Server!"></img>](https://discord.com/invite/wx4ThpAsmw)<br />


Run the native factory-fallback regression suite with:

```powershell
python tests/factory_context.py <path-to-luau.exe>
```

The bag-module naming regression, including nested interpolation, runs with:

```powershell
python tests/readable_names.py <path-to-luau.exe>
```

The layout pass identifies complete multiline conditional-expression ranges before
its block scan. It formats surrounding code while protecting those expressions,
including when they contain nested templates or functions. Native tests assert
that layout actually changes the input, not merely that it avoids warnings.
Unexpected formatter errors include the actual reason and retain processed source.

```powershell
python tests/formatter_resilience.py <path-to-luau.exe>
```

Decompiler callback annotations such as `callback: function` and
`callback: function?` are normalized to valid variadic callback types before
renaming/layout. Literal text and raw source caches are preserved. Contextual
identifiers such as `type` and `continue` work as built-in calls or field names.
Weak aliases named `u`, `v`, or `p` do not become inferred bases that create
another generated name such as `v2`.

A read-only Studio check against a 349-script exported place processed and
compiled every result with zero formatter warnings and no second-pass changes.
It detected no remaining generated local/first-parameter declarations. The
check did not execute the exported scripts or change/save the place; it validates
formatting and syntax, not gameplay behavior. Private script contents were not
added to this repository.


Save responsiveness and memory use:

- A decompiler/bytecode timeout stops waiting without spawning a replacement call
  while the original native call remains active. Outstanding-call state is shared
  across exporter reloads; later scripts report the unavailable result until that
  call finishes. Idle polling workers are no longer kept alive.
- The session source cache retains at most 8 MiB of bytecode/source bytes and 512
  entries. Older unbounded session caches are replaced on the first updated run.
- `RecoverScriptsFromAssets` now defaults to `false`, avoiding extra published
  model loads during normal export. Opting in retains at most eight asset trees
  and destroys temporary loaded instances even when source-tree extraction fails.
- `WorkTimeBudget` defaults to 0.008 seconds and is independent of `ShowStatus`.
  Formatting, checksums, source-cache loading, terrain archive encoding, collection,
  and encoding cooperate with frame scheduling. The status label still refreshes
  separately, about four times per second.
- Output segments default to 1 MiB. Binary checkpoint replay validates and reads
  staged segments lazily, retaining one staged segment instead of the full staged
  snapshot. Serialization buffers are released before replay or final readback,
  and existing-output buffers are released before allocating final readback.
- Terrain archive payloads are base64-encoded in aligned 45,000-byte windows, with
  yields between windows, rather than encoding a whole fragment at once.
- Zstd compression now defaults to level 3 rather than 9. Higher levels remain
  available explicitly; lower compression work trades some file size for speed.

These changes reduce Lua-side stalls and memory spikes. Native executor calls,
terrain copying, compression, filesystem calls, and full-file readback cannot be
interrupted halfway through a native call. XML structural validation and writers
without working `appendfile` still require whole-file strings. This cannot promise
that an executor or the Roblox process will never crash.

```powershell
python tests/save_performance.py <path-to-luau.exe>
lua tests/decompiler_memory.lua
```

Semicolon cleanup applies automatically to exported scripts. Quoted strings,
long strings, and template contents retain their literal semicolons. On syntax
the limited parser cannot classify, separators inside delimiters are retained
conservatively. Raw source caches remain unchanged.

The generated `Nil Instances` folder and `SaveReport` ModuleScript are children
of Workspace in both binary and XML output. If an export otherwise excludes
Workspace, the exporter adds an empty serialized Workspace container for these
artifacts without traversing the live map. Parenting changes only the exported
hierarchy. The JSON sidecar report stays beside the output file.

The exporter no longer generates a `README` Script. The old `ReadMe` option is
retained for compatibility and ignored, including `ReadMe = true`. Save details
remain available through `Workspace.SaveReport`, the final JSON sidecar, and
`USSI.LastReport`. Existing game scripts named README are still exported normally.
