local addonName, addon = ...

ExtractionUI = ExtractionUI or {}

------------------------------------------------------------
-- Helpers
------------------------------------------------------------


local function FormatCopperSmall(copperAmount)
    if not copperAmount or copperAmount == 0 then return GetCoinTextureString(0, 10) end
    return GetCoinTextureString(copperAmount, 10)
end

-- Returns true if the item link has a random property suffix (affix / corruption)
local function HasRandomProperty(link)
    if not link then return false end
    -- Full link: |cff...|Hitem:id:enchant:gem1:gem2:gem3:gem4:suffixId:uniqueId:level:...|h[Name]|h|r
    -- strsplit(":") field 1 = "|cff...|Hitem", field 2 = id, ..., field 8 = suffixId
    local randomProp = select(8, strsplit(":", link))
    if randomProp then
        randomProp = tonumber(randomProp)
        if randomProp and randomProp ~= 0 then
            return true
        end
    end
    return false
end

-- Hidden tooltip for scanning equipped item affix text
local scanTooltip = CreateFrame("GameTooltip", "EbonholdAffixScanTooltip", nil, "GameTooltipTemplate")
scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")

------------------------------------------------------------
-- AFFIX NAME ALIASES
-- Maps the spell name (from GetSpellInfo) to the item suffix
-- name that appears on gear. Add new entries as you find them.
-- Format: ["spell name lowercase"] = "suffix name lowercase"
------------------------------------------------------------
local AFFIX_ALIASES = {
    ["enduring flesh"]  = "ironhide",
    ["feral grace"]     = "swift footwork",
    ["keen strikes"]    = "keen strike",
    ["spirit surge"]    = "inner light",
}

------------------------------------------------------------
-- UNIQUE AFFIXES (only one can be equipped regardless of rank)
-- Add base name lowercase. Does not stack across ranks.
------------------------------------------------------------
local UNIQUE_AFFIXES = {
    ["spell mastery"] = true,
    ["temporal flux"] = true,
}

------------------------------------------------------------
-- TIER COLORS
-- I = Common (white), II = Uncommon (green),
-- III = Rare (blue), IV = Epic (purple)
-- Unique affixes get Legendary (orange) name color
------------------------------------------------------------
local TIER_COLORS = {
    [1] = { 1, 1, 1 },           -- Common (white)
    [2] = { 0.1, 1.0, 0.1 },    -- Uncommon (green)
    [3] = { 0.0, 0.4, 1.0 },    -- Rare (blue)
    [4] = { 0.6, 0.2, 1.0 },    -- Epic (purple)
}
local LEGENDARY_COLOR = { 1.0, 0.5, 0.0 }

local romanToNum = { ["i"] = 1, ["ii"] = 2, ["iii"] = 3, ["iv"] = 4, ["v"] = 5 }

local function ParseAffixNameAndTier(name)
    if not name then return "", 0 end
    local base, roman = name:lower():match("^(.-)%s+([iv]+)$")
    if base and roman then
        return base, romanToNum[roman] or 0
    end
    return name:lower(), 0
end

local function IsUniqueAffix(name)
    local base = ParseAffixNameAndTier(name)
    return UNIQUE_AFFIXES[base] or false
end

-- Build search names for an affix: returns a list of lowercase names to scan for
local function GetAffixSearchNames(spellName)
    local names = { spellName:lower() }
    -- Strip tier suffix (I, II, III, IV, V) to look up base name in alias table
    local baseName = spellName:lower():match("^(.-)%s+[iv]+$") or spellName:lower()
    local tierSuffix = spellName:lower():match("%s+([iv]+)$") or ""
    if AFFIX_ALIASES[baseName] then
        local alias = AFFIX_ALIASES[baseName]
        if tierSuffix ~= "" then
            table.insert(names, alias .. " " .. tierSuffix)
        else
            table.insert(names, alias)
        end
    end
    return names
end

-- Scan all equipped items and return { [spellId] = count }, { [spellId] = { "slot: item", ... } }
local function CountEquippedAffixes(learnedAffixes)
    local counts = {}
    local itemsWithAffix = {}
    if not learnedAffixes or #learnedAffixes == 0 then return counts, itemsWithAffix end

    local affixList = {}
    for _, affix in ipairs(learnedAffixes) do
        if affix.name then
            local searchNames = GetAffixSearchNames(affix.name)
            table.insert(affixList, { names = searchNames, id = affix.id })
        end
        counts[affix.id] = 0
        itemsWithAffix[affix.id] = {}
    end
    -- Sort by longest first search name to prevent substring overlap
    table.sort(affixList, function(a, b) return #a.names[1] > #b.names[1] end)

    local slotNames = {
        [1] = "Head", [2] = "Neck", [3] = "Shoulders", [4] = "Shirt",
        [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet",
        [9] = "Wrists", [10] = "Hands", [11] = "Ring 1", [12] = "Ring 2",
        [13] = "Trinket 1", [14] = "Trinket 2", [15] = "Back",
        [16] = "Main Hand", [17] = "Off Hand", [18] = "Ranged", [19] = "Tabard",
    }

    for slot = 1, 19 do
        local link = GetInventoryItemLink("player", slot)
        if link and HasRandomProperty(link) then
            local itemName = GetItemInfo(link) or ("Slot " .. slot)
            scanTooltip:ClearLines()
            scanTooltip:SetInventoryItem("player", slot)
            local matchedThisSlot = {}
            local consumedLines = {}
            for j = 1, scanTooltip:NumLines() do
                if not consumedLines[j] then
                    local lineObj = _G["EbonholdAffixScanTooltipTextLeft" .. j]
                    if lineObj then
                        local text = lineObj:GetText()
                        if text then
                            local lower = text:lower()
                            for _, entry in ipairs(affixList) do
                                if not matchedThisSlot[entry.id] then
                                    local found = false
                                    for _, searchName in ipairs(entry.names) do
                                        local startPos, endPos = lower:find(searchName, 1, true)
                                        if startPos then
                                            local charAfter = lower:sub(endPos + 1, endPos + 1)
                                            if charAfter == "" or charAfter == " " or charAfter == ")"
                                                or charAfter == "," or charAfter == "." then
                                                found = true
                                                break
                                            end
                                        end
                                    end
                                    if found then
                                        counts[entry.id] = (counts[entry.id] or 0) + 1
                                        matchedThisSlot[entry.id] = true
                                        consumedLines[j] = true
                                        local slotLabel = slotNames[slot] or ("Slot " .. slot)
                                        table.insert(itemsWithAffix[entry.id], slotLabel .. ": " .. itemName)
                                        break
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return counts, itemsWithAffix
end

------------------------------------------------------------
-- Confirmation dialog
------------------------------------------------------------

StaticPopupDialogs["EBONHOLD_CONFIRM_EXTRACTION"]  = {
    text = "This will destroy the item and extract its affix.\n\nContinue?",
    button1 = "Confirm",
    button2 = "Cancel",
    OnAccept = function()
        if ExtractionUI.pendingBag and ExtractionUI.pendingSlot then
            ExtractionService.RequestExtraction(ExtractionUI.pendingBag, ExtractionUI.pendingSlot)
        end
    end,
    timeout = 0,
    whileDead = false,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs["EBONHOLD_CONFIRM_APPLY_AFFIX"] = {
    text = "Apply the selected affix to this item?\n\nContinue?",
    button1 = "Confirm",
    button2 = "Cancel",
    OnAccept = function()
        if ExtractionUI.pendingBag and ExtractionUI.pendingSlot and ExtractionUI.selectedAffixId then
            ExtractionService.RequestApplyAffix(ExtractionUI.selectedAffixId, ExtractionUI.pendingBag,
                ExtractionUI.pendingSlot)
        end
    end,
    timeout = 0,
    whileDead = false,
    hideOnEscape = true,
    preferredIndex = 3,
}

------------------------------------------------------------
-- Main Frame
------------------------------------------------------------

local FRAME_WIDTH                                  = 300
local FRAME_HEIGHT                                 = 300
local SLOT_SIZE                                    = 42
local TITLE_BAR_HEIGHT                             = 24
local BOTTOM_BAR_HEIGHT                            = 30

local isInExtractionGossip = false

local frame                                        = CreateFrame("Frame", "EbonholdExtractionFrame", UIParent)
frame:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
frame:SetPoint("CENTER")
frame:SetFrameStrata("HIGH")
frame:SetToplevel(true)
frame:SetFrameLevel(100)
frame:EnableMouse(true)
frame:SetMovable(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
frame:Hide()

-- ESC to close
table.insert(UISpecialFrames, "EbonholdExtractionFrame")

------------------------------------------------------------
-- Background & border
------------------------------------------------------------

if frame.SetBackdrop then
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        tile = true, tileSize = 16, edgeSize = 4,
        insets = { left = 4, right = 4, top = 4, bottom = 4 }
    })
    frame:SetBackdropColor(0.1, 0.1, 0.1, 1)
    frame:SetBackdropBorderColor(0, 0, 0, 1)
end

------------------------------------------------------------
-- Title bar
------------------------------------------------------------

frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
frame.title:SetPoint("TOP", frame, "TOP", 0, -8)
frame.title:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
frame.title:SetText("Enchanted Anvil")
frame.title:SetTextColor(1, 0.82, 0)

------------------------------------------------------------
-- Close button
------------------------------------------------------------

frame.closeButton = CreateFrame("Button", nil, frame)
frame.closeButton:SetSize(16, 16)
frame.closeButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
frame.closeButton:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
frame.closeButton:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
frame.closeButton:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight")
frame.closeButton:SetScript("OnClick", function() frame:Hide() end)

------------------------------------------------------------
-- Item slot (drop target) - centered in the background area
------------------------------------------------------------

local slot = CreateFrame("Button", "EbonholdExtractionSlot", frame)
slot:SetSize(SLOT_SIZE, SLOT_SIZE)
slot:SetPoint("CENTER", frame, "CENTER", 0, 5)

if slot.SetBackdrop then
    slot:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        tile = true, tileSize = 16, edgeSize = 4,
        insets = { left = 4, right = 4, top = 4, bottom = 4 }
    })
    slot:SetBackdropColor(0, 0, 0, 1)
    slot:SetBackdropBorderColor(0, 0, 0, 1)
end

slot.icon = slot:CreateTexture(nil, "ARTWORK")
slot.icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 3, -3)
slot.icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -3, 3)
slot.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
slot.icon:Hide()

slot.highlight = slot:CreateTexture(nil, "HIGHLIGHT")
slot.highlight:SetAllPoints()
slot.highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
slot.highlight:SetBlendMode("ADD")

-- Hint label under the slot
frame.hintText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
frame.hintText:SetPoint("TOP", slot, "BOTTOM", 0, -28)
frame.hintText:SetText("|cff888888Drop an item here to extract its affixes or apply any affixes you already know.|r")
frame.hintText:SetWidth(FRAME_WIDTH - 40)
frame.hintText:SetJustifyH("CENTER")

------------------------------------------------------------
-- Bottom bar: cost on the left, extract button on the right
------------------------------------------------------------

frame.bottomBar = CreateFrame("Frame", nil, frame)
frame.bottomBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 4, 4)
frame.bottomBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
frame.bottomBar:SetHeight(BOTTOM_BAR_HEIGHT)

local extractBtn = utils.CreateCustomButton(nil, frame, { width = 130, height = 34 }, "Extract", nil)
extractBtn:SetPoint("RIGHT", frame.bottomBar, "CENTER", -5, 30)
extractBtn:Disable()
if extractBtn.text then extractBtn.text:SetFont("Fonts\\FRIZQT__.TTF", 10) end

local applyBtn = utils.CreateCustomButton(nil, frame, { width = 130, height = 34 }, "Choose an Affix", nil)
applyBtn:SetPoint("LEFT", frame.bottomBar, "CENTER", 5, 30)
applyBtn:Enable()
if applyBtn.text then applyBtn.text:SetFont("Fonts\\FRIZQT__.TTF", 10) end

frame.statusText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
frame.statusText:SetPoint("BOTTOM", frame.bottomBar, "BOTTOM", 0, 7)
frame.statusText:SetText("")
frame.statusText:SetWidth(FRAME_WIDTH - 30)
frame.statusText:SetJustifyH("CENTER")
frame.statusText:SetWordWrap(true)

ExtractionUI.pendingBag      = nil
ExtractionUI.pendingSlot     = nil
ExtractionUI.pendingLink     = nil
ExtractionUI.selectedAffixId = nil

local function HideSidePanel()
    if frame.sidePanel then
        frame.sidePanel:Hide()
    end
    ExtractionUI.selectedAffixId = nil
end

local function ClearSlot()
    ExtractionUI.pendingBag      = nil
    ExtractionUI.pendingSlot     = nil
    ExtractionUI.pendingLink     = nil
    ExtractionUI.selectedAffixId = nil

    slot.icon:Hide()
    frame.hintText:SetText("|cff888888Drop an item here to extract its affixes or apply any affixes you already know.|r")
    extractBtn:SetText("Extract")
    extractBtn:Disable()
    applyBtn:SetText("Choose an Affix")
    applyBtn:Enable()
    HideSidePanel()
end

local function UpdateButtonVisibility()
    if not ExtractionUI.pendingLink then
        extractBtn:SetText("Extract")
        extractBtn:Disable()
        applyBtn:SetText("Choose an Affix")
        applyBtn:Enable()
        return
    end

    local hasAffix = HasRandomProperty(ExtractionUI.pendingLink)

    -- Check item level for apply eligibility
    local _, _, _, itemLevel = GetItemInfo(ExtractionUI.pendingLink)
    local canApply = itemLevel and itemLevel >= 200

    -- Extract: enabled only when item has affix
    if hasAffix then
        extractBtn:Enable()
    else
        extractBtn:SetText("Extract")
        extractBtn:Disable()
    end

    -- Apply: text changes when item is in slot
    if canApply then
        applyBtn:SetText("Change the Affix")
        applyBtn:Enable()
    else
        applyBtn:SetText("Choose an Affix")
        applyBtn:Enable()
    end
end

local function UpdateCostDisplay()
    local extractCost = ExtractionService.currentCost
    local extractCoinStr = extractCost and FormatCopperSmall(extractCost) or ""

    -- Update Extract button text with extraction cost
    if ExtractionUI.pendingLink and HasRandomProperty(ExtractionUI.pendingLink) then
        extractBtn:SetText("Extract  " .. extractCoinStr)
    else
        extractBtn:SetText("Extract")
    end

    -- Update Apply button text: if affix selected, show "Apply Affix" + per-affix cost
    local itemHasAffix = HasRandomProperty(ExtractionUI.pendingLink)
    if ExtractionUI.selectedAffixId then
        local applyCost = ExtractionService.applyCost
        local applyCoinStr = applyCost and FormatCopperSmall(applyCost) or ""
        local label = itemHasAffix and "Change Affix  " or "Apply Affix  "
        applyBtn:SetText(label .. applyCoinStr)
    else
        applyBtn:SetText(itemHasAffix and "Change the Affix" or "Choose an Affix")
    end

    UpdateButtonVisibility()
end

local function SetSlotItem(bag, slotIdx, link, texture)
    ExtractionUI.pendingBag  = bag
    ExtractionUI.pendingSlot = slotIdx
    ExtractionUI.pendingLink = link

    slot.icon:SetTexture(texture)
    slot.icon:Show()

    local itemName = GetItemInfo(link)
    frame.hintText:SetText(link or itemName or "")
    frame.statusText:SetText("")

    ExtractionService.RequestExtractionInfo(bag, slotIdx)
    UpdateCostDisplay()
end

------------------------------------------------------------
-- Slot click / drop handling
------------------------------------------------------------

slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")

slot:SetScript("OnReceiveDrag", function(self)
    if not CursorHasItem() then return end

    local infoType, itemId, itemLink = GetCursorInfo()
    if infoType ~= "item" then
        ClearCursor()
        return
    end

    -- Find bag/slot by scanning containers
    local foundBag, foundSlot
    for b = 0, 4 do
        for s = 1, GetContainerNumSlots(b) do
            local containerLink = GetContainerItemLink(b, s)
            if containerLink and containerLink == itemLink then
                foundBag  = b
                foundSlot = s
                break
            end
        end
        if foundBag then break end
    end

    ClearCursor()

    if not foundBag then
        frame.statusText:SetText("|cffff0000Could not locate the item in your bags.|r")
        return
    end

    -- Validate: must be equipable and at least green (uncommon) quality
    local _, _, itemQuality, itemLevel, _, _, _, _, itemEquipLoc, texture = GetItemInfo(itemLink)
    if not itemEquipLoc or itemEquipLoc == "" or itemEquipLoc == "INVTYPE_NON_EQUIP" then
        frame.statusText:SetText("|cffff0000Only equipable items can be placed here.|r")
        return
    end
    if not itemQuality or itemQuality < 2 then
        frame.statusText:SetText("|cffff0000Only items of uncommon (green) quality or higher.|r")
        return
    end
    if not itemLevel or itemLevel < 200 then
        frame.statusText:SetText("|cffff0000Only items with item level 200 or higher.|r")
        return
    end

    -- Convert Lua bag/slot to TrinityCore GetItemByPos(bag, slot) format:
    -- Backpack: bag 0 → 255, slot 1-based → absolute index (INVENTORY_SLOT_ITEM_START + slot - 1 = 22 + slot)
    -- Bags 1-4: bag N → equipped bag slot (18 + N), slot 1-based → 0-based (slot - 1)
    local serverBag, serverSlot
    if foundBag == 0 then
        serverBag  = 255
        serverSlot = 22 + foundSlot -- INVENTORY_SLOT_ITEM_START (23) + foundSlot - 1
    else
        serverBag  = 18 + foundBag  -- INVENTORY_SLOT_BAG_START (19) + foundBag - 1
        serverSlot = foundSlot - 1  -- 0-based within the bag
    end
    SetSlotItem(serverBag, serverSlot, itemLink, texture)
end)

slot:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
        ClearSlot()
        return
    end

    -- LeftButton: accept drop from cursor
    if CursorHasItem() then
        self:GetScript("OnReceiveDrag")(self)
    end
end)

-- Tooltip
slot:SetScript("OnEnter", function(self)
    if ExtractionUI.pendingLink then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(ExtractionUI.pendingLink)
        GameTooltip:Show()
    else
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("|cffffd700Affix Extraction|r")
        GameTooltip:AddLine("Drop an item with a random property (affix) here\nto extract its corruption.", 0.8, 0.8, 0.8)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff888888Right-click to clear the slot|r", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end
end)

slot:SetScript("OnLeave", function() GameTooltip:Hide() end)

------------------------------------------------------------
-- Extract button handler
------------------------------------------------------------

extractBtn:SetScript("OnClick", function()
    if not ExtractionUI.pendingBag or not ExtractionUI.pendingSlot then return end
    StaticPopup_Show("EBONHOLD_CONFIRM_EXTRACTION")
end)

applyBtn:SetScript("OnClick", function()
    -- Toggle side panel (always works, even without item)
    if frame.sidePanel and frame.sidePanel:IsShown() then
        HideSidePanel()
    else
        ExtractionUI.ShowSidePanel()
    end
end)

function ExtractionUI.OnCostReceived(cost)
    if not frame:IsShown() then return end
    UpdateCostDisplay()
end

function ExtractionUI.OnExtractionSuccess()
    if not frame:IsShown() then return end
    frame.statusText:SetText("|cff00ff00Affix extracted successfully!|r")
    ClearSlot()
    UpdateCostDisplay()
end

function ExtractionUI.OnExtractionFail(reason)
    if not frame:IsShown() then return end
    frame.statusText:SetText("|cffff0000" .. (reason or "Extraction failed.") .. "|r")
end

function ExtractionUI.OnApplySuccess()
    if not frame:IsShown() then return end
    frame.statusText:SetText("|cff00ff00Affix applied successfully!|r")
    HideSidePanel()
    ClearSlot()
    UpdateCostDisplay()
end

function ExtractionUI.OnApplyFail(reason)
    if not frame:IsShown() then return end
    frame.statusText:SetText("|cffff0000" .. (reason or "Apply failed.") .. "|r")
end

function ExtractionUI.OnApplyCostReceived(cost)
    if not frame:IsShown() then return end
    UpdateCostDisplay()
    -- Update confirm button with cost
    if frame.sidePanel and frame.sidePanel.confirmBtn and ExtractionUI.selectedAffixId then
        local coinStr = cost and FormatCopperSmall(cost) or ""
        frame.sidePanel.confirmBtn:SetText("Confirm  " .. coinStr)
    end
end

function ExtractionUI.OnLearnedAffixesReceived()
    if frame.sidePanel and frame.sidePanel:IsShown() then
        ExtractionUI.PopulateSidePanel()
    end
end

------------------------------------------------------------
-- OnHide cleanup
------------------------------------------------------------

frame:SetScript("OnHide", function()
    ClearSlot()
    frame.statusText:SetText("")
    HideSidePanel()
    if isInExtractionGossip then
        isInExtractionGossip = false
        if GossipFrame then
            GossipFrame:SetAlpha(1)
            GossipFrame:EnableMouse(true)
            GossipFrame:ClearAllPoints()
            GossipFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
        end
        if GossipFrameCloseButton then
            GossipFrameCloseButton:Click()
        end
    end
end)

------------------------------------------------------------
-- Side panel (Affix Book)
------------------------------------------------------------

local SIDE_PANEL_WIDTH = 260
local AFFIX_ROW_HEIGHT = 32

local function CreateSidePanel()
    -- Restore saved height or use default
    ProjectEbonholdDB = ProjectEbonholdDB or {}
    local savedH = ProjectEbonholdDB.affixBookHeight or 500

    local panel = CreateFrame("Frame", "EbonholdAffixBookPanel", frame)
    panel:SetSize(SIDE_PANEL_WIDTH, savedH)
    panel:SetPoint("TOPLEFT", frame, "TOPRIGHT", -2, 0)
    panel:SetFrameStrata("HIGH")
    panel:SetToplevel(true)
    panel:SetFrameLevel(frame:GetFrameLevel() + 1)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:SetResizable(true)
    panel:SetMinResize(SIDE_PANEL_WIDTH, 200)
    panel:SetMaxResize(SIDE_PANEL_WIDTH, 900)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)
    panel:Hide()

    if panel.SetBackdrop then
        panel:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            tile = true, tileSize = 16, edgeSize = 4,
            insets = { left = 4, right = 4, top = 4, bottom = 4 }
        })
        panel:SetBackdropColor(0.1, 0.1, 0.1, 1)
        panel:SetBackdropBorderColor(0, 0, 0, 1)
    end

    -- Resize handle at bottom
    local resizeHandle = CreateFrame("Button", nil, panel)
    resizeHandle:SetSize(SIDE_PANEL_WIDTH - 8, 8)
    resizeHandle:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 2)
    resizeHandle:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 2)

    local resizeTex = resizeHandle:CreateTexture(nil, "OVERLAY")
    resizeTex:SetAllPoints()
    resizeTex:SetTexture(1, 1, 1, 0.1)

    local resizeLine = resizeHandle:CreateTexture(nil, "OVERLAY")
    resizeLine:SetSize(40, 2)
    resizeLine:SetPoint("CENTER", resizeHandle, "CENTER", 0, 0)
    resizeLine:SetTexture(1, 1, 1, 0.3)

    resizeHandle:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then
            panel:StartSizing("BOTTOM")
        end
    end)
    resizeHandle:SetScript("OnMouseUp", function(self, button)
        panel:StopMovingOrSizing()
        ProjectEbonholdDB.affixBookHeight = panel:GetHeight()
    end)
    resizeHandle:SetScript("OnEnter", function(self)
        resizeTex:SetTexture(1, 1, 1, 0.2)
        resizeLine:SetTexture(1, 1, 1, 0.6)
    end)
    resizeHandle:SetScript("OnLeave", function(self)
        resizeTex:SetTexture(1, 1, 1, 0.1)
        resizeLine:SetTexture(1, 1, 1, 0.3)
    end)

    -- Title
    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.title:SetPoint("TOP", panel, "TOP", 0, -8)
    panel.title:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    panel.title:SetText("Affix Book")
    panel.title:SetTextColor(1, 0.82, 0)

    -- Scroll frame anchored to panel edges so it grows with resize
    local scrollFrame = CreateFrame("ScrollFrame", "EbonholdAffixBookScroll", panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -28)
    scrollFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -28, 50)
    panel.scrollFrame = scrollFrame

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetWidth(SIDE_PANEL_WIDTH - 40)
    scrollChild:SetHeight(1)
    scrollFrame:SetScrollChild(scrollChild)
    panel.scrollChild = scrollChild

    -- Update scrollChild width when panel resizes
    scrollFrame:SetScript("OnSizeChanged", function(self, w)
        scrollChild:SetWidth(math.max(w - 4, 100))
    end)

    -- Empty text
    panel.emptyText = scrollChild:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.emptyText:SetPoint("CENTER", scrollChild, "CENTER", 0, -15)
    panel.emptyText:SetText("No Affixes learned.\nTo learn more, extract them\nfrom any piece of gear.")
    panel.emptyText:Hide()

    -- Confirm button at bottom of side panel
    panel.confirmBtn = utils.CreateCustomButton(nil, panel, { width = 190, height = 30 }, "Confirm Apply", function()
        if ExtractionUI.pendingBag and ExtractionUI.pendingSlot and ExtractionUI.selectedAffixId then
            StaticPopup_Show("EBONHOLD_CONFIRM_APPLY_AFFIX")
        end
    end)
    panel.confirmBtn:SetPoint("BOTTOM", panel, "BOTTOM", 0, 20)
    panel.confirmBtn:Disable()
    if panel.confirmBtn.text then panel.confirmBtn.text:SetFont("Fonts\\FRIZQT__.TTF", 10) end
    panel.affixRows = {}
    return panel
end

function ExtractionUI.PopulateSidePanel()
    local panel = frame.sidePanel
    if not panel then return end

    -- Clear old rows
    for _, row in ipairs(panel.affixRows) do
        row:Hide()
    end
    panel.affixRows = {}
    ExtractionUI.selectedAffixId = nil
    panel.confirmBtn:Disable()

    local affixes = ExtractionService.learnedAffixes or {}

    -- Sort alphabetically by base name, then by tier (I, II, III, IV)
    local sortedAffixes = {}
    for _, affix in ipairs(affixes) do
        table.insert(sortedAffixes, affix)
    end
    table.sort(sortedAffixes, function(a, b)
        local nameA, tierA = ParseAffixNameAndTier(a.name)
        local nameB, tierB = ParseAffixNameAndTier(b.name)
        if nameA ~= nameB then return nameA < nameB end
        return tierA < tierB
    end)

    local equippedCounts, equippedItems = CountEquippedAffixes(sortedAffixes)
    local contentHeight = math.max(#sortedAffixes * AFFIX_ROW_HEIGHT, 1)
    panel.scrollChild:SetHeight(contentHeight)

    if #sortedAffixes == 0 then
        panel.emptyText:Show()
    else
        panel.emptyText:Hide()
    end

    for i, affix in ipairs(sortedAffixes) do
        local row = CreateFrame("Button", nil, panel.scrollChild)
        row:SetSize(panel.scrollChild:GetWidth(), AFFIX_ROW_HEIGHT)
        row:SetPoint("TOPLEFT", panel.scrollChild, "TOPLEFT", 0, -(i - 1) * AFFIX_ROW_HEIGHT)

        row.affixId = affix.id

        -- Highlight
        row.highlight = row:CreateTexture(nil, "BACKGROUND")
        row.highlight:SetAllPoints()
        row.highlight:SetTexture(1, 1, 1, 0.15)
        row.highlight:Hide()

        -- Hover highlight
        row.hoverTex = row:CreateTexture(nil, "HIGHLIGHT")
        row.hoverTex:SetAllPoints()
        row.hoverTex:SetTexture(1, 1, 1, 0.08)

        -- Icon (round via SetPortraitToTexture)
        local iconSize = AFFIX_ROW_HEIGHT - 4
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(iconSize, iconSize)
        row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
        if affix.icon then
            SetPortraitToTexture(row.icon, affix.icon)
        else
            SetPortraitToTexture(row.icon, "Interface\\Icons\\INV_Misc_QuestionMark")
        end

        -- Round border overlay
        row.iconBorder = row:CreateTexture(nil, "OVERLAY")
        row.iconBorder:SetSize(iconSize + 32, iconSize + 32)
        row.iconBorder:SetPoint("CENTER", row.icon, "CENTER")
        row.iconBorder:SetTexture("Interface\\AddOns\\ProjectEbonhold\\assets\\roundborder")

        -- Name and count with tier coloring
        row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.nameText:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.nameText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.nameText:SetJustifyH("LEFT")
        row.nameText:SetWordWrap(false)
        row.nameText:SetFont("Fonts\\FRIZQT__.TTF", 10, "")

        local fullName = affix.name or ("Affix " .. affix.id)
        local baseName, tier = ParseAffixNameAndTier(fullName)
        local isUnique = IsUniqueAffix(fullName)
        local tierColor = TIER_COLORS[tier] or TIER_COLORS[1]

        -- Build colored display name
        local displayName
        local romanNumerals = { [1] = "I", [2] = "II", [3] = "III", [4] = "IV", [5] = "V" }
        local tierStr = romanNumerals[tier] or ""

        -- Capitalize base name
        local prettyBase = baseName:gsub("(%a)([%w]*)", function(first, rest)
            return first:upper() .. rest
        end)

        if isUnique then
            -- Unique: name in legendary orange, tier in its own color
            local lc = LEGENDARY_COLOR
            local tc = tierColor
            if tierStr ~= "" then
                displayName = string.format("|cff%02x%02x%02x%s|r |cff%02x%02x%02x%s|r",
                    lc[1]*255, lc[2]*255, lc[3]*255, prettyBase,
                    tc[1]*255, tc[2]*255, tc[3]*255, tierStr)
            else
                displayName = string.format("|cff%02x%02x%02x%s|r",
                    lc[1]*255, lc[2]*255, lc[3]*255, prettyBase)
            end
        else
            -- Normal: entire name colored by tier
            local tc = tierColor
            displayName = string.format("|cff%02x%02x%02x%s|r",
                tc[1]*255, tc[2]*255, tc[3]*255, fullName)
        end

        -- Append equipped count
        local eqCount = equippedCounts[affix.id] or 0
        if eqCount > 1 then
            displayName = displayName .. "  |cffff4444x" .. eqCount .. "|r"
        elseif eqCount == 1 then
            displayName = displayName .. "  |cff00ff00x" .. eqCount .. "|r"
        end
        row.nameText:SetText(displayName)

        -- Store item list for tooltip
        row.equippedItems = equippedItems[affix.id] or {}
        row.eqCount = eqCount

        -- Click to select
        row:SetScript("OnClick", function()
            -- Deselect all
            for _, r in ipairs(panel.affixRows) do
                r.highlight:Hide()
            end
            -- Select this one
            row.highlight:Show()
            ExtractionUI.selectedAffixId = affix.id
            panel.confirmBtn:Enable()
            -- Show cost from affix data directly
            local coinStr = affix.cost and FormatCopperSmall(affix.cost) or ""
            panel.confirmBtn:SetText("Confirm  " .. coinStr)
            -- Store apply cost for the main button display
            ExtractionService.applyCost = affix.cost
            UpdateCostDisplay()
        end)

        -- Tooltip with spell info + equipped items
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetSpellByID(affix.id)
            if self.eqCount > 0 then
                GameTooltip:AddLine(" ")
                if self.eqCount > 1 then
                    GameTooltip:AddLine("Equipped on " .. self.eqCount .. " items (does not stack!):", 1, 0.3, 0.3)
                else
                    GameTooltip:AddLine("Equipped on:", 0.3, 1, 0.3)
                end
                for _, itemStr in ipairs(self.equippedItems) do
                    GameTooltip:AddLine("  " .. itemStr, 1, 1, 1)
                end
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)

        panel.affixRows[i] = row
    end
end

function ExtractionUI.ShowSidePanel()
    if not frame.sidePanel then
        frame.sidePanel = CreateSidePanel()
    end
    ExtractionService.RequestLearnedAffixes()
    ExtractionUI.PopulateSidePanel()
    frame.sidePanel:Show()
end

------------------------------------------------------------
-- Slash command to open the UI
------------------------------------------------------------

SLASH_EXTRACTION1 = "/extraction"
SLASH_EXTRACTION2 = "/affix"
SlashCmdList["EXTRACTION"] = function()
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
    end
end

-- Expose toggle for other UI elements
function ExtractionUI.Toggle()
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
    end
end

------------------------------------------------------------
-- Gossip-based open/close
------------------------------------------------------------

local gossipEventFrame = CreateFrame("Frame")
gossipEventFrame:RegisterEvent("GOSSIP_SHOW")
gossipEventFrame:RegisterEvent("GOSSIP_CLOSED")
gossipEventFrame:SetScript("OnEvent", function(self, event)
    if event == "GOSSIP_SHOW" then
        -- Only process if GossipFrame is actually visible (real gossip interaction)
        if not GossipFrame or not GossipFrame:IsShown() then
            return
        end

        local npcName = GossipFrameNpcNameText and GossipFrameNpcNameText:GetText()
        if npcName == "Enchanted Anvil" then
            isInExtractionGossip = true
            if GossipFrame then
                GossipFrame:SetAlpha(0)
                GossipFrame:EnableMouse(false)
                GossipFrame:ClearAllPoints()
                GossipFrame:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 1000, -1000)
            end
            frame:Show()
        else
            if isInExtractionGossip then
                isInExtractionGossip = false
                frame:Hide()
            end
        end
    elseif event == "GOSSIP_CLOSED" then
        local wasInExtractionGossip = isInExtractionGossip
        isInExtractionGossip = false
        if wasInExtractionGossip and GossipFrame then
            GossipFrame:SetAlpha(1)
            GossipFrame:EnableMouse(true)
            GossipFrame:ClearAllPoints()
            GossipFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
        end
        if wasInExtractionGossip then
            frame:Hide()
        end
    end
end)

-- Close extraction when other UI panels open
local function CloseExtractionIfOpen()
    if frame and frame:IsShown() then
        -- Reset GossipFrame properly
        if GossipFrame then
            GossipFrame:SetAlpha(1)
            GossipFrame:EnableMouse(true)
            GossipFrame:ClearAllPoints()
            GossipFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
        end
        isInExtractionGossip = false
        if GossipFrameCloseButton then
            GossipFrameCloseButton:Click()
        end
        frame:Hide()
    end
end

local framesToWatch = {
    "CharacterFrame",
    "TalentFrame",
    "SpellBookFrame",
    "QuestLogFrame",
    "QuestLogDetailFrame",
    "FriendsFrame",
    "PVPFrame",
    "AchievementFrame",
    "GuildFrame",
    "LFGParentFrame",
    "PlayerTalentFrame",
    "LFDParentFrame",
    "WorldMapFrame",
    "GameMenuFrame",
}

for _, frameName in ipairs(framesToWatch) do
    local f = _G[frameName]
    if f then
        f:HookScript("OnShow", CloseExtractionIfOpen)
    end
end
