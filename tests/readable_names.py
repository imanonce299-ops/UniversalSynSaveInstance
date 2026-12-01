"""Check the supplied bag-module naming failure with native Luau execution."""
from pathlib import Path
import subprocess
import sys
import tempfile
source = Path("saveinstance.luau").read_text(encoding="utf8")
helper = source.split("-- BEGIN SOURCE FORMATTER", 1)[1].split("-- END SOURCE FORMATTER", 1)[0]
fixture = Path("tests/fixtures/bag_readability.luau").read_text(encoding="utf8")
harness = r'''
local checks=0
local function check(value,message) checks+=1; assert(value,message) end
local output=formatScriptSource(original,true,{Name="BagMenu"},true)
for _,name in ipairs({"_p","yellowColor","purpleColor","darkPurpleColor","usableItems","bagMenu","iconId","itemIcon","partyMember","partySlot","hpbar","selectionGui","inputObject","guiObject","position"}) do
    check(string.find(output,name,1,true)~=nil,"missing semantic name: "..name.."\n"..output)
end
check(output~=formatScriptSource(original,false,{Name="BagMenu"},true),"bag module layout was skipped")
check(string.find(output,"\n\tlocal",1,true)~=nil,"bag module body not indented")
check(not string.match(output,"[uvp]%d+"),"generated binding survived\n"..output)
check(not string.find(output,"_ret",1,true),"generated call-return name survived")
check(string.find(output,"function bagMenu.getItemIcon",1,true)~=nil,"public method key changed")
check(formatScriptSource(output,true,{Name="BagMenu"},true)==output,"not idempotent")
local environment=setmetatable({
    Color3={fromRGB=function(r,g,b) return {r,g,b} end},
    UDim2={fromScale=function(x,y) return {x,y} end},
    script={FindFirstChild=function() return nil end},
}, {__index=getfenv()})
local function execute(source)
    local compiled=assert(loadstring(source))
    setfenv(compiled,environment)
    local context={Utilities={Create=function() return function(properties) return properties end end},
        IconUtil={createItemIcon=function(id) return {icon=id} end}}
    return compiled()(context)
end
local before,after=execute(original),execute(output)
for _,input in ipairs({17,{icon=18,iconColor="pink"},{num=19}}) do
    local expected=before:getItemIcon(input,"blue")
    local actual=after:getItemIcon(input,"blue")
    check(actual.icon==expected.icon,"icon behavior changed")
    check(actual.ImageColor3==expected.ImageColor3,"color behavior changed")
    check(actual.Size[1]==expected.Size[1] and actual.Position[1]==expected.Position[1],"layout changed")
end
local first,second={name="First"},{name="Second"}
before:selectItem(first,{},1); after:selectItem(second,{},1)
check(before.selection==first and after.selection==second,"controller receiver changed")
check(after.selectionGui.Name=="SelectedItem","curried Create behavior changed")
-- Non-overlapping method scopes can reuse controller without suffix accumulation.
check(string.find(output,"function bagMenu.selectItem(controller,",1,true)~=nil,"receiver name not reused")
local interpolationCases={
    [[return function(u1) local v7=u1.Value; return `value {v7+12}` end]],
    [[return function(u1) local v7=u1.Value; return `value {if v7>=7 then `{v7}` else "none"}` end]],
    [[return function(u1) local v7=u1.Value; return `u1 {v7} {[=[literal u1]=]}` end]],
    [[return function(u1) local v7=u1.Value; return `{(function(v8) local v9=v8+1; return v9 end)(v7)}` end]],
}
for index,sample in ipairs(interpolationCases) do
    local formatted=formatScriptSource(sample,true,nil,true)
    check(not string.match(formatted,"v%d+"),"interpolation bypassed inference: "..index.."\n"..formatted)
    check(assert(loadstring(formatted))()({Value=7})==assert(loadstring(sample))()({Value=7}),"interpolation semantics changed")
end
print("Passed "..checks.." native bag-module readability checks")
'''
with tempfile.TemporaryDirectory(prefix="ussi-bag-") as directory:
    program=Path(directory)/"bag_readability.luau"
    program.write_text(helper+"\nlocal original=[====["+fixture+"]====]\n"+harness,encoding="utf8")
    result=subprocess.run([sys.argv[1],str(program)],capture_output=True,text=True)
    if result.returncode:
        sys.stderr.write(result.stdout+result.stderr)
        raise SystemExit(result.returncode)
    print(result.stdout.strip())
