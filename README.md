# Yildun

Armillary 魔獸世界插件組的開發除錯工具。第一項功能是 API 探測：在遊戲內匯出客戶端的 API 實況，寫入 SavedVariables 供開發機離線比對，正式版與永恆版各跑一次。

> 實驗性，給開發者使用、不作為一般玩家插件發佈。

## 目前的內容

- **探測骨架**：客戶端識別（`GetBuildInfo()` 的全部回傳、語系、地區等）、已載入的插件清單、插件載入的實測項目與一段固定的格式樣本。探測拆成階段與工作單位，每個畫格只用固定的時間預算，進入戰鬥即暫停。
- **自動觸發**：進入世界 5 秒後，若這個 build 還沒有完整的探測紀錄就自動跑一次；同一個 build 之後不再自動跑。
- **資料格式**：大量資料累積成約 32 KiB 一個的 chunk 字串，字串只含不需跳脫的可列印 ASCII，不依賴客戶端寫入檔案時的跳脫方式。
- **YildunStorageProbe**（`probes/YildunStorageProbe/`）：實測 SavedVariables 寫入檔案用的獨立插件，寫入 1 KiB 到 4 MiB 的階梯字串與全部 256 種位元組值，用來確認客戶端寫出的檔案形狀與單一字串可存的長度。只在實測時安裝。

探測只記型別、個數與值類別；不保存角色名、伺服器名、帳號與任何遊戲內容。

## 斜線指令

| 指令 | 作用 |
|---|---|
| `/yildun scan` | 重跑完整探測（實測項目紀錄保留） |
| `/yildun scan status` | 印各階段狀態與各段大小 |
| `/yildun scan clear` | 清空探測資料 |
| `/yildun has <路徑>` | 印某個全域路徑在這個客戶端的型別，例 `C_AddOns.GetAddOnInfo` |
| `/yildun probe <名稱>` | 跑一個指令觸發的實測項目 |

## 開發

- 格式：StyLua（設定見 `stylua.toml`）。
- 測試：busted，Lua 5.1；`busted spec`。
- CI 另跑語法檢查與 toc 檢查（`tools/`）。

## License

Apache-2.0，見 `LICENSE` 與 `LICENSES/`（REUSE 佈局）。
