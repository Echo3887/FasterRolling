local ADDON_NAME = "ProjectEbonhold"
local OPTIONS_TITLE = "Project Ebonhold"

local OptionsPanel = {}
local optionsFrame


local function CreateOptionsFrame()
    local frame = CreateFrame("Frame", "ProjectEbonholdOptionsPanel", UIParent)
    frame.name = OPTIONS_TITLE

    -- ── Fixed header (title / subtitle / version) stays on the outer frame ──
    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(OPTIONS_TITLE)

    local subtitle = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    subtitle:SetText("Configure your character progression settings")

    local version = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    version:SetPoint("TOPRIGHT", -16, -16)
    version:SetText("Version 1.0")

    -- ── Reset button anchored to the bottom of the outer frame ──────────────
    local resetButton = CreateFrame("Button", "ProjectEbonholdResetButton", frame, "UIPanelButtonTemplate")
    resetButton:SetPoint("BOTTOMLEFT", 16, 16)
    resetButton:SetSize(150, 25)
    resetButton:SetText("Reset to Defaults")
    resetButton:SetScript("OnClick", function()
        StaticPopupDialogs["PROJECTEBONHOLD_RESET_SETTINGS"] = {
            text = "Are you sure you want to reset all settings to their default values?",
            button1 = "Yes",
            button2 = "No",
            OnAccept = function()
                ProjectEbonholdOptionsService:ResetToDefaults()
                OptionsPanel:RefreshSettings()
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
        }
        StaticPopup_Show("PROJECTEBONHOLD_RESET_SETTINGS")
    end)

    -- ── ScrollFrame fills the space between header and Reset button ──────────
    local scrollFrame = CreateFrame("ScrollFrame", "ProjectEbonholdOptionsScrollFrame", frame,
        "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT",     frame, "TOPLEFT",  4,  -56)
    scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -28, 46)

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetWidth(scrollFrame:GetWidth() or 580)
    scrollChild:SetHeight(1)   -- will be updated once all content is laid out
    scrollFrame:SetScrollChild(scrollChild)

    -- Adjust scrollChild width when the scroll frame is resized
    scrollFrame:SetScript("OnSizeChanged", function(self, w)
        scrollChild:SetWidth(w)
    end)

    -- All content is now parented to scrollChild
    local p = scrollChild
    local CONTENT_WIDTH = 580
    local GAP = -8
    local SECTION_GAP = -16
    local DESC_GAP = -2

    local lastWidget = nil
    local function AnchorBelow(widget, gap)
        if lastWidget then
            widget:SetPoint("TOPLEFT", lastWidget, "BOTTOMLEFT", 0, gap or GAP)
        else
            widget:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -10)
        end
        lastWidget = widget
    end

    local function AddSectionHeader(text)
        local header = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        AnchorBelow(header, SECTION_GAP)
        header:SetText(text)
        return header
    end

    local function AddCheckbox(globalName, label, desc, settingKey)
        local cb = CreateFrame("CheckButton", globalName, p, "InterfaceOptionsCheckButtonTemplate")
        AnchorBelow(cb, GAP)
        _G[cb:GetName() .. "Text"]:SetText(label)
        cb:SetScript("OnClick", function(self)
            ProjectEbonholdOptionsService:SetSetting(settingKey, self:GetChecked() == 1)
        end)

        local d = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        d:SetPoint("TOPLEFT", cb, "BOTTOMLEFT", 25, DESC_GAP)
        d:SetWidth(CONTENT_WIDTH - 60)
        d:SetJustifyH("LEFT")
        d:SetTextColor(0.9, 0.9, 0.9)
        d:SetText(desc)
        lastWidget = d

        return cb
    end

    -- ── Section: Automatic Restoration ──────────────────────────────────────
    AddSectionHeader("Automatic Restoration")

    frame.autoSpellsCheckbox = AddCheckbox(
        "ProjectEbonholdAutoSpellsCheckbox",
        "Auto-place spells from previous run",
        "Automatically restores all spell and ability placements on your action bars exactly as they were in your previous run.",
        "autoPlaceSpells")
    frame.autoSpellsCheckbox:HookScript("OnClick", function()
        ProjectEbonholdOptionsService:SendToServer()
    end)

    frame.floatingTextCheckbox = AddCheckbox(
        "ProjectEbonholdFloatingTextCheckbox",
        "Show floating text for Intensity and Soul Ashes",
        "Displays floating text animations when you gain or lose Intensity and Soul Ashes during your run.",
        "showFloatingText")

    frame.hideLevelUpCheckbox = AddCheckbox(
        "ProjectEbonholdHideLevelUpCheckbox",
        "Hide level up notifications",
        "Hides the level up frame and spell unlock notifications when you gain a level.",
        "hideLevelUpFrame")

    -- ── Section: Perk Selection UI ───────────────────────────────────────────
    AddSectionHeader("Perk Selection UI")

    frame.NoPerkFadeCheckbox = AddCheckbox(
        "ProjectEbonholdNoPerkFadeCheckbox",
        "Disable echo/banish fade animations",
        "Removes fade in and fade out transitions from echo choices and the banish animation.",
        "noPerkFadeAnimations")

    frame.NoRerollConfirmCheckbox = AddCheckbox(
        "ProjectEbonholdNoRerollConfirmCheckbox",
        "Remove Reroll confirmation prompt",
        "Reroll fires immediately without showing a confirmation dialog.",
        "noRerollConfirm")

    frame.RerollAutoRepopCheckbox = AddCheckbox(
        "ProjectEbonholdRerollAutoRepopCheckbox",
        "Reroll auto-repopulates choices",
        "After a reroll, new echo choices appear automatically without pressing 'Choose an Echo' again.",
        "rerollAutoRepopulate")

    frame.EchoesLevelUpCheckbox = AddCheckbox(
        "ProjectEbonholdEchoesLevelUpCheckbox",
        "Keep echoes visible when leveling up",
        "New choices from a level-up replace the current ones in-place instead of hiding them.",
        "echoesVisibleOnLevelUp")

    frame.AutoShowEchoesCheckbox = AddCheckbox(
        "ProjectEbonholdAutoShowEchoesCheckbox",
        "Auto-show echo choices",
        "Echo choices appear immediately without needing to click 'Choose an Echo'.",
        "autoShowEchoes")

    frame.PerkDirectBanishCheckbox = AddCheckbox(
        "ProjectEbonholdPerkDirectBanishCheckbox",
        "Show per-echo Banish button",
        "Adds a one-click Banish button beneath the Select button on each echo choice frame.",
        "perkDirectBanish")

    -- Scale slider
    local scaleLabel = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    AnchorBelow(scaleLabel, SECTION_GAP)
    scaleLabel:SetText("Perk UI Scale: 100%")
    frame.perkUIScaleLabel = scaleLabel

    local scaleSlider = CreateFrame("Slider", "ProjectEbonholdPerkUIScaleSlider", p, "OptionsSliderTemplate")
    AnchorBelow(scaleSlider, -12)
    scaleSlider:SetWidth(220)
    scaleSlider:SetMinMaxValues(50, 200)
    scaleSlider:SetValueStep(5)
    scaleSlider:SetValue(100)
    _G["ProjectEbonholdPerkUIScaleSliderLow"]:SetText("50%")
    _G["ProjectEbonholdPerkUIScaleSliderHigh"]:SetText("200%")
    _G["ProjectEbonholdPerkUIScaleSliderText"]:SetText("")
    scaleSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / 5 + 0.5) * 5
        scaleLabel:SetText("Perk UI Scale: " .. value .. "%")
        ProjectEbonholdOptionsService:SetSetting("perkUIScale", value / 100)
    end)
    frame.perkUIScaleSlider = scaleSlider

    local scaleDesc = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    scaleDesc:SetPoint("TOPLEFT", scaleSlider, "BOTTOMLEFT", 0, -8)
    scaleDesc:SetWidth(CONTENT_WIDTH - 60)
    scaleDesc:SetJustifyH("LEFT")
    scaleDesc:SetTextColor(0.9, 0.9, 0.9)
    scaleDesc:SetText("Scales the echo selection frame.")
    lastWidget = scaleDesc

    -- Set scrollChild height large enough for all content
    scrollChild:SetHeight(800)

    frame.refresh = function()
        OptionsPanel:RefreshSettings()
    end

    return frame
end


function OptionsPanel:RefreshSettings()
    if not optionsFrame then return end

    optionsFrame.autoSpellsCheckbox:SetChecked(ProjectEbonholdOptionsService:GetSetting("autoPlaceSpells"))
    optionsFrame.floatingTextCheckbox:SetChecked(ProjectEbonholdOptionsService:GetSetting("showFloatingText"))
    optionsFrame.hideLevelUpCheckbox:SetChecked(ProjectEbonholdOptionsService:GetSetting("hideLevelUpFrame"))

    -- Perk UI options
    optionsFrame.NoPerkFadeCheckbox:SetChecked(ProjectEbonholdOptionsService:GetSetting("noPerkFadeAnimations"))
    optionsFrame.NoRerollConfirmCheckbox:SetChecked(ProjectEbonholdOptionsService:GetSetting("noRerollConfirm"))
    optionsFrame.RerollAutoRepopCheckbox:SetChecked(ProjectEbonholdOptionsService:GetSetting("rerollAutoRepopulate"))
    optionsFrame.EchoesLevelUpCheckbox:SetChecked(ProjectEbonholdOptionsService:GetSetting("echoesVisibleOnLevelUp"))
    optionsFrame.AutoShowEchoesCheckbox:SetChecked(ProjectEbonholdOptionsService:GetSetting("autoShowEchoes"))
    optionsFrame.PerkDirectBanishCheckbox:SetChecked(ProjectEbonholdOptionsService:GetSetting("perkDirectBanish"))

    local scale = ProjectEbonholdOptionsService:GetSetting("perkUIScale") or 1.0
    local pct = math.floor(scale * 100 + 0.5)
    optionsFrame.perkUIScaleSlider:SetValue(pct)
    optionsFrame.perkUIScaleLabel:SetText("Perk UI Scale: " .. pct .. "%")
end

function OptionsPanel:Initialize()
    ProjectEbonholdOptionsService:Initialize()


    optionsFrame = CreateOptionsFrame()


    InterfaceOptions_AddCategory(optionsFrame)


    self:RefreshSettings()


    SLASH_PROJECTEBONHOLD1 = "/projectebonhold"
    SLASH_PROJECTEBONHOLD2 = "/peb"
    SlashCmdList["PROJECTEBONHOLD"] = function(msg)
        msg = (msg or ""):lower():match("^%s*(.-)%s*$")
        if msg == "objective" then
            DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[PEB]|r --- Objective Debug ---")
            local obj = ProjectEbonhold.ObjectivesService and ProjectEbonhold.ObjectivesService.GetActiveObjective()
            if obj then
                DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[PEB]|r Stored objective: " .. tostring(obj.title or "none"))
            else
                DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[PEB]|r Stored objective: none")
            end
            local tracker = ProjectEbonhold.ObjectivesUI and ProjectEbonhold.ObjectivesUI.GetTrackerFrame and ProjectEbonhold.ObjectivesUI.GetTrackerFrame()
            if tracker and tracker.bonusSpellId then
                local tName = GetSpellInfo(tracker.bonusSpellId)
                DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[PEB]|r Tracker showing: " .. tostring(tName) .. " (ID: " .. tracker.bonusSpellId .. ")")
            end
            return
        end
        InterfaceOptionsFrame_OpenToCategory(optionsFrame)
        InterfaceOptionsFrame_OpenToCategory(optionsFrame)
    end

    -- print("|cff00ff00[Project Ebonhold]|r Options loaded. Type /peb to open settings.")
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, addonName)
    if addonName == ADDON_NAME then
        OptionsPanel:Initialize()
        self:UnregisterEvent("ADDON_LOADED")
    end
end)
