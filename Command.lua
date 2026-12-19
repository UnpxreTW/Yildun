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
---Important: 會暫時改動遊戲設定的實測項目只能經這裡明示觸發（登入時自動跑的那一輪不碰設定）；
---改動前把原值記進 YildunScanDB、跑完即還原，殘留的原值在下次登入時先還原。
---@param name string
---@param run fun(arguments: string[])
function Command.registerProbe(name, run)
	commandProbes[name] = run
end

local function printUsage()
	private.print("用法：")
	private.print("/yildun scan：重跑完整探測（實測項目紀錄保留）")
	private.print("/yildun scan status：印各階段狀態與各段大小")
	private.print("/yildun scan clear：清空探測資料")
	private.print("/yildun has <路徑>：印某個全域路徑的型別，例 C_AddOns.GetAddOnInfo")
	private.print("/yildun probe <名稱>：跑一個指令觸發的實測項目")
end

---印目前的探測狀態。
function Command.printStatus()
	local database = private.Store.database
	local runInformation = database and database.run
	if not runInformation then
		private.print("尚無探測紀錄。")
		return
	end
	local client = database.client
	local buildKey = client and client.buildKey or "unknown"
	local completeText = database.complete and "完成" or "未完成"
	if private.Driver.isScanning() then
		completeText = "進行中"
	end
	private.print("build " .. buildKey .. "：" .. completeText)
	for _, phase in ipairs(runInformation.phases) do
		local line = phase.name .. "：" .. phase.status .. "、" .. phase.frames .. " 個畫格"
		if phase.elapsedMilliseconds then
			line = line .. "、" .. string.format("%.1f", phase.elapsedMilliseconds) .. " 毫秒"
		end
		if phase.detail then
			line = line .. "、" .. phase.detail
		end
		private.print(line)
	end
	local names = {}
	for name in pairs(database.sections) do
		names[#names + 1] = name
	end
	table.sort(names)
	for _, name in ipairs(names) do
		local section = database.sections[name]
		private.print(name .. "：" .. section.recordCount .. " 筆、" .. section.byteCount .. " 位元組")
	end
end

---印某個全域路徑在這個客戶端的型別。
---@param path string|nil
function Command.printType(path)
	if not path or path == "" then
		printUsage()
		return
	end
	private.print(path .. "：" .. type(private.lookupPath(path)))
end

local function runProbe(arguments)
	local name = arguments[2]
	local probe = name and commandProbes[name]
	if not probe then
		local names = {}
		for probeName in pairs(commandProbes) do
			names[#names + 1] = probeName
		end
		table.sort(names)
		if #names == 0 then
			private.print("目前沒有指令觸發的實測項目。")
		else
			private.print("可用的實測項目：" .. table.concat(names, "、"))
		end
		return
	end
	probe(arguments)
end

local function runScanCommand(option)
	if option == "" then
		if not private.Driver.startScan() then
			private.print("探測進行中，等完成後再試。")
		end
	elseif option == "status" then
		Command.printStatus()
	elseif option == "clear" then
		private.Driver.stopScan()
		private.Store.clear()
		private.print("探測資料已清空。")
	else
		printUsage()
	end
end

---處理一行斜線指令的參數。
---@param message string|nil
function Command.handle(message)
	if not private.Store.database then
		private.print("插件尚未載入完成。")
		return
	end
	local arguments = {}
	for word in string.gmatch(message or "", "%S+") do
		arguments[#arguments + 1] = word
	end
	local command = string.lower(arguments[1] or "")
	if command == "scan" then
		runScanCommand(string.lower(arguments[2] or ""))
	elseif command == "has" then
		Command.printType(arguments[2])
	elseif command == "probe" then
		runProbe(arguments)
	else
		printUsage()
	end
end

local slashCommands = private.lookup("SlashCmdList")
if type(slashCommands) == "table" then
	SLASH_YILDUN1 = "/yildun"
	slashCommands.YILDUN = Command.handle
end
