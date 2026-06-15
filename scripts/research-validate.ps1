<#
.SYNOPSIS
  Validate each best-train combo on a withheld pre-2025 window (default 2024 H2)
  by replaying its exact parameters as a single test. OOS check before locking.

.DESCRIPTION
  Reads reports\sweep_summary.csv, and for each profitable train combo runs a
  single test over the validation window with that combo's full parameter string
  fed back via -Inputs. Writes reports\validation_summary.csv (train vs val) with
  a verdict: PASS (val net>0 and PF>=1.2), WEAK (net>0), or FAIL.

  Validation window is pre-2025 (holdout stays hidden).
#>
[CmdletBinding()]
param(
    [string]$ValFrom = '2024.07.01',
    [string]$ValTo   = '2024.12.31',
    [string]$Model = '1',
    [int]$PerRunTimeoutSec = 600
)
$ErrorActionPreference = 'Stop'
$here    = $PSScriptRoot
$harness = Join-Path $here 'run-backtest.ps1'
$repo    = Split-Path -Parent $here
$reports = Join-Path $repo 'reports'
$common  = Join-Path $env:APPDATA 'MetaQuotes\Terminal\Common\Files'
$lastCsv = Join-Path $common 'autoea_last_test.csv'
$sweep   = Join-Path $reports 'sweep_summary.csv'
$out     = Join-Path $reports 'validation_summary.csv'
if(-not (Test-Path $sweep)) { throw "no sweep_summary.csv at $sweep" }
'strategy,symbol,train_net,train_pf,train_dd,val_net,val_pf,val_trades,val_dd,val_sharpe,verdict' | Out-File $out -Encoding ascii

if(Get-Process terminal64 -ErrorAction SilentlyContinue) { Stop-Process -Name terminal64 -Force; Start-Sleep -Milliseconds 800 }

foreach($r in (Import-Csv $sweep))
  {
   if($r.best_score -eq 'FAILED' -or $r.best_score -eq 'EMPTY') { continue }
   if([double]$r.net_profit -le 0)
     {
      ('{0},{1},{2},{3},{4},,,,,,SKIP(train<=0)' -f $r.strategy,$r.symbol,$r.net_profit,$r.profit_factor,$r.dd_percent) | Out-File $out -Append -Encoding ascii
      continue
     }
   Write-Host ("===== VALIDATE {0} x {1}  ({2}..{3}) =====" -f $r.strategy,$r.symbol,$ValFrom,$ValTo)
   if(Test-Path $lastCsv) { Remove-Item $lastCsv -Force }
   try {
      & powershell -NoProfile -File $harness -Symbol $r.symbol -Period H1 -From $ValFrom -To $ValTo `
           -Model $Model -Inputs $r.params -TimeoutSec $PerRunTimeoutSec | Out-Null
   } catch { Write-Host ("  run error: {0}" -f $_.Exception.Message) }

   if(Test-Path $lastCsv)
     {
      $m = @{}
      foreach($line in (Get-Content $lastCsv | Select-Object -Skip 1))
        {
         $p = $line -split ','
         if($p.Count -ge 2) { $m[$p[0]] = $p[1] }
        }
      $vnet = [double]$m['net_profit']; $vpf = [double]$m['profit_factor']
      $verdict = if($vnet -gt 0 -and $vpf -ge 1.2) { 'PASS' } elseif($vnet -gt 0) { 'WEAK' } else { 'FAIL' }
      ('{0},{1},{2},{3},{4},{5},{6},{7},{8},{9},{10}' -f `
          $r.strategy,$r.symbol,$r.net_profit,$r.profit_factor,$r.dd_percent,`
          $m['net_profit'],$m['profit_factor'],$m['trades'],$m['dd_percent'],$m['sharpe'],$verdict) |
          Out-File $out -Append -Encoding ascii
      Write-Host ("  val: net={0} pf={1} trades={2} dd={3} -> {4}" -f $m['net_profit'],$m['profit_factor'],$m['trades'],$m['dd_percent'],$verdict)
     }
   else
     {
      ('{0},{1},{2},{3},{4},,,,,,NORESULT' -f $r.strategy,$r.symbol,$r.net_profit,$r.profit_factor,$r.dd_percent) | Out-File $out -Append -Encoding ascii
      Write-Host '  NORESULT'
     }
  }
Write-Host ("=== validation complete -> {0} ===" -f $out)
Get-Content $out
