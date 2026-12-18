#property strict
#property script_show_inputs
#property version   "1.000"
#property description "PULSE75 reproducible OHLC history exporter"

input string InpSymbol = "";                 // Empty uses the chart symbol
input int    InpRequestedBars = 5000;         // Per timeframe; maximum 100000
input int    InpRetryCount = 3;
input int    InpRetryDelayMs = 500;
input bool   InpIncludeCurrentBar = false;    // False exports closed candles only

#define MAX_REQUESTED_BARS 100000
#define TIMEFRAME_COUNT 6
#define OUTPUT_DIRECTORY "PULSE75\\exports"

struct ExportStats
  {
   string timeframe;
   int requested,returned,exported,duplicates,ordering_violations,invalid_ohlc,candidate_gaps;
   datetime first_time,last_time;
   bool synchronized;
   string status,warnings;
  };

string ServerTimeString(const datetime value)
  {
   if(value<=0) return "";
   return TimeToString(value,TIME_DATE|TIME_SECONDS);
  }

string SafeFilePart(string value)
  {
   StringReplace(value," ","_");
   StringReplace(value,"/","_");
   StringReplace(value,"\\","_");
   StringReplace(value,":","_");
   return value;
  }

void AddWarning(ExportStats &stats,const string warning)
  {
   if(stats.warnings!="") stats.warnings+=" | ";
   stats.warnings+=warning;
  }

bool ValidRate(const MqlRates &rate)
  {
   if(rate.time<=0 || !MathIsValidNumber(rate.open) || !MathIsValidNumber(rate.high) ||
      !MathIsValidNumber(rate.low) || !MathIsValidNumber(rate.close)) return false;
   if(rate.open<=0 || rate.high<=0 || rate.low<=0 || rate.close<=0) return false;
   if(rate.high<rate.open || rate.high<rate.close || rate.low>rate.open ||
      rate.low>rate.close || rate.high<rate.low) return false;
   if(rate.tick_volume<0 || rate.spread<0 || rate.real_volume<0) return false;
   return true;
  }

bool EnsureFolder(const string folder)
  {
   ResetLastError();
   if(FolderCreate(folder)) return true;
   int error=GetLastError();
   if(error==5019) return true; // already exists
   Print("PULSE75 exporter: FolderCreate failed for ",folder," error=",error);
   return false;
  }

string SymbolDoubleText(const string symbol,const ENUM_SYMBOL_INFO_DOUBLE property,const int precision)
  {
   double value=0.0;
   ResetLastError();
   if(!SymbolInfoDouble(symbol,property,value)) return "unavailable";
   return DoubleToString(value,precision);
  }

string SymbolIntegerText(const string symbol,const ENUM_SYMBOL_INFO_INTEGER property)
  {
   long value=0;
   ResetLastError();
   if(!SymbolInfoInteger(symbol,property,value)) return "unavailable";
   return IntegerToString(value);
  }

string AccountTradeModeText()
  {
   ResetLastError();
   long value=AccountInfoInteger(ACCOUNT_TRADE_MODE);
   return EnumToString((ENUM_ACCOUNT_TRADE_MODE)value);
  }

void ExportTimeframe(const string symbol,const ENUM_TIMEFRAMES period,const int digits,ExportStats &stats)
  {
   stats.timeframe=EnumToString(period);
   stats.requested=InpRequestedBars;
   stats.returned=0;
   stats.exported=0;
   stats.duplicates=0;
   stats.ordering_violations=0;
   stats.invalid_ohlc=0;
   stats.candidate_gaps=0;
   stats.status="FAILED";
   stats.warnings="";
   stats.synchronized=false;
   stats.first_time=0;
   stats.last_time=0;
   if(!SymbolSelect(symbol,true))
     { AddWarning(stats,StringFormat("SymbolSelect failed, error=%d",GetLastError())); return; }

   MqlRates rates[];
   ArraySetAsSeries(rates,false);
   int copied=-1;
   int attempts=InpRetryCount;
   if(attempts<1) attempts=1;
   if(attempts>10) attempts=10;
   int delay=InpRetryDelayMs;
   if(delay<0) delay=0;
   if(delay>5000) delay=5000;
   int start_position=(InpIncludeCurrentBar ? 0 : 1);

   for(int attempt=1;attempt<=attempts;attempt++)
     {
      long synchronized=0;
      ResetLastError();
      if(SeriesInfoInteger(symbol,period,SERIES_SYNCHRONIZED,synchronized))
         stats.synchronized=(synchronized!=0);
      else
         AddWarning(stats,StringFormat("SeriesInfoInteger failed on attempt %d: error=%d",attempt,GetLastError()));
      if(!stats.synchronized)
         AddWarning(stats,StringFormat("history not synchronized before attempt %d",attempt));
      ResetLastError();
      copied=CopyRates(symbol,period,start_position,InpRequestedBars,rates);
      if(copied>0 && copied>=InpRequestedBars) break;
      int error=GetLastError();
      if(copied<0)
         AddWarning(stats,StringFormat("CopyRates failed on attempt %d: returned=%d error=%d",attempt,copied,error));
      else if(copied==0)
         AddWarning(stats,StringFormat("CopyRates returned no bars on attempt %d; error=%d",attempt,error));
      else
         AddWarning(stats,StringFormat("partial history on attempt %d: requested=%d returned=%d error=%d",attempt,InpRequestedBars,copied,error));
      if(attempt<attempts && delay>0) Sleep(delay);
     }
   if(copied<=0) return;
   stats.returned=copied;
   if(copied<InpRequestedBars)
      AddWarning(stats,StringFormat("final response is partial (%d of %d requested)",copied,InpRequestedBars));
   ArraySetAsSeries(rates,false);

   string filename=OUTPUT_DIRECTORY+"\\"+SafeFilePart(symbol)+"_"+stats.timeframe+".csv";
   ResetLastError();
   int handle=FileOpen(filename,FILE_WRITE|FILE_CSV|FILE_ANSI,',');
   if(handle==INVALID_HANDLE)
     { AddWarning(stats,StringFormat("FileOpen failed for %s; error=%d",filename,GetLastError())); return; }
   ResetLastError();
   uint header_bytes=FileWrite(handle,"symbol","timeframe","timestamp_epoch","timestamp_server",
                               "open","high","low","close","tick_volume","spread","real_volume");
   if(header_bytes==0)
     {
      AddWarning(stats,StringFormat("CSV header write failed; error=%d",GetLastError()));
      FileClose(handle);
      return;
     }

   int seconds=PeriodSeconds(period);
   datetime previous_written=0;
   bool write_failed=false;
   int gap_log_count=0;
   for(int i=0;i<copied;i++)
     {
      MqlRates rate=rates[i];
      if(!ValidRate(rate)) { stats.invalid_ohlc++; continue; }
      if(previous_written>0)
        {
         if(rate.time==previous_written) { stats.duplicates++; continue; }
         if(rate.time<previous_written) { stats.ordering_violations++; continue; }
         if(seconds>0 && (long)(rate.time-previous_written)>seconds)
           {
            stats.candidate_gaps++;
            if(gap_log_count<25)
              {
               Print("PULSE75 candidate gap ",symbol," ",stats.timeframe,": ",
                     ServerTimeString(previous_written)," -> ",ServerTimeString(rate.time),
                     " (investigate; not classified as missing)");
               gap_log_count++;
              }
           }
        }
      ResetLastError();
      uint row_bytes=FileWrite(handle,symbol,stats.timeframe,(long)rate.time,ServerTimeString(rate.time),
                               DoubleToString(rate.open,digits),DoubleToString(rate.high,digits),
                               DoubleToString(rate.low,digits),DoubleToString(rate.close,digits),
                               (long)rate.tick_volume,rate.spread,(long)rate.real_volume);
      if(row_bytes==0)
        {
         AddWarning(stats,StringFormat("CSV row write failed at %s; error=%d",ServerTimeString(rate.time),GetLastError()));
         write_failed=true;
         break;
        }
      if(stats.exported==0) stats.first_time=rate.time;
      stats.last_time=rate.time;
      stats.exported++;
      previous_written=rate.time;
     }
   FileFlush(handle);
   FileClose(handle);
   if(write_failed) stats.status=(stats.exported>0 ? "PARTIAL_WRITE_ERROR" : "FAILED_WRITE_ERROR");
   else if(stats.exported==0) stats.status="FAILED_NO_VALID_ROWS";
   else if(stats.returned<stats.requested || stats.duplicates>0 || stats.ordering_violations>0 ||
           stats.invalid_ohlc>0 || !stats.synchronized) stats.status="PARTIAL_WITH_WARNINGS";
   else stats.status="SUCCESS";
  }

void WriteMetadata(const string symbol,const ENUM_TIMEFRAMES &periods[],ExportStats &stats[],const datetime started)
  {
   string filename=OUTPUT_DIRECTORY+"\\"+SafeFilePart(symbol)+"_metadata.csv";
   int handle=FileOpen(filename,FILE_WRITE|FILE_CSV|FILE_ANSI,',');
   if(handle==INVALID_HANDLE)
     { Print("PULSE75 exporter: metadata FileOpen failed; error=",GetLastError()); return; }
   FileWrite(handle,"section","key","value");
   FileWrite(handle,"export","version","1.000");
   FileWrite(handle,"instrument","symbol",symbol);
   FileWrite(handle,"instrument","digits",SymbolIntegerText(symbol,SYMBOL_DIGITS));
   FileWrite(handle,"instrument","point",SymbolDoubleText(symbol,SYMBOL_POINT,16));
   FileWrite(handle,"instrument","tick_size",SymbolDoubleText(symbol,SYMBOL_TRADE_TICK_SIZE,16));
   FileWrite(handle,"instrument","tick_value",SymbolDoubleText(symbol,SYMBOL_TRADE_TICK_VALUE,16));
   FileWrite(handle,"instrument","contract_size",SymbolDoubleText(symbol,SYMBOL_TRADE_CONTRACT_SIZE,16));
   FileWrite(handle,"instrument","minimum_volume",SymbolDoubleText(symbol,SYMBOL_VOLUME_MIN,8));
   FileWrite(handle,"instrument","maximum_volume",SymbolDoubleText(symbol,SYMBOL_VOLUME_MAX,8));
   FileWrite(handle,"instrument","volume_step",SymbolDoubleText(symbol,SYMBOL_VOLUME_STEP,8));
   FileWrite(handle,"instrument","spread_points",SymbolIntegerText(symbol,SYMBOL_SPREAD));
   FileWrite(handle,"instrument","spread_is_floating",SymbolIntegerText(symbol,SYMBOL_SPREAD_FLOAT));
   string currency=AccountInfoString(ACCOUNT_CURRENCY);
   if(currency=="") currency="unavailable";
   FileWrite(handle,"account","currency",currency);
   FileWrite(handle,"account","trade_mode",AccountTradeModeText());
   FileWrite(handle,"export","execution_time_server",ServerTimeString(started));
   FileWrite(handle,"export","timestamp_basis","MT5 broker-server time; epoch is Unix seconds; no UTC conversion applied");
   FileWrite(handle,"export","current_bar_included",InpIncludeCurrentBar);
   FileWrite(handle,"export","requested_bars_per_timeframe",InpRequestedBars);
   FileWrite(handle,"export","coverage_claim","No completeness claim; returned history and candidate gaps require investigation");
   for(int i=0;i<ArraySize(periods);i++)
     {
      string section=stats[i].timeframe;
      FileWrite(handle,section,"requested_bars",stats[i].requested);
      FileWrite(handle,section,"returned_bars",stats[i].returned);
      FileWrite(handle,section,"exported_rows",stats[i].exported);
      FileWrite(handle,section,"first_timestamp_server",ServerTimeString(stats[i].first_time));
      FileWrite(handle,section,"last_timestamp_server",ServerTimeString(stats[i].last_time));
      FileWrite(handle,section,"duplicate_timestamps",stats[i].duplicates);
      FileWrite(handle,section,"chronological_order_violations",stats[i].ordering_violations);
      FileWrite(handle,section,"invalid_ohlc_records",stats[i].invalid_ohlc);
      FileWrite(handle,section,"candidate_gaps",stats[i].candidate_gaps);
      FileWrite(handle,section,"series_synchronized",(stats[i].synchronized ? "true" : "false"));
      FileWrite(handle,section,"completion_status",stats[i].status);
      FileWrite(handle,section,"retrieval_warnings",stats[i].warnings);
     }
   FileFlush(handle);
   FileClose(handle);
  }

void OnStart()
  {
   if(InpRequestedBars<1 || InpRequestedBars>MAX_REQUESTED_BARS)
     { Print("PULSE75 exporter: InpRequestedBars must be between 1 and ",MAX_REQUESTED_BARS); return; }
   string symbol=InpSymbol;
   if(symbol=="") symbol=_Symbol;
   if(symbol=="") { Print("PULSE75 exporter: no symbol selected"); return; }
   if(!EnsureFolder("PULSE75") || !EnsureFolder(OUTPUT_DIRECTORY)) return;
   ResetLastError();
   if(!SymbolSelect(symbol,true))
     { Print("PULSE75 exporter: SymbolSelect failed for ",symbol,"; error=",GetLastError()); return; }
   int digits=(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS);
   if(digits<0 || digits>16)
     { Print("PULSE75 exporter: unavailable/invalid symbol digits for ",symbol); return; }
   ENUM_TIMEFRAMES periods[TIMEFRAME_COUNT]={PERIOD_W1,PERIOD_D1,PERIOD_H4,PERIOD_H1,PERIOD_M15,PERIOD_M1};
   ExportStats stats[TIMEFRAME_COUNT];
   datetime started=TimeCurrent();
   Print("PULSE75 history export started: symbol=",symbol," requested bars/timeframe=",InpRequestedBars,
         " include current=",InpIncludeCurrentBar," timestamp basis=MT5 broker-server time");
   for(int i=0;i<TIMEFRAME_COUNT;i++)
     {
      ExportTimeframe(symbol,periods[i],digits,stats[i]);
      Print("PULSE75 export ",stats[i].timeframe,": status=",stats[i].status,
            " requested=",stats[i].requested," returned=",stats[i].returned,
            " exported=",stats[i].exported," duplicates=",stats[i].duplicates,
            " order violations=",stats[i].ordering_violations," invalid OHLC=",stats[i].invalid_ohlc,
            " candidate gaps=",stats[i].candidate_gaps," synchronized=",stats[i].synchronized,
            " warnings=",stats[i].warnings);
     }
   WriteMetadata(symbol,periods,stats,started);
   Print("PULSE75 history export finished. Files are in MQL5/Files/",OUTPUT_DIRECTORY);
  }
