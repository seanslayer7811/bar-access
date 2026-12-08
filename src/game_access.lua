-- Uses only normal unsynced player APIs. No hidden enemy information is queried.
function widget:GetInfo()
  return {name='BAR NVDA Gameplay Access', desc='Spoken status and a keyboard map cursor', author='Local accessibility project', layer=-99999, enabled=true}
end
local x,z,step=0,0,128
local pending, buildIndex=nil,0
local queueBuildMode=false
local placementScannerTarget=nil
local lastDamage,lastFinished=-1000,-1000
local accessible=true
local phase='map'
local facing=0
local starting=false
local startFocus='grid'
local startTimer=0
local startRequest=nil
local markerAccepted=false
local readyRequest=false
local readyTimer=0
local recommendations={}
local recommendationIndex=0
local recommendationJob=nil
local recommendationJump=nil
local scannerCategory=1
local scannerIndex=0
local scannerKeyTimer=1
local scannerObjects={}
local scannerFocused=nil
local buildFromScanner=nil
local buildRequests={}
local buildPoll=0
local constructionWatch={}
local constructionStarted={}
local constructionBuilderNames={}
local completedUnits={}
local savedResourceBindings={}
local resourceBindingTimer=0
local resourceRequestTimer=0
local lastResourceRequest=nil
local lastAlert='No recent accessibility alerts'
local buildCategory=1
local announcedBuildCategories={}
-- Same four categories and Z X C V keys as BAR's grid build menu.
local buildCategories={'Economy','Combat','Utility','Production'}
local categoryKeys={z=1,x=2,c=3,v=4}
local mapStep=nil
-- Placement uses a fine 16-unit step; the map step is restored on the way out.
local function enterPlacement()
  if phase~='place' then mapStep=step;step=16 end
  phase='place'
end
local function leavePlacement()
  if mapStep then step=mapStep;mapStep=nil end
end
local scannerCategories={'Metal','Buildings','Units','Other'}
local audioKeys={'snd_volmaster','snd_volgeneral','snd_volunitreply','snd_volbattle','snd_volui','snd_volmusic'}
local accessSettings=nil
local gameSettings=nil
local heldArrow=nil
local heldDelay=0
local replayArrow=false
local heldMoved=false
local moveSpeechTimer=1
local centerMouseTime=0
local lastPan=nil
-- Background alerts: economy stalls, idle builders, newly sighted enemies and chat.
local economyTimer=0
local economyAlerts={}
local idleAlerts={}
local lastIdleAlert=-1000
local enemySightings={}
local enemySeen={}
local lastEnemyAlert=-1000
local myPlayerName=nil
local function syncCursorToCamera()
  if not Spring.GetCameraState or not Spring.TraceScreenRay or not Spring.GetViewGeometry then return end
  local state=Spring.GetCameraState()
  if lastPan and state then
    local unchanged=true
    for k,v in pairs(state) do
      local old=lastPan.state[k]
      if type(v)=='number' and type(old)=='number' then
        if math.abs(v-old)>0.01 then unchanged=false;break end
      elseif v~=old then unchanged=false;break end
    end
    if unchanged then return end
  end
  local w,h=Spring.GetViewGeometry()
  local _,point=Spring.TraceScreenRay(math.floor(w/2),math.floor(h/2),true,false,false,true)
  if type(point)=='table' and type(point[1])=='number' and type(point[3])=='number' then
    x=math.max(0,math.min(Game.mapSizeX-1,point[1]))
    z=math.max(0,math.min(Game.mapSizeZ-1,point[3]))
    lastPan=nil
  end
end
local function centerView()
  local moved=false
  local state=Spring.GetCameraState and Spring.GetCameraState()
  if state and Spring.SetCameraState and type(state.px)=='number' and type(state.py)=='number' and type(state.pz)=='number' then
    local origin=nil
    if lastPan then
      local unchanged=true
      for k,v in pairs(state) do if lastPan.state[k]~=v then unchanged=false;break end end
      if unchanged then origin=lastPan.target end
    end
    if not origin and Spring.TraceScreenRay and Spring.GetViewGeometry then
      local w,h=Spring.GetViewGeometry()
      local _,point=Spring.TraceScreenRay(math.floor(w/2),math.floor(h/2),true,false,false,true)
      if type(point)=='table' and point[1] and point[2] and point[3] then origin=point end
    end
    if origin then
      local target={x,Spring.GetGroundHeight(x,z),z}
      local nextState={};for k,v in pairs(state) do nextState[k]=v end
      nextState.px=state.px+target[1]-origin[1]
      nextState.py=state.py+target[2]-origin[2]
      nextState.pz=state.pz+target[3]-origin[3]
      -- Translate the whole camera; distance, height, FOV and rotation are untouched.
      moved=Spring.SetCameraState(nextState,0)~=false
      if moved then lastPan={state=nextState,target=target} end
    end
  end
  if not moved and Spring.SetCameraTarget then
    Spring.SetCameraTarget(x,Spring.GetGroundHeight(x,z),z,0)
    if state and Spring.SetCameraState and Spring.GetCameraState then
      local after=Spring.GetCameraState()
      for _,k in ipairs({'dist','height','oldHeight','fov','angle','flipped','rx','ry','rz'}) do if state[k]~=nil then after[k]=state[k] end end
      Spring.SetCameraState(after,0.16)
    end
    lastPan=nil
  end
  centerMouseTime=0.22
  if Spring.WarpMouse and Spring.GetViewGeometry then
    local w,h=Spring.GetViewGeometry();Spring.WarpMouse(math.floor(w/2),math.floor(h/2))
  end
end
local scannerDirty=false
local liveTimer=0
local liveKey=nil
local liveSignature=nil
local liveBuildID=nil
local scannerUrgent=false
local function pref(key,default) return accessSettings and accessSettings:get(key,default) or default end
local function launchAudio()
  if pref('launchFullVolume',1)~=1 then return end
  local volume=100
  if Spring.SetConfigInt then for _,key in ipairs(audioKeys) do Spring.SetConfigInt(key,volume) end end
end
local function clean(s) return (tostring(s or ''):gsub('\255...',''):gsub('\\[bBnNrR]',' '):gsub('%c',' '):gsub('%s+',' '):gsub('^%s+',''):gsub('%s+$','')) end
local function say(s,channel)
  -- Held movement is announced once at its final position.
  if replayArrow then heldMoved=true;return end
  local text=(channel and '[BAR_NVDA_'..channel..'] ' or '[BAR_NVDA] ')..clean(s)
  if text=='[BAR_NVDA] ' then return end
  local f=io.open('LuaUI/Config/bar_nvda_speech.txt','a')
  if f then f:write(text..'\n'); f:close() end
  Spring.Echo(text)
end
if VFS and VFS.Include then
  local ok,factory=pcall(VFS.Include,'LuaUI/Config/bar_nvda_settings_ui.lua',getfenv(1),VFS.RAW_FIRST)
  if ok and type(factory)=='function' then accessSettings=factory(say) end
end
if VFS and VFS.Include then
  local ok,factory=pcall(VFS.Include,'LuaUI/Config/bar_nvda_game_settings.lua',getfenv(1),VFS.RAW_FIRST)
  if ok and type(factory)=='function' then gameSettings=factory(say);if WG then WG.bar_nvda_game_settings=gameSettings end end
end
local function notice(channel,text)
  local f=io.open('LuaUI/Config/bar_nvda_speech.txt','a')
  if f then f:write('[BAR_NVDA_'..channel..'] '..clean(text)..'\n');f:close() end
end
local function description(d)
  return d and clean(d.translatedTooltip or d.tooltip or '') or ''
end
local function unitName(id)
  local d=UnitDefs[Spring.GetUnitDefID(id) or -1]
  local name=d and (d.translatedHumanName or d.humanName or d.name) or 'unit'
  local team=Spring.GetUnitTeam and Spring.GetUnitTeam(id)
  local mine=Spring.GetMyTeamID()
  if team and team~=mine and Spring.AreTeamsAllied and not Spring.AreTeamsAllied(team,mine) then return 'Enemy '..name end
  return name
end
local knownInLos
local function selection()
  local selected=Spring.GetSelectedUnits() or {}
  if #selected==0 then say('No units selected'); return end
  if knownInLos and not knownInLos(selected[1]) then say('The selected unit is outside current line of sight.');return end
  local health,maxHealth=Spring.GetUnitHealth(selected[1])
  say(#selected..' selected. '..unitName(selected[1])..'. '..description(UnitDefs[Spring.GetUnitDefID(selected[1]) or -1])..(health and maxHealth and maxHealth>0 and ', health '..math.floor(100*health/maxHealth)..' percent' or ''))
end
local function terrainDescription(px,pz)
  local height=Spring.GetGroundHeight(px,pz)
  if height< -20 then return 'Deep water' end
  if height<0 then return 'Shallow water' end
  if Spring.GetGroundNormal then
    local _,ny=Spring.GetGroundNormal(px,pz)
    if ny and ny<0.7 then return 'Cliff or steep hillside' end
    if ny and ny<0.93 then return 'Sloping land' end
  end
  return 'Flat land'
end
local function ownUnit(id)
  if Spring.GetUnitTeam then return Spring.GetUnitTeam(id)==Spring.GetMyTeamID() end
  for _,u in ipairs(Spring.GetTeamUnits(Spring.GetMyTeamID()) or {}) do if u==id then return true end end
  return false
end
knownInLos=function(id)
  if ownUnit(id) then return true end
  if Spring.GetUnitLosState then
    local state=Spring.GetUnitLosState(id,Spring.GetMyAllyTeamID())
    return type(state)=='table' and state.los==true
  end
  return false
end
local function metalOccupancy(px,pz)
  for _,id in ipairs(Spring.GetUnitsInCylinder and Spring.GetUnitsInCylinder(px,pz,Game.extractorRadius or 64) or {}) do
    if knownInLos(id) then
      local d=UnitDefs[Spring.GetUnitDefID(id) or -1]
      if d and (d.extractsMetal or 0)>0 then
        local relation='visible'
        if ownUnit(id) then relation='your'
        elseif Spring.GetUnitTeam and Spring.AreTeamsAllied then relation=Spring.AreTeamsAllied(Spring.GetUnitTeam(id),Spring.GetMyTeamID()) and 'allied' or 'enemy' end
        local _,_,_,_,progress=Spring.GetUnitHealth(id)
        return 'Occupied by '..relation..' '..unitName(id)..(progress and progress<1 and ', under construction' or ''),id
      end
    end
  end
  if Spring.IsPosInLos and Spring.GetMyAllyTeamID and Spring.IsPosInLos(px,Spring.GetGroundHeight(px,pz),pz,Spring.GetMyAllyTeamID()) then
    return 'No extractor currently visible at this deposit'
  end
  return 'Extractor occupancy unknown: this deposit is outside current line of sight'
end
local function fogLabel(px,pz,py)
  if not Spring.IsPosInLos or not Spring.GetMyAllyTeamID then return '' end
  local visible=Spring.IsPosInLos(px,py or Spring.GetGroundHeight(px,pz),pz,Spring.GetMyAllyTeamID())
  if visible==false then return 'In fog of war. ' end
  return ''
end
local function metalAtCursor()
  local finder=WG and WG.resource_spot_finder
  for _,spot in ipairs(finder and finder.metalSpotsList or {}) do
    -- Only the deposit's actual map position; epsilon allows rounding noise.
    if math.abs(spot.x-x)<=1 and math.abs(spot.z-z)<=1 then
      return '. Metal deposit at cursor. '..fogLabel(spot.x,spot.z)..metalOccupancy(spot.x,spot.z)
    end
  end
  return ''
end
local function cursorObject()
  if not (Spring.WorldToScreenCoords and Spring.TraceScreenRay and Spring.GetViewGeometry) then return end
  local sx,sy,depth=Spring.WorldToScreenCoords(x,Spring.GetGroundHeight(x,z),z)
  local width,height=Spring.GetViewGeometry()
  if type(sx)~='number' or type(sy)~='number' or not width or not height or
      sx<0 or sx>=width or sy<0 or sy>=height or (depth and (depth<0 or depth>1)) then return end
  -- WorldToScreenCoords is bottom-up; TraceScreenRay accepts top-down mouse coordinates.
  local hit,id=Spring.TraceScreenRay(math.floor(sx),height-1-math.floor(sy),false,false,false,false)
  if hit=='unit' and type(id)=='number' and knownInLos(id) then
    local name=unitName(id)
    local _,_,_,_,progress=Spring.GetUnitHealth(id)
    if progress and progress<1 then name=name..', under construction, '..math.floor(progress*100)..' percent' end
    return name
  elseif hit=='feature' and type(id)=='number' and Spring.GetFeatureDefID then
    -- The engine returns feature definitions only for visible features.
    local def=Spring.GetFeatureDefID(id)
    local data=def and FeatureDefs and FeatureDefs[def]
    if data then return clean(data.translatedDescription or data.description or data.name or 'Feature') end
  end
end
local function location()
  if replayArrow and moveSpeechTimer<0.25 then return end
  moveSpeechTimer=0
  local object=cursorObject()
  say(object and ('Under cursor: '..object..'.') or (terrainDescription(x,z)..metalAtCursor()..'.'))
end
local function owned()
  local units=Spring.GetTeamUnits(Spring.GetMyTeamID()) or {}
  table.sort(units)
  return units
end
local function selectUnit(direction,commanders)
  local units=owned(); local filtered={}
  for _,id in ipairs(units) do
    local d=UnitDefs[Spring.GetUnitDefID(id) or -1]
    local comm=d and d.customParams and d.customParams.iscommander
    if not commanders or comm==true or comm==1 or comm=='1' then filtered[#filtered+1]=id end
  end
  if #filtered==0 then say('No matching units'); return end
  local selected=(Spring.GetSelectedUnits() or {})[1]; local pos=0
  for i,id in ipairs(filtered) do if id==selected then pos=i end end
  local id=filtered[((pos-1+direction)%#filtered)+1]
  Spring.SelectUnitArray({id})
  local ux,_,uz=Spring.GetUnitPosition(id)
  if ux then x,z=ux,uz end
  pending=nil;phase='map';leavePlacement(); selection()
end
local function number(v)
  if type(v)~='number' or v~=v or v==math.huge or v==-math.huge then return 'unavailable' end
  return (string.format('%.2f',v):gsub('0+$',''):gsub('%.$',''))
end
local function resources(amountsOnly)
  if not Spring.GetTeamResources or not Spring.GetMyTeamID then say('Resources unavailable','SCAN');return end
  local team=Spring.GetMyTeamID()
  if not team or team<0 then say('Resources unavailable','SCAN');return end
  local m,ms,_,mi,me=Spring.GetTeamResources(team,'metal')
  local e,es,_,ei,ee=Spring.GetTeamResources(team,'energy')
  local metal='Metal '..number(m)..' of '..number(ms)
  local energy='Energy '..number(e)..' of '..number(es)
  if amountsOnly then say(metal..'. '..energy..'.','SCAN');return end
  say(metal..', income '..number(mi)..', spending '..number(me)..'. '..energy..', income '..number(ei)..', spending '..number(ee),'SCAN')
end
local function gameTime()
  local seconds=Spring.GetGameSeconds and Spring.GetGameSeconds() or Spring.GetGameFrame()/30
  seconds=math.max(0,math.floor(seconds))
  say('Game time '..math.floor(seconds/60)..' minutes '..(seconds%60)..' seconds')
end
-- Sighted players see the resource bar flash; speak stalls and full storage with long cooldowns.
local function checkEconomy(dt)
  economyTimer=economyTimer+dt
  if economyTimer<2 then return end
  economyTimer=0
  if pref('economyAlerts',1)~=1 or not Spring.GetTeamResources then return end
  local team=Spring.GetMyTeamID()
  if not team or team<0 then return end
  local frame=Spring.GetGameFrame()
  for _,resource in ipairs({'metal','energy'}) do
    local level,storage,_,income,expense=Spring.GetTeamResources(team,resource)
    if type(level)=='number' and type(storage)=='number' and storage>0 then
      local label=resource:sub(1,1):upper()..resource:sub(2)
      local state
      if level<=storage*0.05 and (expense or 0)>(income or 0) then state='stalling'
      elseif level>=storage*0.98 and (income or 0)>(expense or 0) then state='full' end
      local previous=economyAlerts[resource]
      local cooldown=state=='stalling' and 900 or 2700
      if state and (not previous or previous.state~=state or frame-previous.frame>=cooldown) then
        economyAlerts[resource]={state=state,frame=frame}
        lastAlert=state=='stalling' and (label..' stalling. Income '..number(income)..', spending '..number(expense))
          or (label..' storage full; income is being wasted')
        notice('EVENT',lastAlert)
      end
    end
  end
end
local function pollResourceRequest()
  local f=io.open('LuaUI/Config/bar_nvda_resource_request.txt','r')
  if not f then return end
  local token=f.read and f:read(80) or nil;f:close()
  if not token or token==lastResourceRequest then return end
  lastResourceRequest=token
  local requested=tonumber(token)
  if not requested or math.abs(os.time()-requested)>5 then return end
  if Spring.GetGameFrame and Spring.GetGameFrame()>0 then resources(true)
  else say('Resource amounts are available after the match starts.','SCAN') end
end
local function ensureResourceBinding(initial)
  if not (Spring.SendCommands and widgetHandler and widgetHandler.AddAction) then return end
  if initial then
    widgetHandler:AddAction('bar_nvda_resources',function() resources(true);return true end,nil,'p')
  end
  local found=false
  for _,binding in ipairs(Spring.GetKeyBindings and Spring.GetKeyBindings('f2') or {}) do
    if binding.command=='bar_nvda_resources' then found=true end
    if binding.command and binding.command~='bar_nvda_resources' then
      local key=binding.boundWith or 'f2'
      local signature=key..' '..binding.command..((binding.extra or '')~='' and ' '..binding.extra or '')
      savedResourceBindings[signature]=true
      Spring.SendCommands('unbind '..signature)
    end
  end
  if not found then Spring.SendCommands('bind f2 bar_nvda_resources') end
end
-- BAR's widget handler runs bound widget actions before any widget KeyPress callin, so game
-- widgets would take these keys first regardless of layer: the grid menu's category keys
-- (Z X C V) and cell keys, commander select (Tab), unit cycling (period, comma), the volume
-- keys (equal, minus), camera anchors (F1 to F4) and a few state handlers. Claiming the same
-- action names from this lower layer routes the key here first; anything this widget does
-- not handle returns false and falls through to the game exactly as before.
local claimedActions={'gridmenu_category','gridmenu_key','gridmenu_cycle_builder',
  'selectcomm','cycleselected','command_skip_current','unit_stats','snd_volume_increase','snd_volume_decrease',
  'focus_camera_anchor','selectbox_same','select','firestate','stop','buildfacing','buildspacing',
  'customgameinfo','customgameinfo_close','teamstatus_close','buildmenu_pregame_deselect'}
local function claimedKey(cmd,optLine,optWords,data,isRepeat,release,actions,key)
  if release or key==nil then return false end
  local alt,ctrl,meta,shift=false,false,false,false
  if Spring.GetModKeyState then alt,ctrl,meta,shift=Spring.GetModKeyState() end
  return widget:KeyPress(key,{alt=alt or false,ctrl=ctrl or false,meta=meta or false,shift=shift or false},isRepeat or false)==true
end
local function claimActions(add)
  if not (widgetHandler and widgetHandler.AddAction and widgetHandler.RemoveAction) then return end
  for _,name in ipairs(claimedActions) do
    if add then widgetHandler:AddAction(name,claimedKey,nil,'pR') else widgetHandler:RemoveAction(name,'pR') end
  end
end
local function commander(d)
  local value=d.customParams and d.customParams.iscommander
  return value==true or value==1 or value=='1'
end
local function factoryType(d)
  if not d.isFactory then return nil end
  local name=((d.name or '')..' '..(d.humanName or '')..' '..(d.tooltip or '')):lower()
  if name:find('aircraft') or name:find('air plant') or name:find('air factory') then return 'Air factories' end
  if name:find('ship') or name:find('naval') or (d.minWaterDepth or 0)>0 then return 'Naval factories' end
  for _,def in ipairs(d.buildOptions or {}) do if UnitDefs[def] and UnitDefs[def].canFly then return 'Air factories' end end
  return 'Land factories'
end
local function role(d)
  if commander(d) then return 'Commander' end
  if d.isFactory then return factoryType(d) end
  if (d.extractsMetal or 0)>0 then return 'Metal extractor' end
  if (d.energyMake or 0)>0 or (d.windGenerator or 0)>0 or (d.tidalGenerator or 0)>0 then return 'Energy generator' end
  if d.isBuilder or (d.buildOptions and #d.buildOptions>0) then return 'Builder' end
  if d.canAttack then return (d.isBuilding or (d.speed or 0)==0) and 'Defense' or 'Combat unit' end
  return 'Support'
end
local function activity(id)
  if not ownUnit(id) then return 'Activity unavailable for this unit' end
  local _,_,_,_,progress=Spring.GetUnitHealth(id)
  if progress and progress<1 then return 'Under construction, '..math.floor(progress*100)..' percent' end
  local building=Spring.GetUnitIsBuilding and Spring.GetUnitIsBuilding(id)
  if building then return 'Building '..unitName(building) end
  local d=UnitDefs[Spring.GetUnitDefID(id) or -1]
  if d and d.isFactory and Spring.GetFactoryCommands then
    local queue=Spring.GetFactoryCommands(id,1)
    local first=type(queue)=='table' and queue[1]
    local queued=first and first.id and first.id<0 and UnitDefs[-first.id]
    if queued then return 'Queued to produce '..(queued.translatedHumanName or queued.humanName or queued.name) end
  end
  local cmd=Spring.GetUnitCurrentCommand and Spring.GetUnitCurrentCommand(id)
  if not cmd then return 'Idle' end
  if cmd<0 and UnitDefs[-cmd] then return 'Ordered to build '..(UnitDefs[-cmd].translatedHumanName or UnitDefs[-cmd].humanName or UnitDefs[-cmd].name) end
  local actions={}
  for _,pair in ipairs({{'MOVE','Moving'},{'ATTACK','Attacking'},{'FIGHT','Fighting'},{'PATROL','Patrolling'},{'GUARD','Guarding'},{'REPAIR','Repairing'},{'RECLAIM','Reclaiming'},{'RESURRECT','Resurrecting'}}) do if CMD[pair[1]] then actions[CMD[pair[1]]]=pair[2] end end
  return actions[cmd] or 'Carrying out an order'
end
-- Stable main base: the team's start point, never the moving map cursor.
local mainBaseX,mainBaseZ
local function scannerOrigin()
  if mainBaseX then return mainBaseX,mainBaseZ,'main base' end
  local sx,unused,sz
  if Spring.GetTeamStartPosition then sx,unused,sz=Spring.GetTeamStartPosition(Spring.GetMyTeamID()) end
  if sx and sz and sx>=0 and sz>=0 and sx<=Game.mapSizeX and sz<=Game.mapSizeZ then
    mainBaseX,mainBaseZ=sx,sz
  elseif Spring.GetGameFrame()<=1 then
    for _,id in ipairs(owned()) do
      local d=UnitDefs[Spring.GetUnitDefID(id) or -1]
      if d and commander(d) then mainBaseX,unused,mainBaseZ=Spring.GetUnitPosition(id);break end
    end
  end
  if mainBaseX then return mainBaseX,mainBaseZ,'main base' end
  return Game.mapSizeX/2,Game.mapSizeZ/2,'map centre; main base unavailable'
end
-- Newly sighted enemies are spoken nearest-first, at most once every eight seconds.
local function flushEnemySightings()
  if #enemySightings==0 then return end
  local frame=Spring.GetGameFrame()
  if frame-lastEnemyAlert<240 then return end
  lastEnemyAlert=frame
  local ox,oz,origin=scannerOrigin()
  table.sort(enemySightings,function(a,b) return (a.x-ox)^2+(a.z-oz)^2<(b.x-ox)^2+(b.z-oz)^2 end)
  local first=enemySightings[1]
  local text=first.name..' spotted, '..math.floor(math.sqrt((first.x-ox)^2+(first.z-oz)^2))..' map units from '..origin
  if #enemySightings>1 then text=text..', and '..(#enemySightings-1)..' more enemy units' end
  enemySightings={}
  lastAlert=text;notice('EVENT',text)
end
local function scannerUnitKnown(id)
  if knownInLos(id) then return true end
  local team=Spring.GetUnitTeam and Spring.GetUnitTeam(id)
  return team and Spring.AreTeamsAllied and Spring.AreTeamsAllied(team,Spring.GetMyTeamID()) or false
end
local function radarState(id)
  local state=Spring.GetUnitLosState and Spring.GetUnitLosState(id,Spring.GetMyAllyTeamID())
  return type(state)=='table' and state.radar and not state.los
end
local function refreshScannerObject(p)
  local unused
  if p.radar then
    if not radarState(p.radar) then return false end
    p.x,unused,p.z=Spring.GetUnitPosition(p.radar)
    local def=Spring.GetUnitDefID(p.radar)
    p.name=def and unitName(p.radar) or 'Enemy Unidentified radar contact'
    return p.x~=nil
  elseif p.feature then
    local def=Spring.GetFeatureDefID and Spring.GetFeatureDefID(p.feature)
    if not def then return false end
    p.x,unused,p.z=Spring.GetFeaturePosition(p.feature)
    return p.x~=nil
  elseif p.id then
    if not scannerUnitKnown(p.id) then return false end
    p.name=unitName(p.id)
    p.x,unused,p.z=Spring.GetUnitPosition(p.id)
    return p.x~=nil
  end
  return true
end
local function scannerRefresh()
  scannerDirty=false
  local category=scannerCategories[scannerCategory]
  scannerObjects={}
  local finder=WG and WG.resource_spot_finder
  if category=='Metal' or category=='Other' then
    local metal=category=='Metal'
    local list=finder and (metal and finder.metalSpotsList or finder.geoSpotsList)
    for i,p in ipairs(type(list)=='table' and list or {}) do
      scannerObjects[#scannerObjects+1]={x=p.x,z=p.z,name=metal and 'Metal deposit' or 'Geothermal vent',key='spot'..i,resource=metal and 'Metal' or 'Geothermal'}
    end
  elseif category=='Buildings' or category=='Units' then
    for _,id in ipairs(Spring.GetAllUnits and Spring.GetAllUnits() or owned()) do
      if scannerUnitKnown(id) then
        local def=Spring.GetUnitDefID(id)
        local d=def and UnitDefs[def]
        if d then
          local building=d.isBuilding or d.isFactory or (d.isImmobile==true)
          if (category=='Buildings' and building) or (category=='Units' and not building) then
            local ux,uy,uz=Spring.GetUnitPosition(id)
            if ux then scannerObjects[#scannerObjects+1]={id=id,x=ux,z=uz,name=unitName(id),key='unit'..id} end
          end
        end
      end
    end
  end
  if category=='Other' then
    for _,id in ipairs(Spring.GetAllUnits and Spring.GetAllUnits() or {}) do
      if not scannerUnitKnown(id) and radarState(id) then
        local p={radar=id,key='radar'..id}
        if refreshScannerObject(p) then scannerObjects[#scannerObjects+1]=p end
      end
    end
    for _,id in ipairs(Spring.GetAllFeatures and Spring.GetAllFeatures() or {}) do
      local def=Spring.GetFeatureDefID(id)
      local d=def and FeatureDefs and FeatureDefs[def]
      local featureName=d and ((d.name or '')..' '..(d.modelname or '')..' '..(d.description or '')):lower() or ''
      local tree=featureName:find('tree') or featureName:find('pine') or featureName:find('palm') or featureName:find('birch') or featureName:find('bush') or featureName:find('oak') or featureName:find('foliage')
      if d and d.reclaimable and not d.geoThermal and not tree then
        local p={feature=id,key='feature'..id,name=clean(d.translatedDescription or d.description or d.name or 'Reclaimable feature')}
        if refreshScannerObject(p) then scannerObjects[#scannerObjects+1]=p end
      end
    end
  end
  local ox,oz=scannerOrigin()
  table.sort(scannerObjects,function(a,b)
    local da,db=(a.x-ox)^2+(a.z-oz)^2,(b.x-ox)^2+(b.z-oz)^2
    if da~=db then return da<db end
    return a.name==b.name and a.key<b.key or a.name<b.name
  end)
end
local function scannerFogLabel(p)
  local id=p.radar or p.id
  if id and Spring.GetUnitLosState and Spring.GetMyAllyTeamID then
    local state=Spring.GetUnitLosState(id,Spring.GetMyAllyTeamID())
    if type(state)=='table' then
      if state.los then return '' end
      -- Missing los key means false in the engine's sparse LOS state table.
      if state.radar or p.radar then return 'In fog of war. ' end
    end
  end
  local py
  if p.id and Spring.GetUnitPosition then local ux,uy=Spring.GetUnitPosition(p.id);py=uy
  elseif p.feature and Spring.GetFeaturePosition then local fx,fy=Spring.GetFeaturePosition(p.feature);py=fy end
  return fogLabel(p.x,p.z,py)
end
local function scannerSpeak()
  local p=scannerObjects[scannerIndex]
  if not p then say(scannerCategories[scannerCategory]..'. No known objects');return end
  if not refreshScannerObject(p) then say('That object is no longer available to your sensors.');scannerFocused=nil;return end
  local detail=p.id and activity(p.id) or 'Resource site for '..(scannerCategories[scannerCategory]=='Metal' and 'a metal extractor' or 'a geothermal power plant')
  if p.resource=='Metal' then detail='Known map deposit. '..metalOccupancy(p.x,p.z)

  elseif p.radar then detail='Radar or sonar contact; approximate sensor position, not direct sight.'
  elseif p.feature then
    local metal,unused,energy
    -- Multiple returns must be preserved separately from the optional API guard.
    if Spring.GetFeatureResources then metal,unused,energy=Spring.GetFeatureResources(p.feature) end
    detail=metal and energy and ('Reclaimable: '..math.floor(metal)..' metal, '..math.floor(energy)..' energy.') or 'Known reclaimable map feature.'
  end
  local purpose=''
  if p.id then
    local d=UnitDefs[Spring.GetUnitDefID(p.id) or -1]
    if d then purpose=clean(d.translatedTooltip or d.tooltip or '');if purpose=='' then purpose=role(d) end end
  end
  -- Put the actual item first, including when cycling a one-item category.
  local parts={p.name,scannerCategories[scannerCategory]..(#scannerObjects==1 and ', 1 of 1' or ', '..scannerIndex..' of '..#scannerObjects)}
  local fog=scannerFogLabel(p)
  if fog~='' then parts[#parts+1]=fog:gsub('%. $','') end
  if p.resource=='Metal' then parts[#parts+1]=detail end
  local ox,oz,origin=scannerOrigin()
  parts[#parts+1]=math.floor(math.sqrt((p.x-ox)^2+(p.z-oz)^2))..' map units from '..origin
  if p.resource then parts[#parts+1]='Enter orders construction with your selected builder; Home focuses this site.' end
  if purpose~='' and pref('verbosity',1)==1 then parts[#parts+1]=purpose end
  if p.resource~='Metal' then parts[#parts+1]=detail end
  say(table.concat(parts,'. '),'SCAN')
  liveKey=p.key
  liveBuildID=p.id and Spring.GetUnitIsBuilding and Spring.GetUnitIsBuilding(p.id) or nil
  liveSignature=detail:gsub('(%d+) percent',function(n) return tostring(math.floor(tonumber(n)/10)*10)..' percent' end)..'|'..tostring(liveBuildID or '')
end
local function scannerLiveUpdate()
  if scannerIndex==0 then return end
  local current=scannerObjects[scannerIndex]
  local oldKey=current and current.key
  local oldName=current and current.name
  if scannerDirty then
    scannerDirty=false
    local removed=current and current.id and (not scannerUnitKnown(current.id) or not Spring.GetUnitDefID(current.id))
    if removed then
      scannerRefresh()
    local found=nil
    for i,p in ipairs(scannerObjects) do if p.key==oldKey then found=i;break end end
    if not found then
      scannerIndex=math.min(scannerIndex,#scannerObjects)
      if scannerFocused and scannerFocused.key==oldKey then scannerFocused=nil end
      liveKey=nil;liveSignature=nil
      if oldName and pref('liveUpdates',1)==1 and phase=='map' and not(accessSettings and accessSettings:isOpen()) then notice('LIVE',oldName..' is no longer available in this scanner category') end
      return
    end
      scannerIndex=found;current=scannerObjects[found]
    end
  end
  if current and current.resource=='Metal' then
    local detail='Known map deposit. '..metalOccupancy(current.x,current.z)
    liveKey=current.key;liveSignature=detail..'|';return
  end
  if not current or not current.id or not ownUnit(current.id) then return end
  local detail=activity(current.id)
  local coarse=detail:gsub('(%d+) percent',function(n) return tostring(math.floor(tonumber(n)/10)*10)..' percent' end)
  local previousBuildID=liveBuildID
  liveBuildID=Spring.GetUnitIsBuilding and Spring.GetUnitIsBuilding(current.id) or nil
  local _,_,_,_,progress=Spring.GetUnitHealth(current.id)
  local constructionActivity=liveBuildID or previousBuildID or (progress and progress<1) or detail:find('Queued to produce',1,true)
  local signature=coarse..'|'..tostring(liveBuildID or '')
  if not constructionActivity and liveKey==current.key and liveSignature and signature~=liveSignature then
    if pref('liveUpdates',1)==1 and phase=='map' and not(accessSettings and accessSettings:isOpen()) then notice('LIVE',current.name..'. '..detail) end
  end
  liveKey=current.key;liveSignature=signature
end
local function markScannerChanged(id)
  scannerDirty=true
  local current=scannerObjects[scannerIndex]
  if current and (current.id==id or liveBuildID==id) then scannerUrgent=true end
end
local function scannerCycle(delta,category)
  scannerFocused=nil
  local previous=scannerIndex
  local previousObject=scannerObjects[previous]
  local previousKey=previousObject and previousObject.key
  if category then
    scannerCategory=(scannerCategory-1+delta)%#scannerCategories+1
    scannerRefresh()
  else
    scannerRefresh()
    -- Moving objects may reorder by distance. Advance from the same object,
    -- not its outdated list index. Removed objects leave their former slot.
    local found
    for i,p in ipairs(scannerObjects) do if p.key==previousKey then found=i;break end end
    if found then previous=found
    elseif previousKey then previous=delta>0 and previous-1 or previous end
  end
  if #scannerObjects==0 then scannerIndex=0
  elseif category then scannerIndex=1
  elseif previous==0 then scannerIndex=delta<0 and #scannerObjects or 1
  else scannerIndex=(previous-1+delta)%#scannerObjects+1 end
  local selected=scannerObjects[scannerIndex]
  placementScannerTarget=phase=='place' and selected and selected.resource and selected or nil
  if pref('scannerAutoCenter',0)==1 and selected and refreshScannerObject(selected) then
    x,z=selected.x,selected.z;scannerFocused=selected
    centerView()
  end
  scannerSpeak()
end
local function scannerHome()
  local p=scannerObjects[scannerIndex]
  if not p then scannerRefresh();if #scannerObjects>0 then scannerIndex=1;p=scannerObjects[1] end end
  if not p then say('No scanner object to focus');return end
  if not refreshScannerObject(p) then say('That object is no longer available to your sensors.');scannerFocused=nil;return end
  if p.id then
    if not scannerUnitKnown(p.id) then say('That object is no longer in current line of sight.');scannerFocused=nil;return end
    local ux,_,uz=Spring.GetUnitPosition(p.id)
    if not ux then say('Object is no longer available');scannerFocused=nil;return end
    p.x,p.z=ux,uz
  end
  x,z=p.x,p.z;scannerFocused=p
  placementScannerTarget=phase=='place' and p.resource and p or nil
  centerView()
  say('Focused '..p.name..'. '..scannerFogLabel(p)..(p.resource=='Metal' and metalOccupancy(p.x,p.z)..'. ' or '')..(p.id and ownUnit(p.id) and 'Enter selects it.' or 'Resource or observed object; Z, X, C or V open the selected builder build menu.'))
end
local function selectScannerObject(queued)
  local target=scannerObjects[scannerIndex]
  if target and not target.id and target.resource and buildFromScanner then buildFromScanner(target,queued);return end
  if scannerFocused and scannerFocused.id and ownUnit(scannerFocused.id) then
    if not Spring.GetUnitPosition(scannerFocused.id) then say('Object is no longer available');scannerFocused=nil;return end
    Spring.SelectUnitArray({scannerFocused.id});pending=nil;phase='map';leavePlacement();selection()
  elseif scannerFocused then scannerSpeak()
  elseif target and (target.id or target.radar or target.feature or target.ghost) then
    scannerHome();selectScannerObject(queued)
  else say('No scanner target selected. Choose a metal deposit in the Metal scanner, or press Z, X, C or V to choose a building.') end
end
local function importantKey(name)
  if name=='f1' then say('Accessibility settings failed to load. Restart BAR.');return true end
  if name=='f2' then resources(true);return true end
  if name=='f12' then return false end
  return name:match('^f%d+$')~=nil
end
-- BAR's gridmenu_config mapping from customParams.unitgroup to its four categories.
local groupCategory={energy='Economy',metal='Economy',builder='Production',buildert2='Production',buildert3='Production',buildert4='Production',
  util='Utility',weapon='Combat',explo='Combat',weaponaa='Combat',weaponsub='Combat',aa='Combat',emp='Combat',sub='Combat',nuke='Combat',antinuke='Combat'}
local function buildGroup(d)
  local group=d.customParams and d.customParams.unitgroup
  if group then return groupCategory[group] or 'Utility' end
  -- Definitions without BAR's tag (mods, mocks) are classified by role instead.
  local r=role(d)
  if d.isFactory or r=='Builder' or r=='Commander' then return 'Production' end
  if r=='Metal extractor' or r=='Energy generator' or (d.metalStorage or 0)>0 or (d.energyStorage or 0)>0 then return 'Economy' end
  if r=='Defense' or r=='Combat unit' then return 'Combat' end
  return 'Utility'
end
local function build(delta)
  local commands=Spring.GetActiveCmdDescs() or {}; local options={}
  for _,c in ipairs(commands) do
    if c.id and c.id<0 and not c.disabled and UnitDefs[-c.id] and buildGroup(UnitDefs[-c.id])==buildCategories[buildCategory] then options[#options+1]=c end
  end
  table.sort(options,function(a,b)
    local da,db=UnitDefs[-a.id],UnitDefs[-b.id]
    local na=da and (da.translatedHumanName or da.humanName or da.name) or a.name or ''
    local nb=db and (db.translatedHumanName or db.humanName or db.name) or b.name or ''
    return na==nb and a.id<b.id or na<nb
  end)
  local categoryPrefix=''
  if not announcedBuildCategories[buildCategory] then
    announcedBuildCategories[buildCategory]=true;categoryPrefix=buildCategories[buildCategory]..'. '
  end
  if #options==0 then say(categoryPrefix..'No available build choices for the current selection. Z, X, C or V try another category. If none are available, Escape closes; select a constructor or factory and press a category key again.'); pending=nil; return end
  buildIndex=((buildIndex-1+delta)%#options)+1
  local c=options[buildIndex]; local d=UnitDefs[-c.id]
  pending=c.id
  say(categoryPrefix..(d and (d.translatedHumanName or d.humanName or d.name) or c.name)..'. '..description(d)..string.format('. Metal %.0f, energy %.0f. %d of %d.',d and d.metalCost or 0,d and d.energyCost or 0,buildIndex,#options))
end
local function extractorCoverage(d,px,pz)
  if not d or (d.extractsMetal or 0)<=0 then return true end
  local finder=WG and WG.resource_spot_finder
  if finder and finder.isMetalMap then return true,nil,nil end
  local spots=finder and finder.metalSpotsList
  if type(spots)~='table' or type(finder.IsMexPositionValid)~='function' then
    return nil,'Extractor placement cannot be verified: BAR metal-deposit data is not ready.'
  end
  -- BAR's synced mex-denier checks the closest deposit, not any nearby deposit.
  local closest,best
  for _,spot in ipairs(spots) do
    local dist=(spot.x-px)^2+(spot.z-pz)^2
    if not best or dist<best then closest,best=spot,dist end
  end
  if not closest then return false,'Invalid extractor site: no metal deposit is available here.' end
  local ok,covered=pcall(finder.IsMexPositionValid,closest,px,pz)
  if not ok then return nil,'Extractor placement could not be verified by BAR. No build order sent.' end
  if not covered then return false,'Invalid extractor site: this position does not cover the full metal deposit. Press V to find a suitable position.' end
  -- Only inspect ownership/LOS-authorized units; never reveal hidden occupancy.
  for _,id in ipairs(Spring.GetUnitsInCylinder and Spring.GetUnitsInCylinder(closest.x,closest.z,Game.extractorRadius or 64) or {}) do
    if knownInLos(id) then
      local existing=UnitDefs[Spring.GetUnitDefID(id) or -1]
      if existing and (existing.extractsMetal or 0)>0 then
        return false,'Invalid site for a new extractor: an observed extractor already occupies this deposit. Choose another deposit.'
      end
    end
  end
  return true,nil,closest
end
local function buildPosition(px,pz)
  if not pending then return end
  local bx,by,bz=Spring.Pos2BuildPos(-pending,px,Spring.GetGroundHeight(px,pz),pz,facing)
  if not bx or bx<0 or bz<0 or bx>=Game.mapSizeX or bz>=Game.mapSizeZ then return end
  local valid,feature=Spring.TestBuildOrder(-pending,bx,by,bz,facing)
  local covered,reason=extractorCoverage(UnitDefs[-pending],bx,bz)
  if covered==nil then valid=nil elseif not covered then valid=0 end
  return bx,by,bz,valid,feature,reason
end
local function blockedReason(bx,bz)
  local d=pending and UnitDefs[-pending]
  if not d then return 'No structure selected. Press B and choose a building.' end
  if not bx or not bz then return 'The building footprint reaches the map edge. Move farther inside the map or press V to find a site.' end
  local covered,reason=extractorCoverage(d,bx,bz)
  if not covered then return reason end
  local height=Spring.GetGroundHeight(bx,bz)
  if (d.minWaterDepth or 0)>0 then
    -- minWaterDepth is a positive depth below sea level.
    if -height<(d.minWaterDepth or 0) then return 'Water is too shallow for this building. Move to deeper water or press V.' end
  end
  if d.maxWaterDepth and -height>d.maxWaterDepth then return 'Water is too deep for this building. Move to land or shallower water; V searches nearby.' end
  if (d.minWaterDepth or 0)>0 and height>=0 then return 'This building needs water. Move offshore or press V.' end
  local _,ny
  if Spring.GetGroundNormal then _,ny=Spring.GetGroundNormal(bx,bz) end
  if ny and ny<0.8 then return 'Steep terrain may block this footprint. Try flatter ground, rotate with F, or press V.' end
  if d.needGeo then return 'This building requires a free geothermal vent. Use the Geothermal scanner, Home to focus a vent, or V to find an available one.' end
  local objects=Spring.GetUnitsInCylinder and Spring.GetUnitsInCylinder(bx,bz,math.max(d.xsize or 4,d.zsize or 4)*4) or {}
  for _,id in ipairs(objects) do if knownInLos(id) then return 'A unit or building is in the footprint. Move friendly mobile units, or press V for another site.' end end
  return 'The game rejects this footprint; it does not expose the exact cause. Try F to rotate, move clear of obstacles or terrain changes, or press V for a legal site.'
end
local function siteAssessment(d,valid,feature)
  if not valid or valid<=0 then return 'Invalid site. ' end
  local resource=''
  if d and (d.extractsMetal or 0)>0 then
    resource=(WG.resource_spot_finder and WG.resource_spot_finder.isMetalMap) and
      'Metal-map extraction is supported here. ' or 'Full metal-deposit coverage verified by BAR. '
  elseif d and d.needGeo then resource='Geothermal placement accepted by BAR. ' end
  if valid==1 then return 'Site obstructed by a mobile unit. It must move before construction. '..resource end
  if feature then return 'Site requires reclaiming an obstruction before construction. '..resource end
  return 'Valid site. Footprint accepted; builder travel is not verified. '..resource
end
local function resourcePosition(spot)
  local bx,by,bz,v,feature=buildPosition(spot.x,spot.z)
  if v and v>1 and not feature then return bx,by,bz,v end
  local fallback=v and v>0 and {bx,by,bz,v} or nil
  local finder=WG and WG.resource_spot_finder
  local d=pending and UnitDefs[-pending]
  if d and (d.extractsMetal or 0)>0 then
    local _,occupied=metalOccupancy(spot.x,spot.z)
    if occupied then return bx,by,bz,v end
  end
  if d and (d.extractsMetal or 0)>0 and finder and finder.GetBuildingPositions then
    local ok,positions=pcall(finder.GetBuildingPositions,spot,-pending,facing,true)
    if ok and type(positions)=='table' then
      local best,dist
      for i,pos in ipairs(positions) do
        if i>512 then break end
        local ax,ay,az,av,af=buildPosition(pos.x,pos.z)
        if av and av>1 and not af then
          local dd=(ax-spot.x)^2+(az-spot.z)^2
          if not dist or dd<dist then best={ax,ay,az,av};dist=dd end
        elseif av and av>0 and not fallback then fallback={ax,ay,az,av} end
      end
      if best then return unpack(best) end
    end
  end
  if fallback then return unpack(fallback) end
  return bx,by,bz,v
end
local function placement()
  centerView()
  if replayArrow and moveSpeechTimer<0.25 then return end
  moveSpeechTimer=0
  local bx,by,bz,valid,feature=buildPosition(x,z)
  local directions={'south','east','north','west'}
  say((valid and valid>0 and siteAssessment(UnitDefs[-pending],valid,feature) or (bx and valid==nil and 'Site validity unavailable. ' or 'Invalid site. ')..blockedReason(bx,bz)..' ')..terrainDescription(bx or x,bz or z)..'. Facing '..directions[facing+1]..'. '..(queueBuildMode and 'Enter adds to queue; Escape exits queue mode.' or 'Enter builds and closes; Shift Enter activates queue build; Escape cancels.'))
end
local function findSite()
  placementScannerTarget=nil
  if not pending then say('Choose a building first'); return end
  local d=UnitDefs[-pending]
  local finder=WG and WG.resource_spot_finder
  local spots=finder and d and ((d.extractsMetal or 0)>0 and finder.metalSpotsList or d.needGeo and finder.geoSpotsList)
  if type(spots)=='table' and #spots>0 then
    local best,distance
    for _,spot in ipairs(spots) do
      local bx,by,bz,v=resourcePosition(spot)
      local dist=bx and (bx-x)^2+(bz-z)^2
      if v and v>0 and (not distance or dist<distance) then best={bx,bz};distance=dist end
    end
    if best then x,z=best[1],best[2]; placement() else say('No available resource site found') end
    return
  end
  if d and d.needGeo then say('Geothermal spot list unavailable'); return end
  if d and (d.extractsMetal or 0)>0 and not (finder and finder.isMetalMap) then say('Metal spot list unavailable. Automatic extractor placement is unavailable on this map.');return end
  local bx,by,bz,v=buildPosition(x,z)
  if v and v>0 then x,z=bx,bz; placement(); return end
  -- Bounded search avoids freezing the game on maps with large blocked areas.
  for radius=16,512,16 do
    for dx=-radius,radius,16 do
      for _,dz in ipairs({-radius,radius}) do
        local ax,ay,az,av=buildPosition(x+dx,z+dz)
        if av and av>0 then x,z=ax,az;placement();return end
      end
    end
    for dz=-radius+16,radius-16,16 do
      for _,dx in ipairs({-radius,radius}) do
        local ax,ay,az,av=buildPosition(x+dx,z+dz)
        if av and av>0 then x,z=ax,az;placement();return end
      end
    end
  end
  say('No valid site within 512 map units. Move the cursor or select another building.')
end
local function builderLabel(builders,def)
  local names={}
  for _,id in ipairs(builders or {}) do
    if ownUnit(id) then
      local d=UnitDefs[Spring.GetUnitDefID(id) or -1]
      local canBuild=false
      for _,option in ipairs(d and d.buildOptions or {}) do if option==def then canBuild=true;break end end
      if d and (canBuild or d.isBuilder or d.isFactory or commander(d)) then names[#names+1]=unitName(id) end
    end
  end
  if #names==0 then return 'Selected builder' end
  return names[1]..(#names>1 and (' and '..(#names-1)..' other builders') or '')
end
local function supplyFeedback(d,withRates)
  if not (d and Spring.GetTeamResources) then return '' end
  local issues={}
  for _,resource in ipairs({'metal','energy'}) do
    local amount,_,pull,income=Spring.GetTeamResources(Spring.GetMyTeamID(),resource)
    local cost=d[resource..'Cost'] or 0
    if type(amount)=='number' and amount==amount and amount<cost then
      local text=resource..' available '..string.format('%.2f',amount)..', full cost '..string.format('%.2f',cost)
      if withRates and type(income)=='number' and type(pull)=='number' then
        text=text..', income '..string.format('%.2f',income)..', requested '..string.format('%.2f',pull)..' per second'
      end
      issues[#issues+1]=text
    end
  end
  return #issues>0 and (' Resource shortfall: '..table.concat(issues,'; ')..'. More resources may be needed before completion.') or ''
end
local function finishBuildOrder(title)
  if queueBuildMode then
    local count=0
    for _,r in ipairs(buildRequests) do
      if r.def==-pending and not r.started and not r.unverified and not (r.unit and completedUnits[r.unit]) then count=count+1 end
    end
    say(title..'. '..count..' queued.')
  else pending=nil;phase='map';buildIndex=0;leavePlacement() end
end
local function openBuildCategory(index)
  leavePlacement()
  placementScannerTarget=nil;queueBuildMode=false;announcedBuildCategories={}
  phase='browse';buildCategory=index;buildIndex=0;build(1)
end
local function place(queued)
  queued=queueBuildMode or queued
  if Spring.GetSpectatingState() then say('Spectators cannot build');return end
  local selected=Spring.GetSelectedUnits() or {}
  local d=selected[1] and UnitDefs[Spring.GetUnitDefID(selected[1]) or -1]
  if not pending or not d then say('Select a builder and choose a structure first');return end
  local available=false
  for _,c in ipairs(Spring.GetActiveCmdDescs() or {}) do if c.id==pending and not c.disabled then available=true end end
  if not available then pending=nil;phase='map';leavePlacement();say('The selected builder cannot build that structure now. Select a builder with the required build option, then press Z, X, C or V to choose again.');return end
  local target=placementScannerTarget
  if target and not d.isFactory then
    local building=UnitDefs[-pending]
    if (target.resource=='Metal' and (building.extractsMetal or 0)<=0) or (target.resource=='Geothermal' and not building.needGeo) then
      say('The selected building does not match this resource spot. Move the cursor to place it elsewhere.');return
    end
    for _,r in ipairs(buildRequests) do
      if r.spotX==target.x and r.spotZ==target.z and not r.unverified and not (r.unit and completedUnits[r.unit]) then
        say('This resource spot already has a queued build. Choose another spot.');return
      end
    end
    local bx,by,bz,valid=resourcePosition(target)
    if not valid or valid<=0 then
      say('Selected '..target.resource..' spot is not valid for this building. '..blockedReason(bx or target.x,bz or target.z)..' No order sent.');return
    end
    x,z=bx,bz;scannerFocused=target;centerView()
  end
  local tx,tz
  if not d.isFactory then local bx,_,bz=buildPosition(x,z);tx,tz=bx,bz end
  for _,r in ipairs(buildRequests) do
    if r.def==-pending and ((d.isFactory and r.factory) or (tx and r.x==tx and r.z==tz)) then
      local same=false
      for _,a in ipairs(selected) do for _,b in ipairs(r.builders) do if a==b then same=true end end end
      if same and not d.isFactory and not r.unverified then
        local active=false
        for _,b in ipairs(r.builders) do if r.unit and Spring.GetUnitIsBuilding and Spring.GetUnitIsBuilding(b)==r.unit then active=true end end
        say(r.started and active and 'Construction already in progress: '..r.title..'.' or r.started and 'An unfinished '..r.title..' already exists here. Select its builder and issue a repair or assist order to resume it.' or 'A build order for '..r.title..' at this site is already awaiting construction. No duplicate order sent.')
        if not queueBuildMode then pending=nil;phase='map';leavePlacement() end;return
      end
    end
  end
  local builderName=builderLabel(selected,-pending)
  local opts=queued and {'shift'} or {}
  if d.isFactory then
    local title=UnitDefs[-pending].translatedHumanName or UnitDefs[-pending].humanName or UnitDefs[-pending].name
    buildRequests[#buildRequests+1]={def=-pending,title=title,builders=selected,builderName=builderName,age=0,queued=queued,factory=true}
    local ok,result=pcall(Spring.GiveOrder,pending,{},opts)
    if not ok or result==false then table.remove(buildRequests);say('The game did not accept the production order.');return end
    finishBuildOrder(title);return
  end
  local bx,by,bz,v,feature=buildPosition(x,z)
  if not v or v<=0 then say((bx and v==nil and 'Site validity unavailable. ' or 'Invalid site. ')..blockedReason(bx,bz)..' No order sent.');return end
  buildRequests[#buildRequests+1]={def=-pending,x=bx,z=bz,spotX=target and target.x,spotZ=target and target.z,title=UnitDefs[-pending].translatedHumanName or UnitDefs[-pending].humanName or UnitDefs[-pending].name,builders=selected,builderName=builderName,age=0,queued=queued}
  local sent,result=pcall(Spring.GiveOrder,pending,{bx,by,bz,facing},opts)
  if not sent or result==false then
    table.remove(buildRequests)
    say('The game did not accept the build order. No construction was confirmed.')
    return
  end
  local title=UnitDefs[-pending].translatedHumanName or UnitDefs[-pending].humanName or UnitDefs[-pending].name
  finishBuildOrder(title)
end
buildFromScanner=function(target,queued)
  if Spring.GetSpectatingState() then say('Spectators cannot build.');return end
  local selected=Spring.GetSelectedUnits() or {}
  if #selected==0 then say('Select your commander or a constructor first, then press Enter on the deposit.');return end
  if target.resource=='Metal' then
    local occupancy,extractor=metalOccupancy(target.x,target.z)
    if extractor then say(occupancy..'. Choose another deposit to build a new extractor.');return end
  end
  local best,cost
  for _,c in ipairs(Spring.GetActiveCmdDescs() or {}) do
    local d=c.id and c.id<0 and UnitDefs[-c.id]
    if d and not c.disabled and ((target.resource=='Metal' and (d.extractsMetal or 0)>0) or (target.resource=='Geothermal' and d.needGeo)) then
      if not cost or (d.metalCost or 0)<cost then best=c.id;cost=d.metalCost or 0 end
    end
  end
  if not best then say('The selected unit has no available '..(target.resource=='Metal' and 'metal extractor' or 'geothermal plant')..' build option. Select a commander or suitable constructor and retry.');return end
  x,z=target.x,target.z;scannerFocused=target;centerView()
  pending=best;enterPlacement()
  if target.resource=='Metal' then
    local finder=WG and WG.resource_spot_finder
    local closest,dist
    for _,spot in ipairs(finder and finder.metalSpotsList or {}) do
      local dd=(spot.x-x)^2+(spot.z-z)^2
      if not dist or dd<dist then closest,dist=spot,dd end
    end
    if closest then local bx,_,bz,v=resourcePosition(closest);if v and v>0 then x,z=bx,bz end end
  end
  place(queued)
end
local function completeConstruction(id,def)
  if completedUnits[id] then return end
  completedUnits[id]=true;constructionWatch[id]=nil
  local d=UnitDefs[def]
  lastAlert=(d and (d.translatedHumanName or d.humanName or d.name) or 'Building')..' constructed.'
  if pref('completionAlerts',1)==1 then notice('EVENT',lastAlert) end
end
local function matchesRequest(r,id)
  if not ownUnit(id) or Spring.GetUnitDefID(id)~=r.def then return false end
  if r.factory then return id==r.unit end
  local ux,_,uz=Spring.GetUnitPosition(id)
  return ux and (ux-r.x)^2+(uz-r.z)^2<8^2
end
local function updateBuildRequests(dt)
  for i=#buildRequests,1,-1 do
    local r=buildRequests[i];r.age=r.age+dt
    local active,confirmed=false,false
    local queueUnknown=false
    local movementFailed=false
    local nearestDistance=nil
    r.activeBuilder=nil
    for _,builder in ipairs(r.builders) do
      if ownUnit(builder) and Spring.GetUnitDefID(builder) then
        local ux,uy,uz=Spring.GetUnitPosition(builder)
        if ux and r.x then
          local distance=math.floor(math.sqrt((ux-r.x)^2+(uz-r.z)^2))
          nearestDistance=not nearestDistance and distance or math.min(nearestDistance,distance)
        end
        local movement=Spring.GetUnitMoveTypeData and Spring.GetUnitMoveTypeData(builder)
        if movement and movement.progressState=='failed' then movementFailed=true end
        local building=Spring.GetUnitIsBuilding and Spring.GetUnitIsBuilding(builder)
        if building and ownUnit(building) and Spring.GetUnitDefID(building)==r.def then
          local claimed=false
          for _,other in ipairs(buildRequests) do if other~=r and other.unit==building then claimed=true;break end end
          if not claimed and (not r.unit or r.unit==building) and (r.factory or matchesRequest(r,building)) then r.unit=building;active=true;r.activeBuilder=builder end
        end
        local queue=Spring.GetUnitCommands and Spring.GetUnitCommands(builder,100)
        if r.factory and Spring.GetFactoryCommands then queue=Spring.GetFactoryCommands(builder,100) end
        if type(queue)~='table' or #queue>=100 then queueUnknown=true end
        for _,cmd in ipairs(type(queue)=='table' and queue or {}) do
          local params=cmd.params or {}
          if cmd.id==-r.def and (r.factory or (params[1] and params[3] and math.abs(params[1]-r.x)<8 and math.abs(params[3]-r.z)<8)) then confirmed=true end
        end
      end
    end
    -- Queue entries can disappear or become repair commands before UnitCreated arrives.
    if not r.unit and not r.factory and Spring.GetUnitsInCylinder then
      for _,id in ipairs(Spring.GetUnitsInCylinder(r.x,r.z,16) or {}) do
        if matchesRequest(r,id) then r.unit=id;break end
      end
    end
    local progress
    if r.unit and ownUnit(r.unit) and Spring.GetUnitDefID(r.unit) then
      local _,_,_,_,p=Spring.GetUnitHealth(r.unit);progress=p
    end
    if confirmed or active or progress or queueUnknown then r.missingAge=0 else r.missingAge=(r.missingAge or 0)+dt end
    if progress and progress>=1 then
      completeConstruction(r.unit,r.def);table.remove(buildRequests,i)
    elseif progress and progress>0 and not r.started then
      r.started=true
      if not constructionStarted[r.unit] then
        constructionStarted[r.unit]=true;constructionWatch[r.unit]=nil
        notice('EVENT','Constructing '..r.title..'.')
      end
    elseif confirmed then
      r.confirmed=true;r.unverified=nil;r.unverifiedAt=nil
    elseif r.unit and not Spring.GetUnitDefID(r.unit) then
      table.remove(buildRequests,i)
    elseif not r.unit and r.confirmed and (r.missingAge or 0)>=5 and not r.unverified then
      r.unverified=true;r.unverifiedAt=r.age
    elseif r.unverified and not r.unit and r.age-r.unverifiedAt>=120 then
      table.remove(buildRequests,i)
    elseif r.age>120 and not r.unit and not r.confirmed then table.remove(buildRequests,i) end
  end
end
local function updateConstructionWatch()
  for id,def in pairs(constructionWatch) do
    if not ownUnit(id) or not Spring.GetUnitDefID(id) then constructionWatch[id]=nil
    else
      local _,_,_,_,progress=Spring.GetUnitHealth(id)
      if progress and progress>0 and progress<1 then
        if not constructionStarted[id] then
          constructionStarted[id]=true
          local d=UnitDefs[def]
          notice('EVENT','Constructing '..(d and (d.translatedHumanName or d.humanName or d.name) or 'unit')..'.')
        end
        constructionWatch[id]=nil
      elseif progress and progress>=1 then completeConstruction(id,def) end
    end
  end
end
local function order(command)
  if Spring.GetSpectatingState() then say('Spectators cannot issue orders'); return end
  local selected=Spring.GetSelectedUnits() or {}
  if #selected==0 then say('Select a unit first'); return end
  Spring.GiveOrder(command,{x,Spring.GetGroundHeight(x,z),z},{})
end
local function playerID()
  return Spring.GetMyPlayerID and Spring.GetMyPlayerID() or Spring.GetLocalPlayerID()
end
local function startState()
  return Spring.GetGameRulesParam and Spring.GetGameRulesParam('player_'..playerID()..'_readyState')
end
local function startBounds()
  local ally=Spring.GetMyAllyTeamID()
  local a,b,c,d=Spring.GetAllyTeamStartBox(ally)
  if not a or a>=c or b>=d then return 0,0,Game.mapSizeX,Game.mapSizeZ end
  return a,b,c,d
end
local function startValidity(px,pz)
  local x,z=px or x,pz or z
  local a,b,c,d=startBounds()
  if x<=a+1 or x>=c-1 or z<=b+1 or z>=d-1 then return false,'outside your starting area' end
  local height=Spring.GetGroundHeight(x,z)
  local unit=Spring.GetTeamRulesParam and tonumber(Spring.GetTeamRulesParam(Spring.GetMyTeamID(),'startUnit'))
  -- TestMoveOrder returns false outside LOS, even for traversable terrain.
  -- Before spawning there may be no LOS anywhere; false is not a terrain verdict.
  local inLos=Spring.IsPosInLos and Spring.IsPosInLos(x,height,z,Spring.GetMyAllyTeamID())
  if unit and Spring.TestMoveOrder and inLos then
    if not Spring.TestMoveOrder(unit,x,height,z) then return false,'terrain cannot support your commander' end
  elseif Spring.GetGroundNormal then
    local _,ny=Spring.GetGroundNormal(x,z)
    if ny and ny<0.65 then return false,'terrain too steep' end
  end
  if Spring.GetTeamList and Spring.GetTeamStartPosition then
    local distance=Spring.GetGameRulesParam and Spring.GetGameRulesParam('tooCloseToSpawn') or 350
    for _,team in ipairs(Spring.GetTeamList(Spring.GetMyAllyTeamID()) or {}) do
      if team~=Spring.GetMyTeamID() then
        local sx,_,sz=Spring.GetTeamStartPosition(team)
        if sx and sz and sx>0 and sz>0 and (x-sx)^2+(z-sz)^2<=distance^2 then return false,'too close to another starting marker' end
      end
    end
  end
  return true,'valid candidate'
end
-- Pregame LOS is a terrain estimate, never a claim of engine-confirmed visibility.
local function startVision()
  local id=Spring.GetTeamRulesParam and tonumber(Spring.GetTeamRulesParam(Spring.GetMyTeamID(),'startUnit'))
  local def=id and UnitDefs[id]
  local radius=def and tonumber(def.sightDistance or def.losRadius)
  local height=def and tonumber(def.sightEmitHeight or def.losHeight)
  if not radius or radius<=0 or not height then return id,nil,nil end
  return id,radius,height
end
local function visionText(p)
  if p.metalMap then return ' Continuous metal map; no discrete metal spots.' end
  if p.metal==nil then return ' Starting vision estimate unavailable until commander and metal data are known.' end
  return ' Estimated '..p.metal..' metal spots visible from spawn, within commander sight range '..math.floor(p.radius)..'. Terrain can block sight; allied vision and spawn adjustments may change this.'
end
local function estimateMetal(p,spots,radius,height)
  if not radius or not spots then return nil end
  local eye=Spring.GetGroundHeight(p.x,p.z)+height
  local count=0
  for _,spot in ipairs(spots) do
    coroutine.yield()
    local dx,dz=spot.x-p.x,spot.z-p.z
    local distance=math.sqrt(dx*dx+dz*dz)
    if distance<=radius then
      local target=Spring.GetGroundHeight(spot.x,spot.z)
      local visible=true
      local samples=math.max(1,math.ceil(distance/16))
      for i=1,samples-1 do
        coroutine.yield()
        local t=i/samples
        if Spring.GetGroundHeight(p.x+dx*t,p.z+dz*t)>eye+(target-eye)*t then visible=false;break end
      end
      if visible then count=count+1 end
    end
  end
  return count
end
local function speakGrid(prefix)
  centerView()
  if replayArrow and moveSpeechTimer<0.25 then return end
  moveSpeechTimer=0
  local ok,reason=startValidity()
  local detail=''
  for _,p in ipairs(recommendations) do
    if p.x==x and p.z==z then
      local id,radius,height=startVision()
      if id==p.unit and radius==p.radius and height==p.eyeHeight then detail=visionText(p)
      else detail=' Starting commander changed. Control up or down refreshes recommendations.' end
      break
    end
  end
  say((prefix or '')..terrainDescription(x,z)..'. '..reason..metalAtCursor()..detail)
end
local function beginRecommendations()
  local a,b,c,d=startBounds()
  local id,radius,height=startVision()
  local finder=WG and WG.resource_spot_finder
  local spots=finder and finder.metalSpotsList
  local job={valid={},unit=id,radius=radius,height=height,spots=spots,
    metalMap=finder and finder.isMetalMap,bounds={a,b,c,d}}
  recommendations={};recommendationIndex=0
  -- No scan runs during Initialize. Work starts only on a recommendation request.
  job.worker=coroutine.create(function()
    local points,seen={},{}
    local function add(px,pz)
      if #points>=192 or px<=a+1 or px>=c-1 or pz<=b+1 or pz>=d-1 then return end
      local key=px..':'..pz
      if not seen[key] then seen[key]=true;points[#points+1]={x=px,z=pz} end
    end
    for row=0,6 do for col=0,6 do
      coroutine.yield()
      add(math.max(a+2,math.min(c-2,(math.floor((a+(c-a)*(col+0.5)/7)/step)+0.5)*step)),
          math.max(b+2,math.min(d-2,(math.floor((b+(d-b)*(row+0.5)/7)/step)+0.5)*step)))
    end end
    -- Linear resource candidates replace the previous quadratic pair search.
    for _,spot in ipairs(spots or {}) do
      coroutine.yield()
      add(spot.x+96,spot.z);add(spot.x-96,spot.z)
      if #points>=192 then break end
    end
    for _,p in ipairs(points) do
      coroutine.yield()
      if startValidity(p.x,p.z) then
        p.unit=id;p.eyeHeight=height;p.radius=radius;p.metalMap=job.metalMap
        p.metal=not job.metalMap and estimateMetal(p,spots,radius,height) or nil
        p.score=(p.x-(a+c)/2)^2+(p.z-(b+d)/2)^2
        job.valid[#job.valid+1]=p
      end
    end
  end)
  recommendationJob=job
end
local function recommendationsChanged(job)
  if not job then return false end
  local id,radius,height=startVision()
  local finder=WG and WG.resource_spot_finder
  local a,b,c,d=startBounds()
  return id~=job.unit or radius~=job.radius or height~=job.height
    or (finder and finder.metalSpotsList)~=job.spots
    or (finder and finder.isMetalMap)~=job.metalMap
    or a~=job.bounds[1] or b~=job.bounds[2] or c~=job.bounds[3] or d~=job.bounds[4]
end
local recommendationContext
local function jumpRecommendation(delta)
  if recommendationsChanged(recommendationContext) then recommendations={};recommendationContext=nil;beginRecommendations() end
  if #recommendations==0 then
    if not recommendationJob then beginRecommendations() end
    recommendationJump=delta;say('Finding valid starting locations');return
  end
  for _=1,#recommendations do
    if recommendationIndex==0 then recommendationIndex=delta<0 and #recommendations or 1
    else recommendationIndex=(recommendationIndex-1+delta)%#recommendations+1 end
    local p=recommendations[recommendationIndex]
    if startValidity(p.x,p.z) then
      x,z=p.x,p.z;startFocus='grid'
      speakGrid('Recommendation '..recommendationIndex..' of '..#recommendations..'. ')
      return
    end
  end
  recommendations={};beginRecommendations();recommendationJump=delta
  say('Starting locations changed. Finding new valid locations')
end
local function updateRecommendations()
  local job=recommendationJob
  if not job then return end
  if recommendationsChanged(job) then beginRecommendations();return end
  -- At most 128 small work units per frame, including each terrain ray sample.
  for _=1,128 do
    local ok=coroutine.resume(job.worker)
    if not ok then
      recommendationJob=nil;recommendationJump=nil
      say('Starting location search unavailable. Use arrows to choose a location.');return
    end
    if coroutine.status(job.worker)=='dead' then
      table.sort(job.valid,function(a,b)
        local am,bm=a.metal or -1,b.metal or -1
        if am~=bm then return am>bm end
        if a.score~=b.score then return a.score<b.score end
        return a.z==b.z and a.x<b.x or a.z<b.z
      end)
      for _,candidate in ipairs(job.valid) do
        local separated=true
        for _,other in ipairs(recommendations) do
          if (candidate.x-other.x)^2+(candidate.z-other.z)^2<(step*1.5)^2 then separated=false;break end
        end
        if separated then recommendations[#recommendations+1]=candidate end
        if #recommendations>=8 then break end
      end
      recommendationContext=job;recommendationJob=nil
      local delta=recommendationJump;recommendationJump=nil
      if delta then
        if #recommendations>0 then jumpRecommendation(delta)
        else say('The sampled cells did not produce a verified recommendation. This does not mean there are no starting locations. Use arrows or Minus to explore more cells.') end
      end
      return
    end
  end
end
local function hasMarker()
  local state=startState()
  local sx,_,sz=Spring.GetTeamStartPosition(Spring.GetMyTeamID())
  if not sx or not sz or sx<=0 or sz<=0 then markerAccepted=false;return false end
  return markerAccepted or state==4 or state==1 or state==2
end
local function startKey(name,mods,repeatKey)
  if name=='tab' then
    startFocus=startFocus=='grid' and 'ready' or 'grid'
    if startFocus=='grid' then speakGrid('Starting grid. ')
    else say(hasMarker() and 'Ready. Press Enter to ready up.' or 'Ready unavailable. Place your starting marker first. Tab returns to the grid.') end
    return true
  end
  if name=='h' then say('Starting location. Arrows move on the grid. Control down or control up jumps between recommended valid locations. Each cell is '..step..' map units. Enter places your marker. Tab moves to Ready; Enter readies up. P repeats the cell. Home returns to the center of your starting area. Plus or minus changes grid size. The game confirms marker placement.');return true end
  if name=='return' or name=='enter' then
    if repeatKey then return true end
    if startFocus=='ready' then
      if readyRequest then say('Waiting for Ready confirmation');return true end
      if startState()==1 or startState()==2 then say('Already ready. Waiting for game start.');return true end
      if not hasMarker() then say('Choose a starting location first');return true end
      Spring.SendLuaRulesMsg('ready_to_start_game')
      Spring.SendLuaRulesMsg('locking_in_place')
      readyRequest=true;readyTimer=0;say('Ready requested')
    else
      if startRequest and math.abs(startRequest.x-x)<1 and math.abs(startRequest.z-z)<1 then say('Waiting for starting marker confirmation');return true end
      if Spring.GetGameRulesParam and Spring.GetGameRulesParam('player_'..playerID()..'_lockState')==1 then say('Your starting marker is locked because you are ready');return true end
      local valid,reason=startValidity()
      if not valid then say('Cannot place: '..reason);return true end
      if not Spring.RequestStartPosition then say('This engine does not expose keyboard start placement');return true end
      Spring.RequestStartPosition(x,Spring.GetGroundHeight(x,z),z,false)
      startRequest={x=x,z=z,age=0};say('Placing starting marker. '..terrainDescription(x,z))
    end
    return true
  end
  if startFocus~='grid' then
    if name=='escape' then startFocus='grid';speakGrid('Starting area. ');return true end
    if name=='left' or name=='right' or name=='up' or name=='down' then say('Ready selected. Tab returns to the starting area.');return true end
    return false
  end
  if name=='left' or name=='right' or name=='up' or name=='down' then
    local col=math.floor(x/step);local row=math.floor(z/step)
    col=col+(name=='right' and 1 or name=='left' and -1 or 0)
    row=row+(name=='down' and 1 or name=='up' and -1 or 0)
    col=math.max(0,math.min(math.ceil(Game.mapSizeX/step)-1,col))
    row=math.max(0,math.min(math.ceil(Game.mapSizeZ/step)-1,row))
    x=math.min(Game.mapSizeX-2,(col+0.5)*step);z=math.min(Game.mapSizeZ-2,(row+0.5)*step)
    speakGrid();return true
  elseif name=='home' then local a,b,c,d=startBounds();x,z=(a+c)/2,(b+d)/2;speakGrid();return true
  elseif name=='plus' or name=='equal' or name=='equals' then step=math.min(512,step*2);recommendations={};recommendationJob=nil;recommendationJump=nil;speakGrid('Grid '..step..'. ');return true
  elseif name=='minus' then step=math.max(16,step/2);recommendations={};recommendationJob=nil;recommendationJump=nil;speakGrid('Grid '..step..'. ');return true
  elseif name=='p' then speakGrid();return true end
  return false
end
local function enterStartGrid()
    starting=true
    local a,b,c,d=startBounds();x,z=(a+c)/2,(b+d)/2
    recommendations={};recommendationJob=nil;recommendationJump=nil
    speakGrid('Choose starting location. Arrows move. Control up or down recommends a location. Enter places marker. Tab moves to Ready. ')
end
function widget:Initialize()
  if Spring.GetGameFrame()>0 then scannerOrigin() end
  ensureResourceBinding(true)
  claimActions(true)
  launchAudio()
  step=pref('cursorStep',128)
  x,z=Game.mapSizeX/2,Game.mapSizeZ/2
  starting=tonumber(Game.startPosType)==2 and Spring.GetGameFrame()<=0 and not Spring.GetSpectatingState()
  if starting then enterStartGrid()
  else say('Keyboard gameplay ready. Tab selects your commander. Z, X, C or V open the build list. H for help. F1 opens settings; F2 reads resources.') end
end
function widget:Update(dt)
  if accessSettings and accessSettings.update then accessSettings:update() end
  dt=dt or 0
  resourceRequestTimer=resourceRequestTimer+dt
  if resourceRequestTimer>=0.1 then resourceRequestTimer=0;pollResourceRequest() end
  scannerKeyTimer=scannerKeyTimer+dt
  buildPoll=buildPoll+dt
  if buildPoll>=0.2 then updateBuildRequests(buildPoll);updateConstructionWatch();buildPoll=0 end
  resourceBindingTimer=resourceBindingTimer+dt
  if resourceBindingTimer>=1 then resourceBindingTimer=0;ensureResourceBinding(false) end
  moveSpeechTimer=moveSpeechTimer+dt
  if centerMouseTime>0 then
    centerMouseTime=centerMouseTime-dt
    if Spring.WarpMouse and Spring.GetViewGeometry then local w,h=Spring.GetViewGeometry();Spring.WarpMouse(math.floor(w/2),math.floor(h/2)) end
  end
  if heldArrow then
    if Spring.GetKeyState and not Spring.GetKeyState(heldArrow.key) then self:KeyRelease(heldArrow.key)
    elseif (Spring.IsUserWriting and Spring.IsUserWriting()) or (accessSettings and accessSettings:isOpen()) or (gameSettings and gameSettings:isOpen()) then heldArrow=nil
    else
      heldDelay=heldDelay-dt
      if heldDelay<=0 then
        heldDelay=0.09;replayArrow=true
        self:KeyPress(heldArrow.key,heldArrow.mods,true)
        replayArrow=false
      end
    end
  end
  if not starting and scannerIndex>0 and Spring.GetGameFrame()>0 then
    liveTimer=liveTimer+(dt or 0)
    if scannerUrgent or liveTimer>=pref('liveInterval',100)/1000 then scannerUrgent=false;scannerLiveUpdate();liveTimer=0 end
  end
  if not starting and Spring.GetGameFrame()>0 and not Spring.GetSpectatingState() then
    checkEconomy(dt)
    flushEnemySightings()
  end
  if not starting then
    if Spring.GetGameFrame()<=0 and tonumber(Game.startPosType)==2 and not Spring.GetSpectatingState() then enterStartGrid() else return end
  end
  if Spring.GetGameFrame()>0 then starting=false;recommendationJob=nil;recommendationJump=nil;recommendations={};recommendationContext=nil;phase='map';say('Game started. Tab selects your commander.');return end
  updateRecommendations()
  startTimer=startTimer+(dt or 0);if startTimer<0.25 then return end
  local passed=startTimer;startTimer=0
  if startRequest then
    startRequest.age=startRequest.age+passed
    local sx,_,sz=Spring.GetTeamStartPosition(Spring.GetMyTeamID())
    if sx and sz and math.abs(sx-startRequest.x)<8 and math.abs(sz-startRequest.z)<8 and startState()~=0 then
      markerAccepted=true;startRequest=nil
      if pref('autoReadyFocus',0)==1 then startFocus='ready';say('Starting marker placed. Ready selected. Enter readies up.')
      else say('Starting marker placed. Tab to Ready, then Enter.') end
    elseif startRequest.age>2 then startRequest=nil;say('Marker not confirmed. Your draft turn may not be active, or the game rejected this location. Choose another cell or wait and retry.') end
  end
  if readyRequest then
    readyTimer=readyTimer+passed
    local state=startState()
    if state==1 or state==2 then readyRequest=false;say('Ready confirmed. Waiting for game start.')
    elseif readyTimer>2 then readyRequest=false;say('Ready not confirmed yet. Check that your starting marker was accepted, then retry.') end
  end
end
function widget:KeyPress(key,mods,isRepeat)
  if key==293 or key==1073741893 or (Spring.GetKeySymbol(key) or ''):lower()=='f12' then return false end
  if (key==283 or key==1073741883 or (Spring.GetKeySymbol(key) or ''):lower()=='f2') and not mods.ctrl and not mods.alt and not mods.meta then
    if not isRepeat then resources(true) end;return true
  end
  if Spring.IsGUIHidden and Spring.IsGUIHidden() then return false end
  local name=(Spring.GetKeySymbol(key) or ''):lower()
  local chord=mods.ctrl and mods.alt
  if gameSettings and gameSettings:handle(name,mods,isRepeat) then heldArrow=nil;return true end
  local arrow=name=='left' or name=='right' or name=='up' or name=='down'
  if arrow and isRepeat and heldArrow and not replayArrow then return true end
  if not arrow and not isRepeat then heldArrow=nil end
  if arrow and Spring.GetKeyState and not isRepeat and phase~='browse' and not mods.ctrl and not mods.alt and not mods.meta and not (Spring.IsUserWriting and Spring.IsUserWriting()) and not (accessSettings and accessSettings:isOpen()) then
    heldArrow={key=key,mods={ctrl=false,alt=false,shift=mods.shift,meta=false}};heldDelay=0.25;heldMoved=false
  end
  if accessSettings then
    local oldStep=pref('cursorStep',128)
    if accessSettings:handle(name,mods,isRepeat) then
      if pref('cursorStep',128)~=oldStep then step=pref('cursorStep',128);if starting then beginRecommendations() end end
      return true
    end
  end
  if not mods.ctrl and not mods.alt and not mods.meta and name:match('^f%d+$') then
    if not isRepeat and importantKey(name) then return true end
  end
  if starting and (accessible or chord) then
    if Spring.IsUserWriting and Spring.IsUserWriting() then return false end
    if mods.ctrl and not mods.alt and not mods.meta and (name=='up' or name=='down') then
      if not isRepeat then jumpRecommendation(name=='down' and 1 or -1) end
      return true
    end
    if not (mods.ctrl or mods.alt or mods.meta) or chord then return startKey(name,mods,isRepeat) end
  end
  if not chord then
    if not accessible then return false end
    if Spring.IsUserWriting and Spring.IsUserWriting() then return false end
    local pageUp=name=='pageup' or name=='page_up' or name=='prior'
    local pageDown=name=='pagedown' or name=='page_down' or name=='next'
    if not starting and (pageUp or pageDown) and not mods.alt and not mods.meta then
      if not isRepeat or scannerKeyTimer>=0.18 then scannerKeyTimer=0;scannerCycle(pageDown and 1 or -1,mods.ctrl) end
      return true
    end
    if mods.ctrl or mods.alt or mods.meta then return false end
    if name=='escape' and phase~='map' then announcedBuildCategories={};placementScannerTarget=nil;queueBuildMode=false;phase='map';pending=nil;buildIndex=0;leavePlacement();if Spring.SetActiveCommand then Spring.SetActiveCommand(0) end;say('Build mode closed');return true end
    if categoryKeys[name] then if not isRepeat then openBuildCategory(categoryKeys[name]) end;return true end
    if phase=='browse' then
      -- Lists are fixed per category key; sideways arrows only repeat the current item.
      if name=='left' or name=='right' then if not isRepeat then build(0) end;return true end
      if name=='up' or name=='down' then build(name=='up' and -1 or 1);return true end
      if name=='return' or name=='enter' then
        if isRepeat then return true end
        if pending then
          announcedBuildCategories={};enterPlacement()
          local first=(Spring.GetSelectedUnits() or {})[1]
          local selectedDef=first and UnitDefs[Spring.GetUnitDefID(first) or -1]
          if selectedDef and selectedDef.isFactory then say('Factory production. Enter queues this unit. Escape returns to map.') else findSite() end
        end
        return true
      end
    end
    if phase=='place' then
      -- Square brackets rotate like BAR's buildfacing keys; F remains as before.
      if name=='f' or name=='[' or name=='leftbracket' then facing=(facing+1)%4;placement();return true end
      if name==']' or name=='rightbracket' then facing=(facing+3)%4;placement();return true end
      if name=='j' then findSite();return true end
      if name=='return' or name=='enter' then
        if not isRepeat then
          if mods.shift then queueBuildMode=not queueBuildMode;say(queueBuildMode and 'Queue build activated.' or 'Queue build deactivated.')
          else place(queueBuildMode) end
        end
        return true
      end
    end
    if name=='home' then scannerHome();return true end
    if phase=='map' and (name=='return' or name=='enter') then if not isRepeat then selectScannerObject(mods.shift) end;return true end
    local allowed={h=true,tab=true,r=true,s=true,left=true,right=true,up=true,down=true,p=true,plus=true,equal=true,equals=true,minus=true,m=true,a=true,g=true,n=true,l=true,t=true,i=true,['.']=true,period=true,[',']=true,comma=true}
    if not allowed[name] then return false end
  end
  if name=='h' then
    say('Building uses the game grid keys: Z economy, X combat, C utility, V production. Each key opens its own list; up and down choose a build option in it. B keeps its game function. Enter selects it and finds a site. In placement, arrows move, J jumps to the nearest legal site, left and right brackets rotate, Enter builds and closes, Shift Enter activates queue build mode, Escape cancels. Control Page Up or Down changes map scanner category; Page Up or Down changes object, nearest to farthest from your main base. Categories are Metal, Buildings, Units, and Other. Home focuses it; Enter selects your own unit. Arrows describe the terrain or object under the current cursor. Tab selects your commander; period and comma cycle your units; L selects units near the cursor. M move, A attack ground, G stop. F1 opens settings. F2 or R reads resources; S selection; T game time; N visible enemies near the cursor; I repeats the last alert. Alerts for chat, sighted enemies, idle builders and economy stalls can be switched off in settings.')
  elseif name=='r' then resources()
  elseif name=='t' then gameTime()
  elseif name=='i' then say(lastAlert)
  elseif name=='s' then selection()
  elseif name=='tab' then selectUnit(1,true)
  elseif name=='.' or name=='period' then selectUnit(1,false)
  elseif name==',' or name=='comma' then selectUnit(-1,false)
  elseif name=='left' or name=='right' or name=='up' or name=='down' then
    placementScannerTarget=nil
    syncCursorToCamera()
    scannerFocused=nil
    x=math.max(0,math.min(Game.mapSizeX-1,x+(name=='right' and step or name=='left' and -step or 0)))
    z=math.max(0,math.min(Game.mapSizeZ-1,z+(name=='down' and step or name=='up' and -step or 0)))
    centerView()
    if phase=='place' then placement() else location() end
  elseif name=='p' then location()
  elseif name=='plus' or name=='equal' or name=='equals' then step=math.min(2048,step*2); location()
  elseif name=='minus' then step=math.max(16,step/2); location()
  elseif name=='return' or name=='enter' then
    if isRepeat then return true end
    place(mods.shift)
  elseif name=='m' then if not isRepeat then order(CMD.MOVE); say('Move order requested') end
  elseif name=='a' then if not isRepeat then order(CMD.ATTACK); say('Attack ground order requested') end
  elseif name=='g' then
    if not isRepeat and not Spring.GetSpectatingState() then Spring.GiveOrder(CMD.STOP,{},{}); say('Stop order requested') end
  elseif name=='l' then
    local nearby=Spring.GetUnitsInCylinder(x,z,step,Spring.GetMyTeamID()) or {}
    Spring.SelectUnitArray(nearby); pending=nil; selection()
  elseif name=='n' then
    local enemies={}
    for _,id in ipairs(Spring.GetAllUnits and Spring.GetAllUnits() or {}) do
      local team=Spring.GetUnitTeam and Spring.GetUnitTeam(id)
      local enemy=team and Spring.AreTeamsAllied and not Spring.AreTeamsAllied(team,Spring.GetMyTeamID())
      if enemy and knownInLos(id) then
        local ux,_,uz=Spring.GetUnitPosition(id)
        if ux and (ux-x)^2+(uz-z)^2<=(step*2)^2 then enemies[#enemies+1]=unitName(id) end
      end
    end
    say(#enemies..' visible enemy units within '..(step*2)..' of cursor. '..table.concat(enemies,', '):sub(1,500))
  else return false end
  return true
end
function widget:KeyRelease(key)
  if heldArrow and heldArrow.key==key then
    heldArrow=nil
    if heldMoved then
      heldMoved=false
      if starting then speakGrid() elseif phase=='place' then placement() else location() end
    end
    return true
  end
  return false
end
function widget:UnitFinished(id,def,team)
  markScannerChanged(id)
  if team==Spring.GetMyTeamID() then completeConstruction(id,def) end
end
function widget:UnitDamaged(id,def,team)
  if team==Spring.GetMyTeamID() then
    local frame=Spring.GetGameFrame()
    lastAlert='Your '..unitName(id)..' is under attack'
    if frame-lastDamage>150 and pref('damageAlerts',1)==1 then notice('EVENT',lastAlert); lastDamage=frame end
  end
end
function widget:UnitCreated(id,def,team,builder)
  local unused
  if not mainBaseX and team==Spring.GetMyTeamID() and Spring.GetGameFrame()<=1 and UnitDefs[def] and commander(UnitDefs[def]) then mainBaseX,unused,mainBaseZ=Spring.GetUnitPosition(id) end
  markScannerChanged(id)
  if team~=Spring.GetMyTeamID() then return end
  completedUnits[id]=nil;constructionStarted[id]=nil
  constructionBuilderNames[id]=builder and ownUnit(builder) and Spring.GetUnitDefID(builder) and unitName(builder) or nil
  local d=UnitDefs[def]
  if d then constructionWatch[id]=def end
  local ux,_,uz=Spring.GetUnitPosition(id)
  for _,r in ipairs(buildRequests) do
    if r.def==def and not r.unit then
      if not r.factory and ux and (ux-r.x)^2+(uz-r.z)^2<8^2 then r.unit=id
      elseif r.factory then for _,b in ipairs(r.builders) do if b==builder then r.unit=id;break end end end
      if r.unit==id then break end
    end
  end
end
function widget:UnitIdle(id,def,team)
  markScannerChanged(id)
  if team~=Spring.GetMyTeamID() or pref('idleAlerts',1)~=1 then return end
  local frame=Spring.GetGameFrame()
  -- Spawn-time idleness is covered by the game-start message.
  if frame<150 then return end
  local d=UnitDefs[def or Spring.GetUnitDefID(id) or -1]
  if not d or d.isFactory or not (d.isBuilder or commander(d)) then return end
  if (d.speed or 0)<=0 and not d.canMove then return end
  if frame-lastIdleAlert<90 or (idleAlerts[id] and frame-idleAlerts[id]<600) then return end
  lastIdleAlert=frame;idleAlerts[id]=frame
  lastAlert=unitName(id)..' is idle';notice('EVENT',lastAlert)
end
function widget:UnitEnteredLos(id,team)
  markScannerChanged(id)
  if pref('enemyAlerts',1)~=1 or Spring.GetGameFrame()<=0 or Spring.GetSpectatingState() then return end
  local mine=Spring.GetMyTeamID()
  if team==nil or team==mine or (Spring.AreTeamsAllied and Spring.AreTeamsAllied(team,mine)) then return end
  local frame=Spring.GetGameFrame()
  -- Units flickering at the edge of sight are not repeated for thirty seconds.
  if enemySeen[id] and frame-enemySeen[id]<900 then return end
  enemySeen[id]=frame
  local ux,_,uz=Spring.GetUnitPosition(id)
  if not ux then return end
  enemySightings[#enemySightings+1]={id=id,x=ux,z=uz,name=unitName(id)}
end
-- Spoken chat: public <name>, ally [name], spectator (name) and map markers.
function widget:AddConsoleLine(line)
  if type(line)~='string' or pref('chatAlerts',1)~=1 then return end
  if line:find('[BAR_NVDA',1,true)==1 then return end
  local channel=''
  local name,text=line:match('^<([^>]+)> (.+)$')
  if not name then name,text=line:match('^%[([^%]]+)%] (.+)$');if name then channel='Ally ' end end
  if not name then name,text=line:match('^%(([^%)]+)%) (.+)$');if name then channel='Spectator ' end end
  if not name then
    name,text=line:match('^(.-) added point: ?(.*)$')
    if name then channel='Map marker from ';if text=='' then text='unlabelled' end end
  end
  if not name or not text then return end
  text=text:gsub('^Allies: ',''):gsub('^Spectators: ','')
  if myPlayerName==nil and Spring.GetPlayerInfo then
    local id=playerID()
    myPlayerName=id and Spring.GetPlayerInfo(id,false) or false
  end
  if myPlayerName and name==myPlayerName then return end
  lastAlert=channel..name..': '..text
  notice('EVENT',lastAlert)
end
function widget:UnitCommand(id) markScannerChanged(id) end
function widget:UnitCmdDone(id) markScannerChanged(id) end
function widget:UnitGiven(id) markScannerChanged(id) end
function widget:UnitTaken(id) markScannerChanged(id) end
function widget:UnitDestroyed(id,def,team)
  constructionWatch[id]=nil;constructionStarted[id]=nil;completedUnits[id]=nil;constructionBuilderNames[id]=nil
  idleAlerts[id]=nil;enemySeen[id]=nil
  markScannerChanged(id)
  if team==Spring.GetMyTeamID() then
    local d=UnitDefs[def]
    lastAlert=(d and (d.translatedHumanName or d.humanName or d.name) or 'Your unit')..' destroyed'
    if pref('damageAlerts',1)==1 then notice('EVENT',lastAlert) end
  end
end
function widget:UnitLeftLos(id) markScannerChanged(id) end
function widget:Shutdown()
  if widgetHandler and widgetHandler.RemoveAction then widgetHandler:RemoveAction('bar_nvda_resources','p') end
  claimActions(false)
  if Spring.SendCommands then
    Spring.SendCommands('unbind f2 bar_nvda_resources')
    for signature in pairs(savedResourceBindings) do Spring.SendCommands('bind '..signature) end
  end
end
function widget:GameOver(winners)
  local mine=Spring.GetMyAllyTeamID and Spring.GetMyAllyTeamID()
  if type(winners)~='table' or #winners==0 or mine==nil or Spring.GetSpectatingState() then say('Game over');return end
  for _,ally in ipairs(winners) do if ally==mine then say('Game over. Your team won.');return end end
  say('Game over. Your team lost.')
end
function widget:SelectionChanged() placementScannerTarget=nil;queueBuildMode=false;announcedBuildCategories={};pending=nil; buildIndex=0;phase='map';leavePlacement() end
