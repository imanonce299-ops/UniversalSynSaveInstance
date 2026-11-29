# PLEASE USE https://github.com/luau/UniversalSynSaveInstance

# Loadstring

```lua
local Params = {
 RepoURL = "https://raw.githubusercontent.com/imanonce299-ops/UniversalSynSaveInstance/main/",
 SSI = "saveinstance",
}
local synsaveinstance = loadstring(game:HttpGet(Params.RepoURL .. Params.SSI .. ".luau", true), Params.SSI)()
local Options = { FormatSource = true, GuessVariableNames = true } -- Documentation here https://luau.github.io/UniversalSynSaveInstance/api/SynSaveInstance
synsaveinstance(Options)
```

## Luau source formatting

Set `FormatSource = true` to indent exported script source with tabs. Formatting
is off by default and works for both binary and XML saves. The formatter runs
after source selection, so cached decompiler results stay unchanged. Explicit
`SourceCache` entries are saved as-is.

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

Token spelling, literal contents, block comments, and CRLF line endings are
preserved. Semicolons stay in place to preserve statement boundaries. This is
not a full parser: it does not wrap long expressions or expand every form of
minified code. Scripts with backtick interpolation, ambiguous conditional
expressions, or unbalanced blocks are preserved unchanged.

### Guessed variable names

Enable `GuessVariableNames = true` to replace generated `uN`/`vN` local variables
and parameters with descriptive guesses. This option is off by default and works
with or without `FormatSource`:

```lua
synsaveinstance({ FormatSource = true, GuessVariableNames = true })
```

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
**all names in that script** unchanged. Explicit `SourceCache` entries are saved
as-is, and the shared decompiler cache is never renamed. Custom formatters receive
the inferred source when both options are enabled.

You can supply a function for other formatting styles:

```lua
synsaveinstance({
    FormatSource = function(source, instance)
        return myLuauFormatter(source)
    end,
})
```

The function receives the exported source (including save metadata comments) and
the script Instance. Return formatted source as a string. If formatting throws,
returns a non-string, or returns an empty string for nonempty source, the save
keeps the original source and emits a warning.

To run the formatter checks from the repository root:

```sh
lua tests/source_formatter.lua
```



# 💖 Support Us & Our Work

<a href='https://ko-fi.com/M4M1JNH5G' target='_blank'><img height='36' style='border:0px;height:36px;' src='https://storage.ko-fi.com/cdn/kofi2.png?v=3' border='0' alt='Buy Me a Coffee at ko-fi.com' title='KO-FI' /></a>
[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/M4M1JNH5G "KO-FI")
<br />
[![ko-fi](https://user-images.githubusercontent.com/95628489/231759262-25661006-b7ca-4967-a79d-2b465cd9575a.png)](https://ko-fi.com/M4M1JNH5G "KO-FI QR-CODE")

# DISCORD SERVER:<br />

<https://discord.com/invite/wx4ThpAsmw> **/** <https://discord.gg/wx4ThpAsmw><br />
[<img src="https://discordapp.com/api/guilds/1022465460517740654/widget.png?style=banner2" alt="Our Official Discord Server!"></img>](https://discord.com/invite/wx4ThpAsmw)<br />

