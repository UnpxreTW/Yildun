-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 紀錄編碼與 chunk 累積。純 Lua，不碰遊戲 API，可離線測試。
--
-- 寫進 SavedVariables 的字串只含可列印 ASCII，且不含雙引號、反斜線與換行，
-- 因此不依賴客戶端寫入檔案時的跳脫方式。格式：
--   chunk  ＝ 若干筆 record，每筆以 ";" 結尾
--   record ＝ 以 "|" 分隔的 field
--   field  ＝ atom、path 或 number
--   atom   ＝ 安全字元（英文字母、數字、底線、句點、連字號、空格）原樣保留，其餘位元組寫成 "%" 加兩位大寫十六進位
--   path   ＝ 以 "/" 相接的 atom；數字鍵寫成 "#" 後接數字
--   number ＝ "%.17g" 格式化的數字文字，另有 "nan"、"inf"、"-inf"

local _, private = ...

---@class YildunEncode
local Encode = {}
private.Encode = Encode

---每個 chunk 累積到約 32 KiB 就收尾；單一紀錄超過上限時自成一個 chunk。
Encode.CHUNK_LIMIT_BYTES = 32 * 1024
---錯誤訊息保存前截斷的位元組數。
Encode.ERROR_TEXT_LIMIT_BYTES = 200

local UNSAFE_CHARACTER_PATTERN = "[^A-Za-z0-9_%.%- ]"
local NOT_PRINTABLE_PATTERN = "[^ -~]"
local QUOTE = string.char(34)
local BACKSLASH = string.char(92)

local function escapeCharacter(character)
	return string.format("%%%02X", string.byte(character))
end

---把任意純量轉成只含安全字元的 atom。
---@param value string|number|boolean
---@return string
function Encode.atom(value)
	local encoded = string.gsub(tostring(value), UNSAFE_CHARACTER_PATTERN, escapeCharacter)
	return encoded
end

---把數字轉成固定格式的文字。
---@param value number
---@return string
function Encode.number(value)
	if value ~= value then
		return "nan"
	elseif value == math.huge then
		return "inf"
	elseif value == -math.huge then
		return "-inf"
	end
	return string.format("%.17g", value)
end

---把路徑的各段轉成以 "/" 相接的文字；數字鍵寫成 "#" 後接數字。
---@param segments (string|number)[]
---@return string
function Encode.path(segments)
	local parts = {}
	for index, segment in ipairs(segments) do
		if type(segment) == "number" then
			parts[index] = "#" .. Encode.number(segment)
		else
			parts[index] = Encode.atom(segment)
		end
	end
	return table.concat(parts, "/")
end

---把錯誤訊息截斷後轉成 atom。
---@param message any
---@return string
function Encode.errorText(message)
	return Encode.atom(string.sub(tostring(message), 1, Encode.ERROR_TEXT_LIMIT_BYTES))
end

---已編碼的欄位能否直接放進紀錄：只含可列印 ASCII，且不含紀錄分隔符、雙引號與反斜線。
---@param field any
---@return boolean
function Encode.isSafeField(field)
	if type(field) ~= "string" then
		return false
	end
	if string.find(field, NOT_PRINTABLE_PATTERN) or string.find(field, "[|;]") then
		return false
	end
	if string.find(field, QUOTE, 1, true) or string.find(field, BACKSLASH, 1, true) then
		return false
	end
	return true
end

---@class YildunSection
---@field recordCount integer
---@field byteCount integer 全部 chunk 的位元組數合計
---@field chunkLengths integer[] 各 chunk 的長度
---@field chunks string[]

---@class YildunSectionWriter
---@field chunkLimitBytes integer
---@field recordCount integer
---@field chunks string[]
---@field pending string[]
---@field pendingByteCount integer
local SectionWriter = {}
SectionWriter.__index = SectionWriter

---建立一個段的寫入器。
---@param chunkLimitBytes? integer 每個 chunk 的位元組上限，預設 `Encode.CHUNK_LIMIT_BYTES`
---@return YildunSectionWriter
function Encode.newSectionWriter(chunkLimitBytes)
	local writer = setmetatable({}, SectionWriter)
	writer.chunkLimitBytes = chunkLimitBytes or Encode.CHUNK_LIMIT_BYTES
	writer.recordCount = 0
	writer.chunks = {}
	writer.pending = {}
	writer.pendingByteCount = 0
	return writer
end

---加入一筆紀錄。
---
---Important: 各欄位必須先經 `Encode.atom`、`Encode.path` 或 `Encode.number` 編碼；未編碼的欄位屬程式錯誤、直接拋錯。
---@param fields string[] 已編碼的欄位
function SectionWriter:addRecord(fields)
	for index, field in ipairs(fields) do
		if not Encode.isSafeField(field) then
			error("第 " .. index .. " 個欄位未經編碼，含紀錄分隔符或需跳脫的字元", 2)
		end
	end
	local record = table.concat(fields, "|") .. ";"
	if self.pendingByteCount > 0 and self.pendingByteCount + #record > self.chunkLimitBytes then
		self:flushChunk()
	end
	self.pending[#self.pending + 1] = record
	self.pendingByteCount = self.pendingByteCount + #record
	self.recordCount = self.recordCount + 1
end

---把累積中的紀錄收成一個 chunk。
function SectionWriter:flushChunk()
	if self.pendingByteCount == 0 then
		return
	end
	self.chunks[#self.chunks + 1] = table.concat(self.pending)
	self.pending = {}
	self.pendingByteCount = 0
end

---收尾並回傳可存進 SavedVariables 的段。
---@return YildunSection
function SectionWriter:finish()
	self:flushChunk()
	local section = {}
	section.recordCount = self.recordCount
	section.byteCount = 0
	section.chunkLengths = {}
	section.chunks = self.chunks
	for index, chunk in ipairs(self.chunks) do
		section.chunkLengths[index] = #chunk
		section.byteCount = section.byteCount + #chunk
	end
	return section
end
