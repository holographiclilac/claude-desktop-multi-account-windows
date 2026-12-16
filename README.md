# Run two Claude Desktop accounts side by side on Windows (MSIX install)

> **Summary:** how to use two different Claude Desktop accounts **at the same time** on the same Windows PC, each with access to local folders, scheduled tasks and the Code tab, and **each with its own taskbar button**, without constantly signing out and back in.

- **Tested on:** Windows 11 Home (version 21H2, build 22000), Windows PowerShell 5.1, Claude Desktop installed as an MSIX package, version **18.35363.2.0**, on **2026-12-07**.
- **Unofficial.** This project is a community workaround. It is **not affiliated with, endorsed by, or supported by Anthropic**. "Claude" is a trademark of its owner.
- **Warning:** this relies on internal behavior of Windows and Claude Desktop (the `claude://` protocol, the data folder, taskbar grouping). A Claude update can break parts of the method. If that happens, go straight to [Troubleshooting](#9-troubleshooting).
- **Note on the scripts:** they are translated to English and generalized (configurable profile name, no hard-coded user paths, log next to the script) from the versions that were tested. The logic is unchanged, but the renamed versions in this repository have not been re-run end to end. Please report any problem as an issue.
- **No warranty.** The scripts only touch Claude processes and files they create themselves, but read everything before you run it. Use at your own risk.

---

## Quick start

A short version. Each step links to the detailed section; read those before running the scripts.

1. **Confirm the installation and the version:** check that Claude Desktop is installed as an MSIX package ([4.1](#41-confirm-the-installation)) and, before building anything, test that your version opens a second instance ([4.2](#42-recommended-test-whether-your-version-accepts-a-second-instance)).
2. **Download the scripts** [`scripts/Launch-Claude.ps1`](scripts/Launch-Claude.ps1), [`scripts/watcher.ps1`](scripts/watcher.ps1) and [`scripts/Make-Icon.ps1`](scripts/Make-Icon.ps1) into `%USERPROFILE%\Claude-Launchers` ([4.3](#43-create-the-scripts-folder)).
3. **If Windows marked them as "from the internet",** run `Unblock-File "$env:USERPROFILE\Claude-Launchers\*.ps1"` ([4.3](#43-create-the-scripts-folder)).
4. **Create the stable icon** `Claude.ico` with `Make-Icon.ps1` ([4.3.1](#431-create-the-stable-icon)), then **create the two Desktop shortcuts**, "Claude Account 1" and "Claude Account 2" ([4.6](#46-create-the-shortcuts)).
5. **First login of account 2:** really quit account 1 from the tray icon (the X is not enough), start the watcher in a visible PowerShell window, then open account 2 with its shortcut and sign in; let the browser open Claude ([5](#5-first-login-of-account-2-the-delicate-part)).
6. **Before opening account 1 again,** close the watcher's PowerShell window (or wait out its 10 minutes); while it runs, any account 1 process that opens gets killed. Then open account 1 the usual way, and both stay open together ([5](#5-first-login-of-account-2-the-delicate-part)).
7. **Daily use:** open each account with its shortcut or its taskbar button ([6](#6-pin-to-the-taskbar), [7](#7-daily-use)). Golden rule: never kill Claude processes blindly (for example `Stop-Process -Name claude`), because Claude Code's `claude.exe` has the same name ([4.8](#48-write-down-the-golden-rule)).

---

## Repository contents

| Path | What it is |
|---|---|
| `README.md` | This guide |
| `scripts/Launch-Claude.ps1` | **Launcher** for both accounts (`-Account 1` or `-Account 2`) |
| `scripts/watcher.ps1` | **Login watcher**: forwards the `claude://` login link to account 2 (only needed for the first login, or to sign account 2 in again) |
| `scripts/Make-Icon.ps1` | **Icon builder**: writes `Claude.ico`, a stable copy of Claude's icon that survives Claude updates |
| `src/ClaudeWindows.cs` | Source code of the small C# helper (window lookup + taskbar properties). The launcher compiles it itself on first run, so **no binary is shipped** |
| `LICENSE` | MIT |

> No compiled `.dll` is published in this repository on purpose. `Launch-Claude.ps1` contains the same C# code inline and builds `ClaudeWindows.dll` on your machine the first time you run it. `src/ClaudeWindows.cs` is a reference copy of that code so you can read it (or build it yourself) without opening the script.

---

## Table of contents

* [Quick start](#quick-start)
1. [What this does and does not do](#1-what-this-does-and-does-not-do)
2. [Requirements](#2-requirements)
3. [How it works (the theory)](#3-how-it-works-the-theory)
4. [Step by step](#4-step-by-step)
5. [First login of account 2 (the delicate part)](#5-first-login-of-account-2-the-delicate-part)
6. [Pin to the taskbar](#6-pin-to-the-taskbar)
7. [Daily use](#7-daily-use)
8. [What went wrong along the way (so you don't repeat it)](#8-what-went-wrong-along-the-way-so-you-dont-repeat-it)
9. [Troubleshooting](#9-troubleshooting)
10. [Security](#10-security)
11. [How to undo everything](#11-how-to-undo-everything)
12. [Credits and references](#12-credits-and-references)
- [Contributing](#contributing)

---

## 1. What this does and does not do

**End result:**

- Two Claude Desktop windows open together, each signed in to a different account (you can put one on each monitor).
- Each window runs the full app: local folder access, the Code tab, scheduled tasks that use the computer.
- Each account has its own taskbar button, pinnable and with its own thumbnail.
- The app is still the one installed through the Store/MSIX: it **updates itself** and nothing is copied somewhere else.

**Limits (worth knowing up front):**

- **Settings are not shared.** Account 2 starts "from scratch" on this computer: MCP servers, extensions, local connectors and preferences have to be set up again in it. Whatever belongs to the account (conversations, projects, web connectors) follows the login automatically.
- **What you see depends on each account's plan.** If the accounts have different plans, some features may exist in only one of them.
- **Scheduled tasks only run while that account's app is open** (it can be hidden in the tray) and the PC is on.
- **The window's X only hides it in the tray.** That is Claude's normal behavior on Windows, with or without this guide. To really quit, use the tray icon (section 7).
- **Memory:** two Claude instances are two sets of Electron processes. Expect roughly double the RAM of one instance. We did not measure numbers.
- **The first login of account 2 needs a special procedure** (a "watcher", section 5). After that, use is normal.
- **This is not an official method.** It was put together by trial and error and validated on a single machine.
- **We only tested two accounts.** More accounts follow the same logic (one profile folder, one AppUserModelID and one parameter per extra account), but we did not test it.

---

## 2. Requirements

- Windows with **Claude Desktop installed as an MSIX package** (Microsoft Store or the new installer). We only tested on Windows 11. Check in PowerShell:

  ```powershell
  Get-AppxPackage -Name Claude | Select-Object Name, Version, InstallLocation, PackageFamilyName
  ```

  If a row appears, it is MSIX. The executable lives at `<InstallLocation>\app\Claude.exe`, inside `C:\Program Files\WindowsApps\Claude_<version>_x64__<id>`. **The folder changes with every update**, which is why the scripts look the path up each time and you should never hard-code it.
  If nothing appears, your Claude comes from an older kind of installation; this guide does not cover that case.
- **Windows PowerShell 5.1** (the `powershell.exe` that ships with Windows). The shortcuts use it.
- **Two Claude accounts** (and the credentials/access for both for the first login).
- A default browser that can open `claude://` links (any common one).
- Permission to run scripts from the shortcuts. They use `-ExecutionPolicy Bypass` only for that single run, without changing the system policy.
- About 10 minutes and **fully closing Claude** at the time of the first login.

---

## 3. How it works (the theory)

### 3.1 Separate data folder (`--user-data-dir`)

Claude Desktop is an Electron app. Electron accepts the `--user-data-dir="<folder>"` parameter, which says where to keep login, cookies, preferences and cache. Opening `Claude.exe` with a different folder creates a **completely separate profile**, i.e. another signed-in account. In this guide the account 2 folder is `%APPDATA%\Claude-Account2`.

> Account 1 needs nothing special: it is Claude opened the usual way, with its data in the default location.

### 3.2 What MSIX changes

In an MSIX app, Windows **redirects** writes to `%APPDATA%\<Name>` into the package:

```
%APPDATA%\Claude-Account2
   effectively becomes
%LOCALAPPDATA%\Packages\Claude_<id>\LocalCache\Roaming\Claude-Account2
```

This is normal. If you look for the profile folder and do not find it under `%APPDATA%`, look in the redirected path (the script in section 4.7 checks both).

In addition, this version of Claude keeps its "main" Windows data in `%LOCALAPPDATA%\Claude-Data`. Inside it there is a `README.txt` from Claude itself telling you to **never delete, move or rename** that folder: login, Cowork tasks, Claude Code sessions and more live there. **No step in this guide touches it.**

### 3.3 Why the account 2 login "falls" into account 1

This was the biggest obstacle. Claude's login ends in the browser, which hands the result back to the app through a special `claude://...` link (it shows up as "Open Claude?").

On Windows, the one that handles that link is **Windows itself** (protocol activation), and it always starts the **default** Claude, i.e. account 1's. It does not know an "account 2" exists. We observed this:

- With account 1 open: the link goes to account 1's window, which then asks to "finish signing in" with the wrong account.
- With account 1 **closed**: no help. Windows starts a **new** default Claude process (with the command line `Claude.exe -- "claude://login/..."`) just to receive the link, and the login lands in account 1 again.

Mac guides suggest "sign in with only one instance open". On Windows that is not enough, because of protocol activation.

### 3.4 The solution: the "watcher" (`watcher.ps1`)

A script that runs for 10 minutes and keeps watching the list of Claude processes:

1. It takes a "snapshot" of the processes that already existed (they are ignored).
2. When a **new main Claude process** appears without account 2's `--user-data-dir` and without `--type=` (the `--type=` ones are Electron child processes), it recognizes the process Windows started for the link.
3. It **kills that process** and reads the `claude://...` link from its command line.
4. It kills any other main account 1 process (which is why account 1 must be closed at that moment).
5. It starts Claude with the account 2 folder and hands over the link after a `--` separator:
   `Claude.exe --user-data-dir="..." -- "claude://..."`.
   Account 2's Electron is already open, forwards the link to the window that is waiting for the login, and the login completes **there**.
6. It keeps watching until the 10 minutes are over, because Windows may fire another process right after.

Details that made the difference (learned the hard way, section 8):

- The `--` is **required**. Without it Claude did not treat the link as a login link.
- The watcher **must not stop after the first delivery**: a second trigger showed up a few seconds later and, had the watcher already stopped, it would have landed in account 1.
- The log shows the link with the sensitive part hidden (`<hidden>`); see section 10.

### 3.5 Windows and taskbar

Windows groups windows on the taskbar by **AppUserModelID (AUMID)**. Both Claude windows have the same AUMID (the package's), so:

- they become a single button;
- the thumbnails get mixed together;
- you cannot pin "account 2" separately.

The fix is to give the account 2 window its own AUMID (`Claude.Account2`), along with three more window properties:

| Window property | What it is for |
|---|---|
| `AppUserModel.ID` | its own identity, so it gets a separate taskbar button |
| `AppUserModel.RelaunchCommand` | the command the button runs when pinned or reopened (our launcher, `-Account 2`) |
| `AppUserModel.RelaunchIconResource` | the button's icon (the stable `Claude.ico` in the scripts folder, or the one from `Claude.exe` if that file does not exist) |
| `AppUserModel.RelaunchDisplayNameResource` | the displayed name ("Claude Account 2") |

This is done through the Windows API `SHGetPropertyStoreForWindow` (the script compiles a small piece of C# to call it).

### 3.6 Why you should never force the window to appear "from outside"

Our first idea for the account 2 shortcut, when it was hidden in the tray, was to call `ShowWindow` (a Windows API) directly on the window. The window appears, but **Electron does not know it became visible again** and stops redrawing: the content keeps its old size when resizing, and the title-bar buttons (minimize, maximize, close) end up clipped or unresponsive.

The right way is to **let Claude itself show the window**: if there is no visible window, the launcher starts `Claude.exe` with the same profile folder; Electron detects the instance that is already running, forwards the request to it, and **it shows its own window**, with normal redrawing. The script only does two things "from outside": restore a window that was **minimized**, and bring the window to the front.

---

## 4. Step by step

> All code blocks use PowerShell. Variables such as `$env:USERPROFILE` play the same role as `%USERPROFILE%` in Explorer/CMD. **In PowerShell, `%USERPROFILE%` does not work**, use `$env:USERPROFILE`.

### 4.1 Confirm the installation

Open PowerShell (it does not need to be administrator):

```powershell
Get-AppxPackage -Name Claude | Select-Object Version, InstallLocation, PackageFamilyName
```

Note the version. An `InstallLocation` should appear. If it does not, stop here (section 2).

### 4.2 (Recommended) Test whether your version accepts a second instance

Before building anything, prove that your Claude version opens a second instance with a throwaway folder. Do **two rounds**: one with Claude open and one with it closed.

```powershell
$exe = Join-Path (Get-AppxPackage -Name Claude).InstallLocation 'app\Claude.exe'
Start-Process $exe -ArgumentList "--user-data-dir=`"$env:TEMP\claude-test`""
```

Expected result: a **new Claude window asking you to sign in** opens (do not sign in) and the test folder starts filling with files (check `$env:TEMP\claude-test` and also the redirected path `$env:LOCALAPPDATA\Packages\Claude_*\LocalCache\Roaming\claude-test`).

- **With account 1 closed:** did the window open? Great.
- **With account 1 open:** did a second window open? Great, that is what we need. On our machine (version 18.35363.2.0) it opened normally.
- **If the second instance does not open and disappears by itself**, your version may have a single-instance lock tied to the `%LOCALAPPDATA%\Claude-Data` folder. The guide cited in the credits describes (and we did not test) opening the second instance with the `LOCALAPPDATA` variable pointing to its own folder. That would change the environment of everything the instance starts (MCP, Node, etc.), so only use it if needed and read the source.

Clean up the test **without touching other Claude processes**:

```powershell
# Kills only the processes whose profile path is the test one
Get-CimInstance Win32_Process -Filter "Name='claude.exe'" |
  Where-Object { $_.CommandLine -match 'claude-test' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep 3
Remove-Item "$env:TEMP\claude-test" -Recurse -Force -ErrorAction SilentlyContinue
Get-ChildItem "$env:LOCALAPPDATA\Packages\Claude_*\LocalCache\Roaming" -Filter 'claude-test' -ErrorAction SilentlyContinue |
  Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
```

### 4.3 Create the scripts folder

You can clone/download this repository anywhere, but the rest of this guide assumes the scripts live in `%USERPROFILE%\Claude-Launchers`:

```powershell
New-Item -ItemType Directory -Force "$env:USERPROFILE\Claude-Launchers" | Out-Null
```

Copy `scripts\Launch-Claude.ps1`, `scripts\watcher.ps1` and `scripts\Make-Icon.ps1` into that folder. The files end up like this:

| File | Purpose |
|---|---|
| `Launch-Claude.ps1` | **Launcher** for both accounts (`-Account 1` or `-Account 2`) |
| `watcher.ps1` | **Login watcher** (only used the first time, and if you need to sign account 2 in again) |
| `Make-Icon.ps1` | **Icon builder** (run once, section 4.3.1) |
| `Claude.ico` | created by `Make-Icon.ps1`: the icon used by the shortcuts and by account 2's taskbar button |
| `ClaudeWindows.dll` | created automatically on first use (compiled C# code) |
| `watcher.log` | created by the watcher |

> **If you copy the code by hand** instead of using the files from this repository: paste each block into Notepad and save with the `.ps1` extension (under "Save as type" choose "All files"), or use VS Code. The scripts are plain ASCII, so encoding does not matter.
>
> **If the files came from a download (zip/browser):** Windows may mark them as "from the internet". The shortcuts use `-ExecutionPolicy Bypass`, which is enough in most setups; if PowerShell still refuses, right-click each `.ps1` > Properties > "Unblock", or run `Unblock-File "$env:USERPROFILE\Claude-Launchers\*.ps1"`.

### 4.3.1 Create the stable icon

Run the icon builder once:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\Claude-Launchers\Make-Icon.ps1"
```

It should print `icon written: ...\Claude.ico (5 sizes: 256, 48, 32, 24, 16)`. It takes Claude's official icon in several sizes from the PNG files inside the installed package and saves them as `Claude.ico` **in the scripts folder**. That folder does not change when Claude updates, unlike the install folder (`...\WindowsApps\Claude_<version>_...`), so the shortcuts and the taskbar button keep their icon after an update. If `Launch-Claude.ps1` runs and `Claude.ico` does not exist yet, it runs `Make-Icon.ps1` itself.

If it prints `icon assets not found`, no `Claude.ico` is created, and the shortcuts and the taskbar button fall back to the icon inside `Claude.exe`. That works, but that icon can go blank after a Claude update (see section 9, "Icon went blank after a Claude update").

### 4.4 Script 1: `Launch-Claude.ps1` (the launcher)

The full script is in [`scripts/Launch-Claude.ps1`](scripts/Launch-Claude.ps1). The configuration block at the top defines the profile folder name of account 2 (`Claude-Account2`), its AppUserModelID (`Claude.Account2`) and the name shown on its taskbar button (`Claude Account 2`). The usual flow:

1. Look up the installed package and the path of `Claude.exe` (it changes with every update).
2. Compile (first run only) or load `ClaudeWindows.dll`, the C# helper that finds Claude windows and writes the taskbar properties.
3. If the requested account has no visible window, open it. If its processes exist but no window ever shows up, run the recovery routine (account 2 only).
4. For account 2, write the taskbar identity (AUMID, relaunch command, icon, name) on its window. The icon is `Claude.ico` from the scripts folder when it exists, otherwise the icon inside `Claude.exe`.
5. Bring the window to the front.

What each part does, in a few words:

- `MainProcesses` separates **which process belongs to which account** by the text `Claude-Account2` in the command line. That is why the profile folder name must not be a prefix of another (do not create both `Claude-Account2` and `Claude-Account22`).
- `OpenClaude` for account 1 uses the Start menu (`shell:AppsFolder`), i.e. the normal way of opening an MSIX app.
- The **recovery** block solves the "stuck instance" (account 2 Claude processes alive but with no window). It only affects account 2 processes.
- `BringToFront` uses a quick tap of the Alt key so that Windows allows `SetForegroundWindow` (otherwise the taskbar button would just flash).

### 4.5 Script 2: `watcher.ps1` (the login watcher)

The full script is in [`scripts/watcher.ps1`](scripts/watcher.ps1). Key points:

- It takes a snapshot of the existing `claude.exe` processes and ignores them.
- For 10 minutes it polls every 100 ms for new **main** processes (no `--type=`, not account 2, not Claude Code's `claude.exe` under `.local\bin`).
- When it finds one, it kills it, extracts the `claude://...` link from its command line, kills any remaining main account 1 process, and starts account 2 with `--user-data-dir="..." -- "<link>"`.
- It writes a log (`watcher.log`, next to the script) with the link **shortened** (`<hidden>` replaces everything after the path).
- It **does not stop** after the first delivery.

Important points: the `--` before the link, the 10 minutes of watching, and **not stopping after the first delivery** are exactly the three fixes that made the login work (section 8).

> The watcher **prints nothing** in its window. It just sits there waiting for up to 10 minutes. That is normal. To see what happened, read `watcher.log`.

### 4.6 Create the shortcuts

The PowerShell below creates two shortcuts on your Desktop, "Claude Account 1" and "Claude Account 2". It asks Windows where your Desktop is (it works even if the Desktop is synced with cloud services).

```powershell
$launch = Join-Path $env:USERPROFILE 'Claude-Launchers'
$ps  = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$exe = Join-Path (Get-AppxPackage -Name Claude).InstallLocation 'app\Claude.exe'
$ico = Join-Path $launch 'Claude.ico'
if (Test-Path $ico) { $icon = "$ico,0" } else { $icon = "$exe,0" }   # stable icon if it exists
$desk = [Environment]::GetFolderPath('Desktop')
$ws = New-Object -ComObject WScript.Shell
foreach ($n in 1, 2) {
  $l = $ws.CreateShortcut((Join-Path $desk "Claude Account ${n}.lnk"))
  $l.TargetPath = $ps
  $l.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$launch\Launch-Claude.ps1`" -Account $n"
  $l.IconLocation = $icon
  $l.WorkingDirectory = $launch
  $l.Save()
}
```

The targets end up like this (with your user folder in place of `%USERPROFILE%`):

```
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%USERPROFILE%\Claude-Launchers\Launch-Claude.ps1" -Account 1
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%USERPROFILE%\Claude-Launchers\Launch-Claude.ps1" -Account 2
```

> **Run section 4.3.1 first**, so that `Claude.ico` exists. Otherwise the shortcuts use the icon inside `Claude.exe`, whose path has the version in its name (`...\WindowsApps\Claude_<version>_...`). After a Claude update, that folder is gone and the shortcut icon goes blank. The same happens to account 2's **taskbar button** if it was set up with the `Claude.exe` icon: Windows keeps the icon that was current when the button was pinned. With `Claude.ico`, neither goes blank. If you set this up before, see section 9 ("Icon went blank after a Claude update").

### 4.7 Check where account 2's profile folder ended up (optional)

After the first use, the folder exists in one of these places (or both, because of MSIX redirection):

```powershell
# 1) "Normal" path
Test-Path "$env:APPDATA\Claude-Account2"
# 2) Path redirected by MSIX
Get-ChildItem "$env:LOCALAPPDATA\Packages\Claude_*\LocalCache\Roaming" -Filter 'Claude-Account2' -ErrorAction SilentlyContinue
```

### 4.8 Write down the golden rule

> **Never kill Claude processes "blindly"** (for example `Stop-Process -Name claude`). There are at least three kinds of process with that name: the two Claude Desktop accounts and the `claude.exe` of **Claude Code** (in `%USERPROFILE%\.local\bin`). All scripts in this guide filter by command line and exclude Claude Code.

---

## 5. First login of account 2 (the delicate part)

Do this **once**. The login is saved in account 2's profile and does not need to be repeated on every use.

**Exact order:**

1. **Really close account 1**, from the tray icon: right-click the Claude icon near the clock (expand the `^` arrow if needed) and choose **Quit**. If two icons appear, quit both. Closing with the **X is not enough**: the X only hides it in the tray.
2. **Turn on the watcher** in a visible PowerShell window:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\Claude-Launchers\watcher.ps1"
   ```

   Leave that window open. It will sit there doing nothing, and that is normal. You have 10 minutes.
3. **Open account 2** with the "Claude Account 2" Desktop shortcut. The first time it **takes a while** (about a minute; 47 s in our test) because the C# code is being compiled. A Claude window asking you to sign in should appear. If only the icon shows up and nothing on screen, see section 9 (hidden window).
4. **Sign in in the account 2 window** (for example, "Continue with Google"). The browser opens, you choose the account and confirm. When the browser asks whether it may **open Claude**, let it. You may see a window flash and close: that is the watcher working.
5. **Confirm:** the account 2 window should end up signed in. The app may open on the **Code** tab instead of **Chat**. That is just the starting tab; click Chat. Open `watcher.log` to see the history:

   ```powershell
   Get-Content "$env:USERPROFILE\Claude-Launchers\watcher.log"
   ```

   You should see a line `new account1 process ...: ...Claude.exe -- "claude://login/...<hidden>`, followed by `link delivered to account 2 ...`. There may be a second `new account1 process` line right after: that is Windows' second trigger, which the watcher also intercepts.
6. **Turn off the watcher before opening account 1.** Close its PowerShell window (or `Ctrl+C`), or wait for the 10 minutes. While it is running, **any main account 1 process that opens will be killed**.
7. **Open account 1** the usual way (Start menu, or the "Claude Account 1" shortcut). It stays signed in and now both are open together.

> **If the account 2 login still lands in account 1:** most likely the watcher was not running, account 1 was open, or the 10 minutes were already over. See section 9.

Note: the email login link ("magic link"), the one that arrives by email with a button or an `https://claude.ai/magic-link...` address, also tends to open the default Claude. We **did not test** that path with the watcher. Prefer signing in through the browser (Google or email), which produces the `claude://login/...` that the watcher intercepts.

---

## 6. Pin to the taskbar

**Account 1:** use Claude's normal icon (the usual one). With the app open, right-click the taskbar icon and choose **Pin to taskbar**.

**Account 2:**

1. Open account 2 with the "Claude Account 2" shortcut (or with `Launch-Claude.ps1 -Account 2`).
2. It shows up as a **separate button**, named "Claude Account 2". Right-click that button and choose **Pin to taskbar**.
3. That pinned button runs the relaunch command (`RelaunchCommand`) the script wrote: it opens account 2, or brings its window to the front.

> **Do not pin** the Desktop "Claude Account 1/2" shortcuts to the taskbar (and unpin duplicates if you already did): on our first attempt, the pinned shortcuts kept grouping the windows under the same Claude icon, and we ended up with repeated icons. What worked was: **account 1 = Claude's normal icon; account 2 = the button of the window that already has its own AUMID**.

If, when you hover, the thumbnails appear at the **far left of the screen** instead of above the icon, see section 9 ("Thumbnails at the far left").

---

## 7. Daily use

- **Open account 1:** the normal Claude icon on the taskbar (or "Claude Account 1").
- **Open account 2:** the pinned "Claude Account 2" button (or the Desktop shortcut).
- Each shortcut does the right thing in any situation: it opens if closed, and if hidden in the tray or minimized, it brings the window to the front.
- **The X hides it in the tray** (scheduled tasks can keep running). **To really quit**, right-click Claude's icon **in the tray** and choose **Quit**. Each account has its own tray icon: quit each one.
- **After updating Claude:** quit both accounts from the tray and reopen. The scripts find the new path on their own. If a Desktop shortcut icon or account 2's taskbar button goes blank, see section 9 ("Icon went blank after a Claude update").
- **When you need to sign account 2 in again** (for example, if the login expires): repeat section 5.
- Account 2's **window size** starts small (it is a new profile). Enlarge it once and it remembers the size.

---

## 8. What went wrong along the way (so you don't repeat it)

A short chronology of what we tried, with the reason for each failure. This is what makes the final method "mandatory" at the points described.

| # | Attempt | What happened | Lesson |
|---|---|---|---|
| 1 | Just open `Claude.exe` with `--user-data-dir` and sign in normally | The second window opened, but the login "went back" to the **account 1** window | The separate folder works; the login is what needs special handling |
| 2 | Cancel the browser's "Open Claude" prompt and copy the link | Not possible: the browser (probably with "always open" ticked) already went straight to account 1's app | The browser may have remembered the permission |
| 3 | Grab the link from the browser console (F12), and email login with a "magic link" | We could not find the link; the email only had the link, no typeable code | You cannot depend on the manual link; and **login links are secrets**, do not paste them anywhere |
| 4 | Move/rename a Claude folder "of account 1" so the login lands in account 2 | **Abandoned.** The folder was only a marker; the real folder, `%LOCALAPPDATA%\Claude-Data`, carries a notice from Claude itself not to touch it | Never move or rename that folder |
| 5 | Fully close account 1 and sign account 2 in | Windows started **a new default Claude** just to receive the link, and the login landed in account 1 again | Windows protocol activation: closing the app does not solve it |
| 6 | **Watcher v1:** delivered the link to account 2 **without** `--` and stopped after the 1st delivery (8 min) | Delivery happened, but account 2 did not sign in; a second link arrived after the watcher ended and opened in account 1 | The `--` is needed; the watcher must not stop early |
| 7 | **Watcher v2:** `--`, 10 minutes, no stopping after delivery | **It worked.** The log showed the link being delivered to account 2 | This is the `watcher.ps1` of section 4.5 |
| 8 | First account 2 shortcut: only open if not running | With account 2 hidden in the tray, the shortcut **did nothing** | The shortcut must bring the window back |
| 9 | Second shortcut: find the hidden window and call `ShowWindow`/`SetForegroundWindow` from outside Electron | The window appeared, but **would not resize** and the minimize/maximize/close buttons were clipped | Do not force the window from outside (section 3.6) |
| 10 | Two taskbar shortcuts ("Claude Account 1" and "Claude Account 2") pinned | The windows stayed grouped under the same Claude icon and icons got repeated | Grouping is by AppUserModelID, not by shortcut |
| 11 | Give the account 2 window its own AUMID + `RelaunchCommand` | **It worked**: its own taskbar button. But with the window **already open**, the taskbar thumbnails ended up at the far left | Restart Explorer (section 9) |
| 12 | Restart Explorer | The thumbnails went back to the right place. Right after, account 1's title-bar buttons stopped responding | Quitting from the tray and reopening fixed it (it can be slow, clicks get queued) |
| 13 | A shortcut that compiled the C# **on every click** | Account 2 took several seconds to open | Precompile into a DLL (`ClaudeWindows.dll`); only the first use is slow |
| 14 | Final shortcut: **do not force** `ShowWindow`; the launcher reopens `Claude.exe` with the same profile and **Claude itself shows the window**; only bring to front | **It worked:** normal resizing, normal buttons, its own button, login kept | Final version: `Launch-Claude.ps1` from section 4.4 |

**Final result in the test:** both accounts open at the same time, each with its own icon and thumbnail, title-bar buttons working, the X hiding in the tray, and account 2 opening and resizing normally.

---

## 9. Troubleshooting

**The account 2 login landed in account 1.**
The watcher was not running, account 1 was open, or the 10 minutes ran out. Quit **all** Claude instances from the tray, repeat section 5 (watcher first, then account 2). If account 1 ended up showing "finish signing in" with the wrong account, quit it from the tray and open it again; it keeps its own login.

**The watcher caught nothing (`watcher.log` only has the `start` line).**
Check that the browser did ask/open Claude, and that the watcher was running at that moment (10 minutes go by fast). Run it again. Open the log to see whether anything was intercepted.

**I signed in and "everything got signed out" / account 1 was closed out of nowhere.**
While the watcher is running, **it kills any account 1 Claude that opens**. Turn the watcher off (close its window) before opening account 1.

**The account 2 shortcut does nothing.**
Almost always account 2 is already running hidden in the tray, and an old script only opened it when it was not running. Use the final version of `Launch-Claude.ps1` (section 4.4), which brings the window back. Check what is running:

```powershell
Get-CimInstance Win32_Process -Filter "Name='claude.exe'" |
  Where-Object { $_.CommandLine -notmatch '--type=' } |
  Select-Object ProcessId, @{n='Account';e={ if ($_.CommandLine -match 'Claude-Account2') {2} else {1} }}, CreationDate
```

**I click account 1 or 2 and nothing happens, or a black window opens and disappears.**
It may be a slow instance still finishing opening (clicks queue up and, when it finishes, everything opens at once; this happened to us). Wait a minute. If that does not help, quit **all** Claude instances from the tray (tray, right-click, Quit), wait a few seconds and open again. Account 2's launcher already has a recovery routine for stuck instances, only for its own processes.

**Account 2 is slow to open.**
Only the first time (compiling the C# into `ClaudeWindows.dll`, about 47 s in our test). After that it is fast. If you edit the script's C# block, delete `ClaudeWindows.dll`.

**Account 2's window will not resize, or the title-bar buttons are clipped.**
That is the symptom of the window having been forced to appear from outside Electron (section 3.6). Use the final version of `Launch-Claude.ps1`. To heal an already affected window, quit account 2 from the tray and open it again with the shortcut.

**The minimize/maximize/close buttons do not respond in any window.**
Quit Claude from the tray (it may have two icons) and open it again. It can be slow, but it works. This is what happened right after we restarted Explorer.

**When I hover over the icons, the thumbnails appear at the far left of the screen ("Thumbnails at the far left").**
Explorer lost the position of the thumbnails, usually after a window got a new AUMID while already open. Restart Explorer. This **closes open folder windows**, but does not affect the Claude windows:

```powershell
Stop-Process -Name explorer -Force
```

Windows restarts Explorer by itself in a few seconds. If the taskbar does not come back: `Ctrl+Shift+Esc`, "Run new task", type `explorer.exe`.

**Account 2 and account 1 show up on the same taskbar button.**
Account 2's AUMID is only written when the window exists. Open account 2 with `Launch-Claude.ps1 -Account 2` (not with "plain" Claude), and pin the new button. If you already had duplicate pinned icons, unpin them (section 6).

**The second instance quits by itself (exit code 0) as soon as it opens.**
It may be a single-instance lock (section 4.2). We did not see this on version 18.35363.2.0; see the source cited in the credits.

**Icon went blank after a Claude update.**
When Claude Desktop updates itself, the MSIX package moves to a new folder (for example `C:\Program Files\WindowsApps\Claude_18.x...` becomes `Claude_19.x...`), and the old folder disappears. If the Desktop shortcuts or account 2's taskbar button take their icon from `...\app\Claude.exe,0` in the old folder, they show a blank icon. For the taskbar, Windows keeps the icon that was current when the button was pinned, so a pinned button set up with the `Claude.exe` icon also goes blank. The scripts themselves are not affected: they look up the new path every time they run.
To fix an existing setup:
1. Copy the new [`scripts/Make-Icon.ps1`](scripts/Make-Icon.ps1) into `%USERPROFILE%\Claude-Launchers`, and replace `Launch-Claude.ps1` there with the new version (or, if you prefer, check that your `Launch-Claude.ps1` uses `Claude.ico` for the account 2 icon).
2. Run `Make-Icon.ps1` (section 4.3.1).
3. Run the shortcut block from section 4.6 again, so both Desktop shortcuts point to `Claude.ico`.
4. If account 2's taskbar button is blank: close account 2, right-click the blank button and choose **Unpin from taskbar**, open account 2 with the "Claude Account 2" shortcut, right-click its button and choose **Pin to taskbar**.

If the Desktop still shows the old or blank icon, press **F5** on the Desktop. If that does not help, Windows may be holding the old image in its icon cache: sign out and sign in again.

**It stopped working after a Claude update.**
Run the test from section 4.2 again, check that the window names (`"Claude"`, class `Chrome_WidgetWin_1`) and the link format (`claude://login/...`) are still the same, and look at `watcher.log`. The method depends on those details.

**Never try to fix things by touching `%LOCALAPPDATA%\Claude-Data`.** Do not delete, move or rename it. To clear account 1's data, use Claude itself: Settings, This computer, System, Storage (or Help, Troubleshooting).

---

## 10. Security

- **What the scripts kill:** only **main** `claude.exe` processes of the right account. The watcher kills account 1's (which is why it must be closed) and the temporary process Windows starts for the link. **Claude Code**'s `claude.exe` (in `%USERPROFILE%\.local\bin`) is always excluded. Account 2's launcher can kill account 2 itself in the recovery routine.
- **Login links are secrets:** the `claude://login/...` link may carry a one-time code. `watcher.ps1` writes **only the beginning of the link** to the log (hiding the rest with `<hidden>`) and never writes the full link. Even so, the full link sits for a moment in the command line of the process it starts; that is local, on your machine, but **do not run the watcher on a shared computer** and **do not paste login links anywhere** (not in email, chat or forums).
- No token, password or cookie is read, copied or written by the scripts.
- The scripts only create files in `%USERPROFILE%\Claude-Launchers` and in account 2's profile folder. They **do not touch** `%LOCALAPPDATA%\Claude-Data`.
- `-ExecutionPolicy Bypass` only applies to the run of that shortcut. The system policy does not change.
- **Never duplicate/copy the app** from the `WindowsApps` folder to run a "copy": it does not update itself and is one of the causes of problems reported by other people.
- Read the scripts before running them. In particular, `watcher.ps1` kills processes; make sure no account 1 Claude has unsaved work.

---

## 11. How to undo everything

1. Quit both accounts from the tray (right-click Claude's icon, Quit).
2. **Unpin** the "Claude Account 2" button from the taskbar and delete the "Claude Account 1" and "Claude Account 2" shortcuts from the Desktop.
3. Delete the scripts folder:

   ```powershell
   Remove-Item "$env:USERPROFILE\Claude-Launchers" -Recurse -Force
   ```
4. (Optional) Delete account 2's profile. **This deletes its login and local settings on this computer** (MCP, extensions, preferences). Conversations and projects stay in the account, in the cloud.

   ```powershell
   Remove-Item "$env:APPDATA\Claude-Account2" -Recurse -Force -ErrorAction SilentlyContinue
   Get-ChildItem "$env:LOCALAPPDATA\Packages\Claude_*\LocalCache\Roaming" -Filter 'Claude-Account2' -ErrorAction SilentlyContinue |
     Remove-Item -Recurse -Force
   ```
5. Pin Claude's normal icon again, if you had unpinned it.

**Never delete** `%LOCALAPPDATA%\Claude-Data` or account 1's data folder. Account 1 was never changed by this method.

---

## 12. Credits and references

- The core idea (`--user-data-dir` for a separate profile) comes from **chadtimbl**'s multi-account guide: `chadtimbl.in/writings/files/multi-account-claude-setup-guide.md`. That guide was written and verified for **macOS**, and includes a Windows appendix that the author marks as **unverified**.
- **Where Windows (MSIX) behaves differently from what that guide describes or leaves open**, according to what we tested:
  1. **The login:** the guide says the `claude://` link goes to "whichever instance is open" and recommends signing in with only one instance open. On Windows that was **not enough**: protocol activation opens a new default Claude even with everything closed. Hence the watcher.
  2. **Single-instance lock:** the appendix reports (unverified) that, from a certain version on, a lock in `%LOCALAPPDATA%\Claude-Data` would prevent the second instance, and proposes a separate `LOCALAPPDATA` for it. On version 18.35363.2.0 **we did not need that** (a second instance opened with account 1 open). We did not test the guide's alternative.
  3. **Executable and path:** the appendix says there are reports of Windows not allowing the executable in the `WindowsApps` folder to run. Here, running `<InstallLocation>\app\Claude.exe` in place worked, with no copy of the app.
  4. **Taskbar:** on Mac the "Dock" takes care of grouping; on Windows grouping is by AppUserModelID, which required the snippet that sets the AUMID, `RelaunchCommand`, icon and name on the account 2 window.
  5. **Reappearing from the tray:** on Windows the X hides it in the tray; forcing the window from outside breaks redrawing (section 3.6).
- Rules from the original guide that apply here too: one login at a time, never open the same profile twice at once, do not duplicate the app, and profile folder names must not be a prefix of one another.
- **Authorship:** method developed and tested on a real PC by the repository owner, with the help of an AI assistant, on 2026-12-07. The scripts are free to use, adapt and share, without warranty (see [LICENSE](LICENSE)).
- Tested version: Claude Desktop MSIX **18.35363.2.0**, Windows 11 (build 22000), Windows PowerShell 5.1. **It may break with updates.** If you find adjustments for other versions, please share them with the community (issues and pull requests are welcome).

---

## Contributing

Bug reports, fixes and improvements are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) first; it explains how to report a bug, how to suggest changes, and the style rules for the scripts. Participation is governed by the [Code of Conduct](CODE_OF_CONDUCT.md). For security problems, follow [SECURITY.md](SECURITY.md) and report them privately instead of opening a public issue. Questions go to [Discussions](https://github.com/holographiclilac/claude-desktop-multi-account-windows/discussions). All contributions are under the [MIT License](LICENSE).

---

*Not affiliated with Anthropic. "Claude" and "Claude Desktop" are names of their respective owner and are used here only to describe what the scripts work with.*
