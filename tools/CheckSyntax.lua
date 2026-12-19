-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 語法檢查：從標準輸入逐行讀 Lua 檔路徑，逐一編譯（不執行），有任何一檔編譯失敗即以代碼 1 結束。
-- 用法：git ls-files -- '*.lua' | lua tools/CheckSyntax.lua

local failureCount = 0
local fileCount = 0
for path in io.lines() do
	if path ~= "" then
		fileCount = fileCount + 1
		local chunk, message = loadfile(path)
		if not chunk then
			failureCount = failureCount + 1
			print("語法錯誤：" .. tostring(message))
		end
	end
end
print("已檢查 " .. fileCount .. " 個檔，" .. failureCount .. " 個有語法錯誤。")
if failureCount > 0 or fileCount == 0 then
	os.exit(1)
end
