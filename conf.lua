function love.conf(t)
    t.window.title = "obsidian-code"
    t.window.width = 1280
    t.window.height = 800
    t.window.resizable = true
    t.window.vsync = 1
    t.window.minwidth = 800
    t.window.minheight = 500

    -- We handle our own module paths
    t.modules.physics = false
    t.modules.video = false

    t.identity = "obsidian-code"
    t.console = false
end
