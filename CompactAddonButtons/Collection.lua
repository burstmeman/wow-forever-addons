local _, ns = ...
local Collection = {}
ns.Collection = Collection
local unpack = unpack or table.unpack
local public = ns.Compatibility.IsPublic

local function publicValues(...)
    for i = 1, select("#", ...) do
        if not public(select(i, ...)) then return false end
    end
    return true
end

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
    -- A foreign frame may return a secret value even when an access predicate was clear.
    for _, value in pairs(saved) do
        if not public(value) then return nil end
    end
    local count = button:GetNumPoints()
    if not public(count) then return nil end
    for i = 1, count do
        local point, parent, relative, x, y = button:GetPoint(i)
        if not publicValues(point, parent, relative, x, y) then return nil end
        saved.points[i] = { point, parent, relative, x, y }
    end
    return saved
end

local function canChange(entry) return not InCombatLockdown() and ns.Compatibility.CanManage(entry.button) end

local function placed(button, slot)
    local parent, count = button:GetParent(), button:GetNumPoints()
    if not publicValues(parent, count) then return nil end
    if parent ~= slot or count ~= 1 then return false end
    local point, relative, relativePoint, x, y = button:GetPoint(1)
    if not publicValues(point, relative, relativePoint, x, y) then return nil end
    return point == "CENTER" and relative == slot and relativePoint == "CENTER" and (x or 0) == 0 and (y or 0) == 0
end

function Collection.Anchor(entry)
    if entry.changing or not entry.collected then return end
    if not canChange(entry) then
        entry.needsAnchor = true
        return
    end
    entry.needsAnchor = nil
    local button = entry.button
    -- Hooks run after the other addon has already moved the button. If that
    -- call left it centered on its slot, there is nothing to write.
    local atSlot = placed(button, entry.slot)
    if atSlot == nil then
        entry.needsAnchor = true
        return
    end
    if atSlot then return end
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
    entry.changing, entry.collected, entry.needsAnchor = true, false, nil
    local button, saved = entry.button, entry.original
    button:SetParent(saved.parent)
    if entry.scaled then button:SetScale(saved.scale) end
    entry.scaled, entry.needsSize = nil, nil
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
    local original = snapshot(entry.button)
    if not original then return end
    entry.original = original
    entry.slot = entry.slot or createSlot()
    entry.collected = true
    -- Disable only dragging while in the drawer; click/hover scripts are untouched.
    entry.button:SetScript("OnDragStart", nil)
    entry.button:SetScript("OnDragStop", nil)
    Collection.Anchor(entry)
end

function Collection.Size(entry, factor)
    if not entry.collected then return end
    if factor == 1 and not entry.scaled then
        entry.needsSize = nil
        return
    end
    if not canChange(entry) then
        entry.needsSize = true
        return
    end
    local current = entry.button:GetScale()
    if not public(current) then
        entry.needsSize = true
        return
    end
    entry.needsSize = nil
    local scale = entry.original.scale * factor
    if current ~= scale then entry.button:SetScale(scale) end
    entry.scaled = factor ~= 1
end

function Collection.Watch(entry, retry)
    for _, method in ipairs({ "SetPoint", "SetParent" }) do
        hooksecurefunc(entry.button, method, function()
            Collection.Anchor(entry)
            if entry.needsAnchor then retry() end
        end)
    end
end
