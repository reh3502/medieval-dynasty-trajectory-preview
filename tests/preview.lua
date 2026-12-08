local Preview=require("preview")
local S=require("state")
local U=require("umg")
local T=require("telemetry")
local capture,hide,log=S.capture,U.hide,T.log
local hidden=0
local output,printed=print,{}
print=function(text) printed[#printed+1]=text end
U.hide=function() hidden=hidden+1 end
T.log=function() end
local ok,err=pcall(function()
    for _,reason in ipairs({"no_pawn","unsupported_weapon","disabled"}) do
        Preview.last={result={status="hit"}}
        S.capture=function() return nil,reason end
        Preview.safe_frame(nil,{})
        assert(Preview.last==nil,"Rejected frame retained an old trajectory")
    end
    Preview.last={result={status="hit"}}
    S.capture=function() error("Destroyed component") end
    Preview.safe_frame(nil,{})
    assert(Preview.last==nil,"Failed frame retained an old trajectory")
    assert(hidden==4,"Invalid frames did not hide the overlay")
    -- With diagnostics off the log still says, once, why nothing is drawn.
    -- Ordinary reasons such as holding another item stay silent.
    assert(#printed==1 and printed[1]:find("preview failed: .*Destroyed component"),"Failure was not reported")
    for _=1,3 do Preview.safe_frame(nil,{}) end
    assert(#printed==1,"Repeated failure was reported again")
    for _=1,3 do
        S.capture=function() return nil,"unsupported_ammo:/Game/New.New_C" end
        Preview.safe_frame(nil,{})
        for _,ordinary in ipairs({"not_ready","no_ammo","unsupported_weapon"}) do
            S.capture=function() return nil,ordinary end
            Preview.safe_frame(nil,{})
        end
    end
    assert(#printed==2 and printed[2]=="[TrajectoryPreview] preview hidden: unsupported_ammo:/Game/New.New_C\n",
        "Unknown ammunition was not reported exactly once")
end)
S.capture=capture;U.hide=hide;T.log=log;print=output
assert(ok,err)
print("PASS preview invalidation on lost state and capture failure")
