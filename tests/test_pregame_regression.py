from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
root=Path(__file__).resolve().parents[1]/'src'
l=lua_base();l.execute('''
 frame=0;state=0;sx=-1000;sz=-1000;requests=0;readyMessages=0;terrain=true
 Game.startPosType=2
 Spring.GetGameFrame=function() return frame end
 Spring.GetMyPlayerID=function() return 1 end
 Spring.GetMyAllyTeamID=function() return 1 end
 Spring.GetAllyTeamStartBox=function() return 256,256,768,768 end
 Spring.GetGameRulesParam=function(name) if name=='tooCloseToSpawn' then return 350 else return state end end
 Spring.GetTeamRulesParam=function() return 1 end
 Spring.TestMoveOrder=function() return terrain end
 Spring.IsPosInLos=function() return true end
 Spring.GetTeamList=function() return {1} end
 Spring.GetTeamStartPosition=function() return sx,0,sz end
 Spring.RequestStartPosition=function(x,y,z,ready) requests=requests+1;rx=x;rz=z;assert(not ready) end
 Spring.SendLuaRulesMsg=function(msg) if msg=='ready_to_start_game' then readyMessages=readyMessages+1 end end
 function plain(k) return widget:KeyPress(k,{ctrl=false,alt=false},false) end
''');l.execute((root/'game_access.lua').read_text());l.execute('widget:Initialize()')
l.execute("plain('tab');plain('return');assert(readyMessages==0);plain('tab');terrain=false;plain('right');plain('return');assert(requests==0);terrain=true;plain('home');plain('return');plain('return');assert(requests==1)")
assert 'Starting marker placed' not in list(l.globals().messages.values())[-1]
l.execute("sx=rx;sz=rz;state=4;widget:Update(0.25)")
assert 'Starting marker placed' in list(l.globals().messages.values())[-1]
l.execute('''
 local before=requests
 assert(widget:KeyPress('down',{ctrl=true,alt=false},false))
 for i=1,1000 do widget:Update(0.016) end
 assert(requests==before and readyMessages==0)
''')
assert 'Recommendation' in list(l.globals().messages.values())[-1]
l.execute("widget:KeyPress('up',{ctrl=true,alt=false},false)")
assert 'Recommendation' in list(l.globals().messages.values())[-1]
l.execute('''
 terrain=false
 widget:KeyPress('down',{ctrl=true,alt=false},false)
 for i=1,1000 do widget:Update(0.016) end
 assert(requests==1 and readyMessages==0)
 terrain=true
''')
assert 'sampled cells did not produce' in list(l.globals().messages.values())[-1]
l.execute("plain('tab');plain('return');plain('return');assert(readyMessages==1);assert(state==4);state=1;widget:Update(0.25)")
assert 'Ready confirmed' in list(l.globals().messages.values())[-1]
l.execute("frame=1;widget:Update(0.25);local before=#writes;for i=1,500 do widget:Update(0.1) end;assert(#writes==before)")
print('PASS starting grid: arrows and terrain feedback, invalid-location rejection, no premature marker confirmation, Tab-to-Ready, server-confirmed readiness, no idle game disk writes')
print('PASS recommendations: Ctrl+Up/Down cycle, bounded incremental scan, revalidation after terrain changes, no-valid-location feedback, no automatic marker/ready submission')

