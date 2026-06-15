<#
.SYNOPSIS
  Greedy / beam forward-selection of PORTFOLIO ensembles (sizes 1..MaxSize) for a
  symbol, ranked on the pre-2025 VALIDATION window. Avoids the 2^N combinatorial
  blow-up: instead of all subsets, it grows the best ensembles one strategy at a
  time, keeping a beam of the top-W partial ensembles at each size.

.DESCRIPTION
  Rebuilds each strategy's best params from reports\sweep_summary.csv (like
  research-combos.ps1). Starts from the top-W single strategies, then at each step
  adds the strategy that most improves the validation composite score. Records the
  best ensemble found at every size + the overall best. All windows are pre-2025
  (holdout stays hidden). PORTFOLIO mode (each member trades independently); the
  final size = all strategies together. Output: reports\greedy_<symbol>.csv.

  Composite score (validation): max(0,PF-1)*(1-DD/100)*min(1,trades/30), 0 if net<=0 or PF<=1.
#>
[CmdletBinding()]
param(
    [string]$Symbol='GOLD#',
    [string]$Model='4',
    [string]$ValFrom='2024.07.01', [string]$ValTo='2024.12.31',
    [int]$Beam=4, [int]$MaxSize=20,
    [int]$PerRunTimeoutSec=600
)
$ErrorActionPreference='Stop'
$here=$PSScriptRoot
$harness=Join-Path $here 'run-backtest.ps1'
$repo=Split-Path -Parent $here
$reports=Join-Path $repo 'reports'
$common=Join-Path $env:APPDATA 'MetaQuotes\Terminal\Common\Files'
$lastCsv=Join-Path $common 'autoea_last_test.csv'
$sweep=Join-Path $reports 'sweep_summary.csv'
$symSafe=($Symbol -replace '[^A-Za-z0-9]','')
$out=Join-Path $reports ("greedy_{0}.csv" -f $symSafe)
if(-not (Test-Path $sweep)){ throw "no sweep_summary.csv at $sweep" }

$useFlag=@{ trend='InpUseTrend'; meanrev='InpUseMeanRev'; breakout='InpUseBreakout'; macd='InpUseMacd';
            stoch='InpUseStoch'; keltner='InpUseKeltner'; rsima='InpUseRsiMa'; cci='InpUseCci';
            adx='InpUseAdx'; psar='InpUsePsar'; ichi='InpUseIchi'; dema='InpUseDema'; tema='InpUseTema';
            env='InpUseEnv'; mom='InpUseMom'; ao='InpUseAo'; force='InpUseForce'; wpr='InpUseWpr';
            dem='InpUseDem'; rvi='InpUseRvi' }
$prefix=@{ trend='InpTF_'; meanrev='InpMR_'; breakout='InpBO_'; macd='InpMC_';
           stoch='InpST_'; keltner='InpKL_'; rsima='InpRM_'; cci='InpCC_';
           adx='InpAX_'; psar='InpPS_'; ichi='InpIC_'; dema='InpDE_'; tema='InpTE_';
           env='InpEV_'; mom='InpMO_'; ao='InpAO_'; force='InpFO_'; wpr='InpWR_';
           dem='InpDK_'; rvi='InpRV_' }
$allFlags=@($useFlag.Values)

#--- best own-parameters per strategy from the sweep
$best=@{}
foreach($r in (Import-Csv $sweep)){
   $st=$r.strategy
   if(-not $useFlag.ContainsKey($st)){ continue }
   if($r.best_score -eq 'FAILED' -or $r.best_score -eq 'EMPTY'){ continue }
   $own=@{}
   foreach($kv in ($r.params -split ';')){
      $p=$kv -split '=',2; if($p.Count -ne 2){ continue }
      $k=$p[0].Trim(); if($k.StartsWith($prefix[$st])){ $own[$k]=$p[1].Trim() }
   }
   $best[$st]=$own
}
$avail=@($best.Keys | Sort-Object)
if($avail.Count -eq 0){ throw "no optimized strategies in $sweep" }
Write-Host ("greedy on {0}: {1} strategies, beam={2}, maxSize={3}" -f $Symbol,$avail.Count,$Beam,$MaxSize) -ForegroundColor Cyan

#--- build the [TesterInputs] string for a PORTFOLIO ensemble of `members`
function Build-Inputs($members){
   $ti=@()
   foreach($fl in $allFlags){
      $on=$false; foreach($m in $members){ if($useFlag[$m] -eq $fl){ $on=$true } }
      $ti += ('{0}={1}' -f $fl,$(if($on){'true'}else{'false'}))
   }
   foreach($m in $members){ foreach($k in $best[$m].Keys){ $ti += ('{0}={1}' -f $k,$best[$m][$k]) } }
   $ti += 'InpCombineMode=0'; $ti += 'InpVoteMinAgree=2'; $ti += 'InpRiskPct=1.0'
   return ($ti -join ';')
}

#--- evaluate an ensemble on the validation window (cached by sorted member key)
$scoreCache=@{}
function Eval-Set($members){
   $key=((@($members)|Sort-Object) -join '+')
   if($scoreCache.ContainsKey($key)){ return $scoreCache[$key] }
   $inp=Build-Inputs $members
   if(Test-Path $script:lastCsv){ Remove-Item $script:lastCsv -Force }
   try { & powershell -NoProfile -File $script:harness -Symbol $script:Symbol -Period H1 -From $script:ValFrom -To $script:ValTo `
             -Model $script:Model -Inputs $inp -TimeoutSec $script:PerRunTimeoutSec | Out-Null } catch {}
   $m=@{}
   if(Test-Path $script:lastCsv){ foreach($line in (Get-Content $script:lastCsv|Select-Object -Skip 1)){ $p=$line -split ','; if($p.Count -ge 2){ $m[$p[0]]=$p[1] } } }
   $vnet=[double]($m['net_profit']); $vpf=[double]($m['profit_factor']); $vtr=[double]($m['trades']); $vdd=[double]($m['dd_percent'])
   $tw=[math]::Min(1.0,$vtr/30.0)
   $sc= if($vnet -gt 0 -and $vpf -gt 1.0){ [math]::Max(0.0,($vpf-1.0))*(1.0-$vdd/100.0)*$tw } else { 0.0 }
   $obj=[pscustomobject]@{ key=$key; members=@($members); size=@($members).Count;
        net=$m['net_profit']; pf=$m['profit_factor']; trades=$m['trades']; dd=$m['dd_percent']; sharpe=$m['sharpe']; score=[math]::Round($sc,4) }
   $scoreCache[$key]=$obj
   return $obj
}

if(Get-Process terminal64 -ErrorAction SilentlyContinue){ Stop-Process -Name terminal64 -Force; Start-Sleep -Milliseconds 800 }
'size,members,val_net,val_pf,val_trades,val_dd,val_sharpe,score' | Out-File $out -Encoding ascii

#--- size 1: evaluate every single, seed the beam
$singles=@()
foreach($s in $avail){ $singles += (Eval-Set @($s)) }
$frontier=@($singles | Sort-Object { [double]$_.score } -Descending | Select-Object -First $Beam)
$bestOverall=($singles | Sort-Object { [double]$_.score } -Descending | Select-Object -First 1)
$b=$bestOverall
('1,{0},{1},{2},{3},{4},{5},{6}' -f $b.key,$b.net,$b.pf,$b.trades,$b.dd,$b.sharpe,$b.score) | Out-File $out -Append -Encoding ascii
Write-Host ("size  1 best: {0,-24} score={1}" -f $b.key,$b.score)

#--- grow ensembles greedily, keeping the top-Beam at each size
for($size=2; $size -le $MaxSize -and $size -le $avail.Count; $size++){
   $cand=@{}
   foreach($combo in $frontier){
      foreach($s in $avail){
         if($combo.members -contains $s){ continue }
         $obj=Eval-Set (@($combo.members)+$s)
         $cand[$obj.key]=$obj
      }
   }
   if($cand.Count -eq 0){ break }
   $ranked=@($cand.Values | Sort-Object { [double]$_.score } -Descending)
   $frontier=@($ranked | Select-Object -First $Beam)
   $bs=$ranked[0]
   ('{0},{1},{2},{3},{4},{5},{6},{7}' -f $size,$bs.key,$bs.net,$bs.pf,$bs.trades,$bs.dd,$bs.sharpe,$bs.score) | Out-File $out -Append -Encoding ascii
   Write-Host ("size {0,2} best: {1,-40} score={2}" -f $size,$bs.key,$bs.score)
   if([double]$bs.score -gt [double]$bestOverall.score){ $bestOverall=$bs }
}
Write-Host ("=== greedy done. OVERALL BEST: {0} (score {1}) -> {2} ===" -f $bestOverall.key,$bestOverall.score,$out) -ForegroundColor Green
Get-Content $out
