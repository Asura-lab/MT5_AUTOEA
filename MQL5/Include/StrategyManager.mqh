//+------------------------------------------------------------------+
//|  StrategyManager.mqh                                             |
//|  Host N strategies under one risk umbrella and combine their     |
//|  closed-bar signals. Two modes:                                  |
//|    PORTFOLIO - each strategy trades independently (diversify);   |
//|    VOTE      - act only when >= minAgree strategies agree on a   |
//|               direction (consensus), widest stop is used.        |
//|  Owns its sub-strategies (deletes them on Deinit).               |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STRATEGYMANAGER_MQH
#define AUTOEA_STRATEGYMANAGER_MQH

#include <AutoEA/IStrategy.mqh>

enum ENUM_COMBINE
  {
   COMBINE_PORTFOLIO = 0,   // each sub-strategy trades independently
   COMBINE_VOTE      = 1    // trade only on >= minAgree consensus
  };

class CStrategyManager
  {
private:
   IStrategy        *m_strats[];   // owned sub-strategies
   ENUM_COMBINE      m_mode;
   int               m_minAgree;

public:
                     CStrategyManager(void) { m_mode = COMBINE_PORTFOLIO; m_minAgree = 2; }
                    ~CStrategyManager(void) { Clear(); }

   void              Configure(const ENUM_COMBINE mode, const int minAgree)
                       { m_mode = mode; m_minAgree = (minAgree > 0 ? minAgree : 1); }
   void              Add(IStrategy *s);
   int               Count(void) const { return(ArraySize(m_strats)); }

   bool              Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf);
   void              Deinit(void);          // deinit + delete all
   void              Clear(void);           // delete all (frees memory)

   //--- widest trailing distance any sub-strategy requests (0 = off)
   double            MaxTrailDistance(void);
   //--- fill signals[] with the trade intents to act on this bar; returns count
   int               Evaluate(const MarketContext &ctx, Signal &signals[]);
  };

//+------------------------------------------------------------------+
//| Take ownership of a strategy pointer.                            |
//+------------------------------------------------------------------+
void CStrategyManager::Add(IStrategy *s)
  {
   if(s == NULL) return;
   int n = ArraySize(m_strats);
   ArrayResize(m_strats, n + 1);
   m_strats[n] = s;
  }

//+------------------------------------------------------------------+
//| Init all sub-strategies. False if none or any fails.             |
//+------------------------------------------------------------------+
bool CStrategyManager::Init(const string symbol, const ENUM_TIMEFRAMES ltf, const ENUM_TIMEFRAMES htf)
  {
   if(Count() == 0) return(false);
   bool ok = true;
   for(int i = 0; i < Count(); i++)
      if(!m_strats[i].Init(symbol, ltf, htf))
         ok = false;
   return(ok);
  }

//+------------------------------------------------------------------+
//| Deinit handles then free the sub-strategies.                     |
//+------------------------------------------------------------------+
void CStrategyManager::Deinit(void)
  {
   for(int i = 0; i < Count(); i++)
      if(m_strats[i] != NULL)
         m_strats[i].Deinit();
   Clear();
  }

//+------------------------------------------------------------------+
//| Delete all owned strategy objects.                              |
//+------------------------------------------------------------------+
void CStrategyManager::Clear(void)
  {
   for(int i = 0; i < ArraySize(m_strats); i++)
      if(m_strats[i] != NULL)
        {
         delete m_strats[i];
         m_strats[i] = NULL;
        }
   ArrayResize(m_strats, 0);
  }

//+------------------------------------------------------------------+
//| Widest trailing distance requested by any sub-strategy.          |
//+------------------------------------------------------------------+
double CStrategyManager::MaxTrailDistance(void)
  {
   double m = 0.0;
   for(int i = 0; i < Count(); i++)
     {
      double d = m_strats[i].TrailDistance();
      if(d > m) m = d;
     }
   return(m);
  }

//+------------------------------------------------------------------+
//| Combine sub-strategy signals into the intents to act on.         |
//+------------------------------------------------------------------+
int CStrategyManager::Evaluate(const MarketContext &ctx, Signal &signals[])
  {
   ArrayResize(signals, 0);
   int n = Count();
   if(n == 0) return(0);

   Signal subs[];
   ArrayResize(subs, n);
   for(int i = 0; i < n; i++)
      subs[i] = m_strats[i].OnBar(ctx);

   if(m_mode == COMBINE_PORTFOLIO)
     {
      for(int i = 0; i < n; i++)
         if(subs[i].valid && subs[i].sl > 0.0)
           {
            int k = ArraySize(signals);
            ArrayResize(signals, k + 1);
            signals[k] = subs[i];
           }
      return(ArraySize(signals));
     }

   //--- VOTE: count agreeing directions
   int buyVotes = 0, sellVotes = 0;
   for(int i = 0; i < n; i++)
     {
      if(!subs[i].valid) continue;
      if(subs[i].direction > 0)      buyVotes++;
      else if(subs[i].direction < 0) sellVotes++;
     }
   int dir = 0;
   if(buyVotes >= m_minAgree && buyVotes >= sellVotes)       dir = +1;
   else if(sellVotes >= m_minAgree && sellVotes > buyVotes)  dir = -1;
   if(dir == 0) return(0);

   //--- among agreeing signals use the one with the WIDEST stop (most conservative)
   int    best = -1;
   double bestDist = -1.0;
   for(int i = 0; i < n; i++)
     {
      if(!subs[i].valid || subs[i].direction != dir || subs[i].sl <= 0.0) continue;
      double d = MathAbs(subs[i].entry - subs[i].sl);
      if(d > bestDist) { bestDist = d; best = i; }
     }
   if(best < 0) return(0);

   Signal c = subs[best];
   c.comment = "Ensemble";
   ArrayResize(signals, 1);
   signals[0] = c;
   return(1);
  }

#endif // AUTOEA_STRATEGYMANAGER_MQH
//+------------------------------------------------------------------+
