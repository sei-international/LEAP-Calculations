// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       Results
//  Purpose:    Data module for results held in tables, and the queries that total them.
//  Form file:  Results.dfm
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

unit Results;

// ---------------------------------------------------------------------------
// Results module — TResultsModule TDataModule for NexusDB results tables,
// charting, aggregation queries, and results viewer UI.
//
// PR-3 extraction: All standalone binary results I/O functions (WriteResult,
// ReadResult, NewWriteResult, NewReadResult, InitBinaryResults, OpenBinary-
// Results, CloseBinaryResults, DeleteBinaryResults, LoadResults, SaveResults,
// ZapWasReadResults, WriteResultZeros, GetBinFilePos, CleanUnusedBinary-
// Results) have been moved to CalcResults.pas. The calc engine files
// (ExpressionUnit, TranCalc, DemandCalc) now use CalcResults instead of
// this unit. TResultsModule methods and IDE-side functions remain here.
//
// Non-binary result writes/reads (table path in WriteResult/ReadResult)
// are now routed through ICalcResultsQuery (CalcResultsQuery.pas), with
// the IDE adapter in CalcResultsQueryImpl.pas delegating to this module.
// ---------------------------------------------------------------------------

interface

{$I LEAPDEFINES.INC}

uses
  System.Generics.Collections, // the per-run cells of a stochastic statistic (TRunCell). CGH 2026-10-25
  // --- Shared (IDE + LEAPCalc) ---
  Windows, Messages, SysUtils, Classes, Graphics, System.UITypes, Dialogs,
  Db, Math,
  SEInxTable, gnugettext, LeapUtil, Variants, nxdb, nxllComponent,
  nxsdServerEngine, nxsrServerEngine, nxseAutoComponent
  // --- View/chart types: TeeChart (IDE) or LEAPViewTypes stubs (worker) ---
  {$IFDEF LEAPGUI}
  , TaskDialog
  {$ELSE}
  , LEAPViewTypes
  {$ENDIF}
  // --- IDE-only (LEAPGUI); omitted from LEAPCalc link ---
  {$IFDEF LEAPGUI}
  , Controls, Forms, StdCtrls, wwdbcomb, comctrls, Clipbrd, Vcl.VirtualImageList,
  VCLTee.Chart, VCLTee.Series, VCLTee.TeEngine, Vcl.Styles.Utils.SysControls,
  CodeSiteLogging, ImageLists
  {$ENDIF};

// No extended run-time type information for the classes of this unit: nothing looks their methods up by
// name, and without it the linker can leave out methods a program does not call. OpenCode phase 5
{$RTTI EXPLICIT METHODS([]) PROPERTIES([]) FIELDS([])}

type
  TRunCell = record
    RV, PY: TDoubleArray; // ResultVal and PYVal, one per run
  end;

  // Results view cache: the cube one chart or table was drawn from (MakeCube's output), with
  // what the pipeline worked out on the way, kept so that showing the same thing again reads no
  // bin and aggregates nothing. CGH 2026-10-27
  // One row of results as a map reads it (a region, what is on the X axis, the value). Kept with a
  // remembered results table so that a map shown again need not read its results again. CGH 2026-12-11
  TMapRow = record
    XAxis, Legend: integer;
    Val: double;
  end;
  TMapRowArray = TArray<TMapRow>;

  TCubeCacheEntry = class
    CubeVal: T2DimDoubleArray;
    CubeRow, CubeCol, CubeRowHead, CubeColHead, ExpCubeRow: TStringList;
    RegArray: TIntegerArray;
    RunCells: TDictionary<Int64, TRunCell>; // nil when the view needed no per-run values
    TableFactor: double;
    TableScaleIndex, UnitID, ResultUnitClass, RegionGrouping: integer;
    ChartType: TLEAPChartType;
    NumericFormat, EffectsID, ParentBranchID, ReportDepth, YearID: integer; // options the pipeline may put right on a miss
    Stackable, AreaLines: boolean;
    UnitString: string; // a data variable's unit text, worked out from the rows on a miss
    Key: string; // the key it is kept under
    DimVisible: TArray<boolean>; // DimensionArray[].LComponentVisible, which NewMakeResultsQuery works out
    IsTimeSeries, UseDev: boolean; // also NewMakeResultsQuery's
    MapRows: TMapRowArray; // a map's rows (see TMapRow); HasMapRows: they were kept
    HasMapRows: boolean;
    constructor Create;
    destructor Destroy; override;
  end;

  TResultsModule = class(TDataModule)
    Results: TnxTable;
    EnvResults: TnxTable;
    ZapQuery: TnxQuery;
    ResQuery: TnxQuery;
    ResultsBranchID: TIntegerField;
    ResultsScenarioID: TSmallintField;
    ResultsRegionID: TSmallintField;
    ResultsYearID: TSmallintField;
    ResultsVariableID: TSmallintField;
    ResultsExtraDimID1: TSmallintField;
    EnvResultsBranchID: TIntegerField;
    EnvResultsScenarioID: TSmallintField;
    EnvResultsRegionID: TSmallintField;
    EnvResultsYearID: TSmallintField;
    EnvResultsVariableID: TSmallintField;
    EnvResultsExtraDimID1: TSmallintField;
    EnvResultsExtraDimID2: TSmallintField;
    EnvResultsResultValue: TFloatField;
    ResultsResultValue: TFloatField;
    BatchTable: TnxTable;
    BatchTableBranchID: TIntegerField;
    BatchTableScenarioID: TIntegerField;
    BatchTableVariableID: TIntegerField;
    BatchTableRegionID: TIntegerField;
    BatchTableYearID: TIntegerField;
    BatchTableExtraID1: TIntegerField;
    BatchTableXAxis: TIntegerField;
    BatchTableLegend: TIntegerField;
    BatchTableExtraID2: TIntegerField;
    BatchTableResultVal: TFloatField;
    BatchTableResultVal2: TFloatField;
    BatchTablePYVal: TFloatField;
    BatchTableScDiffVal: TFloatField;
    procedure DataModuleCreate(Sender: TObject);
    procedure DataModuleDestroy(Sender: TObject);

  public
    // Not named in the form file, so public: the linker can then leave out the ones a program does not call. OpenCode phase 4
    procedure ZapResults(PathName: string; ScenarioID: integer; RegionID: integer = -1);
    function GetOneYearAggResult(const BranchID, ScenarioID, RegionID, VariableID, DimType1, DimType2, DimVal1, DimVal2, YearID: integer): double;
    function GetOneYearAggResult2(const BranchID, ScenarioID, RegionID, VariableID, DimType1, DimType2, DimVal1, DimVal2, YearID, FromUnitID, ToUnitID: integer): double;
    function GetOneYearAggResultFromQuery(const BranchID, ScenarioID, RegionID, ResultVariableID: integer; DT1, DT2, DimVal1, DimVal2, YearID: integer): double;
    function GetAggResultsFromRuns(const BranchID, ScenarioID, RegionID, VariableID, DimType1, DimType2, DimVal1, DimVal2, FirstYear, LastYear: integer; out Vals: TDoubleArray): boolean;
    procedure ZapResultsStructure;

  private

    { Private declarations }
  public
    { Public declarations }
    // one aggregated (X axis, legend) cell of the Results view, with its value in every kept run
    FRunCells: TDictionary<Int64, TRunCell>;
    FRunPass: integer; // > 0 while ReadBatchWithStatistic reads run k: the batch reads that run's bins
    // the Results view cache (TCubeCacheEntry): a hit makes the batch read a no-op and replaces
    // MakeCube with the kept cube; FCubeHit steers the stages between, which then see empty tables
    FCubeCache: TObjectDictionary<string, TCubeCacheEntry>;
    FCubeCacheOrder: TList<string>; // keys, least recently used first
    FCubeHit: boolean;
    FCubeHitEntry: TCubeCacheEntry;
    FCubeKey: string; // the key of the read in progress, for the store after MakeCube
    FCubePreKey: string; // the key before the read, which may put options right: an alias of FCubeKey
    FCubeAlias: TDictionary<string, string>; // key as loaded (a favorite) -> key as the pipeline leaves it
    FCubeEarlyKey: string; // the key when the view's update began (CubeCacheWillHit): an alias of FCubeKey too
    FCubeWillHitEntry: TCubeCacheEntry; // the entry CubeCacheWillHit found
    procedure ClearResultsCache;
    procedure SaveDataAsResults(BranchID, VariableID, ScenarioID, RegionID, YearID: integer);
  end;

procedure FillYearTable;
procedure FillVintageTable;

// NEMO aggregate-query row cache. While active, GetOneYearAggResultFromQuery caches the
// device-row set per distinct SQL (which depends only on branch/variable/dimension filters,
// not region or year), so repeated reads during NEMO optimization-data writing don't re-run
// the same query. Enable around a read-only burst only; results must be static. CGH 2026-06-27
procedure BeginNEMOAggCache;
procedure EndNEMOAggCache;
// Empties the row cache and makes the next use rebuild it: at the start of every calculation and
// when an area closes, since the rows belong to one area's ResultsStructure table and the
// generation counter does not move for those events (bug 545). CGH 2026-11-03
procedure ResetAggRowCache;


// Standalone binary results I/O functions have been extracted to CalcResults.pas.
// Units that call WriteResult, ReadResult, NewWriteResult, NewReadResult,
// InitBinaryResults, OpenBinaryResults, CloseBinaryResults, etc. should
// add CalcResults to their uses clause.

var
  ResultsModule: TResultsModule;
  lFirstTimeInResults: boolean = true;

type
  TNEMOAggRow = record
    BranchID, ExtraID1, ExtraID2: integer;
  end;
  TNEMOAggRowArray = array of TNEMOAggRow;

  // Self-sufficiency over several regions at once. The stored values are each region's own percentages,
  // which cannot be added: two regions at 50% are not 100% self-sufficient together. Value gives, in
  // place of a stored row, the row's part of the regions' joint figure, so that the rows a reader adds
  // up (the fuels below a branch, in every region of the set) come to the regions' production divided
  // by the regions' requirements. Start says which regions are read together; not Active for fewer than
  // two, and the reader then uses the stored values as before. CGH 2026-12-18
  TSelfSuffAcross = record
    Active: boolean;
    Regions: TIntegerArray;
    // the regions' requirements by resource fuel, kept for each scenario, year and statistic asked for
    KeySc, KeyY, KeySt: TIntegerArray;
    Req: array of TDoubleArray;
    procedure Start(const VariableID: integer; const TheRegions: TIntegerArray);
    function Value(const BranchID, RegionID, ScenarioID, YearID, FuelID: integer): double;
  end;

  // The other percent results of Transformation: capacity factor, efficiency, load factor and the two
  // reserve margins. Stored one per process or module and region, they cannot be added either: read
  // for several processes or regions together, the figure is their average, each weighted by what its
  // percentage is a percentage of. Weight gives that: capacity for a capacity factor or load factor,
  // feedstock input for an efficiency, peak load for a reserve margin. CGH 2026-12-18
  TRatioAcross = record
    Active: boolean;
    VariableID, WeightVarID, WeightE2: integer;
    // the stored rows of the weight result at or below each branch asked for
    RowBranch: TIntegerArray;
    RowList: array of TNEMOAggRowArray;
    // for the caller: the total weight and the number of members of each set it has added up
    Sums, Counts: TDictionary<string, double>;
    procedure Start(const AVariableID: integer);
    procedure Done;
    function Weight(const BranchID, RegionID, ScenarioID, YearID: integer): double;
  end;

function IsRatioResult(const VariableID: integer): boolean;

var
  CurrentEffectUnitClass: integer;
  BranchList: string;
  MainQuery: TnxQuery;
  // Key assumptions and indicators in Results view: the leaf clicked, whose units pick the
  // neighbors charted with it, and the last parent/variable pair shown, so the stacked-or-line
  // default is applied on a fresh selection only. CGH 2026-10-16
  DataUnitRefBranchID: integer = 0;
  LastDataParentID: integer = -1;
  LastDataVarID: integer = 0;


implementation

uses
  {$IFDEF LEAPGUI}LEAPUtilGUI, {$ENDIF}StochasticStats, // ResultStatisticID, DeleteStatisticBins. CGH 2026-10-25
  // --- Shared (IDE + LEAPCalc) ---
  DictionaryModule, DM, ExpressionUnit,
  System.Win.Registry, CalcResults, Generics.Collections, System.Hash, System.Diagnostics
  // --- IDE-only (LEAPGUI); omitted from LEAPCalc link ---
  {$IFDEF LEAPGUI}
  , ResultsGUI // the parts of this unit that only the LEAP program uses
  , DictionaryModuleGUI
  , DMGUI
  , MainForm, ResultsForm
  {$ENDIF};


{$R *.DFM}

var
  NEMOAggCache: TDictionary<string, TNEMOAggRowArray> = nil; // keyed by query SQL text. CGH 2026-06-27
  NEMOAggCacheOn: boolean = false;
  // The ResultsStructureGeneration the rows were read under. The rows a query
  // returns depend on the ResultsStructure table alone, which changes only when
  // SaveResultDictionary writes it (between scenarios) or the results are
  // zapped, so rows read under the same generation are exactly what the query
  // would return again. CGH 2026-10-22
  NEMOAggCacheGen: Integer = -1;

// Is the row cache in force? During NEMO input writing as before, and now for
// the WHOLE of a calculation. An expression that reads a calculated result
// (Africa's Exogenous Capacity through LagTotalCapacity) is evaluated once per
// calculation, and every year of it ran this SQL query again for the same rows:
// 12,260 reads at 0.7 ms each, 8.6 s of a 46 s warm calculation of Africa 3.0,
// for rows that had not changed. CGH 2026-10-22
// -------------------------------------------------------------------------------------------------
//  Says whether the rows found by a results query are being remembered for reuse, which they are
//  while NEMO's input is written and throughout a calculation. Empties what is remembered when the
//  structure of the results has changed.
// -------------------------------------------------------------------------------------------------
function AggRowCacheActive: boolean;
begin
  result := NEMOAggCacheOn or gl.CalculatingLEAP;
  if result then
    begin
      if NEMOAggCache = nil then
        NEMOAggCache := TDictionary<string, TNEMOAggRowArray>.Create;
      if NEMOAggCacheGen <> ResultsStructureGeneration then
        begin
          NEMOAggCache.Clear;
          NEMOAggCacheGen := ResultsStructureGeneration;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Switches on the remembering of query rows while the input for NEMO is written.
// -------------------------------------------------------------------------------------------------
procedure BeginNEMOAggCache;
begin
  NEMOAggCacheOn := true;
  AggRowCacheActive; // creates or refreshes the dictionary
end;

// -------------------------------------------------------------------------------------------------
//  Switches off the remembering of query rows asked for by BeginNEMOAggCache. The rows are kept,
//  because a calculation may still be using them.
// -------------------------------------------------------------------------------------------------
procedure EndNEMOAggCache;
begin
  NEMOAggCacheOn := false;
  // Kept, not freed: a calculation may still be running and reusing it, and
  // outside one the generation check empties it before any use. The rows are a
  // few integers per distinct query.
end;

// -------------------------------------------------------------------------------------------------
//  Empties the remembered query rows.
// -------------------------------------------------------------------------------------------------
procedure ResetAggRowCache;
begin
  if NEMOAggCache <> nil then
    NEMOAggCache.Clear;
  NEMOAggCacheGen := -1;
end;


// -------------------------------------------------------------------------------------------------
//  Empties the table that records which results exist (the results structure) and the dictionary
//  built from it, so that the next calculation starts from nothing.
// -------------------------------------------------------------------------------------------------
procedure TResultsModule.ZapResultsStructure;

var
  Q: TnxQuery;

begin
  with datamodule1 do
    begin
      // Stage C5: gl.MaxBVEEIndex retired (sequential allocator gone since B3).
      if ResultDictionary <> nil then
        ResultDictionary.Clear;
      ResetSavedResultStructure;
      Inc(ResultsStructureGeneration);
      Q := TnxQuery.Create(nil);
      try
        Q.Database := datamodule1.nxDatabase;
        Q.SQL.Add(Format('DELETE FROM %s', ['ResultsStructure']));
        Q.ExecSQL;
      finally
        Q.Free;
      end;
      gl.EConstCount := 0;
      gl.EConstRefCount := 0;
      gl.EComplexCount := 0;
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Creates the query that the results module uses for its look-ups.
// -------------------------------------------------------------------------------------------------
procedure TResultsModule.DataModuleCreate(Sender: TObject);
begin
  MainQuery := TnxQuery.Create(ResultsModule);
  MainQuery.Name := 'MainQuery';
  MainQuery.Database := datamodule1.nxDatabase;
end;

// -------------------------------------------------------------------------------------------------
//  Frees the results module's query and what it has remembered about results.
// -------------------------------------------------------------------------------------------------
procedure TResultsModule.DataModuleDestroy(Sender: TObject);
begin
  MainQuery.Close;
  MainQuery.Free;
  ClearResultsCache;
end;


// CleanUnusedBinaryResults — moved to CalcResults.pas

// All standalone binary results I/O functions (CloseBinaryResults,
// OpenBinaryResults, InitBinaryResults, DeleteBinaryResults, GetBinFilePos,
// LoadResults, SaveResults, ZapWasReadResults, NewWriteResult, NewReadResult,
// WriteResultZeros, WriteResult, ReadResult) have been moved to CalcResults.pas.

// -------------------------------------------------------------------------------------------------
//  Makes the table of years match the area's planning period: removes years outside it and adds any
//  that are missing.
// -------------------------------------------------------------------------------------------------
procedure FillYearTable;

var
  temptable: TSEInxTable;
  LastYear, y: integer;

begin
  if (Length(ScenarioArray) = 1) then
    LastYear := gl.FirstScenarioYear - 1
  else
    LastYear := gl.EndYear;
  temptable := TSEInxTable.Create(nil);
  with temptable do
    try
      Database := datamodule1.nxDatabase;
      TableName := 'Years';
      try
        Open;
        // first go through and delete any years not in planning period
        First;
        while not EOF do
          if not Between(fieldByName(YearIDString).AsInteger, gl.baseYear, LastYear) then
            delete
          else
            next;
        // second add any years in planning period not in table
        for y := gl.baseYear to LastYear do
          if not Locate(YearIDString, y, []) then
            begin
              insert;
              fieldByName(YearIDString).AsInteger := y;
              fieldByName(NameString).AsInteger := y;
              fieldByName('ShowResults').AsBoolean := true;
              Post;
            end
          else
            begin
              Edit;
              fieldByName('ShowResults').AsBoolean := true;
              Post;
            end;
      finally
        Close;
      end;
    finally
      Free;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Makes the table of vintage years match the area's years.
// -------------------------------------------------------------------------------------------------
procedure FillVintageTable;

var
  temptable: TSEInxTable;
  y: integer;

begin
  temptable := TSEInxTable.Create(nil);
  with temptable do
    try
      Database := datamodule1.nxDatabase;
      TableName := 'Vintage';
      try
        Open;
        First;
        for y := gl.baseYear - gl.MaxLifeCycleYears to gl.EndYear do
          if not Locate('VintageID', y, []) then
            begin
              insert;
              fieldByName('VintageID').AsInteger := y;
              fieldByName(NameString).AsInteger := y;
              fieldByName('ShowResults').AsBoolean := true;
              Post;
            end;
      finally
        Close;
      end;
    finally
      Free;
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Deletes calculated results: those of one scenario, optionally of one region only, or all of
//  them. Removes the results files, the statistics of stochastic runs and the saved solver log that
//  belong to them.
// -------------------------------------------------------------------------------------------------
procedure TResultsModule.ZapResults(PathName: string; ScenarioID: integer; RegionID: integer = -1);

var
  DefDir, wherestr: string;
  s, r: integer;
  ZapQuery: TnxQuery;
  TempDatabase: TnxDatabase;
  ra, era, sda, tda: boolean;
  fn: string;

begin
  // CGH 2026-08-10: expression-value-cache investigation. A region's bins have
  // been going missing after a cached recalculation -- written by one
  // calculation, gone after the next, absent from both the work folder and the
  // area folder. This says who deleted them.
  LogMsgDetail(Format('ZapResults: scenario %d region %d (path "%s") calculating=%s',
                [ScenarioID, RegionID, PathName, BoolToStr(gl.CalculatingLEAP, True)]));
  // A saved Optimization Monitor log describes a calculation whose results are
  // being thrown away, so it goes with them. Showing last week's solver output
  // beside freshly calculated results would be worse than showing none.
  // Scenario-scoped, matching this routine; RegionID is irrelevant because a
  // NEMO run covers every calculated region in one solve.
  ZapSavedOptimizationLog(ScenarioID);
  // Stochastic: a scenario's statistic bins describe the results being thrown away
  if IsCA(ScenarioID) then
    DeleteStatisticBins(-1)
  else
    DeleteStatisticBins(ScenarioID);
  Inc(ResultsStructureGeneration); // the results tables may be replaced below
  // Release any open binary-result file handles before deleting the .bin files. Viewing results opens a
  // handle per scenario/region (and small all-in-memory models leave the handle open after caching), so
  // without this the DeleteFile calls below fail with "used by another process" and stale .bin files are
  // left behind - which then read back as zero results after a recalculation. Skip while a calculation is
  // running: the engine holds the bins open for writing, and the only in-calc caller (CalcZapResults for an
  // optimized scenario) must not have its live handles closed under it - its DeleteFiles harmlessly no-ops
  // on the still-open files exactly as before. CGH 2026-06-30
  if IsCA(ScenarioID) and (not gl.CalculatingLEAP) then
    CloseBinaryResults;
  // Shadowing mirrors each delete below. Under read-in-place the area folder
  // still holds the saved bins, so deleting only the work-folder copies would
  // let the discarded results reappear on the next read. We shadow rather
  // than delete them because the area folder must not be altered until the
  // user saves - a zap followed by "close without saving" has to leave the
  // saved results intact. The save path deletes the shadowed ones.
  if IsCA(ScenarioID) and (RegionID = -1) then // delete all results
    begin
      DeleteFiles(gl.WorkPath, 'Result*.bin');
      ShadowAllAreaBins;
      // Every bin has just gone, so no scenario/region is calculated any more and the
      // in-memory flags have to say so. SetCalculatedFlags runs BEFORE this wipe and
      // leaves RegIsCalculated true for any cell whose bin existed at that moment; the
      // engine then reads those flags and skips it, so a cell deleted here is never
      // rebuilt and its results are silently lost. That is how editing one region's
      // data made that region's results disappear: it was recalculated first, judged
      // up to date by the next flags pass, and then wiped by this delete with nothing
      // left to schedule it. CGH 2026-08-10
      for s := 0 to High(ScenarioArray) do
        for r := 0 to High(ScenarioArray[s].RegIsCalculated) do
          ScenarioArray[s].RegIsCalculated[r] := false;
    end
  else if IsCA(ScenarioID) then // delete all results for that region
    begin
      for s := 0 to High(ScenarioArray) do
        begin
          fn := Format('Results-S%dR%d.bin', [CurrentAccountsID, RegionID]);
          MyDeleteFile(gl.WorkPath + fn);
        end;
      ShadowAreaBin(CurrentAccountsID, RegionID);
    end;

  if FileExists(PathName + 'results.nx1') and FileExists(PathName + 'envresults.nx1') and FileExists(PathName + 'scenariodata.nx1') and FileExists(PathName + 'staticdata.nx1') then
    begin
      ra := Results.active;
      Results.Close;

      era := EnvResults.active;
      EnvResults.Close;

      Dictionary.CloseSessionFiles;
      DefDir := gl.DefaultPath;
      // Replacing the two tables with the empty copies from the default folder is
      // quicker than deleting their rows -- but only when those copies are there to
      // put back. Delete first and the tables are simply gone, and the DELETE below
      // fails with "Unable to open table: results", which is what killed every
      // worker in bug 584 (a worker has no gl.DefaultPath). With no replacements the
      // rows are deleted from the existing tables instead, which is slower but ends
      // in the same empty tables. CGH 2026-11-09
      if IsCA(ScenarioID) and (RegionID = -1) then
        begin
          if (DefDir <> '') and FileExists(DefDir + 'envresults.nx1') and FileExists(DefDir + 'results.nx1') then
            begin
              MyDeleteFile(PathName + 'envresults.nx1');
              MyDeleteFile(PathName + 'results.nx1');
              SimpleCopyFile(DefDir + 'envresults.nx1', PathName + 'envresults.nx1');
              SimpleCopyFile(DefDir + 'results.nx1', PathName + 'results.nx1');
            end
          else
            LogMsg(Format('ZapResults: no default results tables at "%s" - deleting rows from the existing tables instead', [DefDir]));
        end;

      ZapQuery := TnxQuery.Create(nil);
      ZapQuery.Timeout := 30000; // 30 secs timeout
      TempDatabase := TnxDatabase.Create(nil);

      // Capture the current open-state before we close these core tables so we can restore it
      // in the finally below. If a DELETE throws (e.g. lock/timeout on a large model), the tables
      // must still be reopened - otherwise the app is left with scenariodata/staticdata closed and
      // the next calculation crashes immediately in InitFuels (EDatabaseError "closed dataset"),
      // as reported in bug #236. CGH 2026-07-02
      sda := datamodule1.scenariodata.active;
      tda := datamodule1.staticdata.active;
      try

        TempDatabase.session := Dictionary.nxSession;
        TempDatabase.AliasPath := PathName;
        ZapQuery.Database := TempDatabase;

        datamodule1.scenariodata.Close;
        datamodule1.staticdata.Close;

        with ZapQuery do
          begin
            wherestr := '';
            if not IsCA(ScenarioID) then
              wherestr := Format('(ScenarioID = %d) AND (VariableID <> %d) AND (VariableID <> %d)', [ScenarioID, TRNOptimizedDispatchTimeGJID, TRNOptimizedStorageTimeGJID]);
            if (RegionID <> -1) then
              begin
                if wherestr <> '' then
                  wherestr := wherestr + ' AND ';
                wherestr := wherestr + Format('(RegionID = %d)', [RegionID]);
              end;
            if wherestr <> '' then
              wherestr := 'WHERE ' + wherestr;
            SQL.Text := 'DELETE FROM results ' + wherestr;
            ZapQuery.ExecSQL;
            SQL.Text := 'DELETE FROM envresults ' + wherestr;
            ZapQuery.ExecSQL;
          end;
        TempDatabase.Close;
      finally
        Results.active := ra;
        EnvResults.active := era;
        datamodule1.scenariodata.active := sda;
        datamodule1.staticdata.active := tda;
        ZapQuery.Free;
        TempDatabase.Free;
      end;
    end;
end;


var
  // SaveDataAsResults is called for every year of a branch in turn (CalcIndicators, UpdateDataAsResults):
  // the unit of the last branch and variable, so it is looked up once per branch rather than once
  // per value. Trusted only while the model's data are unchanged (Gl.ModelDataVersion). CGH 2026-10-29
  LastUnitBranchID: integer = -1;
  LastUnitVariableID: integer = -1;
  LastUnitVersion: int64 = -1;
  LastUnitScaleID: integer = 0;

// -------------------------------------------------------------------------------------------------
//  Saves the value of a data variable for one branch, scenario, region and year as a result, so
//  that it can be shown in the Results view.
// -------------------------------------------------------------------------------------------------
procedure TResultsModule.SaveDataAsResults(BranchID, VariableID, ScenarioID, RegionID, YearID: integer);

// save data vars in a format that can be used in results view

var
  theval: double;
  ScaleID, UnitID, DenomUnitID, sID: integer;
  UnitString: string;

begin
  Assert(VariableID < 0, 'VariableID is not negative in SaveDataAsResults');
  sID := ScenarioID;
  if (YearID < gl.FirstScenarioYear) and (not GetScenario(ScenarioID).OverrideCurrentAccounts) then
    sID := CurrentAccountsID;
  if (BranchID = LastUnitBranchID) and (VariableID = LastUnitVariableID) and (Gl.ModelDataVersion = LastUnitVersion) then
    ScaleID := LastUnitScaleID
  else
    begin
      datamodule1.GetDataUnit(BranchID, 0, -VariableID, ScaleID, UnitID, DenomUnitID, UnitString);
      LastUnitBranchID := BranchID;
      LastUnitVariableID := VariableID;
      LastUnitVersion := Gl.ModelDataVersion;
      LastUnitScaleID := ScaleID;
    end;
  theval := GetResult(BranchID, -VariableID, RegionID, sID, YearID) * DataScaleFactor(ScaleID);
  WriteResult(BranchID, RegionID, ScenarioID, YearID, VariableID, -1, -1, theval);
end;



// -------------------------------------------------------------------------------------------------
//  Forgets the results tables that the Results view had remembered.
// -------------------------------------------------------------------------------------------------
procedure TResultsModule.ClearResultsCache;
begin
  FCubeHit := false;
  FCubeHitEntry := nil;
  FreeAndNil(FCubeCache);
  FreeAndNil(FCubeCacheOrder);
  FreeAndNil(FCubeAlias);
end;

// -------------------------------------------------------------------------------------------------
//  Creates one remembered results table with its empty lists of rows and columns.
// -------------------------------------------------------------------------------------------------
constructor TCubeCacheEntry.Create;
begin
  inherited;
  CubeRow := TStringList.Create;
  CubeCol := TStringList.Create;
  CubeRowHead := TStringList.Create;
  CubeColHead := TStringList.Create;
  ExpCubeRow := TStringList.Create;
end;

// -------------------------------------------------------------------------------------------------
//  Frees the lists of one remembered results table.
// -------------------------------------------------------------------------------------------------
destructor TCubeCacheEntry.Destroy;
begin
  CubeRow.Free;
  CubeCol.Free;
  CubeRowHead.Free;
  CubeColHead.Free;
  ExpCubeRow.Free;
  RunCells.Free;
  inherited;
end;




// -------------------------------------------------------------------------------------------------
//  The percent results that are averaged, not added: see TRatioAcross.
// -------------------------------------------------------------------------------------------------
function IsRatioResult(const VariableID: integer): boolean;
begin
  result := (VariableID = TRNActualCapFacID) or (VariableID = TRNAvgMaxCapFacID) or (VariableID = TRNAvgEfficiencyID) or (VariableID = TRNLoadFactorID) or
    (VariableID = TRNReserveMarginID) or (VariableID = TRNRequiredReserveMarginID);
end;

procedure TRatioAcross.Start(const AVariableID: integer);
begin
  VariableID := AVariableID;
  WeightVarID := 0;
  WeightE2 := -1;
  SetLength(RowBranch, 0);
  SetLength(RowList, 0);
  Sums := nil;
  Counts := nil;
  Active := IsRatioResult(AVariableID);
  if not Active then
    exit;
  if (AVariableID = TRNActualCapFacID) or (AVariableID = TRNAvgMaxCapFacID) or (AVariableID = TRNLoadFactorID) then
    WeightVarID := TRNCapacityID
  else if AVariableID = TRNAvgEfficiencyID then
    begin
      WeightVarID := TRNInputResultID;
      WeightE2 := FeedstockInputID;
    end
  else
    WeightVarID := TRNPeakPowerRequirementsID;
  Sums := TDictionary<string, double>.Create;
  Counts := TDictionary<string, double>.Create;
end;

procedure TRatioAcross.Done;
begin
  FreeAndNil(Sums);
  FreeAndNil(Counts);
  Active := false;
end;

function TRatioAcross.Weight(const BranchID, RegionID, ScenarioID, YearID: integer): double;

var
  i, k, n: integer;
  Q: TnxQuery;

begin
  result := 0;
  i := IsInArray(BranchID, RowBranch);
  if i = -1 then
    begin
      i := Length(RowBranch);
      SetLength(RowBranch, i + 1);
      SetLength(RowList, i + 1);
      RowBranch[i] := BranchID;
      n := 0;
      Q := TnxQuery.Create(nil);
      try
        Q.Database := datamodule1.nxDatabase;
        Q.SQL.Add('SELECT R.BranchID, R.ExtraID1, R.ExtraID2 FROM ResultsStructure R, DeviceParents DP');
        Q.SQL.Add(Format('WHERE (DP.BranchID = %d) AND (R.BranchID = DP.DeviceBranchID) AND (R.VariableID = %d)', [BranchID, WeightVarID]));
        if WeightE2 <> -1 then
          Q.SQL.Add(Format('AND (R.ExtraID2 = %d)', [WeightE2]));
        Q.Open;
        while not Q.EOF do
          begin
            SetLength(RowList[i], n + 1);
            RowList[i][n].BranchID := Q.Fields[0].AsInteger;
            RowList[i][n].ExtraID1 := Q.Fields[1].AsInteger;
            RowList[i][n].ExtraID2 := Q.Fields[2].AsInteger;
            Inc(n);
            Q.Next;
          end;
        Q.Close;
      finally
        Q.Free;
      end;
    end;
  for k := 0 to High(RowList[i]) do
    result := result + ReadResult(RowList[i][k].BranchID, RegionID, ScenarioID, YearID, WeightVarID, RowList[i][k].ExtraID1, RowList[i][k].ExtraID2);
end;

// -------------------------------------------------------------------------------------------------
//  Self-sufficiency over several regions: see TSelfSuffAcross.
// -------------------------------------------------------------------------------------------------
procedure TSelfSuffAcross.Start(const VariableID: integer; const TheRegions: TIntegerArray);
begin
  Regions := Copy(TheRegions);
  SetLength(KeySc, 0);
  SetLength(KeyY, 0);
  SetLength(KeySt, 0);
  SetLength(Req, 0);
  Active := (VariableID = RSCSelfSufficiencyID) and (Length(Regions) > 1);
end;

function TSelfSuffAcross.Value(const BranchID, RegionID, ScenarioID, YearID, FuelID: integer): double;

var
  k, f, ff, r, Kind, CatID: integer;
  Prod, ReqFuel, ReqCat, ReqAll: double;

  function _Inv(const X: double): double;
  begin
    if Abs(X) > verytinynum then
      result := 1 / X
    else
      result := 0;
  end;

begin
  result := 0;
  // the regions' requirements for this scenario, year and statistic
  k := High(KeySc);
  while (k >= 0) and not ((KeySc[k] = ScenarioID) and (KeyY[k] = YearID) and (KeySt[k] = ResultStatisticID)) do
    Dec(k);
  if k < 0 then
    begin
      k := Length(KeySc);
      SetLength(KeySc, k + 1);
      SetLength(KeyY, k + 1);
      SetLength(KeySt, k + 1);
      SetLength(Req, k + 1);
      KeySc[k] := ScenarioID;
      KeyY[k] := YearID;
      KeySt[k] := ResultStatisticID;
      SetLength(Req[k], Length(ResourceFuels));
      for f := 0 to High(ResourceFuels) do
        begin
          Req[k][f] := 0;
          for r := 0 to High(Regions) do
            Req[k][f] := Req[k][f] + ReadResult(ResourceFuels[f].BranchID, Regions[r], ScenarioID, YearID, RSCIndigRequirementsResultID, ResourceFuels[f].FuelID, -1);
        end;
    end;
  if Length(Req[k]) <> Length(ResourceFuels) then
    exit;
  // Rows are stored at three levels, as TranCalc writes them: the fuel's own percentage at its branch,
  // and at its category and at Resources what takes the sum to the category's and the area's figure.
  if BranchID = ResourceBranchID then
    Kind := 2
  else if GetParentID(BranchID) = ResourceBranchID then
    Kind := 1
  else
    Kind := 0;
  ReqAll := 0;
  for f := 0 to High(ResourceFuels) do
    ReqAll := ReqAll + Req[k][f];
  for f := 0 to High(ResourceFuels) do
    begin
      CatID := GetParentID(ResourceFuels[f].BranchID);
      case Kind of
        0: if ResourceFuels[f].BranchID <> BranchID then Continue;
        1: if (CatID <> BranchID) or (ResourceFuels[f].FuelID <> FuelID) then Continue;
        2: if ResourceFuels[f].FuelID <> FuelID then Continue;
      end;
      Prod := ReadResult(ResourceFuels[f].BranchID, RegionID, ScenarioID, YearID, RSCIndigProductionID, ResourceFuels[f].FuelID, -1);
      ReqFuel := Req[k][f];
      ReqCat := 0;
      for ff := 0 to High(ResourceFuels) do
        if GetParentID(ResourceFuels[ff].BranchID) = CatID then
          ReqCat := ReqCat + Req[k][ff];
      case Kind of
        0: result := result + 100 * Prod * _Inv(ReqFuel);
        1: result := result + 100 * Prod * (_Inv(ReqCat) - _Inv(ReqFuel));
        2: result := result + 100 * Prod * (_Inv(ReqAll) - _Inv(ReqCat));
      end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Returns one year's total of a result variable at a branch and all the branches below it,
//  optionally filtered on up to two dimensions, by finding the matching rows of the results
//  structure and adding up their values from the results files.
// -------------------------------------------------------------------------------------------------
function TResultsModule.GetOneYearAggResultFromQuery(const BranchID, ScenarioID, RegionID, ResultVariableID: integer; DT1, DT2, DimVal1, DimVal2, YearID: integer): double;

var
  DimPos1, TagID, DimPos2, NewVarID, r, ScID, k, nRows: integer;
  UseTagDim, TagEq, IsEq1, IsEq2: boolean;
  EqStr1, EqStr2: string;
  BranchTags: TIntegerArray;
  FldBID, FldEID1, FldEID2: TField;
  Rows: TNEMOAggRowArray;
  SS: TSelfSuffAcross;
  SSRegions: TIntegerArray;
  // a percent result read for several processes or regions: the members, then their weighted average
  RA: TRatioAcross;
  RAVal: TDoubleArray;
  RABranch, RARegion: TIntegerArray;
  RACount: integer;
  RANum, RADen, RAW: double;

begin
  NewVarID := ResultVariableID;
  if NewVarID < 0 then
    NewVarID := -NewVarID;
  RACount := 0;
  // Self-sufficiency for all regions together is not the regions' percentages added up. CGH 2026-12-18
  SetLength(SSRegions, 0);
  if (NewVarID = RSCSelfSufficiencyID) and (RegionID = -1) then
    for r := 0 to High(RegionArray) do
      if RegionArray[r].IncludeInResults then
        begin
          SetLength(SSRegions, Length(SSRegions) + 1);
          SSRegions[High(SSRegions)] := RegionArray[r].ID;
        end;
  SS.Start(NewVarID, SSRegions);
  ScID := ScenarioID;
  // #285: read Current Accounts from its own canonical store (calculate-CA-once) rather than redirecting to
  // the first scenario's binary - the stale pre-refactor convention that crashed during the CA calc pass.
  DimPos1 := 0;
  DimPos2 := 0;
  IsEq1 := true;
  EqStr1 := '=';
  if DT1 < 0 then
    begin
      IsEq1 := false;
      DT1 := Abs(DT1);
      EqStr1 := '<>';
    end;

  IsEq2 := true;
  EqStr2 := '=';
  if DT2 < 0 then
    begin
      IsEq2 := false;
      DT2 := Abs(DT2);
      EqStr2 := '<>';
    end;

  if DT1 > 0 then
    DimPos1 := GetPosFromDimID(NewVarID, DT1);
  if DT2 > 0 then
    DimPos2 := GetPosFromDimID(NewVarID, DT2);

  TagID := -1;
  TagEq := true;
  UseTagDim := false;
  if DimPos1 = 3 then
    begin
      TagID := DimVal1;
      UseTagDim := true;
      TagEq := IsEq1;
    end
  else if DimPos2 = 3 then
    begin
      UseTagDim := true;
      TagID := DimVal2;
      TagEq := IsEq2;
    end;

  with ResQuery do
    begin
      Database := datamodule1.nxDatabase;
      Close;
      SQL.Clear;
      SQL.Add('SELECT * From ResultsStructure R');
      if (NewVarID in [StatDiffResultID, StockChangeResultID, TRNModuleRequirementsID, TRNModulebalanceID, TRNUnmetRequirementsID, TRNModuleImportsID, TRNModuleExportsID, TRNRequiredReserveMarginID, TRNReserveMarginID, TRNLoadFactorID, TRNPeakPowerRequirementsID, TRNPowerRequirementsID])
        or (NewVarID < 0) then
        SQL.Add(Format('WHERE (R.BranchID =%d)', [BranchID]))
      else if (BranchID = AreaBranchID) then
        begin
          SQL.Add(', DeviceParents DP');
          SQL.Add(Format('WHERE (DP.BranchID IN (%d, %d, %d, %d)) AND (R.BranchID = DP.DeviceBranchID)', [DemandBranchID, TransformationBranchID, ResourceBranchID, NonEnergyBranchID]));
        end
      else
        begin
          SQL.Add(', DeviceParents DP');
          SQL.Add(Format('WHERE (DP.BranchID =%d) AND (R.BranchID = DP.DeviceBranchID)', [BranchID]));
        end;
      SQL.Add(Format('AND (R.VariableID =%d)', [NewVarID]));

      if (DT1 <> 0) and (DimVal1 <> -1) then
        begin
          if DimPos1 = 1 then
            SQL.Add(Format(' AND (ExtraID1%s%d)', [EqStr1, DimVal1]))
          else if DimPos1 = 2 then
            SQL.Add(Format(' AND (ExtraID2%s%d)', [EqStr1, DimVal1]));
        end;
      if (DT2 <> 0) and (DimVal2 <> -1) then
        begin
          if DimPos2 = 1 then
            SQL.Add(Format('AND (R.ExtraID1%s%d)', [EqStr2, DimVal2]))
          else if DimPos2 = 2 then
            SQL.Add(Format('AND (R.ExtraID2%s%d)', [EqStr2, DimVal2]));
        end;
      // The row set depends only on the SQL (branch/variable/dimension filters), not on
      // region or year. When the NEMO agg cache is active, fetch the rows once per distinct
      // SQL and reuse them, collapsing the per (region,year) re-queries. CGH 2026-06-27
      if not (AggRowCacheActive and NEMOAggCache.TryGetValue(SQL.Text, Rows)) then
        begin
          ResQuery.Open;
          ResQuery.First;
          FldBID := fieldByName('BranchID');
          FldEID1 := fieldByName('ExtraID1');
          FldEID2 := fieldByName('ExtraID2');
          nRows := 0;
          SetLength(Rows, 0);
          while not ResQuery.EOF do
            begin
              if nRows > High(Rows) then
                begin
                  if nRows = 0 then
                    SetLength(Rows, 64)
                  else
                    SetLength(Rows, nRows * 2);
                end;
              Rows[nRows].BranchID := FldBID.AsInteger;
              Rows[nRows].ExtraID1 := FldEID1.AsInteger;
              Rows[nRows].ExtraID2 := FldEID2.AsInteger;
              Inc(nRows);
              next;
            end;
          Close;
          SetLength(Rows, nRows);
          if AggRowCacheActive then
            NEMOAggCache.AddOrSetValue(SQL.Text, Rows);
        end;
      result := 0;
      for k := 0 to High(Rows) do
        begin
          // Tags and the tag-match test depend only on the row's BranchID, not the region,
          // so evaluate once per row (and skip the region loop entirely if it fails). CGH 2026-06-27
          // Fetched only for a tag filter: for every other read it copied an array per row for
          // nothing. CGH 2026-10-22
          if UseTagDim then
            BranchTags := GetBranchTags(Rows[k].BranchID, true);
          if (not UseTagDim) or (TagEq and ((TagID = -1) or (IsInArray(TagID, BranchTags) <> -1))) or ((not TagEq) and ((TagID <> -1) and (IsInArray(TagID, BranchTags) = -1))) then
            for r := 0 to High(RegionArray) do
              if ((RegionID = -1) or (RegionID = RegionArray[r].ID)) and RegionArray[r].IncludeInResults then
                begin
                  if SS.Active then
                    result := result + SS.Value(Rows[k].BranchID, RegionArray[r].ID, ScID, YearID, Rows[k].ExtraID1)
                  else if IsRatioResult(NewVarID) and (ResultVariableID > 0) then
                    begin
                      SetLength(RAVal, RACount + 1);
                      SetLength(RABranch, RACount + 1);
                      SetLength(RARegion, RACount + 1);
                      RAVal[RACount] := ReadResult(Rows[k].BranchID, RegionArray[r].ID, ScID, YearID, NewVarID, Rows[k].ExtraID1, Rows[k].ExtraID2);
                      RABranch[RACount] := Rows[k].BranchID;
                      RARegion[RACount] := RegionArray[r].ID;
                      Inc(RACount);
                    end
                  else
                    result := result + ReadResult(Rows[k].BranchID, RegionArray[r].ID, ScID, YearID, NewVarID, Rows[k].ExtraID1, Rows[k].ExtraID2);
                end;
        end;
    end;
  // One member is read as it is stored, with no further query: the usual case of an expression that
  // refers to a process or a module in its own region.
  if RACount = 1 then
    result := RAVal[0]
  else if RACount > 1 then
    begin
      RA.Start(NewVarID);
      try
        RANum := 0;
        RADen := 0;
        for k := 0 to RACount - 1 do
          begin
            RAW := RA.Weight(RABranch[k], RARegion[k], ScID, YearID);
            RANum := RANum + RAVal[k] * RAW;
            RADen := RADen + RAW;
            result := result + RAVal[k];
          end;
        if Abs(RADen) > verytinynum then
          result := RANum / RADen
        else
          result := result / RACount; // nothing to weight by: the plain average
      finally
        RA.Done;
      end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Checks that the dimensions asked for are valid for the variable, then returns one year's total
//  of a result variable at a branch and all the branches below it.
// -------------------------------------------------------------------------------------------------
function TResultsModule.GetOneYearAggResult(const BranchID, ScenarioID, RegionID, VariableID, DimType1, DimType2, DimVal1, DimVal2, YearID: integer): double;

var
  ScID, NewVarID, Sign1, Sign2, DT1, DT2, DT1Pos, DT2Pos: integer;
  DimList: string;

begin
  with datamodule1 do
    begin
      ScID := ScenarioID;
      // #285/#378: do NOT redirect Current-Accounts years to the Current Accounts scenario here. That choice
      // belongs to NewReadResult, which makes the same test but only redirects when the Current Accounts store
      // is actually there, and otherwise falls back to the scenario's own bin. Changing ScID here pre-empted
      // that check - NewReadResult then saw Current Accounts as the scenario asked for and never applied its
      // fallback - so once Current Accounts years were written back into each scenario, every base-year
      // aggregate read an absent store and came back zero. CGH 2026-09-01
      // result := 0;
      NewVarID := VariableID;
      if NewVarID < 0 then
        NewVarID := -NewVarID;
      DimList := GetRVDimList(NewVarID, true); // get special list with tagdim
      DT1 := DimType1;
      if (DimVal1 < 0) then
        DT1 := 0;
      Sign1 := iif(DT1 < 0, -1, 1);
      if DT1 < 0 then
        begin
          // if (Abs(DT1) = EffectsDIMID) and (NewVarID in AllGWPIDs) then
          // DT1 := GWPDimID * Sign1;
          DT1Pos := GetDTPos(DimList, Abs(DT1));
          if (DT1Pos = 0) or (DT1 in [ScenarioDIMID, YearDIMID, BranchDIMID]) then
            RaiseLPError(BranchID, RegionID, ScenarioID, YearID, NewVarID, 0, Format(_('Cannot filter variable "%s" on dimension "%s".'), [GetVariableName(NewVarID), GetDimensionByID(Abs(DT1)).Name]),'');
        end;
      DT2 := DimType2;
      if DimVal2 < 0 then
        DT2 := 0;
      Sign2 := iif(DT2 < 0, -1, 1);
      if (Abs(DT2) = Abs(DT1)) and (DT1 > 0) then
        RaiseLPError(BranchID, RegionID, ScenarioID, YearID, NewVarID, 0, Format(_('Cannot use same dimension ("%s") in both filters.'), [GetDimensionByID(Abs(DT1)).Name]),'');
      if DT2 <> 0 then
        begin
          // if (Abs(DT2) = EffectsDIMID) and (NewVarID in AllGWPIDs) then
          // DT2 := GWPDimID * Sign2;
          DT2Pos := GetDTPos(DimList, Abs(DT2));
          if (DT2Pos = 0) or (DT2 in [ScenarioDIMID, YearDIMID, BranchDIMID]) then
            RaiseLPError(BranchID, RegionID, ScenarioID, YearID, NewVarID, 0, Format(_('Cannot filter variable "%s" on dimension "%s".'), [GetVariableName(NewVarID), GetDimensionByID(Abs(DT2)).Name]),'');
        end;
      result := GetOneYearAggResultFromQuery(BranchID, ScID, RegionID, VariableID, DT1, DT2, DimVal1, DimVal2, YearID);
    end;
end;

// -------------------------------------------------------------------------------------------------
//  As GetOneYearAggResult, with the total converted from one unit to another.
// -------------------------------------------------------------------------------------------------
function TResultsModule.GetOneYearAggResult2(const BranchID, ScenarioID, RegionID, VariableID, DimType1, DimType2, DimVal1, DimVal2, YearID, FromUnitID, ToUnitID: integer): double;

var
  CFac: double;
  NewToUnitID: integer;
begin
  NewToUnitID := ToUnitID;
  if NewToUnitID = kUseDefaultUnitID then
    NewToUnitID := FromUnitID;
  CFac := datamodule1.SameClassConvUnits(FromUnitID, NewToUnitID);
  result := GetOneYearAggResult(BranchID, ScenarioID, RegionID, VariableID, DimType1, DimType2, DimVal1, DimVal2, YearID) * CFac;
end;

// -------------------------------------------------------------------------------------------------
//  Stochastic: the totals GetOneYearAggResult gives for FirstYear..LastYear, at the statistic in
//  ResultStatisticID, worked out from every kept run: the total is read in each run and the
//  statistic taken of those totals. Read straight from the statistic bins, a total is the sum of
//  its parts' statistics, which overstates the spread of a total (a standard deviation, minimum,
//  maximum or percentile is not additive). False, with nothing read, when this does not apply:
//  Deterministic or Mean (a mean is additive, so the bins are exact), no single region, or no
//  runs kept for the scenario and region; the caller then reads the bins as before.
//  One pass per run, each run's bins loaded once for all the years. In the default unit.
//  CGH 2026-12-14
// -------------------------------------------------------------------------------------------------
function TResultsModule.GetAggResultsFromRuns(const BranchID, ScenarioID, RegionID, VariableID, DimType1, DimType2, DimVal1, DimVal2, FirstYear, LastYear: integer; out Vals: TDoubleArray): boolean;

var
  N, k, y, StatID: integer;
  M: array of TDoubleArray;

begin
  result := false;
  SetLength(Vals, 0);
  StatID := ResultStatisticID;
  if (StatID <= rsMean) or (StatID > rsP95) or (RegionID < 0) or (LastYear < FirstYear) then
    exit;
  N := StochasticRunCount(ScenarioID, RegionID);
  if N < 2 then
    exit;
  SetLength(M, LastYear - FirstYear + 1);
  for y := 0 to High(M) do
    SetLength(M[y], N);
  try
    for k := 1 to N do
      begin
        ResultStatisticID := rsRunBase + k;
        ClearStatisticBinCache; // one run's bins in memory at a time
        for y := FirstYear to LastYear do
          M[y - FirstYear][k - 1] := GetOneYearAggResult(BranchID, ScenarioID, RegionID, VariableID, DimType1, DimType2, DimVal1, DimVal2, y);
      end;
  finally
    ResultStatisticID := StatID;
    ClearStatisticBinCache;
  end;
  SetLength(Vals, Length(M));
  for y := 0 to High(M) do
    Vals[y] := StatisticOfRuns(M[y], StatID);
  result := true;
end;


/// ///////////////////////////////////////////////////////////////////////


/// ///////////////////////////////////////////////////////////////////////


end.


