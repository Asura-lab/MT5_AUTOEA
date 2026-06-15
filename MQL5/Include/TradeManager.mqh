//+------------------------------------------------------------------+
//|  TradeManager.mqh                                                |
//|  CTrade wrapper: market + pending sends, trailing, retry on      |
//|  transient errors. Refuses stop-less orders (defense in depth).  |
//+------------------------------------------------------------------+
#ifndef AUTOEA_TRADEMANAGER_MQH
#define AUTOEA_TRADEMANAGER_MQH

#include <Trade/Trade.mqh>
#include <AutoEA/IStrategy.mqh>

class CTradeManager
  {
private:
   CTrade            m_trade;          // underlying order interface
   ulong             m_magic;          // this EA's magic
   int               m_retries;        // attempts on transient errors
   int               m_retry_sleep_ms; // pause between attempts (no-op in tester)

   //--- Is a trade-server retcode worth retrying?
   bool              IsRetryable(const uint rc) const;
   //--- Print a failed send with its retcode description.
   void              LogFail(const string symbol, const string what, const uint rc);

public:
                     CTradeManager(void) { m_magic = 0; m_retries = 3; m_retry_sleep_ms = 200; }

   //--- Configure magic + slippage; default fill mode.
   void              Init(const ulong magic, const ulong deviation_points = 10, const int retries = 3);
   //--- Set the fill mode appropriate for a symbol (call after Init).
   void              SetFillingForSymbol(const string symbol) { m_trade.SetTypeFillingBySymbol(symbol); }

   //--- Open a market position (direction +1 BUY / -1 SELL). Requires sl > 0.
   bool              OpenMarket(const string symbol, const int direction, const double lots,
                                const double sl, const double tp, const string comment);
   //--- Place a pending order (LIMIT/STOP). Requires sl > 0 and price > 0.
   bool              PlacePending(const string symbol, const ENUM_ORDER_TYPE type, const double lots,
                                  const double price, const double sl, const double tp,
                                  const datetime expiration, const string comment);
   //--- Dispatch a Signal to the right order type. Computes pending expiration.
   bool              ExecuteSignal(const Signal &s, const double lots, const string symbol,
                                   const ENUM_TIMEFRAMES tf);
   //--- Trail open positions of this EA on a symbol by a price distance.
   void              TrailStops(const string symbol, const double trail_distance, const double min_step);
   //--- Delete this EA's pending orders on a symbol (e.g. superseded signal).
   void              CancelPendings(const string symbol);
  };

//+------------------------------------------------------------------+
//| Configure the underlying CTrade.                                 |
//+------------------------------------------------------------------+
void CTradeManager::Init(const ulong magic, const ulong deviation_points, const int retries)
  {
   m_magic   = magic;
   m_retries = (retries > 0 ? retries : 1);
   m_trade.SetExpertMagicNumber(magic);
   m_trade.SetDeviationInPoints(deviation_points);
   m_trade.SetAsyncMode(false);
  }

//+------------------------------------------------------------------+
//| Transient retcodes that justify a retry.                         |
//+------------------------------------------------------------------+
bool CTradeManager::IsRetryable(const uint rc) const
  {
   switch(rc)
     {
      case TRADE_RETCODE_REQUOTE:
      case TRADE_RETCODE_PRICE_CHANGED:
      case TRADE_RETCODE_PRICE_OFF:
      case TRADE_RETCODE_REJECT:
      case TRADE_RETCODE_TIMEOUT:
      case TRADE_RETCODE_TOO_MANY_REQUESTS:
         return(true);
     }
   return(false);
  }

//+------------------------------------------------------------------+
//| Log a failed send.                                               |
//+------------------------------------------------------------------+
void CTradeManager::LogFail(const string symbol, const string what, const uint rc)
  {
   PrintFormat("AutoEA trade FAIL: %s %s rc=%u (%s)", symbol, what, rc, m_trade.ResultRetcodeDescription());
  }

//+------------------------------------------------------------------+
//| Market order with retry. Refuses sl <= 0.                        |
//+------------------------------------------------------------------+
bool CTradeManager::OpenMarket(const string symbol, const int direction, const double lots,
                               const double sl, const double tp, const string comment)
  {
   if(lots <= 0.0) return(false);
   if(sl <= 0.0) { Print("AutoEA: refused stop-less market order on ", symbol); return(false); }
   for(int a = 0; a < m_retries; a++)
     {
      bool ok = (direction > 0) ? m_trade.Buy(lots, symbol, 0.0, sl, tp, comment)
                                : m_trade.Sell(lots, symbol, 0.0, sl, tp, comment);
      if(ok) return(true);
      uint rc = m_trade.ResultRetcode();
      if(!IsRetryable(rc)) { LogFail(symbol, "market", rc); return(false); }
      Sleep(m_retry_sleep_ms);
     }
   LogFail(symbol, "market(retries)", m_trade.ResultRetcode());
   return(false);
  }

//+------------------------------------------------------------------+
//| Pending order with retry. Refuses sl <= 0 / price <= 0.          |
//+------------------------------------------------------------------+
bool CTradeManager::PlacePending(const string symbol, const ENUM_ORDER_TYPE type, const double lots,
                                 const double price, const double sl, const double tp,
                                 const datetime expiration, const string comment)
  {
   if(lots <= 0.0 || price <= 0.0) return(false);
   if(sl <= 0.0) { Print("AutoEA: refused stop-less pending order on ", symbol); return(false); }
   ENUM_ORDER_TYPE_TIME tt = (expiration > 0) ? ORDER_TIME_SPECIFIED : ORDER_TIME_GTC;
   for(int a = 0; a < m_retries; a++)
     {
      bool ok = false;
      switch(type)
        {
         case ORDER_TYPE_BUY_LIMIT:  ok = m_trade.BuyLimit(lots, price, symbol, sl, tp, tt, expiration, comment); break;
         case ORDER_TYPE_SELL_LIMIT: ok = m_trade.SellLimit(lots, price, symbol, sl, tp, tt, expiration, comment); break;
         case ORDER_TYPE_BUY_STOP:   ok = m_trade.BuyStop(lots, price, symbol, sl, tp, tt, expiration, comment); break;
         case ORDER_TYPE_SELL_STOP:  ok = m_trade.SellStop(lots, price, symbol, sl, tp, tt, expiration, comment); break;
         default: return(false);
        }
      if(ok) return(true);
      uint rc = m_trade.ResultRetcode();
      if(!IsRetryable(rc)) { LogFail(symbol, "pending", rc); return(false); }
      Sleep(m_retry_sleep_ms);
     }
   LogFail(symbol, "pending(retries)", m_trade.ResultRetcode());
   return(false);
  }

//+------------------------------------------------------------------+
//| Route a Signal to market / pending by its order type.            |
//+------------------------------------------------------------------+
bool CTradeManager::ExecuteSignal(const Signal &s, const double lots, const string symbol,
                                  const ENUM_TIMEFRAMES tf)
  {
   if(!s.valid || s.sl <= 0.0) return(false);
   datetime exp = 0;
   if(s.expires_bars > 0) exp = TimeCurrent() + (datetime)(s.expires_bars * PeriodSeconds(tf));
   switch(s.type)
     {
      case ORDER_TYPE_BUY:        return(OpenMarket(symbol, +1, lots, s.sl, s.tp, s.comment));
      case ORDER_TYPE_SELL:       return(OpenMarket(symbol, -1, lots, s.sl, s.tp, s.comment));
      case ORDER_TYPE_BUY_LIMIT:
      case ORDER_TYPE_SELL_LIMIT:
      case ORDER_TYPE_BUY_STOP:
      case ORDER_TYPE_SELL_STOP:  return(PlacePending(symbol, s.type, lots, s.entry, s.sl, s.tp, exp, s.comment));
      default:                    return(false);
     }
  }

//+------------------------------------------------------------------+
//| Trail stops toward price; only ever tighten (never loosen).      |
//+------------------------------------------------------------------+
void CTradeManager::TrailStops(const string symbol, const double trail_distance, const double min_step)
  {
   if(trail_distance <= 0.0) return;
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != m_magic) continue;
      long   ptype = PositionGetInteger(POSITION_TYPE);
      double sl    = PositionGetDouble(POSITION_SL);
      double tp    = PositionGetDouble(POSITION_TP);
      if(ptype == POSITION_TYPE_BUY)
        {
         double bid   = SymbolInfoDouble(symbol, SYMBOL_BID);
         double newSL = NormalizeDouble(bid - trail_distance, digits);
         if(newSL > sl + min_step && newSL < bid)
            m_trade.PositionModify(ticket, newSL, tp);
        }
      else if(ptype == POSITION_TYPE_SELL)
        {
         double ask   = SymbolInfoDouble(symbol, SYMBOL_ASK);
         double newSL = NormalizeDouble(ask + trail_distance, digits);
         if((sl == 0.0 || newSL < sl - min_step) && newSL > ask)
            m_trade.PositionModify(ticket, newSL, tp);
        }
     }
  }

//+------------------------------------------------------------------+
//| Delete this EA's pending orders on a symbol.                     |
//+------------------------------------------------------------------+
void CTradeManager::CancelPendings(const string symbol)
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != m_magic) continue;
      long ot = OrderGetInteger(ORDER_TYPE);
      if(ot == ORDER_TYPE_BUY_LIMIT || ot == ORDER_TYPE_SELL_LIMIT ||
         ot == ORDER_TYPE_BUY_STOP  || ot == ORDER_TYPE_SELL_STOP)
         m_trade.OrderDelete(ticket);
     }
  }

#endif // AUTOEA_TRADEMANAGER_MQH
//+------------------------------------------------------------------+
