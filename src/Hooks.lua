local ADDON_NAME, FQL = ...

local CanChangeFrame = FQL.CanChangeFrame

-- ============================================================
-- World Map Embedded Quest Log Removal & Redirection
-- ============================================================

local function SetQuestLogCVarClosed()
    if InCombatLockdown and InCombatLockdown() then return end
    if not shupazForeverQuestLogDB or shupazForeverQuestLogDB.hideMapQuestLog == false then return end
    if C_CVar and C_CVar.GetCVar and C_CVar.SetCVar then
        if C_CVar.GetCVar("questLogOpen") ~= "0" then
            pcall(C_CVar.SetCVar, "questLogOpen", "0")
        end
    elseif GetCVar and SetCVar then
        if GetCVar("questLogOpen") ~= "0" then
            pcall(SetCVar, "questLogOpen", "0")
        end
    end
end

local function GetMapSidePanelToggle()
    if not WorldMapFrame then return nil end
    if WorldMapFrame.SidePanelToggle then return WorldMapFrame.SidePanelToggle end
    for _, frame in ipairs(WorldMapFrame.overlayFrames or {}) do
        if frame.OpenButton and frame.CloseButton then
            return frame
        end
    end
    return nil
end

local hookedMapFrames = setmetatable({}, { __mode = "k" })
local microButtonOverlay = nil
local microButtonHooked = setmetatable({}, { __mode = "k" })
local microButtonSyncQueued = false

local function SyncMicroButtonOverlay()
    if _G.EditModeManagerFrame and _G.EditModeManagerFrame.IsShown and _G.EditModeManagerFrame:IsShown() then
        if microButtonOverlay then microButtonOverlay:Hide() end
        return
    end

    local mb = _G.QuestLogMicroButton
    if not mb or (mb.IsForbidden and mb:IsForbidden()) then
        if microButtonOverlay then microButtonOverlay:Hide() end
        return
    end

    if not microButtonOverlay then
        local btn = CreateFrame("Button", "shupaz_ForeverQuestLogMicroButtonOverlay", UIParent)
        btn:EnableMouse(true)
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        btn:Hide()

        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(btn)
        hl:SetColorTexture(1, 1, 1, 0.16)
        hl:SetBlendMode("ADD")

        btn:SetScript("OnClick", function(_, button)
            if button == "RightButton" then return end
            local target = _G.QuestLogMicroButton
            if target and target.IsVisible and not target:IsVisible() then
                return
            end
            FQL:Toggle()
        end)

        btn:SetScript("OnEnter", function(self)
            if not _G.GameTooltip then return end
            _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local title = _G.QUESTLOG_BUTTON or "Quest Log"
            local key = GetBindingKey and GetBindingKey("TOGGLEQUESTLOG")
            if key and key ~= "" and GetBindingText then
                title = title .. " |cffffd200(" .. GetBindingText(key, "KEY_") .. ")|r"
            end
            _G.GameTooltip:SetText(title, 1, 1, 1)
            if _G.NEWBIE_TOOLTIP_QUESTLOG then
                _G.GameTooltip:AddLine(_G.NEWBIE_TOOLTIP_QUESTLOG, nil, nil, nil, true)
            end
            _G.GameTooltip:Show()
        end)

        btn:SetScript("OnLeave", function()
            if _G.GameTooltip then
                _G.GameTooltip:Hide()
            end
        end)

        microButtonOverlay = btn
        FQL.microButtonOverlay = btn
    end

    if not mb.IsVisible or not mb:IsVisible() then
        microButtonOverlay:Hide()
        return
    end
    if mb.GetEffectiveAlpha and (mb:GetEffectiveAlpha() or 1) <= 0.01 then
        microButtonOverlay:Hide()
        return
    end

    local okR, left, bottom, width, height = pcall(mb.GetRect, mb)
    if not okR or not left or not bottom or not width or not height or width <= 1 or height <= 1 then
        microButtonOverlay:Hide()
        return
    end

    local hitL, hitR, hitT, hitB = 0, 0, 0, 0
    if mb.GetHitRectInsets then
        local okH, l, r, t, b = pcall(mb.GetHitRectInsets, mb)
        if okH then
            hitL = tonumber(l) or 0
            hitR = tonumber(r) or 0
            hitT = tonumber(t) or 0
            hitB = tonumber(b) or 0
        end
    end
    local adjLeft = left + hitL
    local adjBottom = bottom + hitB
    local adjWidth = width - hitL - hitR
    local adjHeight = height - hitT - hitB
    if adjWidth <= 1 or adjHeight <= 1 then
        adjLeft, adjBottom, adjWidth, adjHeight = left, bottom, width, height
    end

    local mbScale = (mb.GetEffectiveScale and mb:GetEffectiveScale()) or 1
    local uiScale = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
    local ratio = (uiScale > 0) and (mbScale / uiScale) or 1

    local strata = (mb.GetFrameStrata and mb:GetFrameStrata()) or "MEDIUM"
    local level = (mb.GetFrameLevel and mb:GetFrameLevel()) or 1
    microButtonOverlay:SetFrameStrata(strata)
    microButtonOverlay:SetFrameLevel(math.min((tonumber(level) or 1) + 5, 9999))
    microButtonOverlay:ClearAllPoints()
    microButtonOverlay:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", adjLeft * ratio, adjBottom * ratio)
    microButtonOverlay:SetSize(adjWidth * ratio, adjHeight * ratio)
    microButtonOverlay:Show()
end

local function ScheduleMicroButtonOverlaySync(delay)
    if microButtonSyncQueued then return end
    microButtonSyncQueued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(delay or 0, function()
            microButtonSyncQueued = false
            SyncMicroButtonOverlay()
        end)
    else
        microButtonSyncQueued = false
        SyncMicroButtonOverlay()
    end
end

local function HookMicroButtonOverlaySources()
    if InCombatLockdown and InCombatLockdown() then return end

    local mb = _G.QuestLogMicroButton
    if mb and not microButtonHooked[mb] and not (mb.IsForbidden and mb:IsForbidden()) and type(mb.HookScript) == "function" then
        microButtonHooked[mb] = true
        mb:HookScript("OnShow", function()
            ScheduleMicroButtonOverlaySync(0)
        end)
        mb:HookScript("OnHide", function()
            if microButtonOverlay then microButtonOverlay:Hide() end
        end)
        mb:HookScript("OnSizeChanged", function()
            ScheduleMicroButtonOverlaySync(0)
        end)
    end

    local editMode = _G.EditModeManagerFrame
    if editMode and not microButtonHooked[editMode] and not (editMode.IsForbidden and editMode:IsForbidden()) and type(editMode.HookScript) == "function" then
        microButtonHooked[editMode] = true
        editMode:HookScript("OnShow", function()
            if microButtonOverlay then microButtonOverlay:Hide() end
        end)
        editMode:HookScript("OnHide", function()
            ScheduleMicroButtonOverlaySync(0.05)
        end)
    end
end

local function SuppressMapQuestLog()
    ScheduleMicroButtonOverlaySync(0)
    if InCombatLockdown and InCombatLockdown() then
        FQL._needsMapSuppressCombatRefresh = true
        return
    end
    FQL._needsMapSuppressCombatRefresh = false

    if shupazForeverQuestLogDB and shupazForeverQuestLogDB.hideMapQuestLog == false then
        local toggle = GetMapSidePanelToggle()
        if toggle and not (toggle.IsForbidden and toggle:IsForbidden()) then
            toggle:SetAlpha(1)
            if CanChangeFrame(toggle) then
                if toggle.EnableMouse then toggle:EnableMouse(true) end
                toggle:Show()
            end
        end
        if _G.QuestLogCount and not (_G.QuestLogCount.IsForbidden and _G.QuestLogCount:IsForbidden()) then
            _G.QuestLogCount:SetAlpha(1)
            if CanChangeFrame(_G.QuestLogCount) then
                _G.QuestLogCount:Show()
            end
        end
        if _G.QuestMapFrame and not (_G.QuestMapFrame.IsForbidden and _G.QuestMapFrame:IsForbidden()) then
            _G.QuestMapFrame:SetAlpha(1)
        end
        return
    end
    SetQuestLogCVarClosed()

    local toggle = GetMapSidePanelToggle()
    if toggle and not (toggle.IsForbidden and toggle:IsForbidden()) then
        toggle:SetAlpha(0)
        if CanChangeFrame(toggle) then
            toggle:Hide()
            if toggle.EnableMouse then toggle:EnableMouse(false) end
        end
        if not hookedMapFrames[toggle] and type(toggle.HookScript) == "function" then
            hookedMapFrames[toggle] = true
            toggle:HookScript("OnShow", function(self)
                if InCombatLockdown and InCombatLockdown() then
                    FQL._needsMapSuppressCombatRefresh = true
                    return
                end
                if not shupazForeverQuestLogDB or shupazForeverQuestLogDB.hideMapQuestLog == false then return end
                self:SetAlpha(0)
                if CanChangeFrame(self) then
                    self:Hide()
                end
            end)
        end
    end

    if _G.QuestLogCount and not (_G.QuestLogCount.IsForbidden and _G.QuestLogCount:IsForbidden()) then
        _G.QuestLogCount:SetAlpha(0)
        if CanChangeFrame(_G.QuestLogCount) then
            _G.QuestLogCount:Hide()
        end
    end

    if _G.QuestMapFrame and not (_G.QuestMapFrame.IsForbidden and _G.QuestMapFrame:IsForbidden()) then
        _G.QuestMapFrame:SetAlpha(0)
        if not hookedMapFrames[_G.QuestMapFrame] and type(_G.QuestMapFrame.HookScript) == "function" then
            hookedMapFrames[_G.QuestMapFrame] = true
            _G.QuestMapFrame:HookScript("OnShow", function(self)
                if InCombatLockdown and InCombatLockdown() then
                    FQL._needsMapSuppressCombatRefresh = true
                    return
                end
                if not shupazForeverQuestLogDB or shupazForeverQuestLogDB.hideMapQuestLog == false then return end
                SetQuestLogCVarClosed()
                self:SetAlpha(0)
            end)
        end
    end
end

local function UpdateKeybindOverrides()
    if InCombatLockdown and InCombatLockdown() then
        FQL._needsBindingUpdate = true
        return
    end
    FQL._needsBindingUpdate = false
    if not FQL.bindingOwner then
        local btn = CreateFrame("Button", "shupaz_ForeverQuestLogBindingButton")
        btn:RegisterForClicks("AnyDown")
        btn:SetScript("OnClick", function()
            FQL:Toggle()
        end)
        FQL.bindingOwner = btn
    end
    if ClearOverrideBindings then
        ClearOverrideBindings(FQL.bindingOwner)
    end
    if GetBindingKey and SetOverrideBindingClick then
        local key1, key2 = GetBindingKey("TOGGLEQUESTLOG")
        if key1 and key1 ~= "" then
            SetOverrideBindingClick(FQL.bindingOwner, false, key1, "shupaz_ForeverQuestLogBindingButton")
        end
        if key2 and key2 ~= "" then
            SetOverrideBindingClick(FQL.bindingOwner, false, key2, "shupaz_ForeverQuestLogBindingButton")
        end
    end
end

local function SetupMapAndBindingHooks()
    HookMicroButtonOverlaySources()
    if FQL._hooksInstalled then
        ScheduleMicroButtonOverlaySync(0)
        return
    end
    FQL._hooksInstalled = true

    SuppressMapQuestLog()
    UpdateKeybindOverrides()
    ScheduleMicroButtonOverlaySync(0.25)

    if WorldMapFrame and type(WorldMapFrame.HookScript) == "function" then
        WorldMapFrame:HookScript("OnShow", function()
            SuppressMapQuestLog()
        end)
    end

    -- Use hooksecurefunc rather than overwriting the global Blizzard function so we never
    -- taint Blizzard's global execution path or QuestMapFrame handlers.
    if type(_G.QuestMapFrame_OpenToQuestDetails) == "function" then
        hooksecurefunc("QuestMapFrame_OpenToQuestDetails", function(questID)
            if not shupazForeverQuestLogDB or shupazForeverQuestLogDB.hideMapQuestLog ~= false then
                local qid = FQL.SafeNum and FQL.SafeNum(questID)
                if qid and qid > 0 and FQL.OpenToQuest then
                    if not (InCombatLockdown and InCombatLockdown()) then
                        SuppressMapQuestLog()
                    end
                    FQL:OpenToQuest(qid)
                end
            end
        end)
    end

    if type(_G.CloseAllWindows) == "function" then
        hooksecurefunc("CloseAllWindows", function()
            if FQL.frame and FQL.frame:IsShown() then
                FQL.frame:Hide()
            end
        end)
    end
end

-- ============================================================
-- Export Hooks to FQL Namespace
-- ============================================================

FQL.SetQuestLogCVarClosed          = SetQuestLogCVarClosed
FQL.GetMapSidePanelToggle          = GetMapSidePanelToggle
FQL.SuppressMapQuestLog            = SuppressMapQuestLog
FQL.UpdateKeybindOverrides         = UpdateKeybindOverrides
FQL.SyncMicroButtonOverlay         = SyncMicroButtonOverlay
FQL.ScheduleMicroButtonOverlaySync = ScheduleMicroButtonOverlaySync
FQL.HookMicroButtonOverlaySources  = HookMicroButtonOverlaySources
FQL.SetupMapAndBindingHooks        = SetupMapAndBindingHooks
