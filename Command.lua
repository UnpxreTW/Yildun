-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 斜線指令 /yildun。

local _, private = ...

---@class YildunCommand
local Command = {}
private.Command = Command

---@type table<string, fun(arguments: string[])>
local commandProbes = {}

---登記一個由 `/yildun probe <名稱>` 觸發的實測項目。
---
---Important: 會暫時改動遊戲設定的實測項目只能經這裡明示觸發，不可在登入時自動執行；
---改動前把原值記進 YildunScanDB、跑完即還原，殘留的原值在下次登入時先還原。原值只供還原，不寫進實測項目紀錄。
---Warning: 清空存檔（`/yildun scan clear`，或載入時紀錄格式版本不同）會連同尚未還原的原值一起清掉；加入這類項目時，清空前要先還原。
---@param name string 區分大小寫
---@param run fun(arguments: string[]) 參數為 `/yildun` 之後的文字以空白切開的各段，大小寫照使用者輸入；第一段是 probe、第二段是名稱
function Command.registerProbe(name, run)
	commandProbes[name] = run
end

local function sortedKeys(container)
	local keys = {}
	for key in pairs(container) do
		keys[#keys + 1] = key
	end
	table.sort(keys)
	return keys
end

local function printUsage()
	private.print("用法：")
	private.print("/yildun scan：重跑完整探測（實測項目紀錄保留）")
	private.print("/yildun scan status：印各階段狀態與各段大小")
	private.print("/yildun scan clear：中止探測並清空全部資料（含實測項目紀錄）")
	private.print("/yildun has <路徑>：印全域路徑的型別，例 C_AddOns.GetAddOnInfo")
	private.print("/yildun probe <名稱>：跑一個由指令觸發的實測項目")
end

local function phaseLine(phase)
	local parts = { phase.status, phase.frames .. " 個畫格" }
	if phase.elapsedMilliseconds then
		parts[#parts + 1] = string.format("%.1f 毫秒", phase.elapsedMilliseconds)
	end
	parts[#parts + 1] = phase.detail
	return phase.name .. "：" .. table.concat(parts, "、")
end

local function printStatus()
	local database = private.Store.database
	if not database.run then
		private.print("尚無探測紀錄。")
		return
	end
	local progress = database.complete and "完成" or "未完成"
	if private.Driver.isScanning() then
		progress = "進行中"
	end
	local buildKey = database.client and database.client.buildKey or private.Identify.UNKNOWN_BUILD_KEY
	private.print("build " .. buildKey .. "：" .. progress)
	for _, phase in ipairs(database.run.phases) do
		private.print(phaseLine(phase))
	end
	for _, name in ipairs(sortedKeys(database.sections)) do
		local section = database.sections[name]
		private.print(name .. "：" .. section.recordCount .. " 筆、" .. section.byteCount .. " 位元組")
	end
end

local function runScanCommand(option)
	if option == "" then
		if not private.Driver.startScan() then
			private.print("探測進行中，等完成後再試。")
		end
	elseif option == "status" then
		printStatus()
	elseif option == "clear" then
		private.Driver.stopScan()
		private.Store.clear()
		private.print("資料已清空。")
	else
		printUsage()
	end
end

local function printType(path)
	if not path then
		printUsage()
		return
	end
	private.print(path .. "：" .. type(private.lookupPath(path)))
end

local function runProbe(arguments)
	local run = commandProbes[arguments[2]]
	if run then
		run(arguments)
		return
	end
	local names = sortedKeys(commandProbes)
	if #names == 0 then
		private.print("目前沒有由指令觸發的實測項目。")
	else
		private.print("可用的實測項目：" .. table.concat(names, "、"))
	end
end

local function handle(message)
	if not private.Store.database then
		private.print("插件尚未載入完成。")
		return
	end
	local arguments = {}
	for word in string.gmatch(message, "%S+") do
		arguments[#arguments + 1] = word
	end
	local command = string.lower(arguments[1] or "")
	if command == "scan" then
		runScanCommand(string.lower(arguments[2] or ""))
	elseif command == "has" then
		printType(arguments[2])
	elseif command == "probe" then
		runProbe(arguments)
	else
		printUsage()
	end
end

SLASH_YILDUN1 = "/yildun"
SlashCmdList.YILDUN = handle
