from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
src=Path(__file__).resolve().parents[1]/'src/game_access.lua'
code=src.read_text()
def world():
 l=lua_base()
 l.execute("""
 UnitDefs[3]={name='mex',humanName='Metal Extractor',extractsMetal=.001,isBuilding=true,metalCost=50}
 units={[1]={def=1,x=512,z=512,p=1,team=1}}
 queue={};valid=2;feature=nil;produced=nil
 Spring.GetUnitTeam=function(id)return units[id] and units[id].team end
 Spring.GetUnitDefID=function(id)
  if units[id] and units[id].team==2 then error('hidden enemy definition queried')end
  return units[id] and units[id].def
 end
 Spring.GetUnitPosition=function(id)local u=units[id];return u and u.x,0,u and u.z end
 Spring.GetUnitHealth=function(id)local u=units[id];return 100,100,0,0,u and u.p end
 Spring.GetUnitCommands=function()return queue end
 Spring.GetUnitIsBuilding=function()return produced end
 Spring.GetUnitLosState=function()return {los=false}end
 Spring.GetMyAllyTeamID=function()return 1 end
 Spring.GetUnitsInCylinder=function(x,z,r)
  local found={}
  for id,u in pairs(units)do if (u.x-x)^2+(u.z-z)^2<=r*r then found[#found+1]=id end end
  return found
 end
 Spring.TestBuildOrder=function()return valid,feature end
 WG={resource_spot_finder={metalSpotsList={{x=600,z=512}},
 IsMexPositionValid=function(spot,x,z)return math.abs(x-spot.x)<=16 and math.abs(z-spot.z)<=16 end}}
 function press(k,shift)return widget:KeyPress(k,{ctrl=false,alt=false,shift=shift or false},false)end
 function tick(seconds)for i=1,math.floor(seconds/.2+.01)do widget:Update(.2)end end
 function last()return messages[#messages] or ''end
 function log()return table.concat(writes)end
 function choose()press('z');if last():find('No available',1,true) then press('c') end;press('return')end
 function build()choose();press('j');press('return')end
 function newframe(id,p)units[id]={def=3,x=600,z=512,p=p or 0,team=1}end
 """)
 l.execute(code);l.execute('widget:Initialize()')
 return l
l=world();l.execute("""
 choose();press('right');press('right');assert(last():find('Invalid site',1,true),log());press('return');assert(#orders==0)
 press('j');assert(last():find('Full metal-deposit coverage verified',1,true))
 press('return');assert(#orders==1 and orders[1][2][1]==600)
 assert(not log():find('Waiting for game confirmation',1,true))
 queue={{id=-3,params={600,0,512}}};tick(.2)
 -- Reproduce queue disappearance before the game event, then discover a placed frame.
 queue={};tick(1);assert(not log():find('has left the builder queue',1,true))
 newframe(9,0);tick(.2)
 tick(4);assert(not log():find('has left the builder queue',1,true))
 units[9].p=.15;tick(.2);assert(log():find('Constructing Metal Extractor.',1,true))
 assert(not log():find('no longer constructing',1,true))
 -- Completion by polling is retained even if UnitFinished is missed, then deduplicated.
 units[9].p=1;tick(.2);assert(log():find('Metal Extractor constructed',1,true))
 local before=#writes;widget:UnitFinished(9,3,1);assert(#writes==before)
 """)
print('PASS B -> extractor -> V -> Enter, invalid off-deposit rejection, exact placement feedback, delayed frame discovery, start and completion once')
l=world();l.execute("""
 build();newframe(9,.05);widget:UnitCreated(9,3,1,nil);tick(.2)
 assert(log():find('Constructing',1,true))
 tick(8);assert(not log():find('Construction is waiting',1,true))
 units[9].p=.06;tick(.2);assert(not log():find('Construction resumed',1,true))
 units[9].p=1;widget:UnitFinished(9,3,1);tick(.2)
 local _,n=log():gsub('Metal Extractor constructed','');assert(n==1)
 """)
print('PASS nil-builder creation events, stalled progress and resumed progress, completion event/poll deduplication')
l=world();l.execute("""
 build();queue={{id=-3,params={600,0,512}}};tick(.2);queue={};tick(2)
 assert(not log():find('has left the builder queue',1,true))
 tick(3.2);assert(not log():find('Construction not confirmed',1,true))
 assert(not log():find('Constructing',1,true))
 newframe(9,.1);tick(.2);assert(log():find('Constructing',1,true))
 """)
print('PASS missing command is uncertain, keeps watching and finds delayed construction')
l=world();l.execute("""
 WG.resource_spot_finder.IsMexPositionValid=function()error('unavailable')end;choose()
 press('j');press('return');assert(#orders==0)
 assert(not log():find('Valid site.',1,true))
 """)
print('PASS failed metal checker cannot fall back to an invented valid radius')
l=world();l.execute("""
 units[8]={def=3,x=600,z=512,p=.2,team=1};choose();press('j');press('return');assert(#orders==0)
 units[8].team=2;press('j');press('return');assert(#orders==1)
 """)
print('PASS observed occupied deposit rejected; hidden enemy identity never queried')
l=world();l.execute("""
 WG.resource_spot_finder.IsMexPositionValid=function(_,x,z)return x==616 and z==512 end
 WG.resource_spot_finder.GetBuildingPositions=function()return {{x=616,z=512}}end
 build();assert(#orders==1 and orders[1][2][1]==616)
 """)
print('PASS resource search uses BAR legal snapped positions when deposit centre is invalid')
l=world();l.execute("""
 valid=1;choose();press('j');assert(last():find('obstructed by a mobile unit',1,true))
 valid=2;feature=7;press('f');assert(last():find('requires reclaiming',1,true))
 valid=0;press('return');assert(#orders==0 and last():find('Invalid site',1,true))
 """)
print('PASS mobile obstruction, reclaim-first site, and invalid terrain have distinct announcements')
l=world();l.execute("""
 WG.resource_spot_finder={isMetalMap=true};choose();press('return')
 assert(#orders==1 and last():find('Metal-map extraction is supported',1,true))
 """)
print('PASS continuous metal maps use native metal-map mode')
l=world();l.execute("""
 Spring.GiveOrder=function()return false end;build();assert(last():find('did not accept',1,true))
 tick(12);assert(not log():find('No build order or building',1,true))
 """)
print('PASS rejected order is not retained as a pending construction')
l=world();l.execute("""
 build();queue={{id=-3,params={600,0,512}}};tick(130)
 newframe(9,.1);queue={};tick(.2)
 assert(log():find('Constructing',1,true))
 """)
print('PASS long travelling/queued orders remain tracked beyond two minutes')





l=world();l.execute("""
 UnitDefs[3]={humanName='Solar Collector',isBuilding=true}
 choose();assert(last():find('Valid site',1,true));press('return');assert(#orders==1)
 units[9]={def=3,x=orders[1][2][1],z=orders[1][2][3],p=.1,team=1}
 widget:UnitCreated(9,3,1,1);tick(.2);assert(log():find('Constructing Solar Collector',1,true))
 widget:UnitFinished(9,3,1);assert(log():find('Solar Collector constructed',1,true))
 """)
print('PASS ordinary building validity, start, and completion remain available')
l=world();l.execute("""
 UnitDefs[3]={humanName='Geothermal Plant',isBuilding=true,needGeo=true}
 WG.resource_spot_finder.geoSpotsList={{x=700,z=700}}
 build();assert(#orders==1 and orders[1][2][1]==700)
 assert(last():find('Geothermal placement accepted',1,true))
 """)
print('PASS geothermal site selection retains engine footprint checks')
l=world();l.execute("""
 widget:KeyPress('pagedown',{ctrl=false,alt=false},false)
 press('return');assert(#orders==1 and orders[1][2][1]==600)
 assert(#orders==1)
 """)
print('PASS scanner deposit Enter uses the same verified placement path')
l=world();l.execute("""
 WG.resource_spot_finder.metalSpotsList={{x=600,z=512},{x=1000,z=900}}
 WG.resource_spot_finder.IsMexPositionValid=function(spot,x,z)return spot.x==1000 end
 Spring.Pos2BuildPos=function()return 600,0,512 end
 choose();press('return');assert(#orders==0)
 """)
print('PASS closest-deposit validation cannot accept coverage of a different distant deposit')
# Validate native checker compatibility without redistributing game source.
native=src.parents[1]/'native/common_upgets_api_resource_spot_finder.lua'
if native.exists():
 text=native.read_text(encoding='utf-8')
 start=text.index('local function IsBuildingPositionValid')
 end=text.index('\n------------------------------------------------------------',start)
 l=world()
 l.globals().checker=l.execute('local extractorRadius=64;local metalMapSquareSize=16;local sqrt=math.sqrt\n'+text[start:end]+'\nreturn IsBuildingPositionValid')
 l.execute("""
 WG.resource_spot_finder.IsMexPositionValid=checker
 WG.resource_spot_finder.metalSpotsList={{x=600,z=512,minZ=512,maxZ=512,left={[512]=584},right={[512]=616}}}
 build();assert(#orders==1 and orders[1][2][1]==600)
 """)
 print('PASS placement with the installed gameâ€™s actual metal-coverage function')
l=world();l.execute("""
 build();queue={{id=-3,params={600,0,512}}};tick(.2)
 queue={};for i=1,100 do queue[i]={id=10,params={1,0,1}} end
 tick(8);assert(not log():find('Construction not confirmed',1,true))
 queue=nil;tick(8);assert(not log():find('Construction not confirmed',1,true))
 queue={};Spring.GetUnitMoveTypeData=function()return {progressState='failed'}end
 tick(6);assert(not log():find('could not reach its movement goal',1,true))
 assert(not log():find('Builder is ',1,true))
 local n=#orders;choose();press('j');press('return');assert(#orders==n+1,'uncertain request blocked retry')
 """)
print('PASS partial/unavailable queues cannot prove disappearance; queue loss remains quiet; uncertain order allows retry')

