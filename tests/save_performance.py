"""Native regression checks for cooperative formatting and bounded terrain encoding."""
from pathlib import Path
import base64
import json
import subprocess
import sys
import tempfile
source=Path('saveinstance.luau').read_text(encoding='utf8')
def section(name):
    return source.split('-- BEGIN '+name,1)[1].split('-- END '+name,1)[0]
raw=b'abc\x00\xff'*20000
prefix=base64.b64encode(raw[:45000]).decode('ascii')
last=base64.b64encode(raw[90000:]).decode('ascii')
expected=base64.b64encode(raw).decode('ascii')
harness=r'''
local checks=0
local function check(value,message) checks+=1;assert(value,message) end
local lines={"return function(u1)","local sum=0"}
for index=1,700 do lines[#lines+1]="do local v"..index.."=u1.Value; sum+=v"..index.." end" end
lines[#lines+1]="return sum\nend"
local sample=table.concat(lines,"\n")
local pauses,output=0,nil
local thread=coroutine.create(function()
    return formatScriptSource(sample,true,nil,true,false,function()pauses+=1;coroutine.yield()end)
end)
while coroutine.status(thread)~="dead" do
    local ok,value=coroutine.resume(thread)
    assert(ok,value)
    if coroutine.status(thread)=="dead" then output=value end
end
check(pauses>30,"large source never yielded")
check(output==formatScriptSource(sample,true,nil,true,false),"yielding changed formatted output")
check(assert(loadstring(output))()({Value=3})==2100,"cooperative rename changed behavior")
check(formatScriptSource(output,true,nil,true,false)==output,"cooperative formatting not idempotent")
local raw=string.rep("abc"..string.char(0,255),20000)
local calls,largest,archiveYields=0,0,0
local archive=AssetMaps.archive({entries={{key="payload",data=raw}}},function(bytes)
    calls+=1;largest=math.max(largest,#bytes)
    assert(#bytes<=45000,"encoder received a whole oversized fragment")
    return #bytes==45000 and PREFIX or LAST
end,function()archiveYields+=1 end)
check(calls==3 and largest==45000,"terrain payload encoding was not bounded")
check(archiveYields>=3,"terrain payload encoding did not yield")
local memo={}
local function materialize(descriptor)
    if memo[descriptor]~=nil then return memo[descriptor] end
    local children={}
    for _,child in ipairs(descriptor.children) do
        children[#children+1]={Name=child.name,descriptor=child,IsA=function()return true end}
    end
    local script={GetChildren=function()return children end,FindFirstChild=function(_,name)
        for _,child in ipairs(children)do if child.Name==name then return child end end
    end}
    local compiled=assert(loadstring(descriptor.source))
    setfenv(compiled,setmetatable({script=script,require=function(child)return materialize(child.descriptor)end},{__index=getfenv()}))
    local result=compiled();memo[descriptor]=result;return result
end
local data=materialize(archive)
check(data.entries.payload.ReadBase64()==EXPECTED,"segmented base64 differs from independent Python encoding")
check(data.entries.payload.Read()==raw,"segmented terrain payload failed roundtrip/checksum")
print("Passed "..checks.." native save responsiveness checks; "..pauses.." formatter yield points")
'''
program=section('SOURCE FORMATTER')+'\n'+section('SAVE TOOLS')+'\n'+section('ASSET CONTENT MAP')+'\n'
program+='local PREFIX='+json.dumps(prefix)+'\nlocal LAST='+json.dumps(last)+'\nlocal EXPECTED='+json.dumps(expected)+'\n'+harness
with tempfile.TemporaryDirectory(prefix='ussi-responsive-') as directory:
    target=Path(directory)/'responsiveness.luau'
    target.write_text(program,encoding='utf8')
    result=subprocess.run([sys.argv[1],str(target)],capture_output=True,text=True)
    if result.returncode:
        sys.stderr.write(result.stdout+result.stderr)
        raise SystemExit(result.returncode)
    print(result.stdout.strip())
