local S=require('silhouette')
local V=require('vector')
-- Hull drops interior and collinear points and keeps the corners in order.
local hull=S.hull({{x=0,y=0},{x=2,y=0},{x=2,y=2},{x=0,y=2},{x=1,y=1},{x=1,y=0},{x=2,y=2}})
assert(#hull==4,'hull kept '..#hull..' points')
local area=0
for i=1,4 do local a,b=hull[i],hull[i%4+1];area=area+a.x*b.y-a.y*b.x end
assert(area==8,'hull is not the counter-clockwise square')
assert(#S.hull({{x=0,y=0},{x=1,y=1},{x=2,y=2}})<3,'a straight line has no hull')
-- Inflating keeps every original corner inside, exactly pad away from the loop.
local grown=S.inflate(hull,3)
assert(#grown==12)
for _,p in ipairs(grown) do
    local dx=math.max(0,-p.x,p.x-2);local dy=math.max(0,-p.y,p.y-2)
    assert(math.abs(math.sqrt(dx*dx+dy*dy)-3)<1e-9,'inflated point is not 3 away from the square')
end
assert(S.inflate(hull,0)==hull)
-- The loop is closed, lies on the plane through the centre facing the eye, and
-- covers every point as the eye sees it.
local eye,centre=V.new(0,0,170),V.new(1000,0,100)
local points={V.new(950,-40,0),V.new(1050,40,0),V.new(1000,0,200),V.new(1000,30,100),V.new(1020,-60,150)}
local loop=assert(S.loop(points,eye,centre,9))
assert(loop[1]==loop[#loop] and #loop>4)
local forward=V.unit(V.sub(centre,eye))
local depth=V.length(V.sub(centre,eye))
local right=V.unit(V.new(-forward.Y,forward.X,0))
local up=V.new(forward.Y*right.Z-forward.Z*right.Y,forward.Z*right.X-forward.X*right.Z,forward.X*right.Y-forward.Y*right.X)
local function flat(p)
    local offset=V.sub(p,eye);local scale=depth/V.dot(offset,forward)
    return {x=V.dot(offset,right)*scale,y=V.dot(offset,up)*scale}
end
local outline={}
for i=1,#loop-1 do
    assert(math.abs(V.dot(V.sub(loop[i],eye),forward)-depth)<1e-6,'loop left its plane')
    outline[i]=flat(loop[i])
end
local function within(p)
    local sign
    for i=1,#outline do
        local a,b=outline[i],outline[i%#outline+1]
        local turn=(b.x-a.x)*(p.y-a.y)-(b.y-a.y)*(p.x-a.x)
        if math.abs(turn)>1e-9 then
            if sign==nil then sign=turn>0 elseif sign~=(turn>0) then return false end
        end
    end
    return true
end
for _,p in ipairs(points) do assert(within(flat(p)),'a bone is outside the outline') end
assert(S.loop({points[1],points[2]},eye,centre,9)==nil)
assert(S.loop(points,eye,eye,9)==nil)
-- Points behind the eye are left out instead of mirrored through it.
assert(S.loop({V.new(-500,0,0),V.new(-500,50,0),V.new(-500,0,50)},eye,centre,9)==nil)

-- Reading a target: bones inside its bounds, a capped number per frame, and
-- the bounding box when it has no skeleton.
package.loaded.runtime.valid=function(o) return type(o)=='table' and o.valid~=false end
local bones={}
for i=0,119 do bones[i]=V.new(1000+(i%5)*10-20,(i%7)*10-30,i*200/119) end
bones[7]=V.new(1000,0,5000) -- A helper bone far outside the animal.
local reads=0
local mesh={GetNumBones=function() return 120 end,GetBoneName=function(_,i) return i end,
    GetSocketLocation=function(_,name) reads=reads+1;return bones[name] end}
local actor={Mesh=mesh,GetAddress=function() return 42 end}
local bounds={center=V.new(1000,0,100),extent=V.new(30,40,100)}
local first=assert(S.capture(actor,bounds,eye))
assert(reads>120+8 and reads<=120+S.limit,'first sight reads every bone once, then only the chosen ones: '..reads)
reads=0
local second=assert(S.capture(actor,bounds,eye))
assert(reads>8 and reads<=S.limit,'later frames read '..reads..' bones')
local top,bottom=-math.huge,math.huge
for _,p in ipairs(second) do top=math.max(top,p.Z);bottom=math.min(bottom,p.Z) end
assert(top<260 and top>200 and bottom<0 and bottom>-40,'outline does not follow head and feet: '..top..' '..bottom)
bones[0]=V.new(1000,0,-20) -- The animal moves: the loop follows this frame's pose.
local moved=assert(S.capture(actor,bounds,eye))
local lowest=math.huge
for _,p in ipairs(moved) do lowest=math.min(lowest,p.Z) end
assert(lowest<bottom-10)
-- A head that sticks out of the collision bounds still belongs to the outline.
bones[119]=V.new(1000,0,260)
local tall=-math.huge
for _,p in ipairs(assert(S.capture(actor,bounds,eye))) do tall=math.max(tall,p.Z) end
assert(tall>260,'bone outside the collision bounds was dropped')
local dummy={GetAddress=function() return 43 end}
local box=assert(S.capture(dummy,bounds,eye))
reads=0;S.capture(dummy,bounds,eye);assert(reads==0)
assert(#box>=5 and #box<=7,'bounding box outline has '..#box..' points')
mesh.GetSocketLocation=function() error('engine call failed') end
assert(S.capture({Mesh=mesh,GetAddress=function() return 44 end},bounds,eye),'a failed bone read must fall back to the box')
assert(S.capture(actor,nil,eye)==nil)
print('PASS target outline hull, padding, perspective plane, bone budget and bounding-box fallback')
