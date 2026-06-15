//+------------------------------------------------------------------+
//|  strategies/Dem.mqh                                             |
//|  DeMarker crossing out of OB/OS (reversion). CLOSED-bar;        |
//|  ATR stop. DeMarker is in [0, 1].                               |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_DEM_MQH
#define AUTOEA_STRAT_DEM_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CDem : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hDEM, m_hATR;
   int               m_demPeriod, m_atrPeriod;
   double            m_osLevel, m_obLevel, m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CDem(void);
   void              Configure(const int demPeriod, const double osLevel, const double obLevel,
                               const int atrPeriod, const double atrSLmult, const double tpRmult,
                               const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("DeMarker"); }
   virtual double    TrailDistance(void);
  };

CDem::CDem(void)
  {
   m_symbol=NULL; m_ltf=PERIOD_CURRENT; m_htf=PERIOD_CURRENT;
   m_hDEM=INVALID_HANDLE; m_hATR=INVALID_HANDLE;
   m_demPeriod=14; m_osLevel=0.3; m_obLevel=0.7; m_atrPeriod=14;
   m_atrSLmult=2.0; m_tpRmult=2.0; m_trailMult=0.0;
  }
void CDem::Configure(const int demPeriod, const double osLevel, const double obLevel,
                     const int atrPeriod, const double atrSLmult, const double tpRmult,
                     const double trailMult)
  {
   m_demPeriod=demPeriod; m_osLevel=osLevel; m_obLevel=obLevel; m_atrPeriod=atrPeriod;
   m_atrSLmult=atrSLmult; m_tpRmult=tpRmult; m_trailMult=trailMult;
  }
bool CDem::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol=symbol; m_ltf=ltf; m_htf=htf;
   m_ind.Init(symbol);
   m_hDEM=m_ind.DeMarker(ltf, m_demPeriod);
   m_hATR=m_ind.ATR(ltf, m_atrPeriod);
   bool ok=(m_hDEM!=INVALID_HANDLE && m_hATR!=INVALID_HANDLE);
   if(!ok) Print("DeMarker Init: handle creation failed on ", symbol);
   return(ok);
  }
Signal CDem::OnBar(const MarketContext &ctx)
  {
   Signal s; s.valid=false; s.direction=0; s.type=ORDER_TYPE_BUY;
   s.entry=0.0; s.sl=0.0; s.tp=0.0; s.expires_bars=0; s.comment="";
   double d1,d2,atr1;
   if(!m_ind.Read(m_hDEM,0,1,d1)) return(s);
   if(!m_ind.Read(m_hDEM,0,2,d2)) return(s);
   if(!m_ind.Read(m_hATR,0,1,atr1)) return(s);
   if(atr1<=0.0) return(s);
   bool bull=(d2<=m_osLevel && d1>m_osLevel);   // crosses up out of oversold
   bool bear=(d2>=m_obLevel && d1<m_obLevel);   // crosses down out of overbought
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
   s.comment="DeMarker"; s.valid=true;
   return(s);
  }
double CDem::TrailDistance(void)
  {
   if(m_trailMult<=0.0) return(0.0);
   double atr1; if(!m_ind.Read(m_hATR,0,1,atr1)) return(0.0);
   return(atr1*m_trailMult);
  }
#endif // AUTOEA_STRAT_DEM_MQH
//+------------------------------------------------------------------+
