from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
l=lua_base();l.execute('''
WG={resource_spot_finder={metalSpotsList={{x=512,z=512}}}}
UnitDefs[4]={humanName='Metal Extractor',extractsMetal=.001}
occupied=true;visible=true;mine=true;progress=1
Spring.GetTeamUnits=function()return {1}end
Spring.GetUnitTeam=function(id)return id==4 and (mine and 1 or 2) or 1 end
Spring.GetMyAllyTeamID=function()return 1 end
Spring.GetUnitLosState=function()return {los=visible}end
Spring.IsPosInLos=function()return visible end
Spring.GetUnitsInCylinder=function()return occupied and {4} or {}end
Spring.GetUnitHealth=function()return 100,100,0,0,progress end
function page(ctrl)widget:KeyPress('pagedown',{ctrl=ctrl,shift=not ctrl,alt=false},false)end
function plain(k)widget:KeyPress(k,{ctrl=false,alt=false},false)end
function last()return messages[#messages]end
''');l.execute((Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text());l.execute('''
widget:Initialize()
page(false);assert(last():find('Metal deposit. Metal, 1 of 1',1,true),last())
local n=#messages;page(false);assert(#messages==n+1 and last():find('Metal deposit. Metal, 1 of 1',1,true))

assert(last():find('Metal deposit. Metal, 1 of 1. Known map deposit. Occupied by your Metal Extractor',1,true),last())
plain('home');assert(last():find('Occupied by your Metal Extractor',1,true),last())
plain('p');assert(last():find('Occupied by your Metal Extractor',1,true),last())
progress=.5;page(false);assert(last():find('under construction',1,true))
occupied=false;page(false);assert(last():find('No extractor currently visible',1,true))
occupied=true;mine=false;visible=false;page(false)
assert(last():find('occupancy unknown',1,true) and not last():find('Metal Extractor',1,true),last())
''')
print('PASS single-item name on every cycle; deposit occupancy on cycle/Home/P; construction, empty and fog-hidden states')
