// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       DictionaryModule
//  Purpose:    Data module for LEAP's dictionary: the tables that define variables, units, fuels and names.
//  Form file:  DictionaryModule.dfm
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

unit DictionaryModule;

interface

{$I LEAPDEFINES.INC}

uses
  // --- Shared (IDE + LEAPCalc) ---
  Windows, Messages, SysUtils, Classes, Graphics, System.UITypes, Dialogs,
  Db, FileCtrl, registry,
  StrUtils, gnugettext, inifiles,
  Variants, nxdb, nxllComponent, nxllTypes, ActiveX,
  nxseAutoComponent, nxsdServerEngine, nxsrServerEngine, nxsrSqlEngineBase, nxsdTypes,
  nxsqlEngine, SEInxTable, nxllTransport, nxptBasePooledTransport, nxtmSharedMemoryTransport, nxsdDataDictionary, ShellAPI, RegularExpressions, RegularExpressionsCore,
  nxreRemoteServerEngine, nxchCommandHandler, nxtnNamedPipeTransport, nxsdTableMapperDescriptor, nxllLz4Compressor, nxllException,
  nxtcCOMTransport, MapWinGIS_TLB
  // --- IDE-only (LEAPGUI); omitted from LEAPCalc link ---
{$IFDEF LEAPGUI}
    , Data.Win.ADODB, VCL.Controls, Forms, RzLaunch, Comctrls, Chart, RzTabs, RzSplit
{$ENDIF};

{$I LEAP2000.INC}

// No extended run-time type information for the classes of this unit: nothing looks their methods up by
// name, and without it the linker can leave out methods a program does not call. OpenCode phase 5
{$RTTI EXPLICIT METHODS([]) PROPERTIES([]) FIELDS([])}

type
  TPostOpenUpdateProc = procedure(OldFileVersion: integer) of object;

  TBooleanArray = array of Boolean;

  TConnectionRecord = record
    ConnectionID, EditMode: integer;
    AreaName: string;
    // The instance number this LEAP works under: _LEAPWork<Slot>, _LEAPTemp<Slot>
    // and the dictionary/default copies. Stored in the connections file, because
    // deriving it from the line's position was unsafe: closing one LEAP compacted
    // the file, and the next LEAP to start took a position a live LEAP still
    // held, so two instances shared one work folder. CGH 2026-09-10
    Slot: integer;
  end;

  TDictionary = class(TDataModule)
    DicTables: TSEInxTable;
    DicIndexes: TSEInxTable;
    Dimensions: TSEInxTable;
    DicFields: TSEInxTable;
    Variables: TSEInxTable;
    TEDVariables: TSEInxTable;
    DicDatabase: TnxDatabase;
    DicAreas: TSEInxTable;
    nxServerEngine: TnxServerEngine;
    nxseAllEngines: TnxseAllEngines;
    nxSession: TnxSession;
    nxsqlEngine: TnxSqlEngine;
    FastRelativeRiskTable: TnxTable;
    FastRelativeRiskTableDiseaseID: TSmallintField;
    FastRelativeRiskTableAgeID: TSmallintField;
    FastRelativeRiskTablePM0: TFloatField;
    FastRelativeRiskTablePM5: TFloatField;
    FastRelativeRiskTablePM10: TFloatField;
    FastRelativeRiskTablePM25: TFloatField;
    FastRelativeRiskTablePM50: TFloatField;
    FastRelativeRiskTablePM100: TFloatField;
    FastRelativeRiskTablePM300: TFloatField;
    FastRelativeRiskTablePM500: TFloatField;
    FastRelativeRiskTablePM1000: TFloatField;
    FastRelativeRiskTablePM5000: TFloatField;
    FastRelativeRiskTablePM10000: TFloatField;
    FastRelativeRiskTablePM55000: TFloatField;
    FastRelativeRiskTablePM100000: TFloatField;
    FastRelativeRiskTablever: TIntegerField;
    DicAreasAreaname: TWideStringField;
    DicAreasLZipped: TBooleanField;
    DicAreasNotesCache: TBlobField;
    DicAreasLastBackedUp: TDateField;
    DicAreasVersion: TIntegerField;
    DicAreasIsBDE: TBooleanField;
    DicAreasLastOpened: TDateTimeField;
    procedure DataModuleCreate(Sender: TObject);
    procedure DataModuleDestroy(Sender: TObject);

  public
    procedure CloseSessionFiles;

  protected // not private: DictionaryModuleGUI holds methods of this class that use these
    { Private declarations }
    FWorkerDicPath: string; // see WorkerDictionaryPath; '' = not yet decided this session


  public
  public
    OpenAreas: TStringList;
    LastPackError: string; // the table and the reason of the last PackFolder failure, '' if none. 2026-10-08
    LastMakeVersionAnswer: word; // MakeAreaVersion's "save changes?" answer (mrYes, mrNo, mrCancel); mrYes when it did not ask. CGH 2026-10-16
    { Public declarations }
    /// Calc-only subset of InitializeDataStructures. Worker entry point.
    /// Skips UI calls (InitPalettes, CheckMapping, ResultsFrm.InitDimensions,
    /// LoadINI, Mainfrm.checkroots) but keeps all data init in original order.
    procedure OpenAreaForCalc;
    /// Calc-only subset of InitAreaGlobals. Reads `gl.*` fields used by
    /// the calc engine; no map/sankey/UI defaults; no path arithmetic.
    procedure InitAreaCalcGlobals;
    /// IDE late-init: branch-name lookups + country resolution. Currently
    /// called by both IDE and worker after InitBranches; no UI dependencies.
    procedure InitAreaGlobalsLate;
    function HasSomeResults(const AreaName: string): Boolean;
  end;

  TMyPluginCommandHandler = class(TnxBasePlugInCommandHandler)
  Protected
    procedure bpchAddSession(aTransport: TnxBaseTransport; const aUserName: string; aSessionID: TnxSessionID); override;
    procedure bpchRemoveSession(aTransport: TnxBaseTransport; aSessionID: TnxSessionID); override;
    procedure bpchSessionFailed(aTransport: TnxBaseTransport; aSessionID: TnxSessionID); override;
  end;

var
  Dictionary: TDictionary;
  MyPluginCommandHandler: TMyPluginCommandHandler;
  ConnectionArray: array of TConnectionRecord;


implementation

uses
  Stochastic, // StochasticActive: no cache persistence after a stochastic run. CGH 2026-10-25
  // --- Shared (IDE + LEAPCalc) ---
  System.JSON, Math, ExpressionUnit,
  Results, CalcResults, LEAPUtil{$IFDEF LEAPGUI}, LEAPUtilGUI{$ENDIF},
  shlobj, ScenarioExprCache, DM, Generics.Collections,
  ExprDependency, // expression value cache: load/save across area sessions
  LEAPDbInfra
  // --- IDE-only (LEAPGUI); omitted from LEAPCalc link ---
{$IFDEF LEAPGUI}
  , GeneralUnit // license file
  , DictionaryModuleGUI // the parts of this unit that only the LEAP program uses
  , ResultsGUI
  , DMGUI
    , ProgDlg, MainForm, AreaIdentity, StochasticRuns,
  TEDMain, ResultsForm, Ebalform, PasswordFrm,
  OpenAreaDlg, GridForm,
  GeneralDiagForm, BranchVarPickerWiz, SpTBXItem, FindForm,
  Discrepancies, CalcProgressUI, CalcOrchestrator
{$ENDIF};


type
  InheritRecord = record
    scenarioID, ParentScenarioID: integer;
  end;
{$R *.DFM}

procedure TMyPluginCommandHandler.bpchAddSession(aTransport: TnxBaseTransport; const aUserName: string; aSessionID: TnxSessionID);

begin
  inherited;
end;

procedure TMyPluginCommandHandler.bpchRemoveSession(aTransport: TnxBaseTransport; aSessionID: TnxSessionID);

begin
  inherited;
end;

procedure TMyPluginCommandHandler.bpchSessionFailed(aTransport: TnxBaseTransport; aSessionID: TnxSessionID);

begin
  inherited;
end;


// Old version
// procedure TDictionary.DeleteAllTables(FieldName: string; const Fieldvalue: integer; excludetable: string; FolderName: string = '');
//
// var
// temptable: TnxTable;
// TempDatabase: TnxDatabase;
// tname: string;
//
// begin
// temptable := TnxTable.Create(nil);
// TempDatabase := TnxDatabase.Create(nil);
// try
// excludetable := lowercase(excludetable);
// FieldName := trim(lowercase(FieldName));
// with temptable do
// begin
// DicFields.disablecontrols;
// DicTables.disablecontrols;
// if FolderName = '' then
// temptable.Database := datamodule1.nxDatabase
// else
// begin
// TempDatabase.Session := Dictionary.nxSession;
// TempDatabase.AliasPath := FolderName;
// temptable.Database := TempDatabase;
// end;
// try
// DicFields.Open;
// DicFields.First;
// while not DicFields.eof do
// begin
// if SameText(DicFields.FieldByName('FieldName').AsString, FieldName) then
// begin
// tname := lowercase(NullDefault(DicTables.lookup('TableID', DicFields.FieldByName('TableID').AsInteger, 'TableName'), ''));
// if (tname <> excludetable) and (tname <> 'results') and (tname <> 'refs') and (tname <> 'deviceparents') and (tname <> 'envresults') then
// begin
// temptable.TableName := tname;
// if temptable.Exists then
// begin
// temptable.Open;
// if temptable.FindField(FieldName) <> nil then
// while temptable.Locate(FieldName, Fieldvalue, []) do
// temptable.delete;
// temptable.Close;
// end;
// end;
// end;
// DicFields.next;
// end;
// finally
// Close;
// DicFields.enablecontrols;
// DicTables.enablecontrols;
// end;
// end;
// TempDatabase.Close;
// finally
// temptable.free;
// CloseSessionFiles;
// TempDatabase.free;
// end;
// end;


// -------------------------------------------------------------------------------------------------
//  Says whether an area has any calculated results, by looking for rows in its results structure
//  table. With no area name it looks in the area that is open.
// -------------------------------------------------------------------------------------------------
function TDictionary.HasSomeResults(const AreaName: string): Boolean;

var
  Path: string;
  TempTab: TnxTable;
  TempDatabase: TnxDatabase;

begin
  result := false;
  Path := IncludeTrailingPathDelimiter(Gl.LEAPAreasFolder + AreaName);
  TempDatabase := TnxDatabase.Create(nil);
  TempTab := TnxTable.Create(nil);
  try
    if AreaName = '' then
      TempTab.Database := datamodule1.nxDatabase
    else
      begin
        TempDatabase.Session := Dictionary.nxSession;
        TempDatabase.AliasPath := Path;
        TempTab.Database := TempDatabase;
      end;
    TempTab.TableName := 'ResultsStructure';
    if TempTab.Exists then
      begin
        TempTab.Open;
        result := (TempTab.RecordCount > 0);
        TempTab.Close;
      end;
    TempDatabase.Close;
  finally
    TempTab.Free;
    TempDatabase.Free;
  end;
end;


// Gets all descendants of a Scenario


// procedure TDictionary.FixUnits;
//
// var
// ATable: TnxTable;
//
// procedure _SearchReplace(const ID: integer; const TheVal: Double);
//
// begin
// with ATable do
// if Locate('UnitID', ID, []) then
// begin
// edit;
// FieldByName('Conversion').AsFloat := TheVal;
// post;
// end;
// end;
//
// procedure _SearchReplaceNameAbbrev(const ID: integer; const TheName, TheAbbrev: string);
//
// begin
// with ATable do
// if Locate('UnitID', ID, []) then
// begin
// edit;
// FieldByName('Name').AsString := TheName;
// FieldByName('Abbreviation').AsString := TheAbbrev;
// post;
// end;
// end;
//
/// / Corrections and more precision on certain units, fix abbreviations and names to conform to SI standards
//
// begin
// ATable := TnxTable.Create(nil);
// try
// with ATable do
// begin
// Database := datamodule1.nxDatabase;
// TableName := 'units';
// Open;
// First;
// _SearchReplace(MilesUnit, 1.609344);
// _SearchReplace(GallGasEqUnit, 0.125493979);
// _SearchReplace(MPGUSUnit, 1);
// // 102
// _SearchReplace(MPGUKUnit, 1.200952235); // 105
// _SearchReplace(L100KMGasUnit, 235.2145968);
// _SearchReplace(kwhper100kmUnit, 2166.065087);
// _SearchReplace(MJPer100KMUnit, 7797.834312);
// _SearchReplace(kmPerM3gas, 425.1436832);
// _SearchReplace(kmPerM3LPG, 327.6217342);
// _SearchReplace(kmPerM3CNG, 70.65264251);
// _SearchReplace(kmlGasUnit, 0.425143683);
// _SearchReplace(lkmGasUnit, 2.352145968);
// _SearchReplace(MPGDieselUnit, 1.137098818);
// _SearchReplace(MPGUKDieselUnit, 1.365601366);
// _SearchReplace(L100KMDieselUnit, 206.8550183);
// _SearchReplace(LKMDieselUnit, 2.068550183);
// _SearchReplace(KMLDieselUnit, 0.483430379);
// _SearchReplace(MPGEthanolUnit, 0.638913127);
// _SearchReplace(MPGUKEthanolUnit, 0.767304148);
// _SearchReplace(L100KMEthanolUnit, 368.1480105);
// _SearchReplace(LKMEthanolUnit, 3.681480105);
// _SearchReplace(KMLEthanolUnit, 0.27162988);
// _SearchReplaceNameAbbrev(kmPerM3gas, 'km per m3 Gasoline eq.', 'km/m3 Gas');
// _SearchReplaceNameAbbrev(kmPerM3LPG, 'km per m3 LPG eq.', 'km/m3 LPG');
// _SearchReplaceNameAbbrev(kmPerM3CNG, 'km per m3 CNG eq.', 'km/m3 CNG');
// _SearchReplaceNameAbbrev(TeraWattHoursUnit, 'Terawatt-Hour', 'TWh');
// _SearchReplaceNameAbbrev(KiloWattHoursUnit, 'Kilowatt-Hour', 'kWh');
// _SearchReplaceNameAbbrev(MegaWattHoursUnit, 'Megawatt-Hour', 'MWh');
// _SearchReplaceNameAbbrev(GigaWattHoursUnit, 'Gigawatt-Hour', 'GWh');
// if Locate('UnitID', kmPerM3CNG, []) then
// begin
// edit;
// FieldByName('Inverse').AsBoolean := false;
// post;
// end;
// Close;
// end;
// finally
// ATable.free;
// end;
// end;

// procedure TDictionary.ReplaceBYEYConstants;
//
// var
// ATable: TnxTable;
// Expression, NewEx: string;
//
// begin
// ATable := TnxTable.Create(nil);
// try
// with ATable do
// begin
// Database := datamodule1.nxDatabase;
// TableName := 'scenariodata';
// IndexName := 'NX$Primary';
// Open;
// First;
// while not eof do
// begin
// Expression := FieldByName(ExpressionString).AsString;
// NewEx := StringReplace(Expression, '@C1001', '@C1000', [rfReplaceAll]); // BY
// NewEx := StringReplace(NewEx, '@C1002', '@C1003', [rfReplaceAll]); // EY
// NewEx := StringReplace(NewEx, '@C1013', '@C1004', [rfReplaceAll]); // FSY
// NewEx := StringReplace(NewEx, '@C1014', '@C1005', [rfReplaceAll]); // LHY
// If NewEx <> Expression then
// begin
// edit;
// FieldByName(ExpressionString).AsString := NewEx;
// post;
// end;
// next;
// end;
// Close;
// end;
// finally
// ATable.free;
// end;
// end;
//


// -------------------------------------------------------------------------------------------------
//  Closes the tables and folders that the database session holds open but is no longer using.
// -------------------------------------------------------------------------------------------------
procedure TDictionary.CloseSessionFiles;

begin
  if nxSession.active then
    begin
      nxSession.CloseInactiveTables;
      nxSession.CloseInactiveFolders;
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Prepares the open area for a calculation in LEAPCalc: loads its settings, regions, scenarios,
//  fuels, effects, units, time slices and branches in the same order as the LEAP program does,
//  leaving out everything that concerns the screens.
// -------------------------------------------------------------------------------------------------
procedure TDictionary.OpenAreaForCalc;
// Calc-only subset of InitializeDataStructures. Worker entry point for
// per-area init. Same call order as the original; UI/path/registry
// procs (InitPalettes, Mainfrm.checkroots, CheckMapping,
// ResultsFrm.InitDimensions, LoadINI) are deliberately skipped here
// and live in InitializeDataStructures' tail wrapper.
//
// Mainfrm.checkroots (both calls in the original) is REPAIR-on-corrupt
// MasterStructure rows. The worker operates on a copy of an
// already-validated area, so CheckRoots would be a no-op. If parity
// testing surfaces a case where the IDE's CheckRoots changes anything
// the worker depends on, extract its body to TDataModule1.CheckRootsData
// (the body at MainForm.pas:4579-4838 is pure datamodule1 + MasterStructure
// data work; no Mainfrm.X refs) and call it here. Today: skip.
var
  // Step timing for the trace below. Whole Init* passes, so GetTickCount's
  // resolution is ample and its cost is nothing beside what it measures.
  OAFCStartTick, OAFCStepTick: cardinal;
  OAFCPrevStep: string;

  // -----------------------------------------------------------------------------------------------
  //  Writes to LEAPCalc's log the time taken by the step of opening the area that has just
  //  finished.
  // -----------------------------------------------------------------------------------------------
  procedure _TraceOAFC(const Step: string);
  // Each line reports the step that just FINISHED. The call sites announce a
  // step BEFORE running it, so the cost of one is only known when the next is
  // announced; printing it then keeps every call site unchanged and saves the
  // reader pairing up timestamps by hand. 'done' at the tail closes the last
  // step and prints the total.
  //
  // The total is the number that decides whether a RESTAGE command is worth
  // building. A restage would let a live worker keep its process, its VCL
  // init, its open dictionary and its dict snapshot, but it CANNOT avoid
  // re-running this procedure -- that is what reading a changed model means.
  // So this total is the floor on what a restage would still cost, against a
  // measured 6.5-7.0 s for a whole cold spawn of ten workers. If it turns out
  // to be most of that, the process restart was never the expensive part and
  // RESTAGE would buy close to nothing. CGH 2026-08-18
  var
    NowTick: cardinal;
  begin
    NowTick := GetTickCount;
    if IsCalcWorker then // LEAP itself has no console to write to
      try
        if OAFCPrevStep <> '' then
          WriteLn(ErrOutput, Format('[OpenAreaForCalc]   %s: %d ms', [OAFCPrevStep, NowTick - OAFCStepTick]));
        if SameText(Step, 'done') then
          WriteLn(ErrOutput, Format('[OpenAreaForCalc] TOTAL %d ms', [NowTick - OAFCStartTick]))
        else
          WriteLn(ErrOutput, '[OpenAreaForCalc] > ', Step);
        Flush(ErrOutput);
      except
      end;
    OAFCPrevStep := Step;
    OAFCStepTick := NowTick;
  end;

begin
  OAFCStartTick := GetTickCount;
  OAFCStepTick := OAFCStartTick;
  OAFCPrevStep := '';
  // Ensure the global dictionaries the calc engine relies on exist.
  // The IDE creates these in InitDictionary (line ~9072); the LEAPCalc worker
  // bypasses InitDictionary, so OpenAreaForCalc has to be self-sufficient
  // here. Nil-guards keep both paths idempotent: if InitDictionary already
  // ran (IDE), these are no-ops; if not (worker), they get created.
  // Surfaced 2026-04-27: InitBranches -> ZapTempResults ->
  // NewMemStoreDictionary.Clear AVed because the dict was nil under the worker.
  if CacheDictionary = nil then
    CacheDictionary := TListDictionary.Create;
  if RegionHidesDictionary = nil then
    RegionHidesDictionary := TListDictionary.Create;
  if ResultDictionary = nil then
    ResultDictionary := TResultDictionary.Create;
  if NewMemStoreDictionary = nil then
    NewMemStoreDictionary := TNewMemStoreDictionary.Create;

  with datamodule1 do
    begin
      _TraceOAFC('InitAreaCalcGlobals');
      InitAreaCalcGlobals;
      _TraceOAFC('InitSocialCosts');
      InitSocialCosts;
      _TraceOAFC('InitTSGroups');
      InitTSGroups;
      _TraceOAFC('InitTimeSlicesAndYearlyShapes');
      InitTimeSlicesAndYearlyShapes;
      _TraceOAFC('InitUnitClasses');
      InitUnitClasses;
      _TraceOAFC('InitUnits');
      InitUnits;
      _TraceOAFC('InitEffects');
      InitEffects;
      _TraceOAFC('InitReferences');
      InitReferences;
      _TraceOAFC('InitPlugIns');
      InitPlugIns;
      _TraceOAFC('InitLastEffectNames');
      InitLastEffectNames(true);
      _TraceOAFC('InitTags');
      InitTags;
      _TraceOAFC('InitOtherLists');
      InitOtherLists;
      _TraceOAFC('InitTSGroupArray');
      InitTSGroupArray;
      // Mainfrm.checkroots (1st)  -- skipped in worker (see header note)
      _TraceOAFC('InitNodesAndLines');
      InitNodesAndLines;
      _TraceOAFC('InitVarCats');
      InitVarCats;
      _TraceOAFC('InitYears');
      InitYears;
      _TraceOAFC('InitResDimWritten');
      InitResDimWritten;
      _TraceOAFC('InitAliases');
      InitAliases;
      _TraceOAFC('InitTEDArray');
      InitTEDArray;
      _TraceOAFC('InitLandTypes');
      InitLandTypes;
      _TraceOAFC('ScenarioExprCache_Clear');
      ScenarioExprCache_Clear;
      // Mainfrm.checkroots (2nd)  -- skipped in worker (see header note)
      BranchesCached := false;
      _TraceOAFC('InitBranches');
      InitBranches(true);
      _TraceOAFC('InitRegions');
      InitRegions;
      _TraceOAFC('InitAreaGlobalsLate');
      InitAreaGlobalsLate;
      _TraceOAFC('InitKeyParameters');
      InitKeyParameters;
      _TraceOAFC('InitFuels');
      InitFuels;
      _TraceOAFC('InitEmissionMappings');
      InitEmissionMappings;
      _TraceOAFC('InitResourceFuels');
      InitResourceFuels;
      _TraceOAFC('LoadRegionHides');
      // ForCalc=TRUE. This routine is calc-only and worker-only (single caller:
      // _leapcalc/LEAPCalc.dpr:1143), so it must mirror the IDE's CALC-TIME call
      // MainForm.pas:4605 `LoadRegionHides(true)` -- NOT the interactive area-open call, which
      // correctly uses the default false because there it only governs tree visibility.
      //
      // When OpenAreaForCalc was written for the worker the bare `LoadRegionHides;` was copied
      // from the interactive open path, which silently defeats SEI's #296 fix ("don't let the
      // active view change what is calculated", commit 68d9cbc) inside the worker. Concretely,
      // LEAPUtil.pas:28529 resolves the area root as
      // result := Gl.ShowAreaBranch or ForCalc or (Gl.ViewID in [ResultsViewID])
      // so with ShowAreaBranch=false the worker marks AreaBranchID hidden in every region while
      // the IDE does not -- an expression whose VarRef targets the area root in a region with
      // RegionID > 0 then aborts the scenario in the worker (ExpressionUnit.pas:2652/:10185) and
      // leaves a truncated bin, while the IDE calculates it. A worker-vs-IDE parity divergence
      // that depends on an area setting, i.e. invisible until the wrong area is gated.
      // The comment on that very line states the invariant this restores: the area branch
      // "always exists, so the calculation always sees it".
      LoadRegionHides(true);
      _TraceOAFC('InitScenarios');
      InitScenarios;
      _TraceOAFC('GetScenarioDisplayNames');
      GetScenarioDisplayNames;
      _TraceOAFC('CacheScenarioHierarchy');
      CacheScenarioHierarchy;
      // Phase 2 expression cache, step 2: the worker restores the same map and
      // values the IDE would. Same position as in InitializeDataStructures --
      // after CacheScenarioHierarchy, because rebuilding the map walks the
      // scenario inheritance closure.
      //
      // The map comes from the staged area's ExpressionDependency.nx1, which
      // costs nothing to have here (the whole area folder is staged with
      // hardlinks) and is only ever READ -- being a hardlink, writing it would
      // edit the user's real area from a subprocess. The VALUES cannot come
      // from a path derived here at all: the side cache is keyed on a hash of
      // the area path, and this area is a per-slot copy, so the IDE passes the
      // real folder in through ExprCacheForceOn before this runs. Inert unless
      // it did. CGH 2026-08-10
      _TraceOAFC('ExprCacheLoadPersisted');
      ExprCacheLoadPersisted(IncludeTrailingPathDelimiter(Gl.LEAPAreasFolder + Gl.CurrentArea));
      _TraceOAFC('InitBinaryResults');
      InitBinaryResults;
      _TraceOAFC('OpenBinaryResults(true)');
      OpenBinaryResults(true);
      _TraceOAFC('InitUserVars');
      InitUserVars;
      _TraceOAFC('InitNameSets');
      InitNameSets;
      _TraceOAFC('InitTSGroups (2)');
      InitTSGroups;
      _TraceOAFC('InitTimeSlicesAndYearlyShapes (2)');
      InitTimeSlicesAndYearlyShapes;
      _TraceOAFC('InitLifeCycles');
      InitLifeCycles;
      _TraceOAFC('done');
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Loads the area settings that can only be read once the branches are known, such as the area's
//  country and the branches named in settings.
// -------------------------------------------------------------------------------------------------
procedure TDictionary.InitAreaGlobalsLate; // will not work until branches initialized

var
  FoundVariableID, NewID: integer;
  NewCountryName: string;
  IsDeveloping: Boolean;

begin
  Gl.TwoDayPeriod1Name := StaticGetGlobalS(TwoDayPeriod1NameID);
  Gl.TwoDayPeriod2Name := StaticGetGlobalS(TwoDayPeriod2NameID);
  Gl.FourDayPeriod1Name := StaticGetGlobalS(FourDayPeriod1NameID);
  Gl.FourDayPeriod2Name := StaticGetGlobalS(FourDayPeriod2NameID);
  Gl.FourDayPeriod3Name := StaticGetGlobalS(FourDayPeriod3NameID);
  Gl.FourDayPeriod4Name := StaticGetGlobalS(FourDayPeriod4NameID);
  Gl.TwoSeasonsS1Name := StaticGetGlobalS(TwoSeasonsS1NameID);
  Gl.TwoSeasonsS2Name := StaticGetGlobalS(TwoSeasonsS2NameID);
  Gl.FourSeasonsS1Name := StaticGetGlobalS(FourSeasonsS1NameID);
  Gl.FourSeasonsS2Name := StaticGetGlobalS(FourSeasonsS2NameID);
  Gl.FourSeasonsS3Name := StaticGetGlobalS(FourSeasonsS3NameID);
  Gl.FourSeasonsS4Name := StaticGetGlobalS(FourSeasonsS4NameID);
  Gl.BeforeCalc := StaticGetGlobalS(BeforeCalcID);
  Gl.BeforeScenarioCalc := StaticGetGlobalS(BeforeScenarioCalcID);
  Gl.BeforeTransformationCalc := StaticGetGlobalS(BeforeTransformationCalcID);
  Gl.AfterScenarioCalc := StaticGetGlobalS(AfterScenarioCalcID);
  Gl.AfterCalc := StaticGetGlobalS(AfterCalcID);
  Gl.AfterOpenArea := StaticGetGlobalS(AfterOpenAreaID);
  Gl.AfterError := StaticGetGlobalS(AfterErrorID);
  Gl.AreaLangCode := StaticGetGlobalS(AreaLangCodeID);
  Gl.GlobalMapShapeFile := StaticGetGlobalS(GlobalMapShapeFileID);
  Gl.GlobalMapImageLayer := StaticGetGlobalS(GlobalMapImageLayerID);
  Gl.GlobalMapLabelField := StaticGetGlobalS(GlobalMapLabelFieldID);
  Gl.GlobalAreaShapeName := StaticGetGlobalS(GlobalAreaShapeNameID);
  Gl.AreaCountryName := StaticGetGlobalS(AreaCountryNameID);
  if Gl.AreaCountryName = 'Fictitious/Example Data' then
    Gl.AreaCountryName := 'Fictitious or Example Data';
  if Gl.AreaCountryName = '' then
    begin
      NewID := GetCountryFromAreaName(Gl.CurrentArea, NewCountryName, IsDeveloping);
      Gl.AreaCountryID := NewID;
      Gl.AreaCountryName := NewCountryName;
      StaticPutGlobal(AreaCountryIDID, Gl.AreaCountryID);
      StaticPutGlobal(AreaCountryNameID, Gl.AreaCountryName);
    end;
  Gl.Discountrate := StaticGetGlobalF(DiscountRateID);
  if GetVariable(CalcTimeoutMinsID).ID <> -1 then
    begin
      Gl.CalcTimeoutMins := StaticGetGlobalF(CalcTimeoutMinsID); // saved with the area since 2026-11-04
      if (Gl.CalcTimeoutMins < 0) or (Gl.CalcTimeoutMins > 4320) then // zero is legitimate: no limit
        Gl.CalcTimeoutMins := 60;
    end;
  Gl.Inflationrate := StaticGetGlobalF(InflationRateID);
  Gl.ConvCriteria := StaticGetGlobalF(ConvCriteriaID);
  Gl.AbsCriteria := StaticGetGlobalF(AbsCriteriaID);
  if Gl.ConvCriteria < 0.01 then
    Gl.ConvCriteria := 0.01;
  if Gl.AbsCriteria < 0.01 then
    Gl.AbsCriteria := 0.01;
  Gl.GlobalMapLastTouchedDate := StaticGetGlobalF(GlobalMapLastTouchedDateID);
  Gl.GlobalMapXSize := StaticGetGlobalF(GlobalMapXSizeID);
  Gl.GlobalMapYSize := StaticGetGlobalF(GlobalMapYSizeID);
  Gl.MaxGrowth := StaticGetGlobalF(MaxGrowthID);
  Gl.MaxEff := StaticGetGlobalF(MaxEfficiencyID);
  if Gl.UseIBC then
    begin
      Gl.IBCRelRiskFunctionBranchID := GetBranchIDFromFullName('Key\IBC Settings\Relative Risk Version', FoundVariableID);
      Gl.IBCPMScalingBranchID := GetBranchIDFromFullName('Key\IBC Settings\PM Scaling', FoundVariableID);
      Gl.IBCECLIPSEBranchID := GetBranchIDFromFullName('Key\IBC Settings\ECLIPSE', FoundVariableID);
    end;

end;


// -------------------------------------------------------------------------------------------------
//  Loads the area's settings into the global settings record: years, calculation options, costing,
//  optimization, results to save, mapping and the other options that a calculation depends on, each
//  with its default where the area has no value.
// -------------------------------------------------------------------------------------------------
procedure TDictionary.InitAreaCalcGlobals;

var
  NameSet: TDataNameSetRecord;
  CalcYear: integer;

begin
  Gl.CheckedScriptParams := false;
  Gl.AVBranchID := AllBranchesID;
  Gl.CurrentRegionGrouping := 0;
  Gl.CurrentFuelGrouping := 0;
  Gl.AreaLangCode := 'EN';
  Gl.LPSolver := lpsGLPK;
  Gl.KeepIntermediateResults := false;
  Gl.SimpleTimeSlices := true;
  Gl.BalModuleID := 0; // not set
  Gl.AllowNonZeroImportExportFraction := false;
  Gl.AllowRefsToHiddenBranches := false;
  Gl.LastResultVariableID := -999;
  Gl.AutoRefreshResults := StaticGetGlobalB(AutoRefreshResultsID);
  Gl.ResultsNeedRefresh := false;
  Gl.DefaultIPCCAssessment := StaticGetGlobalI(DefaultIPCCAssessmentID);;
  Gl.DefaultIPCCAssessmentEdited := StaticGetGlobalB(DefaultIPCCAssessmentEditedID);
  Gl.IncludeEmissionConstraints := StaticGetGlobalB(IncludeEmissionConstraintsID);
  Gl.ShowAffordability := StaticGetGlobalB(ShowAffordabilityID);
  // Yes when the dictionary has no such variable yet: the default must not depend on the row.
  if GetVariable(SankeyColorLinksID).ID = -1 then
    Gl.SankeyColorLinks := true
  else
    Gl.SankeyColorLinks := StaticGetGlobalB(SankeyColorLinksID);
  // Percent scaling factors with real units refused: on by default, also when the dictionary has no such row yet.
  if GetVariable(DisallowPercentWithOtherUnitsID).ID = -1 then
    Gl.DisallowPercentOtherUnits := true
  else
    Gl.DisallowPercentOtherUnits := StaticGetGlobalB(DisallowPercentWithOtherUnitsID);
  // Energy balance columns: primary resources first, then secondary fuels, then non-energy. On by default,
  // also when the dictionary has no such variable yet.
  if GetVariable(ShowPrimaryFirstinEnergyBalanceID).ID = -1 then
    Gl.ShowPrimaryFirstinEnergyBalance := true
  else
    Gl.ShowPrimaryFirstinEnergyBalance := StaticGetGlobalB(ShowPrimaryFirstinEnergyBalanceID);
  // Balance/Sankey detail level and the Sankey's fuel bars: with the area, defaults when the
  // dictionary has no row yet (InitAreaUIGlobals set the detail default just above)
  if GetVariable(BalanceDetailID).ID <> -1 then
    Gl.BalDetail := StaticGetGlobalI(BalanceDetailID);
  if (Gl.BalDetail < dbdFuels) or (Gl.BalDetail > dbdDevices) then
    Gl.BalDetail := dbdSectors;
  if GetVariable(SankeyShowFuelsID).ID = -1 then
    Gl.SankeyShowFuels := false
  else
    Gl.SankeyShowFuels := StaticGetGlobalB(SankeyShowFuelsID);
  // Transformation detail and the Sankey's small-process threshold: same pattern, defaults set
  // in InitAreaUIGlobals just above
  if GetVariable(TransformationDetailID).ID <> -1 then
    Gl.BalTRNDetail := StaticGetGlobalI(TransformationDetailID);
  if (Gl.BalTRNDetail < tbdNone) or (Gl.BalTRNDetail > tbdProcesses) then
    Gl.BalTRNDetail := tbdModules;
  if GetVariable(SankeyGroupProcessesBelowID).ID <> -1 then
    Gl.SankeyGroupProcessesBelow := StaticGetGlobalI(SankeyGroupProcessesBelowID);
  if (Gl.SankeyGroupProcessesBelow < 0) or (Gl.SankeyGroupProcessesBelow > 50) then
    Gl.SankeyGroupProcessesBelow := 5;
  // The balance's columns: with the area once the dictionary has the row (LoadINI then leaves it alone)
  if GetVariable(BalanceColumnsID).ID <> -1 then
    begin
      Gl.WhatColumns := StaticGetGlobalI(BalanceColumnsID);
      if not(Gl.WhatColumns in [wcFuel, wcFuelCat, wcYear, wcRegion, wcRegionCat, wcScenario]) then
        Gl.WhatColumns := wcFuelCat;
    end;
  // Parallel calculation is a property of the AREA: worth it on a big
  // multi-region model, a loss on a small one where the staging and IPC cost is
  // never repaid. Re-derive ParallelCalcN here rather than leaving it at what
  // the previous area set -- opening Freedonia after Africa must not inherit
  // Africa's answer. The processor COUNT still comes from the registry, since
  // that really is per-machine. CGH 2026-08-10
  Gl.ParallelEnabled := StaticGetGlobalB(ParallelCalcsEnabledID);
  Gl.ParallelProcsSetting := StaticGetGlobalI(ParallelProcsSettingID);
  SetParallelCalcs(Gl.ParallelEnabled, Gl.ParallelProcsSetting);
  // Stochastic calculation: mode and number of runs, saved with the area. Standard mode and 100 runs
  // when the dictionary has no rows yet or nothing was ever set. CGH 2026-10-25
  if GetVariable(StochasticModeID).ID = -1 then
    Gl.StochasticMode := false
  else
    Gl.StochasticMode := StaticGetGlobalB(StochasticModeID);
  if GetVariable(StochasticRunsID).ID = -1 then
    Gl.StochasticRuns := 100
  else
    Gl.StochasticRuns := StaticGetGlobalI(StochasticRunsID);
  if Gl.StochasticRuns < 1 then
    Gl.StochasticRuns := 100;
  if GetVariable(StochasticKeepRunsID).ID = -1 then
    Gl.StochasticKeepRuns := true
  else
    Gl.StochasticKeepRuns := StaticGetGlobalB(StochasticKeepRunsID);
  // Stage 3: the stopping rule and its numbers; defaults when the dictionary has no rows yet
  Gl.StochasticStopRule := srFixedRuns;
  Gl.StochasticConfidence := 95;
  Gl.StochasticPrecision := 2; // 2 to 3% is enough for means; percentiles want many more runs (2026-10-31)
  Gl.StochasticMinRuns := 50;
  Gl.StochasticForecasts := '';
  if GetVariable(StochasticStopRuleID).ID <> -1 then
    Gl.StochasticStopRule := StaticGetGlobalI(StochasticStopRuleID);
  if GetVariable(StochasticConfidenceID).ID <> -1 then
    Gl.StochasticConfidence := StaticGetGlobalI(StochasticConfidenceID);
  if not(Gl.StochasticConfidence in [90, 95, 99]) then
    Gl.StochasticConfidence := 95;
  if GetVariable(StochasticPrecisionID).ID <> -1 then
    Gl.StochasticPrecision := StaticGetGlobalF(StochasticPrecisionID);
  if Gl.StochasticPrecision <= 0 then
    Gl.StochasticPrecision := 2;
  if GetVariable(StochasticMinRunsID).ID <> -1 then
    Gl.StochasticMinRuns := StaticGetGlobalI(StochasticMinRunsID);
  if Gl.StochasticMinRuns < 2 then
    Gl.StochasticMinRuns := 50;
  if GetVariable(StochasticForecastsID).ID <> -1 then
    Gl.StochasticForecasts := StaticGetGlobalS(StochasticForecastsID);
  // Saved with the area since 2026-11-04. No row in an older dictionary: what LEAP has stays.
  if GetVariable(OptMonitorMaxColsID).ID <> -1 then
    Gl.OptMonitorMaxCols := Max(1, Min(8, StaticGetGlobalI(OptMonitorMaxColsID))); // zero would divide by zero in the monitor's layout
  if GetVariable(OptMonitorMaxRowsID).ID <> -1 then
    Gl.OptMonitorMaxRows := Max(1, Min(8, StaticGetGlobalI(OptMonitorMaxRowsID)));
  if GetVariable(MnemonicLengthID).ID <> -1 then
    Gl.MnemonicLength := Max(3, Min(14, StaticGetGlobalI(MnemonicLengthID)));
  if GetVariable(MnemonicAllCapsID).ID <> -1 then
    Gl.MnemonicALLCAPS := StaticGetGlobalB(MnemonicAllCapsID);
  if GetVariable(InsufCapHandlingID).ID <> -1 then
    begin
      Gl.InsufCapHandling := StaticGetGlobalI(InsufCapHandlingID);
      if not(Gl.InsufCapHandling in [InsufCapLEAPError, InsufCapLEAPWarning, InsufCapSolverError]) then
        Gl.InsufCapHandling := InsufCapLEAPError;
    end;
  // Stage 5: the sampling method
  Gl.StochasticSampling := ssMonteCarlo;
  if GetVariable(StochasticSamplingID).ID <> -1 then
    Gl.StochasticSampling := StaticGetGlobalI(StochasticSamplingID);
  if not(Gl.StochasticSampling in [ssMonteCarlo, ssLatinHypercube]) then
    Gl.StochasticSampling := ssMonteCarlo;
  // Stage 7: exact statistics of totals from the kept runs (off: the statistic bins)
  Gl.ExternalityCosts := StaticGetGlobalB(ExternalityCostsID);
  Gl.IncludeDemand := StaticGetGlobalB(IncludeDemandID);
  Gl.ShowLoadShapes := Gl.IncludeDemand and StaticGetGlobalB(IncludeLoadShapesID);
  Gl.ShowTransformation := Gl.ShowLoadShapes and Gl.IncludeDemand and StaticGetGlobalB(IncTransformationID);
  Gl.ShowStatDiffs := Gl.ShowTransformation and StaticGetGlobalB(ShowStatDiffsID);
  Gl.LandUseModeling := Gl.ShowTransformation and StaticGetGlobalB(LandUseModelingID);
  Gl.ShowEnvironment := StaticGetGlobalB(IncEnvironmentID);
  // MapEmissions ("Grid-based Mapping") is calc state, not UI: it gates
  // AllocateToMap, which writes the Geographic* result series into the bins.
  // Load here (not InitAreaUIGlobals) so headless workers match the IDE. Needs ShowEnvironment, above.
  Gl.MapEmissions := Gl.ShowEnvironment and StaticGetGlobalB(MapEmissionsID);
  //Gl.ShowCaps := StaticGetGlobalB(IncCAPsID);
  Gl.IncNonEnergy := StaticGetGlobalB(IncNonEnergyID);
  Gl.ShowCosts := StaticGetGlobalB(IncCostsID);
  Gl.IncIndicators := StaticGetGlobalB(GlobalShowIndicatorsID);
  Gl.ShowAreaBranch := StaticGetGlobalB(ShowAreaBranchID);
  Gl.TopDownSalesdata := StaticGetGlobalB(TopDownSalesDataID);
  Gl.ShowAliases := StaticGetGlobalB(UseAliasesID);
  Gl.SystemYearlyShapeWhichFuelsNew := StaticGetGlobalI(SystemYearlyShapeWhichFuelsNewID);
  Gl.UserVarsToShow := StaticGetGlobalI(UserVarsToShowID);
  Gl.KeepIntermediateResults := StaticGetGlobalB(KeepIntermediateResultsID);
  Gl.SaveAfterEachScenario := StaticGetGlobalB(SaveAfterEachScenarioID);
  Gl.AllowNonZeroImportExportFraction := StaticGetGlobalB(AllowNonZeroImportExportFractionID);
  Gl.AllowRefsToHiddenBranches := StaticGetGlobalB(AllowRefsToHiddenBranchesID);
  Gl.ShowComplexPollutants := StaticGetGlobalB(ShowComplexPollutantsID);
  Gl.ShowAdditionalScenarios := StaticGetGlobalB(ShowAdditionalScenariosID);
  Gl.SaveAllResults := StaticGetGlobalB(SaveAllResultsID);
  Gl.CheckLandConversions := StaticGetGlobalB(CheckLandConversionsID);
  Gl.UseIBC := StaticGetGlobalB(UseIBCID);
  Gl.EnableExtractionAccounts := StaticGetGlobalB(EnableExtractionAccountsID);
  // The area's IBC defaults, kept to values IBC knows: the scenario settings fall back on them.
  // The ECLIPSE default had a stored setting but was never read, so it was always V5; read only
  // where the dictionary has the setting. CGH 2026-10-20
  Gl.DefaultRelativeRiskFunction := StaticGetGlobalI(IBCDefaultRelativeRiskFunctionID);
  if not (Gl.DefaultRelativeRiskFunction in IBCrrFunctionsOffered) then
    Gl.DefaultRelativeRiskFunction := IBCrrFunction2010;
  Gl.DefaultIBCPMScaling := StaticGetGlobalI(IBCDefaultPMScalingID);
  if not (Gl.DefaultIBCPMScaling in [IBCpmScalingNone, IBCpmScalingVanDonkelaar]) then
    Gl.DefaultIBCPMScaling := IBCpmScalingVanDonkelaar;
  Gl.DefaultECLIPSEVersion := IBCScenarioEclipse5;
  if GetVariable(IBCDefaultECLIPSEScenario).ID <> -1 then
    Gl.DefaultECLIPSEVersion := StaticGetGlobalI(IBCDefaultECLIPSEScenario);
  if not (Gl.DefaultECLIPSEVersion in [IBCScenarioEclipse5, IBCScenarioEclipse6]) then
    Gl.DefaultECLIPSEVersion := IBCScenarioEclipse5;
  Gl.IBCOzone := StaticGetGlobalB(IBCOzoneID);
  Gl.NetworkFlowsModel := StaticGetGlobalI(NetworkFlowsID);
  Gl.SystemWideUseful := StaticGetGlobalB(SystemWideUsefulID);
  if Gl.NetworkFlowsModel = -1 then
    Gl.NetworkFlowsModel := nfContinuous;
  if not Between(Gl.NetworkFlowsModel, 0, 2) then
    Gl.NetworkFlowsModel := 0;
  Gl.NetworkFlows := (Gl.NetworkFlowsModel <> nfNone);
  Gl.TwoDayPeriodStartHour1 := StaticGetGlobalI(TwoDayPeriodStartHour1ID);
  Gl.TwoDayPeriodStartHour2 := StaticGetGlobalI(TwoDayPeriodStartHour2ID);

  Gl.FourDayPeriodStartHour1 := StaticGetGlobalI(FourDayPeriodStartHour1ID);
  Gl.FourDayPeriodStartHour2 := StaticGetGlobalI(FourDayPeriodStartHour2ID);
  Gl.FourDayPeriodStartHour3 := StaticGetGlobalI(FourDayPeriodStartHour3ID);
  Gl.FourDayPeriodStartHour4 := StaticGetGlobalI(FourDayPeriodStartHour4ID);

  Gl.WeekEndDef := StaticGetGlobalI(WeekEndDefID);

  Gl.TwoSeasonsS1Month := StaticGetGlobalI(TwoSeasonsS1MonthID);
  Gl.TwoSeasonsS2Month := StaticGetGlobalI(TwoSeasonsS2MonthID);
  Gl.TwoSeasonsS1Day := StaticGetGlobalI(TwoSeasonsS1DayID);
  Gl.TwoSeasonsS2Day := StaticGetGlobalI(TwoSeasonsS2DayID);

  Gl.FourSeasonsS1Month := StaticGetGlobalI(FourSeasonsS1MonthID);
  Gl.FourSeasonsS2Month := StaticGetGlobalI(FourSeasonsS2MonthID);
  Gl.FourSeasonsS3Month := StaticGetGlobalI(FourSeasonsS3MonthID);
  Gl.FourSeasonsS4Month := StaticGetGlobalI(FourSeasonsS4MonthID);
  Gl.FourSeasonsS1Day := StaticGetGlobalI(FourSeasonsS1DayID);
  Gl.FourSeasonsS2Day := StaticGetGlobalI(FourSeasonsS2DayID);
  Gl.FourSeasonsS3Day := StaticGetGlobalI(FourSeasonsS3DayID);
  Gl.FourSeasonsS4Day := StaticGetGlobalI(FourSeasonsS4DayID);

  CalcYear := iif(Gl.WeekEndDef = wendFriSat, 2017, 2018);
  Gl.S21Date := SafeEnCodeDate(CalcYear, Gl.TwoSeasonsS1Month, Gl.TwoSeasonsS1Day);
  Gl.S22Date := SafeEnCodeDate(CalcYear, Gl.TwoSeasonsS2Month, Gl.TwoSeasonsS2Day);
  Gl.S41Date := SafeEnCodeDate(CalcYear, Gl.FourSeasonsS1Month, Gl.FourSeasonsS1Day);
  Gl.S42Date := SafeEnCodeDate(CalcYear, Gl.FourSeasonsS2Month, Gl.FourSeasonsS2Day);
  Gl.S43Date := SafeEnCodeDate(CalcYear, Gl.FourSeasonsS3Month, Gl.FourSeasonsS3Day);
  Gl.S44Date := SafeEnCodeDate(CalcYear, Gl.FourSeasonsS4Month, Gl.FourSeasonsS4Day);
  Gl.FirstTSDay := StaticGetGlobalI(FirstTSDayID);
  Gl.MaxGrowth := 0.20;
  Gl.MaxEff := 4;
  Gl.MonetaryUnitBaseYear := StaticGetGlobalI(MonetaryUnitBaseYearID);
  Gl.DefaultEnergyUnit := StaticGetGlobalI(EnergyUnitID);
  Gl.DefaultMonetaryUnit := StaticGetGlobalI(MonetaryUnitID);
  Gl.SumAffordabilityEnergyUnitID := Gl.DefaultEnergyUnit;
  Gl.StandardEffectUnit := StaticGetGlobalI(StandardEffectUnitID);
  Gl.CostBenBoundaryModule := StaticGetGlobalI(CostBenBoundaryModuleID);
  Gl.AnnualizationMethod := StaticGetGlobalI(AnnualizationMethodID);
  Gl.MDP := datamodule1.GetMaxDispatchPeriod;
  Gl.ShowForEx := StaticGetGlobalB(GlobalShowForExID);
  Gl.AllowTSRefs := StaticGetGlobalB(AllowTSRefsID);
  // #21: the area-wide "Assume No Regional Trade" setting (AssumeNoRegionalTradeID) is superseded by the
  // per-scenario root variable "Regional Trade Allowed" (RegionalTradeAllowedID). The legacy value is
  // migrated once into the new variable's Current Accounts value by PostOpenUpdates534 (version-gated),
  // so nothing is read/written here.
  Gl.CheckUnmet := StaticGetGlobalB(CheckUnmetResidID);
  Gl.CheckSurplus := StaticGetGlobalB(CheckSurplusResidID);
  Gl.LPSolver := StaticGetGlobalI(LPSolverMethodID);
  if Gl.StandardEffectUnit <= 0 then
    begin
      Gl.StandardEffectUnit := TerajoulesUnit;
      StaticPutGlobal(StandardEffectUnitID, Gl.StandardEffectUnit);
    end;
  Gl.StandardTranUnit := StaticGetGlobalI(StandardTranUnitID);
  if Gl.StandardTranUnit <= 0 then
    begin
      Gl.StandardTranUnit := VehicleKMUnit;
      StaticPutGlobal(StandardTranUnitID, Gl.StandardTranUnit);
    end;
  Gl.StandardEffNumUnit := StaticGetGlobalI(StandardEffNumUnitID);
  if Gl.StandardEffNumUnit <= 0 then
    begin
      Gl.StandardEffNumUnit := KilogrammesUnit;
      StaticPutGlobal(StandardEffNumUnitID, Gl.StandardEffNumUnit);
    end;
  Gl.StandardTranEffNumUnit := StaticGetGlobalI(StandardTranEffNumUnitID);
  if Gl.StandardTranEffNumUnit <= 0 then
    begin
      Gl.StandardTranEffNumUnit := KilogrammesUnit;
      StaticPutGlobal(StandardTranEffNumUnitID, Gl.StandardTranEffNumUnit);
    end;
  Gl.StandardDistanceUnit := StaticGetGlobalI(StandardDistanceUnitID);
  if Gl.StandardDistanceUnit <= 0 then
    begin
      Gl.StandardDistanceUnit := KilometerUnit;
      StaticPutGlobal(StandardDistanceUnitID, Gl.StandardDistanceUnit);
    end;
  Gl.StandardFuelEconomyUnit := StaticGetGlobalI(StandardFuelEconomyUnitID);
  if Gl.StandardFuelEconomyUnit <= 0 then
    begin
      Gl.StandardDistanceUnit := L100KMGasUnit;
      StaticPutGlobal(StandardFuelEconomyUnitID, Gl.StandardFuelEconomyUnit);
    end;

  Gl.WriteResultsEvery := StaticGetGlobalI(ResultsEveryXYearsID);
  if (Gl.WriteResultsEvery < 1) or (Gl.WriteResultsEvery > 100) then
    begin
      Gl.WriteResultsEvery := 1;
      StaticPutGlobal(ResultsEveryXYearsID, Gl.WriteResultsEvery);
    end;

  Gl.MaxIterations := StaticGetGlobalI(MaxIterationsID);
  if Gl.MaxIterations < 1 then
    begin
      Gl.MaxIterations := 1;
      StaticPutGlobal(MaxIterationsID, Gl.MaxIterations);
    end;

  Gl.DontCheckShares := StaticGetGlobalB(DontCheckSharesID);
  Gl.DisallowEffOverMax := not StaticGetGlobalB(AllowEffGreaterOneHundredID);
  Gl.DisallowGrowthGreaterOneHundred := StaticGetGlobalB(DisallowGrowthGreaterOneHundredID);
  Gl.AllowGrowthPercentage := StaticGetGlobalB(AllowGrowthPercentageID);
  Gl.OptimizationWindow := StaticGetGlobalI(OSeMOSYSDisplayModeID);
  if Gl.OptimizationWindow = omLegacyMinimized then
    Gl.OptimizationWindow := omInWindow;

  if SameText(Gl.BeforeCalc, 'IBCBeforeCalc.vbs') or SameText(Gl.AfterScenarioCalc, 'IBCAfterScenario.vbs') or SameText(Gl.AfterCalc, 'IBCAfterCalc.vbs') then
    begin
      Gl.BeforeCalc := '';
      Gl.AfterCalc := '';
      Gl.AfterScenarioCalc := '';
      StaticPutGlobal(BeforeCalcID, '');
      StaticPutGlobal(AfterCalcID, '');
      StaticPutGlobal(AfterScenarioCalcID, '');
    end;
  Gl.LastDataNameSetID := StaticGetGlobalI(LastDataLangID);
  // Gl.AreaDescription := GetAreaNotes  -- moved to InitAreaUIGlobals;
  // GetAreaNotes opens a TempFolder, references Mainfrm, and the value
  // is consumed only by IDE views (never by calc).
  Gl.AreaScale := StaticGetGlobalI(AreaScaleID);
  Gl.AreaCountryID := StaticGetGlobalI(AreaCountryIDID);
  Gl.IsUrbanIBCArea := Gl.UseIBC and (Gl.AreaScale = ascNational) and StaticGetGlobalB(IsUrbanIBCAreaID);
  Gl.UseIndoorPollution := Gl.UseIBC and StaticGetGlobalB(UseIndoorPollutionID);
  Gl.IBCCityRegionID := StaticGetGlobalI(CityRegionID);
  SetLength(Gl.TSConfigArray, 0);
  SetLength(Gl.TSConfigArray, 3);
  Gl.TSConfigArray[0] := StaticGetGlobalI(TimeSeriesGroup0ID);
  Gl.TSConfigArray[1] := StaticGetGlobalI(TimeSeriesGroup1ID);
  Gl.TSConfigArray[2] := StaticGetGlobalI(TimeSeriesGroup2ID);
  Gl.SimpleHours := 1000;
  Gl.SimpleTimeSlices := (Gl.TSConfigArray[0] = 0);
  // The name sets must be read first. They used to be read later in the open, so this test saw no sets
  // (or the sets of the area open before) and put the area back on the default set: an area saved with
  // French names in use came back marked as English, and the next switch then wrote the French names
  // over the English set. CGH 2026-11-26
  InitNameSets;
  NameSet := GetNameSetFromID(Gl.LastDataNameSetID);
  if NameSet.ID = -9 then
    begin
      Gl.LastDataNameSetID := -2;
      Gl.CurDataLang := 'EN';
    end
  else
    begin
      Gl.LastDataNameSetID := NameSet.ID;
      Gl.CurDataLang := NameSet.LangCode;
      if trim(Gl.CurDataLang) = '' then // saved automatically, language not yet checked: taken to be English
        Gl.CurDataLang := 'EN';
    end;
  // Gl.Highlightrow := ''  -- moved to InitAreaUIGlobals (UI-only).
  ResetRoots(RootArrayCalc, Gl.RootPointerCalc, 'OpenArea');
  ResetRoots(RootArrayParse, Gl.RootPointerParse, 'OpenArea');
end;


// -------------------------------------------------------------------------------------------------
//  Fills the list of the variable numbers reserved for user variables (up to 400).
// -------------------------------------------------------------------------------------------------
procedure MakeUserVarArray; // Now supports 400 user variables

var
  ID, i: integer;

begin
  SetLength(UserVarIDs, NumUserVarIDs);
  UserVarIDs[0] := UserVar1ID;
  UserVarIDs[1] := UserVar2ID;
  UserVarIDs[2] := UserVar3ID;
  UserVarIDs[3] := UserVar4ID;
  UserVarIDs[4] := UserVar5ID;
  UserVarIDs[5] := UserVar6ID;
  UserVarIDs[6] := UserVar7ID;
  UserVarIDs[7] := UserVar8ID;
  UserVarIDs[8] := UserVar9ID;
  UserVarIDs[9] := UserVar10ID;

  UserVarIDs[10] := UserVar11ID;
  UserVarIDs[11] := UserVar12ID;
  UserVarIDs[12] := UserVar13ID;
  UserVarIDs[13] := UserVar14ID;
  UserVarIDs[14] := UserVar15ID;
  UserVarIDs[15] := UserVar16ID;
  UserVarIDs[16] := UserVar17ID;
  UserVarIDs[17] := UserVar18ID;
  UserVarIDs[18] := UserVar19ID;
  UserVarIDs[19] := UserVar20ID;

  UserVarIDs[20] := UserVar21ID;
  UserVarIDs[21] := UserVar22ID;
  UserVarIDs[22] := UserVar23ID;
  UserVarIDs[23] := UserVar24ID;
  UserVarIDs[24] := UserVar25ID;
  UserVarIDs[25] := UserVar26ID;
  UserVarIDs[26] := UserVar27ID;
  UserVarIDs[27] := UserVar28ID;
  UserVarIDs[28] := UserVar29ID;
  UserVarIDs[29] := UserVar30ID;

  UserVarIDs[30] := UserVar31ID;
  UserVarIDs[31] := UserVar32ID;
  UserVarIDs[32] := UserVar33ID;
  UserVarIDs[33] := UserVar34ID;
  UserVarIDs[34] := UserVar35ID;
  UserVarIDs[35] := UserVar36ID;
  UserVarIDs[36] := UserVar37ID;
  UserVarIDs[37] := UserVar38ID;
  UserVarIDs[38] := UserVar39ID;
  UserVarIDs[39] := UserVar40ID;

  UserVarIDs[40] := UserVar41ID;
  UserVarIDs[41] := UserVar42ID;
  UserVarIDs[42] := UserVar43ID;
  UserVarIDs[43] := UserVar44ID;
  UserVarIDs[44] := UserVar45ID;
  UserVarIDs[45] := UserVar46ID;
  UserVarIDs[46] := UserVar47ID;
  UserVarIDs[47] := UserVar48ID;
  UserVarIDs[48] := UserVar49ID;
  UserVarIDs[49] := UserVar50ID;

  UserVarIDs[50] := UserVar51ID;
  UserVarIDs[51] := UserVar52ID;
  UserVarIDs[52] := UserVar53ID;
  UserVarIDs[53] := UserVar54ID;
  UserVarIDs[54] := UserVar55ID;
  UserVarIDs[55] := UserVar56ID;
  UserVarIDs[56] := UserVar57ID;
  UserVarIDs[57] := UserVar58ID;
  UserVarIDs[58] := UserVar59ID;
  UserVarIDs[59] := UserVar60ID;

  UserVarIDs[60] := UserVar61ID;
  UserVarIDs[61] := UserVar62ID;
  UserVarIDs[62] := UserVar63ID;
  UserVarIDs[63] := UserVar64ID;
  UserVarIDs[64] := UserVar65ID;
  UserVarIDs[65] := UserVar66ID;
  UserVarIDs[66] := UserVar67ID;
  UserVarIDs[67] := UserVar68ID;
  UserVarIDs[68] := UserVar69ID;
  UserVarIDs[69] := UserVar70ID;

  UserVarIDs[70] := UserVar71ID;
  UserVarIDs[71] := UserVar72ID;
  UserVarIDs[72] := UserVar73ID;
  UserVarIDs[73] := UserVar74ID;
  UserVarIDs[74] := UserVar75ID;
  UserVarIDs[75] := UserVar76ID;
  UserVarIDs[76] := UserVar77ID;
  UserVarIDs[77] := UserVar78ID;
  UserVarIDs[78] := UserVar79ID;
  UserVarIDs[79] := UserVar80ID;

  UserVarIDs[80] := UserVar81ID;
  UserVarIDs[81] := UserVar82ID;
  UserVarIDs[82] := UserVar83ID;
  UserVarIDs[83] := UserVar84ID;
  UserVarIDs[84] := UserVar85ID;
  UserVarIDs[85] := UserVar86ID;
  UserVarIDs[86] := UserVar87ID;
  UserVarIDs[87] := UserVar88ID;
  UserVarIDs[88] := UserVar89ID;
  UserVarIDs[89] := UserVar90ID;
  UserVarIDs[90] := UserVar91ID;
  UserVarIDs[91] := UserVar92ID;
  UserVarIDs[92] := UserVar93ID;
  UserVarIDs[93] := UserVar94ID;
  UserVarIDs[94] := UserVar95ID;
  UserVarIDs[95] := UserVar96ID;
  UserVarIDs[96] := UserVar97ID;
  UserVarIDs[97] := UserVar98ID;
  UserVarIDs[98] := UserVar99ID;
  UserVarIDs[99] := UserVar100ID;
  ID := 1720;
  for i := 100 to 399 do
    begin
      UserVarIDs[i] := ID;
      Inc(ID);
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Sets up the dictionary data module when it is created. In LEAPCalc it also applies the database
//  defaults that the LEAP program takes from its form file.
// -------------------------------------------------------------------------------------------------
procedure TDictionary.DataModuleCreate(Sender: TObject);

var
  i: integer;

begin
  // Apply NexusDB infrastructure defaults in code, but ONLY for the
  // worker (LEAPHEADLESS). The IDE's DFM-streamed values are already
  // correct -- re-setting properties on already-streamed components
  // (e.g. TnxSession.ServerEngine := X when X is already the value)
  // has subtle side effects that cause Calculate to no-op (Freedonia
  // regression caught this: 0ms calc, 0-byte bin). DFM works for IDE;
  // only the worker needs to override (Options := [] to disable
  // idle-unload, which would invalidate blob handles in a short-lived
  // process).
  if IsCalcWorker then
    LEAPDbInfra.ApplyInfraDefaults(nxServerEngine, nxsqlEngine, nxSession, LEAPDbInfra.lirWorker);
  AllBranchTypesSet := [BTypeAreaRoot, BTypeDemandCategory, BTypeModule, BTypeProcess, BTypeDemandTechnology, BTypeProcessCategory, BTypeOutputCategory, BTypeOutput, BTypeKeyAssumptionCategory, BTypeKeyAssumption, BTypeResourceRoot, BTypePrimaryCategory, BTypeSecondaryCategory,
    BTypeResource, BTypeStatDiffRoot, BTypeStockChangeRoot, BTypeStatDiffPrimaryCategory, BTypeStatDiffSecondaryCategory, BTypeStockChangePrimaryCategory, BTypeStockChangeSecondaryCategory, BTypeStatDiff, BTypeStockChange, BTypeNonEnergyCategory, BTypeNonEnergy, BTypeAuxCategory, BTypeAux,
    BTypeFeedstockCategory, BTypeFeedstock, BTypeDMDPollution, BTypeTRNPollution, BTypeDemandFuel, BTypeIndicatorCategory, BTypeIndicator, BTypeEmissionConstraint, BTypeLandCategory, BTypeLandConvCategory, BTypeLandConv, BTypeLandRoot, BTypeLandType, BTypeRSCLandType,
    BTypeExtractionEnvLoading, BTypeRegionalImport, BTypeLoadShapesCategory, BTypeLoadShape, BTypeTransformationRoot, BTypeEmissionConstraintCategory];

  Gl.RelRiskCache := TRelRiskDictionary.Create;
  OpenAreas := TStringList.Create;
  DicDatabase.Close;
  DicDatabase.AliasPath := '';
  MakeUserVarArray;
  for i := 0 to ComponentCount - 1 do
    if Components[i] is TnxTable then
      begin
        TnxTable(Components[i]).Close;
      end
    else if Components[i] is TnxQuery then
      begin
        TnxTable(Components[i]).Close;
      end;
end;

// -------------------------------------------------------------------------------------------------
//  Frees what the dictionary data module owns when it is destroyed.
// -------------------------------------------------------------------------------------------------
procedure TDictionary.DataModuleDestroy(Sender: TObject);
begin
  Gl.RelRiskCache.Free;
  OpenAreas.Free;
end;


initialization

Gl.APITreeCached := false;
SEInxTable.IgnoreChanges := false;
Randomize;

end.
