from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
l=lua_base();l.execute('''
Spring.GetGameFrame=function()return 0 end
root={children={}};WG={Chili={Screen0=root}}
root.FocusControl=function(self,c)self.focusedControl=c end
username={classname='editbox',hint='Enter username',text='test user'}
password={classname='editbox',passwordInput=true,hint='Enter password',text='SECRET_TEST_VALUE'}
status={classname='textbox',text=''}
login={classname='action_button',caption='Sign in',MouseClick=function()clicked=true end}
window={classname='main_window',children={username,password,login,status},parent=root}
root.children={window};for _,c in ipairs(window.children)do c.parent=window end
function press(k)return widget:KeyPress(k,{},false)end
''');l.execute((Path(__file__).resolve().parents[1]/'src/menu_access.lua').read_text());l.execute('''
widget:Update(.3)
press('tab');assert(messages[#messages]:find('Password field',1,true))
assert(press('return') and root.focusedControl==password)
assert(not press('a') and not press('left') and not press('backspace'))
press('tab');assert(root.focusedControl==nil and messages[#messages]:find('Sign in',1,true))
assert(not clicked);press('return');assert(clicked)
status.text='Incorrect username or password';widget:Update(.3)
local found=false;for _,s in ipairs(messages)do if s:find('Incorrect username or password',1,true)then found=true end;assert(not s:find('SECRET_TEST_VALUE',1,true))end
assert(found,'login error not announced')
for _,s in ipairs(writes)do assert(not s:find('SECRET_TEST_VALUE',1,true))end
root.focusedControl=username;widget:Update(.3);press('tab')
assert(messages[#messages]:find('Password field',1,true),'Tab ignored mouse-selected edit box')
''')
print('PASS sign-in password focus, native typing/cursor/editing, Tab out and manual submit, error announcements, mouse focus synchronization; password never spoken/logged')

l=lua_base();l.execute('''
Spring.GetGameFrame=function()return 0 end
local room={classname='battle_default_button',name='battleButton',caption='',tooltip='battle_tooltip_42',
children={{classname='label',name='lblTitle',caption='Casual team game'},
{classname='label',name='mapCaption',caption='Avalanche'},
{classname='label',name='playersCaption',caption='4 / 8'},
{classname='image',name='imgLocked'},{classname='image',name='imgIsRunning',visible=false}},
MouseClick=function()joined=true end}
root={children={room}};room.parent=root;WG={Chili={Screen0=root}}
''');l.execute((Path(__file__).resolve().parents[1]/'src/menu_access.lua').read_text());l.execute('''
widget:Update(.3)
local m=messages[#messages]
assert(m:find('Casual team game',1,true) and m:find('Avalanche',1,true) and m:find('4 / 8',1,true) and m:find('Password protected',1,true),m)
assert(not m:find('battle_tooltip_',1,true) and not m:find('Match in progress',1,true))
assert(not joined);widget:KeyPress('return',{},false);assert(joined)
''')
print('PASS native multiplayer room button labels, map/player/lock details, hidden running flag omitted, joining only on explicit activation')
