//+------------------------------------------------------------------+
//|  AutoEA.mq5                                                       |
//|  Pure-MQL5 multi-strategy Expert Advisor (self-contained).        |
//|  Closed-bar gate -> StrategyManager (single or combined) ->       |
//|  risk sizing -> hard guards -> execute -> trail. Custom OnTester  |
//|  + optimization frames. 8 base strategies, selected/combined by   |
//|  input flags.                                                     |
//+------------------------------------------------------------------+
#property copyright "MT5 AutoEA"
#property version   "1.00"

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>
#include <AutoEA/RiskModule.mqh>
#include <AutoEA/TradeManager.mqh>
#include <AutoEA/StateLogger.mqh>
#include <AutoEA/SymbolManager.mqh>
#include <AutoEA/StrategyManager.mqh>
#include <AutoEA/strategies/TrendFollow.mqh>
#include <AutoEA/strategies/MeanReversion.mqh>
#include <AutoEA/strategies/Breakout.mqh>
#include <AutoEA/strategies/Macd.mqh>
#include <AutoEA/strategies/Stoch.mqh>
#include <AutoEA/strategies/Keltner.mqh>
#include <AutoEA/strategies/RsiMa.mqh>
#include <AutoEA/strategies/Cci.mqh>
#include <AutoEA/strategies/Adx.mqh>
#include <AutoEA/strategies/Psar.mqh>
#include <AutoEA/strategies/Ichimoku.mqh>
#include <AutoEA/strategies/Dema.mqh>
#include <AutoEA/strategies/Tema.mqh>
#include <AutoEA/strategies/Envelopes.mqh>
#include <AutoEA/strategies/Mom.mqh>
#include <AutoEA/strategies/Ao.mqh>
#include <AutoEA/strategies/Force.mqh>
#include <AutoEA/strategies/Wpr.mqh>
#include <AutoEA/strategies/Dem.mqh>
#include <AutoEA/strategies/Rvi.mqh>

//--- core inputs
input ENUM_TIMEFRAMES InpLTF            = PERIOD_H1;   // signal timeframe
input ENUM_TIMEFRAMES InpHTF            = PERIOD_H4;   // higher timeframe (MTF)
input ulong           InpMagic          = 990001;      // magic to isolate this EA's orders
input double          InpRiskPct        = 1.0;         // OPTIMIZABLE risk per trade (%)
input double          InpMaxDailyDD     = 5.0;         // hard guard: max daily drawdown %
input double          InpMaxTotalDD     = 20.0;        // hard guard: max total drawdown %
input double          InpMinMarginLevel = 200.0;       // hard guard: min margin level %
input int             InpMaxPositions   = 3;           // hard guard: max concurrent positions

//--- strategy selection / combination (toggle any subset)
input bool          InpUseTrend     = true;            // include TrendFollow
input bool          InpUseMeanRev   = false;           // include MeanReversion
input bool          InpUseBreakout  = false;           // include Breakout
input bool          InpUseMacd      = false;           // include MACD
input bool          InpUseStoch     = false;           // include Stochastic
input bool          InpUseKeltner   = false;           // include Keltner
input bool          InpUseRsiMa     = false;           // include RSI-MA
input bool          InpUseCci       = false;           // include CCI
input bool          InpUseAdx       = false;           // include ADX/DMI
input bool          InpUsePsar      = false;           // include Parabolic SAR
input bool          InpUseIchi      = false;           // include Ichimoku
input bool          InpUseDema      = false;           // include DEMA cross
input bool          InpUseTema      = false;           // include TEMA cross
input bool          InpUseEnv       = false;           // include Envelopes
input bool          InpUseMom       = false;           // include Momentum
input bool          InpUseAo        = false;           // include Awesome Oscillator
input bool          InpUseForce     = false;           // include Force Index
input bool          InpUseWpr       = false;           // include Williams %R
input bool          InpUseDem       = false;           // include DeMarker
input bool          InpUseRvi       = false;           // include RVI
input ENUM_COMBINE  InpCombineMode  = COMBINE_PORTFOLIO; // PORTFOLIO=independent, VOTE=consensus
input int           InpVoteMinAgree = 2;               // VOTE: min strategies agreeing

//--- TrendFollow
input int    InpTF_FastEMA    = 20;   input int    InpTF_SlowEMA    = 50;
input int    InpTF_ATRPeriod  = 14;   input double InpTF_ATR_SLmult = 2.0;
input double InpTF_TP_Rmult   = 2.0;  input bool   InpTF_UseHTF     = true;
input double InpTF_TrailATR   = 0.0;
//--- MeanReversion
input int    InpMR_BBPeriod   = 20;   input double InpMR_BBDev      = 2.0;
input int    InpMR_RSIPeriod  = 14;   input double InpMR_RSI_OS     = 30.0;
input double InpMR_RSI_OB     = 70.0; input int    InpMR_ATRPeriod  = 14;
input double InpMR_ATR_SLmult = 2.0;  input double InpMR_TP_Rmult   = 0.0;
input double InpMR_TrailATR   = 0.0;
//--- Breakout
input int    InpBO_Channel    = 20;   input int    InpBO_ATRPeriod  = 14;
input double InpBO_ATR_SLmult = 2.0;  input double InpBO_TP_Rmult   = 2.0;
input double InpBO_TrailATR   = 0.0;
//--- MACD
input int    InpMC_Fast       = 12;   input int    InpMC_Slow       = 26;
input int    InpMC_Signal     = 9;    input int    InpMC_ATRPeriod  = 14;
input double InpMC_ATR_SLmult = 2.0;  input double InpMC_TP_Rmult   = 2.0;
input double InpMC_TrailATR   = 0.0;
//--- Stochastic
input int    InpST_K          = 5;    input int    InpST_D          = 3;
input int    InpST_Slow       = 3;    input double InpST_OS         = 20.0;
input double InpST_OB         = 80.0; input int    InpST_ATRPeriod  = 14;
input double InpST_ATR_SLmult = 2.0;  input double InpST_TP_Rmult   = 2.0;
input double InpST_TrailATR   = 0.0;
//--- Keltner
input int    InpKL_EMA        = 20;   input int    InpKL_ATRPeriod  = 14;
input double InpKL_ChanMult   = 1.5;  input double InpKL_ATR_SLmult = 2.0;
input double InpKL_TP_Rmult   = 2.0;  input double InpKL_TrailATR   = 0.0;
//--- RSI-MA
input int    InpRM_RSIPeriod  = 14;   input int    InpRM_MAPeriod   = 50;
input int    InpRM_ATRPeriod  = 14;   input double InpRM_ATR_SLmult = 2.0;
input double InpRM_TP_Rmult   = 2.0;  input double InpRM_TrailATR   = 0.0;
//--- CCI
input int    InpCC_Period     = 14;   input double InpCC_Level      = 100.0;
input int    InpCC_ATRPeriod  = 14;   input double InpCC_ATR_SLmult = 2.0;
input double InpCC_TP_Rmult   = 2.0;  input double InpCC_TrailATR   = 0.0;
//--- ADX/DMI
input int    InpAX_Period     = 14;   input double InpAX_Thresh     = 25.0;
input int    InpAX_ATRPeriod  = 14;   input double InpAX_ATR_SLmult = 2.0;
input double InpAX_TP_Rmult   = 2.0;  input double InpAX_TrailATR   = 0.0;
//--- Parabolic SAR
input double InpPS_Step       = 0.02; input double InpPS_Max        = 0.2;
input int    InpPS_ATRPeriod  = 14;   input double InpPS_ATR_SLmult = 2.0;
input double InpPS_TP_Rmult   = 2.0;  input double InpPS_TrailATR   = 0.0;
//--- Ichimoku
input int    InpIC_Tenkan     = 9;    input int    InpIC_Kijun      = 26;
input int    InpIC_Senkou     = 52;   input int    InpIC_ATRPeriod  = 14;
input double InpIC_ATR_SLmult = 2.0;  input double InpIC_TP_Rmult   = 2.0;
input double InpIC_TrailATR   = 0.0;
//--- DEMA cross
input int    InpDE_Fast       = 10;   input int    InpDE_Slow       = 30;
input int    InpDE_ATRPeriod  = 14;   input double InpDE_ATR_SLmult = 2.0;
input double InpDE_TP_Rmult   = 2.0;  input double InpDE_TrailATR   = 0.0;
//--- TEMA cross
input int    InpTE_Fast       = 10;   input int    InpTE_Slow       = 30;
input int    InpTE_ATRPeriod  = 14;   input double InpTE_ATR_SLmult = 2.0;
input double InpTE_TP_Rmult   = 2.0;  input double InpTE_TrailATR   = 0.0;
//--- Envelopes
input int    InpEV_MAPeriod   = 20;   input double InpEV_Dev        = 0.5;
input int    InpEV_ATRPeriod  = 14;   input double InpEV_ATR_SLmult = 2.0;
input double InpEV_TP_Rmult   = 2.0;  input double InpEV_TrailATR   = 0.0;
//--- Momentum
input int    InpMO_Period     = 14;   input int    InpMO_ATRPeriod  = 14;
input double InpMO_ATR_SLmult = 2.0;  input double InpMO_TP_Rmult   = 2.0;
input double InpMO_TrailATR   = 0.0;
//--- Awesome Oscillator
input int    InpAO_ATRPeriod  = 14;   input double InpAO_ATR_SLmult = 2.0;
input double InpAO_TP_Rmult   = 2.0;  input double InpAO_TrailATR   = 0.0;
//--- Force Index
input int    InpFO_Period     = 13;   input int    InpFO_ATRPeriod  = 14;
input double InpFO_ATR_SLmult = 2.0;  input double InpFO_TP_Rmult   = 2.0;
input double InpFO_TrailATR   = 0.0;
//--- Williams %R
input int    InpWR_Period     = 14;   input double InpWR_OS         = -80.0;
input double InpWR_OB         = -20.0;input int    InpWR_ATRPeriod  = 14;
input double InpWR_ATR_SLmult = 2.0;  input double InpWR_TP_Rmult   = 2.0;
input double InpWR_TrailATR   = 0.0;
//--- DeMarker
input int    InpDK_Period     = 14;   input double InpDK_OS         = 0.3;
input double InpDK_OB         = 0.7;  input int    InpDK_ATRPeriod  = 14;
input double InpDK_ATR_SLmult = 2.0;  input double InpDK_TP_Rmult   = 2.0;
input double InpDK_TrailATR   = 0.0;
//--- RVI
input int    InpRV_Period     = 10;   input int    InpRV_ATRPeriod  = 14;
input double InpRV_ATR_SLmult = 2.0;  input double InpRV_TP_Rmult   = 2.0;
input double InpRV_TrailATR   = 0.0;

//--- module instances
CTradeManager    g_trades;
CRiskModule      g_risk;
CStateLogger     g_logger;
CSymbolManager   g_symbols;
CStrategyManager g_manager;
datetime         g_last_bar_time = 0;
int              g_optHandle     = INVALID_HANDLE;

//+------------------------------------------------------------------+
//| Build + configure the strategies enabled by the input flags.     |
//+------------------------------------------------------------------+
void BuildStrategies(void)
  {
   g_manager.Configure(InpCombineMode, InpVoteMinAgree);
   if(InpUseTrend)
     { CTrendFollow *s=new CTrendFollow();
       s.Configure(InpTF_FastEMA,InpTF_SlowEMA,InpTF_ATRPeriod,InpTF_ATR_SLmult,InpTF_TP_Rmult,InpTF_UseHTF,InpTF_TrailATR);
       g_manager.Add(s); }
   if(InpUseMeanRev)
     { CMeanReversion *s=new CMeanReversion();
       s.Configure(InpMR_BBPeriod,InpMR_BBDev,InpMR_RSIPeriod,InpMR_RSI_OS,InpMR_RSI_OB,InpMR_ATRPeriod,InpMR_ATR_SLmult,InpMR_TP_Rmult,InpMR_TrailATR);
       g_manager.Add(s); }
   if(InpUseBreakout)
     { CBreakout *s=new CBreakout();
       s.Configure(InpBO_Channel,InpBO_ATRPeriod,InpBO_ATR_SLmult,InpBO_TP_Rmult,InpBO_TrailATR);
       g_manager.Add(s); }
   if(InpUseMacd)
     { CMacd *s=new CMacd();
       s.Configure(InpMC_Fast,InpMC_Slow,InpMC_Signal,InpMC_ATRPeriod,InpMC_ATR_SLmult,InpMC_TP_Rmult,InpMC_TrailATR);
       g_manager.Add(s); }
   if(InpUseStoch)
     { CStoch *s=new CStoch();
       s.Configure(InpST_K,InpST_D,InpST_Slow,InpST_OS,InpST_OB,InpST_ATRPeriod,InpST_ATR_SLmult,InpST_TP_Rmult,InpST_TrailATR);
       g_manager.Add(s); }
   if(InpUseKeltner)
     { CKeltner *s=new CKeltner();
       s.Configure(InpKL_EMA,InpKL_ATRPeriod,InpKL_ChanMult,InpKL_ATR_SLmult,InpKL_TP_Rmult,InpKL_TrailATR);
       g_manager.Add(s); }
   if(InpUseRsiMa)
     { CRsiMa *s=new CRsiMa();
       s.Configure(InpRM_RSIPeriod,InpRM_MAPeriod,InpRM_ATRPeriod,InpRM_ATR_SLmult,InpRM_TP_Rmult,InpRM_TrailATR);
       g_manager.Add(s); }
   if(InpUseCci)
     { CCci *s=new CCci();
       s.Configure(InpCC_Period,InpCC_Level,InpCC_ATRPeriod,InpCC_ATR_SLmult,InpCC_TP_Rmult,InpCC_TrailATR);
       g_manager.Add(s); }
   if(InpUseAdx)
     { CAdx *s=new CAdx();
       s.Configure(InpAX_Period,InpAX_Thresh,InpAX_ATRPeriod,InpAX_ATR_SLmult,InpAX_TP_Rmult,InpAX_TrailATR);
       g_manager.Add(s); }
   if(InpUsePsar)
     { CPsar *s=new CPsar();
       s.Configure(InpPS_Step,InpPS_Max,InpPS_ATRPeriod,InpPS_ATR_SLmult,InpPS_TP_Rmult,InpPS_TrailATR);
       g_manager.Add(s); }
   if(InpUseIchi)
     { CIchi *s=new CIchi();
       s.Configure(InpIC_Tenkan,InpIC_Kijun,InpIC_Senkou,InpIC_ATRPeriod,InpIC_ATR_SLmult,InpIC_TP_Rmult,InpIC_TrailATR);
       g_manager.Add(s); }
   if(InpUseDema)
     { CDema *s=new CDema();
       s.Configure(InpDE_Fast,InpDE_Slow,InpDE_ATRPeriod,InpDE_ATR_SLmult,InpDE_TP_Rmult,InpDE_TrailATR);
       g_manager.Add(s); }
   if(InpUseTema)
     { CTema *s=new CTema();
       s.Configure(InpTE_Fast,InpTE_Slow,InpTE_ATRPeriod,InpTE_ATR_SLmult,InpTE_TP_Rmult,InpTE_TrailATR);
       g_manager.Add(s); }
   if(InpUseEnv)
     { CEnv *s=new CEnv();
       s.Configure(InpEV_MAPeriod,InpEV_Dev,InpEV_ATRPeriod,InpEV_ATR_SLmult,InpEV_TP_Rmult,InpEV_TrailATR);
       g_manager.Add(s); }
   if(InpUseMom)
     { CMom *s=new CMom();
       s.Configure(InpMO_Period,InpMO_ATRPeriod,InpMO_ATR_SLmult,InpMO_TP_Rmult,InpMO_TrailATR);
       g_manager.Add(s); }
   if(InpUseAo)
     { CAo *s=new CAo();
       s.Configure(InpAO_ATRPeriod,InpAO_ATR_SLmult,InpAO_TP_Rmult,InpAO_TrailATR);
       g_manager.Add(s); }
   if(InpUseForce)
     { CForce *s=new CForce();
       s.Configure(InpFO_Period,InpFO_ATRPeriod,InpFO_ATR_SLmult,InpFO_TP_Rmult,InpFO_TrailATR);
       g_manager.Add(s); }
   if(InpUseWpr)
     { CWpr *s=new CWpr();
       s.Configure(InpWR_Period,InpWR_OS,InpWR_OB,InpWR_ATRPeriod,InpWR_ATR_SLmult,InpWR_TP_Rmult,InpWR_TrailATR);
       g_manager.Add(s); }
   if(InpUseDem)
     { CDem *s=new CDem();
       s.Configure(InpDK_Period,InpDK_OS,InpDK_OB,InpDK_ATRPeriod,InpDK_ATR_SLmult,InpDK_TP_Rmult,InpDK_TrailATR);
       g_manager.Add(s); }
   if(InpUseRvi)
     { CRvi *s=new CRvi();
       s.Configure(InpRV_Period,InpRV_ATRPeriod,InpRV_ATR_SLmult,InpRV_TP_Rmult,InpRV_TrailATR);
       g_manager.Add(s); }
  }

//+------------------------------------------------------------------+
//| Detect a newly CLOSED bar on the signal timeframe.               |
//+------------------------------------------------------------------+
bool IsNewClosedBar(void)
  {
   datetime t = iTime(_Symbol, InpLTF, 0);
   if(t == 0)               return(false);
   if(t == g_last_bar_time) return(false);
   g_last_bar_time = t;
   return(true);
  }

//+------------------------------------------------------------------+
//| Initialization: wire core modules + strategy manager.            |
//+------------------------------------------------------------------+
int OnInit(void)
  {
   g_trades.Init(InpMagic);
   g_trades.SetFillingForSymbol(_Symbol);
   g_risk.Configure(InpMaxDailyDD, InpMaxTotalDD, InpMinMarginLevel, InpMaxPositions, InpMagic);
   g_logger.Init("autoea");

   BuildStrategies();
   if(g_manager.Count() == 0) { Print("AutoEA: no strategy enabled"); return(INIT_FAILED); }
   if(!g_manager.Init(_Symbol, InpLTF, InpHTF))     return(INIT_FAILED);

   g_last_bar_time = 0;
   Print("AutoEA init: ", _Symbol, " strategies=", g_manager.Count(),
         " mode=", EnumToString(InpCombineMode), " LTF=", EnumToString(InpLTF), " magic=", InpMagic);
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Dump this EA's history deals to Common\Files (single runs only)  |
//| so offline tools can compute trade counts / frequency / gaps.    |
//+------------------------------------------------------------------+
void DumpDeals(void)
  {
   if(MQLInfoInteger(MQL_OPTIMIZATION)) return;
   if(!HistorySelect(0, TimeCurrent())) return;
   int h = FileOpen("autoea_deals.csv", FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_COMMON, ',');
   if(h == INVALID_HANDLE) return;
   FileWrite(h, "time", "deal_type", "entry", "profit", "symbol");
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
     {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0) continue;
      if((ulong)HistoryDealGetInteger(ticket, DEAL_MAGIC) != InpMagic) continue;  // this EA only
      datetime t  = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
      long dtype  = HistoryDealGetInteger(ticket, DEAL_TYPE);    // 0=buy,1=sell
      long entry  = HistoryDealGetInteger(ticket, DEAL_ENTRY);   // 0=IN(open),1=OUT(close)
      double prof = HistoryDealGetDouble(ticket, DEAL_PROFIT);
      FileWrite(h, TimeToString(t, TIME_DATE | TIME_MINUTES), (string)dtype, (string)entry,
                DoubleToString(prof, 2), HistoryDealGetString(ticket, DEAL_SYMBOL));
     }
   FileClose(h);
  }

//+------------------------------------------------------------------+
//| Deinitialization.                                                |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   DumpDeals();
   g_manager.Deinit();
   g_logger.Deinit();
  }

//+------------------------------------------------------------------+
//| Main tick handler: act only on closed bars.                      |
//+------------------------------------------------------------------+
void OnTick(void)
  {
   if(!IsNewClosedBar())
      return;

   g_risk.Update();
   g_logger.LogEquity();

   double trail = g_manager.MaxTrailDistance();
   if(trail > 0.0)
      g_trades.TrailStops(_Symbol, trail, g_symbols.Point(_Symbol) * 10.0);

   MarketContext ctx;
   ctx.symbol = _Symbol; ctx.ltf = InpLTF; ctx.htf = InpHTF;
   ctx.shift = 1; ctx.bar_time = iTime(_Symbol, InpLTF, 1);

   Signal sigs[];
   int m = g_manager.Evaluate(ctx, sigs);
   for(int i = 0; i < m; i++)
     {
      Signal s = sigs[i];
      if(!s.valid || s.sl <= 0.0) continue;
      double dist = MathAbs(s.entry - s.sl);
      double lots = g_risk.SizeByRisk(_Symbol, InpRiskPct, dist);
      if(g_risk.GuardsPass(_Symbol, lots))
         g_trades.ExecuteSignal(s, lots, _Symbol, InpLTF);
     }
  }

//+------------------------------------------------------------------+
//| Write single-run tester stats to Common\Files for the harness.   |
//+------------------------------------------------------------------+
void WriteTesterResult(const double score)
  {
   int h = FileOpen("autoea_last_test.csv", FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_COMMON, ',');
   if(h == INVALID_HANDLE) { PrintFormat("AutoEA: cannot write tester result (err=%d)", GetLastError()); return; }
   FileWrite(h, "metric", "value");
   FileWrite(h, "score",           DoubleToString(score, 4));
   FileWrite(h, "net_profit",      DoubleToString(TesterStatistics(STAT_PROFIT), 2));
   FileWrite(h, "profit_factor",   DoubleToString(TesterStatistics(STAT_PROFIT_FACTOR), 4));
   FileWrite(h, "expected_payoff", DoubleToString(TesterStatistics(STAT_EXPECTED_PAYOFF), 4));
   FileWrite(h, "trades",          DoubleToString(TesterStatistics(STAT_TRADES), 0));
   FileWrite(h, "win_trades",      DoubleToString(TesterStatistics(STAT_PROFIT_TRADES), 0));
   FileWrite(h, "loss_trades",     DoubleToString(TesterStatistics(STAT_LOSS_TRADES), 0));
   FileWrite(h, "dd_percent",      DoubleToString(TesterStatistics(STAT_EQUITY_DDREL_PERCENT), 2));
   FileWrite(h, "sharpe",          DoubleToString(TesterStatistics(STAT_SHARPE_RATIO), 4));
   FileClose(h);
  }

//+------------------------------------------------------------------+
//| Custom optimization criterion + push this pass to the frame.     |
//+------------------------------------------------------------------+
double OnTester(void)
  {
   double pf     = TesterStatistics(STAT_PROFIT_FACTOR);
   double trades = TesterStatistics(STAT_TRADES);
   double dd     = TesterStatistics(STAT_EQUITY_DDREL_PERCENT);
   double net    = TesterStatistics(STAT_PROFIT);
   double score  = (trades < 30 || net <= 0.0 || pf <= 1.0) ? 0.0 : (pf - 1.0) * (1.0 - dd / 100.0);

   if(MQLInfoInteger(MQL_OPTIMIZATION))
     {
      double data[8];
      data[0]=net; data[1]=pf; data[2]=trades; data[3]=dd;
      data[4]=TesterStatistics(STAT_SHARPE_RATIO);
      data[5]=TesterStatistics(STAT_EXPECTED_PAYOFF);
      data[6]=TesterStatistics(STAT_PROFIT_TRADES);
      data[7]=TesterStatistics(STAT_LOSS_TRADES);
      FrameAdd("autoea", 1, score, data);
     }
   else
      WriteTesterResult(score);
   return(score);
  }

//+------------------------------------------------------------------+
//| Optimization start (main terminal): open the results CSV.        |
//+------------------------------------------------------------------+
int OnTesterInit(void)
  {
   g_optHandle = FileOpen("autoea_opt.csv", FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_COMMON, ',');
   if(g_optHandle != INVALID_HANDLE)
      FileWrite(g_optHandle, "pass", "score", "net_profit", "profit_factor", "trades",
                "dd_percent", "sharpe", "expected_payoff", "win_trades", "loss_trades", "params");
   else
      PrintFormat("AutoEA: cannot open autoea_opt.csv (err=%d)", GetLastError());
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Optimization pass arrived (main terminal): drain frames -> rows. |
//+------------------------------------------------------------------+
void OnTesterPass(void)
  {
   ulong pass; string name; long id; double value; double data[];
   while(FrameNext(pass, name, id, value, data))
     {
      if(g_optHandle == INVALID_HANDLE || ArraySize(data) < 8) continue;
      string params = "";
      string names[]; uint cnt = 0;
      if(FrameInputs(pass, names, cnt))
         for(uint i = 0; i < cnt; i++)
            params += (i > 0 ? ";" : "") + names[i];
      FileWrite(g_optHandle, (string)pass,
                DoubleToString(value,4), DoubleToString(data[0],2), DoubleToString(data[1],4),
                DoubleToString(data[2],0), DoubleToString(data[3],2), DoubleToString(data[4],4),
                DoubleToString(data[5],4), DoubleToString(data[6],0), DoubleToString(data[7],0), params);
     }
  }

//+------------------------------------------------------------------+
//| Optimization end (main terminal): close the results CSV.         |
//+------------------------------------------------------------------+
void OnTesterDeinit(void)
  {
   if(g_optHandle != INVALID_HANDLE)
     { FileFlush(g_optHandle); FileClose(g_optHandle); g_optHandle = INVALID_HANDLE; }
  }
//+------------------------------------------------------------------+
