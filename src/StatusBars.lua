local ADDON_NAME, FQL = ...

local SafeNum = FQL.SafeNum
local SafeStr = FQL.SafeStr

-- ============================================================
-- XP & Reputation Status Bar Enhancement
-- ============================================================

local hookedBars = setmetatable({}, { __mode = "k" })
local BarState = setmetatable({}, { __mode = "k" })
local TextState = setmetatable({}, { __mode = "k" })
local statusBarRefreshQueued = false
local DEFAULT_PREVIEW_RGB = { 1.00, 0.82, 0.15 }

local function IsInCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function BS(bar)
    local s = BarState[bar]
    if not s then
        s = {}
        BarState[bar] = s
    end
    return s
end

local function TS(textObj)
    local s = TextState[textObj]
    if not s then
        s = {}
        TextState[textObj] = s
    end
    return s
end

local function FormatNumber(n)
    n = math.floor(tonumber(n) or 0)
    if BreakUpLargeNumbers then
        local ok, s = pcall(BreakUpLargeNumbers, n)
        if ok and type(s) == "string" and s ~= "" then
            return s
        end
    end
    local formatted = tostring(n)
    local k
    while true do
        formatted, k = formatted:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then break end
    end
    return formatted
end

local function GetCompletedQuestsXP()
    local totalXP = 0
    local completedCount = 0

    local numEntries = 0
    if FQL.GetNumLogEntries then
        numEntries = SafeNum(FQL.GetNumLogEntries()) or 0
    elseif C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
        local okN, n = pcall(C_QuestLog.GetNumQuestLogEntries)
        numEntries = okN and SafeNum(n) or 0
    end

    if numEntries > 0 and FQL.GetLogEntryInfo then
        for i = 1, numEntries do
            local info = FQL.GetLogEntryInfo(i)
            if info and not info.isHeader and not info.isHidden then
                local qid = SafeNum(info.questID)
                local state = FQL.IsQuestCompleteOrFailed and FQL.IsQuestCompleteOrFailed(qid, info.isComplete) or 0
                if qid and qid > 0 and state == 1 then
                    completedCount = completedCount + 1
                    if GetQuestLogRewardXP then
                        local okX, xp = pcall(GetQuestLogRewardXP, qid)
                        xp = okX and SafeNum(xp) or nil
                        if xp and xp > 0 then
                            totalXP = totalXP + xp
                        end
                    end
                end
            end
        end
    end

    return totalXP, completedCount
end

local function GetBarFontConfig(isExp)
    local db = shupazForeverQuestLogDB or {}
    local fontID = isExp and (db.xpBarFont or "DEFAULT") or (db.repBarFont or "DEFAULT")
    local size = SafeNum(isExp and db.xpBarFontSize or db.repBarFontSize) or 14
    if size < 8 then size = 8 elseif size > 24 then size = 24 end

    local outline = isExp and db.xpBarFontOutline or db.repBarFontOutline
    if outline == nil then outline = "OUTLINE" end
    if outline == "NONE" then outline = "" end

    local fontPath
    if fontID ~= "DEFAULT" and FQL.GetTrackerFontEntry then
        local entry = FQL:GetTrackerFontEntry(fontID)
        if entry and entry.path then
            fontPath = entry.path
        end
    end
    return fontPath, size, outline
end

local function ApplyOrRevertBarFont(textObj, isExp, enabled)
    if not textObj or type(textObj.GetFont) ~= "function" or type(textObj.SetFont) ~= "function" then
        return
    end
    local curPath, curSize, curFlags = textObj:GetFont()
    local ts = TS(textObj)
    if not ts.origFont then
        ts.origFont = { path = curPath, size = curSize, flags = curFlags }
    end

    if not enabled then
        local orig = ts.origFont
        if orig and orig.path then
            pcall(textObj.SetFont, textObj, orig.path, orig.size or 10, orig.flags or "")
        end
        return
    end

    local fontPath, size, outline = GetBarFontConfig(isExp)
    local targetPath = fontPath or curPath or (STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF")
    pcall(textObj.SetFont, textObj, targetPath, size, outline)
end

local function ApplyTextVisibility(bar, textObj, alwaysShow, forceHide)
    if not bar or not textObj then return end
    local isHovered = (not forceHide) and bar.IsMouseOver and bar:IsMouseOver()
    if alwaysShow or isHovered then
        if textObj.SetAlpha then pcall(textObj.SetAlpha, textObj, 1) end
        if textObj.Show then pcall(textObj.Show, textObj) end
    else
        -- Never invoke Blizzard's bar:HideText() from insecure code (taints StatusTrackingBarMixin
        -- fields inside EditMode-managed MainStatusTrackingBarContainer). Hide only the FontString.
        if textObj.Hide then
            pcall(textObj.Hide, textObj)
        end
    end
end

local function GetBarTextObject(bar)
    if not bar then return nil end
    if bar.OverlayFrame and bar.OverlayFrame.Text then
        return bar.OverlayFrame.Text
    end
    if bar.Text then return bar.Text end
    if bar.TextString then return bar.TextString end
    return nil
end

local function IsExpBar(bar)
    if not bar then return false end
    if bar.ExhaustionTick or bar == _G.ExpStatusBar then
        return true
    end
    local name = bar.GetName and bar:GetName()
    if type(name) == "string" and name:lower():find("exp") then
        return true
    end
    return false
end

local function IsReputationBar(bar)
    if not bar then return false end
    if bar == _G.ReputationStatusBar or bar.factionID ~= nil then
        return true
    end
    local name = bar.GetName and bar:GetName()
    if type(name) == "string" and name:lower():find("rep") then
        return true
    end
    return false
end

local function HideQuestXPPreview(bar)
    local bs = bar and BarState[bar]
    if bs and bs.questPreviewFrame then
        bs.questPreviewFrame:Hide()
    end
end

local function UpdateQuestXPPreview(bar, curXP, maxXP, questXP)
    local db = shupazForeverQuestLogDB or {}
    if db.enhanceExpBar == false or db.xpBarShowQuestPreview == false or questXP <= 0 or maxXP <= 0 or curXP >= maxXP then
        HideQuestXPPreview(bar)
        return
    end

    if (bar.IsVisible and not bar:IsVisible()) then
        HideQuestXPPreview(bar)
        return
    end

    local statusBar = bar.StatusBar or bar
    if not statusBar or type(statusBar.GetRect) ~= "function" or (statusBar.IsVisible and not statusBar:IsVisible()) then
        HideQuestXPPreview(bar)
        return
    end

    local okR, left, bottom, width, height = pcall(statusBar.GetRect, statusBar)
    left = okR and SafeNum(left) or nil
    bottom = okR and SafeNum(bottom) or nil
    width = okR and SafeNum(width) or nil
    height = okR and SafeNum(height) or nil
    if not left or not bottom or not width or not height or width <= 1 or height <= 1 then
        HideQuestXPPreview(bar)
        return
    end

    local sScale = (statusBar.GetEffectiveScale and SafeNum(statusBar:GetEffectiveScale())) or 1
    local uScale = (UIParent and UIParent.GetEffectiveScale and SafeNum(UIParent:GetEffectiveScale())) or 1
    if sScale <= 0 then sScale = 1 end
    if uScale <= 0 then uScale = 1 end
    local scaleFactor = sScale / uScale

    local curRatio = math.max(0, math.min(1, curXP / maxXP))
    local questRatio = math.max(0, math.min(1 - curRatio, questXP / maxXP))
    if questRatio <= 0.001 then
        HideQuestXPPreview(bar)
        return
    end

    local colorKey = db.xpBarQuestPreviewColor or "GOLD"
    local rgb
    if colorKey == "CUSTOM" then
        rgb = {
            SafeNum(db.xpBarQuestPreviewR) or DEFAULT_PREVIEW_RGB[1],
            SafeNum(db.xpBarQuestPreviewG) or DEFAULT_PREVIEW_RGB[2],
            SafeNum(db.xpBarQuestPreviewB) or DEFAULT_PREVIEW_RGB[3],
        }
    else
        rgb = DEFAULT_PREVIEW_RGB
    end
    local alpha = SafeNum(db.xpBarQuestPreviewAlpha) or 0.65
    if alpha < 0.1 then alpha = 0.1 elseif alpha > 1.0 then alpha = 1.0 end

    -- Use a standalone UIParent-parented overlay frame positioned in UIParent coordinates so we
    -- never create child regions on Blizzard's StatusBar or create anchor dependencies into
    -- EditMode's MainStatusTrackingBarContainer.
    local bs = BS(bar)
    if not bs.questPreviewFrame then
        local overlay = CreateFrame("Frame", nil, UIParent)
        overlay:EnableMouse(false)
        local tex = overlay:CreateTexture(nil, "ARTWORK", nil, 1)
        tex:SetAllPoints()
        local okTex = pcall(tex.SetTexture, tex, "Interface\\TargetingFrame\\UI-StatusBar")
        if okTex and tex:GetTexture() then
            bs.questPreviewHasStatusTex = true
        else
            tex:SetColorTexture(1, 1, 1, 1)
            bs.questPreviewHasStatusTex = false
        end
        bs.questPreviewFrame = overlay
        bs.questPreviewTex = tex
    end

    local overlay = bs.questPreviewFrame
    local tex = bs.questPreviewTex
    if bs.questPreviewHasStatusTex then
        tex:SetVertexColor(rgb[1], rgb[2], rgb[3], alpha)
    else
        tex:SetColorTexture(rgb[1], rgb[2], rgb[3], alpha)
    end

    local strata = (statusBar.GetFrameStrata and statusBar:GetFrameStrata()) or "LOW"
    local level = ((statusBar.GetFrameLevel and SafeNum(statusBar:GetFrameLevel())) or 2) + 1
    overlay:SetFrameStrata(strata)
    overlay:SetFrameLevel(level)

    local uLeft = (left + (width * curRatio)) * scaleFactor
    local uBottom = (bottom + 1) * scaleFactor
    local uWidth = math.max(1, (width * questRatio) * scaleFactor)
    local uHeight = math.max(1, (height - 2) * scaleFactor)

    overlay:ClearAllPoints()
    overlay:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", uLeft, uBottom)
    overlay:SetSize(uWidth, uHeight)
    overlay:Show()
end

local function FormatXPString(fmt, curXP, maxXP, questXP)
    local pct = maxXP > 0 and ((curXP / maxXP) * 100) or 0
    local rem = math.max(0, maxXP - curXP)
    local rested = (GetXPExhaustion and SafeNum(GetXPExhaustion())) or 0
    local lvl = (UnitLevel and UnitLevel("player")) or 1

    local afterText
    local afterXP = curXP + questXP
    if maxXP > 0 and afterXP >= maxXP then
        afterText = "LEVEL UP!"
    else
        local afterPct = maxXP > 0 and ((afterXP / maxXP) * 100) or 0
        afterText = string.format("%.1f%%", afterPct)
    end

    local pctStr = string.format("%.1f%%", pct)
    local needPctStr = string.format("%.1f%%", maxXP > 0 and ((rem / maxXP) * 100) or 0)
    local restedPctStr = string.format("%.1f%%", maxXP > 0 and ((rested / maxXP) * 100) or 0)
    local tokens = {
        cur         = FormatNumber(curXP),
        max         = FormatNumber(maxXP),
        ["%"]       = pctStr,
        pct         = pctStr,
        need        = FormatNumber(rem),
        ["need%"]   = needPctStr,
        rested      = FormatNumber(rested),
        ["rested%"] = restedPctStr,
        qxp         = FormatNumber(questXP),
        ["q%"]      = afterText,
        qpct        = afterText,
        lvl         = tostring(lvl),
    }

    return (fmt:gsub("{([%w%%]+)}", function(key)
        return tokens[key] or ("{" .. key .. "}")
    end))
end

local function BuildExpBarText()
    local curXP = UnitXP and UnitXP("player") or 0
    local maxXP = UnitXPMax and UnitXPMax("player") or 0
    if maxXP <= 0 then return nil end

    local db = shupazForeverQuestLogDB or {}
    local fmt = SafeStr(db.xpBarFormat) or (FQL.DB_DEFAULTS and FQL.DB_DEFAULTS.xpBarFormat) or "XP: {cur} / {max} ({%})"
    local questXP = GetCompletedQuestsXP()
    return FormatXPString(fmt, curXP, maxXP, questXP), curXP, maxXP, questXP
end

local function FormatRepString(fmt, name, standingLabel, cur, span, rem)
    local pct = span > 0 and ((cur / span) * 100) or 0
    local pctStr = string.format("%.1f%%", pct)
    local needPctStr = string.format("%.1f%%", span > 0 and ((rem / span) * 100) or 0)
    local tokens = {
        name       = name,
        standing   = standingLabel ~= "" and standingLabel or "Neutral",
        cur        = FormatNumber(cur),
        max        = FormatNumber(span),
        ["%"]      = pctStr,
        pct        = pctStr,
        need       = FormatNumber(rem),
        ["need%"]  = needPctStr,
    }

    return (fmt:gsub("{([%w%%]+)}", function(key)
        return tokens[key] or ("{" .. key .. "}")
    end))
end

local function BuildReputationBarText()
    local name, reaction, minVal, maxVal, curVal, factionID
    if C_Reputation and C_Reputation.GetWatchedFactionData then
        local ok, data = pcall(C_Reputation.GetWatchedFactionData)
        if ok and type(data) == "table" and data.name then
            name = data.name
            reaction = data.reaction
            minVal = data.currentReactionThreshold
            maxVal = data.nextReactionThreshold
            curVal = data.currentStanding
            factionID = data.factionID
        end
    elseif GetWatchedFactionInfo then
        local ok, n, r, mn, mx, v, fID = pcall(GetWatchedFactionInfo)
        if ok and n then
            name, reaction, minVal, maxVal, curVal, factionID = n, r, mn, mx, v, fID
        end
    end

    if not name or not minVal or not maxVal or not curVal then
        return nil
    end

    if factionID and C_Reputation then
        if C_Reputation.IsMajorFaction and C_Reputation.IsMajorFaction(factionID) then
            return nil
        end
        if C_Reputation.IsFactionParagon and C_Reputation.IsFactionParagon(factionID) then
            return nil
        end
    end

    local span = maxVal - minVal
    if span <= 0 then
        return nil
    end

    local cur = math.max(0, curVal - minVal)
    local rem = math.max(0, span - cur)
    local standingLabel = (reaction and _G["FACTION_STANDING_LABEL" .. tostring(reaction)]) or ""

    local db = shupazForeverQuestLogDB or {}
    local fmt = SafeStr(db.repBarFormat) or (FQL.DB_DEFAULTS and FQL.DB_DEFAULTS.repBarFormat) or "{name} ({standing}): {cur} / {max} ({%})"
    return FormatRepString(fmt, name, standingLabel, cur, span, rem)
end

local function RevertBarToDefault(bar, textObj, isExp)
    ApplyOrRevertBarFont(textObj, isExp, false)
    HideQuestXPPreview(bar)
    -- Never invoke Blizzard's bar:UpdateText() or bar:HideText() directly from addon code;
    -- only revert our FontString styling/visibility and let Blizzard's secure updates own the bar.
    local isHovered = bar.IsMouseOver and bar:IsMouseOver()
    if isExp then
        local curXP = UnitXP and SafeNum(UnitXP("player")) or 0
        local maxXP = UnitXPMax and SafeNum(UnitXPMax("player")) or 0
        if maxXP > 0 and textObj.SetText then
            pcall(textObj.SetText, textObj, string.format("XP: %s / %s", FormatNumber(curXP), FormatNumber(maxXP)))
        end
    end
    if not isHovered and textObj.Hide then
        pcall(textObj.Hide, textObj)
    end
end

local function ApplyEnhancementToBar(bar, forceHide)
    if not bar then return end
    if bar.IsForbidden and bar:IsForbidden() then return end
    if IsInCombat() then
        FQL._needsStatusBarCombatRefresh = true
        return
    end
    local bs = BS(bar)
    if bs.updating then return end
    local textObj = GetBarTextObject(bar)
    if not textObj then return end

    local db = shupazForeverQuestLogDB or {}
    bs.updating = true

    if IsExpBar(bar) then
        if db.enhanceExpBar == false then
            RevertBarToDefault(bar, textObj, true)
        else
            ApplyOrRevertBarFont(textObj, true, true)
            local customText, curXP, maxXP, questXP = BuildExpBarText()
            if customText then
                pcall(textObj.SetText, textObj, customText)
                UpdateQuestXPPreview(bar, curXP, maxXP, questXP or 0)
            else
                HideQuestXPPreview(bar)
            end
            ApplyTextVisibility(bar, textObj, db.xpBarAlwaysShowText ~= false, forceHide)
        end
    elseif IsReputationBar(bar) then
        HideQuestXPPreview(bar)
        if db.enhanceRepBar == false then
            RevertBarToDefault(bar, textObj, false)
        else
            ApplyOrRevertBarFont(textObj, false, true)
            local customText = BuildReputationBarText()
            if customText then
                pcall(textObj.SetText, textObj, customText)
            end
            ApplyTextVisibility(bar, textObj, db.repBarAlwaysShowText ~= false, forceHide)
        end
    end

    bs.updating = false
end

local function HookSingleBar(bar)
    if not bar or hookedBars[bar] then return end
    if bar.IsForbidden and bar:IsForbidden() then return end
    if IsInCombat() then
        FQL._needsStatusBarCombatRefresh = true
        return
    end
    hookedBars[bar] = true

    if type(bar.UpdateText) == "function" then
        hooksecurefunc(bar, "UpdateText", function(self)
            ApplyEnhancementToBar(self)
        end)
    end
    if type(bar.Update) == "function" then
        hooksecurefunc(bar, "Update", function(self)
            ApplyEnhancementToBar(self)
        end)
    end
    if type(bar.HookScript) == "function" then
        bar:HookScript("OnShow", function(self)
            ApplyEnhancementToBar(self)
        end)
        bar:HookScript("OnHide", function(self)
            HideQuestXPPreview(self)
        end)
        bar:HookScript("OnEnter", function(self)
            ApplyEnhancementToBar(self)
        end)
        bar:HookScript("OnLeave", function(self)
            ApplyEnhancementToBar(self, true)
        end)
    end
end

local function CollectAndUpdateBars(root, depth)
    if not root or (depth or 0) > 4 then return end
    if root.IsForbidden and root:IsForbidden() then return end
    local textObj = GetBarTextObject(root)
    if textObj and (IsExpBar(root) or IsReputationBar(root)) then
        HookSingleBar(root)
        ApplyEnhancementToBar(root)
        return
    end
    if type(root.GetChildren) == "function" then
        for _, child in ipairs({ root:GetChildren() }) do
            CollectAndUpdateBars(child, (depth or 0) + 1)
        end
    end
end

function FQL:RefreshStatusBars()
    if IsInCombat() then
        FQL._needsStatusBarCombatRefresh = true
        return
    end
    local db = shupazForeverQuestLogDB or {}
    if db.enhanceExpBar == false and db.enhanceRepBar == false and not next(hookedBars) then
        return
    end
    CollectAndUpdateBars(_G.MainStatusTrackingBarContainer, 0)
    CollectAndUpdateBars(_G.SecondaryStatusTrackingBarContainer, 0)
    CollectAndUpdateBars(_G.StatusTrackingBarManager, 0)
    if _G.BT4BarStatus then
        CollectAndUpdateBars(_G.BT4BarStatus, 0)
    end
end

function FQL:ScheduleStatusBarRefresh()
    if IsInCombat() then
        FQL._needsStatusBarCombatRefresh = true
        return
    end
    if statusBarRefreshQueued then return end
    statusBarRefreshQueued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.05, function()
            statusBarRefreshQueued = false
            FQL:RefreshStatusBars()
        end)
    else
        statusBarRefreshQueued = false
        FQL:RefreshStatusBars()
    end
end

function FQL:OpenQuestPreviewColorPicker()
    if not _G.ColorPickerFrame or not shupazForeverQuestLogDB then return end

    local db = shupazForeverQuestLogDB
    local prevKey = db.xpBarQuestPreviewColor or "GOLD"
    local baseRGB = DEFAULT_PREVIEW_RGB
    local prevR = SafeNum(db.xpBarQuestPreviewR) or baseRGB[1]
    local prevG = SafeNum(db.xpBarQuestPreviewG) or baseRGB[2]
    local prevB = SafeNum(db.xpBarQuestPreviewB) or baseRGB[3]
    if prevKey ~= "CUSTOM" then
        prevR, prevG, prevB = baseRGB[1], baseRGB[2], baseRGB[3]
    end
    local prevA = SafeNum(db.xpBarQuestPreviewAlpha) or 0.65
    if prevA < 0.1 then prevA = 0.1 elseif prevA > 1.0 then prevA = 1.0 end

    local function ApplyColor(r, g, b, a)
        db.xpBarQuestPreviewColor = "CUSTOM"
        db.xpBarQuestPreviewR = r
        db.xpBarQuestPreviewG = g
        db.xpBarQuestPreviewB = b
        if a ~= nil then
            if a < 0.1 then a = 0.1 elseif a > 1.0 then a = 1.0 end
            db.xpBarQuestPreviewAlpha = a
        end
        self:RefreshStatusBars()
        if self.optionsPanel and self.optionsPanel.UpdateControlStates then
            self.optionsPanel:UpdateControlStates()
        end
    end

    local function OnColorChanged()
        local r, g, b = _G.ColorPickerFrame:GetColorRGB()
        local a = prevA
        if _G.ColorPickerFrame.GetColorAlpha then
            local okA, val = pcall(_G.ColorPickerFrame.GetColorAlpha, _G.ColorPickerFrame)
            if okA and SafeNum(val) then a = val end
        elseif _G.OpacitySliderFrame and _G.OpacitySliderFrame.GetValue then
            local okA, val = pcall(_G.OpacitySliderFrame.GetValue, _G.OpacitySliderFrame)
            if okA and SafeNum(val) then a = 1 - val end
        end
        ApplyColor(r, g, b, a)
    end

    local function OnCancel(restore)
        local r, g, b, a = prevR, prevG, prevB, prevA
        if type(restore) == "table" then
            r = restore.r or prevR
            g = restore.g or prevG
            b = restore.b or prevB
            a = restore.a or prevA
        end
        db.xpBarQuestPreviewColor = prevKey
        db.xpBarQuestPreviewR = r
        db.xpBarQuestPreviewG = g
        db.xpBarQuestPreviewB = b
        db.xpBarQuestPreviewAlpha = a
        self:RefreshStatusBars()
        if self.optionsPanel and self.optionsPanel.UpdateControlStates then
            self.optionsPanel:UpdateControlStates()
        end
    end

    if _G.ColorPickerFrame.SetupColorPickerAndShow then
        _G.ColorPickerFrame:SetupColorPickerAndShow({
            r = prevR,
            g = prevG,
            b = prevB,
            opacity = prevA,
            hasOpacity = true,
            swatchFunc = OnColorChanged,
            opacityFunc = OnColorChanged,
            cancelFunc = OnCancel,
        })
    else
        _G.ColorPickerFrame.hasOpacity = true
        _G.ColorPickerFrame.opacity = 1 - prevA
        _G.ColorPickerFrame.previousValues = { r = prevR, g = prevG, b = prevB, a = prevA }
        _G.ColorPickerFrame.func = OnColorChanged
        _G.ColorPickerFrame.opacityFunc = OnColorChanged
        _G.ColorPickerFrame.cancelFunc = OnCancel
        _G.ColorPickerFrame:SetColorRGB(prevR, prevG, prevB)
        _G.ColorPickerFrame:Hide()
        _G.ColorPickerFrame:Show()
    end
end
