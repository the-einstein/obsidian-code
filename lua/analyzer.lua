local ltreesitter = require("ltreesitter")
local file_scanner = require("file_scanner")
local extractor = require("extractor")
local resolver = require("resolver")
local graph_builder = require("graph_builder")

local M = {}

-- Base directory for finding tree-sitter .so files
-- Set by main.lua when running under LÖVE2D
M.base_dir = nil

-- Logging function — set by main.lua for file-based logging on Windows
M.log = function(msg) io.stderr:write("[analyzer] " .. msg .. "\n") end

-- Cache loaded parsers
local parsers = {}

local function get_parser(lang)
	if parsers[lang] then
		return parsers[lang]
	end

	-- Use platform-appropriate extension (.dll on Windows, .so on Linux)
	local isWin = package.config:sub(1,1) == "\\"
	local ext = isWin and ".dll" or ".so"
	local sep = isWin and "\\" or "/"
	local paths = {}

	-- LÖVE2D source directory (set by main.lua)
	if M.base_dir then
		paths[#paths + 1] = M.base_dir .. sep .. "tree-sitter" .. sep .. lang .. ext
	end

	-- Relative to CWD
	paths[#paths + 1] = "tree-sitter" .. sep .. lang .. ext

	-- Relative to script (CLI mode)
	if arg and arg[0] then
		local scriptDir = arg[0]:match("(.*[/\\])") or ("." .. sep)
		paths[#paths + 1] = scriptDir .. "tree-sitter" .. sep .. lang .. ext
	end

	for _, path in ipairs(paths) do
		M.log("  trying: " .. path)
		local ok, lang_or_parser = pcall(ltreesitter.load, path, lang)
		M.log("  result: " .. tostring(ok) .. " / " .. tostring(lang_or_parser))
		if ok and lang_or_parser then
			-- ltreesitter.load returns a Language object (has :parser() and :query())
			-- but our extractor expects :parse_string() and :query() on the same object.
			-- Create a wrapper that bridges both.
			local obj = lang_or_parser
			if obj.parser and not obj.parse_string then
				M.log("  wrapping Language -> parser+query bridge")
				local real_parser = obj:parser()
				local wrapper = {
					parse_string = function(self, src)
						return real_parser:parse_string(src)
					end,
					query = function(self, qstr)
						return obj:query(qstr)
					end,
				}
				parsers[lang] = wrapper
				return wrapper
			else
				parsers[lang] = obj
				return obj
			end
		end
	end

	return nil, "Failed to load tree-sitter parser for " .. lang
end

local function get_language(file_path)
	if file_path:match("%.tsx?$") then
		return "typescript"
	else
		return "javascript"
	end
end

local function read_file(path)
	local f = io.open(path, "r")
	if not f then return nil end
	local content = f:read("*a")
	f:close()
	return content
end

--- Analyze a project directory and return a CodeGraph
--- @param root_dir string path to project root
--- @return table|nil graph, string|nil error
function M.analyze(root_dir)
	M.log("scanning files in: " .. root_dir)
	local files = file_scanner.scan(root_dir)
	M.log("found " .. #files .. " files")
	if #files == 0 then
		return nil, "No JavaScript/TypeScript files found in " .. root_dir
	end

	local all_functions = {}
	local all_calls = {}
	local all_imports = {}

	for _, rel_path in ipairs(files) do
		local full_path = root_dir .. "/" .. rel_path
		M.log("processing: " .. rel_path)
		local source = read_file(full_path)
		if source then
			local lang = get_language(rel_path)
			M.log("  lang=" .. lang .. ", loading parser...")
			local parser = get_parser(lang)
			M.log("  parser: " .. tostring(parser))
			if parser then
				M.log("  extracting...")
				local funcs, calls, imports = extractor.extract(parser, source, rel_path, lang)

				for _, func in ipairs(funcs) do
					all_functions[#all_functions + 1] = func
				end
				for _, call in ipairs(calls) do
					all_calls[#all_calls + 1] = call
				end
				for _, imp in ipairs(imports) do
					imp.importer_file = rel_path
					all_imports[#all_imports + 1] = imp
				end
			end
		end
	end

	local file_import_map, func_by_file_and_name, external_names_by_file = resolver.resolve(
		all_imports, all_functions, root_dir
	)

	local graph = graph_builder.build(
		all_functions, all_calls,
		file_import_map, func_by_file_and_name,
		external_names_by_file,
		files, root_dir
	)

	return graph, nil
end

return M
