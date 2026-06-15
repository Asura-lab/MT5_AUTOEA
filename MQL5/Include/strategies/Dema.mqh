//+------------------------------------------------------------------+
//|  strategies/Dema.mqh                                             |
//|  DEMA fast/slow cross (trend). CLOSED-bar; ATR stop.             |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_DEMA_MQH
#define AUTOEA_STRAT_DEMA_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CDema : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hFast, m_hSlow, m_hATR;
   int               m_fast, m_slow, m_atrPeriod;
   double            m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CDema(void);
   void              Configure(const int fast, const int slow, const int atrPeriod,
                               const double atrSLmult, const double tpRmult, const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("DEMA"); }
   virtual double    TrailDistance(void);
  };

CDema::CDema(void)
  {
   m_symbol=NULL; m_ltf=PERIOD_CURRENT; m_htf=PERIOD_CURRENT;
   m_hFast=INVALID_HANDLE; m_hSlow=INVALID_HANDLE; m_hATR=INVALID_HANDLE;
   m_fast=10; m_slow=30; m_atrPeriod=14;
   m_atrSLmult=2.0; m_tpRmult=2.0; m_trailMult=0.0;
  }
void CDema::Configure(const int fast, const int slow, const int atrPeriod,
                      const double atrSLmult, const double tpRmult, const double trailMult)
  {
   m_fast=fast; m_slow=slow; m_atrPeriod=atrPeriod;
   m_atrSLmult=atrSLmult; m_tpRmult=tpRmult; m_trailMult=trailMult;
  }
bool CDema::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol=symbol; m_ltf=ltf; m_htf=htf;
   m_ind.Init(symbol);
   m_hFast=m_ind.DEMA(ltf, m_fast, 0, PRICE_CLOSE);
   m_hSlow=m_ind.DEMA(ltf, m_slow, 0, PRICE_CLOSE);
   m_hATR =m_ind.ATR(ltf, m_atrPeriod);
   bool ok=(m_hFast!=INVALID_HANDLE && m_hSlow!=INVALID_HANDLE && m_hATR!=INVALID_HANDLE);
   if(!ok) Print("DEMA Init: handle creation failed on ", symbol);
   return(ok);
  }
Signal CDema::OnBar(const MarketContext &ctx)
  {
   Signal s; s.valid=false; s.direction=0; s.type=ORDER_TYPE_BUY;
   s.entry=0.0; s.sl=0.0; s.tp=0.0; s.expires_bars=0; s.comment="";
   double fa1,fa2,sl1,sl2,atr1;
   if(!m_ind.Read(m_hFast,0,1,fa1)) return(s);
   if(!m_ind.Read(m_hFast,0,2,fa2)) return(s);
   if(!m_ind.Read(m_hSlow,0,1,sl1)) return(s);
   if(!m_ind.Read(m_hSlow,0,2,sl2)) return(s);
   if(!m_ind.Read(m_hATR,0,1,atr1)) return(s);
   if(atr1<=0.0) return(s);
   bool bull=(fa2<=sl2 && fa1>sl1);   // fast DEMA crosses above slow
   bool bear=(fa2>=sl2 && fa1<sl1);   // fast DEMA crosses below slow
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
   s.comment="DEMA"; s.valid=true;
   return(s);
  }
double CDema::TrailDistance(void)
  {
   if(m_trailMult<=0.0) return(0.0);
   double atr1; if(!m_ind.Read(m_hATR,0,1,atr1)) return(0.0);
   return(atr1*m_trailMult);
  }
#endif // AUTOEA_STRAT_DEMA_MQH
//+------------------------------------------------------------------+
