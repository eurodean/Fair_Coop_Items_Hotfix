-- Coop v1.1.0 | Dom1ty & MistaTsoi
-- Based on Fair Co-Op Items v1.5 by Amusedd
-- https://steamcommunity.com/sharedfiles/filedetails/?id=2678027825
local mod = RegisterMod("Coop", 1)
if not REPENTANCE then return end
local game = Game()
local collectible = PickupVariant.PICKUP_COLLECTIBLE
local FREE = "FREE"
-- Experimental. Keep off until transfers are synchronized across peers.
local ENABLE_TRANSFERS = false
local RANGE, HOLD, TIMEOUT = 80, 15, 150
local rooms, current, pending, held, releaseLock = {}, nil, {}, {}, {}

-- Only retain scalar player identities between callbacks.
local function roster(withAim)
    local order, active, number = {}, {}, 0
    for i = 0, game:GetNumPlayers() - 1 do
        local p = Isaac.GetPlayer(i)
        if p and p:Exists() and p.Type == EntityType.ENTITY_PLAYER and p.Variant == 0 then
            local main = p:GetMainTwin()
            if main and main.Index == p.Index and p:GetBabySkin() == BabySubType.BABY_UNASSIGNED then
                number = number + 1
                local key = p.InitSeed
                if not p:IsDead() and not p:IsCoopGhost() and not active[key] then
                    order[#order+1] = key
                    active[key] = {number=number, pos=p.Position,
                        aim=withAim and p:GetFireDirection(), velocity=withAim and p.Velocity, frame=p:GetPlayerType()+1}
                end
            end
        end
    end
    return order, active
end

local function clearInput()
    if not ENABLE_TRANSFERS then return end
    pending, held, releaseLock = {}, {}, {}
end

local function reset()
    rooms, current = {}, nil
    clearInput()
end

local function newRoom()
    clearInput()
    current = nil
    local room = game:GetRoom()
    local kind = room:GetType()
    local treasure = kind == RoomType.ROOM_TREASURE
    if not treasure and kind ~= RoomType.ROOM_ANGEL and kind ~= RoomType.ROOM_DEVIL
        and kind ~= RoomType.ROOM_PLANETARIUM then return end
    if treasure and game:IsGreedMode() then return end
    local seed = room:GetSpawnSeed()
    current = rooms[seed]
    if current or not room:IsFirstVisit() then return end
    local order, active = roster()
    if #order < 2 then return end

    -- Snapshot before spawning. A native choice group is one reward.
    local groups, byOption, used = {}, {}, {}
    for _, entity in ipairs(Isaac.GetRoomEntities()) do
        if entity.Type == EntityType.ENTITY_PICKUP then
            local p = entity:ToPickup()
            if p then
                local old = p.OptionsPickupIndex
                used[old] = true
                if p.Variant == collectible and p.SubType > 0 then
                    if treasure and p.Price ~= 0 then return end
                    local group = old ~= 0 and byOption[old]
                    if not group then
                        group = {}
                        groups[#groups+1] = group
                        if old ~= 0 then byOption[old] = group end
                    end
                    group[#group+1] = p
                end
            end
        end
    end
    if #groups == 0 then return end
    current = {slots={}, owners={}, order=order}
    rooms[seed] = current
    for _, key in ipairs(order) do current.slots[key] = active[key].number end
    local index = 1000
    local function allocate(owner)
        repeat index = index + 1 until not used[index]
        current.owners[index] = owner
        return index
    end
    for i, group in ipairs(groups) do
        local owner = treasure and order[1] or order[i] or FREE
        local id = allocate(owner)
        for _, p in ipairs(group) do p.OptionsPickupIndex = id end
    end

    local rng = RNG()
    rng:SetSeed(seed,35)
    local pool = game:GetItemPool()
    local function copy(group, owner)
        local id = allocate(owner)
        for option, source in ipairs(group) do
            local roll = rng:Next()
            local item = pool:GetCollectible(pool:GetPoolForRoom(kind,roll),true,roll)
            local pos = room:FindFreePickupSpawnPosition(source.Position)
            local entity = Isaac.Spawn(EntityType.ENTITY_PICKUP,collectible,item,pos,Vector(0,0),nil)
            local p = entity and entity:ToPickup()
            if p then
                p.OptionsPickupIndex = id
                if source.Price ~= 0 then
                    p.ShopItemId = -1
                    p.AutoUpdatePrice = false
                    p.Price = source.Price
                end
                if treasure and option == 2 and game:GetLevel():IsAltStage() then
                    local sprite = p:GetSprite()
                    sprite:ReplaceSpritesheet(1,"gfx/items/collectibles/questionmark.png")
                    sprite:LoadGraphics()
                end
            end
        end
    end
    if treasure then
        for i = 2, #order do
            for _, group in ipairs(groups) do copy(group,order[i]) end
        end
    else
        for i = #groups+1, #order do copy(groups[(i-1)%#groups+1],order[i]) end
    end
end

local function ownerOf(p)
    if current and p and p.SubType > 0 then return current.owners[p.OptionsPickupIndex] end
end

local function nearby(key, pos, wanted, unlock)
    local best, distance = nil, unlock and 44*44 or RANGE*RANGE
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_PICKUP,collectible)) do
        local p = e:ToPickup()
        if (ownerOf(p) == key or (unlock and ownerOf(p) == FREE)) and (not wanted or wanted == p.OptionsPickupIndex) then
            local d = (p.Position.X-pos.X)^2 + (p.Position.Y-pos.Y)^2
            if d < distance or (d == distance and (not best or p.OptionsPickupIndex < best)) then
                best, distance = p.OptionsPickupIndex, d
            end
        end
    end
    return best
end

-- Use only simulated character state, never local keyboard or controller IDs.
local function slotFor(direction)
    if direction == Direction.UP then return 1 end
    if direction == Direction.RIGHT then return 2 end
    if direction == Direction.DOWN then return 3 end
    if direction == Direction.LEFT then return 4 end
end

local function update()
    if not current then return end
    local _, active = roster(true)
    local targets = {}
    for _, key in ipairs(current.order) do
        if active[key] then targets[current.slots[key]] = key end
    end
    for _, key in ipairs(current.order) do
        local info = active[key]
        local lock = releaseLock[key]
        if lock and (not info or not nearby(key,info.pos,lock,true)) then releaseLock[key] = nil end
        local preview = pending[key]
        if not info or not game:GetRoom():IsClear() then
            pending[key], held[key] = nil,nil
        else
            if preview then
                preview.ttl = preview.ttl-1
                if preview.ttl <= 0 or (preview.target ~= FREE and not active[preview.target])
                    or not nearby(key,info.pos,preview.id) then pending[key] = nil end
            end
            local slot = slotFor(info.aim)
            local velocity = info.velocity
            local still = velocity.X*velocity.X + velocity.Y*velocity.Y < 0.25
            local target = slot and targets[slot]
            local id = still and target and nearby(key,info.pos)
            if not id then
                held[key] = nil
            else
                if target == key then target = FREE end
                local h = held[key]
                if not h or h.id ~= id or h.target ~= target then
                    h = {id=id,target=target,frames=0}
                    held[key] = h
                end
                h.frames = h.frames+1
                if h.frames == HOLD then
                    pending[key] = {id=id,target=target,ttl=TIMEOUT}
                end
            end
        end
    end
end

local function collide(_,p,other)
    local owner = ownerOf(p)
    if not owner or not other or other.Type ~= EntityType.ENTITY_PLAYER or not other:Exists() then return end
    local player = other:ToPlayer()
    local main = player and player:GetMainTwin()
    if not main then return true end
    local key, id = main.InitSeed, p.OptionsPickupIndex
    if releaseLock[key] == id then return true end
    if owner == FREE then return end
    local _, active = roster()
    if not active[owner] then return end
    if key ~= owner then return true end
    local select = pending[key]
    if select and select.id == id then
        if game:GetRoom():IsClear() and (select.target == FREE or active[select.target]) then
            current.owners[id] = select.target
            if select.target == FREE then releaseLock[key] = id end
        end
        pending[key], held[key] = nil,nil
        return true
    end
end

local icon = Sprite()
icon:Load("gfx/ui/coop menu.anm2",true)
icon.Scale = Vector(0.5,0.5)
icon:Play("Main",true)
local function render(_,p)
    local owner = ownerOf(p)
    if not owner then return end
    local _, active = roster()
    local pos = Isaac.WorldToRenderPosition(p.Position)
    local function label(text,r,g,b)
        Isaac.RenderScaledText(text,pos.X+4,pos.Y-15,0.5,0.5,r,g,b,1)
    end
    if owner == FREE or not active[owner] then label("FREE",0.5,1,0.5); return end
    local select = ENABLE_TRANSFERS and pending[owner]
    if select and select.id == p.OptionsPickupIndex then
        local target = select.target
        local hint = " [TOUCH]"
        local text = "P"..current.slots[owner].." > "..(target == FREE and FREE or "P"..current.slots[target])
        label(text..hint,0.5,0.85,1)
        return
    end
    label("P"..current.slots[owner],1,1,1)
    icon:SetFrame(active[owner].frame)
    icon:RenderLayer(0,Vector(pos.X-6,pos.Y-10),Vector(0,0),Vector(0,0))
end

mod:AddCallback(ModCallbacks.MC_POST_GAME_END,reset)
mod:AddCallback(ModCallbacks.MC_PRE_GAME_EXIT,reset)
mod:AddCallback(ModCallbacks.MC_POST_NEW_ROOM,newRoom)
mod:AddCallback(ModCallbacks.MC_POST_PICKUP_RENDER,render,collectible)

if ENABLE_TRANSFERS then
    mod:AddCallback(ModCallbacks.MC_POST_UPDATE,update)
    mod:AddCallback(ModCallbacks.MC_PRE_PICKUP_COLLISION,collide,collectible)
    mod:AddCallback(ModCallbacks.MC_PRE_MOD_UNLOAD,function(_, unloading)
        if unloading == mod then clearInput() end
    end)
end
