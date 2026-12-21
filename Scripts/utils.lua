Qmess = ""

-- Retrieves the name of a level based on stage index
ZenLevels = {
    [ 0] = 'The Deep',
    [ 1] = 'Pharaoh\'s Code',
    [ 2] = 'Karma Wheel',
    [ 3] = 'Jellyfish Chorus',
    [ 4] = 'Da Vinci',
    [ 5] = 'Prayer Circles',
    [ 6] = 'Ritual Passion',
    [ 7] = 'Deserted',
    [ 8] = 'Dolphin Surf',
    [ 9] = 'Downtown Jazz',
    [10] = 'Spirit Canyon',
    [11] = 'Jewel Veil',
    [12] = 'Forest Dawn',
    [13] = 'Kaleidoscope',
    [14] = 'Turtle Dreams',
    [15] = 'Celebration',
    [16] = 'Sunset Breeze',
    [17] = 'Aurora Peak',
    [18] = 'Zen Blossoms',
    [19] = 'Ying & Yang',
    [20] = 'Hula Soul',
    [21] = 'Starfall',
    [22] = 'Balloon High',
    [23] = 'Mermaid Cove',
    [24] = 'Orbit',
    [25] = 'Stratosphere',
    [26] = 'Metamorphosis'
}

-- Retrieves the name of an Effect mode based on mode index
EffectLevels = {
    [ 0] = 'Marathon',
    [ 1] = 'Zone Marathon',
    [ 2] = 'Ultra',
    [ 3] = 'Sprint',
    [ 4] = 'Master',
    [ 5] = 'Classic Score Attack',
    [ 6] = 'Chill Marathon',
    [ 7] = 'Quick Play',
    [ 8] = 'Playlist (Sea)',
    [ 9] = 'Playlist (Wind)',
    [10] = 'Playlist (World)',
    [11] = 'All Clear',
    [12] = 'Combo',
    [13] = 'Target',
    [14] = 'Countdown',
    [15] = 'Purify',
    [16] = 'Mystery'
}

---@enum MessageStyle
MessageStyle = {
    default = 0,
    warning = 1,
    error = 2,
    info = 3
}

local QueuedTraps = {}
QueuedDeathLink = false
local TrapActive = false


---@param size integer
---@param at_start? integer
---@return {[integer]: boolean}
function MakeSet(size, at_start)
    local set = {}
    local start_index = 0
    if at_start ~= nil then start_index = at_start end
    for i = start_index, size, 1 do
        set[i] = false
    end
    return set
end

---@return ATPPuzzleManager_C | nil
function GetPuzzleManager()
    local Manager = FindFirstOf("TPPuzzleManager_C") --- @type ATPPuzzleManager_C
    if Manager == nil then
        PrettyPrint("Could not find puzzle manager!")
        return nil
    end
    return Manager
end

---@return ATPStageManager_C | nil
function GetStageManager()
    local Manager = FindFirstOf("TPStageManager_C") --- @type ATPStageManager_C
    if Manager == nil then
        PrettyPrint("Could not find puzzle manager!")
        return nil
    end
    return Manager
end

function RetrieveReturnValue(holder)
    for _, value in pairs(holder) do
        return value
    end
    return nil
end

function PrintToGame(message)
    modHelper = FindFirstOf("ModActor_C")
    if modHelper ~= nil and modHelper:IsValid() then
        if modHelper.StatusBoxText ~= nil and modHelper.StatusBoxText:IsValid() then
            modHelper.StatusBoxText:PrintMessage(message)
        end
    end
end

function PrintToAll(message)
    if message == nil or message == "" then return end
    modHelper = FindFirstOf("ModActor_C")
    if modHelper ~= nil and modHelper:IsValid() then
        if modHelper.StatusBoxText ~= nil and modHelper.StatusBoxText:IsValid() then
            modHelper.StatusBoxText:PrintMessage(message)
        end
    end
    print(message .. "\n")
end

---@param message string
function PrettyPrint(message)
    print(message .. "\n")
end

---Creates a popup with the specified message using the games own popups
---@param message string
function CreatePopup(message)
    local Manager = FindFirstOf("MenuTopManager_C")
    if Manager == nil or not Manager:IsValid() then
        Manager = FindFirstOf("PauseResultManager_C")
        if Manager == nil or not Manager:IsValid() then 
            PrettyPrint("Can't show popup! Queueing!")
            QueuePopup(message)
            return

        end
    end
    local garbage = {}
    Manager:CreateMenuPopup(0, garbage)
    local eughg = RetrieveReturnValue(garbage) ---@type AActorPopupSystemMsg_C
    PrettyPrint(message)
    eughg:SetMessage(FText(message))
end

-- ======================
--Styles:
--warn
--error
--info
--player
--location
--filler
--useful
--priority
--trap

---@param message string
---@param type MessageStyle
function StylePrintToAll(message, type)
    if type == MessageStyle.default then PrintToAll(message) return end
    PrettyPrint(message)
    if type == MessageStyle.warning then PrintToGame("<warn>" .. message .. "</>") 
    elseif type == MessageStyle.error then PrintToGame("<error>" .. message .. "</>") 
    elseif type == MessageStyle.info then PrintToGame("<info>" .. message .. "</>") end
end

---@param data {[integer]: {[string]: any}}
function JsonPrint(data)
    local ResultingMessage = ""
    local ResPlainMessage = ""
    local WasPlayerMentioned = false
    for key, data_entry in pairs(data) do
        local StringPart = nil
        local player_num = nil
        local flag = nil
        local expect_item = false
        local expect_location = false
        local expect_player = false
        --PrettyPrint("New table")

        -- Parsing json data
        for datatype, value in pairs(data_entry) do
            if datatype == "text" then StringPart = value -- StringPart will usually contain ids if it's not plain text. They do have to be converted to numbers
            elseif datatype == "player" then player_num = value -- number
            elseif datatype == "type" and value == "player_id" then expect_player = true
            elseif datatype == "type" and value == "item_id" then expect_item = true
            elseif datatype == "type" and value == "location_id" then expect_location = true
            elseif datatype == "flags" then flag = value end -- number
        end

        -- Constructing the message
        -- Couple extra lines but we use ResPlainMessage to print to the console without style tags
        -- Why? Yeah! 
        -- ... I'd rather see them without the tags
        if expect_item then
            local item_n = nil
            item_n = ap:get_item_name(tonumber(StringPart), ap:get_player_game(player_num))
            ResPlainMessage = ResPlainMessage .. item_n
            if flag == 1 then StringPart = "<priority>" .. item_n .. "</>"
            elseif flag == 2 then StringPart = "<useful>" .. item_n .. "</>"
            elseif flag == 0 then StringPart = "<filler>" .. item_n .. "</>"
            elseif flag == 4 then StringPart = "<trap>" .. item_n .. "</>" end
        elseif expect_location then
            local location_n = ap:get_location_name(tonumber(StringPart), ap:get_player_game(player_num))
            ResPlainMessage = ResPlainMessage .. location_n
            StringPart = "<location>" .. location_n .. "</>"
        elseif expect_player then
            local player_n = ap:get_player_alias(tonumber(StringPart))
            ResPlainMessage = ResPlainMessage .. player_n
            StringPart = "<player>" .. player_n .. "</>"
            if not WasPlayerMentioned then WasPlayerMentioned = player_n == ap:get_slot() end
        else
            ResPlainMessage = ResPlainMessage .. StringPart
        end

        -- And then just add it to the string
        ResultingMessage = ResultingMessage .. StringPart
    end
    PrettyPrint(ResPlainMessage)
    if (not WasPlayerMentioned and not message_handling_all) then return end
    PrintToGame(ResultingMessage)
end
-- ======================


function Helper_OnDisconnect()
    ExecuteInGameThread(function()
        modHelper = FindFirstOf("ModActor_C")
        if modHelper:IsValid() then
            modHelper.ConnectionHelper:OnDisconnect()
        end
    end)
end

function Helper_OnConnected()
    ExecuteInGameThread(function()
        modHelper = FindFirstOf("ModActor_C")
        if modHelper:IsValid() then
            modHelper.ConnectionHelper:OnConnectionSuccess()
        end
    end)
end

---Gets the game score of the **current** area
---@return integer
function GetGameScore()
    ---@type ATPPuzzleManager_C
    manager = FindFirstOf("TPPuzzleManager_C")
    if manager:IsValid() then
        local result = {}
        manager:GetScore(false, result)
        for _, value in pairs(result) do
            --print(tostring(value))
            return value
        end
    end
    return 0
end

---Returns the area that this stage belongs to
---@param StageNum integer
---@return integer
function StageIndexToAreaIndex(StageNum)
    if StageNum >= 0 and StageNum < 3 then return 1
    elseif StageNum >= 3 and StageNum < 7 then return 2
    elseif StageNum >= 7 and StageNum < 11 then return 3
    elseif StageNum >= 11 and StageNum < 16 then return 4
    elseif StageNum >= 16 and StageNum < 21 then return 5
    elseif StageNum >= 21 and StageNum < 26 then return 6
    elseif StageNum >= 26 then return 7
    end
    return 0
end

function QueueTrap(trap_name)
    table.insert(QueuedTraps, trap_name)
end

---Contains a list of functions based on the trap name. The function performs said trap
---@type {[string]: fun()}
TrapList = {
    ["Lines Trap"] = function()
        ExecuteWithDelay(100, function ()
            local PManager = GetPuzzleManager()
            if PManager == nil or not PManager:IsValid() then return end
            local RepeatFor = math.random(1, 6)
            local HolePlacement = math.random(0, 9)
            for i = 1, RepeatFor, 1 do
                PManager:AddGarbageLine({HolePlacement})
            end
            TrapActive = false
        end)
    end,
    ["Giant Mino Trap"] = function()
        ---@type ATPPuzzleManager_C
        local PManager = FindFirstOf("TPPuzzleManager_C")
        if PManager == nil or not PManager:IsValid() then return end
        PManager:SetNextSpawnXL()
        TrapActive = false
    end,
    ["Broken Mino Trap"] = function()
        GetPuzzleManager():HaltPuzzle(0, true)
        ---@type ATPPuzzleManager_C
        local PManager = FindFirstOf("TPPuzzleManager_C")
        if PManager == nil or not PManager:IsValid() then return end
        PManager:SetBrokenMinoEnable(true, math.random())
        ExecuteWithDelay(10000, function ()
            StylePrintToAll("The Broken Mino Trap has expired...", MessageStyle.info)
            TrapActive = false
            if PManager:IsValid() then PManager:SetBrokenMinoEnable(false, 0) end
        end)
    end,
    ["Zone Trap"] = function()
        ---@type ATPPuzzleManager_C
        local PManager = FindFirstOf("TPPuzzleManager_C")
        if PManager == nil or not PManager:IsValid() then return end
        PManager:TriggerZenMode() -- Note to self, EnterZenDimension is not the correct method
        TrapActive = false
    end,
    ["Hold Trap"] = function ()
        ---@type ATPPuzzleManager_C
        local PManager = FindFirstOf("TPPuzzleManager_C")
        if PManager == nil or not PManager:IsValid() then return end
        PManager:ForbidHold(true)
        ExecuteWithDelay(15000, function ()
            StylePrintToAll("The Hold Trap has expired...", MessageStyle.info)
            TrapActive = false
            if PManager:IsValid() then PManager:ForbidHold(false) end
        end)
        
    end,
    ["Swap Trap"] = function ()
        ExecuteWithDelay(100, function ()
            ---@type ATPPuzzleManager_C
            local PManager = FindFirstOf("TPPuzzleManager_C")
            if PManager == nil or not PManager:IsValid() then return end
            PManager:ActiveMinoHold()
            TrapActive = false
        end)

    end,
    ["Queue Trap"] = function()
        ---@type ATPGamePlayManager_C
        local PManager = FindFirstOf("TPGamePlayManager_C")
        if PManager == nil or not PManager:IsValid() then return end
        PManager.GamePlayerPawns[1].ForceInvisibleNextMino = true
        ExecuteWithDelay(15000, function ()
            PManager.GamePlayerPawns[1].ForceInvisibleNextMino = false -- Even after a game over, I don't think the game manager restarts itself. In fact, I had to do this instead of getting the pawn because it doesn't destroy the previous ones lol
            StylePrintToAll("The Queue Trap has expired...", MessageStyle.info)
            TrapActive = false
        end)
    end,
    ["Speed Trap"] = function()
        ---@type ATPPuzzleManager_C
        local PManager = FindFirstOf("TPPuzzleManager_C")
        if PManager == nil or not PManager:IsValid() then return end
        local OgSpeed = PManager.DifficultyLevel
        local OgPlaceTime = PManager.ExtendedPlacementFreeTime
        local dif = GetDifficulty()
        PrettyPrint("Beggining speed trap for difficulty " .. tostring(dif))
        if dif == 0 then
            PManager:SetDifficultyLevel(15, false)
        elseif dif == 2 then
            PManager:SetDifficultyLevel(20, false)
        elseif dif == 3 then
            PManager:SetDifficultyLevel(20, false)
            PManager:SetExtendedPlacementFreeTime(0.29, false)
        else
            PManager:SetDifficultyLevel(20, false)
        end
        ExecuteWithDelay(7000, function ()
            StylePrintToAll("The Speed Trap has expired...", MessageStyle.info)
            TrapActive = false
            if PManager:IsValid() then
                PManager:SetDifficultyLevel(OgSpeed, false)
                PManager:SetExtendedPlacementFreeTime(OgPlaceTime, false)
            end
        end)
    end,
        ["Ghost Piece Trap"] = function ()
        ---@type ATPGamePlayManager_C
        local PManager = FindFirstOf("TPGamePlayManager_C")
        if PManager == nil or not PManager:IsValid() then return end
        PManager.GamePlayerPawns[1].ForceInvisibleGhost = true
        ExecuteWithDelay(20000, function ()
            PManager.GamePlayerPawns[1].ForceInvisibleGhost = false
            StylePrintToAll("The Ghost Piece Trap has expired...", MessageStyle.info)
            TrapActive = false
        end)
    end,
        ["Flip Trap"] = function ()
        local PMan = GetPuzzleManager()
        if PMan == nil or not PMan:IsValid() then return end
        PMan:InvertFieldH()
        TrapActive = false
        end
}

function PerformTrap()
    if QueuedDeathLink then
        QueuedDeathLink = false
        ExecuteWithDelay(100, function ()
            local PManager = FindFirstOf("TPPuzzleManager_C")
            if PManager == nil or not PManager:IsValid() then return end
            for i = 1, 6, 1 do
                PManager:AddGarbageLine({math.random(0, 9)})
            end
        end)
    end
    if TrapActive then return end
    local TrapNum = #QueuedTraps
    if TrapNum == 0 then return end
    if math.random(0, 8) == 1 then
        local SelectedTrap = math.random(0, TrapNum)
        local Trap = TrapList[QueuedTraps[SelectedTrap]]
        if Trap ~= nil then
            TrapActive = true
            StylePrintToAll(string.format("!!! Trap triggered! %s", QueuedTraps[SelectedTrap]), MessageStyle.warning)
            local clientlog = FindFirstOf("ModActor_C") ---@type AModActor_C
            if clientlog == nil or not clientlog:IsValid() then PrettyPrint("Could not display trap message") 
            else
                clientlog.StatusBoxText:DoTrapWarning(DisplayTrapNames[QueuedTraps[SelectedTrap]] or QueuedTraps[SelectedTrap])
            end
            table.remove(QueuedTraps, SelectedTrap)
            Trap()
            
            end
    end
end



-- Use to represent and get a string with the obtained rank like an EScoreRankType enumerator. Yes, B rank is at the end of the enum for some reason
ScoreRankType = {
    [0] = "E",
    [1] = "D",
    [2] = "C",
    [3] = "B",
    [4] = "A",
    [5] = "S",
    [6] = "SS"
}

---Returns a string table with all ranks obtained up to the specified rank type index.
---@param ScoreRankTypeIndex integer
---@return string[]
---@see ScoreRankType
function GetObtainedRanks(ScoreRankTypeIndex)
    local ResultRanks = {}
    for index, rank in pairs(ScoreRankType) do
        table.insert(ResultRanks, rank)
        if index >= ScoreRankTypeIndex then return ResultRanks end
    end
    return ResultRanks
end

---Gets the current difficulty of the game or nil if not in game
---@return integer?
function GetDifficulty()
    ---@type ATPStageManager_C
    local StageManager = FindFirstOf("TPStageManager_C")
    if StageManager ~= nil then
        local stage = StageManager.ModeBehavior.Difficulty
        return stage
    end
    return nil
end

-- Use to represent and identify the oasis mode played like an EScoreRankType enumerator. Values are
GameResultType = {
    --[0] = GameOver
    [2] = "Sprint",
    [1] = "Marathon",
    [3] = "Ultra",
    [4] = "Victory", --ZenStoryAllClear
    [5] = "", --OasisClear . Idk what this is
    [6] = "Area Clear", -- ZenStoryAreaClear . The name says it
    [7] = "Mood Story", --Unknown
    [8] = "Mood Synthe", --Unknown
    [9] = "Countdown",
    [10] = "Combo",
    [11] = "All Clear",
    [13] = "Adventurous", -- Mystery
    [18] = "Pause Mode", --Unknown
    [12] = "Target",
    [14] = "Purify",
    [15] = "Master",
    [16] = "Relax Marathon",
    [17] = "Relax Playlist", --This seems to be all playlists and quick play
    [19] = "Zone Marathon",
    [20] = "Classic Score Attack"
}

-- Use with a GameResultType index to convert it into it's EffectLevels mode index. Gives -1 on non-effect modes
GameResultToModeID =
{
    [1] = 0,
    [2] = 3,
    [3] = 2,
    [4] = -1,
    [5] = -1,
    [6] = -1,
    [7] = -1,
    [8] = -1,
    [9] = 14,
    [10] = 12,
    [11] = 11,
    [13] = 16,
    [18] = -1,
    [12] = 13,
    [14] = 15,
    [15] = 4,
    [16] = 6,
    [17] = 7, --This seems to be all playlists and quick play
    [19] = 1,
    [20] = 5
}

-- Yeah I'm lazy enough to do this rather than just trimming the "Trap" part or doing a bunch of if's
DisplayTrapNames = {
    ["Lines Trap"] = "Bump Up",
    ["Giant Mino Trap"] = "Giant",
    ["Broken Mino Trap"] = "Triminos",
    ["Zone Trap"] = "Zone Out",
    ["Swap Trap"] = "Swap",
    ["Hold Trap"] = "No Hold",
    ["Queue Trap"] = "No Next",
    ["Speed Trap"] = "Fast",
    ["Ghost Piece Trap"] = "Hide Ghost",
    ["Flip Trap"] = "Flip Board"
}

---@param Score integer Either score obtained or a ScoreRankType value
---@param Stage integer Zen stage or GameResultType value
---@param Difficulty integer What difficulty is the player on. Ignored if trying to check out from Effect mode
---@param IsEffect? boolean Are we on effect mode?
function debug_VRShowRankChecks(Score, Stage, Difficulty, IsEffect)
    if IsEffect == nil or not IsEffect then
    if Difficulty == 0 then
        CreatePopup("Refused rank checking due to difficulty being 0. Are you in Effect mode?")
        return
    end
        local CurrentRank = RequestRank(Score, Stage, Difficulty)
        --PrettyPrint("RequestRank reported " .. tostring(#CurrentRank) .. " obtained ranks")
        local StageName = ZenLevels[Stage]
        local mess = "The following locations were sent:\n\n"
        for _, value in ipairs(CurrentRank) do
            local item_name = string.format("%s: %s Rank", StageName, value)
            mess = mess .. item_name .. "\n"
        end
        ExecuteWithDelay(200, function ()
            CreatePopup(mess)
        end)
        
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
        local mess = "The following locations were sent: "
        for _, value in ipairs(GetObtainedRanks(Score)) do
            local item_name = string.format("%s: %s Rank", StageName, value)
            mess = mess .. item_name
        end
        CreatePopup(mess)
    end
end

function ShowQueuedMessagePopups()
    if Qmess == "" then return end
    ExecuteWithDelay(400, function ()
        CreatePopup(Qmess)
        Qmess = ""
    end)
end

function QueuePopup(message)
    Qmess = Qmess .. message .. "\n"
end