-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 實測 SavedVariables 寫入檔案：每次載入時寫入一組階梯字串與位元組樣本，登出後由開發機取回檔案，
-- 查看客戶端寫出的檔案形狀（鍵的寫法、字串跳脫、數字格式）與單一字串可存的長度。
-- 下次載入時先檢查上次寫下的資料是否完整讀回，結果記在 lastCheck，再重新寫入；資料不會累積。
--
-- Important: 第一次載入時狀態為 nil；之後仍是 nil 表示上次的檔沒有寫出或沒有讀回，要先取回檔案，再登出或重新載入介面，免得被覆寫。
-- Note: 這些資料可能讓寫入檔案或下次載入失敗，所以放在獨立的插件與 SavedVariables 檔，壞了不連累 Yildun 自己的資料。
-- 宣告兩個變數名，順帶回答同一支插件的多個變數名是否寫進同一個檔。

local addonName = ...

-- 階梯字串的長度從 1 KiB 起每階加倍，到 4 MiB 為止。
local LADDER_MINIMUM_BYTES = 1024
local LADDER_MAXIMUM_BYTES = 4 * 1024 * 1024
-- 階梯字串由這個 16 位元組的片段重複組成，只含不需跳脫的字元。
local LADDER_PATTERN = "0123456789abcdef"

local function ladderLengths()
	local lengths = {}
	local length = LADDER_MINIMUM_BYTES
	while length <= LADDER_MAXIMUM_BYTES do
		lengths[#lengths + 1] = length
		length = length * 2
	end
	return lengths
end

local function ladderString(length)
	return string.rep(LADDER_PATTERN, length / #LADDER_PATTERN)
end

local function byteRange(first, last)
	local characters = {}
	for byteValue = first, last do
		characters[#characters + 1] = string.char(byteValue)
	end
	return table.concat(characters)
end

local function buildLadder()
	local ladder = {}
	ladder.lengths = ladderLengths()
	ladder.entries = {}
	for index, length in ipairs(ladder.lengths) do
		ladder.entries[index] = ladderString(length)
	end
	return ladder
end

local function buildSample()
	local sample = {}
	-- 全部 256 種位元組值，依序。
	sample.bytes = byteRange(0, 255)
	-- 可列印 ASCII（含雙引號與反斜線）。
	sample.printable = byteRange(32, 126)
	-- 「中文」的 UTF-8 位元組。
	sample.utf8 = string.char(228, 184, 173, 230, 150, 135)
	sample.emptyString = ""
	sample.booleans = { true, false }
	sample.numbers = { 0, 1, -1, 0.5, 0.1, 1 / 3, 2 ^ 53, -2 ^ 53, 1e300, 1e-5, 123456789012 }
	sample.keys = {}
	sample.keys[1] = "first"
	sample.keys[2] = "second"
	sample.keys[10] = "tenth"
	sample.keys[0.5] = "fractional key"
	sample.keys["key with space"] = "string key"
	sample.keys.identifierKey = "identifier key"
	sample.nested = { level2 = { level3 = { level4 = true } } }
	sample.emptyTable = {}
	return sample
end

---檢查上次寫下的階梯字串；每階記「長度:結果」，結果為 succeeded、讀回的型別或讀回的長度。
---@param previous any 上次存檔的值
---@return table result status 為 "present"，或存檔值不合預期時的型別；present 時另有 entries
local function checkLadder(previous)
	local result = {}
	if type(previous) ~= "table" or type(previous.entries) ~= "table" then
		result.status = type(previous)
		return result
	end
	local summaries = {}
	for index, length in ipairs(ladderLengths()) do
		local entry = previous.entries[index]
		if type(entry) ~= "string" then
			summaries[index] = length .. ":" .. type(entry)
		elseif entry == ladderString(length) then
			summaries[index] = length .. ":succeeded"
		else
			summaries[index] = length .. ":length" .. #entry
		end
	end
	result.status = "present"
	result.entries = table.concat(summaries, ",")
	return result
end

local function checkValue(actual, expected)
	if type(actual) ~= type(expected) then
		return type(actual)
	elseif actual == expected then
		return "succeeded"
	elseif type(actual) == "string" then
		return "length" .. #actual
	end
	return "different"
end

---檢查上次寫下的字串、數字與各種鍵；每項記「名稱:結果」。布林、巢狀表與空表只用來看檔案形狀，不檢查。
---@param previous any 上次存檔的值
---@return table result 同 checkLadder
local function checkSample(previous)
	local result = {}
	if type(previous) ~= "table" then
		result.status = type(previous)
		return result
	end
	local expected = buildSample()
	local summaries = {}
	for _, name in ipairs({ "bytes", "printable", "utf8", "emptyString" }) do
		summaries[#summaries + 1] = name .. ":" .. checkValue(previous[name], expected[name])
	end
	local numbers = type(previous.numbers) == "table" and previous.numbers or {}
	for index, value in ipairs(expected.numbers) do
		summaries[#summaries + 1] = "number" .. index .. ":" .. checkValue(numbers[index], value)
	end
	local keys = type(previous.keys) == "table" and previous.keys or {}
	for key, value in pairs(expected.keys) do
		summaries[#summaries + 1] = "key" .. tostring(key) .. ":" .. checkValue(keys[key], value)
	end
	table.sort(summaries)
	result.status = "present"
	result.entries = table.concat(summaries, ",")
	return result
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, _, loadedName)
	if loadedName ~= addonName then
		return
	end
	self:UnregisterEvent("ADDON_LOADED")
	local ladderCheck = checkLadder(YildunStorageProbeLadder)
	local sampleCheck = checkSample(YildunStorageProbeSample)
	YildunStorageProbeLadder = buildLadder()
	YildunStorageProbeLadder.lastCheck = ladderCheck
	YildunStorageProbeSample = buildSample()
	YildunStorageProbeSample.lastCheck = sampleCheck
	local previousText = "階梯 " .. ladderCheck.status .. "、樣本 " .. sampleCheck.status
	local hint = "（不是第一次載入卻為 nil 時，先取回檔案再登出）"
	print("Yildun Storage Probe：資料已備妥，登出時才寫進 SavedVariables 檔。")
	print("Yildun Storage Probe：上次的資料：" .. previousText .. hint)
end)
