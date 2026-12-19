-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

local function loadRegistry()
	local namespace = {}
	local paths = { "Core/Namespace.lua", "Core/Encode.lua", "Core/Store.lua", "Probe/Registry.lua" }
	for _, path in ipairs(paths) do
		assert(loadfile(path))("Yildun", namespace)
	end
	namespace.Store.attach(nil)
	return namespace
end

describe("Registry", function()
	local namespace
	local Registry

	before_each(function()
		namespace = loadRegistry()
		Registry = namespace.Registry
	end)

	describe("shape", function()
		it("只回值類別、不回值", function()
			assert.are.equal("nil", Registry.shape(nil))
			assert.are.equal("true", Registry.shape(true))
			assert.are.equal("zero", Registry.shape(0))
			assert.are.equal("nonzero", Registry.shape(1234))
			assert.are.equal("empty", Registry.shape(""))
			assert.are.equal("nonempty", Registry.shape("角色名"))
			assert.are.equal("table:2", Registry.shape({ a = 1, b = 2 }))
			assert.are.equal("function", Registry.shape(print))
		end)

		it("判斷函式認定為受限的值記成 secret", function()
			local saved = _G.issecretvalue
			_G.issecretvalue = function(value)
				return value == 42
			end
			assert.are.equal("secret", Registry.shape(42))
			assert.are.equal("nonzero", Registry.shape(43))
			_G.issecretvalue = saved
		end)
	end)

	describe("recordCall", function()
		it("只記型別、個數與值類別，字串值不保存", function()
			local record = Registry.recordCall("unit", "read", nil, true, "某角色", 1500, nil)
			assert.is_true(record.ok)
			assert.are.equal(3, record.returnCount)
			assert.are.equal("string,number,nil", record.returnTypes)
			assert.are.equal("nonempty,nonzero,nil", record.shapes)
			assert.is_nil(record.values)
			for _, field in pairs(record) do
				if type(field) == "string" then
					assert.is_nil(string.find(field, "某角色", 1, true))
					assert.is_nil(string.find(field, "1500", 1, true))
				end
			end
		end)

		it("keepCode 只保存布林、數字與全大寫代碼", function()
			local keepCode = Registry.keepCode
			local record = Registry.recordCall("unit", "info", keepCode, true, "Name", true, "DEMAND_LOADED")
			assert.are.equal("-,true,DEMAND_LOADED", record.values)
		end)

		it("回傳表時只記欄位名與型別", function()
			local record = Registry.recordCall("unit", "table", nil, true, { name = "某角色", level = 80 })
			assert.are.equal("level:number,name:string", record.keys)
		end)

		it("欄位名先排序再截斷，非字串鍵只記型別名", function()
			local container = {}
			for index = 1, 70 do
				container["key" .. string.format("%03d", index)] = index
			end
			container[print] = true
			local keys = Registry.keysOf(container)
			local count = 0
			for _ in string.gmatch(keys, "[^,]+") do
				count = count + 1
			end
			assert.are.equal(Registry.MAXIMUM_KEYS, count)
			assert.are.equal("<function>:boolean,key001:number", string.sub(keys, 1, 32))
		end)

		it("呼叫失敗時記編碼過的錯誤訊息", function()
			local record = Registry.recordCall("unit", "fail", nil, false, "bad|thing")
			assert.is_false(record.ok)
			assert.are.equal("bad%7Cthing", record.errorText)
		end)
	end)

	describe("store", function()
		it("同鍵覆寫並累計次數；結果改變時保留舊摘要，至多四個", function()
			for count = 1, 6 do
				Registry.recordCall("unit", "count", nil, true, count == 3 and "x" or 1)
			end
			local record = namespace.Store.database.probes["unit/count"]
			assert.are.equal(6, record.seenCount)
			assert.are.equal("number", record.returnTypes)
			local variantCount = 0
			for _ in string.gmatch(record.variants, "[^;]+") do
				variantCount = variantCount + 1
			end
			assert.are.equal(2, variantCount)
		end)

		it("舊摘要超過上限時只留最新的四個", function()
			for count = 1, 7 do
				local value = count % 2 == 0 and "x" or 1
				Registry.recordCall("unit", "flip", nil, true, value)
			end
			local record = namespace.Store.database.probes["unit/flip"]
			local variantCount = 0
			for _ in string.gmatch(record.variants, "[^;]+") do
				variantCount = variantCount + 1
			end
			assert.are.equal(Registry.MAXIMUM_VARIANTS, variantCount)
		end)

		it("記事實時保存編碼過的備註", function()
			Registry.recordFact("addon-load", "ADDON_LOADED", "files")
			local record = namespace.Store.database.probes["addon-load/ADDON_LOADED"]
			assert.are.equal("files", record.note)
			assert.are.equal(1, record.seenCount)
		end)
	end)
end)
