-- Shared speech-first settings UI. File contents are strictly numeric data.
return function(say)
  local definitions={
    {'speechRate','Speech speed',50,0,100,5},
    {'speechVolume','Speech volume',100,0,100,5},
    {'interruptSpeech','Interrupt old speech',1,0,1,1},
    {'verbosity','Detailed scanner descriptions',1,0,1,1},
    {'liveUpdates','Live scanner activity announcements',1,0,1,1},
    {'liveInterval','Live update interval, milliseconds',100,50,500,50},
    {'completionAlerts','Unit completion alerts',1,0,1,1},
    {'damageAlerts','Under attack alerts',1,0,1,1},
    {'enemyAlerts','Enemy sighting alerts',1,0,1,1},
    {'economyAlerts','Economy stall and full storage alerts',1,0,1,1},
    {'idleAlerts','Idle builder alerts',1,0,1,1},
    {'chatAlerts','Spoken chat and map markers',1,0,1,1},
    {'terrainDetails','Nearby objects in terrain speech',1,0,1,1},
    {'cursorStep','Map movement step',128,16,512,16},
    {'scannerAutoCenter','Center camera on scanner results',0,0,1,1},
    {'autoReadyFocus','Move focus to Ready after marker confirmation',0,0,1,1},
    {'launchFullVolume','Set all game audio to full at launch',1,0,1,1},
  }
  local values={};for _,d in ipairs(definitions) do values[d[1]]=d[3] end
  local open,index=false,1
  local function read()
    local f=io.open('LuaUI/Config/bar_nvda_accessibility.ini','r')
    if not f then return end
    for line in f:lines() do
      local key,value=line:match('^([%w_]+)%s*=%s*(%-?%d+)%s*$')
      value=tonumber(value)
      if value then for _,d in ipairs(definitions) do if key==d[1] then values[key]=math.max(d[4],math.min(d[5],value)) end end end
    end
    f:close()
  end
  read()
  local baseCount=#definitions
  local audioFallback={
    {'sndvolmaster','Master volume','snd_volmaster',80,0,80,2},
    {'sndvolgeneral','General effects','snd_volgeneral',100,0,100,2},
    {'sndvolbattle','Battle effects','snd_volbattle_options',100,0,100,2},
    {'sndvolui','Interface sounds','snd_volui',100,0,100,2},
    {'console_chatvolume','Chat notification volume',nil,0,0,1,0.01},
    {'mapmarkvolume','Map ping volume',nil,0.6,0,1,0.01},
    {'sndvolmusic','Music volume','snd_volmusic',50,0,99,1},
    {'sndairabsorption','Air absorption','snd_airAbsorption',0.35,0,0.4,0.01,true},
    {'sndzoomvolume','Zoom volume','snd_zoomVolume',1,0,3,0.01,true},
  }
  local function applyPendingAudio()
    if not (WG and WG.options and WG.options.applyAccessibleOption and Spring.GetConfigFloat and Spring.SetConfigFloat) then return end
    for _,d in ipairs(audioFallback) do
      if not d[3] then
        local key='bar_nvda_pending_'..d[1]
        local value=Spring.GetConfigFloat(key,-1)
        if value and value>=0 then
          local ok,result=pcall(WG.options.applyAccessibleOption,d[1],value)
          if ok and result~=false then Spring.SetConfigFloat(key,-1) end
        end
      end
    end
  end
  local function fallbackValue(d)
    local getter=(d[8] or not d[3]) and Spring.GetConfigFloat or Spring.GetConfigInt
    return getter and getter(d[3] or ('bar_nvda_audio_'..d[1]),d[4]) or d[4]
  end
  local function percent(value,minimum,maximum)
    if maximum<=minimum then return 0 end
    return math.max(0,math.min(100,(value-minimum)*100/(maximum-minimum)))
  end
  local function audioOptions()
    applyPendingAudio()
    while #definitions>baseCount do table.remove(definitions) end
    local options=WG and WG.options and WG.options.getAccessibleOptions and WG.options.getAccessibleOptions() or {}
    local present={}
    for _,o in ipairs(options) do
      if o.group=='sound' and o.type=='slider' and type(o.value)=='number' then
        present[o.id]=true
        local key='audio_'..o.id
        local minimum,maximum=o.min or 0,o.max or 100
        local v=percent(o.value,minimum,maximum)
        o.rawMin=minimum;o.rawMax=maximum;o.rawStep=o.step
        definitions[#definitions+1]={key,(tostring(o.name):gsub('\255...',''):gsub('^%s+','')),v,0,100,5,o}
        values[key]=v
      end
    end
    for _,d in ipairs(audioFallback) do
      if not present[d[1]] then
        local key='audio_'..d[1]
        local v=math.max(d[5],math.min(d[6],fallbackValue(d)))
        local displayed=percent(v,d[5],d[6])
        definitions[#definitions+1]={key,d[2],displayed,0,100,5,{id=d[1],value=v,fallback=d,rawMin=d[5],rawMax=d[6],rawStep=d[7]}}
        values[key]=displayed
      end
    end
    if Spring.GetConfigInt then values.gameVolume=Spring.GetConfigInt('snd_volmaster',100) end
  end
  local function current()
    local d=definitions[index];local v=values[d[1]]
    local text=not d[7] and d[5]==1 and (v==1 and 'on' or 'off') or tostring(v)
    if d[7] then text=string.format('%.0f percent',v) end
    if d[1]=='speechRate' or d[1]=='speechVolume' or d[1]=='gameVolume' then text=text..' percent' end
    say(d[2]..': '..text..'. '..index..' of '..#definitions)
  end
  local function save()
    local selected=definitions[index]
    if selected[1]=='gameVolume' or selected[7] then values.launchFullVolume=0 end
    if selected[7] then
      local option=selected[7]
      local value=option.rawMin+(option.rawMax-option.rawMin)*values[selected[1]]/100
      if option.rawStep and option.rawStep>0 then value=math.max(option.rawMin,math.min(option.rawMax,option.rawMin+math.floor((value-option.rawMin)/option.rawStep+0.5)*option.rawStep)) end
      local ok,result
      if option.fallback then
        local d=option.fallback
        local setter=(d[8] or not d[3]) and Spring.SetConfigFloat or Spring.SetConfigInt
        if setter then
          ok,result=pcall(setter,d[3] or ('bar_nvda_audio_'..d[1]),value)
          if ok and not d[3] and Spring.SetConfigFloat then Spring.SetConfigFloat('bar_nvda_pending_'..d[1],value) end
        end
      else
        ok,result=pcall(WG.options.applyAccessibleOption,option.id,value)
        if ok and result~=false and Spring.SetConfigFloat then Spring.SetConfigFloat('bar_nvda_audio_'..option.id,value) end
      end
      if ok and result~=false and option.id=='sndvolmusic' and WG and WG.Chobby and WG.Chobby.Configuration and WG.Chobby.Configuration.SetConfigValue then
        WG.Chobby.Configuration:SetConfigValue('menuMusicVolume',value/100)
      end
      if not ok or result==false then values[selected[1]]=percent(selected[7].value,selected[7].rawMin,selected[7].rawMax);say('The game could not apply this audio setting.');return end
      selected[7].value=value
      values[selected[1]]=percent(value,option.rawMin,option.rawMax)
    end
    local f=io.open('LuaUI/Config/bar_nvda_accessibility.ini','w')
    if f then for _,d in ipairs(definitions) do if not d[7] then f:write(d[1]..'='..values[d[1]]..'\n') end end;f:close() end
    local fields={};for _,d in ipairs(definitions) do if not d[7] then fields[#fields+1]=d[1]..'='..values[d[1]] end end
    local speech=io.open('LuaUI/Config/bar_nvda_speech.txt','a')
    if speech then speech:write('[BAR_NVDA_SETTINGS] '..table.concat(fields,';')..'\n');speech:close() end
    if definitions[index][1]=='gameVolume' and Spring.SetConfigInt then
      Spring.SetConfigInt('snd_volmaster',values.gameVolume)
    end
  end
  local api={}
  function api:update() applyPendingAudio() end
  function api:get(key,default) local value=values[key];if value==nil then return default end;return value end
  function api:isOpen() return open end
  function api:handle(name,mods,repeated)
    if name=='f1' and not mods.ctrl and not mods.alt then
      if repeated then return true end
      open=not open
      if open then read();audioOptions();index=1;say('Accessibility settings. Up or down chooses. Left or right adjusts. Escape closes. A jumps to game audio sliders. G opens full game settings. Speech speed: '..values.speechRate)
      else say('Settings closed. Changes saved.') end
      return true
    end
    if not open then return false end
    if name=='f2' or name=='f12' then return false end
    if repeated and name~='left' and name~='right' then return true end
    if name=='a' then
      audioOptions()
      index=#definitions>baseCount and baseCount+1 or 3
      current()
    elseif name=='g' then
      if WG and WG.bar_nvda_game_settings then
        open=false;WG.bar_nvda_game_settings:open()
      else say('Full game settings are available after entering a match. Use the lobby Settings menu before a match.') end
    elseif name=='escape' then open=false;say('Settings closed. Changes saved.')
    elseif name=='down' or name=='tab' then index=(index-1+(mods.shift and -1 or 1))%#definitions+1;current()
    elseif name=='up' then index=(index-2)%#definitions+1;current()
    elseif name=='home' then index=1;current()
    elseif name=='end' then index=#definitions;current()
    elseif name=='left' or name=='right' then
      local d=definitions[index];values[d[1]]=math.max(d[4],math.min(d[5],values[d[1]]+(name=='right' and 1 or -1)*d[6]));save();current()
    elseif name=='return' or name=='enter' then
      local d=definitions[index];if not d[7] and d[5]==1 then values[d[1]]=1-values[d[1]];save() end;current()
    end
    return true
  end
  return api
end
