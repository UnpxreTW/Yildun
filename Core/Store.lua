-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- YildunScanDB 的建立、清除與段寫入。

local _, private = ...

---@class YildunTypedValue
---@field type string type() 的結果；查無該函式時為 "absent"、呼叫失敗時為 "error"
---@field value? string|number|boolean 只在型別為字串、數字、布林或 "error" 時保存；字串一律先經 `Encode.atom`

---@class YildunClientInformation
---@field buildKey string 版本字串與 build 號組成的識別鍵；判斷這個 build 是否已探測過
---@field buildInformationCount integer select("#", GetBuildInfo())
---@field buildInformation YildunTypedValue[] GetBuildInfo() 的全部回傳，依位置
---@field buildInformationError? string GetBuildInfo 不存在（"absent"）或呼叫失敗（經 `Encode.errorText`）
---@field extra table<string, YildunTypedValue> 其餘識別值；鍵＝取值的函式名或全域名

---@class YildunPhaseStatus
---@field name string
---@field status "done"|"failed"
---@field detail? string 失敗訊息（經 `Encode.errorText`）
---@field elapsedMilliseconds? number 沒有計時函式時不記
---@field frames integer 用掉的畫格數

---@class YildunRunInformation
---@field startedAt number
---@field finishedAt? number
---@field phases YildunPhaseStatus[] 依執行順序
---@field frames? integer 整趟用掉的畫格數
---@field elapsedMilliseconds? number 整趟耗時；沒有計時函式時不記
---@field budget table 計時來源與每畫格預算
---@field addOnCount? integer 插件清單的總數
---@field loadedAddOns? string[] 探測當下已載入的插件名（經 `Encode.atom`；不在遊戲內分辨內建與否）
---@field ownGlobals string[] 本插件與伴隨插件自己建的全域名

---@class YildunScanDatabase
---@field formatVersion integer 紀錄格式版本
---@field addonVersion string 最後一次載入時的插件版本，不代表探測當時的版本
---@field client? YildunClientInformation
---@field run? YildunRunInformation
---@field sections table<string, YildunSection> 鍵＝段名
---@field probes table<string, YildunProbeRecord> 實測項目紀錄；鍵＝「實測項目代號/子情境」，同鍵覆寫
---@field complete boolean 整趟探測跑完才設為 true；缺或 false＝尚未探測或中途中斷

---@class YildunStore
local Store = {}
private.Store = Store

---@type YildunScanDatabase|nil
Store.database = nil

local function wipe(container)
	for key in pairs(container) do
		container[key] = nil
	end
end

---接上 SavedVariables 載入的表並補齊必要欄位。
---
---Note: 紀錄格式版本不同的舊資料無法與新資料並存，就地清空（實測項目紀錄一併清掉）；就地清空讓全域與 `Store.database` 指向同一張表。
---Important: 第一次執行或存檔值不是表時會回傳新表，呼叫端必須把回傳值指回全域：`YildunScanDB = Store.attach(YildunScanDB)`。
---@param database any SavedVariables 載入的值；第一次執行時為 nil
---@return YildunScanDatabase
function Store.attach(database)
	if type(database) ~= "table" then
		database = {}
	elseif database.formatVersion ~= private.FORMAT_VERSION then
		wipe(database)
	end
	database.formatVersion = private.FORMAT_VERSION
	database.addonVersion = private.VERSION
	if type(database.sections) ~= "table" then
		database.sections = {}
	end
	if type(database.probes) ~= "table" then
		database.probes = {}
	end
	if database.complete ~= true then
		database.complete = false
	end
	Store.database = database
	return database
end

---清掉探測結果（`client`、`run`、`sections`），保留實測項目紀錄；重跑探測前呼叫。
function Store.resetScan()
	local database = Store.database
	database.client = nil
	database.run = nil
	database.sections = {}
	database.complete = false
end

---清空整份資料，只留必要欄位。
function Store.clear()
	local database = Store.database
	wipe(database)
	Store.attach(database)
end

---寫入一個段。
---@param name string 段名
---@param section YildunSection
function Store.writeSection(name, section)
	Store.database.sections[name] = section
end

---這個 build 是否已有完整的探測紀錄。
---@param buildKey string
---@return boolean
function Store.isCompleteForBuild(buildKey)
	local database = Store.database
	if not database or database.complete ~= true then
		return false
	end
	local client = database.client
	return type(client) == "table" and client.buildKey == buildKey
end
