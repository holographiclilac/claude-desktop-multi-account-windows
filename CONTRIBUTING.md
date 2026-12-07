# Contributing

Thanks for helping! This project is a small community workaround to run two Claude Desktop accounts side by side on Windows. Reports about other Claude versions, fixes and improvements to the guide are very welcome. All communication here is in English, and everyone is expected to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Report a bug

1. Check the [Troubleshooting](README.md#9-troubleshooting) section first.
2. Open a **Bug report** issue using the issue template.
3. Please include:
   - Your **Windows version and build**: press `Win+R`, type `winver`, or run `(Get-ComputerInfo).OsBuildNumber` in PowerShell.
   - Your **Claude Desktop version**: run `Get-AppxPackage -Name Claude | Select-Object Version` in PowerShell.
   - Your **PowerShell version**: run `$PSVersionTable.PSVersion`.
   - The steps you followed, what you expected, and what actually happened.
   - If the login watcher was involved, the `watcher.log` file, **with login links redacted**.

> **Never paste `claude://` links, tokens, passwords or cookies** in an issue, a discussion, a log or a screenshot. Login links can carry one-time codes. `watcher.ps1` already hides the sensitive part of the link as `<hidden>`; double-check before attaching the log anyway.

## Suggest or make a change

1. Fork this repository and create a branch for your change.
2. Make the change. If it changes how the scripts behave, update the relevant sections of the [README](README.md) too.
3. **Test it on a real Windows machine**, and say in the pull request what you tested (which steps, with which versions).
4. Open a pull request against `main` and fill in the checklist of the pull request template.

For questions or ideas that are not a bug yet, use [Discussions](https://github.com/holographiclilac/claude-desktop-multi-account-windows/discussions).

## Style notes for the scripts

- Keep everything compatible with **Windows PowerShell 5.1** (no PowerShell 7-only syntax such as `&&`, `||`, `??` or ternary operators).
- **No binaries in pull requests.** The C# helper is compiled locally by `Launch-Claude.ps1`; the source lives in `src/ClaudeWindows.cs` and inline in the launcher. If you change the C# code, change it in both places.
- Keep paths generic: use `$env:APPDATA`, `$env:LOCALAPPDATA`, `$env:USERPROFILE` and `$PSScriptRoot`, never a hard-coded user folder.
- Never log or write full `claude://` links.
- Keep comments and messages in English.

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE) of this project.

## Security problems

Please do not report security problems in public issues. See [SECURITY.md](SECURITY.md).
