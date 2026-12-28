-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

local Environment = dofile("spec/helpers/Environment.lua")

local function fail()
	error("boom|x", 0)
end

describe("Identify", function()
	local environment
	local namespace
	local Identify

	before_each(function()
		environment = Environment.new()
		environment:install()
		environment:addAddOn("Yildun", true)
		environment:addAddOn("SomeOtherAddOn", false)
		environment:addAddOn("Third|AddOn", true)
		namespace = environment:loadAddOn("Yildun.toc", "Yildun")
		environment:fire("ADDON_LOADED", "Yildun")
		Identify = namespace.Identify
	end)

	after_each(function()
		environment:uninstall()
	end)

	describe("typedValue", function()
		it("字串經編碼，數字與布林原樣", function()
			assert.are.same({ type = "string", value = "a%7Cb" }, Identify.typedValue("a|b"))
			assert.are.same({ type = "number", value = 1.5 }, Identify.typedValue(1.5))
			assert.are.same({ type = "boolean", value = false }, Identify.typedValue(false))
		end)

		it("非有限數字轉成文字", function()
			assert.are.same({ type = "number", value = "inf" }, Identify.typedValue(math.huge))
			assert.are.same({ type = "number", value = "-inf" }, Identify.typedValue(-math.huge))
			assert.are.same({ type = "number", value = "nan" }, Identify.typedValue(0 / 0))
		end)

		it("其他型別只記型別", function()
			assert.are.same({ type = "nil" }, Identify.typedValue(nil))
			assert.are.same({ type = "table" }, Identify.typedValue({ 1 }))
		end)
	end)

	describe("buildKey", function()
		it("由版本字串與 build 號組成，需跳脫的字元經編碼", function()
			assert.are.equal("12.0.7-65000", Identify.buildKey())
			environment.buildInformation = { "1|2", 65001 }
			assert.are.equal("1%7C2-65001", Identify.buildKey())
		end)

		it("GetBuildInfo 不存在或拋錯時為 unknown", function()
			_G.GetBuildInfo = nil
			assert.are.equal("unknown", Identify.buildKey())
			_G.GetBuildInfo = fail
			assert.are.equal("unknown", Identify.buildKey())
		end)
	end)

	describe("collectClient", function()
		it("依位置記下 GetBuildInfo 的全部回傳，含中間與結尾的 nil", function()
			_G.GetBuildInfo = function()
				return "12.0.7", nil, 120007, nil
			end
			local client = Identify.collectClient()
			assert.are.equal("12.0.7-nil", client.buildKey)
			assert.are.equal(4, client.buildInformationCount)
			local expected = {
				{ type = "string", value = "12.0.7" },
				{ type = "nil" },
				{ type = "number", value = 120007 },
				{ type = "nil" },
			}
			assert.are.same(expected, client.buildInformation)
			assert.is_nil(client.buildInformationError)
		end)

		it("GetBuildInfo 不存在時記 absent，拋錯時記編碼過的訊息", function()
			_G.GetBuildInfo = nil
			local client = Identify.collectClient()
			assert.are.equal("absent", client.buildInformationError)
			assert.are.equal(0, client.buildInformationCount)
			assert.are.same({}, client.buildInformation)
			_G.GetBuildInfo = fail
			client = Identify.collectClient()
			assert.are.equal("boom%7Cx", client.buildInformationError)
			assert.are.equal(0, client.buildInformationCount)
		end)

		it("其他識別值個別讀不到時記不存在或錯誤訊息，其餘照記", function()
			_G.GetCurrentRegion = nil
			_G.GetExpansionLevel = fail
			local expected = {
				_VERSION = { type = "string", value = "Lua 5.1" },
				GetLocale = { type = "string", value = "zhTW" },
				GetCurrentRegion = { type = "absent" },
				GetExpansionLevel = { type = "error", value = "boom%7Cx" },
				IsTestBuild = { type = "boolean", value = false },
			}
			assert.are.same(expected, Identify.collectClient().extra)
		end)
	end)

	describe("collectLoadedAddOns", function()
		it("回傳清單總數與已載入的插件名", function()
			local addOnCount, loadedAddOns = Identify.collectLoadedAddOns()
			assert.are.equal(3, addOnCount)
			assert.are.same({ "Yildun", "Third%7CAddOn" }, loadedAddOns)
		end)

		it("記下兩個函式的回傳形，不保存插件名、標題與說明", function()
			-- 三項文字都是全大寫：確認是依位置擋下，不是因為不像代碼。
			environment.addOns[1].name = "UPPERCASE"
			Identify.collectLoadedAddOns()
			local information = YildunScanDB.probes["addon-list/GetAddOnInfo"]
			assert.are.equal(7, information.returnCount)
			assert.are.equal("-,-,-,true,INSECURE,INSECURE,false", information.values)
			local loaded = YildunScanDB.probes["addon-list/IsAddOnLoaded"]
			assert.are.equal("true,true", loaded.shapes)
		end)

		it("沒有 C_AddOns 時改用舊的全域函式", function()
			_G.GetNumAddOns = C_AddOns.GetNumAddOns
			_G.GetAddOnInfo = C_AddOns.GetAddOnInfo
			_G.IsAddOnLoaded = C_AddOns.IsAddOnLoaded
			_G.C_AddOns = nil
			local addOnCount, loadedAddOns = Identify.collectLoadedAddOns()
			assert.are.equal(3, addOnCount)
			assert.are.same({ "Yildun", "Third%7CAddOn" }, loadedAddOns)
		end)

		it("缺任何一個函式時記 absent，沒有總數", function()
			for _, name in ipairs({ "GetNumAddOns", "GetAddOnInfo", "IsAddOnLoaded" }) do
				local original = C_AddOns[name]
				C_AddOns[name] = nil
				YildunScanDB.probes = {}
				local addOnCount, loadedAddOns = Identify.collectLoadedAddOns()
				C_AddOns[name] = original
				assert.is_nil(addOnCount)
				assert.are.same({}, loadedAddOns)
				assert.are.equal("absent", YildunScanDB.probes["addon-list/functions"].note)
			end
		end)

		it("總數讀不到或不是數字時記 unusable，沒有總數", function()
			local function returnText()
				return "3"
			end
			for _, replacement in ipairs({ fail, returnText }) do
				C_AddOns.GetNumAddOns = replacement
				YildunScanDB.probes = {}
				local addOnCount, loadedAddOns = Identify.collectLoadedAddOns()
				assert.is_nil(addOnCount)
				assert.are.same({}, loadedAddOns)
				assert.are.equal("unusable", YildunScanDB.probes["addon-list/GetNumAddOns"].note)
			end
		end)

		it("清單為空時總數為 0，不呼叫另外兩個函式", function()
			environment.addOns = {}
			YildunScanDB.probes = {}
			local addOnCount, loadedAddOns = Identify.collectLoadedAddOns()
			assert.are.equal(0, addOnCount)
			assert.are.same({}, loadedAddOns)
			assert.are.same({}, YildunScanDB.probes)
		end)

		it("單一插件讀取拋錯或名稱不是字串時略過，其餘照記", function()
			for _, functionName in ipairs({ "GetAddOnInfo", "IsAddOnLoaded" }) do
				local original = C_AddOns[functionName]
				C_AddOns[functionName] = function(index)
					if index == 1 then
						error("讀不到")
					end
					return original(index)
				end
				local addOnCount, loadedAddOns = Identify.collectLoadedAddOns()
				C_AddOns[functionName] = original
				assert.are.equal(3, addOnCount)
				assert.are.same({ "Third%7CAddOn" }, loadedAddOns)
			end
			environment.addOns[1].name = 42
			local _, loadedAddOns = Identify.collectLoadedAddOns()
			assert.are.same({ "Third%7CAddOn" }, loadedAddOns)
		end)
	end)

	it("探測時先執行 identify 階段，把識別與插件清單寫進存檔", function()
		assert.is_true(namespace.Driver.startScan())
		environment:updateUntil(function()
			return YildunScanDB.complete
		end, 100)
		assert.is_true(YildunScanDB.complete)
		local phase = YildunScanDB.run.phases[1]
		assert.are.equal("identify", phase.name)
		assert.are.equal("done", phase.status)
		assert.are.equal("12.0.7-65000", YildunScanDB.client.buildKey)
		assert.are.equal(3, YildunScanDB.run.addOnCount)
		assert.are.same({ "Yildun", "Third%7CAddOn" }, YildunScanDB.run.loadedAddOns)
		assert.is_true(namespace.Store.isCompleteForBuild(Identify.buildKey()))
	end)
end)
