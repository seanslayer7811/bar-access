from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
l=lua_base();l.execute('''
enabled=0;moves={}
WG={resource_spot_finder={metalSpotsList={{x=200,z=200},{x=400,z=400}}}}
Spring.SetCameraTarget=function(x,y,z)moves[#moves+1]={x,z}end
VFS={Include=function(path)
 if path:find('settings_ui',1,true)then return function()return {get=function(self,k,d)if k=='scannerAutoCenter'then return enabled end;return d end,handle=function()return false end,isOpen=function()return false end}end end
end}
function press(k,ctrl)widget:KeyPress(k,{ctrl=ctrl or false},false)end
''');l.execute((Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text());l.execute('''
widget:Initialize();press('pagedown');assert(#moves==0)
enabled=1;local n=#messages;press('pagedown')
assert(#moves==1 and #messages==n+1)
local firstX=moves[1][1];press('pageup');assert(#moves==2 and moves[2][1]~=firstX)
press('pagedown');assert(moves[3][1]==firstX)
local m=#moves;press('pagedown',true);assert(#moves==m,'empty Buildings moved camera')
enabled=0;press('pageup',true);press('pagedown');assert(#moves==m)
assert(#orders==0)
''')
assert l.execute('return loadstring(...)',(Path(__file__).resolve().parents[1]/'src/bar_nvda_settings_ui.lua').read_text())
print('PASS default off, enabled forward/back/wrap centres current result, single announcement, empty categories and disabled setting do not move, no orders; settings syntax')
