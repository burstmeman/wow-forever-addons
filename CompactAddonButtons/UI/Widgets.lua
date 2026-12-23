local addonName, ns = ...
local Widgets = {}
ns.Widgets = Widgets
local interfaceFont = "Interface\\AddOns\\" .. addonName .. "\\Media\\CABInterface.ttf"

local function applyFont(region, size)
    local _, currentSize, flags = region:GetFont()
    region:SetFont(interfaceFont, size or currentSize or 12, flags or "")
end

function Widgets.Dropdown(parent, name)
    local dropdown = CreateFrame("DropdownButton", name, parent, "WowStyle1DropdownTemplate")
    Widgets.Layer(dropdown, parent)
    applyFont(dropdown.Text, 12)
    dropdown.Text:SetWordWrap(false)
    dropdown.Text:SetMaxLines(1)
    return dropdown
end

function Widgets.Radio(root, value, selected, choose, key) return root:CreateRadio(value, selected, choose, key) end

function Widgets.Layer(frame, parent)
    frame:SetFrameStrata(parent:GetFrameStrata())
    frame:SetFrameLevel(parent:GetFrameLevel() + 1)
end

function Widgets.Text(parent, font, value, x, y, keepGameFont)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    if not keepGameFont then applyFont(label) end
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(value)
    label:SetJustifyH("LEFT")
    return label
end

function Widgets.Slider(parent, width)
    local slider = CreateFrame("Slider", nil, parent)
    Widgets.Layer(slider, parent)
    slider:SetOrientation("HORIZONTAL")
    slider:EnableMouse(true)
    slider:SetSize(width, 16)
    slider:SetMinMaxValues(ns.Settings.MIN_POPUP_OFFSET, ns.Settings.MAX_POPUP_OFFSET)
    slider:SetValueStep(1)
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:GetThumbTexture():SetSize(24, 24)
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetTexture("Interface\\Buttons\\WHITE8X8")
    track:SetSize(width, 3)
    track:SetPoint("CENTER", slider, "CENTER", 0, 0)
    local minimum = Widgets.Text(slider, "GameFontDisableSmall", tostring(ns.Settings.MIN_POPUP_OFFSET), 0, -18)
    minimum:SetWidth(width / 2)
    local maximum = Widgets.Text(slider, "GameFontDisableSmall", tostring(ns.Settings.MAX_POPUP_OFFSET), 0, -18)
    maximum:ClearAllPoints()
    maximum:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT", 0, -2)
    maximum:SetJustifyH("RIGHT")
    return slider
end
function Widgets.Skin(frame)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    frame:SetBackdropColor(0.055, 0.05, 0.045, 0.97)
    frame:SetBackdropBorderColor(0.40, 0.33, 0.21, 0.95)
end
function Widgets.ButtonText(button, value)
    local label = button.caption
    local width = label:GetWidth()
    applyFont(label, 12)
    label:SetText(value)
    local required = label:GetUnboundedStringWidth()
    if required > width then applyFont(label, math.max(9, math.floor(12 * width / required))) end
end

local function colorCaption(button)
    if button:IsEnabled() then
        button.caption:SetTextColor(1, 0.82, 0)
    else
        button.caption:SetTextColor(0.5, 0.5, 0.5)
    end
end

function Widgets.Button(parent, value, width)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    Widgets.Layer(button, parent)
    button:SetSize(width, 22)
    -- Keep localized captions separate from the template's state-managed text.
    button:SetText("")
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("CENTER", button, "CENTER", 0, 0)
    label:SetWidth(width - 12)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    label:SetMaxLines(1)
    button.caption = label
    Widgets.ButtonText(button, value)
    colorCaption(button)
    button:HookScript("OnEnable", colorCaption)
    button:HookScript("OnDisable", colorCaption)
    return button
end
