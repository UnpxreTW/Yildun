-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 插件載入的實測項目：記錄本插件以單一 toc 在這個客戶端是否載入、各載入事件抵達當下的載入階段，以及插件資訊函式的回傳形。

local _, private = ...

local PROBE_NAME = "addon-load"
local keepCode = private.Registry.keepCode

private.Driver.registerHandler("ADDON_LOADED", function(loadedName)
	if loadedName ~= private.addonName then
		return
	end
	private.Registry.recordFact(PROBE_NAME, "ADDON_LOADED", private.stageAtEvent)
	local getAddOnInfo = private.resolveFunction("C_AddOns.GetAddOnInfo", "GetAddOnInfo")
	if getAddOnInfo then
		-- pcall：實測項目要記下呼叫成功或失敗本身，失敗也是結果。
		private.Registry.recordCall(PROBE_NAME, "GetAddOnInfo", keepCode, pcall(getAddOnInfo, private.addonName))
	else
		private.Registry.recordFact(PROBE_NAME, "GetAddOnInfo", "absent")
	end
	local isAddOnLoaded = private.resolveFunction("C_AddOns.IsAddOnLoaded", "IsAddOnLoaded")
	if isAddOnLoaded then
		-- pcall：同上。
		private.Registry.recordCall(PROBE_NAME, "IsAddOnLoaded", keepCode, pcall(isAddOnLoaded, private.addonName))
	else
		private.Registry.recordFact(PROBE_NAME, "IsAddOnLoaded", "absent")
	end
end)

private.Driver.registerHandler("PLAYER_LOGIN", function()
	private.Registry.recordFact(PROBE_NAME, "PLAYER_LOGIN", private.stageAtEvent)
end)
