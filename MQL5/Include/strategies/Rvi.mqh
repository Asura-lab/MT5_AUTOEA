//+------------------------------------------------------------------+
//|  strategies/Rvi.mqh                                             |
//|  Relative Vigor Index main/signal cross (momentum). CLOSED-bar; |
//|  ATR stop.                                                      |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_RVI_MQH
#define AUTOEA_STRAT_RVI_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CRvi : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hRVI, m_hATR;
   int               m_rviPeriod, m_atrPeriod;
   double            m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CRvi(void);
   void              Configure(const int rviPeriod, const int atrPeriod,
                               const double atrSLmult, const double tpRmult, const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("RVI"); }
   virtual double    TrailDistance(void);
  };

CRvi::CRvi(void)
  {
   m_symbol=NULL; m_ltf=PERIOD_CURRENT; m_htf=PERIOD_CURRENT;
   m_hRVI=INVALID_HANDLE; m_hATR=INVALID_HANDLE;
   m_rviPeriod=10; m_atrPeriod=14;
   m_atrSLmult=2.0; m_tpRmult=2.0; m_trailMult=0.0;
  }
void CRvi::Configure(const int rviPeriod, const int atrPeriod,
                     const double atrSLmult, const double tpRmult, const double trailMult)
  {
   m_rviPeriod=rviPeriod; m_atrPeriod=atrPeriod;
   m_atrSLmult=atrSLmult; m_tpRmult=tpRmult; m_trailMult=trailMult;
  }
bool CRvi::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol=symbol; m_ltf=ltf; m_htf=htf;
   m_ind.Init(symbol);
   m_hRVI=m_ind.RVI(ltf, m_rviPeriod);
   m_hATR=m_ind.ATR(ltf, m_atrPeriod);
   bool ok=(m_hRVI!=INVALID_HANDLE && m_hATR!=INVALID_HANDLE);
   if(!ok) Print("RVI Init: handle creation failed on ", symbol);
   return(ok);
  }
Signal CRvi::OnBar(const MarketContext &ctx)
  {
   Signal s; s.valid=false; s.direction=0; s.type=ORDER_TYPE_BUY;
   s.entry=0.0; s.sl=0.0; s.tp=0.0; s.expires_bars=0; s.comment="";
   double r1,r2,g1,g2,atr1;
   if(!m_ind.Read(m_hRVI,0,1,r1)) return(s);   // RVI main
   if(!m_ind.Read(m_hRVI,0,2,r2)) return(s);
   if(!m_ind.Read(m_hRVI,1,1,g1)) return(s);   // signal
   if(!m_ind.Read(m_hRVI,1,2,g2)) return(s);
   if(!m_ind.Read(m_hATR,0,1,atr1)) return(s);
   if(atr1<=0.0) return(s);
   bool bull=(r2<=g2 && r1>g1);   // RVI crosses above its signal
   bool bear=(r2>=g2 && r1<g1);   // RVI crosses below its signal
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
   s.comment="RVI"; s.valid=true;
   return(s);
  }
double CRvi::TrailDistance(void)
  {
   if(m_trailMult<=0.0) return(0.0);
   double atr1; if(!m_ind.Read(m_hATR,0,1,atr1)) return(0.0);
   return(atr1*m_trailMult);
  }
#endif // AUTOEA_STRAT_RVI_MQH
//+------------------------------------------------------------------+
