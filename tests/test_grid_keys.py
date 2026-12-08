from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
source=(Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text()
def run(setup):
 l=lua_base();l.execute(setup);l.execute(source);l.execute('widget:Initialize()')
 return l
# Build options tagged exactly as BAR tags them (customParams.unitgroup), plus one untagged mock.
setup='''
 UnitDefs[1]={humanName='Commander',isBuilder=true,speed=1,customParams={iscommander=true}}
 UnitDefs[2]={humanName='Tank',customParams={}}
 UnitDefs[3]={humanName='Solar Collector',metalCost=100,customParams={unitgroup='energy'}}
 UnitDefs[4]={humanName='Metal Extractor',extractsMetal=.001,metalCost=50,customParams={unitgroup='metal'}}
 UnitDefs[5]={humanName='Light Laser Tower',metalCost=120,customParams={unitgroup='weapon'}}
 UnitDefs[6]={humanName='Radar Tower',metalCost=60,customParams={unitgroup='util'}}
 UnitDefs[7]={humanName='Bot Lab',isFactory=true,metalCost=600,customParams={unitgroup='builder'}}
 UnitDefs[8]={humanName='Oddity',metalCost=10,customParams={unitgroup='somethingnew'}}
 UnitDefs[9]={humanName='Untagged Turret',canAttack=true,isBuilding=true,metalCost=90}
 Spring.GetActiveCmdDescs=function()return {{id=-3},{id=-4},{id=-5},{id=-6},{id=-7},{id=-8},{id=-9}}end
 Spring.GetTeamUnits=function()return {1,2}end
 Spring.GetUnitDefID=function(id)return id end
 Spring.TestBuildOrder=function()return 2 end
 WG={resource_spot_finder={isMetalMap=true}}
 function press(k,shift)return widget:KeyPress(k,{ctrl=false,alt=false,shift=shift or false},false)end
 function last()return messages[#messages]end
'''
l=run(setup);l.execute('''
 press('z');assert(last():find('Economy. Metal Extractor',1,true) and last():find('1 of 2',1,true),last())
 press('down');assert(last():find('Solar Collector',1,true) and last():find('2 of 2',1,true),last())
 press('down');assert(last():find('Metal Extractor',1,true),'no wrap')
 press('up');assert(last():find('Solar Collector',1,true))
 press('x');assert(last():find('Combat. Light Laser Tower',1,true) and last():find('1 of 2',1,true),last())
 press('down');assert(last():find('Untagged Turret',1,true),last())
 press('c');assert(last():find('Utility. Oddity',1,true) and last():find('1 of 2',1,true),last())
 press('down');assert(last():find('Radar Tower',1,true),last())
 press('v');assert(last():find('Production. Bot Lab',1,true) and last():find('1 of 1',1,true),last())
 press('right');assert(last():find('Bot Lab',1,true) and last():find('1 of 1',1,true),'right must stay in the Production list')
 press('left');assert(last():find('Bot Lab',1,true) and last():find('1 of 1',1,true) and not last():find('Production.',1,true),'left must stay in the list without re-announcing it')
 assert(press('b')==false,'B belongs to the game')
 press('escape');assert(last():find('Build mode closed',1,true))
 assert(#orders==0)
''')
print('PASS Z X C V open Economy, Combat, Utility and Production exactly as BAR groups them; untagged units fall back by role; up/down, left/right and B still work')
l=run(setup);l.execute('''
 press('z');press('enter');assert(last():find('Valid site',1,true),last())
 press('right');assert(last():find('Facing',1,true))
 -- Category keys during placement return to that category list.
 press('x');assert(last():find('Combat. Light Laser Tower',1,true),last())
 press('enter');press('v');assert(last():find('Production.',1,true))
 press('enter');press('enter');assert(#orders==1)
 press('right');assert(last():find('land',1,true) or last():find('water',1,true))
 assert(#orders==1)
''')
print('PASS category keys switch lists during placement; a build order still goes out')
l=run(setup);l.execute('''
 local before=nil
 Spring.SetCameraTarget=function(x,y,z)before=x end
 press('right');local x1=before;assert(x1==640,x1)
 press('z');press('enter');press('enter');assert(#orders==1)
 press('right');assert(before-x1==128,'map step not restored: moved '..tostring(before-x1))
 press('z');press('enter');press('escape');press('right');assert(before-x1==256,'step not restored after Escape')
''')
print('PASS cursor step returns to the map step after building or cancelling')
l=run(setup);l.execute('''
 press('z');press('enter');press('right');press('right');press('j')
 assert(last():find('Valid site',1,true),last())
 local f0=last();press('['); assert(last():find('Facing east',1,true),last())
 press(']');assert(last():find('Facing south',1,true),last())
 press('f');assert(last():find('Facing east',1,true),last())
''')
print('PASS J finds the nearest legal site; square brackets rotate like the game, F still rotates')
l=run(setup);l.execute('''
 press('tab');assert(last():find('Commander',1,true) and selected[1]==1,last())
 press('.');assert(selected[1]==2 and last():find('Tank',1,true),last())
 press('.');assert(selected[1]==1)
 press(',');assert(selected[1]==2)
 press('period');assert(selected[1]==1)
 press('g');assert(orders[#orders][1]==CMD.STOP and last():find('Stop order',1,true))
 local n=#orders;press('x');assert(#orders==n and last():find('Combat',1,true),'X still stops instead of opening Combat')
 press('escape');press('c');assert(last():find('Utility',1,true),'C still selected the commander')
 press('escape');press('i');assert(last():find('No recent accessibility alerts',1,true),last())
''')
print('PASS Tab selects the commander, period and comma cycle units, G stops, I repeats the last alert; old C and X meanings are gone')
