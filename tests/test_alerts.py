from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from harness import lua_base
source=(Path(__file__).resolve().parents[1]/'src/game_access.lua').read_text()
def run(setup):
 l=lua_base();l.execute(setup);l.execute(source);l.execute('widget:Initialize()')
 return l
common='''
 frame=1000;Spring.GetGameFrame=function()return frame end
 Spring.GetMyAllyTeamID=function()return 1 end
 Spring.GetTeamStartPosition=function()return 100,0,100 end
 Spring.GetUnitTeam=function(id)return id>=5 and 2 or 1 end
 Spring.AreTeamsAllied=function(a,b)return a==b end
 Spring.GetUnitDefID=function(id)return id>=5 and 2 or 1 end
 Spring.GetUnitPosition=function(id)return id*100,0,100 end
 Spring.GetMyPlayerID=function()return 3 end
 Spring.GetPlayerInfo=function(id)return 'Me' end
 function press(k)return widget:KeyPress(k,{ctrl=false,alt=false},false)end
 function log()return table.concat(writes,'')end
 function events()local n=0;for _,w in ipairs(writes)do if w:find('BAR_NVDA_EVENT',1,true)then n=n+1 end end;return n end
 function last()return messages[#messages]end
'''
l=run(common);l.execute('''
 widget:GameOver({1});assert(last()=='[BAR_NVDA] Game over. Your team won.',last())
 widget:GameOver({2});assert(last()=='[BAR_NVDA] Game over. Your team lost.',last())
 widget:GameOver(nil);assert(last()=='[BAR_NVDA] Game over',last())
 spectator=true;widget:GameOver({1});assert(last()=='[BAR_NVDA] Game over');spectator=false
 frame=30*125;press('t');assert(last()=='[BAR_NVDA] Game time 2 minutes 5 seconds',last())
 Spring.GetGameSeconds=function()return 3599.9 end;press('t');assert(last()=='[BAR_NVDA] Game time 59 minutes 59 seconds',last())
''')
print('PASS game over reports win, loss, unknown and spectator; T speaks game time from frames or seconds')
l=run(common);l.execute('''
 widget:AddConsoleLine('<Bob> hello there',1);assert(log():find('[BAR_NVDA_EVENT] Bob: hello there\\n',1,true),log())
 widget:AddConsoleLine('[Ann] Allies: push now',1);assert(log():find('[BAR_NVDA_EVENT] Ally Ann: push now\\n',1,true),log())
 widget:AddConsoleLine('(Spec) Spectators: gg',1);assert(log():find('[BAR_NVDA_EVENT] Spectator Spec: gg\\n',1,true),log())
 widget:AddConsoleLine('Bob added point: rally here',1);assert(log():find('[BAR_NVDA_EVENT] Map marker from Bob: rally here\\n',1,true),log())
 widget:AddConsoleLine('Bob added point: ',1);assert(log():find('Map marker from Bob: unlabelled',1,true),log())
 local n=events()
 widget:AddConsoleLine('<Me> my own words',1);widget:AddConsoleLine('[BAR_NVDA] Flat land.',1)
 widget:AddConsoleLine('[BAR_NVDA_SCAN] Metal deposit',1);widget:AddConsoleLine('Game started: some system text',1);widget:AddConsoleLine(nil,1)
 assert(events()==n,'own, mod echo or system lines were spoken')
 press('i');assert(last():find('Map marker from Bob: unlabelled',1,true),last())
 assert(#orders==0)
''')
print('PASS public, ally, spectator chat and map markers spoken with sender; own messages, mod echoes and system lines ignored; Z repeats the last alert')
l=run(common);l.execute('''
 widget:UnitEnteredLos(6,2);widget:UnitEnteredLos(5,2);widget:UnitEnteredLos(1,1)
 assert(events()==0,'sighting spoken before the update tick')
 widget:Update(.1)
 assert(log():find('[BAR_NVDA_EVENT] Enemy Tank spotted, 400 map units from main base, and 1 more enemy units\\n',1,true),log())
 local n=events();widget:UnitEnteredLos(7,2);widget:Update(.1);assert(events()==n,'second sighting inside the cooldown')
 frame=frame+240;widget:Update(.1);assert(events()==n+1 and log():find('Enemy Tank spotted, 600 map units',1,true),log())
 frame=frame+240;widget:UnitEnteredLos(5,2);widget:Update(.1);assert(events()==n+1,'flickering unit repeated')
 frame=frame+900;widget:UnitEnteredLos(5,2);widget:Update(.1);assert(events()==n+2)
 spectator=true;frame=frame+900;widget:UnitEnteredLos(8,2);widget:Update(.1);assert(events()==n+2,'spectator sighting spoken');spectator=false
 assert(#orders==0)
''')
print('PASS enemy sightings batched nearest-first with distance from main base, eight-second cooldown, flicker suppression, allies and spectators excluded')
l=run(common);l.execute('''
 metal={1,1000,0,5,10};energy={500,1000,0,10,5}
 Spring.GetTeamResources=function(team,r)local v=r=='metal' and metal or energy;return v[1],v[2],v[3],v[4],v[5] end
 widget:Update(2.1);assert(log():find('[BAR_NVDA_EVENT] Metal stalling. Income 5, spending 10\\n',1,true),log())
 assert(not log():find('Energy',1,true))
 local n=events();widget:Update(2.1);widget:Update(2.1);assert(events()==n,'stall repeated inside cooldown')
 frame=frame+900;widget:Update(2.1);assert(events()==n+1)
 energy={1000,1000,0,10,5};widget:Update(2.1);assert(log():find('[BAR_NVDA_EVENT] Energy storage full; income is being wasted\\n',1,true),log())
 metal={500,1000,0,5,10};n=events();frame=frame+3000;widget:Update(2.1);assert(events()==n+1,'healthy metal spoke or full energy repeated early')
 assert(log():find('Energy storage full',1,true))
 assert(#orders==0)
''')
print('PASS metal stall with income and spending, thirty-second cooldown, full storage with long cooldown, healthy resources silent')
l=run(common);l.execute('''
 UnitDefs[1].isBuilder=true;UnitDefs[1].speed=1.2
 UnitDefs[3]={humanName='Bot Lab',isFactory=true,isBuilder=true}
 UnitDefs[4]={humanName='Nano Turret',isBuilder=true,speed=0}
 frame=100;widget:UnitIdle(1,1,1);assert(events()==0,'spawn-time idle spoken')
 frame=1000;widget:UnitIdle(1,1,1);assert(log():find('[BAR_NVDA_EVENT] Commander is idle\\n',1,true),log())
 local n=events();widget:UnitIdle(1,1,1);assert(events()==n,'repeated idle inside cooldown')
 frame=frame+600;widget:UnitIdle(1,1,1);assert(events()==n+1)
 widget:UnitIdle(2,3,1);widget:UnitIdle(3,4,1);widget:UnitIdle(4,2,1);widget:UnitIdle(5,1,2)
 assert(events()==n+1,'factory, static builder, non-builder or enemy idle spoken')
 assert(#orders==0)
''')
print('PASS idle alerts for mobile own builders only, per-unit and global cooldowns, silent at spawn')
l=run(common+'''
 VFS={Include=function(path)
  if path:find('settings_ui',1,true)then return function()return {get=function(self,k,d)if k:find('Alerts')then return 0 end;return d end,handle=function()return false end,isOpen=function()return false end}end end
 end}
''');l.execute('''
 metal={1,1000,0,5,10};energy={1000,1000,0,10,5}
 Spring.GetTeamResources=function(team,r)local v=r=='metal' and metal or energy;return v[1],v[2],v[3],v[4],v[5] end
 UnitDefs[1].isBuilder=true;UnitDefs[1].speed=1.2
 widget:AddConsoleLine('<Bob> hello',1);widget:UnitEnteredLos(5,2);widget:UnitIdle(1,1,1);widget:Update(2.1)
 assert(events()==0,log())
''')
print('PASS every new alert type honours its settings switch')
settings=(Path(__file__).resolve().parents[1]/'src/bar_nvda_settings_ui.lua').read_text()
for key in ('enemyAlerts','economyAlerts','idleAlerts','chatAlerts'):
 assert key in settings,key
print('PASS settings file exposes the four alert switches')
