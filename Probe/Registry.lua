-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 實測項目紀錄的唯一出口：把原始回傳轉成以型別、個數與值類別為主的紀錄。
--
-- Important: 實測項目不保存讀到的值。例外只有三種：布林、結構性代碼（例：原因碼、列舉數值）、客戶端識別欄；
-- 布林的值類別就是原值，其餘要保存哪些位置的值由呼叫端以 keepValue 指定。
-- 角色名、伺服器名、GUID、帳號、金額、物品與信件內容一律不存。
--
-- Warning: 失敗訊息會截斷後保存；函式若把參數寫進錯誤訊息，參數會跟著進存檔，因此不要以角色名或 GUID 等個人資料當參數。

local _, private = ...

---@class YildunProbeRecord
---@field probe string 描述性代號，例 "addon-load"
---@field case string 子情境，例 "GetAddOnInfo"
---@field seenCount integer 同一個「代號/子情境」被記過幾次
---@field variants? string 每次結果改變時的前一筆摘要，由舊到新、至多 4 個，以分號相接
---@field succeeded boolean `pcall` 是否成功；`recordFact` 一律為 true
---@field errorText? string 失敗訊息（經 `Encode.errorText`）；受限時為 "secret"，無法轉成文字時為型別名
---@field returnCount? integer
---@field returnTypes? string 各回傳的 type()，以逗號相接
---@field shapes? string 各回傳的值類別，以逗號相接
---@field keys? string 第一個回傳為不受限的表時的「欄位名:型別」（見 `Registry.keysOf`），以逗號相接；不含值
---@field values? string keepValue 允許保存的值（經 `Encode.atom`），其餘位置寫 "-"，以逗號相接
---@field note? string 經 `Encode.atom`

---@class YildunRegistry
local Registry = {}
private.Registry = Registry

---一筆紀錄保留的舊結果摘要數。
Registry.MAXIMUM_VARIANTS = 4
---表的「欄位名:型別」最多記幾項。
Registry.MAXIMUM_KEYS = 64

-- GetAddOnInfo 的前三個回傳是插件名、標題與說明。
local ADDON_TEXT_RETURN_COUNT = 3

local function isSecret(value)
	local isSecretValue = private.lookup("issecretvalue")
	if type(isSecretValue) == "function" then
		-- pcall：判斷函式可能對特定型別拋錯，拋錯時改問下一個判斷函式。
		local succeeded, secret = pcall(isSecretValue, value)
		if succeeded and secret == true then
			return true
		end
	end
	local canAccessValue = private.lookup("canaccessvalue")
	if type(canAccessValue) == "function" then
		-- pcall：同上，拋錯時當作可讀取。
		local succeeded, accessible = pcall(canAccessValue, value)
		if succeeded and accessible == false then
			return true
		end
	end
	return false
end

local function isZero(value)
	return value == 0
end

local function isEmpty(value)
	return #value == 0
end

local function countFields(container)
	local count = 0
	for _ in pairs(container) do
		count = count + 1
	end
	return count
end

---把一個值轉成值類別；布林以外不保留值本身。
---@param value any
---@return string shape "nil"、"secret"、"true"／"false"、"zero"／"nonzero"、"empty"／"nonempty"、"table:<欄位數>" 或型別名
function Registry.shape(value)
	-- 以 type() 判斷，不直接與 nil 比較：受限的值可能在比較時拋錯。
	if type(value) == "nil" then
		return "nil"
	end
	if isSecret(value) then
		return "secret"
	end
	local valueType = type(value)
	if valueType == "boolean" then
		return tostring(value)
	end
	-- 以下的比較、長度與走訪都包在 pcall 內：受限的值可能在這些操作上拋錯，拋錯時只記型別名。
	if valueType == "number" then
		local succeeded, zero = pcall(isZero, value)
		if succeeded then
			return zero and "zero" or "nonzero"
		end
	elseif valueType == "string" then
		local succeeded, empty = pcall(isEmpty, value)
		if succeeded then
			return empty and "empty" or "nonempty"
		end
	elseif valueType == "table" then
		local succeeded, count = pcall(countFields, value)
		if succeeded then
			return "table:" .. count
		end
	end
	return valueType
end

local function keyName(key)
	local keyType = type(key)
	-- 鍵可能就是資料（例：以角色名、GUID 或物品編號為鍵的表），只有小寫開頭的英數識別字才當成欄位名保存。
	if keyType == "string" and string.find(key, "^[a-z][A-Za-z0-9]*$") then
		return key
	end
	return "<" .. keyType .. ">"
end

local function collectKeys(container)
	local keys = {}
	local seen = {}
	for key, value in pairs(container) do
		local entry = keyName(key) .. ":" .. type(value)
		if not seen[entry] then
			seen[entry] = true
			keys[#keys + 1] = entry
		end
	end
	-- 先全部排序再截斷：讓同一個表每次得到同一串文字，免得走訪順序不同被誤判成結果改變。
	table.sort(keys)
	local kept = {}
	for index = 1, math.min(#keys, Registry.MAXIMUM_KEYS) do
		kept[index] = keys[index]
	end
	return table.concat(kept, ",")
end

---表的「欄位名:型別」清單；不含值。小寫開頭的英數識別字以外的鍵只記型別名（例 `<number>:table`），相同的項目只列一次。
---
---Warning: 分不出欄位名與小寫英數的資料，不可用在以使用者自取名稱（例：頻道名、設定檔名）為鍵的表上。
---@param container table
---@return string|nil keys 走訪失敗時為 nil
function Registry.keysOf(container)
	-- pcall：受限的表在走訪時可能拋錯。
	local succeeded, keys = pcall(collectKeys, container)
	if succeeded then
		return keys
	end
	return nil
end

---keepValue 的常用形：布林、數字與只由大寫字母與底線組成的代碼（例：原因碼）保存值，其餘不保存值。
---
---Warning: 不看數字與代碼的意義，不可用在會回傳金額、物品編號或名稱的函式上。
---@param _ integer 回傳位置
---@param value any
---@return boolean
function Registry.keepCode(_, value)
	local valueType = type(value)
	if valueType == "boolean" or valueType == "number" then
		return true
	end
	return valueType == "string" and string.find(value, "^[A-Z_]+$") ~= nil
end

---GetAddOnInfo 用的 keepValue：不保存插件名、標題與說明，其餘同 `Registry.keepCode`。
---@param index integer 回傳位置
---@param value any
---@return boolean
function Registry.keepAddOnInformationCode(index, value)
	return index > ADDON_TEXT_RETURN_COUNT and Registry.keepCode(index, value)
end

local function encodeKeptValue(keepValue, index, value)
	if keepValue(index, value) then
		return private.Encode.atom(tostring(value))
	end
	return "-"
end

local function failureText(message)
	if isSecret(message) then
		return "secret"
	end
	-- pcall：錯誤物件轉字串時可能拋錯，拋錯時只記型別名。
	local succeeded, text = pcall(private.Encode.errorText, message)
	if succeeded then
		return text
	end
	return type(message)
end

local function summarize(record)
	local parts = {}
	parts[1] = tostring(record.succeeded)
	parts[2] = record.returnTypes or ""
	parts[3] = record.shapes or ""
	parts[4] = record.keys or ""
	parts[5] = record.values or ""
	parts[6] = record.errorText or ""
	parts[7] = record.note or ""
	return table.concat(parts, "|")
end

local function appendVariant(variants, summary)
	local list = {}
	if type(variants) == "string" then
		for item in string.gmatch(variants, "[^;]+") do
			list[#list + 1] = item
		end
	end
	list[#list + 1] = summary
	while #list > Registry.MAXIMUM_VARIANTS do
		table.remove(list, 1)
	end
	return table.concat(list, ";")
end

---保存一筆紀錄：同一個「代號/子情境」只留最後一筆，結果改變時把上一筆的摘要接進 variants。
---@param probe string
---@param case string
---@param record table
function Registry.store(probe, case, record)
	local database = private.Store.database
	if not database then
		return
	end
	record.probe = private.Encode.atom(probe)
	record.case = private.Encode.atom(case)
	record.seenCount = 1
	local key = record.probe .. "/" .. record.case
	local previous = database.probes[key]
	if type(previous) == "table" then
		record.seenCount = (tonumber(previous.seenCount) or 0) + 1
		record.variants = previous.variants
		local previousSummary = summarize(previous)
		if previousSummary ~= summarize(record) then
			record.variants = appendVariant(previous.variants, previousSummary)
		end
	end
	database.probes[key] = record
end

---記一筆不帶回傳值的事實，例「收到某事件」。
---@param probe string
---@param case string
---@param note? string
---@return YildunProbeRecord
function Registry.recordFact(probe, case, note)
	local record = {}
	record.succeeded = true
	if note ~= nil then
		record.note = private.Encode.atom(note)
	end
	Registry.store(probe, case, record)
	return record
end

---記一次 `pcall` 的結果。用法：`Registry.recordCall(probe, case, keepValue, pcall(probedFunction, ...))`。
---
---Warning: 第一個回傳是表時會自動記欄位名，不可用在回傳「以使用者自取名稱為鍵的表」的函式上（見 `Registry.keysOf`）。
---@param probe string
---@param case string
---@param keepValue? fun(index: integer, value: any): boolean 回 true 的位置才保存值
---@param succeeded boolean pcall 的第一個回傳
---@param ... any pcall 的其餘回傳
---@return YildunProbeRecord
function Registry.recordCall(probe, case, keepValue, succeeded, ...)
	local record = {}
	record.succeeded = succeeded == true
	if not record.succeeded then
		local message = ...
		record.errorText = failureText(message)
		Registry.store(probe, case, record)
		return record
	end
	local count = select("#", ...)
	local results = { ... }
	local types = {}
	local shapes = {}
	local values = {}
	for index = 1, count do
		local value = results[index]
		types[index] = type(value)
		shapes[index] = Registry.shape(value)
		if keepValue then
			values[index] = "-"
			-- 已認定為受限的值不交給 keepValue，一律不保存。
			if shapes[index] ~= "secret" then
				-- pcall：判斷函式認不出的受限值，在判斷或轉字串時可能拋錯，拋錯時不保存。
				local kept, encoded = pcall(encodeKeptValue, keepValue, index, value)
				if kept then
					values[index] = encoded
				end
			end
		end
	end
	record.returnCount = count
	record.returnTypes = table.concat(types, ",")
	record.shapes = table.concat(shapes, ",")
	if keepValue then
		record.values = table.concat(values, ",")
	end
	if type(results[1]) == "table" and shapes[1] ~= "secret" then
		record.keys = Registry.keysOf(results[1])
	end
	Registry.store(probe, case, record)
	return record
end
