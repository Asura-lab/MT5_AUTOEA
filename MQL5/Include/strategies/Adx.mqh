//+------------------------------------------------------------------+
//|  strategies/Adx.mqh                                              |
//|  ADX / DMI: +DI/-DI cross with ADX strength filter (trend).      |
//|  CLOSED-bar; ATR stop.                                           |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_ADX_MQH
#define AUTOEA_STRAT_ADX_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CAdx : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hADX, m_hATR;
   int               m_adxPeriod, m_atrPeriod;
   double            m_adxThresh, m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CAdx(void);
   void              Configure(const int adxPeriod, const double adxThresh, const int atrPeriod,
                               const double atrSLmult, const double tpRmult, const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("ADX"); }
   virtual double    TrailDistance(void);
  };

CAdx::CAdx(void)
  {
   m_symbol=NULL; m_ltf=PERIOD_CURRENT; m_htf=PERIOD_CURRENT;
   m_hADX=INVALID_HANDLE; m_hATR=INVALID_HANDLE;
   m_adxPeriod=14; m_adxThresh=25.0; m_atrPeriod=14;
   m_atrSLmult=2.0; m_tpRmult=2.0; m_trailMult=0.0;
  }
void CAdx::Configure(const int adxPeriod, const double adxThresh, const int atrPeriod,
                     const double atrSLmult, const double tpRmult, const double trailMult)
  {
   m_adxPeriod=adxPeriod; m_adxThresh=adxThresh; m_atrPeriod=atrPeriod;
   m_atrSLmult=atrSLmult; m_tpRmult=tpRmult; m_trailMult=trailMult;
  }
bool CAdx::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol=symbol; m_ltf=ltf; m_htf=htf;
   m_ind.Init(symbol);
   m_hADX=m_ind.ADX(ltf, m_adxPeriod);
   m_hATR=m_ind.ATR(ltf, m_atrPeriod);
   bool ok=(m_hADX!=INVALID_HANDLE && m_hATR!=INVALID_HANDLE);
   if(!ok) Print("ADX Init: handle creation failed on ", symbol);
   return(ok);
  }
Signal CAdx::OnBar(const MarketContext &ctx)
  {
   Signal s; s.valid=false; s.direction=0; s.type=ORDER_TYPE_BUY;
   s.entry=0.0; s.sl=0.0; s.tp=0.0; s.expires_bars=0; s.comment="";
   double adx1,pdi1,pdi2,mdi1,mdi2,atr1;
   if(!m_ind.Read(m_hADX,0,1,adx1)) return(s);
   if(!m_ind.Read(m_hADX,1,1,pdi1)) return(s);
   if(!m_ind.Read(m_hADX,1,2,pdi2)) return(s);
   if(!m_ind.Read(m_hADX,2,1,mdi1)) return(s);
   if(!m_ind.Read(m_hADX,2,2,mdi2)) return(s);
   if(!m_ind.Read(m_hATR,0,1,atr1)) return(s);
   if(atr1<=0.0) return(s);
   bool bull=(pdi2<=mdi2 && pdi1>mdi1 && adx1>=m_adxThresh);   // +DI crosses above -DI, trend strong
   bool bear=(pdi2>=mdi2 && pdi1<mdi1 && adx1>=m_adxThresh);   // -DI crosses above +DI, trend strong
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
   s.comment="ADX"; s.valid=true;
   return(s);
  }
double CAdx::TrailDistance(void)
  {
   if(m_trailMult<=0.0) return(0.0);
   double atr1; if(!m_ind.Read(m_hATR,0,1,atr1)) return(0.0);
   return(atr1*m_trailMult);
  }
#endif // AUTOEA_STRAT_ADX_MQH
//+------------------------------------------------------------------+
