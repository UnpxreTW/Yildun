-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

local Environment = dofile("spec/helpers/Environment.lua")

local function isComplete()
	return YildunScanDB ~= nil and YildunScanDB.complete == true
end

local function phaseNames(database)
	local names = {}
	for index, phase in ipairs(database.run.phases) do
		names[index] = phase.name .. ":" .. phase.status
	end
	return table.concat(names, ",")
end

describe("Driver", function()
	local environment
	local namespace
	local Driver

	---登記一個階段，內含指定個數的工作單位；回傳計數表，executed 為已執行的個數。
	local function registerCountingPhase(name, unitCount)
		local counter = { executed = 0 }
		Driver.registerPhase(name, function()
			local units = {}
			for index = 1, unitCount do
				units[index] = function()
					counter.executed = counter.executed + 1
				end
			end
			return units
		end)
		return counter
	end

	local function updateFrames(frameCount)
		for _ = 1, frameCount do
			environment:update(0.016)
		end
	end

	before_each(function()
		environment = Environment.new()
		environment:install()
		environment:addAddOn("Yildun", true)
		environment:addAddOn("SomeOtherAddOn", false)
		-- 不載入 Scan/ 的探測階段：這裡的階段清單、步數與畫格數只由各測試自己登記的階段決定。
		namespace = environment:loadAddOn("Yildun.toc", "Yildun", "Scan/")
		Driver = namespace.Driver
	end)

	after_each(function()
		environment:uninstall()
	end)

	describe("事件", function()
		it("載入階段依序推進，並留下事件抵達當下的階段", function()
			assert.are.equal("files", Yildun.API.GetLoadStage())
			environment:fire("ADDON_LOADED", "Yildun")
			assert.are.equal("addonLoaded", Yildun.API.GetLoadStage())
			assert.are.equal("files", namespace.stageAtEvent)
			environment:fire("PLAYER_LOGIN")
			assert.are.equal("login", Yildun.API.GetLoadStage())
			assert.are.equal("addonLoaded", namespace.stageAtEvent)
		end)

		it("PLAYER_LOGIN 先到時，之後的 ADDON_LOADED 不把載入階段退回", function()
			environment:fire("PLAYER_LOGIN")
			assert.are.equal("login", Yildun.API.GetLoadStage())
			assert.are.equal("files", namespace.stageAtEvent)
			environment:fire("ADDON_LOADED", "Yildun")
			assert.are.equal("login", Yildun.API.GetLoadStage())
			assert.are.equal("login", namespace.stageAtEvent)
			assert.are.equal(YildunScanDB, namespace.Store.database)
			assert.is_table(YildunScanDB)
		end)

		it("自己的 ADDON_LOADED 接上存檔的資料表", function()
			local saved = { formatVersion = namespace.FORMAT_VERSION, probes = { kept = {} } }
			_G.YildunScanDB = saved
			environment:fire("ADDON_LOADED", "Yildun")
			assert.are.equal(saved, YildunScanDB)
			assert.are.equal(saved, namespace.Store.database)
			assert.is_table(saved.probes.kept)
		end)

		it("其他插件的 ADDON_LOADED 不會接上資料表", function()
			environment:fire("ADDON_LOADED", "SomeOtherAddOn")
			assert.is_nil(YildunScanDB)
			assert.is_nil(namespace.Store.database)
			assert.are.equal("files", Yildun.API.GetLoadStage())
		end)

		it("同一事件的處理函式依登記順序呼叫，參數不含事件名", function()
			local calls = {}
			Driver.registerHandler("SOME_EVENT", function(first, second)
				calls[#calls + 1] = "1:" .. first .. second
			end)
			Driver.registerHandler("SOME_EVENT", function(first, second)
				calls[#calls + 1] = "2:" .. first .. second
			end)
			environment:fire("SOME_EVENT", "a", "b")
			assert.are.same({ "1:ab", "2:ab" }, calls)
		end)

		it("事件登記拋錯後，再登記同一事件會重試", function()
			local frame = environment.frames[1]
			local received = 0
			local function handler()
				received = received + 1
			end
			frame.RegisterEvent = function()
				error("不支援的事件")
			end
			-- pcall：預期登記會拋錯，接住後才能測重試。
			assert.is_false(pcall(Driver.registerHandler, "SOME_EVENT", handler))
			frame.RegisterEvent = nil
			Driver.registerHandler("SOME_EVENT", handler)
			environment:fire("SOME_EVENT")
			assert.are.equal(1, received)
		end)
	end)

	describe("分批", function()
		it("每畫格用完時間預算就停", function()
			local counter = registerCountingPhase("bulk", 10)
			-- 每次讀計時都推進 5 毫秒，超過 4 毫秒的預算，所以每畫格只做一步；第一步用來建出工作單位。
			environment.clockStepMilliseconds = 5
			environment:fire("ADDON_LOADED", "Yildun")
			Driver.startScan()
			updateFrames(1)
			assert.are.equal(0, counter.executed)
			updateFrames(3)
			assert.are.equal(3, counter.executed)
		end)

		it("沒有 debugprofilestop 時改用 GetTimePreciseSec，秒換算成毫秒", function()
			_G.debugprofilestop = nil
			_G.GetTimePreciseSec = function()
				environment.clockMilliseconds = environment.clockMilliseconds + 5
				return environment.clockMilliseconds / 1000
			end
			local counter = registerCountingPhase("bulk", 10)
			environment:fire("ADDON_LOADED", "Yildun")
			Driver.startScan()
			assert.are.equal("GetTimePreciseSec", YildunScanDB.run.budget.clockSource)
			assert.is_false(YildunScanDB.run.budget.hasDebugProfileStop)
			assert.is_true(YildunScanDB.run.budget.hasGetTimePreciseSec)
			updateFrames(4)
			assert.are.equal(3, counter.executed)
		end)

		it("沒有計時函式時每畫格做 300 步，不記耗時", function()
			_G.debugprofilestop = nil
			local counter = registerCountingPhase("bulk", 400)
			environment:fire("ADDON_LOADED", "Yildun")
			Driver.startScan()
			assert.are.equal("unitCount", YildunScanDB.run.budget.clockSource)
			updateFrames(1)
			-- 第一步用來建出工作單位。
			assert.are.equal(299, counter.executed)
			updateFrames(1)
			assert.are.equal(400, counter.executed)
			assert.is_true(isComplete())
			assert.is_nil(YildunScanDB.run.phases[1].elapsedMilliseconds)
			assert.is_nil(YildunScanDB.run.elapsedMilliseconds)
		end)

		it("戰鬥中暫停，戰鬥結束後從原處續跑", function()
			local counter = registerCountingPhase("bulk", 3)
			environment.clockStepMilliseconds = 5
			environment:fire("ADDON_LOADED", "Yildun")
			Driver.startScan()
			updateFrames(2)
			assert.are.equal(1, counter.executed)
			environment.inCombat = true
			updateFrames(5)
			assert.are.equal(1, counter.executed)
			assert.is_true(Driver.isScanning())
			environment.inCombat = false
			environment:updateUntil(isComplete, 100)
			assert.are.equal(3, counter.executed)
			assert.is_true(isComplete())
		end)

		it("戰鬥判斷函式不存在或拋錯時當作不在戰鬥中", function()
			local replacements = {
				missing = false,
				failing = function()
					error("無法判斷")
				end,
			}
			environment:fire("ADDON_LOADED", "Yildun")
			for _, replacement in pairs(replacements) do
				_G.InCombatLockdown = replacement or nil
				Driver.startScan()
				environment:updateUntil(isComplete, 100)
				assert.is_true(isComplete())
			end
		end)
	end)

	describe("探測", function()
		it("開始時記下計時來源、預算，以及本插件與伴隨插件自己建的全域", function()
			environment:fire("ADDON_LOADED", "Yildun")
			Driver.startScan()
			local expected = {
				clockSource = "debugprofilestop",
				frameBudgetMilliseconds = 4,
				unitsPerFrameWithoutClock = 300,
				hasDebugProfileStop = true,
				hasGetTimePreciseSec = false,
			}
			assert.are.same(expected, YildunScanDB.run.budget)
			assert.are.equal(namespace.OWN_GLOBALS, YildunScanDB.run.ownGlobals)
		end)

		it("跑完標記完成，記下畫格數與耗時，並停止逐畫格執行", function()
			-- 讀計時不推進時間，只有工作單位推進；兩個單位各 3 毫秒，第二個用完第一畫格的預算。
			environment.clockStepMilliseconds = 0
			Driver.registerPhase("slow", function()
				local function unit()
					environment.clockMilliseconds = environment.clockMilliseconds + 3
				end
				return { unit, unit }
			end)
			environment:fire("ADDON_LOADED", "Yildun")
			assert.is_true(Driver.startScan())
			updateFrames(1)
			assert.is_false(isComplete())
			updateFrames(1)
			assert.is_true(isComplete())
			local run = YildunScanDB.run
			assert.are.equal("slow:done,finalize:done", phaseNames(YildunScanDB))
			assert.are.equal(6, run.phases[1].elapsedMilliseconds)
			assert.are.equal(2, run.phases[1].frames)
			assert.are.equal(6, run.elapsedMilliseconds)
			assert.are.equal(2, run.frames)
			assert.is_true(run.finishedAt > run.startedAt)
			assert.is_false(Driver.isScanning())
			assert.is_nil(environment.frames[1]:GetScript("OnUpdate"))
		end)

		it("完成訊息列出段數與位元組數", function()
			Driver.registerPhase("write", function()
				local function unit()
					namespace.Store.writeSection("first", { byteCount = 10 })
					namespace.Store.writeSection("second", { byteCount = 5 })
				end
				return { unit }
			end)
			environment:fire("ADDON_LOADED", "Yildun")
			Driver.startScan()
			environment:updateUntil(isComplete, 100)
			assert.is_truthy(string.find(environment:lastPrinted(), "2 段、15 位元組", 1, true))
		end)

		it("資料表接上前、或已有探測在跑時不開始", function()
			assert.is_false(Driver.startScan())
			assert.is_false(Driver.isScanning())
			environment:fire("ADDON_LOADED", "Yildun")
			assert.is_true(Driver.startScan())
			local run = YildunScanDB.run
			assert.is_false(Driver.startScan())
			assert.are.equal(run, YildunScanDB.run)
		end)

		it("重新探測時清掉舊的探測結果，保留實測項目紀錄", function()
			environment:fire("ADDON_LOADED", "Yildun")
			YildunScanDB.complete = true
			YildunScanDB.sections.stale = { byteCount = 1 }
			YildunScanDB.probes.kept = {}
			Driver.startScan()
			assert.is_false(isComplete())
			assert.is_nil(YildunScanDB.sections.stale)
			assert.is_table(YildunScanDB.probes.kept)
		end)

		it("中止後不再執行，資料保持未完成，之後可以重新開始", function()
			local counter = registerCountingPhase("bulk", 3)
			environment.clockStepMilliseconds = 5
			environment:fire("ADDON_LOADED", "Yildun")
			Driver.startScan()
			updateFrames(2)
			Driver.stopScan()
			assert.is_false(Driver.isScanning())
			updateFrames(5)
			assert.are.equal(1, counter.executed)
			assert.is_false(isComplete())
			assert.is_true(Driver.startScan())
			environment:updateUntil(isComplete, 100)
			assert.are.equal(4, counter.executed)
			assert.is_true(isComplete())
		end)

		it("一個階段失敗不影響後面的階段", function()
			local skipped = false
			Driver.registerPhase("broken", function()
				local units = {}
				units[1] = function()
					error("boom|x")
				end
				units[2] = function()
					skipped = true
				end
				return units
			end)
			Driver.registerPhase("unbuildable", function()
				error("no units")
			end)
			Driver.registerPhase("notTable", function()
				return nil
			end)
			local counter = registerCountingPhase("after", 1)
			environment:fire("ADDON_LOADED", "Yildun")
			Driver.startScan()
			environment:updateUntil(isComplete, 100)
			local names = phaseNames(YildunScanDB)
			assert.are.equal("broken:failed,unbuildable:failed,notTable:failed,after:done,finalize:done", names)
			local phases = YildunScanDB.run.phases
			assert.is_truthy(string.find(phases[1].detail, "boom%7Cx", 1, true))
			assert.is_truthy(string.find(phases[2].detail, "no units", 1, true))
			assert.are.equal("buildUnits did not return a table", phases[3].detail)
			assert.is_false(skipped)
			assert.are.equal(1, counter.executed)
		end)

		it("錯誤物件無法轉成文字時記型別名，後面的階段照跑", function()
			local function fail()
				error(setmetatable({}, {
					__tostring = function()
						error("無法轉成文字")
					end,
				}))
			end
			Driver.registerPhase("unbuildable", fail)
			Driver.registerPhase("broken", function()
				return { fail }
			end)
			registerCountingPhase("after", 1)
			environment:fire("ADDON_LOADED", "Yildun")
			Driver.startScan()
			environment:updateUntil(isComplete, 100)
			assert.are.equal("unbuildable:failed,broken:failed,after:done,finalize:done", phaseNames(YildunScanDB))
			assert.are.equal("table", YildunScanDB.run.phases[1].detail)
			assert.are.equal("table", YildunScanDB.run.phases[2].detail)
		end)
	end)
end)
