-- Sidebar: file list with function names
local colors = require("ui.colors")

local M = {}

local WIDTH = 200
local scrollY = 0
local expandedFiles = {}
local selectedFile = nil
local selectedFuncId = nil
local graphData = nil
local onSelectNode = nil
local onFilterFile = nil
local draggingThumb = false
local dragOffsetY = 0
-- Cached scrollbar geometry (set during draw, used by mouse handlers)
local barX, barW, thumbY, thumbH, barViewH, barViewY, maxScroll = 0, 4, 0, 0, 0, 0, 0

function M.getWidth()
    return WIDTH
end

function M.setGraph(data)
    graphData = data
    expandedFiles = {}
    selectedFile = nil
    selectedFuncId = nil
    scrollY = 0
    if data then
        -- Expand all files by default
        for _, f in ipairs(data.files or {}) do
            expandedFiles[f] = true
        end
    end
end

function M.setCallbacks(selectNodeCb, filterFileCb)
    onSelectNode = selectNodeCb
    onFilterFile = filterFileCb
end

-- Calculate total content height for scroll clamping and scrollbar
local function getContentHeight()
    if not graphData then return 0 end
    local lineH = 24
    local total = 0
    local fileNodes = {}
    for _, node in ipairs(graphData.nodes) do
        if not fileNodes[node.file_path] then
            fileNodes[node.file_path] = {}
        end
        fileNodes[node.file_path][#fileNodes[node.file_path] + 1] = node
    end
    for _, f in ipairs(graphData.files or {}) do
        total = total + lineH  -- file header
        if expandedFiles[f] and fileNodes[f] then
            total = total + #fileNodes[f] * lineH  -- function rows
        end
    end
    return total + 16  -- top/bottom padding
end

function M.draw(x, y, w, h)
    if not graphData then return end

    -- Clamp scroll to content bounds
    local contentH = getContentHeight()
    maxScroll = math.max(0, contentH - h)
    scrollY = math.max(0, math.min(scrollY, maxScroll))

    love.graphics.setColor(colors.mantle)
    love.graphics.rectangle("fill", x, y, w, h)
    love.graphics.setColor(colors.surface1)
    love.graphics.line(x + w, y, x + w, y + h)

    love.graphics.setScissor(x, y, w, h)

    local font = love.graphics.getFont()
    local lineH = 24
    local px = x + 10
    local py = y + 8 - scrollY

    -- Group nodes by file
    local fileNodes = {}
    local fileOrder = {}
    for _, node in ipairs(graphData.nodes) do
        if not fileNodes[node.file_path] then
            fileNodes[node.file_path] = {}
            fileOrder[#fileOrder + 1] = node.file_path
        end
        fileNodes[node.file_path][#fileNodes[node.file_path] + 1] = node
    end
    table.sort(fileOrder)

    for _, filePath in ipairs(fileOrder) do
        if py + lineH > y and py < y + h then
            -- File header
            local fileColor = colors.getFileColor(filePath)
            local isExpanded = expandedFiles[filePath]
            local isFiltered = (selectedFile == filePath)

            -- Expand arrow
            love.graphics.setColor(colors.overlay0)
            local arrow = isExpanded and "v " or "> "
            love.graphics.print(arrow, px, py + 4)

            -- Color dot
            love.graphics.setColor(fileColor)
            love.graphics.circle("fill", px + 18, py + lineH / 2 + 2, 4)

            -- File name
            love.graphics.setColor(isFiltered and colors.blue or colors.text)
            local shortName = filePath:match("[^/]+$") or filePath
            love.graphics.print(shortName, px + 26, py + 4)
        end
        py = py + lineH

        -- Function list (if expanded)
        if expandedFiles[filePath] then
            local nodes = fileNodes[filePath]
            table.sort(nodes, function(a, b) return a.line < b.line end)
            for _, node in ipairs(nodes) do
                if py + lineH > y and py < y + h then
                    local isSelected = (selectedFuncId == node.id)
                    if isSelected then
                        love.graphics.setColor(colors.surface0)
                        love.graphics.rectangle("fill", x, py, w, lineH)
                    end

                    -- Kind indicator
                    love.graphics.setColor(colors.overlay0)
                    local kindChar = "f"
                    if node.kind == "arrow" then kindChar = "=>" end
                    if node.kind == "method" then kindChar = "m" end
                    love.graphics.print(kindChar, px + 16, py + 4)

                    -- Function name
                    love.graphics.setColor(isSelected and colors.blue or colors.subtext0)
                    love.graphics.print(node.name, px + 32, py + 4)

                    -- Line number
                    love.graphics.setColor(colors.surface2)
                    local lineStr = ":" .. node.line
                    love.graphics.print(lineStr, x + w - font:getWidth(lineStr) - 8, py + 4)
                end
                py = py + lineH
            end
        end
    end

    love.graphics.setScissor()

    -- Draw scrollbar if content overflows
    if contentH > h then
        barW = 6
        barX = x + w - barW - 1
        local thumbRatio = h / contentH
        thumbH = math.max(20, h * thumbRatio)
        local scrollRatio = maxScroll > 0 and (scrollY / maxScroll) or 0
        thumbY = y + scrollRatio * (h - thumbH)
        barViewH = h
        barViewY = y

        -- Track
        love.graphics.setColor(colors.surface0[1], colors.surface0[2], colors.surface0[3], 0.3)
        love.graphics.rectangle("fill", barX, y, barW, h, 2, 2)

        -- Thumb (brighter when dragging)
        local alpha = draggingThumb and 0.9 or 0.6
        love.graphics.setColor(colors.overlay0[1], colors.overlay0[2], colors.overlay0[3], alpha)
        love.graphics.rectangle("fill", barX, thumbY, barW, thumbH, 2, 2)
    else
        barViewH = 0
    end
end

function M.mousepressed(mx, my, button, x, y, w, h)
    if button ~= 1 then return false end
    if mx < x or mx > x + w or my < y or my > y + h then return false end

    -- Check scrollbar thumb click
    if barViewH > 0 and mx >= barX and mx <= barX + barW + 4 then
        if my >= thumbY and my <= thumbY + thumbH then
            -- Grabbed the thumb
            draggingThumb = true
            dragOffsetY = my - thumbY
            return true
        elseif my >= barViewY and my <= barViewY + barViewH then
            -- Clicked track above/below thumb — jump scroll
            local trackRange = barViewH - thumbH
            local clickRatio = (my - barViewY - thumbH / 2) / trackRange
            clickRatio = math.max(0, math.min(1, clickRatio))
            scrollY = clickRatio * maxScroll
            draggingThumb = true
            dragOffsetY = thumbH / 2
            return true
        end
    end

    local font = love.graphics.getFont()
    local lineH = 24
    local py = y + 8 - scrollY

    -- Group nodes by file (same as draw)
    local fileNodes = {}
    local fileOrder = {}
    if not graphData then return false end
    for _, node in ipairs(graphData.nodes) do
        if not fileNodes[node.file_path] then
            fileNodes[node.file_path] = {}
            fileOrder[#fileOrder + 1] = node.file_path
        end
        fileNodes[node.file_path][#fileNodes[node.file_path] + 1] = node
    end
    table.sort(fileOrder)

    for _, filePath in ipairs(fileOrder) do
        if my >= py and my < py + lineH then
            -- Clicked file header — toggle expand
            expandedFiles[filePath] = not expandedFiles[filePath]
            return true
        end
        py = py + lineH

        if expandedFiles[filePath] then
            local nodes = fileNodes[filePath]
            table.sort(nodes, function(a, b) return a.line < b.line end)
            for _, node in ipairs(nodes) do
                if my >= py and my < py + lineH then
                    -- Clicked function
                    selectedFuncId = node.id
                    if onSelectNode then onSelectNode(node.id) end
                    return true
                end
                py = py + lineH
            end
        end
    end

    return false
end

function M.mousereleased(mx, my, button)
    if button == 1 and draggingThumb then
        draggingThumb = false
        return true
    end
    return false
end

function M.mousemoved(mx, my)
    if draggingThumb and barViewH > 0 then
        local trackRange = barViewH - thumbH
        if trackRange > 0 then
            local newThumbY = my - dragOffsetY - barViewY
            local ratio = math.max(0, math.min(1, newThumbY / trackRange))
            scrollY = ratio * maxScroll
        end
        return true
    end
    return false
end

function M.wheelmoved(x, y, mx, my, sx, sy, w, h)
    if mx < sx or mx > sx + w or my < sy or my > sy + h then return false end
    local contentH = getContentHeight()
    maxScroll = math.max(0, contentH - h)
    scrollY = math.max(0, math.min(scrollY - y * 24, maxScroll))
    return true
end

return M
