//+------------------------------------------------------------------+
//|  strategies/Wpr.mqh                                             |
//|  Williams %R crossing out of OB/OS (reversion). CLOSED-bar;     |
//|  ATR stop. %R is in [-100, 0].                                  |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_WPR_MQH
#define AUTOEA_STRAT_WPR_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CWpr : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hWPR, m_hATR;
   int               m_wprPeriod, m_atrPeriod;
   double            m_osLevel, m_obLevel, m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CWpr(void);
   void              Configure(const int wprPeriod, const double osLevel, const double obLevel,
                               const int atrPeriod, const double atrSLmult, const double tpRmult,
                               const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("WilliamsR"); }
   virtual double    TrailDistance(void);
  };

CWpr::CWpr(void)
  {
   m_symbol=NULL; m_ltf=PERIOD_CURRENT; m_htf=PERIOD_CURRENT;
   m_hWPR=INVALID_HANDLE; m_hATR=INVALID_HANDLE;
   m_wprPeriod=14; m_osLevel=-80.0; m_obLevel=-20.0; m_atrPeriod=14;
   m_atrSLmult=2.0; m_tpRmult=2.0; m_trailMult=0.0;
  }
void CWpr::Configure(const int wprPeriod, const double osLevel, const double obLevel,
                     const int atrPeriod, const double atrSLmult, const double tpRmult,
                     const double trailMult)
  {
   m_wprPeriod=wprPeriod; m_osLevel=osLevel; m_obLevel=obLevel; m_atrPeriod=atrPeriod;
   m_atrSLmult=atrSLmult; m_tpRmult=tpRmult; m_trailMult=trailMult;
  }
bool CWpr::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol=symbol; m_ltf=ltf; m_htf=htf;
   m_ind.Init(symbol);
   m_hWPR=m_ind.WPR(ltf, m_wprPeriod);
   m_hATR=m_ind.ATR(ltf, m_atrPeriod);
   bool ok=(m_hWPR!=INVALID_HANDLE && m_hATR!=INVALID_HANDLE);
   if(!ok) Print("WPR Init: handle creation failed on ", symbol);
   return(ok);
  }
Signal CWpr::OnBar(const MarketContext &ctx)
  {
   Signal s; s.valid=false; s.direction=0; s.type=ORDER_TYPE_BUY;
   s.entry=0.0; s.sl=0.0; s.tp=0.0; s.expires_bars=0; s.comment="";
   double w1,w2,atr1;
   if(!m_ind.Read(m_hWPR,0,1,w1)) return(s);
   if(!m_ind.Read(m_hWPR,0,2,w2)) return(s);
   if(!m_ind.Read(m_hATR,0,1,atr1)) return(s);
   if(atr1<=0.0) return(s);
   bool bull=(w2<=m_osLevel && w1>m_osLevel);   // %R crosses up out of oversold
   bool bear=(w2>=m_obLevel && w1<m_obLevel);   // %R crosses down out of overbought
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
   s.comment="WilliamsR"; s.valid=true;
   return(s);
  }
double CWpr::TrailDistance(void)
  {
   if(m_trailMult<=0.0) return(0.0);
   double atr1; if(!m_ind.Read(m_hATR,0,1,atr1)) return(0.0);
   return(atr1*m_trailMult);
  }
#endif // AUTOEA_STRAT_WPR_MQH
//+------------------------------------------------------------------+
