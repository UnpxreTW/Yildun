<picture><source media="(prefers-color-scheme: dark)" srcset="docs/readme/intro-dark.svg"><img alt="Yildun. Developer tools for the Astrolabe World of Warcraft addon suite. Astrolabe 魔獸世界插件組的開發除錯工具。" src="docs/readme/intro-light.svg" width="100%" height="320"></picture>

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
