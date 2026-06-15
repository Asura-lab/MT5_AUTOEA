//+------------------------------------------------------------------+
//|  strategies/Ichimoku.mqh                                         |
//|  Ichimoku Tenkan/Kijun cross (trend). CLOSED-bar; ATR stop.      |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_ICHIMOKU_MQH
#define AUTOEA_STRAT_ICHIMOKU_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CIchi : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hICH, m_hATR;
   int               m_tenkan, m_kijun, m_senkou, m_atrPeriod;
   double            m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CIchi(void);
   void              Configure(const int tenkan, const int kijun, const int senkou, const int atrPeriod,
                               const double atrSLmult, const double tpRmult, const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("Ichimoku"); }
   virtual double    TrailDistance(void);
  };

CIchi::CIchi(void)
  {
   m_symbol=NULL; m_ltf=PERIOD_CURRENT; m_htf=PERIOD_CURRENT;
   m_hICH=INVALID_HANDLE; m_hATR=INVALID_HANDLE;
   m_tenkan=9; m_kijun=26; m_senkou=52; m_atrPeriod=14;
   m_atrSLmult=2.0; m_tpRmult=2.0; m_trailMult=0.0;
  }
void CIchi::Configure(const int tenkan, const int kijun, const int senkou, const int atrPeriod,
                      const double atrSLmult, const double tpRmult, const double trailMult)
  {
   m_tenkan=tenkan; m_kijun=kijun; m_senkou=senkou; m_atrPeriod=atrPeriod;
   m_atrSLmult=atrSLmult; m_tpRmult=tpRmult; m_trailMult=trailMult;
  }
bool CIchi::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol=symbol; m_ltf=ltf; m_htf=htf;
   m_ind.Init(symbol);
   m_hICH=m_ind.Ichimoku(ltf, m_tenkan, m_kijun, m_senkou);
   m_hATR=m_ind.ATR(ltf, m_atrPeriod);
   bool ok=(m_hICH!=INVALID_HANDLE && m_hATR!=INVALID_HANDLE);
   if(!ok) Print("Ichimoku Init: handle creation failed on ", symbol);
   return(ok);
  }
Signal CIchi::OnBar(const MarketContext &ctx)
  {
   Signal s; s.valid=false; s.direction=0; s.type=ORDER_TYPE_BUY;
   s.entry=0.0; s.sl=0.0; s.tp=0.0; s.expires_bars=0; s.comment="";
   double t1,t2,k1,k2,atr1;
   if(!m_ind.Read(m_hICH,0,1,t1)) return(s);   // Tenkan
   if(!m_ind.Read(m_hICH,0,2,t2)) return(s);
   if(!m_ind.Read(m_hICH,1,1,k1)) return(s);   // Kijun
   if(!m_ind.Read(m_hICH,1,2,k2)) return(s);
   if(!m_ind.Read(m_hATR,0,1,atr1)) return(s);
   if(atr1<=0.0) return(s);
   bool bull=(t2<=k2 && t1>k1);   // Tenkan crosses above Kijun
   bool bear=(t2>=k2 && t1<k1);   // Tenkan crosses below Kijun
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
   s.comment="Ichimoku"; s.valid=true;
   return(s);
  }
double CIchi::TrailDistance(void)
  {
   if(m_trailMult<=0.0) return(0.0);
   double atr1; if(!m_ind.Read(m_hATR,0,1,atr1)) return(0.0);
   return(atr1*m_trailMult);
  }
#endif // AUTOEA_STRAT_ICHIMOKU_MQH
//+------------------------------------------------------------------+
