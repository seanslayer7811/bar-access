from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from test_build import world
l=world();l.execute('''
WG.resource_spot_finder.metalSpotsList={{x=600,z=512},{x=800,z=512},{x=950,z=512}}
WG.resource_spot_finder.GetBuildingPositions=function(spot)return {{x=spot.x+16,z=spot.z}}end
Spring.TestBuildOrder=function(_,x)return x==800 and 0 or 2 end
Spring.GiveOrder=function(c,p,o)orders[#orders+1]={c,p,o};return true end
choose();press('enter',true);press('pagedown');press('enter')
assert(#orders==1 and orders[1][2][1]==600 and last():find('1 queued',1,true))
newframe(9,.1);widget:UnitCreated(9,3,1,1);tick(.2)
press('pagedown');press('enter')
assert(#orders==2 and orders[2][2][1]==816,'second scanner spot reused stale cursor')
assert(orders[1][3][1]=='shift' and orders[2][3][1]=='shift')
press('enter');assert(#orders==2 and last():find('already has a queued build',1,true))
units[30]={def=3,x=950,z=512,p=1,team=1}
press('pagedown');press('enter');assert(#orders==2 and last():find('No order sent',1,true))
-- Failed second site must never fall back to the old successful position.
units[30]=nil;Spring.TestBuildOrder=function()return 0 end
press('enter');assert(#orders==2)
''')
print('PASS queued extractor scanner 1 -> 2 uses distinct deposits, legal offset positions, active first extractor, duplicate reservations and occupied/invalid third deposit rejection')

from lupa.lua51 import LuaRuntime
l=LuaRuntime();l.execute('''
config={};messages={}
Spring={GetConfigInt=function(k,d)return config[k] or d end,GetConfigFloat=function(k,d)return config[k] or d end,
SetConfigInt=function(k,v)config[k]=v end,SetConfigFloat=function(k,v)config[k]=v end}
WG={};io={open=function()return nil end}
function say(s)messages[#messages+1]=s end
''');l.globals().factory=l.execute((Path(__file__).resolve().parents[1]/'src/bar_nvda_settings_ui.lua').read_text());l.execute('''
a=factory(say);function press(k)a:handle(k,{},false)end
press('f1');press('a')
for slider=1,9 do
 for i=1,25 do press('right')end
 assert(messages[#messages]:find('100 percent',1,true),messages[#messages])
 press('down')
end
assert(config.snd_volmaster==80 and config.snd_volgeneral==100 and config.snd_volbattle_options==100)
assert(config.snd_volmusic==99 and config.bar_nvda_audio_console_chatvolume==1 and config.bar_nvda_audio_mapmarkvolume==1)
assert(config.snd_airAbsorption==.4 and config.snd_zoomVolume==3)
press('a');for i=1,25 do press('left')end;assert(messages[#messages]:find('0 percent',1,true) and config.snd_volmaster==0)
-- Native callbacks receive raw supported values while speech is normalized.
WG.options={getAccessibleOptions=function()return {{id='music',group='sound',type='slider',name='Music',value=50,min=0,max=99,step=1}}end,
applyAccessibleOption=function(id,v)assert(id=='music');nativeValue=v;return true end}
press('a');for i=1,25 do press('right')end;assert(nativeValue==99 and messages[#messages]:find('100 percent',1,true))
''')
print('PASS all nine audio controls reach spoken 0/100 percent, preserve native maximums and fractional ranges, normalize native callbacks and menu controls consistently')
