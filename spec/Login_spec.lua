-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

local Environment = dofile("spec/helpers/Environment.lua")

describe("插件載入的實測項目", function()
	local environment

	local function probe(case)
		return YildunScanDB.probes["addon-load/" .. case]
	end

	before_each(function()
		environment = Environment.new()
		environment:install()
		environment:addAddOn("SomeOtherAddOn", false)
		environment:addAddOn("Yildun", true)
		environment:loadAddOn("Yildun.toc", "Yildun")
	end)

	after_each(function()
		environment:uninstall()
	end)

	it("記下各載入事件抵達當下的載入階段", function()
		environment:fire("ADDON_LOADED", "Yildun")
		assert.are.equal("files", probe("ADDON_LOADED").note)
		assert.is_nil(probe("PLAYER_LOGIN"))
		environment:fire("PLAYER_LOGIN")
		assert.are.equal("addonLoaded", probe("PLAYER_LOGIN").note)
	end)

	it("PLAYER_LOGIN 先到時不留紀錄，隨後的 ADDON_LOADED 記成 login", function()
		environment:fire("PLAYER_LOGIN")
		environment:fire("ADDON_LOADED", "Yildun")
		assert.is_nil(probe("PLAYER_LOGIN"))
		assert.are.equal("login", probe("ADDON_LOADED").note)
	end)

	it("其他插件的 ADDON_LOADED 不記", function()
		environment:fire("ADDON_LOADED", "Yildun")
		YildunScanDB.probes = {}
		environment:fire("ADDON_LOADED", "SomeOtherAddOn")
		assert.are.same({}, YildunScanDB.probes)
	end)

	it("以本插件名查詢，記下回傳形，不保存插件名、標題與說明", function()
		local received = {}
		C_AddOns.GetAddOnInfo = function(name)
			received[#received + 1] = name
			return "UPPERCASE", "UPPERCASE", "NOTES", true, "DISABLED", "Not a code", false
		end
		C_AddOns.IsAddOnLoaded = function(name)
			received[#received + 1] = name
			return true, false
		end
		environment:fire("ADDON_LOADED", "Yildun")
		assert.are.same({ "Yildun", "Yildun" }, received)
		assert.is_true(probe("GetAddOnInfo").succeeded)
		assert.are.equal(7, probe("GetAddOnInfo").returnCount)
		assert.are.equal("-,-,-,true,DISABLED,-,false", probe("GetAddOnInfo").values)
		assert.are.equal("true,false", probe("IsAddOnLoaded").shapes)
	end)

	it("沒有 C_AddOns 時改用舊的全域函式", function()
		_G.GetAddOnInfo = C_AddOns.GetAddOnInfo
		_G.IsAddOnLoaded = C_AddOns.IsAddOnLoaded
		_G.C_AddOns = nil
		environment:fire("ADDON_LOADED", "Yildun")
		assert.are.equal(7, probe("GetAddOnInfo").returnCount)
		assert.are.equal("true,true", probe("IsAddOnLoaded").shapes)
	end)

	it("函式不存在時記 absent，拋錯時記錯誤訊息", function()
		C_AddOns.GetAddOnInfo = nil
		C_AddOns.IsAddOnLoaded = function()
			error("boom|x", 0)
		end
		environment:fire("ADDON_LOADED", "Yildun")
		assert.are.equal("absent", probe("GetAddOnInfo").note)
		assert.is_false(probe("IsAddOnLoaded").succeeded)
		assert.are.equal("boom%7Cx", probe("IsAddOnLoaded").errorText)
	end)
end)
