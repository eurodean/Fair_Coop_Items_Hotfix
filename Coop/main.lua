-- Coop v1.1.0 | Dom1ty & MistaTsoi
-- Based on Fair Co-Op Items v1.5 by Amusedd
-- https://steamcommunity.com/sharedfiles/filedetails/?id=2678027825
local mod = RegisterMod("Coop", 1)
if not REPENTANCE then return end
local game = Game()
local collectible = PickupVariant.PICKUP_COLLECTIBLE
local FREE = "FREE"
local RANGE, TAP, TIMEOUT = 80, 8, 150
local rooms, current, pending, held, releaseLock = {}, nil, {}, {}, {}

-- Only retain scalar player identities between callbacks.
local function roster()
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
                    active[key] = {number=number, controller=p.ControllerIndex, pos=p.Position,
                        enabled=p.ControlsEnabled ~= false, frame=p:GetPlayerType()+1}
                end
            end
        end
    end
    return order, active
end

-- Raw Enter cannot consume the native chat event. Only bind it when
-- the engine reports chat disabled. Some builds expose a read-only flag.
local restoreChat, warned, readOnly = false, false, false
local function readChat()
    local ok, value = pcall(function() return Options.OnlineChatEnabled end)
    if ok and type(value) == "boolean" then return value end
end

local function chatGuard(wanted)
    if not wanted and not restoreChat then return end
    local value = readChat()
    if wanted then
        if value == false then return true end
        if value == true and not readOnly then
            local ok = pcall(function() Options.OnlineChatEnabled = false end)
            if ok then
                local after = readChat()
                if after ~= true then restoreChat = true end
                if after == false then return true end
            end
            readOnly = true
        end
        if not warned and Isaac.DebugString then
            Isaac.DebugString("[Coop] Chat cannot be disabled. Using Insert for transfers.")
            warned = true
        end
        return false
    end
    if value ~= true then
        pcall(function() Options.OnlineChatEnabled = true end)
    end
    restoreChat = readChat() ~= true
end

local function clearInput()
    chatGuard(false)
    readOnly = false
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

local function cycle(key, info, active)
    local prev = pending[key]
    local id = prev and prev.id or nearby(key,info.pos)
    if not id then return end
    local choices = {}
    for _, k in ipairs(current.order) do
        if active[k] then choices[#choices+1] = k end
    end
    choices[#choices+1] = FREE
    local from = prev and prev.target or key
    for i, k in ipairs(choices) do
        if k == from then
            local target = choices[i%#choices+1]
            pending[key] = {id=id,target=target,ttl=TIMEOUT,controller=info.controller}
            return
        end
    end
end

local function confirm(key, selection)
    if selection.target ~= key then
        current.owners[selection.id] = selection.target
        if selection.target == FREE then releaseLock[key] = {id=selection.id} end
    end
    pending[key] = nil
end

local function update()
    if not current then chatGuard(false); return end
    if game:IsPaused() or not game:GetRoom():IsClear() then clearInput(); return end
    local order, active = roster()
    local controllers, keyboardPending = {}, false
    for _, key in ipairs(order) do
        local c = active[key].controller
        controllers[c] = (controllers[c] or 0)+1
    end
    for _, key in ipairs(current.order) do
        local info = active[key]
        local select = pending[key]
        if releaseLock[key] and (not info or not nearby(key,info.pos,releaseLock[key].id,true)) then
            releaseLock[key] = nil
        end
        if not info or not info.enabled or controllers[info.controller] ~= 1 or info.controller < 0 then
            pending[key], held[key] = nil,nil
        else
            if select then
                select.ttl = select.ttl-1
                if select.controller ~= info.controller or select.ttl <= 0 or (select.target ~= FREE and not active[select.target])
                    or not nearby(key,info.pos,select.id) then pending[key] = nil end
            end
            -- Sample DROP on release only. Never intercept the game's long press.
            if Input.IsActionPressed(ButtonAction.ACTION_DROP,info.controller) then
                held[key] = (held[key] or 0)+1
                if held[key] > TAP then pending[key] = nil end
            elseif held[key] then
                if held[key] <= TAP then cycle(key,info,active) end
                held[key] = nil
            end
            if info.controller == 0 and pending[key] then
                local preview = pending[key]
                local previous = preview.enter
                preview.enter = chatGuard(true)
                -- Never accept a key on the frame the prompt changes.
                if select == preview and previous == preview.enter and not held[key] then
                    if preview.enter then
                        if Input.IsButtonTriggered(Keyboard.KEY_ENTER,0) or
                           Input.IsButtonTriggered(Keyboard.KEY_KP_ENTER,0) then confirm(key,preview) end
                    elseif Input.IsButtonTriggered(Keyboard.KEY_INSERT,0) then
                        confirm(key,preview)
                    end
                end
                keyboardPending = pending[key] ~= nil
            end
        end
    end
    -- Wait for key-up before restoring chat, including on self-confirm.
    if not keyboardPending and restoreChat and not Input.IsButtonPressed(Keyboard.KEY_ENTER,0)
        and not Input.IsButtonPressed(Keyboard.KEY_KP_ENTER,0) then chatGuard(false) end
end

local function collide(_,p,other)
    local owner = ownerOf(p)
    if not owner or not other or other.Type ~= EntityType.ENTITY_PLAYER or not other:Exists() then return end
    local player = other:ToPlayer()
    local main = player and player:GetMainTwin()
    if not main then return true end
    local key, id = main.InitSeed, p.OptionsPickupIndex
    if releaseLock[key] and releaseLock[key].id == id then return true end
    if owner == FREE then return end
    local _, active = roster()
    if not active[owner] then return end
    if key ~= owner then return true end
    local select = pending[key]
    if select and select.id == id then
        if select.controller > 0 and active[key].controller == select.controller
            and not held[key] and active[key].enabled and game:GetRoom():IsClear()
            and (select.target == FREE or active[select.target]) then
            confirm(key,select)
        end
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
    local select = pending[owner]
    if select and select.id == p.OptionsPickupIndex then
        local target = select.target
        local hint = select.controller == 0 and (select.enter and " [ENTER]" or " [INS]") or " ?"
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
mod:AddCallback(ModCallbacks.MC_POST_UPDATE,update)
mod:AddCallback(ModCallbacks.MC_PRE_PICKUP_COLLISION,collide,collectible)
mod:AddCallback(ModCallbacks.MC_POST_PICKUP_RENDER,render,collectible)

mod:AddCallback(ModCallbacks.MC_PRE_MOD_UNLOAD,function(_, unloading)
    if unloading == mod then clearInput() end
end)
