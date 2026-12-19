-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 格式樣本的預期文字。開發機把遊戲內寫出的 formatSample 段與這份逐字比對；
-- 這份文字一改，讀取端的預期也要一起改。
local EXPECTED_RECORDS = {
	"number|0;",
	"number|1;",
	"number|-1;",
	"number|0.5;",
	"number|0.10000000000000001;",
	"number|0.33333333333333331;",
	"number|9007199254740992;",
	"number|-9007199254740992;",
	"number|1.0000000000000001e+300;",
	"number|1.0000000000000001e-05;",
	"number|123456789012;",
	"number|inf;",
	"number|-inf;",
	"number|nan;",
	"atom|Abc_1.-x y;",
	"atom|a%7Cb%3Bc%2Fd%23e%25f%2Bg;",
	"atom|%22%5C%0A%09;",
	"atom|%E4%B8%AD;",
	"atom|%00%01%7F%80%FF;",
	"atom|true|false|42;",
	"path|C_Example/#1/name with space/#2.5;",
}

describe("FormatSample", function()
	it("編碼結果與預期文字逐字相同", function()
		local namespace = {}
		namespace.Driver = {}
		namespace.Driver.registerPhase = function() end
		assert(loadfile("Core/Encode.lua"))("Yildun", namespace)
		assert(loadfile("Scan/FormatSample.lua"))("Yildun", namespace)
		local section = namespace.FormatSample.buildSection()
		local expected = table.concat(EXPECTED_RECORDS)
		assert.are.equal(#EXPECTED_RECORDS, section.recordCount)
		assert.are.same({ expected }, section.chunks)
		assert.are.equal(#expected, section.byteCount)
	end)
end)
