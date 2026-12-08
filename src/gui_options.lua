-- Load the installed game's native Options widget, with a guarded accessibility extension.
local environment=getfenv(1)
local source=VFS.LoadFile('LuaUI/Widgets/gui_options.lua',VFS.ZIP)
if not source then
  function widget:GetInfo() return {name='BAR NVDA Options Adapter Unavailable',enabled=false} end
  Spring.Echo('[BAR_NVDA] Native settings source unavailable; accessibility adapter skipped.')
  return
end
local marker='\tWG.options.getOptionsList = function()'
local insertion=source:find(marker,1,true)
local adapter=[====[
	-- Keyboard accessibility: use the authoritative settings and original apply path.
	WG.options.getAccessibleOptions = function()
		local result = {}
		for _, option in ipairs(unfilteredOptions) do
			if option.id and option.name and option.type ~= "label" then
				result[#result+1] = {id=option.id, name=option.name, description=option.description,
					group=option.group, type=option.type, value=option.value, min=option.min,
					max=option.max, step=option.step, steps=option.steps, options=option.options, restart=option.restart, action=option.onclick~=nil}
			end
		end
		return result
	end
	WG.options.applyAccessibleOption = function(id, value, action)
		options = unfilteredOptions
		rebuildOptionIdIndex()
		local index = getOptionByID(id)
		if not index then applyFilter();return false end
		manualChange = true
		if action and options[index].onclick then options[index].onclick(index);applyFilter()
		else applyOptionValue(index, value) end
		return true
	end
]====]
local candidate=insertion and source:sub(1,insertion-1)..adapter..source:sub(insertion) or source
local chunk,err=loadstring(candidate,'@BAR_NVDA_native_options')
if not chunk then
  Spring.Echo('[BAR_NVDA] Settings accessibility adapter skipped; using native settings.')
  chunk,err=loadstring(source,'@BAR_NVDA_native_options_fallback')
end
if not chunk then error(err) end
setfenv(chunk,environment)
return chunk()
