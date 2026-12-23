#property strict
#property script_show_inputs
#property version   "1.100"
#property description "PULSE75 bounded and resumable OHLC history exporter"

input string InpSymbol = "";                 // Empty uses the chart symbol
input int    InpRequestedBars = 5000;         // First page size
input int    InpBatchSize = 1000;             // Older page size
input int    InpMaxPagesPerTimeframe = 20;
input int    InpRetryCount = 3;
input int    InpRetryDelayMs = 1000;
input bool   InpIncludeCurrentBar = false;
input bool   InpEnablePagination = true;
input int    InpMaxTotalBars = 20000;
input bool   InpResumeExisting = true;
input string InpTestStopTimeframe = "PERIOD_H4";
input int    InpTestStopAfterPages = 0;       // 0 disables the test-only interruption

#define MAX_TOTAL_BARS 100000
#define MAX_PAGES 100
#define TIMEFRAME_COUNT 6
#define OUTPUT_DIRECTORY "PULSE75\\exports"
#define RESUME_DIRECTORY "PULSE75\\exports\\resume"

struct ExportStats
  {
   string timeframe;
   int requested,initial_requested,batch_size,max_pages,max_total;
   int returned,exported,pages_completed,attempts,retries,last_copy_error;
   int page_size_max;
   long page_size_sum;
   int duplicates,ordering_violations,invalid_ohlc,candidate_gaps;
   datetime first_time,last_time,next_cursor;
   datetime series_first_date,series_server_first_date,series_terminal_first_date,series_lastbar_date;
   long series_bars_count;
   bool synchronized_before,synchronized_after,resumed,boundary_verified;
   string termination_reason,page_boundaries,status,warnings;
  };

string ServerTimeString(const datetime value)
  {
   if(value<=0) return "";
   return TimeToString(value,TIME_DATE|TIME_SECONDS);
  }

string SafeFilePart(string value)
  {
   StringReplace(value," ","_"); StringReplace(value,"/","_");
   StringReplace(value,"\\","_"); StringReplace(value,":","_");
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
   ResetLastError();
   bool exists=FileIsExist(folder);
   int error=GetLastError();
   if(!exists && error==5018) return true;
   Print("PULSE75 exporter: FolderCreate failed for ",folder," error=",error);
   return false;
  }

bool ReadSeriesInteger(const string symbol,const ENUM_TIMEFRAMES period,
                       const ENUM_SERIES_INFO_INTEGER property,long &value,int &error)
  {
   ResetLastError();
   if(!SeriesInfoInteger(symbol,period,property,value)) { error=GetLastError(); return false; }
   error=0; return true;
  }

string SymbolDoubleText(const string symbol,const ENUM_SYMBOL_INFO_DOUBLE property,const int precision)
  {
   double value=0.0; ResetLastError();
   if(!SymbolInfoDouble(symbol,property,value)) return "unavailable";
   return DoubleToString(value,precision);
  }

string SymbolIntegerText(const string symbol,const ENUM_SYMBOL_INFO_INTEGER property)
  {
   long value=0; ResetLastError();
   if(!SymbolInfoInteger(symbol,property,value)) return "unavailable";
   return IntegerToString(value);
  }

string AccountTradeModeText()
  {
   ResetLastError(); long value=AccountInfoInteger(ACCOUNT_TRADE_MODE);
   return EnumToString((ENUM_ACCOUNT_TRADE_MODE)value);
  }

string PageFileName(const string symbol,const string timeframe,const int page)
  {
   return RESUME_DIRECTORY+"\\"+SafeFilePart(symbol)+"_"+timeframe+"_page_"+IntegerToString(page)+".csv";
  }

string StateFileName(const string symbol,const string timeframe)
  {
   return RESUME_DIRECTORY+"\\"+SafeFilePart(symbol)+"_"+timeframe+"_state.csv";
  }

bool SaveRatesFile(const string filename,const string symbol,const string timeframe,
                   const int digits,MqlRates &rates[],const int count)
  {
   int handle=FileOpen(filename,FILE_WRITE|FILE_CSV|FILE_ANSI,',');
   if(handle==INVALID_HANDLE) return false;
   uint header_bytes=FileWrite(handle,"symbol","timeframe","timestamp_epoch","timestamp_server",
                               "open","high","low","close","tick_volume","spread","real_volume");
   bool ok=(header_bytes>0);
   for(int i=0;i<count && ok;i++)
     {
      MqlRates rate=rates[i];
      uint bytes=FileWrite(handle,symbol,timeframe,(long)rate.time,ServerTimeString(rate.time),
                           DoubleToString(rate.open,digits),DoubleToString(rate.high,digits),
                           DoubleToString(rate.low,digits),DoubleToString(rate.close,digits),
                           (long)rate.tick_volume,rate.spread,(long)rate.real_volume);
      if(bytes==0) ok=false;
     }
   FileFlush(handle); FileClose(handle);
   return ok;
  }

bool ReadRatesFile(const string filename,const string symbol,const string timeframe,
                   MqlRates &rates[],int &count)
  {
   count=0; ArrayResize(rates,0);
   int handle=FileOpen(filename,FILE_READ|FILE_CSV|FILE_ANSI,',');
   if(handle==INVALID_HANDLE) return false;
   string expected[11]={"symbol","timeframe","timestamp_epoch","timestamp_server","open","high",
                        "low","close","tick_volume","spread","real_volume"};
   bool ok=true;
   for(int h=0;h<11;h++) if(FileReadString(handle)!=expected[h]) ok=false;
   datetime previous=0;
   while(ok && !FileIsEnding(handle))
     {
      string row_symbol=FileReadString(handle);
      if(row_symbol=="" && FileIsEnding(handle)) break;
      string row_tf=FileReadString(handle),epoch_text=FileReadString(handle),server_text=FileReadString(handle);
      string open_text=FileReadString(handle),high_text=FileReadString(handle),low_text=FileReadString(handle);
      string close_text=FileReadString(handle),ticks_text=FileReadString(handle),spread_text=FileReadString(handle);
      string volume_text=FileReadString(handle);
      MqlRates rate;
      rate.time=(datetime)StringToInteger(epoch_text);
      rate.open=StringToDouble(open_text); rate.high=StringToDouble(high_text);
      rate.low=StringToDouble(low_text); rate.close=StringToDouble(close_text);
      rate.tick_volume=StringToInteger(ticks_text); rate.spread=(int)StringToInteger(spread_text);
      rate.real_volume=StringToInteger(volume_text);
      if(row_symbol!=symbol || row_tf!=timeframe || rate.time<=previous ||
         (long)rate.time!=(long)StringToTime(server_text) || !ValidRate(rate)) { ok=false; break; }
      int size=ArraySize(rates); if(ArrayResize(rates,size+1)!=size+1) { ok=false; break; }
      rates[size]=rate; previous=rate.time; count++;
     }
   FileClose(handle);
   return ok && count>0;
  }

bool AppendOlderPage(MqlRates &all_rates[],MqlRates &page_rates[],const int page_count)
  {
   int old_count=ArraySize(all_rates);
   if(page_count<=0) return false;
   if(old_count>0 && page_rates[page_count-1].time>=all_rates[0].time) return false;
   if(ArrayResize(all_rates,old_count+page_count)!=old_count+page_count) return false;
   for(int i=old_count-1;i>=0;i--) all_rates[i+page_count]=all_rates[i];
   for(int j=0;j<page_count;j++) all_rates[j]=page_rates[j];
   return true;
  }

string ConfigValue(const string key,const string symbol,const string timeframe,const ExportStats &stats)
  {
   if(key=="schema") return "1";
   if(key=="exporter_version") return "1.100";
   if(key=="retry_count") return IntegerToString(InpRetryCount);
   if(key=="retry_delay_ms") return IntegerToString(InpRetryDelayMs);
   if(key=="symbol") return symbol;
   if(key=="timeframe") return timeframe;
   if(key=="initial_requested") return IntegerToString(stats.initial_requested);
   if(key=="batch_size") return IntegerToString(stats.batch_size);
   if(key=="max_pages") return IntegerToString(stats.max_pages);
   if(key=="max_total") return IntegerToString(stats.max_total);
   if(key=="pagination") return (InpEnablePagination ? "true" : "false");
   if(key=="include_current") return (InpIncludeCurrentBar ? "true" : "false");
   return "";
  }

bool WriteResumeState(const string state_path,const string symbol,const ExportStats &stats)
  {
   string temp=state_path+".tmp";
   int handle=FileOpen(temp,FILE_WRITE|FILE_CSV|FILE_ANSI,',');
   if(handle==INVALID_HANDLE) return false;
   FileWrite(handle,"key","value");
   string keys[11]={"schema","exporter_version","symbol","timeframe","initial_requested","batch_size",
                    "max_pages","max_total","pagination","retry_count","retry_delay_ms"};
   for(int i=0;i<11;i++) FileWrite(handle,keys[i],ConfigValue(keys[i],symbol,stats.timeframe,stats));
   FileWrite(handle,"include_current",ConfigValue("include_current",symbol,stats.timeframe,stats));
   FileWrite(handle,"pages_completed",stats.pages_completed);
   FileWrite(handle,"actual_bars_exported",stats.returned);
   FileWrite(handle,"next_cursor",(long)stats.next_cursor);
   FileWrite(handle,"retrieval_attempts",stats.attempts);
   FileWrite(handle,"retrieval_retries",stats.retries);
   FileWrite(handle,"page_size_sum",stats.page_size_sum);
   FileWrite(handle,"page_size_max",stats.page_size_max);
   FileWrite(handle,"last_copy_error",stats.last_copy_error);
   FileWrite(handle,"synchronized_before",(stats.synchronized_before ? "true" : "false"));
   FileWrite(handle,"synchronized_after",(stats.synchronized_after ? "true" : "false"));
   FileWrite(handle,"page_boundaries",stats.page_boundaries);
   FileFlush(handle); FileClose(handle);
   ResetLastError();
   int mode=(FileIsExist(state_path) ? FILE_REWRITE : 0);
   if(!FileMove(temp,0,state_path,mode))
     { Print("PULSE75 resume checkpoint move failed: ",state_path," error=",GetLastError()); return false; }
   return true;
  }

bool LoadResumeState(const string state_path,const string symbol,ExportStats &stats,MqlRates &all_rates[])
  {
   if(!InpResumeExisting || !FileIsExist(state_path)) return true;
   int handle=FileOpen(state_path,FILE_READ|FILE_CSV|FILE_ANSI,',');
   if(handle==INVALID_HANDLE) { stats.status="RESUME_STATE_INCOMPATIBLE"; return false; }
   bool valid=(FileReadString(handle)=="key" && FileReadString(handle)=="value");
   int pages=0,stored_rows=0,stored_attempts=0,stored_retries=0,stored_error=0;
   datetime cursor=0;
   string stored_sync_before="false",stored_sync_after="false";
   string summary="";
   while(valid && !FileIsEnding(handle))
     {
      string key=FileReadString(handle); if(key=="" && FileIsEnding(handle)) break;
      string value=FileReadString(handle);
      string expected=ConfigValue(key,symbol,stats.timeframe,stats);
      if(expected!="" && expected!=value) valid=false;
      if(key=="pages_completed") pages=(int)StringToInteger(value);
      else if(key=="actual_bars_exported") stored_rows=(int)StringToInteger(value);
      else if(key=="next_cursor") cursor=(datetime)StringToInteger(value);
      else if(key=="retrieval_attempts") stored_attempts=(int)StringToInteger(value);
      else if(key=="retrieval_retries") stored_retries=(int)StringToInteger(value);
      else if(key=="last_copy_error") stored_error=(int)StringToInteger(value);
      else if(key=="synchronized_before") stored_sync_before=value;
      else if(key=="synchronized_after") stored_sync_after=value;
      else if(key=="page_boundaries") summary=value;
     }
   FileClose(handle);
   if(!valid || pages<1 || pages>stats.max_pages || stored_rows<1 || stored_rows>stats.max_total)
     { stats.status="RESUME_STATE_INCOMPATIBLE"; AddWarning(stats,"checkpoint configuration or counters are incompatible"); return false; }
   ArrayResize(all_rates,0);
   datetime previous_newer_first=0;
   for(int page=1;page<=pages;page++)
     {
      MqlRates page_rates[]; int page_count=0;
      if(!ReadRatesFile(PageFileName(symbol,stats.timeframe,page),symbol,stats.timeframe,page_rates,page_count))
        { stats.status="RESUME_STATE_INCOMPATIBLE"; AddWarning(stats,StringFormat("checkpoint page %d is missing or invalid",page)); return false; }
      if(previous_newer_first>0 && page_rates[page_count-1].time>=previous_newer_first)
        { stats.status="RESUME_STATE_INCOMPATIBLE"; AddWarning(stats,StringFormat("checkpoint page %d overlaps or is out of order",page)); return false; }
      if(!AppendOlderPage(all_rates,page_rates,page_count))
        { stats.status="RESUME_STATE_INCOMPATIBLE"; return false; }
      stats.page_size_sum+=page_count;
      if(page_count>stats.page_size_max) stats.page_size_max=page_count;
      previous_newer_first=page_rates[0].time;
     }
   if(ArraySize(all_rates)!=stored_rows || (datetime)(all_rates[0].time-1)!=cursor)
     { stats.status="RESUME_STATE_INCOMPATIBLE"; AddWarning(stats,"checkpoint rows or cursor do not match saved pages"); return false; }
   stats.pages_completed=pages; stats.returned=stored_rows; stats.next_cursor=cursor;
   stats.attempts=stored_attempts; stats.retries=stored_retries; stats.last_copy_error=stored_error;
   stats.page_size_sum=stored_rows;
   stats.synchronized_before=(stored_sync_before=="true"); stats.synchronized_after=(stored_sync_after=="true");
   stats.page_boundaries=summary; stats.resumed=true;
   AddWarning(stats,StringFormat("resumed from %d checkpoint pages (%d bars)",pages,stored_rows));
   return true;
  }

void RecordSeriesBoundaries(const string symbol,const ENUM_TIMEFRAMES period,ExportStats &stats)
  {
   long value=0; int error=0;
   if(ReadSeriesInteger(symbol,period,SERIES_FIRSTDATE,value,error)) stats.series_first_date=(datetime)value;
   else AddWarning(stats,StringFormat("SERIES_FIRSTDATE unavailable: error=%d",error));
   if(ReadSeriesInteger(symbol,period,SERIES_SERVER_FIRSTDATE,value,error)) stats.series_server_first_date=(datetime)value;
   else AddWarning(stats,StringFormat("SERIES_SERVER_FIRSTDATE unavailable: error=%d",error));
   if(ReadSeriesInteger(symbol,period,SERIES_TERMINAL_FIRSTDATE,value,error)) stats.series_terminal_first_date=(datetime)value;
   else AddWarning(stats,StringFormat("SERIES_TERMINAL_FIRSTDATE unavailable: error=%d",error));
   if(ReadSeriesInteger(symbol,period,SERIES_BARS_COUNT,value,error)) stats.series_bars_count=value;
   else AddWarning(stats,StringFormat("SERIES_BARS_COUNT unavailable: error=%d",error));
   if(ReadSeriesInteger(symbol,period,SERIES_LASTBAR_DATE,value,error)) stats.series_lastbar_date=(datetime)value;
   else AddWarning(stats,StringFormat("SERIES_LASTBAR_DATE unavailable: error=%d",error));
  }

bool IsAtLocalBoundary(const datetime earliest,const ExportStats &stats)
  {
   return (stats.series_first_date>0 && earliest<=stats.series_first_date);
  }

bool IsSupportedTestStopTimeframe(const string timeframe)
  {
   return (timeframe=="PERIOD_W1" || timeframe=="PERIOD_D1" ||
           timeframe=="PERIOD_H4" || timeframe=="PERIOD_H1" ||
           timeframe=="PERIOD_M15" || timeframe=="PERIOD_M1");
  }

bool WriteDataset(const string filename,const string symbol,const string timeframe,const int digits,
                  MqlRates &rates[],const int count)
  {
   string temp=filename+".tmp";
   if(!SaveRatesFile(temp,symbol,timeframe,digits,rates,count)) return false;
   ResetLastError();
   int mode=(FileIsExist(filename) ? FILE_REWRITE : 0);
   if(!FileMove(temp,0,filename,mode))
     { Print("PULSE75 dataset finalization failed: ",filename," error=",GetLastError()); return false; }
   return true;
  }

void RemoveResumeFiles(const string symbol,const ExportStats &stats)
  {
   FileDelete(StateFileName(symbol,stats.timeframe));
   for(int p=1;p<=stats.pages_completed;p++) FileDelete(PageFileName(symbol,stats.timeframe,p));
  }

void ExportTimeframe(const string symbol,const ENUM_TIMEFRAMES period,const int digits,ExportStats &stats)
  {
   stats.timeframe=EnumToString(period);
   stats.initial_requested=InpRequestedBars; stats.batch_size=InpBatchSize;
   stats.max_pages=(InpEnablePagination ? InpMaxPagesPerTimeframe : 1);
   stats.max_total=(InpEnablePagination ? InpMaxTotalBars : InpRequestedBars);
   stats.requested=stats.max_total;
   stats.returned=0; stats.exported=0; stats.pages_completed=0;
   stats.attempts=0; stats.retries=0; stats.last_copy_error=0;
   stats.page_size_sum=0; stats.page_size_max=0;
   stats.duplicates=0; stats.ordering_violations=0; stats.invalid_ohlc=0; stats.candidate_gaps=0;
   stats.first_time=0; stats.last_time=0; stats.next_cursor=0;
   stats.series_first_date=0; stats.series_server_first_date=0; stats.series_terminal_first_date=0; stats.series_lastbar_date=0;
   stats.series_bars_count=0; stats.synchronized_before=false; stats.synchronized_after=false;
   stats.resumed=false; stats.boundary_verified=false; stats.termination_reason="";
   stats.page_boundaries=""; stats.status="FAILED"; stats.warnings="";
   if(!SymbolSelect(symbol,true)) { AddWarning(stats,StringFormat("SymbolSelect failed: error=%d",GetLastError())); return; }
   if(!EnsureFolder("PULSE75") || !EnsureFolder(OUTPUT_DIRECTORY) || !EnsureFolder(RESUME_DIRECTORY)) return;

   MqlRates rates[]; ArraySetAsSeries(rates,false);
   string state_path=StateFileName(symbol,stats.timeframe);
   if(!LoadResumeState(state_path,symbol,stats,rates)) return;
   if(stats.pages_completed==0) ArrayResize(rates,0);
   string termination="";
   bool sync_unresolved=false,no_progress=false,boundary=false;
   int max_pages=stats.max_pages;
   int retry_limit=InpRetryCount;
   int delay=InpRetryDelayMs;
   int first_count=InpRequestedBars;
   if(first_count<1) first_count=1;
   if(first_count>stats.max_total) first_count=stats.max_total;
   int batch_size=InpBatchSize;
   if(batch_size<1) batch_size=1;
   int start_position=(InpIncludeCurrentBar ? 0 : 1);

   while(stats.pages_completed<max_pages && stats.returned<stats.max_total)
     {
      int remaining=stats.max_total-stats.returned;
      int wanted=(stats.pages_completed==0 ? first_count : batch_size);
      if(wanted>remaining) wanted=remaining;
      MqlRates best_page[]; int best_count=0; bool page_synced=false;
      bool local_boundary=false;
      datetime page_earliest=0;
      int boundary_stable=0;
      int attempts_before_page=stats.attempts;
      datetime prior_boundary_first=0,prior_series_first=0;
      long prior_series_count=-1;
      int empty_boundary_stable=0;
      datetime prior_empty_first=0;
      long prior_empty_count=-1;
      for(int attempt=1;attempt<=retry_limit;attempt++)
        {
         stats.attempts++;
         if(attempt>1) stats.retries++;
         long sync_before=0; int series_error=0;
         bool before_ok=ReadSeriesInteger(symbol,period,SERIES_SYNCHRONIZED,sync_before,series_error);
         if(stats.pages_completed==0 && attempt==1 && before_ok) stats.synchronized_before=(sync_before!=0);
         if(!before_ok) AddWarning(stats,StringFormat("pre-copy sync unavailable, attempt %d: error=%d",attempt,series_error));
         MqlRates attempt_rates[]; ArraySetAsSeries(attempt_rates,false);
         ResetLastError();
         int copied=0;
         if(stats.pages_completed==0)
            copied=CopyRates(symbol,period,start_position,wanted,attempt_rates);
         else
           {
            datetime cursor=(datetime)(rates[0].time-1);
            if(cursor<=0) { no_progress=true; termination="cursor_before_epoch"; break; }
            copied=CopyRates(symbol,period,cursor,wanted,attempt_rates);
           }
         int copy_error=GetLastError(); stats.last_copy_error=copy_error;
         long sync_after=0;
         bool after_ok=ReadSeriesInteger(symbol,period,SERIES_SYNCHRONIZED,sync_after,series_error);
         stats.synchronized_after=(after_ok && sync_after!=0);
         RecordSeriesBoundaries(symbol,period,stats);
         if(!after_ok) AddWarning(stats,StringFormat("post-copy sync unavailable, attempt %d: error=%d",attempt,series_error));
         if(copied>0)
           {
            ArraySetAsSeries(attempt_rates,false);
            datetime earliest=attempt_rates[0].time;
            for(int j=0;j<copied;j++)
               if(!ValidRate(attempt_rates[j]) || (j>0 && attempt_rates[j].time<=attempt_rates[j-1].time))
                 { stats.invalid_ohlc++; break; }
            if(stats.synchronized_after && copied>=best_count)
              { ArrayResize(best_page,copied); ArrayCopy(best_page,attempt_rates,0,0,copied); best_count=copied; page_earliest=earliest; page_synced=true; }
            local_boundary=false;
            if(stats.synchronized_after && IsAtLocalBoundary(earliest,stats))
              {
               if(earliest==prior_boundary_first && stats.series_first_date==prior_series_first &&
                  stats.series_bars_count==prior_series_count) boundary_stable++;
               else boundary_stable=1;
               prior_boundary_first=earliest; prior_series_first=stats.series_first_date;
               prior_series_count=stats.series_bars_count;
               local_boundary=(boundary_stable>=2);
              }
            if(local_boundary) break;
            if(stats.synchronized_after && copied>=wanted && !IsAtLocalBoundary(earliest,stats)) break;
            if(copied<0) AddWarning(stats,StringFormat("CopyRates error=%d",copy_error));
            else AddWarning(stats,StringFormat("short or unsynchronized page: requested=%d returned=%d synced=%s earliest=%s",
                                                  wanted,copied,(stats.synchronized_after ? "true" : "false"),ServerTimeString(earliest)));
           }
         else
           {
            AddWarning(stats,StringFormat("CopyRates returned %d; error=%d; attempt=%d",copied,copy_error,attempt));
            if(stats.synchronized_after && stats.returned>0 && stats.series_first_date>0 &&
               rates[0].time<=stats.series_first_date)
              {
               if(stats.series_first_date==prior_empty_first && stats.series_bars_count==prior_empty_count)
                  empty_boundary_stable++;
               else empty_boundary_stable=1;
               prior_empty_first=stats.series_first_date; prior_empty_count=stats.series_bars_count;
               if(empty_boundary_stable>=2) { local_boundary=true; break; }
              }
           }
         if(attempt<retry_limit && delay>0) Sleep(delay);
        }
      if(best_count<=0)
        {
         if(local_boundary) { boundary=true; termination="terminal_series_boundary"; }
         else if(stats.synchronized_after && stats.returned>0)
           { termination="no_progress_empty_page"; no_progress=true; }
         else
           { termination=(stats.synchronized_after ? "empty_page" : "sync_unresolved"); sync_unresolved=!stats.synchronized_after; }
         break;
        }
      if(!page_synced) { termination="sync_unresolved"; sync_unresolved=true; break; }
      if(stats.pages_completed>0 && best_page[best_count-1].time>=rates[0].time)
        { termination="no_progress"; no_progress=true; break; }
      bool page_valid=true;
      for(int k=0;k<best_count;k++)
        {
         if(!ValidRate(best_page[k])) { stats.invalid_ohlc++; page_valid=false; }
         if(k>0 && best_page[k].time<=best_page[k-1].time)
           { stats.ordering_violations++; page_valid=false; }
        }
      if(!page_valid) { termination="page_data_quality_error"; break; }
      if(!AppendOlderPage(rates,best_page,best_count))
        { termination="no_progress"; no_progress=true; break; }
      stats.pages_completed++;
      stats.page_size_sum+=best_count;
      if(best_count>stats.page_size_max) stats.page_size_max=best_count;
      stats.returned=ArraySize(rates);
      stats.next_cursor=(datetime)(rates[0].time-1);
      stats.page_boundaries+=StringFormat("%spage=%d;earliest=%s;latest=%s;count=%d;attempts=%d;copy_error=%d",
         (stats.page_boundaries=="" ? "" : "|"),stats.pages_completed,
         ServerTimeString(best_page[0].time),ServerTimeString(best_page[best_count-1].time),best_count,
         stats.attempts-attempts_before_page,stats.last_copy_error);
      if(!SaveRatesFile(PageFileName(symbol,stats.timeframe,stats.pages_completed),symbol,stats.timeframe,digits,best_page,best_count))
        { termination="page_write_error"; AddWarning(stats,"unable to persist completed page"); break; }
      if(!WriteResumeState(state_path,symbol,stats))
        { termination="checkpoint_write_error"; AddWarning(stats,"unable to save resume checkpoint"); break; }
      if(InpTestStopAfterPages>0 && stats.timeframe==InpTestStopTimeframe &&
         stats.pages_completed>=InpTestStopAfterPages)
        {
         termination="test_checkpoint_stop";
         Print("PULSE75 test stop: ",stats.timeframe," reached page ",stats.pages_completed,
               "; partial dataset and resume checkpoint preserved");
         break;
        }
      if(local_boundary) { boundary=true; termination="terminal_series_boundary"; break; }
      if(!stats.synchronized_after) { termination="sync_unresolved"; sync_unresolved=true; break; }
      if(best_count<wanted) { termination="short_page_unresolved"; break; }
      if(!InpEnablePagination) { termination="pagination_disabled"; break; }
     }
   if(termination=="")
     {
      if(stats.returned>=stats.max_total) termination="max_total_bars";
      else if(stats.pages_completed>=max_pages) termination="max_pages";
     }
   stats.termination_reason=termination;
   stats.returned=ArraySize(rates);
   stats.exported=stats.returned;
   if(stats.returned>0)
     {
      stats.first_time=rates[0].time; stats.last_time=rates[stats.returned-1].time;
      stats.duplicates=0; stats.ordering_violations=0; stats.invalid_ohlc=0; stats.candidate_gaps=0;
      int seconds=PeriodSeconds(period);
      for(int n=0;n<stats.returned;n++)
        {
         if(!ValidRate(rates[n])) stats.invalid_ohlc++;
         if(n>0)
           {
            if(rates[n].time==rates[n-1].time) stats.duplicates++;
            if(rates[n].time<=rates[n-1].time) stats.ordering_violations++;
            if(seconds>0 && (long)(rates[n].time-rates[n-1].time)>seconds) stats.candidate_gaps++;
           }
        }
     }
   stats.boundary_verified=boundary;
   if(no_progress) stats.status="NO_PROGRESS";
   else if(sync_unresolved) stats.status="SYNC_UNRESOLVED";
   else if(stats.returned<=0) stats.status="FAILED";
   else if(termination=="page_data_quality_error" || termination=="page_write_error" || termination=="checkpoint_write_error" ||
           stats.duplicates>0 || stats.ordering_violations>0 || stats.invalid_ohlc>0) stats.status="PARTIAL_WITH_DATA_WARNINGS";
   else if(boundary) stats.status="COMPLETE_TO_AVAILABLE_BOUNDARY";
   else if(termination=="max_total_bars" || termination=="max_pages" || termination=="pagination_disabled")
      stats.status="COMPLETE_TO_CONFIGURED_LIMIT";
   else stats.status="PARTIAL_HISTORY_SYNCHRONIZED";

   string base=OUTPUT_DIRECTORY+"\\"+SafeFilePart(symbol)+"_"+stats.timeframe;
   bool complete=(stats.status=="COMPLETE_TO_AVAILABLE_BOUNDARY" || stats.status=="COMPLETE_TO_CONFIGURED_LIMIT");
   if(complete)
     {
      string final_name=base+".csv";
      if(!WriteDataset(final_name,symbol,stats.timeframe,digits,rates,stats.returned))
        { stats.status="PARTIAL_WITH_DATA_WARNINGS"; AddWarning(stats,"final dataset rename/write failed"); }
      else
        {
         FileDelete(base+".partial.csv");
         RemoveResumeFiles(symbol,stats);
        }
     }
   if(!complete || stats.status=="PARTIAL_WITH_DATA_WARNINGS")
     {
      string partial_name=base+".partial.csv";
      if(!WriteDataset(partial_name,symbol,stats.timeframe,digits,rates,stats.returned))
         AddWarning(stats,"unable to write partial dataset snapshot");
     }
  }

void WriteMetadata(const string symbol,const ENUM_TIMEFRAMES &periods[],ExportStats &stats[],const datetime started)
  {
   string filename=OUTPUT_DIRECTORY+"\\"+SafeFilePart(symbol)+"_metadata.csv";
   int handle=FileOpen(filename,FILE_WRITE|FILE_CSV|FILE_ANSI,',');
   if(handle==INVALID_HANDLE) { Print("PULSE75 metadata FileOpen failed; error=",GetLastError()); return; }
   FileWrite(handle,"section","key","value");
   FileWrite(handle,"export","version","1.100"); FileWrite(handle,"instrument","symbol",symbol);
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
   string currency=AccountInfoString(ACCOUNT_CURRENCY); if(currency=="") currency="unavailable";
   FileWrite(handle,"account","currency",currency); FileWrite(handle,"account","trade_mode",AccountTradeModeText());
   FileWrite(handle,"export","execution_time_server",ServerTimeString(started));
   FileWrite(handle,"export","timestamp_basis","MT5 broker-server time; epoch is Unix seconds; no UTC conversion applied");
   FileWrite(handle,"export","current_bar_included",(InpIncludeCurrentBar ? "true" : "false"));
   FileWrite(handle,"export","pagination_enabled",(InpEnablePagination ? "true" : "false"));
   FileWrite(handle,"export","resume_enabled",(InpResumeExisting ? "true" : "false"));
   FileWrite(handle,"export","retry_count",InpRetryCount);
   FileWrite(handle,"export","retry_delay_ms",InpRetryDelayMs);
   FileWrite(handle,"export","max_retry_duration_per_page_ms",(InpRetryCount>1 ? (InpRetryCount-1)*MathMin(InpRetryDelayMs,10000) : 0));
   FileWrite(handle,"export","coverage_claim","No completeness claim beyond terminal series boundary or configured retrieval limit");
   for(int i=0;i<ArraySize(periods);i++)
     {
      string section=stats[i].timeframe;
      FileWrite(handle,section,"requested_bars",stats[i].requested);
      FileWrite(handle,section,"initial_requested_bars",stats[i].initial_requested);
      FileWrite(handle,section,"batch_size",stats[i].batch_size);
      FileWrite(handle,section,"max_pages",stats[i].max_pages);
      FileWrite(handle,section,"max_total_bars",stats[i].max_total);
      FileWrite(handle,section,"actual_pages_completed",stats[i].pages_completed);
      FileWrite(handle,section,"average_page_size",(stats[i].pages_completed>0 ? DoubleToString((double)stats[i].page_size_sum/stats[i].pages_completed,2) : "0"));
      FileWrite(handle,section,"maximum_page_size",stats[i].page_size_max);
      FileWrite(handle,section,"actual_bars_exported",stats[i].exported);
      FileWrite(handle,section,"returned_bars",stats[i].returned);
      FileWrite(handle,section,"resumed",(stats[i].resumed ? "true" : "false"));
      FileWrite(handle,section,"page_boundaries",stats[i].page_boundaries);
      FileWrite(handle,section,"pagination_termination_reason",stats[i].termination_reason);
      FileWrite(handle,section,"historical_boundary_verified",(stats[i].boundary_verified ? "true" : "false"));
      FileWrite(handle,section,"boundary_scope",(stats[i].boundary_verified ? "terminal_series" : "not_verified"));
      FileWrite(handle,section,"first_timestamp_server",ServerTimeString(stats[i].first_time));
      FileWrite(handle,section,"last_timestamp_server",ServerTimeString(stats[i].last_time));
      FileWrite(handle,section,"series_first_date",ServerTimeString(stats[i].series_first_date));
      FileWrite(handle,section,"series_server_first_date",ServerTimeString(stats[i].series_server_first_date));
      FileWrite(handle,section,"series_terminal_first_date",ServerTimeString(stats[i].series_terminal_first_date));
      FileWrite(handle,section,"series_lastbar_date",ServerTimeString(stats[i].series_lastbar_date));
      FileWrite(handle,section,"series_bars_count",stats[i].series_bars_count);
      FileWrite(handle,section,"retrieval_attempts",stats[i].attempts);
      FileWrite(handle,section,"retrieval_retries",stats[i].retries);
      FileWrite(handle,section,"last_copy_error",stats[i].last_copy_error);
      FileWrite(handle,section,"series_synchronized_before",(stats[i].synchronized_before ? "true" : "false"));
      FileWrite(handle,section,"series_synchronized_after",(stats[i].synchronized_after ? "true" : "false"));
      FileWrite(handle,section,"duplicate_timestamps",stats[i].duplicates);
      FileWrite(handle,section,"chronological_order_violations",stats[i].ordering_violations);
      FileWrite(handle,section,"invalid_ohlc_records",stats[i].invalid_ohlc);
      FileWrite(handle,section,"candidate_gaps",stats[i].candidate_gaps);
      FileWrite(handle,section,"completion_status",stats[i].status);
      FileWrite(handle,section,"retrieval_warnings",stats[i].warnings);
     }
   FileFlush(handle); FileClose(handle);
  }

void OnStart()
  {
   if(InpRequestedBars<1 || InpRequestedBars>MAX_TOTAL_BARS || InpBatchSize<1 || InpBatchSize>MAX_TOTAL_BARS ||
      InpMaxPagesPerTimeframe<1 || InpMaxPagesPerTimeframe>MAX_PAGES || InpMaxTotalBars<1 || InpMaxTotalBars>MAX_TOTAL_BARS ||
      InpRetryCount<1 || InpRetryCount>10 || InpRetryDelayMs<0 || InpRetryDelayMs>10000 ||
      InpTestStopAfterPages<0 || InpTestStopAfterPages>MAX_PAGES ||
      (InpTestStopAfterPages>0 && InpTestStopAfterPages>InpMaxPagesPerTimeframe) ||
      (InpTestStopAfterPages>0 && !IsSupportedTestStopTimeframe(InpTestStopTimeframe)))
     { Print("PULSE75 exporter: invalid pagination input bounds"); return; }
   string symbol=InpSymbol; if(symbol=="") symbol=_Symbol;
   if(symbol=="") { Print("PULSE75 exporter: no symbol selected"); return; }
   if(!EnsureFolder("PULSE75") || !EnsureFolder(OUTPUT_DIRECTORY) || !EnsureFolder(RESUME_DIRECTORY)) return;
   if(!SymbolSelect(symbol,true)) { Print("PULSE75 exporter: SymbolSelect failed for ",symbol,"; error=",GetLastError()); return; }
   int digits=(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS);
   if(digits<0 || digits>16) { Print("PULSE75 exporter: invalid symbol digits for ",symbol); return; }
   ENUM_TIMEFRAMES periods[TIMEFRAME_COUNT]={PERIOD_W1,PERIOD_D1,PERIOD_H4,PERIOD_H1,PERIOD_M15,PERIOD_M1};
   ExportStats stats[TIMEFRAME_COUNT]; datetime started=TimeCurrent();
   Print("PULSE75 export started: symbol=",symbol," pagination=",InpEnablePagination,
         " initial bars=",InpRequestedBars," batch=",InpBatchSize," max pages=",InpMaxPagesPerTimeframe,
         " max total=",InpMaxTotalBars," current bar=",InpIncludeCurrentBar,
         " timestamp basis=MT5 broker-server time");
   for(int i=0;i<TIMEFRAME_COUNT;i++)
     {
      ExportTimeframe(symbol,periods[i],digits,stats[i]);
      Print("PULSE75 export ",stats[i].timeframe,": status=",stats[i].status,
            " pages=",stats[i].pages_completed," bars=",stats[i].exported,
            " boundary=",stats[i].boundary_verified," termination=",stats[i].termination_reason,
            " attempts=",stats[i].attempts," retries=",stats[i].retries,
            " sync before=",stats[i].synchronized_before," sync after=",stats[i].synchronized_after,
            " warnings=",stats[i].warnings);
     }
   WriteMetadata(symbol,periods,stats,started);
   Print("PULSE75 history export finished. Files are in MQL5/Files/",OUTPUT_DIRECTORY);
  }
