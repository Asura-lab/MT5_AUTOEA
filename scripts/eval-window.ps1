<#
.SYNOPSIS
  Evaluate the top locked methods over an arbitrary window (-Viz single run) and
  collect summary stats + equity curve + deals, tagged by window.

.EXAMPLE
  powershell -NoProfile -File scripts\eval-window.ps1 -From 2026.01.01 -Tag 2026
  (To defaults to today.)  Outputs: reports\eval_<tag>_summary.csv,
  reports\eq_<tag>_<method>.csv, reports\dl_<tag>_<method>.csv
#>
[CmdletBinding()]
param(
    [string]$From = '2026.01.01', [string]$To, [string]$Tag = '2026',
    [string]$Model = '1', [int]$PerRunTimeoutSec = 600
)
$ErrorActionPreference = 'Stop'
if(-not $To) { $To = (Get-Date).ToString('yyyy.MM.dd') }
$here    = $PSScriptRoot
$harness = Join-Path $here 'run-backtest.ps1'
$repo    = Split-Path -Parent $here
$reports = Join-Path $repo 'reports'
$common  = Join-Path $env:APPDATA 'MetaQuotes\Terminal\Common\Files'
$lastCsv = Join-Path $common 'autoea_last_test.csv'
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
$summary = Join-Path $reports ("eval_{0}_summary.csv" -f $Tag)
'method,net_profit,profit_factor,trades,win,loss,dd_percent,sharpe' | Out-File $summary -Encoding ascii

Write-Host ("Window: {0} .. {1}" -f $From,$To)
foreach($meth in $methods)
  {
   Write-Host ("===== EVAL {0} =====" -f $meth.name)
   $inp = Build-Inputs $meth.members $meth.mode $meth.agree
   foreach($x in @($lastCsv,$eqCsv,$dealsCsv)) { if(Test-Path $x) { Remove-Item $x -Force } }
   try { & powershell -NoProfile -File $harness -Symbol 'GOLD#' -Period H1 -Viz -From $From -To $To -Model $Model -Inputs $inp -TimeoutSec $PerRunTimeoutSec | Out-Null } catch {}
   $m = @{}
   if(Test-Path $lastCsv) { foreach($line in (Get-Content $lastCsv | Select-Object -Skip 1)) { $p = $line -split ','; if($p.Count -ge 2) { $m[$p[0]] = $p[1] } } }
   ('{0},{1},{2},{3},{4},{5},{6},{7}' -f $meth.name,$m['net_profit'],$m['profit_factor'],$m['trades'],$m['win_trades'],$m['loss_trades'],$m['dd_percent'],$m['sharpe']) | Out-File $summary -Append -Encoding ascii
   Write-Host ("  net={0} pf={1} trades={2} dd={3} sharpe={4}" -f $m['net_profit'],$m['profit_factor'],$m['trades'],$m['dd_percent'],$m['sharpe'])
   if(Test-Path $eqCsv)    { Copy-Item $eqCsv    (Join-Path $reports ("eq_{0}_{1}.csv" -f $Tag,$meth.name)) -Force }
   if(Test-Path $dealsCsv) { Copy-Item $dealsCsv (Join-Path $reports ("dl_{0}_{1}.csv" -f $Tag,$meth.name)) -Force }
  }
Write-Host ("=== eval done -> {0} ===" -f $summary)
Get-Content $summary
