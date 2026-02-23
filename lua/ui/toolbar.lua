-- Toolbar: path input, Browse button, Analyze button, view toggle
local colors = require("ui.colors")

local M = {}

local HEIGHT = 44
local pathText = ""
local cursorPos = 0
local focused = false
local cursorBlink = 0
local errorMsg = nil
local errorTimer = 0

local viewMode = "network" -- "network" or "flow"
local onAnalyze = nil -- callback
local onViewChange = nil -- callback

function M.getHeight()
    return HEIGHT
end

function M.getViewMode()
    return viewMode
end

function M.setViewMode(mode)
    viewMode = mode
    if onViewChange then onViewChange(mode) end
end

function M.setCallbacks(analyzeCb, viewChangeCb)
    onAnalyze = analyzeCb
    onViewChange = viewChangeCb
end

function M.setError(msg)
    errorMsg = msg
    errorTimer = 4 -- seconds to show
end

function M.setPath(path)
    pathText = path
    cursorPos = #path
end

function M.draw(w)
    local h = HEIGHT
    love.graphics.setColor(colors.surface0)
    love.graphics.rectangle("fill", 0, 0, w, h)
    love.graphics.setColor(colors.surface1)
    love.graphics.line(0, h, w, h)

    local x = 12
    local y = 8
    local inputH = 28
    local font = love.graphics.getFont()

    -- Path input field
    local inputW = w - 400
    if inputW < 200 then inputW = 200 end
    love.graphics.setColor(focused and colors.surface1 or colors.mantle)
    love.graphics.rectangle("fill", x, y, inputW, inputH, 6, 6)
    love.graphics.setColor(focused and colors.blue or colors.surface1)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", x, y, inputW, inputH, 6, 6)

    -- Path text
    love.graphics.setColor(#pathText > 0 and colors.text or colors.overlay0)
    local displayText = #pathText > 0 and pathText or "Enter project path..."
    love.graphics.setScissor(x + 6, y, inputW - 12, inputH)
    love.graphics.print(displayText, x + 8, y + 6)
    love.graphics.setScissor()

    -- Cursor
    if focused then
        cursorBlink = cursorBlink + love.timer.getDelta() * 2
        if math.floor(cursorBlink) % 2 == 0 then
            local beforeCursor = pathText:sub(1, cursorPos)
            local cx = x + 8 + font:getWidth(beforeCursor)
            love.graphics.setColor(colors.text)
            love.graphics.line(cx, y + 4, cx, y + inputH - 4)
        end
    end

    x = x + inputW + 8

    -- Browse button
    local browseW = 70
    love.graphics.setColor(colors.surface1)
    love.graphics.rectangle("fill", x, y, browseW, inputH, 6, 6)
    love.graphics.setColor(colors.text)
    local btext = "Browse"
    love.graphics.print(btext, x + (browseW - font:getWidth(btext)) / 2, y + 6)
    x = x + browseW + 8

    -- Analyze button
    local analyzeW = 80
    local canAnalyze = #pathText > 0
    love.graphics.setColor(canAnalyze and colors.blue or colors.surface1)
    love.graphics.rectangle("fill", x, y, analyzeW, inputH, 6, 6)
    love.graphics.setColor(canAnalyze and colors.crust or colors.overlay0)
    local atext = "Analyze"
    love.graphics.print(atext, x + (analyzeW - font:getWidth(atext)) / 2, y + 6)
    x = x + analyzeW + 16

    -- View toggle
    local netW = 70
    local flowW = 55

    -- Network button
    love.graphics.setColor(viewMode == "network" and colors.blue or colors.surface1)
    love.graphics.rectangle("fill", x, y, netW, inputH, 6, 6)
    love.graphics.setColor(viewMode == "network" and colors.crust or colors.text)
    local ntext = "Network"
    love.graphics.print(ntext, x + (netW - font:getWidth(ntext)) / 2, y + 6)
    x = x + netW + 4

    -- Flow button
    love.graphics.setColor(viewMode == "flow" and colors.blue or colors.surface1)
    love.graphics.rectangle("fill", x, y, flowW, inputH, 6, 6)
    love.graphics.setColor(viewMode == "flow" and colors.crust or colors.text)
    local ftext = "Flow"
    love.graphics.print(ftext, x + (flowW - font:getWidth(ftext)) / 2, y + 6)

end

-- Draw error overlay — call this LAST in love.draw() so it's on top
function M.drawError(w)
    if errorMsg and errorTimer > 0 then
        local h = HEIGHT
        local alpha = math.min(1, errorTimer)
        love.graphics.setColor(colors.red[1], colors.red[2], colors.red[3], alpha * 0.2)
        love.graphics.rectangle("fill", 0, h, w, 26)
        love.graphics.setColor(colors.red[1], colors.red[2], colors.red[3], alpha)
        love.graphics.print(errorMsg, 12, h + 5)
    end
end

function M.update(dt)
    if errorTimer > 0 then
        errorTimer = errorTimer - dt
        if errorTimer <= 0 then
            errorMsg = nil
        end
    end
end

function M.mousepressed(x, y, button, w)
    if button ~= 1 or y > HEIGHT then return false end

    local bx = 12
    local inputW = w - 400
    if inputW < 200 then inputW = 200 end
    local by = 8
    local inputH = 28

    -- Click on input field
    if x >= bx and x <= bx + inputW and y >= by and y <= by + inputH then
        focused = true
        cursorBlink = 0
        -- Set cursor position based on click
        local font = love.graphics.getFont()
        local clickX = x - bx - 8
        cursorPos = #pathText
        for i = 1, #pathText do
            if font:getWidth(pathText:sub(1, i)) > clickX then
                cursorPos = i - 1
                break
            end
        end
        return true
    end

    focused = false

    bx = bx + inputW + 8

    -- Browse button
    local browseW = 70
    if x >= bx and x <= bx + browseW and y >= by and y <= by + inputH then
        openFolderPicker()
        return true
    end
    bx = bx + browseW + 8

    -- Analyze button
    local analyzeW = 80
    if x >= bx and x <= bx + analyzeW and y >= by and y <= by + inputH then
        if #pathText > 0 and onAnalyze then
            onAnalyze(pathText)
        else
            M.setError("Enter a project path first (type or click Browse)")
        end
        return true
    end
    bx = bx + analyzeW + 16

    -- Network toggle
    local netW = 70
    if x >= bx and x <= bx + netW and y >= by and y <= by + inputH then
        M.setViewMode("network")
        return true
    end
    bx = bx + netW + 4

    -- Flow toggle
    local flowW = 55
    if x >= bx and x <= bx + flowW and y >= by and y <= by + inputH then
        M.setViewMode("flow")
        return true
    end

    return false
end

function M.textinput(t)
    if not focused then return false end
    pathText = pathText:sub(1, cursorPos) .. t .. pathText:sub(cursorPos + 1)
    cursorPos = cursorPos + #t
    cursorBlink = 0
    return true
end

function M.keypressed(key)
    if not focused then return false end

    if key == "backspace" then
        if cursorPos > 0 then
            pathText = pathText:sub(1, cursorPos - 1) .. pathText:sub(cursorPos + 1)
            cursorPos = cursorPos - 1
        end
    elseif key == "delete" then
        if cursorPos < #pathText then
            pathText = pathText:sub(1, cursorPos) .. pathText:sub(cursorPos + 2)
        end
    elseif key == "left" then
        cursorPos = math.max(0, cursorPos - 1)
    elseif key == "right" then
        cursorPos = math.min(#pathText, cursorPos + 1)
    elseif key == "home" then
        cursorPos = 0
    elseif key == "end" then
        cursorPos = #pathText
    elseif key == "return" then
        if #pathText > 0 and onAnalyze then
            onAnalyze(pathText)
        end
    elseif key == "escape" then
        focused = false
    elseif key == "v" and love.keyboard.isDown("lctrl", "rctrl") then
        local clipboard = love.system.getClipboardText()
        if clipboard then
            pathText = pathText:sub(1, cursorPos) .. clipboard .. pathText:sub(cursorPos + 1)
            cursorPos = cursorPos + #clipboard
        end
    elseif key == "a" and love.keyboard.isDown("lctrl", "rctrl") then
        cursorPos = #pathText
    end

    cursorBlink = 0
    return true
end

function openFolderPicker()
    local handle
    local isWindows = love.system.getOS() == "Windows"

    if isWindows then
        -- Windows: use PowerShell folder browser dialog
        handle = io.popen('powershell -Command "Add-Type -AssemblyName System.Windows.Forms; $f = New-Object System.Windows.Forms.FolderBrowserDialog; $f.Description = \'Select Project Folder\'; if($f.ShowDialog() -eq \'OK\'){$f.SelectedPath}" 2>NUL')
    else
        -- Linux: use zenity
        handle = io.popen('zenity --file-selection --directory --title="Select Project Folder" 2>/dev/null')
    end

    if handle then
        local result = handle:read("*a")
        handle:close()
        if result and #result > 0 then
            result = result:gsub("%s+$", "")
            pathText = result
            cursorPos = #result
        end
    else
        errorMsg = isWindows and "Failed to open folder picker" or "zenity not found. Install: sudo apt install zenity"
        errorTimer = 4
    end
end

return M
