<#
.SYNOPSIS
  Link this repo's MQL5 source into the MetaTrader 5 data folder via directory
  junctions, so MetaEditor can compile it in place.

.DESCRIPTION
  Creates (or verifies) two junctions -- no admin required, same-volume:
    <MT5>\MQL5\Experts\AutoEA  ->  <repo>\MQL5\Experts
    <MT5>\MQL5\Include\AutoEA  ->  <repo>\MQL5\Include
  Idempotent: a junction already pointing at the correct target is left as-is;
  one pointing elsewhere is recreated; a real (non-junction) directory at the
  link path is reported and never clobbered.

.PARAMETER TerminalId
  MT5 terminal data-folder id under %APPDATA%\MetaQuotes\Terminal. Defaults to
  this machine's terminal. If that folder is absent, auto-detects a single
  terminal that contains an MQL5 folder.

.PARAMETER Check
  Verify-only mode: report state, create/modify nothing. Exits non-zero if any
  link is missing or wrong (useful as a pre-flight gate).

.EXAMPLE
  powershell -File scripts\setup-junction.ps1
  powershell -File scripts\setup-junction.ps1 -Check
#>
[CmdletBinding()]
param(
    [string]$TerminalId = 'D0E8209F77C8CF37AD8BF550E51FF075',
    [switch]$Check
)

$ErrorActionPreference = 'Stop'

# Normalize a path for case-insensitive comparison (full path, no trailing slash).
function Get-NormalPath([string]$p) {
    if ([string]::IsNullOrWhiteSpace($p)) { return '' }
    return ([System.IO.Path]::GetFullPath($p)).TrimEnd('\').ToLowerInvariant()
}

# Resolve the MT5 data-folder MQL5 root, auto-detecting if the default id is gone.
function Resolve-Mt5Mql5([string]$id) {
    $base = Join-Path $env:APPDATA 'MetaQuotes\Terminal'
    $candidate = Join-Path (Join-Path $base $id) 'MQL5'
    if (Test-Path -LiteralPath $candidate) { return $candidate }

    Write-Warning "Terminal '$id' not found under $base -- auto-detecting."
    $found = @()
    if (Test-Path -LiteralPath $base) {
        foreach ($d in Get-ChildItem -LiteralPath $base -Directory) {
            $m = Join-Path $d.FullName 'MQL5'
            if (Test-Path -LiteralPath $m) { $found += $m }
        }
    }
    if ($found.Count -eq 1) { return $found[0] }
    if ($found.Count -eq 0) { throw "No MT5 terminal with an MQL5 folder found under $base." }
    throw "Multiple MT5 terminals found; pass -TerminalId. Candidates:`n" + ($found -join "`n")
}

# Ensure (or check) one junction. Returns $true if the link is correct afterwards.
function Set-RepoJunction([string]$linkPath, [string]$targetPath, [bool]$checkOnly) {
    $label   = Split-Path -Leaf (Split-Path -Parent $linkPath)  # 'Experts' or 'Include'
    $wantNorm = Get-NormalPath $targetPath

    if (-not (Test-Path -LiteralPath $targetPath)) {
        Write-Host ("[FAIL] {0,-8} target missing: {1}" -f $label, $targetPath) -ForegroundColor Red
        return $false
    }

    if (Test-Path -LiteralPath $linkPath) {
        $item = Get-Item -LiteralPath $linkPath -Force
        if ($item.LinkType -eq 'Junction') {
            $actual = @($item.Target)[0]
            if ((Get-NormalPath $actual) -eq $wantNorm) {
                # Live-link sanity: the junction must enumerate.
                try { Get-ChildItem -LiteralPath $linkPath -Force | Out-Null } catch {
                    Write-Host ("[FAIL] {0,-8} junction exists but is not readable: {1}" -f $label, $linkPath) -ForegroundColor Red
                    return $false
                }
                Write-Host ("[OK]   {0,-8} {1}  ->  {2}" -f $label, $linkPath, $targetPath) -ForegroundColor Green
                return $true
            }
            Write-Host ("[WARN] {0,-8} junction points elsewhere: {1}  ->  {2}" -f $label, $linkPath, $actual) -ForegroundColor Yellow
            if ($checkOnly) { return $false }
            (Get-Item -LiteralPath $linkPath -Force).Delete()
        }
        else {
            Write-Host ("[FAIL] {0,-8} a real (non-junction) item exists at {1} -- refusing to clobber." -f $label, $linkPath) -ForegroundColor Red
            return $false
        }
    }
    else {
        if ($checkOnly) {
            Write-Host ("[MISS] {0,-8} not linked: {1}" -f $label, $linkPath) -ForegroundColor Yellow
            return $false
        }
    }

    # Create the junction (parent must exist; it always does in a real MT5 install).
    New-Item -ItemType Junction -Path $linkPath -Target $targetPath | Out-Null
    Write-Host ("[MADE] {0,-8} {1}  ->  {2}" -f $label, $linkPath, $targetPath) -ForegroundColor Cyan
    return $true
}

# --- main -------------------------------------------------------------------
$repoMql5 = Join-Path (Split-Path -Parent $PSScriptRoot) 'MQL5'
if (-not (Test-Path -LiteralPath $repoMql5)) { throw "Repo MQL5 folder not found at $repoMql5" }

$mt5Mql5 = Resolve-Mt5Mql5 $TerminalId
Write-Host ("Repo MQL5 : {0}" -f $repoMql5)
Write-Host ("MT5  MQL5 : {0}" -f $mt5Mql5)
Write-Host ("Mode      : {0}`n" -f $(if ($Check) { 'CHECK (no changes)' } else { 'ENSURE' }))

$ok = $true
$ok = (Set-RepoJunction (Join-Path $mt5Mql5 'Experts\AutoEA') (Join-Path $repoMql5 'Experts') $Check.IsPresent) -and $ok
$ok = (Set-RepoJunction (Join-Path $mt5Mql5 'Include\AutoEA') (Join-Path $repoMql5 'Include') $Check.IsPresent) -and $ok

Write-Host ''
if ($ok) {
    Write-Host 'All junctions OK. Open MQL5\Experts\AutoEA\AutoEA.mq5 in MetaEditor and press F7.' -ForegroundColor Green
    exit 0
}
else {
    if ($Check) { Write-Host 'Check failed -- run without -Check to create/fix.' -ForegroundColor Yellow }
    else        { Write-Host 'One or more junctions could not be set -- see messages above.' -ForegroundColor Red }
    exit 1
}
