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
	local savedIsSecretValue
	local savedCanAccessValue

	before_each(function()
		namespace = loadRegistry()
		Registry = namespace.Registry
		savedIsSecretValue = _G.issecretvalue
		savedCanAccessValue = _G.canaccessvalue
	end)

	after_each(function()
		_G.issecretvalue = savedIsSecretValue
		_G.canaccessvalue = savedCanAccessValue
	end)

	describe("shape", function()
		it("只回值類別，布林以外不回值本身", function()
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
			_G.issecretvalue = function(value)
				return value == 42
			end
			assert.are.equal("secret", Registry.shape(42))
			assert.are.equal("nonzero", Registry.shape(43))
		end)

		it("判斷函式拋錯時改問 canaccessvalue，回 false 的值記成 secret", function()
			_G.issecretvalue = function()
				error("不支援的型別")
			end
			_G.canaccessvalue = function(value)
				return value ~= 42
			end
			assert.are.equal("secret", Registry.shape(42))
			assert.are.equal("nonzero", Registry.shape(43))
		end)
	end)

	describe("shape 遇到拋錯時", function()
		it("兩個判斷函式都拋錯時當作可讀取", function()
			local function failingCheck()
				error("不支援的型別")
			end
			_G.issecretvalue = failingCheck
			_G.canaccessvalue = failingCheck
			assert.are.equal("nonzero", Registry.shape(43))
		end)

		it("表不可走訪時只記型別名", function()
			local savedPairs = _G.pairs
			_G.pairs = function()
				error("不可走訪")
			end
			-- pcall：先接住錯誤，還原被替換的全域函式後再斷言。
			local succeeded, shape = pcall(Registry.shape, {})
			_G.pairs = savedPairs
			assert.is_true(succeeded)
			assert.are.equal("table", shape)
		end)

		it("字串不可取長度時只記型別名", function()
			local savedType = _G.type
			-- 讓函式被當成字串，取長度時就會拋錯。
			_G.type = function(value)
				return value == print and "string" or savedType(value)
			end
			-- pcall：先接住錯誤，還原被替換的全域函式後再斷言。
			local succeeded, shape = pcall(Registry.shape, print)
			_G.type = savedType
			assert.is_true(succeeded)
			assert.are.equal("string", shape)
		end)
	end)

	describe("keysOf", function()
		it("鍵不是小寫開頭的識別字時只記型別名，相同項目只列一次", function()
			local container = {
				["Player-1234-0ABCDEF0"] = {},
				["Thrall"] = true,
				["Jaina"] = true,
				["某角色"] = true,
				[19019] = {},
				[19020] = {},
				isBound = true,
			}
			assert.are.equal("<number>:table,<string>:boolean,<string>:table,isBound:boolean", Registry.keysOf(container))
		end)

		it("走訪時拋錯的表沒有欄位名清單", function()
			local savedPairs = _G.pairs
			_G.pairs = function()
				error("不可走訪")
			end
			-- pcall：先接住錯誤，還原被替換的全域函式後再斷言。
			local succeeded, keys = pcall(Registry.keysOf, {})
			_G.pairs = savedPairs
			assert.is_true(succeeded)
			assert.is_nil(keys)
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
			assert.are.equal(64, count)
			assert.are.equal("<function>:boolean,key001:number", string.sub(keys, 1, 32))
		end)
	end)

	describe("recordCall", function()
		it("只記型別、個數與值類別，字串與數字的值不保存", function()
			local record = Registry.recordCall("unit", "read", nil, true, "某角色", 1500, nil)
			assert.is_true(record.succeeded)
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

		it("keepCode 只保存布林、數字與只由大寫字母與底線組成的代碼", function()
			local keepCode = Registry.keepCode
			local record = Registry.recordCall("unit", "info", keepCode, true, "Name", true, "DEMAND_LOADED")
			assert.are.equal("-,true,DEMAND_LOADED", record.values)
		end)

		it("受限的值即使 keepValue 允許也不保存", function()
			_G.issecretvalue = function(value)
				return value == 42
			end
			local record = Registry.recordCall("unit", "secret", Registry.keepCode, true, 42, 43)
			assert.are.equal("secret,nonzero", record.shapes)
			assert.are.equal("-,43", record.values)
		end)

		it("回傳受限的表時不記欄位名", function()
			local container = { name = "某角色" }
			_G.issecretvalue = function(value)
				return value == container
			end
			local record = Registry.recordCall("unit", "secretTable", nil, true, container)
			assert.are.equal("secret", record.shapes)
			assert.is_nil(record.keys)
		end)

		it("失敗訊息受限時不保存原文", function()
			_G.issecretvalue = function(value)
				return value == "bad"
			end
			local record = Registry.recordCall("unit", "secretError", nil, false, "bad")
			assert.are.equal("secret", record.errorText)
		end)

		it("錯誤物件無法轉成文字時只記型別名", function()
			local message = setmetatable({}, {
				__tostring = function()
					error("不可轉換")
				end,
			})
			local record = Registry.recordCall("unit", "objectError", nil, false, message)
			assert.are.equal("table", record.errorText)
		end)

		it("回傳表時只記欄位名與型別", function()
			local record = Registry.recordCall("unit", "table", nil, true, { name = "某角色", level = 80 })
			assert.are.equal("level:number,name:string", record.keys)
		end)

		it("keepValue 拋錯時該位置不保存，紀錄照常寫入", function()
			local function keepValue()
				error("不可比較")
			end
			local record = Registry.recordCall("unit", "keepError", keepValue, true, 1)
			assert.are.equal("-", record.values)
			assert.are.equal(record, namespace.Store.database.probes["unit/keepError"])
		end)

		it("呼叫失敗時記編碼過的錯誤訊息", function()
			local record = Registry.recordCall("unit", "fail", nil, false, "bad|thing")
			assert.is_false(record.succeeded)
			assert.are.equal("bad%7Cthing", record.errorText)
		end)
	end)

	describe("store", function()
		it("存檔表接上前不寫入也不拋錯", function()
			namespace.Store.database = nil
			local record = Registry.recordFact("unit", "early")
			assert.is_true(record.succeeded)
			assert.is_nil(namespace.Store.database)
		end)

		it("同鍵覆寫並累計次數；結果改變時保留舊摘要", function()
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
				Registry.recordFact("unit", "change", "note" .. count)
			end
			local record = namespace.Store.database.probes["unit/change"]
			local notes = {}
			for note in string.gmatch(record.variants, "note%d") do
				notes[#notes + 1] = note
			end
			assert.are.same({ "note3", "note4", "note5", "note6" }, notes)
		end)

		it("記事實時保存編碼過的備註", function()
			Registry.recordFact("addon-load", "ADDON_LOADED", "before|after")
			local record = namespace.Store.database.probes["addon-load/ADDON_LOADED"]
			assert.are.equal("before%7Cafter", record.note)
			assert.are.equal(1, record.seenCount)
		end)
	end)
end)
