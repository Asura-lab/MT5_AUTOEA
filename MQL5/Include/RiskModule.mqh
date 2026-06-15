//+------------------------------------------------------------------+
//|  RiskModule.mqh                                                  |
//|  Position sizing (OPTIMIZABLE) + hard capital-preservation       |
//|  guards (NON-NEGOTIABLE).                                        |
//|                                                                  |
//|  Drawdown guards are RECOVERABLE so the EA keeps trading:        |
//|   - Daily DD  : loss vs the START-OF-DAY equity; resets daily.   |
//|   - Total DD  : loss vs the INITIAL DEPOSIT (capital floor) --   |
//|                 NOT vs the running peak, so a profitable account |
//|                 that pulls back from a high is NOT frozen. Only  |
//|                 a real loss below deposit*(1-maxTotalDD) stops.  |
//+------------------------------------------------------------------+
#ifndef AUTOEA_RISKMODULE_MQH
#define AUTOEA_RISKMODULE_MQH

class CRiskModule
  {
private:
   double            m_maxDailyDD;      // hard guard: max daily drawdown %
   double            m_maxTotalDD;      // hard guard: max loss-from-deposit %
   double            m_minMarginLevel;  // hard guard: min margin level %
   int               m_maxPositions;    // hard guard: max concurrent positions
   ulong             m_magic;           // this EA's magic
   double            m_initEquity;      // equity at start (deposit) for total-DD floor
   double            m_peakEquity;      // running peak equity (info only)
   double            m_dayStartEquity;  // equity at start of current day (daily DD)
   datetime          m_dayStamp;        // start-of-day timestamp currently tracked

   datetime          StartOfDay(const datetime t) const;

public:
                     CRiskModule(void);

   void              Configure(const double maxDailyDD, const double maxTotalDD,
                               const double minMarginLevel, const int maxPositions,
                               const ulong magic);
   void              Update(void);

   double            NormalizeLot(const string symbol, double lots) const;
   double            SizeByRisk(const string symbol, const double risk_pct,
                                const double sl_distance_price) const;

   int               OpenPositions(const string symbol) const;
   double            DailyDrawdownPct(void) const;   // vs start-of-day equity (resets daily)
   double            TotalDrawdownPct(void) const;   // vs initial deposit (capital floor)

   bool              GuardsPass(const string symbol, const double lots) const;
  };

//+------------------------------------------------------------------+
//| Constructor: permissive defaults until Configure() runs.         |
//+------------------------------------------------------------------+
CRiskModule::CRiskModule(void)
  {
   m_maxDailyDD     = 100.0;
   m_maxTotalDD     = 100.0;
   m_minMarginLevel = 0.0;
   m_maxPositions   = 1;
   m_magic          = 0;
   m_initEquity     = 0.0;
   m_peakEquity     = 0.0;
   m_dayStartEquity = 0.0;
   m_dayStamp       = 0;
  }

//+------------------------------------------------------------------+
//| Truncate a server time to the start of its day.                 |
//+------------------------------------------------------------------+
datetime CRiskModule::StartOfDay(const datetime t) const
  {
   MqlDateTime s;
   TimeToStruct(t, s);
   s.hour = 0; s.min = 0; s.sec = 0;
   return(StructToTime(s));
  }

//+------------------------------------------------------------------+
//| Configure guards and seed baselines (deposit + day start).       |
//+------------------------------------------------------------------+
void CRiskModule::Configure(const double maxDailyDD, const double maxTotalDD,
                            const double minMarginLevel, const int maxPositions,
                            const ulong magic)
  {
   m_maxDailyDD     = maxDailyDD;
   m_maxTotalDD     = maxTotalDD;
   m_minMarginLevel = minMarginLevel;
   m_maxPositions   = maxPositions;
   m_magic          = magic;
   double eq        = AccountInfoDouble(ACCOUNT_EQUITY);
   m_initEquity     = eq;       // capital floor baseline (does NOT change)
   m_peakEquity     = eq;
   m_dayStartEquity = eq;
   m_dayStamp       = StartOfDay(TimeCurrent());
  }

//+------------------------------------------------------------------+
//| Refresh running peak + daily baseline on day rollover.           |
//+------------------------------------------------------------------+
void CRiskModule::Update(void)
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq > m_peakEquity) m_peakEquity = eq;
   datetime sod = StartOfDay(TimeCurrent());
   if(sod != m_dayStamp)                  // new trading day -> reset daily baseline
     {
      m_dayStamp       = sod;
      m_dayStartEquity = eq;
     }
  }

//+------------------------------------------------------------------+
//| Round lot DOWN to volume step, clamp to max (not up to min).     |
//+------------------------------------------------------------------+
double CRiskModule::NormalizeLot(const string symbol, double lots) const
  {
   double vmax = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) step = 0.01;
   double v = MathFloor(lots / step + 1e-9) * step;
   if(vmax > 0.0 && v > vmax) v = vmax;
   if(v < 0.0) v = 0.0;
   int digits = (int)MathMax(0.0, MathCeil(-MathLog10(step)));
   return(NormalizeDouble(v, digits));
  }

//+------------------------------------------------------------------+
//| Lots from % risk and stop distance. 0 if inputs invalid.         |
//+------------------------------------------------------------------+
double CRiskModule::SizeByRisk(const string symbol, const double risk_pct,
                               const double sl_distance_price) const
  {
   if(risk_pct <= 0.0 || sl_distance_price <= 0.0) return(0.0);
   double balance   = AccountInfoDouble(ACCOUNT_BALANCE);
   double risk_cash = balance * risk_pct / 100.0;
   double tick_val  = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
   double tick_size = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick_val <= 0.0 || tick_size <= 0.0) return(0.0);
   double sl_ticks  = sl_distance_price / tick_size;
   if(sl_ticks <= 0.0) return(0.0);
   double lots = risk_cash / (sl_ticks * tick_val);
   return(NormalizeLot(symbol, lots));
  }

//+------------------------------------------------------------------+
//| Count this EA's open positions on a symbol (matched by magic).   |
//+------------------------------------------------------------------+
int CRiskModule::OpenPositions(const string symbol) const
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC) == m_magic)
         count++;
     }
   return(count);
  }

//+------------------------------------------------------------------+
//| Daily drawdown % vs the equity at the start of the current day.  |
//+------------------------------------------------------------------+
double CRiskModule::DailyDrawdownPct(void) const
  {
   if(m_dayStartEquity <= 0.0) return(0.0);
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double dd = (m_dayStartEquity - eq) / m_dayStartEquity * 100.0;
   return(dd > 0.0 ? dd : 0.0);
  }

//+------------------------------------------------------------------+
//| Total loss % vs the INITIAL deposit (capital floor). Profitable  |
//| pullbacks do NOT trip this -- only a real loss below deposit.    |
//+------------------------------------------------------------------+
double CRiskModule::TotalDrawdownPct(void) const
  {
   if(m_initEquity <= 0.0) return(0.0);
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double dd = (m_initEquity - eq) / m_initEquity * 100.0;
   return(dd > 0.0 ? dd : 0.0);
  }

//+------------------------------------------------------------------+
//| Hard capital-preservation guards (non-negotiable).               |
//+------------------------------------------------------------------+
bool CRiskModule::GuardsPass(const string symbol, const double lots) const
  {
   // Min-lot reality: never fake a tiny risk by trading below broker minimum.
   if(lots < SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN)) return(false);
   if(DailyDrawdownPct() > m_maxDailyDD) return(false);   // resets next day
   if(TotalDrawdownPct() > m_maxTotalDD) return(false);   // capital floor vs deposit
   double ml = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);    // 0 when no positions
   if(ml > 0.0 && ml < m_minMarginLevel) return(false);
   if(OpenPositions(symbol) >= m_maxPositions) return(false);
   return(true);
  }

#endif // AUTOEA_RISKMODULE_MQH
//+------------------------------------------------------------------+
