local _, ns = ...
local Collection = {}
ns.Collection = Collection
local unpack = unpack or table.unpack

local function snapshot(button)
    local saved = {
        parent = button:GetParent(),
        scale = button:GetScale(),
        points = {},
        strata = button:GetFrameStrata(),
        level = button:GetFrameLevel(),
        fixedStrata = button.HasFixedFrameStrata and button:HasFixedFrameStrata(),
        fixedLevel = button.HasFixedFrameLevel and button:HasFixedFrameLevel(),
        dragStart = button:GetScript("OnDragStart"),
        dragStop = button:GetScript("OnDragStop"),
    }
    for i = 1, button:GetNumPoints() do
        saved.points[i] = { button:GetPoint(i) }
    end
    return saved
end

local function canChange(entry)
    return not InCombatLockdown() and not (entry.button.IsProtected and entry.button:IsProtected())
end

local function placed(button, slot)
    if button:GetParent() ~= slot or button:GetNumPoints() ~= 1 then return false end
    local point, relative, relativePoint, x, y = button:GetPoint(1)
    return point == "CENTER" and relative == slot and relativePoint == "CENTER" and (x or 0) == 0 and (y or 0) == 0
end

function Collection.Anchor(entry)
    if entry.changing or not entry.collected or not canChange(entry) then return end
    local button = entry.button
    -- Hooks run after the other addon has already moved the button. If that
    -- call left it centered on its slot, there is nothing to write.
    if placed(button, entry.slot) then return end
    entry.changing = true
    -- LibDBIcon fixes minimap strata/levels; allow the drawer hierarchy to take over.
    if button.SetFixedFrameStrata then button:SetFixedFrameStrata(false) end
    if button.SetFixedFrameLevel then button:SetFixedFrameLevel(false) end
    button:SetParent(entry.slot)
    -- Keep the original button above the mouse-enabled popup and its grid cell.
    button:SetFrameStrata(entry.slot:GetFrameStrata())
    button:SetFrameLevel(entry.slot:GetFrameLevel() + 1)
    button:ClearAllPoints()
    button:SetPoint("CENTER", entry.slot, "CENTER", 0, 0)
    entry.changing = false
end

function Collection.Release(entry)
    if not entry.collected or not canChange(entry) then return end
    entry.changing, entry.collected = true, false
    local button, saved = entry.button, entry.original
    button:SetParent(saved.parent)
    if entry.scaled then button:SetScale(saved.scale) end
    entry.scaled = nil
    -- Reparenting can change stacking order; restore it after the original parent.
    button:SetFrameStrata(saved.strata)
    button:SetFrameLevel(saved.level)
    if button.SetFixedFrameStrata and saved.fixedStrata ~= nil then button:SetFixedFrameStrata(saved.fixedStrata) end
    if button.SetFixedFrameLevel and saved.fixedLevel ~= nil then button:SetFixedFrameLevel(saved.fixedLevel) end
    button:ClearAllPoints()
    for _, point in ipairs(saved.points) do
        button:SetPoint(unpack(point))
    end
    button:SetScript("OnDragStart", saved.dragStart)
    button:SetScript("OnDragStop", saved.dragStop)
    entry.slot:Hide()
    entry.changing = false
end

function Collection.Collect(entry, createSlot)
    if entry.collected or not canChange(entry) then return end
    entry.original = snapshot(entry.button)
    entry.slot = entry.slot or createSlot()
    entry.collected = true
    -- Disable only dragging while in the drawer; click/hover scripts are untouched.
    entry.button:SetScript("OnDragStart", nil)
    entry.button:SetScript("OnDragStop", nil)
    Collection.Anchor(entry)
end

function Collection.Size(entry, factor)
    if not entry.collected or not canChange(entry) or (factor == 1 and not entry.scaled) then return end
    local scale = entry.original.scale * factor
    if entry.button:GetScale() ~= scale then entry.button:SetScale(scale) end
    entry.scaled = factor ~= 1
end

function Collection.Watch(entry)
    for _, method in ipairs({ "SetPoint", "SetParent" }) do
        hooksecurefunc(entry.button, method, function() Collection.Anchor(entry) end)
    end
end
