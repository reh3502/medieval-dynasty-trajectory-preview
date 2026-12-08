-- Target outline used when the outline material is not loaded: the convex hull
-- of the target's bones as the camera sees them, as one closed loop in the world.
local R=require("runtime")
local V=require("vector")
local S={}
S.padding=9 -- Centimetres between bone centres and the drawn loop.
S.limit=40 -- Bones read per frame.
local function cross(a,b) return V.new(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end
-- Counter-clockwise convex hull of {x,y} points (monotone chain).
function S.hull(points)
    local sorted={}
    for i,p in ipairs(points) do sorted[i]=p end
    table.sort(sorted,function(a,b) return a.x<b.x or (a.x==b.x and a.y<b.y) end)
    local function turn(o,a,b) return (a.x-o.x)*(b.y-o.y)-(a.y-o.y)*(b.x-o.x) end
    local hull={}
    for pass=1,2 do
        local first=#hull+1
        local from,to,step=1,#sorted,1
        if pass==2 then from,to,step=#sorted,1,-1 end
        for i=from,to,step do
            local p=sorted[i]
            while #hull>first and turn(hull[#hull-1],hull[#hull],p)<=1e-9 do hull[#hull]=nil end
            hull[#hull+1]=p
        end
        hull[#hull]=nil -- The next pass starts with this point.
    end
    return hull
end
-- Moves every edge of a counter-clockwise hull outwards and rounds the corners.
function S.inflate(hull,pad)
    if pad<=0 then return hull end
    local n=#hull
    local normals={}
    for i=1,n do
        local a,b=hull[i],hull[i%n+1]
        local dx,dy=b.x-a.x,b.y-a.y
        local length=math.sqrt(dx*dx+dy*dy)
        normals[i]={x=dy/length,y=-dx/length}
    end
    local out={}
    for i=1,n do
        local before,after=normals[(i-2)%n+1],normals[i]
        local p=hull[i]
        local mx,my=before.x+after.x,before.y+after.y
        local middle=math.sqrt(mx*mx+my*my)
        out[#out+1]={x=p.x+before.x*pad,y=p.y+before.y*pad}
        if middle>1e-6 then out[#out+1]={x=p.x+mx/middle*pad,y=p.y+my/middle*pad} end
        out[#out+1]={x=p.x+after.x*pad,y=p.y+after.y*pad}
    end
    return out
end
-- World points seen from eye -> closed world loop on the plane through centre
-- that faces the eye. Returns nil when the points do not span an area.
function S.loop(points,eye,centre,pad)
    local forward=V.unit(V.sub(centre,eye))
    if not forward then return end
    local depth=V.length(V.sub(centre,eye))
    local right=V.unit(cross(V.new(0,0,1),forward)) or V.new(0,1,0)
    local up=cross(forward,right)
    local flat={}
    for _,p in ipairs(points) do
        local offset=V.sub(p,eye)
        local along=V.dot(offset,forward)
        if along>1 then
            local scale=depth/along
            flat[#flat+1]={x=V.dot(offset,right)*scale,y=V.dot(offset,up)*scale}
        end
    end
    if #flat<3 then return end
    local hull=S.hull(flat)
    if #hull<3 then return end
    local origin=V.add(eye,V.scale(forward,depth))
    local loop={}
    for i,p in ipairs(S.inflate(hull,pad)) do
        loop[i]=V.add(origin,V.add(V.scale(right,p.x),V.scale(up,p.y)))
    end
    loop[#loop+1]=loop[1]
    return loop
end
local function corners(bounds)
    local points={}
    for i=0,7 do
        points[#points+1]=V.new(bounds.center.X+((i&1)==0 and -1 or 1)*bounds.extent.X,
            bounds.center.Y+((i&2)==0 and -1 or 1)*bounds.extent.Y,
            bounds.center.Z+((i&4)==0 and -1 or 1)*bounds.extent.Z)
    end
    return points
end
-- The bounds cover the collision shapes, which a head or tail can stick out
-- of. Only reject helper bones that are nowhere near the body.
local function inside(p,bounds)
    if not V.finite(p) then return false end
    local reach=3*math.max(bounds.extent.X,bounds.extent.Y,bounds.extent.Z)+100
    return V.length(V.sub(p,bounds.center))<=reach
end
-- One skeleton at a time: the bones furthest out in each direction, then an
-- even spread of the rest, so a long skeleton costs no more than a short one.
local cached
local directions={}
for x=-1,1 do for y=-1,1 do for z=-1,1 do
    if x~=0 or y~=0 or z~=0 then directions[#directions+1]=V.new(x,y,z) end
end end end
local function skeleton(actor,bounds)
    local address=actor:GetAddress()
    if cached and cached.address==address and (cached.mesh==nil or R.valid(cached.mesh)) then return cached end
    cached={address=address,names={}}
    local mesh=R.read(actor,"Mesh")
    if not R.valid(mesh) then return cached end
    local count=mesh:GetNumBones()
    if type(count)~="number" or count<3 then return cached end
    local names,positions={},{}
    for i=0,count-1 do
        local name=mesh:GetBoneName(i)
        local position=R.vec(mesh:GetSocketLocation(name))
        if inside(position,bounds) then names[#names+1]=name;positions[#positions+1]=position end
    end
    local chosen,order={},{}
    local function choose(i)
        if i and not chosen[i] and #order<S.limit then chosen[i]=true;order[#order+1]=names[i] end
    end
    if #names>S.limit then
        for _,direction in ipairs(directions) do
            local best,value
            for i,p in ipairs(positions) do
                local d=V.dot(p,direction)
                if not value or d>value then best,value=i,d end
            end
            choose(best)
        end
        local stride=math.max(1,#names//(S.limit-#order+1))
        for i=1,#names,stride do choose(i) end
    else
        for i=1,#names do choose(i) end
    end
    cached.mesh=mesh;cached.names=order
    return cached
end
-- Closed loop around the target, or nil when nothing sensible can be drawn.
function S.capture(actor,bounds,eye)
    if not bounds then return end
    local points
    local ok=pcall(function()
        local bones=skeleton(actor,bounds)
        if #bones.names<3 then return end
        points={}
        for _,name in ipairs(bones.names) do
            local p=R.vec(bones.mesh:GetSocketLocation(name))
            if inside(p,bounds) then points[#points+1]=p end
        end
    end)
    if ok and points and #points>=3 then
        local loop=S.loop(points,eye,bounds.center,S.padding)
        if loop then return loop end
    end
    -- No skeleton (training dummy): the outline of the bounding box.
    return S.loop(corners(bounds),eye,bounds.center,0)
end
return S
