#property strict
#property script_show_inputs
#property version   "1.000"
#property description "Independent raw MT5 tick diagnostic for two PULSE75 M1 gaps"

#define DIAGNOSTIC_SYMBOL "Volatility 75 Index"
#define OUTPUT_DIRECTORY "PULSE75\\diagnostics"
#define ERR_HISTORY_TIMEOUT_CODE 4403
#define ERR_HISTORY_SMALL_BUFFER_CODE 4407
#define ERR_NOT_ENOUGH_MEMORY_CODE 4004
#define MAX_ATTEMPTS 3
#define RETRY_DELAY_MS 1000

const ulong GAP1_FROM_MSC=1796522940000;
const ulong GAP1_TO_MSC  =1796523239999;
const ulong GAP2_FROM_MSC=1797124680000;
const ulong GAP2_TO_MSC  =1797125279999;

struct MinuteStats
  {
   long minute_start_msc;
   long tick_count;
   long first_tick_msc;
   long last_tick_msc;
   double first_bid;
   double first_ask;
   double last_bid;
   double last_ask;
  };

string MscText(const long value)
  {
   return StringFormat("%I64d",value);
  }

string BoolText(const bool value)
  {
   return (value ? "true" : "false");
  }

bool EnsureOutputDirectory()
  {
   string folders[2]={"PULSE75",OUTPUT_DIRECTORY};
   for(int i=0;i<ArraySize(folders);i++)
     {
      ResetLastError();
      if(FolderCreate(folders[i])) continue;
      ResetLastError();
      if(FileIsExist(folders[i])) continue;
      Print("PULSE75 gap diagnostic: cannot create ",folders[i],
            "; error=",GetLastError());
      return false;
     }
   return true;
  }

bool RetryableError(const int error_code)
  {
   // A timeout can be transient. Repeating a small-buffer result without
   // changing the dynamic-array capacity would not address its cause.
   return (error_code==ERR_HISTORY_TIMEOUT_CODE);
  }

void InitializeMinuteRows(MinuteStats &rows[],const int count,const long first_minute_msc)
  {
   ArrayResize(rows,count);
   for(int i=0;i<count;i++)
     {
      rows[i].minute_start_msc=first_minute_msc+(long)i*60000;
      rows[i].tick_count=0;
      rows[i].first_tick_msc=0;
      rows[i].last_tick_msc=0;
      rows[i].first_bid=0.0;
      rows[i].first_ask=0.0;
      rows[i].last_bid=0.0;
      rows[i].last_ask=0.0;
     }
  }

string InterpretResult(const int copied,const int error_code,const bool ordered,
                       const bool in_requested_range,const bool symbol_selected,
                       const long ticks_in_reported_gap)
  {
   if(!symbol_selected) return "SYMBOL_UNAVAILABLE_OR_NOT_SELECTED";
   if(error_code==ERR_NOT_ENOUGH_MEMORY_CODE)
      return "MEMORY_ERROR_INSUFFICIENT_EVIDENCE";
   if(error_code==ERR_HISTORY_TIMEOUT_CODE)
      return (copied>0 ? "PARTIAL_TICKS_HISTORY_TIMEOUT" :
                         "HISTORY_TIMEOUT_INSUFFICIENT_EVIDENCE");
   if(error_code==ERR_HISTORY_SMALL_BUFFER_CODE)
      return "SMALL_BUFFER_POSSIBLY_TRUNCATED_INSUFFICIENT_EVIDENCE";
   if(copied<0) return "RETRIEVAL_FAILED_INSUFFICIENT_EVIDENCE";
   if(!ordered) return "UNORDERED_TICKS_REVIEW_REQUIRED";
   if(!in_requested_range)
      return "POSSIBLE_TIME_BASIS_MISMATCH_OR_RANGE_ERROR";
   if(copied==0) return "NO_TICKS_RETURNED_NOT_PROOF_OF_ABSENCE";
   if(ticks_in_reported_gap>0) return "TICKS_IN_REPORTED_GAP_REVIEW_BAR_AGGREGATION";
   if(copied>0) return "TICKS_RETURNED_NONE_IN_REPORTED_GAP";
   return "TICKS_RETURNED";
  }

bool WriteSummaryRow(const int handle,const string gap_id,const ulong from_msc,
                     const ulong to_msc,const int copied,const int error_code,
                     const int attempts,const long tick_count,const long first_msc,
                     const long last_msc,const MqlTick &first_tick,
                     const MqlTick &last_tick,const bool ordered,
                     const bool in_requested_range,const long distinct_minutes,
                     const bool symbol_selected,const long ticks_in_reported_gap,
                     const string interpretation)
  {
   ResetLastError();
   uint bytes=FileWrite(handle,gap_id,DIAGNOSTIC_SYMBOL,MscText((long)from_msc),
      MscText((long)to_msc),"raw MT5 tick epoch representation (unconverted)",
      IntegerToString(copied),IntegerToString(error_code),IntegerToString(attempts),
      MscText(tick_count),MscText(first_msc),MscText(last_msc),
      (tick_count>0 ? DoubleToString(first_tick.bid,8) : ""),
      (tick_count>0 ? DoubleToString(first_tick.ask,8) : ""),
      (tick_count>0 ? IntegerToString((int)first_tick.flags) : ""),
      (tick_count>0 ? DoubleToString(last_tick.bid,8) : ""),
      (tick_count>0 ? DoubleToString(last_tick.ask,8) : ""),
      (tick_count>0 ? IntegerToString((int)last_tick.flags) : ""),
      BoolText(ordered),BoolText(in_requested_range),MscText(distinct_minutes),
      MscText(ticks_in_reported_gap),interpretation);
   if(bytes==0)
     {
      Print("PULSE75 gap diagnostic: summary CSV write failed; error=",GetLastError());
      return false;
     }
   return true;
  }

bool WriteMinuteRows(const int handle,const string gap_id,const ulong gap_from_msc,
                     const ulong gap_to_msc,const MinuteStats &rows[])
  {
   for(int i=0;i<ArraySize(rows);i++)
     {
      ResetLastError();
      uint bytes=FileWrite(handle,gap_id,DIAGNOSTIC_SYMBOL,
         MscText(rows[i].minute_start_msc),
         BoolText((ulong)rows[i].minute_start_msc>=gap_from_msc &&
                  (ulong)rows[i].minute_start_msc<gap_to_msc),
         MscText(rows[i].tick_count),
         MscText(rows[i].first_tick_msc),MscText(rows[i].last_tick_msc),
         (rows[i].tick_count>0 ? DoubleToString(rows[i].first_bid,8) : ""),
         (rows[i].tick_count>0 ? DoubleToString(rows[i].first_ask,8) : ""),
         (rows[i].tick_count>0 ? DoubleToString(rows[i].last_bid,8) : ""),
         (rows[i].tick_count>0 ? DoubleToString(rows[i].last_ask,8) : ""));
      if(bytes==0)
        {
         Print("PULSE75 gap diagnostic: details CSV write failed at minute ",
               MscText(rows[i].minute_start_msc),"; error=",GetLastError());
         return false;
        }
     }
   return true;
  }

void DiagnoseRange(const string gap_id,const ulong from_msc,const ulong to_msc,
                   const ulong reported_gap_from_msc,const ulong reported_gap_to_msc,
                   const bool symbol_selected,const int summary_handle,
                   const int details_handle)
  {
   MqlTick ticks[];
   ArraySetAsSeries(ticks,false);
   int copied=-1;
   int error_code=0;
   int attempts=0;
   for(int attempt=1;attempt<=MAX_ATTEMPTS;attempt++)
     {
      attempts=attempt;
      ArrayFree(ticks);
      ResetLastError();
      copied=CopyTicksRange(DIAGNOSTIC_SYMBOL,ticks,COPY_TICKS_ALL,from_msc,to_msc);
      error_code=GetLastError();
      if(copied>=0 || !RetryableError(error_code) || attempt==MAX_ATTEMPTS)
         break;
      Print("PULSE75 gap diagnostic: retrying ",gap_id," after error ",error_code,
            " (attempt ",attempt,")");
      Sleep(RETRY_DELAY_MS);
     }

   int array_count=ArraySize(ticks);
   long tick_count=(copied>0 ? (long)MathMin(copied,array_count) : 0);
   long first_msc=0,last_msc=0;
   long ticks_in_reported_gap=0;
   bool ordered=true;
   bool in_requested_range=true;
   MqlTick first_tick,last_tick;
   ZeroMemory(first_tick);
   ZeroMemory(last_tick);

   long first_minute=(long)(from_msc/60000)*60000;
   long last_minute=(long)(to_msc/60000)*60000;
   int minute_count=(int)((last_minute-first_minute)/60000)+1;
   MinuteStats minute_rows[];
   InitializeMinuteRows(minute_rows,minute_count,first_minute);

   if(tick_count>0)
     {
      first_tick=ticks[0];
      last_tick=ticks[(int)tick_count-1];
      first_msc=ticks[0].time_msc;
      last_msc=ticks[(int)tick_count-1].time_msc;
      long prior_msc=ticks[0].time_msc;
      for(int i=0;i<(int)tick_count;i++)
        {
         long tick_msc=ticks[i].time_msc;
         if(i>0 && tick_msc<prior_msc) ordered=false;
         prior_msc=tick_msc;
         if(tick_msc<(long)from_msc || tick_msc>(long)to_msc)
           {
            in_requested_range=false;
            continue;
           }
         if((ulong)tick_msc>=reported_gap_from_msc &&
            (ulong)tick_msc<reported_gap_to_msc)
            ticks_in_reported_gap++;
         long minute_start=(tick_msc/60000)*60000;
         int row_index=(int)((minute_start-first_minute)/60000);
         if(row_index<0 || row_index>=minute_count)
           {
            in_requested_range=false;
            continue;
           }
         if(minute_rows[row_index].tick_count==0)
           {
            minute_rows[row_index].first_tick_msc=tick_msc;
            minute_rows[row_index].first_bid=ticks[i].bid;
            minute_rows[row_index].first_ask=ticks[i].ask;
           }
         minute_rows[row_index].tick_count++;
         minute_rows[row_index].last_tick_msc=tick_msc;
         minute_rows[row_index].last_bid=ticks[i].bid;
         minute_rows[row_index].last_ask=ticks[i].ask;
        }
     }

   long distinct_minutes=0;
   for(int m=0;m<minute_count;m++)
      if(minute_rows[m].tick_count>0) distinct_minutes++;
   string interpretation=InterpretResult(copied,error_code,ordered,
      in_requested_range,symbol_selected,ticks_in_reported_gap);
   bool summary_ok=WriteSummaryRow(summary_handle,gap_id,from_msc,to_msc,copied,
      error_code,attempts,tick_count,first_msc,last_msc,first_tick,last_tick,
      ordered,in_requested_range,distinct_minutes,symbol_selected,
      ticks_in_reported_gap,interpretation);
   bool details_ok=WriteMinuteRows(details_handle,gap_id,reported_gap_from_msc,
                                   reported_gap_to_msc,minute_rows);

   Print("PULSE75 M1 gap diagnostic ",gap_id,": CopyTicksRange=",copied,
      " error=",error_code," attempts=",attempts," ticks=",tick_count,
      " ordered=",BoolText(ordered)," distinct_minutes=",MscText(distinct_minutes),
      " ticks_in_reported_gap=",MscText(ticks_in_reported_gap),
      " result=",interpretation,"; timestamps are raw MT5 tick epoch milliseconds");
   if(!summary_ok || !details_ok)
      Print("PULSE75 gap diagnostic: one or more CSV rows could not be written for ",gap_id);
  }

void OnStart()
  {
   ResetLastError();
   bool symbol_selected=SymbolSelect(DIAGNOSTIC_SYMBOL,true);
   int symbol_error=GetLastError();
   if(!symbol_selected)
      Print("PULSE75 gap diagnostic: SymbolSelect failed for ",DIAGNOSTIC_SYMBOL,
            "; error=",symbol_error);
   if(!EnsureOutputDirectory()) return;

   string summary_path=OUTPUT_DIRECTORY+"\\PULSE75_M1_gap_tick_summary.csv";
   string details_path=OUTPUT_DIRECTORY+"\\PULSE75_M1_gap_tick_details.csv";
   int summary_handle=FileOpen(summary_path,FILE_WRITE|FILE_CSV|FILE_ANSI,',');
   if(summary_handle==INVALID_HANDLE)
     {
      Print("PULSE75 gap diagnostic: cannot open summary CSV; error=",GetLastError());
      return;
     }
   int details_handle=FileOpen(details_path,FILE_WRITE|FILE_CSV|FILE_ANSI,',');
   if(details_handle==INVALID_HANDLE)
     {
      int file_error=GetLastError();
      FileClose(summary_handle);
      Print("PULSE75 gap diagnostic: cannot open details CSV; error=",file_error);
      return;
     }

   uint summary_header=FileWrite(summary_handle,"gap_id","symbol","requested_start_msc",
      "requested_end_msc","timestamp_basis","copyticksrange_return","getlasterror",
      "attempts","returned_tick_count","first_tick_msc","last_tick_msc",
      "first_tick_bid","first_tick_ask","first_tick_flags","last_tick_bid",
      "last_tick_ask","last_tick_flags","timestamps_ordered_non_decreasing",
      "ticks_within_requested_range","distinct_minute_buckets",
      "ticks_in_reported_missing_minutes","interpretation");
   uint details_header=FileWrite(details_handle,"gap_id","symbol","minute_start_msc",
      "is_reported_missing_minute","tick_count","first_tick_msc","last_tick_msc","first_observed_bid",
      "first_observed_ask","last_observed_bid","last_observed_ask");
   if(summary_header==0 || details_header==0)
     {
      int file_error=GetLastError();
      FileClose(summary_handle);
      FileClose(details_handle);
      Print("PULSE75 gap diagnostic: CSV header write failed; error=",file_error);
      return;
     }

   DiagnoseRange("GAP1",GAP1_FROM_MSC,GAP1_TO_MSC,1796523060000,1796523120000,
                 symbol_selected,
                 summary_handle,details_handle);
   DiagnoseRange("GAP2",GAP2_FROM_MSC,GAP2_TO_MSC,1797124800000,1797125160000,
                 symbol_selected,
                 summary_handle,details_handle);

   FileFlush(summary_handle);
   FileFlush(details_handle);
   FileClose(summary_handle);
   FileClose(details_handle);
   Print("PULSE75 M1 gap diagnostic finished. CSV files are in MQL5/Files/",
         OUTPUT_DIRECTORY);
  }
