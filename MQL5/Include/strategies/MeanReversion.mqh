//+------------------------------------------------------------------+
//|  strategies/MeanReversion.mqh                                    |
//|  Range-fade: price beyond a Bollinger band + RSI extreme -> fade |
//|  back toward the mean. CLOSED-bar signals only. ATR-based stop;  |
//|  default target is the middle band (set TP_Rmult > 0 for R-mult).|
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_MEANREVERSION_MQH
#define AUTOEA_STRAT_MEANREVERSION_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CMeanReversion : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hBands, m_hRSI, m_hATR;
   int               m_bbPeriod, m_rsiPeriod, m_atrPeriod;
   double            m_bbDev, m_rsiOS, m_rsiOB, m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CMeanReversion(void);
   void              Configure(const int bbPeriod, const double bbDev, const int rsiPeriod,
                               const double rsiOS, const double rsiOB, const int atrPeriod,
                               const double atrSLmult, const double tpRmult, const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("MeanReversion"); }
   virtual double    TrailDistance(void);
  };

//+------------------------------------------------------------------+
//| Constructor: defaults until Configure()/Init().                  |
//+------------------------------------------------------------------+
CMeanReversion::CMeanReversion(void)
  {
   m_symbol = NULL; m_ltf = PERIOD_CURRENT; m_htf = PERIOD_CURRENT;
   m_hBands = INVALID_HANDLE; m_hRSI = INVALID_HANDLE; m_hATR = INVALID_HANDLE;
   m_bbPeriod = 20; m_bbDev = 2.0; m_rsiPeriod = 14; m_rsiOS = 30.0; m_rsiOB = 70.0;
   m_atrPeriod = 14; m_atrSLmult = 2.0; m_tpRmult = 0.0; m_trailMult = 0.0;
  }

//+------------------------------------------------------------------+
//| Store optimizable parameters.                                    |
//+------------------------------------------------------------------+
void CMeanReversion::Configure(const int bbPeriod, const double bbDev, const int rsiPeriod,
                               const double rsiOS, const double rsiOB, const int atrPeriod,
                               const double atrSLmult, const double tpRmult, const double trailMult)
  {
   m_bbPeriod = bbPeriod; m_bbDev = bbDev; m_rsiPeriod = rsiPeriod;
   m_rsiOS = rsiOS; m_rsiOB = rsiOB; m_atrPeriod = atrPeriod;
   m_atrSLmult = atrSLmult; m_tpRmult = tpRmult; m_trailMult = trailMult;
  }

//+------------------------------------------------------------------+
//| Create indicator handles.                                        |
//+------------------------------------------------------------------+
bool CMeanReversion::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol = symbol; m_ltf = ltf; m_htf = htf;
   m_ind.Init(symbol);
   m_hBands = m_ind.Bands(ltf, m_bbPeriod, 0, m_bbDev, PRICE_CLOSE);
   m_hRSI   = m_ind.RSI(ltf, m_rsiPeriod, PRICE_CLOSE);
   m_hATR   = m_ind.ATR(ltf, m_atrPeriod);
   bool ok = (m_hBands != INVALID_HANDLE && m_hRSI != INVALID_HANDLE && m_hATR != INVALID_HANDLE);
   if(!ok) Print("MeanReversion Init: handle creation failed on ", symbol);
   return(ok);
  }

//+------------------------------------------------------------------+
//| Fade a closed bar that printed beyond a band with RSI extreme.   |
//+------------------------------------------------------------------+
Signal CMeanReversion::OnBar(const MarketContext &ctx)
  {
   Signal s;
   s.valid = false; s.direction = 0; s.type = ORDER_TYPE_BUY;
   s.entry = 0.0; s.sl = 0.0; s.tp = 0.0; s.expires_bars = 0; s.comment = "";

   double upper, lower, mid, rsi, atr1;
   if(!m_ind.Read(m_hBands, 1, 1, upper)) return(s);   // UPPER_BAND = 1
   if(!m_ind.Read(m_hBands, 2, 1, lower)) return(s);   // LOWER_BAND = 2
   if(!m_ind.Read(m_hBands, 0, 1, mid))   return(s);   // BASE_LINE  = 0
   if(!m_ind.Read(m_hRSI,   0, 1, rsi))   return(s);
   if(!m_ind.Read(m_hATR,   0, 1, atr1))  return(s);
   if(atr1 <= 0.0) return(s);

   double close1 = iClose(m_symbol, m_ltf, 1);
   if(close1 <= 0.0) return(s);

   bool buy  = (close1 < lower && rsi < m_rsiOS);
   bool sell = (close1 > upper && rsi > m_rsiOB);
   if(!buy && !sell) return(s);

   int    digits = (int)SymbolInfoInteger(m_symbol, SYMBOL_DIGITS);
   double slDist = atr1 * m_atrSLmult;
   if(slDist <= 0.0) return(s);

   if(buy)
     {
      double ref = SymbolInfoDouble(m_symbol, SYMBOL_ASK);
      s.direction = +1; s.type = ORDER_TYPE_BUY; s.entry = ref;
      s.sl = NormalizeDouble(ref - slDist, digits);
      s.tp = (m_tpRmult > 0.0) ? NormalizeDouble(ref + slDist * m_tpRmult, digits)
                               : NormalizeDouble(mid, digits);   // revert to mean
     }
   else
     {
      double ref = SymbolInfoDouble(m_symbol, SYMBOL_BID);
      s.direction = -1; s.type = ORDER_TYPE_SELL; s.entry = ref;
      s.sl = NormalizeDouble(ref + slDist, digits);
      s.tp = (m_tpRmult > 0.0) ? NormalizeDouble(ref - slDist * m_tpRmult, digits)
                               : NormalizeDouble(mid, digits);
     }
   s.comment = "MeanReversion";
   s.valid   = true;
   return(s);
  }

//+------------------------------------------------------------------+
//| ATR-based trailing distance (0 = off).                          |
//+------------------------------------------------------------------+
double CMeanReversion::TrailDistance(void)
  {
   if(m_trailMult <= 0.0) return(0.0);
   double atr1;
   if(!m_ind.Read(m_hATR, 0, 1, atr1)) return(0.0);
   return(atr1 * m_trailMult);
  }

#endif // AUTOEA_STRAT_MEANREVERSION_MQH
//+------------------------------------------------------------------+
