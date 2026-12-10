"""Exercise the map preset and actual option parser without connecting to Roblox."""
from pathlib import Path
import subprocess
import sys
import tempfile

root=Path(__file__).resolve().parents[1]
source=(root/'saveinstance.luau').read_text(encoding='utf-8')
start=source.index('\t\tlocal args = table.pack(...)')
end=source.index('\n\tif not writefile', start)
parser=source[start:end].rsplit('\n\tend',1)[0]
preset=(root/'maps_only.lua').read_text(encoding='utf-8')
assert 'Terrain = true' not in preset
assert 'if OPTIONS.SaveTerrainData then' in source
assert 'if NilInstances and global_container.getnilinstances then' in source
harness=r'''
local checks=0
local function check(value,message)checks+=1;assert(value,message)end
local workspace={instance=true,name='Workspace'}
local lighting={instance=true,name='Lighting'}
local material={instance=true,name='MaterialService'}
local function parse(...)
 local OPTIONS={mode='optimized',IsModel=false,NilInstances=true,SaveTerrainData=true,
  SaveReport=true,Decompile=true,Resume=true,scriptcache=true}
 local OPTIONS_lowercase,OptionsAliasesInverse_lowercase,SaveInstanceOptions_valid={},{},{}
 for _,key in ipairs({'mode','IsModel','Binary','FilePath','NilInstances','SaveTerrainData',
  'SaveReport','Decompile','SaveBytecode','RecoverScriptsFromAssets','scriptcache','Resume',
  'AntiIdle','IgnoreList'})do OPTIONS_lowercase[string.lower(key)]=key end
 OPTIONS_lowercase.savenil='NilInstances';OPTIONS_lowercase.savenilinstances='NilInstances'
 local function typeof(value)if type(value)=='table' and value.instance then return 'Instance'end;return type(value)end
 local function index(value,key)return value[key]end
 PARSER
 return OPTIONS
end
for _,key in ipairs({'NilInstances','NILINSTANCES','SaveNil','SaveNilInstances'})do
 check(parse({[key]=false}).NilInstances==false,'false ignored for '..key)
 check(parse({[key]=true}).NilInstances==true,'true ignored for '..key)
end
check(parse({}).NilInstances==true,'ordinary export default changed')
local env={workspace=workspace,game={PlaceId=42,GetService=function(_,name)
 if name=='Lighting'then return lighting end;if name=='MaterialService'then return material end
 error('unexpected service: '..name)
end,HttpGet=function(_,url)
 local ref=url:match('/([%da-f]+)/saveinstance%.luau$')
 check(ref~=nil and #ref==40,'unpinned preset URL')
 return 'stub exporter'
end},os={time=function()return 123 end}}
local captured
env.loadstring=function(text)
 check(text=='stub exporter','unexpected code load')
 return function()return function(roots,options)
  captured=parse(roots,options);return 'saved.rbxl'
 end end
end
setmetatable(env,{__index=getfenv()})
local run=assert(loadstring(PRESET));setfenv(run,env)
check(run()=='saved.rbxl','export result not returned')
check(captured.ExtraInstances[1]==workspace and captured.ExtraInstances[2]==lighting
 and captured.ExtraInstances[3]==material and #captured.ExtraInstances==3,'map roots incorrect')
check(captured.IsModel==false and captured.mode=='invalidmode','preset collects other services or saves as model')
check(captured.NilInstances==false,'nil collection still enabled')
check(captured.SaveTerrainData==false and captured.SaveReport==false,'generated modules enabled')
check(captured.IgnoreList.Terrain==nil,'native terrain filtered out')
check(captured.IgnoreList.Script and captured.IgnoreList.LocalScript and captured.IgnoreList.ModuleScript,'scripts not excluded')
check(captured.IgnoreList.Folder[1]=='Nil Instances','old nil folder not excluded')
check(captured.Resume==false and captured.scriptcache==false and captured.Decompile==false,'full-export recovery or decompiler still used')
check(captured.Binary==true and captured.FilePath=='MapOnly_42_123','output path/type incorrect')
print('Passed '..checks..' map-only preset and real option-parser checks; native terrain stays enabled')
'''.replace('PARSER',parser)
assert ']====]' not in preset
with tempfile.TemporaryDirectory() as directory:
 path=Path(directory)/'maps_only.luau'
 path.write_text('local PRESET=[====['+preset+']====]\n'+harness,encoding='utf-8')
 subprocess.run([sys.argv[1],str(path)],check=True)
