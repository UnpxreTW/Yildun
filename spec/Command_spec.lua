-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

local Environment = dofile("spec/helpers/Environment.lua")

describe("Command", function()
	local environment

	before_each(function()
		environment = Environment.new()
		environment:install()
		environment:loadAddOn("Yildun.toc", "Yildun")
	end)

	after_each(function()
		environment:uninstall()
	end)

	local function run(message)
		SlashCmdList.YILDUN(message)
	end

	it("登記 /yildun", function()
		assert.are.equal("/yildun", SLASH_YILDUN1)
		assert.are.equal("function", type(SlashCmdList.YILDUN))
	end)

	it("資料表接上前只提示尚未載入完成", function()
		run("scan")
		assert.is_truthy(string.find(environment:lastPrinted(), "尚未載入完成", 1, true))
	end)

	it("has 印出路徑的型別", function()
		environment:fire("ADDON_LOADED", "Yildun")
		run("has C_AddOns.GetNumAddOns")
		assert.are.equal("Yildun：C_AddOns.GetNumAddOns：function", environment:lastPrinted())
		run("has C_NoSuchNamespace.Anything")
		assert.are.equal("Yildun：C_NoSuchNamespace.Anything：nil", environment:lastPrinted())
	end)

	it("scan 開始探測，scan status 印各段大小，scan clear 清空", function()
		environment:fire("ADDON_LOADED", "Yildun")
		run("scan")
		environment:updateUntil(function()
			return YildunScanDB.complete == true
		end, 100)
		run("scan status")
		assert.is_truthy(string.find(environment:lastPrinted(), "formatSample：21 筆", 1, true))
		run("scan clear")
		assert.is_nil(YildunScanDB.run)
		assert.is_false(YildunScanDB.complete)
		assert.are.same({}, YildunScanDB.probes)
	end)

	it("沒有指令觸發的實測項目時列出提示", function()
		environment:fire("ADDON_LOADED", "Yildun")
		run("probe whatever")
		assert.is_truthy(string.find(environment:lastPrinted(), "沒有指令觸發的實測項目", 1, true))
	end)

	it("未知指令印用法", function()
		environment:fire("ADDON_LOADED", "Yildun")
		run("")
		assert.is_truthy(string.find(environment.printed[#environment.printed - 5], "用法", 1, true))
	end)
end)
