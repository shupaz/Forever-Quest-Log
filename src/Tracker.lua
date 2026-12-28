local ADDON_NAME, FQL = ...

local SafeNum                 = FQL.SafeNum
local SafeStr                 = FQL.SafeStr
local CanChangeFrame          = FQL.CanChangeFrame
local SetBackdrop             = FQL.SetBackdrop
local PlayClickSound          = FQL.PlayClickSound

local ExpandAllNativeHeaders  = FQL.ExpandAllNativeHeaders
local GetNumLogEntries        = FQL.GetNumLogEntries
local GetLogEntryInfo         = FQL.GetLogEntryInfo
local IsQuestWatchedByID      = FQL.IsQuestWatchedByID
local SetQuestWatchedByID     = FQL.SetQuestWatchedByID
local IsQuestCompleteOrFailed = FQL.IsQuestCompleteOrFailed
local GetDifficultyColor      = FQL.GetDifficultyColor
local GetQuestTagDetails      = FQL.GetQuestTagDetails

local MIN_SCALE               = FQL.MIN_SCALE or 0.6
local MAX_SCALE               = FQL.MAX_SCALE or 1.6

-- ============================================================
-- Private State Tables (Zero Custom Keys on Blizzard Tables)
-- ============================================================

local TState = setmetatable({}, { __mode = "k" })
local BState = setmetatable({}, { __mode = "k" })
local FState = setmetatable({}, { __mode = "k" })
local HState = setmetatable({}, { __mode = "k" })
local WheelHooked = setmetatable({}, { __mode = "k" })
local CustomZoneHeaders = setmetatable({}, { __mode = "k" })
local CustomOverflowBlocks = setmetatable({}, { __mode = "k" })
local CustomClickOverlays = setmetatable({}, { __mode = "k" })

local function TS(tracker)
    if not tracker then return {} end
    local s = TState[tracker]
    if not s then
        s = {}
        TState[tracker] = s
    end
    return s
end

local function BS(block)
    if not block then return {} end
    local s = BState[block]
    if not s then
        s = {}
        BState[block] = s
    end
    return s
end

local function FS(fs)
    if not fs then return {} end
    local s = FState[fs]
    if not s then
        s = {}
        FState[fs] = s
    end
    return s
end

-- ============================================================
-- Objective Tracker Collapsible Zone Headers
-- ============================================================

local TRACKER_ZONE_HEADER_HEIGHT = 22
local TRACKER_ZONE_HEADER_GAP_TOP = 12
local TRACKER_ZONE_HEADER_GAP_BOTTOM = 12
local TRACKER_BLOCK_GAP = 8

function FQL:GetQuestZoneLookup()
    ExpandAllNativeHeaders()
    local numShown = GetNumLogEntries()
    local questToZone = {}
    local zoneOrder = {}
    local seenZones = {}
    local currentHeader = "Quests"
    local orderCounter = 0

    for i = 1, numShown do
        local info = GetLogEntryInfo(i)
        if info and not info.isHidden and not info.isBounty and not info.isTask then
            if info.isHeader then
                currentHeader = (info.title and info.title ~= "") and info.title or "Quests"
                if not seenZones[currentHeader] then
                    orderCounter = orderCounter + 1
                    seenZones[currentHeader] = orderCounter
                    zoneOrder[currentHeader] = orderCounter
                end
            elseif info.questID and info.questID > 0 then
                if not seenZones[currentHeader] then
                    orderCounter = orderCounter + 1
                    seenZones[currentHeader] = orderCounter
                    zoneOrder[currentHeader] = orderCounter
                end
                local tagName, tagAbbr
                if GetQuestTagDetails then
                    tagName, tagAbbr = GetQuestTagDetails(info.questID, info)
                end
                local qLvl = SafeNum(info.level)
                if not qLvl or qLvl <= 0 then
                    qLvl = SafeNum(info.difficultyLevel) or 0
                end
                local dLvl = SafeNum(info.difficultyLevel)
                if not dLvl or dLvl <= 0 then
                    dLvl = qLvl
                end
                questToZone[info.questID] = {
                    zone = currentHeader,
                    logIndex = i,
                    questOrder = i,
                    completeState = IsQuestCompleteOrFailed(info.questID, info.isComplete),
                    title = info.title,
                    level = qLvl,
                    difficultyLevel = dLvl,
                    tagName = tagName,
                    tagAbbr = tagAbbr or "",
                }
            end
        end
    end

    return questToZone, zoneOrder
end

function FQL:ResolveQuestZoneName(questID, questToZone)
    if questToZone and questToZone[questID] and questToZone[questID].zone then
        return questToZone[questID].zone
    end
    if GetQuestUiMapID and C_Map and C_Map.GetMapInfo then
        local okM, mapID = pcall(GetQuestUiMapID, questID)
        if okM and SafeNum(mapID) and mapID > 0 then
            local okI, mapInfo = pcall(C_Map.GetMapInfo, mapID)
            if okI and type(mapInfo) == "table" and SafeStr(mapInfo.name) then
                return mapInfo.name
            end
        end
    end
    return "Quests"
end

function FQL:IsTrackerZoneCollapsed(zoneName)
    if not zoneName or not shupazForeverQuestLogCharDB or not shupazForeverQuestLogCharDB.collapsedTrackerZones then
        return false
    end
    return shupazForeverQuestLogCharDB.collapsedTrackerZones[zoneName] == true
end

function FQL:SetTrackerZoneCollapsed(zoneName, collapsed)
    if not zoneName then return end
    shupazForeverQuestLogCharDB = shupazForeverQuestLogCharDB or {}
    shupazForeverQuestLogCharDB.collapsedTrackerZones = shupazForeverQuestLogCharDB.collapsedTrackerZones or {}
    if collapsed then
        shupazForeverQuestLogCharDB.collapsedTrackerZones[zoneName] = true
    else
        shupazForeverQuestLogCharDB.collapsedTrackerZones[zoneName] = nil
    end
    self:RefreshObjectiveTracker()
end

function FQL:ToggleTrackerZone(zoneName)
    if not zoneName then return end
    local isCol = self:IsTrackerZoneCollapsed(zoneName)
    self:SetTrackerZoneCollapsed(zoneName, not isCol)
end

function FQL:SetAllTrackerZonesCollapsed(shouldCollapse)
    shupazForeverQuestLogCharDB = shupazForeverQuestLogCharDB or {}
    shupazForeverQuestLogCharDB.collapsedTrackerZones = shupazForeverQuestLogCharDB.collapsedTrackerZones or {}
    local collapsed = shupazForeverQuestLogCharDB.collapsedTrackerZones
    if not shouldCollapse then
        wipe(collapsed)
    else
        local questToZone = self:GetQuestZoneLookup()
        for _, data in pairs(questToZone) do
            if data.zone then
                collapsed[data.zone] = true
            end
        end
        if _G.QuestObjectiveTracker and TState[_G.QuestObjectiveTracker] and TState[_G.QuestObjectiveTracker].activeZones then
            for _, z in ipairs(TState[_G.QuestObjectiveTracker].activeZones) do
                collapsed[z] = true
            end
        end
        if _G.CampaignQuestObjectiveTracker and TState[_G.CampaignQuestObjectiveTracker] and TState[_G.CampaignQuestObjectiveTracker].activeZones then
            for _, z in ipairs(TState[_G.CampaignQuestObjectiveTracker].activeZones) do
                collapsed[z] = true
            end
        end
    end
    self:RefreshObjectiveTracker()
end

function FQL:ToggleAllTrackerZones(activeZones)
    shupazForeverQuestLogCharDB = shupazForeverQuestLogCharDB or {}
    shupazForeverQuestLogCharDB.collapsedTrackerZones = shupazForeverQuestLogCharDB.collapsedTrackerZones or {}
    local collapsed = shupazForeverQuestLogCharDB.collapsedTrackerZones

    local zones = {}
    local seen = {}
    local function AddZoneList(list)
        if type(list) ~= "table" then return end
        for _, z in ipairs(list) do
            if z and not seen[z] then
                seen[z] = true
                zones[#zones + 1] = z
            end
        end
    end

    if activeZones then
        AddZoneList(activeZones)
    else
        if _G.QuestObjectiveTracker and TState[_G.QuestObjectiveTracker] then
            AddZoneList(TState[_G.QuestObjectiveTracker].activeZones)
        end
        if _G.CampaignQuestObjectiveTracker and TState[_G.CampaignQuestObjectiveTracker] then
            AddZoneList(TState[_G.CampaignQuestObjectiveTracker].activeZones)
        end
        AddZoneList(self._lastTrackerZones)
    end

    if #zones == 0 then
        local questToZone = self:GetQuestZoneLookup()
        for _, data in pairs(questToZone) do
            if data.zone and not seen[data.zone] then
                seen[data.zone] = true
                zones[#zones + 1] = data.zone
            end
        end
    end

    local anyExpanded = false
    for _, z in ipairs(zones) do
        if not collapsed[z] then
            anyExpanded = true
            break
        end
    end

    if anyExpanded then
        for _, z in ipairs(zones) do
            collapsed[z] = true
        end
    else
        wipe(collapsed)
    end

    self:RefreshObjectiveTracker()
end

function FQL:UntrackZoneQuests(zoneName, grpEntries)
    if not zoneName then return end
    local questToZone = self:GetQuestZoneLookup()
    if type(grpEntries) == "table" and #grpEntries > 0 then
        for _, entry in ipairs(grpEntries) do
            local qid = entry and entry.questID
            local qData = qid and questToZone[qid]
            local logIdx = qData and qData.logIndex
            if qid and IsQuestWatchedByID(qid, logIdx) then
                SetQuestWatchedByID(qid, logIdx, false)
            end
        end
    else
        for questID, data in pairs(questToZone) do
            if data.zone == zoneName and IsQuestWatchedByID(questID, data.logIndex) then
                SetQuestWatchedByID(questID, data.logIndex, false)
            end
        end
    end
    if C_QuestLog and C_QuestLog.SortQuestWatches then
        pcall(C_QuestLog.SortQuestWatches)
    end
    self:Refresh()
    self:RefreshObjectiveTracker(true)
end

function FQL:ShowTrackerZoneContextMenu(anchorButton, zoneName, grpEntries)
    if not zoneName then return end
    local menu = self.trackerContextMenu
    if not menu then
        menu = CreateFrame("Frame", "shupaz_ForeverQuestLogTrackerZoneMenu", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        self.trackerContextMenu = menu
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetToplevel(true)
        menu:EnableMouse(true)
        SetBackdrop(menu, "Interface\\Buttons\\WHITE8X8", "Interface\\Tooltips\\UI-Tooltip-Border", 12, 3)
        menu:SetBackdropColor(0.06, 0.055, 0.048, 0.98)
        menu:SetBackdropBorderColor(0.58, 0.45, 0.22, 1)
        menu.items = {}
        menu:SetScript("OnUpdate", function(self, elapsed)
            if self:IsMouseOver() or (self.anchor and self.anchor:IsMouseOver()) then
                self.awayTime = 0
            else
                self.awayTime = (self.awayTime or 0) + elapsed
                if self.awayTime > 0.8 then
                    self:Hide()
                end
            end
        end)
    end

    local isCollapsed = self:IsTrackerZoneCollapsed(zoneName)
    local actions = {
        {
            label = isCollapsed and ("Expand " .. zoneName) or ("Collapse " .. zoneName),
            fn = function()
                FQL:ToggleTrackerZone(zoneName)
            end,
        },
        {
            label = "Collapse / Expand All Groups",
            fn = function()
                FQL:ToggleAllTrackerZones()
            end,
        },
        {
            label = "Open in Quest Log",
            fn = function()
                if shupazForeverQuestLogCharDB and shupazForeverQuestLogCharDB.collapsedHeaders then
                    shupazForeverQuestLogCharDB.collapsedHeaders[zoneName] = nil
                end
                local firstQID = nil
                if type(grpEntries) == "table" and grpEntries[1] and grpEntries[1].questID then
                    firstQID = grpEntries[1].questID
                else
                    local questToZone = FQL:GetQuestZoneLookup()
                    local bestLevel = nil
                    local bestTitle = nil
                    for qid, data in pairs(questToZone) do
                        if data.zone == zoneName then
                            local lvl = SafeNum(data.level) or 0
                            local ttl = (data.title or ""):lower()
                            if not firstQID or lvl < bestLevel or (lvl == bestLevel and ttl < bestTitle) then
                                firstQID = qid
                                bestLevel = lvl
                                bestTitle = ttl
                            end
                        end
                    end
                end
                if firstQID then
                    FQL:OpenToQuest(firstQID)
                else
                    FQL:Open()
                end
            end,
        },
        {
            label = "|cffff5555Untrack All in " .. zoneName .. "|r",
            fn = function()
                FQL:UntrackZoneQuests(zoneName, grpEntries)
            end,
        },
    }

    local maxWidth = 160
    for i, act in ipairs(actions) do
        local row = menu.items[i]
        if not row then
            row = CreateFrame("Button", nil, menu)
            row:SetHeight(22)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:SetPoint("LEFT", 8, 0)
            row.text:SetJustifyH("LEFT")
            menu.items[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 22)
        row:SetPoint("RIGHT", -5, 0)
        row.text:SetText(act.label)
        row.text:SetTextColor(0.95, 0.88, 0.72)
        row:SetScript("OnClick", function()
            PlayClickSound()
            menu:Hide()
            act.fn()
        end)
        local w = (row.text:GetStringWidth() or 120) + 24
        if w > maxWidth then maxWidth = w end
        row:Show()
    end
    for i = #actions + 1, #menu.items do
        menu.items[i]:Hide()
    end

    menu:SetSize(maxWidth, (#actions * 22) + 10)
    menu.anchor = anchorButton
    menu.awayTime = 0
    menu:ClearAllPoints()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale() or 1
    menu:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", (x / scale) - 4, (y / scale) - 4)
    menu:Show()
end

local function AcquireTrackerZoneHeader(tracker, index)
    local ts = TS(tracker)
    ts.zoneHeaders = ts.zoneHeaders or {}
    local hBtn = ts.zoneHeaders[index]
    if hBtn then return hBtn end

    local parent = tracker.ContentsFrame or tracker
    hBtn = CreateFrame("Button", nil, parent)
    CustomZoneHeaders[hBtn] = true
    hBtn:SetHeight(TRACKER_ZONE_HEADER_HEIGHT)
    hBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    hBtn:SetHitRectInsets(-26, 0, 0, 0)
    hBtn:SetFrameLevel(((parent and parent.GetFrameLevel and parent:GetFrameLevel()) or 5) + 4)

    local bg = hBtn:CreateTexture(nil, "BACKGROUND")
    hBtn.bg = bg
    bg:SetPoint("TOPLEFT", -2, 0)
    bg:SetPoint("BOTTOMRIGHT", 2, 0)
    bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    bg:SetColorTexture(0.11, 0.08, 0.035, 0.52)

    local line = hBtn:CreateTexture(nil, "BORDER")
    hBtn.line = line
    line:SetPoint("BOTTOMLEFT", -2, 0)
    line:SetPoint("BOTTOMRIGHT", 2, 0)
    line:SetHeight(1)
    line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetColorTexture(0.76, 0.60, 0.22, 0.48)

    local iconWrap = CreateFrame("Frame", nil, hBtn)
    hBtn.iconWrap = iconWrap
    iconWrap:SetSize(16, 16)
    iconWrap:SetPoint("RIGHT", hBtn, "LEFT", -6, 0)

    local collapseIcon = iconWrap:CreateTexture(nil, "ARTWORK")
    hBtn.collapseIcon = collapseIcon
    collapseIcon:SetAllPoints()
    collapseIcon:SetTexture("Interface\\Buttons\\UI-MinusButton-Up")

    local iconHighlight = iconWrap:CreateTexture(nil, "HIGHLIGHT")
    iconHighlight:SetAllPoints()
    iconHighlight:SetTexture("Interface\\Buttons\\UI-PlusButton-Hilight")
    iconHighlight:SetBlendMode("ADD")

    local countText = hBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hBtn.countText = countText
    countText:SetPoint("RIGHT", -4, 0)
    countText:SetJustifyH("RIGHT")

    local titleText = hBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hBtn.titleText = titleText
    titleText:SetPoint("LEFT", 2, 0)
    titleText:SetPoint("RIGHT", countText, "LEFT", -6, 0)
    titleText:SetJustifyH("LEFT")
    titleText:SetWordWrap(false)

    hBtn:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(0.22, 0.16, 0.06, 0.72)
        self.line:SetColorTexture(0.95, 0.78, 0.30, 0.80)
        self.titleText:SetTextColor(1.0, 0.94, 0.68)
        if GameTooltip and (not shupazForeverQuestLogDB or shupazForeverQuestLogDB.showTooltips ~= false) then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(self.zoneName or "Zone", 1, 0.82, 0)
            local status = self.isCollapsed and "Collapsed" or "Expanded"
            GameTooltip:AddLine(string.format("%d tracked quest(s) (%s)", self.questCount or 0, status), 0.9, 0.9, 0.9)
            GameTooltip:AddLine("Left-Click: Collapse / Expand Zone", 0.65, 0.65, 0.65)
            GameTooltip:AddLine("Shift-Click: Collapse / Expand All Zones", 0.65, 0.65, 0.65)
            GameTooltip:AddLine("Right-Click: Zone Options", 0.65, 0.65, 0.65)
            if tracker and (TS(tracker).maxScrollIndex or 1) > 1 then
                GameTooltip:AddLine("Mouse Wheel: Scroll Tracked List", 0.55, 0.82, 1.0)
            end
            GameTooltip:Show()
        end
    end)

    hBtn:SetScript("OnLeave", function(self)
        if self.isCollapsed then
            self.bg:SetColorTexture(0.08, 0.06, 0.03, 0.42)
            self.line:SetColorTexture(0.55, 0.44, 0.18, 0.32)
            self.titleText:SetTextColor(0.78, 0.67, 0.38)
        else
            self.bg:SetColorTexture(0.11, 0.08, 0.035, 0.52)
            self.line:SetColorTexture(0.76, 0.60, 0.22, 0.48)
            self.titleText:SetTextColor(1.00, 0.82, 0.18)
        end
        if GameTooltip then GameTooltip:Hide() end
    end)

    hBtn:SetScript("OnClick", function(self, button)
        if not self.zoneName then return end
        PlayClickSound()
        if button == "RightButton" then
            FQL:ShowTrackerZoneContextMenu(self, self.zoneName, self.grpEntries)
            return
        end
        if IsShiftKeyDown and IsShiftKeyDown() then
            FQL:ToggleAllTrackerZones()
            return
        end
        FQL:ToggleTrackerZone(self.zoneName)
    end)

    hBtn:EnableMouseWheel(true)
    hBtn:SetScript("OnMouseWheel", function(_, delta)
        if FQL and FQL.ScrollTrackerByDelta then
            FQL:ScrollTrackerByDelta(tracker, delta)
        end
    end)

    ts.zoneHeaders[index] = hBtn
    return hBtn
end

local function HideAllTrackerZoneHeaders(tracker)
    local ts = TState[tracker]
    if not ts or not ts.zoneHeaders then return end
    for _, hBtn in ipairs(ts.zoneHeaders) do
        hBtn:Hide()
    end
end

local function IsRealTrackerBlock(block)
    if type(block) ~= "table" or not block.GetObjectType then return false end
    if CustomZoneHeaders[block] or CustomClickOverlays[block] then return false end
    if (block.GetQuestID or block.SetQuestID) and not block.HeaderText and not block.usedLines then
        return false
    end
    if block.HeaderText ~= nil or block.HeaderButton ~= nil or block.usedLines ~= nil or block.AddObjective ~= nil or block.linePool ~= nil or block.parentModule ~= nil then
        return true
    end
    return false
end

local function CaptureBlockNativeAnchors(block, contents)
    local bs = BS(block)
    local h = SafeNum(block.height) or SafeNum(block:GetHeight())
    if h and h > 8 then
        bs.height = h
    end
    if bs.nativeCaptured then return end
    local numPts = block.GetNumPoints and block:GetNumPoints() or 0
    if numPts == 0 then return end

    local horizPoints = {}
    local leftOffset = SafeNum(block.offsetX)
    local rightOffset = 0
    local topOffset = nil

    for i = 1, numPts do
        local p, rel, rp, x, y = block:GetPoint(i)
        local sx = SafeNum(x) or 0
        local sy = SafeNum(y) or 0
        if p == "LEFT" or p == "RIGHT" then
            horizPoints[#horizPoints + 1] = { p = p, rel = rel or contents, rp = rp or p, x = sx, y = sy }
            if p == "LEFT" and not leftOffset then leftOffset = sx end
            if p == "RIGHT" then rightOffset = sx end
        elseif p == "TOPLEFT" then
            if not leftOffset then leftOffset = sx end
            if not topOffset and (rel == contents) then topOffset = math.abs(sy) end
        elseif p == "TOPRIGHT" then
            rightOffset = sx
        elseif p == "TOP" then
            if not topOffset and (rel == contents) then topOffset = math.abs(sy) end
        end
    end

    bs.horizPoints = horizPoints
    bs.leftOffset = leftOffset or 0
    bs.rightOffset = rightOffset or 0
    if topOffset and topOffset > 0 and topOffset < 30 then
        bs.topOffset = topOffset
    end
    local w = SafeNum(block:GetWidth())
    if w and w > 80 then
        bs.width = w
    end
    bs.nativeCaptured = true
end

local function CollectTrackerBlocksAndAttachments(tracker, questToZone, titleToQuestID)
    local contents = tracker.ContentsFrame or tracker
    local blocksByQuestID = {}
    local orderedQuestBlocks = {}
    local topBannerBlocks = {}
    local seenBlocks = {}

    local function ResolveBlockQuestID(block, keyQuestID)
        local qid = SafeNum(block.id) or SafeNum(keyQuestID) or SafeNum(block.questID)
        if qid and qid > 0 then return qid end
        if block.HeaderText and block.HeaderText.GetText and titleToQuestID then
            local ok, txt = pcall(block.HeaderText.GetText, block.HeaderText)
            local clean = ok and SafeStr(txt)
            if clean then
                clean = clean:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", "")
                if titleToQuestID[clean] then
                    return titleToQuestID[clean]
                end
            end
        end
        return nil
    end

    local function InspectCandidateBlock(block, keyQuestID, fromActiveTable)
        if not IsRealTrackerBlock(block) or seenBlocks[block] or CustomOverflowBlocks[block] or CustomClickOverlays[block] then return end
        local bs = BS(block)
        if not (fromActiveTable or block:IsShown() or bs.hiddenByZone or block.used) then return end

        local qid = ResolveBlockQuestID(block, keyQuestID)
        if not qid or qid <= 0 then return end

        if not fromActiveTable and questToZone and not questToZone[qid] then
            return
        end

        seenBlocks[block] = true
        CaptureBlockNativeAnchors(block, contents)

        if not blocksByQuestID[qid] then
            local entry = {
                questID = qid,
                block = block,
                attachments = {},
            }
            blocksByQuestID[qid] = entry
            orderedQuestBlocks[#orderedQuestBlocks + 1] = entry
        end
    end

    if tracker.firstBlock then
        local curr = tracker.firstBlock
        local guard = 0
        while curr and guard < 200 do
            guard = guard + 1
            InspectCandidateBlock(curr, nil, true)
            curr = curr.nextBlock
        end
    end

    if type(tracker.usedBlocks) == "table" then
        for _, templateBlocks in pairs(tracker.usedBlocks) do
            if type(templateBlocks) == "table" then
                for k, block in pairs(templateBlocks) do
                    InspectCandidateBlock(block, k, block.used ~= false)
                end
            end
        end
    end

    if contents and contents.GetChildren then
        for _, child in ipairs({ contents:GetChildren() }) do
            InspectCandidateBlock(child, nil, false)
        end
    end

    local function AddAttachment(entry, frameObj)
        if not entry or not frameObj or frameObj == entry.block then return end
        for _, existing in ipairs(entry.attachments) do
            if existing == frameObj then return end
        end
        entry.attachments[#entry.attachments + 1] = frameObj
    end

    for _, entry in pairs(blocksByQuestID) do
        local b = entry.block
        if b.poiButton then AddAttachment(entry, b.poiButton) end
        if b.ItemButton then AddAttachment(entry, b.ItemButton) end
        if b.itemButton then AddAttachment(entry, b.itemButton) end
        if b.rightEdgeFrame then AddAttachment(entry, b.rightEdgeFrame) end
        if b.groupFinderButton then AddAttachment(entry, b.groupFinderButton) end
        if type(b.addedRegions) == "table" then
            for reg in pairs(b.addedRegions) do
                if type(reg) == "table" and reg.GetObjectType then
                    AddAttachment(entry, reg)
                end
            end
        end
    end

    local function ScanChildrenForAttachments(parentFrame)
        if not parentFrame or not parentFrame.GetChildren then return end
        for _, child in ipairs({ parentFrame:GetChildren() }) do
            if not seenBlocks[child] and not CustomZoneHeaders[child] and not CustomOverflowBlocks[child] and not CustomClickOverlays[child] then
                local cQuestID = SafeNum(child.questID)
                if not cQuestID and type(child.GetQuestID) == "function" then
                    local ok, id = pcall(child.GetQuestID, child)
                    if ok then cQuestID = SafeNum(id) end
                end
                if not cQuestID and type(child.GetAttribute) == "function" then
                    local ok, id = pcall(child.GetAttribute, child, "questID")
                    if ok then cQuestID = SafeNum(id) end
                end
                if cQuestID and blocksByQuestID[cQuestID] then
                    AddAttachment(blocksByQuestID[cQuestID], child)
                elseif child:IsShown() and parentFrame == contents and IsRealTrackerBlock(child) then
                    topBannerBlocks[#topBannerBlocks + 1] = child
                end
            end
        end
    end

    ScanChildrenForAttachments(contents)
    if tracker ~= contents then
        ScanChildrenForAttachments(tracker)
    end

    return orderedQuestBlocks, topBannerBlocks
end

function FQL:EnsureTrackerHeaderZoneButton(tracker)
    if not tracker or not tracker.Header then return end
    local ts = TS(tracker)
    if ts.headerZoneBtn then return end
    if not CanChangeFrame(tracker.Header) then return end
    local header = tracker.Header
    local minBtn = header.MinimizeButton or header.FilterButton
    local btn = CreateFrame("Button", nil, header)
    ts.headerZoneBtn = btn
    btn:SetSize(16, 16)
    if minBtn then
        btn:SetPoint("RIGHT", minBtn, "LEFT", -6, 0)
    else
        btn:SetPoint("RIGHT", header, "RIGHT", -28, 0)
    end

    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetAllPoints()
    btn.icon:SetTexture("Interface\\Buttons\\UI-MinusButton-Up")

    btn.hl = btn:CreateTexture(nil, "HIGHLIGHT")
    btn.hl:SetAllPoints()
    btn.hl:SetTexture("Interface\\Buttons\\UI-PlusButton-Hilight")
    btn.hl:SetBlendMode("ADD")

    btn:SetScript("OnClick", function()
        PlayClickSound()
        FQL:ToggleAllTrackerZones()
    end)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Collapse / Expand All Zones", 1, 0.82, 0)
        GameTooltip:AddLine("Click to collapse or expand all zone sections in the Objective Tracker.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
end

local function ApplyFontToFontString(fs, fontPath)
    if not fs or type(fs.GetFont) ~= "function" or type(fs.SetFont) ~= "function" then return end
    local ok, curFont, curSize, curFlags = pcall(fs.GetFont, fs)
    if not ok then return end
    local fst = FS(fs)
    if not fst.origFont then
        fst.origFont = SafeStr(curFont) or (STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF")
        local sz = SafeNum(curSize) or 12
        if sz <= 0 then sz = 12 end
        fst.origSize = sz
        fst.origFlags = SafeStr(curFlags) or ""
    end
    local targetFont = fontPath or fst.origFont
    local fontScale = (shupazForeverQuestLogDB and SafeNum(shupazForeverQuestLogDB.trackerFontScale)) or 1.0
    if fontScale < 0.5 then fontScale = 0.5 elseif fontScale > 2.5 then fontScale = 2.5 end
    local baseSize = fst.origSize or 12
    if baseSize <= 0 then baseSize = 12 end
    local targetSize = math.max(8, math.floor(baseSize * fontScale + 0.5))
    local flags = SafeStr(curFlags) or fst.origFlags or ""
    local curNumSize = SafeNum(curSize)
    if curFont ~= targetFont or not curNumSize or math.abs(curNumSize - targetSize) > 0.25 then
        pcall(fs.SetFont, fs, targetFont, targetSize, flags)
    end
end

local function ApplyFontToTrackerBlock(block, fontPath)
    if not block then return end
    if block.HeaderText then
        ApplyFontToFontString(block.HeaderText, fontPath)
    end
    if block.HeaderButton and block.HeaderButton.GetFontString then
        ApplyFontToFontString(block.HeaderButton:GetFontString(), fontPath)
    end
    if type(block.usedLines) == "table" then
        for _, line in pairs(block.usedLines) do
            if type(line) == "table" then
                ApplyFontToFontString(line.Text, fontPath)
                ApplyFontToFontString(line.Dash, fontPath)
            end
        end
    end
    if type(block.lines) == "table" then
        for _, line in pairs(block.lines) do
            if type(line) == "table" then
                ApplyFontToFontString(line.Text, fontPath)
                ApplyFontToFontString(line.Dash, fontPath)
            end
        end
    end
    if block.GetRegions then
        for _, reg in ipairs({ block:GetRegions() }) do
            if reg and reg.GetObjectType and reg:GetObjectType() == "FontString" then
                ApplyFontToFontString(reg, fontPath)
            end
        end
    end
    if block.GetChildren then
        for _, child in ipairs({ block:GetChildren() }) do
            if child and child ~= block.ItemButton and child ~= block.itemButton and child ~= block.poiButton then
                if child.Text then ApplyFontToFontString(child.Text, fontPath) end
                if child.Dash then ApplyFontToFontString(child.Dash, fontPath) end
                if child.GetRegions then
                    for _, reg in ipairs({ child:GetRegions() }) do
                        if reg and reg.GetObjectType and reg:GetObjectType() == "FontString" then
                            ApplyFontToFontString(reg, fontPath)
                        end
                    end
                end
            end
        end
    end
end

local function ApplyBlockHeaderColor(block, qid, qMeta)
    if not block or not GetDifficultyColor then return end
    local qLevel = 0
    if qMeta then
        local d = SafeNum(qMeta.difficultyLevel)
        local l = SafeNum(qMeta.level)
        qLevel = (d and d > 0) and d or ((l and l > 0) and l or 0)
    end
    if qLevel <= 0 and qid and qid > 0 then
        if C_QuestLog and C_QuestLog.GetQuestDifficultyLevel then
            local ok, dLvl = pcall(C_QuestLog.GetQuestDifficultyLevel, qid)
            if ok and SafeNum(dLvl) and dLvl > 0 then
                qLevel = dLvl
            end
        end
        if qLevel <= 0 and C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetInfo then
            local ok, idx = pcall(C_QuestLog.GetLogIndexForQuestID, qid)
            if ok and SafeNum(idx) and idx > 0 then
                local ok2, info = pcall(C_QuestLog.GetInfo, idx)
                if ok2 and type(info) == "table" then
                    local d = SafeNum(info.difficultyLevel)
                    local l = SafeNum(info.level)
                    qLevel = (d and d > 0) and d or ((l and l > 0) and l or 0)
                end
            end
        end
    end

    local r, g, b = GetDifficultyColor(qLevel, qid)
    local hex = string.format("%02x%02x%02x", math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
    local tagName = qMeta and SafeStr(qMeta.tagName) or nil
    local tagAbbr = qMeta and SafeStr(qMeta.tagAbbr) or nil
    if (not tagAbbr or tagAbbr == "" or not tagName or tagName == "") and GetQuestTagDetails and qid and qid > 0 then
        local tName, tAbbr = GetQuestTagDetails(qid, nil)
        if not tagName or tagName == "" then tagName = SafeStr(tName) end
        if not tagAbbr or tagAbbr == "" then tagAbbr = SafeStr(tAbbr) end
    end
    local displayTag = (tagAbbr == "+") and (_G.ELITE or "Elite") or tagName
    local tagSuffix = (displayTag and displayTag ~= "") and (" (" .. displayTag .. ")") or nil

    local function ColorizeFontString(fs)
        if not fs or type(fs.GetText) ~= "function" then return end
        local ok, txt = pcall(fs.GetText, fs)
        if not ok or not txt or txt == "" then return end

        local clean = txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        if tagAbbr and tagAbbr ~= "" then
            local lvlPrefix, rest = clean:match("^%[(%d+)%]%s*(.*)$")
            if lvlPrefix then
                clean = "[" .. lvlPrefix .. tagAbbr .. "] " .. rest
            elseif qLevel and qLevel > 0 and not clean:match("^%[") then
                clean = "[" .. tostring(qLevel) .. tagAbbr .. "] " .. clean
            end
        elseif qLevel and qLevel > 0 and not clean:match("^%[") then
            clean = "[" .. tostring(qLevel) .. "] " .. clean
        end
        local completeLabel = _G.COMPLETE or "Complete"
        local failedLabel = _G.FAILED or "Failed"
        local completePlain = " (" .. completeLabel .. ")"
        local failedPlain = " (" .. failedLabel .. ")"
        if #clean >= #completePlain and clean:sub(-#completePlain) == completePlain then
            clean = clean:sub(1, -#completePlain - 1)
        elseif #clean >= #failedPlain and clean:sub(-#failedPlain) == failedPlain then
            clean = clean:sub(1, -#failedPlain - 1)
        end

        if tagSuffix then
            local suffixLen = #tagSuffix
            if #clean < suffixLen or clean:sub(-suffixLen) ~= tagSuffix then
                clean = clean .. tagSuffix
            end
        end

        local statusText = ""
        if qMeta and qMeta.completeState == 1 then
            statusText = " |cff40ff40(" .. completeLabel .. ")|r"
        elseif qMeta and qMeta.completeState == -1 then
            statusText = " |cffff4040(" .. failedLabel .. ")|r"
        end
        pcall(fs.SetText, fs, "|cff" .. hex .. clean .. "|r" .. statusText)
        if fs.SetTextColor then
            pcall(fs.SetTextColor, fs, r, g, b)
        end
    end

    if block.HeaderText then
        ColorizeFontString(block.HeaderText)
    end
    if block.HeaderButton and block.HeaderButton.GetFontString then
        ColorizeFontString(block.HeaderButton:GetFontString())
    end

    if not CustomOverflowBlocks[block] then
        local bs = BS(block)
        if qMeta and qMeta.completeState == 1 and type(block.usedLines) == "table" then
            local hidAny = false
            local hiddenLines = bs.hiddenLines
            if not hiddenLines then
                hiddenLines = {}
                bs.hiddenLines = hiddenLines
            end
            for _, line in pairs(block.usedLines) do
                if type(line) == "table" and line.Hide and CanChangeFrame(line) then
                    pcall(line.Hide, line)
                    hiddenLines[line] = true
                    hidAny = true
                end
            end
            if hidAny and block.HeaderText and block.HeaderText.GetStringHeight then
                local hdrH = SafeNum(block.HeaderText:GetStringHeight()) or 14
                local hasItemBtn = (block.ItemButton and block.ItemButton.IsShown and block.ItemButton:IsShown())
                local minCompactH = hasItemBtn and 26 or 16
                local compactH = math.max(minCompactH, hdrH + 4)
                bs.compactHeight = compactH
                bs.height = compactH
                if CanChangeFrame(block) and block.SetHeight then
                    pcall(block.SetHeight, block, compactH)
                end
            else
                bs.compactHeight = nil
            end
        else
            bs.compactHeight = nil
            if bs.hiddenLines and type(block.usedLines) == "table" then
                for _, line in pairs(block.usedLines) do
                    if bs.hiddenLines[line] and type(line) == "table" and line.Show and CanChangeFrame(line) then
                        pcall(line.Show, line)
                    end
                end
                bs.hiddenLines = nil
            end
        end
    end
end

local function HideAllOverflowQuestBlocks(tracker)
    local ts = TState[tracker]
    if not ts or not ts.overflowBlocks then return end
    for _, b in ipairs(ts.overflowBlocks) do
        b:Hide()
    end
end

local function GetOverflowQuestObjectives(questID, logIndex, completeState)
    if completeState == 1 then
        return {}
    end
    local objectives = {}
    if C_QuestLog and C_QuestLog.GetQuestObjectives and questID and questID > 0 then
        local ok, list = pcall(C_QuestLog.GetQuestObjectives, questID)
        if ok and type(list) == "table" then
            for _, o in ipairs(list) do
                if type(o) == "table" and SafeStr(o.text) then
                    objectives[#objectives + 1] = {
                        text = o.text,
                        finished = o.finished == true,
                    }
                end
            end
        end
    end
    if #objectives == 0 and GetNumQuestLeaderBoards and GetQuestLogLeaderBoard and logIndex then
        local okN, num = pcall(GetNumQuestLeaderBoards, logIndex)
        num = (okN and SafeNum(num)) or 0
        for i = 1, num do
            local okL, desc, _, finished = pcall(GetQuestLogLeaderBoard, i, logIndex)
            if okL and SafeStr(desc) then
                objectives[#objectives + 1] = {
                    text = desc,
                    finished = finished == true or finished == 1,
                }
            end
        end
    end
    if #objectives == 0 and completeState == 1 then
        objectives[1] = {
            text = _G.QUEST_WATCH_QUEST_READY or "Ready for turn-in",
            finished = true,
        }
    end
    return objectives
end

local function GetNativeBlockFontSample(tracker)
    if not tracker then return nil end
    local function SampleFromBlock(b)
        if not b or CustomOverflowBlocks[b] then return nil end
        if not b.HeaderText or type(b.HeaderText.GetFont) ~= "function" then return nil end
        local okH, hFont, hSize, hFlags = pcall(b.HeaderText.GetFont, b.HeaderText)
        if not okH or not hFont then return nil end
        local sample = {
            headerFont = hFont,
            headerSize = SafeNum(hSize) or 12,
            headerFlags = SafeStr(hFlags) or "",
            hasLevelPrefix = false,
        }
        if type(b.HeaderText.GetText) == "function" then
            local okT, hTxt = pcall(b.HeaderText.GetText, b.HeaderText)
            if okT and type(hTxt) == "string" then
                local clean = hTxt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                if clean:match("^%[%d+[^%]]*%]%s+") then
                    sample.hasLevelPrefix = true
                end
            end
        end
        if type(b.usedLines) == "table" then
            for _, ln in pairs(b.usedLines) do
                if type(ln) == "table" and ln.Text and type(ln.Text.GetFont) == "function" then
                    local okL, lFont, lSize, lFlags = pcall(ln.Text.GetFont, ln.Text)
                    if okL and lFont then
                        sample.lineFont = lFont
                        sample.lineSize = SafeNum(lSize) or 12
                        sample.lineFlags = SafeStr(lFlags) or ""
                        break
                    end
                end
            end
        end
        return sample
    end

    if tracker.firstBlock then
        local curr = tracker.firstBlock
        local guard = 0
        while curr and guard < 20 do
            guard = guard + 1
            local s = SampleFromBlock(curr)
            if s then return s end
            curr = curr.nextBlock
        end
    end
    if type(tracker.usedBlocks) == "table" then
        for _, templateBlocks in pairs(tracker.usedBlocks) do
            if type(templateBlocks) == "table" then
                for _, b in pairs(templateBlocks) do
                    local s = SampleFromBlock(b)
                    if s then return s end
                end
            end
        end
    end
    return nil
end

local function ApplyOverflowBaseFont(fs, fontName, fontSize, fontFlags)
    if not fs or not fontName then return end
    local fst = FS(fs)
    fst.origFont = fontName
    fst.origSize = fontSize or 12
    fst.origFlags = fontFlags or ""
    pcall(fs.SetFont, fs, fst.origFont, fst.origSize, fst.origFlags)
end

local function ShowOverflowQuestContextMenu(block, questID, logIndex, title)
    if _G.MenuUtil and type(_G.MenuUtil.CreateContextMenu) == "function" then
        _G.MenuUtil.CreateContextMenu(block, function(_, rootDescription)
            rootDescription:CreateTitle(title or ("Quest " .. tostring(questID)))
            local isSuperTracked = FQL.IsQuestSuperTracked and FQL.IsQuestSuperTracked(questID)
            rootDescription:CreateButton(isSuperTracked and "Unfocus" or "Focus", function()
                if FQL.SetQuestSuperTracked then
                    FQL.SetQuestSuperTracked(isSuperTracked and 0 or questID)
                end
            end)
            rootDescription:CreateButton("Open Quest Details", function()
                if FQL.OpenToQuest then
                    FQL:OpenToQuest(questID)
                end
            end)
            rootDescription:CreateButton("Untrack", function()
                if FQL.ToggleQuestWatchByID then
                    FQL.ToggleQuestWatchByID(questID, logIndex)
                end
                if FQL.Refresh then
                    FQL:Refresh()
                end
            end)
            rootDescription:CreateButton("Abandon", function()
                if FQL.AbandonSelectedQuest then
                    FQL.AbandonSelectedQuest(questID, title)
                end
            end)
        end)
        return
    end
    if FQL.ShowQuestContextMenu then
        FQL:ShowQuestContextMenu(block, {
            questID = questID,
            logIndex = logIndex,
            title = title,
        })
    end
end

local function MeasureBlockHeight(b, bs)
    if not b then return 36 end
    if CustomOverflowBlocks[b] then
        return SafeNum(b.height) or (bs and bs.height) or SafeNum(b:GetHeight()) or 36
    end
    if bs and bs.compactHeight then
        return bs.compactHeight
    end
    local nativeH = SafeNum(b.height) or (bs and bs.height) or SafeNum(b:GetHeight()) or 36
    local measured = 0
    if b.HeaderText and b.HeaderText.GetStringHeight then
        local ok, hh = pcall(b.HeaderText.GetStringHeight, b.HeaderText)
        if ok and SafeNum(hh) and hh > 0 then
            measured = hh
        end
    end
    if measured > 0 then
        local lineSpacing = (b.parentModule and SafeNum(b.parentModule.lineSpacing)) or 4
        if type(b.usedLines) == "table" then
            for _, line in pairs(b.usedLines) do
                if type(line) == "table" and line.IsShown and line:IsShown() then
                    local lh = (line.Text and line.Text.GetStringHeight and SafeNum(line.Text:GetStringHeight()))
                        or (line.GetHeight and SafeNum(line:GetHeight())) or 0
                    if lh > 0 then
                        measured = measured + lineSpacing + lh
                    end
                end
            end
        end
        if type(b.addedRegions) == "table" then
            for reg in pairs(b.addedRegions) do
                if type(reg) == "table" and reg ~= b.ItemButton and reg ~= b.rightEdgeFrame and reg ~= b.groupFinderButton
                    and reg.IsShown and reg:IsShown() and reg.GetHeight then
                    local rh = SafeNum(reg:GetHeight()) or 0
                    if rh > 0 then
                        measured = measured + lineSpacing + rh
                    end
                end
            end
        end
        if b.ItemButton and b.ItemButton.IsShown and b.ItemButton:IsShown() then
            measured = math.max(measured, 26)
        end
        return math.max(nativeH, math.ceil(measured) + 2)
    end
    return nativeH
end

local function TryShowAutoCompleteQuest(qid)
    if not qid or qid <= 0 or not _G.ShowQuestComplete then return false end
    local isComplete = false
    if C_QuestLog and C_QuestLog.IsComplete then
        local okC, c = pcall(C_QuestLog.IsComplete, qid)
        if okC and c == true then isComplete = true end
    end
    if not isComplete then return false end

    -- Read isAutoComplete directly from C_QuestLog.GetInfo (never call Blizzard's global QuestCache,
    -- which would taint Blizzard's shared quest cache objects read by WorldMap QuestDataProvider).
    local isAutoComplete = false
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetInfo then
        local okI, idx = pcall(C_QuestLog.GetLogIndexForQuestID, qid)
        if okI and SafeNum(idx) and idx > 0 then
            local okInfo, info = pcall(C_QuestLog.GetInfo, idx)
            if okInfo and type(info) == "table" and info.isAutoComplete then
                isAutoComplete = true
            end
        end
    end
    if isAutoComplete then
        if _G.QuestObjectiveTracker and _G.QuestObjectiveTracker.RemoveAutoQuestPopUp then
            pcall(_G.QuestObjectiveTracker.RemoveAutoQuestPopUp, _G.QuestObjectiveTracker, qid)
        end
        pcall(_G.ShowQuestComplete, qid)
        return true
    end
    return false
end

local function TrySetTextureAtlas(tex, atlasName)
    if not tex or not atlasName or type(tex.SetAtlas) ~= "function" then return false end
    if C_Texture and C_Texture.GetAtlasInfo then
        local okInfo, info = pcall(C_Texture.GetAtlasInfo, atlasName)
        if not okInfo or not info then
            return false
        end
    end
    local ok = pcall(tex.SetAtlas, tex, atlasName, true)
    return ok and true or false
end

local function UpdateOverflowPOIStyle(poi, completeState, isSuperTracked)
    if not poi then return end
    poi._completeState = completeState
    poi._isSelected = isSuperTracked and true or false

    local normalAtlas = poi._isSelected and "UI-QuestPoi-QuestNumber-SuperTracked" or "UI-QuestPoi-QuestNumber"
    if not TrySetTextureAtlas(poi.normalTex, normalAtlas) then
        poi.normalTex:SetTexture("Interface\\WorldMap\\UI-QuestPoi-NumberIcons")
        poi.normalTex:SetTexCoord(0.875, 1.0, 0.875, 1.0)
        poi.normalTex:SetSize(28, 28)
    end

    if poi.glowTex then
        if poi._isSelected then
            if not TrySetTextureAtlas(poi.glowTex, "UI-QuestPoi-OuterGlow") then
                poi.glowTex:SetTexture("Interface\\WorldMap\\UI-QuestPoi-IconGlow")
                poi.glowTex:SetTexCoord(0, 1, 0, 1)
                poi.glowTex:SetSize(44, 44)
            end
            poi.glowTex:Show()
        else
            poi.glowTex:Hide()
        end
    end

    if poi.hlTex then
        if not TrySetTextureAtlas(poi.hlTex, "UI-QuestPoi-InnerGlow") then
            poi.hlTex:SetTexture("Interface\\WorldMap\\UI-QuestPoi-NumberIcons")
            poi.hlTex:SetTexCoord(0.625, 0.750, 0.375, 0.5)
            poi.hlTex:SetSize(28, 28)
        end
    end

    if poi.iconTex then
        if completeState == 1 then
            if not TrySetTextureAtlas(poi.iconTex, "UI-QuestIcon-TurnIn-Normal") then
                poi.iconTex:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")
                poi.iconTex:SetTexCoord(0, 1, 0, 1)
                poi.iconTex:SetSize(14, 14)
            end
        else
            local progAtlas = poi._isSelected and "Quest-In-Progress-Icon-Brown" or "Quest-In-Progress-Icon-yellow"
            if not TrySetTextureAtlas(poi.iconTex, progAtlas) then
                poi.iconTex:SetTexture("Interface\\Common\\Indicator-Yellow")
                poi.iconTex:SetTexCoord(0, 1, 0, 1)
                poi.iconTex:SetSize(12, 12)
            end
        end
        poi.iconTex:Show()
    end
end

local function UpdateOverflowSpokenButton(block, tracker, qid, baseLevel)
    if not block then return end
    local canShow = FQL.CanShowSpokenQuestButton and FQL.CanShowSpokenQuestButton("tracker", qid)
    if not canShow then
        if block.spokenPlayBtn then
            block.spokenPlayBtn:Hide()
        end
        return
    end

    local btn = block.spokenPlayBtn
    if not btn then
        btn = CreateFrame("Button", nil, block)
        btn:SetSize(14, 14)
        btn:SetHitRectInsets(1, 1, 1, 1)
        btn:EnableMouse(true)
        btn:RegisterForClicks("LeftButtonUp")
        btn:EnableMouseWheel(true)

        local sp = _G.Spoken
        local dressed = false
        if type(sp) == "table" and type(sp.DressBoxButton) == "function" then
            local ok = pcall(sp.DressBoxButton, sp, btn)
            if ok then
                if type(btn.SetBox) == "function" then
                    pcall(btn.SetBox, btn, "QuestLog-icon-ticksquare", 14, 14)
                end
                local back = btn:CreateTexture(nil, "BACKGROUND", nil, -1)
                back:SetPoint("TOPLEFT", 1, -1)
                back:SetPoint("BOTTOMRIGHT", -1, 1)
                back:SetColorTexture(0, 0, 0, 0.6)
                dressed = true
            end
        end
        if not dressed then
            local bg = btn:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetColorTexture(0, 0, 0, 0.65)
            local icon = btn:CreateTexture(nil, "ARTWORK")
            icon:SetPoint("TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", -1, 1)
            icon:SetTexture("Interface\\COMMON\\VOICECHAT-SPEAKER")
            btn._fallbackIcon = icon
        end

        btn:SetScript("OnMouseWheel", function(_, delta)
            if FQL and FQL.ScrollTrackerByDelta then
                FQL:ScrollTrackerByDelta(tracker, delta)
            end
        end)
        btn:SetScript("OnClick", function(self)
            local clickQID = SafeNum(self.questID)
            if not clickQID or clickQID <= 0 then return end
            PlayClickSound()
            if FQL.ToggleSpokenQuestStory then
                FQL.ToggleSpokenQuestStory(clickQID)
            end
            if FQL.SyncSpokenButtonVisual then
                FQL.SyncSpokenButtonVisual(self, clickQID)
            end
            if GameTooltip and GameTooltip:GetOwner() == self and FQL.ShowSpokenPlayTooltip then
                FQL.ShowSpokenPlayTooltip(self, clickQID)
            end
        end)
        btn:HookScript("OnEnter", function(self)
            if FQL.ShowSpokenPlayTooltip then
                FQL.ShowSpokenPlayTooltip(self, self.questID)
            end
        end)
        btn:HookScript("OnLeave", function(self)
            if GameTooltip and GameTooltip:GetOwner() == self then
                GameTooltip:Hide()
            end
        end)

        block.spokenPlayBtn = btn
    end

    btn.questID = qid
    btn:ClearAllPoints()
    btn:SetPoint("TOPRIGHT", block, "TOPRIGHT", 0, 0)
    btn:SetFrameLevel((baseLevel or (block.GetFrameLevel and block:GetFrameLevel()) or 5) + 3)
    if FQL.SyncSpokenButtonVisual then
        FQL.SyncSpokenButtonVisual(btn, qid)
    end
    btn:Show()
end

local function AcquireOverflowQuestBlock(tracker, contents, index, qid, qMeta, width)
    local ts = TS(tracker)
    ts.overflowBlocks = ts.overflowBlocks or {}
    local block = ts.overflowBlocks[index]
    local blockWidth = (width and width > 80) and width or 220
    local fontPath = FQL:GetTrackerFontPath()
    local nativeSample = GetNativeBlockFontSample(tracker)
    local targetLevel = ((contents and contents.GetFrameLevel and contents:GetFrameLevel()) or 5) + 4

    if not block then
        block = CreateFrame("Button", nil, contents)
        block:EnableMouse(true)
        block:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        block:SetFrameLevel(targetLevel)
        CustomOverflowBlocks[block] = true

        block.HeaderText = block:CreateFontString(nil, "OVERLAY", _G.ObjectiveFont and "ObjectiveFont" or "GameFontNormal")
        block.HeaderText:SetPoint("TOPLEFT", block, "TOPLEFT", 0, 0)
        block.HeaderText:SetPoint("RIGHT", block, "RIGHT", -4, 0)
        block.HeaderText:SetJustifyH("LEFT")
        block.HeaderText:SetWordWrap(true)
        block.HeaderText:SetShadowOffset(1, -1)
        block.HeaderText:SetShadowColor(0, 0, 0, 1)

        -- Pure custom POI button (never inherit Blizzard's POIButtonTemplate, which registers
        -- into global EventRegistry and mutates QuestCache, tainting WorldMap QuestPinTemplate).
        local poiBtn = CreateFrame("Button", nil, block)
        poiBtn:SetSize(20, 20)
        poiBtn:EnableMouse(true)
        poiBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        poiBtn:SetFrameLevel(targetLevel + 1)

        local glowTex = poiBtn:CreateTexture(nil, "BACKGROUND")
        glowTex:SetPoint("CENTER")
        glowTex:SetBlendMode("ADD")
        glowTex:Hide()
        poiBtn.glowTex = glowTex

        local normalTex = poiBtn:CreateTexture(nil, "ARTWORK", nil, 0)
        normalTex:SetPoint("CENTER")
        poiBtn.normalTex = normalTex

        local iconTex = poiBtn:CreateTexture(nil, "ARTWORK", nil, 1)
        iconTex:SetPoint("CENTER")
        poiBtn.iconTex = iconTex

        local hlTex = poiBtn:CreateTexture(nil, "OVERLAY")
        hlTex:SetPoint("CENTER")
        hlTex:SetBlendMode("ADD")
        hlTex:Hide()
        poiBtn.hlTex = hlTex

        poiBtn:SetScript("OnEnter", function(self)
            if self.hlTex then self.hlTex:Show() end
        end)
        poiBtn:SetScript("OnLeave", function(self)
            if self.hlTex then self.hlTex:Hide() end
        end)
        poiBtn:SetScript("OnMouseDown", function(self)
            if self.iconTex then
                self.iconTex:ClearAllPoints()
                self.iconTex:SetPoint("CENTER", 1, -1)
            end
        end)
        poiBtn:SetScript("OnMouseUp", function(self)
            if self.iconTex then
                self.iconTex:ClearAllPoints()
                self.iconTex:SetPoint("CENTER", 0, 0)
            end
        end)
        poiBtn:SetScript("OnClick", function(self, button)
            local pQID = SafeNum(self.questID)
            if not pQID or pQID <= 0 then return end
            local parentBlk = self:GetParent()
            if button == "RightButton" then
                ShowOverflowQuestContextMenu(
                    parentBlk or self,
                    pQID,
                    parentBlk and parentBlk.logIndex,
                    (parentBlk and parentBlk.questTitle) or ("Quest " .. tostring(pQID))
                )
                return
            end
            if IsModifiedClick and IsModifiedClick("CHATLINK") then
                if FQL.TryInsertQuestChatLink and FQL.TryInsertQuestChatLink(pQID, parentBlk and parentBlk.questTitle, parentBlk and parentBlk.questLevel) then
                    return
                end
            end
            if (IsModifiedClick and IsModifiedClick("QUESTWATCHTOGGLE")) or (IsShiftKeyDown and IsShiftKeyDown()) then
                if FQL.ToggleQuestWatchByID then
                    FQL.ToggleQuestWatchByID(pQID, parentBlk and parentBlk.logIndex)
                end
                if FQL.Refresh then
                    FQL:Refresh()
                end
                return
            end
            PlayClickSound()
            local wasSuperTracked = (FQL.IsQuestSuperTracked and FQL.IsQuestSuperTracked(pQID)) and true or false
            if wasSuperTracked then
                if C_SuperTrack and C_SuperTrack.ClearAllSuperTracked then
                    pcall(C_SuperTrack.ClearAllSuperTracked)
                elseif FQL.SetQuestSuperTracked then
                    FQL.SetQuestSuperTracked(0)
                end
            elseif FQL.SetQuestSuperTracked then
                FQL.SetQuestSuperTracked(pQID)
            end
            UpdateOverflowPOIStyle(self, self._completeState, not wasSuperTracked)
        end)
        poiBtn:EnableMouseWheel(true)
        poiBtn:SetScript("OnMouseWheel", function(_, delta)
            if FQL and FQL.ScrollTrackerByDelta then
                FQL:ScrollTrackerByDelta(tracker, delta)
            end
        end)
        poiBtn:SetPoint("TOPRIGHT", block.HeaderText, "TOPLEFT", -7, 5)
        block.poiButton = poiBtn

        block.usedLines = {}
        block:SetScript("OnEnter", function(self)
            if self.HeaderText then
                self.HeaderText:SetAlpha(1)
            end
            for _, ln in ipairs(self.usedLines or {}) do
                if ln and ln:IsShown() and ln.Text and not ln._isFinished then
                    ln.Text:SetTextColor(1.0, 1.0, 1.0)
                    if ln.Dash then ln.Dash:SetTextColor(1.0, 1.0, 1.0) end
                end
            end
            if IsInGroup and IsInGroup() and GameTooltip and GameTooltip.SetQuestPartyProgress and SafeNum(self.questID) then
                GameTooltip:ClearAllPoints()
                GameTooltip:SetPoint("TOPRIGHT", self, "TOPLEFT", 0, 0)
                GameTooltip:SetOwner(self, "ANCHOR_PRESERVE")
                pcall(GameTooltip.SetQuestPartyProgress, GameTooltip, self.questID)
            end
        end)
        block:SetScript("OnLeave", function(self)
            if self.HeaderText then
                self.HeaderText:SetAlpha(1)
            end
            for _, ln in ipairs(self.usedLines or {}) do
                if ln and ln:IsShown() and ln.Text then
                    if ln._isFinished then
                        ln.Text:SetTextColor(0.55, 0.55, 0.55)
                        if ln.Dash then ln.Dash:SetTextColor(0.55, 0.55, 0.55) end
                    else
                        ln.Text:SetTextColor(0.90, 0.90, 0.90)
                        if ln.Dash then ln.Dash:SetTextColor(0.90, 0.90, 0.90) end
                    end
                end
            end
            if GameTooltip and GameTooltip:GetOwner() == self then
                GameTooltip:Hide()
            end
        end)
        block:SetScript("OnClick", function(self, button)
            local clickQID = SafeNum(self.questID)
            if not clickQID or clickQID <= 0 then return end
            if IsModifiedClick and IsModifiedClick("CHATLINK") then
                if FQL.TryInsertQuestChatLink and FQL.TryInsertQuestChatLink(clickQID, self.questTitle, self.questLevel) then
                    return
                end
            end
            if IsModifiedClick and IsModifiedClick("QUESTWATCHTOGGLE") then
                if FQL.ToggleQuestWatchByID then
                    FQL.ToggleQuestWatchByID(clickQID, self.logIndex)
                end
                if FQL.Refresh then
                    FQL:Refresh()
                end
                return
            end
            if button == "RightButton" then
                ShowOverflowQuestContextMenu(self, clickQID, self.logIndex, self.questTitle or ("Quest " .. tostring(clickQID)))
                return
            elseif button == "LeftButton" then
                if TryShowAutoCompleteQuest(clickQID) then
                    return
                end
                if FQL.OpenToQuest then
                    FQL:OpenToQuest(clickQID)
                end
            end
        end)

        ts.overflowBlocks[index] = block
    end

    block.id = qid
    block.questID = qid
    block.logIndex = qMeta and qMeta.logIndex
    block.questLevel = qMeta and SafeNum(qMeta.level)
    block:EnableMouse(true)
    block:SetFrameLevel(targetLevel)
    block:SetWidth(blockWidth)
    block:Show()

    if block.poiButton then
        local poi = block.poiButton
        poi.questID = qid
        poi:EnableMouse(true)
        poi:SetFrameLevel(targetLevel + 1)
        local isSuperTracked = (FQL.IsQuestSuperTracked and FQL.IsQuestSuperTracked(qid)) and true or false
        UpdateOverflowPOIStyle(poi, qMeta and qMeta.completeState, isSuperTracked)
        poi:Show()
    end

    UpdateOverflowSpokenButton(block, tracker, qid, targetLevel)

    if nativeSample and nativeSample.headerFont then
        ApplyOverflowBaseFont(block.HeaderText, nativeSample.headerFont, nativeSample.headerSize, nativeSample.headerFlags)
    end
    ApplyFontToFontString(block.HeaderText, fontPath)
    block.HeaderText:SetHeight(0)
    block.HeaderText:SetWidth(math.max(40, blockWidth - 4))
    local rawTitle = (qMeta and SafeStr(qMeta.title)) or ("Quest " .. tostring(qid))
    block.questTitle = rawTitle
    local title = rawTitle
    local qTagName = qMeta and SafeStr(qMeta.tagName) or nil
    local qTagAbbr = (qMeta and SafeStr(qMeta.tagAbbr)) or ""
    if qMeta and SafeNum(qMeta.level) and qMeta.level > 0 then
        title = "[" .. tostring(qMeta.level) .. qTagAbbr .. "] " .. rawTitle
    end
    local displayTag = (qTagAbbr == "+") and (_G.ELITE or "Elite") or qTagName
    if displayTag and displayTag ~= "" then
        local tagSuffix = " (" .. displayTag .. ")"
        if #title < #tagSuffix or title:sub(-#tagSuffix) ~= tagSuffix then
            title = title .. tagSuffix
        end
    end
    block.HeaderText:SetText(title)
    local headerHeight = math.max(14, SafeNum(block.HeaderText:GetStringHeight()) or 14)

    local objectives = GetOverflowQuestObjectives(qid, qMeta and qMeta.logIndex, qMeta and qMeta.completeState)
    local totalHeight = headerHeight
    local prevAnchor = block.HeaderText
    local lineWidth = math.max(40, blockWidth - 4)
    local textWidth = math.max(30, lineWidth - 10)
    local lineFontObj = _G.ObjectiveFont and "ObjectiveFont" or "GameFontHighlight"

    for i, obj in ipairs(objectives) do
        local line = block.usedLines[i]
        if not line then
            line = CreateFrame("Frame", nil, block)
            line.Dash = line:CreateFontString(nil, "OVERLAY", lineFontObj)
            line.Dash:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 0)
            line.Dash:SetText("-")
            line.Dash:SetShadowOffset(1, -1)
            line.Dash:SetShadowColor(0, 0, 0, 1)
            line.Text = line:CreateFontString(nil, "OVERLAY", lineFontObj)
            line.Text:SetPoint("TOPLEFT", line.Dash, "TOPRIGHT", 3, 0)
            line.Text:SetPoint("RIGHT", line, "RIGHT", 0, 0)
            line.Text:SetJustifyH("LEFT")
            line.Text:SetWordWrap(true)
            line.Text:SetShadowOffset(1, -1)
            line.Text:SetShadowColor(0, 0, 0, 1)
            block.usedLines[i] = line
        end

        if nativeSample and nativeSample.lineFont then
            ApplyOverflowBaseFont(line.Dash, nativeSample.lineFont, nativeSample.lineSize, nativeSample.lineFlags)
            ApplyOverflowBaseFont(line.Text, nativeSample.lineFont, nativeSample.lineSize, nativeSample.lineFlags)
        end
        ApplyFontToFontString(line.Dash, fontPath)
        ApplyFontToFontString(line.Text, fontPath)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 0, -2)
        line:SetPoint("RIGHT", block, "RIGHT", -4, 0)
        line:SetWidth(lineWidth)
        line.Text:SetHeight(0)
        line.Text:SetWidth(textWidth)

        line.Text:SetText(obj.text)
        line._isFinished = (obj.finished and qMeta and qMeta.completeState ~= 1) and true or false
        if line._isFinished then
            line.Dash:SetTextColor(0.55, 0.55, 0.55)
            line.Text:SetTextColor(0.55, 0.55, 0.55)
        else
            line.Dash:SetTextColor(0.90, 0.90, 0.90)
            line.Text:SetTextColor(0.90, 0.90, 0.90)
        end

        local lineH = math.max(12, SafeNum(line.Text:GetStringHeight()) or 12)
        line:SetHeight(lineH)
        line:Show()

        totalHeight = totalHeight + 2 + lineH
        prevAnchor = line
    end

    for i = #objectives + 1, #block.usedLines do
        block.usedLines[i]:Hide()
    end

    block.height = totalHeight + 2
    block:SetHeight(block.height)
    BS(block).height = block.height
    BS(block).hiddenByZone = nil
    block:Show()
    return block
end

local function RelayoutOverflowBlockWidth(block, blockWidth)
    if not block or not blockWidth or blockWidth <= 80 then return nil end
    block:SetWidth(blockWidth)
    if not block.HeaderText then return nil end
    block.HeaderText:SetHeight(0)
    block.HeaderText:SetWidth(math.max(40, blockWidth - 4))
    local totalHeight = math.max(14, SafeNum(block.HeaderText:GetStringHeight()) or 14)
    local lineWidth = math.max(40, blockWidth - 4)
    local textWidth = math.max(30, lineWidth - 10)
    for _, line in ipairs(block.usedLines or {}) do
        if line:IsShown() then
            line:SetWidth(lineWidth)
            if line.Text then
                line.Text:SetHeight(0)
                line.Text:SetWidth(textWidth)
                local lineH = math.max(12, SafeNum(line.Text:GetStringHeight()) or 12)
                line:SetHeight(lineH)
                totalHeight = totalHeight + 2 + lineH
            end
        end
    end
    block.height = totalHeight + 2
    block:SetHeight(block.height)
    BS(block).height = block.height
    return block.height
end

local function SetScaleRawSafe(frameObj, scale)
    if not frameObj then return end
    -- Bypass EditModeSystemMixin:SetScale wrapper on ObjectiveTrackerFrame so EditMode
    -- layout state is never executed or written from tainted addon code.
    if type(frameObj.SetScaleBase) == "function" then
        pcall(frameObj.SetScaleBase, frameObj, scale)
        return
    end
    local mt = getmetatable(frameObj)
    local idx = type(mt) == "table" and mt.__index or nil
    if type(idx) == "table" and type(idx.SetScale) == "function" then
        pcall(idx.SetScale, frameObj, scale)
        return
    end
    if type(frameObj.SetScale) == "function" then
        pcall(frameObj.SetScale, frameObj, scale)
    end
end

local function ApplySingleHeaderHiddenState(hdr, shouldHide, ownerFrame, contentsFrame)
    if not hdr or (hdr.IsForbidden and hdr:IsForbidden()) then return end
    local isCollapsed = (ownerFrame and ownerFrame.IsCollapsed and ownerFrame:IsCollapsed()) == true
    local hideNow = (shouldHide == true) and (not isCollapsed)
    local hs = HState[hdr]

    if not hideNow then
        if not hs or not hs.hiddenByFQL then return end
        if not CanChangeFrame(hdr) then
            FQL._needsTrackerCombatRefresh = true
            return
        end
        hs.hiddenByFQL = nil
        if hs.origHeight and hs.origHeight > 4 then
            pcall(hdr.SetHeight, hdr, hs.origHeight)
        end
        pcall(hdr.SetAlpha, hdr, hs.origAlpha or 1)
        pcall(hdr.Show, hdr)
        if contentsFrame and hs.shiftedContents and CanChangeFrame(contentsFrame) then
            if type(hs.origContentsPoints) == "table" and #hs.origContentsPoints > 0 then
                contentsFrame:ClearAllPoints()
                for _, pt in ipairs(hs.origContentsPoints) do
                    contentsFrame:SetPoint(pt.p, pt.rel, pt.rp, pt.x, pt.y)
                end
            end
            hs.shiftedContents = nil
        end
        return
    end

    if not hs then
        hs = {}
        HState[hdr] = hs
    end
    hs.ownerFrame = ownerFrame

    local curH = SafeNum(hdr:GetHeight())
    if not hs.origHeight and curH and curH > 4 then
        hs.origHeight = curH
    end
    if hs.origAlpha == nil then
        hs.origAlpha = SafeNum(hdr:GetAlpha()) or 1
    end

    if not hs.onShowHooked and not (InCombatLockdown and InCombatLockdown()) and type(hdr.HookScript) == "function" then
        hs.onShowHooked = true
        hdr:HookScript("OnShow", function(self)
            local s = HState[self]
            if not s or not s.hiddenByFQL then return end
            local owner = s.ownerFrame
            if owner and owner.IsCollapsed and owner:IsCollapsed() then
                return
            end
            if CanChangeFrame(self) then
                pcall(self.SetAlpha, self, 0)
                pcall(self.SetHeight, self, 0.01)
                pcall(self.Hide, self)
            else
                FQL._needsTrackerCombatRefresh = true
            end
        end)
    end

    if not CanChangeFrame(hdr) then
        FQL._needsTrackerCombatRefresh = true
        return
    end

    hs.hiddenByFQL = true
    pcall(hdr.SetAlpha, hdr, 0)
    pcall(hdr.SetHeight, hdr, 0.01)
    pcall(hdr.Hide, hdr)

    if contentsFrame and not hs.shiftedContents and CanChangeFrame(contentsFrame) and type(contentsFrame.GetPoint) == "function" then
        local numPts = (contentsFrame.GetNumPoints and contentsFrame:GetNumPoints()) or 0
        if numPts > 0 then
            local p1, rel1, rp1, ox1, oy1 = contentsFrame:GetPoint(1)
            local oyNum = SafeNum(oy1)
            if rel1 == ownerFrame and oyNum and oyNum < -4 then
                local saved = {}
                for i = 1, numPts do
                    local p, rel, rp, x, y = contentsFrame:GetPoint(i)
                    saved[#saved + 1] = { p = p, rel = rel, rp = rp, x = x, y = y }
                end
                hs.origContentsPoints = saved
                contentsFrame:ClearAllPoints()
                for i, pt in ipairs(saved) do
                    if i == 1 then
                        contentsFrame:SetPoint(pt.p, pt.rel, pt.rp, pt.x, 0)
                    else
                        contentsFrame:SetPoint(pt.p, pt.rel, pt.rp, pt.x, pt.y)
                    end
                end
                hs.shiftedContents = true
            end
        end
    end
end

function FQL:ApplyTrackerHeaderVisibility(tracker)
    local db = shupazForeverQuestLogDB or {}
    local defaults = FQL.DB_DEFAULTS or {}
    local hideAllObj
    if db.trackerHideAllObjectivesHeader ~= nil then
        hideAllObj = (db.trackerHideAllObjectivesHeader == true)
    else
        hideAllObj = (defaults.trackerHideAllObjectivesHeader == true)
    end
    local hideQuests
    if db.trackerHideQuestsHeader ~= nil then
        hideQuests = (db.trackerHideQuestsHeader == true)
    else
        hideQuests = (defaults.trackerHideQuestsHeader == true)
    end

    local container = _G.ObjectiveTrackerFrame
    if container and container.Header then
        ApplySingleHeaderHiddenState(container.Header, hideAllObj, container, nil)
    end

    local qTracker = tracker or _G.QuestObjectiveTracker
    if qTracker and (qTracker == _G.QuestObjectiveTracker or not _G.QuestObjectiveTracker) and qTracker.Header then
        ApplySingleHeaderHiddenState(qTracker.Header, hideQuests, qTracker, qTracker.ContentsFrame)
    end
end

function FQL:ApplyTrackerStyle(tracker)
    self:ApplyTrackerHeaderVisibility(tracker)
    local tScale = (shupazForeverQuestLogDB and tonumber(shupazForeverQuestLogDB.trackerScale)) or 1.0
    if tScale < MIN_SCALE then tScale = MIN_SCALE end
    if tScale > MAX_SCALE then tScale = MAX_SCALE end
    local hasCustomScale = math.abs(tScale - 1.0) > 0.005
    local fontPath = self:GetTrackerFontPath()

    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    if _G.ObjectiveTrackerFrame then
        if not inCombat and CanChangeFrame(_G.ObjectiveTrackerFrame) then
            if hasCustomScale or self._appliedCustomTrackerScale then
                local curScale = SafeNum(_G.ObjectiveTrackerFrame:GetScale())
                if curScale and math.abs(curScale - tScale) > 0.005 then
                    SetScaleRawSafe(_G.ObjectiveTrackerFrame, tScale)
                end
                self._appliedCustomTrackerScale = hasCustomScale
            end
            if fontPath and _G.ObjectiveTrackerFrame.Header and _G.ObjectiveTrackerFrame.Header.Text then
                ApplyFontToFontString(_G.ObjectiveTrackerFrame.Header.Text, fontPath)
            end
        elseif hasCustomScale or self._appliedCustomTrackerScale then
            local curScale = SafeNum(_G.ObjectiveTrackerFrame:GetScale())
            if curScale and math.abs(curScale - tScale) > 0.005 then
                self._needsTrackerCombatRefresh = true
            end
        end
    elseif tracker and not inCombat and CanChangeFrame(tracker) then
        if hasCustomScale or self._appliedCustomTrackerScale then
            local curScale = SafeNum(tracker:GetScale())
            if not curScale or math.abs(curScale - tScale) > 0.005 then
                SetScaleRawSafe(tracker, tScale)
            end
            self._appliedCustomTrackerScale = hasCustomScale
        end
    end

    if not tracker then return end
    local ts = TS(tracker)

    if tracker.Header and tracker.Header.Text then
        ApplyFontToFontString(tracker.Header.Text, fontPath)
    end

    if ts.zoneHeaders then
        for _, hBtn in ipairs(ts.zoneHeaders) do
            ApplyFontToFontString(hBtn.titleText, fontPath)
            ApplyFontToFontString(hBtn.countText, fontPath)
        end
    end

    local contents = tracker.ContentsFrame or tracker
    if contents and contents.GetChildren then
        for _, child in ipairs({ contents:GetChildren() }) do
            if IsRealTrackerBlock(child) then
                ApplyFontToTrackerBlock(child, fontPath)
            end
        end
    end
end

function FQL:SetTrackerScale(scale)
    scale = tonumber(scale) or 1.0
    if scale < MIN_SCALE then scale = MIN_SCALE end
    if scale > MAX_SCALE then scale = MAX_SCALE end
    scale = math.floor(scale * 100 + 0.5) / 100
    if shupazForeverQuestLogDB then
        shupazForeverQuestLogDB.trackerScale = scale
    end
    self:RefreshObjectiveTracker()
    if self.optionsPanel and self.optionsPanel.RefreshControls then
        self.optionsPanel:RefreshControls()
    end
end

function FQL:SetTrackerFontScale(scale)
    scale = tonumber(scale) or 1.0
    if scale < 0.80 then scale = 0.80 end
    if scale > 1.60 then scale = 1.60 end
    scale = math.floor(scale * 100 + 0.5) / 100
    if shupazForeverQuestLogDB then
        shupazForeverQuestLogDB.trackerFontScale = scale
    end
    if _G.ObjectiveTrackerFrame then self:ApplyTrackerStyle(_G.ObjectiveTrackerFrame) end
    if _G.QuestObjectiveTracker then self:ApplyTrackerStyle(_G.QuestObjectiveTracker) end
    if _G.CampaignQuestObjectiveTracker then self:ApplyTrackerStyle(_G.CampaignQuestObjectiveTracker) end
    self:RefreshObjectiveTracker()
    if self.optionsPanel and self.optionsPanel.RefreshControls then
        self.optionsPanel:RefreshControls()
    end
end

function FQL:SetTrackerFont(fontID)
    if shupazForeverQuestLogDB then
        shupazForeverQuestLogDB.trackerFont = fontID or "DEFAULT"
    end
    if _G.ObjectiveTrackerFrame then self:ApplyTrackerStyle(_G.ObjectiveTrackerFrame) end
    if _G.QuestObjectiveTracker then self:ApplyTrackerStyle(_G.QuestObjectiveTracker) end
    if _G.CampaignQuestObjectiveTracker then self:ApplyTrackerStyle(_G.CampaignQuestObjectiveTracker) end
    self:RefreshObjectiveTracker()
    if self.optionsPanel and self.optionsPanel.RefreshControls then
        self.optionsPanel:RefreshControls()
    end
end

local VALID_TRACKER_SORT_MODES = {
    AUTO = true,
    ZONE = true,
    COMPLETION = true,
    LEVEL = true,
    LEVEL_DESC = true,
    ALPHA = true,
}

local function NormalizeSortMode(raw)
    if type(raw) ~= "string" then return nil end
    local s = SafeStr(raw)
    if s and VALID_TRACKER_SORT_MODES[s] then return s end
    for k in pairs(VALID_TRACKER_SORT_MODES) do
        local ok, eq = pcall(function() return raw == k end)
        if ok and eq then return k end
    end
    return nil
end

function FQL:GetTrackerSortMode()
    local mode = shupazForeverQuestLogDB and NormalizeSortMode(shupazForeverQuestLogDB.trackerSortMode)
    return mode or "AUTO"
end

function FQL:SetTrackerSortMode(mode)
    mode = NormalizeSortMode(mode) or "AUTO"
    if shupazForeverQuestLogDB then
        shupazForeverQuestLogDB.trackerSortMode = mode
        shupazForeverQuestLogDB.trackerByZone = true
    end
    self:RefreshObjectiveTracker()
    if self.optionsPanel and self.optionsPanel.UpdateControlStates then
        self.optionsPanel:UpdateControlStates()
    end
end

local function GetMaxTrackerContentsHeight(tracker, contents)
    local container = _G.ObjectiveTrackerFrame
    local containerMax = nil
    local ts = TS(tracker)

    if container then
        containerMax = SafeNum(container.editModeHeight)
        if (not containerMax or containerMax <= 0 or containerMax >= 50000) and type(container.GetAvailableHeight) == "function" then
            local ok, h = pcall(container.GetAvailableHeight, container)
            if ok then
                local sh = SafeNum(h)
                if sh and sh > 0 and sh < 50000 then
                    containerMax = sh
                end
            end
        end
    end

    if (not containerMax or containerMax <= 0 or containerMax >= 50000) and ts.nativeAvailableHeight then
        containerMax = ts.nativeAvailableHeight
    end

    if not containerMax or containerMax <= 0 or containerMax >= 50000 then
        containerMax = 540
    end

    local hdrHidden = tracker.Header and HState[tracker.Header] and HState[tracker.Header].hiddenByFQL
    local hdrH = hdrHidden and 0 or ((tracker.Header and SafeNum(tracker.Header:GetHeight())) or 26)
    local usedAbove = hdrH
    local cTop = container and container.GetTop and SafeNum(container:GetTop())
    local myTop = (contents and contents.GetTop and SafeNum(contents:GetTop())) or (tracker.GetTop and SafeNum(tracker:GetTop()))
    if cTop and myTop and cTop > myTop then
        usedAbove = cTop - myTop
    end

    local maxH = containerMax - usedAbove
    if ts.nativeAvailableHeight and ts.nativeAvailableHeight > 60 and ts.nativeAvailableHeight < maxH then
        maxH = ts.nativeAvailableHeight
    end

    if myTop and myTop > 180 then
        local screenLimit = myTop - 100
        if screenLimit < maxH then
            maxH = screenLimit
        end
    end

    if maxH < 120 then maxH = 120 end
    return maxH
end

function FQL:SetTrackerScrollIndex(tracker, newIndex)
    if not tracker then return end
    local ts = TS(tracker)
    local maxIdx = ts.maxScrollIndex or 1
    local clamped = math.max(1, math.min(maxIdx, math.floor((newIndex or 1) + 0.5)))
    if clamped ~= (ts.scrollIndex or 1) then
        ts.scrollIndex = clamped
        self:ApplyTrackerZoneLayout(tracker)
    end
end

function FQL:ScrollTrackerByDelta(tracker, delta)
    if not tracker then return end
    local ts = TS(tracker)
    local maxIdx = ts.maxScrollIndex or 1
    if maxIdx <= 1 then return end
    local cur = ts.scrollIndex or 1
    local step = (IsShiftKeyDown and IsShiftKeyDown()) and 3 or 1
    local nextIdx
    if (delta or 0) > 0 then
        nextIdx = math.max(1, cur - step)
    else
        nextIdx = math.min(maxIdx, cur + step)
    end
    if nextIdx ~= cur then
        ts.scrollIndex = nextIdx
        self:ApplyTrackerZoneLayout(tracker)
    end
end

local function AttachTrackerMouseWheel(frameObj, tracker)
    if not frameObj or WheelHooked[frameObj] or not tracker then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if frameObj.IsForbidden and frameObj:IsForbidden() then return end
    if not CanChangeFrame(frameObj) then return end
    WheelHooked[frameObj] = tracker
    pcall(function()
        if frameObj.EnableMouseWheel then
            frameObj:EnableMouseWheel(true)
        end
        -- Always use HookScript (never SetScript) on Blizzard frames to avoid replacing native scripts.
        if frameObj.HookScript then
            frameObj:HookScript("OnMouseWheel", function(self, delta)
                if FQL and FQL.ScrollTrackerByDelta then
                    FQL:ScrollTrackerByDelta(WheelHooked[self] or tracker, delta)
                end
            end)
        end
    end)
end

local function EnsureTrackerScrollBar(tracker, contents)
    if not tracker or not contents then return nil end
    local ts = TS(tracker)
    if ts.scrollBar then
        return ts.scrollBar
    end

    local sb = CreateFrame("Frame", nil, contents)
    ts.scrollBar = sb
    sb:SetWidth(6)
    sb:SetPoint("TOPRIGHT", contents, "TOPRIGHT", -1, -6)
    sb:SetFrameLevel((contents:GetFrameLevel() or 5) + 12)
    sb:EnableMouse(true)
    sb:EnableMouseWheel(true)
    sb:SetScript("OnMouseWheel", function(_, delta)
        if FQL and FQL.ScrollTrackerByDelta then
            FQL:ScrollTrackerByDelta(tracker, delta)
        end
    end)

    local upBtn = CreateFrame("Button", nil, sb)
    sb.upBtn = upBtn
    upBtn:SetSize(6, 10)
    upBtn:SetPoint("TOP", sb, "TOP", 0, 0)
    local upBg = upBtn:CreateTexture(nil, "BACKGROUND")
    upBtn.bg = upBg
    upBg:SetAllPoints()
    upBg:SetColorTexture(0.12, 0.09, 0.04, 0.78)
    local upIcon = upBtn:CreateTexture(nil, "ARTWORK")
    upBtn.icon = upIcon
    upIcon:SetSize(10, 10)
    upIcon:SetPoint("CENTER", 0, 0)
    upIcon:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up")
    upIcon:SetTexCoord(0.20, 0.80, 0.20, 0.80)
    upBtn:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Highlight", "ADD")
    upBtn:SetScript("OnClick", function()
        PlayClickSound()
        FQL:ScrollTrackerByDelta(tracker, 1)
    end)
    upBtn:EnableMouseWheel(true)
    upBtn:SetScript("OnMouseWheel", function(_, delta)
        FQL:ScrollTrackerByDelta(tracker, delta)
    end)

    local downBtn = CreateFrame("Button", nil, sb)
    sb.downBtn = downBtn
    downBtn:SetSize(6, 10)
    downBtn:SetPoint("BOTTOM", sb, "BOTTOM", 0, 0)
    local downBg = downBtn:CreateTexture(nil, "BACKGROUND")
    downBtn.bg = downBg
    downBg:SetAllPoints()
    downBg:SetColorTexture(0.12, 0.09, 0.04, 0.78)
    local downIcon = downBtn:CreateTexture(nil, "ARTWORK")
    downBtn.icon = downIcon
    downIcon:SetSize(10, 10)
    downIcon:SetPoint("CENTER", 0, 0)
    downIcon:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
    downIcon:SetTexCoord(0.20, 0.80, 0.20, 0.80)
    downBtn:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Highlight", "ADD")
    downBtn:SetScript("OnClick", function()
        PlayClickSound()
        FQL:ScrollTrackerByDelta(tracker, -1)
    end)
    downBtn:EnableMouseWheel(true)
    downBtn:SetScript("OnMouseWheel", function(_, delta)
        FQL:ScrollTrackerByDelta(tracker, delta)
    end)

    local track = CreateFrame("Button", nil, sb)
    sb.track = track
    track:SetPoint("TOPLEFT", upBtn, "BOTTOMLEFT", 0, -2)
    track:SetPoint("BOTTOMRIGHT", downBtn, "TOPRIGHT", 0, 2)
    local trackBg = track:CreateTexture(nil, "BACKGROUND")
    track.bg = trackBg
    trackBg:SetAllPoints()
    trackBg:SetColorTexture(0.05, 0.04, 0.02, 0.62)

    local trackBorderL = track:CreateTexture(nil, "BORDER")
    trackBorderL:SetWidth(1)
    trackBorderL:SetPoint("TOPLEFT", 0, 0)
    trackBorderL:SetPoint("BOTTOMLEFT", 0, 0)
    trackBorderL:SetColorTexture(0.50, 0.40, 0.16, 0.42)

    local trackBorderR = track:CreateTexture(nil, "BORDER")
    trackBorderR:SetWidth(1)
    trackBorderR:SetPoint("TOPRIGHT", 0, 0)
    trackBorderR:SetPoint("BOTTOMRIGHT", 0, 0)
    trackBorderR:SetColorTexture(0.50, 0.40, 0.16, 0.42)

    local thumb = CreateFrame("Button", nil, track)
    sb.thumb = thumb
    thumb:SetWidth(4)
    thumb:SetHeight(28)
    thumb:SetPoint("TOP", track, "TOP", 0, 0)
    local thumbTex = thumb:CreateTexture(nil, "ARTWORK")
    thumb.tex = thumbTex
    thumbTex:SetAllPoints()
    thumbTex:SetColorTexture(0.82, 0.66, 0.24, 0.85)

    thumb:SetScript("OnEnter", function(self)
        self.tex:SetColorTexture(1.0, 0.85, 0.36, 0.98)
        if GameTooltip and (not shupazForeverQuestLogDB or shupazForeverQuestLogDB.showTooltips ~= false) then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText("Objective Tracker Scroll", 1, 0.82, 0)
            local cur = ts.scrollIndex or 1
            local maxIdx = ts.maxScrollIndex or 1
            local totalQ = ts.totalTrackedQuests or 0
            local shownQ = ts.shownTrackedQuests or 0
            GameTooltip:AddLine(string.format("Showing %d of %d tracked quests (Position %d/%d)", shownQ, totalQ, cur, maxIdx), 0.9, 0.9, 0.9)
            GameTooltip:AddLine("Drag thumb or use Mouse Wheel to scroll", 0.65, 0.85, 0.65)
            GameTooltip:AddLine("Hold Shift + Mouse Wheel to scroll faster", 0.65, 0.65, 0.65)
            GameTooltip:Show()
        end
    end)
    thumb:SetScript("OnLeave", function(self)
        if not self._dragging then
            self.tex:SetColorTexture(0.82, 0.66, 0.24, 0.85)
        end
        if GameTooltip then GameTooltip:Hide() end
    end)

    thumb:EnableMouseWheel(true)
    thumb:SetScript("OnMouseWheel", function(_, delta)
        FQL:ScrollTrackerByDelta(tracker, delta)
    end)

    local function StopThumbDrag(self)
        self._dragging = false
        self:SetScript("OnUpdate", nil)
        if self:IsMouseOver() then
            self.tex:SetColorTexture(1.0, 0.85, 0.36, 0.98)
        else
            self.tex:SetColorTexture(0.82, 0.66, 0.24, 0.85)
        end
    end

    thumb:RegisterForDrag("LeftButton")
    thumb:SetScript("OnMouseDown", function(self, btn)
        if btn ~= "LeftButton" then return end
        self._dragging = true
        self.tex:SetColorTexture(1.0, 0.88, 0.42, 1.0)
        local scale = track:GetEffectiveScale() or 1
        local _, cursorY = GetCursorPosition()
        self._dragStartCursorY = (cursorY or 0) / scale
        self._dragStartOffset = sb._thumbOffset or 0
        self._dragMaxOffset = math.max(1, sb._maxThumbOffset or 1)
        self:SetScript("OnUpdate", function()
            if not self._dragging or (IsMouseButtonDown and not IsMouseButtonDown("LeftButton")) then
                StopThumbDrag(self)
                return
            end
            local maxIdx = ts.maxScrollIndex or 1
            local maxOff = self._dragMaxOffset or sb._maxThumbOffset or 0
            if maxIdx <= 1 or maxOff <= 0 then return end
            local effScale = track:GetEffectiveScale() or 1
            local _, curY = GetCursorPosition()
            local dy = self._dragStartCursorY - ((curY or 0) / effScale)
            local newOff = math.max(0, math.min(maxOff, self._dragStartOffset + dy))
            local ratio = newOff / maxOff
            local targetIdx = 1 + math.floor(ratio * (maxIdx - 1) + 0.5)
            FQL:SetTrackerScrollIndex(tracker, targetIdx)
        end)
    end)
    thumb:SetScript("OnMouseUp", StopThumbDrag)
    thumb:SetScript("OnDragStop", StopThumbDrag)
    thumb:SetScript("OnHide", StopThumbDrag)

    track:EnableMouseWheel(true)
    track:SetScript("OnMouseWheel", function(_, delta)
        FQL:ScrollTrackerByDelta(tracker, delta)
    end)
    track:SetScript("OnClick", function()
        local scale = track:GetEffectiveScale() or 1
        local _, cursorY = GetCursorPosition()
        cursorY = (cursorY or 0) / scale
        local thumbTop = thumb:GetTop()
        local thumbBot = thumb:GetBottom()
        PlayClickSound()
        if thumbTop and cursorY > thumbTop then
            FQL:SetTrackerScrollIndex(tracker, (ts.scrollIndex or 1) - 3)
        elseif thumbBot and cursorY < thumbBot then
            FQL:SetTrackerScrollIndex(tracker, (ts.scrollIndex or 1) + 3)
        end
    end)

    sb:Hide()
    return sb
end

local function UpdateTrackerScrollBar(tracker, contents, finalHeight, scrollIndex, maxScrollIndex, visibleItemCount, totalItemCount)
    local sb = EnsureTrackerScrollBar(tracker, contents)
    if not sb then return end

    if not maxScrollIndex or maxScrollIndex <= 1 then
        sb:Hide()
        return
    end

    local sbHeight = math.max(48, (finalHeight or 120) - 10)
    sb:SetFrameLevel(((contents and contents.GetFrameLevel and contents:GetFrameLevel()) or 5) + 12)
    sb:SetHeight(sbHeight)
    sb:Show()

    local trackHeight = math.max(16, sbHeight - 28)
    local fracVisible = math.max(0.15, math.min(0.90, (visibleItemCount or 1) / math.max(1, totalItemCount or 1)))
    local thumbHeight = math.max(16, math.min(trackHeight - 4, math.floor(trackHeight * fracVisible)))
    local maxThumbOffset = math.max(0, trackHeight - thumbHeight)
    local scrollRatio = (scrollIndex - 1) / math.max(1, maxScrollIndex - 1)
    local thumbOffset = math.floor(maxThumbOffset * scrollRatio + 0.5)

    sb._maxThumbOffset = maxThumbOffset
    sb._thumbOffset = thumbOffset

    sb.thumb:SetHeight(thumbHeight)
    sb.thumb:ClearAllPoints()
    sb.thumb:SetPoint("TOP", sb.track, "TOP", 0, -thumbOffset)

    if scrollIndex <= 1 then
        sb.upBtn:SetAlpha(0.35)
    else
        sb.upBtn:SetAlpha(1.0)
    end
    if scrollIndex >= maxScrollIndex then
        sb.downBtn:SetAlpha(0.35)
    else
        sb.downBtn:SetAlpha(1.0)
    end
end

local function AcquireTrackerClickOverlay(tracker, contents, index)
    local ts = TS(tracker)
    ts.clickOverlays = ts.clickOverlays or {}
    local ov = ts.clickOverlays[index]
    if ov then return ov end

    ov = CreateFrame("Button", nil, contents)
    CustomClickOverlays[ov] = true
    ov:EnableMouse(true)
    ov:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ov:EnableMouseWheel(true)

    local hl = ov:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1.0, 0.90, 0.55, 0.14)
    ov.hlTex = hl

    ov:SetScript("OnMouseWheel", function(_, delta)
        if FQL and FQL.ScrollTrackerByDelta then
            FQL:ScrollTrackerByDelta(tracker, delta)
        end
    end)
    ov:SetScript("OnEnter", function(self)
        if IsInGroup and IsInGroup() and GameTooltip and GameTooltip.SetQuestPartyProgress and SafeNum(self.questID) then
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint("TOPRIGHT", self, "TOPLEFT", -4, 0)
            GameTooltip:SetOwner(self, "ANCHOR_PRESERVE")
            pcall(GameTooltip.SetQuestPartyProgress, GameTooltip, self.questID)
        end
    end)
    ov:SetScript("OnLeave", function(self)
        if GameTooltip and GameTooltip:GetOwner() == self then
            GameTooltip:Hide()
        end
    end)
    ov:SetScript("OnClick", function(self, button)
        local qid = SafeNum(self.questID)
        if not qid or qid <= 0 then return end
        local logIdx = self.logIndex or (FQL.GetLogIndexForQuest and FQL.GetLogIndexForQuest(qid))
        local title = self.questTitle
        local level = self.questLevel
        if (not title or title == "") and logIdx then
            local info = GetLogEntryInfo(logIdx)
            title = (info and SafeStr(info.title)) or ("Quest " .. tostring(qid))
            level = level or (info and SafeNum(info.level))
        end

        if IsModifiedClick and IsModifiedClick("CHATLINK") then
            if FQL.TryInsertQuestChatLink and FQL.TryInsertQuestChatLink(qid, title, level) then
                return
            end
        end
        if IsModifiedClick and IsModifiedClick("QUESTWATCHTOGGLE") then
            if FQL.ToggleQuestWatchByID then
                FQL.ToggleQuestWatchByID(qid, logIdx)
                if FQL.Refresh then
                    FQL:Refresh()
                end
                return
            end
        end
        if button == "RightButton" then
            ShowOverflowQuestContextMenu(self.targetBlock or self, qid, logIdx, title or ("Quest " .. tostring(qid)))
            return
        elseif button == "LeftButton" then
            if TryShowAutoCompleteQuest(qid) then
                return
            end
            if FQL and FQL.OpenToQuest then
                FQL:OpenToQuest(qid)
            end
        end
    end)

    ov:Hide()
    ts.clickOverlays[index] = ov
    return ov
end

local function HideCustomTrackerOverlays(tracker)
    if not tracker then return end
    local ts = TState[tracker]
    if not ts then return end
    if ts.zoneHeaders then
        for _, hBtn in ipairs(ts.zoneHeaders) do
            if hBtn and hBtn.Hide and CanChangeFrame(hBtn) then hBtn:Hide() end
        end
    end
    if ts.overflowBlocks then
        for _, ob in ipairs(ts.overflowBlocks) do
            if ob and ob.Hide and CanChangeFrame(ob) then ob:Hide() end
        end
    end
    if ts.clickOverlays then
        for _, ov in ipairs(ts.clickOverlays) do
            if ov and ov.Hide and CanChangeFrame(ov) then ov:Hide() end
        end
    end
    if ts.scrollBar and ts.scrollBar.Hide and CanChangeFrame(ts.scrollBar) then
        ts.scrollBar:Hide()
    end
end

local function CanRelayoutTrackerInCombat(tracker, contents, questBlocks)
    if not (InCombatLockdown and InCombatLockdown()) then
        return true
    end
    if not CanChangeFrame(contents) or (tracker ~= contents and not CanChangeFrame(tracker)) then
        return false
    end
    for _, entry in ipairs(questBlocks) do
        local b = entry.block
        if b and not CustomOverflowBlocks[b] then
            if not CanChangeFrame(b) then
                return false
            end
            for _, att in ipairs(entry.attachments or {}) do
                if not CanChangeFrame(att) then
                    return false
                end
            end
        end
    end
    return true
end

function FQL:ApplyTrackerZoneLayout(tracker, fromBlizzardLayout)
    if not tracker or self._inTrackerLayout then return end
    local contents = tracker.ContentsFrame or tracker
    if not contents then return end
    local ts = TS(tracker)

    AttachTrackerMouseWheel(contents, tracker)

    local function HideTrackerQuestEntry(entry)
        if not entry then return end
        local b = entry.block
        if b then
            BS(b).hiddenByZone = true
            if CanChangeFrame(b) then
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", contents, "TOPLEFT", 0, 0)
                b:Hide()
            else
                FQL._needsTrackerCombatRefresh = true
            end
        end
        for _, att in ipairs(entry.attachments or {}) do
            BS(att).hiddenByZone = true
            if CanChangeFrame(att) then
                att:Hide()
            end
        end
    end

    if shupazForeverQuestLogDB and shupazForeverQuestLogDB.trackerByZone == false then
        HideCustomTrackerOverlays(tracker)
        if ts.headerZoneBtn then ts.headerZoneBtn:Hide() end
        if contents.GetChildren then
            for _, child in ipairs({ contents:GetChildren() }) do
                if BState[child] and BState[child].hiddenByZone then
                    BState[child].hiddenByZone = nil
                    if CanChangeFrame(child) then child:Show() end
                end
            end
        end
        local questToZone = self:GetQuestZoneLookup()
        local titleToQuestID = {}
        for qid, data in pairs(questToZone) do
            if data.title then
                titleToQuestID[data.title] = qid
            end
        end
        local questBlocks = CollectTrackerBlocksAndAttachments(tracker, questToZone, titleToQuestID)
        for _, entry in ipairs(questBlocks) do
            ApplyBlockHeaderColor(entry.block, entry.questID, questToZone[entry.questID])
        end
        self:ApplyTrackerStyle(tracker)
        return
    end

    if (tracker.IsCollapsed and tracker:IsCollapsed()) or not contents:IsShown() then
        HideCustomTrackerOverlays(tracker)
        if ts.headerZoneBtn and CanChangeFrame(ts.headerZoneBtn) then ts.headerZoneBtn:Hide() end
        return
    end

    self._inTrackerLayout = true

    local function RunTrackerZoneLayout()
    self:ApplyTrackerHeaderVisibility(tracker)
    local fontPath = self:GetTrackerFontPath()
    local questToZone, zoneOrder = self:GetQuestZoneLookup()
    local titleToQuestID = {}
    for qid, data in pairs(questToZone) do
        if data.title then
            titleToQuestID[data.title] = qid
        end
    end

    local questBlocks, topBanners = CollectTrackerBlocksAndAttachments(tracker, questToZone, titleToQuestID)

    if InCombatLockdown and InCombatLockdown() then
        self._hadCombatTrackerUpdate = true
        if not CanRelayoutTrackerInCombat(tracker, contents, questBlocks) then
            self._needsTrackerCombatRefresh = true
            -- Still apply non-protected text/font styling while deferring anchor changes
            for _, entry in ipairs(questBlocks) do
                if entry.block and not CustomOverflowBlocks[entry.block] then
                    ApplyFontToTrackerBlock(entry.block, fontPath)
                    ApplyBlockHeaderColor(entry.block, entry.questID, questToZone[entry.questID])
                end
            end
            if fromBlizzardLayout then
                HideCustomTrackerOverlays(tracker)
            end
            return
        end
    end

    local defaultLeftOffset = 0
    local defaultRightOffset = 0
    local defaultWidth = SafeNum(contents:GetWidth()) or 235
    local startY = 10

    for _, entry in ipairs(questBlocks) do
        local bs = BS(entry.block)
        if bs.leftOffset ~= nil then
            defaultLeftOffset = bs.leftOffset
            defaultRightOffset = bs.rightOffset or 0
            if bs.width and bs.width > 80 then
                defaultWidth = bs.width
            end
            if bs.topOffset then
                startY = math.max(10, bs.topOffset)
            end
            break
        end
    end

    HideAllOverflowQuestBlocks(tracker)

    if tracker == _G.QuestObjectiveTracker or not _G.QuestObjectiveTracker then
        local presentQuestIDs = {}
        for _, entry in ipairs(questBlocks) do
            if entry.questID then
                presentQuestIDs[entry.questID] = true
            end
        end
        if _G.CampaignQuestObjectiveTracker and _G.CampaignQuestObjectiveTracker ~= tracker then
            local campBlocks = CollectTrackerBlocksAndAttachments(_G.CampaignQuestObjectiveTracker, questToZone, titleToQuestID)
            for _, entry in ipairs(campBlocks) do
                if entry.questID then
                    presentQuestIDs[entry.questID] = true
                end
            end
        end

        local overflowQuests = {}
        for qid, qMeta in pairs(questToZone) do
            if not presentQuestIDs[qid] and IsQuestWatchedByID(qid, qMeta.logIndex) then
                overflowQuests[#overflowQuests + 1] = { qid = qid, meta = qMeta }
            end
        end
        if #overflowQuests > 0 then
            table.sort(overflowQuests, function(a, b)
                return (a.meta.questOrder or 0) < (b.meta.questOrder or 0)
            end)
            local blockWidth = (defaultWidth and defaultWidth > 80) and defaultWidth or (SafeNum(contents:GetWidth()) or 235)
            for idx, item in ipairs(overflowQuests) do
                local overflowBlock = AcquireOverflowQuestBlock(tracker, contents, idx, item.qid, item.meta, blockWidth)
                questBlocks[#questBlocks + 1] = {
                    questID = item.qid,
                    block = overflowBlock,
                    attachments = {},
                }
            end
        end
    end

    if #questBlocks == 0 then
        HideCustomTrackerOverlays(tracker)
        if ts.headerZoneBtn and CanChangeFrame(ts.headerZoneBtn) then ts.headerZoneBtn:Hide() end
        return
    end

    local sortMode = self:GetTrackerSortMode()
    local isFlatList = (sortMode == "LEVEL" or sortMode == "LEVEL_DESC" or sortMode == "ALPHA")

    local questsHeaderHidden = tracker.Header and HState[tracker.Header] and HState[tracker.Header].hiddenByFQL
    if isFlatList or questsHeaderHidden then
        if ts.headerZoneBtn and CanChangeFrame(ts.headerZoneBtn) then
            ts.headerZoneBtn:Hide()
        end
    else
        self:EnsureTrackerHeaderZoneButton(tracker)
        if ts.headerZoneBtn and CanChangeFrame(ts.headerZoneBtn) then
            ts.headerZoneBtn:Show()
        end
    end

    local groupsByName = {}
    local orderedGroups = {}
    local currentPlayerZone = (GetRealZoneText and SafeStr(GetRealZoneText())) or (GetZoneText and SafeStr(GetZoneText())) or nil
    local prioritizeCurrent = (sortMode == "AUTO" or sortMode == "ZONE") and ((not shupazForeverQuestLogDB) or (shupazForeverQuestLogDB.trackerCurrentZoneFirst ~= false))
    local showZoneCount = (not shupazForeverQuestLogDB) or (shupazForeverQuestLogDB.trackerShowZoneCount ~= false)

    for idx, entry in ipairs(questBlocks) do
        local qid = entry.questID
        local qMeta = questToZone[qid]
        local zName = self:ResolveQuestZoneName(qid, questToZone)

        local qLevel = (qMeta and (SafeNum(qMeta.difficultyLevel) or SafeNum(qMeta.level))) or 0
        if qLevel <= 0 and qid and qid > 0 and C_QuestLog and C_QuestLog.GetQuestDifficultyLevel then
            local ok, dLvl = pcall(C_QuestLog.GetQuestDifficultyLevel, qid)
            if ok and SafeNum(dLvl) and dLvl > 0 then
                qLevel = dLvl
            end
        end
        entry.level = qLevel

        local qTitle = (qMeta and SafeStr(qMeta.title)) or nil
        if not qTitle and entry.block and entry.block.HeaderText and entry.block.HeaderText.GetText then
            local ok, txt = pcall(entry.block.HeaderText.GetText, entry.block.HeaderText)
            if ok and SafeStr(txt) then
                qTitle = txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            end
        end
        entry.title = qTitle or ""
        entry.questOrder = (qMeta and qMeta.questOrder) or idx
        entry.completeState = (qMeta and qMeta.completeState) or IsQuestCompleteOrFailed(qid, nil)

        if not isFlatList then
            local grpKey = zName
            local grpOrder = (prioritizeCurrent and zName == currentPlayerZone) and 0 or (zoneOrder[zName] or (1000 + idx))
            if sortMode == "COMPLETION" then
                if entry.completeState == 1 then
                    grpKey = COMPLETE or "Complete"
                    grpOrder = 1
                elseif entry.completeState == -1 then
                    grpKey = FAILED or "Failed"
                    grpOrder = 3
                else
                    grpKey = "In Progress"
                    grpOrder = 2
                end
            end

            local grp = groupsByName[grpKey]
            if not grp then
                grp = {
                    zoneName = grpKey,
                    order = grpOrder,
                    entries = {},
                    completeCount = 0,
                }
                groupsByName[grpKey] = grp
                orderedGroups[#orderedGroups + 1] = grp
            end
            if entry.completeState == 1 then
                grp.completeCount = grp.completeCount + 1
            end
            grp.entries[#grp.entries + 1] = entry
        end

        ApplyFontToTrackerBlock(entry.block, fontPath)
        ApplyBlockHeaderColor(entry.block, qid, qMeta)
        AttachTrackerMouseWheel(entry.block, tracker)
        if entry.block and entry.block.HeaderButton then
            AttachTrackerMouseWheel(entry.block.HeaderButton, tracker)
        end
    end

    local function SortEntriesByLevel(a, b)
        local la = SafeNum(a.level) or 0
        local lb = SafeNum(b.level) or 0
        if la ~= lb then
            return la < lb
        end
        local ta = (a.title or ""):lower()
        local tb = (b.title or ""):lower()
        if ta ~= tb then
            return ta < tb
        end
        return (a.questOrder or 0) < (b.questOrder or 0)
    end

    local function SortEntriesByLevelDesc(a, b)
        local la = SafeNum(a.level) or 0
        local lb = SafeNum(b.level) or 0
        if la ~= lb then
            return la > lb
        end
        local ta = (a.title or ""):lower()
        local tb = (b.title or ""):lower()
        if ta ~= tb then
            return ta < tb
        end
        return (a.questOrder or 0) < (b.questOrder or 0)
    end

    local function SortEntriesAlphabetically(a, b)
        local ta = (a.title or ""):lower()
        local tb = (b.title or ""):lower()
        if ta ~= tb then
            return ta < tb
        end
        local la = SafeNum(a.level) or 0
        local lb = SafeNum(b.level) or 0
        if la ~= lb then
            return la < lb
        end
        return (a.questOrder or 0) < (b.questOrder or 0)
    end

    local maxContentsHeight = GetMaxTrackerContentsHeight(tracker, contents)
    local activeZoneNames = {}
    local anyZoneExpanded = false
    local renderItems = {}

    if isFlatList then
        if sortMode == "LEVEL_DESC" then
            table.sort(questBlocks, SortEntriesByLevelDesc)
        elseif sortMode == "ALPHA" then
            table.sort(questBlocks, SortEntriesAlphabetically)
        else
            table.sort(questBlocks, SortEntriesByLevel)
        end
        for bIdx, entry in ipairs(questBlocks) do
            local b = entry.block
            local bs = BS(b)
            local bHeight = MeasureBlockHeight(b, bs)
            renderItems[#renderItems + 1] = {
                type = "QUEST",
                grp = nil,
                entry = entry,
                bIdx = bIdx,
                height = bHeight,
            }
        end
    else
        if sortMode == "ZONE" then
            table.sort(orderedGroups, function(a, b)
                if prioritizeCurrent then
                    local aCur = (a.zoneName == currentPlayerZone)
                    local bCur = (b.zoneName == currentPlayerZone)
                    if aCur ~= bCur then
                        return aCur
                    end
                end
                local za = (a.zoneName or ""):lower()
                local zb = (b.zoneName or ""):lower()
                if za ~= zb then
                    return za < zb
                end
                return (a.zoneName or "") < (b.zoneName or "")
            end)
            for _, grp in ipairs(orderedGroups) do
                table.sort(grp.entries, SortEntriesByLevel)
            end
        elseif sortMode == "COMPLETION" then
            table.sort(orderedGroups, function(a, b)
                if a.order ~= b.order then
                    return a.order < b.order
                end
                return (a.zoneName or "") < (b.zoneName or "")
            end)
            for _, grp in ipairs(orderedGroups) do
                table.sort(grp.entries, SortEntriesByLevel)
            end
        else
            table.sort(orderedGroups, function(a, b)
                if a.order ~= b.order then
                    return a.order < b.order
                end
                return a.zoneName < b.zoneName
            end)
            for _, grp in ipairs(orderedGroups) do
                table.sort(grp.entries, function(a, b)
                    return (a.questOrder or 0) < (b.questOrder or 0)
                end)
            end
        end

        for _, grp in ipairs(orderedGroups) do
            activeZoneNames[#activeZoneNames + 1] = grp.zoneName
            local isCollapsed = self:IsTrackerZoneCollapsed(grp.zoneName)
            grp.isCollapsed = isCollapsed

            local headerItem = {
                type = "HEADER",
                grp = grp,
                height = TRACKER_ZONE_HEADER_HEIGHT,
            }
            renderItems[#renderItems + 1] = headerItem
            grp.headerItemIndex = #renderItems

            if isCollapsed then
                for _, entry in ipairs(grp.entries) do
                    HideTrackerQuestEntry(entry)
                end
            else
                anyZoneExpanded = true
                for bIdx, entry in ipairs(grp.entries) do
                    local b = entry.block
                    local bs = BS(b)
                    local bHeight = MeasureBlockHeight(b, bs)
                    renderItems[#renderItems + 1] = {
                        type = "QUEST",
                        grp = grp,
                        entry = entry,
                        bIdx = bIdx,
                        height = bHeight,
                    }
                end
            end
        end
    end

    local function ComputeTailHeight(startIdx)
        local h = startY
        local hasPrev = (#topBanners > 0)
        local firstItem = renderItems[startIdx]
        if firstItem and firstItem.type == "QUEST" and firstItem.grp then
            local gap = hasPrev and TRACKER_ZONE_HEADER_GAP_BOTTOM or 0
            h = h + gap + TRACKER_ZONE_HEADER_HEIGHT
            hasPrev = true
        end
        for i = startIdx, #renderItems do
            local it = renderItems[i]
            local gap = 0
            if hasPrev then
                if it.type == "HEADER" then
                    gap = TRACKER_ZONE_HEADER_GAP_TOP
                else
                    local afterHeader = it.grp and (i == startIdx or (renderItems[i - 1] and renderItems[i - 1].type == "HEADER"))
                    gap = afterHeader and TRACKER_ZONE_HEADER_GAP_BOTTOM or TRACKER_BLOCK_GAP
                end
            end
            h = h + gap + it.height
            hasPrev = true
        end
        return h
    end

    local totalItems = #renderItems
    local maxScrollIndex = 1
    if totalItems > 1 and ComputeTailHeight(1) > maxContentsHeight then
        maxScrollIndex = totalItems
        for s = 1, totalItems do
            if ComputeTailHeight(s) <= maxContentsHeight then
                maxScrollIndex = s
                break
            end
        end
    end

    ts.maxScrollIndex = maxScrollIndex
    local scrollIndex = math.max(1, math.min(maxScrollIndex, ts.scrollIndex or 1))
    ts.scrollIndex = scrollIndex

    local scrollbarPad = (maxScrollIndex > 1) and 9 or 0
    local effectiveRightOffset = defaultRightOffset - scrollbarPad

    for i = 1, scrollIndex - 1 do
        local it = renderItems[i]
        if it and it.type == "QUEST" then
            HideTrackerQuestEntry(it.entry)
        end
    end

    local headerIdx = 0
    local clickOverlayIdx = 0
    local prevAnchorFrame = (#topBanners > 0) and topBanners[#topBanners] or nil
    local estimatedHeight = startY
    local visibleItemCount = 0
    local shownTrackedQuests = 0

    local function RenderZoneHeader(grp, isFirstHeader)
        headerIdx = headerIdx + 1
        local hBtn = AcquireTrackerZoneHeader(tracker, headerIdx)
        local isCollapsed = grp.isCollapsed
        local headerGap = prevAnchorFrame and (isFirstHeader and TRACKER_ZONE_HEADER_GAP_BOTTOM or TRACKER_ZONE_HEADER_GAP_TOP) or 0

        hBtn.zoneName = grp.zoneName
        hBtn.grpEntries = grp.entries
        hBtn.questCount = #grp.entries
        hBtn.isCollapsed = isCollapsed
        hBtn:SetFrameLevel(((contents and contents.GetFrameLevel and contents:GetFrameLevel()) or 5) + 4)
        hBtn:SetHeight(TRACKER_ZONE_HEADER_HEIGHT)
        if scrollbarPad > 0 and defaultWidth then
            hBtn:SetWidth(defaultWidth - scrollbarPad)
        else
            hBtn:SetWidth(defaultWidth)
        end
        hBtn:ClearAllPoints()

        if prevAnchorFrame then
            hBtn:SetPoint("TOP", prevAnchorFrame, "BOTTOM", 0, -headerGap)
            estimatedHeight = estimatedHeight + headerGap
        else
            hBtn:SetPoint("TOP", contents, "TOP", 0, -startY)
        end
        hBtn:SetPoint("LEFT", contents, "LEFT", defaultLeftOffset, 0)
        hBtn:SetPoint("RIGHT", contents, "RIGHT", effectiveRightOffset, 0)

        hBtn.collapseIcon:SetTexture(isCollapsed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
        hBtn.titleText:SetText(grp.zoneName)

        if not showZoneCount then
            hBtn.countText:SetText("")
        elseif grp.completeCount > 0 then
            if grp.completeCount == #grp.entries then
                hBtn.countText:SetFormattedText("|cff40ff40(%d/%d)|r", grp.completeCount, #grp.entries)
            else
                hBtn.countText:SetFormattedText("|cff40ff40%d|r|cffb8a582/%d|r", grp.completeCount, #grp.entries)
            end
        else
            hBtn.countText:SetFormattedText("|cffb8a582(%d)|r", #grp.entries)
        end

        if isCollapsed then
            hBtn.bg:SetColorTexture(0.08, 0.06, 0.03, 0.42)
            hBtn.line:SetColorTexture(0.55, 0.44, 0.18, 0.32)
            hBtn.titleText:SetTextColor(0.78, 0.67, 0.38)
        else
            hBtn.bg:SetColorTexture(0.11, 0.08, 0.035, 0.52)
            hBtn.line:SetColorTexture(0.76, 0.60, 0.22, 0.48)
            hBtn.titleText:SetTextColor(1.00, 0.82, 0.18)
        end

        hBtn:Show()
        prevAnchorFrame = hBtn
        estimatedHeight = estimatedHeight + TRACKER_ZONE_HEADER_HEIGHT
        return hBtn
    end

    local firstVisibleItem = renderItems[scrollIndex]
    if firstVisibleItem and firstVisibleItem.type == "QUEST" and firstVisibleItem.grp then
        RenderZoneHeader(firstVisibleItem.grp, true)
    end

    local overflowReached = false
    for i = scrollIndex, totalItems do
        local it = renderItems[i]
        if it.type == "HEADER" then
            local headerGap = prevAnchorFrame and ((headerIdx == 0) and TRACKER_ZONE_HEADER_GAP_BOTTOM or TRACKER_ZONE_HEADER_GAP_TOP) or 0
            local neededH = headerGap + TRACKER_ZONE_HEADER_HEIGHT
            local nextItem = renderItems[i + 1]
            if nextItem and nextItem.type == "QUEST" and nextItem.grp == it.grp then
                neededH = neededH + TRACKER_ZONE_HEADER_GAP_BOTTOM + nextItem.height
            end
            local fits = (not overflowReached) and ((estimatedHeight + neededH <= maxContentsHeight) or visibleItemCount == 0)
            if fits then
                RenderZoneHeader(it.grp, headerIdx == 0)
                visibleItemCount = visibleItemCount + 1
            else
                overflowReached = true
            end
        elseif it.type == "QUEST" then
            local entry = it.entry
            local b = entry.block
            local bs = BS(b)
            local prevIsHeader = it.grp and ((i == scrollIndex) or (renderItems[i - 1] and renderItems[i - 1].type == "HEADER"))
            local gap = 0
            if prevAnchorFrame then
                gap = prevIsHeader and TRACKER_ZONE_HEADER_GAP_BOTTOM or TRACKER_BLOCK_GAP
            end
            local bHeight = it.height
            local fits = (not overflowReached) and ((estimatedHeight + gap + bHeight <= maxContentsHeight) or visibleItemCount == 0)

            if not fits then
                overflowReached = true
                HideTrackerQuestEntry(entry)
            else
                bs.hiddenByZone = nil
                local bWidth = bs.width or defaultWidth
                local bLeft = SafeNum(b.offsetX) or bs.leftOffset or defaultLeftOffset

                if CanChangeFrame(b) then
                    b:ClearAllPoints()
                    if prevAnchorFrame then
                        b:SetPoint("TOP", prevAnchorFrame, "BOTTOM", 0, -gap)
                    else
                        b:SetPoint("TOP", contents, "TOP", 0, -startY)
                    end
                    if bs.horizPoints and #bs.horizPoints > 0 and scrollbarPad == 0 then
                        for _, hp in ipairs(bs.horizPoints) do
                            b:SetPoint(hp.p, hp.rel or contents, hp.rp, hp.x, hp.y)
                        end
                    else
                        b:SetPoint("LEFT", contents, "LEFT", bLeft, 0)
                        b:SetPoint("RIGHT", contents, "RIGHT", effectiveRightOffset, 0)
                    end
                    if bWidth and bWidth > 80 then
                        local targetW = scrollbarPad > 0 and (bWidth - scrollbarPad) or bWidth
                        if CustomOverflowBlocks[b] then
                            bHeight = RelayoutOverflowBlockWidth(b, targetW) or bHeight
                        else
                            b:SetWidth(targetW)
                        end
                    end
                    if CustomOverflowBlocks[b] then
                        local ovLevel = ((contents and contents.GetFrameLevel and contents:GetFrameLevel()) or 5) + 4
                        b:EnableMouse(true)
                        b:SetFrameLevel(ovLevel)
                        if b.poiButton then
                            b.poiButton:EnableMouse(true)
                            b.poiButton:SetFrameLevel(ovLevel + 1)
                        end
                        if b.spokenPlayBtn and b.spokenPlayBtn:IsShown() then
                            b.spokenPlayBtn:SetFrameLevel(ovLevel + 3)
                        end
                    end
                    if bHeight and bHeight > 8 then
                        b:SetHeight(bHeight)
                    end
                    b:Show()
                else
                    FQL._needsTrackerCombatRefresh = true
                end

                for _, att in ipairs(entry.attachments) do
                    BS(att).hiddenByZone = nil
                    if CanChangeFrame(att) and (not att.IsShown or not att:IsShown()) then
                        att:Show()
                    end
                end

                -- Place a transparent addon-owned click overlay over native block headers so
                -- Left/Right/Shift clicks open ForeverQuestLog without overwriting Blizzard's
                -- QuestObjectiveTracker.OnBlockHeaderClick method table key.
                -- Keep ov at the lowest level above HeaderButton (baseLevel + 1) and keep any
                -- visible third-party child buttons (e.g. Spoken's Play button at blockLevel + 3)
                -- strictly above ov so they remain clickable.
                if not CustomOverflowBlocks[b] then
                    clickOverlayIdx = clickOverlayIdx + 1
                    local ov = AcquireTrackerClickOverlay(tracker, contents, clickOverlayIdx)
                    local qMeta = questToZone[entry.questID]
                    ov.questID = entry.questID
                    ov.logIndex = qMeta and qMeta.logIndex
                    ov.questTitle = (qMeta and SafeStr(qMeta.title)) or entry.title
                    ov.questLevel = entry.level
                    ov.targetBlock = b

                    local anchorRegion = b.HeaderText or b.HeaderButton or b
                    local bStrata = (b.GetFrameStrata and b:GetFrameStrata())
                        or (contents and contents.GetFrameStrata and contents:GetFrameStrata())
                    if ov.SetFrameStrata and bStrata then
                        ov:SetFrameStrata(bStrata)
                    end
                    local baseLevel = (b.HeaderButton and b.HeaderButton.GetFrameLevel and SafeNum(b.HeaderButton:GetFrameLevel()))
                        or (b.GetFrameLevel and SafeNum(b:GetFrameLevel()))
                        or ((contents and contents.GetFrameLevel and SafeNum(contents:GetFrameLevel())) or 5)
                    local ovLevel = baseLevel + 1
                    ov:SetFrameLevel(ovLevel)
                    ov:ClearAllPoints()
                    if anchorRegion == b then
                        ov:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
                        ov:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
                        ov:SetHeight(math.min(20, bHeight or 18))
                    else
                        ov:SetPoint("TOPLEFT", anchorRegion, "TOPLEFT", -2, 2)
                        ov:SetPoint("BOTTOMRIGHT", anchorRegion, "BOTTOMRIGHT", 2, -2)
                    end
                    ov:Show()

                    if b.GetChildren then
                        for _, ch in ipairs({ b:GetChildren() }) do
                            if ch ~= b.HeaderButton and ch ~= ov
                                and ch ~= b.poiButton and ch ~= b.ItemButton and ch ~= b.itemButton
                                and ch ~= b.rightEdgeFrame and ch ~= b.groupFinderButton
                                and not CustomZoneHeaders[ch] and not CustomOverflowBlocks[ch] and not CustomClickOverlays[ch]
                                and ch.IsShown and ch:IsShown()
                                and ch.IsMouseEnabled and ch:IsMouseEnabled()
                                and CanChangeFrame(ch) and not (ch.IsProtected and ch:IsProtected()) then
                                local chLevel = (ch.GetFrameLevel and SafeNum(ch:GetFrameLevel())) or 0
                                if chLevel <= ovLevel and ch.SetFrameLevel then
                                    ch:SetFrameLevel(ovLevel + 2)
                                end
                            end
                        end
                    end
                end

                prevAnchorFrame = b
                estimatedHeight = estimatedHeight + gap + bHeight
                visibleItemCount = visibleItemCount + 1
                shownTrackedQuests = shownTrackedQuests + 1
            end
        end
    end

    for i = headerIdx + 1, #(ts.zoneHeaders or {}) do
        ts.zoneHeaders[i]:Hide()
    end
    for i = clickOverlayIdx + 1, #(ts.clickOverlays or {}) do
        ts.clickOverlays[i]:Hide()
    end

    if ts.headerZoneBtn and ts.headerZoneBtn.icon then
        ts.headerZoneBtn.icon:SetTexture(anyZoneExpanded and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
    end

    ts.activeZones = activeZoneNames
    ts.totalTrackedQuests = #questBlocks
    ts.shownTrackedQuests = shownTrackedQuests
    if #activeZoneNames > 0 then
        self._lastTrackerZones = activeZoneNames
    end

    local finalHeight = math.min(maxContentsHeight, math.max(24, estimatedHeight + 6))
    if CanChangeFrame(contents) then
        if contents.SetClipsChildren then
            pcall(contents.SetClipsChildren, contents, false)
        end
        local curH = SafeNum(contents:GetHeight())
        if not curH or math.abs(curH - finalHeight) > 0.5 then
            contents:SetHeight(finalHeight)
        end
    end
    if tracker ~= contents and CanChangeFrame(tracker) then
        local hdrHidden = tracker.Header and HState[tracker.Header] and HState[tracker.Header].hiddenByFQL
        local hdrH = hdrHidden and 0 or ((tracker.Header and SafeNum(tracker.Header:GetHeight())) or 26)
        local targetTrackerH = hdrH + finalHeight + 6
        local curTH = SafeNum(tracker:GetHeight())
        if not curTH or math.abs(curTH - targetTrackerH) > 0.5 then
            tracker:SetHeight(targetTrackerH)
        end
    end

    local sbTargetHeight = (maxScrollIndex > 1) and math.max(finalHeight, maxContentsHeight - 16) or finalHeight
    UpdateTrackerScrollBar(tracker, contents, sbTargetHeight, scrollIndex, maxScrollIndex, visibleItemCount, totalItems)

    self:ApplyTrackerStyle(tracker)
    end

    local ok, err = pcall(RunTrackerZoneLayout)
    self._inTrackerLayout = false
    if not ok and err then
        if type(_G.geterrorhandler) == "function" then
            _G.geterrorhandler()(err)
        end
    end
end

local function HandleTrackerQuestClick(block, mouseButton)
    if mouseButton == "LeftButton" and not (IsModifiedClick and IsModifiedClick()) then
        local qid = block and (block.id or block.questID)
        qid = SafeNum(qid)
        if qid and qid > 0 then
            if FQL and FQL.OpenToQuest then
                FQL:OpenToQuest(qid)
            end
        end
    end
end

local function HookSingleTrackerModule(tracker)
    if not tracker then return end
    if InCombatLockdown and InCombatLockdown() then
        FQL._needsTrackerCombatRefresh = true
        return
    end
    local ts = TS(tracker)
    if ts.trackerHooked then return end
    ts.trackerHooked = true

    if tracker.BeginLayout then
        hooksecurefunc(tracker, "BeginLayout", function(self)
            ts.didEndLayout = false
            local cFrame = self.ContentsFrame or self
            if cFrame and cFrame.GetChildren then
                for _, child in ipairs({ cFrame:GetChildren() }) do
                    if BState[child] and BState[child].hiddenByZone then
                        BState[child].hiddenByZone = nil
                    end
                end
            end
        end)
    end

    if tracker.EndLayout then
        hooksecurefunc(tracker, "EndLayout", function(self)
            ts.didEndLayout = true
            FQL:ApplyTrackerZoneLayout(self, true)
        end)
    elseif tracker.LayoutContents then
        hooksecurefunc(tracker, "LayoutContents", function(self)
            ts.didEndLayout = true
            FQL:ApplyTrackerZoneLayout(self, true)
        end)
    end

    if tracker.Update then
        hooksecurefunc(tracker, "Update", function(self, _, dirtyUpdate)
            if ts.didEndLayout then
                ts.didEndLayout = false
                return
            end
            if dirtyUpdate then
                FQL:ApplyTrackerZoneLayout(self, true)
            end
        end)
    end
    if type(tracker.SetCollapsed) == "function" then
        hooksecurefunc(tracker, "SetCollapsed", function(self)
            FQL:ApplyTrackerHeaderVisibility(self)
        end)
    end
end

local legacyClickHooked = false
local containerCollapseHooked = false

local function SetupObjectiveTrackerHooks()
    if InCombatLockdown and InCombatLockdown() then
        FQL._needsTrackerCombatRefresh = true
        return
    end
    if _G.ObjectiveTrackerFrame and type(_G.ObjectiveTrackerFrame.SetCollapsed) == "function" and not containerCollapseHooked then
        containerCollapseHooked = true
        hooksecurefunc(_G.ObjectiveTrackerFrame, "SetCollapsed", function()
            FQL:ApplyTrackerHeaderVisibility()
        end)
    end
    if _G.QuestObjectiveTracker then
        HookSingleTrackerModule(_G.QuestObjectiveTracker)
    end
    if _G.CampaignQuestObjectiveTracker then
        HookSingleTrackerModule(_G.CampaignQuestObjectiveTracker)
    end
    if type(_G.ObjectiveTracker_OnBlockHeaderClick) == "function" and not legacyClickHooked then
        legacyClickHooked = true
        hooksecurefunc("ObjectiveTracker_OnBlockHeaderClick", function(block, mouseButton)
            HandleTrackerQuestClick(block, mouseButton)
        end)
    end
end

function FQL:RefreshSpokenTrackerButtons(rebuildAvailability)
    for _, tracker in ipairs({ _G.QuestObjectiveTracker, _G.CampaignQuestObjectiveTracker }) do
        local ts = tracker and TState[tracker]
        if ts then
            if ts.overflowBlocks then
                for _, ob in ipairs(ts.overflowBlocks) do
                    if ob and ob:IsShown() and SafeNum(ob.questID) then
                        if rebuildAvailability then
                            UpdateOverflowSpokenButton(ob, tracker, ob.questID, ob:GetFrameLevel())
                        elseif ob.spokenPlayBtn and ob.spokenPlayBtn:IsShown() and FQL.SyncSpokenButtonVisual then
                            FQL.SyncSpokenButtonVisual(ob.spokenPlayBtn, ob.questID)
                        end
                    end
                end
            end
            if rebuildAvailability and ts.clickOverlays then
                for _, ov in ipairs(ts.clickOverlays) do
                    local b = ov and ov:IsShown() and ov.targetBlock
                    if b and b.GetChildren then
                        local ovLevel = (ov.GetFrameLevel and SafeNum(ov:GetFrameLevel())) or 6
                        for _, ch in ipairs({ b:GetChildren() }) do
                            if ch ~= b.HeaderButton and ch ~= ov
                                and ch ~= b.poiButton and ch ~= b.ItemButton and ch ~= b.itemButton
                                and ch ~= b.rightEdgeFrame and ch ~= b.groupFinderButton
                                and not CustomZoneHeaders[ch] and not CustomOverflowBlocks[ch] and not CustomClickOverlays[ch]
                                and ch.IsShown and ch:IsShown()
                                and ch.IsMouseEnabled and ch:IsMouseEnabled()
                                and CanChangeFrame(ch) and not (ch.IsProtected and ch:IsProtected()) then
                                local chLevel = (ch.GetFrameLevel and SafeNum(ch:GetFrameLevel())) or 0
                                if chLevel <= ovLevel and ch.SetFrameLevel then
                                    ch:SetFrameLevel(ovLevel + 2)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

function FQL:RefreshObjectiveTracker()
    if not (InCombatLockdown and InCombatLockdown()) then
        SetupObjectiveTrackerHooks()
    else
        self._hadCombatTrackerUpdate = true
    end
    self:ApplyTrackerHeaderVisibility()
    if _G.QuestObjectiveTracker then
        self:ApplyTrackerZoneLayout(_G.QuestObjectiveTracker, false)
    end
    if _G.CampaignQuestObjectiveTracker then
        self:ApplyTrackerZoneLayout(_G.CampaignQuestObjectiveTracker, false)
    end
end

function FQL:DebugTrackerUnderCursor()
    local foci = {}
    if type(_G.GetMouseFoci) == "function" then
        local ok, res = pcall(_G.GetMouseFoci)
        if ok and type(res) == "table" then
            foci = res
        end
    elseif type(_G.GetMouseFocus) == "function" then
        local ok, res = pcall(_G.GetMouseFocus)
        if ok and res then
            foci = { res }
        end
    end

    local tracker = _G.QuestObjectiveTracker
    local contents = tracker and (tracker.ContentsFrame or tracker)
    local ts = tracker and TState[tracker]
    local overflowShown = 0
    if ts and ts.overflowBlocks then
        for _, ob in ipairs(ts.overflowBlocks) do
            if ob and ob.IsShown and ob:IsShown() then
                overflowShown = overflowShown + 1
            end
        end
    end
    local inCombat = (InCombatLockdown and InCombatLockdown()) and "YES" or "NO"
    local clips = (contents and contents.DoesClipChildren and contents:DoesClipChildren()) and "YES" or "NO"
    print(string.format(
        "|cffffd200FQL Tracker Debug:|r combat=%s inLayout=%s clips=%s scroll=%d/%d shownQ=%d/%d overflowShown=%d",
        inCombat,
        tostring(self._inTrackerLayout == true),
        clips,
        (ts and ts.scrollIndex) or 1,
        (ts and ts.maxScrollIndex) or 1,
        (ts and ts.shownTrackedQuests) or 0,
        (ts and ts.totalTrackedQuests) or 0,
        overflowShown
    ))
    if #foci == 0 then
        print("  Under cursor: <none>")
        return
    end
    for i = 1, math.min(#foci, 6) do
        local f = foci[i]
        if f then
            local name = (f.GetName and f:GetName()) or tostring(f)
            local otype = (f.GetObjectType and f:GetObjectType()) or "?"
            local strata = (f.GetFrameStrata and f:GetFrameStrata()) or "?"
            local lvl = (f.GetFrameLevel and f:GetFrameLevel()) or -1
            local w = (f.GetWidth and SafeNum(f:GetWidth())) or 0
            local h = (f.GetHeight and SafeNum(f:GetHeight())) or 0
            local mouse = (f.IsMouseEnabled and f:IsMouseEnabled()) and "mouse" or "noMouse"
            local tag = CustomOverflowBlocks[f] and " [FQL_OVERFLOW]" or (CustomZoneHeaders[f] and " [FQL_ZONE]" or (CustomClickOverlays[f] and " [FQL_CLICK]" or ""))
            local qid = SafeNum(f.questID or f.id)
            print(string.format(
                "  [%d] %s (%s) %s L%d %.0fx%.0f %s qid=%s%s",
                i, tostring(name), tostring(otype), tostring(strata), lvl, w, h, mouse, tostring(qid or "-"), tag
            ))
        end
    end
end

-- ============================================================
-- Export Tracker Functions to FQL Namespace
-- ============================================================

FQL.SetupObjectiveTrackerHooks = SetupObjectiveTrackerHooks
