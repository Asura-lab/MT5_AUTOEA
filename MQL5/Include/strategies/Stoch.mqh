//+------------------------------------------------------------------+
//|  strategies/Stoch.mqh                                            |
//|  Stochastic %K/%D cross from oversold/overbought (reversion).    |
//|  CLOSED-bar; ATR stop.                                           |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_STOCH_MQH
#define AUTOEA_STRAT_STOCH_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CStoch : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hStoch, m_hATR;
   int               m_k, m_d, m_slowing, m_atrPeriod;
   double            m_os, m_ob, m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CStoch(void);
   void              Configure(const int k, const int d, const int slowing, const double os, const double ob,
                               const int atrPeriod, const double atrSLmult, const double tpRmult, const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("Stochastic"); }
   virtual double    TrailDistance(void);
  };

CStoch::CStoch(void)
  {
   m_symbol=NULL; m_ltf=PERIOD_CURRENT; m_htf=PERIOD_CURRENT;
   m_hStoch=INVALID_HANDLE; m_hATR=INVALID_HANDLE;
   m_k=5; m_d=3; m_slowing=3; m_os=20.0; m_ob=80.0; m_atrPeriod=14;
   m_atrSLmult=2.0; m_tpRmult=2.0; m_trailMult=0.0;
  }
void CStoch::Configure(const int k, const int d, const int slowing, const double os, const double ob,
                       const int atrPeriod, const double atrSLmult, const double tpRmult, const double trailMult)
  {
   m_k=k; m_d=d; m_slowing=slowing; m_os=os; m_ob=ob; m_atrPeriod=atrPeriod;
   m_atrSLmult=atrSLmult; m_tpRmult=tpRmult; m_trailMult=trailMult;
  }
bool CStoch::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol=symbol; m_ltf=ltf; m_htf=htf;
   m_ind.Init(symbol);
   m_hStoch=m_ind.Stoch(ltf, m_k, m_d, m_slowing, MODE_SMA, STO_LOWHIGH);
   m_hATR  =m_ind.ATR(ltf, m_atrPeriod);
   bool ok=(m_hStoch!=INVALID_HANDLE && m_hATR!=INVALID_HANDLE);
   if(!ok) Print("Stochastic Init: handle creation failed on ", symbol);
   return(ok);
  }
Signal CStoch::OnBar(const MarketContext &ctx)
  {
   Signal s; s.valid=false; s.direction=0; s.type=ORDER_TYPE_BUY;
   s.entry=0.0; s.sl=0.0; s.tp=0.0; s.expires_bars=0; s.comment="";
   double k1,k2,d1,d2,atr1;
   if(!m_ind.Read(m_hStoch,0,1,k1)) return(s);
   if(!m_ind.Read(m_hStoch,0,2,k2)) return(s);
   if(!m_ind.Read(m_hStoch,1,1,d1)) return(s);
   if(!m_ind.Read(m_hStoch,1,2,d2)) return(s);
   if(!m_ind.Read(m_hATR,0,1,atr1)) return(s);
   if(atr1<=0.0) return(s);
   bool bull=(k2<=d2 && k1>d1 && d1<m_os);   // K crosses above D in oversold
   bool bear=(k2>=d2 && k1<d1 && d1>m_ob);   // K crosses below D in overbought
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
   s.comment="Stochastic"; s.valid=true;
   return(s);
  }
double CStoch::TrailDistance(void)
  {
   if(m_trailMult<=0.0) return(0.0);
   double atr1; if(!m_ind.Read(m_hATR,0,1,atr1)) return(0.0);
   return(atr1*m_trailMult);
  }
#endif // AUTOEA_STRAT_STOCH_MQH
//+------------------------------------------------------------------+
