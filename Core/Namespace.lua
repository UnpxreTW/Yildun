-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 插件命名空間：版本常數與跨檔共用的全域查詢工具。

local addonName, private = ...

---@type string
private.addonName = addonName
---@type string
private.VERSION = "0.0.1"
---@type integer
---探測資料的紀錄格式版本；格式一改就加一，開發機的讀取端依此選解碼器。
private.FORMAT_VERSION = 1
---@type "loading"|"files"|"addonLoaded"|"login"
---載入階段："loading" → "files"（全部檔案執行完）→ "addonLoaded" → "login"。
private.loadStage = "loading"
---@type string|nil
---最近一次載入事件抵達、階段尚未推進前的值；載入實測項目讀這個。
private.stageAtEvent = nil
---@type string[]
---本插件與伴隨插件自己建的全域；開發機比對時據此剔除。
private.OWN_GLOBALS = {
	"Yildun", -- 對外 API 表
	"YildunScanDB", -- 探測資料（SavedVariables）
	"SLASH_YILDUN1", -- 斜線指令
	"YildunStorageProbeLadder", -- 實測寫入檔案用插件的階梯字串（SavedVariables）
	"YildunStorageProbeSample", -- 實測寫入檔案用插件的位元組樣本（SavedVariables）
}

local function indexTable(container, key)
	return container[key]
end

---以字串查全域。
---
---Important: 未證實存在的全域一律經這裡查，不直接寫出名稱；直接寫出的名稱在客戶端沒有時，對它索引或呼叫會拋錯。
---@param name string 全域名
---@return any value 不存在或讀取失敗時為 nil
function private.lookup(name)
	-- pcall：受限物件的讀取可能拋錯，讀不到一律當作不存在。
	local succeeded, value = pcall(indexTable, _G, name)
	if succeeded then
		return value
	end
	return nil
end

---以點分路徑查全域，例 `C_AddOns.GetAddOnInfo`。
---@param path string 點分路徑
---@return any value 任一段不存在、不是表或讀取失敗時為 nil
function private.lookupPath(path)
	local value = _G
	local segmentCount = 0
	for segment in string.gmatch(path, "[^%.]+") do
		if type(value) ~= "table" then
			return nil
		end
		-- pcall：受限物件或帶 metatable 的表在讀取時可能拋錯，讀不到一律當作不存在。
		local succeeded, child = pcall(indexTable, value, segment)
		if not succeeded then
			return nil
		end
		value = child
		segmentCount = segmentCount + 1
	end
	if segmentCount == 0 then
		return nil
	end
	return value
end

---先查命名空間內的函式，沒有再查舊的全域函式。
---@param path string 點分路徑，例 `C_AddOns.GetAddOnInfo`
---@param fallbackName? string 舊的全域函式名，例 `GetAddOnInfo`
---@return function|nil
function private.resolveFunction(path, fallbackName)
	local value = private.lookupPath(path)
	if type(value) == "function" then
		return value
	end
	if fallbackName then
		value = private.lookup(fallbackName)
		if type(value) == "function" then
			return value
		end
	end
	return nil
end

---目前的 Unix 時間（秒）；客戶端沒有 `time` 時回 0。
---@return number
function private.now()
	local timeFunction = private.lookup("time")
	if type(timeFunction) == "function" then
		return timeFunction()
	end
	return 0
end

---在聊天視窗印一行帶插件名的訊息。
---@param message string
function private.print(message)
	print("Yildun：" .. message)
end
