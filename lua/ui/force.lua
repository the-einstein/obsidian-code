-- Force-directed graph layout in pure Lua
-- Replaces D3.js force simulation

local M = {}

-- Configuration
local config = {
    chargeStrength = -60,
    chargeDistanceMax = 250,
    linkDistance = 120,
    linkStrength = 0.3,
    centerStrength = 0.01,
    collisionPadding = 10,
    alphaDecay = 0.05,
    alphaMin = 0.005,
    velocityDecay = 0.85,
}

--- Create a new force simulation
--- @param nodes table[] array of {id, name, file_path, line, kind, params, is_exported, is_async}
--- @param edges table[] array of {source, target, ...}
--- @param width number canvas width
--- @param height number canvas height
--- @return table simulation object
function M.create(nodes, edges, width, height)
    local sim = {
        nodes = {},
        edges = {},
        nodeMap = {},
        alpha = 1.0,
        width = width,
        height = height,
    }

    -- Compute degree for node sizing
    local degree = {}
    for _, e in ipairs(edges) do
        degree[e.source] = (degree[e.source] or 0) + 1
        degree[e.target] = (degree[e.target] or 0) + 1
    end

    -- Create sim nodes with positions and velocities
    for i, n in ipairs(nodes) do
        local d = degree[n.id] or 0
        local sn = {
            id = n.id,
            name = n.name,
            file_path = n.file_path,
            line = n.line,
            kind = n.kind,
            params = n.params or {},
            is_exported = n.is_exported,
            is_async = n.is_async,
            radius = math.max(6, math.min(22, 5 + d * 2.5)),
            x = width / 2 + (math.random() - 0.5) * 400,
            y = height / 2 + (math.random() - 0.5) * 400,
            vx = 0,
            vy = 0,
            fx = nil, -- fixed x (set during drag)
            fy = nil, -- fixed y (set during drag)
        }
        sim.nodes[i] = sn
        sim.nodeMap[n.id] = sn
    end

    -- Create sim edges (resolve source/target to node references)
    for _, e in ipairs(edges) do
        local s = sim.nodeMap[e.source]
        local t = sim.nodeMap[e.target]
        if s and t then
            sim.edges[#sim.edges + 1] = {
                source = s,
                target = t,
                is_conditional = e.is_conditional,
                is_in_loop = e.is_in_loop,
                order = e.order,
                line = e.line,
            }
        end
    end

    return sim
end

--- Run one tick of the simulation
function M.tick(sim)
    if sim.alpha < config.alphaMin then return end

    local nodes = sim.nodes
    local edges = sim.edges
    local alpha = sim.alpha
    local cx, cy = sim.width / 2, sim.height / 2

    -- 1. Charge repulsion (all pairs)
    for i = 1, #nodes do
        for j = i + 1, #nodes do
            local a, b = nodes[i], nodes[j]
            local dx = b.x - a.x
            local dy = b.y - a.y
            local dist2 = dx * dx + dy * dy
            local maxDist = config.chargeDistanceMax
            if dist2 < maxDist * maxDist and dist2 > 0.01 then
                local dist = math.sqrt(dist2)
                local force = config.chargeStrength * alpha / dist2
                local fx = dx / dist * force
                local fy = dy / dist * force
                a.vx = a.vx + fx
                a.vy = a.vy + fy
                b.vx = b.vx - fx
                b.vy = b.vy - fy
            end
        end
    end

    -- 2. Link springs
    for _, e in ipairs(edges) do
        local s, t = e.source, e.target
        local dx = t.x - s.x
        local dy = t.y - s.y
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist > 0.01 then
            local diff = (dist - config.linkDistance) / dist * config.linkStrength * alpha
            local fx = dx * diff
            local fy = dy * diff
            s.vx = s.vx + fx
            s.vy = s.vy + fy
            t.vx = t.vx - fx
            t.vy = t.vy - fy
        end
    end

    -- 3. Center gravity
    for _, n in ipairs(nodes) do
        n.vx = n.vx + (cx - n.x) * config.centerStrength * alpha
        n.vy = n.vy + (cy - n.y) * config.centerStrength * alpha
    end

    -- 4. Collision detection
    for i = 1, #nodes do
        for j = i + 1, #nodes do
            local a, b = nodes[i], nodes[j]
            local dx = b.x - a.x
            local dy = b.y - a.y
            local dist = math.sqrt(dx * dx + dy * dy)
            local minDist = a.radius + b.radius + config.collisionPadding
            if dist < minDist and dist > 0.01 then
                local overlap = (minDist - dist) / dist * 0.5
                local fx = dx * overlap
                local fy = dy * overlap
                a.vx = a.vx - fx
                a.vy = a.vy - fy
                b.vx = b.vx + fx
                b.vy = b.vy + fy
            end
        end
    end

    -- 5. Apply velocity + friction, update positions
    local friction = 1 - config.velocityDecay
    for _, n in ipairs(nodes) do
        n.vx = n.vx * friction
        n.vy = n.vy * friction
        if n.fx then
            n.x = n.fx
            n.vx = 0
        else
            n.x = n.x + n.vx
        end
        if n.fy then
            n.y = n.fy
            n.vy = 0
        else
            n.y = n.y + n.vy
        end
    end

    -- 6. Cool down
    sim.alpha = sim.alpha * (1 - config.alphaDecay)
end

--- Pre-settle the simulation (run many ticks before rendering)
function M.settle(sim, ticks)
    ticks = ticks or 300
    for _ = 1, ticks do
        M.tick(sim)
    end
    sim.alpha = 0
end

--- Reheat the simulation (for drag interactions)
function M.reheat(sim, amount)
    sim.alpha = math.max(sim.alpha, amount or 0.02)
end

--- Find node at screen position
--- @param sim table simulation
--- @param wx number world x (after inverse transform)
--- @param wy number world y (after inverse transform)
--- @return table|nil node
function M.findNodeAt(sim, wx, wy)
    -- Search in reverse so top-drawn nodes are found first
    for i = #sim.nodes, 1, -1 do
        local n = sim.nodes[i]
        local dx = wx - n.x
        local dy = wy - n.y
        local hitRadius = n.radius + 4 -- tolerance for easier targeting
        if dx * dx + dy * dy < hitRadius * hitRadius then
            return n
        end
    end
    return nil
end

return M
