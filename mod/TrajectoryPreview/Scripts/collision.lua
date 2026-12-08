local R=require("runtime")
local V=require("vector")
local C={}
-- This UE4SS build retains registry references to reflected out tables.
-- Reuse separate buffers and clear before every call, so a no-hit query cannot
-- see old hits and the bridge cannot retain an ever-growing set of results.
local aim_out,sweep_out,broad_out={},{},{}
local black={R=0,G=0,B=0,A=0}
-- Trace type the game's projectiles collide on.
C.channel=3
local function reset(out)
    for key in pairs(out) do out[key]=nil end
    return out
end
local function system()
    local library=R.static("/Script/Engine.Default__KismetSystemLibrary")
    assert(R.valid(library),"KismetSystemLibrary unavailable")
    return library
end
-- Hit actors arrive as weak references on some bridges and as objects on others.
local function resolve(reference)
    if reference==nil then return nil end
    local ok,object=pcall(function() return reference:Get() end)
    if ok then return object end
    return reference
end
-- Pure ordering/filtering seam shared by the engine adapter and its tests.
function C.first(hits, accept)
    local best
    for _, hit in ipairs(hits) do
        if type(hit.fraction)=="number" and hit.fraction>=0 and hit.fraction<=1
            and V.finite(hit.position) and accept(hit)
            and (not best or hit.fraction<best.fraction) then best=hit end
    end
    return best
end
function C.aim(pawn,start_point,end_point)
    local out=reset(aim_out)
    local hit=system():LineTraceSingle(pawn,start_point,end_point,0,false,{pawn},0,out,true,black,black,0)
    return hit and R.vec(out.ImpactPoint) or end_point
end
-- Only engine traces are used, so nothing here depends on the game build.
-- reach is the distance from the projectile centre to the centre of its tip.
function C.query(pawn,weapon,radius,half_length)
    assert(type(radius)=="number" and radius>0 and type(half_length)=="number" and half_length>0,"invalid projectile shape")
    local ignore={pawn}
    if R.valid(weapon) then ignore[2]=weapon end
    return {system=system(),pawn=pawn,ignore=ignore,radius=radius,reach=math.max(0,half_length-radius)}
end
-- The projectile capsule points along its flight direction. Moving it from a
-- to b covers the same space as a sphere of its radius moving from the centre
-- at a to where the tip ends. The half behind the centre is never queried, so
-- a wall behind a long spear cannot block its own launch.
function C.sweep(query,a,b,direction)
    local forward=V.unit(direction) or V.unit(V.sub(b,a))
    if not forward then return end
    local finish=V.add(b,V.scale(forward,query.reach))
    local total=V.length(V.sub(finish,a))
    if total<=0 then return end
    local out=reset(sweep_out)
    local returned=query.system:SphereTraceSingle(query.pawn,a,finish,query.radius,C.channel,true,query.ignore,0,out,true,black,black,0)
    if C.stats then
        C.stats.queries=C.stats.queries+1
        if returned then C.stats.returned_true=C.stats.returned_true+1 end
    end
    if not returned then return end
    local time,position=out.Time,R.vec(out.ImpactPoint)
    assert(type(time)=="number" and time>=0 and time<=1 and V.finite(position),"trace result unreadable")
    -- Contacts within reach of the start touch the projectile where it already is.
    local span=total-query.reach
    local fraction=span>0 and math.max(0,math.min(1,(time*total-query.reach)/span)) or 0
    local actor=resolve(out.Actor)
    local first={fraction=fraction,position=position,normal=R.vec(out.ImpactNormal),blocking=true,
        initial_overlap=out.bStartPenetrating==true,actor=R.name(actor),component=R.name(resolve(out.Component))}
    if C.stats then
        C.stats.blocking=C.stats.blocking+1
        if not C.stats.first then C.stats.first={time=time,fraction=fraction,initial_overlap=first.initial_overlap,position=position} end
    end
    first.bounds=require("highlight").capture(actor)
    -- Used only during this prediction frame, never included in telemetry.
    if first.bounds then C.target=actor end
    return first
end
-- A larger sphere along a whole group of steps. No blocking contact means no
-- step inside it can hit, because both queries use the same channel and filter.
function C.broad(query,a,b,radius)
    local out=reset(broad_out)
    local hit=query.system:SphereTraceSingle(query.pawn,a,b,radius,C.channel,true,query.ignore,0,out,true,black,black,0)
    if C.stats then
        C.stats.queries=C.stats.queries+1
        C.stats.broad_queries=(C.stats.broad_queries or 0)+1
    end
    return hit==true
end
return C
