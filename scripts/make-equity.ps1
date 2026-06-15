<#
.SYNOPSIS
  Produce per-bar equity curves for the top methods over a continuous window
  (default 2023-01 -> 2026-06) for offline charting. Uses -Viz (single run,
  guard bypassed) since the methods are already locked.

.DESCRIPTION
  Rebuilds each method's parameters from reports\sweep_summary.csv, runs it once,
  and copies Common\Files\autoea_equity.csv to reports\equity_<method>.csv.
#>
[CmdletBinding()]
param(
    [string]$From = '2023.01.01', [string]$To = '2026.06.01',
    [string]$Model = '1', [int]$PerRunTimeoutSec = 900
)
$ErrorActionPreference = 'Stop'
$here    = $PSScriptRoot
$harness = Join-Path $here 'run-backtest.ps1'
$repo    = Split-Path -Parent $here
$reports = Join-Path $repo 'reports'
$common  = Join-Path $env:APPDATA 'MetaQuotes\Terminal\Common\Files'
$eqCsv   = Join-Path $common 'autoea_equity.csv'
$dealsCsv = Join-Path $common 'autoea_deals.csv'
$sweep   = Join-Path $reports 'sweep_summary.csv'
if(-not (Test-Path $sweep)) { throw "no sweep_summary.csv" }

$useFlag = @{ trend='InpUseTrend'; meanrev='InpUseMeanRev'; breakout='InpUseBreakout'; macd='InpUseMacd';
              stoch='InpUseStoch'; keltner='InpUseKeltner'; rsima='InpUseRsiMa'; cci='InpUseCci' }
$prefix  = @{ trend='InpTF_'; meanrev='InpMR_'; breakout='InpBO_'; macd='InpMC_';
              stoch='InpST_'; keltner='InpKL_'; rsima='InpRM_'; cci='InpCC_' }
$allFlags = @($useFlag.Values)

$best = @{}
foreach($r in (Import-Csv $sweep))
  {
   $st = $r.strategy
   if(-not $useFlag.ContainsKey($st)) { continue }
   if($r.best_score -eq 'FAILED' -or $r.best_score -eq 'EMPTY') { continue }
   $own = @{}
   foreach($kv in ($r.params -split ';'))
     { $p = $kv -split '=', 2; if($p.Count -ne 2) { continue }
       $k = $p[0].Trim(); if($k.StartsWith($prefix[$st])) { $own[$k] = $p[1].Trim() } }
   $best[$st] = $own
  }
$ALL = @('trend','meanrev','breakout','macd','stoch','keltner','rsima','cci')

$methods = @(
   @{ name='ALL-vote2';      members=$ALL;                  mode=1; agree=2 },
   @{ name='ALL-portfolio';  members=$ALL;                  mode=0; agree=2 },
   @{ name='breakout+trend'; members=@('breakout','trend'); mode=0; agree=2 },
   @{ name='breakout+cci';   members=@('breakout','cci');   mode=0; agree=2 },
   @{ name='trend';          members=@('trend');            mode=0; agree=2 }
)

function Build-Inputs($members, $mode, $agree)
  {
   $ti = @()
   foreach($fl in $allFlags)
     { $on=$false; foreach($m in $members){ if($useFlag[$m] -eq $fl){ $on=$true } }
       $ti += ('{0}={1}' -f $fl, $(if($on){'true'}else{'false'})) }
   foreach($m in $members) { foreach($k in $best[$m].Keys) { $ti += ('{0}={1}' -f $k, $best[$m][$k]) } }
   $ti += ('InpCombineMode={0}' -f $mode); $ti += ('InpVoteMinAgree={0}' -f $agree); $ti += 'InpRiskPct=1.0'
   return ($ti -join ';')
  }

if(Get-Process terminal64 -ErrorAction SilentlyContinue) { Stop-Process -Name terminal64 -Force; Start-Sleep -Milliseconds 800 }

foreach($meth in $methods)
  {
   Write-Host ("===== EQUITY {0}  ({1}..{2}) =====" -f $meth.name,$From,$To)
   $inp = Build-Inputs $meth.members $meth.mode $meth.agree
   if(Test-Path $eqCsv)    { Remove-Item $eqCsv -Force }
   if(Test-Path $dealsCsv) { Remove-Item $dealsCsv -Force }
   try { & powershell -NoProfile -File $harness -Symbol 'GOLD#' -Period H1 -Viz -From $From -To $To -Model $Model -Inputs $inp -TimeoutSec $PerRunTimeoutSec | Out-Null } catch {}
   if(Test-Path $eqCsv)
     {
      $dest = Join-Path $reports ("equity_{0}.csv" -f $meth.name)
      Copy-Item $eqCsv $dest -Force
      $n = (Get-Content $dest | Measure-Object -Line).Lines
      Write-Host ("  saved {0} ({1} rows)" -f $dest, $n)
     }
   else { Write-Host "  NO equity csv produced" }
   if(Test-Path $dealsCsv)
     {
      $dd = Join-Path $reports ("deals_{0}.csv" -f $meth.name)
      Copy-Item $dealsCsv $dd -Force
      Write-Host ("  saved {0}" -f $dd)
     }
  }
Write-Host "=== equity curves done ==="
Get-ChildItem (Join-Path $reports 'equity_*.csv') | Select-Object Name, Length | Format-Table -AutoSize
