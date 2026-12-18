-- Fair Co-Op Items v1.5 by Amusedd | Unofficial disconnect hotfix v1.5.1
-- https://steamcommunity.com/sharedfiles/filedetails/?id=2678027825
local mod_name = "Fair Co-Op Items - Disconnect Hotfix";
local mod = RegisterMod(mod_name, 1);
local game = Game();
local modenabled = false
local fakeplayers = false
local data = {false, true, false, true, true}

local changeOwnerFix = true
local taintedKeeper = false
local satanicBible = false 
local tempTakeAway = false
local voidSaveItemIDs = {}
local voidSavePositions = {}
local voidSaveOptionIndexes = {}
local spawnBossItems = true


local cachedPedestal

if not REPENTANCE then return end

local players = {}
local roomIndices = {}
local realPlayers = 0

function mod:validPlayer(player)
    
    return player ~= nil and player:Exists() and player.Type == EntityType.ENTITY_PLAYER and player.Variant == 0 and player:IsDead() == false and player:GetMainTwin() ~= nil and player:GetMainTwin().Index == player.Index and player:GetBabySkin() == BabySubType.BABY_UNASSIGNED and player:IsCoopGhost() == false
end

function mod:reloadActivePlayers()
    players = {}
    roomIndices = {}
    realPlayers = 0
    for i = 1, Game():GetNumPlayers() do
        local player = Isaac.GetPlayer(i - 1)
        if mod:validPlayer(player) then
            --Isaac.ConsoleOutput("Player " .. player:GetName() .. " at " .. i  .. " is valid \n")
            table.insert(players, player)
            roomIndices[#players] = player.Index
            realPlayers = realPlayers + 1
        end
    end
    modenabled = realPlayers > 1
end

function mod:getPlayerID(player)
    for i = 1, #players do
        if players[i].Index == player.Index then
            return i
        end
    end
    return 0
end

-- Player Icon Sprites
local playerIcon = Sprite()
playerIcon:Load("gfx/ui/coop menu.anm2", true);

function mod:renderIcon(sprite, frame, X, Y)
    sprite.Scale = Vector(0.50, 0.50)
    sprite:Play("Main", true)
    sprite:SetFrame(frame)
    sprite:RenderLayer(0,Vector(X, Y), Vector(0,0), Vector(0,0))
end

function isRightRoom()
    level = Game():GetRoom():GetType()
    return level == RoomType.ROOM_ANGEL or level == RoomType.ROOM_PLANETARIUM or level == RoomType.ROOM_TREASURE or (level == RoomType.ROOM_BOSS and Game():GetRoom():IsClear())
end

function mod:getItem()
    seeds = Game():GetSeeds();
    currentRoom = Game():GetRoom()
    item_pool = Game():GetItemPool();
    game_seed = seeds:GetNextSeed();
    room_type = currentRoom:GetType();
    item_pool_for_room = item_pool:GetPoolForRoom(room_type, game_seed);
    return item_pool:GetCollectible(item_pool_for_room, false, game_seed);
end

function mod:pedestalToPlayer(item)
    item = item:ToPickup()
    if item.OptionsPickupIndex > 10 then
        return players[item.OptionsPickupIndex % 10]
    else
        return players[1]
    end
end

function mod:preventTouch(Pickup, EntityPlayer)

end

function mod:samePlayer(player1, player2)
    if player1 ~= nil and player2 ~= nil then
        p1ID = mod:getPlayerID(player1:GetMainTwin())
        p2ID = mod:getPlayerID(player2:GetMainTwin())
        if p1ID == p2ID then
            return true
        else
            return false
        end
    end
    return false
end


function mod:spawnExtraItems()
    room = Game():GetRoom()
    pos = room:GetCenterPos()
    if room:IsFirstVisit() and modenabled then 
        local entities = Isaac.GetRoomEntities()
        doubleItem = false
        itemcount = 0
        for i = 1, #entities do
            local e = entities[i]
            if e.Type == 5 and e.Variant == 100 then
                pos = e.Position
                itemcount = itemcount + 1
                e = e:ToPickup()
                playerOneID = 1
                e.OptionsPickupIndex = playerOneID + 10
                if itemcount > 2 then
                    e:Remove()
                end
            end
        end
        doubleItem = itemcount > 1
        for i = 2, #players do
            player = players[i]
            id = mod:getPlayerID(player) + 10
            pos = room:FindFreePickupSpawnPosition(pos)
            local e = Isaac.Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE, mod:getItem(), pos , Vector(0,0), nil)
            e = e:ToPickup()
            e.OptionsPickupIndex = id
            if doubleItem then
                pos = room:FindFreePickupSpawnPosition(pos)
                e = Isaac.Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE, mod:getItem(), pos, Vector(0,0), nil)
                e = e:ToPickup()
                if Game():GetLevel():IsAltStage() then
                    sprite = e:GetSprite();
                    sprite:ReplaceSpritesheet(1, "gfx/items/collectibles/questionmark.png");
                    sprite:LoadGraphics();
                end
                e.OptionsPickupIndex = id
            end
        end
    end
end



function mod:onNewRoom()
    mod:checkPlayers()
    room_type = Game():GetRoom():GetType()
    if mod:isValidRoom(room_type) then
        mod:spawnExtraItems()
    end
end

function mod:isValidRoom(room_type)
    return room_type == RoomType.ROOM_ANGEL or room_type == RoomType.ROOM_PLANETARIUM or room_type == RoomType.ROOM_TREASURE
end

function mod:onPostPickup(EntityPlayer)
    room = Game():GetRoom()
    if modenabled and room:GetType() == RoomType.ROOM_BOSS and room:IsClear() then
        EntityPlayer = EntityPlayer:ToPlayer()
        pedestal = getClosest(EntityPlayer.Position, EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE)
        if pedestal then
            pedestal = pedestal:ToPickup()
            player = players[mod:getPlayerID(mod:nextPlayer(EntityPlayer))]
            if player ~= nil and pedestal.SubType ~= 0 then
                pedestal.OptionsPickupIndex = mod:getPlayerID(player) + 10
            end
        end
    end
end

function getClosest(pos, typ, var, sub)
    if not (pos and typ) then return end
    local ents = Isaac.FindByType(typ, var or -1, sub or -1)

    local closest
    local dist = 99999

    for _, ent in pairs(ents) do
        local d = pos:Distance(ent.Position)

        if d < dist then
            closest = ent
            dist = d
        end
    end

    return closest
end

function mod:getPedestals()
    entities = Isaac.GetRoomEntities()
    pedestals = {}
    for i = 1, #entities do
        local e = entities[i]
        if e.Type == 5 and e.Variant == 100 and e:ToPickup().SubType ~= 0 then
            table.insert(pedestals,e)
        end
    end
    return pedestals    
end


function mod:playerToPedestals(player)
    if not player or not player:Exists() then return {} end
    myItems = {}
    it = mod:getPedestals()
    for i = 1, #it do
        pedestal = it[i]
        if mod:samePlayer(player, mod:pedestalToPlayer(pedestal)) then
            table.insert(myItems, pedestal)
        end
    end
    return myItems
end

function mod:checkPlayers()
    mod:reloadActivePlayers()
end

function mod:nextPlayer(player)
    id = mod:getPlayerID(player)
    finalplayer = players[id + 1]
    if finalplayer == nil then
        finalplayer = players[1]
    end
    return finalplayer
end
-- Resolve the original pedestal slots using current entities only.
-- During a disconnect old EntityPlayer userdata may already be invalid.
local function refreshRoomPlayers()
    local current = {}
    local count = game:GetNumPlayers()
    if count < #roomIndices then return false end
    for i = 0, count - 1 do
        local p = Isaac.GetPlayer(i)
        if p and p:Exists() then current[p.Index] = p end
    end
    local live = {}
    for slot, index in ipairs(roomIndices) do
        if not current[index] then return false end
        live[slot] = current[index]
    end
    players = live
    return true
end

function mod:onUpdate()
    --mod:reloadActivePlayers()
    --modenabled = realPlayers > 1
    room = Game():GetRoom()
    if modenabled then
        if room:GetType() == RoomType.ROOM_BOSS and room:IsClear() then
            mod:bossPlayerOneFix()
        end
        if isRightRoom() then
            if not refreshRoomPlayers() then return end
            mod:checkForInput()
            for i = 1, #players do
                local player = players[i]
                local pedestals = mod:playerToPedestals(player) or {}
                if #pedestals > 0 then
                    for j = 1, #pedestals do
                        pedestal = pedestals[j]
                        pos = Isaac.WorldToRenderPosition(pedestal.Position)
                        Isaac.RenderScaledText("P" .. i, pos.X + 4, pos.Y - 15, 0.50, 0.50, 255, 255, 255, 255)
                        mod:renderIcon(playerIcon, player:GetPlayerType() + 1, pos.X -6, pos.Y - 10)
                    end
                end
            end
        end
    end
end

function mod:playerCheck()
    for i = 1, #players do
        --Isaac.ConsoleOutput("Player " .. i .. " is " .. players[i]:GetName() .. "\n")
    end
end

function mod:onNewLevel()
    spawnBossItems = true
end

function mod:checkForInput()
    if Input.IsActionPressed(ButtonAction.ACTION_DROP, 0) then
       mod:changePedestalOwner(players[1])
    elseif Input.IsActionPressed(ButtonAction.ACTION_DROP, 1) then
        mod:changePedestalOwner(players[2])
    elseif Input.IsActionPressed(ButtonAction.ACTION_DROP, 2) then
        mod:changePedestalOwner(players[3])
    elseif Input.IsActionPressed(ButtonAction.ACTION_DROP, 3) then
        mod:changePedestalOwner(players[4])
    end
end


function mod:changePedestalOwner(EntityPlayer)

end

function mod:bossPlayerOneFix()
    if modenabled == false or Game():GetRoom():GetType() ~= RoomType.ROOM_BOSS then
        return
    end
    currentRoom = Game():GetRoom()
    list = mod:getPedestals()
    for e = 1, #list do
        pedestal = list[e]
        pedestal = pedestal:ToPickup()
        if mod:isPlayerPedestal(pedestal) == false then
            pedestal.OptionsPickupIndex = 10 + 1
        end
    end
end

function mod:isPlayerPedestal(pedestal)
    pedestal = pedestal:ToPickup()
    return (pedestal.OptionsPickupIndex > 10 and pedestal.OptionsPickupIndex % 10 ~= 0)
end

mod:AddCallback(ModCallbacks.MC_PRE_PICKUP_COLLISION, mod.preventTouch,  PickupVariant.PICKUP_COLLECTIBLE)
mod:AddCallback(ModCallbacks.MC_POST_NEW_ROOM, mod.playerCheck)
mod:AddCallback(ModCallbacks.MC_POST_RENDER, mod.onUpdate)
mod:AddCallback(ModCallbacks.MC_POST_NEW_ROOM, mod.onNewRoom)
mod:AddCallback(ModCallbacks.MC_POST_NEW_LEVEL, mod.onNewLevel)
--mod:AddCallback(ModCallbacks.MC_POST_ITEM_PICKUP, mod.onPostPickup)
