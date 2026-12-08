-- The target outline without the material pak. Eight copies of the target's
-- meshes follow its pose. Each copy is turned about the eye so it lands
-- `width` pixels away, in one of the eight directions the old outline shader
-- sampled, and scaled about the eye so it sits just behind the surface it
-- copies without changing its size on screen. The target hides the middle of
-- every copy, so what shows is a ring that traces the model, and the scene in
-- front of the target hides the ring like any other geometry.
local R=require('runtime')
local T=require('telemetry')
local V=require('vector')
local K={}
K.width=2
-- How steeply a surface can turn away from the camera, in degrees, before
-- the copies show through it. Higher keeps more orange out of the body;
-- lower lets less of the ring hide behind whatever is just behind the target.
K.steepest=75
K.limit=4 -- Meshes copied per target.
K.prefix='MDTrajectoryOutlineCopy'
-- Unlit, translucent and compiled for skeletal meshes, with a Color parameter.
K.material='/Game/GFX/Materials/M_SimpleGhost.M_SimpleGhost'
K.colour={R=1,G=0.52,B=0.08,A=1}
local d=0.7071067811865476
K.offsets={{-1,0},{1,0},{0,-1},{0,1},{-d,-d},{d,-d},{-d,d},{d,d}}

-- Quaternions use the engine's layout and product: a*b applies b, then a.
function K.multiply(a,b)
    return {X=a.W*b.X+a.X*b.W+a.Y*b.Z-a.Z*b.Y,
        Y=a.W*b.Y-a.X*b.Z+a.Y*b.W+a.Z*b.X,
        Z=a.W*b.Z+a.X*b.Y-a.Y*b.X+a.Z*b.W,
        W=a.W*b.W-a.X*b.X-a.Y*b.Y-a.Z*b.Z}
end
local function inverse(q) return {X=-q.X,Y=-q.Y,Z=-q.Z,W=q.W} end
function K.rotate(q,v)
    local r=K.multiply(K.multiply(q,{X=v.X,Y=v.Y,Z=v.Z,W=0}),inverse(q))
    return V.new(r.X,r.Y,r.Z)
end
-- The shortest turn from unit direction a to unit direction b.
function K.between(a,b)
    local x,y,z=a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X
    local w=1+V.dot(a,b)
    local n=math.sqrt(x*x+y*y+z*z+w*w)
    if w<1e-6 or n<1e-12 then return nil end
    return {X=x/n,Y=y/n,Z=z/n,W=w/n}
end
-- How much to scale about the eye so a copy stays behind the surface it
-- copies. A copy turned by `angle` lands on target surface up to
-- angle*tan(steepest) of the distance farther away on a slope that steep, so
-- the copy is pushed back by that fraction. Being a fraction of the
-- distance, it covers the same slopes at any range.
function K.depth_scale(turns,steepest)
    local angle=0
    for _,q in ipairs(turns) do
        angle=math.max(angle,2*math.atan(math.sqrt(q.X*q.X+q.Y*q.Y+q.Z*q.Z),math.abs(q.W)))
    end
    return 1+angle*math.tan(math.rad(steepest))
end
-- Relative transform for a copy attached to `parent`, so the copy's world
-- transform is the parent's, turned by `turn` and scaled by `scale` about the
-- eye. The parent's scale is taken as uniform, as it is for creatures.
function K.relative(parent,eye,turn,scale)
    local moved=V.add(eye,V.scale(K.rotate(turn,V.sub(parent.location,eye)),scale))
    local back=inverse(parent.rotation)
    local local_offset=K.rotate(back,V.sub(moved,parent.location))
    local s=parent.scale
    return {Translation={X=local_offset.X/s.X,Y=local_offset.Y/s.Y,Z=local_offset.Z/s.Z},
        Rotation=K.multiply(K.multiply(back,turn),parent.rotation),
        Scale3D={X=scale,Y=scale,Z=scale}}
end
-- The eight turns that move the target by `width` pixels on screen, from the
-- view's own projection. Only the directions are used: deprojected rays start
-- on the near plane, not at the eye.
function K.turns(project,deproject,centre,width)
    local screen=project(centre)
    if not screen then return nil end
    local base=deproject(screen.X,screen.Y)
    if not base then return nil end
    local turns={}
    for i,o in ipairs(K.offsets) do
        local direction=deproject(screen.X+o[1]*width,screen.Y+o[2]*width)
        turns[i]=direction and K.between(base,direction)
        if not turns[i] then return nil end
    end
    return turns
end

local identity={Rotation={X=0,Y=0,Z=0,W=1},Translation={X=0,Y=0,Z=0},Scale3D={X=1,Y=1,Z=1}}
local groups={}
local target,material,failed,cleaned,visible
local serial=0
local project_out,origin_out,direction_out,hit_out={},{},{},{}
local function reset(out) for key in pairs(out) do out[key]=nil end;return out end
-- Array elements arrive wrapped; get() returns the component.
local function unwrap(value)
    local ok,result=pcall(function() return value:get() end)
    return ok and result or value
end
local function values(array)
    local out={}
    if type(array)=='table' then
        for _,value in ipairs(array) do out[#out+1]=unwrap(value) end
    else
        array:ForEach(function(_,value) out[#out+1]=unwrap(value) end)
    end
    return out
end
-- Leader-pose followers cannot lead; copy whichever component holds the bones.
local function leader(source)
    local ok,lead=pcall(function()
        local reference=source.MasterPoseComponent
        if reference==nil then return nil end
        local got,object=pcall(function() return reference:Get() end)
        if got then return object end
        return reference
    end)
    if ok and R.valid(lead) then return lead end
    return source
end
local function destroy(groups_to_remove)
    for _,group in ipairs(groups_to_remove) do
        for _,item in ipairs(group.items) do
            if R.valid(item) then pcall(function() item:SetVisibility(false,false);item:K2_DestroyComponent(item:GetOwner()) end) end
        end
    end
end
function K.cleanup()
    -- Exact mod-owned names only; also removes copies from an earlier Lua session.
    for _,class in ipairs({'SkeletalMeshComponent','StaticMeshComponent'}) do
        for _,item in ipairs(FindAllOf(class) or {}) do
            if R.valid(item) and item:GetFName():ToString():sub(1,#K.prefix)==K.prefix then
                pcall(function() item:SetVisibility(false,false);item:K2_DestroyComponent(item:GetOwner()) end)
            end
        end
    end
    groups={};target=nil;visible=false;cleaned=true
end
local function show(state)
    if visible==state then return end
    for _,group in ipairs(groups) do
        for _,item in ipairs(group.items) do
            if R.valid(item) then item:SetVisibility(state,false) end
        end
    end
    visible=state
end
function K.hide()
    local ok,err=pcall(function()
        if not cleaned then K.cleanup() end
        show(false)
    end)
    if not ok then T.log('outline_copies_error',{error=tostring(err),stage='hide'}) end
end
-- Every slot of every copy, hair and fur cards included, draws in one flat
-- colour. Whole hair cards fill in behind the real strands, which matches
-- what the old shader drew around a mane or tail.
local function ghost(pawn,colour)
    if not R.valid(material) then
        local base=StaticFindObject(K.material)
        if not R.valid(base) then LoadAsset(K.material);base=StaticFindObject(K.material) end
        assert(R.valid(base) and base.bUsedWithSkeletalMesh==true,'outline copy material unavailable')
        local library=StaticFindObject('/Script/Engine.Default__KismetMaterialLibrary')
        material=library:CreateDynamicMaterialInstance(pawn,base,FName('MDTrajectoryOutlineCopies'),1)
        assert(R.valid(material),'outline copy material instance unavailable')
        material:SetScalarParameterValue(FName('Opacity'),1)
    end
    material:SetVectorParameterValue(FName('Color'),{R=colour.R,G=colour.G,B=colour.B,A=1})
end
local function copy(pawn,source,skeletal)
    serial=serial+1
    local class=StaticFindObject(skeletal and '/Script/Engine.SkeletalMeshComponent' or '/Script/Engine.StaticMeshComponent')
    local item=StaticConstructObject(class,pawn,FName(string.format('%s_%d',K.prefix,serial)),0x40) -- RF_Transient
    assert(R.valid(item),'outline copy creation failed')
    item:SetVisibility(false,false)
    item:SetCollisionEnabled(0)
    item:SetCastShadow(false)
    item:SetReceivesDecals(false)
    item:SetIsReplicated(false)
    pawn:FinishAddComponent(item,true,identity)
    if skeletal then
        item:SetSkeletalMesh(source.SkeletalMesh,false)
        item:SetMasterPoseComponent(leader(source),true)
    else
        item:SetStaticMesh(source.StaticMesh)
    end
    for slot=0,item:GetNumMaterials()-1 do item:SetMaterial(slot,material) end
    item:K2_AttachToComponent(source,FName('None'),0,0,0,false) -- Keep relative.
    return item
end
local function build(pawn,actor,colour)
    destroy(groups);groups={};visible=false
    ghost(pawn,colour)
    local skeletal_class=StaticFindObject('/Script/Engine.SkeletalMeshComponent')
    local static_class=StaticFindObject('/Script/Engine.StaticMeshComponent')
    for _,source in ipairs(values(actor:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.MeshComponent')))) do
        if #groups>=K.limit then break end
        if R.valid(source) and source:IsVisible() and not source.bHiddenInGame and source.bRenderInMainPass then
            local skeletal=source:IsA(skeletal_class)
            if skeletal or source:IsA(static_class) then
                local group={source=source,items={}}
                for i=1,#K.offsets do group.items[i]=copy(pawn,source,skeletal) end
                groups[#groups+1]=group
            end
        end
    end
    assert(#groups>0,'target has no mesh to copy')
    target=actor
    T.log('outline_copies_ready',{actor=R.name(actor),meshes=#groups,copies=#groups*#K.offsets})
end
-- The camera's own location and the eight turns, or nil.
local function view(pc,centre,width)
    local turns=K.turns(function(point)
        if pc:ProjectWorldLocationToScreen(point,reset(project_out),false) then return {X=project_out.X,Y=project_out.Y} end
    end,function(x,y)
        if not pc:DeprojectScreenPositionToWorld(x,y,reset(origin_out),reset(direction_out)) then return nil end
        return V.unit(R.vec(direction_out))
    end,centre,width)
    if not turns then return nil end
    -- The same cached view the projection above comes from.
    local eye=R.vec(pc.PlayerCameraManager:GetCameraLocation())
    if not V.finite(eye) then return nil end
    return eye,turns
end
local function transform(component)
    local t=component:K2_GetComponentToWorld()
    return {location=R.vec(t.Translation),rotation={X=t.Rotation.X,Y=t.Rotation.Y,Z=t.Rotation.Z,W=t.Rotation.W},scale=R.vec(t.Scale3D)}
end
-- Draws the copies for this frame. False means the caller should use the
-- bone outline instead.
function K.draw(pc,pawn,actor,bounds,options)
    if failed then return false end
    local ok,result=pcall(function()
        if not cleaned then K.cleanup() end
        if not R.valid(actor) or not bounds then show(false);return false end
        local width=options and options.outline_width or K.width
        local eye,turns=view(pc,bounds.center,width)
        if not eye then show(false);return false end
        local stale=not R.valid(target) or target:GetAddress()~=actor:GetAddress()
        for _,group in ipairs(groups) do if not R.valid(group.source) then stale=true end end
        if stale then build(pawn,actor,options and options.highlight_color or K.colour) end
        local scale=K.depth_scale(turns,K.steepest)
        for _,group in ipairs(groups) do
            local parent=transform(group.source)
            for i,item in ipairs(group.items) do
                item:K2_SetRelativeTransform(K.relative(parent,eye,turns[i],scale),false,reset(hit_out),false)
            end
        end
        show(true)
        return true
    end)
    if ok then return result end
    failed=true
    pcall(function() destroy(groups);groups={};target=nil;visible=false end)
    T.log('outline_copies_error',{error=tostring(result),fallback='bone_outline'})
    return false
end
return K
