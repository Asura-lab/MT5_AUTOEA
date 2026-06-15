<#
.SYNOPSIS
  Run an MT5 Strategy Tester pass (single / optimization / holdout / viz)
  headlessly and read the result the EA writes to Common\Files.

.DESCRIPTION
  - single test  -> Common\Files\autoea_last_test.csv
  - optimization -> Common\Files\autoea_opt.csv (one row per pass)
  - any single run also writes the per-bar equity curve to
    Common\Files\autoea_equity.csv (fresh each run).

  HOLDOUT GUARD: optimize/validate runs must end strictly before 2025-01-01.
  -Holdout runs the locked 2025-01-01 -> today window (once per locked combo).
  -Viz bypasses the date guard for a single VISUALIZATION run of an already
  locked method (no parameter selection happens, so it is discipline-safe).
#>
[CmdletBinding()]
param(
    [string]$Symbol = 'GOLD#',
    [string]$Period = 'H1',
    [string]$From,
    [string]$To,
    [ValidateSet('0','1','2','3','4')][string]$Model = '4',   # 4 = every tick based on real ticks (firm rule)
    [int]$Deposit = 10000,
    [string]$Currency = 'USD',
    [int]$Leverage = 100,
    [switch]$Holdout,
    [switch]$Viz,
    [switch]$Optimize,
    [ValidateSet('1','2')][string]$OptMode = '2',
    [ValidateSet('trend','meanrev','breakout','macd','stoch','keltner','rsima','cci',
                 'adx','psar','ichi','dema','tema','env','mom','ao','force','wpr','dem','rvi')][string]$Strategy = 'trend',
    [string]$Inputs,
    [int]$TimeoutSec = 1800,
    [string]$TerminalId = 'D0E8209F77C8CF37AD8BF550E51FF075'
)
$ErrorActionPreference = 'Stop'
$cut = [datetime]::new(2025, 1, 1)

if($Holdout)
  {
   if($Optimize) { throw "Refusing to OPTIMIZE on the holdout. -Holdout is a single locked test only." }
   $From = '2025.01.01'
   $To   = (Get-Date).ToString('yyyy.MM.dd')
   Write-Host "*** LOCKED HOLDOUT RUN: $From -> $To (run ONCE per locked combo) ***" -ForegroundColor Magenta
  }
elseif($Viz)
  {
   if($Optimize) { throw "Viz is a single visualization run, not optimization." }
   if(-not $From -or -not $To) { throw "Viz needs -From and -To (yyyy.MM.dd)." }
   Write-Host "[VIZ] date guard bypassed to chart a locked method ($From..$To)" -ForegroundColor DarkYellow
  }
else
  {
   if(-not $From -or -not $To) { throw "Provide -From and -To (yyyy.MM.dd), or use -Holdout." }
   $f = [datetime]::ParseExact($From, 'yyyy.MM.dd', $null)
   $t = [datetime]::ParseExact($To,   'yyyy.MM.dd', $null)
   if($f -ge $cut -or $t -ge $cut)
     { throw "HOLDOUT VIOLATION: optimize/validate dates must be < 2025-01-01 (got $From..$To)." }
  }

$install = 'C:\Program Files\MetaTrader 5'
$term    = Join-Path $install 'terminal64.exe'
$repo    = Split-Path -Parent $PSScriptRoot
$reports = Join-Path $repo 'reports'
$ini     = Join-Path $reports 'tester.ini'
$common  = Join-Path $env:APPDATA 'MetaQuotes\Terminal\Common\Files'
if(-not (Test-Path $term)) { throw "terminal64.exe not found at $term" }
New-Item -ItemType Directory -Force $reports | Out-Null

$optFlag    = if($Optimize) { $OptMode } else { '0' }
$resultName = if($Optimize) { 'autoea_opt.csv' } else { 'autoea_last_test.csv' }
$result     = Join-Path $common $resultName

$lines = @(
    '[Tester]'
    'Expert=AutoEA\AutoEA.ex5'
    "Symbol=$Symbol"
    "Period=$Period"
    "Optimization=$optFlag"
    'OptimizationCriterion=6'
    "Model=$Model"
    "FromDate=$From"
    "ToDate=$To"
    'ForwardMode=0'
    "Deposit=$Deposit"
    "Currency=$Currency"
    "Leverage=$Leverage"
    'ExecutionMode=0'
    'Report=reports\autoea_report'
    'ReplaceReport=1'
    'ShutdownTerminal=1'
    'Visual=0'
)

$ti = @()
if($Optimize)
  {
   $allFlags = 'InpUseTrend','InpUseMeanRev','InpUseBreakout','InpUseMacd','InpUseStoch','InpUseKeltner','InpUseRsiMa','InpUseCci',
               'InpUseAdx','InpUsePsar','InpUseIchi','InpUseDema','InpUseTema','InpUseEnv','InpUseMom','InpUseAo','InpUseForce','InpUseWpr','InpUseDem','InpUseRvi'
   $flagFor  = @{ trend='InpUseTrend'; meanrev='InpUseMeanRev'; breakout='InpUseBreakout'; macd='InpUseMacd';
                  stoch='InpUseStoch'; keltner='InpUseKeltner'; rsima='InpUseRsiMa'; cci='InpUseCci';
                  adx='InpUseAdx'; psar='InpUsePsar'; ichi='InpUseIchi'; dema='InpUseDema'; tema='InpUseTema';
                  env='InpUseEnv'; mom='InpUseMom'; ao='InpUseAo'; force='InpUseForce'; wpr='InpUseWpr';
                  dem='InpUseDem'; rvi='InpUseRvi' }
   $on = $flagFor[$Strategy]
   foreach($fl in $allFlags) { $ti += ('{0}={1}' -f $fl, $(if($fl -eq $on){'true'}else{'false'})) }
   switch($Strategy)
     {
      'trend'    { $ti += 'InpTF_FastEMA=20||10||5||30||Y'; $ti += 'InpTF_SlowEMA=50||40||10||100||Y'
                   $ti += 'InpTF_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpTF_TP_Rmult=2.0||1.0||0.5||3.0||Y'; $ti += 'InpTF_UseHTF=true' }
      'meanrev'  { $ti += 'InpMR_BBPeriod=20||15||5||30||Y'; $ti += 'InpMR_BBDev=2.0||1.5||0.5||3.0||Y'
                   $ti += 'InpMR_RSI_OS=30||20||5||35||Y'; $ti += 'InpMR_RSI_OB=70||65||5||80||Y'; $ti += 'InpMR_ATR_SLmult=2.0||1.5||0.5||3.0||Y' }
      'breakout' { $ti += 'InpBO_Channel=20||15||5||50||Y'; $ti += 'InpBO_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpBO_TP_Rmult=2.0||1.5||0.5||4.0||Y' }
      'macd'     { $ti += 'InpMC_Fast=12||8||2||16||Y'; $ti += 'InpMC_Slow=26||20||3||35||Y'; $ti += 'InpMC_Signal=9||5||2||13||Y'
                   $ti += 'InpMC_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpMC_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'stoch'    { $ti += 'InpST_K=5||5||3||14||Y'; $ti += 'InpST_OS=20||15||5||30||Y'; $ti += 'InpST_OB=80||70||5||85||Y'
                   $ti += 'InpST_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpST_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'keltner'  { $ti += 'InpKL_EMA=20||10||5||40||Y'; $ti += 'InpKL_ChanMult=1.5||1.0||0.5||3.0||Y'
                   $ti += 'InpKL_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpKL_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'rsima'    { $ti += 'InpRM_RSIPeriod=14||7||7||21||Y'; $ti += 'InpRM_MAPeriod=50||20||20||100||Y'
                   $ti += 'InpRM_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpRM_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'cci'      { $ti += 'InpCC_Period=14||10||4||30||Y'; $ti += 'InpCC_Level=100||80||20||140||Y'
                   $ti += 'InpCC_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpCC_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'adx'      { $ti += 'InpAX_Period=14||8||2||20||Y'; $ti += 'InpAX_Thresh=25||15||5||35||Y'
                   $ti += 'InpAX_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpAX_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'psar'     { $ti += 'InpPS_Step=0.02||0.01||0.01||0.05||Y'; $ti += 'InpPS_Max=0.2||0.1||0.1||0.4||Y'
                   $ti += 'InpPS_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpPS_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'ichi'     { $ti += 'InpIC_Tenkan=9||6||3||12||Y'; $ti += 'InpIC_Kijun=26||18||4||34||Y'
                   $ti += 'InpIC_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpIC_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'dema'     { $ti += 'InpDE_Fast=10||5||5||20||Y'; $ti += 'InpDE_Slow=30||20||10||60||Y'
                   $ti += 'InpDE_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpDE_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'tema'     { $ti += 'InpTE_Fast=10||5||5||20||Y'; $ti += 'InpTE_Slow=30||20||10||60||Y'
                   $ti += 'InpTE_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpTE_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'env'      { $ti += 'InpEV_MAPeriod=20||10||5||30||Y'; $ti += 'InpEV_Dev=0.5||0.1||0.2||1.5||Y'
                   $ti += 'InpEV_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpEV_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'mom'      { $ti += 'InpMO_Period=14||8||4||24||Y'
                   $ti += 'InpMO_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpMO_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'ao'       { $ti += 'InpAO_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpAO_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'force'    { $ti += 'InpFO_Period=13||7||4||21||Y'
                   $ti += 'InpFO_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpFO_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'wpr'      { $ti += 'InpWR_Period=14||8||4||24||Y'; $ti += 'InpWR_OS=-80||-90||5||-70||Y'; $ti += 'InpWR_OB=-20||-30||5||-10||Y'
                   $ti += 'InpWR_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpWR_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'dem'      { $ti += 'InpDK_Period=14||8||4||24||Y'; $ti += 'InpDK_OS=0.3||0.15||0.05||0.35||Y'; $ti += 'InpDK_OB=0.7||0.65||0.05||0.85||Y'
                   $ti += 'InpDK_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpDK_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
      'rvi'      { $ti += 'InpRV_Period=10||6||2||20||Y'
                   $ti += 'InpRV_ATR_SLmult=2.0||1.5||0.5||3.5||Y'; $ti += 'InpRV_TP_Rmult=2.0||1.0||0.5||3.5||Y' }
     }
   $ti += 'InpRiskPct=1.0'
  }
if($Inputs) { foreach($kv in ($Inputs -split ';')) { if($kv.Trim()) { $ti += $kv.Trim() } } }
if($ti.Count -gt 0) { $lines += ''; $lines += '[TesterInputs]'; $lines += $ti }
[System.IO.File]::WriteAllText($ini, ($lines -join "`r`n"), [System.Text.Encoding]::ASCII)

if(Get-Process terminal64 -ErrorAction SilentlyContinue) { Write-Warning "terminal64 is already running; close MT5 for reliable CLI runs." }
if(Test-Path $result) { Remove-Item $result -Force }

$mode = if($Optimize) { "OPTIMIZE($Strategy,mode=$OptMode)" } elseif($Viz) { 'viz' } else { 'single' }
Write-Host ("Tester [{0}]: {1} {2}  {3}..{4}  Model={5}" -f $mode,$Symbol,$Period,$From,$To,$Model)
$p = Start-Process -FilePath $term -ArgumentList "/config:$ini" -PassThru
if(-not $p.WaitForExit($TimeoutSec * 1000)) { Write-Warning "Tester timeout ${TimeoutSec}s; terminating."; try { $p.Kill() } catch {} }

if(Test-Path $result)
  {
   $all = Get-Content $result
   Write-Host "=== result ($resultName, $($all.Count) lines) ===" -ForegroundColor Green
   if($all.Count -le 60) { $all } else { $all | Select-Object -First 60; Write-Host "... (+$($all.Count-60) more)" }
   exit 0
  }
Write-Warning "No result file at $result. (MT5 open? EA OnInit failed? Check tester log.)"
exit 2
