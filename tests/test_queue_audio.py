from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
l=lua_base();l.execute('''
UnitDefs[3]={humanName='Solar',isBuilding=true}
units={[1]={def=1,x=100,z=100,p=1}}
Spring.GetUnitTeam=function(id)return units[id] and 1 end
Spring.GetUnitDefID=function(id)return units[id] and units[id].def end
Spring.GetUnitPosition=function(id)local u=units[id];return u and u.x,0,u and u.z end
Spring.GetUnitHealth=function(id)return 100,100,0,0,units[id] and units[id].p end
Spring.GetUnitsInCylinder=function()return {}end
Spring.TestBuildOrder=function()return 2 end
Spring.GiveOrder=function(c,p,o)orders[#orders+1]={c,p,o};return true end
function press(k,shift)widget:KeyPress(k,{shift=shift or false},false)end
function log()return table.concat(writes)end
function last()return messages[#messages]end
''');l.execute((Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text());l.execute('''
widget:Initialize();press('c');press('enter');press('enter',true)
assert(last():find('Queue build activated',1,true) and #orders==0)
press('enter');assert(#orders==1 and last():find('1 queued',1,true))
press('enter');assert(#orders==1,'duplicate site queued')
press('right');press('enter');assert(#orders==2 and last():find('2 queued',1,true))
assert(orders[1][3][1]=='shift' and orders[2][3][1]=='shift')
for i=1,2 do
 local pos=orders[i][2];local id=8+i
 units[id]={def=3,x=pos[1],z=pos[3],p=.1}
 widget:UnitCreated(id,3,1,1);widget:Update(.2)
 units[id].p=1;widget:UnitFinished(id,3,1);widget:Update(.2)
end
local _,started=log():gsub('Constructing Solar%.','');local _,finished=log():gsub('Solar constructed%.','')
assert(started==2 and finished==2,log())
assert(not log():find('Build order accepted',1,true) and not log():find('Construction is waiting',1,true))
press('right');press('enter');assert(last():find('1 queued',1,true),'completed buildings counted')
local n=#orders;press('escape');assert(#orders==n)
-- Factories queue repeated units; each production frame is tracked once.
UnitDefs[1].isFactory=true;UnitDefs[3]={humanName='Scout',speed=90}
press('c');press('enter');press('enter',true);press('enter');press('enter')
for i=1,2 do
 local id=20+i;units[id]={def=3,x=100,z=100,p=.1}
 widget:UnitCreated(id,3,1,1);widget:Update(.2)
 units[id].p=1;widget:UnitFinished(id,3,1);widget:Update(.2)
end
local _,a=log():gsub('Constructing Scout%.','');local _,b=log():gsub('Scout constructed%.','');assert(a==2 and b==2,log())
''')
print('PASS queue-mode toggle does not order; repeated placement, shift options, duplicate prevention, outstanding count, Escape preserves orders, two buildings and two factory units each start/finish once')

l=lua_base();l.execute('''
local oldOpen=io.open;io.open=function(path,mode)if mode=='r' then return nil end;return oldOpen(path,mode)end
options={{id='master',group='sound',type='slider',name='Master',value=80,min=0,max=100,step=2},
{id='chat',group='sound',type='slider',name='Chat',value=.5,min=0,max=1,step=.01},
{id='music',group='sound',type='slider',name='Music',value=50,min=0,max=99,step=1},
{id='graphics',group='graphics',type='slider',name='Graphics',value=1,min=0,max=2,step=1}}
applied={};WG={options={getAccessibleOptions=function()return options end,
applyAccessibleOption=function(id,value)applied[#applied+1]={id,value};for _,o in ipairs(options)do if o.id==id then o.value=value end end;return true end}}
Spring.GetConfigInt=function()return 80 end
''');factory=l.execute((Path(__file__).resolve().parents[1]/'src/bar_nvda_settings_ui.lua').read_text());l.globals().factory=factory
l.execute('''
settings=factory(function(s)messages[#messages+1]=s end)
function press(k)settings:handle(k,{},false)end
press('f1');press('a');assert(messages[#messages]:find('Master: 80',1,true))
press('right');assert(applied[1][1]=='master' and applied[1][2]==86 and settings:get('launchFullVolume')==0)
press('down');press('right');assert(applied[2][1]=='chat' and math.abs(applied[2][2]-.55)<.00001)
assert(not messages[#messages]:find('on',1,true),'fractional slider treated as toggle')
press('down');for i=1,100 do press('right')end;assert(options[3].value==99)
assert(options[4].value==1)
press('f1');options[1].value=31;press('f1');press('a');assert(messages[#messages]:find('Master: 31',1,true))
''')
print('PASS F1 native sound slider enumeration, real callbacks, fractional steps, max bounds, refresh from game, independent channels, disable launch reset')

l=lua_base();l.execute('''
WG={resource_spot_finder={geoSpotsList={{x=50,z=50}}}}
Spring.GetAllFeatures=function()return {7,8,9}end
Spring.GetFeatureDefID=function(id)return id-6 end
Spring.GetFeaturePosition=function(id)return id*20,0,20 end
FeatureDefs={{name='allpinesb_ad0',description='Pine',reclaimable=true},
{name='wreck',description='Wreck',reclaimable=true},{name='rock',description='Rock',reclaimable=true}}
function press()widget:KeyPress('pageup',{ctrl=true},false)end
''');l.execute((Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text());l.execute('''
widget:Initialize();press()
for i=1,3 do widget:KeyPress('pagedown',{},false)end
local text=table.concat(messages)
assert(text:find('Geothermal vent',1,true) and text:find('Wreck',1,true) and text:find('Rock',1,true))
assert(not text:find('Pine',1,true))
''')
print('PASS Other retains geothermal, wrecks and rocks while excluding native-style pine tree features')

