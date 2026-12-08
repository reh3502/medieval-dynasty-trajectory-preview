-- Local-only settings. Restart the game after editing this file.
return {
    enabled=true,
    world_renderer=true, -- False always draws the line on screen instead of in the world.
    pak_materials=true, -- False ignores the two material paks and draws without them.
    color={R=0.15,G=1.0,B=0.65},
    ribbon_color={R=0.82,G=0.84,B=0.86},
    highlight_color={R=1.0,G=0.52,B=0.08},
    opacity=0.85,
    thickness=2.0,
    marker_radius=7,
    horizon=5.0,
    max_distance=20000,
    step=1/60,
    max_steps=512,
    telemetry=false, -- Enable diagnostic logging and timing when troubleshooting.
}
