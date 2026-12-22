-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- toc 檢查：必要欄位都在、列出的檔都存在、toc 所在目錄內的 Lua 原始檔都列在 toc 內。
-- 用法：git ls-files -- '*.lua' | lua tools/CheckTOC.lua <toc 路徑> [不列入檢查的路徑前綴 ...]
-- 標準輸入是以 repo 根為起點的 Lua 檔路徑，一行一個；路徑前綴同樣以 repo 根為起點。

local REQUIRED_FIELDS = { "Interface", "Title" }
local BACKSLASH = string.char(92)

local tocPath = arg[1]
if not tocPath then
	print("用法：lua tools/CheckTOC.lua <toc 路徑> [不列入檢查的路徑前綴 ...]")
	os.exit(64)
end
local excludedPrefixes = {}
for index = 2, #arg do
	excludedPrefixes[#excludedPrefixes + 1] = arg[index]
end

local directory = string.match(tocPath, "^(.*)/[^/]*$")
local errors = {}
local fields = {}
local listed = {}
local listedCount = 0

local tocFile = io.open(tocPath, "r")
if not tocFile then
	print("找不到 toc：" .. tocPath)
	os.exit(1)
end
for rawLine in tocFile:lines() do
	local line = string.match(rawLine, "^%s*(.-)%s*$")
	local field = string.match(line, "^##%s*([%w%-_]+)%s*:")
	if field then
		fields[field] = true
	elseif line ~= "" and string.sub(line, 1, 1) ~= "#" then
		local path = string.gsub(line, BACKSLASH, "/")
		listed[path] = true
		listedCount = listedCount + 1
		local fullPath = directory and directory .. "/" .. path or path
		local file = io.open(fullPath, "r")
		if file then
			file:close()
		else
			errors[#errors + 1] = "toc 列出的檔不存在：" .. fullPath
		end
	end
end
tocFile:close()

for _, field in ipairs(REQUIRED_FIELDS) do
	if not fields[field] then
		errors[#errors + 1] = "toc 缺少欄位：## " .. field
	end
end

local function isExcluded(path)
	for _, prefix in ipairs(excludedPrefixes) do
		if string.sub(path, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local scope = directory and directory .. "/" or ""
for path in io.lines() do
	if path ~= "" and string.sub(path, 1, #scope) == scope and not isExcluded(path) then
		local relativePath = string.sub(path, #scope + 1)
		if not listed[relativePath] then
			errors[#errors + 1] = "Lua 檔未列在 toc 內：" .. path
		end
	end
end

for _, message in ipairs(errors) do
	print(message)
end
print(tocPath .. "：列出 " .. listedCount .. " 個檔，" .. #errors .. " 個問題。")
if #errors > 0 then
	os.exit(1)
end
