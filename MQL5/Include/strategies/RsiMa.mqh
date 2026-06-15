//+------------------------------------------------------------------+
//|  strategies/RsiMa.mqh                                            |
//|  RSI momentum (cross of 50) filtered by an EMA trend. CLOSED-bar;|
//|  ATR stop.                                                       |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRAT_RSIMA_MQH
#define AUTOEA_STRAT_RSIMA_MQH

#include <AutoEA/IStrategy.mqh>
#include <AutoEA/Indicators.mqh>

class CRsiMa : public IStrategy
  {
private:
   CIndicators       m_ind;
   string            m_symbol;
   ENUM_TIMEFRAMES   m_ltf, m_htf;
   int               m_hRSI, m_hMA, m_hATR;
   int               m_rsiPeriod, m_maPeriod, m_atrPeriod;
   double            m_atrSLmult, m_tpRmult, m_trailMult;

public:
                     CRsiMa(void);
   void              Configure(const int rsiPeriod, const int maPeriod, const int atrPeriod,
                               const double atrSLmult, const double tpRmult, const double trailMult);
   virtual bool      Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   virtual void      Deinit(void) { m_ind.Deinit(); }
   virtual Signal    OnBar(const MarketContext &ctx);
   virtual string    Name(void) const { return("RsiMa"); }
   virtual double    TrailDistance(void);
  };

CRsiMa::CRsiMa(void)
  {
   m_symbol=NULL; m_ltf=PERIOD_CURRENT; m_htf=PERIOD_CURRENT;
   m_hRSI=INVALID_HANDLE; m_hMA=INVALID_HANDLE; m_hATR=INVALID_HANDLE;
   m_rsiPeriod=14; m_maPeriod=50; m_atrPeriod=14;
   m_atrSLmult=2.0; m_tpRmult=2.0; m_trailMult=0.0;
  }
void CRsiMa::Configure(const int rsiPeriod, const int maPeriod, const int atrPeriod,
                       const double atrSLmult, const double tpRmult, const double trailMult)
  {
   m_rsiPeriod=rsiPeriod; m_maPeriod=maPeriod; m_atrPeriod=atrPeriod;
   m_atrSLmult=atrSLmult; m_tpRmult=tpRmult; m_trailMult=trailMult;
  }
bool CRsiMa::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   m_symbol=symbol; m_ltf=ltf; m_htf=htf;
   m_ind.Init(symbol);
   m_hRSI=m_ind.RSI(ltf, m_rsiPeriod, PRICE_CLOSE);
   m_hMA =m_ind.MA(ltf, m_maPeriod, 0, MODE_EMA, PRICE_CLOSE);
   m_hATR=m_ind.ATR(ltf, m_atrPeriod);
   bool ok=(m_hRSI!=INVALID_HANDLE && m_hMA!=INVALID_HANDLE && m_hATR!=INVALID_HANDLE);
   if(!ok) Print("RsiMa Init: handle creation failed on ", symbol);
   return(ok);
  }
Signal CRsiMa::OnBar(const MarketContext &ctx)
  {
   Signal s; s.valid=false; s.direction=0; s.type=ORDER_TYPE_BUY;
   s.entry=0.0; s.sl=0.0; s.tp=0.0; s.expires_bars=0; s.comment="";
   double r1,r2,ma1,atr1;
   if(!m_ind.Read(m_hRSI,0,1,r1))  return(s);
   if(!m_ind.Read(m_hRSI,0,2,r2))  return(s);
   if(!m_ind.Read(m_hMA,0,1,ma1))  return(s);
   if(!m_ind.Read(m_hATR,0,1,atr1)) return(s);
   if(atr1<=0.0) return(s);
   double close1=iClose(m_symbol,m_ltf,1);
   if(close1<=0.0) return(s);
   bool bull=(r2<=50.0 && r1>50.0 && close1>ma1);   // RSI turns up, price above trend
   bool bear=(r2>=50.0 && r1<50.0 && close1<ma1);   // RSI turns down, price below trend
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
   s.comment="RsiMa"; s.valid=true;
   return(s);
  }
double CRsiMa::TrailDistance(void)
  {
   if(m_trailMult<=0.0) return(0.0);
   double atr1; if(!m_ind.Read(m_hATR,0,1,atr1)) return(0.0);
   return(atr1*m_trailMult);
  }
#endif // AUTOEA_STRAT_RSIMA_MQH
//+------------------------------------------------------------------+
