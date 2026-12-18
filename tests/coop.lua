-- Run from the mod directory with Lua 5.3.
REPENTANCE = true
RoomType = {ROOM_TREASURE=1, ROOM_ANGEL=2, ROOM_PLANETARIUM=3, ROOM_BOSS=4}
EntityType = {ENTITY_PLAYER=1, ENTITY_PICKUP=5}
PickupVariant = {PICKUP_COLLECTIBLE=100}
BabySubType = {BABY_UNASSIGNED=0}
ModCallbacks = setmetatable({}, {__index=function(_,k) return k end})
local cb, players, items, kind, seed, first, label = {}, {}, {}, 1, 123, true
local function noop() end
function RegisterMod() return {AddCallback=function(_,k,f) cb[k]=f end} end
function Vector(x,y) return {X=x,Y=y} end
function Sprite() return {Load=noop,Play=noop,SetFrame=noop,RenderLayer=noop} end
function RNG()
    local state
    return {SetSeed=function(_,s) state=s end, Next=function() state=state+1 return state end}
end
local room = {
    GetType=function() return kind end, GetSpawnSeed=function() return seed end,
    IsFirstVisit=function() return first end, FindFreePickupSpawnPosition=function(_,p) return p end
}
function Game()
    return {GetRoom=function() return room end, GetNumPlayers=function() return #players end,
        GetLevel=function() return {IsAltStage=function() return false end} end,
        GetItemPool=function() return {GetPoolForRoom=noop,GetCollectible=function(_,_,_,s) return s end} end}
end
local function self(x) return x end
local function player(i)
    return {Type=1, Variant=0, Index=i, InitSeed=100+i, ControllerIndex=i-1,
        GetMainTwin=self, ToPlayer=self, Exists=function(p) return not p.gone end,
        IsDead=function(p) return p.dead end, IsCoopGhost=function(p) return p.ghost end,
        GetBabySkin=function() return 0 end, GetPlayerType=function() return 1 end}
end
local function spawn(_,_,id)
    local p={Type=5, Variant=100, SubType=id, Price=0, OptionsPickupIndex=0,
             Position=Vector(0,0), ToPickup=self}
    items[#items+1]=p
    return p
end
Isaac = {GetPlayer=function(i) return players[i+1] end, GetRoomEntities=function() return items end,
         Spawn=spawn, WorldToRenderPosition=self, RenderScaledText=function(s) label=s end}
dofile("fair_coop_items_hotfix/main.lua")
local function enter(n,k,count)
    cb.MC_PRE_GAME_EXIT()
    players, items, kind, first = {}, {}, k, true
    for i=1,n do players[i]=player(i) end
    for i=1,count do spawn(nil,nil,7).OptionsPickupIndex=9 end
end
local function blocked(i,j) return cb.MC_PRE_PICKUP_COLLISION(nil,items[i],players[j]) end
local function draw(i)
    label=nil
    cb.MC_POST_PICKUP_RENDER(nil,items[i])
    return label
end
for n=1,4 do
    for k=1,3 do
        enter(n,k,1)
        cb.MC_POST_NEW_ROOM()
        assert(#items==n)
        for i=1,n do
            assert(draw(i)==(n>1 and "P"..i or nil))
            for j=1,n do assert((not blocked(i,j))==(i==j)) end
        end
        cb.MC_POST_NEW_ROOM()
        first=false
        cb.MC_POST_NEW_ROOM()
        assert(#items==n)
    end
end
enter(4,1,1)
cb.MC_POST_NEW_ROOM()
for _,field in ipairs({"dead","ghost","gone"}) do
    players[2][field]=true
    assert(not draw(2) and not blocked(2,1) and blocked(3,1))
    players[2]=player(2)
    assert(draw(2)=="P2" and blocked(2,1))
end
table.remove(players,2)
assert(not draw(2) and not blocked(2,1) and not blocked(3,2) and blocked(3,1))
enter(4,1,2)
cb.MC_POST_NEW_ROOM()
assert(#items==8)
for i=1,8,2 do
    assert(items[i].OptionsPickupIndex==items[i+1].OptionsPickupIndex)
    assert(not blocked(i,(i+1)/2))
end
enter(4,4,1)
cb.MC_POST_NEW_ROOM()
assert(#items==1 and items[1].OptionsPickupIndex==9)
enter(4,1,0)
cb.MC_POST_NEW_ROOM()
assert(#items==0)
enter(4,1,1)
items[1].Price=15
cb.MC_POST_NEW_ROOM()
assert(#items==1 and not blocked(1,2))
enter(4,1,1)
players[2].ghost=true
players[3].dead=true
cb.MC_POST_NEW_ROOM()
assert(#items==2 and draw(2)=="P4")
enter(4,1,3)
for _,p in ipairs(items) do p.OptionsPickupIndex=0 end
cb.MC_POST_NEW_ROOM()
assert(#items==4 and items[3].SubType==7 and draw(4)=="P4")
assert(not cb.MC_POST_UPDATE)
local file=assert(io.open("fair_coop_items_hotfix/main.lua"))
local source=file:read("*a")
file:close()
assert(load((source:gsub("local localTransfers = false","local localTransfers = true"))))()
ButtonAction={ACTION_DROP=1}
Input={IsActionTriggered=function(_,c) return c==3 end}
enter(4,1,1)
cb.MC_POST_NEW_ROOM()
cb.MC_POST_UPDATE()
assert(draw(4)=="P1" and not blocked(4,1) and blocked(4,4))
Input.IsActionTriggered=function() return true end
cb.MC_POST_UPDATE()
assert(draw(4)=="P2" and draw(2)=="P3")
print("Co-op callback simulations passed (1-4 players)")