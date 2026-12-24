local _, ns = ...
local Window = {}
ns.Window = Window
local T = ns.Localization.Text
local text, skin = ns.Widgets.Text, ns.Widgets.Skin
local floor, max = math.floor, math.max
local rows, slots, separators, headings = {}, {}, {}, {}
local panel, content, gridContent, scroll, empty, footer, search
local preview, previewEmpty, returnAll, collectAll
local header, close, title, languageLabel, languageDropdown
local columnsLabel, columnsDropdown, sizeLabel, sizeDropdown
local manualCheck, manualLabel
local categoryInput, addCategory, categoryMenu, removeCategory, categoryError
local managedCategory, menuCategory, menuCategoryRevision
local categoryInputInvalid = false
local sections, offsets = {}, {}
local settingsMode = false
local query = ""
local movingKey
local textLocale, textRevision, menuPreference, menuColumns, menuSize
local previousGrid, previousRows = {}, {}
local gridColumns, gridSize
local rowsFiltering, rowsMovingKey, rowsLocale, rowsRevision, rowsCategoryRevision
local popupManual, popupAnchor, popupOffsetX, popupOffsetY, popupX, popupY, popupScale
local WIDTH, HEIGHT = 780, 650
local LEFT_WIDTH, RIGHT_WIDTH = 308, 384
local PADDING, ROW_HEIGHT, CATEGORY_ROW_HEIGHT, GROUP_GAP = 3, 38, 58, 9
local HEADING_HEIGHT, SECTION_GAP = 26, 6

local function savePosition()
    local point, _, relativePoint, x, y = panel:GetPoint()
    ns.Settings.SetPosition(point, relativePoint, x, y)
end

local function buttonStatus(entry)
    if ns.Compatibility.GetShown(entry.button) ~= true then return "STATUS_HIDDEN" end
    if entry.collected then return "STATUS_POPUP" end
    local parent = entry.button:GetParent()
    while ns.Compatibility.IsReadable(parent) do
        if parent == Minimap or parent == MinimapBackdrop then return "STATUS_MINIMAP" end
        parent = parent:GetParent()
    end
    return "STATUS_ORIGINAL"
end

local function revealRow(key)
    for _, row in ipairs(rows) do
        if row:IsShown() and row.entry.key == key then
            local current, height = scroll:GetVerticalScroll(), scroll:GetHeight()
            if row.listTop < current then
                scroll:SetVerticalScroll(row.listTop)
            elseif row.listTop + row.listHeight > current + height then
                scroll:SetVerticalScroll(row.listTop + row.listHeight - height)
            end
            return
        end
    end
end

local function rowAt(index, entry)
    local row = rows[index]
    if row then
        row.entry = entry
        return row
    end
    row = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
    -- SetupMenu can evaluate the selected category before the row is shown.
    row.entry = entry
    ns.Widgets.Layer(row, content)
    row:SetSize(26, 26)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("TOPLEFT", 30, -5)
    row.label = text(row, "GameFontHighlight", "", 60, -5, true)
    row.label:SetWidth(RIGHT_WIDTH - 190)
    row.label:SetHeight(16)
    row.status = text(row, "GameFontDisableSmall", "", 60, -22)
    row.status:SetWidth(RIGHT_WIDTH - 190)
    row:SetHitRectInsets(0, -(RIGHT_WIDTH - 154), 0, -(ROW_HEIGHT - 26))
    row:SetScript("OnClick", function(self) ns.App.SetException(self.entry.key, self:GetChecked()) end)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.entry.label)
        GameTooltip:AddLine(self.entry.key, 0.65, 0.65, 0.65, true)
        if ns.Compatibility.GetShown(self.entry.button) == false then GameTooltip:AddLine(T("HIDDEN"), 1, 0.8, 0.3) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.move = ns.Widgets.Button(row, "", 112)
    row.move:SetPoint("TOPLEFT", RIGHT_WIDTH - 150, -6)
    row.move:SetScript("OnClick", function()
        local key = row.entry.key
        local source = movingKey
        if not source then
            movingKey = key
            Window.Refresh()
        else
            movingKey = nil
            if source == key then
                Window.Refresh()
            else
                ns.App.MoveButton(source, key)
                revealRow(source)
            end
        end
    end)
    row.category = ns.Widgets.Dropdown(row, nil)
    row.category:SetPoint("TOPLEFT", RIGHT_WIDTH - 150, -30)
    row.category:SetWidth(112)
    row.category:SetupMenu(function(_, root)
        local function selected(value) return ns.Settings.GetButtonCategory(row.entry.key) == value end
        local function choose(value)
            local key = row.entry.key
            ns.App.SetButtonCategory(key, value)
            revealRow(key)
        end
        ns.Widgets.Radio(root, T("UNCATEGORIZED"), selected, choose, "")
        for _, name in ipairs(ns.Settings.GetCategories()) do
            ns.Widgets.Radio(root, name, selected, choose, name)
        end
    end)
    rows[index] = row
    return row
end

-- Copy the image, never reparent a region owned by another addon.
local function readIcon(candidate)
    if not ns.Compatibility.IsPublic(candidate) then return end
    local kind = type(candidate)
    if kind == "string" or kind == "number" then return candidate end
    if (kind == "table" or kind == "userdata") and ns.Compatibility.IsReadable(candidate) then
        local getTexture = candidate.GetTexture
        if not ns.Compatibility.IsPublic(getTexture) or type(getTexture) ~= "function" then return end
        local texture = getTexture(candidate)
        if ns.Compatibility.IsPublic(texture) and texture then
            local getCoords = candidate.GetTexCoord
            return texture, ns.Compatibility.IsPublic(getCoords) and type(getCoords) == "function" and candidate or nil
        end
    end
end

local function regionIcon(...)
    for index = 1, select("#", ...) do
        local region = select(index, ...)
        if ns.Compatibility.IsReadable(region) and region:IsObjectType("Texture") then
            local texture = region:GetTexture()
            if ns.Compatibility.IsPublic(texture) and texture then return texture, region end
        end
    end
end

local function buttonIcon(button)
    if not ns.Compatibility.IsReadable(button) then return end
    local texture, source = readIcon(button.icon)
    if texture then return texture, source end
    texture, source = readIcon(button.Icon)
    if texture then return texture, source end
    if button.GetNormalTexture then
        texture, source = readIcon(button:GetNormalTexture())
        if texture then return texture, source end
    end
    return regionIcon(button:GetRegions())
end

local function updateIconCoords(row, ...)
    for index = 1, select("#", ...) do
        if not ns.Compatibility.IsPublic(select(index, ...)) then return updateIconCoords(row, 0, 1, 0, 1) end
    end
    local coords = row.iconCoords
    local count = select("#", ...)
    if not coords then
        coords = {}
        row.iconCoords = coords
    end
    local changed = #coords ~= count
    for index = 1, count do
        local value = select(index, ...)
        if coords[index] ~= value then
            coords[index] = value
            changed = true
        end
    end
    for index = count + 1, #coords do
        coords[index] = nil
    end
    if changed then row.icon:SetTexCoord(...) end
end

local function refreshRowIcon(row)
    local texture, source = buttonIcon(row.entry.button)
    texture = texture or "Interface\\Icons\\INV_Misc_QuestionMark"
    if texture ~= row.iconTexture then
        row.icon:SetTexture(texture)
        row.iconTexture = texture
    end
    if source then
        updateIconCoords(row, source:GetTexCoord())
    else
        updateIconCoords(row, 0, 1, 0, 1)
    end
end

function Window.CreateSlot()
    local slot = CreateFrame("Frame", nil, gridContent)
    slot:SetFrameStrata(gridContent:GetFrameStrata())
    slot:SetFrameLevel(gridContent:GetFrameLevel() + 1)
    local size = ns.Settings.GetIconSize()
    slot:SetSize(size, size)
    slots[#slots + 1] = slot
    return slot
end

function Window.GridMetrics(count, columnLimit, size)
    size = size or ns.Settings.DEFAULT_ICON_SIZE
    local columns = math.min(columnLimit, max(1, count))
    if columns < 1 then columns = 1 end
    local rows = max(1, math.ceil(count / columns))
    local width = count == 0 and 210 or columns * size + PADDING * 2
    return columns, rows, width, rows * size + PADDING * 2
end

-- The named side is where the window sits relative to the launcher.
-- The returned point is the window edge that touches that side.
local POPUP_POINTS = {
    LEFT = { "RIGHT", "LEFT", -6, 0 },
    RIGHT = { "LEFT", "RIGHT", 6, 0 },
    TOP = { "BOTTOM", "TOP", 0, 6 },
    BOTTOM = { "TOP", "BOTTOM", 0, -6 },
}

function Window.PopupPoint(anchor, x, y)
    local spec = POPUP_POINTS[anchor]
    return spec[1], spec[2], spec[3] + x, spec[4] + y
end

function Window.PositionPopup()
    local launcher = ns.MinimapButton.GetFrame()
    if not panel or not launcher then return false end
    local target = settingsMode and preview or panel
    local point, relative, x, y
    if ns.Settings.GetPopupManual() then
        point, relative, x, y = Window.PopupPoint(
            ns.Settings.GetPopupAnchor(),
            ns.Settings.GetPopupOffsetX(),
            ns.Settings.GetPopupOffsetY()
        )
    else
        local centerX, centerY = launcher:GetCenter()
        if not centerX or not centerY then return false end
        local scale = launcher:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local right = centerX * scale > UIParent:GetWidth() / 2
        local top = centerY * scale > UIParent:GetHeight() / 2
        point = (top and "TOP" or "BOTTOM") .. (right and "RIGHT" or "LEFT")
        relative = (top and "TOP" or "BOTTOM") .. (right and "LEFT" or "RIGHT")
        x, y = right and -6 or 6, 0
    end
    target:ClearAllPoints()
    target:SetPoint(point, launcher, relative, x, y)
    return true
end

-- Keep the manual order within each category and share group order with settings.
local function orderedGroups(entries, includeEmpty)
    local names = ns.Settings.GetCategories()
    local byCategory = { [""] = {} }
    for _, name in ipairs(names) do
        byCategory[name] = {}
    end
    for _, entry in ipairs(entries) do
        local bucket = byCategory[ns.Settings.GetButtonCategory(entry.key)]
        bucket[#bucket + 1] = entry
    end
    local groups = {}
    for _, name in ipairs(names) do
        local bucket = byCategory[name]
        if includeEmpty or #bucket > 0 then groups[#groups + 1] = { name = name, entries = bucket } end
    end
    if #byCategory[""] > 0 then groups[#groups + 1] = { name = "", entries = byCategory[""] } end
    return groups
end

local function gridGroups(grid, limit, size)
    local groups, width, height = orderedGroups(grid, false), size, 0
    for index, group in ipairs(groups) do
        local columns, rows = Window.GridMetrics(#group.entries, limit, size)
        if index > 1 then height = height + GROUP_GAP end
        group.columns, group.top = columns, height
        width = max(width, columns * size)
        height = height + rows * size
    end
    if #grid == 0 then return groups, 210 - PADDING * 2, size end
    return groups, width, height
end

local function placeSeparator(index, width, top)
    local line = separators[index]
    if not line then
        line = gridContent:CreateTexture(nil, "BACKGROUND")
        line:SetTexture("Interface\\Buttons\\WHITE8X8")
        line:SetVertexColor(0.58, 0.48, 0.32, 0.55)
        separators[index] = line
    end
    line:SetSize(width, 1)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -top)
    line:Show()
end

local function layout(gridCount, gridWidth, gridHeight)
    panel:SetBackdropColor(0.055, 0.05, 0.045, settingsMode and 0.80 or 0.88)
    header:SetShown(settingsMode)
    close:SetShown(settingsMode)
    search:SetShown(settingsMode)
    footer:SetShown(settingsMode)
    returnAll:SetShown(settingsMode)
    collectAll:SetShown(settingsMode)
    languageLabel:SetShown(settingsMode)
    languageDropdown:SetShown(settingsMode)
    columnsLabel:SetShown(settingsMode)
    columnsDropdown:SetShown(settingsMode)
    sizeLabel:SetShown(settingsMode)
    sizeDropdown:SetShown(settingsMode)
    manualCheck:SetShown(settingsMode)
    manualLabel:SetShown(settingsMode)
    for _, block in ipairs(sections) do
        block:SetShown(settingsMode)
    end
    scroll:SetShown(settingsMode)
    local target = settingsMode and preview or panel
    if gridContent:GetParent() ~= target then
        gridContent:SetParent(target)
        gridContent:ClearAllPoints()
        gridContent:SetPoint("TOPLEFT", target, "TOPLEFT", PADDING, -PADDING)
        gridContent:SetFrameLevel(target:GetFrameLevel() + 1)
        for _, slot in ipairs(slots) do
            slot:SetFrameLevel(gridContent:GetFrameLevel() + 1)
        end
        for _, entry in ipairs(ns.Buttons.All()) do
            if entry.collected then ns.Collection.Anchor(entry) end
        end
    end
    gridContent:Show()
    preview:SetShown(settingsMode)
    local width = gridWidth + PADDING * 2
    target:SetSize(width, gridHeight + PADDING * 2)
    gridContent:SetSize(gridWidth, gridHeight)
    previewEmpty:SetShown(settingsMode and gridCount == 0)
    previewEmpty:SetWidth(width - PADDING * 2)
    scroll:ClearAllPoints()
    empty:ClearAllPoints()
    empty:SetParent(settingsMode and sections[3] or panel)
    if settingsMode then
        panel:SetSize(WIDTH, HEIGHT)
        scroll:SetPoint("TOPLEFT", sections[3], "TOPLEFT", 12, -90)
        scroll:SetPoint("BOTTOMRIGHT", sections[3], "BOTTOMRIGHT", -26, 12)
        content:SetWidth(RIGHT_WIDTH - 38)
        empty:SetPoint("TOPLEFT", sections[3], "TOPLEFT", 12, -112)
        empty:SetWidth(RIGHT_WIDTH - 38)
    else
        empty:SetPoint("CENTER", panel, "CENTER", 0, 0)
        empty:SetWidth(width - PADDING * 2)
    end
    local bar = scroll.ScrollBar or _G["CompactAddonButtonsScrollScrollBar"]
    if bar then bar:SetShown(settingsMode) end
end

local function writeText(widget, value)
    if widget:GetText() ~= value then widget:SetText(value) end
end

local function updateChrome(canReturn, canCollect)
    if returnAll:IsEnabled() ~= canReturn then returnAll:SetEnabled(canReturn) end
    if collectAll:IsEnabled() ~= canCollect then collectAll:SetEnabled(canCollect) end
    local hint = movingKey and "MOVE_HINT" or "EXCEPTIONS"
    writeText(footer, ns.App.IsPending() and T("COMBAT") or (settingsMode and T(hint) or T("HINT")))
end

-- Compare actual fields instead of building a signature string on every scan.
local function entriesChanged(previous, entries, settings)
    local previousCount = previous.count or 0
    local changed = previousCount ~= #entries
    for index, entry in ipairs(entries) do
        local category = ns.Settings.GetButtonCategory(entry.key)
        local state = previous[index]
        if not state then
            state = {}
            previous[index] = state
        end
        if state.entry ~= entry or state.category ~= category then
            state.entry, state.category = entry, category
            changed = true
        end
        if settings then
            local status = buttonStatus(entry)
            local exception = ns.Settings.IsException(entry.key)
            if state.label ~= entry.label or state.status ~= status or state.exception ~= exception then
                state.label, state.status, state.exception = entry.label, status, exception
                changed = true
            end
        end
    end
    for index = #entries + 1, previousCount do
        local state = previous[index]
        state.entry, state.category, state.label, state.status, state.exception = nil, nil, nil, nil, nil
    end
    previous.count = #entries
    return changed
end

local function placePopup(force)
    local launcher = ns.MinimapButton.GetFrame()
    local manual = ns.Settings.GetPopupManual()
    local anchor = ns.Settings.GetPopupAnchor()
    local offsetX, offsetY = ns.Settings.GetPopupOffsetX(), ns.Settings.GetPopupOffsetY()
    local x, y, scale
    if launcher then
        x, y = launcher:GetCenter()
        scale = launcher:GetEffectiveScale()
    end
    if
        not force
        and manual == popupManual
        and anchor == popupAnchor
        and offsetX == popupOffsetX
        and offsetY == popupOffsetY
        and x == popupX
        and y == popupY
        and scale == popupScale
    then
        return
    end
    if not Window.PositionPopup() then return end
    popupManual, popupAnchor, popupOffsetX, popupOffsetY, popupX, popupY, popupScale =
        manual, anchor, offsetX, offsetY, x, y, scale
end

local function showHeading(index, group, top)
    local heading = headings[index]
    if not heading then
        heading = CreateFrame("Frame", nil, content)
        ns.Widgets.Layer(heading, content)
        heading:SetSize(RIGHT_WIDTH - 38, HEADING_HEIGHT)
        heading.label = text(heading, "GameFontNormal", "", 0, -3)
        heading.label:SetSize(RIGHT_WIDTH - 82, 16)
        heading.count = text(heading, "GameFontDisableSmall", "", 0, 0)
        heading.count:ClearAllPoints()
        heading.count:SetPoint("TOPRIGHT", 0, -5)
        local line = heading:CreateTexture(nil, "BACKGROUND")
        line:SetTexture("Interface\\Buttons\\WHITE8X8")
        line:SetVertexColor(0.58, 0.48, 0.32, 0.4)
        line:SetSize(RIGHT_WIDTH - 38, 1)
        line:SetPoint("BOTTOMLEFT", 0, 3)
        headings[index] = heading
    end
    heading:ClearAllPoints()
    heading:SetPoint("TOPLEFT", 0, -top)
    heading.label:SetText(group.name ~= "" and group.name or T("UNCATEGORIZED"))
    heading.count:SetText(tostring(#group.entries))
    heading:Show()
end

local function layoutSettingsRows(visible, categoryRevision)
    local count, groupCount, top = 0, 0, 0
    if settingsMode then
        local hasCategories = #ns.Settings.GetCategories() > 0
        local rowHeight = hasCategories and CATEGORY_ROW_HEIGHT or ROW_HEIGHT
        local groups = hasCategories and orderedGroups(visible, query == "") or { { entries = visible } }
        for _, group in ipairs(groups) do
            if hasCategories then
                if groupCount > 0 then top = top + SECTION_GAP end
                groupCount = groupCount + 1
                showHeading(groupCount, group, top)
                top = top + HEADING_HEIGHT
            end
            for _, entry in ipairs(group.entries) do
                count = count + 1
                local row = rowAt(count, entry)
                refreshRowIcon(row)
                row:ClearAllPoints()
                row.listTop, row.listHeight = top, rowHeight
                row:SetPoint("TOPLEFT", 0, -top)
                row.label:SetText(entry.label)
                row.status:SetText(T(buttonStatus(entry)))
                local shown = ns.Compatibility.GetShown(entry.button)
                row.label:SetTextColor(1, shown and 0.95 or 0.6, shown and 0.85 or 0.6)
                row:SetChecked(ns.Settings.IsException(entry.key))
                ns.Widgets.ButtonText(
                    row.move,
                    T(not movingKey and "MOVE" or (movingKey == entry.key and "MOVE_CANCEL" or "MOVE_HERE"))
                )
                row.move:SetEnabled(movingKey ~= nil or #ns.Buttons.All() > 1)
                row.category:SetShown(hasCategories)
                local category = ns.Settings.GetButtonCategory(entry.key)
                if
                    hasCategories
                    and (
                        row.menuCategory ~= category
                        or row.menuRevision ~= categoryRevision
                        or row.menuLocale ~= textLocale
                        or row.menuTextRevision ~= textRevision
                    )
                then
                    row.category:GenerateMenu()
                    row.menuCategory, row.menuRevision = category, categoryRevision
                    row.menuLocale, row.menuTextRevision = textLocale, textRevision
                end
                row:Show()
                top = top + rowHeight
            end
        end
        content:SetHeight(max(1, top))
    end
    for i = count + 1, #rows do
        rows[i]:Hide()
    end
    for i = groupCount + 1, #headings do
        headings[i]:Hide()
    end
    return groupCount > 0
end

local function layoutPopupGrid(grid, columns, size)
    local groups, gridWidth, gridHeight = gridGroups(grid, columns, size)
    layout(#grid, gridWidth, gridHeight)
    local activeSlots = {}
    for groupIndex, group in ipairs(groups) do
        if groupIndex > 1 then placeSeparator(groupIndex - 1, gridWidth, group.top - floor(GROUP_GAP / 2)) end
        for index, entry in ipairs(group.entries) do
            local slot = entry.slot
            local x = ((index - 1) % group.columns) * size
            local y = group.top + floor((index - 1) / group.columns) * size
            slot:ClearAllPoints()
            slot:SetPoint("TOPLEFT", x, -y)
            slot:SetSize(size, size)
            ns.Collection.Size(entry, size / ns.Settings.DEFAULT_ICON_SIZE)
            activeSlots[slot] = true
        end
    end
    for index = max(1, #groups), #separators do
        separators[index]:Hide()
    end
    -- Do not hide and re-show every button on each scan: addon OnShow/OnHide scripts
    -- may have side effects, even though the visible layout has not changed.
    for _, slot in ipairs(slots) do
        slot:SetShown(activeSlots[slot] == true)
    end
end

function Window.IsShown() return panel ~= nil and panel:IsShown() end
function Window.GetPopupFrame() return settingsMode and preview or panel end

function Window.Refresh(force)
    if not panel or InCombatLockdown() then return end
    Window.RefreshTexts()
    -- Keep the hidden popup ready for combat, but defer hidden settings layout.
    if settingsMode and not force and not panel:IsShown() then return end
    local visible, grid = {}, {}
    local size = ns.Settings.GetIconSize()
    local canReturn, canCollect = false, false
    for _, entry in ipairs(ns.Buttons.All()) do
        local shown = ns.Compatibility.GetShown(entry.button)
        if shown and entry.collected and not entry.needsAnchor then
            grid[#grid + 1] = entry
            if entry.needsSize then ns.Collection.Size(entry, size / ns.Settings.DEFAULT_ICON_SIZE) end
        end
        if shown ~= nil and settingsMode then
            local isException = ns.Settings.IsException(entry.key)
            canReturn = canReturn or not isException
            canCollect = canCollect or isException
            if ns.Buttons.Matches(entry, query) then visible[#visible + 1] = entry end
        end
    end
    local columns = ns.Settings.GetColumns()
    local categoryRevision = ns.Settings.GetCategoryRevision()
    local gridChanged = entriesChanged(previousGrid, grid, false) or force or gridColumns ~= columns or gridSize ~= size
    local settingsChanged = force
    if settingsMode then
        local filtering = query ~= ""
        settingsChanged = entriesChanged(previousRows, visible, true)
            or force
            or rowsFiltering ~= filtering
            or rowsMovingKey ~= movingKey
            or rowsLocale ~= textLocale
            or rowsRevision ~= textRevision
            or rowsCategoryRevision ~= categoryRevision
        rowsFiltering, rowsMovingKey = filtering, movingKey
        rowsLocale, rowsRevision, rowsCategoryRevision = textLocale, textRevision, categoryRevision
    end
    if gridChanged then
        gridColumns, gridSize = columns, size
        layoutPopupGrid(grid, columns, size)
    end
    if settingsChanged then
        local hasHeadings = layoutSettingsRows(visible, categoryRevision)
        if settingsMode then
            empty:SetShown(#visible == 0 and not hasHeadings)
            local range = max(0, content:GetHeight() - scroll:GetHeight())
            local top = scroll:GetVerticalScroll()
            if top > range then scroll:SetVerticalScroll(range) end
        end
    elseif settingsMode then
        for _, row in ipairs(rows) do
            if row:IsShown() then refreshRowIcon(row) end
        end
    end
    if gridChanged and not settingsMode then empty:SetShown(#grid == 0) end
    updateChrome(canReturn, canCollect)
    placePopup(gridChanged)
end

local function setMode(value)
    movingKey = nil
    settingsMode = value
    if settingsMode then
        local point, relative, x, y = ns.Settings.GetPosition()
        panel:ClearAllPoints()
        panel:SetPoint(point, UIParent, relative, x, y)
    end
    scroll:SetVerticalScroll(0)
    Window.Refresh(true)
end

function Window.Toggle(settings)
    if panel:IsShown() and settings == settingsMode then
        panel:Hide()
        return
    end
    setMode(settings == true)
    panel:Show()
end

function Window.ToggleCombatPopup()
    if settingsMode or not gridColumns or panel:IsProtected() then return false end
    panel:SetShown(not panel:IsShown())
    return true
end

function Window.PrepareForCombat()
    -- PLAYER_REGEN_DISABLED fires before lockdown. Restore the popup layout
    -- while the grid can still be moved out of the settings preview.
    if InCombatLockdown() then return end
    if settingsMode then
        panel:Hide()
        setMode(false)
    elseif panel:IsProtected() then
        panel:Hide()
    end
end

function Window.Close()
    if panel then panel:Hide() end
end

local function section(key, left, top, width, height)
    local block = CreateFrame("Frame", nil, panel)
    ns.Widgets.Layer(block, panel)
    block:SetPoint("TOPLEFT", left, -top)
    block:SetSize(width, height)
    block.titleKey = key
    block.title = text(block, "GameFontNormal", T(key), 0, 0)
    local line = block:CreateTexture(nil, "BACKGROUND")
    line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetVertexColor(0.5, 0.43, 0.3, 0.5)
    line:SetPoint("TOPLEFT", 0, -23)
    line:SetSize(width, 1)
    sections[#sections + 1] = block
    return block
end

local function offsetSlider(parent, axis, top)
    local slider = ns.Widgets.Slider(parent, LEFT_WIDTH - 24)
    slider:SetPoint("TOPLEFT", 12, -top)
    slider.axis = axis
    slider.label = text(parent, "GameFontHighlight", "", 0, -(top - 22))
    slider:SetValue(axis == "X" and ns.Settings.GetPopupOffsetX() or ns.Settings.GetPopupOffsetY())
    slider:SetScript("OnValueChanged", function(self, value)
        local integer = math.floor(value + 0.5)
        if self:GetValue() ~= integer then
            self:SetValue(integer)
            return
        end
        local current = axis == "X" and ns.Settings.GetPopupOffsetX() or ns.Settings.GetPopupOffsetY()
        if integer == current then return end
        if axis == "X" then
            ns.App.SetPopup(nil, integer, nil)
        else
            ns.App.SetPopup(nil, nil, integer)
        end
    end)
    offsets[#offsets + 1] = slider
end

local function createCategoryEditor(parent)
    local function create()
        local name = ns.Settings.AddCategory(categoryInput:GetText())
        categoryInputInvalid = name == nil
        if name then
            managedCategory = name
            categoryInput:SetText("")
            categoryInput:ClearFocus()
        end
        Window.Refresh()
    end
    categoryInput = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    ns.Widgets.Layer(categoryInput, parent)
    categoryInput:SetPoint("TOPLEFT", 8, -34)
    categoryInput:SetSize(194, 22)
    categoryInput:SetAutoFocus(false)
    categoryInput:SetMaxLetters(32)
    categoryInput:SetScript("OnEnterPressed", create)
    categoryInput:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    categoryInput:SetScript("OnTextChanged", function(self)
        if self.hint then self.hint:SetShown(self:GetText() == "") end
        categoryInputInvalid = false
        if categoryError then categoryError:Hide() end
    end)
    categoryInput.hint = text(categoryInput, "GameFontDisableSmall", T("CATEGORY_NAME"), 0, -5)
    addCategory = ns.Widgets.Button(parent, T("CATEGORY_ADD"), 100)
    addCategory:SetPoint("TOPRIGHT", 0, -34)
    addCategory:SetScript("OnClick", create)

    categoryMenu = ns.Widgets.Dropdown(parent, nil)
    categoryMenu:SetPoint("TOPLEFT", 0, -64)
    categoryMenu:SetWidth(201)
    categoryMenu:SetupMenu(function(_, root)
        local function selected(value) return managedCategory == value end
        local function choose(value)
            managedCategory = value
            Window.RefreshTexts()
        end
        for _, name in ipairs(ns.Settings.GetCategories()) do
            ns.Widgets.Radio(root, name, selected, choose, name)
        end
    end)
    removeCategory = ns.Widgets.Button(parent, T("CATEGORY_REMOVE"), 100)
    removeCategory:SetPoint("TOPRIGHT", 0, -64)
    removeCategory:SetScript("OnClick", function()
        if ns.Settings.RemoveCategory(managedCategory) then Window.Refresh() end
    end)
    categoryError = text(parent, "GameFontDisableSmall", T("CATEGORY_INVALID"), 0, -93)
    categoryError:SetWidth(LEFT_WIDTH)
    categoryError:Hide()
end

function Window.Create()
    panel = CreateFrame("Frame", "CompactAddonButtonsWindow", UIParent, "BackdropTemplate")
    panel:Hide()
    panel:SetSize(WIDTH, HEIGHT)
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    skin(panel)
    local point, relative, x, y = ns.Settings.GetPosition()
    panel:SetPoint(point, UIParent, relative, x, y)
    tinsert(UISpecialFrames, "CompactAddonButtonsWindow")

    -- Reuse the real icon grid while the owner remains the settings window.
    -- Parenting the preview to it also closes both windows through Escape.
    preview = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    preview:SetFrameStrata(panel:GetFrameStrata())
    preview:SetFrameLevel(panel:GetFrameLevel() + 1)
    preview:SetClampedToScreen(true)
    preview:EnableMouse(true)
    skin(preview)
    preview:SetBackdropColor(0.055, 0.05, 0.045, 0.88)
    preview:Hide()
    previewEmpty = text(preview, "GameFontDisable", T("EMPTY"), 0, 0)
    previewEmpty:ClearAllPoints()
    previewEmpty:SetPoint("CENTER", preview, "CENTER", 0, 0)

    header = CreateFrame("Frame", nil, panel)
    ns.Widgets.Layer(header, panel)
    header:SetPoint("TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", -40, 0)
    header:SetHeight(42)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() panel:StartMoving() end)
    header:SetScript("OnDragStop", function()
        panel:StopMovingOrSizing()
        savePosition()
    end)
    title = text(header, "GameFontNormalLarge", T("TITLE"), 16, -14, true)
    close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    ns.Widgets.Layer(close, header)
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() panel:Hide() end)

    local general = section("SECTION_GENERAL", 24, 58, LEFT_WIDTH, 198)
    local position = section("SECTION_POSITION", 24, 275, LEFT_WIDTH, 228)
    local buttons = section("SECTION_BUTTONS", 372, 58, RIGHT_WIDTH, HEIGHT - 106)
    createCategoryEditor(section("SECTION_CATEGORIES", 24, 509, LEFT_WIDTH, 124))
    local divider = buttons:CreateTexture(nil, "BACKGROUND")
    divider:SetTexture("Interface\\Buttons\\WHITE8X8")
    divider:SetVertexColor(0.5, 0.43, 0.3, 0.5)
    divider:SetPoint("TOPLEFT", panel, "TOPLEFT", 350, -58)
    divider:SetSize(1, HEIGHT - 106)

    languageLabel = text(general, "GameFontHighlight", T("LANGUAGE"), 0, -36)
    languageDropdown = ns.Widgets.Dropdown(general, "CompactAddonButtonsLanguage")
    languageDropdown:SetPoint("TOPLEFT", 0, -54)
    languageDropdown:SetWidth(LEFT_WIDTH)
    languageDropdown:SetupMenu(function(_, root)
        local function selected(value) return ns.Settings.GetLanguage() == value end
        local function choose(value) ns.App.SetLanguage(value) end
        ns.Widgets.Radio(root, T("AUTO_LANGUAGE"), selected, choose, "auto")
        for _, language in ipairs(ns.Localization.GetLanguages()) do
            root:CreateRadio(language.name, selected, choose, language.locale)
        end
        local preference = ns.Settings.GetLanguage()
        if preference ~= "auto" and not ns.Localization.IsSupported(preference) then
            ns.Widgets.Radio(root, preference, selected, choose, preference):SetEnabled(false)
        end
    end)

    columnsLabel = text(general, "GameFontHighlight", T("BUTTONS_PER_ROW"), 0, -92)
    columnsDropdown = ns.Widgets.Dropdown(general, "CompactAddonButtonsColumns")
    columnsDropdown:SetPoint("TOPLEFT", 0, -110)
    columnsDropdown:SetWidth(LEFT_WIDTH)
    columnsDropdown:SetupMenu(function(_, root)
        local function selected(value) return ns.Settings.GetColumns() == value end
        local function choose(value) ns.App.SetColumns(value) end
        for value = ns.Settings.MIN_COLUMNS, ns.Settings.MAX_COLUMNS do
            ns.Widgets.Radio(root, tostring(value), selected, choose, value)
        end
    end)

    sizeLabel = text(general, "GameFontHighlight", T("ICON_SIZE"), 0, -146)
    sizeDropdown = ns.Widgets.Dropdown(general, "CompactAddonButtonsIconSize")
    sizeDropdown:SetPoint("TOPLEFT", 0, -164)
    sizeDropdown:SetWidth(LEFT_WIDTH)
    sizeDropdown:SetupMenu(function(_, root)
        local function selected(value) return ns.Settings.GetIconSize() == value end
        local function choose(value) ns.App.SetIconSize(value) end
        for value = ns.Settings.MIN_ICON_SIZE, ns.Settings.MAX_ICON_SIZE, ns.Settings.ICON_SIZE_STEP do
            ns.Widgets.Radio(root, tostring(value), selected, choose, value)
        end
    end)

    manualCheck = CreateFrame("CheckButton", "CompactAddonButtonsPopupManual", position, "UICheckButtonTemplate")
    ns.Widgets.Layer(manualCheck, position)
    manualCheck:SetSize(26, 26)
    manualCheck:SetPoint("TOPLEFT", 0, -36)
    manualCheck:SetChecked(ns.Settings.GetPopupManual())
    manualCheck:SetScript("OnClick", function(self) ns.App.SetPopupManual(self:GetChecked()) end)
    manualLabel = text(position, "GameFontHighlight", T("POPUP_MANUAL"), 30, -42)
    manualLabel:SetWidth(LEFT_WIDTH - 30)
    offsetSlider(position, "X", 100)
    offsetSlider(position, "Y", 170)

    search = CreateFrame("EditBox", nil, buttons, "InputBoxTemplate")
    ns.Widgets.Layer(search, buttons)
    search:SetSize(RIGHT_WIDTH - 20, 22)
    search:SetPoint("TOPLEFT", 8, -58)
    search:SetAutoFocus(false)
    search:SetMaxLetters(100)
    search:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        panel:Hide()
    end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:SetScript("OnTextChanged", function(self)
        query = self:GetText():lower()
        if self.hint then self.hint:SetShown(query == "") end
        scroll:SetVerticalScroll(0)
        Window.Refresh()
    end)
    search.hint = text(search, "GameFontDisableSmall", T("SEARCH"), 0, -5)
    panel:SetScript("OnHide", function()
        movingKey = nil
        preview:Hide()
        search:ClearFocus()
        categoryInput:ClearFocus()
        GameTooltip:Hide()
    end)

    -- Keep the icon grid outside the settings scroll frame so it cannot scroll or clip.
    gridContent = CreateFrame("Frame", nil, panel)
    -- Explicitly promote the whole hierarchy; a plain child may retain MEDIUM strata.
    gridContent:SetFrameStrata(panel:GetFrameStrata())
    gridContent:SetFrameLevel(panel:GetFrameLevel() + 1)
    gridContent:SetPoint("TOPLEFT", PADDING, -PADDING)
    gridContent:Hide()
    scroll = CreateFrame("ScrollFrame", "CompactAddonButtonsScroll", buttons, "UIPanelScrollFrameTemplate")
    ns.Widgets.Layer(scroll, buttons)
    scroll:SetPoint("TOPLEFT", 16, -228)
    scroll:SetPoint("BOTTOMRIGHT", -30, 52)
    content = CreateFrame("Frame", nil, scroll)
    ns.Widgets.Layer(content, scroll)
    content:SetSize(RIGHT_WIDTH - 38, 1)
    scroll:SetScrollChild(content)
    empty = text(panel, "GameFontDisable", T("EMPTY"), 24, -130)
    empty:SetWidth(330)
    empty:SetJustifyH("CENTER")
    footer = text(buttons, "GameFontDisableSmall", T("HINT"), 0, -32)
    footer:SetWidth(RIGHT_WIDTH)
    footer:SetJustifyH("LEFT")
    local function setAllExceptions(enabled)
        if not settingsMode then return end
        movingKey = nil
        ns.App.SetAllExceptions(enabled)
    end
    local actionWidth = (RIGHT_WIDTH - 8) / 2
    collectAll = ns.Widgets.Button(panel, T("COLLECT_ALL"), actionWidth)
    collectAll:SetPoint("BOTTOMLEFT", WIDTH - RIGHT_WIDTH - 24, 14)
    collectAll:SetScript("OnClick", function() setAllExceptions(false) end)
    returnAll = ns.Widgets.Button(panel, T("RETURN_ALL"), actionWidth)
    returnAll:SetPoint("BOTTOMRIGHT", -24, 14)
    returnAll:SetScript("OnClick", function() setAllExceptions(true) end)
end

function Window.GetFrame() return panel end
function Window.RefreshTexts()
    if not panel then return end
    local locale, revision = ns.Localization.GetLocale(), ns.Localization.GetRevision()
    local preference, columns = ns.Settings.GetLanguage(), ns.Settings.GetColumns()
    local size = ns.Settings.GetIconSize()
    local manual = ns.Settings.GetPopupManual()
    local changed = locale ~= textLocale or revision ~= textRevision
    if changed then
        title:SetText(T("TITLE"))
        empty:SetText(T("EMPTY"))
        previewEmpty:SetText(T("EMPTY"))
        search.hint:SetText(T("SEARCH"))
        categoryInput.hint:SetText(T("CATEGORY_NAME"))
        ns.Widgets.ButtonText(addCategory, T("CATEGORY_ADD"))
        ns.Widgets.ButtonText(removeCategory, T("CATEGORY_REMOVE"))
        categoryError:SetText(T("CATEGORY_INVALID"))
        ns.Widgets.ButtonText(returnAll, T("RETURN_ALL"))
        ns.Widgets.ButtonText(collectAll, T("COLLECT_ALL"))
        languageLabel:SetText(T("LANGUAGE"))
        columnsLabel:SetText(T("BUTTONS_PER_ROW"))
        sizeLabel:SetText(T("ICON_SIZE"))
        manualLabel:SetText(T("POPUP_MANUAL"))
        for _, block in ipairs(sections) do
            block.title:SetText(T(block.titleKey))
        end
    end
    if changed or preference ~= menuPreference then languageDropdown:GenerateMenu() end
    if changed or columns ~= menuColumns then columnsDropdown:GenerateMenu() end
    if changed or size ~= menuSize then sizeDropdown:GenerateMenu() end
    local categories = ns.Settings.GetCategories()
    local categoryRevision = ns.Settings.GetCategoryRevision()
    local found = false
    for _, category in ipairs(categories) do
        if managedCategory == category then found = true end
    end
    if not found then managedCategory = categories[1] end
    categoryMenu:SetShown(managedCategory ~= nil)
    removeCategory:SetShown(managedCategory ~= nil)
    categoryError:SetShown(categoryInputInvalid)
    if managedCategory and (changed or menuCategoryRevision ~= categoryRevision or menuCategory ~= managedCategory) then
        categoryMenu:GenerateMenu()
    end
    menuCategory, menuCategoryRevision = managedCategory, categoryRevision
    if manualCheck:GetChecked() ~= manual then manualCheck:SetChecked(manual) end
    for _, slider in ipairs(offsets) do
        local value = slider.axis == "X" and ns.Settings.GetPopupOffsetX() or ns.Settings.GetPopupOffsetY()
        if slider:GetValue() ~= value then slider:SetValue(value) end
        if slider:IsEnabled() ~= manual then
            slider:SetEnabled(manual)
            slider.label:SetTextColor(manual and 0.95 or 0.5, manual and 0.95 or 0.5, manual and 0.95 or 0.5)
        end
        writeText(slider.label, T("POPUP_OFFSET_" .. slider.axis) .. ": " .. tostring(value))
    end
    textLocale, textRevision, menuPreference, menuColumns, menuSize = locale, revision, preference, columns, size
end
