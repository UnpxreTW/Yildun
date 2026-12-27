-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

local Environment = dofile("spec/helpers/Environment.lua")

local function isComplete()
	return YildunScanDB.complete
end

describe("自動探測", function()
	local environment
	local namespace
	local Driver

	---載入插件並走到登入；database 為上次登出時的存檔。
	local function login(database)
		namespace = environment:loadAddOn("Yildun.toc", "Yildun")
		Driver = namespace.Driver
		_G.YildunScanDB = database
		environment:fire("ADDON_LOADED", "Yildun")
		environment:fire("PLAYER_LOGIN")
	end

	local function enterWorld()
		environment:fire("PLAYER_ENTERING_WORLD")
	end

	---重新載入插件，只留下存檔與客戶端版本。
	local function relogin()
		local database = YildunScanDB
		local buildInformation = environment.buildInformation
		environment:uninstall()
		environment = Environment.new()
		environment.buildInformation = buildInformation
		environment:install()
		login(database)
	end

	local function completeScan()
		environment:updateUntil(isComplete, 100)
		assert.is_true(isComplete())
	end

	before_each(function()
		environment = Environment.new()
		environment:install()
		login(nil)
	end)

	after_each(function()
		environment:uninstall()
	end)

	it("進入世界五秒後開始，跑完停止逐畫格執行", function()
		environment:update(10)
		assert.is_false(Driver.isScanning())
		enterWorld()
		environment:update(4)
		assert.is_false(Driver.isScanning())
		environment:update(1)
		completeScan()
		assert.are.equal("12.0.7-65000", YildunScanDB.client.buildKey)
		assert.is_nil(environment.frames[1]:GetScript("OnUpdate"))
	end)

	it("倒數中再次進入世界不重新倒數", function()
		enterWorld()
		environment:update(3)
		enterWorld()
		environment:update(2)
		completeScan()
	end)

	it("同一個 build 已探測完成時不再探測", function()
		enterWorld()
		environment:update(5)
		completeScan()
		local run = YildunScanDB.run
		relogin()
		enterWorld()
		assert.is_nil(environment.frames[1]:GetScript("OnUpdate"))
		environment:update(10)
		assert.are.equal(run, YildunScanDB.run)
	end)

	it("換了 build 時重新探測", function()
		enterWorld()
		environment:update(5)
		completeScan()
		environment.buildInformation = { "12.0.7", "65001" }
		relogin()
		enterWorld()
		environment:update(5)
		completeScan()
		assert.are.equal("12.0.7-65001", YildunScanDB.client.buildKey)
	end)

	it("上次沒有跑完時重新探測", function()
		enterWorld()
		environment:update(5)
		completeScan()
		YildunScanDB.complete = false
		relogin()
		enterWorld()
		environment:update(5)
		completeScan()
	end)

	it("讀不到版本時每次載入探測一次，換地圖不重跑", function()
		_G.GetBuildInfo = nil
		enterWorld()
		environment:update(5)
		completeScan()
		assert.are.equal("unknown", YildunScanDB.client.buildKey)
		local run = YildunScanDB.run
		enterWorld()
		environment:update(10)
		assert.are.equal(run, YildunScanDB.run)
		relogin()
		_G.GetBuildInfo = nil
		enterWorld()
		environment:update(5)
		completeScan()
		assert.are_not.equal(run, YildunScanDB.run)
	end)

	it("識別階段失敗時，換地圖不重跑", function()
		namespace.Identify.collectClient = function()
			error("識別失敗")
		end
		enterWorld()
		environment:update(5)
		completeScan()
		assert.is_nil(YildunScanDB.client)
		local run = YildunScanDB.run
		enterWorld()
		environment:update(10)
		assert.are.equal(run, YildunScanDB.run)
	end)

	it("倒數中手動開始時取消倒數，跑完不再重跑", function()
		enterWorld()
		environment:update(1)
		assert.is_true(Driver.startScan())
		completeScan()
		assert.is_nil(environment.frames[1]:GetScript("OnUpdate"))
		local run = YildunScanDB.run
		environment:update(10)
		assert.are.equal(run, YildunScanDB.run)
	end)

	it("倒數中或探測中中止後，換地圖不再自動探測", function()
		for _, elapsedSeconds in ipairs({ 1, 5 }) do
			-- 每次讀計時都用完預算，探測不會在同一個畫格內跑完。
			environment.clockStepMilliseconds = 5
			enterWorld()
			environment:update(elapsedSeconds)
			assert.are.equal(elapsedSeconds == 5, Driver.isScanning())
			Driver.stopScan()
			environment:update(10)
			enterWorld()
			environment:update(10)
			assert.is_false(Driver.isScanning())
			assert.is_false(isComplete())
			relogin()
		end
	end)

	it("倒數到期時在戰鬥中則重新倒數", function()
		environment.inCombat = true
		enterWorld()
		environment:update(5)
		assert.is_nil(YildunScanDB.run)
		environment.inCombat = false
		environment:update(4)
		assert.is_nil(YildunScanDB.run)
		environment:update(1)
		completeScan()
	end)
end)
