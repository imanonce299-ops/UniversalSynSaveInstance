"""Run the actual capability resolver without touching a game or an executor."""
from pathlib import Path
import subprocess
import sys
import tempfile

source = Path(__file__).resolve().parents[1].joinpath("saveinstance.luau").read_text(encoding="utf-8")
section = source.split("-- BEGIN STARTUP CAPABILITIES", 1)[1].split("-- END STARTUP CAPABILITIES", 1)[0]
harness = r'''
local checks, calls = 0, 0
local function check(ok, message) checks += 1; assert(ok, message) end
local function forbidden() error("startup invoked a capability, scanned a table, or used a metatable") end
local trap = setmetatable({}, {__index=forbidden, __iter=forbidden, __tostring=forbidden})
local function api() calls += 1 end
local function resolve(values)
    local env = {type=type,rawget=rawget,crypt=trap,syn=trap,_G=trap,shared=trap,
        getgc=forbidden,getreg=forbidden,getgenv=forbidden,loadstring=forbidden,
        gethiddenproperty_bait=forbidden,globalcontainer={gethiddenproperty=forbidden}}
    for name,value in pairs(values) do env[name]=value end
    local run=assert(loadstring(SOURCE .. "\nreturn global_container"))
    setfenv(run, env)
    return run()
end
local empty=resolve({})
check(next(empty)==nil, "missing capabilities must remain absent")
local exact=resolve({gethiddenproperty=api,gethui=api,getnilinstances=api,
    getscriptbytecode=api,protectgui=api,setrbxclipboard=api,base64encode=api,base64decode=api})
for _,name in ipairs({"gethiddenproperty","gethui","getnilinstances","getscriptbytecode",
    "protectgui","setrbxclipboard","base64encode","base64decode"}) do
    check(exact[name]==api, "explicit capability missing: " .. name)
end
local aliases=resolve({crypt={base64={encode=api,decode=api}},syn={protect_gui=api}})
check(aliases.base64encode==api and aliases.base64decode==api and aliases.protectgui==api,
    "supported library aliases missing")
local flat=resolve({crypt={base64encode=api,base64decode=api}})
check(flat.base64encode==api and flat.base64decode==api, "flat crypt aliases missing")
local invalid=resolve({gethiddenproperty={},gethui=true,getnilinstances=4,
    getscriptbytecode="not a function",protectgui={},setrbxclipboard=false,
    base64encode=true,base64decode=7})
check(next(invalid)==nil, "nonfunction capabilities must be rejected")
local preferred=resolve({base64encode=api,base64decode=api,protectgui=api,
    crypt={base64encode=forbidden,base64decode=forbidden},syn={protect_gui=forbidden}})
check(preferred.base64encode==api and preferred.base64decode==api and preferred.protectgui==api,
    "explicit names must take priority")
check(calls==0, "capability resolution must not invoke API functions")
print("Passed " .. checks .. " startup capability checks without scanning or calling capabilities")
'''
# A long-bracket literal keeps the source intact without executing it in Python.
delimiter = "===="
assert "]" + delimiter + "]" not in section
script = "local SOURCE = [" + delimiter + "[" + section + "]" + delimiter + "]\n" + harness
with tempfile.TemporaryDirectory() as directory:
    path = Path(directory) / "startup.luau"
    path.write_text(script, encoding="utf-8")
    subprocess.run([sys.argv[1], str(path)], check=True)
