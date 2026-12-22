local ADDON_NAME, FQL = ...

local SafeNum                = FQL.SafeNum
local SafeStr                = FQL.SafeStr
local DB_DEFAULTS            = FQL.DB_DEFAULTS
local SetBackdrop            = FQL.SetBackdrop
local PlayClickSound         = FQL.PlayClickSound
local SuppressMapQuestLog    = FQL.SuppressMapQuestLog
local UpdateKeybindOverrides = FQL.UpdateKeybindOverrides

local MIN_SCALE              = FQL.MIN_SCALE or 0.6
local MAX_SCALE              = FQL.MAX_SCALE or 1.6

-- ============================================================
-- Pure Addon-Owned Canvas Options Panel (Zero SettingsList /
-- RegisterAddOnSetting / Blizzard Template Taint)
--
-- Registers a lightweight empty Canvas frame at PLAYER_LOGIN
-- and builds all controls lazily on first OnShow using pure
-- addon-owned frames so Blizzard's Settings / EventRegistry /
-- ActionBar execution paths are never touched.
-- ============================================================

local LABEL_COLUMN_X = 20
local CONTROL_COLUMN_X = 320
local ROW_HEIGHT = 32
local INDENT_PX = 22

local function HasAtlas(name)
    return name and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

local function FirstAtlas(names)
    for _, name in ipairs(names) do
        if HasAtlas(name) then
            return name
        end
    end
    return nil
end

local function ShowControlTooltip(owner, title, body)
    if not GameTooltip or (not title and not body) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if title then
        GameTooltip:SetText(title, 1, 0.82, 0, 1, true)
    end
    if body and body ~= "" then
        GameTooltip:AddLine(body, 1, 1, 1, true)
    end
    GameTooltip:Show()
end

local function HideControlTooltip()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

local function CreateHoverRow(parent, height, tooltipTitle, tooltipBody)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(height or ROW_HEIGHT)
    row:EnableMouse(true)

    local hl = row:CreateTexture(nil, "BACKGROUND")
    hl:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -1)
    hl:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -6, 1)
    hl:SetColorTexture(1, 0.86, 0.42, 0.08)
    hl:Hide()
    row.hl = hl

    row:SetScript("OnEnter", function(self)
        self.hl:Show()
        if tooltipTitle or tooltipBody then
            ShowControlTooltip(self, tooltipTitle, tooltipBody)
        end
    end)
    row:SetScript("OnLeave", function(self)
        self.hl:Hide()
        HideControlTooltip()
    end)

    return row
end

-- Shared scrollable dropdown popover (100% addon-owned)
local dropdownCatcher
local dropdownPopup

local function CloseOptionsDropdown()
    if dropdownPopup then dropdownPopup:Hide() end
    if dropdownCatcher then dropdownCatcher:Hide() end
end

local function EnsureOptionsDropdown()
    if dropdownPopup then return dropdownPopup end

    dropdownCatcher = CreateFrame("Button", nil, UIParent)
    dropdownCatcher:SetAllPoints(UIParent)
    dropdownCatcher:SetFrameStrata("FULLSCREEN_DIALOG")
    dropdownCatcher:SetFrameLevel(90)
    dropdownCatcher:EnableMouse(true)
    dropdownCatcher:SetScript("OnClick", CloseOptionsDropdown)
    dropdownCatcher:Hide()

    local pop = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    pop:SetFrameStrata("FULLSCREEN_DIALOG")
    pop:SetFrameLevel(95)
    pop:SetToplevel(true)
    pop:SetClampedToScreen(true)
    pop:EnableMouse(true)
    pop:EnableMouseWheel(true)
    SetBackdrop(pop, "Interface\\Buttons\\WHITE8X8", "Interface\\Tooltips\\UI-Tooltip-Border", 12, 3)
    pop:SetBackdropColor(0.055, 0.055, 0.065, 0.97)
    pop:SetBackdropBorderColor(0.58, 0.48, 0.28, 1)
    pop.rows = {}
    pop.scrollOffset = 0
    pop.maxVisible = 10
    pop.options = {}
    pop:Hide()

    local checkAtlas = FirstAtlas({ "checkmark-minimal", "common-dropdown-ticks" })

    local function RenderPopupRows()
        local opts = pop.options or {}
        local total = #opts
        local maxVis = pop.maxVisible
        local maxOff = math.max(0, total - maxVis)
        if pop.scrollOffset < 0 then pop.scrollOffset = 0 end
        if pop.scrollOffset > maxOff then pop.scrollOffset = maxOff end

        local shownCount = math.min(total, maxVis)
        for i = 1, shownCount do
            local idx = pop.scrollOffset + i
            local opt = opts[idx]
            local btn = pop.rows[i]
            if not btn then
                btn = CreateFrame("Button", nil, pop)
                btn:SetHeight(24)
                local hl = btn:CreateTexture(nil, "HIGHLIGHT")
                hl:SetAllPoints()
                hl:SetColorTexture(1.0, 0.85, 0.35, 0.20)
                btn.check = btn:CreateTexture(nil, "ARTWORK")
                btn.check:SetSize(14, 14)
                btn.check:SetPoint("LEFT", 7, 0)
                if checkAtlas then
                    btn.check:SetAtlas(checkAtlas, false)
                else
                    btn.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
                end
                btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                btn.text:SetPoint("LEFT", 26, 0)
                btn.text:SetPoint("RIGHT", -8, 0)
                btn.text:SetJustifyH("LEFT")
                btn.text:SetWordWrap(false)
                pop.rows[i] = btn
            end
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", pop, "TOPLEFT", 5, -6 - (i - 1) * 24)
            btn:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -5, -6 - (i - 1) * 24)
            btn.text:SetText(opt.label or tostring(opt.value))
            local isCur = (opt.value == pop.currentValue)
            btn.check:SetShown(isCur)
            if isCur then
                btn.text:SetTextColor(1.0, 0.85, 0.25)
            else
                btn.text:SetTextColor(0.92, 0.90, 0.86)
            end
            btn:SetScript("OnClick", function()
                PlayClickSound()
                local cb = pop.onSelect
                CloseOptionsDropdown()
                if cb then cb(opt.value) end
            end)
            btn:Show()
        end
        for i = shownCount + 1, #pop.rows do
            pop.rows[i]:Hide()
        end

        if pop.scrollHint then
            if total > maxVis then
                pop.scrollHint:SetFormattedText("Scroll: %d-%d of %d", pop.scrollOffset + 1, math.min(total, pop.scrollOffset + shownCount), total)
                pop.scrollHint:Show()
            else
                pop.scrollHint:Hide()
            end
        end
    end

    pop.scrollHint = pop:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    pop.scrollHint:SetPoint("BOTTOM", pop, "BOTTOM", 0, 5)
    pop.scrollHint:Hide()

    pop:SetScript("OnMouseWheel", function(_, delta)
        if delta > 0 then
            pop.scrollOffset = pop.scrollOffset - 2
        else
            pop.scrollOffset = pop.scrollOffset + 2
        end
        RenderPopupRows()
    end)

    pop.RenderPopupRows = RenderPopupRows
    dropdownPopup = pop
    return pop
end

local function OpenOptionsDropdown(anchor, options, currentValue, onSelect)
    local pop = EnsureOptionsDropdown()
    if pop:IsShown() and pop.anchor == anchor then
        CloseOptionsDropdown()
        return
    end
    pop.anchor = anchor
    pop.options = options or {}
    pop.currentValue = currentValue
    pop.onSelect = onSelect
    pop.scrollOffset = 0

    for i, opt in ipairs(pop.options) do
        if opt.value == currentValue then
            if i > pop.maxVisible then
                pop.scrollOffset = i - pop.maxVisible
            end
            break
        end
    end

    local total = #pop.options
    local shown = math.min(total, pop.maxVisible)
    local extraH = (total > pop.maxVisible) and 18 or 0
    local w = math.max(220, (anchor:GetWidth() or 220))
    pop:SetSize(w, (shown * 24) + 12 + extraH)
    pop:ClearAllPoints()
    pop:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    pop.RenderPopupRows()

    dropdownCatcher:Show()
    pop:Show()
end

-- Native MinimalScrollBar via ScrollUtil (with stuck-proof fallback scrollbar)
local function CreateModernScrollbar(panel, scrollFrame)
    if _G.ScrollUtil and type(_G.ScrollUtil.InitScrollFrameWithScrollBar) == "function" then
        local okSB, nativeSB = pcall(CreateFrame, "EventFrame", nil, panel, "MinimalScrollBar")
        if okSB and nativeSB then
            nativeSB:SetPoint("TOPLEFT", scrollFrame, "TOPRIGHT", 8, -2)
            nativeSB:SetPoint("BOTTOMLEFT", scrollFrame, "BOTTOMRIGHT", 8, 2)
            local okInit = pcall(_G.ScrollUtil.InitScrollFrameWithScrollBar, scrollFrame, nativeSB)
            if okInit then
                if nativeSB.SetHideIfUnscrollable then
                    pcall(nativeSB.SetHideIfUnscrollable, nativeSB, true)
                end
                scrollFrame:HookScript("OnVerticalScroll", function()
                    CloseOptionsDropdown()
                end)
                nativeSB._isNativeScrollUtil = true
                nativeSB.UpdateScrollbar = function()
                    if scrollFrame.UpdateScrollChildRect then
                        pcall(scrollFrame.UpdateScrollChildRect, scrollFrame)
                    end
                    if nativeSB.Update then
                        pcall(nativeSB.Update, nativeSB)
                    end
                end
                return nativeSB
            else
                nativeSB:Hide()
            end
        end
    end

    local sb = CreateFrame("Frame", nil, panel)
    sb:SetWidth(16)
    sb:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -56)
    sb:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 14)

    local upBtn = CreateFrame("Button", nil, sb)
    upBtn:SetSize(16, 16)
    upBtn:SetPoint("TOP", sb, "TOP", 0, 0)
    upBtn:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up")
    upBtn:SetPushedTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Down")
    upBtn:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Highlight", "ADD")

    local downBtn = CreateFrame("Button", nil, sb)
    downBtn:SetSize(16, 16)
    downBtn:SetPoint("BOTTOM", sb, "BOTTOM", 0, 0)
    downBtn:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
    downBtn:SetPushedTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Down")
    downBtn:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Highlight", "ADD")

    local track = CreateFrame("Button", nil, sb)
    track:SetPoint("TOP", upBtn, "BOTTOM", 0, -4)
    track:SetPoint("BOTTOM", downBtn, "TOP", 0, 4)
    track:SetWidth(12)

    local trackBg = track:CreateTexture(nil, "BACKGROUND")
    trackBg:SetWidth(6)
    trackBg:SetPoint("TOP", track, "TOP", 0, 0)
    trackBg:SetPoint("BOTTOM", track, "BOTTOM", 0, 0)
    trackBg:SetColorTexture(0.06, 0.055, 0.05, 0.72)

    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(10)
    thumb:SetHeight(48)
    thumb:SetPoint("TOP", track, "TOP", 0, 0)
    thumb:EnableMouse(true)

    local fill = thumb:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, 0)
    fill:SetPoint("BOTTOMRIGHT", -1, 0)
    fill:SetColorTexture(0.62, 0.50, 0.26, 0.88)
    thumb.fill = fill

    local function SetThumbHighlight(bright)
        if bright then
            thumb.fill:SetColorTexture(0.86, 0.72, 0.36, 1.0)
        else
            thumb.fill:SetColorTexture(0.62, 0.50, 0.26, 0.88)
        end
    end

    local function StopDragging(btn)
        btn._dragging = false
        btn:SetScript("OnUpdate", nil)
        if not btn:IsMouseOver() then
            SetThumbHighlight(false)
        end
    end

    thumb:SetScript("OnEnter", function() SetThumbHighlight(true) end)
    thumb:SetScript("OnLeave", function()
        if not thumb._dragging then SetThumbHighlight(false) end
    end)
    thumb:SetScript("OnHide", StopDragging)

    local function GetMaxScroll()
        local child = scrollFrame:GetScrollChild()
        local childH = (child and SafeNum(child:GetHeight())) or 0
        local viewH = SafeNum(scrollFrame:GetHeight()) or 1
        return math.max(0, childH - viewH)
    end

    local function UpdateScrollbar()
        local maxScroll = GetMaxScroll()
        local cur = SafeNum(scrollFrame:GetVerticalScroll()) or 0
        if cur < 0 then cur = 0 end
        if cur > maxScroll then cur = maxScroll end
        if math.abs(cur - (SafeNum(scrollFrame:GetVerticalScroll()) or 0)) > 0.5 then
            scrollFrame:SetVerticalScroll(cur)
        end

        if maxScroll <= 1 then
            sb:Hide()
            return
        end
        sb:Show()

        local viewH = SafeNum(scrollFrame:GetHeight()) or 1
        local totalH = viewH + maxScroll
        local trackH = math.max(32, SafeNum(track:GetHeight()) or 200)
        local thumbH = math.max(30, math.min(trackH - 4, math.floor(trackH * (viewH / totalH))))
        local maxOffset = math.max(0, trackH - thumbH)
        local ratio = (maxScroll > 0) and (cur / maxScroll) or 0
        local offset = math.floor(maxOffset * ratio + 0.5)

        thumb:SetHeight(thumbH)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -offset)
        thumb._maxOffset = maxOffset
        thumb._offset = offset

        upBtn:SetAlpha(cur <= 0.5 and 0.35 or 1.0)
        downBtn:SetAlpha(cur >= (maxScroll - 0.5) and 0.35 or 1.0)
    end

    local function ScrollBy(deltaPx)
        local maxScroll = GetMaxScroll()
        if maxScroll <= 0 then return end
        local cur = SafeNum(scrollFrame:GetVerticalScroll()) or 0
        local nextVal = math.max(0, math.min(maxScroll, cur + deltaPx))
        scrollFrame:SetVerticalScroll(nextVal)
        CloseOptionsDropdown()
        UpdateScrollbar()
    end

    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript("OnMouseWheel", function(_, delta)
        ScrollBy((delta > 0) and -42 or 42)
    end)
    scrollFrame:SetScript("OnScrollRangeChanged", UpdateScrollbar)

    upBtn:SetScript("OnClick", function() ScrollBy(-42) end)
    downBtn:SetScript("OnClick", function() ScrollBy(42) end)

    track:SetScript("OnClick", function()
        local maxScroll = GetMaxScroll()
        if maxScroll <= 0 then return end
        local _, cy = GetCursorPosition()
        local scale = track:GetEffectiveScale() or 1
        cy = cy / scale
        local topY = SafeNum(track:GetTop()) or 0
        local trackH = math.max(1, SafeNum(track:GetHeight()) or 1)
        local thumbH = SafeNum(thumb:GetHeight()) or 30
        local maxOff = math.max(1, trackH - thumbH)
        local clickOff = math.max(0, math.min(maxOff, (topY - cy) - (thumbH * 0.5)))
        scrollFrame:SetVerticalScroll((clickOff / maxOff) * maxScroll)
        CloseOptionsDropdown()
        UpdateScrollbar()
    end)

    thumb:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        self._dragging = true
        SetThumbHighlight(true)
        local _, cy = GetCursorPosition()
        local scale = self:GetEffectiveScale() or 1
        self._dragStartY = cy / scale
        self._dragStartOffset = self._offset or 0
        self:SetScript("OnUpdate", function(btn)
            if not btn._dragging or (IsMouseButtonDown and not IsMouseButtonDown("LeftButton")) then
                StopDragging(btn)
                return
            end
            local maxScroll = GetMaxScroll()
            local maxOff = btn._maxOffset or 0
            if maxScroll <= 0 or maxOff <= 0 then return end
            local _, curY = GetCursorPosition()
            local sc = btn:GetEffectiveScale() or 1
            local dy = (btn._dragStartY or 0) - (curY / sc)
            local newOff = math.max(0, math.min(maxOff, (btn._dragStartOffset or 0) + dy))
            scrollFrame:SetVerticalScroll((newOff / maxOff) * maxScroll)
            UpdateScrollbar()
        end)
    end)

    thumb:SetScript("OnMouseUp", StopDragging)

    sb.UpdateScrollbar = UpdateScrollbar
    return sb
end

local function BuildOptionsContent(panel)
    if panel._built then return end
    panel._built = true

    -- Header Bar (matches Dragonflight / TWW Settings header)
    local header = CreateFrame("Frame", nil, panel)
    header:SetHeight(44)
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -8)
    header:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -8)

    local headerTitle = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge")
    headerTitle:SetPoint("LEFT", header, "LEFT", 6, 2)
    headerTitle:SetText("shupaz ForeverQuestLog")

    local defBtn = CreateFrame("Button", nil, header, "UIPanelButtonTemplate")
    defBtn:SetSize(96, 22)
    defBtn:SetPoint("RIGHT", header, "RIGHT", -4, 2)
    defBtn:SetText(_G.DEFAULTS or "Defaults")
    defBtn:SetScript("OnClick", function()
        PlayClickSound()
        CloseOptionsDropdown()
        FQL:ResetToDefaults()
    end)
    defBtn:SetScript("OnEnter", function(btn)
        ShowControlTooltip(
            btn,
            _G.DEFAULTS or "Defaults",
            "Reset all shupaz ForeverQuestLog options and window positions back to their default values."
        )
    end)
    defBtn:SetScript("OnLeave", HideControlTooltip)

    local headerDivider = header:CreateTexture(nil, "ARTWORK")
    headerDivider:SetHeight(1)
    headerDivider:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 1)
    headerDivider:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 1)
    headerDivider:SetColorTexture(0.55, 0.45, 0.25, 0.55)

    -- ScrollFrame + modern thin scrollbar (zero UIPanelScrollFrameTemplate chrome)
    local scrollFrame = CreateFrame("ScrollFrame", "shupaz_ForeverQuestLogOptionsScroll", panel)
    scrollFrame:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    scrollFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -32, 12)
    panel.scrollFrame = scrollFrame

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetSize(600, 1)
    scrollFrame:SetScrollChild(content)
    panel.content = content

    local scrollBar = CreateModernScrollbar(panel, scrollFrame)
    panel.scrollBar = scrollBar

    scrollFrame:HookScript("OnSizeChanged", function(_, w)
        if w and w > 100 then
            content:SetWidth(w - 4)
        end
        if scrollBar and scrollBar.UpdateScrollbar then
            scrollBar.UpdateScrollbar()
        end
    end)

    local useMinimalSliderTrack = HasAtlas("Minimal_SliderBar_Left")
        and HasAtlas("Minimal_SliderBar_Middle")
        and HasAtlas("Minimal_SliderBar_Right")
    local sliderThumbAtlas = FirstAtlas({ "Minimal_SliderBar_Button" })
    local sliderBackAtlas = FirstAtlas({ "Minimal_SliderBar_Button_Left", "Minimal_SliderBar_Stepper_Back" })
    local sliderFwdAtlas = FirstAtlas({ "Minimal_SliderBar_Button_Right", "Minimal_SliderBar_Stepper_Forward" })

    local refreshers = {}
    local y = 6

    local function RefreshAllControls()
        for _, fn in ipairs(refreshers) do
            pcall(fn)
        end
        if scrollBar and scrollBar.UpdateScrollbar then
            scrollBar.UpdateScrollbar()
        end
    end

    local function AddSectionHeader(text)
        if y > 10 then
            y = y + 16
        end
        local row = CreateFrame("Frame", nil, content)
        row:SetHeight(28)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)

        local title = row:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("LEFT", row, "LEFT", 12, 1)
        title:SetText(text)
        title:SetTextColor(1.0, 0.82, 0.18)

        local sep = row:CreateTexture(nil, "ARTWORK")
        sep:SetHeight(1)
        sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 12, 1)
        sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -12, 1)
        sep:SetColorTexture(0.65, 0.52, 0.24, 0.35)

        y = y + 32
    end

    local function AddCheckbox(key, label, tooltip, callback, indent, predicateFn)
        local row = CreateHoverRow(content, ROW_HEIGHT, label, tooltip)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)

        local leftX = LABEL_COLUMN_X + (indent and INDENT_PX or 0)
        local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetPoint("LEFT", row, "LEFT", leftX, 0)
        lbl:SetPoint("RIGHT", row, "LEFT", CONTROL_COLUMN_X - 14, 0)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)
        lbl:SetText(label)

        -- Prefer Blizzard's standalone CheckButton templates (zero Settings registry calls)
        local cb
        for _, tpl in ipairs({ "SettingsCheckboxTemplate", "SettingsCheckBoxTemplate" }) do
            local okNative, nativeCB = pcall(CreateFrame, "CheckButton", nil, row, tpl)
            if okNative and nativeCB then
                cb = nativeCB
                cb:SetPoint("LEFT", row, "LEFT", CONTROL_COLUMN_X, 0)
                break
            end
        end
        if not cb then
            cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
            cb:SetSize(28, 28)
            cb:SetPoint("LEFT", row, "LEFT", CONTROL_COLUMN_X - 2, 0)
        end

        local function Refresh()
            local enabled = (not predicateFn) or predicateFn()
            local db = shupazForeverQuestLogDB or {}
            local checked
            if db[key] ~= nil then
                checked = (db[key] == true)
            else
                checked = (DB_DEFAULTS[key] == true)
            end
            cb:SetChecked(checked)
            cb:SetEnabled(enabled)
            cb:SetAlpha(enabled and 1.0 or 0.45)
            if enabled then
                lbl:SetTextColor(1.0, 0.82, 0.0)
            else
                lbl:SetTextColor(0.50, 0.50, 0.50)
            end
        end

        cb:SetScript("OnClick", function(self)
            if predicateFn and not predicateFn() then
                Refresh()
                return
            end
            PlayClickSound()
            CloseOptionsDropdown()
            shupazForeverQuestLogDB = shupazForeverQuestLogDB or {}
            local newVal = (self:GetChecked() == true)
            shupazForeverQuestLogDB[key] = newVal
            RefreshAllControls()
            if callback then callback(newVal) end
        end)
        cb:SetScript("OnEnter", function(self)
            row.hl:Show()
            ShowControlTooltip(self, label, tooltip)
        end)
        cb:SetScript("OnLeave", function()
            row.hl:Hide()
            HideControlTooltip()
        end)

        refreshers[#refreshers + 1] = Refresh
        y = y + ROW_HEIGHT
        return row
    end

    local function AddSlider(key, label, minVal, maxVal, step, formatFn, tooltip, callback, indent, predicateFn)
        local row = CreateHoverRow(content, ROW_HEIGHT + 2, label, tooltip)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)

        local leftX = LABEL_COLUMN_X + (indent and INDENT_PX or 0)
        local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetPoint("LEFT", row, "LEFT", leftX, 0)
        lbl:SetPoint("RIGHT", row, "LEFT", CONTROL_COLUMN_X - 14, 0)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)
        lbl:SetText(label)

        local syncing = false

        local function SnapValue(v)
            v = tonumber(v) or DB_DEFAULTS[key] or minVal
            v = math.max(minVal, math.min(maxVal, v))
            local snapped = minVal + math.floor(((v - minVal) / step) + 0.5) * step
            snapped = math.floor(snapped * 1000 + 0.5) / 1000
            return math.max(minVal, math.min(maxVal, snapped))
        end

        local function CommitValue(v, valTextObj)
            local snapped = SnapValue(v)
            shupazForeverQuestLogDB = shupazForeverQuestLogDB or {}
            local prev = shupazForeverQuestLogDB[key]
            shupazForeverQuestLogDB[key] = snapped
            if valTextObj then
                valTextObj:SetText(formatFn(snapped))
            end
            if prev ~= snapped and callback then
                callback(snapped)
            end
        end

        -- Prefer Blizzard's standalone local MinimalSliderWithSteppersTemplate widget (zero
        -- Settings/EventRegistry global registration, 100% native Dragonflight/TWW slider look),
        -- falling back to our pure addon slider if unavailable.
        local nativeSlider = nil
        if _G.MinimalSliderWithSteppersMixin and _G.MinimalSliderWithSteppersMixin.Label and _G.MinimalSliderWithSteppersMixin.Event then
            local okS, s = pcall(CreateFrame, "Frame", nil, row, "MinimalSliderWithSteppersTemplate")
            if okS and s and type(s.Init) == "function" and type(s.RegisterCallback) == "function" then
                nativeSlider = s
            end
        end

        if nativeSlider then
            nativeSlider:SetWidth(216)
            nativeSlider:SetPoint("LEFT", row, "LEFT", CONTROL_COLUMN_X, 0)

            local steps = math.max(1, math.floor(((maxVal - minVal) / step) + 0.5))
            local db0 = shupazForeverQuestLogDB or {}
            local cur0 = SnapValue(db0[key] ~= nil and db0[key] or DB_DEFAULTS[key])
            local formatters = {
                [_G.MinimalSliderWithSteppersMixin.Label.Right] = function(val)
                    return formatFn(SnapValue(val))
                end,
            }
            syncing = true
            nativeSlider:Init(cur0, minVal, maxVal, steps, formatters)
            syncing = false

            nativeSlider:RegisterCallback(_G.MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
                if syncing then return end
                if predicateFn and not predicateFn() then return end
                CommitValue(value, nil)
            end, row)

            local function Refresh()
                local enabled = (not predicateFn) or predicateFn()
                local db = shupazForeverQuestLogDB or {}
                local cur = SnapValue(db[key] ~= nil and db[key] or DB_DEFAULTS[key])
                syncing = true
                if nativeSlider.SetValue then
                    nativeSlider:SetValue(cur)
                end
                syncing = false
                if nativeSlider.SetEnabled then
                    nativeSlider:SetEnabled(enabled)
                end
                nativeSlider:SetAlpha(enabled and 1.0 or 0.45)
                if enabled then
                    lbl:SetTextColor(1.0, 0.82, 0.0)
                else
                    lbl:SetTextColor(0.50, 0.50, 0.50)
                end
            end

            for _, ctrl in ipairs({ nativeSlider, nativeSlider.Slider, nativeSlider.Back, nativeSlider.Forward }) do
                if ctrl and ctrl.HookScript then
                    ctrl:HookScript("OnEnter", function(self)
                        row.hl:Show()
                        ShowControlTooltip(self, label, tooltip)
                    end)
                    ctrl:HookScript("OnLeave", function()
                        row.hl:Hide()
                        HideControlTooltip()
                    end)
                end
            end

            refreshers[#refreshers + 1] = Refresh
            y = y + ROW_HEIGHT + 2
            return row
        end

        local minusBtn = CreateFrame("Button", nil, row)
        minusBtn:SetPoint("LEFT", row, "LEFT", CONTROL_COLUMN_X, 0)
        if sliderBackAtlas then
            minusBtn:SetSize(14, 20)
            local nt = minusBtn:CreateTexture(nil, "ARTWORK")
            nt:SetAllPoints()
            nt:SetAtlas(sliderBackAtlas, false)
            local hl = minusBtn:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetAtlas(sliderBackAtlas, false)
            hl:SetBlendMode("ADD")
            hl:SetAlpha(0.55)
        else
            minusBtn:SetSize(20, 20)
            minusBtn:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
            minusBtn:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down")
            minusBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        end

        local slider = CreateFrame("Slider", nil, row)
        slider:SetSize(176, 20)
        slider:SetPoint("LEFT", minusBtn, "RIGHT", 6, 0)
        slider:SetOrientation("HORIZONTAL")
        slider:SetMinMaxValues(minVal, maxVal)
        slider:SetValueStep(step)
        if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end

        if useMinimalSliderTrack then
            local tLeft = slider:CreateTexture(nil, "BACKGROUND")
            tLeft:SetSize(8, 10)
            tLeft:SetPoint("LEFT", slider, "LEFT", 0, 0)
            tLeft:SetAtlas("Minimal_SliderBar_Left", false)

            local tRight = slider:CreateTexture(nil, "BACKGROUND")
            tRight:SetSize(8, 10)
            tRight:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
            tRight:SetAtlas("Minimal_SliderBar_Right", false)

            local tMid = slider:CreateTexture(nil, "BACKGROUND")
            tMid:SetHeight(10)
            tMid:SetPoint("LEFT", tLeft, "RIGHT", 0, 0)
            tMid:SetPoint("RIGHT", tRight, "LEFT", 0, 0)
            tMid:SetAtlas("Minimal_SliderBar_Middle", false)
        else
            local railBorder = slider:CreateTexture(nil, "BACKGROUND")
            railBorder:SetHeight(8)
            railBorder:SetPoint("LEFT", slider, "LEFT", 0, 0)
            railBorder:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
            railBorder:SetColorTexture(0.45, 0.38, 0.24, 0.85)

            local railFill = slider:CreateTexture(nil, "BORDER")
            railFill:SetHeight(4)
            railFill:SetPoint("LEFT", slider, "LEFT", 2, 0)
            railFill:SetPoint("RIGHT", slider, "RIGHT", -2, 0)
            railFill:SetColorTexture(0.06, 0.055, 0.05, 0.95)
        end

        local thumb = slider:CreateTexture(nil, "OVERLAY")
        if sliderThumbAtlas then
            thumb:SetSize(16, 22)
            thumb:SetAtlas(sliderThumbAtlas, false)
        else
            thumb:SetSize(24, 24)
            thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        end
        slider:SetThumbTexture(thumb)

        local plusBtn = CreateFrame("Button", nil, row)
        plusBtn:SetPoint("LEFT", slider, "RIGHT", 6, 0)
        if sliderFwdAtlas then
            plusBtn:SetSize(14, 20)
            local nt = plusBtn:CreateTexture(nil, "ARTWORK")
            nt:SetAllPoints()
            nt:SetAtlas(sliderFwdAtlas, false)
            local hl = plusBtn:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetAtlas(sliderFwdAtlas, false)
            hl:SetBlendMode("ADD")
            hl:SetAlpha(0.55)
        else
            plusBtn:SetSize(20, 20)
            plusBtn:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
            plusBtn:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down")
            plusBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        end

        local valText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        valText:SetPoint("LEFT", plusBtn, "RIGHT", 10, 0)
        valText:SetJustifyH("LEFT")

        local function Refresh()
            local enabled = (not predicateFn) or predicateFn()
            local db = shupazForeverQuestLogDB or {}
            local cur = SnapValue(db[key] ~= nil and db[key] or DB_DEFAULTS[key])
            syncing = true
            slider:SetValue(cur)
            syncing = false
            valText:SetText(formatFn(cur))
            slider:SetEnabled(enabled)
            minusBtn:SetEnabled(enabled)
            plusBtn:SetEnabled(enabled)
            local a = enabled and 1.0 or 0.40
            slider:SetAlpha(a)
            minusBtn:SetAlpha(a)
            plusBtn:SetAlpha(a)
            valText:SetAlpha(a)
            if enabled then
                lbl:SetTextColor(1.0, 0.82, 0.0)
            else
                lbl:SetTextColor(0.50, 0.50, 0.50)
            end
        end

        slider:SetScript("OnValueChanged", function(_, value)
            if syncing then return end
            if predicateFn and not predicateFn() then return end
            CommitValue(value, valText)
        end)
        minusBtn:SetScript("OnClick", function()
            if predicateFn and not predicateFn() then return end
            PlayClickSound()
            local cur = SnapValue(slider:GetValue())
            local nextVal = SnapValue(cur - step)
            syncing = true
            slider:SetValue(nextVal)
            syncing = false
            CommitValue(nextVal, valText)
        end)
        plusBtn:SetScript("OnClick", function()
            if predicateFn and not predicateFn() then return end
            PlayClickSound()
            local cur = SnapValue(slider:GetValue())
            local nextVal = SnapValue(cur + step)
            syncing = true
            slider:SetValue(nextVal)
            syncing = false
            CommitValue(nextVal, valText)
        end)

        for _, ctrl in ipairs({ slider, minusBtn, plusBtn }) do
            ctrl:SetScript("OnEnter", function(self)
                row.hl:Show()
                ShowControlTooltip(self, label, tooltip)
            end)
            ctrl:SetScript("OnLeave", function()
                row.hl:Hide()
                HideControlTooltip()
            end)
        end

        refreshers[#refreshers + 1] = Refresh
        y = y + ROW_HEIGHT + 2
        return row
    end

    local function AddDropdown(key, label, getOptionsFn, tooltip, callback, indent, predicateFn)
        local row = CreateHoverRow(content, ROW_HEIGHT + 2, label, tooltip)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)

        local leftX = LABEL_COLUMN_X + (indent and INDENT_PX or 0)
        local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetPoint("LEFT", row, "LEFT", leftX, 0)
        lbl:SetPoint("RIGHT", row, "LEFT", CONTROL_COLUMN_X - 14, 0)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)
        lbl:SetText(label)

        -- Prefer Blizzard's modern WowStyle1DropdownTemplate (lazily created on OnShow,
        -- zero Settings/UIDropDownMenu registration, native Dragonflight/TWW look)
        local nativeDD = nil
        local okDD, dd = pcall(CreateFrame, "DropdownButton", nil, row, "WowStyle1DropdownTemplate")
        if okDD and dd and type(dd.SetupMenu) == "function" then
            nativeDD = dd
        end

        if nativeDD then
            nativeDD:SetWidth(216)
            nativeDD:SetPoint("LEFT", row, "LEFT", CONTROL_COLUMN_X, 0)

            nativeDD:SetupMenu(function(_, rootDescription)
                local opts = getOptionsFn() or {}
                if #opts > 12 and rootDescription.SetScrollMode then
                    pcall(rootDescription.SetScrollMode, rootDescription, 260)
                end
                for _, opt in ipairs(opts) do
                    local optVal = opt.value
                    local optLabel = opt.label or tostring(optVal)
                    rootDescription:CreateRadio(
                        optLabel,
                        function()
                            local db = shupazForeverQuestLogDB or {}
                            local curVal = db[key]
                            if curVal == nil then curVal = DB_DEFAULTS[key] end
                            return curVal == optVal
                        end,
                        function()
                            if predicateFn and not predicateFn() then return end
                            shupazForeverQuestLogDB = shupazForeverQuestLogDB or {}
                            shupazForeverQuestLogDB[key] = optVal
                            RefreshAllControls()
                            if callback then callback(optVal) end
                        end
                    )
                end
            end)

            local function Refresh()
                local enabled = (not predicateFn) or predicateFn()
                if nativeDD.SetEnabled then
                    nativeDD:SetEnabled(enabled)
                end
                nativeDD:SetAlpha(enabled and 1.0 or 0.45)
                if nativeDD.GenerateMenu and not (nativeDD.IsMenuOpen and nativeDD:IsMenuOpen()) then
                    pcall(nativeDD.GenerateMenu, nativeDD)
                end
                if enabled then
                    lbl:SetTextColor(1.0, 0.82, 0.0)
                else
                    lbl:SetTextColor(0.50, 0.50, 0.50)
                end
            end

            nativeDD:HookScript("OnEnter", function(self)
                row.hl:Show()
                ShowControlTooltip(self, label, tooltip)
            end)
            nativeDD:HookScript("OnLeave", function()
                row.hl:Hide()
                HideControlTooltip()
            end)

            refreshers[#refreshers + 1] = Refresh
            y = y + ROW_HEIGHT + 2
            return row
        end

        local ddBtn = CreateFrame("Button", nil, row, BackdropTemplateMixin and "BackdropTemplate" or nil)
        ddBtn:SetSize(216, 26)
        ddBtn:SetPoint("LEFT", row, "LEFT", CONTROL_COLUMN_X, 0)
        SetBackdrop(ddBtn, "Interface\\Buttons\\WHITE8X8", "Interface\\Tooltips\\UI-Tooltip-Border", 10, 2)
        ddBtn:SetBackdropColor(0.055, 0.055, 0.065, 0.94)
        ddBtn:SetBackdropBorderColor(0.54, 0.46, 0.30, 0.95)

        local hl = ddBtn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", 2, -2)
        hl:SetPoint("BOTTOMRIGHT", -2, 2)
        hl:SetColorTexture(1.0, 0.85, 0.35, 0.14)

        local arrow = ddBtn:CreateTexture(nil, "OVERLAY")
        arrow:SetSize(18, 18)
        arrow:SetPoint("RIGHT", ddBtn, "RIGHT", -4, 0)
        arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")

        local curText = ddBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        curText:SetPoint("LEFT", ddBtn, "LEFT", 11, 0)
        curText:SetPoint("RIGHT", arrow, "LEFT", -6, 0)
        curText:SetJustifyH("LEFT")
        curText:SetWordWrap(false)

        local function Refresh()
            local enabled = (not predicateFn) or predicateFn()
            local db = shupazForeverQuestLogDB or {}
            local curVal = db[key]
            if curVal == nil then curVal = DB_DEFAULTS[key] end
            local opts = getOptionsFn() or {}
            local display = tostring(curVal or "")
            for _, opt in ipairs(opts) do
                if opt.value == curVal then
                    display = opt.label
                    break
                end
            end
            curText:SetText(display)
            ddBtn:SetEnabled(enabled)
            ddBtn:SetAlpha(enabled and 1.0 or 0.40)
            if enabled then
                lbl:SetTextColor(1.0, 0.82, 0.0)
            else
                lbl:SetTextColor(0.50, 0.50, 0.50)
            end
        end

        ddBtn:SetScript("OnClick", function(self)
            if predicateFn and not predicateFn() then return end
            PlayClickSound()
            local db = shupazForeverQuestLogDB or {}
            local curVal = db[key]
            if curVal == nil then curVal = DB_DEFAULTS[key] end
            local opts = getOptionsFn() or {}
            OpenOptionsDropdown(self, opts, curVal, function(selectedVal)
                shupazForeverQuestLogDB = shupazForeverQuestLogDB or {}
                shupazForeverQuestLogDB[key] = selectedVal
                RefreshAllControls()
                if callback then callback(selectedVal) end
            end)
        end)
        ddBtn:SetScript("OnEnter", function(self)
            row.hl:Show()
            ShowControlTooltip(self, label, tooltip)
        end)
        ddBtn:SetScript("OnLeave", function()
            row.hl:Hide()
            HideControlTooltip()
        end)

        refreshers[#refreshers + 1] = Refresh
        y = y + ROW_HEIGHT + 2
        return row
    end

    local function AddInlineFormatRow(labelText, tokenHint, dbKey, defaultFmt, tooltipText, indent, predicateFn, onChangeFn)
        local row = CreateHoverRow(content, 56, labelText, tooltipText)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)

        local leftX = LABEL_COLUMN_X + (indent and INDENT_PX or 0)
        local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetPoint("TOPLEFT", row, "TOPLEFT", leftX, -5)
        lbl:SetPoint("RIGHT", row, "RIGHT", -16, 0)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)
        lbl:SetText(labelText .. "  |cff999999" .. tokenHint .. "|r")

        local eb = CreateFrame("EditBox", nil, row, BackdropTemplateMixin and "BackdropTemplate" or nil)
        eb:SetHeight(26)
        eb:SetPoint("TOPLEFT", row, "TOPLEFT", leftX, -24)
        eb:SetPoint("RIGHT", row, "RIGHT", -18, 0)
        eb:SetFontObject("ChatFontNormal")
        eb:SetAutoFocus(false)
        eb:SetMaxLetters(250)
        eb:SetTextInsets(9, 9, 0, 0)
        SetBackdrop(eb, "Interface\\Buttons\\WHITE8X8", "Interface\\Tooltips\\UI-Tooltip-Border", 10, 2)
        eb:SetBackdropColor(0.045, 0.045, 0.055, 0.96)
        eb:SetBackdropBorderColor(0.50, 0.42, 0.26, 0.95)

        local function Refresh()
            local enabled = (not predicateFn) or predicateFn()
            if not eb:HasFocus() then
                eb:SetText((shupazForeverQuestLogDB and shupazForeverQuestLogDB[dbKey]) or defaultFmt)
            end
            eb:SetEnabled(enabled)
            eb:SetAlpha(enabled and 1.0 or 0.45)
            lbl:SetAlpha(enabled and 1.0 or 0.45)
        end

        eb:SetScript("OnEditFocusGained", function(self)
            self:SetBackdropBorderColor(0.95, 0.78, 0.28, 1.0)
        end)
        eb:SetScript("OnEnterPressed", function(self)
            if shupazForeverQuestLogDB then
                shupazForeverQuestLogDB[dbKey] = self:GetText()
            end
            self:ClearFocus()
            if onChangeFn then onChangeFn() end
        end)
        eb:SetScript("OnEditFocusLost", function(self)
            self:SetBackdropBorderColor(0.50, 0.42, 0.26, 0.95)
            if shupazForeverQuestLogDB then
                shupazForeverQuestLogDB[dbKey] = self:GetText()
            end
            if onChangeFn then onChangeFn() end
        end)
        eb:SetScript("OnEscapePressed", function(self)
            self:SetText((shupazForeverQuestLogDB and shupazForeverQuestLogDB[dbKey]) or defaultFmt)
            self:ClearFocus()
        end)
        eb:SetScript("OnEnter", function(self)
            row.hl:Show()
            ShowControlTooltip(self, labelText, tooltipText)
        end)
        eb:SetScript("OnLeave", function()
            row.hl:Hide()
            HideControlTooltip()
        end)

        refreshers[#refreshers + 1] = Refresh
        y = y + 58
        return row
    end

    local function AddActionButtonRow(label, buttonText, tooltip, onClick, indent, predicateFn, swatchUpdateFn)
        local row = CreateHoverRow(content, ROW_HEIGHT + 2, label, tooltip)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)

        local leftX = LABEL_COLUMN_X + (indent and INDENT_PX or 0)
        local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetPoint("LEFT", row, "LEFT", leftX, 0)
        lbl:SetPoint("RIGHT", row, "LEFT", CONTROL_COLUMN_X - 14, 0)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)
        lbl:SetText(label)

        local btn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        btn:SetSize(148, 24)
        btn:SetPoint("LEFT", row, "LEFT", CONTROL_COLUMN_X, 0)
        btn:SetText(buttonText)

        local swatch
        if swatchUpdateFn then
            swatch = CreateFrame("Button", nil, row, BackdropTemplateMixin and "BackdropTemplate" or nil)
            swatch:SetSize(24, 24)
            swatch:SetPoint("LEFT", btn, "RIGHT", 10, 0)
            SetBackdrop(swatch, "Interface\\Buttons\\WHITE8X8", "Interface\\Tooltips\\UI-Tooltip-Border", 8, 2)
            swatch:SetBackdropBorderColor(0.65, 0.52, 0.24, 1)
            swatch.fill = swatch:CreateTexture(nil, "ARTWORK")
            swatch.fill:SetPoint("TOPLEFT", 3, -3)
            swatch.fill:SetPoint("BOTTOMRIGHT", -3, 3)
            swatch:SetScript("OnClick", function()
                if predicateFn and not predicateFn() then return end
                PlayClickSound()
                CloseOptionsDropdown()
                if onClick then onClick() end
            end)
            swatch:SetScript("OnEnter", function(self)
                row.hl:Show()
                ShowControlTooltip(self, label, tooltip)
            end)
            swatch:SetScript("OnLeave", function()
                row.hl:Hide()
                HideControlTooltip()
            end)
        end

        local function Refresh()
            local enabled = (not predicateFn) or predicateFn()
            btn:SetEnabled(enabled)
            btn:SetAlpha(enabled and 1.0 or 0.40)
            if swatch then
                swatch:SetEnabled(enabled)
                swatch:SetAlpha(enabled and 1.0 or 0.40)
                swatchUpdateFn(swatch.fill)
            end
            if enabled then
                lbl:SetTextColor(1.0, 0.82, 0.0)
            else
                lbl:SetTextColor(0.50, 0.50, 0.50)
            end
        end

        btn:SetScript("OnClick", function()
            if predicateFn and not predicateFn() then return end
            PlayClickSound()
            CloseOptionsDropdown()
            if onClick then onClick() end
        end)
        btn:SetScript("OnEnter", function(self)
            row.hl:Show()
            ShowControlTooltip(self, label, tooltip)
        end)
        btn:SetScript("OnLeave", function()
            row.hl:Hide()
            HideControlTooltip()
        end)

        refreshers[#refreshers + 1] = Refresh
        y = y + ROW_HEIGHT + 2
        return row
    end

    local function RefreshBars()
        if FQL.RefreshStatusBars then
            FQL:RefreshStatusBars()
        end
    end

    local function GetFontOptions()
        local out = {}
        local fonts = FQL:GetTrackerFonts()
        for _, f in ipairs(fonts) do
            out[#out + 1] = { value = f.id, label = f.label }
        end
        return out
    end

    local function GetOutlineOptions()
        return {
            { value = "OUTLINE", label = "Outline" },
            { value = "THICKOUTLINE", label = "Thick Outline" },
            { value = "NONE", label = "None" },
        }
    end

    -- ========================================================
    -- Section 1: Quest Log Window
    -- ========================================================
    AddSectionHeader("Quest Log Window")

    AddSlider(
        "scale",
        "Window Scale",
        MIN_SCALE, MAX_SCALE, 0.05,
        function(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end,
        "Adjusts the overall display scale of the standalone Quest Log window.",
        function(val) FQL:SetScale(val) end
    )

    AddSlider(
        "questLogFontScale",
        "Font Size",
        0.80, 1.60, 0.05,
        function(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end,
        "Scales the font size of quest titles, zone headers, and objectives throughout the Quest Log.",
        function(val) FQL:SetQuestLogFontScale(val) end
    )

    AddDropdown(
        "wowheadBarPosition",
        "Wowhead URL Bar",
        function()
            return {
                { value = "TOP", label = "Top of Details" },
                { value = "BOTTOM", label = "Bottom of Details" },
                { value = "HIDE", label = "Hidden" },
            }
        end,
        "Position of the copyable Wowhead quest URL bar inside the quest detail pane.",
        function(val)
            if FQL.SetWowheadBarPosition then
                FQL:SetWowheadBarPosition(val)
            end
        end
    )

    AddCheckbox(
        "showQuestLevels",
        "Show Quest Levels & Type Tags",
        "Prefixes quest titles with their level and tag indicator (e.g. [60D] for Dungeon, [60G] for Group).",
        function() FQL:Refresh() end
    )

    AddCheckbox(
        "showTooltips",
        "Show Quest Row Hover Tooltips",
        "Displays a quick summary tooltip with objectives, zone, and click shortcuts when hovering over a quest in the list.",
        function() FQL:Refresh() end
    )

    AddCheckbox(
        "lockWindow",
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
    AddSectionHeader("Objective Tracker")

    AddSlider(
        "trackerScale",
        "Tracker Scale",
        MIN_SCALE, MAX_SCALE, 0.05,
        function(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end,
        "Adjusts the display scale of the Objective Tracker on the right side of the screen.",
        function(val) FQL:SetTrackerScale(val) end
    )

    AddSlider(
        "trackerFontScale",
        "Font Size",
        0.80, 1.60, 0.05,
        function(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end,
        "Scales the font size of quest titles, zone headers, and objectives in the Objective Tracker.",
        function(val) FQL:SetTrackerFontScale(val) end
    )

    AddDropdown(
        "trackerFont",
        "Tracker Font",
        GetFontOptions,
        "Changes the typeface used for all quest headers and objective text in the tracker.",
        function(val) FQL:SetTrackerFont(val) end
    )

    local sortModeTooltip = table.concat({
        "|cffffffffAutomatic:|r Default zone grouping with Current Zone First support.",
        "|cffffffffGroup by Zone:|r Zones sorted alphabetically (A-Z), quests ordered by level inside each zone.",
        "|cffffffffGroup by Completion Status:|r Grouped into Complete and In Progress, ordered by level.",
        "|cffffffffList by Level:|r No headers, quests ordered by level (Low to High).",
        "|cffffffffList by Level (High to Low):|r No headers, quests ordered by level (High to Low).",
        "|cffffffffList Alphabetically:|r No headers, quests ordered A-Z by title.",
    }, "\n\n")

    AddDropdown(
        "trackerSortMode",
        "Grouping & Sorting",
        function()
            return {
                { value = "AUTO", label = "Automatic" },
                { value = "ZONE", label = "Group by Zone" },
                { value = "COMPLETION", label = "Group by Completion Status" },
                { value = "LEVEL", label = "List by Level" },
                { value = "LEVEL_DESC", label = "List by Level (High to Low)" },
                { value = "ALPHA", label = "List Alphabetically" },
            }
        end,
        sortModeTooltip,
        function(val)
            if FQL.SetTrackerSortMode then
                FQL:SetTrackerSortMode(val)
            else
                FQL:RefreshObjectiveTracker()
            end
        end
    )

    local function IsCurrentZoneFirstAvailable()
        local mode = (FQL.GetTrackerSortMode and FQL:GetTrackerSortMode()) or (shupazForeverQuestLogDB and shupazForeverQuestLogDB.trackerSortMode) or "AUTO"
        return mode == "AUTO" or mode == "ZONE"
    end

    AddCheckbox(
        "trackerCurrentZoneFirst",
        "Current Zone First",
        "Automatically places the zone you are currently standing in at the top of the Objective Tracker (available in Automatic and Group by Zone modes).",
        function() FQL:RefreshObjectiveTracker() end,
        true,
        IsCurrentZoneFirstAvailable
    )

    AddCheckbox(
        "trackerShowZoneCount",
        "Show Zone Quest Count",
        "Displays the number of tracked quests next to each zone name in the Objective Tracker header bar.",
        function() FQL:RefreshObjectiveTracker() end
    )

    AddCheckbox(
        "autoTrackQuests",
        "Auto-Track Accepted Quests",
        "Automatically adds newly accepted quests to the Objective Tracker.",
        nil
    )

    AddCheckbox(
        "trackerHideAllObjectivesHeader",
        "Hide 'All Objectives' Header",
        "Hides the top 'All Objectives' header bar above the Objective Tracker. Automatically reappears if the tracker is collapsed so you can expand it.",
        function() FQL:RefreshObjectiveTracker() end
    )

    AddCheckbox(
        "trackerHideQuestsHeader",
        "Hide 'Quests' Header",
        "Hides the 'Quests' section header bar above your tracked quests. Automatically reappears if the Quests module is collapsed so you can expand it.",
        function() FQL:RefreshObjectiveTracker() end
    )

    -- ========================================================
    -- Section 3: World Map
    -- ========================================================
    AddSectionHeader("World Map")

    AddCheckbox(
        "hideMapQuestLog",
        "Remove Embedded Quest Log from Map",
        "Hides the default Quest Log panel attached to the World Map and redirects Quest Log keybindings (L) to the standalone window.",
        function()
            SuppressMapQuestLog()
            UpdateKeybindOverrides()
        end
    )

    -- ========================================================
    -- Section 4: Enhance XP and Reputation bars
    -- ========================================================
    AddSectionHeader("Enhance XP and Reputation bars")

    local function IsExpBarEnabled()
        return not shupazForeverQuestLogDB or shupazForeverQuestLogDB.enhanceExpBar ~= false
    end

    local function IsQuestPreviewEnabled()
        return IsExpBarEnabled() and (not shupazForeverQuestLogDB or shupazForeverQuestLogDB.xpBarShowQuestPreview ~= false)
    end

    local function IsRepBarEnabled()
        return not shupazForeverQuestLogDB or shupazForeverQuestLogDB.enhanceRepBar ~= false
    end

    AddCheckbox(
        "enhanceExpBar",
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
        true,
        IsExpBarEnabled,
        RefreshBars
    )

    AddCheckbox(
        "xpBarAlwaysShowText",
        "Always Show XP Bar Text",
        "Keeps the XP bar text visible even when not hovering over the bar.",
        RefreshBars,
        true,
        IsExpBarEnabled
    )

    AddSlider(
        "xpBarFontSize",
        "XP Bar Font Size",
        8, 24, 1,
        function(v) return string.format("%d px", math.floor(v + 0.5)) end,
        "Sets the font size (in pixels) for the XP bar text.",
        RefreshBars,
        true,
        IsExpBarEnabled
    )

    AddDropdown(
        "xpBarFont",
        "XP Bar Font",
        GetFontOptions,
        "Changes the typeface used on the XP bar.",
        RefreshBars,
        true,
        IsExpBarEnabled
    )

    AddDropdown(
        "xpBarFontOutline",
        "XP Bar Font Outline",
        GetOutlineOptions,
        "Adds an outline around XP bar text for better readability.",
        RefreshBars,
        true,
        IsExpBarEnabled
    )

    AddCheckbox(
        "xpBarShowQuestPreview",
        "Show Completed Quest XP Bar Overlay",
        "Draws a preview segment on the XP bar showing how much progress your completed quests will grant.",
        RefreshBars,
        true,
        IsExpBarEnabled
    )

    AddActionButtonRow(
        "Overlay Color & Opacity",
        "Customize Color",
        "Opens the color picker to customize both the color and opacity of the completed quest XP overlay.",
        function()
            if FQL.OpenQuestPreviewColorPicker then
                FQL:OpenQuestPreviewColorPicker()
            end
        end,
        true,
        IsQuestPreviewEnabled,
        function(fillTex)
            local db = shupazForeverQuestLogDB or {}
            local r, g, b = 1.00, 0.82, 0.15
            if db.xpBarQuestPreviewColor == "CUSTOM" then
                r = SafeNum(db.xpBarQuestPreviewR) or r
                g = SafeNum(db.xpBarQuestPreviewG) or g
                b = SafeNum(db.xpBarQuestPreviewB) or b
            end
            local a = SafeNum(db.xpBarQuestPreviewAlpha) or 0.65
            if a < 0.1 then a = 0.1 elseif a > 1.0 then a = 1.0 end
            fillTex:SetColorTexture(r, g, b, a)
        end
    )

    AddCheckbox(
        "enhanceRepBar",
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
        true,
        IsRepBarEnabled,
        RefreshBars
    )

    AddCheckbox(
        "repBarAlwaysShowText",
        "Always Show Reputation Bar Text",
        "Keeps the Reputation bar text visible even when not hovering over the bar.",
        RefreshBars,
        true,
        IsRepBarEnabled
    )

    AddSlider(
        "repBarFontSize",
        "Reputation Bar Font Size",
        8, 24, 1,
        function(v) return string.format("%d px", math.floor(v + 0.5)) end,
        "Sets the font size (in pixels) for the Reputation bar text.",
        RefreshBars,
        true,
        IsRepBarEnabled
    )

    AddDropdown(
        "repBarFont",
        "Reputation Bar Font",
        GetFontOptions,
        "Changes the typeface used on the Reputation bar.",
        RefreshBars,
        true,
        IsRepBarEnabled
    )

    AddDropdown(
        "repBarFontOutline",
        "Reputation Bar Font Outline",
        GetOutlineOptions,
        "Adds an outline around Reputation bar text for better readability.",
        RefreshBars,
        true,
        IsRepBarEnabled
    )

    content:SetHeight(y + 18)
    panel._refreshAllControls = RefreshAllControls
end

function FQL:CreateOptionsPanel()
    if self.optionsPanel then
        return self.optionsPanel
    end

    local panel = CreateFrame("Frame")
    panel.name = "shupaz ForeverQuestLog"
    panel:Hide()

    function panel:UpdateControlStates()
        if self._refreshAllControls then
            self._refreshAllControls()
        end
    end

    function panel:RefreshControls()
        self:UpdateControlStates()
    end

    function panel:Redisplay()
        self:UpdateControlStates()
    end

    function panel:OnRefresh()
        if not self._built then
            BuildOptionsContent(self)
        end
        self:UpdateControlStates()
    end

    function panel:OnDefault()
        FQL:ResetToDefaults()
    end

    panel:SetScript("OnShow", function(self)
        if not self._built then
            BuildOptionsContent(self)
        end
        local function SyncLayout()
            if self.scrollFrame and self.content then
                local w = SafeNum(self.scrollFrame:GetWidth())
                if w and w > 100 then
                    self.content:SetWidth(w - 4)
                end
            end
            if self.scrollBar and self.scrollBar.UpdateScrollbar then
                self.scrollBar.UpdateScrollbar()
            end
        end
        SyncLayout()
        self:UpdateControlStates()
        if C_Timer and C_Timer.After then
            C_Timer.After(0, SyncLayout)
        end
    end)

    panel:SetScript("OnHide", function()
        CloseOptionsDropdown()
        HideControlTooltip()
    end)

    self.optionsPanel = panel

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, "shupaz ForeverQuestLog")
        if ok and category then
            panel.category = category
            self.settingsCategory = category
            pcall(Settings.RegisterAddOnCategory, category)
        end
    elseif InterfaceOptions_AddCategory then
        pcall(InterfaceOptions_AddCategory, panel)
    end

    return panel
end

function FQL:OpenOptions()
    if InCombatLockdown and InCombatLockdown() then
        print("|cffffd200shupaz ForeverQuestLog:|r Cannot open Settings while in combat.")
        return
    end
    if not self.optionsPanel then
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

    if self.optionsPanel and self.optionsPanel.RefreshControls then
        self.optionsPanel:RefreshControls()
    end

    print("|cffffd200shupaz ForeverQuestLog:|r Settings have been reset to defaults.")
end
