from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
l=lua_base();l.execute('''
UnitDefs[2].customParams.iscommander=true
UnitDefs[3].customParams={iscommander=true}
positions={[1]=100,[2]=200,[3]=300};ids={1,2,3}
Spring.GetTeamUnits=function()return ids end
Spring.GetUnitPosition=function(id)return positions[id],0,100 end
Spring.GetTeamStartPosition=function()return 0,0,100 end
Spring.GetMyAllyTeamID=function()return 1 end
Spring.GetUnitLosState=function()return {los=true}end
function press(k,ctrl,shift)return widget:KeyPress(k,{ctrl=ctrl or false,shift=shift or false,alt=false},false)end
function last()return messages[#messages]end
''');l.execute((Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text());l.execute('''
widget:Initialize();press("pagedown",true);press("pagedown",true);press("pageup");
assert(press('pagedown'));assert(last():find('Commander.',1,true) and last():find('100 map units',1,true),last())
assert(press('page_down'));assert(last():find('Tank.',1,true) and last():find('Idle',1,true),last())
-- The currently selected Tank moves ahead of the first result.
positions[2]=50
press('next');assert(last():find('Commander.',1,true),last())
press('pageup');assert(last():find('Tank.',1,true),last())
press('page_up');assert(last():find('Solar.',1,true),last())
press('prior');assert(last():find('Commander.',1,true),last())
press('pagedown',false,true);assert(last():find('Solar.',1,true),last())
-- A disappearing current object advances into its former position.
ids={1,2};press('pagedown');assert(last():find('Tank.',1,true),last())
ids={1};press('pagedown');assert(last():find('Commander.',1,true),last())
local n=#messages;press('pagedown');assert(#messages==n+1 and last():find('Commander.',1,true))
press('pagedown',true);assert(last():find('Other',1,true),last())
Spring.IsUserWriting=function()return true end
assert(not press('pagedown'))
assert(#orders==0)
''')
print('PASS plain Page Up/Down aliases, bidirectional wrap, spoken name/details, movement reorder, removal, single result repeat, legacy Shift and Ctrl categories, chat pass-through')
