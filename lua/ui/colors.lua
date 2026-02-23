-- Catppuccin Mocha color palette for obsidian-code

local M = {}

-- Base colors (r, g, b, a) — LÖVE uses 0-1 range
M.base      = {0.118, 0.118, 0.180, 1} -- #1e1e2e
M.mantle    = {0.094, 0.094, 0.145, 1} -- #181825
M.crust     = {0.067, 0.067, 0.110, 1} -- #11111b
M.surface0  = {0.192, 0.196, 0.275, 1} -- #313244
M.surface1  = {0.271, 0.278, 0.353, 1} -- #45475a
M.surface2  = {0.345, 0.357, 0.439, 1} -- #585b70
M.overlay0  = {0.424, 0.439, 0.518, 1} -- #6c7086
M.text      = {0.804, 0.839, 0.957, 1} -- #cdd6f4
M.subtext0  = {0.651, 0.678, 0.784, 1} -- #a6adc8
M.subtext1  = {0.729, 0.757, 0.871, 1} -- #bac2de

-- Accent colors
M.blue      = {0.537, 0.706, 0.980, 1} -- #89b4fa
M.red       = {0.953, 0.545, 0.659, 1} -- #f38ba8
M.green     = {0.651, 0.890, 0.631, 1} -- #a6e3a1
M.yellow    = {0.976, 0.886, 0.686, 1} -- #f9e2af
M.mauve     = {0.796, 0.651, 0.969, 1} -- #cba6f7
M.teal      = {0.580, 0.886, 0.831, 1} -- #94e2d5
M.peach     = {0.980, 0.702, 0.529, 1} -- #fab387
M.sapphire  = {0.455, 0.780, 0.925, 1} -- #74c7ec
M.flamingo  = {0.922, 0.627, 0.675, 1} -- #eba0ac
M.lavender  = {0.706, 0.745, 0.996, 1} -- #b4befe

-- File color palette (for assigning colors to different files)
M.fileColors = {
    M.blue, M.red, M.green, M.yellow, M.mauve,
    M.teal, M.peach, M.sapphire, M.flamingo, M.lavender,
}

-- Cache: file_path -> color
local fileColorMap = {}
local colorIdx = 0

function M.getFileColor(filePath)
    if not fileColorMap[filePath] then
        colorIdx = colorIdx + 1
        fileColorMap[filePath] = M.fileColors[((colorIdx - 1) % #M.fileColors) + 1]
    end
    return fileColorMap[filePath]
end

function M.resetFileColors()
    fileColorMap = {}
    colorIdx = 0
end

return M
