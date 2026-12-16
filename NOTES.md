# Fork Notes

- Forked from [vmmie/MacAutoHotkey](https://github.com/vmmie/MacAutoHotkey) (upstream dormant, last push 2026-06-01).
- License: GPL-2.0 (inherited from upstream).
- Conformance target: AutoHotkey **v2.0** syntax (`#Requires AutoHotkey v2.0`), not v2.1-alpha.
- Personal build: unsigned, no releases, no CI. Local build + test loop only.
- Project plan: `.hermes/profiles/modder/plans/2026-12-15_221608-ahk-macos-build.md`
- Modifier mapping: `^`=Control, `!`=Option, `+`=Shift, `#`=Command.

## Commands

```bash
swift build                                   # build CLI
swift test                                    # unit tests
.build/debug/macahk path/to/script.ahk        # run a script
.build/debug/macahk --check-script script.ahk # parse-only validation
.build/debug/macahk --check-accessibility     # TCC permission status
Scripts/build_app.sh                          # build dist/MacAutoHotkey.app
```
