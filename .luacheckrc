-- luacheck config: `luacheck .` from the repository's root
std = "lua54"
max_line_length = 120
exclude_files = {"tools/*", "dist/*", "build/*"}
files["mod/main.lua"] = {read_globals = {"vh"}, globals = {"vh.exports"}}
files["mod/config.lua"] = {std = "lua54"}
files["tests/**/*.lua"] = {globals = {"fake"}, read_globals = {"test", "eq", "ok", "fails"}}
