<picture><source media="(prefers-color-scheme: dark)" srcset="docs/readme/intro-dark.svg"><img alt="Yildun. World of Warcraft addon in the Astrolabe series. Client info, refreshed after every patch. Made for addon developers. For Retail and WoW Forever. 魔獸世界插件，Astrolabe 系列。遊戲改版後，自動更新底層紀錄。專為插件開發者準備。支援正式版與永恆版。" src="docs/readme/intro-light.svg" width="100%" height="240"></picture>

## Install

Experimental. Put this repository at `Interface/AddOns/Yildun/` in the game folder.

## Use

Yildun scans the client when it has no completed scan for the current game version. The scan starts five seconds after you enter the world, waits while you are in combat, and saves its result to Yildun's own SavedVariables. Nothing is sent to other players or external services.

```
/yildun               list the commands
/yildun scan          scan again, replacing the last result
/yildun scan status   show progress and results
```

The [full guide (in Traditional Chinese)](docs/README.zh-TW.md) covers what is stored, every command, removal, the storage test addon, the API and development.

## License

[Apache-2.0](LICENSE)
