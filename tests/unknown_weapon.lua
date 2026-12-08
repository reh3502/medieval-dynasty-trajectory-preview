-- A ranged weapon missing from the table is named; any other item stays quiet.
local find=StaticFindObject
local lookups=0
StaticFindObject=function(path) lookups=lookups+1;return {path=path,IsValid=function() return true end} end
local R=require('runtime')
local S=require('state')
local Profiles=require('profiles')
local function valid() return true end
local class_name,base
local weapon={IsValid=valid,GetClass=function() return {IsValid=valid,GetFullName=function() return class_name end} end,
    IsA=function(_,class) return class.path==base end}
local pawn={IsValid=valid,IsLocallyControlled=valid,GetAddress=function() return 1 end,HeldItem=weapon}
local pc={IsValid=valid,IsLocalPlayerController=valid,Pawn=pawn}
local ok,err=pcall(function()
    class_name,base='BlueprintGeneratedClass /Game/New/BP_HoldableItem_NewBow.BP_HoldableItem_NewBow_C',Profiles.weapon_bases[1]
    local snap,reason=S.capture(pc,{enabled=true})
    assert(snap==nil and reason=='unknown_weapon:'..class_name,'Unlisted bow was not named: '..tostring(reason))
    class_name,base='BlueprintGeneratedClass /Game/New/BP_HoldableItem_NewPike.BP_HoldableItem_NewPike_C',Profiles.weapon_bases[2]
    assert(select(2,S.capture(pc,{enabled=true}))=='unknown_weapon:'..class_name)
    class_name,base='BlueprintGeneratedClass /Game/Tools/BP_HoldableItem_Axe.BP_HoldableItem_Axe_C',nil
    assert(select(2,S.capture(pc,{enabled=true}))=='unsupported_weapon','Ordinary item reported as a weapon')
    -- The class check runs once per class, not every frame.
    local before=lookups
    for _=1,120 do S.capture(pc,{enabled=true}) end
    assert(lookups==before,'Held item class was looked up again every frame')
    pawn.HeldItem=nil
    assert(select(2,S.capture(pc,{enabled=true}))=='unsupported_weapon')
    for class in pairs(Profiles.weapons) do
        if class:find('Legendary') then lookups=lookups+1 end
    end
    assert(lookups==before+3,'Legendary bow, crossbow and spear are not all listed')
end)
StaticFindObject=find
assert(ok,err)
print('PASS unlisted ranged weapons are named once, other items stay quiet, legendary weapons listed')
