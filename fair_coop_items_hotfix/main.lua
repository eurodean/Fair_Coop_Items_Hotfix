-- Fair Co-Op Items by Amusedd | Disconnect Hotfix + multiplayer allocation
-- https://steamcommunity.com/sharedfiles/filedetails/?id=2678027825
local mod = RegisterMod("Fair Co-Op Items - Disconnect Hotfix", 1)
if not REPENTANCE then return end

local game = Game()
-- Enable only for local co-op. Raw controller events may differ between clients.
local localTransfers = false
local collectible = PickupVariant.PICKUP_COLLECTIBLE
local rooms = {
    [RoomType.ROOM_TREASURE] = true,
    [RoomType.ROOM_ANGEL] = true,
    [RoomType.ROOM_PLANETARIUM] = true,
}

-- Never retain entity userdata across callbacks. A dead or missing owner
-- releases the pickup without shifting everybody else's allocation.
local allocations, current = {}, nil
local function roster()
    local order, active = {}, {}
    local number = 0
    for i = 0, game:GetNumPlayers() - 1 do
        local p = Isaac.GetPlayer(i)
        if p and p:Exists() and p.Type == EntityType.ENTITY_PLAYER and p.Variant == 0 then
            local main = p:GetMainTwin()
            if main and main.Index == p.Index and p:GetBabySkin() == BabySubType.BABY_UNASSIGNED then
                number = number + 1
                if not p:IsDead() and not p:IsCoopGhost() then
                    local key = p.InitSeed
                    if not active[key] then
                        order[#order + 1] = key
                        active[key] = {number = number, controller = p.ControllerIndex,
                                       frame = p:GetPlayerType() + 1}
                    end
                end
            end
        end
    end
    return order, active
end

local function reset()
    allocations, current = {}, nil
end

local function newRoom()
    current = nil
    local room = game:GetRoom()
    local kind = room:GetType()
    if not rooms[kind] then return end
    local seed = room:GetSpawnSeed()
    current = allocations[seed]
    if current or not room:IsFirstVisit() then return end
    local order, active = roster()
    if #order < 2 then return end

    local originals, used = {}, {}
    for _, entity in ipairs(Isaac.GetRoomEntities()) do
        if entity.Type == EntityType.ENTITY_PICKUP then
            local pickup = entity:ToPickup()
            if pickup then
                used[pickup.OptionsPickupIndex] = true
                if pickup.Variant == collectible and pickup.SubType > 0 then
                    if pickup.Price ~= 0 then return end
                    originals[#originals + 1] = pickup
                end
            end
        end
    end
    if #originals == 0 then return end

    -- Preserve the original offerings. Each extra player gets a separate
    -- choice group, so picking one option cannot remove another player's.
    local group = 1000
    local function allocate(key)
        repeat group = group + 1 until not used[group]
        current.owners[group] = key
        return group
    end
    current = {slots = {}, owners = {}}
    for _, key in ipairs(order) do current.slots[key] = active[key].number end
    allocations[seed] = current
    -- A zero index means an independent reward. Share those out before
    -- rolling extras, keeping all members of a native choice together.
    local groups, assigned, choices = {}, 0, 1
    for _, pickup in ipairs(originals) do
        local old = pickup.OptionsPickupIndex
        local entry = old ~= 0 and groups[old]
        if not entry then
            local key = order[assigned % #order + 1]
            assigned = assigned + 1
            entry = {id = allocate(key), count = 0}
            if old ~= 0 then groups[old] = entry end
        end
        entry.count = entry.count + 1
        choices = math.max(choices, entry.count)
        pickup.OptionsPickupIndex = entry.id
    end
    local pool = game:GetItemPool()
    local rng = RNG()
    rng:SetSeed(seed, 35)
    local pos = originals[1].Position
    for i = assigned + 1, #order do
        local id = allocate(order[i])
        for option = 1, choices do
            local roll = rng:Next()
            local item = pool:GetCollectible(pool:GetPoolForRoom(kind, roll), false, roll)
            pos = room:FindFreePickupSpawnPosition(pos)
            local entity = Isaac.Spawn(EntityType.ENTITY_PICKUP, collectible, item, pos, Vector(0,0), nil)
            local pickup = entity and entity:ToPickup()
            if pickup then
                pickup.OptionsPickupIndex = id
                if option == 2 and game:GetLevel():IsAltStage() then
                    local sprite = pickup:GetSprite()
                    sprite:ReplaceSpritesheet(1, "gfx/items/collectibles/questionmark.png")
                    sprite:LoadGraphics()
                end
            end
        end
    end
end

local function ownerOf(pickup)
    if current and pickup.SubType > 0 and pickup.Price == 0 then
        return current.owners[pickup.OptionsPickupIndex]
    end
end

local function collide(_, pickup, other)
    local owner = ownerOf(pickup)
    if not owner or not other or not other:Exists() or other.Type ~= EntityType.ENTITY_PLAYER then return end
    local p = other:ToPlayer()
    local main = p and p:GetMainTwin()
    if not main or main.InitSeed == owner then return end
    local _, active = roster()
    if active[owner] then return true end
end

local function transfer()
    if not current then return end
    local order, active = roster()
    if #order < 2 then return end
    -- Resolve simultaneous presses against the same snapshot.
    local nextOwner, seen = {}, {}
    for i, key in ipairs(order) do
        local controller = active[key].controller
        if seen[controller] then return end
        seen[controller] = true
        if Input.IsActionTriggered(ButtonAction.ACTION_DROP, controller) then
            nextOwner[key] = order[i % #order + 1]
        end
    end
    for group, owner in pairs(current.owners) do
        current.owners[group] = nextOwner[owner] or owner
    end
end

local icon = Sprite()
icon:Load("gfx/ui/coop menu.anm2", true)
icon.Scale = Vector(0.5, 0.5)
icon:Play("Main", true)
local function render(_, pickup)
    local owner = ownerOf(pickup)
    if not owner then return end
    local _, active = roster()
    local info = active[owner]
    if not info then return end
    local pos = Isaac.WorldToRenderPosition(pickup.Position)
    Isaac.RenderScaledText("P" .. (current.slots[owner] or info.number), pos.X + 4, pos.Y - 15, 0.5, 0.5, 1, 1, 1, 1)
    icon:SetFrame(info.frame)
    icon:RenderLayer(0, Vector(pos.X - 6, pos.Y - 10), Vector(0,0), Vector(0,0))
end

mod:AddCallback(ModCallbacks.MC_POST_GAME_END, reset)
mod:AddCallback(ModCallbacks.MC_PRE_GAME_EXIT, reset)
mod:AddCallback(ModCallbacks.MC_POST_NEW_ROOM, newRoom)
if localTransfers then mod:AddCallback(ModCallbacks.MC_POST_UPDATE, transfer) end
mod:AddCallback(ModCallbacks.MC_PRE_PICKUP_COLLISION, collide, collectible)
mod:AddCallback(ModCallbacks.MC_POST_PICKUP_RENDER, render, collectible)
