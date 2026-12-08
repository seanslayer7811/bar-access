-- Advanced skirmish installed-map picker. No replacement of native game widgets.
return function(say)
  local M={state=nil,window=nil,pending=false,age=0}
  local function clean(s)return tostring(s or ""):gsub("\255...",""):gsub("[%c]"," ")end
  function M:isOpen()return self.state~=nil end
  function M:close(message)
    local window=self.window
    self.window=nil;self.state=nil;self.pending=false
    if window and not window.disposed then window:Dispose() end
    if message then say(message) end
  end
  function M:announce()
    local s=self.state;if not s then return end
    local name=s.matches[s.index]
    say(name and (name..". "..s.index.." of "..#s.matches.." installed maps.") or "No installed maps match your search.")
  end
  function M:draw()
    local s=self.state;if not s or not self.window then return end
    self.search:SetCaption("Search: "..(s.query~="" and clean(s.query) or "all installed maps"))
    self.count:SetCaption(#s.matches.." matches / "..#s.all.." installed. Enter selects. Escape cancels.")
    local start=math.floor(math.max(0,s.index-1)/10)*10+1
    for i,button in ipairs(self.rows) do
      local index=start+i-1
      button.mapIndex=index
      button:SetCaption(s.matches[index] and ((index==s.index and "> " or "   ")..clean(s.matches[index])) or "")
      button:SetVisibility(s.matches[index]~=nil)
    end
  end
  function M:filter(query)
    local s=self.state;s.query=query;s.matches={};s.index=1
    local lower=query:lower()
    for _,name in ipairs(s.all)do if name:lower():find(lower,1,true)then s.matches[#s.matches+1]=name end end
    self.pending=false;self:draw();self:announce()
  end
  function M:move(delta,repeated)
    local s=self.state
    if #s.matches>0 then s.index=((s.index-1+delta)%#s.matches)+1 end
    self:draw()
    if repeated then self.pending=true;self.age=0 else self.pending=false;self:announce()end
  end
  function M:select()
    local s=self.state;if not s then return end
    local name=s.matches[s.index];if not name then self:announce();return end
    if not VFS.HasArchive(name) then say("That map is no longer installed. Close and reopen the list.");return end
    if not s.lobby:GetBattle(s.battleID) or s.lobby:GetMyBattleID()~=s.battleID then self:close("Battle setup changed. Open map selection again.");return end
    local ok,err=pcall(s.lobby.SelectMap,s.lobby,name)
    if not ok then Spring.Echo("[BAR_NVDA] Map selection failed: "..tostring(err));say("The game could not select that map.");return end
    local battle=s.lobby:GetBattle(s.battleID)
    if not battle or battle.mapName~=name then say("Map change has not been confirmed by the game.");return end
    self:close(name.." selected.")
  end
  function M:show(lobby,currentMap)
    self:close()
    local all,seen={},{}
    -- Use the same archive inventory as the native map window, never its visible rows or online catalogue.
    for _,archive in pairs(VFS.GetAllArchives() or {}) do
      local info=VFS.GetArchiveInfo(archive)
      if info and info.modtype==3 and type(info.name)=="string" and not seen[info.name] and VFS.HasArchive(info.name) then
        seen[info.name]=true;all[#all+1]=info.name
      end
    end
    table.sort(all,function(a,b)local x,y=a:lower(),b:lower();return x==y and a<b or x<y end)
    local index=1
    for i,name in ipairs(all)do if name==currentMap then index=i;break end end
    self.state={all=all,matches=all,index=index,query="",lobby=lobby,battleID=lobby:GetMyBattleID()}
    local chili=WG.Chili
    local window=chili.Window:New{
      name="barNvdaInstalledMaps",caption="Installed maps",parent=chili.Screen0,
      width=700,height=510,x="20%",y="12%",resizable=false,draggable=true,
      OnDispose={function()self.window=nil;self.state=nil;self.pending=false end}
    }
    self.window=window
    self.search=chili.Label:New{parent=window,x=12,y=30,right=12,height=24,caption=""}
    self.count=chili.Label:New{parent=window,x=12,y=56,right=12,height=24,caption=""}
    self.rows={}
    for i=1,10 do
      self.rows[i]=chili.Button:New{
        parent=window,x=12,y=82+(i-1)*30,right=12,height=28,caption="",
        OnClick={function(button)if self.state and self.state.matches[button.mapIndex] then
          self.state.index=button.mapIndex;self:draw();self:announce()
        end end}
      }
    end
    local actions={{"Previous 10",function()self:move(-10)end},{"Next 10",function()self:move(10)end},
      {"Select map",function()self:select()end},{"Cancel",function()self:close("Map selection cancelled.")end}}
    for i,action in ipairs(actions)do chili.Button:New{
      parent=window,x=12+(i-1)*165,y=400,width=155,height=34,caption=action[1],OnClick={action[2]}
    }end
    chili.Label:New{parent=window,x=12,y=445,right=12,height=24,caption="Type to search. Arrows browse. Page Up/Down: 10 maps. Home/End: first/last."}
    WG.Chobby.PriorityPopup(window,function()self:close("Map selection cancelled.")end,nil,chili.Screen0)
    self:draw()
    say("Installed maps. "..#all.." maps. Type to search; arrows browse; Enter selects; Escape cancels.")
    self:announce()
  end
  function M:handle(key,mods,repeated)
    if not self.state then return false end
    if key=="escape" or key=="esc" then self:close("Map selection cancelled.")
    elseif key=="return" or key=="enter" or key=="numpad_enter" then if not repeated then self:select()end
    elseif key=="home" then self.state.index=1;self:draw();self:announce()
    elseif key=="end" then self.state.index=math.max(1,#self.state.matches);self:draw();self:announce()
    elseif key=="down" or key=="right" or key=="tab" then self:move(mods.shift and -1 or 1,repeated)
    elseif key=="up" or key=="left" then self:move(-1,repeated)
    elseif key=="pageup" then self:move(-10,repeated)
    elseif key=="pagedown" then self:move(10,repeated)
    elseif key=="backspace" then
      local q=self.state.query;local i=#q
      while i>0 and q:byte(i)>=128 and q:byte(i)<192 do i=i-1 end
      self:filter(q:sub(1,math.max(0,i-1)))
    elseif key=="a" and mods.ctrl then self:filter("")
    elseif key=="f1" then say("Installed maps. Type any part of a name. Control A clears search. Arrows move. Home and End jump. Enter selects. Escape cancels.")
    elseif key=="f12" then return false end
    return true
  end
  function M:text(text)
    if not self.state then return false end
    if text and text~="" and not text:find("%c") then self:filter(self.state.query..text)end
    return true
  end
  function M:update(dt)
    if self.pending then
      self.age=self.age+(dt or 0)
      if self.age>=0.08 then self.pending=false;self:announce()end
    end
    local panel=WG.MapListPanel
    if not panel or type(panel.Show)~="function" or self.panel==panel then return end
    self.panel=panel;self.original=panel.Show
    local original=panel.Show
    self.hook=function(lobby,currentMap,...)
      if lobby and lobby.name=="singleplayer" then
        local ok,err=pcall(self.show,self,lobby,currentMap)
        if ok then return end
        self:close();Spring.Echo("[BAR_NVDA] Installed-map picker failed: "..tostring(err))
        say("Installed-map picker unavailable. Opening the game's map window.")
      end
      return original(lobby,currentMap,...)
    end
    panel.Show=self.hook
  end
  function M:shutdown()
    self:close()
    if self.panel and self.panel.Show==self.hook then self.panel.Show=self.original end
  end
  return M
end
