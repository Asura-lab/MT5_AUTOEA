//+------------------------------------------------------------------+
//|  strategies/Psar.mqh                                             |
//|  Parabolic SAR flip vs price (trend). CLOSED-bar; ATR stop.      |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_PSAR_MQH
#define AUTOEA_STRAT_PSAR_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CPsar : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hSAR, m_hATR;
   int               m_atrPeriod;
   double            m_step, m_max, m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CPsar(void);
   void              Configure(const double step, const double maximum, const int atrPeriod,
                               const double atrSLmult, const double tpRmult, const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("ParabolicSAR"); }
   virtual double    TrailDistance(void);
  };

CPsar::CPsar(void)
  {
   m_symbol=NULL; m_ltf=PERIOD_CURRENT; m_htf=PERIOD_CURRENT;
   m_hSAR=INVALID_HANDLE; m_hATR=INVALID_HANDLE;
   m_step=0.02; m_max=0.2; m_atrPeriod=14;
   m_atrSLmult=2.0; m_tpRmult=2.0; m_trailMult=0.0;
  }
void CPsar::Configure(const double step, const double maximum, const int atrPeriod,
                      const double atrSLmult, const double tpRmult, const double trailMult)
  {
   m_step=step; m_max=maximum; m_atrPeriod=atrPeriod;
   m_atrSLmult=atrSLmult; m_tpRmult=tpRmult; m_trailMult=trailMult;
  }
bool CPsar::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol=symbol; m_ltf=ltf; m_htf=htf;
   m_ind.Init(symbol);
   m_hSAR=m_ind.SAR(ltf, m_step, m_max);
   m_hATR=m_ind.ATR(ltf, m_atrPeriod);
   bool ok=(m_hSAR!=INVALID_HANDLE && m_hATR!=INVALID_HANDLE);
   if(!ok) Print("PSAR Init: handle creation failed on ", symbol);
   return(ok);
  }
Signal CPsar::OnBar(const MarketContext &ctx)
  {
   Signal s; s.valid=false; s.direction=0; s.type=ORDER_TYPE_BUY;
   s.entry=0.0; s.sl=0.0; s.tp=0.0; s.expires_bars=0; s.comment="";
   double sar1,sar2,atr1;
   if(!m_ind.Read(m_hSAR,0,1,sar1)) return(s);
   if(!m_ind.Read(m_hSAR,0,2,sar2)) return(s);
   if(!m_ind.Read(m_hATR,0,1,atr1)) return(s);
   if(atr1<=0.0) return(s);
   double c1=iClose(m_symbol,m_ltf,1), c2=iClose(m_symbol,m_ltf,2);
   if(c1<=0.0 || c2<=0.0) return(s);
   bool bull=(sar2>c2 && sar1<c1);   // SAR flipped below price -> uptrend start
   bool bear=(sar2<c2 && sar1>c1);   // SAR flipped above price -> downtrend start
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
   s.comment="ParabolicSAR"; s.valid=true;
   return(s);
  }
double CPsar::TrailDistance(void)
  {
   if(m_trailMult<=0.0) return(0.0);
   double atr1; if(!m_ind.Read(m_hATR,0,1,atr1)) return(0.0);
   return(atr1*m_trailMult);
  }
#endif // AUTOEA_STRAT_PSAR_MQH
//+------------------------------------------------------------------+
