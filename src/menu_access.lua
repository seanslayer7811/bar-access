-- Structured spoken navigation for Chobby. Does not change battle settings itself.
function widget:GetInfo()
  return {name='BAR NVDA Menu Access',desc='Structured spoken menus',author='Local accessibility project',before={'all'},layer=-100000,enabled=true}
end
local current,controls,sections,meta=nil,{},{},{}
local context,section='Main menu',nil
local keyboardMode=true
local elapsed,lastSpoken,lastObserved=0,'',nil
local announceChange=true
local lastContext=''
local launchAudioPending=true
local accessSettings=nil
local scanCached=false
local installedMaps,choices=nil,nil
local lastPopup=nil
local loginStatusScope,loginStatusText=nil,nil
local function pref(key,default) return accessSettings and accessSettings:get(key,default) or default end
local function clean(s)
  local t=tostring(s or ''):gsub('\255...',''):gsub('\\[bBnNrR]',' '):gsub('%c',' ')
  t=t:gsub('^minimap_tooltip_','Map: '):gsub('|','; '):gsub('%s+',' ')
  return (t:gsub('^%s+',''):gsub('%s+$',''))
end
local function say(s)
  s=clean(s);if s=='' then return end
  lastSpoken=s
  local f=io.open('LuaUI/Config/bar_nvda_speech.txt','a')
  if f then f:write('[BAR_NVDA] '..s..'\n');f:close() end
  Spring.Echo('[BAR_NVDA] '..s)
end
if VFS and VFS.Include then
  local ok,factory=pcall(VFS.Include,'LuaUI/Config/bar_nvda_settings_ui.lua',getfenv(1),VFS.RAW_FIRST)
  if ok and type(factory)=='function' then accessSettings=factory(say) end
end
if VFS and VFS.Include then
  local ok,factory=pcall(VFS.Include,'LuaMenu/Config/bar_nvda_installed_maps.lua',getfenv(1),VFS.RAW_FIRST)
  if ok and type(factory)=='function' then installedMaps=factory(say) end
  ok,factory=pcall(VFS.Include,'LuaMenu/Config/bar_nvda_advanced_choices.lua',getfenv(1),VFS.RAW_FIRST)
  if ok and type(factory)=='function' then choices=factory(say,clean) end
end
local function topPopup()
  local list=WG.Chobby and WG.Chobby.PriorityPopup and WG.Chobby.PriorityPopup.registeredPopups or {}
  for i=#list,1,-1 do
    local w=list[i].mainWindow
    if w and w.visible~=false and not w.hidden and not w.disposed then return w end
  end
  -- Some native confirmation dialogs are not registered priority popups.
  local root=WG.Chili and WG.Chili.Screen0
  for _,window in ipairs(root and root.children or {}) do
    if window.visible~=false and not window.hidden and not window.disposed then
      local yes,no,password=false,false,false
      local function walk(c,depth)
        if depth>20 or c.visible==false or c.hidden or c.disposed then return end
        if c.passwordInput then password=true end
        local caption=clean(c.caption):lower()
        if caption=='yes' then yes=true elseif caption=='no' then no=true end
        for _,child in ipairs(c.children or {}) do walk(child,depth+1) end
      end
      walk(window,0)
      if (yes and no) or password then return window end
    end
  end
end
local function attached(c)
  local root=WG.Chili and WG.Chili.Screen0
  local seen={}
  while c do
    if c==root then return true end
    if seen[c] or c.visible==false or c.hidden or c.disposed then return false end
    seen[c]=true;c=c.parent
  end
  return false
end
local function visible(c) return c and c.visible~=false and not c.hidden and not c.disposed end
local function kind(c,k)
  if c.classname==k then return true end
  if c.InheritsFrom then local ok,result=pcall(c.InheritsFrom,c,k);if ok and result then return true end end
  return k=='button' and type(c.classname)=='string' and c.classname:find('button')~=nil
end
local function textOf(c,depth)
  if c.passwordInput then return 'Password' end
  depth=depth or 0
  for _,field in ipairs({'caption','hint','tooltip'}) do local s=clean(c[field]);if s~='' then return s end end
  if depth<3 then
    for _,child in ipairs(c.children or {}) do
      if visible(child) and not child.passwordInput then
        if kind(child,'label') or kind(child,'textbox') then
          local t=clean(child.caption or child.text);if t~='' then return t end
        end
        local t=textOf(child,depth+1);if t~='' then return t end
      end
    end
  end
  local image=clean(c.file or c.fileName):lower()
  if image:find('close') then return 'Close' end
  if image:find('back') then return 'Back' end
  return ''
end
local aliases={nextButton='Next',prevPage='Back',advButton='Advanced setup',btnStartBattle='Start match',startButton='Start match',btnQuitBattle='Close battle setup',startBoxComboBox='Starting positions',battleTypeCombo='Battle type',btnAddBox='Add start box',btnClearBox='Clear start boxes'}
local function fieldLabel(c)
  if c.name=='battleButton' then
    local fields={};local flags={}
    local function walk(node,depth)
      if depth>12 or not visible(node) then return end
      if node.name=='lblTitle' or node.name=='mapCaption' or node.name=='playersCaption' then
        local text=clean(node.caption or node.text)
        if text~='' then fields[node.name]=text end
      elseif node.name=='imgLocked' or node.name=='password' then flags.locked=true
      elseif node.name=='imgIsRunning' then flags.running=true end
      for _,child in ipairs(node.children or {}) do walk(child,depth+1) end
    end
    walk(c,0)
    local parts={fields.lblTitle or 'Multiplayer room'}
    if fields.mapCaption then parts[#parts+1]='Map: '..fields.mapCaption end
    if fields.playersCaption then parts[#parts+1]='Players: '..fields.playersCaption end
    if flags.locked then parts[#parts+1]='Password protected' end
    if flags.running then parts[#parts+1]='Match in progress' end
    return table.concat(parts,'. ')
  end
  local result=aliases[c.name] or textOf(c)
  if result:match('^user_single_') then result=result:gsub('^user_single_','Player: ') end
  if c.name=='nextButton' and textOf(c):lower():find('start') then result='Start match' end
  if result=='' and (kind(c,'combobox') or kind(c,'editbox') or kind(c,'trackbar')) then
    local parent=c.parent
    if parent then
      local prev
      for _,sibling in ipairs(parent.children or {}) do
        if sibling==c then break end
        if visible(sibling) and (kind(sibling,'label') or kind(sibling,'textbox')) then prev=textOf(sibling) end
      end
      result=prev or ''
    end
  end
  if result=='' and kind(c,'editbox') then result='Text entry' end
  if result=='' and kind(c,'checkbox') then result='Checkbox' end
  return result
end
local function label(c)
  if c.passwordInput then return (clean(c.hint):lower():find('confirm') and 'Confirm password field' or 'Password field') end
  local s=(meta[c] and meta[c].label) or fieldLabel(c)
  if c.enabled==false or (c.state and c.state.disabled) then s=s..', unavailable' end
  if kind(c,'editbox') then return s..', edit field' end
  if kind(c,'checkbox') then return s..(c.checked and ', checked' or ', unchecked') end
  if kind(c,'combobox') then
    local value=(c.itemKeyToName or c.items or {})[c.selected or 1]
    if type(value)=='table' then value=value.caption or value.name end
    return s..(clean(value)~='' and ', '..clean(value) or '')..', list; left or right changes value'
  end
  if kind(c,'trackbar') then return s..', '..clean(c.value)..', slider; left or right changes value' end
  return s
end
local function find(root,predicate)
  local seen={}
  local function walk(c,d)
    if not visible(c) or seen[c] or d>45 then return end
    seen[c]=true
    if predicate(c) then return c end
    for _,child in ipairs(c.children or {}) do local result=walk(child,d+1);if result then return result end end
  end
  return walk(root,0)
end
local function scan()
  if scanCached then return end
  scanCached=true
  controls={};sections={};meta={}
  local root=WG.Chili and WG.Chili.Screen0
  if not root then return end
  local scope=root;context='Main menu'
  local battle=find(root,function(c) return c.name=='singleplayerWrapper' or c.name=='multiplayerWrapper' end)
  if battle then
    scope=battle;context=battle.name=='singleplayerWrapper' and 'Skirmish battle setup' or 'Battle setup'
    local page=find(battle,function(c) return type(c.name)=='string' and c.name:match('^pageConfigs%d+$') end)
    if page then
      scope=page
      local title=find(page,function(c) return c.name=='titleLabel' end)
      context=title and clean(title.caption) or 'Skirmish setup step'
    end
  end
  -- Chili puts the front window at child index 1.
  for _,c in ipairs(root.children or {}) do
    if visible(c) and kind(c,'window') and clean(c.caption)~='' then scope=c;context=clean(c.caption);break end
  end
  local popup=topPopup();lastPopup=popup
  if popup then
    scope=popup
    local title=find(popup,function(c)return (kind(c,'label') or kind(c,'textbox')) and clean(c.text or c.caption)~='' end)
    context=clean(popup.caption)
    local message=title and clean(title.text or title.caption) or ''
    if context=='' then context=message~='' and message or 'Confirmation'
    elseif message~='' and message~=context then context=context..'. '..message end
  end
  -- Native login errors are static text, not focusable controls.
  if find(scope,function(c)return c.passwordInput==true end) then
    local texts={}
    local function statusText(c)
      if not visible(c) or c.passwordInput or kind(c,'editbox') then return end
      if kind(c,'label') or kind(c,'textbox') then
        local t=clean(c.text or c.caption)
        if t~='' then texts[#texts+1]=t end
      end
      for _,child in ipairs(c.children or {}) do statusText(child) end
    end
    statusText(scope)
    local text=table.concat(texts,'. '):sub(1,2500)
    if loginStatusScope==scope and loginStatusText~=text and text~='' then say(text) end
    loginStatusScope=scope;loginStatusText=text
  else loginStatusScope=nil;loginStatusText=nil end
  local grouped={};local seen={};local order=0
  local quick=context:lower():find('select ')~=nil
  local function groupFor(c,path,text)
    local lower=text:lower();local name=clean(c.name):lower();local p=path:lower()
    if lower=='next' or lower=='back' or lower=='close' or lower=='advanced' or lower=='advanced setup' or lower=='close battle setup' then return 'Navigation' end
    if name:find('startbutton') or name:find('startbattle') or name=='nextbutton' or lower=='start' or lower=='start match' then return quick and 'Navigation' or 'Start match' end
    if quick then return 'Choices' end
    if p:find('playerpanel') or p:find('spectator') or p:find('team') or name:find('addai') then return 'Players and teams' end
    if p:find('startbox') or p:find('minimap') or name:find('map') or lower:find('choose map') then return 'Map and starting positions' end
    if p:find('modoption') or p:find('option') or p:find('leftinfo') or p:find('rightinfo') then return 'Game options' end
    if p:find('chat') then return 'Chat' end
    if scope==root then
      if lower=='skirmish' or lower=='multiplayer' or lower=='scenarios' or lower=='replays' or lower=='main menu' or lower=='settings' or lower=='exit' or lower=='skirmish battle' then return 'Game menus' end
      return 'Lobby tools'
    end
    return 'Setup controls'
  end
  local function walk(c,d,path)
    if not visible(c) or seen[c] or d>45 then return end
    seen[c]=true;path=path..'/'..clean(c.name)
    -- Decorative images have OnClick callbacks too. They are not separate controls.
    local actionable=kind(c,'button') or kind(c,'checkbox') or kind(c,'combobox') or kind(c,'editbox') or kind(c,'trackbar')
    if c.classname=='image' or c.classname=='label' or c.classname=='textbox' then actionable=false end
    if actionable then
      local title=fieldLabel(c)
      if title~='' and title:lower()~='button' then
        order=order+1;local group=groupFor(c,path,title)
        grouped[group]=grouped[group] or {};grouped[group][#grouped[group]+1]=c
        meta[c]={label=title,group=group,order=order,path=path}
        if c.LocalToScreen then meta[c].x,meta[c].y=c:LocalToScreen(0,0) end
      end
    end
    -- Disabled containers can contain enabled controls; do not prune their tree.
    for _,child in ipairs(c.children or {}) do walk(child,d+1,path) end
  end
  walk(scope,0,'')
  local preferred={'Choices','Game menus','Players and teams','Map and starting positions','Game options','Setup controls','Start match','Navigation','Lobby tools','Chat'}
  for _,g in ipairs(preferred) do if grouped[g] then sections[#sections+1]=g end end
  for _,g in ipairs(sections) do
    table.sort(grouped[g],function(a,b)
      if g=='Navigation' then
        local rank={['Next']=1,['Start match']=1,['Back']=2,['Advanced setup']=3,['Close']=4,['Close battle setup']=4}
        local ra,rb=rank[meta[a].label] or 10,rank[meta[b].label] or 10
        if ra~=rb then return ra<rb end
      end
      if a.LocalToScreen and b.LocalToScreen then
        local ax,ay=meta[a].x,meta[a].y;local bx,by=meta[b].x,meta[b].y
        if ax and ay and bx and by then
          if math.floor(ay/12)~=math.floor(by/12) then return math.floor(ay/12)<math.floor(by/12) end
          if ax~=bx then return ax<bx end
        end
      end
      return meta[a].order<meta[b].order
    end)
  end
  local exists=false;for _,g in ipairs(sections) do if g==section then exists=true end end
  if not exists or lastContext~=context then section=sections[1];current=nil end
  -- One automatic, local tab order. Sections only determine the logical order;
  -- they never require a separate navigation mode or expose background controls.
  for _,g in ipairs(sections) do for _,c in ipairs(grouped[g]) do controls[#controls+1]=c end end
  if lastContext~=context then announceChange=true;lastContext=context end
end
local function choose(delta)
  scan();if #controls==0 then say(context..'. No available controls');return end
  local index=0;for i,c in ipairs(controls) do if c==current then index=i end end
  if index==0 then index=delta<0 and #controls or 1 else index=(index-1+delta)%#controls+1 end
  current=controls[index]
  say((announceChange and context..'. ' or '')..label(current)..'. '..index..' of '..#controls)
  announceChange=false
end
local function overview()
  scan();say(context..'. '..#controls..' controls. Tab or arrow keys moves. Enter selects. F1 opens accessibility settings.')
  announceChange=false
end
-- This BAR release pairs the Halloween commander model with an incompatible
-- unit script (missing cosmetic attachment pieces). Use the native local-match
-- option, scoped to that release; never change an online lobby or game assets.
local holidayFixAnnounced=false
local function applyCommanderModelFix()
  local lobby=WG.LibLobby and WG.LibLobby.localLobby
  if not lobby or not lobby.GetMyBattleID or not lobby.GetBattle or not lobby.SetModOptions then return end
  local battle=lobby:GetBattle(lobby:GetMyBattleID())
  if not battle or battle.gameName~='Beyond All Reason test-31108-679aa21' then return end
  local old=lobby.modoptions or {}
  if old.holiday_events=='0' or old.holiday_events==0 or old.holiday_events==false then return end
  local options={};for key,value in pairs(old) do options[key]=value end
  options.holiday_events='0'
  lobby:SetModOptions(options)
  if not holidayFixAnnounced then
    holidayFixAnnounced=true
    say('Commander compatibility fix: holiday models disabled for this local match.')
  end
end
function widget:Initialize()
  if Spring.SetConfigInt and pref('launchFullVolume',1)==1 then
    for _,key in ipairs({'snd_volmaster','snd_volgeneral','snd_volunitreply','snd_volbattle','snd_volui','snd_volmusic'}) do Spring.SetConfigInt(key,pref('launchFullVolume',1)==1 and 100 or pref('gameVolume',100)) end
  end
  local f=io.open('LuaUI/Config/bar_nvda_speech.txt','w');if f then f:write('BAR NVDA session '..tostring(os.time())..'\n');f:close() end
  say('Menu speech ready. Tab or arrows moves within the open menu. Enter selects.')
end
function widget:Update(dt)
  applyCommanderModelFix()
  if installedMaps and not topPopup() then installedMaps:update(dt);if installedMaps:isOpen() then return end end
  if choices and choices.state then
    if attached(choices.state.control) and topPopup()==lastPopup then choices:update(dt);return end
    choices:cancel();scanCached=false
  end
  if launchAudioPending and pref('launchFullVolume',1)==1 and WG.Chobby and WG.Chobby.Configuration and WG.Chobby.Configuration.SetConfigValue then
    local volume=pref('launchFullVolume',1)==1 and 100 or pref('gameVolume',100)
    WG.Chobby.Configuration:SetConfigValue('menuMusicVolume',volume/100)
    if Spring.SetConfigInt then
      for _,key in ipairs({'snd_volmaster','snd_volgeneral','snd_volunitreply','snd_volbattle','snd_volui','snd_volmusic'}) do Spring.SetConfigInt(key,volume) end
    end
    launchAudioPending=false
  end
  if Spring.IsGUIHidden and Spring.IsGUIHidden() then return end
  if Spring.GetGameFrame and Spring.GetGameFrame()>0 then return end
  if accessSettings and accessSettings:isOpen() then return end
  elapsed=elapsed+(dt or 0);if elapsed<0.25 then return end;elapsed=0
  scanCached=false
  scan()
  if announceChange and #controls>0 then choose(1);return end
  local root=WG.Chili and WG.Chili.Screen0;local focused=root and root.focusedControl
  if focused and meta[focused] and focused~=lastObserved then
    lastObserved=focused
    current=focused
    if fieldLabel(focused)~='' then say(label(focused)) end
  end
end
function widget:KeyPress(key,mods,isRepeat)
  if Spring.IsGUIHidden and Spring.IsGUIHidden() then return false end
  if Spring.GetGameFrame and Spring.GetGameFrame()>0 then return false end
  local settingsKey=(Spring.GetKeySymbol(key) or ''):lower()
  if installedMaps and installedMaps:isOpen() and not topPopup() then
    local handled=installedMaps:handle(settingsKey,mods,isRepeat)
    scanCached=false;return handled
  end
  if choices and choices.state then
    if attached(choices.state.control) and topPopup()==lastPopup then
      local handled=choices:handle(settingsKey,mods,isRepeat)
      scanCached=false;return handled
    end
    choices:cancel();scanCached=false
  end
  if accessSettings and accessSettings:handle(settingsKey,mods,isRepeat) then return true end
  if settingsKey=='f12' then return false end
  if settingsKey:match('^f%d+$') then return true end
  if context~='Skirmish battle setup' or topPopup()~=lastPopup then scanCached=false end
  scan()
  if #controls==0 then return false end
  local name=(Spring.GetKeySymbol(key) or ''):lower();local chord=mods.ctrl and mods.alt
  if accessSettings and accessSettings:handle(name,mods,isRepeat) then return true end
  if mods.ctrl and not mods.alt and name=='tab' then choose(mods.shift and -1 or 1);return true end
  if not chord then
    if not keyboardMode or mods.ctrl or mods.alt or mods.meta then return false end
    local root=WG.Chili and WG.Chili.Screen0;local focus=root and root.focusedControl
    if name=='tab' then if focus and meta[focus] then current=focus end;if root and root.FocusControl then root:FocusControl(nil) end;choose(mods.shift and -1 or 1);return true end
    if focus and meta[focus] and kind(focus,'editbox') then return false end
    if name~='space' and name~='up' and name~='down' and name~='left' and name~='right' and name~='return' and name~='enter' and name~='home' and name~='end' then return false end
  end
  if name=='h' or name=='o' then overview()
  elseif name=='down' or name=='tab' then choose(mods.shift and -1 or 1)
  elseif name=='up' then choose(-1)
  elseif name=='home' then current=nil;choose(1)
  elseif name=='end' then current=nil;choose(-1)
  elseif name=='r' then if current then say(label(current)) else choose(1) end
  elseif name=='t' then
    scan();local texts={};for _,c in ipairs(controls) do texts[#texts+1]=label(c) end;say(context..'. '..table.concat(texts,'. '):sub(1,3500))
  elseif name=='left' or name=='right' or name=='return' or name=='enter' or name=='space' then
    scan();if not current or not meta[current] then choose(1);return true end
    if isRepeat then return true end
    if current.enabled==false or (current.state and current.state.disabled) then say(label(current)..'. '..clean(current.tooltip));return true end
    if name=='left' or name=='right' then
      local delta=name=='right' and 1 or -1
      if kind(current,'combobox') then
        local n=#(current.items or {});if n>0 then current:Select(current.selectByName and current.items[((current.selected or 1)-1+delta)%n+1] or ((current.selected or 1)-1+delta)%n+1);say(label(current)) end
      elseif kind(current,'trackbar') and current.SetValue then
        local value=math.max(current.min or 0,math.min(current.max or 1,(current.value or 0)+delta*(current.step or 1)))
        current:SetValue(value);say(label(current))
      else choose(delta) end
    else
      if kind(current,'editbox') then WG.Chili.Screen0:FocusControl(current);say(label(current)..', focused')
      elseif kind(current,'checkbox') then current:Toggle();say(label(current))
      elseif kind(current,'combobox') then
        if choices then choices:open(current) else say(label(current)) end
      elseif kind(current,'trackbar') then say(label(current))
      elseif current.MouseClick then
        local target=current;local title=label(target)
        local previousContext=context
        local isChoice=meta[target].group=='Choices'
        applyCommanderModelFix()
        target:MouseClick(1,1,1)
        if installedMaps and installedMaps:isOpen() then scanCached=false;announceChange=false;return true end
        scanCached=false
        scan()
        if context~=previousContext then current=nil;choose(1)
        elseif meta[target] then current=target;announceChange=false;say(isChoice and title..' selected' or title)
        elseif isChoice then
          current=nil
          for _,c in ipairs(controls) do if label(c)==title then current=c;break end end
          announceChange=current==nil;say(title..' selected')
        else current=nil;announceChange=true end
      end
    end
  else return false end
  return true
end

function widget:TextInput(text)
  if installedMaps and installedMaps:isOpen() then return installedMaps:text(text) end
  if choices and choices.state then return choices:text(text) end
  scanCached=false
  return false
end
function widget:MousePress()
  if choices and choices.state then choices:cancel() end
  scanCached=false
  return false
end
function widget:Shutdown()
  if installedMaps then installedMaps:shutdown() end
end
