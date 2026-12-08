import pathlib,sys,types,tempfile
BASE=pathlib.Path(__file__).resolve().parents[1]
from lupa.lua51 import LuaRuntime
root=BASE/'src'
def lua_base():
    lua=LuaRuntime(unpack_returned_tuples=True)
    lua.execute('''
      widget={}; messages={}; orders={}; selected={1}; spectator=false
      writes={}; io={open=function(path,mode) return {write=function(self,s) writes[#writes+1]=s end,close=function() end} end}
      Spring={Echo=function(s) messages[#messages+1]=s end,
        GetKeySymbol=function(k) return k end,
        GetMyTeamID=function() return 1 end,
        GetUnitDefID=function(id) return id end,
        GetSelectedUnits=function() return selected end,
        SelectUnitArray=function(a) selected=a end,
        GetTeamUnits=function() return {1,2} end,
        GetUnitPosition=function(id) return id*100,0,id*100 end,
        GetUnitHealth=function() return 50,100 end,
        GetGroundHeight=function() return 0 end,
        GetTeamResources=function() return 100,1000,0,5,3 end,
        GetSpectatingState=function() return spectator end,
        GetActiveCmdDescs=function() return {{id=-3}} end,
        GiveOrder=function(cmd,args,opts) orders[#orders+1]={cmd,args} end,
        Pos2BuildPos=function(d,x,y,z) return x,y,z end,
        TestBuildOrder=function() return 1 end,
        GetGameFrame=function() return 100 end,
        GetVisibleUnits=function() return {2} end,
        GetUnitsInCylinder=function() return {1} end}
      UnitDefs={
        {humanName='Commander', customParams={iscommander=true}},
        {humanName='Tank', customParams={}},
        {humanName='Solar',metalCost=100,energyCost=0}}
      Game={mapSizeX=1024,mapSizeZ=1024}; CMD={MOVE=10,ATTACK=20,STOP=0}
      function key(k,shift) return widget:KeyPress(k,{ctrl=true,alt=true,shift=shift},false) end
    ''')
    return lua

