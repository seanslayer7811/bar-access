from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
l=lua_base();l.execute('''
camera={px=400,py=600,pz=400,dist=900,rx=1};ground={400,0,400}
Spring.GetCameraState=function()local t={};for k,v in pairs(camera)do t[k]=v end;return t end
Spring.GetViewGeometry=function()return 800,600 end
Spring.TraceScreenRay=function()return 'ground',ground end
Spring.SetCameraState=function(s,time)
 ground={ground[1]+s.px-camera.px,0,ground[3]+s.pz-camera.pz};camera={};for k,v in pairs(s)do camera[k]=v end;assert(time==0);return true
end
function press(k)widget:KeyPress(k,{},false)end
''');l.execute((Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text());l.execute('''
widget:Initialize();press('right');assert(ground[1]==528)
press('right');assert(ground[1]==656)
-- A control-group double tap or other camera jump moves away from keyboard cursor.
camera.px=100;camera.pz=200;ground={100,0,200}
press('down');assert(ground[1]==100 and ground[3]==328)
press('left');assert(ground[1]==0 and ground[3]==328)
assert(camera.dist==900 and camera.rx==1)
-- Missing ground intersection must not crash or invent a coordinate.
Spring.TraceScreenRay=function()return nil end
camera.px=70;press('right');assert(#orders==0)
''')
print('PASS first arrow uses camera centre, repeated pans stay continuous, external camera jump rebases, bounds and zoom preserved, missing ray safe')

l=lua_base();l.execute('''
Spring.GetGameFrame=function()return 0 end
Spring.IsGUIHidden=function()return false end
root={children={}};WG={Chili={Screen0=root}}
root.FocusControl=function(self,c)self.focusedControl=c end
activated='';question={classname='textbox',text='Upload this error report?'}
check={classname='checkbox',caption="Do not show this again",checked=false,Toggle=function(self)self.checked=not self.checked end}
yes={classname='button',caption='Yes',MouseClick=function()activated='yes' end}
no={classname='button',caption='No',MouseClick=function()activated='no' end}
dialog={classname='window',children={question,check,yes,no},parent=root}
for _,c in ipairs(dialog.children)do c.parent=dialog end
root.children={dialog}
function press(k)assert(widget:KeyPress(k,{},false))end
''');l.execute((Path(__file__).resolve().parents[1]/'src/menu_access.lua').read_text());l.execute('''
widget:Update(.3)
assert(messages[#messages]:find('Upload this error report?',1,true),messages[#messages])
assert(messages[#messages]:find('unchecked',1,true))
press('space');assert(check.checked and activated=='')
press('tab');assert(messages[#messages]:find('Yes',1,true));press('return');assert(activated=='yes')
press('down');assert(messages[#messages]:find('No',1,true));press('space');assert(activated=='no')
assert(#orders==0)
''')
print('PASS unregistered captionless Yes/No prompt reads question, focuses checkbox, Space toggles without submitting, Tab/arrows and Enter/Space activate buttons')


l=lua_base();l.execute('''
Spring.GetTeamUnits=function()return {1,2,3}end
UnitDefs[2].isBuilding=true;UnitDefs[3].isFactory=true
function press(k,ctrl)widget:KeyPress(k,{ctrl=ctrl},false)end
function last()return messages[#messages]end
''');l.execute((Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text());l.execute('''
widget:Initialize();press('pagedown',false);assert(last():find('Metal. No known objects',1,true))
press('pagedown',true);assert(last():find('Buildings, 1 of 2',1,true))
press('pagedown',false);assert(last():find('Buildings, 2 of 2',1,true))
press('pagedown',true);assert(last():find('Commander. Units, 1 of 1',1,true))
press('pagedown',true);assert(last():find('Other. No known objects',1,true))
press('pagedown',true);assert(last():find('Metal',1,true))
press('pageup',true);assert(last():find('Other',1,true))
assert(#orders==0)
''')
print('PASS exactly four categories, requested order, empty categories, wrap/reverse, buildings and factories separate from units')
