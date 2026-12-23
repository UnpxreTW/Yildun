-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

local function loadStore()
	local namespace = {}
	namespace.FORMAT_VERSION = 1
	namespace.VERSION = "test"
	assert(loadfile("Core/Store.lua"))("Yildun", namespace)
	return namespace.Store
end

describe("Store", function()
	local Store

	before_each(function()
		Store = loadStore()
	end)

	it("第一次執行時建立新表並補齊欄位", function()
		local database = Store.attach(nil)
		assert.are.equal(1, database.formatVersion)
		assert.are.equal("test", database.addonVersion)
		assert.are.same({}, database.sections)
		assert.are.same({}, database.probes)
		assert.is_false(database.complete)
		assert.are.equal(database, Store.database)
	end)

	it("紀錄格式版本不同時就地清空，表的身分不變", function()
		local old = { formatVersion = 0, probes = { stale = {} }, complete = true }
		local database = Store.attach(old)
		assert.are.equal(old, database)
		assert.are.same({}, database.probes)
		assert.is_false(database.complete)
	end)

	it("同版本的資料原樣保留", function()
		local old = { formatVersion = 1, probes = { kept = { succeeded = true } }, complete = true }
		local database = Store.attach(old)
		assert.is_true(database.complete)
		assert.is_true(database.probes.kept.succeeded)
	end)

	it("重跑前只清探測結果，保留實測項目紀錄", function()
		local database = Store.attach({ formatVersion = 1, probes = { kept = { succeeded = true } }, complete = true })
		database.client = { buildKey = "x" }
		database.run = {}
		Store.writeSection("formatSample", { recordCount = 1 })
		assert.are.equal(1, database.sections.formatSample.recordCount)
		Store.resetScan()
		assert.is_nil(database.client)
		assert.is_nil(database.run)
		assert.are.same({}, database.sections)
		assert.is_false(database.complete)
		assert.is_true(database.probes.kept.succeeded)
	end)

	it("清空時連實測項目紀錄一起清，表的身分不變", function()
		local database = Store.attach({ formatVersion = 1, probes = { kept = { succeeded = true } } })
		Store.clear()
		assert.are.equal(database, Store.database)
		assert.are.same({}, database.probes)
		assert.are.equal(1, database.formatVersion)
	end)

	it("只有同一個 build 且完整時才算已探測", function()
		local database = Store.attach(nil)
		assert.is_false(Store.isCompleteForBuild("a"))
		database.client = { buildKey = "a" }
		assert.is_false(Store.isCompleteForBuild("a"))
		database.complete = true
		assert.is_true(Store.isCompleteForBuild("a"))
		assert.is_false(Store.isCompleteForBuild("b"))
	end)
end)
