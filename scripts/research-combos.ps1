<#
.SYNOPSIS
  Evaluate ~40 methods on GOLD# — the 8 optimized single strategies, all 28
  pairwise PORTFOLIO combinations, and a few VOTE combos — on TRAIN and
  VALIDATION (pre-2025), then rank by a profit+risk composite score.

.DESCRIPTION
  Reads each strategy's best single parameters from reports\sweep_summary.csv,
  rebuilds them for every method (single / pair / combo), runs a TRAIN and a
  VALIDATION single test for each, and writes a ranked table to
  reports\methods_ranked.csv.

  Composite score (validation, combines profit + risk):
    score = max(0, PF-1) * (1 - DD/100) * min(1, trades/30),  0 if net<=0 or PF<=1
  Ranks by score descending. All windows are pre-2025 (holdout stays hidden).
#>
[CmdletBinding()]
param(
    [string]$TrainFrom = '2023.01.01', [string]$TrainTo = '2024.06.30',
    [string]$ValFrom   = '2024.07.01', [string]$ValTo   = '2024.12.31',
    [string]$Symbol = 'GOLD#', [string]$Model = '4', [int]$PerRunTimeoutSec = 600   # Model 4 = real ticks (firm rule)
)
$ErrorActionPreference = 'Stop'
$here    = $PSScriptRoot
$harness = Join-Path $here 'run-backtest.ps1'
$repo    = Split-Path -Parent $here
$reports = Join-Path $repo 'reports'
$common  = Join-Path $env:APPDATA 'MetaQuotes\Terminal\Common\Files'
$lastCsv = Join-Path $common 'autoea_last_test.csv'
$sweep   = Join-Path $reports 'sweep_summary.csv'
$out     = Join-Path $reports 'methods_ranked.csv'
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

#--- parse best own-parameters per strategy from the sweep
$best = @{}
foreach($r in (Import-Csv $sweep))
  {
   $st = $r.strategy
   if(-not $useFlag.ContainsKey($st)) { continue }
   if($r.best_score -eq 'FAILED' -or $r.best_score -eq 'EMPTY') { continue }
   $own = @{}
   foreach($kv in ($r.params -split ';'))
     {
      $p = $kv -split '=', 2
      if($p.Count -ne 2) { continue }
      $k = $p[0].Trim()
      if($k.StartsWith($prefix[$st])) { $own[$k] = $p[1].Trim() }
     }
   $best[$st] = $own
  }
$avail = @($best.Keys | Sort-Object)
Write-Host ("strategies available: {0}" -f ($avail -join ', '))

#--- build the method list: singles, all pairs (portfolio), specials
$methods = @()
foreach($s in $avail) { $methods += @{ name=$s; members=@($s); mode=0; agree=2; type='single' } }
for($i=0; $i -lt $avail.Count; $i++)
  { for($j=$i+1; $j -lt $avail.Count; $j++)
      { $methods += @{ name=("{0}+{1}" -f $avail[$i],$avail[$j]); members=@($avail[$i],$avail[$j]); mode=0; agree=2; type='pair' } } }
if($avail.Count -ge 2)
  {
   $methods += @{ name='ALL-portfolio';  members=$avail; mode=0; agree=2; type='combo' }
   $methods += @{ name='ALL-vote2';      members=$avail; mode=1; agree=2; type='vote' }
   $methods += @{ name='ALL-vote3';      members=$avail; mode=1; agree=3; type='vote' }
   $trio = @($avail | Where-Object { $_ -in @('trend','macd','rsima') })
   if($trio.Count -ge 2) { $methods += @{ name=('vote-'+($trio -join '+')); members=$trio; mode=1; agree=2; type='vote' } }
  }

#--- build the [TesterInputs] -Inputs string for a method
function Build-Inputs($members, $mode, $agree)
  {
   $ti = @()
   foreach($fl in $allFlags)
     { $on = $false; foreach($m in $members) { if($useFlag[$m] -eq $fl) { $on = $true } }
       $ti += ('{0}={1}' -f $fl, $(if($on){'true'}else{'false'})) }
   foreach($m in $members) { foreach($k in $best[$m].Keys) { $ti += ('{0}={1}' -f $k, $best[$m][$k]) } }
   $ti += ('InpCombineMode={0}' -f $mode)
   $ti += ('InpVoteMinAgree={0}' -f $agree)
   $ti += 'InpRiskPct=1.0'
   return ($ti -join ';')
  }

#--- run one single test, return a metric hashtable
function Run-One($from, $to, $inputs)
  {
   if(Test-Path $script:lastCsv) { Remove-Item $script:lastCsv -Force }
   try { & powershell -NoProfile -File $script:harness -Symbol $script:Symbol -Period H1 -From $from -To $to `
             -Model $script:Model -Inputs $inputs -TimeoutSec $script:PerRunTimeoutSec | Out-Null } catch {}
   $m = @{}
   if(Test-Path $script:lastCsv)
     { foreach($line in (Get-Content $script:lastCsv | Select-Object -Skip 1))
         { $p = $line -split ','; if($p.Count -ge 2) { $m[$p[0]] = $p[1] } } }
   return $m
  }

if(Get-Process terminal64 -ErrorAction SilentlyContinue) { Stop-Process -Name terminal64 -Force; Start-Sleep -Milliseconds 800 }

$results = @()
$idx = 0
foreach($meth in $methods)
  {
   $idx++
   Write-Host ("[{0}/{1}] {2} ({3})" -f $idx,$methods.Count,$meth.name,$meth.type)
   $inp = Build-Inputs $meth.members $meth.mode $meth.agree
   $tr  = Run-One $TrainFrom $TrainTo $inp
   $vl  = Run-One $ValFrom   $ValTo   $inp
   $vnet=[double]($vl['net_profit']); $vpf=[double]($vl['profit_factor'])
   $vtr =[double]($vl['trades']);     $vdd=[double]($vl['dd_percent'])
   $tw   = [math]::Min(1.0, $vtr/30.0)
   $score = if($vnet -gt 0 -and $vpf -gt 1.0) { [math]::Max(0.0,($vpf-1.0))*(1.0-$vdd/100.0)*$tw } else { 0.0 }
   $results += [pscustomobject]@{
       method=$meth.name; type=$meth.type;
       train_net=$tr['net_profit']; train_pf=$tr['profit_factor']; train_trades=$tr['trades']; train_dd=$tr['dd_percent'];
       val_net=$vl['net_profit']; val_pf=$vl['profit_factor']; val_trades=$vl['trades']; val_dd=$vl['dd_percent']; val_sharpe=$vl['sharpe'];
       score=[math]::Round($score,4) }
   Write-Host ("    val: net={0} pf={1} trades={2} dd={3} score={4}" -f $vl['net_profit'],$vl['profit_factor'],$vl['trades'],$vl['dd_percent'],([math]::Round($score,4)))
  }

#--- rank by composite score descending
'rank,method,type,train_net,train_pf,train_trades,train_dd,val_net,val_pf,val_trades,val_dd,val_sharpe,score' | Out-File $out -Encoding ascii
$rank = 0
foreach($r in ($results | Sort-Object { [double]$_.score } -Descending))
  {
   $rank++
   ('{0},{1},{2},{3},{4},{5},{6},{7},{8},{9},{10},{11},{12}' -f `
       $rank,$r.method,$r.type,$r.train_net,$r.train_pf,$r.train_trades,$r.train_dd,`
       $r.val_net,$r.val_pf,$r.val_trades,$r.val_dd,$r.val_sharpe,$r.score) | Out-File $out -Append -Encoding ascii
  }
Write-Host ("=== ranked {0} methods -> {1} ===" -f $methods.Count,$out)
Get-Content $out
