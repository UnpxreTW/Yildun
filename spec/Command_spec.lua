-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

local Environment = dofile("spec/helpers/Environment.lua")

local USAGE = {
	"Yildun：用法：",
	"Yildun：/yildun scan：重跑完整探測（實測項目紀錄保留）",
	"Yildun：/yildun scan status：印各階段狀態與各段大小",
	"Yildun：/yildun scan clear：中止探測並清空全部資料（含實測項目紀錄）",
	"Yildun：/yildun has <路徑>：印全域路徑的型別，例 C_AddOns.GetAddOnInfo",
	"Yildun：/yildun probe <名稱>：跑一個由指令觸發的實測項目",
}

describe("斜線指令", function()
	local environment
	local namespace

	---執行一行指令；回傳這次印出的各行。
	local function run(message)
		environment.printed = {}
		SlashCmdList.YILDUN(message)
		return environment.printed
	end

	local function completeScan()
		environment:updateUntil(function()
			return YildunScanDB.complete
		end, 100)
		assert.is_true(YildunScanDB.complete)
	end

	before_each(function()
		environment = Environment.new()
		environment:install()
		namespace = environment:loadAddOn("Yildun.toc", "Yildun")
	end)

	after_each(function()
		environment:uninstall()
	end)

	it("資料表接上前只提示尚未載入完成", function()
		assert.are.equal("/yildun", SLASH_YILDUN1)
		assert.are.same({ "Yildun：插件尚未載入完成。" }, run("scan"))
		assert.is_false(namespace.Driver.isScanning())
	end)

	describe("載入後", function()
		before_each(function()
			environment:fire("ADDON_LOADED", "Yildun")
		end)

		it("沒有指令、未知指令或 has 缺路徑時印用法", function()
			for _, message in ipairs({ "", "unknown", "scan unknown", "has" }) do
				assert.are.same(USAGE, run(message))
			end
		end)

		it("指令不分大小寫，前後與中間的空白不影響", function()
			assert.are.same({ "Yildun：尚無探測紀錄。" }, run("  SCAN   Status "))
		end)

		it("scan 重跑探測，保留實測項目紀錄；進行中再執行只提示", function()
			YildunScanDB.probes.kept = {}
			run("scan")
			local current = YildunScanDB.run
			assert.are.same({ "Yildun：探測進行中，等完成後再試。" }, run("scan"))
			completeScan()
			assert.are.equal(current, YildunScanDB.run)
			assert.is_table(YildunScanDB.probes.kept)
			run("scan")
			completeScan()
			assert.are_not.equal(current, YildunScanDB.run)
		end)

		it("scan status 印識別鍵、各階段與依名稱排序的各段", function()
			YildunScanDB.client = { buildKey = "12.0.7-65000" }
			YildunScanDB.complete = true
			YildunScanDB.run = {
				phases = {
					{ name = "first", status = "done", frames = 2, elapsedMilliseconds = 1.26 },
					{ name = "second", status = "failed", frames = 1, detail = "boom%7Cx" },
				},
			}
			YildunScanDB.sections = {
				beta = { recordCount = 1, byteCount = 10 },
				alpha = { recordCount = 21, byteCount = 300 },
				gamma = { recordCount = 0, byteCount = 0 },
			}
			local expected = {
				"Yildun：build 12.0.7-65000：完成",
				"Yildun：first：done、2 個畫格、1.3 毫秒",
				"Yildun：second：failed、1 個畫格、boom%7Cx",
				"Yildun：alpha：21 筆、300 位元組",
				"Yildun：beta：1 筆、10 位元組",
				"Yildun：gamma：0 筆、0 位元組",
			}
			assert.are.same(expected, run("scan status"))
		end)

		it("scan status 分辨進行中與中途中止", function()
			run("scan")
			assert.are.same({ "Yildun：build unknown：進行中" }, run("scan status"))
			namespace.Driver.stopScan()
			assert.are.same({ "Yildun：build unknown：未完成" }, run("scan status"))
		end)

		it("scan clear 中止進行中的探測，清空全部資料", function()
			run("scan")
			assert.are.same({ "Yildun：資料已清空。" }, run("scan clear"))
			assert.is_false(namespace.Driver.isScanning())
			environment:update(1)
			assert.is_nil(YildunScanDB.run)
			assert.is_false(YildunScanDB.complete)
			assert.are.same({}, YildunScanDB.probes)
		end)

		it("自動探測倒數中 scan clear 後，不再自動填回", function()
			environment:fire("PLAYER_ENTERING_WORLD")
			environment:update(1)
			run("scan clear")
			environment:update(10)
			assert.is_nil(YildunScanDB.run)
		end)

		it("has 印出全域路徑的型別", function()
			local function typeLine(path)
				return run("has " .. path)[1]
			end
			assert.are.equal("Yildun：C_AddOns.GetNumAddOns：function", typeLine("C_AddOns.GetNumAddOns"))
			assert.are.equal("Yildun：C_AddOns：table", typeLine("C_AddOns"))
			assert.are.equal("Yildun：C_NoSuchNamespace.Anything：nil", typeLine("C_NoSuchNamespace.Anything"))
		end)

		it("probe 執行登記的實測項目，名稱不符時列出可用的", function()
			assert.are.same({ "Yildun：目前沒有由指令觸發的實測項目。" }, run("probe"))
			local received
			namespace.Command.registerProbe("second", function(arguments)
				received = arguments
			end)
			namespace.Command.registerProbe("first", function() end)
			namespace.Command.registerProbe("third", function() end)
			assert.are.same({}, run("probe second Extra"))
			assert.are.same({ "probe", "second", "Extra" }, received)
			assert.are.same({ "Yildun：可用的實測項目：first、second、third" }, run("probe Second"))
			assert.are.same({ "Yildun：可用的實測項目：first、second、third" }, run("probe"))
		end)
	end)
end)
