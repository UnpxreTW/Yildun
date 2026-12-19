-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 插件載入的實測項目：記錄本插件以單一 toc 在這個客戶端是否載入、各載入事件抵達當下的載入階段，以及插件資訊函式的回傳形。

local _, ns = ...

local PROBE_NAME = "addon-load"
local keepCode = ns.Registry.keepCode

ns.Driver.registerHandler("ADDON_LOADED", function(loadedName)
	if loadedName ~= ns.addonName then
		return
	end
	ns.Registry.recordFact(PROBE_NAME, "ADDON_LOADED", ns.stageAtEvent)
	local getAddOnInfo = ns.resolveFunction("C_AddOns.GetAddOnInfo", "GetAddOnInfo")
	if getAddOnInfo then
		-- pcall：實測項目要記下呼叫成功或失敗本身，失敗也是結果。
		ns.Registry.recordCall(PROBE_NAME, "GetAddOnInfo", keepCode, pcall(getAddOnInfo, ns.addonName))
	else
		ns.Registry.recordFact(PROBE_NAME, "GetAddOnInfo", "absent")
	end
	local isAddOnLoaded = ns.resolveFunction("C_AddOns.IsAddOnLoaded", "IsAddOnLoaded")
	if isAddOnLoaded then
		-- pcall：同上。
		ns.Registry.recordCall(PROBE_NAME, "IsAddOnLoaded", keepCode, pcall(isAddOnLoaded, ns.addonName))
	else
		ns.Registry.recordFact(PROBE_NAME, "IsAddOnLoaded", "absent")
	end
end)

ns.Driver.registerHandler("PLAYER_LOGIN", function()
	ns.Registry.recordFact(PROBE_NAME, "PLAYER_LOGIN", ns.stageAtEvent)
end)
