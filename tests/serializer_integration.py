"""Exercise the actual binary/XML emitters using Luau's real buffer library.

Usage: python tests/serializer_integration.py /path/to/luau[.exe]
The small filesystem and JSON adapters are isolated test doubles; emitters,
AssetContentMap codecs, validation, and checkpoint recovery come from the source.
"""
from pathlib import Path
import json
import base64
import struct
import subprocess
import sys
import xml.etree.ElementTree as ET
import zlib

root = Path(__file__).resolve().parents[1]
source = (root / 'saveinstance.luau').read_text(encoding='utf-8')

def section(start, end):
    a = source.index(start)
    return source[a:source.index(end, a)]

helpers = section('    -- BEGIN WORKSPACE EXTRA PARENTING', '    -- END WORKSPACE EXTRA PARENTING') + '\n' + section('-- BEGIN SAVE TOOLS', '-- END SAVE TOOLS') + '\n' + section('-- BEGIN ASSET CONTENT MAP', '-- END ASSET CONTENT MAP')
references = section('local function zigzag32(', 'local function splitU64(') + section('local function writeRefPlane(', '-- Encoder factories')
binary_codecs = section('local Binary_Encoders = {', '\t["bool"] =') + '\n}\n'
emitters = section('\tlocal function emitBinary(ctx)', '\tlocal function save_game()')
xml_asset = section('    AssetContentMap = function(raw)', '\t_cdata = function')
resume_prelude = section('\tlocal function save_game()', '\t\tSaveNotCreatable = SaveNotCreatable')

setup = r'''
local StreamBuffer = {}
local methods = {}
methods.__index = methods
function StreamBuffer.new(capacity)
    return setmetatable({buf=buffer.create(math.max(capacity,64)),len=0},methods)
end
function methods:allocRegion(size)
    local old=self.len
    if old+size>buffer.len(self.buf) then
        local replacement=buffer.create(math.max(old+size,buffer.len(self.buf)*2))
        buffer.copy(replacement,0,self.buf,0,old);self.buf=replacement
    end
    self.len=old+size;return old
end
function methods:writeu8(value) buffer.writeu8(self.buf,self:allocRegion(1),value) end
function methods:writeu32(value) buffer.writeu32(self.buf,self:allocRegion(4),value) end
function methods:writestring(value)
    local offset=self:allocRegion(#value);buffer.writestring(self.buf,offset,value)
end
function methods:writeLenString(value) self:writeu32(#value);self:writestring(value) end
function methods:tostring() return buffer.readstring(self.buf,0,self.len) end
local opaque=string.char(86,88,70,71,0,255)
local map={entries={{key='L3;0,0,0;N4',data=opaque}}}
local service={HttpService={}}
function service.HttpService:JSONDecode() error('No JSON decoding expected for table maps') end
function service.HttpService:JSONEncode(entries)
    assert(entries[1].key=='L3;0,0,0;N4' and entries[1].data=='VlhGRwD/')
    return '[{"key":"L3;0,0,0;N4","data":"VlhGRwD/"}]'
end
local legacyGrid=string.char(1,1)..string.rep("\0",12)..string.char(130,7)
local function base64encode(value)
    if value==opaque then return 'VlhGRwD/' end
    if value==string.char(1,5) then return 'AQU=' end
    assert(value==legacyGrid);return "AQEAAAAAAAAAAAAAAACCBw==" end
local function base64decode() error('No base64 decoding expected') end
local function escape(value)
    return (value:gsub('&','&amp;'):gsub('<','&lt;'):gsub('>','&gt;'))
end
local XML_Encoders={
    string=escape,BinaryString=function(raw)return base64encode(raw),"BinaryString"end,ProtectedString=function(raw)return '<![CDATA['..raw..']]>'end,
XML_ASSET
}
local Type_Ids={string=1,BinaryString=1,ProtectedString=1,AssetContentMap=35,SharedString=28}
local totalsize,readCount,reportReads=0,0,0
local report=SaveTools.report(42)
local saveProgress={SetPhase=function()end,Refresh=function()end,Step=function()end}
local function yieldIfDue()end
local function yieldFrame()end
local function get_size_format()return tostring(totalsize)..' B'end
local function isLuaSourceContainer()return false end
local function reportPath(instance)return instance.Name end
local function warn(...)error('Unexpected warning')end
local CompressionMode,CompressionLevel,StatusText,IsModel=false,0,nil,false
local IgnoreProperties,SharedBinaryStrings={},false
local IgnorePropertiesOfNotScriptsOnScriptsMode=false
local SaveNotCreatableWillBeEnabled,HasAutoRemaps=false,false
local OPTIONS={Binary=true}
local ClassList={ModuleScript={},TerrainRegion={}}
local defaultInstances,IgnoreDefaultProperties={},false
local SaveCacheInterval=20
local pendingExtras,sharedStrings={},{}
local __BREAK={}
local function readProperty(instance,prop)readCount+=1;return instance[prop.Name]end
local function GetInheritedProps()
    return {{Name='Name',ValueType='string',Category='DataType',CanRead=true},
        {Name='SmoothGrid',ValueType='BinaryString',Category='DataType',CanRead=false},
        {Name='VoxelGridAssetContentMap',ValueType='AssetContentMap',Category='DataType',CanRead=false}}
end
local function refIsInvalid()return false end
local module={Name='TerrainData',ClassName='ModuleScript'}
local native={Name='NativeTerrain',ClassName='TerrainRegion',VoxelGridAssetContentMap=map,SmoothGrid=string.char(1,5)}
local reportNode={Name='SaveReport',ClassName='ModuleScript'}
local entries={}
entries[module]={class='ModuleScript',tag='ModuleScript',propClass='ModuleScript',propsOnly=true,
    override={Properties={Name='TerrainData',Source='return {}'}},children={}}
entries[native]={class='TerrainRegion',tag='TerrainRegion',propClass='TerrainRegion',propsOnly=false,children={}}
entries[reportNode]={class='ModuleScript',tag='ModuleScript',propClass='ModuleScript',propsOnly=true,deferLast=true,
    override={Properties={Name='SaveReport',Source=function()
        assert(readCount>=2,'Report was resolved before ordinary properties')
        reportReads+=1;return 'return {status="collection complete"}'
    end}},children={}}
local ctx={entries=entries,refs={[module]=0,[native]=1,[reportNode]=2},ordered={module,native,reportNode},
    mainRoots={module,native,reportNode},classList={a={module},b={native},late={reportNode}},instCount=3,instTypeCount=3}
'''.replace('XML_ASSET', xml_asset)

tests = r'''
local encoded=emitBinary(ctx)
local verification=SaveTools.validateOutput(encoded,true)
assert(verification.classes==3 and verification.instances==3)
assert(verification.bytes==totalsize,'Binary reported size differs from actual bytes')
local bytes=table.concat(encoded)
assert(bytes:find(opaque,1,true),'Expanded voxel bytes disappeared')
local cursor,mapProps=33,0
while cursor<=#bytes do
    local header=buffer.fromstring(bytes:sub(cursor,cursor+15))
    local name=bytes:sub(cursor,cursor+3)
    local packed,raw=buffer.readu32(header,4),buffer.readu32(header,8)
    assert(packed==0,'This fixture is uncompressed')
    if name=='PROP' then
        local payload=buffer.fromstring(bytes:sub(cursor+16,cursor+15+raw))
        local nameLength=buffer.readu32(payload,4)
        local property=buffer.readstring(payload,8,nameLength)
        if property=='VoxelGridAssetContentMap' then
            assert(buffer.readu8(payload,8+nameLength)==35,'Wrong property type id')
            local value=buffer.readstring(payload,9+nameLength,raw-9-nameLength)
            assert(AssetMaps.normalize(value).entries[1].data==opaque)
            assert(AssetMaps.normalize(buffer.fromstring(value)).entries[1].data==opaque)
            mapProps+=1
        end
    end
    cursor+=16+raw
end
assert(mapProps==1 and reportReads==1)
local savedBinary=bytes
totalsize,readCount=0,0
OPTIONS.Binary=false
local xml=emitXML(ctx)
local xmlVerification=SaveTools.validateOutput(xml,false)
assert(xmlVerification.instances==3 and xmlVerification.bytes==totalsize)
local xmlBytes=table.concat(xml)
assert(xmlBytes:find('<AssetContentMap name="VoxelGridAssetContentMap">',1,true))
assert(xmlBytes:find('VlhGRwD/',1,true))
assert(reportReads==2)
-- Default empty expanded maps must not overwrite concrete legacy grids.
native.VoxelGridAssetContentMap={entries={}}
native.SmoothGrid=legacyGrid
totalsize,readCount=0,0
OPTIONS.Binary=true
local legacyBinary=emitBinary(ctx)
assert(SaveTools.validateOutput(legacyBinary,true).bytes==totalsize)
local legacyBytes=table.concat(legacyBinary)
assert(not legacyBytes:find('VoxelGridAssetContentMap',1,true))
assert(legacyBytes:find(legacyGrid,1,true))
totalsize,readCount=0,0
OPTIONS.Binary=false
local legacyXML=table.concat(emitXML(ctx))
assert(not legacyXML:find('<AssetContentMap',1,true))
assert(legacyXML:find(base64encode(legacyGrid),1,true))
assert(not report.data.counts.unreadableProperties)


-- Write and validate the actual serializer output through durable staging.
local files,documents,serial={},{},0
local function encode(value)serial+=1;documents[tostring(serial)]=value;return tostring(serial)end
local fs={write=function(path,data)files[path]=data end,read=function(path)return assert(files[path])end,
    exists=function(path)return files[path]~=nil end,append=function(path,data)files[path]=(files[path]or'')..data end}
local job=SaveTools.stageOutput(fs,'cache/','cache/pointer',encode,encoded,
    {placeId=42,id='actual_emitter',path='actual.rbxl',binary=true,segmentSize=47})
local result=SaveTools.resumeOutput(fs,'cache/','cache/pointer',encode,job)
assert(result.readback=='verified' and files['actual.rbxl']==savedBinary)
print('Passed actual Luau binary/XML emitter + expanded property + deferred report + staged writer integration')
'''
tests += r'''
do
    local game={PlaceId=42}
    local captured=SaveTools.report(42)
    captured.data.counts.savedInstances=3
    local prepared=SaveTools.stageOutput(fs,'cache/','cache/pointer',encode,encoded,
        {placeId=42,id='recover_prelude',path='recovered.rbxl',binary=true,report=captured.data})
    local checkpointFS,outputPointer,USSI_FOLDER=fs,'cache/pointer','cache/'
    local encodeJSON=encode
    local function decodeJSON(value)return assert(documents[value])end
    local OPTIONS={Resume=true,ResumeOnly=false}
    local SaveInstanceOptions_valid={}
    local USSI={SavedFiles={['new.rbxl']=true}}
    local placename,reservedSavePath='new.rbxl','new.rbxl'
    local ownsCheckpoint=false
    local report=SaveTools.report(42)
    local global_container={getnilinstances=function()return{}end}
    local persistentSourceCache,CopyToClipboard,Callback=nil,false,false
RESUME_PRELUDE
        error('FRESH_CAPTURE_REACHED')
    end
    save_game()
    assert(placename=='recovered.rbxl' and ownsCheckpoint)
    assert(report.data.resumedOutput and report.data.counts.savedInstances==3)
    assert(report.data.validation.readback=='verified' and files['recovered.rbxl']==savedBinary)
    USSI.ReliabilityBusy=nil; ownsCheckpoint=false; OPTIONS.ResumeOnly=true
    local ok,failure=pcall(save_game)
    assert(not ok and tostring(failure):find('No complete output checkpoint',1,true))
    USSI.ReliabilityBusy=true
    ok,failure=pcall(save_game)
    assert(not ok and tostring(failure):find('Another save owns',1,true))
end
local function hex(value)return (value:gsub('.',function(char)return string.format('%02x',char:byte())end))end
print('BINARY_HEX '..hex(savedBinary))
print('XML_HEX '..hex(xmlBytes))
print('BINARY_HASH '..SaveTools.checksum(savedBinary))
'''.replace('RESUME_PRELUDE', resume_prelude)

tests += r'''
local function hierarchyCase(useFallback)
    local target={Name='Workspace',ClassName='Workspace'}
    local nilFolder={Name='Nil Instances',ClassName='Folder'}
    local captured={Name='Captured',ClassName='Folder'}
    local reportItem={Name='SaveReport',ClassName='ModuleScript'}
    local entries={}
    local function entry(node,class,parent,children)
        entries[node]={class=class,tag=class,propClass=class,parent=parent,children=children or {},
            propsOnly=true,override={Properties={Name=node.Name}}}
    end
    entry(target,'Workspace')
    entry(nilFolder,'Folder',nil,{captured})
    entry(captured,'Folder',nilFolder)
    entry(reportItem,'ModuleScript')
    local ctx={entries=entries,refs={[target]=0,[nilFolder]=1,[captured]=2,[reportItem]=3},
        ordered={target,nilFolder,captured,reportItem},roots={target,nilFolder,reportItem},
        mainRoots={target,nilFolder,reportItem},classList={workspace={target},folders={nilFolder,captured},report={reportItem}},
        instCount=4,instTypeCount=3}
    local extras={{exportParent='Workspace',collectedRoots={nilFolder}},{exportParent='Workspace',collectedRoots={reportItem}}}
    parentWorkspaceExtras(ctx,extras,useFallback and {} or target,useFallback and target or nil)
    assert(entries[nilFolder].parent==target and entries[reportItem].parent==target)
    assert(entries[captured].parent==nilFolder)
    assert(#entries[target].children==2 and #ctx.mainRoots==1 and ctx.mainRoots[1]==target)
    assert(#extras[1].collectedRoots==0 and #extras[2].collectedRoots==0)
    ClassList.Workspace={Service=true};ClassList.Folder={}
    totalsize=0
    OPTIONS.Binary=true
    local bytes=table.concat(emitBinary(ctx))
    assert(SaveTools.validateOutput({bytes},true).instances==4)
    totalsize=0
    OPTIONS.Binary=false
    local xml=table.concat(emitXML(ctx))
    assert(SaveTools.validateOutput({xml},false).instances==4)
    return bytes,xml
end
local normalBinary,normalXML=hierarchyCase(false)
local fallbackBinary,fallbackXML=hierarchyCase(true)
assert(normalBinary==fallbackBinary and normalXML==fallbackXML)
local function extraHex(value)return (value:gsub('.',function(char)return string.format('%02x',char:byte())end))end
print('PARENTS_BINARY_HEX '..extraHex(normalBinary))
print('PARENTS_XML_HEX '..extraHex(normalXML))
'''
program = helpers + '\n' + setup + '\n' + references + binary_codecs + '\nBinary_Encoders.BinaryString=Binary_Encoders.string\n' + emitters + '\n' + tests
# An explicit intermediate file in the workspace, outside the repository.
target = root.parent / 'serializer_integration.luau'
target.write_text(program, encoding='utf-8')
result = subprocess.run([sys.argv[1], str(target)], check=True, capture_output=True, text=True)
lines = result.stdout.splitlines()
output = {line.split(' ', 1)[0]: line.split(' ', 1)[1] for line in lines if line.startswith(('BINARY_HEX ', 'XML_HEX ', 'BINARY_HASH ', 'PARENTS_BINARY_HEX ', 'PARENTS_XML_HEX '))}
binary = bytes.fromhex(output['BINARY_HEX'])
assert struct.unpack_from('<II', binary, 16) == (3, 3)
assert f'{zlib.adler32(binary):08x}' == output['BINARY_HASH']
position, classes = 32, 0
while position < len(binary):
    name, compressed, length, reserved = struct.unpack_from('<4sIII', binary, position)
    assert compressed == 0 and reserved == 0
    classes += name == b'INST'
    position += 16 + length
assert classes == 3 and position == len(binary)
tree = ET.fromstring(bytes.fromhex(output['XML_HEX']))
assert tree.tag == 'roblox' and len(tree.findall('.//Item')) == 3
asset_map = tree.find('.//AssetContentMap')
assert asset_map is not None
entries = json.loads(asset_map.text)
assert entries[0]['key'] == 'L3;0,0,0;N4' and base64.b64decode(entries[0]['data']) == b'VXFG\x00\xff'
print('Passed real Luau emitter/recovery integration and independent Python XML/binary/checksum verification')

parent_tree=ET.fromstring(bytes.fromhex(output['PARENTS_XML_HEX']))
roots=parent_tree.findall('./Item')
assert len(roots)==1 and roots[0].attrib['class']=='Workspace'
children={item.find('./Properties/string[@name="Name"]').text:item for item in roots[0].findall('./Item')}
assert set(children)=={'Nil Instances','SaveReport'}
assert children['Nil Instances'].find('./Item/Properties/string[@name="Name"]').text=='Captured'
parent_binary=bytes.fromhex(output['PARENTS_BINARY_HEX'])
position=32
while position<len(parent_binary):
    name,compressed,length,reserved=struct.unpack_from('<4sIII',parent_binary,position)
    if name==b'PRNT':
        payload=parent_binary[position+16:position+16+length]
        count=struct.unpack_from('<I',payload,1)[0]
        def plane(offset):
            values=[];previous=0
            for index in range(count):
                word=int.from_bytes(bytes(payload[offset+lane*count+index] for lane in range(4)),'big')
                previous+=(word>>1)^-(word&1)
                values.append(previous)
            return values
        assert count==4 and plane(5)==[0,1,2,3] and plane(5+4*count)==[-1,0,1,0]
        break
    position+=16+length
else:
    raise AssertionError('Missing PRNT chunk')
print('Passed Workspace parenting in actual binary/XML emitters and independent parent-tree checks')
