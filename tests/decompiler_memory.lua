-- Run from repository root: lua tests/decompiler_memory.lua
local file=assert(io.open('saveinstance.luau','rb'))
local source=file:read('*a');file:close()
local helper=assert(source:match('%-%- BEGIN SAVE TOOLS(.-)%-%- END SAVE TOOLS'))
local tools=assert(load(helper..'\nreturn SaveTools'))()
local checks=0
local function check(value,message)checks=checks+1;assert(value,message)end
local cache,stats=tools.memoryCache(20,2)
cache.a='123456789'
cache.b='123456789'
check(stats.bytes==20 and stats.entries==2,'cache accounting incorrect')
cache.c='123456789'
check(cache.a==nil and cache.b~=nil and cache.c~=nil,'FIFO eviction failed')
cache.b='x'
check(stats.bytes==12 and stats.entries==2,'replacement accounting incorrect')
cache.c=nil
check(stats.bytes==2 and stats.entries==1,'deletion accounting incorrect')
cache.big=string.rep('x',30)
check(cache.big==nil and stats.bytes==2,'oversized entry retained')
for i=1,10000 do cache[tostring(i)]='value' end
check(stats.entries<=2 and stats.bytes<=20,'cache grows across repeated writes')
local zero,zeroStats=tools.memoryCache(0,0)
zero.a='a'
check(zero.a==nil and zeroStats.entries==0,'zero cache budget ignored')

-- Deterministic scheduler: intentionally stalled native calls never finish until
-- the test resumes them. No sleeps, executor APIs, or live scripts are used.
local now,sequence=0,0
local queue={}
local scheduler={}
local function enqueue(delay,callable,...)
 sequence=sequence+1
 local item={time=now+delay,id=sequence,thread=type(callable)=='thread' and callable or coroutine.create(callable),args=table.pack(...)}
 queue[#queue+1]=item
 return item
end
function scheduler.defer(callable,...)return enqueue(0,callable,...)end
function scheduler.delay(delay,callable,...)return enqueue(delay,callable,...)end
function scheduler.cancel(item)item.cancelled=true end
local function advance(time)
 while true do
  table.sort(queue,function(a,b)return a.time==b.time and a.id<b.id or a.time<b.time end)
  local item=queue[1]
  if not item or item.time>time then break end
  table.remove(queue,1);now=item.time
  if not item.cancelled then assert(coroutine.resume(item.thread,table.unpack(item.args,1,item.args.n)))end
 end
 now=time
end
local function call(fn,...)
 local result
 local args=table.pack(...)
 local thread=coroutine.create(function()result=table.pack(fn(table.unpack(args,1,args.n)))end)
 assert(coroutine.resume(thread))
 return function()return result,thread end
end
local state={}
local fast=tools.timeoutHandler(2,function(...)return tostring(select('#',...))end,'timeout',scheduler,state)
local result=call(fast,1,nil,3,nil)
advance(0)
local value,thread=result()
check(value[1]==true and value[2]=='4' and coroutine.status(thread)=='dead','success/argument preservation failed')
check(state.active==nil,'successful call retained state')
advance(3)
check(#queue==0,'success left live timer/idle worker')
local nativeThread,calls
calls=0
local function slow()
 calls=calls+1;nativeThread=coroutine.running();coroutine.yield();return 'late'
end
local slowState={}
local slowHandler=tools.timeoutHandler(1,slow,'timeout',scheduler,slowState)
local timed=call(slowHandler)
advance(3);advance(4)
local expired=timed()
check(expired[1]==false and expired[2]=='timeout','timeout did not resume caller')
check(slowState.active and slowState.active.thread==nil and slowState.active.args==nil,'timed-out worker retained caller/argument table')
local reloaded=tools.timeoutHandler(1,slow,'timeout',scheduler,slowState)
for _=1,1000 do
 local ok,message=reloaded()
 assert(ok==false and message:find('previous call',1,true))
end
check(calls==1 and #queue==0,'retries/reload spawned replacement native calls')
assert(coroutine.resume(nativeThread))
check(slowState.active==nil,'late completion did not clear busy state')
check(expired[2]=='timeout','late result overwrote original response')
local nextCall=call(reloaded)
advance(4)
check(calls==2,'new calls did not resume after native completion')
assert(coroutine.resume(nativeThread))
advance(4)
check(nextCall()[1]==true and nextCall()[2]=='late','second completion returned wrong result')
advance(6)
local failure=tools.timeoutHandler(1,function()error('expected failure')end,'timeout',scheduler,{})
local failed=call(failure);advance(6)
check(failed()[1]==false and failed()[2]:find('expected failure',1,true),'exception not propagated')
local noTimeoutState={}
local noTimeout=tools.timeoutHandler(-1,slow,'timeout',scheduler,noTimeoutState)
local waiting=call(noTimeout);advance(6);advance(100)
check(waiting()==nil and noTimeoutState.active~=nil,'disabled timeout did not wait')
check(noTimeout()==false,'disabled timeout allowed overlapping native calls')
assert(coroutine.resume(nativeThread));advance(100)
check(waiting()[1]==true and noTimeoutState.active==nil,'disabled timeout completion failed')

-- Exercise source-journal rotation and hydration with real source byte lengths.
local files,records,encoded={}, {},0
local fs={exists=function(path)return files[path]~=nil end,read=function(path)return files[path]end,
 write=function(path,value)files[path]=value end,append=function(path,value)files[path]=(files[path]or'')..value end}
local function encode(record)
 encoded=encoded+1
 local line=tostring(encoded)..':'..string.rep('x',#record.source)
 records[tostring(encoded)]=record
 return line
end
local function decode(line)return records[line:match('^(%d+):')]end
local function identity(value)return value end
local disk=tools.scriptCache(fs,'source',encode,decode,identity)
local large=string.rep('a',6*1024*1024)
check(disk:Put('one',large),'first source not written')
check(disk:Put('two',large),'second source not written')
check(disk:Put('three',large),'third source not written')
check(#files.source<=16*1024*1024 and not files.source:find('1:',1,true),'journal did not rotate')
check(disk:Get('one')==nil and disk:Get('three')==large,'disk index memory budget failed')
local restarted=tools.scriptCache(fs,'source',encode,decode,identity)
check(restarted:Get('three')==large,'rotated journal did not reload')
files.legacy='1:'..string.rep('x',#large)..'\n2:'..string.rep('x',#large)..'\n3:'..string.rep('x',#large)..'\n'
local legacy=tools.scriptCache(fs,'legacy',encode,decode,identity)
check(#files.legacy<=16*1024*1024 and legacy:Get('three')==large,'oversized legacy journal was not trimmed/recovered')
local huge=string.rep('a',17*1024*1024)
check(disk:Put('huge',huge)==false and #files.source<=16*1024*1024,'oversized journal record retained or reported saved')
local assetLoader=assert(source:match('(local function loadTree%(assetId%).-)\n\tlocal function sourceFromAsset'))
local destroyed=0
local loaded={Destroy=function()destroyed=destroyed+1 end}
local assetEnv=setmetatable({service={InsertService={LoadLocalAsset=function()return loaded end}},
 nodeKey=function()return 'Model' end,assetNodeTree=function()error('source unreadable')end},{__index=_G})
local loadAsset=assert(load(assetLoader..'\nreturn loadTree',nil,'t',assetEnv))()
check(loadAsset(1)==false and destroyed==1,'failed asset-source extraction leaked temporary model')
assetEnv.assetNodeTree=function()return {source='return 1'}end
check(loadAsset(1).children.Model.source=='return 1' and destroyed==2,'successful asset-source extraction leaked temporary model')
print('Passed '..checks..' bounded-cache, timeout, checkpoint-memory, and temporary-asset checks')
