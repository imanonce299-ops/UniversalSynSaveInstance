# UniversalSynSaveInstance

This repository preserves a snapshot of Universal Syn SaveInstance, a Luau project that serializes Roblox instances into Roblox file formats. It was imported from an archive, so its Git history starts with that import.

## Export a selection from Roblox Studio

The [Studio export plugin](Studio/ExportSelection.server.luau) saves the objects you select in Explorer to a local model file using Studio’s built-in exporter.

1. In a blank Studio place, create a Script in **ServerStorage** and paste in the [plugin source](Studio/ExportSelection.server.luau).
2. Select that Script in Explorer and choose **Plugins → Save as Local Plugin**. Once saved, remove the setup Script from ServerStorage.
3. Open the place you want to export from. In Edit mode, select one or more objects in Explorer and click **Plugins → Instance Export → Export Selection**. Choose where to save the model in the dialog.

For a copy of the entire place, use Studio’s **File → Save to File**. See the [Roblox guide to Studio plugins](https://create.roblox.com/docs/studio/plugins) for local installation details.

## Files

- [`saveinstance.luau`](saveinstance.luau) — Main Luau implementation.
- [`saveinstance.lua`](saveinstance.lua) — Legacy loader that refers to an upstream URL.
- [`Tools/`](Tools/) — Development utilities and reference dumps.
- [`TODO/`](TODO/) — Draft property patches.
- [`moonwave.toml`](moonwave.toml) — Configuration for the upstream documentation site.

## Upstream and license

Universal Syn SaveInstance was created by its upstream contributors. The original README pointed to [the upstream repository](https://github.com/luau/UniversalSynSaveInstance) and [its API reference](https://luau.github.io/UniversalSynSaveInstance/api/SynSaveInstance). Both links returned 404 when checked on 28 November 2026.

The snapshot includes the [GNU Affero General Public License v3.0](LICENSE).
