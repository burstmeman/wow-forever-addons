local frames = TestUI.frames
local function button(name, parent)
    local frame = CreateFrame("Button", name, parent or Minimap)
    frame.icon = true
    frame:SetSize(31, 29)
    frame:SetPoint("TOPLEFT", Minimap, "BOTTOMRIGHT", 13, -9)
    frame:SetPoint("BOTTOMRIGHT", Minimap, "CENTER", 7, 3)
    return frame
end
local clicked, hovered, dragged = 0, 0, 0
local alpha = button("LibDBIcon10_Alpha")
alpha.icon = alpha:CreateTexture()
alpha.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
alpha.icon:SetTexCoord(0.1, 0.2, 0.1, 0.8, 0.9, 0.2, 0.9, 0.8)
local hidden = button("LibDBIcon10_Hidden")
hidden:Hide()
local beta = button("BetaMinimapButton", MinimapBackdrop)
alpha:SetFrameStrata("MEDIUM")
alpha:SetFrameLevel(11)
alpha:SetFixedFrameStrata(true)
alpha:SetFixedFrameLevel(true)
beta:SetFrameStrata("HIGH")
beta:SetFrameLevel(23)
local native = button("MinimapZoomIn")
local plainNative = CreateFrame("Button", "PlainMinimapControl", Minimap)
local protected = button("ProtectedMinimapButton")
protected.protected = true
local forbidden = button("ForbiddenMinimapButton")
forbidden.IsForbidden = function() return true end
forbidden.GetName = function() error("forbidden object accessed") end
forbidden.HasAnySecretAspect = function() error("forbidden object accessed") end
local restricted = button("RestrictedMinimapButton")
restricted.HasAnySecretAspect = function() return true end
restricted.GetName = function() error("secret object accessed") end
local accessRestricted = button("AccessRestrictedMinimapButton")
accessRestricted.HasAccessConstraints = function() return true end
accessRestricted.GetName = function() error("access restricted object accessed") end
local scriptRestricted = button("ScriptRestrictedMinimapButton")
scriptRestricted.HasAnyForbiddenAspects = function() return true end
local anchorRestricted = button("AnchorRestrictedMinimapButton")
anchorRestricted.IsAnchoringRestricted = function() return true end
anchorRestricted.GetPoint = function() error("anchor restricted object accessed") end
local secretFields = button("SecretFieldsMinimapButton")
secretFields.HasSecretValues = function() return true end
secretFields.GetName = function() error("secret values accessed") end
local late = button("LateMinimapButton")
local nestedNative = button("ArbitraryNativeChild", native)
alpha:SetScript("OnClick", function() clicked = clicked + 1 end)
alpha:SetScript("OnEnter", function() hovered = hovered + 1 end)
local drag = function() dragged = dragged + 1 end
alpha:SetScript("OnDragStart", drag)
alpha:SetScript("OnDragStop", drag)
local lib = {
    GetButtonList = function() return { "Alpha", "Hidden" } end,
    GetMinimapButton = function(_, name) return name == "Alpha" and alpha or hidden end,
}
LibStub = function(name)
    assert(name == "LibDBIcon-1.0")
    return lib
end

-- Malformed persisted settings must recover before any frame is positioned.
CompactAddonButtonsDB = { exceptions = false, position = { "INVALID", "CENTER", 0, 0 }, angle = 0 / 0, columns = false }
local legacySettings
if TEST_LEGACY then
    legacySettings = {
        exceptions = { ["lib:LegacyOnly"] = true },
        angle = 131,
        position = { "TOP", "TOP", 15, -20 },
        columns = 99,
    }
    BetterAddonButtonsDB, CompactAddonButtonsDB = legacySettings, nil
else
    -- Stale legacy data must never overwrite an already existing current database.
    BetterAddonButtonsDB = { angle = 17 }
end
local ns = {}
TestUI.ns = ns
for line in io.lines(ADDON_PATH .. "/CompactAddonButtons.toc") do
    if line:match("%.lua$") then assert(loadfile(ADDON_PATH .. "/" .. line))("CompactAddonButtons", ns) end
end
local events
for _, frame in ipairs(frames) do
    if frame.events.PLAYER_LOGIN then events = frame end
end
local function fire(event, ...) events.scripts.OnEvent(events, event, ...) end
fire("ADDON_LOADED", "CompactAddonButtons")
local custom = button("UnusualButton", UIParent)
assert(CompactAddonButtons.RegisterButton("custom", "Custom", custom))
assert(not CompactAddonButtons.RegisterButton("custom", "Duplicate", button("UnusualDuplicate", UIParent)))
assert(not CompactAddonButtons.RegisterButton("different-key", "Duplicate", custom))
assert(not CompactAddonButtons.RegisterButton(nil, "Invalid", custom))
assert(not CompactAddonButtons.RegisterButton("forbidden", "Forbidden", forbidden))
assert(not CompactAddonButtons.RegisterButton("restricted", "Restricted", restricted))
local secret = {}
issecretvalue = function(value) return value == secret or value == "secret-key" end
assert(not CompactAddonButtons.RegisterButton("secret-key", "Key", custom))
assert(not CompactAddonButtons.RegisterButton("secret-label", "secret-key", custom))
assert(not CompactAddonButtons.RegisterButton("secret-frame", "Frame", secret))
issecretvalue = nil
local inaccessible = setmetatable({}, { __index = function() error("inaccessible table accessed") end })
canaccesstable = function(value) return value ~= inaccessible end
assert(not CompactAddonButtons.RegisterButton("inaccessible", "Table", inaccessible))
canaccesstable = nil
assert(not ns.App.IsReady(), "early registration must not create slots")
fire("PLAYER_LOGIN")
if TEST_LEGACY then
    assert(CompactAddonButtonsDB == legacySettings and CompactAddonButtonsDB.exceptions["lib:LegacyOnly"])
    assert(
        CompactAddonButtonsDB.angle == 131
            and CompactAddonButtonsDB.position[1] == "TOP"
            and CompactAddonButtonsDB.position[3] == 15
    )
else
    assert(CompactAddonButtonsDB.angle == 220 and CompactAddonButtonsDB.position[1] == "CENTER")
end
assert(BetterAddonButtonsDB == nil and BetterAddonButtons == CompactAddonButtons)
assert(ns.Settings.GetColumns() == 6, "invalid or migrated columns must default to six")
assert(not ns.Settings.GetPopupManual(), "the button window follows the screen until placement is chosen")
assert(
    ns.Settings.GetPopupAnchor() == "LEFT" and ns.Settings.GetPopupOffsetX() == 0 and ns.Settings.GetPopupOffsetY() == 0,
    "manual placement starts on the left, six pixels from the launcher"
)
assert(SLASH_COMPACTADDONBUTTONS1 == "/cab" and SLASH_COMPACTADDONBUTTONS3 == "/bab")
assert(#ns.Buttons.All() == 5, "discover LibDBIcon, fallback, backdrop, hidden, and custom buttons once")
assert(ns.Buttons.Find(alpha).key == "lib:Alpha")
assert(ns.Buttons.Find(beta).collected and ns.Buttons.Find(custom).collected)
assert(native:GetParent() == Minimap and protected:GetParent() == Minimap)
beta.HasAnySecretAspect = function() return true end
local originalIsShown = beta.IsShown
beta.IsShown = function() error("restricted button visibility accessed") end
ns.App.Scan()
beta:SetParent(Minimap)
assert(beta:GetParent() == Minimap and ns.Buttons.Find(beta).needsAnchor, "restricted moves must be deferred")
beta.IsShown = originalIsShown
beta.HasAnySecretAspect = nil
ns.App.Scan()
assert(ns.Buttons.Find(beta).collected and beta:GetParent() == ns.Buttons.Find(beta).slot)
assert(not ns.Buttons.Find(beta).needsAnchor, "the deferred anchor must clear after recovery")
beta.protected = true
assert(ns.App.SetIconSize(40))
assert(beta:GetScale() == 1 and ns.Buttons.Find(beta).needsSize)
beta.protected = false
ns.App.Scan()
assert(beta:GetScale() == 40 / ns.Settings.DEFAULT_ICON_SIZE and not ns.Buttons.Find(beta).needsSize)
assert(ns.App.SetIconSize(ns.Settings.DEFAULT_ICON_SIZE))
assert(not ns.Buttons.Find(nestedNative) and not ns.Buttons.Find(ns.MinimapButton.GetFrame()))
for _, excluded in ipairs({ forbidden, restricted, accessRestricted, scriptRestricted, anchorRestricted, secretFields }) do
    assert(not ns.Buttons.Find(excluded), "restricted frames must not be discovered or hooked")
end
assert(not ns.Buttons.Find(plainNative), "a button without any icon is not an addon launcher")
-- Retail 12.1.7 documents that GetFrameStrata can return a secret aspect.
local originalStrata = beta.GetFrameStrata
local secretStrata = {}
ns.App.SetException(ns.Buttons.Find(beta).key, true)
assert(beta:GetParent() == MinimapBackdrop)
issecretvalue = function(value) return value == secretStrata end
beta.GetFrameStrata = function() return secretStrata end
ns.App.SetException(ns.Buttons.Find(beta).key, false)
assert(beta:GetParent() == MinimapBackdrop and not ns.Buttons.Find(beta).collected)
beta.GetFrameStrata = originalStrata
issecretvalue = nil
ns.App.Scan()
assert(ns.Buttons.Find(beta).collected and beta:GetParent() == ns.Buttons.Find(beta).slot)

assert(not ns.Window.GetFrame():IsShown() and not alpha:IsVisible())
fire("PLAYER_REGEN_DISABLED")
TestUI.SetCombat(true)
local combatPointWrites = TestUI.stats.pointWrites
SlashCmdList.COMPACTADDONBUTTONS("")
assert(alpha:IsVisible(), "the first popup opening after login works in combat")
SlashCmdList.COMPACTADDONBUTTONS("")
assert(not alpha:IsVisible() and TestUI.stats.pointWrites == combatPointWrites, "combat only toggles visibility")
TestUI.SetCombat(false)
fire("PLAYER_REGEN_ENABLED")
assert(not hidden:IsShown(), "addon-hidden state must survive collection")
assert(alpha.width == 31 and alpha.height == 29, "original hit geometry is unchanged")
assert(alpha:GetScript("OnDragStart") == nil)
assert(
    not alpha:HasFixedFrameStrata() and not alpha:HasFixedFrameLevel(),
    "LibDBIcon fixed minimap layering must be suspended inside the drawer"
)

ns.App.Toggle(false)
assert(ns.Window.GetFrame():IsShown() and alpha:IsVisible())
local alphaSlot = ns.Buttons.Find(alpha).slot
local alphaGrid = alphaSlot:GetParent()
assert(
    alphaGrid:GetFrameStrata() == ns.Window.GetFrame():GetFrameStrata()
        and alphaSlot:GetFrameStrata() == alphaGrid:GetFrameStrata()
        and alpha:GetFrameStrata() == alphaGrid:GetFrameStrata(),
    "the entire icon hierarchy must be above the dialog backdrop without implicit strata inheritance"
)
assert(
    alphaGrid:GetFrameLevel() > ns.Window.GetFrame():GetFrameLevel()
        and alphaSlot:GetFrameLevel() > alphaGrid:GetFrameLevel()
        and alpha:GetFrameLevel() > alphaSlot:GetFrameLevel()
)
assert(
    ns.Window.GetFrame():GetWidth() == 134 and ns.Window.GetFrame():GetHeight() == 38,
    "four buttons need only one compact row"
)
local popupPoint, popupRelative, popupRelativePoint, popupX = ns.Window.GetFrame():GetPoint()
assert(
    popupPoint == "BOTTOMLEFT"
        and popupRelative == ns.MinimapButton.GetFrame()
        and popupRelativePoint == "BOTTOMRIGHT"
        and popupX == 6,
    "popup must be next to the launcher"
)
ns.MinimapButton.GetFrame().centerX, ns.MinimapButton.GetFrame().centerY = 1800, 900
ns.Window.Refresh()
assert(ns.Window.GetFrame():GetPoint() == "TOPRIGHT", "upper-right launcher opens toward the screen interior")
ns.MinimapButton.GetFrame().centerX, ns.MinimapButton.GetFrame().centerY, ns.MinimapButton.GetFrame().scale =
    950, 500, 2
ns.Window.Refresh()
assert(ns.Window.GetFrame():GetPoint() == "TOPRIGHT", "anchor selection respects effective UI scale")
ns.MinimapButton.GetFrame().centerX, ns.MinimapButton.GetFrame().centerY, ns.MinimapButton.GetFrame().scale =
    nil, nil, nil
ns.Window.Refresh()
assert(ns.Window.GetFrame():GetPoint() == "BOTTOMLEFT", "clearing the launcher position restores the near side")
assert(ns.App.SetPopup("RIGHT", 12, -5) and ns.Window.GetFrame():GetPoint() == "BOTTOMLEFT")
assert(ns.App.SetPopupManual(true))
local rightPoint, rightRelative, rightRelativePoint, rightX, rightY = ns.Window.GetFrame():GetPoint()
assert(
    rightPoint == "LEFT"
        and rightRelative == ns.MinimapButton.GetFrame()
        and rightRelativePoint == "RIGHT"
        and rightX == 18
        and rightY == -5,
    "manual placement can put the window to the right of the launcher"
)
local edgePoint, edgeRelative, edgeX, edgeY = ns.Window.PopupPoint("LEFT", -255, 256)
assert(edgePoint == "RIGHT" and edgeRelative == "LEFT" and edgeX == -261 and edgeY == 256)
assert(not ns.App.SetPopup("CENTER", 4) and ns.Settings.GetPopupAnchor() == "RIGHT")
assert(not ns.App.SetPopup("LEFT", -256) and ns.Settings.GetPopupOffsetX() == 12)
assert(ns.App.SetPopupManual(false) and ns.Window.GetFrame():GetPoint() == "BOTTOMLEFT")
assert(ns.App.SetPopup("LEFT", 0, 0))
assert(TestUI.MouseTarget(alpha) == alpha, "the popup panel must not intercept collected button input")
assert(
    TestUI.MouseTarget(beta) == beta and TestUI.MouseTarget(custom) == custom,
    "buttons with different original strata must remain clickable in the drawer"
)
TestUI.MouseTarget(alpha).scripts.OnClick(alpha, "RightButton")
TestUI.MouseTarget(alpha).scripts.OnEnter(alpha)
assert(clicked == 1 and hovered == 1, "real scripts must be preserved")
local slot = ns.Buttons.Find(alpha).slot
local unnecessaryHides = 0
slot:SetScript("OnHide", function() unnecessaryHides = unnecessaryHides + 1 end)
ns.App.Scan()
assert(unnecessaryHides == 0, "periodic scans must not flicker buttons or repeat hide callbacks")
alpha:SetPoint("CENTER", Minimap, "CENTER", 100, 100)
assert(alpha:GetNumPoints() == 1 and select(2, alpha:GetPoint()) == slot)
alpha:SetParent(Minimap)
assert(alpha:GetParent() == slot, "external positioning must not leak a collected button")

-- Settings mode contains every discovered entry, including exceptions and addon-hidden buttons.
-- Simulate a native caption that stays hidden when settings first appear.
for _, frame in ipairs(frames) do
    if frame.kind == "Button" and frame:GetParent() and frame:GetParent() ~= UIParent then
        frame:GetFontString():Hide()
    end
end
ns.App.Toggle(true)
assert(ns.Window.GetFrame():IsShown() and slot:IsShown() and ns.Window.GetPopupFrame():IsVisible())
local firstCaptions = {}
for _, frame in ipairs(frames) do
    if frame.kind == "FontString" and frame:GetParent().kind == "Button" and frame:IsVisible() then
        firstCaptions[frame:GetText()] = true
    end
end
for _, key in ipairs({ "CATEGORY_ADD", "COLLECT_ALL", "RETURN_ALL", "MOVE" }) do
    assert(firstCaptions[ns.Localization.Text(key)], "localized caption visible on first settings open: " .. key)
end
assert(TestUI.MouseTarget(alpha) == alpha, "preview backdrop must not intercept button clicks")
assert(
    ns.Window.GetFrame():GetWidth() == 780 and ns.Window.GetFrame():GetHeight() == 650,
    "settings keep a readable layout"
)
assert(select(2, ns.Window.GetFrame():GetPoint()) == UIParent, "settings use their saved independent position")
local check
for _, frame in ipairs(frames) do
    if frame.kind == "CheckButton" and frame.entry == ns.Buttons.Find(alpha) then check = frame end
end
assert(check and check:IsShown())
-- Reparenting and drawer layout can change a collected button's stacking order.
alpha:SetFrameStrata("BACKGROUND")
alpha:SetFrameLevel(0)
check:SetChecked(true)
check.scripts.OnClick(check)
assert(CompactAddonButtonsDB.exceptions["lib:Alpha"] and alpha:GetParent() == Minimap)
assert(
    alpha:HasFixedFrameStrata() and alpha:HasFixedFrameLevel(),
    "excluding a button must restore its original fixed-layer flags"
)
assert(
    alpha:GetFrameStrata() == "MEDIUM" and alpha:GetFrameLevel() == 11,
    "exceptions must regain their original stacking order immediately, without reloading"
)
assert(alpha:GetNumPoints() == 2)
local point, relative, relativePoint, x, y = alpha:GetPoint()
assert(point == "TOPLEFT" and relative == Minimap and relativePoint == "BOTTOMRIGHT" and x == 13 and y == -9)
assert(alpha:GetScript("OnDragStart") == drag and alpha:GetScript("OnDragStop") == drag)
alpha.scripts.OnDragStart(alpha)
assert(dragged == 1)
ns.App.Scan()
assert(#ns.Buttons.All() == 5 and alpha:GetParent() == Minimap, "repeat scans retain exceptions")
ns.App.SetException("lib:Alpha", false)
assert(alpha:GetParent() == slot)
alpha:SetFrameStrata("DIALOG")
alpha:SetFrameLevel(4)
beta:SetFrameStrata("BACKGROUND")
beta:SetFrameLevel(0)
ns.App.SetException("frame:BetaMinimapButton", true)
assert(
    beta:GetParent() == MinimapBackdrop and beta:GetFrameStrata() == "HIGH" and beta:GetFrameLevel() == 23,
    "backdrop buttons must retain their own strata and level"
)
ns.App.SetException("frame:BetaMinimapButton", false)
ns.App.Toggle(false)
assert(alpha:IsVisible())

-- Real addon visibility is respected without being overwritten on periodic updates.
alpha:Hide()
ns.App.Scan()
assert(not alpha:IsShown() and not slot:IsShown())
alpha:Show()
ns.App.Scan()
assert(slot:IsShown())

fire("PLAYER_REGEN_DISABLED")
TestUI.SetCombat(true)
local combatPopup = ns.Window.GetFrame()
assert(combatPopup:IsShown(), "an open popup stays open when combat begins")
ns.App.SetException("lib:Alpha", true)
assert(ns.App.IsPending() and alpha:GetParent() == slot, "combat must defer reparenting")
SlashCmdList.COMPACTADDONBUTTONS("")
assert(not combatPopup:IsShown(), "/cab closes the popup in combat")
combatPopup.protected = true
SlashCmdList.COMPACTADDONBUTTONS("")
assert(not combatPopup:IsShown(), "combat must not toggle a protected popup")
combatPopup.protected = false
local launcher = ns.MinimapButton.GetFrame()
launcher.scripts.OnClick(launcher, "LeftButton")
assert(combatPopup:IsShown() and alpha:IsVisible(), "left-click reopens the existing grid in combat")
local afterLogin = button("AfterLoginMinimapButton")
ns.App.Scan()
assert(not ns.Buttons.Find(afterLogin), "no scanning or moving UI during combat")
TestUI.SetCombat(false)
fire("PLAYER_REGEN_ENABLED")
assert(not ns.App.IsPending() and alpha:GetParent() == Minimap)
assert(
    alpha:GetFrameStrata() == "MEDIUM" and alpha:GetFrameLevel() == 11,
    "repeated collection and combat-deferred release must restore stacking order"
)
assert(ns.Buttons.Find(afterLogin).collected)

-- LibDBIcon can become available after a fallback button has already been collected.
ns.App.SetException("frame:LateMinimapButton", true)
lib.GetButtonList = function() return { "Alpha", "Hidden", "Late" } end
lib.GetMinimapButton = function(_, name)
    if name == "Alpha" then
        return alpha
    elseif name == "Hidden" then
        return hidden
    else
        return late
    end
end
ns.App.Scan()
assert(ns.Buttons.Find(late).key == "lib:Late" and CompactAddonButtonsDB.exceptions["lib:Late"])
assert(late:GetParent() == Minimap and not CompactAddonButtonsDB.exceptions["frame:LateMinimapButton"])
assert(#ns.Buttons.All() == 6, "late library discovery must not duplicate entries")

-- Slash commands, saved drag position, filtered views, and Escape handling are wired.
SlashCmdList.COMPACTADDONBUTTONS("settings")
assert(ns.Window.GetFrame():IsShown())
local search, header
for _, frame in ipairs(frames) do
    if frame.kind == "EditBox" and frame.hint then search = frame end
    if frame.parent == ns.Window.GetFrame() and frame.scripts.OnDragStop then header = frame end
end
local closeButton
for _, frame in ipairs(frames) do
    if frame.kind == "Button" and frame.parent == ns.Window.GetFrame() and frame:GetPoint() == "TOPRIGHT" then
        closeButton = frame
    end
end
assert(closeButton and closeButton:IsVisible() and closeButton:GetFrameLevel() > header:GetFrameLevel())
local _, headerRightInset = header:GetPoint(2)
assert(headerRightInset == -40, "dragging the title must not claim the close-button area")
local settingsPreview = ns.Window.GetPopupFrame()
closeButton.scripts.OnClick(closeButton)
assert(
    not ns.Window.GetFrame():IsShown() and not settingsPreview:IsVisible(),
    "close button closes settings and preview"
)
ns.App.Toggle(true)
assert(
    closeButton:IsVisible() and ns.Window.GetPopupFrame():IsVisible(),
    "reopening restores the close button and preview"
)
search:SetText("no-such-addon")
search.scripts.OnTextChanged(search)
assert(
    ns.Window.GetPopupFrame():IsVisible() and ns.Buttons.Find(beta).slot:IsShown(),
    "search does not filter the live preview"
)
for _, frame in ipairs(frames) do
    if frame.kind == "CheckButton" and frame ~= CompactAddonButtonsPopupManual then assert(not frame:IsShown()) end
end
ns.App.Toggle(false)
assert(
    ns.Window.GetFrame():IsShown() and ns.Buttons.Find(beta).slot:IsShown(),
    "settings search must not filter the popup"
)
assert(not search:IsShown(), "popup contains only addon icons")
ns.App.Toggle(true)
search:SetText("")
search.scripts.OnTextChanged(search)
ns.Window.GetFrame():ClearAllPoints()
ns.Window.GetFrame():SetPoint("TOP", UIParent, "TOP", 15, -20)
header.scripts.OnDragStop(header)
assert(CompactAddonButtonsDB.position[1] == "TOP" and CompactAddonButtonsDB.position[3] == 15)
search.scripts.OnEscapePressed(search)
assert(not ns.Window.GetFrame():IsShown())
assert(UISpecialFrames[1] == "CompactAddonButtonsWindow")

-- Exceptions are honored at initial collection, as after a reload.
local persisted = button("PersistedMinimapButton")
CompactAddonButtonsDB.exceptions["frame:PersistedMinimapButton"] = true
events.scripts.OnUpdate(events, 3)
assert(ns.Buttons.Find(persisted) and not ns.Buttons.Find(persisted).collected)
assert(persisted:GetParent() == Minimap)

local textured = CreateFrame("Button", "TextureOnlyMinimapButton", Minimap)
textured.regions = { CreateFrame("Texture", nil, textured) }
ns.App.Scan()
assert(ns.Buttons.Find(textured).collected, "detect texture-only custom minimap buttons")

GetMinimapShape = function() return "SQUARE" end
CompactAddonButtonsDB.angle = 45
ns.MinimapButton.Position()
local _, _, _, launcherX, launcherY = ns.MinimapButton.GetFrame():GetPoint()
assert(math.abs(launcherX - 57) < 0.01 and math.abs(launcherY - 57) < 0.01)

-- A large addon collection expands into full rows without a scroll frame.
for i = 1, 35 do
    button("Extra" .. i .. "MinimapButton")
end
ns.App.Scan()
ns.App.Toggle(false)
local popupScroll = CompactAddonButtonsScroll
local grid = ns.Buttons.Find(beta).slot:GetParent()
assert(grid:GetParent() == ns.Window.GetFrame() and grid:IsShown() and not popupScroll:IsShown())
assert(grid:GetWidth() == 192 and grid:GetHeight() > 192)
assert(ns.Window.GetFrame():GetWidth() == 198 and ns.Window.GetFrame():GetHeight() == grid:GetHeight() + 6)

-- The actual settings menu controls saved columns and wrapping without scrolling.
local visible = {}
for _, entry in ipairs(ns.Buttons.All()) do
    if entry.collected and entry.button:IsShown() then visible[#visible + 1] = entry end
end
ns.App.Toggle(true)
local iconRow
for _, frame in ipairs(frames) do
    if frame.entry and frame.entry.button == alpha and frame.icon then iconRow = frame end
end
assert(iconRow and iconRow.icon ~= alpha.icon, "settings copy the icon without taking ownership")
assert(iconRow.icon:GetTexture() == alpha.icon:GetTexture())
assert(table.concat({ iconRow.icon:GetTexCoord() }, ",") == table.concat({ alpha.icon:GetTexCoord() }, ","))
assert(alpha.icon:GetParent() == alpha, "source icon remains attached to its button")
assert(TestUI.MouseTarget(iconRow) == iconRow, "list rows receive input above the window background")
alpha.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
ns.Window.Refresh()
assert(iconRow.icon:GetTexture() == alpha.icon:GetTexture(), "icon changes update without a layout change")
alpha.icon:SetTexCoord(0.15, 0.85, 0.2, 0.8)
ns.Window.Refresh()
assert(table.concat({ iconRow.icon:GetTexCoord() }, ",") == "0.15,0.85,0.2,0.8")
local secretCoord = {}
issecretvalue = function(value) return value == secretCoord end
alpha.icon:SetTexCoord(secretCoord, 0.85, 0.2, 0.8)
ns.App.Scan()
assert(table.concat({ iconRow.icon:GetTexCoord() }, ",") == "0,1,0,1", "secret coordinates must not retain an old crop")
alpha.icon:SetTexCoord(0.15, 0.85, 0.2, 0.8)
ns.App.Scan()
assert(table.concat({ iconRow.icon:GetTexCoord() }, ",") == "0.15,0.85,0.2,0.8")
local originalShown = alpha.IsShown
alpha.IsShown = function() return secretCoord end
ns.App.Scan()
for _, frame in ipairs(frames) do
    assert(
        not (frame.entry == ns.Buttons.Find(alpha) and frame:IsShown()),
        "a secret visibility result must not be used by settings"
    )
end
alpha.IsShown = originalShown
issecretvalue = nil
ns.App.Scan()
for _, frame in ipairs(frames) do
    if frame.entry and frame.entry.button == alpha and frame.icon then iconRow = frame end
end

local originalIcon = alpha.icon
alpha.icon = { GetTexture = "not a method" }
alpha.Icon = originalIcon
ns.Window.Refresh()
assert(iconRow.icon:GetTexture() == originalIcon:GetTexture(), "malformed icon fields must not prevent fallback")
alpha.icon, alpha.Icon = nil, originalIcon
ns.Window.Refresh()
assert(iconRow.icon:GetTexture() == originalIcon:GetTexture(), "capitalized icon field works without lowercase icon")
alpha.Icon, alpha.texture = nil, originalIcon
ns.Window.Refresh()
assert(iconRow.icon:GetTexture() == originalIcon:GetTexture(), "normal texture works without icon fields")
alpha.texture, alpha.regions = nil, { originalIcon }
ns.Window.Refresh()
assert(iconRow.icon:GetTexture() == originalIcon:GetTexture(), "custom texture regions are supported")
alpha.regions = {}
ns.Window.Refresh()
assert(iconRow.icon:GetTexture() == "Interface\\Icons\\INV_Misc_QuestionMark", "iconless buttons have a placeholder")
alpha.icon = originalIcon
ns.Window.Refresh()
local generalBlock = CompactAddonButtonsLanguage:GetParent()
local buttonsBlock = popupScroll:GetParent()
local _, listX = buttonsBlock:GetPoint()
local _, controlsX = generalBlock:GetPoint()
assert(listX > controlsX + generalBlock:GetWidth(), "button list sits to the right of the controls")
assert(buttonsBlock:GetHeight() >= 400, "settings give the button list most of the window height")
local manualCheck = CompactAddonButtonsPopupManual
assert(CompactAddonButtonsPopupAnchor == nil, "side selector is no longer created")
assert(manualCheck:IsShown() and not manualCheck:GetChecked())
manualCheck:SetChecked(true)
manualCheck.scripts.OnClick(manualCheck)
assert(ns.Settings.GetPopupManual())
local sliders = {}
for _, frame in ipairs(frames) do
    if frame.kind == "Slider" then sliders[frame.axis] = frame end
end
assert(sliders.X and sliders.Y and sliders.X:GetParent() == manualCheck:GetParent())
assert(CompactAddonButtonsLanguage:GetParent() == CompactAddonButtonsColumns:GetParent())
assert(CompactAddonButtonsLanguage:GetParent() ~= manualCheck:GetParent(), "settings use explicit sections")
for _, slider in pairs(sliders) do
    local minimum, maximum = slider:GetMinMaxValues()
    assert(minimum == -255 and maximum == 256 and slider.step == 1 and slider:IsEnabled())
    assert(slider:IsMouseEnabled() and slider:GetScript("OnValueChanged"), "axis sliders receive user input")
    assert(TestUI.MouseTarget(slider) == slider, "settings backgrounds must not cover slider input")
    assert(slider.label:GetJustifyH() == "LEFT")
end
-- Existing saved sides remain valid even though the selector is gone.
assert(ns.App.SetPopup("TOP", nil, nil))
sliders.X:SetValue(-255)
sliders.Y:SetValue(256)
assert(ns.Settings.GetPopupOffsetX() == -255 and ns.Settings.GetPopupOffsetY() == 256)
sliders.X:SetValue(-40.2)
sliders.Y:SetValue(30)
assert(ns.Settings.GetPopupOffsetX() == -40 and ns.Settings.GetPopupOffsetY() == 30)
for _, invalid in ipairs({ -256, 257, 1.5, false, "10", 0 / 0, math.huge }) do
    assert(not ns.App.SetPopup(nil, invalid, nil) and not ns.App.SetPopup(nil, nil, invalid))
end
assert(not ns.App.SetPopup("TOPLEFT", 0, 0), "diagonals are no longer selectable")
local livePopup = ns.Window.GetPopupFrame()
assert(livePopup ~= ns.Window.GetFrame() and livePopup:IsVisible())
local livePoint, liveLauncher, liveRelative, liveX, liveY = livePopup:GetPoint()
assert(livePoint == "BOTTOM" and liveLauncher == ns.MinimapButton.GetFrame())
assert(liveRelative == "TOP" and liveX == -40 and liveY == 36, "axis sliders update the live preview immediately")
assert(select(2, ns.Window.GetFrame():GetPoint()) == UIParent, "preview placement must not move settings")
ns.Window.Close()
assert(not livePopup:IsShown() and not ns.Window.GetFrame():IsShown(), "closing settings closes the preview")
ns.App.Toggle(true)
assert(ns.Window.GetPopupFrame() == livePopup and livePopup:IsVisible(), "reopening reuses the preview")
ns.App.Toggle(false)
local abovePoint, _, aboveRelativePoint, aboveX, aboveY = ns.Window.GetFrame():GetPoint()
assert(
    abovePoint == "BOTTOM" and aboveRelativePoint == "TOP" and aboveX == -40 and aboveY == 36,
    "saved side and offset place the open window"
)
assert(ns.App.SetPopupManual(false))
assert(ns.App.SetPopup("LEFT", 0, 0))
ns.App.Toggle(true)
local columnsDropdown = CompactAddonButtonsColumns
assert(columnsDropdown:IsShown() and #columnsDropdown.choices == 12 and columnsDropdown.selectedText == "6")
assert(popupScroll:IsShown() and grid:IsVisible(), "settings show the list alongside the live icon preview")
assert(grid:GetParent() == ns.Window.GetPopupFrame())
popupScroll:SetVerticalScroll(75)
for value = 1, 12 do
    local choice = columnsDropdown.choices[value]
    assert(choice.value == value)
    choice.choose(choice.value)
    assert(ns.Settings.GetColumns() == value and CompactAddonButtonsDB.columns == value)
    assert(columnsDropdown.selectedText == tostring(value))
    local liveRows = math.ceil(#visible / value)
    assert(ns.Window.GetPopupFrame():GetWidth() == value * 32 + 6)
    assert(ns.Window.GetPopupFrame():GetHeight() == liveRows * 32 + 6)
    assert(ns.Window.GetFrame():GetWidth() == 780, "live preview must not resize configuration")
    ns.App.Toggle(false)
    assert(not columnsDropdown:IsShown(), "grid controls belong only in settings")
    local rowCount = math.ceil(#visible / value)
    assert(ns.Window.GetFrame():GetWidth() == value * 32 + 6)
    assert(ns.Window.GetFrame():GetHeight() == rowCount * 32 + 6)
    assert(grid:IsShown() and not popupScroll:IsShown() and popupScroll:GetVerticalScroll() == 0)
    assert(grid:GetHeight() == rowCount * 32, "all rows must fit without clipping")
    for i, entry in ipairs(visible) do
        local _, x, y = entry.slot:GetPoint()
        assert(
            x == ((i - 1) % value) * 32 and y == -math.floor((i - 1) / value) * 32,
            "changing columns must reflow every visible button"
        )
    end
    ns.App.Toggle(true)
end
CompactAddonButtonsDB.popupManual = "yes"
CompactAddonButtonsDB.popupAnchor = "CENTER"
CompactAddonButtonsDB.popupOffset = false
CompactAddonButtonsDB.popupOffsetX = false
CompactAddonButtonsDB.popupOffsetY = math.huge
ns.Settings.Initialize()
assert(ns.Settings.GetColumns() == 12, "columns must survive saved-settings initialization")
assert(
    not ns.Settings.GetPopupManual()
        and ns.Settings.GetPopupAnchor() == "LEFT"
        and ns.Settings.GetPopupOffsetX() == 0
        and ns.Settings.GetPopupOffsetY() == 0,
    "a malformed window placement recovers to automatic placement"
)
for _, invalid in ipairs({ false, "4", 0, 13, 1.5, 0 / 0, math.huge }) do
    assert(not ns.App.SetColumns(invalid) and ns.Settings.GetColumns() == 12)
end
assert(not ns.App.SetColumns(nil))
fire("PLAYER_REGEN_DISABLED")
TestUI.SetCombat(true)
columnsDropdown.choices[2].choose(2)
assert(ns.Settings.GetColumns() == 2 and ns.App.IsPending())
assert(not ns.Window.GetFrame():IsShown())
assert(not livePopup:IsVisible(), "combat closes settings and their live preview")
SlashCmdList.COMPACTADDONBUTTONS("")
assert(combatPopup:IsShown() and not livePopup:IsVisible(), "combat opens the grid after closing settings")
TestUI.SetCombat(false)
fire("PLAYER_REGEN_ENABLED")
assert(not ns.App.IsPending() and columnsDropdown.selectedText == "2")
assert(ns.Window.GetFrame():GetWidth() == 70, "combat-deferred columns apply after combat")
assert(ns.App.SetColumns(6))

-- An empty popup remains small and contains a useful empty-state message.
for _, entry in ipairs(ns.Buttons.All()) do
    ns.App.SetException(entry.key, true)
end
assert(ns.Window.GetFrame():GetWidth() == 210 and ns.Window.GetFrame():GetHeight() == 38)

-- The settings move controls update the actual grid, and the size control scales only collected buttons.
ns.App.SetException(ns.Buttons.Find(alpha).key, false)
ns.App.SetException(ns.Buttons.Find(beta).key, false)
ns.App.Toggle(true)
local function rowFor(button)
    for _, frame in ipairs(frames) do
        if frame.entry and frame.entry.button == button and frame.move and frame:IsVisible() then return frame end
    end
end
local selected = assert(rowFor(alpha))
selected.move.scripts.OnClick()
assert(selected.move.caption:GetText() == ns.Localization.Text("MOVE_CANCEL"))
selected.move.scripts.OnClick()
assert(selected.move.caption:GetText() == ns.Localization.Text("MOVE"))
selected.move.scripts.OnClick()
search:SetText("beta")
search.scripts.OnTextChanged(search)
local destination = assert(rowFor(beta))
assert(destination.move.caption:GetText() == ns.Localization.Text("MOVE_HERE"))
destination.move.scripts.OnClick()
search:SetText("")
search.scripts.OnTextChanged(search)
local alphaEntry, betaEntry = ns.Buttons.Find(alpha), ns.Buttons.Find(beta)
local _, alphaX = alphaEntry.slot:GetPoint()
local _, betaX = betaEntry.slot:GetPoint()
assert(alphaX == 32 and betaX == 0, "picking a destination through search moves the same icon in the preview")
ns.Settings.Initialize()
assert(ns.Settings.GetButtonRank(betaEntry.key) < ns.Settings.GetButtonRank(alphaEntry.key))
assert(not ns.App.SetIconSize(25) and not ns.App.SetIconSize(52))
local sizes = CompactAddonButtonsIconSize
sizes.choices[#sizes.choices].choose(48)
assert(sizes.selectedText == "48" and ns.Window.GetPopupFrame():GetWidth() == 102)
assert(alpha:GetScale() == 1.5 and beta:GetScale() == 1.5)
ns.Settings.Initialize()
assert(ns.Settings.GetIconSize() == 48)
ns.App.SetException(alphaEntry.key, true)
assert(alpha:GetParent() == Minimap and alpha:GetScale() == 1 and beta:GetScale() == 1.5)
ns.App.SetIconSize(32)
assert(beta:GetScale() == 1)

-- Settings show actual placement, and bulk return includes buttons filtered out of the list.
local T = ns.Localization.Text
assert(rowFor(alpha).status:GetText() == T("STATUS_MINIMAP"))
assert(rowFor(beta).status:GetText() == T("STATUS_POPUP"))
assert(rowFor(hidden).status:GetText() == T("STATUS_HIDDEN"))
hidden:Show()
ns.App.Scan()
assert(rowFor(hidden).status:GetText() == T("STATUS_MINIMAP"))
hidden:Hide()
local returnAll, collectAll
for _, frame in ipairs(frames) do
    if frame.caption and frame.caption:GetText() == T("RETURN_ALL") then returnAll = frame end
    if frame.caption and frame.caption:GetText() == T("COLLECT_ALL") then collectAll = frame end
end
assert(returnAll and returnAll:IsVisible() and returnAll:IsEnabled())
ns.App.SetException(alphaEntry.key, false)
search:SetText("beta")
search.scripts.OnTextChanged(search)
assert(not rowFor(alpha))
returnAll.scripts.OnClick()
assert(not returnAll:IsEnabled() and rowFor(beta).status:GetText() == T("STATUS_MINIMAP"))
assert(alpha:GetParent() == Minimap and beta:GetParent() == MinimapBackdrop)
assert(not hidden:IsShown(), "returning all preserves visibility chosen by the source addon")
ns.Settings.Initialize()
assert(ns.Settings.IsException(alphaEntry.key) and ns.Settings.IsException(betaEntry.key))
assert(ns.Settings.GetButtonRank(betaEntry.key) < ns.Settings.GetButtonRank(alphaEntry.key))
assert(collectAll and collectAll:IsVisible() and collectAll:IsEnabled())
collectAll.scripts.OnClick()
assert(not collectAll:IsEnabled() and returnAll:IsEnabled())
assert(alphaEntry.collected and betaEntry.collected, "collect all includes buttons filtered out of the list")
assert(rowFor(beta).status:GetText() == T("STATUS_POPUP") and not hidden:IsShown())
assert(not ns.Settings.IsException(alphaEntry.key) and not ns.Settings.IsException(betaEntry.key))
fire("PLAYER_REGEN_DISABLED")
TestUI.SetCombat(true)
ns.App.SetAllExceptions(true)
assert(alphaEntry.collected and ns.App.IsPending(), "bulk return in combat must defer frame changes")
TestUI.SetCombat(false)
fire("PLAYER_REGEN_ENABLED")
assert(not alphaEntry.collected and alpha:GetParent() == Minimap)

-- Creating, assigning and removing categories works through settings and live in the popup.
ns.App.Toggle(true)
search:SetText("")
search.scripts.OnTextChanged(search)
local categoryInput, deleteCategory
for _, frame in ipairs(frames) do
    if frame.kind == "EditBox" and frame.hint and frame.hint:GetText() == T("CATEGORY_NAME") then
        categoryInput = frame
    elseif frame.caption and frame.caption:GetText() == T("CATEGORY_REMOVE") then
        deleteCategory = frame
    end
end
assert(categoryInput and deleteCategory)
for _, name in ipairs({ " Tools ", "Travel", "Empty" }) do
    categoryInput:SetText(name)
    categoryInput.scripts.OnEnterPressed(categoryInput)
end
local categories = ns.Settings.GetCategories()
assert(#categories == 3 and categories[1] == "Tools" and categories[2] == "Travel")
assert(not ns.Settings.AddCategory("Tools"))
local function assign(buttonFrame, name)
    local menu = assert(rowFor(buttonFrame)).category
    for _, choice in ipairs(menu.choices) do
        if choice.value == name then
            choice.choose(choice.value)
            return
        end
    end
    error("Category missing from the row menu")
end
local customEntry = ns.Buttons.Find(custom)
for _, entry in ipairs({ alphaEntry, betaEntry, customEntry }) do
    ns.App.SetException(entry.key, false)
end
assign(alpha, "Tools")
assign(beta, "Tools")
assign(custom, "Travel")
local function settingsHeadings()
    local headings = {}
    for _, frame in ipairs(frames) do
        if frame:GetParent() == popupScroll.child and frame.count and frame:IsVisible() then
            headings[#headings + 1] = frame
        end
    end
    return headings
end
local headings = settingsHeadings()
assert(#headings == 4, "settings show empty categories and the uncategorized block")
assert(headings[1].label:GetText() == "Tools" and headings[1].count:GetText() == "2")
assert(headings[2].label:GetText() == "Travel" and headings[2].count:GetText() == "1")
assert(headings[3].label:GetText() == "Empty" and headings[3].count:GetText() == "0")
assert(headings[4].label:GetText() == T("UNCATEGORIZED"))
local _, _, toolsY = headings[1]:GetPoint()
local _, _, travelY = headings[2]:GetPoint()
local _, _, rowY = rowFor(alpha):GetPoint()
assert(rowY < toolsY and rowY > travelY, "icon row is between its own heading and the next category")
search:SetText("beta")
search.scripts.OnTextChanged(search)
headings = settingsHeadings()
assert(#headings == 1 and headings[1].label:GetText() == "Tools" and headings[1].count:GetText() == "1")
assert(not rowFor(custom), "search filters across groups")
search:SetText("")
search.scripts.OnTextChanged(search)
local function gridSeparators()
    local visibleLines = {}
    local gridParent = alphaEntry.slot:GetParent()
    for _, frame in ipairs(frames) do
        if frame.kind == "Texture" and frame:GetParent() == gridParent and frame:IsVisible() then
            visibleLines[#visibleLines + 1] = frame
        end
    end
    return visibleLines
end
local previewGrid = ns.Window.GetPopupFrame()
local lines = gridSeparators()
assert(#lines == 1 and lines[1]:GetWidth() == 64 and lines[1]:GetHeight() == 1)
assert(previewGrid:GetWidth() == 70 and previewGrid:GetHeight() == 79)
local _, _, alphaY = alphaEntry.slot:GetPoint()
local _, _, customY = customEntry.slot:GetPoint()
assert(alphaY == 0 and customY == -41, "category blocks wrap independently")
ns.App.SetIconSize(48)
assert(lines[1]:GetWidth() == 96 and previewGrid:GetWidth() == 102)
local countFrames, countMenus, countPoints = #frames, TestUI.stats.menus, TestUI.stats.pointWrites
ns.App.Scan()
assert(#frames == countFrames and TestUI.stats.menus == countMenus and TestUI.stats.pointWrites == countPoints)
ns.App.SetIconSize(32)
ns.Settings.Initialize()
assert(ns.Settings.GetButtonCategory(alphaEntry.key) == "Tools")
assert(ns.Settings.GetButtonCategory(customEntry.key) == "Travel")
ns.App.Toggle(false)
assert(#gridSeparators() == 1, "the regular popup also shows group dividers")
ns.App.Toggle(true)
deleteCategory.scripts.OnClick()
assert(#ns.Settings.GetCategories() == 2, "removing an empty category leaves the active blocks")
assign(custom, "")
assert(#gridSeparators() == 1, "uncategorized buttons form a final block")
assign(custom, "Tools")
assert(#gridSeparators() == 0, "a single group needs no divider")
-- Deleting the selected category does not remove any buttons.
deleteCategory.scripts.OnClick()
deleteCategory.scripts.OnClick()
assert(#ns.Settings.GetCategories() == 0 and ns.Settings.GetButtonCategory(alphaEntry.key) == "")
assert(alphaEntry.collected and betaEntry.collected and customEntry.collected)
