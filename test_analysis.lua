#!/usr/bin/env luajit
-- Test the full analysis pipeline against the test project

-- Add lua/ to path
package.path = "./lua/?.lua;" .. package.path

local cjson = require("cjson")
local analyzer = require("analyzer")

local root = "./test-project"

print("=== Analyzing test project: " .. root .. " ===\n")

local ok, result = pcall(analyzer.analyze, root)
if not ok then
    print("ERROR: " .. tostring(result))
    os.exit(1)
end

-- Pretty-print summary
print("Files: " .. #result.files)
for _, f in ipairs(result.files) do
    print("  " .. f)
end

print("\nFunctions (" .. #result.nodes .. "):")
for _, node in ipairs(result.nodes) do
    print(string.format("  [%s] %s (%s:%d) %s%s",
        node.kind,
        node.name,
        node.file_path,
        node.line,
        node.is_exported and "exported " or "",
        node.is_async and "async" or ""
    ))
    if #node.params > 0 then
        print("    params: " .. table.concat(node.params, ", "))
    end
end

print("\nCall Edges (" .. #result.edges .. "):")
for _, edge in ipairs(result.edges) do
    print(string.format("  %s → %s (line %d, order %d%s%s)",
        edge.source,
        edge.target,
        edge.line,
        edge.order,
        edge.is_conditional and ", conditional" or "",
        edge.is_in_loop and ", in loop" or ""
    ))
end

-- Output full JSON
print("\n=== Full JSON ===")
print(cjson.encode(result))
