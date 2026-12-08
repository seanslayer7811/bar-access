from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
l=lua_base();l.execute('''
los=true;radar=false;allied=false;team=2
Spring.GetMyAllyTeamID=function()return 1 end
Spring.GetTeamUnits=function()return {}end
Spring.GetAllUnits=function()return {7,8}end
Spring.GetUnitTeam=function()return team end
Spring.AreTeamsAllied=function(a,b)return allied or a==b end
Spring.GetUnitLosState=function()return {los=los,radar=radar}end
Spring.GetUnitDefID=function(id)assert(los or radar or allied,'hidden identity queried');return id==7 and 2 or 3 end
Spring.GetUnitPosition=function(id)assert(los or radar or allied,'hidden position queried');return id*50,0,200 end
UnitDefs[2]={humanName='Tank',speed=30};UnitDefs[3]={humanName='Bot Lab',isBuilding=true}
Spring.GetUnitLeavesGhost=function()return true end
Spring.GetAllFeatures=function()return {}end
function press(k,ctrl)widget:KeyPress(k,{ctrl=ctrl},false)end
function last()return messages[#messages]end
''');l.execute((Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text());l.execute('''
widget:Initialize();press('pagedown',true)
assert(last():find('Enemy Bot Lab. Buildings',1,true),last())
press('pagedown',true);assert(last():find('Enemy Tank. Units',1,true))
los=false;widget:UnitLeftLos(7);widget:UnitLeftLos(8)
press('home');assert(last():find('no longer available',1,true))
press('pagedown',false);assert(last():find('Units. No known objects',1,true))
press('pageup',true);assert(last():find('Buildings. No known objects',1,true))
radar=true;press('pagedown',true);assert(last():find('Units. No known objects',1,true))
press('pagedown',true);assert(last():find('Enemy ',1,true) and last():find('sensor position',1,true))
radar=false;press('home');assert(last():find('no longer available',1,true))
press('pagedown',false);assert(last():find('No known objects',1,true))
los=true;press('pageup',true);assert(last():find('Enemy Tank',1,true))
allied=true;press('home');assert(not last():find('Enemy',1,true))
assert(#orders==0)
''')
print('PASS enemy mobile/building LOS loss removes results, no hidden queries or ghosts, radar stays explicitly sensor-only, lost radar removed, enemy prefix and alliance change refreshed')

