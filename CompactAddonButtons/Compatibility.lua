local _, ns = ...
local Compatibility = {}
ns.Compatibility = Compatibility

function Compatibility.IsPublic(value) return not issecretvalue or not issecretvalue(value) end

function Compatibility.IsReadable(object)
    if not Compatibility.IsPublic(object) or not object then return false end
    local forbidden = object.IsForbidden and object:IsForbidden()
    if not Compatibility.IsPublic(forbidden) or forbidden then return false end
    local hasSecrets = object.HasAnySecretAspect and object:HasAnySecretAspect()
    return Compatibility.IsPublic(hasSecrets) and not hasSecrets
end

function Compatibility.CanManage(frame)
    if not Compatibility.IsReadable(frame) then return false end
    local protected = frame.IsProtected and frame:IsProtected()
    return Compatibility.IsPublic(protected) and not protected
end
