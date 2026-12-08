from pathlib import Path
from lupa.lua51 import LuaRuntime
l=LuaRuntime();l.execute('''
config={};messages={};writes={}
Spring={GetConfigInt=function(k,d)return config[k] or d end,GetConfigFloat=function(k,d)return config[k] or d end,
SetConfigInt=function(k,v)config[k]=v end,SetConfigFloat=function(k,v)config[k]=v end}
WG={Chobby={Configuration={SetConfigValue=function(self,k,v)config[k]=v end}}}
io={open=function(path,mode)if mode=='r' then return nil end;return {write=function(self,s)writes[#writes+1]=s end,close=function()end}end}
function say(s)messages[#messages+1]=s end
''');l.globals().factory=l.execute((Path(__file__).resolve().parents[1]/'src/bar_nvda_settings_ui.lua').read_text())
l.execute('''
settings=factory(say)
function press(k)settings:handle(k,{},false)end
press('f1');press('a');assert(messages[#messages]:find('Master volume',1,true))
press('left');assert(config.snd_volmaster==76)
press('down');press('left');assert(config.snd_volgeneral==96 and config.snd_volmaster==76)
press('down');press('left');assert(config.snd_volbattle_options==96)
press('down');press('left');assert(config.snd_volui==96)
press('down');press('right');assert(config.bar_nvda_audio_console_chatvolume==.05 and config.bar_nvda_pending_console_chatvolume==.05)
press('down');press('left');assert(math.abs(config.bar_nvda_pending_mapmarkvolume-.55)<.000001)
press('down');press('right');assert(config.snd_volmusic==55 and config.menuMusicVolume==.55)
press('down');press('left');assert(math.abs(config.snd_airAbsorption-.33)<.000001)
press('down');press('right');assert(math.abs(config.snd_zoomVolume-1.15)<.000001)
assert(settings:get('launchFullVolume')==0)
for _,s in ipairs(messages)do assert(not s:find('become available',1,true))end
-- A new settings instance still reads the values configured outside a match.
settings=factory(say);press('f1');press('a');assert(messages[#messages]:find('95 percent',1,true))
for i=1,4 do press('down')end;assert(messages[#messages]:find('5 percent',1,true))
-- Defer until native option callbacks accept the values; apply only once.
applied={};accept=false
WG.options={applyAccessibleOption=function(k,v)if not accept then return false end;applied[k]=v;return true end}
settings:update();assert(config.bar_nvda_pending_console_chatvolume==.05)
accept=true;settings:update();assert(applied.console_chatvolume==.05 and math.abs(applied.mapmarkvolume-.55)<.000001)
assert(config.bar_nvda_pending_console_chatvolume==-1 and config.bar_nvda_pending_mapmarkvolume==-1)
applied={};settings:update();assert(next(applied)==nil)
''')
print('PASS all nine menu sliders, independent channels, float settings, lobby music, persisted values, pending chat/ping handoff, retry and one-time application')
for p in (Path(__file__).resolve().parents[1]/'src').glob('*.lua'):
 assert l.execute('return loadstring(...)',p.read_text()),p
print('PASS Lua 5.1 syntax for all updated files')


