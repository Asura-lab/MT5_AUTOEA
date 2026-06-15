<#
.SYNOPSIS
  Generate an MT5 .set preset for a LOCKED AutoEA method (single strategy or a
  PORTFOLIO/VOTE ensemble) from a research sweep summary, for LIVE/DEMO chart
  attachment (the EA Inputs -> Load dialog).

.DESCRIPTION
  Mirrors the Build-Inputs logic of research-holdout-combos.ps1 so the preset
  reproduces EXACTLY the OOS-validated configuration:
    - every InpUse* flag is pinned (member -> true, non-member -> false) so the
      EA default (InpUseTrend=true) can never leak an unwanted strategy in;
    - each member's own optimized params are copied verbatim from <Sweep>;
    - core inputs (LTF/HTF/magic/guards/risk/combine/vote) are written explicitly.
  Non-member strategies are disabled, so their params are intentionally omitted
  (they fall back to compiled defaults but never run).

  Output is a plain `name=value` .set, loadable from the EA Inputs dialog.

.EXAMPLE
  # All 20 strategies, PORTFOLIO, 1% risk (the validated ALL-portfolio winner)
  powershell -NoProfile -File scripts\make-preset.ps1 -Members ALL -RiskPct 1.0
.EXAMPLE
  # trend single, 1% risk
  powershell -NoProfile -File scripts\make-preset.ps1 -Members trend -RiskPct 1.0
#>
[CmdletBinding()]
param(
    [string]$Members = 'ALL',            # 'ALL' (=all 20) or comma list e.g. 'trend' / 'breakout,trend'
    [double]$RiskPct = 1.0,              # OPTIMIZABLE risk per trade (%)
    [int]$Combine = 0,                   # InpCombineMode: 0=PORTFOLIO, 1=VOTE
    [int]$Agree = 2,                     # InpVoteMinAgree (VOTE only)
    [long]$Magic = 990001,
    [int]$LTF = 16385,                   # PERIOD_H1
    [int]$HTF = 16388,                   # PERIOD_H4
    [double]$MaxDailyDD = 5.0,
    [double]$MaxTotalDD = 20.0,
    [double]$MinMarginLevel = 200.0,
    [int]$MaxPositions = 3,
    [string]$Sweep,                      # default reports\sweep_summary_gold20.csv
    [string]$Out                         # default presets\GOLD_<tag>_r<risk>.set
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
if(-not $Sweep) { $Sweep = Join-Path $repo 'reports\sweep_summary_gold20.csv' }
if(-not (Test-Path $Sweep)) { throw "no sweep summary at $Sweep" }

#--- canonical 20-strategy order + flag/prefix maps (must match the EA + harness)
$ALL = @('trend','meanrev','breakout','macd','stoch','keltner','rsima','cci','adx','psar',
         'ichi','dema','tema','env','mom','ao','force','wpr','dem','rvi')
$useFlag = @{ trend='InpUseTrend'; meanrev='InpUseMeanRev'; breakout='InpUseBreakout'; macd='InpUseMacd';
             stoch='InpUseStoch'; keltner='InpUseKeltner'; rsima='InpUseRsiMa'; cci='InpUseCci';
             adx='InpUseAdx'; psar='InpUsePsar'; ichi='InpUseIchi'; dema='InpUseDema'; tema='InpUseTema';
             env='InpUseEnv'; mom='InpUseMom'; ao='InpUseAo'; force='InpUseForce'; wpr='InpUseWpr';
             dem='InpUseDem'; rvi='InpUseRvi' }
$prefix = @{ trend='InpTF_'; meanrev='InpMR_'; breakout='InpBO_'; macd='InpMC_';
            stoch='InpST_'; keltner='InpKL_'; rsima='InpRM_'; cci='InpCC_';
            adx='InpAX_'; psar='InpPS_'; ichi='InpIC_'; dema='InpDE_'; tema='InpTE_';
            env='InpEV_'; mom='InpMO_'; ao='InpAO_'; force='InpFO_'; wpr='InpWR_';
            dem='InpDK_'; rvi='InpRV_' }

#--- resolve the member list  (NOTE: local must NOT be $members -- PowerShell is
#--- case-insensitive, so $members would alias the [string]-typed $Members param
#--- and coerce an assigned array back into a space-joined string.)
if($Members.Trim().ToUpper() -eq 'ALL') { $memberList = $ALL }
else { $memberList = @($Members -split ',' | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ }) }
foreach($m in $memberList) { if($ALL -notcontains $m) { throw "unknown strategy '$m' (valid: $($ALL -join ', '))" } }
if($memberList.Count -eq 0) { throw "no members selected" }

#--- index sweep rows by strategy; reject if a member never optimized
$rowFor = @{}
foreach($r in (Import-Csv $Sweep)) { if($ALL -contains $r.strategy) { $rowFor[$r.strategy] = $r } }
foreach($m in $memberList)
  {
   if(-not $rowFor.ContainsKey($m)) { throw "member '$m' has no row in $Sweep" }
   if($rowFor[$m].best_score -eq 'FAILED' -or $rowFor[$m].best_score -eq 'EMPTY') { throw "member '$m' failed optimization in $Sweep" }
  }

$tag = if($Members.Trim().ToUpper() -eq 'ALL') { 'ALL-portfolio' } else { ($memberList -join '+') }
if(-not $Out) { $Out = Join-Path $repo ('presets\GOLD_{0}_r{1}.set' -f $tag, $RiskPct) }
New-Item -ItemType Directory -Force (Split-Path -Parent $Out) | Out-Null

#--- compose the .set lines
$lines = @()
$lines += ('; AutoEA preset -- {0} on GOLD# (H1 signal / H4 HTF)' -f $tag)
$lines += ('; risk={0}%  combine={1}  agree={2}  magic={3}' -f $RiskPct, $Combine, $Agree, $Magic)
$lines += ('; LOCKED OOS-validated params from {0}; do NOT hand-edit' -f (Split-Path -Leaf $Sweep))
$lines += ('; members ({0}): {1}' -f $memberList.Count, ($memberList -join ', '))
#--- core
$lines += "InpLTF=$LTF"
$lines += "InpHTF=$HTF"
$lines += "InpMagic=$Magic"
$lines += ('InpRiskPct={0}' -f $RiskPct)
$lines += ('InpMaxDailyDD={0}' -f $MaxDailyDD)
$lines += ('InpMaxTotalDD={0}' -f $MaxTotalDD)
$lines += ('InpMinMarginLevel={0}' -f $MinMarginLevel)
$lines += "InpMaxPositions=$MaxPositions"
$lines += "InpCombineMode=$Combine"
$lines += "InpVoteMinAgree=$Agree"
#--- all 20 flags, canonical order (members true, rest false)
foreach($s in $ALL) { $lines += ('{0}={1}' -f $useFlag[$s], $(if($memberList -contains $s){'true'}else{'false'})) }
#--- each member's own optimized params (every key with the member's prefix)
$ownCount = 0
foreach($s in $memberList)
  {
   foreach($kv in ($rowFor[$s].params -split ';'))
     {
      $p = $kv -split '=', 2; if($p.Count -ne 2) { continue }
      $k = $p[0].Trim(); $v = $p[1].Trim()
      if(-not $k.StartsWith($prefix[$s])) { continue }
      if($k -eq 'InpTF_UseHTF') { $v = $(if([double]$v -ne 0.0){'true'}else{'false'}) }   # only bool own-param
      $lines += ('{0}={1}' -f $k, $v); $ownCount++
     }
  }

[System.IO.File]::WriteAllText($Out, (($lines -join "`r`n") + "`r`n"), [System.Text.Encoding]::ASCII)
Write-Host ("preset written: {0}" -f $Out) -ForegroundColor Green
Write-Host ("  members={0}  flags=20  own-param lines={1}  total lines={2}" -f $memberList.Count, $ownCount, $lines.Count)
