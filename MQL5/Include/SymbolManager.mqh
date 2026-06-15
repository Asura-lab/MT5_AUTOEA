//+------------------------------------------------------------------+
//|  SymbolManager.mqh                                               |
//|  Broker symbol-name resolution (alias + suffix layer) + per-     |
//|  symbol contract info helpers. Broker nomenclature differs       |
//|  (XAUUSD vs GOLD vs GOLD#); resolve to the name that actually    |
//|  exists at the broker. This account (XM, server 5) uses GOLD#.   |
//+------------------------------------------------------------------+
#ifndef AUTOEA_SYMBOLMANAGER_MQH
#define AUTOEA_SYMBOLMANAGER_MQH

class CSymbolManager
  {
private:
   //--- Map a canonical name to a likely broker base alias ("" if none).
   string            Alias(const string canonical) const;
   //--- If the name exists, select it in Market Watch and return true.
   bool              TryUse(const string name);

public:
                     CSymbolManager(void) {}

   //--- Does the broker expose this exact symbol name?
   bool              Exists(const string name) const;
   //--- Resolve a canonical name to a real broker symbol (tries name, alias,
   //--- and the "#" suffix variants) and select it. Falls back to the input.
   string            Resolve(const string canonical);

   //--- Contract info helpers.
   double            MinLot(const string symbol)  const { return(SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN)); }
   double            MaxLot(const string symbol)  const { return(SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX)); }
   double            LotStep(const string symbol) const { return(SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP)); }
   int               Digits(const string symbol)  const { return((int)SymbolInfoInteger(symbol, SYMBOL_DIGITS)); }
   double            Point(const string symbol)   const { return(SymbolInfoDouble(symbol, SYMBOL_POINT)); }
  };

//+------------------------------------------------------------------+
//| Known canonical -> broker base aliases (extend as needed).       |
//+------------------------------------------------------------------+
string CSymbolManager::Alias(const string canonical) const
  {
   if(canonical == "XAUUSD") return("GOLD");
   if(canonical == "XAGUSD") return("SILVER");
   return("");
  }

//+------------------------------------------------------------------+
//| True if the broker has a symbol with this exact name.            |
//+------------------------------------------------------------------+
bool CSymbolManager::Exists(const string name) const
  {
   bool is_custom = false;
   return(SymbolExist(name, is_custom));
  }

//+------------------------------------------------------------------+
//| Select a symbol if it exists.                                    |
//+------------------------------------------------------------------+
bool CSymbolManager::TryUse(const string name)
  {
   if(name == "" || !Exists(name)) return(false);
   SymbolSelect(name, true);
   return(true);
  }

//+------------------------------------------------------------------+
//| Resolve to an existing broker name, trying suffix variants.      |
//+------------------------------------------------------------------+
string CSymbolManager::Resolve(const string canonical)
  {
   if(TryUse(canonical)) return(canonical);            // exact (e.g. EURUSD)
   string a = Alias(canonical);
   if(TryUse(a)) return(a);                            // alias (XAUUSD -> GOLD)
   string s = canonical + "#";
   if(TryUse(s)) return(s);                            // suffix (GOLD -> GOLD#)
   if(a != "") { s = a + "#"; if(TryUse(s)) return(s); } // alias+suffix (XAUUSD -> GOLD#)
   return(canonical);                                  // fallback (fails loudly later)
  }

#endif // AUTOEA_SYMBOLMANAGER_MQH
//+------------------------------------------------------------------+
