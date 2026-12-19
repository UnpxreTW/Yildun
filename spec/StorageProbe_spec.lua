-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

local Environment = dofile("spec/helpers/Environment.lua")

local TOC_PATH = "probes/YildunStorageProbe/YildunStorageProbe.toc"

describe("YildunStorageProbe", function()
	local environment

	before_each(function()
		environment = Environment.new()
		environment:install()
	end)

	after_each(function()
		environment:uninstall()
	end)

	it("寫入 1 KiB 到 4 MiB 的階梯字串與 256 種位元組值", function()
		environment:loadAddOn(TOC_PATH, "YildunStorageProbe")
		environment:fire("ADDON_LOADED", "YildunStorageProbe")
		local ladder = YildunStorageProbeLadder
		assert.are.equal(13, #ladder.entries)
		assert.are.equal(1024, ladder.lengths[1])
		assert.are.equal(4 * 1024 * 1024, ladder.lengths[13])
		for index, length in ipairs(ladder.lengths) do
			assert.are.equal(length, #ladder.entries[index])
		end
		local bytes = YildunStorageProbeSample.bytes
		assert.are.equal(256, #bytes)
		assert.are.equal(0, string.byte(bytes, 1))
		assert.are.equal(255, string.byte(bytes, 256))
		assert.are.equal("nil", ladder.lastCheck.status)
		assert.are.equal("nil", YildunStorageProbeSample.lastCheck.status)
	end)

	it("下次載入時檢查上次的資料是否完整讀回", function()
		environment:loadAddOn(TOC_PATH, "YildunStorageProbe")
		environment:fire("ADDON_LOADED", "YildunStorageProbe")
		-- 模擬截斷：最長的一階只讀回一半。
		local longest = YildunStorageProbeLadder.entries[13]
		YildunStorageProbeLadder.entries[13] = string.sub(longest, 1, #longest / 2)
		environment.frames = {}
		environment:loadAddOn(TOC_PATH, "YildunStorageProbe")
		environment:fire("ADDON_LOADED", "YildunStorageProbe")
		local ladderCheck = YildunStorageProbeLadder.lastCheck
		assert.are.equal("present", ladderCheck.status)
		assert.is_truthy(string.find(ladderCheck.entries, "1024:ok", 1, true))
		assert.is_truthy(string.find(ladderCheck.entries, "4194304:length2097152", 1, true))
		local sampleCheck = YildunStorageProbeSample.lastCheck
		assert.are.equal("present", sampleCheck.status)
		assert.is_nil(string.find(sampleCheck.entries, ":different", 1, true))
		assert.is_truthy(string.find(sampleCheck.entries, "bytes:ok", 1, true))
	end)

	it("只處理自己的 ADDON_LOADED", function()
		environment:loadAddOn(TOC_PATH, "YildunStorageProbe")
		environment:fire("ADDON_LOADED", "Yildun")
		assert.is_nil(YildunStorageProbeLadder)
	end)
end)
