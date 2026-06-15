<#
.SYNOPSIS
  Systematic TRAIN-window optimization sweep: every strategy x symbol, genetic
  optimization on a pre-2025 window. Saves each pass-table and a best-per-combo
  summary. Runs sequentially (MT5 allows one instance per data folder).

.DESCRIPTION
  For each (strategy x symbol) it calls run-backtest.ps1 -Optimize, then copies
  Common\Files\autoea_opt.csv to reports\opt_<strategy>_<symbol>_train.csv and
  records the best-scoring row into reports\sweep_summary.csv.

  TRAIN window only (pre-2025). Validation + locked 2025 holdout are done in a
  later, deliberate step (never automatically on the holdout).

.EXAMPLE
  powershell -NoProfile -File scripts\research-sweep.ps1
#>
[CmdletBinding()]
param(
    [string]$TrainFrom = '2023.01.01',
    [string]$TrainTo   = '2024.06.30',
    [string[]]$Symbols    = @('GOLD#','EURUSD'),
    [string[]]$Strategies = @('trend','meanrev','breakout'),
    [string]$Model = '4',                    # 4 = every tick based on real ticks (firm rule)
    [string]$OptMode = '2',                  # 2 = genetic
    [int]$PerRunTimeoutSec = 1500
)
$ErrorActionPreference = 'Stop'
# normalize: -File invocation passes "a,b,c" as one string -> split into an array
$Strategies = @($Strategies) | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }
$Symbols    = @($Symbols)    | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }
$here    = $PSScriptRoot
$harness = Join-Path $here 'run-backtest.ps1'
$repo    = Split-Path -Parent $here
$reports = Join-Path $repo 'reports'
$common  = Join-Path $env:APPDATA 'MetaQuotes\Terminal\Common\Files'
$optCsv  = Join-Path $common 'autoea_opt.csv'
New-Item -ItemType Directory -Force $reports | Out-Null
$summary = Join-Path $reports 'sweep_summary.csv'
'strategy,symbol,best_score,net_profit,profit_factor,trades,dd_percent,sharpe,params' | Out-File $summary -Encoding ascii

if(Get-Process terminal64 -ErrorAction SilentlyContinue) { Stop-Process -Name terminal64 -Force; Start-Sleep -Milliseconds 800 }

$started = Get-Date
foreach($sym in $Symbols)
  {
   $symSafe = ($sym -replace '[^A-Za-z0-9]','')
   foreach($strat in $Strategies)
     {
      Write-Host ("===== OPTIMIZE {0} x {1}  ({2}..{3}) =====" -f $strat,$sym,$TrainFrom,$TrainTo)
      if(Test-Path $optCsv) { Remove-Item $optCsv -Force }
      try {
         & powershell -NoProfile -File $harness -Symbol $sym -Period H1 -From $TrainFrom -To $TrainTo `
              -Model $Model -Optimize -Strategy $strat -OptMode $OptMode -TimeoutSec $PerRunTimeoutSec | Out-Null
      } catch { Write-Host ("  run error: {0}" -f $_.Exception.Message) }

      if(Test-Path $optCsv)
        {
         $dest = Join-Path $reports ("opt_{0}_{1}_train.csv" -f $strat,$symSafe)
         Copy-Item $optCsv $dest -Force
         $rows = @(Import-Csv $dest)
         if($rows.Count -gt 0)
           {
            $best = $rows | Sort-Object { [double]$_.score } -Descending | Select-Object -First 1
            Write-Host ("  best: score={0} net={1} pf={2} trades={3} dd={4} ({5} passes)" -f `
                        $best.score,$best.net_profit,$best.profit_factor,$best.trades,$best.dd_percent,$rows.Count)
            ('{0},{1},{2},{3},{4},{5},{6},{7},"{8}"' -f `
                $strat,$sym,$best.score,$best.net_profit,$best.profit_factor,$best.trades,$best.dd_percent,$best.sharpe,$best.params) |
                Out-File $summary -Append -Encoding ascii
           }
         else { Write-Host '  no rows'; ('{0},{1},EMPTY,,,,,,' -f $strat,$sym) | Out-File $summary -Append -Encoding ascii }
        }
      else { Write-Host '  FAILED (no opt csv)'; ('{0},{1},FAILED,,,,,,' -f $strat,$sym) | Out-File $summary -Append -Encoding ascii }
     }
  }
Write-Host ("=== sweep complete in {0:n1} min -> {1} ===" -f ((Get-Date)-$started).TotalMinutes, $summary)
Get-Content $summary
