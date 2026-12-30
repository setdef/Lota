# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later

# Lota's development tools on Windows, from the pins in mise.toml, as
# bin/setup does on Linux and macOS. Run it from PowerShell in the
# checkout. Every step does nothing when it is already satisfied, so it is
# quick to run again, and under CI=true it never prompts.
#
# It needs mise (https://mise.jdx.dev), which it does not install. It
# installs the tools mise.toml pins for Windows (Ruby, Python, the REUSE
# tool, clang-format, and on x64 clang-tidy, actionlint, ShellCheck,
# Cutter, Alibi, and CrossLint; CMake and Ninja come from MSYS2), and the MSYS2 packages .github/windows_checks.sh builds with, in
# the MSYS2 at C:\msys64 or in a RubyInstaller devkit's, offering to
# install MSYS2 with winget when there is neither. It installs no bundle:
# those checks run without Bundler, and the pre-push hook
# (.githooks/pre-push) installs it when it is missing.
$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if (-not (Get-Command mise -ErrorAction SilentlyContinue)) {
  Write-Error "mise isn't installed. Please install it to continue: https://mise.jdx.dev"
  exit 1
}

# LÖVE's engine (vendor/love) and the libraries it builds against.
git submodule update --init

# mise.toml gives Windows only Ruby, Python, uv, the REUSE tool,
# clang-format, and on x64 clang-tidy, actionlint, ShellCheck, Cutter,
# Alibi, and CrossLint: its other tools have an os option that leaves
# Windows out.
mise install
mise x -- reuse --version

# MSYS2's compiler and make build Ruby's native gems and Lota's extension.
# The Windows checks build in its UCRT64 environment
# (doc/contributors/windows.md).
# A RubyInstaller devkit is found in C:\Ruby*, or beside any ruby.exe on the
# PATH, wherever it was installed.
function Find-Msys2 {
  $devkits = @(Get-ChildItem -Path "C:\Ruby*" -Directory -ErrorAction SilentlyContinue | ForEach-Object FullName)
  $devkits += @(Get-Command ruby.exe -All -ErrorAction SilentlyContinue | ForEach-Object { Split-Path (Split-Path $_.Source) })
  @("C:\msys64") + @($devkits | ForEach-Object { Join-Path $_ "msys64" }) |
    Where-Object { Test-Path "$_\usr\bin\pacman.exe" } | Select-Object -First 1
}

$msys = Find-Msys2
# Under CI=true nothing may prompt or ask for administrator rights.
if (-not $msys -and $env:CI -ne "true") {
  $answer = Read-Host "MSYS2 is not installed. Install it now with winget? This may require administrator privileges. [Y/n]"
  if (-not $answer -or $answer -match '^[Yy]') {
    winget install --id MSYS2.MSYS2 --accept-source-agreements --accept-package-agreements
    $msys = Find-Msys2
  }
}
$packages = @("patch", "make", "mingw-w64-ucrt-x86_64-gcc", "mingw-w64-ucrt-x86_64-cmake", "mingw-w64-ucrt-x86_64-ninja", "mingw-w64-ucrt-x86_64-ccache")
if ($msys) {
  & "$msys\usr\bin\pacman.exe" -S --needed --noconfirm @packages
} else {
  Write-Warning "No MSYS2 found. Install these packages in MSYS2 (pacman -S --needed): $($packages -join ' ')"
}

Write-Host "Done. Run the Windows checks from a UCRT64 shell with: bash .github/windows_checks.sh"
