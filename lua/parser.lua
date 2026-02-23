-- parser.lua: Parse files with ltreesitter, manage parser instances

local ltreesitter = require("ltreesitter")

local M = {}

-- Cache loaded parsers by language
local parsers = {}

-- Determine the parser directory
-- Check AppImage/AppDir first, then relative to main.lua
local appdir = os.getenv("OBSIDIAN_CODE_APPDIR")
local script_dir = (arg and arg[0] and arg[0]:match("(.*/)" )) or "./"
local parser_dir = appdir and (appdir .. "/tree-sitter/") or (script_dir .. "tree-sitter/")

-- Map file extensions to language names and parser .so files
local LANG_MAP = {
    [".js"] = { name = "javascript", so = "javascript.so" },
    [".jsx"] = { name = "javascript", so = "javascript.so" },
    [".ts"] = { name = "typescript", so = "typescript.so" },
    [".tsx"] = { name = "tsx", so = "tsx.so" },
}

local function get_lang(filepath)
    local ext = filepath:match("(%.[^%.]+)$")
    return ext and LANG_MAP[ext]
end

local function get_parser(lang_info)
    local key = lang_info.name
    if not parsers[key] then
        local so_path = parser_dir .. lang_info.so
        local ok, p = pcall(ltreesitter.load, so_path, lang_info.name)
        if ok and p then
            parsers[key] = p
        else
            io.stderr:write("Warning: could not load parser " .. so_path .. ": " .. tostring(p) .. "\n")
            return nil
        end
    end
    return parsers[key]
end

--- Parse a source file and return the syntax tree
--- @param filepath string Full path to the file
--- @param source string File contents
--- @return userdata|nil tree The parsed tree, or nil on error
function M.parse(filepath, source)
    local lang_info = get_lang(filepath)
    if not lang_info then return nil end

    local p = get_parser(lang_info)
    if not p then return nil end

    local ok, tree = pcall(p.parse_string, p, source)
    if ok and tree then
        return tree
    else
        io.stderr:write("Warning: parse error for " .. filepath .. ": " .. tostring(tree) .. "\n")
        return nil
    end
end

--- Get a query object for a language
--- @param filepath string Path to determine language
--- @param query_string string S-expression query
--- @return userdata|nil query
function M.query(filepath, query_string)
    local lang_info = get_lang(filepath)
    if not lang_info then return nil end

    local p = get_parser(lang_info)
    if not p then return nil end

    local ok, q = pcall(p.query, p, query_string)
    if ok and q then
        return q
    else
        io.stderr:write("Warning: query error: " .. tostring(q) .. "\n")
        return nil
    end
end

return M
