-- Local transient visual components only. No projectile actors or collision bodies.
local R=require('runtime')
local T=require('telemetry')
local G=require('world_geometry')
local A=require('trajectory_animation')
local animation={}
local visible=false
local parameter_values={}
local W={}
local component,owner,materials,two_sided,plain,failed,cleaned
local section_sizes={}
local section_indices={}
local name='MDTrajectoryWorldRibbon'
local identity={Rotation={X=0,Y=0,Z=0,W=1},Translation={X=0,Y=0,Z=0},Scale3D={X=1,Y=1,Z=1}}
function W.hide()
    animation={}
    if not cleaned then pcall(W.cleanup) end
    if visible and R.valid(component) then pcall(function() component:SetVisibility(false,false) end) end
    visible=false
end
function W.cleanup()
    -- Exact mod-owned name only; also removes previous Lua session's component.
    for _,item in ipairs(FindAllOf('ProceduralMeshComponent') or {}) do
        if R.valid(item) and item:GetFName():ToString()==name then
            item:SetVisibility(false,false)
            item:K2_DestroyComponent(item:GetOwner())
        end
    end
    component=nil;owner=nil;materials=nil;section_sizes={};section_indices={};animation={};parameter_values={};visible=false;cleaned=true
end
local thread_path='/Game/MDTrajectory/M_TrajectoryThread.M_TrajectoryThread'
local plain_path='/Engine/EngineMaterials/Widget3DPassThrough_Translucent.Widget3DPassThrough_Translucent'
local box_path='/Engine/EngineMaterials/Widget3DPassThrough.Widget3DPassThrough'
-- The thread material comes from a mod pak, which the base game's asset
-- registry does not list. Returns nil when the pak is not mounted.
local function thread_material()
    local material=StaticFindObject(thread_path)
    if R.valid(material) then return material end
    local ok,loaded=pcall(function()
        return StaticFindObject('/Script/AssetRegistry.Default__AssetRegistryHelpers'):GetAsset({ObjectPath=FName(thread_path)})
    end)
    if ok and R.valid(loaded) then return loaded end
end
local function engine_material(path)
    local material=StaticFindObject(path)
    if not R.valid(material) then LoadAsset(path);material=StaticFindObject(path) end
    return material
end
local function texture(pawn,file)
    local source=assert(package.searchpath('config',package.path))
    local rendering=StaticFindObject('/Script/Engine.Default__KismetRenderingLibrary')
    -- gsub returns both the path and replacement count. Do not forward both
    -- results into the reflected engine call.
    local path=source:gsub('config%.lua$','../Textures/'..file)
    local imported=rendering:ImportFileAsTexture2D(pawn,path)
    assert(R.valid(imported),file..' unavailable')
    return imported
end
-- An engine widget material showing one of the mod's textures. The material
-- blends the texture over BackColor by the texture's alpha, so a black
-- BackColor turns the soft edges black. Give it the texture's own colour.
local line_colour={R=0.9,G=0.74,B=0.48,A=0}
local outline_colour={R=1,G=0.52,B=0.08,A=0}
local function textured(instance,image,back)
    instance:SetTextureParameterValue(FName('SlateUI'),image)
    instance:SetVectorParameterValue(FName('TintColorAndOpacity'),{R=1,G=1,B=1,A=1})
    instance:SetVectorParameterValue(FName('BackColor'),back)
    instance:SetScalarParameterValue(FName('OpacityFromTexture'),1)
end
-- What the material instance ended up with, for the diagnostic log.
local function readback(instance)
    local ok,value=pcall(function()
        local tint=instance:K2_GetVectorParameterValue(FName('TintColorAndOpacity'))
        local back=instance:K2_GetVectorParameterValue(FName('BackColor'))
        return {tint={R=tint.R,G=tint.G,B=tint.B,A=tint.A},back={R=back.R,G=back.G,B=back.B,A=back.A},
            texture=R.name(instance:K2_GetTextureParameterValue(FName('SlateUI'))),
            opacity_from_texture=instance:K2_GetScalarParameterValue(FName('OpacityFromTexture'))}
    end)
    return ok and value or tostring(value)
end
local function ensure(pawn,options)
    if not cleaned then W.cleanup() end
    if R.valid(component) and R.valid(owner) and owner:GetAddress()==pawn:GetAddress() then return end
    W.cleanup()
    assert(pawn:IsLocallyControlled(),'world renderer requires local pawn')
    local material=options.pak_materials~=false and thread_material() or nil
    plain=material==nil
    if plain then
        -- Without the pak: a two-sided translucent engine material and a texture.
        material=engine_material(plain_path)
        assert(R.valid(material),'engine line material unavailable')
        two_sided=true
    else
        -- Never change a shared material or attempt to recompile its cooked shader.
        assert(material.bDisableDepthTest==false,'world material must use depth testing')
        two_sided=material.TwoSided==true
    end
    local class=StaticFindObject('/Script/ProceduralMeshComponent.ProceduralMeshComponent')
    assert(R.valid(class),'procedural mesh class unavailable')
    component=StaticConstructObject(class,pawn,FName(name),0x40) -- RF_Transient
    assert(R.valid(component),'world component creation failed')
    owner=pawn
    component:SetVisibility(false,false)
    component:SetCollisionEnabled(0) -- NoCollision, before registration
    component:SetGenerateOverlapEvents(false)
    component:SetCastShadow(false)
    component:SetIsReplicated(false)
    -- Manual attachment leaves the identity transform fixed in world space.
    pawn:FinishAddComponent(component,true,identity)
    component:SetHiddenInGame(false,false)
    materials={}
    materials[1]=component:CreateDynamicMaterialInstance(0,material,FName('MDTrajectoryThread'))
    assert(R.valid(materials[1]),'trajectory material instance creation failed')
    if plain then
        textured(materials[1],texture(pawn,'world-arc.png'),line_colour)
        materials[1]:SetVectorParameterValue(FName('TintColorAndOpacity'),{R=1,G=1,B=1,A=0})
    else
        materials[1]:SetScalarParameterValue(FName('Reveal'),0)
    end
    -- With the plain line the outline shares its two-sided material, so both
    -- sections are built with the same winding.
    local box_material=engine_material(plain and plain_path or box_path)
    assert(R.valid(box_material) and (plain or box_material.bDisableDepthTest==false),'box material unavailable')
    materials[2]=component:CreateDynamicMaterialInstance(1,box_material,FName('MDTrajectoryBox'))
    assert(R.valid(materials[2]),'box material instance creation failed')
    textured(materials[2],texture(pawn,'world-box.png'),outline_colour)
    T.log('world_renderer_ready',{material=plain and plain_path or thread_path,plain=plain,line=plain and readback(materials[1]) or nil,outline=readback(materials[2]),component=R.name(component),depth_test=true,
        responsive_aa=R.read(material,'bEnableResponsiveAA'),shading_model=R.read(material,'ShadingModel'),two_sided=two_sided,owner_hidden=R.read(pawn,'bHidden')})
end
function W.draw(pawn,result,eye,options,pull)
    if failed then return false end
    local ok,err=pcall(function()
        ensure(pawn,options)
        local values=A.frame(animation,T.time(pawn),pull,result.status=='hit')
        values.Opacity=options.opacity
        if plain then
            -- The engine material has one knob: fold the appearance into its alpha.
            local alpha=values.Reveal*values.Opacity*(0.78+0.22*values.DrawStrength)
            if parameter_values.alpha~=alpha then
                materials[1]:SetVectorParameterValue(FName('TintColorAndOpacity'),{R=1,G=1,B=1,A=alpha})
                parameter_values.alpha=alpha
            end
        else
            for key,value in pairs(values) do
                if parameter_values[key]~=value then
                    materials[1]:SetScalarParameterValue(FName(key),value)
                    parameter_values[key]=value
                end
            end
        end
        for i,mesh in ipairs(G.build(result,eye,options,two_sided,plain)) do
            if #mesh.triangles==0 then
                if section_sizes[i] then component:ClearMeshSection(i-1);section_sizes[i]=nil end
            elseif section_sizes[i]==#mesh.vertices and section_indices[i]==#mesh.triangles then
                component:UpdateMeshSection_LinearColor(i-1,mesh.vertices,mesh.normals,mesh.uv,{},{},{},mesh.colors,{})
            else
                component:CreateMeshSection_LinearColor(i-1,mesh.vertices,mesh.triangles,mesh.normals,mesh.uv,{},{},{},mesh.colors,{},false)
                section_sizes[i]=#mesh.vertices
                section_indices[i]=#mesh.triangles
            end
        end
        if not visible then component:SetVisibility(true,false);visible=true end
    end)
    if ok then return true end
    W.hide();failed=true
    T.log('world_renderer_error',{error=tostring(err),fallback='umg'})
    return false
end
return W
