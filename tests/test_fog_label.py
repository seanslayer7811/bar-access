from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
s=(Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text()
l=lua_base();l.execute(s[s.index('local function fogLabel'):s.index('local function metalAtCursor')]+s[s.index('local function scannerFogLabel'):s.index('local function scannerSpeak')]+'''
Spring.GetMyAllyTeamID=function()return 9 end
visible=false
Spring.IsPosInLos=function(x,y,z,ally)assert(ally==9);return visible end
for _,p in ipairs({{x=10,z=20,resource='Metal'},{x=10,z=20,resource='Geothermal'},{x=10,z=20,feature=7},{x=10,z=20,id=1}})do
 assert(scannerFogLabel(p)=='In fog of war. ')
 visible=true;assert(scannerFogLabel(p)=='');visible=false
end
Spring.GetUnitLosState=function()return {radar=true}end
visible=true;assert(scannerFogLabel({radar=2})=='In fog of war. ')
Spring.IsPosInLos=function()return nil end
assert(fogLabel(10,20)=='')
Spring.IsPosInLos=nil;assert(fogLabel(10,20)=='')
''')
# Exercise full category navigation tests with additional fog assertions.
t=Path(__file__).with_name('test_fog.py').read_text()
t=t.replace("assert(last():find('Known map deposit',1,true)","assert(last():find('In fog of war',1,true));assert(last():find('Known map deposit',1,true)")
t=t.replace("assert(last():find('approximate sensor position',1,true))", "assert(last():find('approximate sensor position',1,true) and last():find('In fog of war',1,true))")
t=t.replace("featureVisible=false;widget:KeyPress", "assert(last():find('In fog of war',1,true));widget:KeyPress('home',{ctrl=false,alt=false},false);assert(last():find('In fog of war',1,true));featureVisible=false;widget:KeyPress")
exec(compile(t,str(Path(__file__).with_name('test_fog.py')),'exec'))
print('PASS fog labels for resources, allies, reclaim and radar; visible/unknown LOS omission; full scanner and Home announcements')
