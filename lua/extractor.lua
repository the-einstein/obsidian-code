local ltreesitter = require("ltreesitter")

local M = {}

--- Walk a tree-sitter AST node recursively, calling visitor for each node
local function walk(node, visitor, depth)
	depth = depth or 0
	visitor(node, depth)
	for i = 0, node:named_child_count() - 1 do
		walk(node:named_child(i), visitor, depth + 1)
	end
end

--- Check if a node's byte range contains a point
local function node_contains_point(node, row, col)
	local sp = node:start_point()
	local ep = node:end_point()
	if row < sp.row or row > ep.row then return false end
	if row == sp.row and col < sp.column then return false end
	if row == ep.row and col > ep.column then return false end
	return true
end

--- Check if a node's range contains another node
local function node_contains_node(outer, inner)
	local isp = inner:start_point()
	return node_contains_point(outer, isp.row, isp.column)
end

--- Extract function parameters from a function node by walking its children
local function extract_params(func_node)
	local params = {}
	for i = 0, func_node:named_child_count() - 1 do
		local child = func_node:named_child(i)
		if child:type() == "formal_parameters" then
			for j = 0, child:named_child_count() - 1 do
				local param = child:named_child(j)
				local t = param:type()
				if t == "identifier" then
					params[#params + 1] = param:source()
				elseif t == "required_parameter" or t == "optional_parameter" then
					local name_node = param:named_child(0)
					if name_node then
						params[#params + 1] = name_node:source()
					end
				elseif t == "assignment_pattern" then
					local name_node = param:named_child(0)
					if name_node then
						params[#params + 1] = name_node:source()
					end
				end
			end
			break
		end
	end
	return params
end

--- Check if source starts with "async"
local function is_async(source_text)
	return source_text:match("^async%s") ~= nil
end

--- Extract all functions, calls, and imports from a parsed tree
--- @param parser userdata ltreesitter parser
--- @param source string source code
--- @param file_path string relative file path
--- @param lang_name string "javascript" or "typescript"
--- @return table functions, table calls, table imports
function M.extract(parser, source, file_path, lang_name)
	local tree = parser:parse_string(source)
	if not tree then
		return {}, {}, {}
	end

	local root = tree:root()
	local functions = {}
	local calls = {}
	local imports = {}

	-- Step 1: Extract functions using queries
	local func_queries = {
		'(function_declaration name: (identifier) @name) @def',
		'(variable_declarator name: (identifier) @name value: (arrow_function) @def)',
		'(variable_declarator name: (identifier) @name value: (function_expression) @def)',
		'(method_definition name: (property_identifier) @name) @def',
	}

	for _, qsrc in ipairs(func_queries) do
		local ok, q = pcall(parser.query, parser, qsrc)
		if ok then
			for match in q:match(root) do
				local c = match.captures
				if c.name and c.def then
					local name = c.name:source()
					local sp = c.def:start_point()
					local kind = "function"
					local t = c.def:type()
					if t == "arrow_function" then kind = "arrow"
					elseif t == "method_definition" then kind = "method"
					end

					local func_id = file_path .. ":" .. name .. ":" .. (sp.row + 1)
					functions[#functions + 1] = {
						id = func_id,
						name = name,
						file_path = file_path,
						line = sp.row + 1,
						kind = kind,
						params = extract_params(c.def),
						is_exported = false, -- will check separately
						is_async = is_async(c.def:source()),
						_start_row = sp.row,
						_start_col = sp.column,
						_end_row = c.def:end_point().row,
						_end_col = c.def:end_point().column,
						_node = c.def,
					}
				end
			end
		end
	end

	-- Check for exported functions
	local export_q_ok, export_q = pcall(parser.query, parser, '(export_statement) @export')
	if export_q_ok then
		for match in export_q:match(root) do
			local export_node = match.captures.export
			if export_node then
				for _, func in ipairs(functions) do
					if node_contains_node(export_node, func._node) then
						func.is_exported = true
					end
				end
			end
		end
	end

	-- Step 2: Extract calls using queries
	local call_queries = {
		{ src = '(call_expression function: (identifier) @name) @expr', kind = "direct" },
		{ src = '(call_expression function: (member_expression property: (property_identifier) @name)) @expr', kind = "method" },
	}

	local raw_calls = {}
	for _, cq in ipairs(call_queries) do
		local ok, q = pcall(parser.query, parser, cq.src)
		if ok then
			for match in q:match(root) do
				local c = match.captures
				if c.name and c.expr then
					local sp = c.expr:start_point()
					raw_calls[#raw_calls + 1] = {
						name = c.name:source(),
						row = sp.row,
						col = sp.column,
						line = sp.row + 1,
					}
				end
			end
		end
	end

	-- Step 3: Determine which function each call belongs to
	-- (since we don't have parent(), we check which function's range contains the call)
	local call_order_per_func = {}

	for _, raw_call in ipairs(raw_calls) do
		-- Find the innermost function containing this call
		local best_func = nil
		local best_size = math.huge

		for _, func in ipairs(functions) do
			if node_contains_point(func._node, raw_call.row, raw_call.col) then
				local func_size = (func._end_row - func._start_row) * 10000 +
					(func._end_col - func._start_col)
				if func_size < best_size then
					best_size = func_size
					best_func = func
				end
			end
		end

		if best_func then
			call_order_per_func[best_func.id] = (call_order_per_func[best_func.id] or 0) + 1

			-- Check if call is inside a conditional or loop (by walking the tree)
			local is_conditional = false
			local is_in_loop = false

			-- Simple heuristic: check the source line for if/for/while keywords
			local lines = {}
			for line in source:gmatch("[^\n]+") do
				lines[#lines + 1] = line
			end
			if raw_call.row + 1 <= #lines then
				-- Walk backward from call line to function start to find control structures
				for check_row = raw_call.row, best_func._start_row, -1 do
					if check_row + 1 <= #lines then
						local line = lines[check_row + 1]
						if line:match("^%s*if%s*%(") or line:match("^%s*else") or
							line:match("switch%s*%(") or line:match("%?.*:") then
							is_conditional = true
						end
						if line:match("^%s*for%s*%(") or line:match("^%s*while%s*%(") or
							line:match("%.forEach%(") or line:match("%.map%(") or
							line:match("%.filter%(") or line:match("%.reduce%(") then
							is_in_loop = true
						end
					end
				end
			end

			calls[#calls + 1] = {
				caller_id = best_func.id,
				call_name = raw_call.name,
				line = raw_call.line,
				is_conditional = is_conditional,
				is_in_loop = is_in_loop,
				order = call_order_per_func[best_func.id],
			}
		end
	end

	-- Step 4: Extract imports
	local import_ok, import_q = pcall(parser.query, parser,
		'(import_statement source: (string) @source) @stmt')
	if import_ok then
		for match in import_q:match(root) do
			local c = match.captures
			if c.source and c.stmt then
				local import_path = c.source:source()
				import_path = import_path:gsub("^['\"]", ""):gsub("['\"]$", "")

				local stmt_src = c.stmt:source()
				local imported_names = {}

				-- { name1, name2 }
				local braces = stmt_src:match("{(.-)}")
				if braces then
					for name in braces:gmatch("([%w_]+)") do
						if name ~= "as" and name ~= "type" then
							imported_names[#imported_names + 1] = name
						end
					end
				end

				-- import name from '...'
				local default_import = stmt_src:match("import%s+([%w_]+)%s+from")
				if default_import then
					imported_names[#imported_names + 1] = default_import
				end

				if #imported_names > 0 then
					imports[#imports + 1] = {
						source = import_path,
						names = imported_names,
					}
				end
			end
		end
	end

	-- Clean up internal fields
	for _, func in ipairs(functions) do
		func._node = nil
		func._start_row = nil
		func._start_col = nil
		func._end_row = nil
		func._end_col = nil
	end

	return functions, calls, imports
end

return M
