# Executable dependencies

The exporter downloads four Lua files from three repositories owned by
`imanonce299-ops`. Every URL uses a full commit SHA. The exact paths, upstream
origins and Git blob hashes are recorded in `dependencies.lock.json`.

- [SomeHub](https://github.com/imanonce299-ops/SomeHub): StreamBuffer and UniversalMethodFinder.
- [rbx-algorithms](https://github.com/imanonce299-ops/rbx-algorithms): Base64 encoding.
- [llz4](https://github.com/imanonce299-ops/llz4): LZ4 compression.

These are public forks, retaining upstream history and attribution. Updating or
syncing a fork does not change the version loaded by the exporter. To update a
dependency, review the new file and change both its URL and lock entry together.
Run `python tests/dependency_pins.py` afterward.

The four pinned files were read for their executable behavior. They contain no
additional network downloads. UniversalMethodFinder scans executor globals and
compiles the exporter's local search queries; it also probes stack limits using
a protected recursive call. The other files implement buffer handling, Base64,
and compression. This is a limited source review, not a guarantee of safety or
compatibility with every executor.

Roblox version information and API dumps remain network-fetched JSON data so
property metadata can match the running engine. They are not executed as Lua.
The fork includes other upstream files, but only the four locked paths are
loaded by this exporter; the other files were not covered by this review.
