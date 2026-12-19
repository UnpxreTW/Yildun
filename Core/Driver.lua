-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 事件框架與分批驅動：把探測拆成階段與工作單位，每個畫格只用固定的時間預算，進入戰鬥即暫停。

local _, private = ...

---@class YildunDriver
local Driver = {}
private.Driver = Driver

---每畫格的時間預算（毫秒）。
Driver.FRAME_BUDGET_MILLISECONDS = 4
---客戶端沒有任何毫秒計時函式時，每畫格執行的工作單位數。
Driver.UNITS_PER_FRAME_WITHOUT_CLOCK = 300
---進入世界後等幾秒才自動探測。
Driver.AUTO_SCAN_DELAY_SECONDS = 5

---@class YildunPhase
---@field name string
---@field buildUnits fun(): function[] 探測開始時才建出工作單位

---@type YildunPhase[]
local phases = {}
---@type table<string, function[]>
local handlers = {}
local frame = CreateFrame("Frame")
-- 自動探測的倒數秒數；nil＝沒有在倒數。
local autoScanCountdownSeconds = nil
-- 進行中的探測；nil＝沒有在跑。
local state = nil

---登記一個階段；階段依登記順序執行，最後固定接一個收尾階段。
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
		handlers[event] = {}
		frame:RegisterEvent(event)
	end
	local list = handlers[event]
	list[#list + 1] = handler
end

---選出毫秒計時函式。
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

local function endPhase(status, message)
	local phaseStatus = {}
	phaseStatus.name = state.phase.name
	phaseStatus.status = status
	if message ~= nil then
		phaseStatus.detail = private.Encode.errorText(message)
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

---執行下一個工作單位；回傳 true 表示整趟探測已結束。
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

local function onUpdate(_, elapsedSeconds)
	if autoScanCountdownSeconds then
		autoScanCountdownSeconds = autoScanCountdownSeconds - elapsedSeconds
		if autoScanCountdownSeconds <= 0 then
			autoScanCountdownSeconds = nil
			if isInCombat() then
				-- 戰鬥中不開始，等戰鬥結束後的下一輪倒數。
				autoScanCountdownSeconds = Driver.AUTO_SCAN_DELAY_SECONDS
			elseif not state and not private.Store.isCompleteForBuild(private.Identify.buildKey()) then
				Driver.startScan()
			end
		end
	end
	if state then
		step()
	end
	if not autoScanCountdownSeconds and not state then
		frame:SetScript("OnUpdate", nil)
	end
end

---開始一趟完整探測：清掉舊的探測段（實測項目紀錄保留），之後逐畫格推進。
---@return boolean started 已有探測在跑時回 false
function Driver.startScan()
	if state then
		return false
	end
	local database = private.Store.database
	if not database then
		return false
	end
	-- 手動開始時取消自動探測的倒數，免得倒數到期後再跑一趟。
	autoScanCountdownSeconds = nil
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

---中止進行中的探測；資料保持未完成狀態。
function Driver.stopScan()
	state = nil
	autoScanCountdownSeconds = nil
end

local function scheduleAutoScan()
	if state or autoScanCountdownSeconds then
		return
	end
	if private.Store.isCompleteForBuild(private.Identify.buildKey()) then
		return
	end
	autoScanCountdownSeconds = Driver.AUTO_SCAN_DELAY_SECONDS
	frame:SetScript("OnUpdate", onUpdate)
end

Driver.registerHandler("ADDON_LOADED", function(loadedName)
	if loadedName ~= private.addonName then
		return
	end
	YildunScanDB = private.Store.attach(YildunScanDB)
	-- 先留下事件抵達當下的階段，供之後登記的處理函式（載入實測項目）讀取。
	private.stageAtEvent = private.loadStage
	private.loadStage = "addonLoaded"
end)

Driver.registerHandler("PLAYER_LOGIN", function()
	private.stageAtEvent = private.loadStage
	private.loadStage = "login"
end)

Driver.registerHandler("PLAYER_ENTERING_WORLD", function()
	if private.Store.database then
		scheduleAutoScan()
	end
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
