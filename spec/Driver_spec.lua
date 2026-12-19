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

	before_each(function()
		environment = Environment.new()
		environment:install()
		environment:addAddOn("Yildun", true)
		environment:addAddOn("SomeOtherAddOn", false)
		namespace = environment:loadAddOn("Yildun.toc", "Yildun")
	end)

	after_each(function()
		environment:uninstall()
	end)

	local function login()
		environment:fire("ADDON_LOADED", "Yildun")
		environment:fire("PLAYER_LOGIN")
		environment:fire("PLAYER_ENTERING_WORLD", true, false)
	end

	it("載入階段依序推進", function()
		assert.are.equal("files", Yildun.API.GetLoadStage())
		environment:fire("ADDON_LOADED", "Yildun")
		assert.are.equal("addonLoaded", Yildun.API.GetLoadStage())
		environment:fire("PLAYER_LOGIN")
		assert.are.equal("login", Yildun.API.GetLoadStage())
	end)

	it("其他插件的 ADDON_LOADED 不會接上資料表", function()
		environment:fire("ADDON_LOADED", "SomeOtherAddOn")
		assert.is_nil(YildunScanDB)
		assert.is_nil(namespace.Store.database)
	end)

	it("進入世界後等待五秒自動探測，跑完標記完成", function()
		login()
		environment:update(4)
		assert.is_false(namespace.Driver.isScanning())
		environment:update(1)
		assert.is_true(namespace.Driver.isScanning())
		environment:updateUntil(isComplete, 100)
		assert.is_true(isComplete())
		assert.is_false(namespace.Driver.isScanning())
		assert.are.equal("identify:done,formatSample:done,finalize:done", phaseNames(YildunScanDB))
		assert.are.equal(4, YildunScanDB.client.buildInfoCount)
		assert.are.equal("12.0.7-65000", YildunScanDB.client.buildKey)
		assert.are.equal("zhTW", YildunScanDB.client.extra.GetLocale.value)
		assert.are.equal(2, YildunScanDB.run.addOnCount)
		assert.are.same({ "Yildun" }, YildunScanDB.run.loadedAddOns)
		assert.are.equal("debugprofilestop", YildunScanDB.run.budget.clockSource)
		assert.are.equal(21, YildunScanDB.sections.formatSample.recordCount)
		assert.is_nil(environment.frames[1].scripts.OnUpdate)
	end)

	it("同一個 build 已完成時不再自動探測；換 build 才重跑", function()
		login()
		environment:updateUntil(isComplete, 100, 1)
		local startedAt = YildunScanDB.run.startedAt
		environment:fire("PLAYER_ENTERING_WORLD", false, false)
		environment:update(10)
		assert.are.equal(startedAt, YildunScanDB.run.startedAt)
		environment.buildInfo[2] = "65001"
		environment:fire("PLAYER_ENTERING_WORLD", false, false)
		environment:update(5)
		environment:updateUntil(isComplete, 100)
		assert.are_not.equal(startedAt, YildunScanDB.run.startedAt)
		assert.are.equal("12.0.7-65001", YildunScanDB.client.buildKey)
	end)

	it("倒數中手動探測完成後，倒數到期不再重跑", function()
		login()
		environment:update(1)
		namespace.Driver.startScan()
		environment:updateUntil(isComplete, 100)
		local startedAt = YildunScanDB.run.startedAt
		environment:update(10)
		assert.are.equal(startedAt, YildunScanDB.run.startedAt)
		assert.is_false(namespace.Driver.isScanning())
	end)

	it("倒數中清空資料後，倒數取消、不再填回", function()
		login()
		environment:update(1)
		SlashCmdList.YILDUN("scan clear")
		environment:update(10)
		assert.is_nil(YildunScanDB.run)
		assert.is_false(namespace.Driver.isScanning())
	end)

	it("戰鬥中暫停，戰鬥結束後續跑", function()
		login()
		environment:update(5)
		assert.is_true(namespace.Driver.isScanning())
		environment.inCombat = true
		environment:update(0.016)
		environment:update(0.016)
		assert.are.same({}, YildunScanDB.run.phases)
		environment.inCombat = false
		environment:updateUntil(isComplete, 100)
		assert.is_true(isComplete())
	end)

	it("每畫格只用掉時間預算", function()
		local executed = 0
		namespace.Driver.registerPhase("bulk", function()
			local units = {}
			for index = 1, 10 do
				units[index] = function()
					executed = executed + 1
				end
			end
			return units
		end)
		-- 每次讀計時都推進 5 毫秒，超過 4 毫秒的預算，所以每畫格只跑一個工作單位。
		environment.clockStepMilliseconds = 5
		environment:fire("ADDON_LOADED", "Yildun")
		namespace.Driver.startScan()
		environment:updateUntil(function()
			return executed > 0
		end, 100)
		environment:update(0.016)
		environment:update(0.016)
		assert.are.equal(3, executed)
	end)

	it("沒有計時函式時改以工作單位數分批", function()
		_G.debugprofilestop = nil
		environment:fire("ADDON_LOADED", "Yildun")
		namespace.Driver.startScan()
		assert.are.equal("unitCount", YildunScanDB.run.budget.clockSource)
		environment:updateUntil(isComplete, 100)
		assert.is_true(isComplete())
		assert.is_nil(YildunScanDB.run.phases[1].elapsedMilliseconds)
	end)

	it("一個階段失敗不影響後面的階段", function()
		namespace.Driver.registerPhase("broken", function()
			local units = {}
			units[1] = function()
				error("boom|x")
			end
			return units
		end)
		namespace.Driver.registerPhase("after", function()
			return {}
		end)
		environment:fire("ADDON_LOADED", "Yildun")
		namespace.Driver.startScan()
		environment:updateUntil(isComplete, 100)
		local names = phaseNames(YildunScanDB)
		assert.are.equal("identify:done,formatSample:done,broken:failed,after:done,finalize:done", names)
		assert.is_truthy(string.find(YildunScanDB.run.phases[3].detail, "boom%7Cx", 1, true))
	end)

	it("載入實測項目記下載入事件與插件資訊的回傳形", function()
		login()
		local probes = YildunScanDB.probes
		assert.are.equal("files", probes["addon-load/ADDON_LOADED"].note)
		assert.are.equal("addonLoaded", probes["addon-load/PLAYER_LOGIN"].note)
		local addOnInformation = probes["addon-load/GetAddOnInfo"]
		assert.is_true(addOnInformation.ok)
		assert.are.equal(7, addOnInformation.returnCount)
		assert.are.equal("-,-,-,true,INSECURE,INSECURE,false", addOnInformation.values)
	end)
end)
