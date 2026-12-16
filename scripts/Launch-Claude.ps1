# Launch-Claude.ps1
# Launcher for two Claude Desktop accounts side by side (MSIX install).
#   -Account 1 : opens / brings to front the regular Claude (account 1)
#   -Account 2 : opens / brings to front the account 2 Claude (its own profile folder)
# Account 2 also gets its own taskbar button (its own AppUserModelID).
#
# Unofficial community script. Not affiliated with or endorsed by Anthropic.
param([int]$Account = 1)

# --- Configuration ---------------------------------------------------------
# Profile folder of account 2. Do not name another profile so that this name is
# a prefix of it (e.g. do not use both "Claude-Account2" and "Claude-Account22").
$ProfileName = "Claude-Account2"
# Taskbar identity of account 2.
$Aumid       = "Claude.Account2"
$DisplayName = "Claude Account 2"
# ---------------------------------------------------------------------------

# --- App location (it changes with every update, so it is looked up every time) ---
$pkg = Get-AppxPackage -Name Claude
$app = $pkg.InstallLocation
$fam = $pkg.PackageFamilyName                       # e.g. Claude_<id>
$exe = Join-Path $app "app\Claude.exe"
$prof = Join-Path $env:APPDATA $ProfileName         # profile folder of account 2
$dll = Join-Path $PSScriptRoot "ClaudeWindows.dll"  # precompiled C# helper (speeds up later runs)

# --- Icon for the account 2 taskbar button ---
# A stable icon file in this script's folder (built by Make-Icon.ps1), so the
# button keeps its icon after a Claude update moves the install folder.
# If the file does not exist yet, try to build it once; if that fails, use the
# icon inside Claude.exe, as before.
$ico = Join-Path $PSScriptRoot "Claude.ico"
$makeIcon = Join-Path $PSScriptRoot "Make-Icon.ps1"
if (-not (Test-Path $ico) -and (Test-Path $makeIcon)) { & $makeIcon | Out-Null }
if (Test-Path $ico) { $icon = "$ico,0" } else { $icon = "$exe,0" }

# --- C# code: finds the Claude windows and sets the taskbar properties ---
# (The same code is available as a standalone file in ..\src\ClaudeWindows.cs)
$cs = @"
using System; using System.Text; using System.Runtime.InteropServices; using System.Collections.Generic;
[ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IPropertyStore {
  int GetCount(out uint c); int GetAt(uint i, out PropertyKey k); int GetValue(ref PropertyKey k, out PropVariant v);
  int SetValue(ref PropertyKey k, ref PropVariant v); int Commit(); }
[StructLayout(LayoutKind.Sequential)] public struct PropertyKey { public Guid fmtid; public uint pid; }
[StructLayout(LayoutKind.Explicit, Size=24)] public struct PropVariant { [FieldOffset(0)] public ushort vt; [FieldOffset(8)] public IntPtr p; }
public class ClaudeWindows {
  public delegate bool EW(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] static extern bool EnumWindows(EW cb, IntPtr p);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint c);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
  [DllImport("shell32.dll")] static extern int SHGetPropertyStoreForWindow(IntPtr h, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out IPropertyStore ps);
  static void Put(IPropertyStore ps, uint pid, string val) {
    var k = new PropertyKey { fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"), pid = pid };
    var v = new PropVariant { vt = 31, p = Marshal.StringToCoTaskMemUni(val) };
    ps.SetValue(ref k, ref v); Marshal.FreeCoTaskMem(v.p); }
  public static List<IntPtr> FindWindows(uint target) {
    var l = new List<IntPtr>();
    EnumWindows((h, p) => {
      uint pid; GetWindowThreadProcessId(h, out pid);
      if (pid != target) return true;
      var t = new StringBuilder(256); GetWindowText(h, t, 256);
      var c = new StringBuilder(256); GetClassName(h, c, 256);
      if (c.ToString() == "Chrome_WidgetWin_1" && t.ToString() == "Claude" && GetWindow(h, 4) == IntPtr.Zero) l.Add(h);
      return true; }, IntPtr.Zero);
    return l; }
  public static void BringToFront(IntPtr h) {
    if (IsIconic(h)) ShowWindow(h, 9);
    keybd_event(0x12, 0, 0, UIntPtr.Zero); SetForegroundWindow(h); keybd_event(0x12, 0, 2, UIntPtr.Zero); }
  public static int SetTaskbarIdentity(IntPtr h, string id, string cmd, string icon, string name) {
    var iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"); IPropertyStore ps;
    int hr = SHGetPropertyStoreForWindow(h, ref iid, out ps); if (hr != 0) return hr;
    Put(ps, 2, cmd); Put(ps, 3, icon); Put(ps, 4, name); Put(ps, 5, id); ps.Commit();
    Marshal.ReleaseComObject(ps); return 0; }
}
"@

# Compile only the first time (takes a few seconds); afterwards just load the finished DLL.
# If you edit the C# block above, delete ClaudeWindows.dll so it gets recompiled.
if (-not (Test-Path $dll)) { Add-Type -TypeDefinition $cs -OutputAssembly $dll -OutputType Library }
Add-Type -Path $dll

# MAIN Claude processes of the requested account.
# Ignores Electron child processes (--type=) and the claude.exe of Claude Code (%USERPROFILE%\.local\bin).
function MainProcesses {
  $t = Get-CimInstance Win32_Process -Filter "Name='claude.exe'" | Where-Object { $_.CommandLine -notmatch '--type=' -and $_.ExecutablePath -notlike '*\.local\bin\*' }
  if ($Account -eq 2) { $t | Where-Object { $_.CommandLine -match [regex]::Escape($ProfileName) } } else { $t | Where-Object { $_.CommandLine -notmatch [regex]::Escape($ProfileName) } }
}
function GetClaudeWindows { $l = @(); foreach ($m in @(MainProcesses)) { if ($m) { $l += [ClaudeWindows]::FindWindows([uint32]$m.ProcessId) } }; $l }
function VisibleWindows { @(GetClaudeWindows | Where-Object { [ClaudeWindows]::IsWindowVisible($_) }) }

# Opens Claude for the requested account. If an instance of that account is already running
# (hidden in the tray), Claude itself receives the request and SHOWS its own window
# (nothing is forced from the outside).
function OpenClaude {
  if ($Account -eq 2) { Start-Process $exe -ArgumentList "--user-data-dir=`"$prof`"" }
  else { $id = (Get-StartApps | Where-Object { $_.AppID -like "$fam!*" } | Select-Object -First 1).AppID
         if ($id) { Start-Process "explorer.exe" "shell:AppsFolder\$id" } else { Start-Process $exe } }
}
# Waits up to 30 s for a visible window.
function WaitForWindow { for ($i = 0; $i -lt 60; $i++) { $v = VisibleWindows; if ($v.Count -gt 0) { return $v }; Start-Sleep -Milliseconds 500 }; @() }

$vis = VisibleWindows
if ($vis.Count -eq 0) {
  OpenClaude
  $vis = WaitForWindow
  # Recovery (account 2 only): processes exist but no window appeared (a "stuck" instance).
  if ($vis.Count -eq 0 -and $Account -eq 2 -and @(MainProcesses).Count -gt 0) {
    MainProcesses | ForEach-Object { Stop-Process -Id $_.ProcessId -ErrorAction SilentlyContinue }
    Start-Sleep 4
    Get-CimInstance Win32_Process -Filter "Name='claude.exe'" | Where-Object { $_.CommandLine -match [regex]::Escape($ProfileName) } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep 2
    OpenClaude; $vis = WaitForWindow
  }
}
foreach ($h in $vis) {
  if ($Account -eq 2) {
    # Own taskbar button: AUMID, relaunch command, icon and name.
    $cmd = "`"$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe`" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -Account 2"
    [void][ClaudeWindows]::SetTaskbarIdentity($h, $Aumid, $cmd, $icon, $DisplayName)
  }
  # Only bring to front (do not force ShowWindow on a hidden window).
  [ClaudeWindows]::BringToFront($h)
}
"visible windows: " + $vis.Count
