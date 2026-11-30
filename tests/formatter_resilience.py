"""Exercise valid Luau constructs that previously raised formatter stack errors."""
from pathlib import Path
import subprocess
import sys
import tempfile
source=Path("saveinstance.luau").read_text(encoding="utf8")
helper=source.split("-- BEGIN SOURCE FORMATTER",1)[1].split("-- END SOURCE FORMATTER",1)[0]
harness=r'''
local checks=0
local function check(value,message) checks+=1; assert(value,message) end
local fixtures={
    [[return function(u1)
        local v7 = {
            if u1.Ready then 1 else 2,
        };
        return v7[1]
    end]],
    [[return function(u1)
        local v7 =
            if u1.Ready then 1 else 2;
        return v7
    end]],
    [[return function(u1)
        return (
            if u1.Ready then 1 else 2
        )
    end]],
    [[return function(u1)
        local v7 = 10 +
            if u1.Ready then 1 else 2;
        return v7
    end]],
    [[return function(u1)
        local function first(x) return x end
        return first(
            if u1.Ready then 1 else 2
        )
    end]],
    [[return function(u1)
        local v7 = if u1.Ready then
            if u1.Other then 3 else 1
        else 2
        return v7
    end]],
    [[return function(u1)
        local v7: (number) -> number = function(x) return x+1 end
        return v7(u1.Value)
    end]],
    [[return function(u1)
        type Data = {value: number, callback: (number) -> number}
        local v7 = {value=u1.Value, callback=function(x) return x+1 end}
        return v7.callback(v7.value)
    end]],
}
for index,sample in ipairs(fixtures) do
    local original=assert(loadstring(sample))()
    local before=#warnings
    local output=formatScriptSource(sample,true,nil,true)
    check(#warnings==before,"unexpected warning: "..index.." "..tostring(warnings[#warnings]))
    local processed=formatScriptSource(sample,false,nil,true)
    check(output~=processed,"layout was skipped: "..index)
    check(string.find(output,"\n\t",1,true)~=nil,"body was not indented: "..index)
    local exported=assert(loadstring(output))()
    for _,context in ipairs({{Ready=true,Other=true,Value=5},{Ready=true,Other=false,Value=7},{Ready=false,Other=false,Value=9}}) do
        check(exported(context)==original(context),"behavior changed: "..index)
    end
    check(formatScriptSource(output,true,nil,true)==output,"not idempotent: "..index)
end
-- Name inference remains intact while conditional expressions are protected during layout.
local output=formatScriptSource(fixtures[1],true,nil,true)
check(string.find(output,"function(_p)",1,true)~=nil,"context rename lost")
check(not string.find(output,"v7",1,true),"local rename lost")
-- Unexpected failures still include their reason; they are not silently suppressed.
local before=#warnings
local retained=formatScriptSource("return 1",function() error("injected formatter failure") end)
check(retained=="return 1","failed callback discarded source")
check(#warnings==before+1 and string.find(warnings[#warnings],"injected formatter failure",1,true)~=nil,"error reason missing")
local legacy = [[return function(u1)
    local function invoke(p2: function?)
        if type(p2)=="function" then return p2(u1.Value) end
        return 0
    end
    return invoke(function(value) return value+1 end)
end]]
check(loadstring(legacy)==nil,"legacy function annotation unexpectedly valid")
local normalized=formatScriptSource(legacy,true,nil,true)
check(not string.match(normalized,":%s*function"),"bare function annotation survived")
check(assert(loadstring(normalized))()({Value=6})==7,"normalized callback behavior changed")
check(formatScriptSource(normalized,true,nil,true)==normalized,"callback normalization not idempotent")
local contextKey=[[return function(u1) local u2={continue=function() return u1.Value end}; return u2.continue() end]]
local contextOutput=formatScriptSource(contextKey,true,nil,true)
check(not string.find(contextOutput,"local u2",1,true),"continue field prevented naming")
check(assert(loadstring(contextOutput))()({Value=9})==9,"continue member changed")
local aliases=[[return function(u1) local sum=0; for _,v in ipairs(u1) do local u7=v; sum+=u7 end; return sum end]]
local aliased=formatScriptSource(aliases,true,nil,true)
check(not string.match(aliased,"local%s+[uvp]%d+"),"renaming created a fresh generated name")
check(assert(loadstring(aliased))()({1,2,3})==6,"loop alias behavior changed")
check(formatScriptSource(aliased,true,nil,true)==aliased,"loop aliases are not idempotent")
print("Passed "..checks.." native formatter resilience checks")
'''
with tempfile.TemporaryDirectory(prefix="ussi-layout-") as directory:
    program=Path(directory)/"formatter_resilience.luau"
    program.write_text('local warnings={}\nlocal function warn(...) local p={}; for i=1,select("#",...) do p[i]=tostring(select(i,...)) end; warnings[#warnings+1]=table.concat(p," ") end\n'+helper+'\n'+harness,encoding="utf8")
    result=subprocess.run([sys.argv[1],str(program)],capture_output=True,text=True)
    if result.returncode:
        sys.stderr.write(result.stdout+result.stderr)
        raise SystemExit(result.returncode)
    print(result.stdout.strip())
