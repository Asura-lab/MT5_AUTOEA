//+------------------------------------------------------------------+
//|  strategies/TrendFollow.mqh                                      |
//|  Trend / momentum strategy: dual-EMA cross on the LTF, optional  |
//|  HTF trend agreement, ATR-based stop. CLOSED-bar signals only.   |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_TRENDFOLLOW_MQH
#define AUTOEA_STRAT_TRENDFOLLOW_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CTrendFollow : public IStrategy
  {
private:
   CIndicators       m_ind;        // owns this strategy's handles
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf;
   ENUM_TIMEFRAMES   m_htf;
   //--- handles
   int               m_hFast, m_hSlow, m_hATR, m_hHTFfast, m_hHTFslow;
   //--- params (optimizable, set via Configure)
   int               m_fast, m_slow, m_atrPeriod;
   double            m_atrSLmult, m_tpRmult, m_trailMult;
   bool              m_useHTF;

public:
                     CTrendFollow(void);

   //--- Set optimizable parameters (call before Init).
   void              Configure(const int fast, const int slow, const int atrPeriod,
                               const double atrSLmult, const double tpRmult,
                               const bool useHTF, const double trailMult);

   //--- IStrategy
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("TrendFollow"); }

   //--- ATR-based trailing distance for the EA to apply (0 = trailing off).
   double            TrailDistance(void);
  };

//+------------------------------------------------------------------+
//| Constructor: safe defaults until Configure()/Init() run.         |
//+------------------------------------------------------------------+
CTrendFollow::CTrendFollow(void)
  {
   m_symbol    = NULL;
   m_ltf       = PERIOD_CURRENT;
   m_htf       = PERIOD_CURRENT;
   m_hFast     = INVALID_HANDLE;
   m_hSlow     = INVALID_HANDLE;
   m_hATR      = INVALID_HANDLE;
   m_hHTFfast  = INVALID_HANDLE;
   m_hHTFslow  = INVALID_HANDLE;
   m_fast      = 20;
   m_slow      = 50;
   m_atrPeriod = 14;
   m_atrSLmult = 2.0;
   m_tpRmult   = 2.0;
   m_trailMult = 0.0;
   m_useHTF    = true;
  }

//+------------------------------------------------------------------+
//| Store optimizable parameters.                                    |
//+------------------------------------------------------------------+
void CTrendFollow::Configure(const int fast, const int slow, const int atrPeriod,
                             const double atrSLmult, const double tpRmult,
                             const bool useHTF, const double trailMult)
  {
   m_fast      = fast;
   m_slow      = slow;
   m_atrPeriod = atrPeriod;
   m_atrSLmult = atrSLmult;
   m_tpRmult   = tpRmult;
   m_useHTF    = useHTF;
   m_trailMult = trailMult;
  }

//+------------------------------------------------------------------+
//| Create indicator handles for the symbol.                         |
//+------------------------------------------------------------------+
bool CTrendFollow::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol = symbol;
   m_ltf    = ltf;
   m_htf    = htf;
   m_ind.Init(symbol);
   m_hFast = m_ind.MA(ltf, m_fast, 0, MODE_EMA, PRICE_CLOSE);
   m_hSlow = m_ind.MA(ltf, m_slow, 0, MODE_EMA, PRICE_CLOSE);
   m_hATR  = m_ind.ATR(ltf, m_atrPeriod);
   bool ok = (m_hFast != INVALID_HANDLE && m_hSlow != INVALID_HANDLE && m_hATR != INVALID_HANDLE);
   if(m_useHTF)
     {
      m_hHTFfast = m_ind.MA(htf, m_fast, 0, MODE_EMA, PRICE_CLOSE);
      m_hHTFslow = m_ind.MA(htf, m_slow, 0, MODE_EMA, PRICE_CLOSE);
      ok = ok && (m_hHTFfast != INVALID_HANDLE && m_hHTFslow != INVALID_HANDLE);
     }
   if(!ok) Print("TrendFollow Init: handle creation failed on ", symbol);
   return(ok);
  }

//+------------------------------------------------------------------+
//| Signal on a CLOSED bar: EMA cross (+ optional HTF agreement),    |
//| ATR-based stop, optional R-multiple target.                      |
//+------------------------------------------------------------------+
Signal CTrendFollow::OnBar(const MarketContext &ctx)
  {
   Signal s;
   s.valid = false; s.direction = 0; s.type = ORDER_TYPE_BUY;
   s.entry = 0.0; s.sl = 0.0; s.tp = 0.0; s.expires_bars = 0; s.comment = "";

   double f1, f2, sl1, sl2, atr1;
   if(!m_ind.Read(m_hFast, 0, 1, f1))  return(s);   // last closed bar
   if(!m_ind.Read(m_hFast, 0, 2, f2))  return(s);   // bar before
   if(!m_ind.Read(m_hSlow, 0, 1, sl1)) return(s);
   if(!m_ind.Read(m_hSlow, 0, 2, sl2)) return(s);
   if(!m_ind.Read(m_hATR,  0, 1, atr1)) return(s);
   if(atr1 <= 0.0) return(s);

   bool bull = (f2 <= sl2 && f1 > sl1);   // fast crossed above slow
   bool bear = (f2 >= sl2 && f1 < sl1);   // fast crossed below slow
   if(!bull && !bear) return(s);

   if(m_useHTF)
     {
      double hf1, hs1;
      if(!m_ind.Read(m_hHTFfast, 0, 1, hf1)) return(s);
      if(!m_ind.Read(m_hHTFslow, 0, 1, hs1)) return(s);
      if(bull && !(hf1 > hs1)) return(s);   // HTF must agree (up)
      if(bear && !(hf1 < hs1)) return(s);   // HTF must agree (down)
     }

   int    digits = (int)SymbolInfoInteger(m_symbol, SYMBOL_DIGITS);
   double slDist = atr1 * m_atrSLmult;
   if(slDist <= 0.0) return(s);

   if(bull)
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
   s.comment = "TrendFollow";
   s.valid   = true;
   return(s);
  }

//+------------------------------------------------------------------+
//| Current ATR-based trailing distance (price units); 0 if off.     |
//+------------------------------------------------------------------+
double CTrendFollow::TrailDistance(void)
  {
   if(m_trailMult <= 0.0) return(0.0);
   double atr1;
   if(!m_ind.Read(m_hATR, 0, 1, atr1)) return(0.0);
   return(atr1 * m_trailMult);
  }

#endif // AUTOEA_STRAT_TRENDFOLLOW_MQH
//+------------------------------------------------------------------+
