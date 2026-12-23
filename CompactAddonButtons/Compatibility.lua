local _, ns = ...
local Compatibility = {}
ns.Compatibility = Compatibility

function Compatibility.IsPublic(value) return not issecretvalue or not issecretvalue(value) end

local function restricted(object, method)
    local check = object[method]
    if not Compatibility.IsPublic(check) then return true end
    if check == nil then return false end
    if type(check) ~= "function" then return true end
    local result = check(object)
    return not Compatibility.IsPublic(result) or result == true
end

function Compatibility.IsReadable(object)
    if not Compatibility.IsPublic(object) then return false end
    local kind = type(object)
    if kind ~= "table" and kind ~= "userdata" then return false end
    if kind == "table" and canaccesstable and not canaccesstable(object) then return false end
    return not restricted(object, "IsForbidden")
        and not restricted(object, "HasAccessConstraints")
        and not restricted(object, "HasAnySecretAspect")
        and not restricted(object, "HasSecretValues")
end

function Compatibility.CanManage(frame)
    return Compatibility.IsReadable(frame)
        and not restricted(frame, "HasAnyForbiddenAspects")
        and not restricted(frame, "IsProtected")
        and not restricted(frame, "IsAnchoringRestricted")
        and not restricted(frame, "IsAnchoringSecret")
end

function Compatibility.GetShown(frame)
    if not Compatibility.IsReadable(frame) then return nil end
    local shown = frame:IsShown()
    if Compatibility.IsPublic(shown) then return shown end
end
