-- Run from the mod directory with Lua 5.3.
REPENTANCE = true
RoomType = {ROOM_TREASURE=1, ROOM_ANGEL=2, ROOM_PLANETARIUM=3, ROOM_BOSS=4,ROOM_DEVIL=5}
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
local greed=false
local room = {IsClear=function() return true end,
    GetType=function() return kind end, GetSpawnSeed=function() return seed end,
    IsFirstVisit=function() return first end, FindFreePickupSpawnPosition=function(_,p) return p end
}
function Game()
    return {IsGreedMode=function() return greed end,IsPaused=function() return false end,GetRoom=function() return room end, GetNumPlayers=function() return #players end,
        GetLevel=function() return {IsAltStage=function() return false end} end,
        GetItemPool=function() return {GetPoolForRoom=noop,GetCollectible=function(_,_,decrease,s) assert(decrease) return s end} end}
end
local function self(x) return x end
local function player(i)
    return {Position=Vector(50,0), Type=1, Variant=0, Index=i, InitSeed=100+i, ControllerIndex=i-1,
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
Isaac = {FindByType=function() return items end,GetPlayer=function(i) return players[i+1] end, GetRoomEntities=function() return items end,
         Spawn=spawn, WorldToRenderPosition=self, RenderScaledText=function(s) label=s end}
dofile("Coop/main.lua")
local function enter(n,k,count)
    cb.MC_PRE_GAME_EXIT()
    players, items, kind, first = {}, {}, k, true
    for i=1,n do players[i]=player(i) end
    for i=1,count do spawn(nil,nil,7).OptionsPickupIndex=9 end
end
local function blocked(i,j) local f=cb.MC_PRE_PICKUP_COLLISION; return f and f(nil,items[i],players[j]) end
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
    assert(draw(2)=="FREE" and not blocked(2,1) and blocked(3,1))
    players[2]=player(2)
    assert(draw(2)=="P2" and blocked(2,1))
end
table.remove(players,2)
assert(draw(2)=="FREE" and not blocked(2,1) and not blocked(3,2) and blocked(3,1))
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
assert(#items==12 and items[3].SubType==7 and draw(10)=="P4")

local down={}
local entry=nil
Keyboard={KEY_ENTER=257,KEY_KP_ENTER=335,KEY_INSERT=260}
Options={OnlineChatEnabled=true}
ButtonAction={ACTION_DROP=1}
Input={IsActionPressed=function(_,c) return down[c] end}
Input.IsButtonTriggered=function(k,c) return c==0 and k==entry end
Input.IsButtonPressed=Input.IsButtonTriggered
local function frames(n) for _=1,n do cb.MC_POST_UPDATE() end end
local function confirmKey(k)
    entry=k or Keyboard.KEY_ENTER
    frames(1)
    entry=nil
    frames(1)
end
local function tap(i,n)
    down[i-1]=true
    frames(n or 1)
    down[i-1]=nil
    frames(1)
end
for k=2,5 do
    if k~=4 then
        for n=2,4 do
            enter(n,k,3)
            for _,p in ipairs(items) do p.OptionsPickupIndex=0; p.Price=-5 end
            cb.MC_POST_NEW_ROOM()
            assert(#items==math.max(3,n) and items[#items].Price==-5)
            if n==2 then assert(draw(3)=="FREE" and not blocked(3,1)) end
        end
    end
end
greed=true
enter(4,1,1)
cb.MC_POST_NEW_ROOM()
assert(#items==1)
greed=false
enter(4,1,2)
cb.MC_POST_NEW_ROOM()
tap(1,12)
assert(draw(1)=="P1")
for i=2,4 do
    tap(1)
    assert(draw(1)=="P1 > P"..i.." [ENTER]" and blocked(1,i))
end
assert(not Options.OnlineChatEnabled and blocked(1,1) and draw(2)=="P1 > P4 [ENTER]")
confirmKey()
assert(Options.OnlineChatEnabled)
assert(blocked(1,1) and draw(2)=="P4" and not blocked(2,4) and blocked(1,1))
tap(2)
frames(151)
assert(draw(3)=="P2")
tap(2)
players[2].Position=Vector(100,0)
frames(1)
assert(draw(3)=="P2")
enter(4,1,1)
cb.MC_POST_NEW_ROOM()
for i=1,4 do tap(1) end
assert(draw(1)=="P1 > FREE [ENTER]" and blocked(1,2))
players[1].Position=Vector(20,0)
assert(blocked(1,1))
confirmKey(Keyboard.KEY_KP_ENTER)
frames(3)
assert(blocked(1,1) and not blocked(1,2) and draw(1)=="FREE")
players[1].Position=Vector(100,0)
frames(1)
assert(not blocked(1,1))
tap(2)
players[3].dead=true
frames(1)
assert(draw(2)=="P2")
tap(2)
assert(draw(2)=="P2 > P4 ?")
tap(2)
tap(2)
assert(draw(2)=="P2 > P1 ?")
tap(2)
assert(draw(2)=="P2 > P2 ?" and blocked(2,2) and draw(2)=="P2")
enter(2,1,1)
cb.MC_POST_NEW_ROOM()
players[1].Position=Vector(200,0)
tap(1)
assert(Options.OnlineChatEnabled)
players[1].Position=Vector(50,0)
tap(1)
tap(1)
tap(1)
assert(draw(1)=="P1 > P1 [ENTER]" and not Options.OnlineChatEnabled)
confirmKey()
assert(draw(1)=="P1" and Options.OnlineChatEnabled)
tap(1)
frames(151)
assert(Options.OnlineChatEnabled and draw(1)=="P1")
tap(1)
cb.MC_POST_NEW_ROOM()
assert(Options.OnlineChatEnabled)
Options.OnlineChatEnabled=false
tap(1)
confirmKey()
assert(not Options.OnlineChatEnabled)
local function checkFallback(options)
    Options=options
    enter(2,1,1)
    cb.MC_POST_NEW_ROOM()
    tap(1)
    assert(draw(1)=="P1 > P2 [INS]")
    confirmKey()
    assert(draw(1)=="P1 > P2 [INS]" and blocked(1,2))
    confirmKey(Keyboard.KEY_INSERT)
    assert(draw(1)=="P2")
end
checkFallback(nil)
checkFallback(setmetatable({}, {__index=function() return true end,
    __newindex=function() error("read only") end}))
checkFallback(setmetatable({}, {__index=function() return true end,__newindex=noop}))
Options={OnlineChatEnabled=true}
enter(2,1,1)
cb.MC_POST_NEW_ROOM()
tap(1)
entry=Keyboard.KEY_ENTER
frames(2)
assert(not Options.OnlineChatEnabled and draw(1)=="P2")
entry=nil
frames(1)
assert(Options.OnlineChatEnabled)
print("PASS: missing, read-only, ignored writes, Insert fallback and Enter release")
print("PASS: Enter, keypad, self-confirm, no nearby pickup, chat restoration and missing API")
print("PASS: reward groups, prices, 1-4 players, preview, confirm, FREE, long press, timeout, cancellation")
