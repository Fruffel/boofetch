# boofetch installer for Windows: downloads a release, verifies its checksum, installs it.
#
#   irm https://raw.githubusercontent.com/Fruffel/boofetch/main/install.ps1 | iex
#
# With options, run it as a script block:
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/Fruffel/boofetch/main/install.ps1))) -Version v0.3.0
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/Fruffel/boofetch/main/install.ps1))) -Uninstall
#
# Env: BOOFETCH_INSTALL_DIR (default %LOCALAPPDATA%\Programs\boofetch), BOOFETCH_VERSION (default latest)

param(
  [string]$Version = $(if ($env:BOOFETCH_VERSION) { $env:BOOFETCH_VERSION } else { 'latest' }),
  [string]$Dir = $(if ($env:BOOFETCH_INSTALL_DIR) { $env:BOOFETCH_INSTALL_DIR } else { Join-Path $env:LOCALAPPDATA 'Programs\boofetch' }),
  [switch]$NoAlias,
  [switch]$NoPath,
  [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'      # the progress bar makes downloads crawl on 5.1
$Repo = 'Fruffel/boofetch'

# glyphs built at runtime so the file stays pure ASCII (PowerShell 5.1 misreads UTF-8 scripts)
$Dagger = [string][char]0x2020; $Cross = [string][char]0x2717; $Dot = [string][char]0x00B7

function Say([string]$msg) { Write-Host "$Dagger " -ForegroundColor DarkRed -NoNewline; Write-Host $msg }
function Info([string]$msg) { Write-Host "  $msg" -ForegroundColor DarkGray }
function Die([string]$msg) { Write-Host "$Cross $msg" -ForegroundColor Red; throw "boofetch install failed: $msg" }

function Get-UserPath { [Environment]::GetEnvironmentVariable('Path', 'User') }
function Set-UserPath([string]$value) { [Environment]::SetEnvironmentVariable('Path', $value, 'User') }
function Split-PathList([string]$value) { if ($value) { $value -split ';' | Where-Object { $_ } } else { @() } }

if ($Uninstall) {
  if (Test-Path $Dir) { Remove-Item -Recurse -Force $Dir; Say "removed $Dir" } else { Info "nothing to remove in $Dir" }
  $kept = Split-PathList (Get-UserPath) | Where-Object { $_.TrimEnd('\') -ne $Dir.TrimEnd('\') }
  Set-UserPath ($kept -join ';')
  Info "your config (if any) lives in $env:APPDATA\boofetch"
  Say "it's gone. for now."
  return
}

# -- platform ----------------------------------------------------------
$arch = $env:PROCESSOR_ARCHITECTURE
if ($env:PROCESSOR_ARCHITEW6432) { $arch = $env:PROCESSOR_ARCHITEW6432 }
switch ($arch) {
  'AMD64' { }
  'ARM64' { Info 'ARM64 Windows: installing the x64 build, which runs under emulation' }
  default { Die "no prebuilt binary for $arch" }
}

# PowerShell 5.1 defaults to old TLS; GitHub needs 1.2+
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

# -- which release -----------------------------------------------------
if ($Version -eq 'latest') {
  try { $Version = (Invoke-RestMethod -UseBasicParsing "https://api.github.com/repos/$Repo/releases/latest").tag_name }
  catch { Die "couldn't reach GitHub to find the latest release ($($_.Exception.Message))" }
}
if (-not $Version.StartsWith('v')) { $Version = "v$Version" }

$asset = "boofetch-$Version-windows-x86_64.zip"
$base = "https://github.com/$Repo/releases/download/$Version"
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("boofetch-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $tmp | Out-Null

try {
  Say "summoning boofetch $Version (windows x86_64)"
  try {
    Invoke-WebRequest -UseBasicParsing "$base/$asset" -OutFile (Join-Path $tmp $asset)
    Invoke-WebRequest -UseBasicParsing "$base/SHA256SUMS" -OutFile (Join-Path $tmp 'SHA256SUMS')
  } catch { Die "download failed: $base/$asset ($($_.Exception.Message))" }

  # -- verify ----------------------------------------------------------
  $line = Get-Content (Join-Path $tmp 'SHA256SUMS') | Where-Object { ($_ -split '\s+\*?')[1] -eq $asset }
  if (-not $line) { Die "$asset is not listed in SHA256SUMS" }
  $expected = ($line -split '\s+')[0].ToLower()
  $actual = (Get-FileHash -Algorithm SHA256 (Join-Path $tmp $asset)).Hash.ToLower()
  if ($expected -ne $actual) { Die "checksum mismatch for ${asset}: refusing to install" }
  Info "checksum ok  $actual"

  Expand-Archive -Path (Join-Path $tmp $asset) -DestinationPath $tmp -Force
  $exe = Get-ChildItem -Path $tmp -Recurse -Filter 'boofetch.exe' | Select-Object -First 1
  if (-not $exe) { Die 'boofetch.exe is missing from the archive' }
  & $exe.FullName --version | Out-Null
  if ($LASTEXITCODE -ne 0) { Die "the downloaded binary doesn't run on this machine" }

  # -- install ---------------------------------------------------------
  New-Item -ItemType Directory -Force -Path $Dir | Out-Null
  $target = Join-Path $Dir 'boofetch.exe'
  Copy-Item -Force $exe.FullName $target
  Say "installed $target"

  $run = 'boofetch'
  if (-not $NoAlias) {
    $boo = Join-Path $Dir 'boo.exe'
    $other = Get-Command boo -ErrorAction SilentlyContinue | Where-Object { $_.Source -ne $boo } | Select-Object -First 1
    if ($other) {
      Info "skipped the 'boo' shortcut: $($other.Source) already answers to that name"
    } else {
      Remove-Item -Force $boo -ErrorAction SilentlyContinue
      try { New-Item -ItemType HardLink -Path $boo -Target $target | Out-Null }
      catch { Copy-Item -Force $target $boo }      # FAT drives and friends can't hard link
      Say "installed $boo"
      $run = 'boo'
    }
  }

  if (-not $NoPath) {
    $paths = Split-PathList (Get-UserPath)
    if (-not ($paths | Where-Object { $_.TrimEnd('\') -eq $Dir.TrimEnd('\') })) {
      Set-UserPath ((@($paths) + $Dir) -join ';')
      Say "added $Dir to your PATH (new terminals pick it up)"
    }
    if (-not (($env:Path -split ';') -contains $Dir)) { $env:Path = "$env:Path;$Dir" }
  }

  Write-Host ''
  Write-Host "  it lives. run: $run" -ForegroundColor Red
  Info "  themes:  $run --themes   $Dot   config: $env:APPDATA\boofetch\config"
  Info '  best in Windows Terminal: truecolor, braille and half blocks all render there'
}
finally {
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
