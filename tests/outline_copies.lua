local V=require('vector')
local logs={}
package.loaded.telemetry={log=function(event,values) logs[#logs+1]={event=event,values=values} end}
local K=require('outline_copies')
local function near(a,b,tolerance,what)
    assert(math.abs(a-b)<=tolerance,(what or 'value')..': '..a..' vs '..b)
end
local function near_vec(a,b,tolerance,what)
    near(a.X,b.X,tolerance,what);near(a.Y,b.Y,tolerance,what);near(a.Z,b.Z,tolerance,what)
end
local function cross(a,b) return V.new(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end

-- A pinhole camera that is not lined up with the world axes.
local eye=V.new(120,-340,260)
local forward=V.unit(V.new(0.9,0.35,-0.12))
local right=V.unit(cross(V.new(0,0,1),forward))
local up=cross(forward,right)
local focal,cx,cy=960,960,540
local function project(p)
    local q=V.sub(p,eye)
    local z=V.dot(q,forward)
    if z<=0 then return nil end
    return {X=cx+focal*V.dot(q,right)/z,Y=cy-focal*V.dot(q,up)/z}
end
local function deproject(x,y)
    return V.unit(V.add(forward,V.add(V.scale(right,(x-cx)/focal),V.scale(up,-(y-cy)/focal))))
end

-- The turn from one direction to another lands exactly on it.
local a,b=V.unit(V.new(1,0.2,0.1)),V.unit(V.new(0.7,-0.4,0.3))
near_vec(K.rotate(K.between(a,b),a),b,1e-12,'between')
assert(K.between(a,V.scale(a,-1))==nil,'opposite directions have no shortest turn')

-- Each turn moves the target centre by exactly width pixels in its direction.
-- Parts at another depth (a muzzle half a metre nearer, ten degrees off
-- centre) move by the same amount to within a twentieth of a pixel, and
-- scaling about the eye never moves anything on screen.
local centre=V.add(eye,V.add(V.scale(forward,1500),V.add(V.scale(right,260),V.scale(up,-90))))
local muzzle=V.add(centre,V.new(-50,30,20))
local turns=K.turns(project,deproject,centre,2)
assert(#turns==8)
local base,muzzle_base=project(centre),project(muzzle)
for i,o in ipairs(K.offsets) do
    local moved=project(V.add(eye,K.rotate(turns[i],V.sub(centre,eye))))
    near(moved.X-base.X,2*o[1],1e-6,'centre shift x');near(moved.Y-base.Y,2*o[2],1e-6,'centre shift y')
    local m=project(V.add(eye,K.rotate(turns[i],V.sub(muzzle,eye))))
    near(m.X-muzzle_base.X,2*o[1],0.05,'muzzle shift x');near(m.Y-muzzle_base.Y,2*o[2],0.05,'muzzle shift y')
    local pushed=project(V.add(eye,V.scale(K.rotate(turns[i],V.sub(muzzle,eye)),1.4)))
    near(pushed.X,m.X,1e-6,'scaled x');near(pushed.Y,m.Y,1e-6,'scaled y')
end
assert(K.turns(function() return nil end,deproject,centre,2)==nil,'off-screen target has no turns')

-- A copy must stay behind the body wherever the body turns away from the
-- camera less steeply than K.steepest, in every direction and at any range,
-- and may show through a steeper one. Up close the push is a centimetre or
-- so, which keeps the ring beside the hooves above the ground.
local function shows_through(distance,tilt)
    local toward=V.unit(V.sub(centre,eye))
    local point=V.add(eye,V.scale(toward,distance))
    local around=K.turns(project,deproject,point,2)
    local scale=K.depth_scale(around,K.steepest)
    local side=V.unit(cross(toward,V.new(0,0,1)))
    local above=cross(side,toward)
    for _,way in ipairs({side,above,V.unit(V.add(side,above)),V.unit(V.sub(side,above))}) do
        for _,sign in ipairs({-1,1}) do
            local normal=V.add(V.scale(toward,-math.cos(math.rad(tilt))),V.scale(way,sign*math.sin(math.rad(tilt))))
            for _,turn in ipairs(around) do
                local copy=V.scale(K.rotate(turn,V.sub(point,eye)),scale)
                local ray=V.unit(copy)
                local body=V.dot(V.sub(point,eye),normal)/V.dot(ray,normal)
                if V.length(copy)<body then return true,scale end
            end
        end
    end
    return false,scale
end
for _,distance in ipairs({150,600,1500}) do
    assert(not shows_through(distance,K.steepest-1),'copies show through a slope under the limit at '..distance..' cm')
    assert(shows_through(distance,K.steepest+5),'the slope limit is looser than it says at '..distance..' cm')
end
local _,close=shows_through(150,0)
assert(150*(close-1)<1.5,'pushed too far back up close: '..150*(close-1)..' cm')
local bounds={center=centre,extent=V.new(80,30,60)}
local scale=K.depth_scale(turns,K.steepest)

-- Attached copies end up exactly where the eye-space turn and scale put them.
local parent={location=V.new(1400,120,40),rotation={X=0.1,Y=-0.2,Z=0.3,W=0.927},scale=V.new(1.3,1.3,1.3)}
local n=math.sqrt(0.1^2+0.2^2+0.3^2+0.927^2)
parent.rotation={X=0.1/n,Y=-0.2/n,Z=0.3/n,W=0.927/n}
local function world(t,p)
    local scaled=V.new(p.X*t.scale.X,p.Y*t.scale.Y,p.Z*t.scale.Z)
    return V.add(t.location,K.rotate(t.rotation,scaled))
end
local relative=K.relative(parent,eye,turns[6],scale)
local child={location=V.new(relative.Translation.X,relative.Translation.Y,relative.Translation.Z),
    rotation=relative.Rotation,scale=V.new(relative.Scale3D.X,relative.Scale3D.Y,relative.Scale3D.Z)}
for _,p in ipairs({V.new(0,0,0),V.new(40,-25,90),V.new(-70,10,-5)}) do
    local expected=V.add(eye,V.scale(K.rotate(turns[6],V.sub(world(parent,p),eye)),scale))
    near_vec(world(parent,world(child,p)),expected,1e-6,'attached copy')
end

-- Engine side: copies built once per target, all slots coloured, attached and
-- placed every frame, hidden without a target, and rebuilt for a new one.
local created,destroyed={},0
local function object(fields)
    fields.IsValid=function(self) return not self.dead end
    return fields
end
local classes={}
for _,name in ipairs({'SkeletalMeshComponent','StaticMeshComponent','MeshComponent'}) do classes[name]=object({name=name}) end
local base=object({bUsedWithSkeletalMesh=true})
local parameters={}
local function instance(name)
    parameters[name]={}
    return object({SetVectorParameterValue=function(_,key,value) parameters[name][key:ToString()]=value end,
        SetScalarParameterValue=function(_,key,value) parameters[name][key:ToString()]=value end})
end
local mid=instance('MDTrajectoryOutlineCopies')
-- One flat-colour instance serves every slot of every copy.
local library={CreateDynamicMaterialInstance=function(_,_,parent,name)
    assert(parent==base and name:ToString()=='MDTrajectoryOutlineCopies','unexpected material instance '..name:ToString())
    return mid
end}
FName=function(value) return {ToString=function() return value end} end
StaticFindObject=function(path)
    if path==K.material then return base end
    if path:find('KismetMaterialLibrary',1,true) then return library end
    local name=path:match('^/Script/Engine%.(.+)$')
    return classes[name]
end
LoadAsset=function() error('the material is already loaded') end
local pawn=object({FinishAddComponent=function(_,item,manual) assert(manual==true);item.registered=true end})
StaticConstructObject=function(class,owner,name,flags)
    assert(owner==pawn and flags==0x40)
    local item=object({class=class,owner=owner,name=name:ToString(),slots={},visible=nil})
    item.GetFName=function(self) return FName(self.name) end
    item.GetOwner=function(self) return self.owner end
    item.SetVisibility=function(self,v) self.visible=v end
    item.SetCollisionEnabled=function(_,v) assert(v==0) end
    item.SetCastShadow=function(_,v) assert(v==false) end
    item.SetReceivesDecals=function(_,v) assert(v==false) end
    item.SetIsReplicated=function(_,v) assert(v==false) end
    item.SetSkeletalMesh=function(self,mesh) self.mesh=mesh end
    item.SetStaticMesh=function(self,mesh) self.mesh=mesh end
    item.SetMasterPoseComponent=function(self,lead) self.lead=lead end
    item.GetNumMaterials=function() return 3 end
    item.SetMaterial=function(self,slot,material) self.slots[slot]=material end
    item.K2_AttachToComponent=function(self,parent_component,socket,l,r,s,weld)
        assert(socket:ToString()=='None' and l==0 and r==0 and s==0 and weld==false);self.parent=parent_component
    end
    item.K2_SetRelativeTransform=function(self,t,sweep,hit,teleport) assert(sweep==false and teleport==false);self.relative=t end
    item.K2_DestroyComponent=function(self) self.dead=true;destroyed=destroyed+1 end
    created[#created+1]=item
    return item
end
local function source(kind,fields)
    local c=object(fields or {})
    c.kind=kind
    c.IsVisible=function(self) return self.shown~=false end
    c.bHiddenInGame=false
    c.bRenderInMainPass=true
    c.IsA=function(self,class) return class==classes[self.kind] end
    c.K2_GetComponentToWorld=function()
        local r=parent.rotation
        return {Translation=parent.location,Rotation={X=r.X,Y=r.Y,Z=r.Z,W=r.W},Scale3D=parent.scale}
    end
    return c
end
local body=source('SkeletalMeshComponent',{SkeletalMesh='body'})
local saddle=source('SkeletalMeshComponent',{SkeletalMesh='saddle'})
saddle.MasterPoseComponent={Get=function() return body end}
local bag=source('StaticMeshComponent',{StaticMesh='bag'})
local hidden=source('SkeletalMeshComponent',{SkeletalMesh='hidden',shown=false})
local animal=object({GetAddress=function() return 11 end,
    -- The bridge hands back wrapped elements, as UE4SS does in game.
    K2_GetComponentsByClass=function(_,class)
        assert(class==classes.MeshComponent)
        local wrapped={}
        for i,c in ipairs({body,saddle,bag,hidden}) do wrapped[i]={get=function() return c end} end
        return wrapped
    end})
local pc={}
pc.ProjectWorldLocationToScreen=function(_,point,out,relative)
    assert(next(out)==nil and relative==false)
    local s=project(point);if not s then return false end
    out.X,out.Y=s.X,s.Y;return true
end
pc.DeprojectScreenPositionToWorld=function(_,x,y,location,direction)
    assert(next(location)==nil and next(direction)==nil)
    -- As in the engine, the ray starts on the near plane, not at the eye.
    local dir=deproject(x,y)
    local o=V.add(eye,V.scale(dir,10/V.dot(dir,forward)))
    location.X,location.Y,location.Z=o.X,o.Y,o.Z
    direction.X,direction.Y,direction.Z=dir.X,dir.Y,dir.Z
    return true
end
pc.PlayerCameraManager={GetCameraLocation=function() return {X=eye.X,Y=eye.Y,Z=eye.Z} end}
local sweeps=0
FindAllOf=function(class)
    sweeps=sweeps+1
    if class=='SkeletalMeshComponent' then
        local stale=object({name=K.prefix..'_3'})
        stale.GetFName=function(self) return FName(self.name) end
        stale.GetOwner=function() return pawn end
        stale.SetVisibility=function() end
        stale.K2_DestroyComponent=function(self) self.dead=true;destroyed=destroyed+1 end
        local game=object({GetFName=function() return FName('CharacterMesh0') end,K2_DestroyComponent=function() error('game mesh destroyed') end})
        return {stale,game}
    end
    return {}
end
assert(K.draw(pc,pawn,animal,bounds,{}),'copies did not draw')
assert(destroyed==1 and sweeps==2,'stale copies from an earlier session were not removed once')
assert(#created==24,'expected 8 copies of each visible mesh, got '..#created)
local colour=parameters.MDTrajectoryOutlineCopies
assert(colour.Color.R==K.colour.R and colour.Color.G==K.colour.G and colour.Color.B==K.colour.B and colour.Opacity==1)
for i,item in ipairs(created) do
    local group=math.floor((i-1)/8)+1
    local expected=({body,saddle,bag})[group]
    assert(item.parent==expected and item.registered and item.visible==true,'copy '..i..' not attached and shown')
    -- Hair and fur card slots too: whole cards in flat colour behind the
    -- real strands are what the old shader drew around a mane or tail.
    for slot=0,2 do assert(item.slots[slot]==mid,'copy '..i..' slot '..slot..' not coloured') end
    assert(item.relative and math.abs(item.relative.Scale3D.X-scale)<1e-12,'copy '..i..' not placed')
end
local ready
for _,entry in ipairs(logs) do if entry.event=='outline_copies_ready' then ready=entry.values end end
assert(ready and ready.meshes==3 and ready.copies==24,'build not reported')
assert(created[1].lead==body and created[9].lead==body,'followers must copy the component that holds the bones')
assert(created[17].mesh=='bag' and created[17].lead==nil)
-- The copy's place matches the camera maths above, turned and scaled about
-- the camera itself rather than the start of the deprojected ray.
local placed=created[6].relative
near_vec(placed.Translation,relative.Translation,1e-6,'placed translation')
K.draw(pc,pawn,animal,bounds,{})
assert(#created==24 and sweeps==2,'the same target rebuilt its copies or rescanned')
assert(not K.draw(pc,pawn,nil,nil,{}))
for _,item in ipairs(created) do assert(item.visible==false,'copies stay visible without a target') end
assert(K.draw(pc,pawn,animal,bounds,{}) and created[1].visible==true)
K.hide()
for _,item in ipairs(created) do assert(item.visible==false) end
local deer=object({GetAddress=function() return 12 end,K2_GetComponentsByClass=function() return {body} end})
assert(K.draw(pc,pawn,deer,bounds,{}))
assert(#created==32 and destroyed==25,'switching target must replace the old copies')
-- A new colour reaches the copies on the next build.
local wolf_colour={R=0.2,G=0.9,B=0.3}
local fox=object({GetAddress=function() return 14 end,K2_GetComponentsByClass=function() return {bag} end})
assert(K.draw(pc,pawn,fox,bounds,{highlight_color=wolf_colour}))
assert(parameters.MDTrajectoryOutlineCopies.Color.G==0.9,'colour setting not applied')
-- Right up against the target the copies still draw.
assert(K.draw(pc,pawn,fox,{center=V.add(eye,V.scale(forward,30)),extent=V.new(80,80,80)},{}))
-- A failing engine call disables the copies for the session, once.
local wolf=object({GetAddress=function() return 13 end,K2_GetComponentsByClass=function() return {bag} end})
classes.StaticMeshComponent.broken=true
local construct=StaticConstructObject
StaticConstructObject=function(...) local item=construct(...);item.SetStaticMesh=function() error('engine call failed') end;return item end
assert(not K.draw(pc,pawn,wolf,bounds,{}))
assert(logs[#logs].event=='outline_copies_error')
local count=#logs
assert(not K.draw(pc,pawn,deer,bounds,{}) and #logs==count,'a failed renderer must stay off quietly')
print('PASS outline copies: pixel turns, slope bias, camera pivot, attachment maths, build, reuse, hide, switch and failure')
