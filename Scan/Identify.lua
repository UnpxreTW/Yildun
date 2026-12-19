-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 客戶端識別：GetBuildInfo() 的全部回傳、其他識別值與已載入的插件清單。不記角色、伺服器與帳號。

local _, ns = ...

---@class YildunIdentify
local Identify = {}
ns.Identify = Identify

-- 其他識別值：以呼叫函式取得者。
local IDENTITY_FUNCTIONS = { "GetLocale", "GetCurrentRegion", "GetExpansionLevel", "IsTestBuild" }

local function pack(...)
	return { count = select("#", ...), ... }
end

---把一個值轉成保存形：字串經 `Encode.atom`，數字與布林原樣（非有限數字轉成文字）。
---@param value any
---@return YildunTypedValue
function Identify.typedValue(value)
	local typed = {}
	typed.type = type(value)
	if typed.type == "string" then
		typed.value = ns.Encode.atom(value)
	elseif typed.type == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			typed.value = ns.Encode.number(value)
		else
			typed.value = value
		end
	elseif typed.type == "boolean" then
		typed.value = value
	end
	return typed
end

local function errorValue(message)
	local typed = {}
	typed.type = "error"
	typed.value = ns.Encode.errorText(message)
	return typed
end

local function absentValue()
	local typed = {}
	typed.type = "absent"
	return typed
end

---這個 build 的識別鍵：版本字串與 build 號。
---@return string
function Identify.buildKey()
	local getBuildInfo = ns.lookup("GetBuildInfo")
	if type(getBuildInfo) ~= "function" then
		return "unknown"
	end
	-- pcall：識別失敗不該擋住探測本身，失敗時退回固定字串。
	local ok, version, build = pcall(getBuildInfo)
	if not ok then
		return "unknown"
	end
	return ns.Encode.atom(tostring(version) .. "-" .. tostring(build))
end

---收集客戶端識別。
---@return YildunClientInfo
function Identify.collectClient()
	local client = {}
	client.buildKey = Identify.buildKey()
	client.buildInfoCount = 0
	client.buildInfo = {}
	client.extra = {}
	local getBuildInfo = ns.lookup("GetBuildInfo")
	if type(getBuildInfo) == "function" then
		-- pcall：不假設回傳個數與型別，失敗也照記。
		local results = pack(pcall(getBuildInfo))
		if results[1] then
			client.buildInfoCount = results.count - 1
			for index = 1, client.buildInfoCount do
				client.buildInfo[index] = Identify.typedValue(results[index + 1])
			end
		else
			client.buildInfoError = ns.Encode.errorText(results[2])
		end
	else
		client.buildInfoError = "absent"
	end
	client.extra["_VERSION"] = Identify.typedValue(ns.lookup("_VERSION"))
	for _, name in ipairs(IDENTITY_FUNCTIONS) do
		local identityFunction = ns.lookup(name)
		if type(identityFunction) ~= "function" then
			client.extra[name] = absentValue()
		else
			-- pcall：個別識別值讀不到只記錯誤，不影響其他欄位。
			local ok, value = pcall(identityFunction)
			if ok then
				client.extra[name] = Identify.typedValue(value)
			else
				client.extra[name] = errorValue(value)
			end
		end
	end
	return client
end

---收集探測當下已載入的插件名。不在遊戲內分辨內建與否，留給開發機判斷。
---@return integer|nil addOnCount 插件清單的總數；查不到清單函式時為 nil
---@return string[] loadedAddOns 經 `Encode.atom` 的插件名
function Identify.collectLoadedAddOns()
	local loaded = {}
	local getNumAddOns = ns.resolveFunction("C_AddOns.GetNumAddOns", "GetNumAddOns")
	local getAddOnInfo = ns.resolveFunction("C_AddOns.GetAddOnInfo", "GetAddOnInfo")
	local isAddOnLoaded = ns.resolveFunction("C_AddOns.IsAddOnLoaded", "IsAddOnLoaded")
	if not getNumAddOns or not getAddOnInfo or not isAddOnLoaded then
		ns.Registry.recordFact("addon-list", "functions", "absent")
		return nil, loaded
	end
	-- pcall：插件清單函式在某些客戶端可能拋錯，拋錯時只記一筆、不擋探測。
	local countOk, addOnCount = pcall(getNumAddOns)
	if not countOk or type(addOnCount) ~= "number" then
		ns.Registry.recordFact("addon-list", "GetNumAddOns", "unusable")
		return nil, loaded
	end
	if addOnCount >= 1 then
		-- pcall：實測項目要記下呼叫成功或失敗本身，失敗也是結果。
		ns.Registry.recordCall("addon-list", "GetAddOnInfo", ns.Registry.keepCode, pcall(getAddOnInfo, 1))
		ns.Registry.recordCall("addon-list", "IsAddOnLoaded", ns.Registry.keepCode, pcall(isAddOnLoaded, 1))
	end
	for index = 1, addOnCount do
		-- pcall：單一插件的資訊讀不到就略過該筆。
		local infoOk, name = pcall(getAddOnInfo, index)
		local loadedOk, isLoaded = pcall(isAddOnLoaded, index)
		if infoOk and loadedOk and isLoaded and type(name) == "string" then
			loaded[#loaded + 1] = ns.Encode.atom(name)
		end
	end
	return addOnCount, loaded
end

ns.Driver.registerPhase("identify", function()
	local units = {}
	units[1] = function()
		ns.Store.database.client = Identify.collectClient()
	end
	units[2] = function()
		local runInfo = ns.Store.database.run
		runInfo.addOnCount, runInfo.loadedAddOns = Identify.collectLoadedAddOns()
	end
	return units
end)
