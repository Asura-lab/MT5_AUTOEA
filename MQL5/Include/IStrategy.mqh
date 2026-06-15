//+------------------------------------------------------------------+
//|  IStrategy.mqh                                                    |
//|  Strategy-module interface: Signal, MarketContext, IStrategy.     |
//|  Every strategy module implements IStrategy so the core EA can    |
//|  select / combine strategies without changing.                   |
//+------------------------------------------------------------------+
#ifndef AUTOEA_ISTRATEGY_MQH
#define AUTOEA_ISTRATEGY_MQH

//+------------------------------------------------------------------+
//| Order intent produced by a strategy on a CLOSED bar.             |
//| sl MUST be > 0 (no stop-less positions allowed by the EA).       |
//+------------------------------------------------------------------+
struct Signal
  {
   bool              valid;        // signal produced this bar?
   int               direction;    // +1 = BUY, -1 = SELL, 0 = none
   ENUM_ORDER_TYPE   type;         // market / limit / stop
   double            entry;        // entry / limit price (0 = use market)
   double            sl;           // stop loss price (MUST be > 0)
   double            tp;           // take profit (0 = trailing-only)
   int               expires_bars; // pending-order lifetime in bars (0 = market)
   string            comment;      // log tag
  };

//+------------------------------------------------------------------+
//| Read-only snapshot handed to a strategy. CLOSED bars only        |
//| (shift >= 1) so there is no repaint / look-ahead.                |
//+------------------------------------------------------------------+
struct MarketContext
  {
   string            symbol;       // working symbol
   ENUM_TIMEFRAMES   ltf;          // lower (signal) timeframe
   ENUM_TIMEFRAMES   htf;          // higher timeframe (MTF)
   datetime          bar_time;     // open time of the last CLOSED bar (shift 1)
   int               shift;        // index of last closed bar (always 1)
  };

//+------------------------------------------------------------------+
//| Base interface every strategy module implements. Abstract:       |
//| instantiate only through a pointer to a concrete strategy.       |
//+------------------------------------------------------------------+
class IStrategy
  {
public:
                     IStrategy(void) {}
   virtual          ~IStrategy(void) {}

   //--- Prepare indicator handles / state for one symbol.
   virtual bool      Init(const string symbol,
                          const ENUM_TIMEFRAMES ltf,
                          const ENUM_TIMEFRAMES htf) = 0;

   //--- Release handles / resources (override when handles are held).
   virtual void      Deinit(void) {}

   //--- Produce a signal from CLOSED-bar context only (no look-ahead).
   virtual Signal    OnBar(const MarketContext &ctx) = 0;

   //--- Human-readable name for logging.
   virtual string    Name(void) const { return("IStrategy"); }

   //--- ATR/price trailing distance the EA should apply (0 = no trailing).
   virtual double    TrailDistance(void) { return(0.0); }
  };

#endif // AUTOEA_ISTRATEGY_MQH
//+------------------------------------------------------------------+
