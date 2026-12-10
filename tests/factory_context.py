"""Run the actual source formatter's factory fallback in the native Luau runtime."""
from pathlib import Path
import subprocess
import sys
import tempfile

source = Path("saveinstance.luau").read_text(encoding="utf8")
helper = source.split("-- BEGIN SOURCE FORMATTER", 1)[1].split("-- END SOURCE FORMATTER", 1)[0]
harness = r'''
local checks = 0
local function check(value, message)
    checks += 1
    assert(value, message)
end
local fixtures = {
    {[[return function(u1) local value=(u1 :: any).Value; return value end]], 7},
    {[[return function(u1) local function pick<T>(value:T):T return value end; return pick(u1.Value) end]], 7},
    {[[return function(u1) local context: typeof(u1)=u1; return context.Value end]], 7},
    {[[return function(u1) return `value {u1.Value}` end]], "value 7"},
    {[[return function(u1) return `value {if u1.Ready then `{u1.Value}` else "other"}` end]], "value 7"},
    {[[return function(u1) local function read() return u1.Value end; local function same(u1) return u1 end; local x=(u1 :: any).Value; return read()+same(3)+x end]], 17},
    {[[return function(u1) local state={u1 = (u1 :: any).Value}; return state.u1 end]], 7},
    {[[return function(u1) local _p=10; return (u1 :: any).Value+_p end]], 17, "_p2"},
    {[[return function(u1) local u1=u1.Child; return (u1 :: any).Value end]], 9},
    {[[return function(u1) return `u1 {`literal u1 {u1.Value}`}` end]], "u1 literal u1 7"},
    {[[return function(u1) local v=(u1 :: any); return v:u1() end]], 7},
    {[[-- header
return function(u1)
    local cast = u1 :: any
    return cast.Value
end;]], 7},
    {[[return function(u1) local function example() return {u1 = (u1 :: any).Value} end; return example().u1 end]], 7},
}
local context = {Value=7,Ready=true,Child={Value=9},u1=function(self) return self.Value end}
for index, fixture in ipairs(fixtures) do
    local original = fixture[1]
    local output = formatScriptSource(original, true, nil, true)
    local parameter = fixture[3] or "_p"
    check(string.find(output,"function("..parameter..")",1,true) ~= nil, "factory unchanged: "..index.."\n"..output)
    check(string.find(output,"function(u1)",1,true) == nil, "old factory parameter: "..index)
    local originalFactory=assert(loadstring(original))()
    local exportedFactory=assert(loadstring(output))()
    check(originalFactory(context)==fixture[2],"original fixture behavior: "..index)
    check(exportedFactory(context)==fixture[2],"changed behavior: "..index)
    check(formatScriptSource(output,true,nil,true)==output,"not idempotent: "..index)
end
-- Compile-only validation must never execute source.
local dangerous=[[return function(u1) error("DO NOT RUN"); return (u1 :: any).Value end]]
check(string.find(formatScriptSource(dangerous,false,nil,true),"function(_p)",1,true) ~= nil,"compile-only validation")
-- A multiple return can contain a global u1 outside the first factory; keep it intact.
local multi=[[return function(u1) return (u1 :: any).Value end, function() return u1 end]]
check(formatScriptSource(multi,false,nil,true)==multi,"multiple returned expressions changed")
-- A surrounding named field can be ambiguous without the full grammar; refuse partial edits.
local ambiguous=[[return function(u1) local t={first=0,u1=(u1 :: any).Value}; return t.u1 end]]
check(formatScriptSource(ambiguous,false,nil,true)==ambiguous,"ambiguous key changed")
print("Passed "..checks.." native factory-context fallback checks")
'''
with tempfile.TemporaryDirectory(prefix="ussi-factory-") as directory:
    program = Path(directory) / "factory_context.luau"
    program.write_text(helper + "\n" + harness, encoding="utf8")
    result = subprocess.run([sys.argv[1], str(program)], text=True, capture_output=True)
    if result.returncode:
        sys.stderr.write(result.stdout + result.stderr)
        raise SystemExit(result.returncode)
    print(result.stdout.strip())
