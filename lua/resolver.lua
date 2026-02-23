local lfs = require("lfs")

local M = {}

local EXTENSIONS = { ".ts", ".tsx", ".js", ".jsx" }

--- Resolve a relative import path to a real file path
local function resolve_path(import_path, importer_file, root_dir)
	if not import_path:match("^%.") then
		return nil
	end

	local dir = importer_file:match("^(.+)/") or ""
	local parts = {}
	for part in dir:gmatch("[^/]+") do
		parts[#parts + 1] = part
	end
	for part in import_path:gmatch("[^/]+") do
		if part == ".." then
			if #parts > 0 then parts[#parts] = nil end
		elseif part ~= "." then
			parts[#parts + 1] = part
		end
	end

	local resolved = table.concat(parts, "/")

	for _, ext in ipairs(EXTENSIONS) do
		local try_path = resolved .. ext
		local full = root_dir .. "/" .. try_path
		local attr = lfs.attributes(full)
		if attr and attr.mode == "file" then
			return try_path
		end
	end

	for _, ext in ipairs(EXTENSIONS) do
		local try_path = resolved .. "/index" .. ext
		local full = root_dir .. "/" .. try_path
		local attr = lfs.attributes(full)
		if attr and attr.mode == "file" then
			return try_path
		end
	end

	return nil
end

--- Build import resolution maps
--- @param all_imports table[] imports with .importer_file, .source, .names
--- @param all_functions table[] all function nodes
--- @param root_dir string project root
--- @return table file_import_map, table func_by_file_and_name
function M.resolve(all_imports, all_functions, root_dir)
	local func_by_file_and_name = {}
	for _, func in ipairs(all_functions) do
		local key = func.file_path .. ":" .. func.name
		func_by_file_and_name[key] = func
	end

	local file_import_map = {}
	local external_names_by_file = {}

	for _, imp in ipairs(all_imports) do
		local importer = imp.importer_file
		if not importer then goto continue end

		local resolved = resolve_path(imp.source, importer, root_dir)
		if resolved then
			if not file_import_map[importer] then
				file_import_map[importer] = {}
			end
			for _, name in ipairs(imp.names) do
				file_import_map[importer][name] = resolved
			end
		elseif not imp.source:match("^%.") then
			-- Non-relative import = external package (react, lodash, etc.)
			if not external_names_by_file[importer] then
				external_names_by_file[importer] = {}
			end
			for _, name in ipairs(imp.names) do
				external_names_by_file[importer][name] = true
			end
		end
		::continue::
	end

	-- Also build a global set of ALL names imported from external packages
	local all_external_names = {}
	for _, names in pairs(external_names_by_file) do
		for name, _ in pairs(names) do
			all_external_names[name] = true
		end
	end

	return file_import_map, func_by_file_and_name, all_external_names
end

return M
