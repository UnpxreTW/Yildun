-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 格式樣本：一組固定的數字、atom 與路徑，以遊戲內的 Lua 執行期編碼後寫進 formatSample 段。
-- 開發機把這段與離線測試的預期文字逐字比對，即可確認遊戲內的數字格式化與編碼結果和離線環境一致。

local _, private = ...

---@class YildunFormatSample
local FormatSample = {}
private.FormatSample = FormatSample

local function sampleNumbers()
	return { 0, 1, -1, 0.5, 0.1, 1 / 3, 2 ^ 53, -2 ^ 53, 1e300, 1e-5, 123456789012 }
end

local function sampleTexts()
	local texts = {}
	texts[1] = "Abc_1.-x y"
	texts[2] = "a|b;c/d#e%f+g"
	-- 雙引號、反斜線、換行、tab。
	texts[3] = string.char(34, 92, 10, 9)
	-- 「中」的 UTF-8 位元組。
	texts[4] = string.char(228, 184, 173)
	texts[5] = string.char(0, 1, 127, 128, 255)
	return texts
end

---建出格式樣本段。
---@return YildunSection
function FormatSample.buildSection()
	local Encode = private.Encode
	local writer = Encode.newSectionWriter()
	for _, value in ipairs(sampleNumbers()) do
		writer:addRecord({ "number", Encode.number(value) })
	end
	writer:addRecord({ "number", Encode.number(math.huge) })
	writer:addRecord({ "number", Encode.number(-math.huge) })
	writer:addRecord({ "number", Encode.number(0 / 0) })
	for _, text in ipairs(sampleTexts()) do
		writer:addRecord({ "atom", Encode.atom(text) })
	end
	writer:addRecord({ "atom", Encode.atom(true), Encode.atom(false), Encode.atom(42) })
	writer:addRecord({ "path", Encode.path({ "C_Example", 1, "name with space", 2.5 }) })
	return writer:finish()
end

private.Driver.registerPhase("formatSample", function()
	local units = {}
	units[1] = function()
		private.Store.writeSection("formatSample", FormatSample.buildSection())
	end
	return units
end)
