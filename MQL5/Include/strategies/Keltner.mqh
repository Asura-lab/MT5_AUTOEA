//+------------------------------------------------------------------+
//|  strategies/Keltner.mqh                                          |
//|  Keltner channel breakout: close beyond EMA +/- ATR*mult.        |
//|  CLOSED-bar; ATR stop.                                           |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_KELTNER_MQH
#define AUTOEA_STRAT_KELTNER_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CKeltner : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hEMA, m_hATR;
   int               m_emaPeriod, m_atrPeriod;
   double            m_chanMult, m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CKeltner(void);
   void              Configure(const int emaPeriod, const int atrPeriod, const double chanMult,
                               const double atrSLmult, const double tpRmult, const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("Keltner"); }
   virtual double    TrailDistance(void);
  };

CKeltner::CKeltner(void)
  {
   m_symbol=NULL; m_ltf=PERIOD_CURRENT; m_htf=PERIOD_CURRENT;
   m_hEMA=INVALID_HANDLE; m_hATR=INVALID_HANDLE;
   m_emaPeriod=20; m_atrPeriod=14; m_chanMult=1.5;
   m_atrSLmult=2.0; m_tpRmult=2.0; m_trailMult=0.0;
  }
void CKeltner::Configure(const int emaPeriod, const int atrPeriod, const double chanMult,
                         const double atrSLmult, const double tpRmult, const double trailMult)
  {
   m_emaPeriod=emaPeriod; m_atrPeriod=atrPeriod; m_chanMult=chanMult;
   m_atrSLmult=atrSLmult; m_tpRmult=tpRmult; m_trailMult=trailMult;
  }
bool CKeltner::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol=symbol; m_ltf=ltf; m_htf=htf;
   m_ind.Init(symbol);
   m_hEMA=m_ind.MA(ltf, m_emaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   m_hATR=m_ind.ATR(ltf, m_atrPeriod);
   bool ok=(m_hEMA!=INVALID_HANDLE && m_hATR!=INVALID_HANDLE);
   if(!ok) Print("Keltner Init: handle creation failed on ", symbol);
   return(ok);
  }
Signal CKeltner::OnBar(const MarketContext &ctx)
  {
   Signal s; s.valid=false; s.direction=0; s.type=ORDER_TYPE_BUY;
   s.entry=0.0; s.sl=0.0; s.tp=0.0; s.expires_bars=0; s.comment="";
   double ema1,atr1;
   if(!m_ind.Read(m_hEMA,0,1,ema1)) return(s);
   if(!m_ind.Read(m_hATR,0,1,atr1)) return(s);
   if(atr1<=0.0) return(s);
   double close1=iClose(m_symbol,m_ltf,1);
   if(close1<=0.0) return(s);
   double upper=ema1+m_chanMult*atr1;
   double lower=ema1-m_chanMult*atr1;
   bool bull=(close1>upper);
   bool bear=(close1<lower);
   if(!bull && !bear) return(s);
   int digits=(int)SymbolInfoInteger(m_symbol,SYMBOL_DIGITS);
   double slDist=atr1*m_atrSLmult; if(slDist<=0.0) return(s);
   if(bull)
     { double ref=SymbolInfoDouble(m_symbol,SYMBOL_ASK);
       s.direction=+1; s.type=ORDER_TYPE_BUY; s.entry=ref;
       s.sl=NormalizeDouble(ref-slDist,digits);
       s.tp=(m_tpRmult>0.0)?NormalizeDouble(ref+slDist*m_tpRmult,digits):0.0; }
   else
     { double ref=SymbolInfoDouble(m_symbol,SYMBOL_BID);
       s.direction=-1; s.type=ORDER_TYPE_SELL; s.entry=ref;
       s.sl=NormalizeDouble(ref+slDist,digits);
       s.tp=(m_tpRmult>0.0)?NormalizeDouble(ref-slDist*m_tpRmult,digits):0.0; }
   s.comment="Keltner"; s.valid=true;
   return(s);
  }
double CKeltner::TrailDistance(void)
  {
   if(m_trailMult<=0.0) return(0.0);
   double atr1; if(!m_ind.Read(m_hATR,0,1,atr1)) return(0.0);
   return(atr1*m_trailMult);
  }
#endif // AUTOEA_STRAT_KELTNER_MQH
//+------------------------------------------------------------------+
