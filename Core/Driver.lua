-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 事件框架與分批驅動：把探測拆成階段與工作單位，每個畫格用完預算（時間，或沒有計時函式時的步數）就讓出，戰鬥中暫停。

local _, private = ...

---@class YildunDriver
local Driver = {}
private.Driver = Driver

---每畫格的時間預算（毫秒）。
Driver.FRAME_BUDGET_MILLISECONDS = 4
---客戶端沒有可用的計時函式時，每畫格執行的步數；建出工作單位、執行一個工作單位、結束階段各算一步。
Driver.UNITS_PER_FRAME_WITHOUT_CLOCK = 300
---進入世界後等幾秒才自動探測。
Driver.AUTO_SCAN_DELAY_SECONDS = 5

---@class YildunPhase
---@field name string
---@field buildUnits fun(): function[] 輪到該階段時才呼叫，建出工作單位

---@type YildunPhase[]
local phases = {}
---@type table<string, function[]>
local handlers = {}
local frame = CreateFrame("Frame")
-- 進行中的探測；nil＝沒有在跑。
local state = nil
-- 自動探測倒數剩餘的秒數；nil＝沒有在倒數。
local autoScanCountdownSeconds = nil
-- 這次載入後是否已開始或中止過探測；是的話不再自動探測，免得每次換地圖都重跑。
local hasScanBeenRequested = false

---登記一個階段；階段依登記順序執行，整趟結束時固定補記一筆 finalize。
---@param name string
---@param buildUnits fun(): function[]
function Driver.registerPhase(name, buildUnits)
	local phase = {}
	phase.name = name
	phase.buildUnits = buildUnits
	phases[#phases + 1] = phase
end

---登記一個事件處理函式；同一事件的處理函式依登記順序呼叫，參數不含事件名。
---@param event string
---@param handler function
function Driver.registerHandler(event, handler)
	if not handlers[event] then
		-- 先登記再建清單：登記拋錯時不留下空清單，之後重試才會再登記一次。
		frame:RegisterEvent(event)
		handlers[event] = {}
	end
	local list = handlers[event]
	list[#list + 1] = handler
end

---選出毫秒計時函式。
---
---Note: 其他插件呼叫 `debugprofilestart` 會重設 `debugprofilestop` 的起點，跨畫格的耗時可能因此失真；單一畫格內的預算判斷不受影響。
---@return (fun(): number)|nil clock
---@return string source "debugprofilestop"、"GetTimePreciseSec" 或 "unitCount"
function Driver.resolveClock()
	local profileStop = private.lookup("debugprofilestop")
	if type(profileStop) == "function" then
		return profileStop, "debugprofilestop"
	end
	local preciseSeconds = private.lookup("GetTimePreciseSec")
	if type(preciseSeconds) == "function" then
		local function clock()
			return preciseSeconds() * 1000
		end
		return clock, "GetTimePreciseSec"
	end
	return nil, "unitCount"
end

local function isInCombat()
	local inCombatLockdown = private.lookup("InCombatLockdown")
	if type(inCombatLockdown) ~= "function" then
		return false
	end
	-- pcall：判斷失敗時當作不在戰鬥中，不讓探測卡死。
	local succeeded, inCombat = pcall(inCombatLockdown)
	return succeeded and inCombat == true
end

---目前是否有探測在跑。
---@return boolean
function Driver.isScanning()
	return state ~= nil
end

local function elapsedSince(startedAt)
	if state.clock and startedAt then
		return state.clock() - startedAt
	end
	return nil
end

local function failureDetail(message)
	-- pcall：錯誤物件轉成文字時可能拋錯，失敗時改記型別名，讓階段照常結束。
	local succeeded, text = pcall(private.Encode.errorText, message)
	if succeeded then
		return text
	end
	return type(message)
end

local function endPhase(status, message)
	local phaseStatus = {}
	phaseStatus.name = state.phase.name
	phaseStatus.status = status
	-- 不直接與 nil 比較：受限的值可能在比較時拋錯。
	if type(message) ~= "nil" then
		phaseStatus.detail = failureDetail(message)
	end
	phaseStatus.elapsedMilliseconds = elapsedSince(state.phaseStartedAt)
	phaseStatus.frames = state.frames - state.phaseStartFrame + 1
	local runInformation = private.Store.database.run
	runInformation.phases[#runInformation.phases + 1] = phaseStatus
	state.phaseIndex = state.phaseIndex + 1
	state.phase = nil
	state.units = nil
end

local function beginPhase(phase)
	state.phase = phase
	state.phaseStartedAt = state.clock and state.clock()
	state.phaseStartFrame = state.frames
	state.unitIndex = 1
	-- pcall：一個階段建不出工作單位只算該階段失敗，後面的階段照跑。
	local succeeded, units = pcall(phase.buildUnits)
	if not succeeded then
		endPhase("failed", units)
	elseif type(units) ~= "table" then
		endPhase("failed", "buildUnits did not return a table")
	else
		state.units = units
	end
end

local function finishScan()
	local database = private.Store.database
	local runInformation = database.run
	local phaseStatus = {}
	phaseStatus.name = "finalize"
	phaseStatus.status = "done"
	phaseStatus.frames = 1
	runInformation.phases[#runInformation.phases + 1] = phaseStatus
	runInformation.finishedAt = private.now()
	runInformation.frames = state.frames
	runInformation.elapsedMilliseconds = elapsedSince(state.startedAt)
	database.complete = true
	state = nil
	local sectionCount = 0
	local byteCount = 0
	for _, section in pairs(database.sections) do
		sectionCount = sectionCount + 1
		byteCount = byteCount + section.byteCount
	end
	local summary = sectionCount .. " 段、" .. byteCount .. " 位元組、" .. runInformation.frames .. " 個畫格"
	private.print("探測完成（" .. summary .. "），可以登出了。")
end

---推進一步：建出階段的工作單位、執行一個工作單位、結束階段或收尾；回傳 true 表示整趟探測已結束。
local function runNextUnit()
	if not state.phase then
		local phase = phases[state.phaseIndex]
		if not phase then
			finishScan()
			return true
		end
		beginPhase(phase)
		return false
	end
	local unit = state.units[state.unitIndex]
	if not unit then
		endPhase("done")
		return false
	end
	state.unitIndex = state.unitIndex + 1
	-- pcall：一個工作單位失敗只算該階段失敗，後面的階段照跑。
	local succeeded, message = pcall(unit)
	if not succeeded then
		endPhase("failed", message)
	end
	return false
end

local function step()
	if isInCombat() then
		return
	end
	state.frames = state.frames + 1
	local clock = state.clock
	local frameStartedAt = clock and clock()
	local unitCount = 0
	while true do
		if runNextUnit() then
			return
		end
		unitCount = unitCount + 1
		if clock then
			if clock() - frameStartedAt >= Driver.FRAME_BUDGET_MILLISECONDS then
				return
			end
		elseif unitCount >= Driver.UNITS_PER_FRAME_WITHOUT_CLOCK then
			return
		end
	end
end

local function advanceAutoScanCountdown(elapsedSeconds)
	autoScanCountdownSeconds = autoScanCountdownSeconds - elapsedSeconds
	if autoScanCountdownSeconds > 0 then
		return
	end
	if isInCombat() then
		-- 戰鬥中不開始，重新倒數。
		autoScanCountdownSeconds = Driver.AUTO_SCAN_DELAY_SECONDS
		return
	end
	Driver.startScan()
end

local function onUpdate(_, elapsedSeconds)
	if autoScanCountdownSeconds then
		advanceAutoScanCountdown(elapsedSeconds)
	end
	if state then
		step()
	end
	if not state and not autoScanCountdownSeconds then
		frame:SetScript("OnUpdate", nil)
	end
end

---開始一趟完整探測：清掉舊的探測結果（實測項目紀錄保留），之後逐畫格推進；自動探測的倒數一併取消。
---@return boolean started 已有探測在跑、或資料表尚未接上時回 false
function Driver.startScan()
	if state then
		return false
	end
	local database = private.Store.database
	if not database then
		return false
	end
	autoScanCountdownSeconds = nil
	hasScanBeenRequested = true
	private.Store.resetScan()
	local clock, clockSource = Driver.resolveClock()
	local runInformation = {}
	runInformation.startedAt = private.now()
	runInformation.phases = {}
	runInformation.ownGlobals = private.OWN_GLOBALS
	runInformation.budget = {}
	runInformation.budget.clockSource = clockSource
	runInformation.budget.frameBudgetMilliseconds = Driver.FRAME_BUDGET_MILLISECONDS
	runInformation.budget.unitsPerFrameWithoutClock = Driver.UNITS_PER_FRAME_WITHOUT_CLOCK
	runInformation.budget.hasDebugProfileStop = type(private.lookup("debugprofilestop")) == "function"
	runInformation.budget.hasGetTimePreciseSec = type(private.lookup("GetTimePreciseSec")) == "function"
	database.run = runInformation
	state = {}
	state.clock = clock
	state.startedAt = clock and clock()
	state.frames = 0
	state.phaseIndex = 1
	frame:SetScript("OnUpdate", onUpdate)
	private.print("探測開始，期間可能短暫卡頓。")
	return true
end

---中止進行中的探測，資料保持未完成狀態；自動探測的倒數一併取消，重新載入前不再自動探測。
---
---Important: 只能在工作單位以外呼叫（例：斜線指令）；工作單位要中止自己的階段時直接拋錯。
---Important: 探測中要呼叫 `Store.clear` 時必須先呼叫本函式，否則進行中的探測會找不到自己的執行紀錄。
function Driver.stopScan()
	state = nil
	autoScanCountdownSeconds = nil
	hasScanBeenRequested = true
end

local function isCurrentBuildScanned()
	local buildKey = private.Identify.buildKey()
	-- 讀不到版本時無法確認存檔來自同一個 build，當作尚未探測。
	return buildKey ~= private.Identify.UNKNOWN_BUILD_KEY and private.Store.isCompleteForBuild(buildKey)
end

Driver.registerHandler("ADDON_LOADED", function(loadedName)
	if loadedName ~= private.addonName then
		return
	end
	YildunScanDB = private.Store.attach(YildunScanDB)
	-- 先留下事件抵達當下的階段，供之後登記的處理函式（載入實測項目）讀取。
	private.stageAtEvent = private.loadStage
	-- PLAYER_LOGIN 若已先到，維持較晚的階段，不退回。
	if private.loadStage ~= "login" then
		private.loadStage = "addonLoaded"
	end
end)

Driver.registerHandler("PLAYER_LOGIN", function()
	private.stageAtEvent = private.loadStage
	private.loadStage = "login"
end)

Driver.registerHandler("PLAYER_ENTERING_WORLD", function()
	if hasScanBeenRequested or autoScanCountdownSeconds or isCurrentBuildScanned() then
		return
	end
	autoScanCountdownSeconds = Driver.AUTO_SCAN_DELAY_SECONDS
	frame:SetScript("OnUpdate", onUpdate)
end)

frame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event]
	if not list then
		return
	end
	for _, handler in ipairs(list) do
		handler(...)
	end
end)
