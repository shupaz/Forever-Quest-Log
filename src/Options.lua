local ADDON_NAME, FQL = ...

local SafeNum                = FQL.SafeNum
local SafeStr                = FQL.SafeStr
local DB_DEFAULTS            = FQL.DB_DEFAULTS
local SuppressMapQuestLog    = FQL.SuppressMapQuestLog
local UpdateKeybindOverrides = FQL.UpdateKeybindOverrides

local MIN_SCALE              = FQL.MIN_SCALE or 0.6
local MAX_SCALE              = FQL.MAX_SCALE or 1.6

-- ============================================================
-- PageMixin for native SettingsListTemplate integration
-- Identical to Blizzard's modern Dragonflight / TWW Settings engine.
-- Using SettingsListTemplate embeds Blizzard's authentic scrollbox,
-- row element templates, hover highlights, slider steppers,
-- and section headers inside the AddOns options pane.
-- ============================================================
local PageMixin = {}

function PageMixin:AddInitializer(initializer)
    self.layout:AddInitializer(initializer)
    self.onPage[initializer] = true
    initializer.IsParentInitializerInLayout = self.isParentOnPage
    return initializer
end

function PageMixin:GetInitializers()
    return self.layout:GetInitializers()
end

function PageMixin:OnRefresh()
    self:Redisplay()
end

function PageMixin:UpdateControlStates()
    if self:IsShown() and self.List and self.List.ScrollBox and self.List.ScrollBox.ForEachFrame then
        pcall(self.List.ScrollBox.ForEachFrame, self.List.ScrollBox, function(frame)
            if frame and frame.EvaluateState then
                pcall(frame.EvaluateState, frame)
            end
        end)
    end
end

function PageMixin:Redisplay()
    if self:IsShown() and self.List and self.layout then
        self.List:Display(self.layout:GetInitializers())
        self:UpdateControlStates()
    end
end

function FQL:CreateOptionsPanel()
    if self.optionsPanel then
        return self.optionsPanel
    end

    -- 1. Modern Dragonflight / The War Within Settings Engine
    if Settings and Settings.RegisterCanvasLayoutCategory and CreateVerticalLayout and Settings.CreateCheckboxInitializer then
        local success, result = pcall(function()
            local page = Mixin(CreateFrame("Frame"), PageMixin)
            page:Hide()
            page.layout = CreateVerticalLayout()
            page.onPage = {}
            page.isParentOnPage = function(initializer)
                local parent = initializer:GetParentInitializer()
                return parent ~= nil and page.onPage[parent] == true
            end

            page.List = CreateFrame("Frame", nil, page, "SettingsListTemplate")
            page.List:SetAllPoints()
            page.List.Header.Title:SetText("shupaz ForeverQuestLog")
            if page.List.Header.DefaultsButton then
                local defBtn = page.List.Header.DefaultsButton
                defBtn:Show()
                defBtn:SetText(_G.DEFAULTS or "Defaults")
                defBtn:SetScript("OnClick", function()
                    FQL:ResetToDefaults()
                end)
                defBtn:SetScript("OnEnter", function(btn)
                    if GameTooltip then
                        GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
                        GameTooltip:SetText(_G.DEFAULTS or "Defaults", 1, 1, 1)
                        GameTooltip:AddLine("Reset all shupaz ForeverQuestLog options and window positions back to their default values.", nil, nil, nil, true)
                        GameTooltip:Show()
                    end
                end)
                defBtn:SetScript("OnLeave", function()
                    if GameTooltip then
                        GameTooltip:Hide()
                    end
                end)
            end

            page:SetScript("OnShow", function(self)
                self:Redisplay()
            end)

            page.category = Settings.RegisterCanvasLayoutCategory(page, "shupaz ForeverQuestLog")
            self.settingsCategory = page.category

            local regSettings = {}
            FQL.registeredSettings = regSettings

            -- Helper: Add Checkbox Row
            local function AddCheckbox(key, varName, label, tooltip, callback)
                local setting = Settings.RegisterAddOnSetting(
                    page.category,
                    varName,
                    key,
                    shupazForeverQuestLogDB,
                    Settings.VarType.Boolean,
                    label,
                    DB_DEFAULTS[key] ~= false
                )
                setting:SetValueChangedCallback(function(_, val)
                    if callback then callback(val) end
                end)
                local init = Settings.CreateCheckboxInitializer(setting, nil, tooltip)
                page:AddInitializer(init)
                regSettings[key] = setting
                return setting, init
            end

            -- ========================================================
            -- Section 1: Quest Log Window
            -- ========================================================
            if CreateSettingsListSectionHeaderInitializer then
                page:AddInitializer(CreateSettingsListSectionHeaderInitializer("Quest Log Window"))
            end

            -- Window Scale Slider
            local scaleOptions = Settings.CreateSliderOptions(0.60, 1.60, 0.05)
            if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
                scaleOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
                    return string.format("%d%%", math.floor(value * 100 + 0.5))
                end)
            end
            local scaleSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_SCALE",
                "scale",
                shupazForeverQuestLogDB,
                Settings.VarType.Number,
                "Window Scale",
                DB_DEFAULTS.scale or 1.0
            )
            scaleSetting:SetValueChangedCallback(function(_, val)
                FQL:SetScale(val)
            end)
            local scaleInit = Settings.CreateSliderInitializer(scaleSetting, scaleOptions, "Adjusts the overall display scale of the standalone Quest Log window.")
            page:AddInitializer(scaleInit)
            regSettings["scale"] = scaleSetting

            -- Quest Log Font Size Slider
            local qlFontOptions = Settings.CreateSliderOptions(0.80, 1.60, 0.05)
            if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
                qlFontOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
                    return string.format("%d%%", math.floor(value * 100 + 0.5))
                end)
            end
            local qlFontSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_QUEST_LOG_FONT_SCALE",
                "questLogFontScale",
                shupazForeverQuestLogDB,
                Settings.VarType.Number,
                "Font Size",
                DB_DEFAULTS.questLogFontScale or 1.0
            )
            qlFontSetting:SetValueChangedCallback(function(_, val)
                FQL:SetQuestLogFontScale(val)
            end)
            local qlFontInit = Settings.CreateSliderInitializer(qlFontSetting, qlFontOptions, "Scales the font size of quest titles, zone headers, and objectives throughout the Quest Log.")
            page:AddInitializer(qlFontInit)
            regSettings["questLogFontScale"] = qlFontSetting

            -- Wowhead URL Bar Dropdown
            local function GetWowheadOptions()
                local container = Settings.CreateControlTextContainer()
                container:Add("TOP", "Top of Details")
                container:Add("BOTTOM", "Bottom of Details")
                container:Add("HIDE", "Hidden")
                return container:GetData()
            end
            local whSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_WOWHEAD_BAR_POS",
                "wowheadBarPosition",
                shupazForeverQuestLogDB,
                Settings.VarType.String,
                "Wowhead URL Bar",
                DB_DEFAULTS.wowheadBarPosition or "HIDE"
            )
            whSetting:SetValueChangedCallback(function(_, val)
                if FQL.SetWowheadBarPosition then
                    FQL:SetWowheadBarPosition(val)
                end
            end)
            local whInit = Settings.CreateDropdownInitializer(whSetting, GetWowheadOptions, "Position of the copyable Wowhead quest URL bar inside the quest detail pane.")
            page:AddInitializer(whInit)
            regSettings["wowheadBarPosition"] = whSetting

            -- Checkboxes
            AddCheckbox(
                "showQuestLevels",
                "FQL_SHOW_QUEST_LEVELS",
                "Show Quest Levels & Type Tags",
                "Prefixes quest titles with their level and tag indicator (e.g. [60D] for Dungeon, [60G] for Group).",
                function() FQL:Refresh() end
            )

            AddCheckbox(
                "showTooltips",
                "FQL_SHOW_TOOLTIPS",
                "Show Quest Row Hover Tooltips",
                "Displays a quick summary tooltip with objectives, zone, and click shortcuts when hovering over a quest in the list.",
                function() FQL:Refresh() end
            )

            AddCheckbox(
                "lockWindow",
                "FQL_LOCK_WINDOW",
                "Lock to Default UIPanel Placement",
                "Locks the Quest Log to Blizzard's default side-by-side window slot (Character, Gossip, etc.). Uncheck to drag freely.",
                function(val)
                    if val and shupazForeverQuestLogDB then
                        shupazForeverQuestLogDB.pos = nil
                        shupazForeverQuestLogDB.useDefaultPosition = true
                        FQL:RestorePosition()
                    end
                end
            )

            -- ========================================================
            -- Section 2: Objective Tracker
            -- ========================================================
            if CreateSettingsListSectionHeaderInitializer then
                page:AddInitializer(CreateSettingsListSectionHeaderInitializer("Objective Tracker"))
            end

            -- Tracker Scale Slider
            local trkScaleOptions = Settings.CreateSliderOptions(0.60, 1.60, 0.05)
            if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
                trkScaleOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
                    return string.format("%d%%", math.floor(value * 100 + 0.5))
                end)
            end
            local trkScaleSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_TRACKER_SCALE",
                "trackerScale",
                shupazForeverQuestLogDB,
                Settings.VarType.Number,
                "Tracker Scale",
                DB_DEFAULTS.trackerScale or 1.0
            )
            trkScaleSetting:SetValueChangedCallback(function(_, val)
                FQL:SetTrackerScale(val)
            end)
            local trkScaleInit = Settings.CreateSliderInitializer(trkScaleSetting, trkScaleOptions, "Adjusts the display scale of the Objective Tracker on the right side of the screen.")
            page:AddInitializer(trkScaleInit)
            regSettings["trackerScale"] = trkScaleSetting

            -- Tracker Font Size Slider
            local trkFontScaleOptions = Settings.CreateSliderOptions(0.80, 1.60, 0.05)
            if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
                trkFontScaleOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
                    return string.format("%d%%", math.floor(value * 100 + 0.5))
                end)
            end
            local trkFontScaleSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_TRACKER_FONT_SCALE",
                "trackerFontScale",
                shupazForeverQuestLogDB,
                Settings.VarType.Number,
                "Font Size",
                DB_DEFAULTS.trackerFontScale or 1.0
            )
            trkFontScaleSetting:SetValueChangedCallback(function(_, val)
                FQL:SetTrackerFontScale(val)
            end)
            local trkFontScaleInit = Settings.CreateSliderInitializer(trkFontScaleSetting, trkFontScaleOptions, "Scales the font size of quest titles, zone headers, and objectives in the Objective Tracker.")
            page:AddInitializer(trkFontScaleInit)
            regSettings["trackerFontScale"] = trkFontScaleSetting

            -- Tracker Font Dropdown
            local function GetTrackerFontOptions()
                local container = Settings.CreateControlTextContainer()
                local fonts = FQL:GetTrackerFonts()
                for _, f in ipairs(fonts) do
                    container:Add(f.id, f.label)
                end
                return container:GetData()
            end
            local fontSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_TRACKER_FONT",
                "trackerFont",
                shupazForeverQuestLogDB,
                Settings.VarType.String,
                "Tracker Font",
                DB_DEFAULTS.trackerFont or "DEFAULT"
            )
            fontSetting:SetValueChangedCallback(function(_, val)
                FQL:SetTrackerFont(val)
            end)
            local fontInit = Settings.CreateDropdownInitializer(fontSetting, GetTrackerFontOptions, "Changes the typeface used for all quest headers and objective text in the tracker.")
            page:AddInitializer(fontInit)
            regSettings["trackerFont"] = fontSetting

            -- Tracker Grouping & Sorting Dropdown
            local function GetTrackerSortModeOptions()
                local container = Settings.CreateControlTextContainer()
                container:Add("AUTO", "Automatic")
                container:Add("ZONE", "Group by Zone")
                container:Add("COMPLETION", "Group by Completion Status")
                container:Add("LEVEL", "List by Level")
                container:Add("LEVEL_DESC", "List by Level (High to Low)")
                container:Add("ALPHA", "List Alphabetically")
                return container:GetData()
            end
            local sortModeSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_TRACKER_SORT_MODE",
                "trackerSortMode",
                shupazForeverQuestLogDB,
                Settings.VarType.String,
                "Grouping & Sorting",
                DB_DEFAULTS.trackerSortMode or "AUTO"
            )
            sortModeSetting:SetValueChangedCallback(function(_, val)
                if FQL.SetTrackerSortMode then
                    FQL:SetTrackerSortMode(val)
                else
                    FQL:RefreshObjectiveTracker()
                end
            end)
            local sortModeTooltip = table.concat({
                "|cffffffffAutomatic:|r Default zone grouping with Current Zone First support.",
                "|cffffffffGroup by Zone:|r Zones sorted alphabetically (A-Z), quests ordered by level inside each zone.",
                "|cffffffffGroup by Completion Status:|r Grouped into Complete and In Progress, ordered by level.",
                "|cffffffffList by Level:|r No headers, quests ordered by level (Low to High).",
                "|cffffffffList by Level (High to Low):|r No headers, quests ordered by level (High to Low).",
                "|cffffffffList Alphabetically:|r No headers, quests ordered A-Z by title.",
            }, "\n\n")
            local sortModeInit = Settings.CreateDropdownInitializer(
                sortModeSetting,
                GetTrackerSortModeOptions,
                sortModeTooltip
            )
            page:AddInitializer(sortModeInit)
            regSettings["trackerSortMode"] = sortModeSetting

            -- Tracker Checkboxes
            local function IsCurrentZoneFirstAvailable()
                local mode = (FQL.GetTrackerSortMode and FQL:GetTrackerSortMode()) or (shupazForeverQuestLogDB and shupazForeverQuestLogDB.trackerSortMode) or "AUTO"
                return mode == "AUTO" or mode == "ZONE"
            end

            local _, curZoneFirstInit = AddCheckbox(
                "trackerCurrentZoneFirst",
                "FQL_TRACKER_CURRENT_ZONE_FIRST",
                "Current Zone First",
                "Automatically places the zone you are currently standing in at the top of the Objective Tracker (available in Automatic and Group by Zone modes).",
                function() FQL:RefreshObjectiveTracker() end
            )
            if curZoneFirstInit then
                if curZoneFirstInit.SetParentInitializer then
                    pcall(curZoneFirstInit.SetParentInitializer, curZoneFirstInit, sortModeInit, IsCurrentZoneFirstAvailable)
                elseif curZoneFirstInit.AddModifyPredicate then
                    pcall(curZoneFirstInit.AddModifyPredicate, curZoneFirstInit, IsCurrentZoneFirstAvailable)
                end
            end

            AddCheckbox(
                "trackerShowZoneCount",
                "FQL_TRACKER_SHOW_ZONE_COUNT",
                "Show Zone Quest Count",
                "Displays the number of tracked quests next to each zone name in the Objective Tracker header bar.",
                function() FQL:RefreshObjectiveTracker() end
            )

            AddCheckbox(
                "autoTrackQuests",
                "FQL_AUTO_TRACK_QUESTS",
                "Auto-Track Accepted Quests",
                "Automatically adds newly accepted quests to the Objective Tracker.",
                nil
            )

            -- ========================================================
            -- Section 3: World Map Integration
            -- ========================================================
            if CreateSettingsListSectionHeaderInitializer then
                page:AddInitializer(CreateSettingsListSectionHeaderInitializer("World Map"))
            end

            AddCheckbox(
                "hideMapQuestLog",
                "FQL_HIDE_MAP_QUEST_LOG",
                "Remove Embedded Quest Log from Map",
                "Hides the default Quest Log panel attached to the World Map and redirects Quest Log keybindings (L) to the standalone window.",
                function()
                    SuppressMapQuestLog()
                    UpdateKeybindOverrides()
                end
            )

            local function RefreshBars()
                if FQL.RefreshStatusBars then
                    FQL:RefreshStatusBars()
                end
            end

            local function AttachParent(childInit, parentInit, predicateFn)
                if not childInit or not parentInit then return end
                if childInit.SetParentInitializer then
                    pcall(childInit.SetParentInitializer, childInit, parentInit, predicateFn)
                elseif childInit.AddModifyPredicate then
                    pcall(childInit.AddModifyPredicate, childInit, predicateFn)
                end
            end

            local function GetBarFontOptions()
                local container = Settings.CreateControlTextContainer()
                local fonts = FQL:GetTrackerFonts()
                for _, f in ipairs(fonts) do
                    container:Add(f.id, f.label)
                end
                return container:GetData()
            end

            local function GetBarOutlineOptions()
                local container = Settings.CreateControlTextContainer()
                container:Add("OUTLINE", "Outline")
                container:Add("THICKOUTLINE", "Thick Outline")
                container:Add("NONE", "None")
                return container:GetData()
            end

            local function AddInlineFormatRow(labelText, tokenHint, dbKey, defaultFmt, tooltipText, parentInit, predicateFn)
                if not CreateSettingsButtonInitializer then return end
                local leftIndent = parentInit and 36 or 16

                local labelInit = CreateSettingsButtonInitializer(
                    labelText .. "  |cff999999" .. tokenHint .. "|r",
                    "",
                    function() end,
                    tooltipText,
                    true
                )
                hooksecurefunc(labelInit, "InitFrame", function(_, frame)
                    if frame.Button then frame.Button:Hide() end
                    if frame.Text then
                        frame.Text:ClearAllPoints()
                        frame.Text:SetPoint("LEFT", frame, "LEFT", leftIndent, 0)
                        frame.Text:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
                    end
                end)
                if type(labelInit.Resetter) == "function" then
                    hooksecurefunc(labelInit, "Resetter", function(_, frame)
                        if frame.Button then frame.Button:Show() end
                    end)
                end
                page:AddInitializer(labelInit)
                AttachParent(labelInit, parentInit, predicateFn)

                local init = CreateSettingsButtonInitializer(
                    "",
                    "",
                    function() end,
                    tooltipText,
                    false
                )
                hooksecurefunc(init, "InitFrame", function(_, frame)
                    if frame.Button then frame.Button:Hide() end
                    if frame.Text then frame.Text:Hide() end
                    if not frame._fqlFormatEditBox then
                        local eb = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
                        eb:SetHeight(22)
                        eb:SetPoint("LEFT", frame, "LEFT", leftIndent + 4, 0)
                        eb:SetPoint("RIGHT", frame, "RIGHT", -20, 0)
                        eb:SetAutoFocus(false)
                        eb:SetMaxLetters(250)
                        eb:HookScript("OnHide", function(self)
                            self:Hide()
                            if frame.Button then frame.Button:Show() end
                            if frame.Text then frame.Text:Show() end
                        end)
                        frame._fqlFormatEditBox = eb
                    else
                        frame._fqlFormatEditBox:ClearAllPoints()
                        frame._fqlFormatEditBox:SetPoint("LEFT", frame, "LEFT", leftIndent + 4, 0)
                        frame._fqlFormatEditBox:SetPoint("RIGHT", frame, "RIGHT", -20, 0)
                    end
                    local eb = frame._fqlFormatEditBox
                    local enabled = not predicateFn or predicateFn()
                    eb:SetText((shupazForeverQuestLogDB and shupazForeverQuestLogDB[dbKey]) or defaultFmt)
                    eb:SetEnabled(enabled)
                    eb:SetAlpha(enabled and 1 or 0.45)
                    eb:SetScript("OnEnterPressed", function(self)
                        if shupazForeverQuestLogDB then
                            shupazForeverQuestLogDB[dbKey] = self:GetText()
                        end
                        self:ClearFocus()
                        RefreshBars()
                    end)
                    eb:SetScript("OnEditFocusLost", function(self)
                        if shupazForeverQuestLogDB then
                            shupazForeverQuestLogDB[dbKey] = self:GetText()
                        end
                        RefreshBars()
                    end)
                    eb:SetScript("OnEscapePressed", function(self)
                        self:SetText((shupazForeverQuestLogDB and shupazForeverQuestLogDB[dbKey]) or defaultFmt)
                        self:ClearFocus()
                    end)
                    eb:Show()
                end)
                if type(init.Resetter) == "function" then
                    hooksecurefunc(init, "Resetter", function(_, frame)
                        if frame._fqlFormatEditBox then frame._fqlFormatEditBox:Hide() end
                        if frame.Button then frame.Button:Show() end
                        if frame.Text then frame.Text:Show() end
                    end)
                end
                page:AddInitializer(init)
                AttachParent(init, parentInit, predicateFn)
            end

            -- ========================================================
            -- Section 4: Enhance XP and Reputation bars
            -- ========================================================
            if CreateSettingsListSectionHeaderInitializer then
                page:AddInitializer(CreateSettingsListSectionHeaderInitializer("Enhance XP and Reputation bars"))
            end

            local function IsExpBarEnabled()
                return not shupazForeverQuestLogDB or shupazForeverQuestLogDB.enhanceExpBar ~= false
            end

            local _, expMasterInit = AddCheckbox(
                "enhanceExpBar",
                "FQL_ENHANCE_EXP_BAR",
                "Enhance XP Bar",
                "Enables custom font, text formatting, and completed quest XP overlay on the XP bar. When disabled, the XP bar reverts to the default game bar.",
                RefreshBars
            )

            local xpFormatTooltip = table.concat({
                "Customize the text displayed on the XP bar. Type any text and insert {tokens} where live values should appear. Press Enter or click away to save, or Esc to cancel.",
                "|cffffd200Available Tokens:|r\n"
                    .. "|cffffffff{cur}|r - Current XP (e.g. 45,095)\n"
                    .. "|cffffffff{max}|r - Total XP for this level (e.g. 167,100)\n"
                    .. "|cffffffff{%}|r - Current XP percentage (e.g. 27.0%)\n"
                    .. "|cffffffff{need}|r - XP remaining to next level (e.g. 122,005)\n"
                    .. "|cffffffff{need%}|r - Remaining XP percentage (e.g. 73.0%)\n"
                    .. "|cffffffff{rested}|r - Remaining Rested XP (e.g. 12,000)\n"
                    .. "|cffffffff{rested%}|r - Rested XP as % of level (e.g. 7.2%)\n"
                    .. "|cffffffff{qxp}|r - Total XP from completed quests (e.g. 14,500)\n"
                    .. "|cffffffff{q%}|r - Projected % after quest turn-ins (or LEVEL UP!)\n"
                    .. "|cffffffff{lvl}|r - Your current character level",
                "|cffffd200Example:|r\nXP: {cur} / {max} ({%}) Need: {need} | Rested: {rested} | Quests: +{qxp} ({q%})",
            }, "\n\n")

            AddInlineFormatRow(
                "XP Format String",
                "{cur}, {max}, {%}, {need}, {need%}, {rested}, {rested%}, {qxp}, {q%}, {lvl}",
                "xpBarFormat",
                DB_DEFAULTS.xpBarFormat,
                xpFormatTooltip,
                expMasterInit,
                IsExpBarEnabled
            )

            local _, expAlwaysInit = AddCheckbox(
                "xpBarAlwaysShowText",
                "FQL_XP_BAR_ALWAYS_SHOW_TEXT",
                "Always Show XP Bar Text",
                "Keeps the XP bar text visible even when not hovering over the bar.",
                RefreshBars
            )
            AttachParent(expAlwaysInit, expMasterInit, IsExpBarEnabled)

            local xpSizeOptions = Settings.CreateSliderOptions(8, 24, 1)
            if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
                xpSizeOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
                    return string.format("%d px", math.floor(value + 0.5))
                end)
            end
            local xpSizeSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_XP_BAR_FONT_SIZE",
                "xpBarFontSize",
                shupazForeverQuestLogDB,
                Settings.VarType.Number,
                "XP Bar Font Size",
                DB_DEFAULTS.xpBarFontSize or 14
            )
            xpSizeSetting:SetValueChangedCallback(RefreshBars)
            local xpSizeInit = Settings.CreateSliderInitializer(xpSizeSetting, xpSizeOptions, "Sets the font size (in pixels) for the XP bar text.")
            page:AddInitializer(xpSizeInit)
            regSettings["xpBarFontSize"] = xpSizeSetting
            AttachParent(xpSizeInit, expMasterInit, IsExpBarEnabled)

            local xpFontSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_XP_BAR_FONT",
                "xpBarFont",
                shupazForeverQuestLogDB,
                Settings.VarType.String,
                "XP Bar Font",
                DB_DEFAULTS.xpBarFont or "DEFAULT"
            )
            xpFontSetting:SetValueChangedCallback(RefreshBars)
            local xpFontInit = Settings.CreateDropdownInitializer(xpFontSetting, GetBarFontOptions, "Changes the typeface used on the XP bar.")
            page:AddInitializer(xpFontInit)
            regSettings["xpBarFont"] = xpFontSetting
            AttachParent(xpFontInit, expMasterInit, IsExpBarEnabled)

            local xpOutlineSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_XP_BAR_OUTLINE",
                "xpBarFontOutline",
                shupazForeverQuestLogDB,
                Settings.VarType.String,
                "XP Bar Font Outline",
                DB_DEFAULTS.xpBarFontOutline or "OUTLINE"
            )
            xpOutlineSetting:SetValueChangedCallback(RefreshBars)
            local xpOutlineInit = Settings.CreateDropdownInitializer(xpOutlineSetting, GetBarOutlineOptions, "Adds an outline around XP bar text for better readability.")
            page:AddInitializer(xpOutlineInit)
            regSettings["xpBarFontOutline"] = xpOutlineSetting
            AttachParent(xpOutlineInit, expMasterInit, IsExpBarEnabled)

            local _, xpPreviewInit = AddCheckbox(
                "xpBarShowQuestPreview",
                "FQL_XP_BAR_SHOW_QUEST_PREVIEW",
                "Show Completed Quest XP Bar Overlay",
                "Draws a preview segment on the XP bar showing how much progress your completed quests will grant.",
                RefreshBars
            )
            AttachParent(xpPreviewInit, expMasterInit, IsExpBarEnabled)

            local function IsQuestPreviewEnabled()
                return IsExpBarEnabled() and (not shupazForeverQuestLogDB or shupazForeverQuestLogDB.xpBarShowQuestPreview ~= false)
            end

            if CreateSettingsButtonInitializer then
                local pickColorBtn = CreateSettingsButtonInitializer(
                    "Overlay Color & Opacity",
                    "Customize Color",
                    function()
                        if FQL.OpenQuestPreviewColorPicker then
                            FQL:OpenQuestPreviewColorPicker()
                        end
                    end,
                    "Opens the color picker to customize both the color and opacity of the completed quest XP overlay.",
                    true
                )
                page:AddInitializer(pickColorBtn)
                AttachParent(pickColorBtn, xpPreviewInit, IsQuestPreviewEnabled)
            end

            local function IsRepBarEnabled()
                return not shupazForeverQuestLogDB or shupazForeverQuestLogDB.enhanceRepBar ~= false
            end

            local _, repMasterInit = AddCheckbox(
                "enhanceRepBar",
                "FQL_ENHANCE_REP_BAR",
                "Enhance Reputation Bar",
                "Enables custom font and text formatting on the Reputation bar. When disabled, the Reputation bar reverts to the default game bar.",
                RefreshBars
            )

            local repFormatTooltip = table.concat({
                "Customize the text displayed on the Reputation bar. Type any text and insert {tokens} where live values should appear. Press Enter or click away to save, or Esc to cancel.",
                "|cffffd200Available Tokens:|r\n"
                    .. "|cffffffff{name}|r - Watched faction name (e.g. Timbermaw Hold)\n"
                    .. "|cffffffff{standing}|r - Current standing label (e.g. Honored)\n"
                    .. "|cffffffff{cur}|r - Current reputation in standing (e.g. 3,200)\n"
                    .. "|cffffffff{max}|r - Total reputation for standing (e.g. 12,000)\n"
                    .. "|cffffffff{%}|r - Current standing percentage (e.g. 26.7%)\n"
                    .. "|cffffffff{need}|r - Reputation needed for next standing (e.g. 8,800)\n"
                    .. "|cffffffff{need%}|r - Remaining standing percentage (e.g. 73.3%)",
                "|cffffd200Example:|r\n{name} ({standing}): {cur} / {max} ({%})  |  Need: {need}",
            }, "\n\n")

            AddInlineFormatRow(
                "Reputation Format String",
                "{name}, {standing}, {cur}, {max}, {%}, {need}, {need%}",
                "repBarFormat",
                DB_DEFAULTS.repBarFormat,
                repFormatTooltip,
                repMasterInit,
                IsRepBarEnabled
            )

            local _, repAlwaysInit = AddCheckbox(
                "repBarAlwaysShowText",
                "FQL_REP_BAR_ALWAYS_SHOW_TEXT",
                "Always Show Reputation Bar Text",
                "Keeps the Reputation bar text visible even when not hovering over the bar.",
                RefreshBars
            )
            AttachParent(repAlwaysInit, repMasterInit, IsRepBarEnabled)

            local repSizeOptions = Settings.CreateSliderOptions(8, 24, 1)
            if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
                repSizeOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
                    return string.format("%d px", math.floor(value + 0.5))
                end)
            end
            local repSizeSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_REP_BAR_FONT_SIZE",
                "repBarFontSize",
                shupazForeverQuestLogDB,
                Settings.VarType.Number,
                "Reputation Bar Font Size",
                DB_DEFAULTS.repBarFontSize or 14
            )
            repSizeSetting:SetValueChangedCallback(RefreshBars)
            local repSizeInit = Settings.CreateSliderInitializer(repSizeSetting, repSizeOptions, "Sets the font size (in pixels) for the Reputation bar text.")
            page:AddInitializer(repSizeInit)
            regSettings["repBarFontSize"] = repSizeSetting
            AttachParent(repSizeInit, repMasterInit, IsRepBarEnabled)

            local repFontSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_REP_BAR_FONT",
                "repBarFont",
                shupazForeverQuestLogDB,
                Settings.VarType.String,
                "Reputation Bar Font",
                DB_DEFAULTS.repBarFont or "DEFAULT"
            )
            repFontSetting:SetValueChangedCallback(RefreshBars)
            local repFontInit = Settings.CreateDropdownInitializer(repFontSetting, GetBarFontOptions, "Changes the typeface used on the Reputation bar.")
            page:AddInitializer(repFontInit)
            regSettings["repBarFont"] = repFontSetting
            AttachParent(repFontInit, repMasterInit, IsRepBarEnabled)

            local repOutlineSetting = Settings.RegisterAddOnSetting(
                page.category,
                "FQL_REP_BAR_OUTLINE",
                "repBarFontOutline",
                shupazForeverQuestLogDB,
                Settings.VarType.String,
                "Reputation Bar Font Outline",
                DB_DEFAULTS.repBarFontOutline or "OUTLINE"
            )
            repOutlineSetting:SetValueChangedCallback(RefreshBars)
            local repOutlineInit = Settings.CreateDropdownInitializer(repOutlineSetting, GetBarOutlineOptions, "Adds an outline around Reputation bar text for better readability.")
            page:AddInitializer(repOutlineInit)
            regSettings["repBarFontOutline"] = repOutlineSetting
            AttachParent(repOutlineInit, repMasterInit, IsRepBarEnabled)

            -- Register category with Blizzard Settings
            Settings.RegisterAddOnCategory(page.category)

            page.RefreshControls = function(self)
                self:Redisplay()
            end

            return page
        end)

        if success and result then
            self.optionsPanel = result
            return result
        else
            if shupazForeverQuestLogDB then
                shupazForeverQuestLogDB._lastOptionsError = tostring(result)
            end
            print("|cffff0000shupaz ForeverQuestLog Options Error:|r", tostring(result))
        end
    end

    -- 2. Legacy Fallback (InterfaceOptions_AddCategory)
    local panel = CreateFrame("Frame", "shupaz_ForeverQuestLogOptionsPanel")
    panel.name = "shupaz ForeverQuestLog"
    self.optionsPanel = panel

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Forever Quest Log")

    if InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
    return panel
end

function FQL:OpenOptions()
    if InCombatLockdown and InCombatLockdown() then
        print("|cffffd200shupaz ForeverQuestLog:|r Cannot open Settings while in combat.")
        return
    end
    if not self.settingsCategory then
        self:CreateOptionsPanel()
    end
    if Settings and Settings.OpenToCategory and self.settingsCategory then
        local catID = self.settingsCategory.GetID and self.settingsCategory:GetID() or self.settingsCategory.ID
        pcall(Settings.OpenToCategory, catID)
    elseif InterfaceOptionsFrame_OpenToCategory and self.optionsPanel then
        InterfaceOptionsFrame_OpenToCategory(self.optionsPanel)
    end
end

function FQL:ResetToDefaults()
    if not shupazForeverQuestLogDB then return end

    local defaults = DB_DEFAULTS or {}
    for k, v in pairs(defaults) do
        shupazForeverQuestLogDB[k] = v
    end
    shupazForeverQuestLogDB.pos = nil
    shupazForeverQuestLogDB.useDefaultPosition = true

    if self.registeredSettings then
        for k, s in pairs(self.registeredSettings) do
            if defaults[k] ~= nil and s.SetValue then
                pcall(s.SetValue, s, defaults[k])
            end
        end
    end

    if self.SetScale then self:SetScale(defaults.scale or 1.0) end
    if self.SetQuestLogFontScale then self:SetQuestLogFontScale(defaults.questLogFontScale or 1.0) end
    if self.SetTrackerScale then self:SetTrackerScale(defaults.trackerScale or 1.0) end
    if self.SetTrackerFontScale then self:SetTrackerFontScale(defaults.trackerFontScale or 1.0) end
    if self.SetTrackerFont then self:SetTrackerFont(defaults.trackerFont or "DEFAULT") end
    if self.SetTrackerSortMode then self:SetTrackerSortMode(defaults.trackerSortMode or "AUTO") end
    if self.SetWowheadBarPosition then self:SetWowheadBarPosition(defaults.wowheadBarPosition or "HIDE") end

    SuppressMapQuestLog()
    UpdateKeybindOverrides()

    if self.RestorePosition then self:RestorePosition() end
    if self.Refresh then self:Refresh() end
    if self.RefreshObjectiveTracker then self:RefreshObjectiveTracker() end
    if self.RefreshStatusBars then self:RefreshStatusBars() end

    if self.optionsPanel and self.optionsPanel.Redisplay then
        self.optionsPanel:Redisplay()
    end

    print("|cffffd200shupaz ForeverQuestLog:|r Settings have been reset to defaults.")
end
