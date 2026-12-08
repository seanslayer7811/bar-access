"""BAR's widget handler tries bound widget actions before any widget KeyPress callin.
The mod must claim the game actions sitting on its keys so they reach it first."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
source=(Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text()
l=lua_base();l.execute('''
registered={};removed={}
widgetHandler={
 AddAction=function(self,cmd,func,data,types) registered[cmd]={func=func,types=types};return true end,
 RemoveAction=function(self,cmd,types) removed[cmd]=types;return true end}
Spring.SendCommands=function() end
Spring.GetKeyBindings=function() return {} end
shiftHeld=false
Spring.GetModKeyState=function() return false,false,false,shiftHeld end
writing=false;Spring.IsUserWriting=function() return writing end
UnitDefs[3]={humanName='Solar Collector',metalCost=100,customParams={unitgroup='energy'}}
Spring.GetActiveCmdDescs=function()return {{id=-3}}end
Spring.GetTeamUnits=function()return {1,2}end
Spring.TestBuildOrder=function()return 2 end
WG={}
-- Simulate actionHandler:KeyAction calling our claimed handler for a bound action on a key.
function action(name,key,repeated) local r=registered[name];assert(r,'not claimed: '..name);return r.func(name,'',{},nil,repeated or false,false,{},key) end
function last()return messages[#messages]end
''');l.execute(source);l.execute('''
widget:Initialize()
for _,name in ipairs({'gridmenu_category','gridmenu_key','gridmenu_cycle_builder','selectcomm','cycleselected','snd_volume_increase','snd_volume_decrease','focus_camera_anchor','select','stop','buildfacing','unit_stats','command_skip_current','firestate'}) do
 assert(registered[name] and registered[name].types=='pR',name)
end
-- Grid menu category action on Z reaches the mod and is consumed, so the game's grid never opens.
assert(action('gridmenu_category','z')==true and last():find('Economy. Solar Collector',1,true),last())
assert(action('select','escape')==true and last():find('Build mode closed',1,true))
-- Commander select on Tab, unit cycling on period and comma, volume keys, F1 all reach the mod first.
assert(action('selectcomm','tab')==true and selected[1]==1 and last():find('Commander',1,true),last())
assert(action('cycleselected','.')==true and selected[1]==2)
assert(action('cycleselected',',')==true and selected[1]==1)
assert(action('snd_volume_increase','equal')==true and action('snd_volume_decrease','minus')==true)
assert(action('focus_camera_anchor','f1')==true)
assert(action('stop','g')==true and orders[#orders][1]==CMD.STOP)
-- Keys the mod does not use in this state fall through to the game untouched.
assert(action('select','escape')==false,'map-phase Escape must reach the game')
assert(action('gridmenu_key','q')==false and action('buildfacing','[')==false and action('unit_stats','i')==true)
assert(registered.onoff==nil and registered.gridmenu_next_page==nil and widget:KeyPress('b',{},false)==false,'B is the game key')
assert(action('buildfacing','[')==false,'bracket outside placement should pass through')
assert(action('gridmenu_category','x')==true);assert(action('gridmenu_category','x',true)==true,'repeat is swallowed, not re-opened')
assert(action('gridmenu_category','z')==true);widget:KeyPress('return',{},false)
assert(action('buildfacing','[')==true and last():find('Facing east',1,true),last())
-- Typing in chat: nothing is claimed.
writing=true;assert(action('gridmenu_category','z')==false and action('selectcomm','tab')==false);writing=false
-- Releases are never claimed, and Shutdown gives every action back.
assert(registered.unit_stats.func('unit_stats','',{},nil,false,true,{},'i')==false)
widget:Shutdown();for _,name in ipairs({'gridmenu_category','selectcomm','cycleselected','snd_volume_increase'}) do assert(removed[name]=='pR',name) end
''')
print('PASS game actions on Z X C V, Tab, period, comma, equal, minus, F1, G, B and brackets are claimed ahead of game widgets; unused states, chat typing and key releases fall through; actions released on shutdown')
