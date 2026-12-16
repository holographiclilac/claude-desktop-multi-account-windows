# Make-Icon.ps1
# Builds Claude.ico, a stable multi-size icon file, in this script's folder
# (usually %USERPROFILE%\Claude-Launchers), from the PNG icons that ship inside
# the Claude MSIX package. Unlike the install folder, this folder does not change
# when Claude updates, so the Desktop shortcuts and the account 2 taskbar button
# keep their icon after an update.
# Run it once during setup, and again if you want to refresh the icon.
#
# Unofficial community script. Not affiliated with or endorsed by Anthropic.

$out = Join-Path $PSScriptRoot "Claude.ico"

# --- Find the PNG icons of the installed Claude package ---
$pkg = Get-AppxPackage -Name Claude
$imgs = @()
if ($pkg) {
  $assets = Join-Path $pkg.InstallLocation "assets"
  foreach ($s in 256, 48, 32, 24, 16) {
    $f = Join-Path $assets "Square44x44Logo.targetsize-${s}_altform-unplated.png"
    if (Test-Path $f) { $imgs += , @($s, [IO.File]::ReadAllBytes($f)) }
  }
}

# Fallback: the icon assets were not found (another Claude version may lay them out
# differently). Do not write Claude.ico; the shortcuts and the launcher then use
# the icon inside Claude.exe, as before.
if ($imgs.Count -eq 0) {
  "icon assets not found in the Claude package; Claude.ico was not created."
  "The shortcuts and the account 2 taskbar button will use the icon inside Claude.exe."
  return
}

# --- Write the ICO file: header, one 16-byte entry per image, then the PNG data ---
# (ICO files may hold PNG images directly; Windows Vista and later read them.)
$ms = New-Object System.IO.MemoryStream
$bw = New-Object System.IO.BinaryWriter $ms
$bw.Write([uint16]0)               # reserved
$bw.Write([uint16]1)               # type: 1 = icon
$bw.Write([uint16]$imgs.Count)     # number of images
$offset = 6 + 16 * $imgs.Count     # image data starts after the entries
foreach ($img in $imgs) {
  $s = [int]$img[0]; $data = [byte[]]$img[1]
  $bw.Write([byte]($s % 256))       # width  (0 means 256)
  $bw.Write([byte]($s % 256))       # height (0 means 256)
  $bw.Write([byte]0)               # colors in palette (0 = no palette)
  $bw.Write([byte]0)               # reserved
  $bw.Write([uint16]1)             # color planes
  $bw.Write([uint16]32)            # bits per pixel
  $bw.Write([uint32]$data.Length)  # size of the image data
  $bw.Write([uint32]$offset)       # where the image data starts
  $offset += $data.Length
}
foreach ($img in $imgs) { $bw.Write([byte[]]$img[1]) }
$bw.Flush()
[IO.File]::WriteAllBytes($out, $ms.ToArray())
$bw.Close()

"icon written: $out (" + $imgs.Count + " sizes: " + (($imgs | ForEach-Object { $_[0] }) -join ", ") + ")"
