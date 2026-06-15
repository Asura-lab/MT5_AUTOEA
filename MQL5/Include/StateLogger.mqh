//+------------------------------------------------------------------+
//|  StateLogger.mqh                                                 |
//|  Per-bar equity curve -> Common\Files\autoea_equity.csv (fresh   |
//|  each run, for offline charting) + trades -> local sandbox CSV.  |
//|  Disabled during optimization (avoids disk churn).               |
//+------------------------------------------------------------------+
#ifndef AUTOEA_STATELOGGER_MQH
#define AUTOEA_STATELOGGER_MQH

class CStateLogger
  {
private:
   int               m_eq;       // equity-curve handle (Common\Files, fresh per run)
   int               m_tr;       // trades handle (local sandbox, append)
   double            m_peakEq;   // running peak equity (for drawdown %)

   //--- Open a CSV for append; write the header if the file is new.
   int               OpenAppend(const string path, const string header);

public:
                     CStateLogger(void) { m_eq = INVALID_HANDLE; m_tr = INVALID_HANDLE; m_peakEq = 0.0; }

   void              Init(const string dir);
   void              Deinit(void);
   void              LogEquity(void);
   void              LogTrade(const string symbol, const string type, const double volume,
                              const double price, const double sl, const double tp,
                              const double profit, const string comment);
  };

//+------------------------------------------------------------------+
//| Open a CSV in append mode, writing a header for new files.       |
//+------------------------------------------------------------------+
int CStateLogger::OpenAppend(const string path, const string header)
  {
   bool isNew = !FileIsExist(path);
   int h = FileOpen(path, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI, ',');
   if(h == INVALID_HANDLE) { PrintFormat("AutoEA logger: cannot open %s (err=%d)", path, GetLastError()); return(INVALID_HANDLE); }
   FileSeek(h, 0, SEEK_END);
   if(isNew || FileSize(h) == 0) FileWrite(h, header);
   return(h);
  }

//+------------------------------------------------------------------+
//| Open logs. Equity curve goes to the COMMON folder, fresh each    |
//| run, so the offline charting tools can find it. No-op in opt.    |
//+------------------------------------------------------------------+
void CStateLogger::Init(const string dir)
  {
   if(MQLInfoInteger(MQL_OPTIMIZATION))
      return;   // keep handles INVALID_HANDLE -> logging is a no-op
   m_peakEq = 0.0;
   m_eq = FileOpen("autoea_equity.csv", FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_COMMON, ',');
   if(m_eq != INVALID_HANDLE)
      FileWrite(m_eq, "time", "balance", "equity", "dd_pct");
   else
      PrintFormat("AutoEA logger: cannot open autoea_equity.csv (err=%d)", GetLastError());
   m_tr = OpenAppend(dir + "\\trades.csv", "time,symbol,type,volume,price,sl,tp,profit,comment");
  }

//+------------------------------------------------------------------+
//| Close any open handles.                                          |
//+------------------------------------------------------------------+
void CStateLogger::Deinit(void)
  {
   if(m_eq != INVALID_HANDLE) { FileFlush(m_eq); FileClose(m_eq); m_eq = INVALID_HANDLE; }
   if(m_tr != INVALID_HANDLE) { FileClose(m_tr); m_tr = INVALID_HANDLE; }
  }

//+------------------------------------------------------------------+
//| Append one equity-curve point: time, balance, equity, drawdown%. |
//+------------------------------------------------------------------+
void CStateLogger::LogEquity(void)
  {
   if(m_eq == INVALID_HANDLE) return;
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq > m_peakEq) m_peakEq = eq;                       // running peak
   double dd = (m_peakEq > 0.0) ? (m_peakEq - eq) / m_peakEq * 100.0 : 0.0;
   if(dd < 0.0) dd = 0.0;
   FileWrite(m_eq,
             TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES),
             DoubleToString(bal, 2), DoubleToString(eq, 2), DoubleToString(dd, 2));
  }

//+------------------------------------------------------------------+
//| Append one trade row (local sandbox).                            |
//+------------------------------------------------------------------+
void CStateLogger::LogTrade(const string symbol, const string type, const double volume,
                            const double price, const double sl, const double tp,
                            const double profit, const string comment)
  {
   if(m_tr == INVALID_HANDLE) return;
   FileWrite(m_tr, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), symbol, type,
             DoubleToString(volume, 2), DoubleToString(price, _Digits), DoubleToString(sl, _Digits),
             DoubleToString(tp, _Digits), DoubleToString(profit, 2), comment);
   FileFlush(m_tr);
  }

#endif // AUTOEA_STATELOGGER_MQH
//+------------------------------------------------------------------+
