//+------------------------------------------------------------------+
//|  Indicators.mqh                                                  |
//|  Thin cache around indicator handles for one symbol. Create      |
//|  handles once (OnInit / strategy Init), read CLOSED-bar values    |
//|  with CopyBuffer, release everything on Deinit. Avoids per-tick   |
//|  iMA/iRSI/... calls (performance + correctness).                  |
//+------------------------------------------------------------------+
#ifndef AUTOEA_INDICATORS_MQH
#define AUTOEA_INDICATORS_MQH

class CIndicators
  {
private:
   string            m_symbol;       // working symbol
   int               m_handles[];    // handles owned by this instance

   //--- Remember a handle so Deinit() can release it; returns the handle.
   int               Keep(const int h);

public:
                     CIndicators(void) { m_symbol = NULL; }
                    ~CIndicators(void) {}

   //--- Bind to a symbol and clear the owned-handle list.
   void              Init(const string symbol);
   //--- Release all owned handles.
   void              Deinit(void);

   //--- Factory helpers: create + remember a handle (INVALID_HANDLE on failure).
   int               MA(const ENUM_TIMEFRAMES tf, const int period, const int ma_shift,
                        const ENUM_MA_METHOD method, const ENUM_APPLIED_PRICE price)
                       { return(Keep(iMA(m_symbol, tf, period, ma_shift, method, price))); }
   int               RSI(const ENUM_TIMEFRAMES tf, const int period, const ENUM_APPLIED_PRICE price)
                       { return(Keep(iRSI(m_symbol, tf, period, price))); }
   int               ATR(const ENUM_TIMEFRAMES tf, const int period)
                       { return(Keep(iATR(m_symbol, tf, period))); }
   int               Bands(const ENUM_TIMEFRAMES tf, const int period, const int bands_shift,
                           const double deviation, const ENUM_APPLIED_PRICE price)
                       { return(Keep(iBands(m_symbol, tf, period, bands_shift, deviation, price))); }
   int               MACD(const ENUM_TIMEFRAMES tf, const int fast, const int slow,
                          const int signal, const ENUM_APPLIED_PRICE price)
                       { return(Keep(iMACD(m_symbol, tf, fast, slow, signal, price))); }
   int               Stoch(const ENUM_TIMEFRAMES tf, const int kperiod, const int dperiod,
                           const int slowing, const ENUM_MA_METHOD method, const ENUM_STO_PRICE field)
                       { return(Keep(iStochastic(m_symbol, tf, kperiod, dperiod, slowing, method, field))); }
   int               CCI(const ENUM_TIMEFRAMES tf, const int period, const ENUM_APPLIED_PRICE price)
                       { return(Keep(iCCI(m_symbol, tf, period, price))); }
   //--- ADX: buf0=ADX main, buf1=+DI, buf2=-DI.
   int               ADX(const ENUM_TIMEFRAMES tf, const int period)
                       { return(Keep(iADX(m_symbol, tf, period))); }
   //--- Parabolic SAR: buf0=SAR price.
   int               SAR(const ENUM_TIMEFRAMES tf, const double step, const double maximum)
                       { return(Keep(iSAR(m_symbol, tf, step, maximum))); }
   //--- Williams %R: buf0 in [-100,0].
   int               WPR(const ENUM_TIMEFRAMES tf, const int period)
                       { return(Keep(iWPR(m_symbol, tf, period))); }
   //--- Momentum: buf0 oscillates around 100.
   int               Momentum(const ENUM_TIMEFRAMES tf, const int period, const ENUM_APPLIED_PRICE price)
                       { return(Keep(iMomentum(m_symbol, tf, period, price))); }
   //--- Awesome Oscillator: buf0 around 0.
   int               AO(const ENUM_TIMEFRAMES tf)
                       { return(Keep(iAO(m_symbol, tf))); }
   //--- DEMA / TEMA moving averages: buf0.
   int               DEMA(const ENUM_TIMEFRAMES tf, const int period, const int ma_shift, const ENUM_APPLIED_PRICE price)
                       { return(Keep(iDEMA(m_symbol, tf, period, ma_shift, price))); }
   int               TEMA(const ENUM_TIMEFRAMES tf, const int period, const int ma_shift, const ENUM_APPLIED_PRICE price)
                       { return(Keep(iTEMA(m_symbol, tf, period, ma_shift, price))); }
   //--- Envelopes: buf0=UPPER, buf1=LOWER.
   int               Envelopes(const ENUM_TIMEFRAMES tf, const int period, const int ma_shift,
                               const ENUM_MA_METHOD method, const ENUM_APPLIED_PRICE price, const double deviation)
                       { return(Keep(iEnvelopes(m_symbol, tf, period, ma_shift, method, price, deviation))); }
   //--- Ichimoku: buf0=Tenkan, buf1=Kijun, buf2=SpanA, buf3=SpanB, buf4=Chikou.
   int               Ichimoku(const ENUM_TIMEFRAMES tf, const int tenkan, const int kijun, const int senkou)
                       { return(Keep(iIchimoku(m_symbol, tf, tenkan, kijun, senkou))); }
   //--- DeMarker: buf0 in [0,1].
   int               DeMarker(const ENUM_TIMEFRAMES tf, const int period)
                       { return(Keep(iDeMarker(m_symbol, tf, period))); }
   //--- Force Index: buf0 around 0.
   int               Force(const ENUM_TIMEFRAMES tf, const int period, const ENUM_MA_METHOD method, const ENUM_APPLIED_VOLUME volume)
                       { return(Keep(iForce(m_symbol, tf, period, method, volume))); }
   //--- Relative Vigor Index: buf0=MAIN, buf1=SIGNAL.
   int               RVI(const ENUM_TIMEFRAMES tf, const int period)
                       { return(Keep(iRVI(m_symbol, tf, period))); }

   //--- Read one buffer value at a CLOSED-bar shift (>=1). false if not ready.
   bool              Read(const int handle, const int buffer, const int shift, double &out) const;
  };

//+------------------------------------------------------------------+
//| Store a created handle for later release.                        |
//+------------------------------------------------------------------+
int CIndicators::Keep(const int h)
  {
   if(h != INVALID_HANDLE)
     {
      int n = ArraySize(m_handles);
      ArrayResize(m_handles, n + 1);
      m_handles[n] = h;
     }
   return(h);
  }

//+------------------------------------------------------------------+
//| Bind to a symbol; reset the owned-handle list.                   |
//+------------------------------------------------------------------+
void CIndicators::Init(const string symbol)
  {
   m_symbol = symbol;
   ArrayResize(m_handles, 0);
  }

//+------------------------------------------------------------------+
//| Release every handle this instance created.                     |
//+------------------------------------------------------------------+
void CIndicators::Deinit(void)
  {
   for(int i = ArraySize(m_handles) - 1; i >= 0; i--)
      if(m_handles[i] != INVALID_HANDLE)
         IndicatorRelease(m_handles[i]);
   ArrayResize(m_handles, 0);
  }

//+------------------------------------------------------------------+
//| Copy a single indicator value at the given (closed-bar) shift.   |
//+------------------------------------------------------------------+
bool CIndicators::Read(const int handle, const int buffer, const int shift, double &out) const
  {
   if(handle == INVALID_HANDLE) return(false);
   double tmp[];
   if(CopyBuffer(handle, buffer, shift, 1, tmp) != 1) return(false);
   out = tmp[0];
   return(true);
  }

#endif // AUTOEA_INDICATORS_MQH
//+------------------------------------------------------------------+
