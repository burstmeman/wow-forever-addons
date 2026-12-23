local combat, frames = false, {}
local stats = { hooks = 0, menus = 0, choices = 0, textWrites = 0, pointWrites = 0, textureWrites = 0 }
local methods = {}
local function noop() end
for _, method in ipairs({
    "SetBackdrop",
    "SetBackdropColor",
    "SetBackdropBorderColor",
    "SetClampedToScreen",
    "SetMovable",
    "RegisterForDrag",
    "RegisterForClicks",
    "SetHighlightTexture",
    "SetVertexColor",
    "SetJustifyH",
    "SetHitRectInsets",
    "SetTextColor",
    "SetAutoFocus",
    "SetMaxLetters",
    "SetOwner",
    "AddLine",
    "StartMoving",
    "StopMovingOrSizing",
}) do
    methods[method] = noop
end
function methods:SetTexture(value)
    stats.textureWrites = stats.textureWrites + 1
    self.image = value
end
function methods:GetTexture() return self.image end
function methods:SetTexCoord(...) self.coords = { ... } end
function methods:GetTexCoord() return unpack(self.coords or { 0, 0, 0, 1, 1, 0, 1, 1 }) end
function methods:GetName() return self.name end
function methods:GetParent() return self.parent end
function methods:GetChildren()
    local result = {}
    for _, frame in ipairs(frames) do
        if frame.parent == self then result[#result + 1] = frame end
    end
    return unpack(result)
end
function methods:IsObjectType(kind)
    return self.kind == kind or (kind == "Frame" and self.kind ~= "Texture" and self.kind ~= "FontString")
end
function methods:IsProtected() return self.protected end
function methods:SetParent(parent) self.parent = parent end
function methods:SetPoint(...)
    stats.pointWrites = stats.pointWrites + 1
    self.points[#self.points + 1] = { ... }
end
function methods:ClearAllPoints() self.points = {} end
function methods:GetPoint(index) return unpack(self.points[index or 1] or {}) end
function methods:GetNumPoints() return #self.points end
function methods:SetSize(w, h)
    self.width, self.height = w, h
end
function methods:SetWidth(w) self.width = w end
function methods:SetHeight(h) self.height = h end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:SetFrameLevel(level) self.frameLevel = level end
function methods:GetFrameLevel() return self.frameLevel or (self.parent and self.parent:GetFrameLevel() + 1) or 0 end
function methods:SetFrameStrata(strata) self.frameStrata = strata end
function methods:GetFrameStrata() return self.frameStrata or (self.parent and self.parent:GetFrameStrata()) or "MEDIUM" end
function methods:SetFixedFrameStrata(fixed) self.fixedStrata = fixed end
function methods:HasFixedFrameStrata() return self.fixedStrata == true end
function methods:SetFixedFrameLevel(fixed) self.fixedLevel = fixed end
function methods:HasFixedFrameLevel() return self.fixedLevel == true end
function methods:EnableMouse(enabled) self.mouseEnabled = enabled end
function methods:IsMouseEnabled()
    return self.mouseEnabled == true or (self.mouseEnabled == nil and self.kind == "Button")
end
function methods:GetScale() return self.scale or 1 end
function methods:SetScale(value) self.scale = value end
function methods:GetEffectiveScale() return self.scale or 1 end
function methods:GetCenter() return self.centerX or 200, self.centerY or 200 end
function methods:GetNormalTexture() return self.texture end
function methods:GetRegions() return unpack(self.regions or {}) end
function methods:SetScript(event, fn) self.scripts[event] = fn end
function methods:GetScript(event) return self.scripts[event] end
function methods:HookScript(event, fn)
    local old = self.scripts[event]
    self.scripts[event] = function(...)
        if old then old(...) end
        fn(...)
    end
end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:Show()
    if self.shown then return end
    self.shown = true
    if not self:IsVisible() then return end
    if self.scripts.OnShow then self.scripts.OnShow(self) end
    -- A child becomes visible when its hidden ancestor is shown.
    for _, frame in ipairs(frames) do
        if frame ~= self and frame.scripts.OnShow and frame:IsVisible() then
            local parent = frame.parent
            while parent and parent ~= self do
                parent = parent.parent
            end
            if parent then frame.scripts.OnShow(frame) end
        end
    end
end
function methods:Hide()
    local shown = self.shown
    self.shown = false
    if shown and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:SetShown(shown)
    if shown then
        self:Show()
    else
        self:Hide()
    end
end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:SetText(value)
    stats.textWrites = stats.textWrites + 1
    self.value = value
    if self.fontString then self.fontString.value = value end
end
function methods:SetFont(path, size, flags) self.font = { path, size, flags } end
function methods:GetFont() return unpack(self.font or { "Fonts\\FRIZQT__.TTF", 12, "" }) end
function methods:GetFontString()
    if not self.fontString then self.fontString = self:CreateFontString() end
    return self.fontString
end
function methods:SetWordWrap(wrap) self.wordWrap = wrap end
function methods:SetMaxLines(count) self.maxLines = count end
function methods:GetUnboundedStringWidth()
    local _, size = self:GetFont()
    local chars = self:GetText():gsub("[\128-\191]", "")
    return #chars * size / 2
end
function methods:GetText() return self.value or "" end
function methods:SetChecked(value) self.checked = value end
function methods:SetEnabled(enabled)
    local changed = self:IsEnabled() ~= (enabled and true or false)
    self.enabled = enabled and true or false
    local handler = self.scripts[enabled and "OnEnable" or "OnDisable"]
    if changed and handler then handler(self) end
end
function methods:IsEnabled() return self.enabled ~= false end
function methods:GetChecked() return self.checked end
function methods:SetJustifyH(value) self.justifyH = value end
function methods:GetJustifyH() return self.justifyH end
function methods:SetOrientation(value) self.orientation = value end
function methods:SetMinMaxValues(minimum, maximum)
    self.minimum, self.maximum = minimum, maximum
end
function methods:GetMinMaxValues() return self.minimum, self.maximum end
function methods:SetValueStep(value) self.step = value end
function methods:SetThumbTexture(value)
    self.thumb = CreateFrame("Texture", nil, self)
    self.thumb.texture = value
end
function methods:GetThumbTexture() return self.thumb end
function methods:GetValue() return self.sliderValue or 0 end
function methods:SetValue(value)
    value = math.max(self.minimum, math.min(self.maximum, value))
    if self.sliderValue == value then return end
    self.sliderValue = value
    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
end
function methods:ClearFocus() self.focus = false end
function methods:SetVerticalScroll(value) self.scroll = value end
function methods:GetVerticalScroll() return self.scroll or 0 end
function methods:SetScrollChild(child) self.child = child end

function CreateFrame(kind, name, parent)
    -- Do not assume that new or reparented frames dynamically inherit strata.
    local frame = setmetatable({
        kind = kind,
        name = name,
        parent = parent,
        points = {},
        frameStrata = "MEDIUM",
        scripts = {},
        events = {},
        shown = true,
        width = 100,
        height = 100,
    }, { __index = methods })
    frames[#frames + 1] = frame
    if kind == "DropdownButton" then frame.Text = frame:CreateFontString() end
    if name then _G[name] = frame end
    return frame
end
function methods:CreateFontString() return CreateFrame("FontString", nil, self) end
function methods:CreateTexture() return CreateFrame("Texture", nil, self) end
function hooksecurefunc(object, method, callback)
    stats.hooks = stats.hooks + 1
    local original = object[method]
    object[method] = function(self, ...)
        original(self, ...)
        callback(self, ...)
    end
end
GetLocale = function() return TEST_LOCALE end
InCombatLockdown = function() return combat end
tinsert = table.insert
UISpecialFrames, SlashCmdList = {}, {}
UIParent = CreateFrame("Frame", "UIParent")
UIParent:SetSize(1920, 1080)
Minimap = CreateFrame("Frame", "Minimap", UIParent)
MinimapBackdrop = CreateFrame("Frame", "MinimapBackdrop", UIParent)
GameTooltip = CreateFrame("Frame", "GameTooltip", UIParent)
GetCursorPosition = function() return 250, 200 end
math.atan2 = math.atan2 or function(y, x) return math.atan(y / x) end

TestUI = { frames = frames, stats = stats, SetCombat = function(value) combat = value end }

-- Model an overlapping mouse-enabled ancestor, as with the popup's backdrop panel.
function TestUI.MouseTarget(frame)
    if not frame:IsVisible() then return nil end
    local strata = {
        BACKGROUND = 1,
        LOW = 2,
        MEDIUM = 3,
        HIGH = 4,
        DIALOG = 5,
        FULLSCREEN = 6,
        FULLSCREEN_DIALOG = 7,
        TOOLTIP = 8,
    }
    local target, parent = frame, frame:GetParent()
    while parent do
        local above = strata[parent:GetFrameStrata()] > strata[target:GetFrameStrata()]
            or (parent:GetFrameStrata() == target:GetFrameStrata() and parent:GetFrameLevel() >= target:GetFrameLevel())
        if parent:IsMouseEnabled() and above then target = parent end
        parent = parent:GetParent()
    end
    return target
end

function methods:SetupMenu(builder)
    self.menuBuilder = builder
    -- The client generates and reads the initial selection during SetupMenu.
    self:GenerateMenu()
end
function methods:GenerateMenu()
    stats.menus = stats.menus + 1
    local owner = self
    self.choices = {}
    local menu = {}
    function menu:CreateRadio(label, selected, choose, value)
        stats.choices = stats.choices + 1
        local choice = { label = label, selected = selected, choose = choose, value = value }
        function choice:SetEnabled(enabled) self.enabled = enabled end
        function choice:AddInitializer(initializer) self.initializer = initializer end
        owner.choices[#owner.choices + 1] = choice
        if selected(value) then owner.selectedText = label end
        return choice
    end
    self.menuBuilder(self, menu)
end
