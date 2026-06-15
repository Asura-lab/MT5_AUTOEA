//+------------------------------------------------------------------+
//|  strategies/Breakout.mqh                                         |
//|  Donchian-channel breakout: a CLOSED bar that closes beyond the  |
//|  prior N-bar high/low (excluding itself) -> trade the breakout.  |
//|  ATR-based stop; optional R-multiple target.                     |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_BREAKOUT_MQH
#define AUTOEA_STRAT_BREAKOUT_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CBreakout : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hATR;
   int               m_channel, m_atrPeriod;
   double            m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CBreakout(void);
   void              Configure(const int channel, const int atrPeriod, const double atrSLmult,
                               const double tpRmult, const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("Breakout"); }
   virtual double    TrailDistance(void);
  };

//+------------------------------------------------------------------+
//| Constructor: defaults until Configure()/Init().                  |
//+------------------------------------------------------------------+
CBreakout::CBreakout(void)
  {
   m_symbol = NULL; m_ltf = PERIOD_CURRENT; m_htf = PERIOD_CURRENT;
   m_hATR = INVALID_HANDLE; m_channel = 20; m_atrPeriod = 14;
   m_atrSLmult = 2.0; m_tpRmult = 2.0; m_trailMult = 0.0;
  }

//+------------------------------------------------------------------+
//| Store optimizable parameters.                                    |
//+------------------------------------------------------------------+
void CBreakout::Configure(const int channel, const int atrPeriod, const double atrSLmult,
                          const double tpRmult, const double trailMult)
  {
   m_channel = channel; m_atrPeriod = atrPeriod; m_atrSLmult = atrSLmult;
   m_tpRmult = tpRmult; m_trailMult = trailMult;
  }

//+------------------------------------------------------------------+
//| Create indicator handles.                                        |
//+------------------------------------------------------------------+
bool CBreakout::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol = symbol; m_ltf = ltf; m_htf = htf;
   m_ind.Init(symbol);
   m_hATR = m_ind.ATR(ltf, m_atrPeriod);
   bool ok = (m_hATR != INVALID_HANDLE);
   if(!ok) Print("Breakout Init: handle creation failed on ", symbol);
   return(ok);
  }

//+------------------------------------------------------------------+
//| Trade a close beyond the prior N-bar channel (shift >= 2).       |
//+------------------------------------------------------------------+
Signal CBreakout::OnBar(const MarketContext &ctx)
  {
   Signal s;
   s.valid = false; s.direction = 0; s.type = ORDER_TYPE_BUY;
   s.entry = 0.0; s.sl = 0.0; s.tp = 0.0; s.expires_bars = 0; s.comment = "";

   double atr1;
   if(!m_ind.Read(m_hATR, 0, 1, atr1)) return(s);
   if(atr1 <= 0.0) return(s);

   //--- channel from bars [2 .. channel+1], excluding the just-closed bar[1]
   int hi = iHighest(m_symbol, m_ltf, MODE_HIGH, m_channel, 2);
   int lo = iLowest(m_symbol, m_ltf, MODE_LOW,  m_channel, 2);
   if(hi < 0 || lo < 0) return(s);
   double hh     = iHigh(m_symbol, m_ltf, hi);
   double ll     = iLow(m_symbol, m_ltf, lo);
   double close1 = iClose(m_symbol, m_ltf, 1);
   if(hh <= 0.0 || ll <= 0.0 || close1 <= 0.0) return(s);

   bool buy  = (close1 > hh);   // closed above prior channel high
   bool sell = (close1 < ll);   // closed below prior channel low
   if(!buy && !sell) return(s);

   int    digits = (int)SymbolInfoInteger(m_symbol, SYMBOL_DIGITS);
   double slDist = atr1 * m_atrSLmult;
   if(slDist <= 0.0) return(s);

   if(buy)
     {
      double ref = SymbolInfoDouble(m_symbol, SYMBOL_ASK);
      s.direction = +1; s.type = ORDER_TYPE_BUY; s.entry = ref;
      s.sl = NormalizeDouble(ref - slDist, digits);
      s.tp = (m_tpRmult > 0.0) ? NormalizeDouble(ref + slDist * m_tpRmult, digits) : 0.0;
     }
   else
     {
      double ref = SymbolInfoDouble(m_symbol, SYMBOL_BID);
      s.direction = -1; s.type = ORDER_TYPE_SELL; s.entry = ref;
      s.sl = NormalizeDouble(ref + slDist, digits);
      s.tp = (m_tpRmult > 0.0) ? NormalizeDouble(ref - slDist * m_tpRmult, digits) : 0.0;
     }
   s.comment = "Breakout";
   s.valid   = true;
   return(s);
  }

//+------------------------------------------------------------------+
//| ATR-based trailing distance (0 = off).                          |
//+------------------------------------------------------------------+
double CBreakout::TrailDistance(void)
  {
   if(m_trailMult <= 0.0) return(0.0);
   double atr1;
   if(!m_ind.Read(m_hATR, 0, 1, atr1)) return(0.0);
   return(atr1 * m_trailMult);
  }

#endif // AUTOEA_STRAT_BREAKOUT_MQH
//+------------------------------------------------------------------+
