//+------------------------------------------------------------------+
//|  strategies/Envelopes.mqh                                       |
//|  MA Envelopes band re-entry (reversion). CLOSED-bar; ATR stop.  |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_ENVELOPES_MQH
#define AUTOEA_STRAT_ENVELOPES_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CEnv : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hENV, m_hATR;
   int               m_maPeriod, m_atrPeriod;
   double            m_deviation, m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CEnv(void);
   void              Configure(const int maPeriod, const double deviation, const int atrPeriod,
                               const double atrSLmult, const double tpRmult, const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("Envelopes"); }
   virtual double    TrailDistance(void);
  };

CEnv::CEnv(void)
  {
   m_symbol=NULL; m_ltf=PERIOD_CURRENT; m_htf=PERIOD_CURRENT;
   m_hENV=INVALID_HANDLE; m_hATR=INVALID_HANDLE;
   m_maPeriod=20; m_deviation=0.5; m_atrPeriod=14;
   m_atrSLmult=2.0; m_tpRmult=2.0; m_trailMult=0.0;
  }
void CEnv::Configure(const int maPeriod, const double deviation, const int atrPeriod,
                     const double atrSLmult, const double tpRmult, const double trailMult)
  {
   m_maPeriod=maPeriod; m_deviation=deviation; m_atrPeriod=atrPeriod;
   m_atrSLmult=atrSLmult; m_tpRmult=tpRmult; m_trailMult=trailMult;
  }
bool CEnv::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol=symbol; m_ltf=ltf; m_htf=htf;
   m_ind.Init(symbol);
   m_hENV=m_ind.Envelopes(ltf, m_maPeriod, 0, MODE_SMA, PRICE_CLOSE, m_deviation);
   m_hATR=m_ind.ATR(ltf, m_atrPeriod);
   bool ok=(m_hENV!=INVALID_HANDLE && m_hATR!=INVALID_HANDLE);
   if(!ok) Print("Envelopes Init: handle creation failed on ", symbol);
   return(ok);
  }
Signal CEnv::OnBar(const MarketContext &ctx)
  {
   Signal s; s.valid=false; s.direction=0; s.type=ORDER_TYPE_BUY;
   s.entry=0.0; s.sl=0.0; s.tp=0.0; s.expires_bars=0; s.comment="";
   double up1,up2,lo1,lo2,atr1;
   if(!m_ind.Read(m_hENV,0,1,up1)) return(s);   // upper band
   if(!m_ind.Read(m_hENV,0,2,up2)) return(s);
   if(!m_ind.Read(m_hENV,1,1,lo1)) return(s);   // lower band
   if(!m_ind.Read(m_hENV,1,2,lo2)) return(s);
   if(!m_ind.Read(m_hATR,0,1,atr1)) return(s);
   if(atr1<=0.0) return(s);
   double c1=iClose(m_symbol,m_ltf,1), c2=iClose(m_symbol,m_ltf,2);
   if(c1<=0.0 || c2<=0.0) return(s);
   bool bull=(c2<lo2 && c1>lo1);   // price re-enters from below lower band
   bool bear=(c2>up2 && c1<up1);   // price re-enters from above upper band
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
   s.comment="Envelopes"; s.valid=true;
   return(s);
  }
double CEnv::TrailDistance(void)
  {
   if(m_trailMult<=0.0) return(0.0);
   double atr1; if(!m_ind.Read(m_hATR,0,1,atr1)) return(0.0);
   return(atr1*m_trailMult);
  }
#endif // AUTOEA_STRAT_ENVELOPES_MQH
//+------------------------------------------------------------------+
