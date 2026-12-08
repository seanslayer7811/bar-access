from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
l=lua_base();l.execute('''
Spring.GetMyAllyTeamID=function()return 1 end
Spring.GetTeamStartPosition=function()return 100,0,100 end
Spring.GetTeamUnits=function()return {1}end
Spring.GetUnitTeam=function(id)return id==1 and 1 or id==4 and 2 or 3 end
Spring.AreTeamsAllied=function(a,b)return a==b or a==2 end
Spring.GetAllUnits=function()return {1,4,5,6}end
los=false;radar=true;typed=false;featureVisible=true;allyX=150
Spring.GetUnitLosState=function(id)return {los=false,radar=id==5 and radar}end
Spring.GetUnitDefID=function(id)if id==5 then return typed and 2 or nil elseif id==6 then return nil else return 1 end end
Spring.GetUnitPosition=function(id)if id==4 then return allyX,0,100 end;return id*100,0,100 end
Spring.IsPosInLos=function()return false end
Spring.GetUnitsInCylinder=function()return {}end
Spring.GetAllFeatures=function()return {7,8}end
Spring.GetFeatureDefID=function(id)return id==7 and featureVisible and 1 or nil end
Spring.GetFeaturePosition=function()return 200,0,100 end
Spring.GetFeatureResources=function()return 20,40,30,60 end
FeatureDefs={{description='Wreck',reclaimable=true}}
WG={resource_spot_finder={metalSpotsList={{x=900,z=100},{x=200,z=100}},geoSpotsList={{x=800,z=100},{x=300,z=100}}}}
function page(ctrl)widget:KeyPress('pagedown',{ctrl=ctrl,shift=not ctrl,alt=false},false)end
function last()return messages[#messages]end
function category(name)
 for i=1,16 do page(true);if last():find('. '..name..',',1,true) then return end end
 error('category missing '..name..' '..last())
end
''');l.execute((Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text());l.execute('''
widget:Initialize();category('Metal')
assert(last():find('100 map units from main base',1,true),last())
assert(last():find('Known map deposit',1,true) and last():find('occupancy unknown',1,true))
page(false);assert(last():find('800 map units from main base',1,true))
widget:KeyPress('home',{ctrl=false,alt=false},false)
page(false);assert(last():find('100 map units from main base',1,true),'cursor changed ordering')
Spring.GetTeamStartPosition=function()return 900,0,900 end
category('Other');page(false);assert(last():find('200 map units from main base',1,true),'base moved')
category('Units');assert(last():find('Commander',1,true))
category('Other');page(false);page(false);assert(last():find('Unidentified radar contact',1,true),last())
assert(last():find('approximate sensor position',1,true))
typed=true;page(false);page(false);page(false);page(false);assert(last():find('Tank',1,true))
radar=false;widget:KeyPress('home',{ctrl=false,alt=false},false)
assert(last():find('no longer available',1,true))
category('Other');assert(last():find('Wreck',1,true) and last():find('20 metal, 30 energy',1,true),last())
featureVisible=false;widget:KeyPress('home',{ctrl=false,alt=false},false)
assert(last():find('no longer available',1,true))
assert(#orders==0)
''')
print('PASS fog-visible deposits/geothermal, stable main-base ordering despite cursor/second base, allied visibility, anonymous/identified radar, lost contact, engine-filtered reclaim and fresh amounts')
