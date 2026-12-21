---@diagnostic disable: lowercase-global
local APCli = require("lua-apclientpp")

require("utils")
require("ranksanity_utils")
require("area_ranksanity_utils")

local GameName = "Tetris Effect: Connected"
local APVersion = { 0, 6, 7 }
local modVersion = { ["mayor"] = 0, ["minor"] = 3, ["build"] = 0 }
local items_handling = APCli.Permission.AUTO_ENABLED
local message_format = APCli.RenderFormat.ANSI

message_handling_all = true


ap = nil ---@type APClient Current Archipelago instance
GameOptions = nil ---@type table Complete list of game options obatined from the multiworld
isGameCompleted = false -- Is the game completed?
checkedLocations = {} ---@type {[integer]: boolean} Contains all locations confirmed as released on the multiworld
LocationsToCheck = {} ---@type integer[] Locations to be checked in the next ap poll loop
full_server = nil ---@type string Server from the last connection of the session. Includes port
server = nil ---@type string Server from the last connection of the session
port = nil ---@type string Port from the last connection
slot = nil ---@type string Slot from the last connection of the session
password = nil ---@type string Password from the last connection of the session
isDeathLink = false -- Specifies if death link is enabled
DeathLinkType = 0 -- What type of death link was given by the multiworld
ZenStoryByAreas = false -- Specifies if the stage unlocking is by areas or by individual stages
EffectModeEnabled = false -- Specifies if the Effect modes are included
ExcludedModes = {} ---@type string[] Effect modes excluded in the multiworld
RanksanityEnabled = false --Specifies if ranksanity is enabled
ZoneUnlocked = false -- Specifies if the player is able to use their zone
LevelsToComplete = 0 -- Total amount of levels for the player to access the goal area
StagesCompleted = 0 -- Total stages completed of this randomizer
local GroupedZoneLocations = false
local AllowTricksOnEffectType = 0

local UnlockedZenLevels = MakeSet(26)
local UnlockedEffectLevels = MakeSet(16)
local UnlockedGroups = MakeSet(10)

local TSpinNum = 0
local BackToBackNum = 0
local BackToBackRen = 0
local TetrisNum = 0
local IsFirstConnection = true


---Checks if the given Effect mode has been unlocked
---@param levelIndex integer
---@return boolean
function APOasisIsLevelUnlocked(levelIndex)
    if not UnlockedEffectLevels[levelIndex] then return true end
    return false
end



---Checks if the given area is unlocked
---@param areaIndex integer
---@return boolean
function APZenIsAreaUnlocked(areaIndex)
    if not UnlockedGroups[areaIndex] then return false end
    return true
end


---Checks if the given stage is unlocked
---@param stageIndex integer
---@return boolean
function APZenIsStageUnlocked(stageIndex)
    --print(tostring(stageIndex))
    if stageIndex == 26 then
        PrettyPrint("Metamorphosis is checking access rule: " .. tostring(LevelsToComplete) .. " with " .. tostring(StagesCompleted) .. " levels cleared")
        if StagesCompleted < LevelsToComplete or not UnlockedZenLevels[26] then return false end
        PrettyPrint("Metamorphosis has been unlocked!")
        return true
    end
    if stageIndex > 26 then return true end
    return UnlockedZenLevels[stageIndex]
end



---Sends all rank locations from the given Stage based on the score given and the game's current difficulty.
---Alternatively, it sends rank locations from the effect mode index given as Stage, based on a given rank value on Score if IsEffect is set to true
---@param Score integer Either score obtained or a ScoreRankType value
---@param Stage integer Zen stage or GameResultType value
---@param Difficulty integer What difficulty is the player on. Ignored if trying to check out from Effect mode
---@param IsEffect? boolean Are we on effect mode?
function APCheckRank(Score, Stage, Difficulty, IsEffect)
    if ap == nil then return end
    if IsEffect == nil or not IsEffect then
        if Difficulty == 0 then
            PrettyPrint("Refused rank checking due to difficulty being 0")
            return
        end
        local CurrentRank = RequestRank(Score, Stage, Difficulty)
        --PrettyPrint("RequestRank reported " .. tostring(#CurrentRank) .. " obtained ranks")
        local StageName = ZenLevels[Stage]
        for _, value in ipairs(CurrentRank) do
            local item_name = string.format("%s: %s Rank", StageName, value)
            local item_id = ap:get_location_id(item_name)
            if item_id ~= nil then
                SendLocation(item_id)
            else PrettyPrint("Attempted to send location but it was not found. Item: " .. item_name) end
        end
    else
        local StageName = nil
        if Stage == 17 then -- Obtain which Playlist mode are we playing, or QuickPlay if we aren't
            ---@type ATPStageManager_C
            local StageManager = FindFirstOf("TPStageManager_C")
            if StageManager ~= nil then
                local IsQuickPlay = false
                local res = {}
                StageManager.ModeBehavior:IsQuickPlay(res)
                for _, value in pairs(res) do IsQuickPlay = value end
                
                if not IsQuickPlay then StageName = EffectLevels[8 + StageManager.ModeBehavior.PlayListKind]
                else StageName = EffectLevels[7] end
            end
        else
            StageName = EffectLevels[GameResultToModeID[Stage]] -- Get the name if it's some other stage emode
        end
        PrettyPrint("Sending ranks of Effect mode " .. StageName)
        for _, value in ipairs(GetObtainedRanks(Score)) do
            local item_name = string.format("%s: %s Rank", StageName, value)
            local item_id = ap:get_location_id(item_name)
            if item_id ~= nil then
                SendLocation(item_id)
            else PrettyPrint("Attempted to send location but it was not found. Item: " .. item_name)
            end
        end
    end
    --print(CurrentRank)
end



---Sends all ranks from the given area based on the score and difficulty given
---@param Score integer
---@param Area integer
---@param Difficulty integer
function APSendAreaRankChecks(Score, Area, Difficulty)
    if Difficulty == 0 then return end
        for _, Rank in ipairs(RequestAreaRank(Score, Area, Difficulty)) do
            local item_name = string.format("Area %q: %s Rank", Area, Rank)
            local item_id = ap:get_location_id(item_name)
            if item_id ~= nil then
                SendLocation(item_id)
            else PrettyPrint("Attempted to send location but it was not found. Item: " .. item_name)
            end
        end
end



---Sets the given stage or mode index as cleared and sends it's corresponding location
---@param Stage integer
---@param IsEffect boolean Set to true if the stage index is an effect mode
function APClearStage(Stage, IsEffect)
    local item_name = ""
    if Stage == 26 then GameGoal() end
    if IsEffect == nil or not IsEffect then
        local StageName = ZenLevels[Stage]
        item_name = string.format("%s Stage Cleared", StageName)
    else
        local StageName = ""
        if Stage == 17 then -- Obtain which Playlist mode are we playing, or QuickPlay if we aren't
            ---@type ATPStageManager_C
            local StageManager = FindFirstOf("TPStageManager_C")
            if StageManager ~= nil then
                local IsQuickPlay = false
                local res = {}
                StageManager.ModeBehavior:IsQuickPlay(res)
                for _, value in pairs(res) do IsQuickPlay = value end
                
                if not IsQuickPlay then StageName = EffectLevels[8 + StageManager.ModeBehavior.PlayListKind]
                else StageName = EffectLevels[7] end
            end
        else
            StageName = EffectLevels[GameResultToModeID[Stage]] -- Get the name if it's some other stage emode
        end
        item_name = string.format("%s Mode Cleared", StageName)
    end
    item_id = ap:get_location_id(item_name)
    if item_id ~= nil then SendLocation(item_id) else PrintToAll("Error! Couldn't send stage clear!") end
end



---Calculates and sends trick locations with the given paramaters as a state update 
---@param LinesCleared integer Amount of lines cleared
---@param TSpinType integer 0 means no t spin, 1 means mini t spin, 2 means normal t spin
---@param ComboAmount integer Combo amount, if any
---@param WasB2B boolean Did we got a back to back action?
---@param WasAllClear boolean Did this action resulted in an all clear?
---@param InEffect? integer If this is called on an Effect mode, set this to the modes id
function APDoTrickChecks(LinesCleared, TSpinType, ComboAmount, WasB2B, WasAllClear, InEffect)
    if InEffect ~= nil then
        if AllowTricksOnEffectType == 0 then return
        elseif AllowTricksOnEffectType == 1 and (InEffect ~= 0 or InEffect ~= 1) then return
        elseif AllowTricksOnEffectType == 2 and (InEffect == 11 or InEffect == 12 or InEffect == 13) then return
        end
    end
    if LinesCleared == 4 then TetrisNum = TetrisNum + 1 end
    if TSpinType ~= 0 then TSpinNum = TSpinNum + 1 end
    if ComboAmount == 4 then SendNext(ap:get_location_id("Made a 4 line combo 1 times")) end
    if WasB2B then BackToBackNum = BackToBackNum + 1 end
    if WasAllClear then SendNext(ap:get_location_id("Made 1 all clear")) end
    if TSpinType == 2 and LinesCleared == 3 then SendNext(ap:get_location_id("Made 1 T-spin triple")) end
    if TetrisNum >= 6 then
        SendNext(ap:get_location_id("Made 6 Tetris line clears"))
        TetrisNum = 0
    end
    if TSpinNum >= 4 then
        SendNext(ap:get_location_id("Made 4 T-Spins"))
        TSpinNum = 0
    end
    if BackToBackNum >= 3 then
        SendNext(ap:get_location_id("Made 3 back-to-backs"))
        BackToBackNum = 0
    end
end


--- Sends zone-related trick locations checks based on the provided amount of lines cleared
--- @param LinesCleared integer Amount of lines cleared on zone
function APSendZoneChecks(LinesCleared)
    if GroupedZoneLocations then
        if LinesCleared >= 8 then SendNext(ap:get_location_id("Made 1 octotris")) end
        if LinesCleared >= 12 then SendNext(ap:get_location_id("Made 1 dodecatris")) end
        if LinesCleared >= 16 then SendNext(ap:get_location_id("Made 1 decahexatris")) end
        if LinesCleared >= 18 then SendNext(ap:get_location_id("Made 1 perfectris")) end
        if LinesCleared >= 20 then SendNext(ap:get_location_id("Made 1 ultimatris")) end
        if LinesCleared >= 21 then SendNext(ap:get_location_id("Made 1 kirbtris")) end
    else
        if LinesCleared >= 8 and LinesCleared < 12 then SendNext(ap:get_location_id("Made 1 octotris"))
        elseif LinesCleared >= 12 and LinesCleared < 16 then SendNext(ap:get_location_id("Made 1 dodecatris"))
        elseif LinesCleared >= 16 and LinesCleared < 18 then SendNext(ap:get_location_id("Made 1 decahexatris"))
        elseif LinesCleared >= 18 and LinesCleared < 20 then SendNext(ap:get_location_id("Made 1 perfectris"))
        elseif LinesCleared == 20 then SendNext(ap:get_location_id("Made 1 ultimatris"))
        elseif LinesCleared >= 21 then SendNext(ap:get_location_id("Made 1 kirbtris")) end
    end
end



-- Sends a deathlink to the multiworld from this player
function APSendDeathLink()
    if ap ~= nil and isDeathLink then
        PrettyPrint("[Deathlink] Player topped out, releasing the hounds")
        ap:Bounce({ cause = ap:get_slot() .. " stacked too high.", source = slot, time = os.time(os.date("!*t")) }, nil, nil, {"DeathLink"})
        isDeathLink = false
        ExecuteWithDelay(200, function ()
            isDeathLink = true
        end)
    end
end



function Connect(_server, _slot, _password)
    full_server = _server
    slot = _slot
    password = _password

    function OnSocketConnected()
        PrettyPrint("[Archipelago] Socket connected succesfully")
    end

    ---@param reason string
    function OnSocketError(reason)
        print(reason)
        StylePrintToAll("[Archipelago] An error ocurred connecting socket: " .. reason, MessageStyle.warning)
    end

    function OnSocketDisconnected()
        StylePrintToAll("[Archipelago] Connection to archipelago was lost. Reconnecting...", MessageStyle.error)
        StagesCompleted = 0
    end

    function HandleRoomInfo()
        PrettyPrint("[Archipelago] Room info step begin")
        ap:ConnectSlot(slot, password, items_handling, { "Lua-APClientPP" }, APVersion)
    end

    ---@param RSlotData {[string]: any}
    function OnSlotConnect(RSlotData)
        StylePrintToAll("[Archipelago] Slot succesfully connected", MessageStyle.info)

        --print("Locations checked are: " .. table.concat(ap.checked_locations, ", "))
        --print("Locations missing: " .. table.concat(ap.missing_locations, ", "))
        LocationsMissing = ap.missing_locations
        GameOptions = RSlotData
        for key, value in pairs(GameOptions) do
            PrettyPrint("[Archipelago] [Room Info] " .. key .. ": " .. tostring(value))
        end
        --PrettyPrint("[Archipelago] [Room Info] Getting locations")
        --for _, id in ipairs(ap.checked_locations) do
        --    CheckLocation(id)
        --end

        PrettyPrint("[Archipelago] [Room Info] Checking for DeathLink")
        if GameOptions.death_link ~= 3 then
            isDeathLink = true
            DeathLinkType = GameOptions.death_link
            ap:ConnectUpdate(nil, { "Lua-APClientPP", "DeathLink" })
            StylePrintToAll("DeathLink has been enabled with type " .. tostring(DeathLinkType), MessageStyle.info)
        end

        PrettyPrint("[Archipelago] [Room Info] Getting slot info")
        if (GameOptions.min_version == nil) then
            StylePrintToAll("No minimum version reported in the slot data. This is the case if the multiworld was generated with an older apworld below version 0.3.0. Certain things may not work correctly.", MessageStyle.warning)
        elseif (GameOptions.min_version["mayor"] > modVersion["mayor"]) or (GameOptions.min_version["minor"] > modVersion["minor"]) or (GameOptions.min_version["build"] > modVersion["build"]) then
            StylePrintToAll("Error: your mod version is older than the minimum required version reported by the multiworld. Please update your client mod. (Required version: v" .. GameOptions.min_version["mayor"] .. "." .. GameOptions.min_version["minor"] .. "." .. GameOptions.min_version["build"] .. ")", MessageStyle.error)
            disconnect()
            Helper_OnDisconnect()
            return
        end
        if (GameOptions.min_version ~= nil) then PrettyPrint("Received min version v" .. GameOptions.min_version["mayor"] .. "." .. GameOptions.min_version["minor"] .. "." .. GameOptions.min_version["build"]) end
        PrettyPrint("Current client mod is v" .. modVersion["mayor"] .. "." .. modVersion["minor"] .. "." .. modVersion["build"])
        ZenStoryByAreas = GameOptions.unlock_method
        EffectModeEnabled = GameOptions.include_effect
        ExcludedModes = GameOptions.excluded_modes
        RanksanityEnabled = GameOptions.enable_ranksanity
        ZoneUnlocked = GameOptions.start_with_zone == 1
        LevelsToComplete = GameOptions.stage_clears_required_to_goal
        GroupedZoneLocations = GameOptions.zone_locations_behaviour == 1
        AllowTricksOnEffectType = GameOptions.allow_tricks_on_effect

        PrettyPrint("[Archipelago] [Room Info] Requiring amount of stages: " .. tostring(LevelsToComplete))

        --ParseItemUnlocks()
        PrettyPrint("[Archipelago] [Room Info] Done")
        Helper_OnConnected()
        
        ExecuteWithDelay(2500, function ()
            IsFirstConnection = false
        end)
    end

    ---@param reasons string[]
    function OnSlotRefused(reasons)
        StylePrintToAll("Slot has refused connection. Reason: " .. table.concat(reasons, ", "), MessageStyle.error)
        Helper_OnDisconnect()
    end

    ---@param ItemsReceived NetworkItem[]
    function OnReceiveItems(ItemsReceived)
        --PrintToAll("Items received: " .. #ItemsReceived)
        for _, item in ipairs(ItemsReceived) do
            ParseItem(ap:get_item_name(item.item, nil))
        end
        --if IsFirstConnection then IsFirstConnection = false end
    end

    ---@param locationInfos NetworkItem[]
    function on_location_info(locationInfos)
        for _, info in ipairs(locationInfos) do
            local itemname = ap:get_item_name(info.item, ap:get_player_game(info.player))
            local location = ap:get_location_name(info.location, ap:get_player_game(info.player))
            PrettyPrint("[Archipelago] Scouted item " .. tostring(itemname) .. " in location " .. tostring(location))
        end
    end

    ---@param locations integer[]
    function on_location_checked(locations)
        --PrintToAll("Locations checked:" .. table.concat(locations, ", "))
        --print("Checked locations: " .. table.concat(ap.checked_locations, ", "))
        for _, LocationID in ipairs(locations) do
            CheckLocation(LocationID)
        end
    end

    ---@param location_id integer
    function CheckLocation(location_id)
        local name = ap:get_location_name(location_id, ap:get_game())
        if name ~= nil then
            checkedLocations[location_id] = true
            if string.find(name, "Cleared") then
                StagesCompleted = StagesCompleted + 1
                PrettyPrint("Level has been cleared! Adding to the count...")
            end
        end
    end

    ---@param data_package {[string]: any}
    function on_data_package_changed(data_package)
        PrettyPrint("[Archipelago] Data package changed:")
        if IsFirstConnection then RequestDataReset() end
        for key, value in pairs(data_package) do
            PrettyPrint(key)
            PrettyPrint(tostring(value))
        end
        PrettyPrint("[Archipelago] Data table end")
    end

    ---@param msg string
    function on_print(msg)
        PrintToAll(msg)
    end

    ---@param msg {[integer]: {[string]: any}}
    ---@param extra {[string]: any} Command
    function on_print_json(msg, extra)
        if #msg == 1 then
            PrintToAll(ap:render_json(msg, APCli.RenderFormat.ANSI))
        else
            JsonPrint(msg)
        end
    end

    ---@param bounce {[string]: any}
    function on_bounced(bounce)
        PrettyPrint("[Archipelago] Bounced:")
        for k, v in pairs(bounce) do
            PrettyPrint(k .. ": " .. tostring(v))
        end
        if bounce.tags and isDeathLink then
            for _, tag in ipairs(bounce.tags) do
                if tag == "DeathLink" then
                    local cause = ""
                    if bounce.data.cause == nil then
                        cause = bounce.data.source .. " has died..."
                    else
                        cause = bounce.data.cause
                    end
                    StylePrintToAll(cause, MessageStyle.error)
                    DeathLinkPlayer()
                end
            end
        end
    end

    ---@param map {[string]: any}
    ---@param keys string[]
    ---@param extra {[string]: any}
    function on_retrieved(map, keys, extra)
        PrettyPrint("[Archipelago] Retrieved:")
        for _, key in ipairs(keys) do
            PrettyPrint("  " .. key .. ": " .. tostring(map[key]))
        end
        PrettyPrint("[Archipelago] Extra:")
        for key, value in pairs(extra) do
            PrettyPrint("  " .. key .. ": " .. tostring(value))
        end
    end

    ---@param message {[string]:any}
    function on_set_reply(message)
        PrettyPrint("[Archipelago] Set Reply:")
        for key, value in pairs(message) do
            PrettyPrint("  " .. key .. ": " .. tostring(value))
            if key == "value" and type(value) == "table" then
                for subkey, subvalue in pairs(value) do
                    PrettyPrint("    " .. subkey .. ": " .. tostring(subvalue))
                end
            end
        end
    end

    local uuid = ""
    ap = APCli(uuid, GameName, full_server) ---@type APClient
    PrintToAll("Connecting to " .. full_server .. " as " .. slot)

    ap:set_socket_connected_handler(OnSocketConnected)
    ap:set_socket_error_handler(OnSocketError)
    ap:set_socket_disconnected_handler(OnSocketDisconnected)
    ap:set_room_info_handler(HandleRoomInfo)
    ap:set_slot_connected_handler(OnSlotConnect)
    ap:set_slot_refused_handler(OnSlotRefused)
    ap:set_items_received_handler(OnReceiveItems)
    ap:set_location_info_handler(on_location_info)
    ap:set_location_checked_handler(on_location_checked)
    ap:set_data_package_changed_handler(on_data_package_changed)
    ap:set_print_handler(on_print)
    ap:set_print_json_handler(on_print_json)
    ap:set_bounced_handler(on_bounced)
    ap:set_retrieved_handler(on_retrieved)
    ap:set_set_reply_handler(on_set_reply)
end



function connectToAp(host, slot, password)
    ExecuteAsync(function()
        Connect(host, slot, password)
    end)

    LoopAsync(400, function()
        if ap == nil then
            return true
        end
        xpcall(function()
            ap:poll()
            -- AddHint("Polling!", HintType.Info)
            if #LocationsToCheck > 0 then
                local ToSend = {}
                for _, value in ipairs(LocationsToCheck) do
                    PrettyPrint("Sending location id " .. tostring(value))
                    table.insert(ToSend, value)
                    checkedLocations[value] = true
                    if string.find(ap:get_location_name(value, ap:get_game()), "Cleared") then
                        StagesCompleted = StagesCompleted + 1
                        PrettyPrint("Level has been cleared! Adding to the count...")
                    end
                end
                ap:LocationChecks(ToSend)
                LocationsToCheck = {}
            end
        end, function()
            disconnect()
        end)
        return false
    end)
end



function disconnect()
    if ap == nil then return end
    checkedLocations = {}
    UnlockedZenLevels = {}
    UnlockedEffectLevels = {}
    UnlockedGroups = {}
    IsFirstConnection = true
    TSpinNum = 0
    TetrisNum = 0
    BackToBackNum = 0
    BackToBackRen = 0
    StagesCompleted = 0
    LevelsToComplete = 0
    item_list = {}
    ap = nil
    isDeathLink = false
    collectgarbage("collect")
    PrintToAll("Disconnected from archipelago")
    if VRMode then CreatePopup("Disconnected from archipelago") end
end



function debug_GiveAll()
    for key, _ in pairs(UnlockedZenLevels) do
        UnlockedZenLevels[key] = true
    end
    for key, _ in pairs(UnlockedEffectLevels) do
        UnlockedEffectLevels[key] = true
    end
end



-- Contains all stages and provides their in-game index
ZenLevelItems = {
    ['The Deep Unlock'] = 0,
    ['Pharaoh\'s Code Unlock'] = 1,
    ['Karma Wheel Unlock'] = 2,
    ['Jellyfish Chorus Unlock'] = 3,
    ['Da Vinci Unlock'] = 4,
    ['Prayer Circles Unlock'] = 5,
    ['Ritual Passion Unlock'] = 6,
    ['Deserted Unlock'] = 7,
    ['Dolphin Surf Unlock'] = 8,
    ['Downtown Jazz Unlock'] = 9,
    ['Spirit Canyon Unlock'] = 10,
    ['Jewel Veil Unlock'] = 11,
    ['Forest Dawn Unlock'] = 12,
    ['Kaleidoscope Unlock'] = 13,
    ['Turtle Dreams Unlock'] = 14,
    ['Celebration Unlock'] = 15,
    ['Sunset Breeze Unlock'] = 16,
    ['Aurora Peak Unlock'] = 17,
    ['Zen Blossoms Unlock'] = 18,
    ['Ying & Yang Unlock'] = 19,
    ['Hula Soul Unlock'] = 20,
    ['Starfall Unlock'] = 21,
    ['Balloon High Unlock'] = 22,
    ['Mermaid Cove Unlock'] = 23,
    ['Orbit Unlock'] = 24,
    ['Stratosphere Unlock'] = 25,
    ['Metamorphosis Unlock'] = 26
}



-- Contains Effect modes and their indexes
EffectLevelItems = {
    ['Effect: Marathon Mode Unlock'] = 0,
    ['Effect: Zone Marathon Mode Unlock'] = 1,
    ['Effect: Ultra Mode Unlock'] = 2,
    ['Effect: Sprint Mode Unlock'] = 3,
    ['Effect: Master Mode Unlock'] = 4,
    ['Effect: Classic Score Attack Mode Unlock'] = 5,
    ['Effect: Chill Marathon Mode Unlock'] = 6,
    ['Effect: Quick Play Mode Unlock'] = 7,
    ['Effect: Playlist (Sea) Mode Unlock'] = 8,
    ['Effect: Playlist (Wind) Mode Unlock'] = 9,
    ['Effect: Playlist (World) Mode Unlock'] = 10,
    ['Effect: All Clear Mode Unlock'] = 11,
    ['Effect: Combo Mode Unlock'] = 12,
    ['Effect: Target Mode Unlock'] = 13,
    ['Effect: Countdown Mode Unlock'] = 14,
    ['Effect: Purify Mode Unlock'] = 15,
    ['Effect: Mystery Mode Unlock'] = 16
}



-- Contains, based on the unlock name, a table of stage/mode indexes that belong to that group
AreaItems = {
    ['Area 1 Unlock'] = { 0, 1, 2 },
    ['Area 2 Unlock'] = { 3, 4, 5, 6 },
    ['Area 3 Unlock'] = { 7, 8, 9, 10 },
    ['Area 4 Unlock'] = { 11, 12, 13, 14, 15 },
    ['Area 5 Unlock'] = { 16, 17, 18, 19, 20 },
    ['Area 6 Unlock'] = { 21, 22, 23, 24, 25 },
    ['Metamorphosis Unlock'] = { 26 },
    ['Effect: Classic Modes Unlock'] = { 0, 1, 2, 3, 4, 5 },
    ['Effect: Relax Modes Unlock'] = { 6, 7, 8, 9, 10 },
    ['Effect: Focus Modes Unlock'] = { 11, 12, 13 },
    ['Effect: Adventurous Modes Unlock'] = { 14, 15, 16 }
}



---Validates the item name given and makes it available to the player
---@param item_name string
function ParseItem(item_name)
    -- Parse unlocks
    if string.find(item_name, "Unlock") ~= nil then
        if ZenStoryByAreas then
            if AreaItems[item_name] ~= nil then
                InEffect = false
                if string.find(item_name, "Effect:") ~= nil then
                    for _, level in pairs(AreaItems[item_name]) do
                        UnlockedEffectLevels[level] = true
                    end
                else
                    for _, level in pairs(AreaItems[item_name]) do
                        UnlockedZenLevels[level] = true
                    end
                end
                PrettyPrint("[Item Parsing] Received and unlocked levels of area: " .. item_name)
                return
            end
        end
        if ZenLevelItems[item_name] ~= nil then
            UnlockedZenLevels[ZenLevelItems[item_name]] = true
            PrettyPrint("[Item Parsing] Received and unlocked level: " .. item_name)
            --CreatePopup("[Item Parsing] Received and unlocked level: " .. item_name)
            return
        end
        if EffectLevelItems[item_name] ~= nil then
            UnlockedEffectLevels[EffectLevelItems[item_name]] = true
            PrettyPrint("[Item Parsing] Received and unlocked mode: " .. item_name)
            --CreatePopup("[Item Parsing] Received and unlocked mode: " .. item_name)
            return
        end
        if item_name == "Zone Unlock" and not ZoneUnlocked then
            ZoneUnlocked = true
            PrintToAll("[Item Parsing] You got your Zone!")
            if (not IsFirstConnection) then
                LockZone() -- Should enable it back mid game
            end
        end
        PrettyPrint("[Item Parsing] Received item " ..item_name .." but it's feature is not yet implemented or the item was not recognized. The notification could also have been skipped due to receiving the item during connection. Report it to the developer")
    
    -- Parse traps
    elseif string.find(item_name, "Trap") ~= nil and not IsFirstConnection then
        QueueTrap(item_name)
        PrettyPrint("[Item Parsing] The trap " .. item_name .. " has been queued.")
    
    -- Parse fillers and other
    else
        if item_name == "Bonus points" and not IsFirstConnection then
            ---@type ATPPuzzleManager_C
            local PManager = FindFirstOf("TPPuzzleManager_C")
            if PManager == nil or not PManager:IsValid() then
                PrettyPrint("[Item Parsing] Cannot find puzzle manager for bonus points. Player is probably not in game")
                return
            end
            PManager:AddScore(1000)
            PrettyPrint("[Item Parsing] Added score bonus to player!")
        elseif item_name == "Zone charge bonus" and not IsFirstConnection then
            ---@type ATPPuzzleManager_C
            local PManager = FindFirstOf("TPPuzzleManager_C")
            if PManager == nil or not PManager:IsValid() then
                PrettyPrint("[Item Parsing] Cannot find puzzle manager for bonus points. Player is probably not in game")
                return
            end
            PManager:ZenLevelUp()
            PrettyPrint("[Item Parsing] Increased zone gauge!")
        else
            PrettyPrint("[Item Parsing] Received item " .. item_name .. " which could be a filler item or it's notification was skipped (usually from receiving during connection). If the item was not recognized as an unlock or trap please report it to the developer")
        end
    end
end




---Checks if the given mode is excluded in the multiworld
---@param effect_mode string
---@return boolean
function CheckIfModelIsSkipped(effect_mode)
    for index, value in ipairs(ExcludedModes) do
        if string.find(effect_mode, value) ~= nil then
            return true
        end
        return false
    end
end

---Tells the multiworld to send the given location id
---@param ID integer
function SendLocation(ID)
    if ID == nil or checkedLocations[ID] or ap == nil then return end
    if ap:get_location_name(ID, ap:get_game()) == "Unknown" then PrettyPrint("[Warning] Catched unknown location. ID: " .. tostring(ID)) return end
    PrettyPrint("Attempting to send item " .. ap:get_location_name(ID, ap:get_game()))
    table.insert(LocationsToCheck, ID)
end



---Sends the next location available from the given location ID as a base. Intended for the trick locations
---@param BaseLocationID integer
function SendNext(BaseLocationID)
    PrettyPrint("Sending next location from the given base ID: " .. BaseLocationID)
    if BaseLocationID == nil then
        PrettyPrint("We got a null value for send next!")
        return
    end
    for i = 0, 49, 1 do
        if checkedLocations[BaseLocationID + i] == nil or not checkedLocations[BaseLocationID + i] then
            SendLocation(BaseLocationID + i)
            break
        end
    end
end



---Performs DeathLink on the player if received one
function DeathLinkPlayer()
    PrettyPrint("Trying to deathlink player")
    isDeathLink = false
    if DeathLinkType == 0 then
        ---@type ATPPuzzleManager_C
        local Mana = FindFirstOf("TPPuzzleManager_C")
        if Mana ~= nil and Mana:IsValid() then
            Mana:SetGameOver({})
        end
    elseif DeathLinkType == 1 then
        ExecuteWithDelay(100, function ()
            local PManager = FindFirstOf("TPPuzzleManager_C")
            if PManager == nil or not PManager:IsValid() then return end
            for i = 1, 10, 1 do
                PManager:AddGarbageLine({math.random(0, 9)})
            end
        end)
    elseif DeathLinkType == 2 then
        local PManager = FindFirstOf("TPPuzzleManager_C")
        if PManager == nil or not PManager:IsValid() then return end -- I guess to keep it consistent, we won't queue the death link if on menus
        QueuedDeathLink = true
    end
    ExecuteWithDelay(15000, function ()
        isDeathLink = true
    end)
end



-- Sets EnableZenLevel to the reported isZoneUnlocked status
function LockZone()
    PrettyPrint("Reporting zone lock to " .. tostring(ZoneUnlocked))
    local PManager = FindFirstOf("TPPuzzleManager_C")
    if PManager == nil or not PManager:IsValid() then
        StylePrintToAll("Error! Zone lock failed. Report this issue if it happens again (PuzzleManager was nil)", MessageStyle.error)
        return
    end
    PManager:EnableZenLevel(ZoneUnlocked)
end



-- Makes the player goal when called
function GameGoal()
    LoopAsync(1000, function ()
        PrettyPrint("Attempting to make player goal")
        return ap:StatusUpdate(ap.ClientStatus.GOAL)
    end)
end

function RequestDataReset()
    StylePrintToAll("Datapackage is being loaded, please wait until it's done. When ready, you'll be reconnected to the server. This might take a moment depending on the amount of players.", MessageStyle.warning)
    StylePrintToAll("If loading seems to have gotten stuck you can disconnect and reconnect to skip it's loading, but certain item names might not show up in the log.", MessageStyle.default)
    IsFirstConnection = true
    LoopAsync(300, function ()
        if ap:is_data_package_valid() or ap == nil then
            StylePrintToAll("Datapackage load completed.", MessageStyle.info)
            if ap ~= nil then
                checkedLocations = {}
                UnlockedZenLevels = {}
                UnlockedEffectLevels = {}
                UnlockedGroups = {}
                item_list = {}
                ap:reset()
            end
            return true
        end
        return false
    end)
end