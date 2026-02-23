# obsidian-code

Desktop app that analyzes JS/TS codebases and visualizes function call graphs interactively. Pure Lua with LÖVE2D for GUI. **NO Rust, NO React, NO JavaScript frontend.**

## Tech Stack

| Layer | Tech |
|-------|------|
| Runtime | LuaJIT |
| Desktop GUI | LÖVE2D (love2d) |
| AST parsing | ltreesitter (tree-sitter Lua bindings) |
| File system | luafilesystem (lfs) |
| JSON | lua-cjson |
| Graph rendering | LÖVE2D Canvas (custom force simulation in Lua) |

## How to Build & Run

```bash
# Run GUI
cd /home/naseer/projects/obsidian-code && love .

# Run CLI (JSON output, no GUI)
luajit main.lua --cli <project-path>
```

## Project Structure

```
main.lua                          # Entry point (CLI + GUI modes, LÖVE2D callbacks)
conf.lua                          # LÖVE2D window config (1280x800, resizable)
lua/
  analyzer.lua                    # Orchestrator: scan → parse → extract → resolve → build graph
  extractor.lua                   # Tree-sitter queries: extract functions + calls from AST
  resolver.lua                    # Resolve imports, map calls to definitions
  graph_builder.lua               # Assemble CodeGraph (nodes + edges) from extracted data
  file_scanner.lua                # Walk dirs, respect .gitignore, find JS/TS files
  parser.lua                      # ltreesitter setup, load grammars
  queries/
    javascript.scm                # Tree-sitter queries for JS
    typescript.scm                # Tree-sitter queries for TS
  ui/
    colors.lua                    # Catppuccin Mocha color palette
    force.lua                     # Force-directed graph simulation (pure Lua)
    graph_view.lua                # Network graph rendering (LÖVE2D canvas)
    flow_view.lua                 # Linear execution flow view
    toolbar.lua                   # Path input, analyze button, view toggle
    sidebar.lua                   # File tree + function list with scrollbar
tree-sitter/
  javascript.so, typescript.so, tsx.so   # Pre-compiled parser shared libs
```

## Architecture

```
LÖVE2D Window (native, cross-platform)
  ├─ Graph View (force-directed layout on LÖVE2D canvas)
  ├─ Flow View (callee/caller list)
  ├─ Sidebar (file tree + functions, scrollable)
  └─ Toolbar (path input, analyze, view toggle)
         │
LuaJIT Backend
  ├─ LÖVE2D (window, input, rendering)
  ├─ ltreesitter (tree-sitter AST parsing)
  ├─ lfs (directory walking)
  └─ lua-cjson (JSON encode/decode for CLI output)
```

## ltreesitter API

```lua
local parser = ltreesitter.load("tree-sitter/javascript.so", "javascript")
local tree = parser:parse_string(source_code)
local query = parser:query(scm_string)
for match in query:match(tree:root()) do
  -- match.captures is a table of {name = node} pairs
end
```

- `ltreesitter.load(so_path, lang_name)` returns parser directly (NOT a language object)
- Nodes do NOT have `parent()` — use byte-range matching instead
- `query:match(node)` returns iterator, each match has `.captures` table

## Graph Data Model

```lua
-- FunctionNode
{ id = "src/auth.ts:login:42", name = "login", file_path = "src/auth.ts",
  line = 42, kind = "function", params = {"username","password"},
  is_exported = true, is_async = true }

-- CallEdge
{ source = "src/auth.ts:login:42", target = "src/api.ts:fetchUser:10",
  line = 45, is_conditional = false, is_in_loop = false, order = 1 }

-- CodeGraph
{ nodes = {...}, edges = {...}, files = {...}, root_dir = "/path" }
```

## External Package Filtering

- `file_scanner.lua`: `node_modules` in SKIP_DIRS — never scanned
- `resolver.lua`: non-relative imports collected into `all_external_names` global set
- `graph_builder.lua`: fallback match-by-name blocked for names in `all_external_names`

## Important Notes

### stdout buffering
LuaJIT `print()` output is lost when process is killed by timeout. Use `io.stderr:write()` for logging.

## Current State (2026-02-24)

### Working
- Full analysis pipeline (CLI: 29 nodes, 12 edges on self-analysis)
- LÖVE2D GUI launches with `love .`
- Network graph: force layout, hover, click-to-select, pan, zoom, drag
- Sidebar: file tree with expandable function lists, scrollbar, mouse scroll
- Toolbar: path input, analyze button, network/flow view toggle
- External package functions filtered from graph

### Future Work
- Upstream flow view ("what calls this function")
- File-level clustering in network graph
- Real-time file watching (re-analyze on save)
- Export graph as SVG/PNG
- Python/Go support (add tree-sitter grammars + queries)
- Luapak packaging into single executable
