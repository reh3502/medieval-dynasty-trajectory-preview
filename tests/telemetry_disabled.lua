-- Disabling diagnostics must remove their native work, not just silence logs.
local callbacks={}
local snapshots,hooks,notifications,crosshairs,frames=0,0,0,0,0
local crosshair_state
local noop=function() end
local pc,pawn,weapon={},{},{}
local config={enabled=true,telemetry=false}
local modules={
    runtime={valid=function(o) return o~=nil end,local_player=function() return pc,pawn end,
        owned_weapon=function() return weapon,'bow' end,name=function() return 'test' end},
    telemetry={log=noop,describe=noop,snapshot=function() snapshots=snapshots+1;return {} end},
    preview={safe_frame=function(controller) assert(controller==pc);frames=frames+1 end},
    umg={root=function() return false end},settings={load=function() return config end},
    profiles=require('profiles'),crosshair={update=function(controller,hide)
        assert(controller==pc);crosshairs=crosshairs+1;crosshair_state=hide
    end},
}
local env=setmetatable({require=function(name) return assert(modules[name],name) end,
    Key={F6=6,F7=7,F8=8},ModifierKey={CONTROL=1,SHIFT=2},RegisterKeyBind=noop,
    NotifyOnNewObject=function() notifications=notifications+1 end,
    LoopInGameThreadAfterFrames=function(_,callback) callbacks.frame=callback end,
    LoopInGameThreadWithDelay=function(_,callback) callbacks.tick=callback end,
    StaticFindObject=function() return {} end,ExecuteInGameThread=noop,
    StaticConstructObject=noop,FindAllOf=noop,FName=noop,print=noop,
    RegisterHook=function() hooks=hooks+1;return 1,2 end,
    collectgarbage=function() return 'incremental' end,
},{__index=_G})
assert(loadfile(assert(package.searchpath('main',package.path)),'t',env))()
for _=1,120 do callbacks.tick();callbacks.frame() end
assert(snapshots==0,'Disabled telemetry still captures weapon snapshots: '..snapshots)
assert(hooks==0 and notifications==0,'Disabled telemetry still registers observers')
assert(crosshairs==120 and frames==120,'Disabling diagnostics stopped ordinary preview work')
-- The vanilla crosshair is hidden only while a trajectory is on screen.
assert(crosshair_state==false,'Crosshair hidden with no trajectory drawn')
modules.preview.last={}
callbacks.frame()
assert(crosshair_state==true and crosshairs==121,'Crosshair did not follow a drawn trajectory at once')
callbacks.frame();callbacks.frame()
assert(crosshairs==121,'Unchanged state updated the crosshair every frame')
modules.preview.last=nil
callbacks.frame()
assert(crosshair_state==false and crosshairs==122,'Crosshair stayed hidden after the trajectory went away')
modules.preview.last={};callbacks.frame();config.enabled=false;callbacks.tick()
assert(crosshair_state==false,'Disabled preview kept the crosshair hidden')
config.enabled=true
-- A UE4SS build without a needed function stops with a readable message.
local said
local bare=setmetatable({require=function(name) error('loaded '..name..' before the check') end,
    print=function(text) said=text end,LoopInGameThreadAfterFrames=false},{__index=function(_,key)
        if key=='LoopInGameThreadAfterFrames' then return nil end
        return env[key]
    end})
rawset(bare,'LoopInGameThreadAfterFrames',nil)
assert(loadfile(assert(package.searchpath('main',package.path)),'t',bare))()
assert(said and said:find('cannot start') and said:find('LoopInGameThreadAfterFrames'),'Missing UE4SS function not reported')
print('PASS disabled telemetry performs no snapshot/hook/notification work and preserves preview updates')
