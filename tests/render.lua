-- Disconnect regression from v1.5.1, exercised through the checkout loader.
REPENTANCE=true
local callbacks={}
function RegisterMod() return {AddCallback=function(_,k,f) callbacks[k]=f end} end
local function yes() return true end
local function no() return false end
local function self(x) return x end
function Sprite() return {Load=yes,Play=yes,SetFrame=yes,RenderLayer=yes} end
function Vector() return {X=0,Y=0} end
EntityType={ENTITY_PLAYER=1,ENTITY_PICKUP=5}
BabySubType={BABY_UNASSIGNED=0}
RoomType={ROOM_TREASURE=1,ROOM_BOSS=2,ROOM_ANGEL=3,ROOM_PLANETARIUM=4}
ModCallbacks=setmetatable({}, {__index=function(_,k) return k end})
PickupVariant={PICKUP_COLLECTIBLE=100}
local function player(id)
 return {Type=1,Variant=0,Index=id,InitSeed=id+100,Exists=yes,IsDead=no,GetMainTwin=self,
    GetBabySkin=function() return 0 end,IsCoopGhost=no,ToPlayer=function() error('ToPlayer invalid') end,
    GetPlayerType=function() return 0 end}
end
local live={player(1),player(2)}
local room={GetSpawnSeed=function() return 42 end,GetType=function() return 3 end,IsFirstVisit=yes}
function Game() return {IsGreedMode=no,GetRoom=function() return room end, GetNumPlayers=function() return #live end,
    GetItemPool=yes} end
function RNG() return {SetSeed=yes} end
local function item()
 return {Type=5,Variant=100,SubType=1,Price=0,OptionsPickupIndex=0,ToPickup=self}
end
local a,b=item(),item()
Isaac={GetPlayer=function(i) return live[i+1] end,GetRoomEntities=function() return {a,b} end,
    WorldToRenderPosition=Vector}
local label
Isaac.RenderScaledText=function(x) label=x end
function include(path) return dofile(path..'.lua') end
dofile('main.lua')
callbacks.MC_POST_NEW_ROOM()
local function draw(p)
    label=nil
    callbacks.MC_POST_PICKUP_RENDER(nil,p)
    return label
end
assert(draw(b)=='P2')
live[2].Exists=function() error('stale handle') end
live={player(1)}
assert(draw(b)=="FREE" and draw(a)=='P1')
live={player(1),player(3)}
live[2].Index=2 -- reused entity index, different identity
assert(draw(b)=="FREE" and draw(a)=='P1')
live={player(2),player(1)}
assert(draw(b)=='P2' and draw(a)=='P1')
live[1].GetMainTwin=function() return nil end
assert(draw(b)=="FREE" and draw(a)=='P1')
live={}
assert(draw(a)=="FREE" and draw(b)=="FREE")
assert(not draw(item()))
print('PASS: disconnect, stale handle, replacement, reordered slots, missing twin, empty roster')
