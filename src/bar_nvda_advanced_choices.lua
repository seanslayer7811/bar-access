-- Lightweight spoken choices: no widget creation or scrolling per result.
return function(say,clean)
  local M={state=nil,pending=nil,delay=0}
  local function itemName(c,i)
    local item=(c.items or {})[i]
    local name=(c.itemKeyToName or {})[i]
    if not name then name=type(item)=="table" and (item.caption or item.name) or item end
    return clean(name)
  end
  local function speak()
    local s=M.state;if not s then return end
    local index=s.matches[s.index]
    say(index and (s.names[index]..". "..s.index.." of "..#s.matches..".") or "No matching choices.")
  end
  function M:open(c)
    local s={control=c,names={},matches={},index=1,query=""}
    for i=1,#(c.items or {}) do s.names[i]=itemName(c,i);s.matches[i]=i end
    if #s.matches==0 then say("No available choices.");return end
    s.index=math.min(#s.matches,math.max(1,c.selected or 1))
    self.state=s
    say((c.barNvdaLabel or "Choices")..". "..#s.matches.." choices. Type to search; arrows move; Enter selects; Escape cancels.")
    speak()
  end
  function M:filter(query)
    local s=self.state;s.query=query;s.matches={};s.index=1
    local lower=query:lower()
    for i,name in ipairs(s.names) do if name:lower():find(lower,1,true) then s.matches[#s.matches+1]=i end end
    speak()
  end
  function M:text(text)
    if not self.state then return false end
    if text and text~="" and not text:find("%c") then self:filter(self.state.query..text) end
    return true
  end
  function M:update(dt)
    if self.pending then self.delay=self.delay+(dt or 0);if self.delay>=0.08 then self.pending=nil;self.delay=0;speak() end end
  end
  function M:cancel(message)
    self.state=nil;self.pending=nil;if message then say(message) end
  end
  function M:handle(key,mods,repeated)
    local s=self.state;if not s then return false end
    if key=="escape" or key=="esc" then self:cancel("Choices closed.");return true end
    if mods.ctrl and key=="a" then self:filter("");return true end
    if key=="backspace" then
      local q=s.query
      local i=#q
      while i>0 and q:byte(i)>=128 and q:byte(i)<192 do i=i-1 end
      self:filter(q:sub(1,math.max(0,i-1)));return true
    end
    if key=="return" or key=="enter" or key=="numpad_enter" then
      if repeated then return true end
      local index=s.matches[s.index];if not index then speak();return true end
      local c=s.control
      -- Never apply an index against a changed list.
      if itemName(c,index)~=s.names[index] then self:cancel("Choices changed. Open the list again.");return true end
      if c.enabled==false or (c.state and c.state.disabled) then self:cancel("This control is unavailable.");return true end
      local name=s.names[index]
      self:cancel()
      if c.selectByName then c:Select(c.items[index]) else c:Select(index) end
      say(name.." selected.")
      return true
    end
    local delta=(key=="down" or key=="right" or key=="tab") and (mods.shift and -1 or 1)
      or ((key=="up" or key=="left") and -1)
      or (key=="pagedown" and 10) or (key=="pageup" and -10)
    if key=="home" then s.index=1
    elseif key=="end" then s.index=#s.matches
    elseif delta and #s.matches>0 then s.index=((s.index-1+delta)%#s.matches)+1
    else return true end
    if repeated then self.pending=true;self.delay=0 else self.pending=nil;speak() end
    return true
  end
  return M
end
