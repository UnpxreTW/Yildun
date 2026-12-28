-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

local Environment = dofile("spec/helpers/Environment.lua")

local TOC_PATH = "probes/YildunStorageProbe/YildunStorageProbe.toc"
local LENGTHS = {
	1024,
	2048,
	4096,
	8192,
	16384,
	32768,
	65536,
	131072,
	262144,
	524288,
	1048576,
	2097152,
	4194304,
}
local SAMPLE_NAMES = {
	"bytes",
	"printable",
	"utf8",
	"emptyString",
	"number1",
	"number2",
	"number3",
	"number4",
	"number5",
	"number6",
	"number7",
	"number8",
	"number9",
	"number10",
	"number11",
	"key1",
	"key2",
	"key10",
	"key0.5",
	"keykey with space",
	"keyidentifierKey",
}

---把「名稱:結果」清單轉成表。
local function parseEntries(entries)
	local results = {}
	for name, result in string.gmatch(entries, "([^,:]+):([^,]+)") do
		results[name] = result
	end
	return results
end

local function allSucceeded(names)
	local results = {}
	for _, name in ipairs(names) do
		results[tostring(name)] = "succeeded"
	end
	return results
end

describe("YildunStorageProbe", function()
	local environment

	---載入插件一次；全域的存檔變數沿用上一次的值，如同登出後再登入。
	local function load()
		environment.frames = {}
		environment.printed = {}
		environment:loadAddOn(TOC_PATH, "YildunStorageProbe")
		environment:fire("ADDON_LOADED", "YildunStorageProbe")
	end

	before_each(function()
		environment = Environment.new()
		environment:install()
	end)

	after_each(function()
		environment:uninstall()
	end)

	it("寫入 1 KiB 到 4 MiB、每階加倍的階梯字串", function()
		load()
		local ladder = YildunStorageProbeLadder
		assert.are.same(LENGTHS, ladder.lengths)
		assert.are.equal(#LENGTHS, #ladder.entries)
		for index, length in ipairs(LENGTHS) do
			assert.are.equal(length, #ladder.entries[index])
			assert.is_nil(string.find(ladder.entries[index], "[^0-9a-f]"))
		end
	end)

	it("寫入全部 256 種位元組值與各種型別的樣本", function()
		load()
		local sample = YildunStorageProbeSample
		assert.are.equal(256, #sample.bytes)
		assert.are.equal(95, #sample.printable)
		for index = 1, 256 do
			assert.are.equal(index - 1, string.byte(sample.bytes, index))
		end
		for index = 1, 95 do
			assert.are.equal(index + 31, string.byte(sample.printable, index))
		end
		assert.are.equal("中文", sample.utf8)
		assert.are.equal("", sample.emptyString)
		assert.are.same({ true, false }, sample.booleans)
		assert.are.same({ 0, 1, -1, 0.5, 0.1, 1 / 3, 2 ^ 53, -2 ^ 53, 1e300, 1e-5, 123456789012 }, sample.numbers)
		local expectedKeys = {
			[1] = "first",
			[2] = "second",
			[10] = "tenth",
			[0.5] = "fractional key",
			["key with space"] = "string key",
			identifierKey = "identifier key",
		}
		assert.are.same(expectedKeys, sample.keys)
		assert.are.same({ level2 = { level3 = { level4 = true } } }, sample.nested)
		assert.are.same({}, sample.emptyTable)
	end)

	it("第一次載入時沒有上次的資料", function()
		load()
		assert.are.same({ status = "nil" }, YildunStorageProbeLadder.lastCheck)
		assert.are.same({ status = "nil" }, YildunStorageProbeSample.lastCheck)
		local expected = {
			"Yildun Storage Probe：資料已備妥，登出時才寫進 SavedVariables 檔。",
			"Yildun Storage Probe：上次的資料：階梯 nil、樣本 nil（不是第一次載入卻為 nil 時，先取回檔案再登出）",
		}
		assert.are.same(expected, environment.printed)
	end)

	it("完整讀回時每項都記 succeeded", function()
		load()
		load()
		local ladderCheck = YildunStorageProbeLadder.lastCheck
		local sampleCheck = YildunStorageProbeSample.lastCheck
		assert.are.equal("present", ladderCheck.status)
		assert.are.same(allSucceeded(LENGTHS), parseEntries(ladderCheck.entries))
		assert.are.equal("present", sampleCheck.status)
		assert.are.same(allSucceeded(SAMPLE_NAMES), parseEntries(sampleCheck.entries))
		assert.is_truthy(string.find(environment:lastPrinted(), "階梯 present、樣本 present", 1, true))
	end)

	it("沒有完整讀回的項目記讀回的長度、型別或 different，之後重新寫入", function()
		load()
		local ladder = YildunStorageProbeLadder
		ladder.entries[13] = string.sub(ladder.entries[13], 1, 2097152)
		ladder.entries[12] = nil
		ladder.entries[1] = string.rep("x", 1024)
		local sample = YildunStorageProbeSample
		sample.bytes = string.sub(sample.bytes, 1, 10)
		sample.numbers[5] = 0.2
		sample.numbers[6] = "text"
		sample.keys[10] = nil
		load()
		local ladderResults = allSucceeded(LENGTHS)
		ladderResults["4194304"] = "length2097152"
		ladderResults["2097152"] = "nil"
		ladderResults["1024"] = "length1024"
		assert.are.same(ladderResults, parseEntries(YildunStorageProbeLadder.lastCheck.entries))
		local sampleResults = allSucceeded(SAMPLE_NAMES)
		sampleResults.bytes = "length10"
		sampleResults.number5 = "different"
		sampleResults.number6 = "string"
		sampleResults.key10 = "nil"
		assert.are.same(sampleResults, parseEntries(YildunStorageProbeSample.lastCheck.entries))
		assert.are.equal(4194304, #YildunStorageProbeLadder.entries[13])
		assert.are.equal(256, #YildunStorageProbeSample.bytes)
	end)

	it("上次的資料形狀不合時記型別，不拋錯", function()
		_G.YildunStorageProbeLadder = { entries = "broken" }
		_G.YildunStorageProbeSample = "broken"
		load()
		assert.are.same({ status = "table" }, YildunStorageProbeLadder.lastCheck)
		assert.are.same({ status = "string" }, YildunStorageProbeSample.lastCheck)
		YildunStorageProbeSample.numbers = nil
		YildunStorageProbeSample.keys = false
		load()
		local results = parseEntries(YildunStorageProbeSample.lastCheck.entries)
		assert.are.equal("nil", results.number1)
		assert.are.equal("nil", results.key1)
		assert.are.equal("succeeded", results.bytes)
	end)

	it("只處理自己的 ADDON_LOADED，且只處理一次", function()
		environment:loadAddOn(TOC_PATH, "YildunStorageProbe")
		environment:fire("ADDON_LOADED", "Yildun")
		assert.is_nil(YildunStorageProbeLadder)
		environment:fire("ADDON_LOADED", "YildunStorageProbe")
		local ladder = YildunStorageProbeLadder
		environment:fire("ADDON_LOADED", "YildunStorageProbe")
		assert.are.equal(ladder, YildunStorageProbeLadder)
	end)
end)
