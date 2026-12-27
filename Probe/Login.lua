-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 插件載入的實測項目：記下 ADDON_LOADED 與 PLAYER_LOGIN 抵達當下的載入階段，並以本插件名呼叫 GetAddOnInfo 與 IsAddOnLoaded、記下回傳形。
--
-- Important: 本檔在 toc 中必須排在 Core/Driver.lua 之後。先由 Driver 的處理函式接上資料表、留下事件抵達當下的階段，這裡才記得到。
-- Note: PLAYER_LOGIN 若先於本插件的 ADDON_LOADED 抵達，當時還沒有資料表、不會留下紀錄；隨後的 ADDON_LOADED 會記成 login（正常為 files），可據此判讀。

local _, private = ...

local PROBE_NAME = "addon-load"

local function recordAddOnFunction(functionName, keepValue)
	local addOnFunction = private.resolveFunction("C_AddOns." .. functionName, functionName)
	if not addOnFunction then
		private.Registry.recordFact(PROBE_NAME, functionName, "absent")
		return
	end
	-- pcall：實測項目要記下呼叫成功或失敗本身，失敗也是結果。
	private.Registry.recordCall(PROBE_NAME, functionName, keepValue, pcall(addOnFunction, private.addonName))
end

private.Driver.registerHandler("ADDON_LOADED", function(loadedName)
	if loadedName ~= private.addonName then
		return
	end
	private.Registry.recordFact(PROBE_NAME, "ADDON_LOADED", private.stageAtEvent)
	recordAddOnFunction("GetAddOnInfo", private.Registry.keepAddOnInformationCode)
	recordAddOnFunction("IsAddOnLoaded")
end)

private.Driver.registerHandler("PLAYER_LOGIN", function()
	private.Registry.recordFact(PROBE_NAME, "PLAYER_LOGIN", private.stageAtEvent)
end)
