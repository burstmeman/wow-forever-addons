local _, ns = ...
local Settings = {}
ns.Settings = Settings
Settings.DEFAULT_ICON_SIZE = 32
Settings.MIN_ICON_SIZE, Settings.MAX_ICON_SIZE, Settings.ICON_SIZE_STEP = 24, 48, 4
Settings.MIN_COLUMNS, Settings.MAX_COLUMNS = 1, 12
Settings.MIN_POPUP_OFFSET, Settings.MAX_POPUP_OFFSET = -255, 256
Settings.POPUP_ANCHORS = {
    "LEFT",
    "RIGHT",
    "TOP",
    "BOTTOM",
}
local db
local categoryRevision = 0
local legacyDirections = {
    LEFT = { -1, 0 },
    RIGHT = { 1, 0 },
    TOP = { 0, 1 },
    BOTTOM = { 0, -1 },
    TOPLEFT = { -1, 1 },
    TOPRIGHT = { 1, 1 },
    BOTTOMLEFT = { -1, -1 },
    BOTTOMRIGHT = { 1, -1 },
}
local popupAnchors = {}
for _, name in ipairs(Settings.POPUP_ANCHORS) do
    popupAnchors[name] = true
end
local anchors = {
    CENTER = true,
    TOP = true,
    BOTTOM = true,
    LEFT = true,
    RIGHT = true,
    TOPLEFT = true,
    TOPRIGHT = true,
    BOTTOMLEFT = true,
    BOTTOMRIGHT = true,
}

local function finite(value) return type(value) == "number" and value == value and math.abs(value) < math.huge end

local function validPosition(position)
    return type(position) == "table"
        and anchors[position[1]]
        and anchors[position[2]]
        and finite(position[3])
        and finite(position[4])
end

local function validColumns(value)
    return finite(value)
        and value == math.floor(value)
        and value >= Settings.MIN_COLUMNS
        and value <= Settings.MAX_COLUMNS
end

local function validIconSize(value)
    return finite(value)
        and value >= Settings.MIN_ICON_SIZE
        and value <= Settings.MAX_ICON_SIZE
        and value % Settings.ICON_SIZE_STEP == 0
end

local function validOffset(value)
    return finite(value)
        and value == math.floor(value)
        and value >= Settings.MIN_POPUP_OFFSET
        and value <= Settings.MAX_POPUP_OFFSET
end

local function categoryName(value)
    if type(value) ~= "string" then return nil end
    local name = value:match("^%s*(.-)%s*$")
    if name ~= "" and #name <= 128 and not name:find("%c") then return name end
end

local function categoryIndex(name)
    for index, category in ipairs(db.categories) do
        if category == name then return index end
    end
end

local function initializeCategories()
    local saved = db.categories
    db.categories = {}
    if type(saved) == "table" then
        for _, value in ipairs(saved) do
            local name = categoryName(value)
            if name and not categoryIndex(name) then db.categories[#db.categories + 1] = name end
        end
    end
    if type(db.buttonCategories) ~= "table" then db.buttonCategories = {} end
    for key, name in pairs(db.buttonCategories) do
        if type(key) ~= "string" or not categoryIndex(name) then db.buttonCategories[key] = nil end
    end
    categoryRevision = categoryRevision + 1
end

function Settings.Initialize()
    if type(CompactAddonButtonsDB) ~= "table" and type(BetterAddonButtonsDB) == "table" then
        CompactAddonButtonsDB = BetterAddonButtonsDB
    end
    BetterAddonButtonsDB = nil
    if type(CompactAddonButtonsDB) ~= "table" then CompactAddonButtonsDB = {} end
    db = CompactAddonButtonsDB
    if type(db.exceptions) ~= "table" then db.exceptions = {} end
    if not finite(db.angle) then db.angle = 220 end
    if not validPosition(db.position) then db.position = { "CENTER", "CENTER", 0, 0 } end
    if type(db.language) ~= "string" then db.language = "auto" end
    if not validColumns(db.columns) then db.columns = 6 end
    if not validIconSize(db.iconSize) then db.iconSize = Settings.DEFAULT_ICON_SIZE end
    if type(db.buttonOrder) ~= "table" then db.buttonOrder = {} end
    for key, rank in pairs(db.buttonOrder) do
        if type(key) ~= "string" or not finite(rank) or rank < 1 or rank > 1000000000 or rank ~= math.floor(rank) then
            db.buttonOrder[key] = nil
        end
    end
    initializeCategories()
    -- Preserve old placement data while migrating the one-axis gap to independent offsets.
    if db.popupManual ~= true then db.popupManual = false end
    local oldDirection = legacyDirections[db.popupAnchor] or legacyDirections.LEFT
    if not popupAnchors[db.popupAnchor] then db.popupAnchor = oldDirection[1] == 1 and "RIGHT" or "LEFT" end
    local direction = legacyDirections[db.popupAnchor]
    local gap = finite(db.popupOffset)
            and db.popupOffset >= 0
            and db.popupOffset <= 200
            and db.popupOffset == math.floor(db.popupOffset)
            and db.popupOffset
        or 6
    if db.popupOffsetX == nil then db.popupOffsetX = oldDirection[1] * gap - direction[1] * 6 end
    if db.popupOffsetY == nil then db.popupOffsetY = oldDirection[2] * gap - direction[2] * 6 end
    if not validOffset(db.popupOffsetX) then db.popupOffsetX = 0 end
    if not validOffset(db.popupOffsetY) then db.popupOffsetY = 0 end
    db.version = 3
end

function Settings.GetAngle() return db.angle end
function Settings.SetAngle(value)
    if finite(value) then db.angle = value % 360 end
end
function Settings.GetPosition() return unpack(db.position) end
function Settings.SetPosition(point, relativePoint, x, y)
    local position = { point, relativePoint, x, y }
    if validPosition(position) then db.position = position end
end
function Settings.IsException(key) return db.exceptions[key] == true end
function Settings.SetException(key, enabled) db.exceptions[key] = enabled and true or nil end
function Settings.RenameException(oldKey, newKey)
    if db.exceptions[oldKey] then db.exceptions[newKey] = true end
    db.exceptions[oldKey] = nil
end
function Settings.GetLanguage() return db.language end
function Settings.SetLanguage(locale) db.language = locale end
function Settings.GetColumns() return db.columns end
function Settings.SetColumns(value)
    if not validColumns(value) then return false end
    db.columns = value
    return true
end
function Settings.GetIconSize() return db.iconSize end
function Settings.SetIconSize(value)
    if not validIconSize(value) then return false end
    db.iconSize = value
    return true
end
function Settings.GetCategories() return db.categories end
function Settings.GetCategoryRevision() return categoryRevision end
function Settings.GetButtonCategory(key) return db.buttonCategories[key] or "" end
function Settings.AddCategory(value)
    local name = categoryName(value)
    if not name or categoryIndex(name) then return nil end
    db.categories[#db.categories + 1] = name
    categoryRevision = categoryRevision + 1
    return name
end
function Settings.RemoveCategory(name)
    local index = categoryIndex(name)
    if not index then return false end
    table.remove(db.categories, index)
    for key, category in pairs(db.buttonCategories) do
        if category == name then db.buttonCategories[key] = nil end
    end
    categoryRevision = categoryRevision + 1
    return true
end
function Settings.SetButtonCategory(key, name)
    if type(key) ~= "string" or (name ~= "" and not categoryIndex(name)) then return false end
    db.buttonCategories[key] = name ~= "" and name or nil
    return true
end
function Settings.RenameButtonCategory(oldKey, newKey)
    if db.buttonCategories[oldKey] then db.buttonCategories[newKey] = db.buttonCategories[oldKey] end
    db.buttonCategories[oldKey] = nil
end
function Settings.GetButtonRank(key) return db.buttonOrder[key] or math.huge end
function Settings.RenameButtonRank(oldKey, newKey)
    if db.buttonOrder[oldKey] then db.buttonOrder[newKey] = db.buttonOrder[oldKey] end
    db.buttonOrder[oldKey] = nil
end
function Settings.MoveButton(entries, source, target)
    local from, to
    for index, entry in ipairs(entries) do
        if entry.key == source then from = index end
        if entry.key == target then to = index end
    end
    if not from or not to or from == to then return false end
    local ranks, ordered = db.buttonOrder, {}
    for key in pairs(ranks) do
        ordered[#ordered + 1] = key
    end
    table.sort(ordered, function(a, b)
        if ranks[a] == ranks[b] then return a < b end
        return ranks[a] < ranks[b]
    end)
    -- Keep ranks for buttons whose addons have not loaded this session.
    for index, key in ipairs(ordered) do
        ranks[key] = index
    end
    local nextRank = #ordered
    for _, entry in ipairs(entries) do
        if not ranks[entry.key] then
            nextRank = nextRank + 1
            ranks[entry.key] = nextRank
        end
    end
    -- Shift the intervening registered buttons without changing ranks for unloaded addons.
    local step = from < to and 1 or -1
    local previous = ranks[source]
    for index = from + step, to, step do
        local key = entries[index].key
        ranks[key], previous = previous, ranks[key]
    end
    ranks[source] = previous
    return true
end
function Settings.GetPopupManual() return db.popupManual == true end
function Settings.SetPopupManual(enabled)
    db.popupManual = enabled and true or false
    return true
end
function Settings.GetPopupAnchor() return db.popupAnchor end
function Settings.GetPopupOffsetX() return db.popupOffsetX end
function Settings.GetPopupOffsetY() return db.popupOffsetY end
function Settings.SetPopup(anchor, x, y)
    if anchor ~= nil and not popupAnchors[anchor] then return false end
    if x ~= nil and not validOffset(x) then return false end
    if y ~= nil and not validOffset(y) then return false end
    if anchor == nil and x == nil and y == nil then return false end
    if anchor ~= nil then db.popupAnchor = anchor end
    if x ~= nil then db.popupOffsetX = x end
    if y ~= nil then db.popupOffsetY = y end
    return true
end
