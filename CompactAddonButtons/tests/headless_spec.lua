-- Runs in wow-ui-sim against the packaged addon, never the unit-test mock.
local function captions(frame, result)
    result = result or {}
    for _, child in ipairs({ frame:GetChildren() }) do
        if child.caption and child:IsVisible() then
            assertTrue(child.caption:IsVisible())
            assertTrue(type(child.caption:GetText()) == "string" and #child.caption:GetText() > 0)
            result[child.caption:GetText()] = child
        end
        captions(child, result)
    end
    return result
end

local function openSettings()
    if not CompactAddonButtonsWindow:IsShown() then CompactAddonButtonsMinimapButton:Click("RightButton") end
    assertTrue(CompactAddonButtonsWindow:IsShown())
end

local function makeButton(name)
    local button = CreateFrame("Button", name, Minimap)
    button:SetSize(24, 24)
    button:SetPoint("TOP", Minimap, "TOP", 3, 5)
    local texture = button:CreateTexture(nil, "ARTWORK")
    texture:SetTexture("Interface\\Buttons\\WHITE8X8")
    texture:SetAllPoints(button)
    button:SetNormalTexture(texture)
    button:Show()
    return button
end

test("login and first settings open show localized captions", function()
    assertNotNil(CompactAddonButtons)
    assertNotNil(CompactAddonButtonsMinimapButton)
    assertNotNil(CompactAddonButtonsWindow)
    assertEquals("auto", CompactAddonButtonsDB.language)
    assertEquals(GetLocale(), CompactAddonButtons.GetLanguage())
    openSettings()
    local initial = captions(CompactAddonButtonsWindow)
    assertNotNil(initial["Hide all from the minimap"])
    assertNotNil(initial["Return all to the minimap"])
    assertNotNil(initial.Add)
    for _, locale in ipairs({ "deDE", "ruRU", "plPL", "frFR", "esES", "jaJP", "koKR", "zhCN", "enUS" }) do
        assertTrue(CompactAddonButtons.SetLanguage(locale))
        assertEquals(locale, CompactAddonButtons.GetLanguage())
        assertTrue(next(captions(CompactAddonButtonsWindow)) ~= nil)
        assertEquals(locale, CompactAddonButtonsDB.language)
    end
    assertTrue(CompactAddonButtons.SetLanguage("auto"))
    assertEquals("auto", CompactAddonButtonsDB.language)
    assertNotNil(captions(CompactAddonButtonsWindow)["Return all to the minimap"])
end)

test("foreign button collection, click preservation, exception and restore", function()
    local button = makeButton("CABHeadlessForeignButton")
    local clicked = 0
    button:SetScript("OnClick", function() clicked = clicked + 1 end)
    assertTrue(CompactAddonButtons.RegisterButton("headless", "Headless fixture", button))
    assertNotEquals(Minimap, button:GetParent())
    button:Click()
    assertEquals(1, clicked)
    openSettings()
    captions(CompactAddonButtonsWindow)["Return all to the minimap"]:Click()
    assertEquals(Minimap, button:GetParent())
    local point, parent, relative, x, y = button:GetPoint(1)
    assertEquals("TOP", point)
    assertEquals(Minimap, parent)
    assertEquals("TOP", relative)
    assertEquals(3, x)
    assertEquals(5, y)
    assertTrue(CompactAddonButtonsDB.exceptions["custom:headless"])
    captions(CompactAddonButtonsWindow)["Hide all from the minimap"]:Click()
    assertNotEquals(Minimap, button:GetParent())
    assertNil(CompactAddonButtonsDB.exceptions["custom:headless"])
end)

test("combat defers changes and protected foreign buttons stay untouched", function()
    local protected = makeButton("CABHeadlessProtectedButton")
    A_Admin.SetFrameProtected("CABHeadlessProtectedButton", true)
    assertTrue(protected:IsProtected())
    assertFalse(CompactAddonButtons.RegisterButton("protected", "Protected fixture", protected))
    assertEquals(Minimap, protected:GetParent())
    local late = makeButton("CABHeadlessCombatButton")
    A_Admin.SetInCombat(true)
    assertTrue(InCombatLockdown())
    assertTrue(CompactAddonButtons.RegisterButton("combat", "Combat fixture", late))
    assertEquals(Minimap, late:GetParent())
    A_Admin.SetInCombat(false)
    assertFalse(InCombatLockdown())
    assertNotEquals(Minimap, late:GetParent())
    assertEquals(Minimap, protected:GetParent())
end)
