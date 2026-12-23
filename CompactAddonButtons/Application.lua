local _, ns = ...
local App = {}
ns.App = App
local ready, initialized, pending = false, false, false
local orderDirty, scanChanged, retryCollection = false, false, false

local function sortButtons()
    if not orderDirty then return end
    ns.Buttons.Sort()
    orderDirty = false
end

local function requestCollectionRetry() retryCollection = true end

local function register(key, label, button)
    if not ns.Discovery.Inspect(button) then return false end
    local existing = ns.Buttons.Find(button)
    if existing then
        -- A button found before LibDBIcon loads keeps a frame: key. When the
        -- library appears, adopt its lib: key and move the saved exception with it.
        if existing.key:find("^frame:") and key:find("^lib:") then
            local oldKey = existing.key
            if ns.Buttons.Rename(existing, key, label) then
                ns.Settings.RenameException(oldKey, key)
                ns.Settings.RenameButtonRank(oldKey, key)
                ns.Settings.RenameButtonCategory(oldKey, key)
                orderDirty = true
                return true
            end
        end
        return false
    end
    local entry = ns.Buttons.Add(key, label, button)
    if not entry then return false end
    orderDirty = true
    ns.Collection.Watch(entry, requestCollectionRetry)
    return true
end

function App.IsReady() return ready end
function App.IsPending() return pending end
function App.Initialize()
    if initialized then return end
    ns.Settings.Initialize()
    ns.Localization.Use(ns.Settings.GetLanguage(), GetLocale())
    ns.Localization.SetOnChanged(function()
        if ready then ns.Window.Refresh() end
    end)
    initialized = true
end

function App.Apply()
    if not ready then return end
    if InCombatLockdown() then
        pending = true
        return
    end
    pending, retryCollection = false, false
    for _, entry in ipairs(ns.Buttons.All()) do
        local shouldCollect = not ns.Settings.IsException(entry.key)
        if shouldCollect ~= (entry.collected == true) then
            if shouldCollect then
                ns.Collection.Collect(entry, ns.Window.CreateSlot)
            else
                ns.Collection.Release(entry)
            end
        elseif entry.needsAnchor then
            ns.Collection.Anchor(entry)
        end
        -- A button can become restricted after discovery or during an external move.
        retryCollection = retryCollection or entry.needsAnchor == true or shouldCollect ~= (entry.collected == true)
    end
    ns.Window.Refresh()
end

local function noteDiscovered(key, label, button)
    if register(key, label, button) then scanChanged = true end
end

function App.Scan()
    if not ready then return end
    if InCombatLockdown() then
        pending = true
        return
    end
    scanChanged = false
    ns.Discovery.Scan(noteDiscovered)
    sortButtons()
    -- Existing buttons still refresh visibility and icons on each scan. Only
    -- recheck placement when discovery or a deferred move can change it.
    if scanChanged or pending or retryCollection then
        App.Apply()
    else
        ns.Window.Refresh()
    end
end

function App.Start()
    if ready then return end
    App.Initialize()
    ns.Window.Create()
    ns.MinimapButton.Create()
    ready = true
    App.Scan()
end

function App.Toggle(settings)
    if not ready then return end
    if InCombatLockdown() then
        if not settings and ns.Window.ToggleCombatPopup() then return end
        print("|cffffd100CompactAddonButtons:|r " .. ns.Localization.Text("LOCKED"))
        return
    end
    App.Scan()
    ns.Window.Toggle(settings == true)
end

function App.SetException(key, enabled)
    ns.Settings.SetException(key, enabled)
    App.Apply()
end

function App.SetAllExceptions(enabled)
    if not ready then return end
    for _, entry in ipairs(ns.Buttons.All()) do
        ns.Settings.SetException(entry.key, enabled)
    end
    App.Apply()
end

function App.SetLanguage(locale)
    if not initialized or (locale ~= "auto" and not ns.Localization.IsSupported(locale)) then return false end
    local preference = locale == "auto" and "auto" or ns.Localization.Resolve(locale)
    ns.Settings.SetLanguage(preference)
    ns.Localization.Use(preference)
    return true
end

function App.SetColumns(value)
    if not ns.Settings.SetColumns(value) then return false end
    App.Apply()
    return true
end

function App.SetIconSize(value)
    if not ns.Settings.SetIconSize(value) then return false end
    if ready then App.Apply() end
    return true
end

function App.MoveButton(source, target)
    if not ready or InCombatLockdown() then return end
    if not ns.Settings.MoveButton(ns.Buttons.All(), source, target) then return end
    ns.Settings.SetButtonCategory(source, ns.Settings.GetButtonCategory(target))
    orderDirty = true
    sortButtons()
    ns.Window.Refresh()
end

function App.SetButtonCategory(key, name)
    if ns.Settings.SetButtonCategory(key, name) then ns.Window.Refresh() end
end

function App.SetPopupManual(enabled)
    if not ns.Settings.SetPopupManual(enabled) then return false end
    if ready then App.Apply() end
    return true
end

function App.SetPopup(anchor, x, y)
    if not ns.Settings.SetPopup(anchor, x, y) then return false end
    if ready then App.Apply() end
    return true
end

function App.RegisterButton(key, label, button)
    if
        not ns.Compatibility.IsPublic(key)
        or not ns.Compatibility.IsPublic(label)
        or not ns.Compatibility.IsPublic(button)
    then
        return false
    end
    local buttonType = type(button)
    if
        type(key) ~= "string"
        or key == ""
        or (buttonType ~= "table" and buttonType ~= "userdata")
        or not ns.Compatibility.IsReadable(button)
        or type(button.GetName) ~= "function"
        or type(button.IsObjectType) ~= "function"
        or not button:IsObjectType("Frame")
    then
        return false
    end
    if label ~= nil and (type(label) ~= "string" or label == "") then return false end
    local added = register("custom:" .. key, label or key, button)
    if added and ready then
        sortButtons()
        App.Apply()
    end
    return added
end

function App.OnCombatStart()
    if not ready then return end
    ns.MinimapButton.StopDragging()
    ns.Window.PrepareForCombat()
end

function App.OnCombatEnd()
    if not ready then return end
    App.Scan()
    ns.MinimapButton.Position()
end
