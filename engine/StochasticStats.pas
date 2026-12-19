// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       StochasticStats
//  Purpose:    Reduces the runs of a stochastic calculation to statistics (mean, percentiles) and reads them back.
//  Form file:  none
//  Author:     Charles Heaps (leap@sei.org)
//  Copyright:  (c) Stockholm Environment Institute
//
//  Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in
//  compliance with the License. You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software distributed under the License is
//  distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and limitations under the License.
// =============================================================================

unit StochasticStats;

// Statistics of a stochastic calculation: the reduction of a base scenario's run
// bins into statistic bins, and the reading of those bins by the views.
//
// After a stochastic calculation every run scenario (StochasticRuns.pas) has a
// result bin per region. ReduceStochasticRuns turns them, for each base scenario
// and region, into one bin per statistic: mean, standard deviation, minimum,
// maximum and the percentiles 5, 10, 25, 50 (median), 75, 90 and 95. The bins
// have the ordinary LSB1 layout (CalcSparseBin.pas), one slot per result and one
// value per year, and are named ResultStats-S<base>R<region>Q<statistic>.bin, so
// the masks that save, copy and delete "Result*.bin" treat them like any result
// bin while the masks that look for scenario bins ("Results-S*R*.bin") pass them
// by. The run bins are read as a stream in slot order, all N at once, so a
// reduction needs memory for the statistic bins only, never for N run bins.
//
// Reading: ResultStatisticID says which statistic the views want (0 = the
// deterministic run, the ordinary bins). NewReadResult (engine/CalcResults.pas)
// asks ReadStatisticResult first when it is not 0, and falls back to the
// scenario's own bin when there is no statistic bin for it.
//
// CGH 2026-10-25

interface

uses
  Windows, SysUtils, Classes, Graphics, Generics.Collections, LEAPUtil, CalcSparseBin; // Graphics: LEAP2000.INC names colors

{$I LEAP2000.INC}

var
  // Which statistic the views read: rsDeterministic, or one of rsMean..rsP95
  ResultStatisticID: Integer = rsDeterministic;

function ResultStatisticName(const StatID: Integer): string;
function ResultStatisticAbbrev(const StatID: Integer): string;

function StatBinFileName(const Path: string; const ScenarioID, RegionID, StatID: Integer): string;
function ResolveStatBinFileName(const ScenarioID, RegionID, StatID: Integer): string; // '' when there is none

// The runs' own bins are kept after the reduction, renamed after the base scenario and the run
// (ResultRuns-S<base>R<region>K<run>.bin), so a view can make an exact statistic of any aggregate
// from the N run values. StochasticRunCount is the highest run number kept for a scenario and
// region, 0 when none. StatisticOfRuns is the statistic of a set of run values (it sorts Vals).
function RunBinFileName(const Path: string; const ScenarioID, RegionID, Run: Integer): string;
function StochasticRunCount(const ScenarioID, RegionID: Integer): Integer;
function ScenarioHasRuns(const ScenarioID: Integer): boolean; // kept run bins in any region: a histogram can show it
function FirstScenarioWithRuns: Integer; // the first scenario shown in results that has kept runs, else the first calculated one
// The samples of run Run of a base scenario (Stochastic.FlushVarySamples's lines, every region),
// kept beside the run's bins as ResultSamples-S<base>K<run>.bin; '' when there is none.
function SamplesFileName(const Path: string; const ScenarioID, Run: Integer): string;
function ResolveSamplesFileName(const ScenarioID, Run: Integer): string;
function StatisticOfRuns(var Vals: TDoubleArray; const StatID: Integer): Double;

// Does the open area hold statistic bins (from a stochastic calculation)? Cached; the cache
// clears whenever bins are made, deleted or closed.
function StochasticResultsPresent: boolean;
function StochasticRunsKept: boolean; // kept run bins (ResultRuns-*) exist in the area: histograms and exact totals are possible

const
  // A data variable's value in a run, kept in the run's bin so its statistics can be made: the
  // slot (BranchID, DataAsResultID, the data variable's ID, -1). A result ID below 250 that no
  // result uses; it is never listed as a result itself. CGH 2026-10-26
  DataAsResultID = 248;

// After a run's scenario has been calculated: the value in every scenario year of each data
// variable a Vary was sampled at (a key assumption, an activity level, ...) is written into the
// run's bins in the slot (branch, DataAsResultID, variable, -1). The run bins then carry it, the
// statistic bins get its statistics, and CalcResults.ReadResult serves a statistic of a data
// variable from there, so the Results view can put the Statistic dimension on it. RegionID -1
// means every region. CGH 2026-10-26
procedure WriteRunDataResults(const ScenarioID, RegionID: Integer);

// After a batch has been calculated, before its run bins are kept: the Indicator value of every
// Indicator branch in each run, written into the run's bin in the slot (branch, DataAsResultID,
// IndicatorID, -1). Indicators are calculated last of all, after IBC has read its results back
// (TranCalc.CalcIndicators), into the results table rather than the bins, and the run's rows of
// that table go when the run does; so they are copied into the bin here, where the statistics
// and the Results view's Statistic dimension find them like any sampled variable. CGH 2026-10-29
procedure WriteRunIndicatorResults;
// The same for one run in one region (-1: every region), in the parallel worker that calculated it,
// from the worker's own indicator pass. Returns how many bins were written. CGH 2026-10-31
function WriteRunIndicatorResultsForCell(const ScenarioID, RegionID: Integer): Integer;

// Roughly how many bytes Runs kept runs would take: Runs times the size of the current result
// bins of every scenario marked for results. 0 when nothing has been calculated yet.
function EstimateStochasticRunBytes(const Runs: Integer): Int64;

// The statistic's name as the API spells it (English, not translated), and the statistic for a
// name a script gives: English or translated name, abbreviation (P50, SD), or the number. -1 if none.
function ResultStatisticAPIName(const StatID: Integer): string;
function ResultStatisticFromName(const Name: string): Integer;

// The order the statistics are listed in, wherever a user picks or sees them (CGH 2026-10-26):
// Deterministic; Mean, Median, Standard Deviation, Minimum, Maximum; then the percentiles
// together from the 5th to the 95th. ResultStatisticDisplayOrder gives a statistic's position,
// ResultStatisticAtPosition the statistic at a position (0 .. rsP95). A menu puts a separator
// after Deterministic and after Maximum (ResultStatisticSeparatorAfter).
function ResultStatisticDisplayOrder(const StatID: Integer): Integer;
function ResultStatisticAtPosition(const Position: Integer): Integer;
function ResultStatisticSeparatorAfter(const StatID: Integer): boolean;

// The runs are calculated in batches. After each, KeepStochasticRunBins renames the
// run scenarios' bins to ResultRuns-S<base>R<r>K<k>.bin; when all batches are done,
// ReduceKeptRuns makes every base scenario's statistic bins from those files (and
// deletes them unless Gl.StochasticKeepRuns). BeginStochasticCalculation clears the
// earlier statistics and kept runs of the base scenarios about to be recalculated.
// Returns: how many bins were kept / how many (scenario, region) pairs were reduced.
procedure BeginStochasticCalculation(const Bases: TIntegerArray);
function KeepStochasticRunBins: Integer;
function ReduceKeptRuns: Integer;

// Delete the statistic bins of one scenario (-1: of every scenario) from the work
// folder, and stop those in the area folder from being read until the next save
// replaces them.
procedure DeleteStatisticBins(const ScenarioID: Integer);

// The value of one result in a statistic bin. Found is false when the scenario has
// no such bin; a missing slot or year in an existing bin reads as 0, like any bin.
function ReadStatisticResult(const ScenarioID, RegionID, StatID: Integer; const Slot: UInt64; const YearLocal: Integer; out Found: boolean): Double;
procedure ClearStatisticBinCache;

implementation

uses
  Math, gnugettext, ExpressionUnit, DM, CalcResults, CalcResultsQuery, Stochastic;

// ---------------------------------------------------------------------------
// Names
// ---------------------------------------------------------------------------

function ResultStatisticName(const StatID: Integer): string;
begin
  case StatID of
    rsDeterministic: Result := _('Deterministic');
    rsMean: Result := _('Mean');
    rsStdDev: Result := _('Standard Deviation');
    rsMin: Result := _('Minimum');
    rsMax: Result := _('Maximum');
    rsP5: Result := _('5th Percentile');
    rsP10: Result := _('10th Percentile');
    rsP25: Result := _('25th Percentile');
    rsMedian: Result := _('Median');
    rsP75: Result := _('75th Percentile');
    rsP90: Result := _('90th Percentile');
    rsP95: Result := _('95th Percentile');
  else
    Result := '';
  end;
end;

function ResultStatisticAPIName(const StatID: Integer): string;
begin
  case StatID of
    rsDeterministic: Result := 'Deterministic';
    rsMean: Result := 'Mean';
    rsStdDev: Result := 'Standard Deviation';
    rsMin: Result := 'Minimum';
    rsMax: Result := 'Maximum';
    rsP5: Result := '5th Percentile';
    rsP10: Result := '10th Percentile';
    rsP25: Result := '25th Percentile';
    rsMedian: Result := 'Median';
    rsP75: Result := '75th Percentile';
    rsP90: Result := '90th Percentile';
    rsP95: Result := '95th Percentile';
  else
    Result := '';
  end;
end;

function ResultStatisticFromName(const Name: string): Integer;
var
  q, v: Integer;
  N: string;
begin
  Result := -1;
  N := Trim(Name);
  if N = '' then
    exit;
  if TryStrToInt(N, v) and (v >= rsDeterministic) and (v <= rsP95) then
    exit(v);
  for q := rsDeterministic to rsP95 do
    if SameText(N, ResultStatisticAPIName(q)) or SameText(N, ResultStatisticName(q)) or SameText(N, ResultStatisticAbbrev(q)) then
      exit(q);
  // a few more spellings
  if SameText(N, 'StdDev') or SameText(N, 'Std Dev') or SameText(N, 'Standard Dev') then
    Result := rsStdDev
  else if SameText(N, 'Min') then
    Result := rsMin
  else if SameText(N, 'Max') then
    Result := rsMax
  else if SameText(N, 'P50') then
    Result := rsMedian
  else if SameText(N, 'Det') then
    Result := rsDeterministic;
end;

const
  StatisticDisplayOrder: array [0 .. rsP95] of Integer = (rsDeterministic, rsMean, rsMedian, rsStdDev, rsMin, rsMax, rsP5, rsP10, rsP25, rsP75, rsP90, rsP95);

function ResultStatisticDisplayOrder(const StatID: Integer): Integer;
var
  i: Integer;
begin
  for i := 0 to rsP95 do
    if StatisticDisplayOrder[i] = StatID then
      exit(i);
  Result := StatID; // a run (rsRunBase + k) or anything unknown keeps its own number
end;

function ResultStatisticAtPosition(const Position: Integer): Integer;
begin
  if (Position >= 0) and (Position <= rsP95) then
    Result := StatisticDisplayOrder[Position]
  else
    Result := Position;
end;

function ResultStatisticSeparatorAfter(const StatID: Integer): boolean;
begin
  Result := (StatID = rsDeterministic) or (StatID = rsMax);
end;

function ResultStatisticAbbrev(const StatID: Integer): string;
begin
  case StatID of
    rsDeterministic: Result := _('Det');
    rsMean: Result := _('Mean');
    rsStdDev: Result := _('SD');
    rsMin: Result := _('Min');
    rsMax: Result := _('Max');
    rsP5: Result := 'P5';
    rsP10: Result := 'P10';
    rsP25: Result := 'P25';
    rsMedian: Result := 'P50';
    rsP75: Result := 'P75';
    rsP90: Result := 'P90';
    rsP95: Result := 'P95';
  else
    Result := '';
  end;
end;

function _Percentile(const Sorted: TDoubleArray; const P: Double): Double; forward;

// ---------------------------------------------------------------------------
// Files
// ---------------------------------------------------------------------------

var
  // Area-folder statistic bins deleted this session: they must read as absent
  // until a save replaces the area's bins (see LEAPUtil's FAreaBinShadows).
  FStatShadows: TStringList = nil;

function StatBinFileName(const Path: string; const ScenarioID, RegionID, StatID: Integer): string;
begin
  Result := IncludeTrailingPathDelimiter(Path) + Format('ResultStats-S%dR%dQ%d.bin', [ScenarioID, RegionID, StatID]);
end;

function _Shadowed(const FileName: string): boolean;
var
  ix: Integer;
begin
  Result := (FStatShadows <> nil) and FStatShadows.Find(LowerCase(ExtractFileName(FileName)), ix);
end;

procedure _Shadow(const FileName: string);
begin
  if FStatShadows = nil then
    begin
      FStatShadows := TStringList.Create;
      FStatShadows.Sorted := true;
      FStatShadows.Duplicates := dupIgnore;
      FStatShadows.CaseSensitive := false;
    end;
  FStatShadows.Add(LowerCase(ExtractFileName(FileName)));
end;

function ResolveStatBinFileName(const ScenarioID, RegionID, StatID: Integer): string;
var
  AreaName: string;
begin
  Result := StatBinFileName(Gl.WorkPath, ScenarioID, RegionID, StatID);
  if FileExists(Result) then
    exit;
  Result := '';
  if not BinsKeptInAreaFolder then
    exit;
  AreaName := StatBinFileName(Gl.AreaPath, ScenarioID, RegionID, StatID);
  if FileExists(AreaName) and (not _Shadowed(AreaName)) then
    Result := AreaName;
end;

function RunBinFileName(const Path: string; const ScenarioID, RegionID, Run: Integer): string;
begin
  Result := IncludeTrailingPathDelimiter(Path) + Format('ResultRuns-S%dR%dK%d.bin', [ScenarioID, RegionID, Run]);
end;

function ResolveRunBinFileName(const ScenarioID, RegionID, Run: Integer): string;
var
  AreaName: string;
begin
  Result := RunBinFileName(Gl.WorkPath, ScenarioID, RegionID, Run);
  if FileExists(Result) then
    exit;
  Result := '';
  if not BinsKeptInAreaFolder then
    exit;
  AreaName := RunBinFileName(Gl.AreaPath, ScenarioID, RegionID, Run);
  if FileExists(AreaName) and (not _Shadowed(AreaName)) then
    Result := AreaName;
end;

function SamplesFileName(const Path: string; const ScenarioID, Run: Integer): string;
begin
  Result := IncludeTrailingPathDelimiter(Path) + Format('ResultSamples-S%dK%d.bin', [ScenarioID, Run]);
end;

function ResolveSamplesFileName(const ScenarioID, Run: Integer): string;
var
  AreaName: string;
begin
  Result := SamplesFileName(Gl.WorkPath, ScenarioID, Run);
  if FileExists(Result) then
    exit;
  Result := '';
  if not BinsKeptInAreaFolder then
    exit;
  AreaName := SamplesFileName(Gl.AreaPath, ScenarioID, Run);
  if FileExists(AreaName) and (not _Shadowed(AreaName)) then
    Result := AreaName;
end;

function _HighestRun(const Folder, Prefix: string; const SkipShadowed: boolean): Integer;
// the largest K among Folder\<Prefix>K<k>.bin
var
  SR: TSearchRec;
  K: Integer;
  N: string;
begin
  Result := 0;
  if FindFirst(IncludeTrailingPathDelimiter(Folder) + Prefix + 'K*.bin', faAnyFile, SR) = 0 then
    begin
      repeat
        if (not SkipShadowed) or (not _Shadowed(SR.Name)) then
          begin
            N := ChangeFileExt(SR.Name, '');
            N := Copy(N, Length(Prefix) + 2, MaxInt); // after the K
            if TryStrToInt(N, K) and (K > Result) then
              Result := K;
          end;
      until FindNext(SR) <> 0;
      FindClose(SR);
    end;
end;

function ScenarioHasRuns(const ScenarioID: Integer): boolean;
var
  r: Integer;
begin
  Result := false;
  for r := 0 to High(UsedRegionArray) do
    if StochasticRunCount(ScenarioID, UsedRegionArray[r]) > 0 then
      Exit(true);
end;

function FirstScenarioWithRuns: Integer;
var
  s: Integer;
begin
  for s := 0 to High(ScenarioArray) do
    if ScenarioArray[s].IncludeInResults and ScenarioHasRuns(ScenarioArray[s].ID) then
      Exit(ScenarioArray[s].ID);
  Result := GetFirstCalcScenarioID;
end;

function StochasticRunCount(const ScenarioID, RegionID: Integer): Integer;
var
  Prefix: string;
begin
  Prefix := Format('ResultRuns-S%dR%d', [ScenarioID, RegionID]);
  Result := _HighestRun(Gl.WorkPath, Prefix, false);
  if (Result = 0) and BinsKeptInAreaFolder then
    Result := _HighestRun(Gl.AreaPath, Prefix, true);
end;

procedure _DeleteByMask(const Folder, Mask: string; const ShadowOnly: boolean);
var
  SR: TSearchRec;
begin
  if FindFirst(IncludeTrailingPathDelimiter(Folder) + Mask, faAnyFile, SR) = 0 then
    begin
      repeat
        if ShadowOnly then
          _Shadow(SR.Name)
        else
          SysUtils.DeleteFile(IncludeTrailingPathDelimiter(Folder) + SR.Name);
      until FindNext(SR) <> 0;
      FindClose(SR);
    end;
end;

procedure DeleteStatisticBins(const ScenarioID: Integer);
var
  StatMask, RunMask, SampleMask: string;
begin
  if ScenarioID < 0 then
    begin
      StatMask := 'ResultStats-S*.bin';
      RunMask := 'ResultRuns-S*.bin';
      SampleMask := 'ResultSamples-S*.bin';
    end
  else
    begin
      StatMask := Format('ResultStats-S%dR*.bin', [ScenarioID]);
      RunMask := Format('ResultRuns-S%dR*.bin', [ScenarioID]);
      SampleMask := Format('ResultSamples-S%dK*.bin', [ScenarioID]);
    end;
  _DeleteByMask(Gl.WorkPath, StatMask, false);
  _DeleteByMask(Gl.WorkPath, RunMask, false);
  _DeleteByMask(Gl.WorkPath, SampleMask, false);
  _DeleteByMask(Gl.WorkPath, 'Samples-S*.bin', false); // cell files of runs that never got kept
  if BinsKeptInAreaFolder then
    begin
      _DeleteByMask(Gl.AreaPath, StatMask, true);
      _DeleteByMask(Gl.AreaPath, RunMask, true);
      _DeleteByMask(Gl.AreaPath, SampleMask, true);
    end;
  ClearStatisticBinCache;
end;

function StatisticOfRuns(var Vals: TDoubleArray; const StatID: Integer): Double;
var
  i, n: Integer;
  Sum, Mean: Double;
begin
  Result := 0;
  n := Length(Vals);
  if n = 0 then
    exit;
  case StatID of
    rsMean, rsStdDev:
      begin
        Sum := 0;
        for i := 0 to n - 1 do
          Sum := Sum + Vals[i];
        Mean := Sum / n;
        if StatID = rsMean then
          Result := Mean
        else if n > 1 then
          begin
            Sum := 0;
            for i := 0 to n - 1 do
              Sum := Sum + Sqr(Vals[i] - Mean);
            Result := Sqrt(Sum / (n - 1));
          end;
      end;
    rsMin, rsMax, rsP5, rsP10, rsP25, rsMedian, rsP75, rsP90, rsP95:
      begin
        TArray.Sort<Double>(Vals);
        case StatID of
          rsMin: Result := Vals[0];
          rsMax: Result := Vals[n - 1];
          rsP5: Result := _Percentile(Vals, 5);
          rsP10: Result := _Percentile(Vals, 10);
          rsP25: Result := _Percentile(Vals, 25);
          rsMedian: Result := _Percentile(Vals, 50);
          rsP75: Result := _Percentile(Vals, 75);
          rsP90: Result := _Percentile(Vals, 90);
          rsP95: Result := _Percentile(Vals, 95);
        end;
      end;
  end;
end;

// ---------------------------------------------------------------------------
// Streaming reader of an LSB1 bin, in slot order (the file's order)
// ---------------------------------------------------------------------------

type
  TSparseBinReader = class
  private
    FStream: TBufferedFileStream;
    FSlotsLeft: Int64;
    FYearCount, FBitmapBytes: Integer;
    FLayout: Byte;
    FBitmap: TBytes;
    FAtEnd: boolean;
    FHasEntry: boolean; // Slot / Values hold an entry not yet consumed
    FSlot: UInt64;
    FValues: TDoubleArray; // one per year, 0 where absent
  public
    constructor Create(const FileName: string);
    destructor Destroy; override;
    // Read the next entry into Slot / Values. False at the end.
    function Next: boolean;
    property AtEnd: boolean read FAtEnd;
    property HasEntry: boolean read FHasEntry;
    property Slot: UInt64 read FSlot;
    property Values: TDoubleArray read FValues;
    property YearCount: Integer read FYearCount;
  end;

constructor TSparseBinReader.Create(const FileName: string);
var
  Magic: array [0 .. 3] of AnsiChar;
  Ver, YearCt, YearOfs, Res32: UInt32;
  SlotCt, Res64: UInt64;
  B: array [0 .. 3] of Byte; // payload format, layout, compression, flags
begin
  inherited Create;
  FStream := TBufferedFileStream.Create(FileName, fmOpenRead or fmShareDenyNone, 1 shl 20);
  FStream.ReadBuffer(Magic, 4);
  if (Magic[0] <> 'L') or (Magic[1] <> 'S') or (Magic[2] <> 'B') or (Magic[3] <> '1') then
    raise Exception.CreateFmt('Not a result bin: %s', [FileName]);
  FStream.ReadBuffer(Ver, 4);
  if Ver <> cSparseBinVersion then
    raise Exception.CreateFmt('Result bin version %d is not supported: %s', [Ver, FileName]);
  FStream.ReadBuffer(SlotCt, 8);
  FStream.ReadBuffer(YearCt, 4);
  FStream.ReadBuffer(YearOfs, 4);
  FStream.ReadBuffer(B, 4);
  if (B[0] <> 0) or (B[1] > 1) or (B[2] <> 0) then
    raise Exception.CreateFmt('Result bin layout is not supported: %s', [FileName]);
  FStream.ReadBuffer(Res32, 4);
  FStream.ReadBuffer(Res64, 8);
  FStream.ReadBuffer(Res64, 8);
  FLayout := B[1];
  FYearCount := Integer(YearCt);
  FBitmapBytes := (FYearCount + 7) div 8;
  SetLength(FBitmap, FBitmapBytes);
  SetLength(FValues, FYearCount);
  FSlotsLeft := Int64(SlotCt);
  FAtEnd := FSlotsLeft <= 0;
end;

destructor TSparseBinReader.Destroy;
begin
  FStream.Free;
  inherited;
end;

function TSparseBinReader.Next: boolean;
var
  y: Integer;
  V: Double;
begin
  Result := false;
  FHasEntry := false;
  if FAtEnd then
    exit;
  FStream.ReadBuffer(FSlot, 8);
  if FLayout = 1 then
    begin
      FStream.ReadBuffer(FBitmap[0], FBitmapBytes);
      for y := 0 to FYearCount - 1 do
        if (FBitmap[y shr 3] and (Byte(1) shl (y and 7))) <> 0 then
          begin
            FStream.ReadBuffer(V, 8);
            FValues[y] := V;
          end
        else
          FValues[y] := 0;
    end
  else
    begin
      FStream.ReadBuffer(FValues[0], FYearCount * SizeOf(Double));
      for y := 0 to FYearCount - 1 do
        if FValues[y] = BinNoResValue then
          FValues[y] := 0;
    end;
  Dec(FSlotsLeft);
  FAtEnd := FSlotsLeft <= 0;
  FHasEntry := true;
  Result := true;
end;

// ---------------------------------------------------------------------------
// Reduction
// ---------------------------------------------------------------------------

function _Percentile(const Sorted: TDoubleArray; const P: Double): Double;
// Linear interpolation between the closest ranks (the usual spreadsheet rule)
var
  Pos, Frac: Double;
  Lo: Integer;
begin
  if Length(Sorted) = 1 then
    exit(Sorted[0]);
  Pos := P / 100 * (High(Sorted));
  Lo := Trunc(Pos);
  if Lo >= High(Sorted) then
    exit(Sorted[High(Sorted)]);
  Frac := Pos - Lo;
  Result := Sorted[Lo] + Frac * (Sorted[Lo + 1] - Sorted[Lo]);
end;

procedure _ReduceOne(const BaseID, RegionID: Integer; const RunFiles: TArray<string>; out Slots: Integer);
var
  Readers: array of TSparseBinReader;
  Stats: array [rsMean .. rsP95] of TSparseRegion;
  i, y, n, q, YearCount: Integer;
  MinSlot: UInt64;
  AnyLeft: boolean;
  Vals, Sorted: TDoubleArray;
  Sum, Mean, SumSq: Double;
begin
  Slots := 0;
  n := Length(RunFiles);
  SetLength(Readers, n);
  for q := rsMean to rsP95 do
    Stats[q] := nil;
  try
    for i := 0 to n - 1 do
      Readers[i] := TSparseBinReader.Create(RunFiles[i]);
    YearCount := Readers[0].YearCount;
    for q := rsMean to rsP95 do
      Stats[q] := TSparseRegion.Create(YearCount, gl.YearOffset);
    SetLength(Vals, n);
    SetLength(Sorted, n);
    // prime every reader
    for i := 0 to n - 1 do
      Readers[i].Next;
    repeat
      // the smallest slot any reader is at
      AnyLeft := false;
      MinSlot := 0;
      for i := 0 to n - 1 do
        if Readers[i].HasEntry then
          begin
            if (not AnyLeft) or (Readers[i].Slot < MinSlot) then
              MinSlot := Readers[i].Slot;
            AnyLeft := true;
          end;
      if not AnyLeft then
        break;
      Inc(Slots);
      for y := 0 to YearCount - 1 do
        begin
          Sum := 0;
          for i := 0 to n - 1 do
            begin
              if Readers[i].HasEntry and (Readers[i].Slot = MinSlot) then
                Vals[i] := Readers[i].Values[y]
              else
                Vals[i] := 0; // absent in this run: reads as 0
              Sum := Sum + Vals[i];
            end;
          Mean := Sum / n;
          SumSq := 0;
          for i := 0 to n - 1 do
            SumSq := SumSq + Sqr(Vals[i] - Mean);
          Move(Vals[0], Sorted[0], n * SizeOf(Double));
          TArray.Sort<Double>(Sorted);
          Stats[rsMean].WriteValue(MinSlot, y, Mean);
          if n > 1 then
            Stats[rsStdDev].WriteValue(MinSlot, y, Sqrt(SumSq / (n - 1)))
          else
            Stats[rsStdDev].WriteValue(MinSlot, y, 0);
          Stats[rsMin].WriteValue(MinSlot, y, Sorted[0]);
          Stats[rsMax].WriteValue(MinSlot, y, Sorted[n - 1]);
          Stats[rsP5].WriteValue(MinSlot, y, _Percentile(Sorted, 5));
          Stats[rsP10].WriteValue(MinSlot, y, _Percentile(Sorted, 10));
          Stats[rsP25].WriteValue(MinSlot, y, _Percentile(Sorted, 25));
          Stats[rsMedian].WriteValue(MinSlot, y, _Percentile(Sorted, 50));
          Stats[rsP75].WriteValue(MinSlot, y, _Percentile(Sorted, 75));
          Stats[rsP90].WriteValue(MinSlot, y, _Percentile(Sorted, 90));
          Stats[rsP95].WriteValue(MinSlot, y, _Percentile(Sorted, 95));
        end;
      // advance every reader that was at this slot
      for i := 0 to n - 1 do
        if Readers[i].HasEntry and (Readers[i].Slot = MinSlot) then
          Readers[i].Next; // HasEntry goes false once the file is exhausted
    until false;
    for q := rsMean to rsP95 do
      Stats[q].SaveToFile(StatBinFileName(Gl.WorkPath, BaseID, RegionID, q));
  finally
    for i := 0 to n - 1 do
      Readers[i].Free;
    for q := rsMean to rsP95 do
      Stats[q].Free;
  end;
end;

procedure BeginStochasticCalculation(const Bases: TIntegerArray);
var
  i: Integer;
begin
  for i := 0 to High(Bases) do
    DeleteStatisticBins(Bases[i]);
  // the run-value files of the forecasts go with them
  for i := 0 to High(Bases) do
    begin
      SysUtils.DeleteFile(IncludeTrailingPathDelimiter(Gl.WorkPath) + Format('ResultRunValues-S%d.bin', [Bases[i]]));
      if BinsKeptInAreaFolder then
        _Shadow(Format('ResultRunValues-S%d.bin', [Bases[i]]));
    end;
end;

function _IndicatorBranches: TIntegerArray;
// the Indicator branches, as TranCalc.MakeIndicatorBranches lists them for the calculation
var
  i: Integer;
begin
  SetLength(Result, 0);
  for i := 0 to High(BranchArray) do
    if BranchArray[i].BranchType = BTypeIndicator then
      Result := Result + [BranchArray[i].BranchID];
end;

function _WriteRunIndicatorsInto(const ScenarioID, RegionID: Integer; const IndicBranches: TIntegerArray): boolean;
// One run's indicator values, from this process's results table, into its bin for one region
var
  i, y: Integer;
  Fn: string;
  SR: TSparseRegion;
  Slot: UInt64;
  V: Double;
begin
  Result := false;
  Fn := ResolveBinFileName(ScenarioID, RegionID);
  if (Fn = '') or (not FileExists(Fn)) then
    exit;
  SR := TSparseRegion.Create(gl.BinFileRecSize, gl.YearOffset);
  try
    try
      SR.LoadFromFile(Fn, true);
      for i := 0 to High(IndicBranches) do
        if FastIsBranchVisible(IndicBranches[i], RegionID) then
          begin
            Slot := UInt64(GetBVEEPos(IndicBranches[i], DataAsResultID, IndicatorID, -1, true));
            for y := gl.BaseYear to gl.EndYear do // the base years too (2026-10-31)
              if IsResultYear(y) then
                begin
                  V := CalcReadNonBinaryResult(IndicBranches[i], RegionID, ScenarioID, y, -IndicatorID, -1);
                  SR.WriteValue(Slot, y - gl.YearOffset, V);
                end;
          end;
      SR.SaveToFile(Fn);
      Result := true;
    except
      on E: Exception do
        LogMsg(Format('Stochastic: indicators could not be written into run bin %s: %s', [Fn, E.Message]));
    end;
  finally
    SR.Free;
  end;
end;

procedure WriteRunIndicatorResults;
var
  k, r, N: Integer;
  IndicBranches: TIntegerArray;
begin
  if not gl.IncIndicators then
    exit;
  IndicBranches := _IndicatorBranches;
  if Length(IndicBranches) = 0 then
    exit;
  N := 0;
  for k := 0 to High(ScenarioArray) do
    if ((ScenarioArray[k].Status and scstatStochastic) <> 0) and ScenarioArray[k].IncludeInResults and (not ScenarioArray[k].IndicatorsInBin) then
      for r := 0 to High(UsedRegionArray) do
        if _WriteRunIndicatorsInto(ScenarioArray[k].ID, UsedRegionArray[r], IndicBranches) then
          Inc(N);
  if N > 0 then
    LogMsgDetail(Format('Stochastic: %d indicators written into %d run bins.', [Length(IndicBranches), N]));
end;

function WriteRunIndicatorResultsForCell(const ScenarioID, RegionID: Integer): Integer;
var
  r: Integer;
  IndicBranches: TIntegerArray;
begin
  Result := 0;
  if not gl.IncIndicators then
    exit;
  IndicBranches := _IndicatorBranches;
  if Length(IndicBranches) = 0 then
    exit;
  if RegionID >= 0 then
    begin
      if _WriteRunIndicatorsInto(ScenarioID, RegionID, IndicBranches) then
        Inc(Result);
    end
  else
    for r := 0 to High(UsedRegionArray) do
      if _WriteRunIndicatorsInto(ScenarioID, UsedRegionArray[r], IndicBranches) then
        Inc(Result);
end;

function KeepStochasticRunBins: Integer;
var
  k, r: Integer;
  Fn, Kept, Folder: string;
  SR: TSearchRec;
  Lines, Part: TStringList;
  Failed: boolean;
begin
  Result := 0;
  Folder := IncludeTrailingPathDelimiter(Gl.WorkPath);
  for k := 0 to High(ScenarioArray) do
    if (ScenarioArray[k].Status and scstatStochastic) <> 0 then
      begin
        // A run whose calculation failed (its IncludeInResults was cleared when the failure was
        // recorded) has a bin written up to where it stopped: not a result of the model, so it is
        // left out of the statistics, bin and samples alike. CGH 2026-10-29
        Failed := not ScenarioArray[k].IncludeInResults;
        if Failed then
          LogMsg(Format('Stochastic: run %d of "%s" failed and is left out of the statistics.', [ScenarioArray[k].RunIndex, GetScenario(ScenarioArray[k].ParentID).Name]));
        for r := 0 to High(UsedRegionArray) do
          begin
            Fn := ResolveBinFileName(ScenarioArray[k].ID, UsedRegionArray[r]);
            if not FileExists(Fn) then
              continue;
            if Failed then
              begin
                System.SysUtils.DeleteFile(Fn);
                continue;
              end;
            Kept := RunBinFileName(Gl.WorkPath, ScenarioArray[k].ParentID, UsedRegionArray[r], ScenarioArray[k].RunIndex);
            if MoveFileEx(PChar(Fn), PChar(Kept), MOVEFILE_REPLACE_EXISTING) then
              Inc(Result)
            else
              LogMsg(Format('Stochastic: could not keep run bin %s as %s', [Fn, Kept]));
          end;
        // the run's samples: one file per cell (Samples-S<run scenario>C<cell>.bin), joined into one per run
        if FindFirst(Folder + Format('Samples-S%dC*.bin', [ScenarioArray[k].ID]), faAnyFile, SR) = 0 then
          begin
            Lines := TStringList.Create;
            Part := TStringList.Create;
            try
              repeat
                if not Failed then
                  begin
                    Part.LoadFromFile(Folder + SR.Name);
                    Lines.AddStrings(Part);
                  end;
                System.SysUtils.DeleteFile(Folder + SR.Name);
              until FindNext(SR) <> 0;
              FindClose(SR);
              if not Failed then
                begin
                  Kept := SamplesFileName(Gl.WorkPath, ScenarioArray[k].ParentID, ScenarioArray[k].RunIndex);
                  Lines.SaveToFile(Kept);
                end;
            finally
              Part.Free;
              Lines.Free;
            end;
          end;
      end;
  ClearStatisticBinCache;
end;

function ReduceKeptRuns: Integer;
var
  s, r, Slots: Integer;
  BaseID: Integer;
  RunFiles: TArray<string>;
  SR: TSearchRec;
  Folder, Prefix: string;
  T0: UInt64;
begin
  Result := 0;
  T0 := GetTickCount64;
  Folder := IncludeTrailingPathDelimiter(Gl.WorkPath);
  for s := 0 to High(ScenarioArray) do
    begin
      if ((ScenarioArray[s].Status and scstatStochastic) <> 0) or IsCA(ScenarioArray[s].ID) then
        continue;
      BaseID := ScenarioArray[s].ID;
      for r := 0 to High(UsedRegionArray) do
        begin
          Prefix := Format('ResultRuns-S%dR%dK', [BaseID, UsedRegionArray[r]]);
          SetLength(RunFiles, 0);
          if FindFirst(Folder + Prefix + '*.bin', faAnyFile, SR) = 0 then
            begin
              repeat
                SetLength(RunFiles, Length(RunFiles) + 1);
                RunFiles[High(RunFiles)] := Folder + SR.Name;
              until FindNext(SR) <> 0;
              FindClose(SR);
            end;
          if Length(RunFiles) = 0 then
            continue; // this scenario was not calculated this time: its statistics stand
          _ReduceOne(BaseID, UsedRegionArray[r], RunFiles, Slots);
          if not Gl.StochasticKeepRuns then
            _DeleteByMask(Gl.WorkPath, Prefix + '*.bin', false);
          Inc(Result);
          LogMsgDetail(Format('Stochastic: scenario %d region %d: %d runs reduced over %d results.', [BaseID, UsedRegionArray[r], Length(RunFiles), Slots]));
        end;
    end;
  ClearStatisticBinCache;
  if Result > 0 then
    LogMsg(Format('Stochastic: statistics made for %d scenario-regions in %.1f seconds.', [Result, (GetTickCount64 - T0) / 1000]));
end;

// ---------------------------------------------------------------------------
// Reading
// ---------------------------------------------------------------------------

var
  // (scenario, region, statistic) -> the loaded bin, or nil when there is none
  FStatBins: TDictionary<string, TSparseRegion> = nil;

function _Key(const ScenarioID, RegionID, StatID: Integer): string;
begin
  Result := Format('%d|%d|%d', [ScenarioID, RegionID, StatID]);
end;

var
  FPresence: Integer = -1; // -1 unknown, 0 none, 1 present
  FRunsKept: Integer = -1;

procedure WriteRunDataResults(const ScenarioID, RegionID: Integer);
var
  Sites: TArray<TVarySite>;
  i, r, y, ScaleID, UnitID, DenomUnitID: Integer;
  UnitString: string;
  V: Double;
  Written: TDictionary<string, boolean>;

  function _UsesScript(const BranchID, VariableID, RegID: Integer): boolean;
  // The expression runs a script (CALL). A parallel worker has no LEAP object to run one with,
  // so the run would fail; on one processor a script evaluated for every year of every run
  // (Asiana's BaselineMortality makes hundreds of API calls a year) takes minutes a run. Such a
  // variable's spread is not recorded. CGH 2026-10-29
  var
    Expr, cID: string;
    FromS, FromR, fnID, nError: Integer;
  begin
    Result := false;
    Expr := GetExpression(BranchID, VariableID, RegID, ScenarioID, FromS, FromR);
    while Pos(fnPrefix, Expr) > 0 do
      begin
        cID := GetFnIDFromCompiledCode(fnPrefix, Expr);
        System.Val(Trim(cID), fnID, nError);
        if (nError = 0) and (fnID = ScriptCallFnCode) then
          Exit(true);
        Expr := StringReplace(Expr, fnPrefix + cID, '', [rfReplaceAll, rfIgnoreCase]);
      end;
  end;

  procedure _Write(const BranchID, VariableID, RegID: Integer);
  var
    Key: string;
    y: Integer;
  begin
    Key := Format('%d|%d|%d', [BranchID, VariableID, RegID]);
    if Written.ContainsKey(Key) then
      exit;
    Written.Add(Key, true);
    if _UsesScript(BranchID, VariableID, RegID) then
      begin
        LogMsg(Format('Stochastic: the spread of %s is not recorded: its expression runs a script.', [GetFullBranchName(BranchID) + ':' + GetVariableName(VariableID)]));
        exit;
      end;
    try
      datamodule1.GetDataUnit(BranchID, 0, VariableID, ScaleID, UnitID, DenomUnitID, UnitString);
      for y := gl.BaseYear to gl.EndYear do // the base years too: a run draws its samples there as well (2026-10-31)
        begin
          V := GetResult(BranchID, VariableID, RegID, ScenarioID, y) * DataScaleFactor(ScaleID);
          NewWriteResult(BranchID, RegID, ScenarioID, y, DataAsResultID, VariableID, -1, V);
        end;
    except
      on E: Exception do // one variable that cannot be read must not end the run
        LogMsg(Format('Stochastic: the spread of %s could not be recorded: %s', [GetFullBranchName(BranchID) + ':' + GetVariableName(VariableID), E.Message]));
    end;
  end;

begin
  Sites := VarySampleSites;
  if Length(Sites) = 0 then
    exit;
  Written := TDictionary<string, boolean>.Create;
  try
    // every data variable a Vary was sampled at
    for i := 0 to High(Sites) do
      begin
        if (RegionID >= 0) and (Sites[i].RegionID <> RegionID) then
          continue;
        if (Sites[i].BranchID <= 0) or (Sites[i].VariableID <= 0) then
          continue;
        if not datamodule1.IsValidLEAPVar(Sites[i].BranchID, ScenarioID, Sites[i].VariableID) then
          continue;
        _Write(Sites[i].BranchID, Sites[i].VariableID, Sites[i].RegionID);
      end;
    // and every key assumption: one that only refers to a varying input varies with it, and
    // its spread is as much a result of the runs as that of any other branch. CGH 2026-10-28
    for i := 0 to High(BranchArray) do
      if (BranchArray[i].BranchType = BTypeKeyAssumption) and datamodule1.IsValidLEAPVar(BranchArray[i].BranchID, ScenarioID, DMDActivityLevelID) then
        for r := 0 to High(UsedRegionArray) do
          if (RegionID < 0) or (UsedRegionArray[r] = RegionID) then
            _Write(BranchArray[i].BranchID, DMDActivityLevelID, UsedRegionArray[r]);
  finally
    Written.Free;
  end;
end;

function StochasticRunsKept: boolean;
var
  SR: TSearchRec;
begin
  if FRunsKept < 0 then
    begin
      FRunsKept := 0;
      if FindFirst(IncludeTrailingPathDelimiter(Gl.WorkPath) + 'ResultRuns-S*.bin', faAnyFile, SR) = 0 then
        begin
          FRunsKept := 1;
          FindClose(SR);
        end
      else if BinsKeptInAreaFolder and (FindFirst(IncludeTrailingPathDelimiter(Gl.AreaPath) + 'ResultRuns-S*.bin', faAnyFile, SR) = 0) then
        begin
          repeat
            if not _Shadowed(SR.Name) then
              FRunsKept := 1;
          until (FRunsKept = 1) or (FindNext(SR) <> 0);
          FindClose(SR);
        end;
    end;
  Result := FRunsKept = 1;
end;

function EstimateStochasticRunBytes(const Runs: Integer): Int64;
var
  s, r: Integer;
  Fn: string;
  SR: TSearchRec;
begin
  Result := 0;
  if Runs <= 0 then
    exit;
  for s := 0 to High(ScenarioArray) do
    if ScenarioArray[s].IncludeInResults and (not IsCA(ScenarioArray[s].ID)) and ((ScenarioArray[s].Status and scstatStochastic) = 0) then
      for r := 0 to High(UsedRegionArray) do
        begin
          Fn := ResolveBinFileName(ScenarioArray[s].ID, UsedRegionArray[r]);
          if FindFirst(Fn, faAnyFile, SR) = 0 then
            begin
              Result := Result + SR.Size;
              FindClose(SR);
            end;
        end;
  Result := Result * Runs;
end;

function StochasticResultsPresent: boolean;
var
  SR: TSearchRec;
begin
  if FPresence < 0 then
    begin
      FPresence := 0;
      if FindFirst(IncludeTrailingPathDelimiter(Gl.WorkPath) + 'ResultStats-S*.bin', faAnyFile, SR) = 0 then
        begin
          FPresence := 1;
          FindClose(SR);
        end
      else if BinsKeptInAreaFolder and (FindFirst(IncludeTrailingPathDelimiter(Gl.AreaPath) + 'ResultStats-S*.bin', faAnyFile, SR) = 0) then
        begin
          repeat
            if not _Shadowed(SR.Name) then
              FPresence := 1;
          until (FPresence = 1) or (FindNext(SR) <> 0);
          FindClose(SR);
        end;
    end;
  Result := FPresence = 1;
end;

procedure ClearStatisticBinCache;
var
  SR: TSparseRegion;
begin
  FPresence := -1;
  FRunsKept := -1;
  if FStatBins = nil then
    exit;
  for SR in FStatBins.Values do
    SR.Free;
  FStatBins.Clear;
end;

function ReadStatisticResult(const ScenarioID, RegionID, StatID: Integer; const Slot: UInt64; const YearLocal: Integer; out Found: boolean): Double;
var
  K, Fn: string;
  SR: TSparseRegion;
  V: Double;
begin
  Result := 0;
  Found := false;
  if ((StatID < rsMean) or (StatID > rsP95)) and (StatID <= rsRunBase) then
    exit;
  if FStatBins = nil then
    FStatBins := TDictionary<string, TSparseRegion>.Create;
  K := _Key(ScenarioID, RegionID, StatID);
  if not FStatBins.TryGetValue(K, SR) then
    begin
      SR := nil;
      if StatID > rsRunBase then
        Fn := ResolveRunBinFileName(ScenarioID, RegionID, StatID - rsRunBase)
      else
        Fn := ResolveStatBinFileName(ScenarioID, RegionID, StatID);
      if Fn <> '' then
        begin
          SR := TSparseRegion.Create(gl.BinFileRecSize, gl.YearOffset);
          try
            SR.LoadFromFile(Fn, true);
          except
            on E: Exception do
              begin
                LogMsg(Format('Stochastic: could not read %s: %s', [Fn, E.Message]));
                FreeAndNil(SR);
              end;
          end;
        end;
      FStatBins.Add(K, SR);
    end;
  if SR = nil then
    exit;
  Found := true;
  V := SR.ReadValue(Slot, YearLocal);
  if V <> BinNoResValue then
    Result := V;
end;

initialization

finalization
  ClearStatisticBinCache;
  FreeAndNil(FStatBins);
  FreeAndNil(FStatShadows);

end.
