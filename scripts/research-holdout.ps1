<#
.SYNOPSIS
  Run the LOCKED 2025 holdout (2025-01-01 -> today) ONCE for each combo that
  PASSed validation. This is the final, never-before-seen OOS test.

.DESCRIPTION
  Reads reports\validation_summary.csv, takes rows with verdict = PASS, pulls
  their exact parameters from reports\sweep_summary.csv, and runs run-backtest.ps1
  -Holdout for each (one time). Writes reports\holdout_summary.csv.

  DISCIPLINE: run once per locked combo; do NOT re-tune after seeing these.
#>
[CmdletBinding()]
param(
    [string]$Model = '1',
    [int]$PerRunTimeoutSec = 900
)
$ErrorActionPreference = 'Stop'
$here    = $PSScriptRoot
$harness = Join-Path $here 'run-backtest.ps1'
$repo    = Split-Path -Parent $here
$reports = Join-Path $repo 'reports'
$common  = Join-Path $env:APPDATA 'MetaQuotes\Terminal\Common\Files'
$lastCsv = Join-Path $common 'autoea_last_test.csv'
$valFile = Join-Path $reports 'validation_summary.csv'
$sweep   = Join-Path $reports 'sweep_summary.csv'
$out     = Join-Path $reports 'holdout_summary.csv'
if(-not (Test-Path $valFile)) { throw "no validation_summary.csv" }
if(-not (Test-Path $sweep))   { throw "no sweep_summary.csv" }
'strategy,symbol,val_pf,holdout_net,holdout_pf,holdout_trades,holdout_dd,holdout_sharpe,verdict' | Out-File $out -Encoding ascii

$sweepRows = Import-Csv $sweep
if(Get-Process terminal64 -ErrorAction SilentlyContinue) { Stop-Process -Name terminal64 -Force; Start-Sleep -Milliseconds 800 }

foreach($v in (Import-Csv $valFile))
  {
   if($v.verdict -ne 'PASS') { continue }
   $s = $sweepRows | Where-Object { $_.strategy -eq $v.strategy -and $_.symbol -eq $v.symbol } | Select-Object -First 1
   if($null -eq $s) { Write-Host ("  no params for {0} x {1}" -f $v.strategy,$v.symbol); continue }

   Write-Host ("===== HOLDOUT {0} x {1}  (LOCKED, run once) =====" -f $v.strategy,$v.symbol)
   if(Test-Path $lastCsv) { Remove-Item $lastCsv -Force }
   try {
      & powershell -NoProfile -File $harness -Symbol $v.symbol -Period H1 -Holdout `
           -Model $Model -Inputs $s.params -TimeoutSec $PerRunTimeoutSec | Out-Null
   } catch { Write-Host ("  run error: {0}" -f $_.Exception.Message) }

   if(Test-Path $lastCsv)
     {
      $m = @{}
      foreach($line in (Get-Content $lastCsv | Select-Object -Skip 1))
        {
         $p = $line -split ','
         if($p.Count -ge 2) { $m[$p[0]] = $p[1] }
        }
      $hnet = [double]$m['net_profit']; $hpf = [double]$m['profit_factor']
      $verdict = if($hnet -gt 0 -and $hpf -ge 1.2) { 'PASS' } elseif($hnet -gt 0) { 'WEAK' } else { 'FAIL' }
      ('{0},{1},{2},{3},{4},{5},{6},{7},{8}' -f `
          $v.strategy,$v.symbol,$v.val_pf,$m['net_profit'],$m['profit_factor'],$m['trades'],$m['dd_percent'],$m['sharpe'],$verdict) |
          Out-File $out -Append -Encoding ascii
      Write-Host ("  HOLDOUT: net={0} pf={1} trades={2} dd={3} -> {4}" -f $m['net_profit'],$m['profit_factor'],$m['trades'],$m['dd_percent'],$verdict)
     }
   else { Write-Host '  NORESULT'; ('{0},{1},{2},,,,,,NORESULT' -f $v.strategy,$v.symbol,$v.val_pf) | Out-File $out -Append -Encoding ascii }
  }
Write-Host ("=== holdout complete -> {0} ===" -f $out)
Get-Content $out
