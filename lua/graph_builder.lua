local M = {}

--- Build the final CodeGraph from extracted data
--- @param all_functions table[] all FunctionNode entries
--- @param all_calls table[] all calls with caller_id, call_name, line, etc.
--- @param file_import_map table per-file import map
--- @param func_by_file_and_name table function lookup by "file:name"
--- @param all_external_names table global set of names imported from external packages anywhere
--- @param files string[] list of analyzed relative file paths
--- @param root_dir string project root directory
--- @return table CodeGraph { nodes, edges, files, root_dir }
function M.build(all_functions, all_calls, file_import_map, func_by_file_and_name, all_external_names, files, root_dir)
	-- Build lookup by ID
	local func_by_id = {}
	for _, func in ipairs(all_functions) do
		func_by_id[func.id] = func
	end

	-- Build lookup by name (for fallback resolution)
	local funcs_by_name = {}
	for _, func in ipairs(all_functions) do
		if not funcs_by_name[func.name] then
			funcs_by_name[func.name] = {}
		end
		local list = funcs_by_name[func.name]
		list[#list + 1] = func
	end

	-- Resolve calls to edges
	local edges = {}
	local edge_set = {}

	for _, call in ipairs(all_calls) do
		local caller = func_by_id[call.caller_id]
		if not caller then goto continue end

		local caller_file = caller.file_path
		local call_name = call.call_name
		local target_id = nil

		-- 1. Check imported names
		local imports = file_import_map[caller_file]
		if imports and imports[call_name] then
			local target_file = imports[call_name]
			local key = target_file .. ":" .. call_name
			local target = func_by_file_and_name[key]
			if target then
				target_id = target.id
			end
		end

		-- 2. Check same-file function
		if not target_id then
			local key = caller_file .. ":" .. call_name
			local target = func_by_file_and_name[key]
			if target and target.id ~= call.caller_id then
				target_id = target.id
			end
		end

		-- 3. Fallback: any function with that name
		--    Skip if the name is known to come from an external package (react, vue, lodash, etc.)
		if not target_id and funcs_by_name[call_name] and not all_external_names[call_name] then
			for _, candidate in ipairs(funcs_by_name[call_name]) do
				if candidate.id ~= call.caller_id then
					target_id = candidate.id
					break
				end
			end
		end

		if target_id then
			local edge_key = call.caller_id .. "|" .. target_id
			if not edge_set[edge_key] then
				edge_set[edge_key] = true
				edges[#edges + 1] = {
					source = call.caller_id,
					target = target_id,
					line = call.line,
					is_conditional = call.is_conditional,
					is_in_loop = call.is_in_loop,
					order = call.order,
				}
			end
		end

		::continue::
	end

	-- Clean nodes for serialization
	local clean_nodes = {}
	for _, func in ipairs(all_functions) do
		clean_nodes[#clean_nodes + 1] = {
			id = func.id,
			name = func.name,
			file_path = func.file_path,
			line = func.line,
			kind = func.kind,
			params = func.params,
			is_exported = func.is_exported,
			is_async = func.is_async,
		}
	end

	return {
		nodes = clean_nodes,
		edges = edges,
		files = files,
		root_dir = root_dir,
	}
end

return M
