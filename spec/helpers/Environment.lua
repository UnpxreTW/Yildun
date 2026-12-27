-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 測試用的最小假遊戲環境：假框架（事件、OnUpdate）、假計時、假客戶端識別與插件清單。
-- 用法：local environment = dofile("spec/helpers/Environment.lua").new()；environment:install()；測完 environment:uninstall()。

---@class YildunTestEnvironment
---@field frames table[] 假框架，依建立順序
---@field printed string[] print 的輸出，一次一行
---@field clockMilliseconds number 假計時的目前值
---@field clockStepMilliseconds number 每次讀假計時推進的毫秒數
---@field unixTime number 假 time() 的目前值
---@field inCombat boolean 假 InCombatLockdown 的回傳
---@field buildInformation any[] 假 GetBuildInfo 的回傳
---@field addOns table[] 假插件清單
---@field saved table<string, table> install 前的全域原值
local Environment = {}
Environment.__index = Environment

-- 由假環境提供或清空、以及插件會建立的全域；install 時先存原值並清空，uninstall 時一律還原。
local MANAGED_GLOBALS = {
	"CreateFrame",
	"print",
	"time",
	"GetBuildInfo",
	"GetLocale",
	"GetCurrentRegion",
	"GetExpansionLevel",
	"IsTestBuild",
	"C_AddOns",
	"GetNumAddOns",
	"GetAddOnInfo",
	"IsAddOnLoaded",
	"debugprofilestop",
	"GetTimePreciseSec",
	"InCombatLockdown",
	"issecretvalue",
	"canaccessvalue",
	"SlashCmdList",
	"Yildun",
	"YildunScanDB",
	"SLASH_YILDUN1",
	"YildunStorageProbeLadder",
	"YildunStorageProbeSample",
}

local Frame = {}
Frame.__index = Frame

function Frame:RegisterEvent(event)
	self.events[event] = true
end

function Frame:UnregisterEvent(event)
	self.events[event] = nil
end

function Frame:SetScript(scriptName, handler)
	self.scripts[scriptName] = handler
end

function Frame:GetScript(scriptName)
	return self.scripts[scriptName]
end

---建立一個假環境；欄位可在 install 前後改寫以模擬不同客戶端。
---@return YildunTestEnvironment
function Environment.new()
	local environment = setmetatable({}, Environment)
	environment.frames = {}
	environment.printed = {}
	environment.clockMilliseconds = 0
	-- 每次呼叫假計時函式時推進的毫秒數。
	environment.clockStepMilliseconds = 1
	environment.unixTime = 1000
	environment.inCombat = false
	environment.buildInformation = { "12.0.7", "65000", "Dec 1 2026", 120007 }
	environment.addOns = {}
	environment.saved = {}
	return environment
end

---把假全域裝進 _G，原值先存起來。
function Environment:install()
	local environment = self
	for _, name in ipairs(MANAGED_GLOBALS) do
		self.saved[name] = { value = _G[name] }
		_G[name] = nil
	end
	_G.CreateFrame = function()
		local frame = setmetatable({ events = {}, scripts = {} }, Frame)
		environment.frames[#environment.frames + 1] = frame
		return frame
	end
	_G.print = function(...)
		local parts = {}
		for index = 1, select("#", ...) do
			local value = select(index, ...)
			parts[index] = tostring(value)
		end
		environment.printed[#environment.printed + 1] = table.concat(parts, " ")
	end
	_G.time = function()
		environment.unixTime = environment.unixTime + 1
		return environment.unixTime
	end
	_G.GetBuildInfo = function()
		return unpack(environment.buildInformation)
	end
	_G.GetLocale = function()
		return "zhTW"
	end
	_G.GetCurrentRegion = function()
		return 4
	end
	_G.GetExpansionLevel = function()
		return 11
	end
	_G.IsTestBuild = function()
		return false
	end
	_G.C_AddOns = {}
	_G.C_AddOns.GetNumAddOns = function()
		return #environment.addOns
	end
	_G.C_AddOns.GetAddOnInfo = function(nameOrIndex)
		local addOn = environment:findAddOn(nameOrIndex)
		if not addOn then
			return nil
		end
		return addOn.name, addOn.name, "NOTES", true, "INSECURE", "INSECURE", false
	end
	_G.C_AddOns.IsAddOnLoaded = function(nameOrIndex)
		local addOn = environment:findAddOn(nameOrIndex)
		return addOn ~= nil and addOn.loaded, addOn ~= nil and addOn.loaded
	end
	_G.debugprofilestop = function()
		environment.clockMilliseconds = environment.clockMilliseconds + environment.clockStepMilliseconds
		return environment.clockMilliseconds
	end
	_G.InCombatLockdown = function()
		return environment.inCombat
	end
	_G.SlashCmdList = {}
end

---還原 install 前的全域。
function Environment:uninstall()
	for _, name in ipairs(MANAGED_GLOBALS) do
		_G[name] = self.saved[name].value
	end
end

---依名稱或序號找假插件。
---@param nameOrIndex string|integer
---@return table|nil
function Environment:findAddOn(nameOrIndex)
	if type(nameOrIndex) == "number" then
		return self.addOns[nameOrIndex]
	end
	for _, addOn in ipairs(self.addOns) do
		if addOn.name == nameOrIndex then
			return addOn
		end
	end
	return nil
end

---登記一支假插件到插件清單。
---@param name string
---@param loaded boolean
function Environment:addAddOn(name, loaded)
	self.addOns[#self.addOns + 1] = { name = name, loaded = loaded }
end

---讀 toc 的檔案清單，依序以 (插件名, 命名空間) 執行；回傳命名空間。
---@param tocPath string
---@param addonName string
---@param excludedPrefix? string 不執行 toc 內以此開頭的檔，例 `Scan/`
---@return table namespace
function Environment:loadAddOn(tocPath, addonName, excludedPrefix)
	local directory = string.match(tocPath, "^(.*)/[^/]*$")
	local namespace = {}
	for rawLine in io.lines(tocPath) do
		local line = string.match(rawLine, "^%s*(.-)%s*$")
		local isExcluded = excludedPrefix ~= nil and string.sub(line, 1, #excludedPrefix) == excludedPrefix
		if line ~= "" and string.sub(line, 1, 1) ~= "#" and not isExcluded then
			local path = directory and directory .. "/" .. line or line
			local chunk = assert(loadfile(path))
			chunk(addonName, namespace)
		end
	end
	return namespace
end

---對所有登記了該事件的框架觸發事件。
---@param event string
---@param ... any 事件參數
function Environment:fire(event, ...)
	for _, frame in ipairs(self.frames) do
		local handler = frame.scripts.OnEvent
		if frame.events[event] and handler then
			handler(frame, event, ...)
		end
	end
end

---推進一個畫格：對所有設了 OnUpdate 的框架呼叫一次。
---@param elapsedSeconds number
function Environment:update(elapsedSeconds)
	for _, frame in ipairs(self.frames) do
		local handler = frame.scripts.OnUpdate
		if handler then
			handler(frame, elapsedSeconds)
		end
	end
end

---推進畫格直到條件成立或達到上限；回傳推進的畫格數。
---@param condition fun(): boolean
---@param maximumFrames integer
---@param elapsedSeconds? number 每畫格的秒數，預設 0.016
---@return integer
function Environment:updateUntil(condition, maximumFrames, elapsedSeconds)
	local frameCount = 0
	while not condition() and frameCount < maximumFrames do
		self:update(elapsedSeconds or 0.016)
		frameCount = frameCount + 1
	end
	return frameCount
end

---最後一行印出的訊息。
---@return string|nil
function Environment:lastPrinted()
	return self.printed[#self.printed]
end

return Environment
