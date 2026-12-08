local find=StaticFindObject
local calls,buffers={},{}
local response
local system={IsValid=function() return true end,
    SphereTraceSingle=function(_,context,start,finish,radius,channel,complex,ignore,debug,out,ignore_self)
        calls[#calls+1]={context=context,start=start,finish=finish,radius=radius,channel=channel,ignore=ignore}
        buffers[out]=true
        assert(next(out)==nil,'A query received stale output')
        assert(complex==true and debug==0 and ignore_self==true)
        if not response then return false end
        for key,value in pairs(response) do out[key]=value end
        return true
    end}
StaticFindObject=function() return system end
local C=require("collision")
local function v(x,y,z) return {X=x,Y=y or 0,Z=z or 0} end
local actor={IsValid=function() return true end,GetFullName=function() return "Landscape Test" end}
local pawn={IsValid=function() return true end}
local weapon={IsValid=function() return true end}
local ok,err=pcall(function()
    local query=C.query(pawn,weapon,0.5,40.5)
    assert(query.reach==40 and query.radius==0.5 and query.ignore[1]==pawn and query.ignore[2]==weapon)
    assert(#C.query(pawn,nil,0.5,40.5).ignore==1,'Missing weapon added to the ignore list')
    assert(not pcall(C.query,pawn,weapon,0,40),'Zero radius accepted')

    -- The sphere starts at the projectile centre and ends where the tip ends.
    response={Time=90/140,ImpactPoint=v(90.5,2,3),ImpactNormal=v(-1),Actor={Get=function() return actor end}}
    local hit=C.sweep(query,v(0),v(100),v(1))
    local call=calls[#calls]
    assert(call.start.X==0 and call.finish.X==140 and call.radius==0.5 and call.channel==3 and call.context==pawn)
    assert(call.ignore==query.ignore)
    assert(math.abs(hit.fraction-0.5)<1e-9 and hit.position.X==90.5 and hit.normal.X==-1)
    assert(hit.actor=="Landscape Test" and hit.component=="<invalid>","Weak contact actor was not decoded")
    response.Actor=actor
    assert(C.sweep(query,v(0),v(100),v(1)).actor=="Landscape Test","Plain contact actor was not decoded")
    print('PASS tip sphere sweep, step fraction and contact actor decoding')

    -- A contact inside the front half touches the projectile where it already is.
    response={Time=20/140,ImpactPoint=v(20),ImpactNormal=v(-1),bStartPenetrating=false}
    assert(C.sweep(query,v(0),v(100),v(1)).fraction==0)
    response={Time=0,ImpactPoint=v(0),ImpactNormal=v(-1),bStartPenetrating=true}
    local touching=C.sweep(query,v(0),v(100),v(1))
    assert(touching.fraction==0 and touching.initial_overlap==true)
    -- Nothing behind the launch centre is ever queried, whatever the direction.
    for _,direction in ipairs({v(1),v(0,1),v(0,0,-1)}) do
        C.sweep(query,v(5,5,5),v(6,6,6),direction)
        local last=calls[#calls]
        assert(last.start.X==5 and last.start.Y==5 and last.start.Z==5,'Sweep started behind the projectile centre')
    end
    -- A zero direction falls back to the movement; no movement means no query.
    local before=#calls
    assert(C.sweep(query,v(0),v(0),v(0))==nil and #calls==before)
    response={Time=1.5,ImpactPoint=v(1)}
    assert(not pcall(C.sweep,query,v(0),v(100),v(1)),'Unreadable trace result accepted')
    print('PASS front-half contacts, launch clearance behind the centre and invalid results')

    -- Model the bridge retaining out tables. A long sequence must retain only one
    -- table per query kind, and an empty response must never reuse a previous hit.
    buffers={}
    for i=1,120 do
        response=i%2==1 and {Time=1,ImpactPoint=v(140),ImpactNormal=v(-1)} or nil
        assert((C.sweep(query,v(0),v(100),v(1))~=nil)==(i%2==1))
        assert(C.broad(query,v(0),v(100),66)==(i%2==1))
        assert(calls[#calls].radius==66 and calls[#calls].finish.X==100)
    end
    local count=0;for _ in pairs(buffers) do count=count+1 end
    assert(count==2,'Collision output tables accumulate across frames')
    print('PASS bounded collision output buffers and no stale contacts')
end)
StaticFindObject=find
assert(ok,err)
