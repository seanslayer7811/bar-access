from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
source=(Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text()
l=lua_base()
a=source.index('local function estimateMetal');b=source.index('local function speakGrid',a)
l.execute(source[a:b]+'''
function count(p,spots,r,h)
 local result
 local worker=coroutine.create(function() result=estimateMetal(p,spots,r,h) end)
 while coroutine.status(worker)~='dead' do assert(coroutine.resume(worker)) end
 return result
end
assert(count({x=0,z=0},{{x=100,z=0},{x=449,z=0},{x=451,z=0},{x=599,z=0}},450,40)==2)
Spring.GetGroundHeight=function(x,z) return x>180 and x<220 and 100 or 0 end
assert(count({x=0,z=0},{{x=100,z=0},{x=400,z=0}},450,40)==1)
assert(count({x=0,z=0},{},nil,nil)==nil)
''')
print('PASS actual definition range, outside-range exclusion, terrain occlusion, unknown vision')
l=lua_base();l.execute('''
frame=0;calls=0;unit=1;Game.startPosType=2
UnitDefs[1].losRadius=450;UnitDefs[1].losHeight=40
Spring.GetGameFrame=function()return frame end
Spring.GetMyPlayerID=function()return 1 end
Spring.GetMyAllyTeamID=function()return 1 end
Spring.GetAllyTeamStartBox=function()return 0,0,1024,1024 end
Spring.GetGameRulesParam=function()return 0 end
Spring.GetTeamRulesParam=function()return unit end
Spring.GetGroundHeight=function()calls=calls+1;return 0 end
Spring.GetGroundNormal=function()return 0,1,0 end
Spring.GetTeamStartPosition=function()return -1000,0,-1000 end
WG={resource_spot_finder={metalSpotsList={{x=512,z=512},{x=600,z=512},{x=650,z=512}}}}
function press(k,ctrl)widget:KeyPress(k,{ctrl=ctrl or false,alt=false},false)end
function last()return messages[#messages]end
''');l.execute(source);l.execute('''
widget:Initialize()
local before=calls
for i=1,100 do widget:Update(.016)end
assert(calls==before,'idle pregame search')
press('down',true)
for i=1,1000 do
 local before=calls;widget:Update(.016);assert(calls-before<400,'unbounded terrain work')
end
assert(last():find('Estimated 3 metal spots visible from spawn',1,true),last())
press('p');assert(last():find('Estimated 3',1,true))
press('up',true);assert(last():find('Recommendation',1,true))
unit=2;press('down',true)
for i=1,100 do widget:Update(.016)end
assert(last():find('unavailable until commander',1,true),last())
WG.resource_spot_finder.isMetalMap=true;press('down',true)
for i=1,100 do widget:Update(.016)end
assert(last():find('Continuous metal map',1,true),last())
unit=1;WG.resource_spot_finder.isMetalMap=false
press('down',true);frame=1;widget:Update(.016)
local before=calls
for i=1,100 do widget:Update(.016)end
assert(calls==before,'search continued after spawn')
assert(#orders==0,'recommendation sent gameplay orders')
''')
print('PASS lazy search, per-frame bounds, spoken count and repeat, commander-change invalidation, metal maps, spawn cancellation, no gameplay orders')
