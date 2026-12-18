REPENTANCE=true
local mod={AddCallback=function() end}
function RegisterMod() return mod end
local function yes() return true end
local function no() return false end
local function self(x) return x end
function Sprite() return {Load=yes} end
EntityType={ENTITY_PLAYER=1}
BabySubType={BABY_UNASSIGNED=0}
RoomType={ROOM_TREASURE=1,ROOM_BOSS=2}
ModCallbacks={}
PickupVariant={}
ButtonAction={}
Input={IsActionPressed=no}
local function player(id)
 return {Type=1,Variant=0,Index=id,Exists=yes,IsDead=no,GetMainTwin=self,GetBabySkin=function() return 0 end,IsCoopGhost=no,ToPlayer=function() error('ToPlayer invalid') end,GetPlayerType=function() return 0 end}
end
local live={player(1),player(2)}
local room={GetCenterPos=yes,GetType=function() return 1 end,IsFirstVisit=no}
function Game() return {GetRoom=function() return room end, GetNumPlayers=function() return #live end} end
local item={Type=5,Variant=100,SubType=1,OptionsPickupIndex=12,ToPickup=self}
Isaac={GetPlayer=function(i) return live[i+1] end,GetRoomEntities=function() return {item} end,WorldToRenderPosition=function() return {X=0,Y=0} end}
local label
Isaac.RenderScaledText=function(x) label=x end
dofile('fair_coop_items_hotfix/main.lua')
mod.renderIcon=yes
mod:onNewRoom()
mod:onUpdate()
assert(label=='P2')
label=nil
live={player(1)}
mod:onUpdate()
assert(not label)
live={player(1),player(3)}
mod:onUpdate()
assert(not label)
live={player(2),player(1)}
mod:onUpdate()
assert(label=='P2')
assert(#mod:playerToPedestals(nil)==0)
assert(mod:pedestalToPlayer({ToPickup=self,OptionsPickupIndex=0}).Index==1)
mod.playerToPedestals=function() return nil end
mod:onUpdate()
print('PASS: 2 players, disconnect, replacement, reordered slots, nil list')
