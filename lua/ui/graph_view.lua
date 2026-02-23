-- Graph view: renders nodes, edges, handles hover/click/drag
local colors = require("ui.colors")
local force = require("ui.force")

local M = {}

-- State
local sim = nil
local transform = { x = 0, y = 0, k = 1 }
local hoveredNode = nil
local selectedNode = nil
local isDragging = false
local hasDragged = false
local dragNode = nil
local smallFont = nil
local labelFont = nil
local tipFont = nil

function M.init()
    smallFont = love.graphics.newFont(11)
    labelFont = love.graphics.newFont(13)
    tipFont = love.graphics.newFont(12)
end

function M.setGraph(graphData, width, height)
    if not graphData or #graphData.nodes == 0 then
        sim = nil
        return
    end
    colors.resetFileColors()
    sim = force.create(graphData.nodes, graphData.edges, width, height)
    force.settle(sim, 300)
    transform = { x = 0, y = 0, k = 1 }
    hoveredNode = nil
    selectedNode = nil
end

function M.getSimulation()
    return sim
end

function M.getSelectedNode()
    return selectedNode
end

function M.clearSelection()
    selectedNode = nil
end

--- Convert screen coords to world coords
local function screenToWorld(sx, sy)
    return (sx - transform.x) / transform.k, (sy - transform.y) / transform.k
end

function M.update(dt)
    if sim and sim.alpha > 0.005 then
        force.tick(sim)
    end
end

function M.draw(ox, oy, w, h)
    if not sim then return end

    -- Clip to graph area
    love.graphics.setScissor(ox, oy, w, h)
    love.graphics.push()
    love.graphics.translate(ox + transform.x, oy + transform.y)
    love.graphics.scale(transform.k, transform.k)

    -- Draw edges
    for _, e in ipairs(sim.edges) do
        local s, t = e.source, e.target
        local isHighlighted = (s == selectedNode or t == selectedNode)

        if isHighlighted then
            love.graphics.setColor(0.804, 0.839, 0.957, 0.8) -- text color
        else
            love.graphics.setColor(0.271, 0.278, 0.353, 0.6) -- surface1
        end

        local lineWidth = 1 / transform.k
        if e.is_in_loop then lineWidth = 2.5 / transform.k end
        love.graphics.setLineWidth(lineWidth)

        -- Dashed lines for conditional edges
        if e.is_conditional then
            drawDashedLine(s.x, s.y, t.x, t.y, 5 / transform.k)
        else
            love.graphics.line(s.x, s.y, t.x, t.y)
        end

        -- Arrow head
        local dx = t.x - s.x
        local dy = t.y - s.y
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist > 0 then
            local arrowSize = 7 / transform.k
            local endX = t.x - (dx / dist) * t.radius
            local endY = t.y - (dy / dist) * t.radius
            local angle = math.atan2(dy, dx)
            local ax1 = endX - arrowSize * math.cos(angle - 0.35)
            local ay1 = endY - arrowSize * math.sin(angle - 0.35)
            local ax2 = endX - arrowSize * math.cos(angle + 0.35)
            local ay2 = endY - arrowSize * math.sin(angle + 0.35)
            love.graphics.polygon("fill", endX, endY, ax1, ay1, ax2, ay2)
        end
    end

    -- Draw nodes
    for _, n in ipairs(sim.nodes) do
        local isHovered = (n == hoveredNode)
        local isSelected = (n == selectedNode)
        local color = colors.getFileColor(n.file_path)
        local drawRadius = isHovered and n.radius * 1.3 or n.radius

        -- Glow effect on hover
        if isHovered then
            love.graphics.setColor(color[1], color[2], color[3], 0.3)
            love.graphics.circle("fill", n.x, n.y, drawRadius + 6 / transform.k)
        end

        -- Node circle
        love.graphics.setColor(color)
        love.graphics.circle("fill", n.x, n.y, drawRadius)

        -- Selected ring
        if isSelected then
            love.graphics.setColor(colors.yellow)
            love.graphics.setLineWidth(2.5 / transform.k)
            love.graphics.circle("line", n.x, n.y, drawRadius + 2 / transform.k)
        end

        -- Export indicator ring
        if n.is_exported then
            love.graphics.setColor(color[1], color[2], color[3], 0.4)
            love.graphics.setLineWidth(1 / transform.k)
            love.graphics.circle("line", n.x, n.y, n.radius + 3)
        end

        -- Label
        local usedFont = (isHovered or isSelected) and labelFont or smallFont
        love.graphics.setFont(usedFont)
        love.graphics.setColor(colors.text)
        local textW = usedFont:getWidth(n.name)
        love.graphics.print(n.name, n.x - textW / 2, n.y - n.radius - usedFont:getHeight() - 2 / transform.k)
    end

    -- Tooltip on hover
    if hoveredNode then
        drawTooltip(hoveredNode)
    end

    love.graphics.pop()
    love.graphics.setScissor()
end

function drawTooltip(n)
    local lines = {
        n.name,
        n.file_path .. ":" .. n.line,
        n.kind .. (n.is_async and " async" or "") .. (n.is_exported and " (exported)" or ""),
    }
    if n.params and #n.params > 0 then
        lines[#lines + 1] = "(" .. table.concat(n.params, ", ") .. ")"
    end

    love.graphics.setFont(tipFont)

    local pad = 8 / transform.k
    local fontH = tipFont:getHeight()
    local lh = fontH + 4 / transform.k
    local maxW = 0
    for _, l in ipairs(lines) do
        local w = tipFont:getWidth(l)
        if w > maxW then maxW = w end
    end
    local tipH = #lines * lh + pad * 2
    local tipY = n.y + n.radius + 10 / transform.k
    local tipX = n.x - maxW / 2 - pad

    -- Background
    love.graphics.setColor(0.118, 0.118, 0.180, 0.95)
    love.graphics.rectangle("fill", tipX, tipY, maxW + pad * 2, tipH, 6 / transform.k, 6 / transform.k)
    love.graphics.setColor(0.271, 0.278, 0.353, 0.8)
    love.graphics.setLineWidth(1 / transform.k)
    love.graphics.rectangle("line", tipX, tipY, maxW + pad * 2, tipH, 6 / transform.k, 6 / transform.k)

    -- Text
    for i, l in ipairs(lines) do
        if i == 1 then
            love.graphics.setColor(colors.text)
        else
            love.graphics.setColor(colors.subtext0)
        end
        local tw = tipFont:getWidth(l)
        love.graphics.print(l, n.x - tw / 2, tipY + pad + lh * (i - 1))
    end
end

function drawDashedLine(x1, y1, x2, y2, dashLen)
    local dx = x2 - x1
    local dy = y2 - y1
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist < 0.01 then return end
    local ux, uy = dx / dist, dy / dist
    local drawn = 0
    local on = true
    while drawn < dist do
        local segLen = math.min(dashLen, dist - drawn)
        if on then
            love.graphics.line(
                x1 + ux * drawn, y1 + uy * drawn,
                x1 + ux * (drawn + segLen), y1 + uy * (drawn + segLen)
            )
        end
        drawn = drawn + segLen
        on = not on
    end
end

-- Input handlers (ox, oy = graph area offset; w, h = graph area size)
function M.mousemoved(x, y, ox, oy, w, h)
    if not sim then return end

    -- Check if mouse is within graph area
    if x < ox or x > ox + w or y < oy or y > oy + h then
        hoveredNode = nil
        return
    end

    local localX = x - ox
    local localY = y - oy

    if isDragging and dragNode then
        hasDragged = true
        local wx, wy = screenToWorld(localX, localY)
        dragNode.x = wx
        dragNode.y = wy
        dragNode.fx = wx
        dragNode.fy = wy
        force.reheat(sim, 0.02)
    else
        local wx, wy = screenToWorld(localX, localY)
        hoveredNode = force.findNodeAt(sim, wx, wy)
    end
end

function M.mousepressed(x, y, button, ox, oy, w, h)
    if not sim or button ~= 1 then return false end
    if x < ox or x > ox + w or y < oy or y > oy + h then return false end

    local localX = x - ox
    local localY = y - oy
    local wx, wy = screenToWorld(localX, localY)
    local node = force.findNodeAt(sim, wx, wy)

    if node then
        isDragging = true
        hasDragged = false
        dragNode = node
        node.fx = node.x
        node.fy = node.y
        return true
    end
    return false
end

--- @return string|nil selectedNodeId if a clean click selected a node
function M.mousereleased(x, y, button)
    if not sim or button ~= 1 then return nil end

    local clickedId = nil
    if isDragging and dragNode then
        dragNode.fx = nil
        dragNode.fy = nil
        if not hasDragged then
            -- Clean click — select/deselect
            if selectedNode == dragNode then
                selectedNode = nil
            else
                selectedNode = dragNode
                clickedId = dragNode.id
            end
        end
    end
    isDragging = false
    hasDragged = false
    dragNode = nil
    return clickedId
end

function M.wheelmoved(x, y, mouseX, mouseY, ox, oy)
    if not sim then return end
    local scale = y > 0 and 1.08 or 0.92
    local localX = mouseX - ox
    local localY = mouseY - oy
    transform.x = localX - (localX - transform.x) * scale
    transform.y = localY - (localY - transform.y) * scale
    transform.k = transform.k * scale
end

function M.getCursor()
    if hoveredNode then
        return love.mouse.getSystemCursor("hand")
    end
    return nil -- default cursor
end

return M
