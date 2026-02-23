-- Flow view: shows callees and callers for a selected function
local colors = require("ui.colors")

local M = {}

local graphData = nil
local selectedId = nil
local history = {}
local historyIdx = 0
local scrollY = 0
local onNavigate = nil

function M.setGraph(data)
    graphData = data
end

function M.setCallbacks(navigateCb)
    onNavigate = navigateCb
end

function M.selectNode(nodeId)
    if nodeId == selectedId then return end
    selectedId = nodeId
    scrollY = 0
    -- Push to history
    if historyIdx < #history then
        -- Truncate forward history
        for i = #history, historyIdx + 1, -1 do
            history[i] = nil
        end
    end
    history[#history + 1] = nodeId
    historyIdx = #history
end

function M.getSelectedId()
    return selectedId
end

function M.canGoBack()
    return historyIdx > 1
end

function M.canGoForward()
    return historyIdx < #history
end

function M.goBack()
    if historyIdx > 1 then
        historyIdx = historyIdx - 1
        selectedId = history[historyIdx]
        scrollY = 0
    end
end

function M.goForward()
    if historyIdx < #history then
        historyIdx = historyIdx + 1
        selectedId = history[historyIdx]
        scrollY = 0
    end
end

function M.reset()
    selectedId = nil
    history = {}
    historyIdx = 0
    scrollY = 0
end

local function getNode(id)
    if not graphData then return nil end
    for _, n in ipairs(graphData.nodes) do
        if n.id == id then return n end
    end
    return nil
end

local function getCallees()
    if not graphData or not selectedId then return {} end
    local result = {}
    for _, e in ipairs(graphData.edges) do
        if e.source == selectedId then
            local node = getNode(e.target)
            if node then
                result[#result + 1] = { edge = e, node = node }
            end
        end
    end
    table.sort(result, function(a, b) return (a.edge.order or 0) < (b.edge.order or 0) end)
    return result
end

local function getCallers()
    if not graphData or not selectedId then return {} end
    local result = {}
    for _, e in ipairs(graphData.edges) do
        if e.target == selectedId then
            local node = getNode(e.source)
            if node then
                result[#result + 1] = { edge = e, node = node }
            end
        end
    end
    return result
end

function M.draw(x, y, w, h)
    if not graphData or not selectedId then
        love.graphics.setColor(colors.overlay0)
        love.graphics.printf("Click a node to see its call flow", x, y + h / 2 - 10, w, "center")
        return
    end

    local node = getNode(selectedId)
    if not node then return end

    love.graphics.setScissor(x, y, w, h)

    local font = love.graphics.getFont()
    local lineH = 28
    local px = x + 20
    local py = y + 16 - scrollY

    -- Nav buttons
    local btnW = 30
    local btnH = 24
    local navY = y + 8

    -- Back button
    love.graphics.setColor(M.canGoBack() and colors.text or colors.surface2)
    love.graphics.rectangle("fill", x + 10, navY, btnW, btnH, 4, 4)
    love.graphics.setColor(M.canGoBack() and colors.crust or colors.overlay0)
    love.graphics.print("<", x + 10 + (btnW - font:getWidth("<")) / 2, navY + 4)

    -- Forward button
    love.graphics.setColor(M.canGoForward() and colors.text or colors.surface2)
    love.graphics.rectangle("fill", x + 10 + btnW + 4, navY, btnW, btnH, 4, 4)
    love.graphics.setColor(M.canGoForward() and colors.crust or colors.overlay0)
    love.graphics.print(">", x + 10 + btnW + 4 + (btnW - font:getWidth(">")) / 2, navY + 4)

    py = navY + btnH + 16

    -- Selected function header
    local fileColor = colors.getFileColor(node.file_path)
    love.graphics.setColor(fileColor)
    love.graphics.circle("fill", px, py + 8, 6)
    love.graphics.setColor(colors.text)
    love.graphics.print(node.name, px + 14, py)
    py = py + lineH * 0.7

    love.graphics.setColor(colors.subtext0)
    local info = node.file_path .. ":" .. node.line .. "  " .. node.kind
    if node.is_async then info = info .. " async" end
    if node.is_exported then info = info .. " (exported)" end
    love.graphics.print(info, px + 14, py)
    py = py + lineH

    if node.params and #node.params > 0 then
        love.graphics.setColor(colors.overlay0)
        love.graphics.print("(" .. table.concat(node.params, ", ") .. ")", px + 14, py)
        py = py + lineH
    end

    py = py + 12

    -- Callees section
    local callees = getCallees()
    love.graphics.setColor(colors.blue)
    love.graphics.print("Calls (" .. #callees .. ")", px, py)
    py = py + lineH

    if #callees == 0 then
        love.graphics.setColor(colors.overlay0)
        love.graphics.print("  No outgoing calls", px, py)
        py = py + lineH
    else
        for _, item in ipairs(callees) do
            local n = item.node
            local fc = colors.getFileColor(n.file_path)

            love.graphics.setColor(fc)
            love.graphics.circle("fill", px + 8, py + 8, 4)

            love.graphics.setColor(colors.text)
            love.graphics.print(n.name, px + 18, py)

            love.graphics.setColor(colors.overlay0)
            local meta = n.file_path .. ":" .. n.line
            if item.edge.is_conditional then meta = meta .. " (cond)" end
            if item.edge.is_in_loop then meta = meta .. " (loop)" end
            love.graphics.print(meta, px + 18 + font:getWidth(n.name) + 8, py)

            py = py + lineH
        end
    end

    py = py + 12

    -- Callers section
    local callers = getCallers()
    love.graphics.setColor(colors.peach)
    love.graphics.print("Called by (" .. #callers .. ")", px, py)
    py = py + lineH

    if #callers == 0 then
        love.graphics.setColor(colors.overlay0)
        love.graphics.print("  No incoming calls", px, py)
        py = py + lineH
    else
        for _, item in ipairs(callers) do
            local n = item.node
            local fc = colors.getFileColor(n.file_path)

            love.graphics.setColor(fc)
            love.graphics.circle("fill", px + 8, py + 8, 4)

            love.graphics.setColor(colors.text)
            love.graphics.print(n.name, px + 18, py)

            love.graphics.setColor(colors.overlay0)
            love.graphics.print(n.file_path .. ":" .. n.line, px + 18 + font:getWidth(n.name) + 8, py)

            py = py + lineH
        end
    end

    love.graphics.setScissor()
end

function M.mousepressed(mx, my, button, x, y, w, h)
    if button ~= 1 then return false end
    if mx < x or mx > x + w or my < y or my > y + h then return false end

    local font = love.graphics.getFont()
    local btnW = 30
    local btnH = 24
    local navY = y + 8

    -- Back button
    if mx >= x + 10 and mx <= x + 10 + btnW and my >= navY and my <= navY + btnH then
        M.goBack()
        return true
    end

    -- Forward button
    if mx >= x + 10 + btnW + 4 and mx <= x + 10 + btnW * 2 + 4 and my >= navY and my <= navY + btnH then
        M.goForward()
        return true
    end

    -- Click on callee/caller items to navigate
    if not graphData or not selectedId then return false end

    local lineH = 28
    local px = x + 20
    local py = navY + btnH + 16 - scrollY

    local node = getNode(selectedId)
    if not node then return false end

    -- Skip header
    py = py + lineH * 0.7 + lineH -- name + info
    if node.params and #node.params > 0 then py = py + lineH end
    py = py + 12 + lineH -- "Calls" header

    -- Callees
    local callees = getCallees()
    if #callees == 0 then
        py = py + lineH
    else
        for _, item in ipairs(callees) do
            if my >= py and my < py + lineH then
                M.selectNode(item.node.id)
                if onNavigate then onNavigate(item.node.id) end
                return true
            end
            py = py + lineH
        end
    end

    py = py + 12 + lineH -- "Called by" header

    -- Callers
    local callers = getCallers()
    for _, item in ipairs(callers) do
        if my >= py and my < py + lineH then
            M.selectNode(item.node.id)
            if onNavigate then onNavigate(item.node.id) end
            return true
        end
        py = py + lineH
    end

    return false
end

function M.wheelmoved(scrollX, scrollYAmt, mx, my, x, y, w, h)
    if mx < x or mx > x + w or my < y or my > y + h then return false end
    scrollY = math.max(0, scrollY - scrollYAmt * 24)
    return true
end

return M
