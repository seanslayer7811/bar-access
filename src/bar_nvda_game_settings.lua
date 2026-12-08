-- Spoken access to the real BAR options widget, including advanced options.
return function(say)
  local opened,index,items=false,1,{}
  local function clean(s) return (tostring(s or ''):gsub('\255...',''):gsub('%c',' '):gsub('%s+',' ')) end
  local api={}
  local function refresh()
    local id=items[index] and items[index].id
    items=WG.options and WG.options.getAccessibleOptions and WG.options.getAccessibleOptions() or {}
    table.sort(items,function(a,b) return tostring(a.group)==tostring(b.group) and clean(a.name)<clean(b.name) or tostring(a.group)<tostring(b.group) end)
    index=math.max(1,math.min(index,#items))
    for i,o in ipairs(items) do if o.id==id then index=i;break end end
  end
  local function current()
    local o=items[index]
    if not o then say('Game settings are not loaded yet. Escape closes; try again in a moment.');return end
    local value=o.value
    if value==nil then value=o.action and 'Enter to activate' or 'Information' end
    if o.type=='bool' then value=value and 'on' or 'off'
    elseif o.type=='select' then value=(o.options or {})[value] or value end
    if type(value)=='table' then value=value.name or value[1] or 'choice' end
    say(clean(o.group)..'. '..clean(o.name)..': '..clean(value)..'. '..index..' of '..#items..'. '..clean(o.description)..(o.restart and '. Restart required for this setting.' or ''))
  end
  function api:isOpen() return opened end
  function api:open()
    opened=true;refresh()
    if WG.options and WG.options.toggle then WG.options.toggle(false) end
    say('Full game settings. Up and down choose. Page Up and Page Down change section. Left and right adjust. Enter toggles switches. P repeats the description. A activates an available extra action. Escape closes.')
    current()
  end
  function api:handle(name,mods,repeated)
    if not opened then return false end
    if name=='f2' or name=='f12' then return false end
    if name=='escape' or name=='f1' then opened=false;say('Game settings closed.');return true end
    if mods.ctrl or mods.alt or mods.meta then return true end
    if #items==0 then refresh();current();return true end
    if name=='up' or name=='down' or name=='tab' then index=(index-1+((name=='up' or (mods.shift and name=='tab')) and -1 or 1))%#items+1
    elseif name=='home' then index=1
    elseif name=='end' then index=#items
    elseif name=='pageup' or name=='page_up' or name=='prior' or name=='pagedown' or name=='page_down' or name=='next' then
      local group=items[index].group
      local delta=(name=='pageup' or name=='page_up' or name=='prior') and -1 or 1
      for _=1,#items do index=(index-1+delta)%#items+1;if items[index].group~=group then break end end
    elseif name=='left' or name=='right' or name=='return' or name=='enter' or name=='a' then
      local o=items[index];local value=o.value;local delta=name=='left' and -1 or 1
      if name=='a' and o.action then
        if not repeated then local ok=pcall(WG.options.applyAccessibleOption,o.id,nil,true);if not ok then say('The game could not activate this action.') end end
        refresh();current();return true
      end
      if name=='a' then return true end
      if o.type=='bool' then if repeated then return true end;value=not value
      elseif o.type=='select' then value=math.max(1,math.min(#(o.options or {}),(tonumber(value) or 1)+delta))
      elseif o.type=='slider' then
        if o.steps then
          local choices={};for _,v in pairs(o.steps) do if type(v)=='number' then choices[#choices+1]=v end end;table.sort(choices)
          local chosen=delta>0 and choices[#choices] or choices[1]
          if delta>0 then for _,v in ipairs(choices) do if v>(tonumber(value) or 0) then chosen=v;break end end
          else for i=#choices,1,-1 do if choices[i]<(tonumber(value) or 0) then chosen=choices[i];break end end end
          value=chosen
        else value=math.max(o.min or 0,math.min(o.max or 1,(tonumber(value) or o.min or 0)+delta*(o.step or ((o.max or 1)-(o.min or 0))/100))) end
      else
        if o.action and (name=='return' or name=='enter') and not repeated then pcall(WG.options.applyAccessibleOption,o.id,nil,true);refresh();current()
        else say(clean(o.description or o.name)) end
        return true
      end
      if value~=nil and WG.options and WG.options.applyAccessibleOption then
        local ok,result=pcall(WG.options.applyAccessibleOption,o.id,value)
        if not ok or result==false then say('The game could not apply this setting.');return true end
        refresh()
      end
    elseif name~='p' then return true end
    current();return true
  end
  return api
end
