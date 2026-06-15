//+------------------------------------------------------------------+
//|  strategies/Ao.mqh                                              |
//|  Awesome Oscillator zero-line cross (momentum). CLOSED-bar;     |
//|  ATR stop.                                                      |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_AO_MQH
#define AUTOEA_STRAT_AO_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CAo : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hAO, m_hATR;
   int               m_atrPeriod;
   double            m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CAo(void);
   void              Configure(const int atrPeriod, const double atrSLmult,
                               const double tpRmult, const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("AwesomeOsc"); }
   virtual double    TrailDistance(void);
  };

CAo::CAo(void)
  {
   m_symbol=NULL; m_ltf=PERIOD_CURRENT; m_htf=PERIOD_CURRENT;
   m_hAO=INVALID_HANDLE; m_hATR=INVALID_HANDLE;
   m_atrPeriod=14; m_atrSLmult=2.0; m_tpRmult=2.0; m_trailMult=0.0;
  }
void CAo::Configure(const int atrPeriod, const double atrSLmult,
                    const double tpRmult, const double trailMult)
  {
   m_atrPeriod=atrPeriod; m_atrSLmult=atrSLmult; m_tpRmult=tpRmult; m_trailMult=trailMult;
  }
bool CAo::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol=symbol; m_ltf=ltf; m_htf=htf;
   m_ind.Init(symbol);
   m_hAO =m_ind.AO(ltf);
   m_hATR=m_ind.ATR(ltf, m_atrPeriod);
   bool ok=(m_hAO!=INVALID_HANDLE && m_hATR!=INVALID_HANDLE);
   if(!ok) Print("AO Init: handle creation failed on ", symbol);
   return(ok);
  }
Signal CAo::OnBar(const MarketContext &ctx)
  {
   Signal s; s.valid=false; s.direction=0; s.type=ORDER_TYPE_BUY;
   s.entry=0.0; s.sl=0.0; s.tp=0.0; s.expires_bars=0; s.comment="";
   double a1,a2,atr1;
   if(!m_ind.Read(m_hAO,0,1,a1)) return(s);
   if(!m_ind.Read(m_hAO,0,2,a2)) return(s);
   if(!m_ind.Read(m_hATR,0,1,atr1)) return(s);
   if(atr1<=0.0) return(s);
   bool bull=(a2<=0.0 && a1>0.0);   // AO crosses above zero
   bool bear=(a2>=0.0 && a1<0.0);   // AO crosses below zero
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
   s.comment="AwesomeOsc"; s.valid=true;
   return(s);
  }
double CAo::TrailDistance(void)
  {
   if(m_trailMult<=0.0) return(0.0);
   double atr1; if(!m_ind.Read(m_hATR,0,1,atr1)) return(0.0);
   return(atr1*m_trailMult);
  }
#endif // AUTOEA_STRAT_AO_MQH
//+------------------------------------------------------------------+
