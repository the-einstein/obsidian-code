local lfs = require("lfs")

local M = {}

local EXTENSIONS = {
	[".js"] = true,
	[".ts"] = true,
	[".jsx"] = true,
	[".tsx"] = true,
}

local SKIP_DIRS = {
	["node_modules"] = true,
	[".git"] = true,
	[".svelte-kit"] = true,
	["dist"] = true,
	["build"] = true,
	[".next"] = true,
	["coverage"] = true,
}

local function get_extension(path)
	return path:match("(%.[^%.]+)$")
end

local function parse_gitignore(root_dir)
	local patterns = {}
	local f = io.open(root_dir .. "/.gitignore", "r")
	if not f then return patterns end
	for line in f:lines() do
		line = line:match("^%s*(.-)%s*$")
		if line ~= "" and line:sub(1, 1) ~= "#" then
			local dir = line:match("^([%w%.%-_]+)/?$")
			if dir then
				patterns[dir] = true
			end
		end
	end
	f:close()
	return patterns
end

--- Scan a directory and return relative file paths
function M.scan(root_dir)
	root_dir = root_dir:gsub("/$", "")
	local files = {}
	local gitignore = parse_gitignore(root_dir)

	local function walk(dir, rel_prefix)
		for entry in lfs.dir(dir) do
			if entry ~= "." and entry ~= ".." then
				local full_path = dir .. "/" .. entry
				local attr = lfs.attributes(full_path)
				if attr then
					if attr.mode == "directory" then
						if not SKIP_DIRS[entry] and not gitignore[entry] then
							walk(full_path, rel_prefix .. entry .. "/")
						end
					elseif attr.mode == "file" then
						local ext = get_extension(entry)
						if ext and EXTENSIONS[ext] and not entry:match("%.d%.ts$") then
							files[#files + 1] = rel_prefix .. entry
						end
					end
				end
			end
		end
	end

	walk(root_dir, "")
	table.sort(files)
	return files
end

return M
