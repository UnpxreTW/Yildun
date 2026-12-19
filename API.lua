-- SPDX-FileCopyrightText: 2026 Unpxre (GitHub: UnpxreTW)
-- SPDX-License-Identifier: Apache-2.0

-- 對外的全域表 Yildun：只放 API 與版本常數，內部模組掛在命名空間上、不公開。
--
-- Important: 本檔在 toc 中必須排最後，執行到這裡即表示本插件的檔案全部執行完。

local _, private = ...

Yildun = {}
Yildun.VERSION = private.VERSION
Yildun.FORMAT_VERSION = private.FORMAT_VERSION
Yildun.API = {}

---Yildun 目前走到哪個載入階段。給其他插件在自己的檔案執行當下呼叫，用來判斷載入順序。
---@return "files"|"addonLoaded"|"login" stage 全部檔案執行完／已收到自己的 ADDON_LOADED／已收到 PLAYER_LOGIN
function Yildun.API.GetLoadStage()
	return private.loadStage
end

private.loadStage = "files"
