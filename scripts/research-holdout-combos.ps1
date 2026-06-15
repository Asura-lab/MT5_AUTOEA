<#
.SYNOPSIS
  Run the LOCKED 2025 holdout (2025-01-01 -> today) ONCE for the top-N methods of
  a validation ranking, for ANY symbol. Rebuilds each method's parameters from
  reports\sweep_summary.csv (same logic as research-combos.ps1).

.DESCRIPTION
  Reconstructs the FULL method universe (8 singles + 28 pairwise PORTFOLIO combos +
  ALL-portfolio / ALL-vote2 / ALL-vote3 / vote-trio) exactly like research-combos.ps1,
  then selects which to hold out:
    - default: the top-N positive-score methods from -RankedCsv (methods_ranked.csv);
    - or an explicit -MethodList (comma-separated) to reproduce a hand-picked set.
  Runs -Holdout (2025-01-01 -> today) for each and writes a per-symbol result CSV,
  plus a per-method deal log + equity curve (holdout_dl_/holdout_eq_) so each locked
  holdout number can be re-derived offline without re-running the tester.

  DISCIPLINE: the holdout is the locked test. Selection happens on the pre-2025
  validation ranking; the holdout is touched ONCE per method. Never re-tune after
  seeing these numbers. The run-backtest -Holdout guard fixes the date window.

.EXAMPLE
  powershell -NoProfile -File scripts\research-holdout-combos.ps1 -Symbol EURUSD -TopN 6
.EXAMPLE
  powershell -NoProfile -File scripts\research-holdout-combos.ps1 -Symbol 'GOLD#' `
      -MethodList 'ALL-vote2,ALL-portfolio,breakout+cci,breakout+trend,rsima,trend'
#>
[CmdletBinding()]
param(
    [string]$Symbol = 'GOLD#',
    [int]$TopN = 6,
    [string]$MethodList,             # optional explicit comma-separated method names (overrides TopN)
    [string]$Model = '4',            # 4 = every tick based on real ticks (firm rule)
    [int]$PerRunTimeoutSec = 900,
    [string]$RankedCsv,              # default reports\methods_ranked.csv
    [string]$Out                     # default reports\holdout_<symbol>.csv
)
$ErrorActionPreference = 'Stop'
$here    = $PSScriptRoot
$harness = Join-Path $here 'run-backtest.ps1'
$repo    = Split-Path -Parent $here
$reports = Join-Path $repo 'reports'
$common  = Join-Path $env:APPDATA 'MetaQuotes\Terminal\Common\Files'
$lastCsv  = Join-Path $common 'autoea_last_test.csv'
$dealsCsv = Join-Path $common 'autoea_deals.csv'    # per-run deal dump (EA DumpDeals on OnDeinit)
$eqCsv    = Join-Path $common 'autoea_equity.csv'   # per-bar equity curve (EA LogEquity)
$sweep   = Join-Path $reports 'sweep_summary.csv'
if(-not $RankedCsv) { $RankedCsv = Join-Path $reports 'methods_ranked.csv' }
$symSafe = ($Symbol -replace '[^A-Za-z0-9]','')
if(-not $Out) { $Out = Join-Path $reports ("holdout_{0}.csv" -f $symSafe) }
if(-not (Test-Path $sweep)) { throw "no sweep_summary.csv at $sweep" }

$useFlag = @{ trend='InpUseTrend'; meanrev='InpUseMeanRev'; breakout='InpUseBreakout'; macd='InpUseMacd';
              stoch='InpUseStoch'; keltner='InpUseKeltner'; rsima='InpUseRsiMa'; cci='InpUseCci';
              adx='InpUseAdx'; psar='InpUsePsar'; ichi='InpUseIchi'; dema='InpUseDema'; tema='InpUseTema';
              env='InpUseEnv'; mom='InpUseMom'; ao='InpUseAo'; force='InpUseForce'; wpr='InpUseWpr';
              dem='InpUseDem'; rvi='InpUseRvi' }
$prefix  = @{ trend='InpTF_'; meanrev='InpMR_'; breakout='InpBO_'; macd='InpMC_';
              stoch='InpST_'; keltner='InpKL_'; rsima='InpRM_'; cci='InpCC_';
              adx='InpAX_'; psar='InpPS_'; ichi='InpIC_'; dema='InpDE_'; tema='InpTE_';
              env='InpEV_'; mom='InpMO_'; ao='InpAO_'; force='InpFO_'; wpr='InpWR_';
              dem='InpDK_'; rvi='InpRV_' }
$allFlags = @($useFlag.Values)

#--- best own-parameters per strategy from the sweep (skip FAILED/EMPTY rows)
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
$avail = @($best.Keys | Sort-Object)
if($avail.Count -eq 0) { throw "no optimized strategies in $sweep" }

#--- rebuild the SAME method universe as research-combos.ps1 (name -> definition)
$methods = @{}
foreach($s in $avail) { $methods[$s] = @{ members=@($s); mode=0; agree=2 } }
for($i=0; $i -lt $avail.Count; $i++)
  { for($j=$i+1; $j -lt $avail.Count; $j++)
      { $nm = ("{0}+{1}" -f $avail[$i],$avail[$j]); $methods[$nm] = @{ members=@($avail[$i],$avail[$j]); mode=0; agree=2 } } }
if($avail.Count -ge 2)
  {
   $methods['ALL-portfolio'] = @{ members=$avail; mode=0; agree=2 }
   $methods['ALL-vote2']     = @{ members=$avail; mode=1; agree=2 }
   $methods['ALL-vote3']     = @{ members=$avail; mode=1; agree=3 }
   $trio = @($avail | Where-Object { $_ -in @('trend','macd','rsima') })
   if($trio.Count -ge 2) { $methods[('vote-'+($trio -join '+'))] = @{ members=$trio; mode=1; agree=2 } }
  }

#--- decide which methods to hold out
$picked = @()
if($MethodList)
  {
   foreach($n in ($MethodList -split ',')) { $nm = $n.Trim(); if($nm) { $picked += $nm } }
  }
else
  {
   if(-not (Test-Path $RankedCsv)) { throw "no ranked csv at $RankedCsv (run research-combos.ps1 first, or pass -MethodList)" }
   foreach($row in (Import-Csv $RankedCsv))
     {
      if($picked.Count -ge $TopN) { break }
      if([double]$row.score -le 0) { continue }     # only validation-positive methods
      $picked += $row.method
     }
  }
#--- keep only methods we can actually rebuild
$picked = @($picked | Where-Object { if($methods.ContainsKey($_)) { $true } else { Write-Host "  skip (no definition): $_"; $false } })
if($picked.Count -eq 0) { throw "no holdout methods selected (check ranking / -MethodList)" }
Write-Host ("Holding out top {0} on {1}: {2}" -f $picked.Count,$Symbol,($picked -join ', ')) -ForegroundColor Cyan

#--- build the [TesterInputs] string for one method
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
'method,holdout_net,holdout_pf,holdout_trades,holdout_dd,holdout_sharpe,verdict' | Out-File $Out -Encoding ascii

foreach($name in $picked)
  {
   $meth = $methods[$name]
   Write-Host ("===== HOLDOUT {0} on {1} (locked, once) =====" -f $name,$Symbol)
   $inp = Build-Inputs $meth.members $meth.mode $meth.agree
   foreach($f in @($lastCsv,$dealsCsv,$eqCsv)) { if(Test-Path $f) { Remove-Item $f -Force } }
   try { & powershell -NoProfile -File $harness -Symbol $Symbol -Period H1 -Holdout -Model $Model -Inputs $inp -TimeoutSec $PerRunTimeoutSec | Out-Null } catch {}
   $m = @{}
   if(Test-Path $lastCsv)
     { foreach($line in (Get-Content $lastCsv | Select-Object -Skip 1)){ $p=$line -split ','; if($p.Count -ge 2){ $m[$p[0]]=$p[1] } } }
   $hnet=[double]($m['net_profit']); $hpf=[double]($m['profit_factor'])
   $verdict = if($hnet -gt 0 -and $hpf -ge 1.2){'PASS'}elseif($hnet -gt 0){'WEAK'}else{'FAIL'}
   ('{0},{1},{2},{3},{4},{5},{6}' -f $name,$m['net_profit'],$m['profit_factor'],$m['trades'],$m['dd_percent'],$m['sharpe'],$verdict) | Out-File $Out -Append -Encoding ascii
   Write-Host ("  HOLDOUT: net={0} pf={1} trades={2} dd={3} -> {4}" -f $m['net_profit'],$m['profit_factor'],$m['trades'],$m['dd_percent'],$verdict)
   #--- persist per-method deal log + equity curve so this locked number is independently reproducible
   $mSafe = ($name -replace '[^A-Za-z0-9+\-]','_')
   if(Test-Path $dealsCsv) { Copy-Item $dealsCsv (Join-Path $reports ("holdout_dl_{0}_{1}.csv" -f $symSafe,$mSafe)) -Force }
   if(Test-Path $eqCsv)    { Copy-Item $eqCsv    (Join-Path $reports ("holdout_eq_{0}_{1}.csv" -f $symSafe,$mSafe)) -Force }
  }
Write-Host ("=== holdout complete -> {0} ===" -f $Out)
Get-Content $Out
