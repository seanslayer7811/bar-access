from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
source=(Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text()
def run(setup):
 l=lua_base();l.execute(setup);l.execute(source);l.execute('widget:Initialize()')
 return l
l=run("""
 WG={}
 queries=0;traceX=nil;traceY=nil;hit="ground";hitId={512,0,512}
 Spring.GetUnitsInCylinder=function()queries=queries+1;return {2}end
 Spring.WorldToScreenCoords=function()return 300,200,.5 end
 Spring.GetViewGeometry=function()return 1000,800 end
 Spring.TraceScreenRay=function(sx,sy,onlyCoords,minimap)
  assert(not onlyCoords and not minimap);traceX=sx;traceY=sy;return hit,hitId
 end
 Spring.GetUnitTeam=function(id)return id==1 and 1 or 2 end
 Spring.GetMyAllyTeamID=function()return 1 end
 visible=false;Spring.GetUnitLosState=function()return {los=visible}end
 Spring.GetFeatureDefID=function(id)return id==7 and 1 end
 FeatureDefs={{description="Reclaimable wreck"}}
 function press(k)return widget:KeyPress(k,{ctrl=false,alt=false},false)end
 function last()return messages[#messages]:gsub('^%[BAR_NVDA%] ','')end
 """)
l.execute("""
 press('p');assert(last()=='Flat land.' and queries==0 and traceX==300 and traceY==599)
 hit='unit';hitId=1;press('p');assert(last():find('Under cursor: Commander',1,true))
 hitId=2;press('p');assert(last()=='Flat land.')
 visible=true;press('p');assert(last():find('Tank',1,true))
 hit='feature';hitId=7;press('p');assert(last()=='Under cursor: Reclaimable wreck.')
 hit='ground';press('p');assert(not last():find('Nearby',1,true))
 Spring.WorldToScreenCoords=function()return -1,200,.5 end
 traceX=nil;press('p');assert(traceX==nil and last()=='Flat land.')
 """)
print('PASS exact cursor ray, correct screen-Y conversion, units/features, empty terrain, offscreen fallback, no nearby scan or hidden-enemy name')
l=run("""
 WG={};calls={};value=123.45
 Spring.GetMyTeamID=function()return 7 end
 Spring.GetTeamResources=function(team,resource)
  calls[#calls+1]={team,resource};assert(team==7)
  if resource=='metal' then return value,987.65,99,12.34,5.67 end
  return 456.78,1000.25,88,22.22,11.11
 end
 function press(k)return widget:KeyPress(k,{ctrl=false,alt=false},false)end
 """)
l.execute("""
 press('f2');assert(messages[#messages]=='[BAR_NVDA_SCAN] Metal 123.45 of 987.65. Energy 456.78 of 1000.25.')
 value=42.01;press('f2');assert(messages[#messages]:find('Metal 42.01',1,true) and #calls==4)
 press('r');assert(messages[#messages]:find('income 12.34, spending 5.67',1,true))
 assert(not messages[#messages]:find('spending 99',1,true))
 Spring.GetTeamResources=function()return nil end
 press('f2');assert(messages[#messages]:find('unavailable',1,true) and not messages[#messages]:find('42.01',1,true))
 """)
print('PASS F2 fresh exact-team amounts/storage at two decimals, correct income/expense fields, unavailable values cannot reuse stale amounts')
l=run("""
 WG={};UnitDefs[3]={humanName='Solar',energyMake=20,metalCost=100}
 UnitDefs[4]={humanName='Wind',windGenerator=10,metalCost=50}
 Spring.GetActiveCmdDescs=function()return {{id=-3},{id=-4}}end
 function press(k)return widget:KeyPress(k,{ctrl=false,alt=false},false)end
 function last()return messages[#messages]end
 """)
l.execute("""
 press('z');assert(last():find('Economy.',1,true) and last():find('Solar',1,true),last())
 press('down');assert(not last():find('Economy',1,true) and last():find('Wind',1,true))
 press('up');assert(not last():find('Economy',1,true) and last():find('Solar',1,true))
 press('left');assert(last():find('Solar',1,true) and not last():find('Economy',1,true),'left must stay in the list')
 press('right');assert(last():find('Solar',1,true),'right must stay in the list')
 press('x');assert(last():find('Combat. No available',1,true),last())
 press('z');assert(last():find('Economy.',1,true))
 press('enter');press('escape');press('z');assert(last():find('Economy.',1,true))
 assert(press('b')==false,'B must pass through to the game')
 """)
print('PASS categories spoken once per session, silent prefixes on item browsing and revisits, reset after Escape/placement')
l=run("""
 WG={resource_spot_finder={isMetalMap=true}}
 UnitDefs[1]={humanName='Armada Commander',isBuilder=true,buildOptions={3},customParams={iscommander=true}}
 UnitDefs[3]={humanName='Metal Extractor',extractsMetal=.001,isBuilding=true,metalCost=50,energyCost=500}
 Spring.GetUnitTeam=function()return 1 end
 Spring.GetUnitDefID=function(id)return id==9 and 3 or 1 end
 Spring.GetUnitPosition=function(id)return 512,0,512 end
 progress=0;produced=nil
 Spring.GetUnitHealth=function(id)return 100,100,0,0,id==9 and progress or 1 end
 Spring.GetUnitIsBuilding=function(id)return produced end
 Spring.GetUnitCommands=function()return {{id=-3,params={512,0,512}}}end
 Spring.GetUnitsInCylinder=function()return {}end
 Spring.GetTeamResources=function(_,r)if r=='metal'then return 10,100,20,5,5 end;return 20,1000,30,10,10 end
 Spring.TestBuildOrder=function()return 2 end
 function press(k)return widget:KeyPress(k,{ctrl=false,alt=false},false)end
 function log()return table.concat(writes)end
 """)
l.execute("""
 press('z');press('enter');press('enter')
 assert(not log():find('Build order sent',1,true))
 widget:Update(.2)
 produced=9;progress=.1;widget:UnitCreated(9,3,1,1);widget:Update(.2)
 assert(log():find('Constructing Metal Extractor.',1,true))
 for i=1,41 do widget:Update(.2)end
 assert(not log():find('Construction is waiting',1,true))
 progress=1;widget:UnitFinished(9,3,1)
 assert(log():find('Metal Extractor constructed.',1,true))
 """)
print('PASS quiet order/stall tracking, concise construction and completion retained')
