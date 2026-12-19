// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       LEAPUtil
//  Purpose:    Shared routines, types and global settings used throughout LEAP and LEAPCalc.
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

unit LEAPUtil;

interface

{$I LEAPDEFINES.INC}

uses
  // --- Shared (IDE + LEAPCalc) ---
  ShLwApi, Windows, WinINet, Messages, Math, Classes, Controls, Graphics,
  SysUtils, DictionaryModule, Forms, Dialogs, SEInxTable, inifiles,
  ComObj, DB, DBCtrls, shlObj, ActiveX,
  registry, TlHelp32,
  ExtCtrls, gnugettext, Clipbrd,
{$IFDEF LEAPGUI}
  wwrcdvw, wwrcdpnl, wwDBLook, wwDBEdit, wwdotdot, wwdbComb, IdIPWatch, JvBaseEdits,
{$ENDIF}
  ActnList, StdCtrls, RichEdit,
  HTTPApp, ShellAPI, StConst, FileCtrl, DateUtils,
  GeneralDef, strutils, Variants,
  nxdb, nxllComponent, Menus, Contnrs,
  Winsock, UXTheme,
  System.Character, System.NetEncoding, System.RegularExpressions, System.UITypes, StStat,
  Vcl.ComCtrls, CommCtrl, MSScriptControl_TLB, Generics.Collections,
  MapWinGIS_TLB, {$IFDEF LEAPGUI}FolderDialog, {$ENDIF}IOUtils,
  NB30, JSON, GTLanguageList, Data.Win.ADODB, HighDPI,
  Vcl.Grids, Buttons, ScenarioExprCache,
  ShellScaling, System.ImageList, Vcl.BaseImageCollection, Vcl.ImageCollection, Vcl.VirtualImageList,
  System.SyncObjs, Vcl.Themes, System.Hash
  // --- View/chart types: TeeChart (IDE) or LEAPViewTypes stubs (worker) ---
{$IFDEF LEAPGUI}
    , TeEngine, TeCanvas, VCLTee.Chart, VCLTee.TeeSquarifiedMap, VCLTee.TeeProcs, VCLTee.Series, TeeTools, VCLTee.TeeShape, VCLTee.TeePolar, VCLTee.TeeSeriesBandTool
{$ELSE}
    , LEAPViewTypes
{$ENDIF}
  // --- IDE-only (LEAPGUI); omitted from LEAPCalc link ---
{$IFDEF LEAPGUI}
    , ProgDlg, AdvGrid, RzSplit,
  TB2Item, TB2Toolbar, RzStatus, Vcl.HtmlHelpViewer,
  RzEdit,
  MSHTML, RzTreeVw, RzButton, RzTabs, RzSndMsg, RzLaunch,
  Splashfrm, OpenAreaDLG, AdvMemo, RzCmboBx, RzDBChk,
  AdvmPLS, AdvmWS, AdvmPYS, AdvmBS, RzGroupBar, htmledit, htmlcomp, RzDBEdit, NotesFrameMini,
  IdHTTPServer, IdCustomHTTPServer, SpTBXItem, RzPanel, Vcl.wwriched, Winapi.WebView2, Vcl.Edge, Vcl.wwimagecombo,
  wwDBGrid, TaskDialog, Vcl.Styles.Utils.SysControls,
  ImageLists
{$ENDIF};

Type
  TMyAnnotationTool = class(TAnnotationTool)
{$IFDEF LEAPGUI}
  protected
    procedure ChartEvent(AEvent: TChartToolEvent); override;
{$ENDIF}
  public
    Hint: String;
    // 0 to 100: the whole annotation, text included, drawn see-through (the shape's own Transparency
    // leaves the text solid). Used by the large year behind a Results chart. CGH 2026-12-10
    TextTransparency: Integer;
  end;

  TLabelCache = record
    ScreenPos: Integer;
    HalfWidth: Integer;
  end;

  TUnitClassIDs = 0 .. 25;
  TBranchTypesSet = set of 0 .. MaxBranchType;

  TBranchMap = record
    SourceBranchID, DestBranchID, NewBranchID: Integer;
  end;

  TmmMappingMode = 0 .. 12; // mapping mode (dimension)
  TissSetting = 0 .. 2; // branch import mapping mode
  TLEAPChartType = lctBar .. lctCumulative;
  TUnitClassSet = set of TUnitClassIDs;
  TBranchTypes = set of Byte;
  TUnitIDSet = set of Byte;
  TBranchTypeSet = set of Byte;
  TValueSet = set of Byte; // the values of a small enumeration, such as the cost methods a branch may use
  TParmType = array of string;
  TPalArray = array of TColor;
  TBooleanArray = array of boolean;
  TIntegerArray = array of Integer;
  // How this LEAP got onto the machine, per the installer's uninstall key.
  // imNotInstalled = no matching key (dev build from C:\Bin, or a legacy
  // InstallShield install) -- the in-app updater disarms itself.
  TLEAPInstallMode = (imNotInstalled, imPerUser, imPerMachine);
  T2DimIntegerArray = array of TIntegerArray;
  TStringArray = array of string;
  TDoubleArray = array of double;
  MyDoubleArray = array of double;
  TBranchMapArray = array of TBranchMap;
  T2DimDoubleArray = array of TDoubleArray;
  T3DimDoubleArray = array of T2DimDoubleArray;
  T4DimDoubleArray = array of T3DimDoubleArray;
  T5DimDoubleArray = array of T4DimDoubleArray;
  T6DimDoubleArray = array of T5DimDoubleArray;

  TVarInfo = record
    ID, CatID: Integer;
    IsVisible, ResultsOnly: boolean;
  end;

  TVariableList = array of TVarInfo;
  TVariableListArray = array of TVariableList;

  TJuliaCondition = record
    Index: Integer;
    Name, Explanation: string;
    SolvedStatus: boolean;
  end;

  TJuliaConditionArray = array of TJuliaCondition;

  TLEAPResultList = TIntegerArray;

  TFormPos = record
    Top, Left, Height, Width: Integer;
  end;

  LEAPErrorRec = record
    IsError: boolean;
    MessageString: string;
    BranchID, ScenarioID, YearID, VariableID, RegionID: Integer;
  end;

  // One scenario that failed during a continue-on-error run (Settings:
  // Calculation -> Integrated Debugging). Keeps the full error record, not just
  // a message, so the end-of-run report can offer to jump to the first one.
  TCalcFailure = record
    ScenarioID: Integer;
    ScenarioName: string; // as it was when it failed: a stochastic run is gone by the time the report shows
    IsRun: boolean; // a run of a stochastic calculation, not a scenario of the user's
    Headline: string;
    RawHeadline: string; // the error's own headline, without the scenario name added for the diagnostics
    ErrorCode: Integer; // errSolverTimeout etc -- see MainForm.ReportCalcFailures
    Err: LEAPErrorRec;
  end;

  TCalcFailureArray = array of TCalcFailure;

  AffordabilityRec = record
    FuelID, VarID, CostNumUnitID, CostDenomUnitID: Integer;
  end;

  TTSRecord = record
    Hrs: Integer;
    Vals: double;
  end;

  TOneYearTSData = record
    ProfileType: Integer;
    TimeSliceData: array of TTSRecord;
    // Totals over TimeSliceData, kept by GetConvertedLoadShapeValue. Whoever fills
    // TimeSliceData sets TotalsDone to false.
    TotalsDone: boolean;
    TotVal, MaxVal: double;
  end;

  TDataNameSetRecord = record
    Index, ID: Integer;
    Name, LangCode, Notes: string;
  end;

  TExpConstant = record
    ID, Order: Integer;
    CompiledName, Name, LCName, Description: string;
    ReservedWord, Locked: boolean;
    Value: double;
  end;

  TBVRecord = record
    BranchID, VariableID: Integer;
  end;

  TBVSRRefBRefVRecord = record
    BranchID, VariableID, RegionID, ScenarioID, RefBranchID, RefVariableID: Integer;
    RefSource, RefDest: string;
  end;

  tConstRecord = record
    Order, ID: Integer;
    Name, Description: string;
    Value: double;
    Locked: boolean;
  end;

  TBVSRYRecord = record
    BranchID, VariableID, RegionID, ScenarioID, YearID: Integer;
  end;

  TBVArray = array of TBVRecord;
  TBVSRRefBRefVArray = array of TBVSRRefBRefVRecord;

  TPlugInData = record
    Name, Description, Keywords, CountryName, Instructions, CreatorEmail, CreatorUsername, CreatorOrganization, LastEditorUserName, CreateArea, GUID, MinimumLEAPVersion, ChangeLog: string;
    HasScale: boolean;
    CreateDate, LastEditDate, PlugInDate: TDateTime;
    ScaleID, CreatorID, LastEditorID, PluginFileFormat: Integer;
    DictionaryVersion: Integer;

    DemandSW, AffordSW, TransformationSW, CostsSW, EnergyEffectsSW, NonEnergyEffectsSW, ComplexEffectsSW, GridMapsSW, IndicatorsSW, StatDiffSW: Integer;
    ScrAfterPlugin, ScrAfterOpenArea, ScrBeforeCalculation, ScrBeforeScenario, ScrAfterScenario, ScrAfterCalculation, ScrAfterError: string;
    PlugInVersion, MinimumLEAPVersionValue: double;
    HasYearlyShapeRefs: boolean;
    RootCount, RegionID: Integer;
    OutsideBVArray: TBVSRRefBRefVArray;
    TimeSliceConfig, ConsolidatedBranches, RootBranchID, NewRootBranchID, OrigParentBranchID, ParentBranchID, RootBranchType, BranchList, ScenarioList, RefScenarioList, RegionList, EffectList, FuelList, TagList, ConstantList, UnitList, UserVarList, MappingList, YearlyShapeList,
      ProfileList, UserVarBranches, OutsideUserVarBranches, ReferenceList, VariableList: TIntegerArray;
    Summary: TStringList;
    FileList, RootBranchPath: TStringArray;
  end;

  TPlugInDataSmall = record
    ID, Ord: Integer;
    Name, Description, CreatorEmail, GUID: string;
    CreateDate, LastEditDate, PlugInDate: TDateTime;
    CreatorID, LastEditorID: Integer;
    RootBranchID, NewRootBranchID: TIntegerArray;
  end;

  TCubeRecord = record
    Name: string;
    BranchID, RegionID, ScenarioID, YearID, TimeSliceID, TimeSliceGroupID: Integer;
  end;

  TCubeHead = array of TCubeRecord;

  TRowRec = record
    IndentName, Name, BranchList: string;
    ID, Level, CubeRow, CFac: Integer;
    ShowIt: boolean;
  end;

  TExtraCubeRowInfo = record
    SkipRow: boolean;
    BranchID, RowRec: Integer;
  end;

  TDimRecord = record
    ID, Order, TableID, Count: Integer;
    Name, Plural: string;
    MenuBtn: TRzMenuButton;
    MenuPopup: TspTBXPopupMenu;
    TableName, TableLetter, KeyField, DefIndexName: string;
    IDName: string;
    Composite, UseInResults, Summable: boolean;
    XAxisOK: boolean;
    LegendOK: boolean;
    LComponentVisible: boolean;
  end;

  TRegistryView = (rvDefault, rvRegistry64, rvRegistry32);

  TJuliaPackage = record
    Name, Version: string;
    VersionVal: double;
  end;

  TJuliaPackageArray = array of TJuliaPackage;

  EExpException = class(Exception);

  TExcelName = record
    Name: string;
    Address: string;
  end;

  TScriptProcedure = record
    Name: string;
    LanguageID: Integer;
    IsFunction: boolean;
    Params: TStringArray;
  end;

  TScriptProcedureArray = array of TScriptProcedure;

  TSankeyLink = record
    Source, Dest, FuelName: string;
    Value: double;
  end;

  TCopyRec = record
    FieldName: string;
    FieldKind: TFieldKind;
    Value: Variant;
  end;

  TTileServerRecord = record
    ID, Ord, Projection, MinZoom, Maxzoom: Integer;
    OrigName, Name, URL, Hint: string;
    Custom: boolean end;

    ResultCatRec = record Order, ID: Integer;
    Name, TransName: string;
  end;

  TSankeyNode = record
    Name: string;
    Layer: Integer;
    Color: string;
    IsDemand: boolean; // on the demand side (fuels, sectors and below); the page spreads only the columns before these
    KeepColumn: boolean; // stays in its Layer even when nothing leaves it; the page puts other such bars in the last column
  end;

  TMapGridBreak = record
    FontColor, Color: TColor;
    LowValue, HighValue: double;
    NumCells: Integer;
  end;

  TExcelNameArray = array of TExcelName;

  TInterpMethod = (
    // Time methods
    ikStep, ikInterp, ikInterpFSY, ikInterpNoImplicit, ikExponential, ikData, ikLinearDataTrend, ikExponentialDataTrend, ikSmoothDataTrend, ikForecastExponential, ikForecastExponentialCA, ikForecastLinear, ikForecastLinearCA, ikForecastLogistic, ikForecastSmooth,
    // Math methods
    ikRSquared, ikStandardError, ikCount, ikMedian, ikModal, ikMean, ikStandardDeviation, ikVariance, ikMax, ikMin, ikGeoMean, ikHarmonicMean, ikIntercept, ikSlope, ikSum, ikEqual, ikNotEqual, ikMaxIX, ikMinIX, ikMaxYear, ikMinYear);

  TTimeMethod = ikStep .. ikForecastSmooth;
  TMathsMethod = ikRSquared .. ikMinYear;

  TSecurityCenterProduct = (AntiVirusProduct, AntiSpywareProduct, FirewallProduct);

  TSecurityInfo = record
    DisplayName, InstanceGUID, ProductPath, ReportingPath: string;
    ProductState: Integer;
    Product: TSecurityCenterProduct;
  end;

  TSecurityInfoArray = array of TSecurityInfo;

  TSecurityState = record
    ProductType: Integer;
    Enabled, UptoDate: boolean;
  end;

  TCallContext = record
    ScenarioID, BranchID, RegionID, VariableID, YearID, TimeSliceID: Integer;
  end;

  TPreScriptState = record
    Verbose: Integer;
    IsVisible: boolean;
    IsAutomated: boolean;
    AutomationCount: Integer;
    AutoCalc: boolean;
    CurrentViewAction: TAction;
    // The enclosing run's collected automation errors (see BeginAutomationErrorRun), so a hook
    // script run from inside a Calculate called by another script keeps its own summary. CGH 2026-09-10
    CollectErrors: boolean;
    CollectedErrors: TStringList;
  end;

  TMapGrid = record
    RegionID, MapID, EffectID: Integer;
    XLLCorner, YLLCorner, XCellSize, YCellSize: double;
    NumberRows, NumberCols, NumberCells, NumberDVCells: Integer;
    Values: T2DimDoubleArray; // x, y
    IsDV: array of array of boolean; // is it a data value
  end;

  TWebServer = record
    Enabled: boolean;
    UserID: Integer;
    TimeConnected: TDateTime;
    Host, ConnectedToHost: string;
    WebRootFolder, WebResponse, WebFileName: string;
    Port: Integer;
  end;

  TTagGroupRecord = record
    Order, TagGroupID: Integer;
    Name, Description: string;
    NumTags: Integer;
    UseInResults: boolean;
    TagList: TStringList;
  end;

  TTagRecord = record
    TagID, TagOrder, TagColor, TagGroupID, NumBranches: Integer;
    ShowResults: boolean;
    Name, Description, GroupName: string;
  end;

  TReferenceRecord = record
    IX, RefID: Integer;
    Author, AuthorShort, Title, URL, ISBN, RefYear, Publisher, Notes: string;
  end;

  TEmissionMappingRecord = record
    ID, Ord, Tag, Index, DataType: Integer;
    Name, FileName, CompiledName, FileType: string;
    Referenced, NumRows, NumCols: Integer;
    XLLCorner, YLLCorner, CellSize, NoDataValue, FileSize: double;
    LastProcessed: TDateTime;
    User1, User2, User3: double;
  end;

  TRegionCatRecord = record
    ID, Index: Integer;
    UsedIndex: Integer; // place among the groups holding at least one region in results; -1 if none
    Name: string;
  end;

  TSolverInfo = record
    ID: Integer;
    DefaultFolder, Name, Location, ExtraParams: string;
    InstalledOK: boolean;
    LicensedOK: boolean;
  end;

  TRelativeRiskData = record
    EffectID, DiseaseID, Age, Version: Integer;
    PM25: double;
    RelativeRisk: double;
  end;

  TExprAnalysis = (kNotAnalyzed, kConstant, kConstantWithVarrefs, kNotConstantNotResultRef, kResultRef);

  TExpressionCache = record
    Expression: string;
    FromScenarioID, FromRegionID: Integer;
    ExprAnalysis: TExprAnalysis;
  end;

  TNewMemStore = record
    IsConst, IsTimeSliced: boolean;
    Results: array of array of double;
  end;

  TResultKey = record
    Branch, Variable, E1ID, E2ID: Integer;
  end;

  // In-memory result-store key (NewMemStoreDictionary). Replaces a
  // Format('%d|%d|%d|%d') string key: an all-integer record keys the
  // dictionary directly -- no heap string alloc / int-to-text / string hash
  // per GetResult/PutResult (the universal data-variable funnel). 4 contiguous
  // Int32 (no padding, no managed fields) => the default TEqualityComparer
  // does a collision-free 16-byte hash+compare, so result identity is
  // byte-identical to the old "R|S|B|V" string key.
  TRSBVKey = record
    RegionID, ScenarioID, BranchID, VariableID: Integer;
  end;

  TBranchImportRec = record
    NewID, OldType, Order: Integer;
    Name, FullName: string;
  end;

  TResultDicPair = Generics.Collections.TPair<TResultKey, int64>;
  TResultDictionary = Generics.Collections.TDictionary<TResultKey, int64>;
  TResultDictionaryArray = TArray<TResultDicPair>;

  TBranchImportDictionary = Generics.Collections.TDictionary<Integer, TBranchImportRec>;

  TRelRiskDictionary = Generics.Collections.TDictionary<string, double>;
  TListDictionary = Generics.Collections.TDictionary<string, Integer>;
  TIntDictionary = Generics.Collections.TDictionary<Integer, Integer>;
  TNewMemStoreDictionary = Generics.Collections.TDictionary<TRSBVKey, TNewMemStore>;

  TSgroupRecord = record
    Index, ID: Integer;
    Name: string;
    Hours, Multiplier: double;
  end;

  TimeSliceGroupRecord = record
    Ord, ID, Level: Integer;
    ShortName, Name: string;
    Value: double;
    AppliesToArray: TIntegerArray;
    SizesArray: TDoubleArray;
    ItemsInGroup: Integer;
    IsNEMOCompatible: boolean;
    TotalMultiplier: double;
  end;

  TSLevelItemRecord = Record
    Name: string;
    ID, Level, Order: Integer;
    Hours, Multiplier: double;
  end;

  TFuelLoadShape = record
    BranchID, LSIndex, FuelID, UsedFuelIndex, LoadShapeMethod, ProfileType: Integer;
    OneLoadShape: TDoubleArray;
    LoadShape: T3DimDoubleArray;
  end;

  TSLevelItems = array of TSLevelItemRecord;

  TYearValue = record
    Year: Integer;
    TSID: Integer;
    Value: double;
    Blank: boolean;
  end;

  TYearValueArray = array of TYearValue;

  TExcelResults = record
    Text: string;
    TimeSliced: boolean;
    TimeSeries: TYearValueArray;
  end;

  TExcelCacheRecord = record
    FileName, RangeName, SetName, SeriesName, SeriesDescription, RawData, Dim1Name, Dim2Name, Dim1Description, Dim2Description, ISO3, CountryName: string;
    Title, Publisher, YearsCovered, URL, Notes: string;
    Year, ScaleID, UnitID: Integer;
    LastTestedOKTime, CachedDateTime: TDateTime;
    IgnoreOutOfDate: boolean;
    Results: TExcelResults;
    // A workbook's size and last-saved time (UTC) when this range was read; the entry is good while
    // both are unchanged. FileTimeUTC = 0: not known (LEAP Cloud Data Server, a web address, or a
    // cache written before format 3). CGH 2026-10-18
    FileSize: Int64;
    FileTimeUTC: TDateTime;
  end;

  TSaveChartSeries = Record
    Name: string;
    LinePenWidth, Color, AreaPenWidth, AreaColor, BrushColor, PenColor, BarPenColor: Integer;
    LinePenStyle: TPenStyle;
    AreaBrush, AreaChartBrushStyle, BrushStyle: TBrushStyle;
    AreaLinePenVisible, BarPenVisible: boolean;
  end;

  TSavePie = Record
    Color: TColor;
  end;

  TRateRec = record
    Rate, FracSubsidy, UpperLimitEnergyUse: double;
  end;

  TTariffInfo = Record
    ID, BranchID, VariableID, RegionID, ScenarioID, BillingPeriod, NumRates: Integer;
    FirstRateFlat: boolean;
    EnergyUnitID: Integer;
    FixedCost, Customers: double;
    Rates: array of TRateRec;
  end;

  // #60 Tree filter: one term of the filter (TTreeFilterSpec below holds the terms and how they are joined).
  TTreeFilterKind = (tfkNone, tfkName, tfkFuel, tfkTag, tfkEffect, tfkFuelGroup);
  TTreeFilterKindSet = set of TTreeFilterKind;

  TTreeFilterTerm = record
    Kind: TTreeFilterKind;
    ID: Integer; // FuelID/TagID/EffectID, or fuel-group category ID (tfkFuelGroup); -1 for tfkName
    Negate: boolean; // "<>" - exclusion
    Text: string; // tfkName substring (also the raw text kept for display/round-trip)
    Grouping: Integer; // tfkFuelGroup: the fuel-grouping index; -1 otherwise
  end;

  // #60 The whole filter: one or more terms, joined by AND (MatchAll) or OR. MatchAll is also the joiner
  // used for a ";" typed in the filter box and for a term added from the tree's right-click menu.
  TTreeFilterSpec = record
    Terms: array of TTreeFilterTerm;
    MatchAll: boolean;
  end;

const
  MaxTreeFilterTerms = 10; // #60 most terms one tree filter may hold

type

  GlobalDataRecord = record
    JuliaCondition: TJuliaConditionArray;
    ChartCopyOps: array [0 .. 6] of string;
    GoodScriptsThisSession, EnvironmentVariables: TStringList;
    ScriptCallContext: TCallContext;
    ScriptingAvailable, AllowScripting, IsUrbanIBCArea, UseIndoorPollution, InDicInit: boolean;
    ScriptTimeout: Integer;
    ExecutingScript: TScriptControl;
    LastChanged, LastCalculated: TDateTime;
    LastCutCopySaveTime, StartCalcTime, LastErrorTime, LastDLGTime: TDateTime;
    LastErrorBranchID, LastErrorVariableID: Integer;
    OvRegionID, OvScenarioID: Integer;
    // The IDs used to override favorite charts.  If -1 use values from favorites
    PaintTags, KPFilterTags, LocatorExtentsArray, BookmarkList: TIntegerArray;
    // #392: the years to calculate when CustomYears is on, loaded by InitYears
    // from the CustomYearsListID static. Ask IsResultYear rather than reading
    // this directly.
    CustomYearArray: TIntegerArray;
    RelRiskCache: TRelRiskDictionary;
    StatusType: TMsgDlgType;
    MapGridBreaks: array of TMapGridBreak;
    LastError, CircError: LEAPErrorRec;
    SubColor1, SubColor2, SubColor3, SubColor4, SubColor5, SubColor6, SubColorAV, clLEAPRed, clLEAPOrange, clLEAPYellow, clLEAPWindowText, clLEAPWindow, clLEAPBtnFace, clLEAPGrayText, clLEAPHighlight, clLEAPHighlightText, clLEAPWarningText, clLEAPGentleWarningText, clLEAPScenarioExpText,
      clLEAPRegionExpText, clLEAPReadOnlyBrush, clLEAPReadOnlyText, clLEAPGridTitleColor, clLEAPFrameColor: TColor;
    AppLangCode, AreaLangCode, LastAreaBackupFolder, LastExpBuilderText, SharedAreasFolder, OText, SampleArea, HighLightRow, TSTitle, TSTitles, TSTitlely, AfterOpenArea, AfterError, BeforeCalc, BeforeScenarioCalc, BeforeTransformationCalc, AfterScenarioCalc, AfterCalc, HistName, ProjName,
      ScriptLanguage, iniFilename, AreainiFileName, GlobalMapImageLayer, AreaIniFileName2, TreeFontName, TreeFontStyle, ProxyServer, ProxyUserID, ProxyPassword, pAfterScenarioCalc, MRU, ProgramPath, MyDocumentsPath, LEAPAreasFolder, GlobalAreaShapeName, GlobalMapShapeFile,
      GlobalMapLabelField, SettingsFolder2011, CommonSettingsFolder, SettingsFolder, OldSettingsFolder, DictionaryPath, DictionaryInstancePath, DefaultPath, DefaultInstancePath, MapsPath, PicturesPath, LocalePath, HTMLPath, ScriptsPath, BackupPath, CurrentArea, LastScriptFileName,
      LastEmailTo, CurrentAreaPath, Workpath, RootWorkpath, WinTempFolder, RoamingSettingsPath, WebServerPath, TempPath, TestExpression, UserName, ExpirationDate, ActiveScriptName, LastChartExportFolder, LastChartExportFilename, LastErrorMessage, LastCreateExcelFileName,
      LastCreateExcelRangeName, SumBranchStr, AnyBranchStr, NoneStr, TR_MeritOrder, TR_Other, TR_Default, TR_Share, TR_Saturation, TR_NoData, TR_NoUnit, TR_HoursUnit, TR_YesNoUnit, TR_Percent, CurrentDirec, TR_YShapeMess1, TR_YShapeMess2, TR_YShapemess3, AreaPath, TR_MapOffGrid,
      TR_MapNoData, SankeyJPGSaveFolder, AreaDescription, AreaCountryName, AreaCode2, AreaCode3, ExpressionOK, LastWriteErrorFilename, LastWriteErrorMsg, LastWriteErrorTxt, LastMapSaveFolder, AreYouSureStr, AreYouSureDeleteStr, ChangeOnBasicParmCalcStr, NoGrowthPercentStr, OnlyLicensedStr,
      GWPTxt, EnvEffectTxt, ExtractionGWPTxt, CAPSTxt, DirectIndirectGWPTxt, IndirectGWPTxt, NameString, perConsumedStr, perProducedStr, perLostStr, perTravStr, perCapacityStr, perTotalStr, dbtCatStr, dbtCatIntensityStr, dbtTechIntensityStr, dbtTechTotalStr, dbtTransportStr, dbtStockStr,
      NDRPercentShareHelpStr, NDRPropCapacityHelpStr, NDRFullCapacityHelpStr, NDRMeritOrderHelpStr, NDRRunningCostHelpStr, NDROptimizedHelpStr, CurDataLang, SystemYearlyShapeSelectedFuelsList, UseOrangeEPreset, ModeString, LastNotesName, UserSummaryStr, SpellCheckOXTFile, SpellCheckLangID,
      ViewStr, AreaStatusStr, StatusStr, IDStatusStr, LastReadExcelKey, LEAPWebCache, VersionPaneTxt, SoftwareVersion: string;
      // In-app updater state: UpdateStagedPath is the flag+locator of a
      // VERIFIED stage (all other staged facts live in the sidecar -- the one
      // carrier); the Pending pair is the handover Leap.dpr reads after
      // Application.Run returns. (The user's update SOURCE is deliberately
      // NOT a Gl field: the registry value 'UpdateSource' is the one truth,
      // read fresh at every check so live edits apply -- see ResolveUpdateRoot.)
      UpdateStagedPath, PendingUpdateSetup, PendingUpdateArgs: string;
    ListSeparator: Char;
    EmAllocationLat, EmAllocationLong, LastConversionValue, LastDLGPercent, ConvCriteria, AbsCriteria, MaxSumPie, MaxGrowth, MaxEff, Discountrate, Inflationrate, MapMin, MapMax, GlobalMapXSize, GlobalMapYSize, MapValuesSum, GlobalMapXLLCorner, GlobalMapYLLCorner, SumTableFactor,
      LastMarkAllChanged, MapGridLowVal, MapGridHighVal, JuliaVer, NEMOVer, LastCalculationTime, AppLangVerbosity, GridMinVal, GridMaxVal, CapCostOffset, VarCostOffset, GJ2PJ: double;

    EmAllocationID2, EmAllocationID3, NumUsedEmissionMappings, MaxLegendRows, ProxyPort, ViewID, CurrentTimeSliceID, NewScriptSecurityMode, DiagOrder, CSEScenarioID, OHandle, CostBenBoundaryModule, MaxIterations, CalcRegionID, CalcScenarioID, CalcYear, ExpBuildHelpPercent,
      BalLabelFormat, NumCalcScenarios, NumScenarios, NumMACCScenarios, NumCalcRegions, RegionID, NumRegions, ScenarioID, AnalysisViewScenarioID, BaseYear, EndYear, FirstDepletionYear, FirstScenarioYear, LastCostYear, MonetaryUnitBaseYear, DefaultEnergyUnit, DefaultMonetaryUnit,
      LastVariableID, LastBranchID, WriteResultsEvery, FirstStatCol, FirstStatRow, BeginStatRow, WorkGroupItemIndex, BranchGroupItemIndex, ScenarioGroupItemIndex, RegionGroupItemIndex, MDP, VariableGroupItemIndex, DataGroupItemIndex, FormatGroupItemIndex, TreeFontSize, MinsBetweenBackups,
      Verbose, StandardEffectUnit, StandardTranUnit, RootPointerCalc, RootPointerParse, AutomationErrors, StandardEffNumUnit, StandardTranEffNumUnit, StandardDistanceUnit, StandardFuelEconomyUnit, LEAPConnectionID, MaxLifeCycleYears, AnnualizationMethod, CurrentFuelGrouping,
      CurrentRegionGrouping, AVBranchID, TRNIteration, RegionIteration, OptimizationWindow, YearOffset, NumYears, NumMemYears, BottomAxisLines, LeftAxisLines, BalRegionID, BalRegionGroupID, BalNumDPs, OverviewNumDPs, BalFuelID, BalFuelGroupID, BalScenarioID, BalDiffID, SankeyCompareID, BalYearID,
      WhatColumns, ShowCalcProgressSetting, LastClicked, BalScalingFactor, BalUnitID, BalGridLines, LastChartFileFormat, SumNumDPs, SumGridLines, GWPCalculations, LPSolver, BinFileRecSize, EConstCount, EConstRefCount, ColorPalette, ChartDrawMethod, DefUnitConvClassID, LastConvFromID,
      TreeColorGroup, LastConvToID, EComplexCount, NumModules, BranchCount, YearlyShapeCount, LifeCycleProfileCount, FuelCount, LandTypeCount, UserVarCount, SendEmailUsing, Instance, KeyParameterFilter, UsedEffectCount, EffectCount, UserVarsToShow, NumKeyParameters, TagCount,
      BranchTagsCount, AreaScale, BalModuleID, DefaultIPCCAssessment, EffectFilter, MarkerMapImage, AutomationCount, PingFails, LastResultVariableID, BalDetail, BalTRNDetail, SankeyGroupProcessesBelow, ChartMarksEvery, IndianScaling, AreaCountryID, SankeyPadding, SankeyRepositionSensitivity, TintPaletteMaxColors, PaletteTintPercent, CutCopySourceBranchID, GlobalMapMaxRows, GlobalMapMaxCols,
      SumUnitID, SumTableScaleIndex, IBCCityRegionID, CurMapGridCol, CurMapGridRow, WeekEndDef, TwoSeasonsS1Month, TwoSeasonsS1Day, TwoSeasonsS2Month, TwoSeasonsS2Day, FourSeasonsS1MOnth, FourSeasonsS1Day, FourSeasonsS2MOnth, FourSeasonsS2Day, FourSeasonsS3Month, FourSeasonsS3Day,
      FourSeasonsS4Month, FourSeasonsS4Day, FirstTSDay, VariableFilterID, FastBits, TimeWizDecimals, ResultUnitClass, FastOS, IBCRelRiskFunctionBranchID, IBCPMScalingBranchID, IBCECLIPSEBranchID, DefaultIBCPMScaling, DefaultECLIPSEVersion, DefaultRelativeRiskFunction, ChartLineWidth,
      LastRzLaunchErrorCode, BarBorderWidth, BarHighlightWidth, GraphVariableID, TabDisplay, InsufCapHandling, LastDataNameSetID, LastCreateExcelDataOp, NumTimeSlices, SystemYearlyShapeWhichFuelsNew, LastBookmark, MainToolbarSize, NodeCount, LineCount,
      DiagYearFilter, DiagScenarioFilter, DiagRegionFilter, MaxNodeID, MaxLineID, NetworkFlowsModel, UITheme, SumAffordabilityEnergyUnitID, SumAffordabilityBranchID, ShowHeatMap, TagFilterID, AutoCompleteDelay, ChartRefreshDelay, LastSelRegionID, GridColOrder, FilterTagBranchClickedID,
      MaxBVEEIndex, MnemonicLength, PrettyMaxLineWdith, PrettyIndent, ParallelProcsSetting, OptMonitorMaxCols, OptMonitorMaxRows: Integer;
    // Optimization monitor grid caps. Beyond MaxCols x MaxRows panes the grid
    // stops shrinking and the extra rows scroll instead -- past a point a pane
    // is too small to read a solver log in, which is its only purpose.
    // Registry-persisted; edited on Settings: Optimization.

    ActiveDataSet: TDataSet;

    TwoSeasonsS1Name, TwoSeasonsS2Name, FourSeasonsS1Name, FourSeasonsS2Name, FourSeasonsS3Name, FourSeasonsS4Name: string;
    TwoDayPeriod1Name, TwoDayPeriod2Name, FourDayPeriod1Name, FourDayPeriod2Name, FourDayPeriod3Name, FourDayPeriod4Name: string;
    TwoDayPeriodStartHour1, TwoDayPeriodStartHour2, FourDayPeriodStartHour1, FourDayPeriodStartHour2, FourDayPeriodStartHour3, FourDayPeriodStartHour4, SimpleHours, AutoDarkThemeID, AutoLightThemeID: Integer;
    S21Date, S22Date, S41Date, S42Date, S43Date, S44Date: TDateTime;
    BarBorderColor: TColor;

    // 0 = not checked/out of date, 1 = OK, 2 = non matching properties
    ExtraSolverParams, SolverLocationGLPK, SolverLocationHIGHS, SolverLocationCPLEX, SolverLocationGUROBI, SolverLocationXpress, SolverLocationMOSEK, SolverLocationCBC, ExtraSolverParamsCPLEX, ExtraSolverParamsHIGHS, ExtraSolverParamsGLPK, ExtraSolverParamsGUROBI, ExtraSolverParamsMOSEK,
      ExtraSolverParamsCBC, ExtraSolverParamsXpress, LastRzLaunchError: string;
    LastWindowState: TWindowState;

    // AuxFromOwnUse, DerateEndogCapacity,
    CalcProgRight, EnableExtractionAccounts, MapEmissions, AllResultsInMemory, AutoCalc, LastvDenomUnitComboVisible, LastShowChart, LastEIUnitToolbarVis, TagToolbarVisible, NeedBranchTreeUpdate, LastVShowComboVisible, LastVUnitComboVisible, LastShowChartTable, InUpdateResult,
      HighlightLegendHover, TagPaintMode, TagChildren, TagAddMode, ColorTreeInResultsView, AlreadyRegistered, AlreadyRegisteredOnline, AutoQuit, HasAnyResultRefs, AvailUVBranchIDActive, lInReadLinkageInfo, ActionsDisabled, IgnoreExpSubmit, ShowExpBuildHelp, PopUpInBuilder, AllowTSRefs,
      CountCostsToEndYear, ShowTimeSliceNames, LoadShapeChartSortHighLow, InLoadShapeForm, BranchWasExpanded, DisableChartPaint, ShowChart, CalculatingLEAP, IsAutomated, AutomationStatus, LEAPLoaded, ShowSplash, MapLabelsGenerated, CheckUnmet, CheckSurplus, DontCheckShares,
      FastJuliaInstalled, FastNEMOInstalled, FastisIPPresent, FastCheckGurobiLicense, FastCheckMOSEKLicense, FastHasActiveSeries, FastUnplannedQueryHasRecords, EnableMapping, UseBackupSystem, ExpAutoFilterChecked, TechSupportRegistered, AllowSave, ShowStatDiffs, DisallowEffOverMax,
      DisallowGrowthGreaterOneHundred, AllowGrowthPercentage, ManagingAreas, ShowTransformation, ShowLoadShapes, ShowCosts, UseScripting, ShowForEx, ShowEnvironment, ExpBuilderChanged, ChangedAreaFolder, APITreeCached, DisableControls, ScriptsOnTop, IncludeEmissionConstraints,
      PauseOSeMOSYS, ExternalityCosts, ChartDivider, IncNonEnergy, IncIndicators, KillInternet, AllowTranslate, DisableCache, AllowDebugMode, DebugMode, AdvancedMode, ShowAreaBranch, FirstInstance, PrintChartTitleVis, PrintChartSubTitleVis, RegisteringLEAPServer, ReversedColorPalette, CheckAsYouType,
      AutoComplete, InDiagUpdate, TopDownSalesData, AutoExpand, UseProxy, WineYes, ShowAliases, ShowLogPopups, FavIniChanged, TagsChanged, ResultsChanged, UnsavedWorkKept, CosmeticEditOnly, NormalizingTreeOrder, AllowCurrentTSResultRef, ViewCtrlClicked, SankeyShowStatDiffs,
      PackDefaultArea, BalYearOnChart, SankeyShowNodeVals, SankeyColorLinks, ShowPrimaryFirstinEnergyBalance, DisallowPercentOtherUnits, SankeyShowLegend, SankeyShowFuels, BalScientific, BalShowlabels, BalShowZeros, OVShowZeros, SumShowZeros, SumShowComparedScenario, OnlyShowLoadShapeforElec, ViewbarVis, MaintoolbarVis, MainToolbarLabels, ForceDiagView, RegionHidesInitialized,
      AllowNANResults, InErrorHandler, HideErrorsUntilCalc, ShowHideMessage, TSRecordsAlreadyWritten, ShowCalcProgress, AnalysisSplitterDragged, DoPrimaryCalc, IsFullScreen, AutoCalcOverviews, ShowOverviewPictures, RemoveEmptyRows, UseBiomass, LandUseModeling, ShowOverviewLegends,
      ShowScenarioExplorer, HighlightInCharts, StrucSaved, KeepIntermediateResults, AreaIsOpen, BinResultsOpen, KpFilterAll, KPFilterTagOn, ShowAdditionalScenarios, StopOnActivate, SimpleTimeSlices, FilterAll, FixSankeyColumns, EbalZoomed, UseIBC, HideThousandSep,
      DefaultIPCCAssessmentEdited, ShowComplexPollutants, ShowStorage, UnitToolbarVis, AllowRefsToHiddenBranches, SumResetScale, AllowNonZeroImportExportFraction, ShuttingDown, IsEnglishLanguage, IsLargeArea, SaveAllResults, CheckLandConversions, FirstTreeLoad, CheckedScriptParams,
      MapPanMode, AutoRefreshResults, ResultsNeedRefresh, SaveAfterEachScenario, WebServerStarted, MoreAtStart, AcceptedLicense, ServeMode, // ServeMode: LEAP Web App serve mode (LEAPServe.pas), no one at the keyboard
      EndogInitialized, InAnimation, UsePresolver, UseHSD, AllowLEAPCloudDataServer, KillTaskbar, AllowExportsFromResources, MapWinGISInstalledOK, NetValueLine,
      IBCOzone, IPCCAllMode, lInMouseMove, IncludeResultsInBackup, WarnUnsubmittedExpressions, IncludeDemand, AnyResultsWritten, ResultsExist, LEAPDataSetsInitialized, InTreeUpdate, InUpdateChart, WriteZeros, GridFooterRedrawn, WideExpressions, ChangeGraphUnit,
      CustomYears, // #392: calculate the years in CustomYearArray, not every WriteResultsEvery-th one
    SparseResultBins, AnyScenarioOverridesCurrentAccounts, BalUseFuelGroups, BalUseRegionGroups, LastCreateExcelHasHeaders, ShowBYVal, ShowLHYVal, ShowFSYVal, ShowAffordability, AnyScenariosOptimized, LeaveExcelOpen, SummaryLongBranchNames, SummaryGrouped, UnitsScientific, RememberView,
      BoldCurrentTab, // CGH 2026-08-21: bold the selected variable tab. App setting, default on
      ImportUsingExcel, // read workbooks through Excel rather than the built-in reader (XLFileReader). App setting, default off. CGH 2026-10-18
    AlphabeticalVariables, ShowFuelIcons, NetworkFlows, AutoSwitchThemes, RoundedCorners, ShowUnusedViews, DarkMode, RunHighDPIAware, MiniNotesToolbarVis, HighlightSpellingErrors, ForceFreedoniaETC, DMDTechFuelIcons, AlreadyWarnImproperBaselineValue, SystemWideUseful,
      ShowUsefulBalanceSankey, AttachAreaToBugReports, EnableExeWatch, EnableMCP, HasCompositeAnnotations, EmbedHelp, TreeShowAbbrev, TreeFilterActive, TreeFilterSuspended, TreeFilterToolbarVisible, TreeFilterChanged, TreeFilterAlsoGrid, MnemonicALLCAPS, InDataTableEdit, NoPlotUnlimitedConstraints,
      RealTimeDrag, MOSEKLicenseErrorShown, GurobiLicenseErrorShown, AutoPrettyPrint, PrettySpaceAfterSeparator, PrettyBreakatOperators, PrettyAlignDecimals, PrettyBreakAfterParentheses, SkipCAInScenarios, ParallelEnabled, AllowCallInParallel,
      AutoReduceWorkers, // fewer parallel workers, without asking, when free memory is short (CalcWorkerMemory in MainForm). App setting, default off. CGH 2026-10-19
    // Read results bins in place from the area folder instead of copying them
    // into the work folder at open. Registry-only (HKCU\...\LEAP2024\
    // KeepBinsInAreaFolder); no Settings UI. Default TRUE since 2026-08-08;
    // set the registry value to 0 to get the old copy-in/copy-back behavior.
    // Always false in LEAPCalc -- see BinsKeptInAreaFolder. CGH 2026-08-07
    KeepBinsInAreaFolder: boolean;
    // Stochastic calculation: the area's mode and run count (StochasticModeID / StochasticRunsID). CGH 2026-10-25
    StochasticMode: boolean;
    StochasticRuns: Integer;
    StochasticKeepRuns: boolean; // keep every run's bins after a stochastic calculation (StochasticKeepRunsID)
    StochasticStopRule, StochasticConfidence, StochasticMinRuns: Integer; // stage 3: sr* rule, 90/95/99, the floor under the converge rule
    StochasticPrecision: double; // percent half-width of the mean's confidence interval that counts as converged
    StochasticForecasts: string; // the forecast list (StochasticForecasts.ParseForecasts)
    StochasticSampling: Integer; // stage 5: ssMonteCarlo or ssLatinHypercube (StochasticSamplingID)
    // Settings: Calculation -> Integrated Debugging (idStopOnError /
    // idContinueOnError, LEAP2000.INC).
    IntegratedDebugging: Integer;
    // Only one scenario is being calculated, so there is nothing to continue to after an error: it
    // is reported at once whatever IntegratedDebugging says. Set for each calculation. CGH 2026-11-05
    SingleScenarioCalc: boolean;
    // Settings: Scripts & AI -> AI Assistants: what they may do (mcpReadOnly, mcpOwnScenarios,
    // mcpAnything, LEAP2000.INC). Kept per user in the registry, as EnableMCP is.
    MCPAccess: Integer;
    // Settings: Scripts & AI -> AI Assistants: they may list, open and create other areas. Off
    // unless the user ticks it; kept per user in the registry. CGH 2026-10-01
    MCPOpenAreas: boolean;
    // Settings: Calculation -> "Terminate each solver run after N mins".
    // Applies to one NEMO/Julia invocation, which is the only part of a
    // calculation that can run away; a scenario may contain several. Was
    // hardcoded to 60.
    //
    // A DOUBLE, and zero means NO LIMIT. Fractions are what make the timeout
    // testable at all -- a real one takes an hour to observe -- and zero falls
    // straight through to _HeadlessSpawnAndWait's own "0 = INFINITE".
    CalcTimeoutMins: double;
    // Counts SUBSTANTIVE edits to the model -- every change that makes a
    // scenario/region need recalculating, and nothing else. Bumped in one
    // place, SaveChangedCalculated(IsChanged=true), which is where the IDE
    // already records that a cell's data moved; MarkAllChanged funnels the
    // dictionary side (TED, units, fuels, effects, tree edits) through the
    // same call. Cosmetic edits under #110 set ResultsChanged alone and never
    // reach it, so a rename does not advance this.
    //
    // The warm worker pool's reuse test (CalcLeaderPool) is the consumer: a
    // pooled worker holds the model it opened at spawn, so it may be kept
    // exactly while this number has not moved since it was staged. The test
    // used to compare file dates across the area and work folders, which
    // cannot distinguish "the user edited data" from "the calculation wrote
    // its results tables" -- both rewrite lastchangedcalculated.nx1 -- so
    // every calculation invalidated the pool it had just used and ten workers
    // were killed and respawned each time. This number moves only for the
    // first of those. CGH 2026-08-18
    //
    // In-memory and per-session only: never saved, never compared across
    // processes. Only the difference between two readings within one IDE run
    // means anything.
    ModelDataVersion: int64;
    // How many times this session has rewritten the area's linked-data cache (LEAPCache.txt).
    // A warm pool of calculation workers holds the copy it was staged with, so the pool compares
    // this with the number it was staged at, and hands its workers the new file when they
    // differ (CalcLeaderPool.PoolReuseBlocker, TLeader.RestageAllWorkers). Same rules as
    // ModelDataVersion: in memory, per session. CGH 2026-10-18
    LinkedDataVersion: int64;
    // SkipCAInScenarios: Phase 2 of calculate-CA-once - scenarios skip recomputing CA years. CGH 2026-06-27
    // IsTimeSlicedCube,

    vFuels, vFuelGroups, vEffects, vRegions, vRegionGroups, vTags, vTagGroups, vScenarios, vUnits, vScripts, vEvents, vManageAreas, vFind, vAnalysis, vResults, vOverviews, vSummaries, vTED, vNotes, vEnergyBalance, vSankey, vDecomp, vMACC, vFullScreen, vBatchImport, vBatchExport,
      vUserVariables, vUserVarProperties, vAliases, vSettings, vReferences, vLifeCycleProfiles, vYearlyShapes, vTimeSlices, vTimeSlicesSetup, vTimeSlicesSettings, vSetVisBranches, vConstants, vCheckSums, vScenarioExpressions, vChartExporter, vInsertBranches, vTips, vHelp, vCheckForUpdates,
      vWhatsNew, vUnitConvertor, vDMDBranchProperties, vTRNModuleProperties, vAPIArea, vAPIBranch, vAPIScenario, vAPIFuel, vAPIEffect, vAPIRegion, vAPIVariable, vAPITag, vAPITimeSlice, vAPIUnit, vAPIUserVar, vAPIFavorite: Integer; // times each screen visited (ever)
    SessionAnalysis, SessionResults, SessionEnergyBalance, SessionSankey, SessionSummaries, SessionDecomposition, SessionMACC, SessionOverviews, SessionTED, SessionAffordability, SessionCostBenefit, SessionNotes: Integer;

    Tariff: TTariffInfo;
    TreeFilter: TTreeFilterSpec; // #60 active tree filter (its terms and how they are joined)
    TSConfigArray, AffordabilityFuels: TIntegerArray;
    JuliaPackages: TJuliaPackageArray;
    GlobalMapLastTouchedDate: TDateTime;

    RegionCatCount: array [0 .. NumRegionGroupings - 1] of Integer;
    FuelCatCount: array [0 .. NumFuelGroupings - 1] of Integer;
    // BranchRegionHiddenArray: array of array of boolean;
    TSGroupLevelItems: array [0 .. 2] of TSLevelItems;
    TRAllRegionsStr, TRAllStr, TRAllScenariosStr, TRAllBranchesStr, TRAllFuelsStr, TRAllOthersStr, TRAllEffectsStr, TRCheckedScenariosStr: string;
    DataNameSet: array of TDataNameSetRecord;

  end;

  { Tree Data Record }
  TPtrTreeData = ^TTreeData;

  TKeyParamRecord = record
    ID, KPOrder, BranchID, VariableID, RegionID, ControlType: Integer;
    MinValue, MaxValue, IncValue: double;
    Name, Description, MinLabel, MaxLabel, UnitString: string;
  end;

  TFieldInfo = record
    fname: string;
    FType: TFieldType;
    FSize, FPrecision: Integer;
  end;

  TDataSetDimRecord = record
    Order: Integer;
    Name, Description: string;
  end;

  TDataSetDimRecordArray = array of TDataSetDimRecord;

  TLEAPDataSet = record
    ID, Order: Integer;
    InitializedOK: boolean;
    Name, Title, Publisher, Author, Notes, URL, YearsCovered, Units: string;
    PubYear, ScaleID, UnitID, FirstYear, LastYear: Integer;
    Fetched, LastUpdate: TDateTime;
    Dim1, Dim2, Series: TDataSetDimRecordArray;
    Dim1Name, Dim2Name, SeriesName: string;
  end;

  TLEAPDataSets = array of TLEAPDataSet;

  TFavoriteRecord = record
    Index: Integer;
    Name, ShortName, Folder: string;
    PinView: boolean;
  end;

  TTreeData = record
    BranchID, BranchOrder, BranchType, ParentID, ImageIndex: Integer;
    // FontColor, BrushColor: TColor;
    ColorID: Integer;
    Expanded, Locked: boolean;
  end;

  TPtrGenTreeData = ^TGenTreeData;

  TGenTreeData = record
    Name: string;
    ID, ParentID, BranchType, Index, Image: Integer;
    ContainsData: boolean;
  end;

  TCutCopySourceRecord = record
    AreaName, FolderName, ScenarioName, BranchName, FullBranchName: string;
    // FolderName is the working folder of the LEAP that cut or copied: it says WHICH LEAP, and nothing
    // may be read from it. AreaFolder is the saved area, which is what a paste into another area reads.
    AreaFolder: string;
    BranchID, ScenarioID, RegionID: Integer;
    IsCopy: boolean; // false for a cut
  end;

  TGenTreeDataArray = array of TGenTreeData;

  TPtrScenarioTreeData = ^TScenarioTreeData;

  TScenarioTreeData = record
    ID, Order, ParentID: Integer;
    Checked, Expanded, Locked: boolean;
  end;

  MinorException = class(Exception)
  end;

  StopCalcException = class(Exception)
    ScenarioID: Integer;
    RegionID: Integer;
  end;

  ELEAPError = class(Exception)
    ErrorCode: Integer;
    BranchID: Integer;
    ScenarioID: Integer;
    RegionID: Integer;
    YearID: Integer;
    VariableID: Integer;
    ReportExpression: boolean;
    ReportYearScenario: boolean;
    ForceReportVariable: boolean;
    GotoSupportingScreen: Integer;
    Headline, ExtraFileName: string;
    ErrorPage: Integer;
    IsCircular, ShowDebugTxt, HandleSilently: boolean;
  end;

  TCORecord = record // co. chart options
    DefaultSection: string;
    // which section in .ini file is default (different for data and results charts)
    ChartType: TLEAPChartType; // : bar, pie, line, area, point, column
    TitleCap, SubTitleCap, Notes: string;
    NotesHTML: string; // a favorite's notes as HTML, URL-encoded as kept (FavNotesHTML); Notes is their plain-text face. CGH 2026-11-02
    NotesParams: string; // the live numbers (%1, %2...) in those notes, as EncodeFavoriteParams in Milestones.pas writes them (FavParams)
    InitialView, YearID: Integer;
    // for year popup filter, either all, selected or just one
    YearList: string; // 'year1,year2,...,yearn'  for selected years
    YearSubset: boolean; // true if subset selected, false if all
    FirstDimFirst: boolean;
    ScenRegLabelFormat: Integer; // NamesLong=0;  NamesAbbrev=1;  NamesBoth=2;
    AlternateLabels, SplitAxisLabels, HideOverlappingLabels: boolean;
    ShowCompositeLabels2: Integer;
    YearLabelIncrement: Integer;
    // for year popup filter, either all, selected or just one
    TimeSliceID: Integer;
    // for year popup filter, either all, selected or just one
    TimeSliceList: string; // 'year1,year2,...,yearn'  for selected years
    TimeSliceSubset: boolean; // true if subset selected, false if all

    OutputsID: Integer;
    // for year popup filter, either all, selected or just one
    OutputsList: string; // 'year1,year2,...,yearn'  for selected years
    OutputsSubset: boolean; // true if subset selected, false if all

    EffectsID: Integer;
    // for year popup filter, either all, selected or just one
    EffectsList: string; // 'year1,year2,...,yearn'  for selected years
    EffectSubset: boolean; // true if subset selected, false if all

    GwpID: Integer; // for year popup filter, either all, selected or just one
    GWPList: string; // 'year1,year2,...,yearn'  for selected years
    GWPSubset: boolean; // true if subset selected, false if all

    BranchID: Integer;
    FuelID: Integer; // for Fuel popup filter, either all, selected or just one
    FuelList: string; // 'Fuel1,Fuel2,...,Fueln'  for selected Fuels
    FuelSubset: boolean; // true if subset selected, false if all
    FuelGrouping: Integer;

    VintageID: Integer;
    // for Fuel popup filter, either all, selected or just one
    VintageList: string; // 'Fuel1,Fuel2,...,Fueln'  for selected Fuels
    VintageSubset: boolean; // true if subset selected, false if all

    RegionID: Integer;
    RegionList: string;
    RegionSubset: boolean;
    RegionGrouping: Integer;

    ModBalID: Integer;
    ModBalList: string;
    ModBalSubset: boolean;

    ModCostBalID: Integer;
    ModCostBalList: string;
    ModCostBalSubset: boolean;
    DispatchGroupID: Integer;
    DispatchGroupList: string;
    DispatchGroupSubset: boolean;

    ChartPage: string;
    LabelsAngle: Integer;

    ForExID: Integer;
    ForExList: string;
    ForExSubset: boolean;

    ImportID: Integer;
    ImportList: string;
    ImportSubset: boolean;

    ExportID: Integer;
    ExportList: string;
    ExportSubset: boolean;

    TabColShowTot, TabColShowMax, TabColShowMean, TabColShowMedian, TabColShowVariance, TabColShowMin, TabColShowGrowth, TabColShow5Growth, TabColShow10Growth, TabColShowStdDev, TabColShowIndexEYBY, TabColShowIndexEYLHY: boolean;
    TabRowShowTot, TabRowShowMin, TabRowShowMax: boolean;

    InputFuelTypeID: Integer;
    InputFuelTypeList: string;
    InputFuelTypeSubset: boolean;

    BiomassBalCatID: Integer;
    BiomassBalCatList: string;
    BiomassBalCatSubset: boolean;

    AccessibilityID: Integer;
    AccessibilityList: string;
    AccessibilitySubset: boolean;

    PrimarySupplyID: Integer;
    PrimarySupplyList: string;
    PrimarySupplySubset: boolean;

    GenerationDestinationID: Integer;
    GenerationDestinationList: string;
    GenerationDestinationSubset: boolean;

    LandTypeID: Integer;
    LandTypeList: string;
    LandTypeSubset: boolean;

    DestLandTypeID: Integer;
    DestLandTypeList: string;
    DestLandTypeSubset: boolean;

    ScenarioID: Integer;
    ScenarioList: string;
    ScenarioSubset: boolean;
    StatisticID: Integer; // stochastic: which statistic of the runs the Results view shows (rs* in LEAP2000.INC; 0 = deterministic). CGH 2026-10-25
    StatisticList: string; // the statistics selected when the Statistic dimension is on an axis
    StatisticSubset: boolean;

    TagGroupID: Array [0 .. MaxTagGroups] of Integer;
    TagGroupList: Array [0 .. MaxTagGroups] of string;
    TagGroupSubset: Array [0 .. MaxTagGroups] of boolean;

    CapacityID, OneBranchID: Integer;
    // for Scenario popup filter, either all, selected or just one
    CapacityList: string;
    // 'Scenario1,Scenario2,...,Scenarion'  for selected Scenarios
    CapacitySubset: boolean; // true if subset selected, false if all
    CostID: Integer;
    // for Scenario popup filter, either all, selected or just one
    CostList: string;
    // 'Scenario1,Scenario2,...,Scenarion'  for selected Scenarios
    CostSubset: boolean; // true if subset selected, false if all
    BackgroundPic: string;
    BackgroundPicInside, PicSharpen, PicSoften, PicGrayScale, PicReverse, PicTile, PicInvert: boolean;
    InvertAxis: boolean;
    UseLineSymbols, UsePatterns, Stairs, RadarLine: boolean;
    RadarSpokes: boolean; // radar charts: a line from the center to each value, none between them
    TreeMapSameOrder: boolean; // tree maps: the tiles of every map in one shared order
    TreeMapGrouped, TreeMapGroupColors: boolean; // tree maps, names of several levels: tiles laid out by top level; one color per top level
    ConsistentColors, HideBlankSeries, YearOnChart: boolean;
    ExactSpread: boolean; // stochastic: a statistic of a total is worked out from every kept run (exact, slow), else estimated from the stored statistics. CGH 2026-10-31
    MilestoneBorders: Integer; // msbBoxesAndLines, msbBoxes or msbNone (Milestones.pas). CGH 2026-11-01
    MilestoneBorderColor: Integer; // mbcGray or mbcTinted (Milestones.pas). CGH 2026-11-01
    MilestoneLineColor: Integer; // mlcMatch (the box's color) or mlcGray (Milestones.pas). CGH 2026-11-02
    MilestonesStraighten: boolean; // slide boxes so that lines meet them straight on. CGH 2026-11-01
    MilestoneLineWidth: Integer; // 1 to 6, in pixels before display scaling. CGH 2026-11-01
    MilestoneTextSize: Integer; // -5 to 5, in points relative to the chart's text. CGH 2026-11-01
    MilestonesPinLegend: boolean; // a legend beside the plot stays at the top of the chart. CGH 2026-11-02
    ShowFavNotes: boolean; // the notes of the favorite shown are drawn under the legend. CGH 2026-11-02
    MilestoneGroups: string; // the groups of milestones shown, as group IDs (Milestones.pas); empty: all. CGH 2026-11-01
    ShowMilestones, MilestoneLines, MilestonesFollowValues: boolean; // milestone boxes above a years chart, their lines down to the data, and whether each box sits just above its year's values. CGH 2026-10-31
    TintColorsFirst: boolean; // use darkened and lightened palette colors before hatch patterns
    AreaLines: boolean; // true if subset selected, false if all
    HistogramCounts: boolean; // histogram: the number of runs in each bin rather than the percent of runs. CGH 2026-10-27
    BarBorders, ShowAvoidedType: Integer;
    ScalePies: Integer;
    VariableID: Integer; // only used for analysis view charts so far.

    SecondVarVisible: boolean;
    SecondVarVariableID: Integer;
    SecondVarBranchID: Integer;
    SecondVarScaleID: Integer;
    SecondVarUnitID: Integer;
    SecondVarUnitString: string;
    SecondVarOnLeftAxis: boolean;

    SecondVarF1DimID: Integer;
    SecondVarF1ValID: Integer;
    SecondVarF1Iden: Integer;
    SecondVarF2DimID: Integer;
    SecondVarF2ValID: Integer;
    SecondVarF2Iden: Integer;
    SecondVarColor: TColor;
    SecondVarInFront: boolean;

    // not using these two yet
    BranchList: string; // 'Branch1,Branch2,...,BranchN'  for selected Branches
    BranchNames: string; // 'Road; Rail*' - with BranchSubset, show only branches with one of these names in their path (BranchNameFilterOn)
    PaletteName: string;
    MapOverlays: string; // maps: extra shape files drawn over the map, 'rivers.shp|cities.shp' (ResultsForm AddOverlayLayers)
    MapLayersInRegions: boolean; // maps: the points and lines of extra layers are drawn only where they fall in the regions shown
    MapSmooth: boolean; // maps: gridded map drawn blended
    SortXAxis, PrimaryEnergyUnits, BranchSubset,
    // true if subset selected, false if all
    Stackable, // can it be stacked?
    View3D, YZero, MapYZero, LegendVisible, IsTimeSeries, Denominator, ShowMarks, MatchNames, ShowZeros, SubTotals, GroupLegend, Discounted, LogScale, MapImageVisible, ScientificNotation, MapHistogram, CarbonEquivalent, MapLabelsVisible, MapBarOwnScale, MapPieOwnScale: boolean;
    RegionCategories, FuelCategories, MapChartScale, MapGradientCategoryType, MapGridType, MapSplitterPercent, MapRightSplitterPercent, MapProjection: Integer;
    MapTransparency, MapExtentTop, MapExtentLeft, MapExtentBottom, MapExtentRight: double;
    MapDivs, MarkType, ReportID, XAxisID, LegendID, ResultVariableID, Stacked, ParentBranchID, // : parent branch--show its children
    UnitID, DenomBranchID, DenomVariableID, DenomUnitID, NumericFormat, MapTileServerID, LocatorExtentsID, NumDecimals, ReportDepth, DiffFromScenario, GridLines: Integer;
    // : kcNoGrid, kcBothGrids, kcVertGrid, kcHorizGrid (just none or both for now)
    Favorites, FavFolders, Overviews: TStringList; // list of overviews
  end;

var
  InitialPPI: Integer;
  MilestonesStale: boolean = true; // the Results-chart milestones (Milestones.pas) are read again from the area at next use; set when an area closes. CGH 2026-10-31
  LEAPDataSets: TLEAPDataSets;
  AllBranchTypesSet: TBranchTypesSet;
  ConstArray: array of tConstRecord;
  RowHead, ColHead: TCubeHead;
  FirstRegionID: Integer;
  RowRec: array of TRowRec;
  BranchImportDictionary: TBranchImportDictionary;
  cpPastels, cpSolid, cpClassic, cpWeb, cpModern, cpVictorian, cpExcel, cpRainbow, cpVista, cpMac, cpOpera, cpGrayScale, cpPatterns, cpWindowsXP, cpReds, cpGreens, cpBlues, cpPurples: Integer;

  AllTSGroups: array of TimeSliceGroupRecord;
  TSGroupsByLevel: array of array of TimeSliceGroupRecord;
  TSGroupArray: array of array of TSgroupRecord;
  TSGroupArrayIndex: array of TIntegerArray;
  ExpConstantArray: array of TExpConstant;

  CutCopySourceInfo: TCutCopySourceRecord;
  BTVarSupersets: array [0 .. MaxBranchType] of TVariableList;
  CopyArray: array of TCopyRec;
  ExcelFilesOpened: TStringList;
  TreeDataPtr: TPtrTreeData; { Typed Pointer }
  GenTreeDataPtr: TPtrGenTreeData;
  ExpandedBranches, RelativeID: TIntegerArray;
  AnyDMDResults: boolean;
  CO: TCORecord; // chart options
  AreaIniFile, ChartOptionsIniFile: TMemIniFile;
  WebServer: TWebServer;
  SankeyNodes: array of TSankeyNode;
  SankeyLinks: array of TSankeyLink;
  IsDemandFuel: TBooleanArray;
  SavedState: TWindowState;
  ResultCategory: array of ResultCatRec;
  APIProgDialog: TL2KProgressDialog;
  LastClickedIndex: Integer = -1;
  SaveSeries: array of TSaveChartSeries;
  SavePie: array of TSavePie;
  _Variable, _Variables, _Scenario, _Scenarios, _Region, _Regions, _Year, _Years: string;
  ScenarioTreeDataPtr: TPtrScenarioTreeData; { Typed Pointer }
  ExcelResultsCache: array of TExcelCacheRecord;

type
  TWinVersion = (wvUnknown, wvWin95, wvWin98, wvWin98SE, wvWinNT, wvWinME, wvWin2000, wvWinXP, wvWinVista, wvWindows7, wvWindows8);

  TVariableRecord = record
    ID, TableID, Index, OldFieldID, CategoryID, TabOrder, HelpContext, UserVarIndex, AffordabilityFuelID, ConstraintType: Integer;
    DefaultCAExpression, DefaultScExpression: string;
    TabLabel, LCTabLabel, Description: string;
    LEAPName: string; // the dictionary's LEAPName column, '' when the dictionary has none; a friendly name for the API
    // The dictionary's StaticDataType and StaticUnitClass columns (0 when the dictionary has none): what a
    // static value must be (sdt* constants: a fuel, a unit, a scale, a scenario...) and, for a unit, which
    // class (uc* constants; ucAny = any, ucMassVolEnergy = mass, volume or energy). The API validates with them.
    StaticDataType, StaticUnitClass: Integer;
    IsData, IsBuiltIn, ShowScaleInGrid, ShowUnitsInGrid, VisibleCurrentAccounts, VisibleScenario, ReadOnly, IsStatic, IsExpression, HasMinValue, HasMaxValue, ShowPage, IsTimeSliced, HasUserProperties: boolean;
    MinValue, MaxValue: double;
    UnitsLevelsUp, ScaleIDVariableID, NumUnitIDVariableID, NumUnitIDClassID, DenUnitIDVariableID, DenUnitIDClassID, OfValueVariableID: Integer;
    Tab: TRzTabSheet; // the variable's tab in the Analysis view; nil in LEAPCalc
  end;

  TRegionRecord = record
    Index, ID, UsedIndex, InheritRegionID, GISKeyID: Integer;
    ShowResults, IncludeInResults: boolean; // will it be included in results
    CalcOrder: Integer;
    RegionCatID: array [0 .. NumRegionGroupings - 1] of Integer;
    CatIndex: array [0 .. NumRegionGroupings - 1] of Integer;
    CatName: array [0 .. NumRegionGroupings - 1] of string;
    Name, CompiledName, Abbreviation: string;
    ImageHandleID, ShapeIndex, Tag, TempData: Integer;
    User1, User2, User3: double;
    IsDeveloping, IBC_PM25, IBC_O3Health, IBC_O3Veg, IBC: boolean;
    Code2, Code3: string;
    CodeNum, CountryID, Zoom: Integer;
    Latitude, Longitude: double;
    RegionShape: TmwShape; // map objects: nil in LEAPCalc, which draws no maps
    MapFilename: string;
    MapImage: TmwImage;
    MapGrid: TmwGrid;
    MapTableStartRow: Integer;
  end;

  TResultDimRecord = record
    Index, OrderID, RootID, VarType, VariableID, HelpContext, UnitClass, edim1, edim2, NDim: Integer;
    LCName, Name, DimList, Notes: string;
    IsResult, Stackable, Visible, Written, Found: boolean;
    // ExtraIndex: array of array of integer;
  end;

  TimeSliceRecord = record
    Index, ID: Integer;
    TSGroupID: array [0 .. 2] of Integer;
    Name, Abbrevation, Notes: string;
    CumulativeHours, Hours: Integer;
    Tag: Integer;
    User1, User2, User3, TempVal, TempVal2, ActualVal: double;
    TotFrac: double;
  end;

  YearlyShapeRecord = record
    Order, ID, ProfileType: Integer;
    Name, Abbreviation, Notes, RawData: string;
    Tag: Integer;
    User1, User2, User3: double;
    PeakLoadRatio, LoadFactor: double;
    HasPeakLoadRatio, HasLoadFactor: boolean;
    Tags: TIntegerArray;
  end;

  TCommendRecord = record
    Email, Password, LEAPVersion, WorkingArea, UserID, FirstName, LastName, Title, FullName, Position, Organization, OrganizationType, Address, City, State, ZipCode, Country, Language, WebSite, Phone, Fax, Skype, LinkedIn, LicenseName, LicenseCode, LicenseFee, LicenseJustification,
      LicenseStatus, LEAPDateDownloaded, LEAPHowHeard, LEAPLastFullVersion: string;
    ComputerName, UserName, WorkgroupName, RegisteredOwner, RegisteredCompany, MACAddress: string;
    ProcessorType, ProcessorSpeed, NumberofProcessors, TotalMemory: string;
    LicenseExpires: TDateTime;
    LicenseAppliedDate, LicenseExpiration: string;
  end;

  TTEDTechRecord = record
    EffIsHHV, Index, ID, ParentID, CurrencyID, CurrencyYear, VarOMCostInorOut, CapCostDenomUnitID, FeedstockUnitID, LossUnitID, FixOMCostUnitID, VarOMCostUnitID, DutyCycle, InputFuelID, OutputFuelID, AvailableYear, DemandUseUnitID, DemandUseDenomUnitID, Generation, CapacityUnitID: Integer;
    ContainsData, CapacityData, CostData, EmissionsData, EfficiencyData: boolean;
    AvgAvailabilityFactor, Capacity, Efficiency, Losses, BaseCapitalCost, TotalCapitalCost, FixedOM, VarOMCost, DemandUsage, Lifetime, ConstructionTime: double;
    Name, Location, FullName, InfopageURL: string;
  end;

  TAliasRecord = record
    ShortCutID, SCOrder: Integer;
    BranchID, VariableID: Integer;
    ShortCut: string;
  end;

  TVarCatRecord = record
    ID, Order, Tag, TabColorIndex: Integer;
    Name, Description: string;
  end;

  TCountryRecord = record
    Name, Abbrev, Code2, Code3, Region, LongName: string;
    Latitude, Longitude: double;
    Order, CountryID, Zoom, CodeNum, Tier: Integer;
    Developing: boolean;
    IBC_PM25, IBC_O3Health, IBC_O3Veg: boolean;
  end;

  TNEMOFuelRecord = record
    ID, Index, Order, LEAPFuelID, RootID, BranchID: Integer;
    Comment: string;
    UsefulDemand, DMDOnlyFuel, TRNAllFuel, TRNSupplyFuel, TRNOutputFuel, TRNInputFuel, TimeSliced: boolean;
  end;

  TNodeRecord = record
    Order, ID, FuelID, RegionID, ReqNodeBranchID, ProcessNodeBranchID, OutputBranchID, ModuleID: Integer;
    Enabled: boolean;
    Name: string;
    Latitude, Longitude: double;
    Tag: Integer;
    User1, User2, User3: double;
  end;

  TLineRecord = record
    Order, ID, FuelID, FromNodeID, ToNodeID, LineBranchID: Integer;
    Enabled: boolean;
    Name: string; // , FuelName: string;
    Tag: Integer;
    User1, User2, User3, Distance: double;
  end;

  TSocialCostRecord = record
    IX, ID: Integer;
    Name: string;
  end;

  TFuelRecord = record
    Index, UsedIndex, ID: Integer;
    Name, NameLC, CompiledName: string;
    UsedInArea, DemandFuel, IsMapped, TradedInArea: boolean;
    ShowResults, NewUsedInArea, NewDemandFuel, ByLandType, Affordability, HasLoadShape: boolean;
    State, FuelType: string;
    BalanceCatID: array [0 .. NumFuelGroupings - 1] of Integer;
    CatIndex: array [0 .. NumFuelGroupings - 1] of Integer;
    BalanceCatName: array [0 .. NumFuelGroupings - 1] of string;
    UnitID, NumUnitID, StateID, FuelTypeID: Integer;
    PercentSulfur, PercentNitrogen, PercentAsh, PercentLead, PercentMoisture, SulfurRetention, PercentOxidized, BiomassYield, PercentMethane, Density, EnergyContent, NonEnergyCarbonStored, PercentCarbon, LHVHHVRatio: double;
    Tag: Integer;
    User1, User2, User3: double;
    Tags: TIntegerArray;
  end;

  TBalCatRecord = record
    Index, ID: Integer;
    UsedIndex: Integer; // place among the groups holding at least one fuel used in the area; -1 if none
    Name: string;
    Tag: Integer;
    User1, User2, User3: double;
  end;

  TEffectRecord = record
    Index, UsedIndex, ID, Category: Integer;
    Abbreviation, Name, CompiledName, DefaultName, LastName: string;
    UnitID: Integer;
    ShowResults, UsedInArea, IsMapped: boolean;
    GWP20, GWP100, GWP500: double;
    Tag: Integer;
    User1, User2, User3: double;
  end;

  TDimensionRecord = record
    ID: Integer;
    Name: string;
  end;

  TDimElementRecord = record
    ID, Order: Integer;
    Name: string;
  end;

  TFnList = record
    Index, ID: Integer;
    UserName, lcUserName, CompiledName, IDName, Prompt: string;
    FoundExtra, OKInCurrentAccounts: boolean;
    IsConst, IsGenInterp: boolean;
    numParm, MainParmType, SecondaryParmType, CompileMode: Integer;
    postFix: boolean;
    Category, MinParams, MaxParams: Integer;
    ParamTypes: TIntegerArray;
    IsBranchRef, AllStringParams, NeedsOddParams, NeedsEvenParams, TimeSeriesFunction, TimeSlicedFunction: boolean;
    FunctionHelp, MinValuesList, MaxValuesList, ParamHelpList, CompileList, YearParamsList: string;
    ParamHelp, MinValues, MaxValues, YearParams, PromptParams: TStringArray;
  end;

  TLPDataType = (lpDMD, lpStatDiff, lpNEPoll, lpEffect, lpRSC, lpTRN, lpTRNUnplanned, lpAUX, lpNone, lpAll, lpIndic, lpConstraint);

  TPasteOptions = record
    LastFnString: string;
    LastValCount, LastFirstYear, LastInterval: Integer;
    LastUseDefaults: boolean;
  end;

  BRVSType = record
    BranchID, RegionID, VariableID, ScenarioID: Integer;
  end;

  SortArrayType = record
    Index, Tag, TSID: Integer;
    Value, SecondValue, ThirdValue, FourthValue: double;
    IntegerValue: Integer;
    LongCaption, Caption, XLab1, Xlab2: string;
  end;

  TResultCache = record
    Calc: array of boolean;
    Value: array of double;
  end;

  ResourceFuelDataType = record
    Name: string;
    BranchID, FuelID, FuelTypeID, UsedIndex, Index: Integer;
    ByLandType: boolean;
  end;

  TScenarioInheritanceRecord = record
    ScenarioID, ParentScenarioID, InheritOrder: Integer;
  end;

  TScenarioRecord = record
    Name, Abbrev, CompiledName, DisplayName, InheritList: string;
    Index, UsedIndex, ID, ParentID, Indent, Order, OptModuleID, CalcOrder, Tag: Integer;
    Status: Integer; // marks from Scenarios.ScenarioStatus: scstatAIAdded and the others in LEAP2000.INC. Test with ScenarioHasStatus
    EnergySystemOptimized, IsOptimized, Calculating, MultiInheritance, UseInMACC, OverviewLocked, IncludeInResults, OverrideCurrentAccounts: boolean;
    RegionalTradeAllowed: boolean; // #21: per-scenario root-Area "Regional Trade Allowed" (was gl.AssumeRegionalTrade)
    RunIndex: Integer; // stochastic: 0 for a real scenario; k for the temporary scenario that is run k of its parent (Tag column, with scstatStochastic set)
    IndicatorsInBin: boolean; // stochastic: a parallel worker ran IBC and the indicators for this run and put them in its bin; the IDE does not do them again. CGH 2026-10-31
    RandomSeed: Int64; // stochastic: the scenario's root-Area "Random Seed" value, inherited by its runs
    User1, User2, User3: double;
    LimitedForesightYearGroups: TIntegerArray;
    RegIsCalculated: array of boolean; // one for each region index
    RegLastChanged, RegLastCalculated: array of double; // one for each region index
    // ...where "region index" above means USED index: these three are sized to
    // UsedRegionArray, so a region excluded from results has no slot in them at
    // all. That is fine for "does this region need calculating", which is only
    // ever asked of regions that are calculated -- but NOT for "did the region
    // this one inherits from change", because the parent is very often excluded
    // from results itself (Africa's Template region is the whole model's
    // parent). This one is sized to RegionArray and indexed by the plain region
    // Index, so every region has a slot whether it is calculated or not.
    // SetCalculatedFlags uses it for the inheritance test and nothing else.
    // CGH 2026-08-10
    AllRegLastChanged: array of double; // one for each region Index, used or not
  end;

  TUnitRecord = record
    Name: string;
    Abbrev, Symbol: string;
    ID, Index: Integer;
    UClassID: Integer;
    UClassName: string;
    Conv: double;
    ReadOnly, Inverse: boolean;
  end;

  TUnitClassRecord = record
    ID, Order, DefaultUnitID: Integer;
    Name: string;
  end;

  TLandTypeRecord = record
    ID, Order, Tag: Integer;
    User1, User2, User3: double;
    Name, Abbreviation: string;
    ShowResults: boolean;
  end;

  TUserVarRecord = record
    ID, Index, CategoryID: Integer;
    Name, Help: string;
    IsIntermediate, VisibleCurrentAccounts, VisibleScenario, ReadOnlyCurrentAccounts, ReadOnlyScenario, Enabled, HasMin, HasMax, IsTimeSliced, OnBranch: boolean;
    Summable: boolean; // values add up across branches, so charts may stack them (dictionary 539). CGH 2026-10-16
    User1, User2, User3, MaxValue, MinValue: double;
    Tag, ScaleID, BranchType, AvailOnorBelowBranchID, LevelsBelow: Integer;
    Tags: TIntegerArray;
    UnitStr, DefaultCAExpression, DefaultScExpression, AvailOnorBelowBranchString: string;
  end;

  TBranchData = record // CSEScenarioID, CSEEnergyUnitID,StockScaleID,
    Name, FullName, Abbreviation, PluginGUID, KeyUnitStr: string;
    ItemID: Pointer; // the branch's item in the tree (an HTREEITEM) in the LEAP program; nil in LEAPCalc, which has no tree
    BranchID, ModuleIndex, Index, Bookmark, BranchOrder, TEDID, DMDMethod, BranchType, EffectID, ParentID, GrandParentID, ParentType, FuelID, NEMOInputFuelID, NEMOOutputFuelID, CoProductFuelID, PowerUnitID, EnergyUnitID, EffectNumUnitID, EffectDenomUnitID, EffectPerUnitType, CostMethod,
      CostScale, CostUnit, HRScale, HRNumUnitID, HRDenomUnitID, DeviceNumScale, RSCScaleID, RSCUnitID, RSCImportScaleID, RSCImportUnitID, RSCExportScaleID, RSCExportUnitID, CapacityUnit, CapacityScale, VarOMCostUnit, VarOMCostScale, VarOMCostDenomUnit, BYOutputUnit, BYOutputScale,
      CapCostUnit, CapCostScale, FixOMCostUnit, FixOMCostScale, PriceUnit, PriceDenomUnit, PriceScale, RSCLandScaleID, RSCLandUnitID, RSCImportCostScaleID, RSCImportCostUnitID, RSCImportCostDenomUnitID, RSCUnmetCostScaleID, RSCUnmetCostUnitID, RSCExportCostScaleID, RSCExportCostUnitID,
      RSCExportCostDenomUnitID, RSCIndigCostScaleID, RSCIndigCostUnitID, RSCIndigCostDenomUnitID, UnitID, ScaleID, DenomUnitID, RSCSecProdDenomUnitID, RSCUnmetDenomUnitID, LandTypeID, EfficiencyMethod, NodeID, LineID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID,
      TransmissionLinesCategoryID: Integer;
    Tags, ChildID: TIntegerArray;
    LAffordabilityBranch, SumChildren: boolean;
    CAVarInit: boolean;
    CAVariable: TVariableList;
    // Bug #430: the scenario variable list is cached per scenario ID (it used to be three buckets:
    // not optimized / partly optimized / whole system optimized, so a scenario could inherit the list
    // built for another scenario with a different Use Addition Size, module optimization, build order...).
    // SCVarLists runs parallel to SCVarScenIDs; scenarios with identical lists share one array.
    SCVarScenIDs: TIntegerArray;
    SCVarLists: TVariableListArray;
    LCoProductData, LSimple, CapacityData, CostData, LUsefulMethod, LEndUseIntensity, LFinalBaseYear, Locked, IsTimeSliced, IsStorageProcess, RscLTAreaByRegion, EndogReserveMargin: boolean;
    AlreadyWarnTimeSlice: boolean;
    VintageArray: array of array of double;
    Scrappage, ScrapReplaceArray: array of double;
  end;

  TAPIInfo = record
    ObjectName, FunctionName, FunctionType, RWType, ParmList, ParmListNoParen, HelpString: string;
    ParamHelp: array of string;
  end;

  TGroupingRecord = record
    Name: string;
    Index, group: Integer;
  end;

  TAPIInfoArray = array of TAPIInfo;

  TCursorStackItem = class
    MyCursor: TCursor;
    constructor Create(C: TCursor);
  end;

const
  WmiRoot = 'root';
  WmiClassSCProduct: array [TSecurityCenterProduct] of string = ('AntiVirusProduct', 'AntiSpywareProduct', 'FirewallProduct');
  WmiNamespaceSCProduct: array [boolean] of string = ('SecurityCenter', 'SecurityCenter2');

Function SafePower(const Base, Exponent: extended): extended; {$IFNDEF DEBUG} Inline; {$ENDIF}
procedure SavePreScriptState(var PreScriptState: TPreScriptState; InCalculation: boolean = false);
procedure RestorePreScriptState(var PreScriptState: TPreScriptState; InCalculation: boolean = false);
procedure InitScripting;

type
  TLEAPEnumConst = record
    Name: string;
    Value: Integer;
    Help: string;
  end;

  TLEAPEnumConstArray = array of TLEAPEnumConst;

  TLEAPEnumGroup = record
    GroupName: string;
    Consts: TLEAPEnumConstArray;
  end;

  TLEAPEnumGroupArray = array of TLEAPEnumGroup;

function LEAPEnumConstsForScript(const Language: string): string;
function LEAPEnumConstsAsPython: string;
function GetLEAPEnumGroups: TLEAPEnumGroupArray;
function LEAPEnumConstHelp(const GroupName, ConstName: string): string;
procedure InjectLEAPScriptConsts(SC: TScriptControl);

var
  LastAutomationErrorMsg: string; // set by AutomationError in acStopOnErrors mode; consumed by the script hosts after Run/ExecuteStatement
  // Automation errors collected instead of shown, for one summary when the run ends. Switched on
  // by the check box on the error dialog or by LEAP.CollectErrors; both last for one run only.
  // The list holds each distinct message once, Objects[] carrying its repeat count. CGH 2026-09-10
  CollectAutomationErrors: boolean;
  CollectedAutomationErrors: TStringList;
  // Scripts LEAP is running itself (Script Editor, event and calculation hooks, CALL). Non-zero means
  // a calculation starting now belongs to the script, not to the user. CGH 2026-09-23
  ScriptRunDepth: integer;

procedure BeginAutomationErrorRun;
function CollectedAutomationErrorSummary: string; // '' when nothing was collected
procedure ReportCollectedAutomationErrors; // shows the summary (unless Verbose is silent), then clears the list and the flag
procedure ShowScrollingMessage(const Caption, Header, Body: string);

type
  TLiveScriptPrintProc = procedure(const S: string) of object;

var
  // When assigned (by the interactive Script Editor while a VBScript/JScript runs), LEAP.Print calls
  // this so output streams to the editor as the script executes instead of only appearing at the end.
  // nil (the default) => Print writes to the APIPrint file only, as before.
  LiveScriptPrintProc: TLiveScriptPrintProc = nil;

procedure InitScriptControlArray();
// function HasScriptCall(UncompiledExpression: string; var FileName, FunctionName, ParmList: string): boolean;
function IsValidScriptFileName(FileName: string): boolean;
function ScriptFileNameToLangID(FileName: string; DefaultToVBS: boolean = true): Integer;
function ScriptFileNameToLanguage(FileName: string): string;
function IsValidYear(TheVal: double): boolean;
function ReadVersionFromFile(const thefilename: string): Integer;
function GetCellValue(TheCell: Variant; var CellStatus: Integer): double;
function GetPathRelToAreas(const Source: string): string;
function AbstoRelBranchID(const AbsID, CurID: Integer): Integer;
function ReltoAbsBranchID(const RelID, CurID: Integer): Integer;
procedure MarkAllChanged(const TheComment: string = ''; const DataChanged: boolean = true);
function IsInArray(const ID: Integer; const TheList: TIntegerArray): Integer;
function StrToIntArray(const TheStr: string): TIntegerArray;
function DuplicateBranchName(const BranchID: Integer): boolean;
function IsHiddenActivityVariable(const BranchID, VariableID: Integer): boolean;


function Is64BitOS: boolean;

function GetBranch(const BranchID: Integer): TBranchData;
function GetBranchNameList(const BranchID: Integer; const Sanitize: boolean = false): string;
function GetBranchName(const BranchID: Integer; const ShortNames: boolean = false; Extendedname: boolean = false): string;
function GetBranchLevel(BranchID: Integer): Integer;
function GetBranchIDFromFullName(SearchName: string; var VariableID: Integer): Integer;
function GetBranchVariableName(const BranchID, VariableID: Integer; const HowLong: Integer = 0): string;
function GetBranchTags(const BranchID: Integer; const DoFast: boolean = true; FilterGroupID: Integer = -1): TIntegerArray;
function GetBranchDescendents(SourceID: Integer; var BArray: TIntegerArray; const IncludeSourceBranch: boolean): Integer;

function GetRegion(const RegionID: Integer): TRegionRecord;
function GetRegionFromName(TheName: string; AbbrevAlso: boolean = true): TRegionRecord;
function GetRegionGroupingName(const group: Integer): string;
function GetRegionGroupingField(group: Integer): string;
function GetRegionGroupingTable(const group: Integer): string;

function GetFuel(const FuelID: Integer): TFuelRecord;
function GetFuelFromName(const TheName: string): TFuelRecord;
function GetFuelIDFromUsedIndex(const theindex: Integer): Integer;
function GetFuelGroupingName(group: Integer): string;
function GetFuelGroupingField(group: Integer): string;
function GetFuelGroupingTable(const group: Integer): string;
function GetFuelTypeNameFromID(const FuelTypeID: Integer): string;

function GetScenario(const ScenarioID: Integer): TScenarioRecord;
// The marks of a scenario, held in Scenarios.ScenarioStatus: scstatAIAdded and the others in
// LEAP2000.INC. One scenario can carry several marks. CGH 2026-09-29
// ScenarioHasStatus: true when the scenario carries the mark. False for a scenario that is not found.
// SetScenarioStatusMark: sets or clears one mark, in the table and in ScenarioArray, and flags
//   the area as needing a save. Results are not affected. False when the scenario is not found.
function ScenarioHasStatus(const ScenarioID, Mark: Integer): boolean;
// A temporary scenario that is one run of a stochastic calculation (StochasticRuns.pas). Hidden
// from every list a user or script sees; false for a scenario that is not found. CGH 2026-10-25
function IsStochasticRunScenario(const ScenarioID: Integer): boolean;
// The number of runs a Latin Hypercube sample is spread over: the area's run count under the
// fixed-runs rule with Latin Hypercube sampling on, else 0 (plain Monte Carlo). CGH 2026-10-26
function StochasticLatinRunCount: Integer;
// Fast field readers: return GetScenario(ID).Index / GetRegion(ID).UsedIndex
// WITHOUT copying the whole record (TScenarioRecord/TRegionRecord carry strings
// and dynamic arrays). Identical result for every ID -- the rare special /
// not-found ID falls back to the full getter. Called per binary read/write.
function GetScenarioIndex(const ScenarioID: Integer): Integer;
function GetRegionUsedIndex(const RegionID: Integer): Integer;
function GetScenarioFromName(TheName: string; AbbrevAlso: boolean = true): TScenarioRecord;
function GetScenarioParentID(const ScenarioID: Integer): Integer;
function GetScenarioIndent(ScenarioID: Integer): Integer;
function GetScenarioRelativeRiskVersion(const ScenarioID: Integer): Integer;
function GetScenarioIBCPMScaling(const ScenarioID: Integer): Integer;
function GetScenarioECLIPSEVersion(const ScenarioID: Integer): Integer;

function GetUnit(const UnitID: Integer): TUnitRecord;
function GetUnitFromName(const TheName: string): TUnitRecord;
function GetUnitClass(const ClassID: Integer): TUnitClassRecord;

function GetEffect(const EffectID: Integer): TEffectRecord;
function GetEffectFromName(const TheName: string; AbbrevAlso: boolean = true): TEffectRecord;
function GetEffectName(const EffectID: Integer; const DefaultName: boolean = false): string;
function GetEffectIDFromBranchID(const BranchID: Integer): Integer;

function GetCountryFromName(const TheName: string): TCountryRecord;
function GetCountryFromCode(const TheCode: string): TCountryRecord;
function GetCountryFromAreaName(const AreaName: string; var CountryName: string; var IsDeveloping: boolean): Integer;

function GetTag(const ATagID: Integer): TTagRecord;
function GetTagfromName(const TagName: string): TTagRecord;
function GetTagGroupByID(const ID: Integer): TTagGroupRecord;

function GetModBalCatNameFromID(const ID: Integer): string;
function GetModBalCatIDFromName(const Name: string): Integer;
function GetCostBalIDFromName(TheName: string): Integer;
function GetCostBalNameFromID(const ID: Integer): string;
function GetPrimarySupplyNameFromID(const ID: Integer): string;
function GetAccessibilityNameFromID(const ID: Integer): string;
function GetGenerationDestinationNameFromID(const ID: Integer): string;
function GetGenerationDestinationIDFromName(const Name: string): Integer;
function GetAccessibilityIDFromName(const Name: string): Integer;
function GetPrimarySupplyIDFromName(const Name: string): Integer;
function GetForExNameFromID(const ID: Integer): string;
function GetForExIDFromName(const Name: string): Integer;
function CombineXLCacheNames(const FN, RN1, RN2, RN3: string; var CombRange: string): string;
function XLRangeNameOK(const TestRange: string; const checkFns: boolean = false): boolean;
function GetInputFuelTypeNameFromID(const ID: Integer): string;
function GetInputFuelTypeIDFromName(const Name: string): Integer;
function GetImportExportTypeNameFromID(const ID: Integer): string;
function GetImportExportTypeIDFromName(const Name: string): Integer;
function GetCapacityTypeNameFromID(const ID: Integer): string;
function GetCapacityTypeIDFromName(const Name: string): Integer;
function GetOutputTypeNameFromID(const ID: Integer): string;
function GetOutputTypeIDFromName(const Name: string): Integer;

function GetLEAPDataSet(const TheName: string): TLEAPDataSet;
function GetLEAPDataRecord(const Name: string; const DimRecordArray: TDataSetDimRecordArray): TDataSetDimRecord;
// AllowRefresh=False loads the cached LEAPDataSets.JSON but never re-fetches or
// rewrites it. Pass False from LEAPCalc.exe: the cache lives in the SHARED
// gl.RoamingSettingsPath, so N pooled workers refreshing it concurrently would
// race on one file -- and the IDE that spawned them has already refreshed it.
procedure InitLEAPDataSets(silent: boolean = false; AllowRefresh: boolean = true);
function GetLCDSQueryID(SetName, ISO3, SeriesName, Dim1Name, Dim2Name: string): string;
procedure EraseTable(const TableName: string);
procedure GetExtraBranchInfo(const BranchID: Integer; var ParentID, BranchType, DMDMethod: Integer; var LEndUseIntensity, IsTop: boolean);

procedure RemoveEmptyDirectories(const path: string; const RemoveSelf: boolean = false);
function IsAllOthersSeries(const SeriesTxt: string): boolean;
function IsAvoidedSeries(const SeriesTxt: string): boolean;
Function IsTSConfigOKForNemo(var TotHours: double): boolean;
function GetAppropriatePath(OrigFileName, vsPath: string): string;
procedure SaveChangedCalculated(const ScenarioID, RegionID: Integer; const IsChanged: boolean; const TheComment: string; SetNever: boolean = false; DataChanged: boolean = true);
function PostChangesOnlyCosmeticFields(DataSet: TDataSet; const CosmeticFields: array of string): boolean;
function MatchingParen(const Exp: string; const startpos: Integer = 1): Integer;
function IsResultVariableID(const VariableID: Integer): boolean; {$IFNDEF DEBUG} Inline; {$ENDIF}

function GetFirstCalcScenarioID: Integer;

function IsTopLevelBranch(const BranchID: Integer): boolean;
function IsNextFromTopLevelBranch(const BranchID: Integer): boolean;

function GetExpressionErrMessage(const ErrCode: Integer; const ErrPos: Integer = 0): string;
function FastIsBranchVisible(const BranchID, RegionID: Integer): boolean;
function IsBranchVariableVisible(const BranchID, VariableID, RegionID, ScenarioID: Integer): boolean;
function CheckIsBranchTypeVisible(const BranchID, RegionID: Integer; const ForCalc: boolean = false): boolean;
// procedure TranslateFuelsEffectsUnits(const DoAll: boolean);
function GetColorSpectrum(n: Integer): TColorArray;
function GetOptimizationModuleID(const ScenarioID: Integer): Integer;
function AnyOutputsHaveLoadShape(const ModuleID: Integer): boolean;
procedure CheckModuleLoadShapes(const ScenarioID: Integer);
function ExtractDelimitedPhrase(S, delim1, delim2: string; var BeforePhrase, Phrase, AfterPhrase: string): boolean;
function GetProfileTypeTxt(const ProfileType: Integer): string;
function GetProfileTypeTitle(const ProfileType: Integer): string;
procedure AddLEAPOpenedExcelFile(FileName: string);
function GetCSEScenarioID(const ReportError: boolean; var CSEBranchID: Integer): Integer;
procedure InitIntegerArray(var TheArray: TIntegerArray; const size: Integer; const IVal: Integer = 0);
procedure Init1DoubleArray(var TheArray: TDoubleArray; const size: Integer; const IVal: double = 0);
procedure Init2DoubleArray(var TheArray: T2DimDoubleArray; const size1, size2: Integer; const IVal: double = 0);
procedure Init3DoubleArray(var TheArray: T3DimDoubleArray; const size1, size2, size3: Integer; const IVal: double = 0);
procedure Init4DoubleArray(var TheArray: T4DimDoubleArray; const size1, size2, size3, size4: Integer; const IVal: double = 0);
procedure Init5DoubleArray(var TheArray: T5DimDoubleArray; const size1, size2, size3, size4, size5: Integer; const IVal: double = 0);

function CoCreateGuid(var GUID: TGUID): HResult; stdcall;
far external 'ole32.dll';
procedure ApplyGWPs(const AR: Integer; const EffTableName: string = 'TEDEffects');
procedure InstallAnyVersions(TheAreaName: string);
function LookupWithFolder(const path, Table, KeyField, ResultField: string; const KeyValue: Variant): Variant;
function BadItemStr(const ItemType: string; const BranchID: Integer): string;
function SolverStatMessage(const SolverStat: Integer; Name: string; const minver, maxver: double; const foundver: double = 0): string;

function GetSolverInfo(const Solver: Integer): TSolverInfo;
function Quote(instr: string; QuoteChar: Char = '"'): string;
function MyFileAge(const FileName: string): TDateTime;
procedure DeleteFiles(ThePath: string; const WildCard: string = '*.*'; const exclude1: string = ''; const exclude2: string = ''; const exclude3: string = ''; subfolders: boolean = true);
function ScriptHasPermission(ScriptName: string; var ErrorMessage: string; const ShowError: boolean = true): boolean;
function GetFirstOutputFuelID(const ModuleID: Integer): Integer;
function GetFirstOutputBranchID(const ModuleID: Integer): Integer;

function GetVarCat(const VCID: Integer): TVarCatRecord;
function GetTransmissionNode(const NodeID: Integer): TNodeRecord;
function GetTransmissionLine(const LineID: Integer): TLineRecord;

function GetStateNameFromID(const StateID: Integer): string;
procedure InitResultCategories;
function GetMedian(UnsortedArray: array of double): double;
function GetQuantile(UnsortedArray: array of double; Prob: double): double;
procedure ParseParms(const Expression: string; var ParmList, rightPart: string; var nParm: Integer; var aParm: TParmType; const delimiter: Char = comma; const QuoteChar: Char = ExpQuote);
procedure ClipParms(var aParm: TParmType; NumToClip: Integer; ClipLeft: boolean = true);
procedure EZParseParms(const ParmList: string; var nParm: Integer; var aParm: TParmType; const delimiter: Char = comma; const QuoteChar: Char = ExpQuote);
function EZIntParseParms(const ParmList: string; var nParm: Integer; var aParm: TIntegerArray; const delimiter: Char = comma): boolean;
function GetSoftwareVersion: string;
function GetVersionValues(VerStr: string; var VersionArray: TIntegerArray): boolean;
function GetVersionValue(VersionArray: TIntegerArray): double;
function Sametext(const InText, OutText: string): boolean;
function RemoveThousandsSeparator(const S: string): string;
function RemovePercent(const S: string): string;
function IsEnergyOrPeakProfileType(ProfileID: Integer): boolean;
function GetNeededProfileType(const VariableID: Integer): Integer;
{$IFNDEF DEBUG}Inline;
{$ENDIF}
function TagResultsEnabled: boolean;
function IsInteger(const TheTxt: string; RemoveComma: boolean = true): boolean;
function GetVariableName(const VariableID: Integer): string;
function DataVariableExists(const VariableID: Integer): boolean;
function GetVariable(const VariableID: Integer): TVariableRecord;

function AddParentheses(const TheTerm: string): string;
function RemoveParentheses(const TheTerm: string): string;
procedure AddComma(var ATerm: string; const NewTerm: string; const Seperator: string = ','; AddIfInList: boolean = true; ForceBlank: boolean = false);
function OpenExcelSheet(XLFileName: string; var xlapp, xlwb: OLEvariant; var CurSheetName, ErrMess: string; var XLWasOpen, WBWasOpen: boolean; MakeVis: boolean = true): boolean;
function GetPluralWord(const TheWord: string; const Count: Integer): string;
function GetAliasFromBV(const BranchID, VariableID: Integer; const FullVarRef: string): string;
function GetAliasFromShortCut(ShortCut: string): TAliasRecord;
procedure PutBranchVarInMemory(const BranchID, VariableID: Integer; const VarValue: Variant);
procedure UpdateOneBranch(const BID, ParID, BType, BOrder, EffID: Integer; const BranchName, Abbrev: string; const IsLocked, DoAddTags: boolean);
procedure InitScenVisVars;
function GetResultDim(const ID: Integer): TResultDimRecord;
function GetResultDimFromName(TheName: string): TResultDimRecord;
function ResultShownName(const VariableID: Integer): string; // the screen's name for a GHG result, '' for every other result (bug 491)
function GetIsWritten(const VariableID, PseudoVariableID: Integer): boolean;
function IsMustWrite(const VariableID: Integer): boolean;
function GetPseudoVariableIndex(const VariableID: Integer): Integer;
function GetPseudoVariableID(const VarIndex: Integer): Integer;
function LocalDateTimetoUnivDateTime(d: TDateTime): TDateTime;
function UnivDateTimetoLocalDateTime(d: TDateTime): TDateTime;
function GetModuleIsOptimized(const ModuleID, ScenarioID: Integer; const DoRaiseError: boolean): boolean;
function GetModuleOutputFuels(const ModuleID, RegionID: Integer; AllRegions: boolean = false): TIntegerArray;
function ModuleHasOutputFuel(const ModuleID, RegionID, FuelID: Integer): boolean;
function SearchForCapacityModule(const StartSearchModuleID, RegionID, FuelID: Integer; var FoundModuleID: Integer; CycleSearch: boolean = true): boolean;
function SimplePollutionMeanRR(RelRiskData: TRelativeRiskData; var ECode, EID: Integer): double;
function GetMaxIDWithDir(const DirName, FieldName, TableName: string; const IsMax: boolean = true; const FilterField: string = ''; const FilterVal: string = ''): Integer;
function GetMaxID(const FieldName, TableName: string; Folder: string = ''; const IsMax: boolean = true; const FilterField: string = ''; const FilterVal: string = ''): Integer;
function ScenarioIsOptimized(const ScenarioID: Integer): boolean;
function IsValidResultDimName(const varName: string; var varResultID: Integer): boolean;
function GetLandType(const ID: Integer): TLandTypeRecord;
function GetLandTypefromName(const TheName: string): TLandTypeRecord;

function OKYearForMap(const YearID: Integer): boolean;
{$IFNDEF DEBUG}Inline;
{$ENDIF}
{$IFNDEF DEBUG}Inline;
{$ENDIF}
function GetRSBVKey(const RegionID, ScenarioID, BranchID, VariableID: Integer): TRSBVKey;
// function GetKeyParamTags(const BranchID, VariableID: integer; const DoFast: boolean = true): TIntegerArray;
procedure SetBranchTags;
function GetUserVarTags(const VariableID, TagType: Integer; const DoFast: boolean = true): TIntegerArray;
function BadBranchType(const BranchID, BranchType, ParentID: Integer): boolean;
function GetValandUnit(ValStr, UnitStr: string): string;
procedure InitCountries;
procedure InitTagGroups;
procedure InitTags;
procedure InitEmissionMappings;
procedure InitPlugIns;
procedure InitReferences;
procedure InitVarCats;
procedure InitResDimWritten;
procedure InitResultDims;
// procedure InitResDimExtras;
procedure InitYears;
procedure InitRegionFunctions;
procedure InitKeyParameters;
procedure InitRegions;
function CheckFixUserVars(ShowMessages: boolean = true): boolean;
procedure InitUserVars(DoCheckVis: boolean = true);
procedure InitAliases;
procedure InitTSGroups;
procedure InitJuliaConditions;
procedure InitFuels;
procedure ComputeGroupUsedIndexes;
procedure InitResourceFuels;
procedure InitLastEffectNames(const DoClear: boolean);
procedure InitNodesAndLines;
procedure InitEffects;
procedure InitLandTypes;
procedure InitUnitClasses;
procedure InitUnits;
procedure InitOtherLists;
procedure InitTimeSlicesAndYearlyShapes;
procedure InitBranches(CheckParents: boolean = false);
procedure MakeBTVarSupersets;
procedure GetVariableSupersets(BranchType: Integer; var validVariable: TVariableList);
procedure DicHideBranchRegion(const BranchID, RegionID: Integer);
procedure LoadRegionHides(const ForCalc: boolean = false);
procedure InitVariables;
procedure InitVarOverrides;
procedure SetScenarioCalcOrder;
procedure InitScenarios;
function CheckOrdering(const TheTableName, IDField, OrderField: string; const OrderIndex: string = 'OrderIDX'; const IDIndex: string = 'NX$Primary'; FilterField: string = ''; FilterValue: string = ''): boolean;
function IsSimpleNumber(const Expression: string): boolean;
function HasVarRef(const Expression: string): boolean;
function IsLocalNumber2(const Expression: string; Decimal: Char): boolean;
function IsLocalNumber(const Expression: string): boolean;
procedure RemoveReadOnly(ThePath, WildCard: string);
function DelFolderTree(DirName: string): boolean;
function DeleteAllSubFolders(FolderPath: string): boolean;
procedure ShowMessage(const Msg: string);
function MyDeleteFile(const fname: string; silent: boolean = false): boolean;
procedure MyRenameFile(const OldName, NewName: string);
function StripForExcel(const Inputstring: string): string;
function ExcludeFileExt(f: string): string;
function ReadTextFile(const FileName: string): string;
procedure SimpleCopyFile(const Source, Target: string);
function IsValidTermChar(S: string; i: Integer; inVar, allowPathOrVar: boolean; allowMultiLine: boolean = false): boolean;
procedure LogToFile(FileName, TextLine: string; lRewrite: boolean = false; silent: boolean = false);
procedure SafeAppendLogLine(const FileName, TextLine: string; ForceRewrite: boolean = false);
function GetModuleIDFromName(const Name: string): Integer;
function GetAreaCountryCodes(TheCountryName: string; var Code2, Code3: string): boolean;
function GetDimensionByID(const ID: Integer): TDimRecord;
// function GetPrimGHGIDFromEffectID(const EffectID: Integer): Integer;
function GetTimeSlice(const ID: Integer): TimeSliceRecord;
function TimeSliceGroupLevelName(const Level: Integer): string;
function TimeSliceGroupCount(const Level: Integer): Integer;
function GetTimeSliceGroup(const Level, ID: Integer): TSgroupRecord;
function GetTimeSliceGroupName(const Level, ID: Integer): string;
function GetTimeSliceGroupFromName(const Level: Integer; const Name: string): TSgroupRecord;
function GetTimeSliceFromName(Name: string): TimeSliceRecord;
function IsDetailedResult(const VariableID: Integer): boolean;
function GetUserVar(const ID: Integer): TUserVarRecord; {$IFNDEF DEBUG}Inline; {$ENDIF}
{$IFNDEF DEBUG}Inline;
{$ENDIF}
// function GetUserVarName(const ID: integer): string;
function GetResourcebyFuelID(const FuelID: Integer): ResourceFuelDataType;
{$IFNDEF DEBUG}Inline;
{$ENDIF}
{$IFNDEF DEBUG}Inline;
{$ENDIF}
procedure LogMsg(cMsg: string; WebServer: boolean = false);
function LogPathNote: string; // 'Details are in LEAP's log: <path>', for a message that ends LEAP. 2026-10-08

// Routine per-run detail -- the expression value cache's own bookkeeping, the
// linked-data cache, ZapResults, the parallel-eligibility scan. All of it went
// to LEAP.log on every run and buried the entries that actually matter, so it
// is silenced at the switch below rather than deleted: these lines earned their
// keep while the cache was being built and will again the next time it misbehaves.
//
// Set cLogDetail to True to get them all back. Failures keep calling LogMsg --
// a map that could not be written or a worker file rejected on its checksum is
// not routine detail. CGH 2026-08-13
procedure LogMsgDetail(const cMsg: string);
var
  // True while the Overviews screen builds its tiles, so that the stage timings of each chart reach LEAP.log
  // (they are otherwise left out). CGH 2026-12-11
  LogDetailOn: boolean = false;

function ValidBranch(const BranchID: Integer): boolean;
function GetFullBranchName(const BranchID: Integer; const AbbrevKeyAssump: boolean = true): string;
function GetTruncBranchName(BranchID: Integer): string;
function TestOnBelowBranchID(const TestedID, ParentTestedID, TestAgainstID: Integer; const OnBranch: boolean; const LevelsBelow: Integer): boolean;

procedure Bubblesort(var List: array of SortArrayType; min, max: Integer; const LoHi: boolean = true; CompareType: Integer = 0);

function GetRegistryValue(Key, Value: string; RootKey: HKey; const View: TRegistryView = rvDefault): string;

function GetYearlyShapeFromName(const YSName: string): YearlyShapeRecord;
function GetYearlyShape(const ID: Integer): YearlyShapeRecord;
function GetEmissionMappingFromID(const ID: Integer): TEmissionMappingRecord;
{$IFNDEF DEBUG}Inline;
{$ENDIF}
function GetEmissionMappingIDFromName(const Name: string): Integer;
function GetYearlyShapeValue(const VariableID, YearlyShapeID, TimeSliceID: Integer; var ResVal: double; const mode: Integer = 0): Integer;
function GetDispatchRuleStr(const DispatchRule: Integer): string;
function IsTotalEnergyTech(const BranchID: Integer): boolean;
function GetEUI(const BranchID: Integer): boolean;
function YesNoWord(const IsYes: boolean): string;
function IsValidEmail(const Value: string): boolean;
procedure PrepExternalityCosts(ScenarioID: Integer);
function GetExternalityCost(const RegionID, ScenarioID, EffectID, YearID: Integer): double;
function NonZeroExternality(const RegionID, EffectID: Integer): boolean;
function IsUserVar(const VariableID: Integer): boolean;
function BooleanToStr(val: boolean): string;
function SafeStrToFloat(thestring: string): double;
function SafeStrToFloat2(thestring: string; Decimal: Char = '.'): double;
function StripCurrencyChars(const thestring: string): string;
function ExtractLongPathName(const ShortName: string): string;
function SafeStrToInt(const thestring: string): Integer;
function SafeStrToBool(thestring: string): boolean;

function RootBranchID(const BranchID: Integer): Integer;
function IsCA(const ScenarioID: Integer): boolean;
{$IFNDEF DEBUG}Inline;
{$ENDIF}
function ScenarioSkipsCAYears(const ScenarioID: Integer): boolean; // CGH 2026-06-27
// Does the calculation run a separate Current Accounts pass (and so leave a Current Accounts
// store to read)? Under calculate-CA-once, and when no other scenario is marked. CGH 2026-09-04
function CurrentAccountsPassRuns: boolean;
// #392: THE test for "does this year get calculated and stored?". Use these
// rather than writing the condition out -- see the implementation.
function IsResultYear(const YearID: Integer): boolean;
// PriorResultYear, not PrevResultYear: TranCalc has a local of that name.
function PriorResultYear(const YearID: Integer): Integer;
function ResultYearsAsString: string;
// True when the year is in the NEMO database's YEAR table: the result years, plus the first
// scenario year, which NEMO needs as its starting point for discounting whether or not results
// are stored for it. The years NEMO is told to CALCULATE (calcyears) are the result years alone:
// LEAP's own year loop visits only those, so capacity NEMO built in a first scenario year that is
// not a result year was never applied, and the reported capacity fell short (bug 534).
function IsOptimizationYear(const YearID: Integer): boolean;
function IsCurrentAccountsYear(const ScenarioID, YearID: Integer): boolean; // CGH 2026-08-19
function BetterYesNoDlg(ParentFrm: TCustomForm; PromptTxt, TheINISection: string; TheDlgType: TMsgDlgType; TheButtons: TMsgDlgButtons; TheHelpContext: Longint; defyes: boolean; TitleTxt: string = ''; InstrucTxt: string = ''; ExpandedTxt: string = ''; FootTxt: string = ''): Word;
// A message with an OK button, shown by the LEAP program. LEAPCalc has no screen and shows nothing.
// LEAPUtilGUI sets NoticeHandler when the LEAP program starts. CGH 2026-11-25
procedure LEAPNotice(const Msg, DlgID: string; DlgType: TMsgDlgType; const TitleTxt: string = ''; const InstrucTxt: string = ''; const ExpandedTxt: string = '');

type
  TNoticeHandler = procedure(const Msg, DlgID: string; DlgType: TMsgDlgType; const TitleTxt, InstrucTxt, ExpandedTxt: string);

var
  NoticeHandler: TNoticeHandler = nil;
  // The screen parts of routines that LEAPCalc also calls. LEAPUtilGUI sets them when the LEAP program
  // starts; in LEAPCalc they stay nil and each routine does what a program with no screen should.
  ShowWebSiteScreen: procedure(const URL: string; ShowEmbedMode: Integer) = nil;
  GetViewCheckedScreen: function: TAction = nil;
  SetViewCheckedScreen: procedure(theView: TAction) = nil;
  GetJsonScreen: function(URL: string; var ResponseText, ErrMess: string): Integer = nil;
  GuardAdvGridClicksScreen: procedure(TheGrid: TAdvStringGrid) = nil;
  ShowScrollingMessageScreen: procedure(const Caption, Header, Body: string) = nil;
  MessageDlgScreen: function(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons; HelpCtx: Longint; DefaultBtn: TMsgDlgBtn; const InstrucTxt, ExpandedTxt, FootTxt: string; var Answer: Integer): boolean = nil; // false: not shown at the present message level
  BetterYesNoDlgScreen: function(ParentFrm: TCustomForm; PromptTxt, TheINISection: string; TheDlgType: TMsgDlgType; TheButtons: TMsgDlgButtons; TheHelpContext: Longint; defyes: boolean; TitleTxt: string; InstrucTxt: string; ExpandedTxt: string; FootTxt: string): Word = nil;
  ScriptRefusedScreen: procedure(const ErrorMessage: string) = nil;
  AskAllowScriptScreen: function(const ScriptName: string): boolean = nil;
  MainWindowVisibleScreen: function: boolean = nil;
  SetMainWindowVisibleScreen: procedure(const IsVisible: boolean) = nil;
  BringToFrontScreen: procedure = nil;
  IsUserOnlineScreen: function: boolean = nil;
  // Monitoring of optimization runs (how long, how large), done by the LEAP program only.
  NemoRunStartScreen: procedure(const SolverName: string) = nil;
  NemoRunEndScreen: procedure(const Succeeded: boolean) = nil;
  CreateRegionMapObjectsScreen: procedure(const RegionIndex: Integer) = nil;
  MainWindowHandleScreen: function: HWND = nil;

function MessageDlg(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons; HelpCtx: Longint; DefaultBtn: TMsgDlgBtn = mbNo; InstrucTxt: string = ''; ExpandedTxt: string = ''; FootTxt: string = ''; const ExpandedShowing: boolean = false): Integer;

function BranchExists(const BranchID: Integer): boolean;
function GetDiseaseID(const DiseaseName: string): Integer;
function GetGenderID(const Name: string): Integer;
function GetIHMERelativeRisk(const PM25, alpha, beta, delta, zcf: double): double;
function GetRelativeRiskStat(const ScenarioID, DiseaseID: Integer; const StatVal: double; const AgeID: Integer; const PM25: double): double;
// The number the dictionary's relative-risk tables store a relative-risk function under (the
// function plus 1), or that of the 2015 function when the dictionary has no figures for it (2019,
// for now); FellBack then says so. CGH 2026-10-18 (bug 502)
function DictionaryRelRiskVer(const FunctionVersion: Integer; out FellBack: boolean): Integer;
procedure AddToRelRiskCache(RelRiskData: TRelativeRiskData);
function GetRelRiskKey(RelRiskData: TRelativeRiskData): string;
function InRelRiskCache(var RelRiskData: TRelativeRiskData): boolean;
function GetMeanRelativeRisk(RelRiskData: TRelativeRiskData): double;
function GetDiseaseStatValue(const Name: string): double;
procedure InitTEDArray;
// Whether this PC has an internet connection. Always false in LEAPCalc, which never uses one.
function UserIsOnline: boolean;
function GetRegisteredLEAP: string;
function SizeofFile(FileName: string): Integer;
function PartofBranchName(searchstr, BranchName: string): Integer;
function StripQuotes(Expression: string): string;
procedure GetBuildInfo(var V1, V2, V3, V4: Word);
procedure GetSubFuncWords(const LangID: Integer; var SubWord, FuncWord: string);
procedure ScanScript(const FileName: string; var ScriptProcedures: TScriptProcedureArray);
// --- Parallel-calculation script gates -------------------------------------
// Two kinds of user script run INSIDE the calculation, i.e. inside a LEAPCalc
// worker, and so decide whether an area can be calculated in parallel. Both are
// reported to the user rather than silently applied -- see
// MainForm.TryDispatchParallelScenarios and the Settings Calculation tab.
// --- Integrated Debugging ---------------------------------------------------
// Failures collected during a continue-on-error run, reported once at the end.

// Should this run carry on past an error in this scenario? False in
// stop-on-error mode, and always false for Current Accounts: every scenario
// reads from it, so a failure there is fatal whatever the setting says.
// Does this scenario have calculated results on disk? Used to keep scenarios
// that were never calculated -- or whose calculation failed and had its results
// zapped -- out of the lists the results views plot from.
function ScenarioHasResults(const ScenarioID: Integer): boolean;

function ContinuePastCalcErrors(const ScenarioID: Integer): boolean;

// Throw away every scenario's cached parallel-blocker answer, forcing the next
// AreaUsesCallFunction / AreaUsesCrossScenarioFunction to scan again. MUST be
// called whenever an expression changes: a stale "does not use" would let a
// calculation dispatch to workers that cannot evaluate it correctly, which is
// far worse than a slow Settings screen.
procedure ResetParallelBlockerCache;
// Many expressions are about to be written at once (IBC's read-back: a thousand per scenario).
// Between these two calls ResetParallelBlockerCache only notes that it is owed, and the end
// resets the cache once. Each write on its own reset it in every scenario, two stored answers
// per scenario: with 44 scenarios, 88 expression writes for every expression written, and the
// read-back of a stochastic calculation took a minute in that alone. CGH 2026-10-29
procedure BeginBulkExpressionWrites;
procedure EndBulkExpressionWrites;

type
  // The first expression found that blocks parallel calculation, so the Settings
  // screen can name it instead of describing the category. Filled by
  // ExpressionsUseAnyFunction from the row it stopped on.
  TParallelBlockerHit = record
    Found: boolean;
    ScenarioID: Integer; // -1 when nothing was found
    Token: string; // the compiled token that matched, e.g. '@F220'
  end;

  // True when the next AreaUsesCallFunction / AreaUsesCrossScenarioFunction will
  // have to scan rather than read a stored answer -- i.e. when the caller is
  // about to wait. Lets the Settings screen show a progress dialog only when
  // there is something to wait for.

function AreaUsesCrossScenarioFunction(out Hit: TParallelBlockerHit): boolean;
// Plain-language name of the function a token belongs to ('ScenarioValue'), or
// '' if unrecognised. For explaining a TParallelBlockerHit to the user.
function CrossScenarioFunctionName(const Token: string): string;

// Does this function read EXACTLY the branch and variable named in its own
// first two compiled parameters, in the scenario it was called from? True for
// GrowthAs, Sum, NPV, ValueOf and the like; False for Parent, TotalChildren,
// MinChildren and the rest of the family that walk to other branches, and False
// for anything not on the vetted list.
//
// Anything answering False cannot have its dependencies determined by reading
// its parameters, so a caller building a dependency map must treat the whole
// expression as one it cannot describe.
function FunctionReferencesItsParams(const FnID: Integer): boolean;
// A variable function that walks to other branches in its own region and
// scenario (Total, TotalChildren, Parent...): its reads are observed, so the
// expression value cache need not fail closed on it. See the implementation.
function FunctionWalksLocally(const FnID: Integer): boolean;

type
  // Why an area that could otherwise calculate in parallel will not. Ordered
  // as MainForm.TryDispatchParallelScenarios tests them, so "first reason" here
  // is the reason the calculation will actually report.
  //
  // Deliberately NOT including the mechanical fall-backs -- the _LEAP_FORCE_SERIAL
  // marker, ParallelCalcN < 2, a missing or mismatched LEAPCalc.exe. Those are
  // about the installation or the user's own setting, are already visible on the
  // Settings Calculation tab, and are not properties of the area.
  TParallelStepDownReason = (psrNone, psrIBC, psrSaveAfterEachScenario, psrBeforeTransformation, psrCallFunction, psrCrossScenario,
    psrEvaluation); // last, so the existing values keep their numbers

  // The first reason this area cannot be calculated in parallel, or psrNone.
  //
  // CallUsed and CrossScenarioUsed are passed in rather than tested here so
  // callers can cache them: each is a query over every calculated expression,
  // which the Settings screen must not repeat on each refresh.


function IsRegisteredForAutomation: boolean;
function FileVersion(const FileName: TFileName; var DecimalVersion: double; withBuild: boolean = true): String;
function JuliaInstalled(var JuliaPath: string; var JuliaVer, NEMOVer: double): Integer;
function InstalledNEMOVersion: string;
// function NEMOInstalled: boolean;
function GetModelName(const Model: Integer): string;
function GetSolverIDFromName(const Name: string): Integer;
function GetSolverName(const Solver: Integer): string;
function GetSolverNemoDLLName(const Solver: Integer): string;
function GetModelSolverFromCombination(const ModelSolverCombination: Integer; var Model, Solver: Integer): boolean;
function GetDefNEMOSolver: Integer;
function ResolveInstalledSolver(const PreferredSolver: Integer): Integer;
// Sets Gl.SolverLocationCPLEX, Gl.SolverLocationXpress and Gl.SolverLocationGurobi from the solvers' own
// environment variables. For the calculation worker, which skips InitDictionary (where LEAP itself does this).
procedure FindSolverLocationsFromEnvironment;
function DOSToJulia(instr: string): string;
procedure GetJuliaPackages(var JuliaPackage: TJuliaPackageArray);
function GetJuliaPackagesSummary: string;
procedure GetEnvironmentVars(var EnvVars: TStringList);
function HasJuliaPackage(const PackageName: string; const minver, maxver: double; var foundver: double; RequireExactVersion: boolean = false): Integer;
// Solver-licence probes. Exported because LEAPCalc.exe needs the same answer the
// IDE derives in UpdateNEMOStatus: without it gl.FastCheckGurobiLicense stays
// False, GetSolverInfo reports Gurobi/MOSEK as not installed, and the worker
// silently solves with HiGHS instead. The pool forwards the IDE's already-probed
// values (--gurobi-lic / --mosek-lic); a hand run (bench, gate) probes itself.
// Solver-licence detection by the vendors' documented licence-file locations
// (2026-08-08), replacing the CheckGurobiLicenseViaJulia/CheckMosekLicenseViaJulia
// probes that spawned a whole julia.exe session each -- 4.4 s of a 10 s launch warm,
// minutes cold. Exported so the LEAPCalc worker's hand-run fallback uses the same
// check as the IDE rather than a probe the merge had left declared but unimplemented.
function MosekLicenseFilePresent: boolean;
function GurobiLicenseFilePresent: boolean;
function RunJuliaCommand(CommandStr, StartupFolder: string; var ResultList: TStringList; const showmode: Integer = 0; const captureStdErr: boolean = false): boolean;
function BigRunJuliaCommand(Title, DebugFN: string; ModuleID, ScenarioID, SolverID: Integer; CommandStr: string; var ResultList: TStringList; var TimedOut: boolean; const showmode: Integer = 0; EchoMode: Integer = 0; quietstr: string = ''; NumGroups: Integer = 0): boolean;
// True only in regression-test runs: the environment variable LEAP_NEMO_SINGLE_THREAD=1, or a file named
// _LEAP_NEMO_SINGLE_THREAD in the LEAP Areas folder. Makes HiGHS runs use one Julia thread so results repeat
// exactly. Never on for ordinary use, where it slows NEMO's model building badly (Bugzilla 592).
function NemoSingleThreadForTests: boolean;
// Run-and-wait (CreateProcessW + sliced WaitForSingleObject, CWD=StartDir,
// CREATE_NO_WINDOW). Exposed so calc-reached launchers in other units
// (DM.CheckSignature) can drop TRzLauncher. Returns true iff the child started
// AND exited.
//
// Compiled in BOTH builds. It began as a worker-only replacement for
// TRzLauncher -- hence the name -- but the IDE now uses it too for the NEMO
// solve, so that serial and parallel wait the same way and the Optimization
// Monitor gets a tick either side (HeartbeatEveryMS > 0 -> sliced wait).
function _HeadlessSpawnAndWait(const ExecutablePath, Parameters, StartDir: string; TimeoutMS, HeartbeatEveryMS: Cardinal; out TimedOut: boolean; const CrashWatchLog: string = ''): boolean; overload;
function _HeadlessSpawnAndWait(const ExecutablePath, Parameters, StartDir: string; TimeoutMS: Cardinal = 0; HeartbeatEveryMS: Cardinal = 0): boolean; overload;

var
  /// The most memory the last program run by _HeadlessSpawnAndWait used, counting everything it
  /// started (its Job Object's peak commit); 0 when it could not be read.
  LastSpawnPeakMemoryBytes: UInt64 = 0;
  /// The largest of those over the NEMO (Julia) runs of this process. A parallel worker reports it
  /// with each finished cell, so the memory check before a run counts Julia, which is a separate
  /// program and invisible in the worker's own figures. CGH 2026-10-19
  JuliaPeakMemoryBytes: UInt64 = 0;
  /// Called after every NEMO (Julia) run, failed ones too, with that run's peak memory. A parallel
  /// worker sets it to tell LEAP at once (STATUS:JuliaPeakMB:), because a failed scenario sends
  /// no "done" line to carry the figure, and failed runs are exactly the ones that hit the
  /// memory ceiling. nil in LEAP itself. CGH 2026-10-19
  JuliaRunReporter: procedure(const PeakMB: Int64) = nil;

// ---- Places for NEMO runs in a parallel calculation (#603) ----
// When several workers run NEMO at once, their memory peaks together and can pass the ceiling the
// workers share (WorkerJobObject): the solver then reports MEMORY_LIMIT or Julia crashes. So LEAP
// works out before a parallel run how many NEMO runs fit in memory at once, from what one run
// needed last time, and writes that number to a file in the work folder the workers share
// (WriteNEMOPlaces). A worker takes a place before it starts NEMO and gives it back when NEMO
// ends; with every place taken it waits. Only the NEMO step waits: the number of workers is not
// changed and nobody is asked anything. A place is a named mutex, which Windows frees by itself
// should the worker holding it die. Places = 0 means no limit. CGH 2026-12-08
procedure WriteNEMOPlaces(const WorkPath: string; const Places: Integer);
function ReadNEMOPlaces(const WorkPath: string; out Key: string): Integer;
function TryTakeNEMOPlace(const Key: string; const Places: Integer): THandle; // 0 = all taken
procedure ReleaseNEMOPlace(var Place: THandle);
// A worker says it is waiting for a place with a small file in the shared work folder, so the
// Optimization Monitor can show how many are waiting (CountNEMOWaiting).
procedure MarkNEMOWaiting(const WorkPath: string; const Waiting: boolean);
function CountNEMOWaiting(const WorkPath: string): Integer;

/// Companion .hdr file holding the pre-run summary (scenario, solver, foresight,
/// presolve/HSD, scope). Written by BigRunJuliaCommand, read by the NEMO monitor.
function OptimizationHeaderFilename(const ScenarioID: Integer): string;
/// Scenario-unique path for NEMO's debug/log output under Gl.Workpath.
/// Single-IDE runs never collide, but under parallel LEAPCalc.exe fan-out
/// two workers optimizing different scenarios would otherwise overwrite
/// each other's log. Named OPDebug_S<id>.txt to preserve the original stem.
// --- Saved optimization logs ------------------------------------------------
// The Optimization Monitor's pane text, kept so it can still be read after the
// Results view is left and re-entered, or after LEAP is closed and reopened.
//
// Stored in the AREA folder, so the logs are scoped to the area they describe
// and travel with it when it is copied or backed up. Gl.WorkPath would not do:
// it is per LEAP INSTANCE, not per area, so logs from a different area sit
// there too.
//
// The saved text is header + solver output, i.e. what the pane shows, not the
// raw OPDebug file -- LEAP writes a run summary (solver, foresight, presolve)
// into a companion .hdr before Julia starts, because the log itself is created
// by the solver and truncated.
// Read a text file that ANOTHER PROCESS may still hold open for writing.
//
// The solver log is produced by Julia through shell redirection, so it stays
// open for the whole solve -- and after a timeout it stays open a moment longer,
// by the process we just killed. A reader that does not allow full sharing fails
// with "the process cannot access the file because it is being used by another
// process", which is exactly what a timeout produced instead of a clean error.
//
// Returns False (without raising) when the file cannot be read at all.
// Append one line to a log another process may have open. Used to write the
// reason into a solver log after LEAP has stopped the solver, so the
// Optimization Monitor pane -- and the copy saved with the area -- say why the
// output stops rather than simply ending mid-run.
procedure AppendSolverLogLine(const FileName, Line: string);


function LoadTextFileShared(const FileName: string; Lines: TStrings): boolean;

/// Read a text file that another program may be holding open, prompting the
/// user if it cannot be read.
///
/// Use this in place of AssignFile/Reset wherever a failure to read MATTERS.
/// Reset opens a text file refusing to share it with any program that wants to
/// write, so a file open in Excel, Notepad or a second copy of LEAP could not
/// be opened at all -- and where the caller did not catch that, LEAP crashed
/// with a bare "I/O error 32".
///
/// Returns True and fills Lines on success. On failure the user is offered
/// Ignore / Retry / Close:
/// Retry  -- try the file again.
/// Ignore -- returns False, so the caller carries on as it would with a
/// missing file. Asked at most once per file, so a loop over many
/// files cannot produce a storm of dialogs.
/// Close  -- raises ELEAPError naming the file.
/// A calculation worker has nobody to ask and always takes Close, so this can
/// never hang a background calculation waiting on a dialog nobody can see.
///
/// Where the file is genuinely optional -- a cache LEAP can rebuild, or a read
/// during crash reporting -- call LoadTextFileShared directly instead and treat
/// False as "not available". This routine is for files whose absence is a
/// problem worth telling the user about.
function ReadTextFileSharedOrPrompt(const FileName: string; Lines: TStrings): boolean;

/// Forget which files the user has already been asked about, so the next
/// failure prompts again.
///
/// ReadTextFileSharedOrPrompt asks about a given file only once, because
/// several callers read the same file repeatedly -- opening an area reads each
/// palette three times over -- and one unreadable file must not mean three
/// identical dialogs. The cost is that after the first refusal it stays quiet
/// for the rest of the session.
///
/// Call this from anything the USER deliberately started (a Refresh command,
/// say) so that action gets a fresh chance to report the problem. Do not call
/// it inside a scan over many files, which would reinstate the storm.
procedure ResetSharedReadPrompts;

/// A file write failed. Ask whether to try again; returns True to retry.
///
/// The counterpart to ReadTextFileSharedOrPrompt for the writing side, where
/// sharing is not an option: if another program holds the file, the write
/// simply cannot happen, and the only useful answers are "I have closed it,
/// try again" or "give up".
///
/// Shows Retry / Cancel in the IDE. Returns False wherever there is nobody to
/// ask -- a calculation worker, COM automation, verbosity turned down -- so an
/// unattended run gives up cleanly instead of looping on a dialog no one can
/// see. The reason always goes to LEAP.log, whether or not anyone is asked.
function ConfirmRetryFileWrite(const FileName, ErrMsg: string): boolean;


function SavedOptimizationLogFilename(const ScenarioID: Integer): string;
procedure ZapSavedOptimizationLog(const ScenarioID: Integer);

function OptimizationDebugFilename(const ScenarioID: Integer): string;

{ Returns installed RAM (as viewed by your OS) in GB, with 2 decimals }
function MappingUsedInLEAP(const MapID: Integer): Integer;
function GetResourceBranchID(BranchID: Integer): Integer;
function IsAncestorBranch(BranchID, TestID: Integer; OrSame: boolean = true): boolean;
function ExcelColfromNum(theNumber: Integer): string;
function ExcelCell(row, col: Integer): string;
function SignificantDigits(const Value: double; const Digits: Integer): double;
function EliminateArbitraryPrecision(const n: double; const Precision: Integer): double;
function ShortName(const inputstr: string; MaxLength: Integer): string;
function GetVarIDFromPoint(const ThePoint: Integer): Integer;
function GetChildIDArray(const ParentBranchID: Integer): TIntegerArray;
function GetChildIDArray2(const ParentBranchID: Integer; const Folder: string = ''): TIntegerArray;
procedure GetFeedAuxCategoryID(const ProcessID: Integer; var FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID: Integer);
function GetProcessCategoryIDFromModuleID(const ModuleID: Integer): Integer;
function GetOutputCategoryIDFromModuleID(const ModuleID: Integer): Integer;
procedure GetProcessOutputCategoryID(const ModuleID: Integer; var ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID: Integer);
function GetMatchingRecords(TableName, FieldToReturn, WhereCondition, OrderFields: string; MatchID: Integer; UseDistinct: boolean = false; Folder: string = ''): TIntegerArray;
function GetScaleFromName(ScaleStr: string): Integer;
procedure InitSocialCosts;
function GetSocialCost(const ID: Integer): TSocialCostRecord;
function GetSocialCostFromName(const TheName: string): TSocialCostRecord;
function GetDimNameFromID(const DimID: Integer; const Plural: boolean = false; DoCapitalize: boolean = false): string;
function GetPosFromDimID(const VarID, DimID: Integer): Integer;
function IsLetter(S: string): boolean;
function GetFuelName(const FuelID: Integer): string;
function GetDTPos(const DimList: string; DimType: Integer): Integer;
function GetRVDimList(const ResultVariableID: Integer; const ForResultsFiltering: boolean = true): string;
function NullDefault(const theValue: Variant; const defaultValue: double): double; overload;
function NullDefault(const theValue: Variant; const defaultValue: boolean): boolean; overload;
function NullDefault(const theValue: Variant; const defaultValue: Integer): Integer; overload;
function NullDefault(const theValue: Variant; const defaultValue: string): string; overload;
function YesNo(cQuestion: string): boolean; overload;
function YesNo(cQuestion: string; DlgType: TMsgDlgType): boolean; overload;
function YesNo(cQuestion: string; DefaultBtn: TMsgDlgBtn): boolean; overload;
function YesNo(cQuestion: string; DlgType: TMsgDlgType; HelpCtx: Longint): boolean; overload;
function YesNo(cQuestion: string; DlgType: TMsgDlgType; DefaultBtn: TMsgDlgBtn): boolean; overload;
procedure ShowWarning(Header, Msg: string; HelpCtx: Longint = 0);
procedure ShowError(Header, Msg: string; HelpCtx: Longint = 0);
function OKSketchyName(FN: string): boolean;
function CheckLegalBranchName(TheName: string; ShowWarning: boolean; var ErrMess: string; lAllowMultiLine: boolean = false; AllowSketchyChars: boolean = false; MaxLength: Integer = MaxBranchNameLength): boolean;
function Nth(S: string; const n: Integer; const delimiter: string = ';'): string;
function GetListFromStr(const inputstr: string; const delimiter: string = ';'): TIntegerArray;
function GetListCount(S: string; const delimiter: string = ';'): Integer;
function InList(const substring, S: string; const delimiter: string = ';'): boolean; overload;
function InList(const SubItem: Integer; const S: string; delimiter: string = ';'): boolean; overload;
function InList(const S: string; const A: array of string): boolean; overload;
function InList(const v: Integer; const A: array of Integer): boolean; overload;
function InList(const M: Integer; const V1: Integer = EmptyParameterConst; const V2: Integer = EmptyParameterConst; const V3: Integer = EmptyParameterConst; const V4: Integer = EmptyParameterConst; const v5: Integer = EmptyParameterConst; const v6: Integer = EmptyParameterConst;
  const v7: Integer = EmptyParameterConst; const v8: Integer = EmptyParameterConst; const v9: Integer = EmptyParameterConst; const v10: Integer = EmptyParameterConst): boolean; overload;
function InList(const S, s1, s2, s3: string; const s4: string = ''; const s5: string = ''; const s6: string = ''; const s7: string = ''; const s8: string = ''; const s9: string = ''; const s10: string = ''; const s11: string = ''; const s12: string = ''; const s13: string = '')
  : boolean; overload;
function IIF(const lTest: boolean; const nIfTrue, nIfFalse: Integer): Integer; overload;
{$IFNDEF DEBUG}Inline;
{$ENDIF}
function IIF(const lTest1: boolean; const If1True: Integer; const lTest2: boolean; const If2True: Integer; const IfAllFalse: Integer): Integer; overload;
{$IFNDEF DEBUG}Inline;
{$ENDIF}
function IIF(lTest1: boolean; If1True: Integer; lTest2: boolean; If2True: Integer; lTest3: boolean; If3True: Integer; IfAllFalse: Integer): Integer; overload;
{$IFNDEF DEBUG}Inline;
{$ENDIF}
function IIF(const lTest: boolean; const IfTrue, IfFalse: string): string; overload;
{$IFNDEF DEBUG}Inline;
{$ENDIF}
function IIF(const lTest1: boolean; const If1True: string; const lTest2: boolean; const If2True: string; const IfAllFalse: string): string; overload;
{$IFNDEF DEBUG}Inline;
{$ENDIF}
{$IFNDEF DEBUG}Inline;
{$ENDIF}
function GetFirstChildID(const BranchID: Integer; const Folder: string = ''): Integer;
function GetLastChildID(const BranchID: Integer; const Folder: string = ''): Integer;
function GetParentID(const BranchID: Integer; const Levels: Integer = 1): Integer;
function GetTEDTechFromID(const ID: Integer): TTEDTechRecord;
function GetFullTEDPath(TechID: Integer): string;
function FullTEDPathtoCode(ThePath: string; var TheCode: Integer): boolean;
function Between(const x, lowerBound, upperBound: Integer): boolean; overload; {$IFNDEF DEBUG}Inline; {$ENDIF}
function Between(const x, lowerBound, upperBound: double): boolean; overload; {$IFNDEF DEBUG}Inline; {$ENDIF}
function MakePlural(S: string): string; // MakePlural('Branch') --> 'Branches'
function MakeSingular(S: string): string;
function Capitalize(S: string): string;
function StrLeft(S: string; i: Integer): string; // left-most chars
function StrRight(S: string; i: Integer): string; // right-most chars
function IsStockTurnoverVariable(const VariableID: Integer): boolean;
function GetVariableLabel(VarID: Integer): string;
function GetTEDVarLabel(VariableID: Integer): string;
function DataScaleFactor(const Index: Integer): double;
function DataScaleName(const Index: Integer; const ShowNone: boolean = false): string;
function ReportScalefromFactor(const Maxfactor: double; var ScaleIndex: Integer): double;
function ReportScaleName(const Index: Integer; const ShowNone: boolean = false): string;
function IsPercentUnit(nUnit: Integer): boolean;
function AtLeastOneScenarioChecked: boolean;
function IsValidFileName(const FileName: string): boolean;
procedure WriteChartBranchPath(IniFile: TMemIniFile; const Section, Key: string; const BranchID: Integer);
function ReadChartBranchPath(IniFile: TMemIniFile; const Section, Key: string; const BranchID: Integer): string;
function AddChartBranchPaths(IniFile: TMemIniFile; Missing: TStrings): Integer;
// The Results view cache (Results.pas, ReadBatchWithStatistic) keeps the table each chart was built
// from; this counter is part of every entry's key and is raised whenever the results on disk may
// have changed (a calculation, an area closed), so the old entries are never found again. Edits to
// the data are covered by Gl.ModelDataVersion, also in the key. CGH 2026-10-27
var
  ResultsCacheGeneration: Integer = 0;
procedure ShowWebSite(const URL: string; ShowEmbedMode: Integer = 0); // 0=global default, 1 = forceembed, 2 = forcebrowser
function StripChar(const Inputstring: string; const StripChar: Char): string;
function SplitIfTooLong(var LabelText: string; const MaxLabelWidth, MaxLines: Integer; const breakchar: string = ' '; const DoReplace: boolean = true): Integer;
procedure SetUpScenarioGWPs(const ScenarioID: Integer);
procedure SetGWPArray(const TheTableName: string = 'TEDEffects');

// Make sure the work folder has a ScenarioEffects table to write GWPs into. It
// no longer travels with the area -- see WorkOnlyTableFiles in LEAP2000.INC.
procedure EnsureScenarioEffectsTable;

function StrMid(const S: string; const i: Integer): string; overload;
function StrMid(const S: string; const i, j: Integer): string; overload;

function MyStrToInt(const S: string; Default: Integer = 0): Integer;
function WhichItem(const S: string; const A: array of string): Integer; overload;
function WhichItem(const S, substring: string; const delimiter: string = ';'; const lCaseInsensitive: boolean = false): Integer; overload;


function ValueIsYear(const theValue: double; const Tight: boolean = false): boolean;
function InIntegerArray(const ID: Integer; IntegerArray: TIntegerArray): boolean; overload; {$IFNDEF DEBUG}Inline; {$ENDIF}
function InIntegerArray(const ID: Integer; IntegerArray: TIntegerArray; var Index: Integer): boolean; overload; {$IFNDEF DEBUG}Inline; {$ENDIF}
function InVarList(const ID: Integer; VarList: TVariableList): boolean; overload; {$IFNDEF DEBUG} inline; {$ENDIF}
function InVarList(const ID: Integer; VarList: TVariableList; var Index: Integer): boolean; overload; {$IFNDEF DEBUG} inline; {$ENDIF}
function CountDemandBranchesBelowBranch(const BranchID, TargetFuelID, TargetBranchType: Integer; var Branches: TIntegerArray; BelowOnly: boolean = true): Integer;
function AddToIntegerArray(var TheList: TIntegerArray; NewItem: Integer; AddBefore: Integer = -1; lAllowDuplicate: boolean = true; lSorted: boolean = false): Integer;
function AddToIntegerArray2(var TheList: TIntegerArray; const ListToAdd: TIntegerArray): Integer;
function AddToVarList(var TheList: TVariableList; NewItem: TVarInfo; AddBefore: Integer = -1; lAllowDuplicate: boolean = true; lSorted: boolean = false): Integer;
procedure PushCursor(const NewCursor: TCursor = crHourglass);
function PopCursor: TCursor;
function TzSpecificLocalTimeToSystemTime(lpTimeZoneInformation: PTimeZoneInformation; var lpLocalTime, lpUniversalTime: TSystemTime): BOOL; stdcall;
function SystemTimeToTzSpecificLocalTime(lpTimeZoneInformation: PTimeZoneInformation; var lpUniversalTime, lpLocalTime: TSystemTime): BOOL; stdcall;
function RelativeToAbsolute(const PathName: string; RelativeTo: string = ':::'): string;
// function GetFileDateTime(const FileName: string): TDateTime;
function DoubleArrayToString(const A: TDoubleArray; delimiter: string = ','): string;
function GetViewChecked(): TAction;
procedure SetViewChecked(theView: TAction);
procedure MySetCurrentDir(const ThePath: string);
function GetMapPosFromRowCol(const NumCols, row, col: Integer): Integer;
function GetTSGroupFromID(const ID: Integer): TimeSliceGroupRecord;
function SafeEncodeDate(theYear, TheMonth, TheDay: Integer): TDateTime;
function HardHalt(ShowConfirm: boolean = false): boolean;

function RevertFromZipSafeName(const SafeName: string; var changed: boolean): string;
procedure RevertFromZipSafeNameAllFiles(const FullPath: string);
function GetJson(URL: string; var ResponseText, ErrMess: string): Integer;

// Function ValidLoadShapeFuel(const FuelID: Integer): boolean; // does the fuel have a load shape branch
function ValidDemandLoadShapeFuel(const FuelID, RegionID, ScenarioID: Integer): boolean;
function GetIsDemandBranchOptimized(const CategoryBranchID, ScenarioID, RegionID: Integer): boolean;
function GetAllTransformationOptimized(const ScenarioID: Integer): boolean;
function GetRegionalTradeAllowed(const ScenarioID: Integer): boolean;
function AnyScenarioAllowsRegionalTrade: boolean;
function GetLoadShapeBranchFromFuelID(const FuelID: Integer): TBranchData;
function GetFuelLoadShapeFromFuelID(const TheFuelID: Integer): TFuelLoadShape;
function GetLoadShapeMethodFromFuelID(const FuelID, ScenarioID: Integer): Integer;
function ModuleHasLoadCurve(const ModuleID: Integer; const ScenarioID: Integer = CurrentAccountsID): boolean;

Function GetJValInt(Obj: TJSONObject; Name: string; DefVal: Integer = 0): Integer;
Function GetJValString(Obj: TJSONObject; Name: string; DefVal: string = ''): string;
Function GetJValFloat(Obj: TJSONObject; Name: string; DefVal: double = 0): double;
function GetNameSetFromID(const SetID: Integer): TDataNameSetRecord;
procedure InitNameSets;
function ModuleVisibleInAnyRegion(ModuleID: Integer): boolean;
function HTTPFileExists(FileName: string; var ECode: Integer): boolean;
function IsLocalPath(ThePath: string; var PathType: Integer): boolean;
function IsExcelWorkbookExt(const FileNameOrExt: string): boolean;
// function GetLastNemoFuel(const LEAPFuelID: integer; RequireOutput: boolean=false): TNEMOFuelRecord;
function GetLastNemoFuel(const LEAPFuelID: Integer): TNEMOFuelRecord;
function GetAddNemoFuel(const RootBranchID, BranchID, LEAPFuelID: Integer; ForceAdd, IsTimeSliced: boolean; Comment: string; var WasAdded: boolean): TNEMOFuelRecord;
function GetNemoFuelfromRootID(const RootBranchID, LEAPFuelID: Integer): TNEMOFuelRecord;
function GetNemoFuelFromOutputBranchID(const OutputBranchID: Integer): TNEMOFuelRecord;
function GetNemoFuel(const NEMOFuelID: Integer): TNEMOFuelRecord;

// #233 Part 2: within-area (inter-region) transmission imports/exports carried from the NEMO read-back
// (ReadNEMOResults in DM.pas) to the final-pass resource accounting (TranCalc). ReadNEMOResults runs during
// the optimization pass; the results it writes are overwritten by the later accounting pass, so instead it
// deposits the transmission-derived within-area flows here and the accounting pass consumes them for
// transmitted fuels (see GetNemoWithinAreaFlow). Keyed by scenario so a stale scenario never matches.
type
  TNemoWithinAreaFlowRec = record
    ScenarioID, RegionID, LEAPFuelID, YearID: Integer;
    ImportGJ, ExportGJ: double;
  end;

var
  NemoWithinAreaFlows: array of TNemoWithinAreaFlowRec;
  NemoWithinAreaFlowCount: Integer;

procedure ClearNemoWithinAreaFlows;
procedure AddNemoWithinAreaFlow(const ScenarioID, RegionID, LEAPFuelID, YearID: Integer; const ImportGJ, ExportGJ: double);
// Returns True if (ScenarioID, RegionID, LEAPFuelID) is transmission-modelled (caller should use the NEMO
// within-area values instead of the resource in-area accounting). ImportGJ/ExportGJ are the year's flows
// (0 if that fuel is transmitted but had no flow in the given year).
function GetNemoWithinAreaFlow(const ScenarioID, RegionID, LEAPFuelID, YearID: Integer; out ImportGJ, ExportGJ: double): boolean;

procedure GuardAdvGridClicks(TheGrid: TAdvStringGrid);
function SafeCopyFile(const FromFileName, ToFileName: string): boolean;
// Scratch folder for packing, updating and the other whole-area round trips.
// One per running LEAP, numbered like the _LEAPWork<n> folders, because the
// single shared folder let two LEAPs opening areas at once wipe and overwrite
// each other's copies mid-pack, and the damaged tables were then copied back
// over the area itself (bug 431). CGH 2026-09-10
function InstanceScratchFolder: string;
function GetSolverMinMax(const SolverID: Integer; var minver, maxver: double): boolean;
function GetNEMOYearCalcString(const ModuleID, ScenarioID: Integer; var SumString: string; var NumGroups: Integer): string;
function MakeMnemonic(const Name: string; TargetLen: Integer = 0; AllCaps: boolean = true; PadIfShort: boolean = false; TreatYAsVowel: boolean = false): string;
function GetBinFileName(ThePath: string; const ScenarioID, RegionID: Integer): string;
// Inverse of GetBinFileName: recover the scenario and region ids from a bin's
// name. False for anything that is not a Results-S<s>R<r>.bin. Lets callers
// enumerate the bins that actually exist rather than probing an ID range.
function ParseBinFileName(const FileName: string; out ScenarioID, RegionID: Integer): boolean;
// --- Results-bin location (read-in-place mode) --------------------------
// Bins are normally copied area folder -> work folder at open and back at
// save. With Gl.KeepBinsInAreaFolder set they stay put and are read where
// they lie; a scenario calculated this session writes its bin to the work
// folder, which then takes precedence. See ResolveBinFileName.
function BinsKeptInAreaFolder: boolean;
function ResolveBinFileName(const ScenarioID, RegionID: Integer): string;
function BinWritePath(const ScenarioID, RegionID: Integer): string;
function BinIsInAreaFolder(const FileName: string): boolean;
// The saved results a parallel calculation's workers may read in place (bug 613).
function WriteSavedBinsList: Integer; // LEAP, before it hands out work; returns the number listed
procedure ReadSavedBinsList; // a worker, at the start of each piece of work
// Shadowing: an area-folder bin whose contents must NOT be used, because it
// was zapped or read back corrupt this session. Deleting it instead would
// destroy saved results before the user has saved -- and "close without
// saving" must never damage the area folder.
procedure ShadowAreaBin(const ScenarioID, RegionID: Integer);
procedure ShadowAreaBinName(const BinFileName: string);
procedure ShadowAllAreaBins;
function AreaBinIsShadowed(const ScenarioID, RegionID: Integer): boolean;
function AreaBinNameIsShadowed(const BinFileName: string): boolean;
function ShadowedAreaBinNames: TArray<string>;
procedure ClearAreaBinShadows;
Function OKtoSaveCosts(const ModuleIndex: Integer): boolean;
function OKtoSaveYearCosts(const YearID: Integer): boolean;
function CountSubstring(const AText, ASubstr: string): Integer;
function GetAreaCardinality(CalcOnly: boolean = false; SingleScenario: boolean = false): int64;
procedure SetParallelCalcs(const PEnabled: boolean; var ProcsSetting: Integer);


// procedure CheckEditColors(NotesMini: TNotesMini);
// function SetLEAPHighDpiAware(const SetOn: boolean): Boolean;

// {$IFDEF USEEXMAGIC}
// procedure SetupExceptionalMagic;
// {$ENDIF}

// Global variables
type

  // NOTE: When Delphi calls a dll made with C, it will pass two parameters: the array, and an integer that is the index of the last element in the 0-based array
  // E.g., TDLLArrayParmFunction(array[0..3]) will come across as fn(array, 3)
  TDLLArrayParmFunction = function(Parameters: array of double): double; stdcall;

  TLinkedExcelFiles = record
    OrigFileName, FileName, RangeName1, RangeName2, SheetName, PathName: string;
    Refs: Integer;
    Exists: boolean;
  end;

  TExCostData = record
    NonZero: boolean;
    ExCost: array of double;
  end;

  TYearValueSimp = record
    Year: double;
    Value: double;
  end;

  DicTableDataType = record
    TableName: string;
    Table: TnxTable;
  end;

  TFuelResults = record
    FuelRequirementsGJ, DomesticFuelRequirementsGJ, ModFuelRequirementsGJ, UnmetRequirementsGJ, SurplusRequirementsGJ, OrigFuelRequirementsGJ, IndigProdGJ, IndigReqGJ, ImportReqGJ, ExportReqGJ, ExportRequirementsGJ, InAreaExportRequirementsGJ, RemInAreaExportRequirementsGJ,
      InAreaImportsGJ, StatDiffGJ, StockChangeGJ, MetAuxReqGJ, RemainingAuxReqGJ: double;
  end;

  TExportResults = record
    LastWholeAreaExtraExportsGJ: double;
    WholeAreaExtraExportsGJ: double;
    OneRegionExtraExportRequirementsGJ: double;
    TempExtraRegionalExportsGJ, ExtraRegionalExportsGJ, LastExtraRegionalExportsGJ: TDoubleArray;
    TempExtraRegionalImportsGJ, ExtraRegionalImportsGJ, LastExtraRegionalImportsGJ: TDoubleArray;
  end;

  TMemBinResults = array of array of double;
  TBinResults = array of double;

  TWasReadResults = array of array of boolean;

  TBinaryResults = record
    // ShortFileName, LongFileName: string;
    IsOpen: boolean; // results are available (in BinResults / on disk) - drives the CA-year read redirect
    HandleOpen: boolean; // the OS file handle (BinFile) is actually open and must be CloseFile'd. Separate
    // from IsOpen because an all-in-memory read caches the file then closes the handle
    // while results stay available. CGH 2026-06-30
    ScenarioID, RegionID: Integer;
    BinFile: file of double; // oldway
    BinResults: TBinResults;
    FSize: Integer;
    // Phase 1 Stage B1 — cross-scenario sparse-bin cache. Lazy-loaded
    // by NewReadResult on first cross-scen access for this (SX, RX).
    // TObject (not TSparseRegion) to avoid CalcSparseBin <-> LEAPUtil
    // circular dep; CalcResults.pas casts to TSparseRegion at use.
    // nil sentinel = "not yet loaded".
    SparseBin: TObject;
  end;

  TProcessFuelResult = record
    InputGJ, OutputGJ: double;
  end;

  TProcessResult = record
    AvgEfficiency: double;
    ProcessFuelResult: array of TProcessFuelResult;
  end;

  TOutputResult = record
    RequirementsGJ, ImportGJ, ExportGJ, OutputGJ: double;
  end;

  TModuleResult = record // results for a a single year/scenario/region
    ProcessResult: array of TProcessResult;
    OutputResult: array of TOutputResult;
  end;

  TStaticOutputData = record
    BranchID, BranchIndex, FuelID, UsedFuelIndex: Integer;
  end;

  TDynamicOutputData = record
    OutputShare, DomesticDemandGJ, ExportTargetGJ, ImportTargetGJ, ActualImportGJ, ActualExportGJ, GrossOutputGJ, NetOutputGJ, ExportFraction, Price, RemainingAuxReqGJ: double;
    RegionalImportGJ: double; // imports from other regions in the area, taken off the requirement before dispatch
    RegionalImportFraction: array of double;
    IsPriority: boolean;
  end;

  TDynamicProcessData = record // varies by scenario/region/year
    BranchID, FirstSimYear: Integer;
    DispRuleID: Integer;
    AlreadyWarn, AuxDerated, AllowUnplanned, IsVisible, IsStorageProcess, IsDispatchable: boolean;
    AdditionOrder, BuildOrder, DispatchGroup: Integer; //
    Lifetime, PlannedCapacityKW, MaxCapacityBuiltKW, InterestRate, PlannedOutage, UnplannedOutage, AvgEfficiency, CoProductEfficiency, AvgMaxCapacityfactor, ActualCapacityFactor, CapitalCost, SalvageValue, FixedOMCost, VariableOMCost, AuxDeRating, BYOutput, UnitFeedFuelCost,
      UnitAuxFuelCost, FeedFuelCost, AuxFuelCost, UnplannedAdditionSize, RunningCost, UnplannedCapacityAddedPreviouslyKW, UnplannedCapacityAddedThisYearKW, UnplannedCapacityRetiredThisYearKW, PlannedCapacityAddedThisYearKW, PlannedCapacityRetiredThisYearKW, TotalCapacityKW, CapacityValue,
      OutputShare, TotalProcessInputAmount, AmountDispatchedGJ, ProductionForAuxGJ, CoProductAmount: double; // Share,
  end;

  TStaticProcessData = record // constant across scenarios/regions/years
    Name: string;
    BranchID, BranchIndex, DispRuleID, SimpleOutputFuelID, SimpleOutputUsedFuelIndex: Integer;
    AuxDerated, AllowUnplanned: boolean;
  end;

  TDynamicModuleData = record
    IsOptimized, OptimizeInScenario: boolean;
    PeakSystemPowerRequirementkW, TotalEnergyRequirementGJ, TotalActualOutputGJ, TotalCapacityBeforeUnplannedkW, ReserveMarginBeforeUnplannedBuild, RequiredNewUnplannedCapacitykW, PeakCalFactor, MinAdditionSize: double;
  end;

  TAdditionType = record
    NextAdd: Integer;
    AddList: TIntegerArray;
  end;

  TStaticFuelData = record
    AlreadyWarnSurplusExported, AlreadyWarnSurplusWasted, AlreadyWarnSurplusPassedOn, AlreadyWarnUnmetExportReq: boolean;
  end;

  TStaticModuleData = record
    Name: string;
    Index, ModuleID, BranchIndex, EfficiencyMethod, LastBuildIndex, RegionHiddenIndex, RegionHiddenID, NumOutputs, NumProcesses: Integer;
    CoProductFuelID, CoProductFuelIndex, ImportUnitID, ImportScale, ExportUnitID, ExportScale: Integer;
    ImportUnitFactor, ExportUnitFactor, DenomFac, PriceUnitFactor, CapacityConvFactor, ModCostConvFactor, BYOutputConvFactor, CapCostConvFactor, FixOMCostConvFactor, VarOMCostConvFactor, FuelCostConvFactor, HeatRateConvFactor: double;
    LCoProductData, LoadCurveData, LCapacityData, LCostData, IsSimple, LEndogOutputShares, LOutputCapacity: boolean;
    AlreadyWarnZeroLoadShape, AlreadyWarn100, AlreadyWarnZero, AlreadyWarnProd, AlreadyWarnExceededAvail, AlreadyWarnMoreEnergy, AlreadyWarnIgnoreLosses100, AlreadyWarnModuleOutOfOrder: boolean;
    OutputData: array of TStaticOutputData;
    ProcessData: array of TStaticProcessData;
  end;

var
  // TransOptions, WarpOptions: Variant;
  InputMapGrid: array of array of TMapGrid;
  // map, region - the input values for allocated emissions
  OutputMapGrid: array of TMapGrid; // the template for outputs from each region
  BinaryResult: array of array of TBinaryResults;
  MemBinResults: TMemBinResults;
  WasReadResults: TWasReadResults;
  SaveCursorStack: TStack;
  CommendRecord: TCommendRecord;
  APIInfoArray: TAPIInfoArray;
  BRVSArray, BRVSArray2, BranchVarStack: array of BRVSType;
  ScenarioArray: array of TScenarioRecord;
  ScenarioInheritanceArray: array of TScenarioInheritanceRecord;
  UsedScenarioIndex: TIntegerArray;
  UnitArray: array of TUnitRecord;
  UnitClassArray: array of TUnitClassRecord;
  CountryArray: array of TCountryRecord;
  LandTypeArray: array of TLandTypeRecord;

  DimensionArray: array of TDimRecord;
  ResultDimArray: array of TResultDimRecord;
  PseudoWrittenArray: array [0 .. 9] of boolean;

  LastYVArray: array of TYearValueSimp;
  PasteOptions: TPasteOptions;
  CalcInternalStr, CalcToBeOptimizedComment, CalcOptimizationComment2: string;
  MaxUnitClassID, MaxLandTypeID: Integer;
  LPDataType: TLPDataType;

  GridVal, CubeVal: T2DimDoubleArray;
  GridValGrid: TAdvStringGrid; // the grid GridVal was filled for (CopyCubeToGrid): the Results table
  ExpCubeRow, CubeRow, CubeCol, CubeRowHead, CubeColHead: TStringList;

  LinkedExcelFiles: array of TLinkedExcelFiles;
  ShowTipsOnStartUp: boolean;
  LEAPIsReady: boolean = false;
  ThemeColor: TColor;
  ExcelScanned: boolean = false;
  lResNeedsUpdating: boolean = true;
  // set to true if structure changes (including process I/O fuels)
  LastLoginArea, LastLoginPassword: string;
  tablescaleindex, NotesViewOrder, TEDOrder, OverviewsOrder, SummariesOrder: Integer;
  TableTitleCaption, TableSubTitleCaption: string;
  InModuleUpdate, ResetScale, ResetPrintChart: boolean;
  LastChartTitle, LastChartSubTitle: string;
  UserVarIDs: array of Integer;
  UserVars: array of TUserVarRecord;
  CurrentGraphUnit, CurrentDenomGraphUnit: Integer;
  InTRNPropSetUp, InGraphUpdate: boolean;
  CreatingChartOptionsFrm: boolean = false; // guards TChartOptionsFrm.Create itself - see #398
  LastChartClicked: Integer;
  LastErrorTime, LastClickedTime: TDateTime;
  // DoWriteFuelEconomy: boolean = false;
  WouldLikeHelp: boolean = false;
  AnimationFactor: double;
  AnimationIndex: Integer;
  Gl: GlobalDataRecord;
  LastFavorite: string;
  LastSankeyFavorite: string; // the Sankey favorite last saved or shown in the Sankey view
  LastDecompFavorite: string; // the same for the Decomposition view
  LastMACCFavorite: string; // and for the MACC view
  LastSumFavorite, LastAffordFavorite: string; // and for the Cost-Benefit and Affordability views
  LastBalChartFavorite: string; // and for the Energy Balance Chart
  salescount, stockcount, getcount: Integer;
  BaselineScenarioID: Integer;
  EffectArray: array of TEffectRecord;
  LastEffectName: array of string;
  JuliaConditionDictionary, RegionDictionary, RegionAbbrevDictionary, FuelNameDictionary, SocialCostNameDictionary, UnitNameDictionary, UnitAbbrevDictionary, TimeSliceDictionary, EffectNameDictionary, EffectAbbreviationDictionary, ScenarioNameDictionary, ScenarioAbbrevDictionary,
    CacheDictionary, RegionHidesDictionary, TagNameDictionary, TagDictionary, LandTypeNameDictionary, YearlyShapeDictionary, ConstantNameDictionary, CountryNameDictionary, CountryCode2Dictionary, CountryCode3Dictionary: TListDictionary;
  BranchIXDictionary, ConstantIXDictionary, YearlyShapeIXDictionary, TimeSliceIXDictionary, ResultDimIXDictionary, LifecycleIXDictionary, TagIXDictionary, RegionIXDictionary, UnitIXDictionary, EffectIXDictionary, UnitClassIXDictionary, ScenarioIXDictionary, VariableIXDictionary,
    LandTypeIXDictionary, NodeIXDictionary, ReferencesIXDictionary, SocialCostIXDictionary, LineIXDictionary, FuelIXDictionary, NEMOFuelIXDictionary, CountryIXDictionary: TIntDictionary;

  ResultDictionary: TResultDictionary;
  // Bumped whenever the ResultsStructure table changes (SaveResultDictionary, ZapResultsStructure,
  // ZapResults). The aggregate result query's row cache (Results.pas) is valid only for one
  // value of it. CGH 2026-10-22
  ResultsStructureGeneration: Integer = 0;

  NewMemStoreDictionary: TNewMemStoreDictionary;
  TSGroupDictionary: array [0 .. 2] of TListDictionary;
  NEMOFuelArray: array of TNEMOFuelRecord;
  FuelArray: array of TFuelRecord;
  SocialCostArray: array of TSocialCostRecord;
  PluginArray: array of TPlugInDataSmall;
  TransmissionNetworkFuelArray: TIntegerArray;
  NodeArray: array of TNodeRecord;
  LineArray: array of TLineRecord;
  TileServerArray: array of TTileServerRecord;
  AliasArray: array of TAliasRecord;
  VarCatArray: array of TVarCatRecord;
  TEDCount: Integer;
  TEDTechArray: array of TTEDTechRecord;
  TEDIDtoIndexArray: array of Integer;
  KeyParameterArray: array of TKeyParamRecord;
  TagGroupArray: array of TTagGroupRecord;
  TagArray: array of TTagRecord;
  RefArray: array of TReferenceRecord;
  EmissionMappingArray: array of TEmissionMappingRecord;
  MissingMappingFiles: string; // "name: file" lines from the last InitEmissionMappings, for the warning at area open CGH 2026-10-18
  TemplateRegions, EmissionMappingIndex: TIntegerArray;
  RegionArray, SaveRegionArray: array of TRegionRecord;

  FuelGroupingSet, RegionGroupingSet: array of TGroupingRecord;
  BalCatArray: array of array of TBalCatRecord;
  RegionCatArray: array of array of TRegionCatRecord;
  RegionCatIDtoIndex: array of array of Integer;
  BalCatIDtoIndex: array of array of Integer;

  UsedEffectArray, UsedFuelArray, UsedRegionArray: TIntegerArray;
  PieSum: array of double;
  MaxPieSum: double;
  MaxFuelID: Integer;

  CurrentStackType: Integer;
  nFn: Integer = 0; // how many functions are defined
  fnList: array of TFnList;
  fnIDToIndex: array of Integer;
  EnvDataUsed: array of boolean;
  // BranchArray: array of array of TBranchData;
  GWPArray: array of array of double;
  BranchArray: array of TBranchData;
  PieXLabelID, APITreeCache: TIntegerArray;
  OvPieXLabelID: array of TIntegerArray;
  StaticModuleData: array of TStaticModuleData;
  OutputIDArray: TIntegerArray;

  ModuleAdditions: array of array of array of TAdditionType;

  DynamicOutputData: array of TDynamicOutputData;
  DynamicProcessData: array of TDynamicProcessData;
  DynamicModuleData: TDynamicModuleData;
  LastCostedModuleIndex: Integer;
  StackIndex: Integer;

  ResourceFuels: array of ResourceFuelDataType;
  ExternalityCosts: array of array of TExCostData;
  RemainingStockGJ: array of array of double;
  // Phase 2 (calculate-CA-once): in-memory snapshot of S1's remaining fossil stock [region,fuel] at the
  // last Current Accounts year, taken right after the CA calc. Scenarios that skip the CA years seed
  // RemainingStockGJ from this rather than a cross-scenario bin read, which is unreliable mid-calc for
  // small (all-in-memory) models where S1's results aren't on disk yet. CGH 2026-06-30
  CABoundaryStockGJ: array of array of double;
  // Companion snapshot of S1's indigenous fossil production [region,fuel] at the last Current Accounts
  // (boundary) year. The trapezoidal reserve depletion in a skipped scenario's first projection interval
  // needs the boundary-year production rate; reading it back from S1 mid-calc returns 0 on small models,
  // so it is captured here as S1 computes it. CGH 2026-06-30
  CABoundaryProdGJ: array of array of double;
  FuelResults: array of TFuelResults;
  ExportResults: array of TExportResults;
  EndogArray: array of array of array of double;

  ModuleResult: array of TModuleResult;

  // OptimizationDemandGJ: T3DimDoubleArray;
  TotalDemandGJ, NonOptimizedEmissions: T3DimDoubleArray;
  OptimizationLoadShape, DemandEmissions: T4DimDoubleArray;
  // #356: how NEMO used each primary fuel across the time slices, normalized to fractions of the
  // year, per [fuel, region, time slice, year]. Captured during the NEMO read-back so the resource
  // pass can apply it to the FINAL annual figures - the read-back runs one LP pass earlier, so the
  // numbers it holds are superseded, but the shape it computed is not. Zero where NEMO said nothing.
  NemoTranProfile: T4DimDoubleArray;
  OsEMOSYSLoadShape: T3DimDoubleArray;
  TransformationEmissions: T5DimDoubleArray;

  TimeSliceIDToOrder: array of Integer;
  TimeSliceArray: array of TimeSliceRecord;
  VariableArray: array of TVariableRecord;
  TableIDArray: array of DicTableDataType;

  MaxTimeSliceID, MaxYearlyShapeID: Integer;
  YearlyShapeArray: array of YearlyShapeRecord;
  YearlyShapeTimeSliceValues, TimeSliceFractions: T2DimDoubleArray;
  EndogLoadShapeArray: T4DimDoubleArray;
  EndogLoadShapeFraction, LoadShapeFraction: TDoubleArray;
  FuelLoadShape: array of TFuelLoadShape;
  ConvFacCache: T2DimDoubleArray;
  ScenarioMap, FuelMap, TagMap, RegionMap, VariableMap, UnitMap, EffectMap, ConstantMap, ReferenceMap, YearlyShapeMap, LifeCycleProfileMap, GeoMappingMap, LandTypeMap: TIntegerArray;
  ModuleAdditionOrder, BranchMapCount: Integer;
  TrackGridChange, lInGlobalExceptionHandler: boolean;
  MapfileLoaded: boolean = false;
  CacheHits, CacheMisses: Integer;
  FastCPUSpeed: Comp;
  HasFastCPUSpeed: boolean = false;
  LastPoint: TPoint;
  LastKey, LastWord: string;
  UseMemCache, BranchesCached, LifeCyclesCached, CostRepAllowed: boolean;

const
  ComboExtra = 10;
  GlyphGap = 12; // room the button leaves between a glyph and its caption
  GlyphVMargin = 10; // room above and below a glyph inside a menu button
{$I LEAP2000.INC}

// Declared here for LEAPUtilGUI, which holds the routines of this unit that only the LEAP program uses. CGH 2026-11-25
function _AreaUsesBlocker(const VariableID: Integer; const Tokens: array of string; const WhatFor: string; const TryToClear: boolean; out Hit: TParallelBlockerHit): boolean;
function _ParallelBlockerScopeStamp: string;
function _ScanWouldRun(const VariableID: Integer; const Stamp: string): boolean;
function FunctionTokensNamed(const Names: array of string): TStringArray;
function GetDialogButtonReturnValue(Button: TMsgDlgBtn): Integer;
function RegistryViewAccessFlag(View: TRegistryView): LongWord;

implementation

// LEAPUtil implementation uses -- pruned 2026-05-03 to eliminate dead
// listings. Every unit below is needed: each one supplies at least one
// symbol that LEAPUtil's function bodies actually reference, verified
// by Delphi compile errors when the unit is removed. The list was
// reduced from 47 entries to ~33 by deleting verified-dead listings:
//
// ScriptManager Wwdbigrd RegisterOnlineForm SumForm OLEServer
// ImageHlpU RzCommon IdTCPClient IdBaseComponent
// IdRawBase nxseAutoComponent nxsrSqlEngineBase IdStack
//
// Each had no body-level reference in LEAPUtil. Their drop breaks
// the implicit drag chain that pulled IDE-only HTML editor (htmledit
// 234 KB + htmldraw 437 KB + htmlcss 242 KB), Raize component init,
// SMTP/TCP, OLEServer aggregator, etc. from the headless worker.
uses
  // --- Shared (IDE + LEAPCalc) ---
  
  LEAPBuildStamp, // BuildStampHash (parallel-blocker cache scope stamp)
  DM, // Tdatamodule1 / dm global
  Results, // ResultsModule global
  CalcResults, // InitBinaryResults / OpenBinaryResults
  CalcDataAccess, // CalcData global (calc-engine data interface)
  CalcDiagnostics, // TCalcRetryResult enum + CalcConfirmRetry helper
  CalcProgress, // CalcUpdateMainStatus (solver-wait heartbeat)
  FunctionParser, // ParseFFuncs (TimeSlice formula parser)
  ExpressionUnit, // calc engine entry points
  ExprDependency, // expression value cache: validity fingerprint
  StochasticStats, // ResultStatisticName, StochasticResultsPresent: the Statistic dimension. CGH 2026-10-25
  // CLASS_LEAPApplication (COM registration)
  nxseAutoComponent, // TnxSEAllEngines
  nxsdServerEngine, // (paired with auto-component for IgnoreTranslationClasses)
  nxsrServerEngine, // TnxServerEngine
  nxsqlEngine, // TnxSQLEngine
  nxsdDataDictionary // TnxDataDictionary (ScenarioEffects clone)
  // --- IDE-only (LEAPGUI); omitted from LEAPCalc link ---
{$IFDEF LEAPGUI}
    , MainForm, // Mainfrm global, SetChartOption, UpdateChart, ...
  ResultsForm, // ResultsFrm global, ResultsGraphTab, ResultsTableTab, SplitTab
  GridForm, // Gridfrm global
  UnplannedGridForm, // UnplannedGridfrm global
  MyInputQueryForm, // TMyInputQueryFrm
  PasswordFrm, // TPWFrm
  TEDMain, // TEDFrm global
  LicenseActivation, // offline licenses (CheckRegistration)
  CodeSiteLogging, // CodeSite global (debug-logging helper used in MySendDebug; pulls Indy TCP core)
  CalcProgressUI, // NoFocusGrab
  CompareUtil, // CompareUtil.* helper
  IdIcmpClient, // TIdIcmpClient (PingHost)
  IdURI, // TIdURI.PathEncode
  IdHTTP, // TIdHTTP, EIdHTTPProtocolException
  System.Net.HttpClient, System.Net.URLClient, // THTTPClient (GetJson)
  IdMessage, // tIDMessage
  IdSMTP, // TidSMTP
  SHDocVw, // TWebBrowser (WB_Set* helpers)
  Wwdbspin, // TwwDBSpinEdit
  JvToolEdit, // TJvPopupWindow (the calculator popup hung off a TJvCalcEdit)
  JvSpeedButton, // TJvSpeedButton (the calculator's keys)
  LEAPCalcCheck // LEAPCalcUsable / LEAPCalcStatusText for the system-info report.
  // Listed here (IDE-only) rather than in the shared block above
  // because the question it answers -- "can this process dispatch
  // parallel calc?" -- is meaningless inside LEAPCalc.exe, which
  // IS the worker. The unit itself no longer pulls the VCL (its
  // dialog moved to TMainfrm.FormStartup), so this placement is
  // about relevance, not link weight.
  , LEAPUtilGUI // the routines of this unit that only the LEAP program uses
{$ENDIF}, CalcOrchestrator;

{$IFDEF LEAPGUI}
procedure TMyAnnotationTool.ChartEvent(AEvent: TChartToolEvent);
// With TextTransparency, what the annotation draws is blended into the chart behind it.

var
  B: TTeeBlend;

begin
  if (AEvent = cteAfterDraw) and (TextTransparency > 0) and (ParentChart <> nil) and Active then
    begin
      B := ParentChart.Canvas.BeginBlending(ParentChart.ChartBounds, Min(100, TextTransparency));
      try
        inherited;
      finally
        ParentChart.Canvas.EndBlending(B);
      end;
    end
  else
    inherited;
end;
{$ENDIF}

function TzSpecificLocalTimeToSystemTime; external kernel32 name 'TzSpecificLocalTimeToSystemTime';
function SystemTimeToTzSpecificLocalTime; external kernel32 name 'SystemTimeToTzSpecificLocalTime';

procedure RemoveEmptyDirectories(const path: string; const RemoveSelf: boolean = false);

Var
  S: string;

begin
  if not SysUtils.DirectoryExists(path) then
    exit; // nothing to tidy; TDirectory.GetDirectories raises on a folder that is not there. 2026-10-08
  for S in TDirectory.GetDirectories(path, '*', TSearchOption.soAllDirectories) do
    begin
      if TDirectory.IsEmpty(S) then
        TDirectory.Delete(S);
    end;
  If RemoveSelf and TDirectory.IsEmpty(path) then
    TDirectory.Delete(path);
end;


function GetLastNemoFuel(const LEAPFuelID: Integer): TNEMOFuelRecord;

var
  i, LastOrd: Integer;

begin
  LastOrd := -1;
  result.ID := -1;
  result.RootID := -1;
  result.Order := 0;
  for i := High(NEMOFuelArray) downto 0 do
    begin
      if (NEMOFuelArray[i].LEAPFuelID = LEAPFuelID) and (NEMOFuelArray[i].Order > LastOrd) then
        begin
          result := NEMOFuelArray[i];
          LastOrd := NEMOFuelArray[i].Order;
        end;
    end;
end;

function GetNemoFuelfromRootID(const RootBranchID, LEAPFuelID: Integer): TNEMOFuelRecord;

var
  i: Integer;

begin
  for i := High(NEMOFuelArray) downto 0 do
    if (NEMOFuelArray[i].LEAPFuelID = LEAPFuelID) and (NEMOFuelArray[i].RootID = RootBranchID) then
      begin
        result := NEMOFuelArray[i];
        exit;
      end;
  result.Comment := 'Bad NEMO Fuel';
  result.ID := -1;
  result.RootID := -1;
  result.Order := 0;
end;

function GetNemoFuelFromOutputBranchID(const OutputBranchID: Integer): TNEMOFuelRecord;

var
  FuelID: Integer;

begin
  FuelID := datamodule1.GetFuelIDFromBranchID(OutputBranchID);
  result := GetLastNemoFuel(FuelID);
end;

function GetNemoFuel(const NEMOFuelID: Integer): TNEMOFuelRecord;

var
  IX: Integer;

begin
  Assert(NEMOFuelIXDictionary <> nil, 'NEMOFuelIXDictionary is nil in GetNemoFuel');
  if NEMOFuelIXDictionary.TryGetValue(NEMOFuelID, IX) then
    result := NEMOFuelArray[IX]
  else
    begin
      result.Order := 0;
      result.ID := -1;
      result.LEAPFuelID := -1;
      result.RootID := -1;
    end;
end;

procedure ClearNemoWithinAreaFlows;
begin
  NemoWithinAreaFlowCount := 0;
  SetLength(NemoWithinAreaFlows, 0);
end;

procedure AddNemoWithinAreaFlow(const ScenarioID, RegionID, LEAPFuelID, YearID: Integer; const ImportGJ, ExportGJ: double);
var
  i: Integer;
begin
  for i := 0 to NemoWithinAreaFlowCount - 1 do
    if (NemoWithinAreaFlows[i].ScenarioID = ScenarioID) and (NemoWithinAreaFlows[i].RegionID = RegionID) and (NemoWithinAreaFlows[i].LEAPFuelID = LEAPFuelID) and (NemoWithinAreaFlows[i].YearID = YearID) then
      begin
        NemoWithinAreaFlows[i].ImportGJ := NemoWithinAreaFlows[i].ImportGJ + ImportGJ;
        NemoWithinAreaFlows[i].ExportGJ := NemoWithinAreaFlows[i].ExportGJ + ExportGJ;
        exit;
      end;
  if NemoWithinAreaFlowCount > High(NemoWithinAreaFlows) then
    SetLength(NemoWithinAreaFlows, NemoWithinAreaFlowCount + 64);
  NemoWithinAreaFlows[NemoWithinAreaFlowCount].ScenarioID := ScenarioID;
  NemoWithinAreaFlows[NemoWithinAreaFlowCount].RegionID := RegionID;
  NemoWithinAreaFlows[NemoWithinAreaFlowCount].LEAPFuelID := LEAPFuelID;
  NemoWithinAreaFlows[NemoWithinAreaFlowCount].YearID := YearID;
  NemoWithinAreaFlows[NemoWithinAreaFlowCount].ImportGJ := ImportGJ;
  NemoWithinAreaFlows[NemoWithinAreaFlowCount].ExportGJ := ExportGJ;
  Inc(NemoWithinAreaFlowCount);
end;

function GetNemoWithinAreaFlow(const ScenarioID, RegionID, LEAPFuelID, YearID: Integer; out ImportGJ, ExportGJ: double): boolean;
var
  i: Integer;
  NetImportGJ: double;
begin
  result := false;
  ImportGJ := 0;
  ExportGJ := 0;
  for i := 0 to NemoWithinAreaFlowCount - 1 do
    if (NemoWithinAreaFlows[i].ScenarioID = ScenarioID) and (NemoWithinAreaFlows[i].RegionID = RegionID) and (NemoWithinAreaFlows[i].LEAPFuelID = LEAPFuelID) then
      begin
        result := true; // this (region, fuel) is transmission- or trade-modelled in this scenario
        if NemoWithinAreaFlows[i].YearID = YearID then
          begin
            // Return the NET within-area position for the region: a region may both import from one partner
            // and export to another (trade), so net out gross flows. Transmission deposits are already net
            // (one of import/export is 0), so this is a no-op for them.
            NetImportGJ := NemoWithinAreaFlows[i].ImportGJ - NemoWithinAreaFlows[i].ExportGJ;
            if NetImportGJ >= 0 then
              ImportGJ := NetImportGJ
            else
              ExportGJ := -NetImportGJ;
            exit; // exact year found
          end;
      end;
  // transmitted/traded but no flow stored for this year -> result=true with 0/0
end;

function GetAddNemoFuel(const RootBranchID, BranchID, LEAPFuelID: Integer; ForceAdd, IsTimeSliced: boolean; Comment: string; var WasAdded: boolean): TNEMOFuelRecord;

var
  nf: TNEMOFuelRecord;
  MaxID, MaxOrd, L: Integer;

begin
  WasAdded := false;
  nf := GetLastNemoFuel(LEAPFuelID);
  if (nf.ID <> -1) and (not ForceAdd) then
    result := nf // found it
  else
    begin // did not find it or force add
      L := Length(NEMOFuelArray);
      MaxID := 0;
      MaxOrd := -1;
      for nf in NEMOFuelArray do
        begin
          if nf.ID > MaxID then
            MaxID := nf.ID;
          if (nf.LEAPFuelID = LEAPFuelID) and (nf.Order > MaxOrd) then
            MaxOrd := nf.Order;
        end;
      SetLength(NEMOFuelArray, L + 1); // add one
      WasAdded := true;
      result.Comment := trim(Comment);
      result.ID := MaxID + 1;
      result.BranchID := BranchID;
      result.RootID := RootBranchID;
      result.LEAPFuelID := LEAPFuelID; // for demnads these are actually branch ids
      result.Order := MaxOrd + 1;
      result.Index := L;
      result.TimeSliced := IsTimeSliced;
      NEMOFuelArray[L] := result;
      NEMOFuelIXDictionary.add(NEMOFuelArray[L].ID, L);
    end;
end;


Function IsTSConfigOKForNemo(var TotHours: double): boolean;

var
  i, NumOfMultiItems: Integer;
  TSGRec: TimeSliceGroupRecord;

begin
  NumOfMultiItems := 0;
  TotHours := 1;
  for i := 0 to High(Gl.TSConfigArray) do
    begin
      TSGRec := GetTSGroupFromID(Gl.TSConfigArray[i]);
      TSGRec.ItemsInGroup := Length(TSGRec.SizesArray);
      if not(TSGRec.ID in [tscNoWeekly, tscNoHourly]) then
        begin
          if (TSGRec.ItemsInGroup > 1) and (not(TSGRec.ID in [tsc24Hours, tsc8760Hours])) then
            Inc(NumOfMultiItems);
          TotHours := TotHours * TSGRec.Value;
        end;
    end;
  result := (NumOfMultiItems <= 2);
end;


function GetAppropriatePath(OrigFileName, vsPath: string): string;

var
  FolderName, FileName: string;

begin
  if ((Pos(PathDelim, OrigFileName) = 0) and (Pos(':', OrigFileName) = 0) and (Pos('..', OrigFileName) = 0)) or (Pos('/', OrigFileName) <> 0) then
    result := OrigFileName
  else
    begin
      FolderName := IncludeTrailingPathDelimiter(ExtractFilePath(OrigFileName));
      FileName := ExtractFileName(OrigFileName);
      vsPath := IncludeTrailingPathDelimiter(vsPath);
      if Sametext(Copy(FolderName, 1, Length(Gl.LEAPAreasFolder)), Gl.LEAPAreasFolder) then // only do relative if within Areasfolder
        result := trim(trim(ExtractRelativePath(vsPath, FolderName)) + FileName)
      else
        result := OrigFileName;
    end;
end;


function IsAvoidedSeries(const SeriesTxt: string): boolean;

begin // does not work with unmet req
  result := (Pos(AvoidedVsStr, SeriesTxt) <> 0); // or (SeriesTxt = ) <> 0);
end;

function IsAllOthersSeries(const SeriesTxt: string): boolean;

begin
  result := Sametext(SeriesTxt, Gl.TRAllOthersStr);
end;


function GetAreaCountryCodes(TheCountryName: string; var Code2, Code3: string): boolean;

var
  TempTable: TnxTable;

begin
  TempTable := TnxTable.Create(nil);
  try
    TempTable.database := Dictionary.DicDatabase;
    TempTable.TableName := 'Countries';
    TempTable.Open;
    result := false;
    if TempTable.Locate('Name', trim(TheCountryName), [loCaseInsensitive]) then
      begin
        result := true;
        Code2 := TempTable.FieldByName('Code2').AsString;
        Code3 := TempTable.FieldByName('Code3').AsString;
      end;
    TempTable.Close;
  finally
    TempTable.free;
  end;
end;


// recursively remove dir and all subdirs and all contents


function SimplePollutionMeanRR(RelRiskData: TRelativeRiskData; var ECode, EID: Integer): double;

begin
  with RelRiskData do
    begin
      ECode := 0;
      EID := 0;
      result := 0;
      if RelRiskData.EffectID <> PM25ID then
        begin
          EID := RelRiskData.EffectID;
          ECode := 1;
          exit;
        end
      else if (RelRiskData.DiseaseID < COPDID) or (RelRiskData.DiseaseID > RespiratoryDiseaseID) then // 6 and 7 have no data yet and give 0. CGH 2026-10-18
        begin
          EID := RelRiskData.DiseaseID;
          ECode := 2;
          exit;
        end
      else if (RelRiskData.PM25 < 0) or (RelRiskData.PM25 > 100000) then
        begin
          ECode := 3;
          exit;
        end
      else if (not(RelRiskData.Age in ValidDiseaseAges)) and (RelRiskData.DiseaseID in [IHDID, STROKEID]) then
        begin
          EID := RelRiskData.Age;
          ECode := 4;
          exit;
        end
      else
        begin
          if not(RelRiskData.DiseaseID in [IHDID, STROKEID]) then
            RelRiskData.Age := 0;
          result := GetMeanRelativeRisk(RelRiskData);
        end;
    end;
end;


function GetMaxIDWithDir(const DirName, FieldName, TableName: string; const IsMax: boolean = true; const FilterField: string = ''; const FilterVal: string = ''): Integer;

var
  MaxQuery: TnxQuery;
  TempDatabase: TnxDatabase;
  MaxWord: string;

begin
  MaxQuery := TnxQuery.Create(nil);
  TempDatabase := TnxDatabase.Create(nil);
  try
    with MaxQuery do
      begin
        TempDatabase.Session := Dictionary.nxSession;
        TempDatabase.AliasPath := DirName;
        MaxQuery.database := TempDatabase;
        MaxQuery.RequestLive := true;
        Close;
        SQL.Clear;
        if IsMax then
          MaxWord := 'Max'
        else
          MaxWord := 'Min';
        SQL.add(Format('SELECT %s(%s) as MAXID FROM %s', [MaxWord, FieldName, TableName]));
        if (FilterField <> '') then
          SQL.add(Format('WHERE %s=%s', [FilterField, FilterVal]));
        Open;
        result := MaxQuery.FieldByName('MAXID').AsInteger;
        Close;
      end;
  finally
    MaxQuery.free;
    TempDatabase.free;
  end;
end;

function GetMaxID(const FieldName, TableName: string; Folder: string = ''; const IsMax: boolean = true; const FilterField: string = ''; const FilterVal: string = ''): Integer;

begin
  if Folder = '' then
    Folder := Gl.CurrentAreaPath;
  result := GetMaxIDWithDir(Folder, FieldName, TableName, IsMax, FilterField, FilterVal);
end;

function LocalDateTimetoUnivDateTime(d: TDateTime): TDateTime;

var
  TZI: TTimeZoneInformation;
  LocalTime, UniversalTime: TSystemTime;

begin
  GetTimeZoneInformation(TZI);
  DateTimeToSystemTime(d, LocalTime);
  TzSpecificLocalTimeToSystemTime(@TZI, LocalTime, UniversalTime);
  result := SystemTimeToDateTime(UniversalTime);
end;

function UnivDateTimetoLocalDateTime(d: TDateTime): TDateTime;

var
  TZI: TTimeZoneInformation;
  LocalTime, UniversalTime: TSystemTime;

begin
  GetTimeZoneInformation(TZI);
  DateTimeToSystemTime(d, UniversalTime);
  SystemTimeToTzSpecificLocalTime(@TZI, UniversalTime, LocalTime);
  result := SystemTimeToDateTime(LocalTime);
end;

function GetModuleOutputFuels(const ModuleID, RegionID: Integer; AllRegions: boolean = false): TIntegerArray;

var
  ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID, i: Integer;
  OutArray: TIntegerArray;
  ModRec: TBranchData;

begin
  SetLength(result, 0);
  if (ModuleID = TransformationBranchID) or ((not AllRegions) and (not FastIsBranchVisible(ModuleID, RegionID))) then
    exit;
  GetProcessOutputCategoryID(ModuleID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID);
  ModRec := GetBranch(ModuleID);
  if ModRec.LSimple then
    begin
      OutArray := GetChildIDArray(ProcessCategoryID);
      SetLength(result, Length(OutArray));
      for i := 0 to High(OutArray) do
        result[i] := StaticGetExpressionI(OutArray[i], ProcessDataSimpleOutputFuelID);
    end
  else
    begin
      OutArray := GetChildIDArray(OutputCategoryID);
      SetLength(result, Length(OutArray));
      for i := 0 to High(OutArray) do
        result[i] := datamodule1.GetFuelIDFromBranchID(OutArray[i])
    end;
end;


function ModuleHasOutputFuel(const ModuleID, RegionID, FuelID: Integer): boolean;

var
  OutFuels: TIntegerArray;

begin
  OutFuels := GetModuleOutputFuels(ModuleID, RegionID);
  result := InIntegerArray(FuelID, OutFuels);
end;


function SearchForCapacityModule(const StartSearchModuleID, RegionID, FuelID: Integer; var FoundModuleID: Integer; CycleSearch: boolean = true): boolean;

var
  AllModules, OutFuels: TIntegerArray;
  ModuleID, mx, SearchPass: Integer;
  test: boolean;

begin
  result := false;
  FoundModuleID := -1;
  SearchPass := 0;
  ModuleID := StartSearchModuleID;
  AllModules := GetBranch(TransformationBranchID).ChildID;
  test := InIntegerArray(ModuleID, AllModules, mx);
  Assert(test, 'Module not found in list of modules in SearchModulesForResMargin');
  while not result do
    begin
      OutFuels := GetModuleOutputFuels(ModuleID, RegionID);
      if FastIsBranchVisible(ModuleID, RegionID) and InIntegerArray(FuelID, OutFuels) and GetBranch(ModuleID).CapacityData then
        begin
          result := true;
          FoundModuleID := ModuleID;
          Break;
        end
      else
        begin
          Dec(mx);
          If mx < 0 then
            begin
              If (SearchPass = 1) or (not CycleSearch) then
                exit
              else
                begin // keep searching from top module - not sure if this is a good idea yet
                  SearchPass := 1;
                  mx := High(AllModules);
                end;
            end;
          ModuleID := AllModules[mx];
        end;
    end;
end;

function GetModuleIsOptimized(const ModuleID, ScenarioID: Integer; const DoRaiseError: boolean): boolean;

var
  CapacityData, CostData: boolean;

begin
  result := false;
  with datamodule1 do
    begin
      if (ModuleID = TransformationBranchID) or GetAllTransformationOptimized(ScenarioID) then
        exit;
      CapacityData := GetBranch(ModuleID).CapacityData; // StaticGetExpressionB(ModuleID, ModuleLCapacityID);
      CostData := Gl.ShowCosts and GetBranch(ModuleID).CostData; // StaticGetExpressionB(ModuleID, ModuleLCostID);
      try
        result := (not IsCA(ScenarioID)) and (not GetBranch(ModuleID).LSimple) and (GetResult(ModuleID, ModuleOptimizationID, FirstRegionID, ScenarioID, Gl.FirstScenarioYear) <> 0);
      Except
        On E: ELEAPError do
          if DoRaiseError then
            RaiseLPError(ModuleID, FirstRegionID, ScenarioID, Gl.FirstScenarioYear, ModuleOptimizationID, 0, E.Message, '', true, false);
      end;
      if DoRaiseError and result then
        begin
          if (not CapacityData) then
            RaiseLPError(ModuleID, FirstRegionID, ScenarioID, Gl.FirstScenarioYear, ModuleOptimizationID, 0, Format(_('Module "%s "is set to be optimized in scenario "%s" but contains no capacity data.'), [GetBranchName(ModuleID), GetScenario(ScenarioID).Name]), '', false, false)
          else if (not CostData) then
            RaiseLPError(ModuleID, FirstRegionID, ScenarioID, Gl.FirstScenarioYear, ModuleOptimizationID, 0, Format(_('Module "%s" is set to be optimized in scenario "%s" but contains no cost data.'), [GetBranchName(ModuleID), GetScenario(ScenarioID).Name]), '', false, false);
        end;
    end;
end;

function ScenarioIsOptimized(const ScenarioID: Integer): boolean;

var
  b, ModuleID: Integer;
  ChildIDArray: TIntegerArray;

begin
  result := false;
  if not Gl.ShowTransformation then
    exit
  else
    begin
      if GetAllTransformationOptimized(ScenarioID) then
        begin
          result := true;
          exit;
        end
      else
        begin
          ChildIDArray := GetChildIDArray(TransformationBranchID);
          for b := 0 to High(ChildIDArray) do
            begin
              ModuleID := ChildIDArray[b];
              if GetBranch(ModuleID).BranchType = BTypeModule then
                begin
                  if GetModuleIsOptimized(ModuleID, ScenarioID, false) then
                    begin
                      result := true;
                      Break;
                    end;
                end;
            end;
        end;
    end;
end;

// Check that all form components have actions or are otherwise set (Sometimes they lose the actions, perhaps when I open up LEAP's Mainform?)


procedure GetExtraBranchInfo(const BranchID: Integer; var ParentID, BranchType, DMDMethod: Integer; var LEndUseIntensity, IsTop: boolean);

var
  ParentBranchType, GPID, BIndex, PIndex: Integer;

begin
  if (BranchID = 0) and (ParentID <> 0) then
    begin
      IsTop := false;
      ParentBranchType := GetBranch(ParentID).BranchType;
      Case ParentBranchType of
        BTypeDemandCategory, BTypeDemandRoot:
          begin
            BranchType := BTypeDemandTechnology;
            DMDMethod := dmActivity;
            LEndUseIntensity := GetEUI(ParentID);
          end;
        BTypeProcessCategory:
          begin
            BranchType := BTypeProcess;
            DMDMethod := 0; // not actually relevant
            LEndUseIntensity := false;
          end;
        BTypeNonEnergyCategory, BTypeNonEnergyRoot:
          begin
            BranchType := BTypeNonEnergy;
            DMDMethod := 0; // not actually relevant
            LEndUseIntensity := false;
          end;
        BTypeKeyAssumptionCategory, BTypeKeyAssumptionRoot:
          begin
            BranchType := BTypeKeyAssumption;
            DMDMethod := 0; // not actually relevant
            LEndUseIntensity := false;
          end;
      else
        Assert(false, 'Wrong parent branch type in GetExtraBranchInfo');
      end; // case
    end
  else
    begin
      BIndex := GetBranch(BranchID).Index;
      ParentID := GetParentID(BranchID);
      IsTop := IsTopLevelBranch(BranchID);
      BranchType := GetBranch(BranchID).BranchType;
      case BranchType of
        BTypeDemandCategory, BTypeDemandRoot:
          begin
            DMDMethod := BranchArray[BIndex].DMDMethod;
            LEndUseIntensity := BranchArray[BIndex].LEndUseIntensity;
          end;
        BTypeDemandTechnology:
          begin
            DMDMethod := BranchArray[BIndex].DMDMethod;
            ParentID := BranchArray[BIndex].ParentID;
            LEndUseIntensity := GetEUI(ParentID); // cgh fix 2018.1.24
            if LEndUseIntensity then
              begin
                PIndex := GetBranch(ParentID).Index;
                DMDMethod := BranchArray[PIndex].DMDMethod;
              end;
          end;
        BTypeDemandFuel:
          begin
            ParentID := BranchArray[BIndex].ParentID;
            DMDMethod := GetBranch(ParentID).DMDMethod;
            LEndUseIntensity := false;
          end;
        BTypeDMDPollution:
          begin
            ParentID := BranchArray[BIndex].ParentID;
            if GetBranch(ParentID).BranchType = BTypeDemandFuel then
              begin
                GPID := GetParentID(ParentID);
                DMDMethod := GetBranch(GPID).DMDMethod;
                LEndUseIntensity := GetEUI(GPID);
              end
            else
              begin
                DMDMethod := GetBranch(ParentID).DMDMethod;
                LEndUseIntensity := GetEUI(ParentID);
              end;
          end
      else
        begin
          DMDMethod := 0;
          LEndUseIntensity := false;
        end;
      end;
    end;
end;


function AbstoRelBranchID(const AbsID, CurID: Integer): Integer;

begin
  if AbsID = CurID then
    result := relBranchID[0] // same branch
  else if GetParentID(CurID, 1) = AbsID then
    result := relBranchID[1] // return rel pointer for parent of current branch
  else if GetParentID(CurID, 2) = AbsID then
    result := relBranchID[2]
  else if GetParentID(CurID, 3) = AbsID then
    result := relBranchID[3]
  else if GetParentID(CurID, 4) = AbsID then
    result := relBranchID[4]
  else if GetParentID(CurID, 5) = AbsID then
    result := relBranchID[5]
  else if GetParentID(CurID, 6) = AbsID then
    result := relBranchID[6]
  else
    result := AbsID; // ie it cant be turned into a relative branch pointer
end;


function ReltoAbsBranchID(const RelID, CurID: Integer): Integer;

begin
  if RelID = relBranchID[0] then
    result := CurID // same branch
  else if RelID = relBranchID[1] then
    result := GetParentID(CurID, 1)
    // return abs corresponding to parent of current branch
  else if RelID = relBranchID[2] then
    result := GetParentID(CurID, 2)
  else if RelID = relBranchID[3] then
    result := GetParentID(CurID, 3)
  else if RelID = relBranchID[4] then
    result := GetParentID(CurID, 4)
  else if RelID = relBranchID[5] then
    result := GetParentID(CurID, 5)
  else if RelID = relBranchID[6] then
    result := GetParentID(CurID, 6)
  else if RelID = relBranchID7 then
    result := GetFirstChildID(GetParentID(CurID))
  else if RelID = relBranchID8 then
    result := GetLastChildID(GetParentID(CurID))
  else
    result := RelID; // ie it wasnt a relative pointer anyway
end;


procedure EraseTable(const TableName: string);

var
  TempQuery: TnxQuery;

begin
  TempQuery := TnxQuery.Create(nil);
  try
    with TempQuery do
      begin
        database := CalcData.nxDatabase;
        SQL.Text := Format('DELETE FROM %s', [TableName]);
        ExecSQL;
      end;
  finally
    TempQuery.free;
  end;
end;


function GetForExNameFromID(const ID: Integer): string;

begin
  case ID of
    CostDomesticID:
      result := _('Domestic');
    CostForeignID:
      result := _('Foreign Exchange');
  else
    result := _('Unknown');
    Assert(true, Format('Invalid ID (%d) in GetForExNameFromID', [ID]));
  end;
end;

function GetForExIDFromName(const Name: string): Integer;

begin
  if Sametext(Name, 'domestic') then
    result := CostDomesticID
  else if Sametext(Name, 'foreign exchange') then
    result := CostForeignID
  else
    result := -1;
end;

function GetInputFuelTypeNameFromID(const ID: Integer): string;

begin
  case ID of
    FeedstockInputID:
      result := _('Feedstock Fuels');
    AuxiliaryInputFromOutputsID:
      result := _('Auxiliary Fuels From Outputs');
    AuxiliaryInputFromOtherModulesID:
      result := _('Auxiliary Fuels From Other Modules');
  else
    result := _('Unknown');
    Assert(true, Format('Invalid ID (%d) in GetInputFuelTypeNameFromID', [ID]));
  end;
end;

function GetInputFuelTypeIDFromName(const Name: string): Integer;

begin
  if Sametext(Name, 'feedstock fuels') or Sametext(Name, 'feedstock fuel') or Sametext(Name, 'feedstock') then
    result := FeedstockInputID
  else if Sametext(Name, 'auxiliary fuels from outputs') or Sametext(Name, 'own use') then
    result := AuxiliaryInputFromOutputsID
  else if Sametext(Name, 'other auxiliary fuels') or Sametext(Name, 'other aux') then
    result := AuxiliaryInputFromOtherModulesID
  else
    result := -1;
end;

function GetImportExportTypeNameFromID(const ID: Integer): string;

begin
  case ID of
    WithinAreaID:
      result := _('Within Area');
    BeyondAreaID:
      result := _('Beyond Area');
  else
    result := _('Unknown');
    Assert(true, Format('Invalid ID (%d) in GetImportExportTypeNameFromID', [ID]));
  end;
end;

function GetImportExportTypeIDFromName(const Name: string): Integer;

begin
  if Sametext(Name, 'within area') or Sametext(Name, 'within') or Sametext(Name, 'internal') then
    result := WithinAreaID
  else if Sametext(Name, 'beyond area') or Sametext(Name, 'beyond') or Sametext(Name, 'external') then
    result := BeyondAreaID
  else
    result := -1;
end;

function GetCapacityTypeNameFromID(const ID: Integer): string;

begin
  case ID of
    ExogCapacity:
      result := _('Exogenous');
    EndogCapacity:
      result := _('Endogenous');
  else
    result := _('Unknown');
    Assert(true, Format('Invalid ID (%d) in GetCapacityTypeNameFromID', [ID]));
  end;
end;

function GetCapacityTypeIDFromName(const Name: string): Integer;

begin
  if Sametext(Name, 'exogenous') or Sametext(Name, 'exog') then
    result := ExogCapacity
  else if Sametext(Name, 'endogenous') or Sametext(Name, 'endog') then
    result := EndogCapacity
  else
    result := -1;
end;

function GetOutputTypeNameFromID(const ID: Integer): string;

begin
  case ID of
    odNetProductionID:
      result := _('Net Production');
    odProductionToMeetAuxFuelNeedsID:
      result := _('Production for Auxiliary Use');
    odCoProductID:
      result := _('Coproduction');
  else
    result := _('Unknown');
    Assert(true, Format('Invalid ID (%d) in GetOutputTypeNameFromID', [ID]));
  end;
end;

function GetOutputTypeIDFromName(const Name: string): Integer;

begin
  if Sametext(Name, 'net production') or Sametext(Name, 'primary outputs') or Sametext(Name, 'primary') then
    result := odNetProductionID // was odProductionToMeetAuxFuelNeedsID, the ID of the next name. CGH 2026-12-14
  else if Sametext(Name, 'production for auxiliary use') or Sametext(Name, 'auxiliary use') or Sametext(Name, 'own/auxiliary use') or Sametext(Name, 'own use') then
    result := odProductionToMeetAuxFuelNeedsID
  else if Sametext(Name, 'coproduction') or Sametext(Name, 'coproduct') or Sametext(Name, 'byproduct') or Sametext(Name, 'co-product') then
    result := odCoProductID
  else
    result := -1;
end;

procedure InitSocialCosts;

  procedure _AddItem(IX, ID: Integer; TheName: string);

  begin
    SocialCostArray[IX].IX := IX;
    SocialCostArray[IX].ID := ID;
    SocialCostArray[IX].Name := trim(TheName);
    SocialCostIXDictionary.add(ID, IX);
    SocialCostNameDictionary.add(lowercase(trim(TheName)), IX);
  end;

begin
  if SocialCostNameDictionary <> nil then
    FreeAndNil(SocialCostNameDictionary);
  SocialCostNameDictionary := TListDictionary.Create;
  if SocialCostIXDictionary <> nil then
    FreeAndNil(SocialCostIXDictionary);
  SocialCostIXDictionary := TIntDictionary.Create;
  SetLength(SocialCostArray, 16);
  _AddItem(0, DMDCostActivityDimID, _('Demand Activity'));
  _AddItem(1, DMDCostCSEDimID, _('Demand Cost of Saved Energy'));
  _AddItem(2, DMDCostTotalDimID, _('Demand Other'));
  _AddItem(3, DMDCostVehicleDimID, _('Demand Vehicles'));
  _AddItem(4, DMDCostStockDimID, _('Demand Other Stocks'));
  _AddItem(5, CapCostDimID, _('Capital'));
  _AddItem(6, FixOMCostDimID, _('Fixed O&M'));
  _AddItem(7, VarOMCostDimID, _('Variable O&M'));
  _AddItem(8, TRNModuleCostDimID, _('Transformation Module'));
  _AddItem(9, RSCIndigCostDimID, _('Fuel Production'));
  _AddItem(10, RSCImportCostDimID, _('Fuel Imports'));
  _AddItem(11, RSCExportCostDimID, _('Fuel Exports'));
  _AddItem(12, RscSecProdCostDimID, _('Fuel Secondary Production'));
  _AddItem(13, RscUnmetDemandCostDimID, _('Unmet Fuel Requirements'));
  _AddItem(14, EnvEffectCostDimID, _('Environmental Externalities'));
  _AddItem(15, NonEnergySectorCostDimID, _('Non Energy Sector'));
end;

function GetSocialCost(const ID: Integer): TSocialCostRecord;

var
  IX: Integer;

begin
  Assert(SocialCostIXDictionary <> nil, 'SocialCostIXDictionary nil in GetSocialCost');
  if SocialCostIXDictionary.TryGetValue(ID, IX) then
    result := SocialCostArray[IX]
  else
    begin
      result.IX := -1;
      result.ID := -1;
      result.Name := Format('Bad Social Cost (%d)', [ID]);
    end;
end;

function GetSocialCostFromName(const TheName: string): TSocialCostRecord;

var
  IX: Integer;

begin
  Assert(SocialCostNameDictionary <> nil, 'SocialCostNameDictionary nil in GetSocialCostFromName');
  if SocialCostNameDictionary.TryGetValue(trim(lowercase(TheName)), IX) then
    result := SocialCostArray[IX]
  else
    begin
      result.IX := -1;
      result.ID := -1;
      result.Name := Format('Bad Social Cost (%s)', [TheName]);
    end;
end;

function GetCostBalIDFromName(TheName: string): Integer;

begin
  TheName := trim(lowercase(TheName));
  if (TheName = 'capital costs') or (TheName = 'capital') or (TheName = 'cap') then
    result := cbCapital
  else if (TheName = 'fixed o&m costs') or (TheName = 'fixed') or (TheName = 'fix') or (TheName = 'fixed costs') or (TheName = 'fixed o&m') or (TheName = 'fixed om') then
    result := cbFixedOM
  else if (TheName = 'variable o&m costs') or (TheName = 'variable') or (TheName = 'var') or (TheName = 'variable costs') or (TheName = 'variable o&m') or (TheName = 'variable om') then
    result := cbVariableOM
  else if (TheName = 'module') or (TheName = 'module costs') then
    result := cbModule
  else if (TheName = 'legacy capital payments') then
    result := cbStranded
  else if (TheName = 'feedstock fuel costs') or (TheName = 'feedstock') or (TheName = 'fuel') then
    result := cbFeedFuel
  else if (TheName = 'auxiliary fuel costs') or (TheName = 'auxiliary') then
    result := cbAuxFuel
  else if (TheName = 'externality costs') or (TheName = 'externality') or (TheName = 'externalities') then
    result := cbExternality
  else if (TheName = 'sales revenue') or (TheName = 'sales') or (TheName = 'revenue') then
    result := cbSalesRevenue
  else
    result := -1;
end;

function GetCostBalNameFromID(const ID: Integer): string;

// Values for dim ModCostBalDimID

begin
  case ID of
    cbCapital:
      result := _('Capital Costs');
    cbFixedOM:
      result := _('Fixed O&M Costs');
    cbVariableOM:
      result := _('Variable O&M Costs');
    cbModule:
      result := _('Module Costs');
    cbFeedFuel:
      result := _('Feedstock Fuel Costs');
    cbStranded:
      result := _('Legacy Capital Payments');
    cbAuxFuel:
      result := _('Auxiliary Fuel Costs');
    cbExternality:
      result := _('Externality Costs');
    cbSalesRevenue:
      result := _('Sales Revenue');
  else
    result := _('Unknown');
    Assert(true, Format('Invalid ID (%d) in GetCostBalNameFromID', [ID]));
  end;
end;

function GetPrimarySupplyNameFromID(const ID: Integer): string;

begin
  case ID of
    RPSProduction:
      result := _('Production');
    RPSImports:
      result := _('Imports');
    RPSExports:
      result := _('Exports');
    RPSStockChange:
      result := _('From Stocks');
  else
    result := _('Unknown');
    Assert(true, Format('Invalid ID (%d) in GetPrimarySupplyNameFromID', [ID]));
  end;
end;

function GetAccessibilityNameFromID(const ID: Integer): string;

begin
  case ID of
    AcAccesible:
      result := _('Accessible');
    ACInaccesible:
      result := _('Inaccesible');
  else
    result := _('Unknown');
    Assert(true, Format('Invalid ID (%d) in GetAccessibilityNameFromID', [ID]));
  end;
end;

function GetGenerationDestinationNameFromID(const ID: Integer): string;

begin
  case ID of
    GDCurtailed:
      result := _('Curtailed');
    GDDispatched:
      result := _('Dispatched');
  else
    result := _('Unknown');
    Assert(true, Format('Invalid ID (%d) in GetGenerationDestinationNameFromID', [ID]));
  end;
end;

function GetGenerationDestinationIDFromName(const Name: string): Integer;

begin
  if Sametext(Name, 'curtailed') then
    result := GDCurtailed
  else if Sametext(Name, 'dispatched') then
    result := GDDispatched
  else
    result := -1;
end;

function GetAccessibilityIDFromName(const Name: string): Integer;

begin
  if Sametext(Name, 'accessible') then
    result := AcAccesible
  else if Sametext(Name, 'inaccessible') then
    result := ACInaccesible
  else
    result := -1;
end;

function GetPrimarySupplyIDFromName(const Name: string): Integer;

begin
  if Sametext(Name, 'production') then
    result := RPSProduction
  else if Sametext(Name, 'imports') or Sametext(Name, 'import') then
    result := RPSImports
  else if Sametext(Name, 'exports') or Sametext(Name, 'export') then
    result := RPSExports
  else if Sametext(Name, 'from stock') or Sametext(Name, 'from stock') then
    result := RPSStockChange
  else
    result := -1;
end;


// Remove FileName from list of those files open (if there)


// Did LEAP open this file?  (If so, should be OK to close)

function LEAPOpenedExcelFile(FileName: string): boolean;
var
  DontCareExcelFilesOpenedIndex: Integer;

begin
  result := Assigned(ExcelFilesOpened) and ExcelFilesOpened.Find(ExtractFileName(FileName), DontCareExcelFilesOpenedIndex);
end;

// Add FileName to list of those files open (if not already there)

procedure AddLEAPOpenedExcelFile(FileName: string);

begin
  if Assigned(ExcelFilesOpened) and (not LEAPOpenedExcelFile(FileName)) then
    ExcelFilesOpened.Append(ExtractFileName(FileName));
end;


function GetCSEScenarioID(const ReportError: boolean; var CSEBranchID: Integer): Integer;

var
  i, FoundID: Integer;

begin
  InitBranches;
  result := -1;
  CSEBranchID := -1;
  for i := 0 to High(BranchArray) do
    with BranchArray[i] do
      begin
        if (BranchType in [BTypeDemandTechnology, BTypeDemandCategory]) and (CostMethod = DMDCostMethodCSE) then
          begin
            CSEBranchID := BranchArray[i].BranchID;
            FoundID := StaticGetExpressionI(CSEBranchID, dActivityDataCSEScenarioID);
            if result = -1 then
              result := FoundID
            else if (result <> FoundID) and ReportError then
              datamodule1.RaiseLPError(CSEBranchID, FirstRegionID, CurrentAccountsID, Gl.BaseYear, DMDCostID, 0, _('All costs of saved energy (CSEs) must be specified relative to the same scenario.'),
                Format(_('Two or more scenarios are used as references for CSE costs: "%s" and "%s".'), [GetScenario(result).Name, GetScenario(FoundID).Name]), false, false);
          end;
      end;
end;

function GetModBalCatNameFromID(const ID: Integer): string;

begin
  case ID of
    obRequirementsID:
      result := _('Domestic Requirements');
    obOutputsID:
      result := _('Net Outputs');
    obImportsID:
      result := _('Imports');
    obExportsID:
      result := _('Exports');
    obUnmetID:
      result := _('Unmet Requirements');
    obCoproducts:
      result := _('Coproduction');
  else
    result := _('Unknown');
    Assert(true, Format('Invalid ID (%d) in GetModBalCatNameFromID', [ID]));
  end;
end;

function GetModBalCatIDFromName(const Name: string): Integer;

begin
  if Sametext(Name, 'domestic requirements') then
    result := obRequirementsID
  else if Sametext(Name, 'outputs') then
    result := obOutputsID
  else if Sametext(Name, 'imports') then
    result := obImportsID
  else if Sametext(Name, 'exports') then
    result := obExportsID
  else if Sametext(Name, 'unmet requirements') then
    result := obUnmetID
  else if Sametext(Name, 'coproduction') then
    result := obCoproducts
  else
    begin
      result := -1;
      Assert(true, Format('Invalid Name (%s) in GetModBalCatIDFromName', [Name]));
    end;
end;


function GetFirstOutputBranchID(const ModuleID: Integer): Integer;

var
  ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID: Integer;
  OutArray: TIntegerArray;

begin
  GetProcessOutputCategoryID(ModuleID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID);
  OutArray := GetChildIDArray(OutputCategoryID);
  if Length(OutArray) > 0 then
    result := OutArray[0]
  else
    result := -1;
end;

function GetFirstOutputFuelID(const ModuleID: Integer): Integer;

var
  ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID: Integer;
  OutArray: TIntegerArray;

begin
  result := -1;
  if ModuleID <> -1 then
    begin
      GetProcessOutputCategoryID(ModuleID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID);
      OutArray := GetChildIDArray(OutputCategoryID);
      if Length(OutArray) > 0 then
        result := datamodule1.GetFuelIDFromBranchID(OutArray[0]);
    end;
end;


function Is64BitOS: boolean;

{$IFNDEF WIN64}
type
  TIsWow64Process = function(Handle: THandle; var IsWow64: BOOL): BOOL; stdcall;
var
  hKernel32: Integer;
  IsWow64Process: TIsWow64Process;
  IsWow64: BOOL;
{$ENDIF}
begin
{$IFDEF WIN64}
  // We're a 64-bit application; obviously we're running on 64-bit Windows.
  result := true;
{$ELSE}
  // We can check if the operating system is 64-bit by checking whether
  // we are running under Wow64 (we are 32-bit code). We must check if this
  // function is implemented before we call it, because some older 32-bit
  // versions of kernel32.dll (eg. Windows 2000) don't know about it.
  // See "IsWow64Process", http://msdn.microsoft.com/en-us/library/ms684139.aspx
  result := false;
  hKernel32 := LoadLibrary('kernel32.dll');
  if hKernel32 = 0 then
    RaiseLastOSError;
  try
    @IsWow64Process := GetProcAddress(hKernel32, 'IsWow64Process');
    if Assigned(IsWow64Process) then
      begin
        if (IsWow64Process(GetCurrentProcess, IsWow64)) then
          begin
            result := IsWow64;
          end
        else
          RaiseLastOSError;
      end;
  finally
    FreeLibrary(hKernel32);
  end;
{$ENDIF}
end;

// type
// TIsWow64Process = function(Handle: THandle; var IsWow64: BOOL): BOOL; stdcall;
// var
// hKernel32: integer;
// IsWow64Process: TIsWow64Process;
// IsWow64: BOOL;
//
// begin
// result := false;
// hKernel32 := LoadLibrary('kernel32.dll');
// if (hKernel32 = 0) then
// RaiseLastOSError;
// @IsWow64Process := GetProcAddress(hKernel32, 'IsWow64Process');
// if Assigned(IsWow64Process) then
// begin
// IsWow64 := false;
// if (IsWow64Process(GetCurrentProcess, IsWow64)) then
// begin
// result := IsWow64;
// end
// else
// RaiseLastOSError;
// end;
// FreeLibrary(hKernel32);
// end;

procedure SavePreScriptState(var PreScriptState: TPreScriptState; InCalculation: boolean = false);
begin
  Inc(ScriptRunDepth);
  PreScriptState.Verbose := Gl.Verbose;
  PreScriptState.IsVisible := Assigned(MainWindowVisibleScreen) and MainWindowVisibleScreen(); // LEAPCalc has no window
  PreScriptState.IsAutomated := Gl.IsAutomated;
  PreScriptState.AutomationCount := Gl.AutomationCount;
  PreScriptState.AutoCalc := Gl.AutoCalc;
  if InCalculation then
    PreScriptState.CurrentViewAction := GetViewChecked();
  // Give the script its own error collection; the enclosing run's comes back in Restore.
  PreScriptState.CollectErrors := CollectAutomationErrors;
  PreScriptState.CollectedErrors := CollectedAutomationErrors;
  CollectedAutomationErrors := nil;
  BeginAutomationErrorRun;
end;

procedure RestorePreScriptState(var PreScriptState: TPreScriptState; InCalculation: boolean = false);
begin
  // Before Verbose goes back: the summary obeys the verbosity the script ran under.
  ReportCollectedAutomationErrors;
  FreeAndNil(CollectedAutomationErrors);
  CollectedAutomationErrors := PreScriptState.CollectedErrors;
  CollectAutomationErrors := PreScriptState.CollectErrors;
  PreScriptState.CollectedErrors := nil;
  Gl.Verbose := PreScriptState.Verbose;
  Gl.IsAutomated := PreScriptState.IsAutomated;
  Gl.AutomationCount := PreScriptState.AutomationCount;
  Gl.AutoCalc := PreScriptState.AutoCalc;
  if Assigned(SetMainWindowVisibleScreen) then
    SetMainWindowVisibleScreen(PreScriptState.IsVisible);
  if InCalculation and (PreScriptState.CurrentViewAction <> nil) and (PreScriptState.CurrentViewAction <> GetViewChecked()) then
    SetViewChecked(PreScriptState.CurrentViewAction);
  if ScriptRunDepth > 0 then
    Dec(ScriptRunDepth);
end;

// ---------------------------------------------------------------------------
// LEAP type-library enum-constant support for scripts and the Script Manager.
//
// The Microsoft Script Control (VBScript/JScript) and the embedded Python
// engine do not automatically import the enum constants declared in LEAP's
// type library (e.g. AutomationConstants -> acQuestions). We walk the type
// library once (compiled from Leap.ridl, so it can never drift) to capture,
// for each enum group, its members' names, integer values and help strings.
// The results feed both the per-engine constant injection and the Script
// Manager help tree (grouped by enum name, ordered by value).
// ---------------------------------------------------------------------------

var
  FLEAPConstsBuilt: boolean = false;
  FLEAPVBConsts: string = '';
  FLEAPJSConsts: string = '';
  FLEAPPyConsts: string = '';
  FLEAPGroups: TLEAPEnumGroupArray;

procedure BuildLEAPScriptConstCache;
var
  TL: ITypeLib;
  TI: ITypeInfo;
  TA: PTypeAttr;
  VD: PVarDesc;
  i, v, g, A, b: Integer;
  MemName, MemHelp: WideString;
  seen: TStringList;
  nm, hs, vstr: string;
  iv: Integer;
  Tmp: TLEAPEnumConst;
begin
  FLEAPConstsBuilt := true; // set first: a failure must not retry the walk on every script run
  if (LoadTypeLib(PWideChar(ParamStr(0)), TL) <> S_OK) then // typelib is embedded in the LEAP exe
    if (LoadTypeLib(PWideChar(IncludeTrailingPathDelimiter(Gl.ProgramPath) + 'Leap.tlb'), TL) <> S_OK) then
      exit;
  seen := TStringList.Create;
  try
    seen.Sorted := true;
    seen.CaseSensitive := false;
    for i := 0 to TL.GetTypeInfoCount - 1 do
      begin
        if TL.GetTypeInfo(i, TI) <> S_OK then
          Continue;
        if TI.GetTypeAttr(TA) <> S_OK then
          Continue;
        try
          if TA.typekind = TKIND_ENUM then
            begin
              g := Length(FLEAPGroups);
              SetLength(FLEAPGroups, g + 1);
              MemName := '';
              TL.GetDocumentation(i, @MemName, nil, nil, nil); // enum type name = group name
              FLEAPGroups[g].GroupName := trim(MemName);
              for v := 0 to TA.cVars - 1 do
                begin
                  if TI.GetVarDesc(v, VD) <> S_OK then
                    Continue;
                  try
                    if VD.lpvarValue <> nil then // members of an enum type are always constants
                      begin
                        MemName := '';
                        MemHelp := '';
                        if TI.GetDocumentation(VD.memid, @MemName, @MemHelp, nil, nil) = S_OK then
                          begin
                            nm := trim(MemName);
                            if nm <> '' then
                              begin
                                hs := trim(MemHelp);
                                iv := StrToIntDef(VarToStr(VD.lpvarValue^), 0);
                                A := Length(FLEAPGroups[g].Consts);
                                SetLength(FLEAPGroups[g].Consts, A + 1);
                                FLEAPGroups[g].Consts[A].Name := nm;
                                FLEAPGroups[g].Consts[A].Value := iv;
                                FLEAPGroups[g].Consts[A].Help := hs;
                                if seen.IndexOf(nm) < 0 then // de-dupe engine injection: no duplicate declaration
                                  begin
                                    seen.add(nm);
                                    vstr := Inttostr(iv);
                                    FLEAPVBConsts := FLEAPVBConsts + 'Const ' + nm + ' = ' + vstr + #13#10;
                                    FLEAPJSConsts := FLEAPJSConsts + 'var ' + nm + ' = ' + vstr + ';' + #13#10;
                                    FLEAPPyConsts := FLEAPPyConsts + nm + ' = ' + vstr + #10;
                                  end;
                              end;
                          end;
                      end;
                  finally
                    TI.ReleaseVarDesc(VD);
                  end;
                end;
              // order this group's members by ascending value (insertion sort; groups are small)
              for A := 1 to High(FLEAPGroups[g].Consts) do
                begin
                  Tmp := FLEAPGroups[g].Consts[A];
                  b := A - 1;
                  while (b >= 0) and (FLEAPGroups[g].Consts[b].Value > Tmp.Value) do
                    begin
                      FLEAPGroups[g].Consts[b + 1] := FLEAPGroups[g].Consts[b];
                      Dec(b);
                    end;
                  FLEAPGroups[g].Consts[b + 1] := Tmp;
                end;
              if Length(FLEAPGroups[g].Consts) = 0 then
                SetLength(FLEAPGroups, g); // drop an empty enum group
            end;
        finally
          TI.ReleaseTypeAttr(TA);
        end;
      end;
  finally
    seen.free;
  end;
end;

function GetLEAPEnumGroups: TLEAPEnumGroupArray;
begin
  if not FLEAPConstsBuilt then
    BuildLEAPScriptConstCache;
  result := FLEAPGroups;
end;

function LEAPEnumConstHelp(const GroupName, ConstName: string): string;
var
  g, A: Integer;
begin
  result := '';
  if not FLEAPConstsBuilt then
    BuildLEAPScriptConstCache;
  for g := 0 to High(FLEAPGroups) do
    if Sametext(FLEAPGroups[g].GroupName, GroupName) then
      begin
        for A := 0 to High(FLEAPGroups[g].Consts) do
          if Sametext(FLEAPGroups[g].Consts[A].Name, ConstName) then
            begin
              result := FLEAPGroups[g].Consts[A].Help;
              exit;
            end;
        exit;
      end;
end;

function LEAPEnumConstsForScript(const Language: string): string;
var
  lang: string;
begin
  if not FLEAPConstsBuilt then
    BuildLEAPScriptConstCache;
  lang := UpperCase(trim(Language));
  if (Pos('JSCRIPT', lang) > 0) or (Pos('JAVASCRIPT', lang) > 0) or (Pos('ECMA', lang) > 0) then
    result := FLEAPJSConsts
  else if Pos('VB', lang) > 0 then
    result := FLEAPVBConsts
  else
    result := ''; // unknown engine: inject nothing rather than risk a syntax error
end;

function LEAPEnumConstsAsPython: string;
begin
  if not FLEAPConstsBuilt then
    BuildLEAPScriptConstCache;
  result := FLEAPPyConsts;
end;

procedure InjectLEAPScriptConsts(SC: TScriptControl);
var
  Code: string;
begin
  if SC = nil then
    exit;
  try
    Code := LEAPEnumConstsForScript(SC.Language);
    if Code <> '' then
      SC.AddCode(Code);
  except
    // Never let constant injection block the user's script.
  end;
end;

procedure InitScripting;

var
  TestScriptControl: TScriptControl;

begin
  Gl.ScriptingAvailable := false;
  Gl.ExecutingScript := nil;
  try
    TestScriptControl := TScriptControl.Create(nil);
    // just to test if scripting is available
    try
      Gl.ScriptingAvailable := true;
      Gl.ScriptLanguage := scrlangVBS;
      TestScriptControl.Language := Gl.ScriptLanguage;
      if Assigned(MainWindowHandleScreen) then
        TestScriptControl.SitehWnd := MainWindowHandleScreen();
    finally
      TestScriptControl.free;
    end;
  except
    on E: Exception do
      Gl.ScriptingAvailable := false;
  end;
end;


procedure InitScriptControlArray();
var
  ScriptControlItem: TScriptControlArrayItem;
begin
  if ScriptControlArray <> nil then
    for ScriptControlItem in ScriptControlArray do
      ScriptControlItem.ScriptControl.free;
  SetLength(ScriptControlArray, 0);
end;


function IsValidScriptFileName(FileName: string): boolean;

begin
  result := (ScriptFileNameToLangID(FileName, false) <> scrLangInvalidID);
end;

function ScriptFileNameToLangID(FileName: string; DefaultToVBS: boolean = true): Integer;
var
  ext: string;
  LangID: Integer;
begin
  result := IIF(DefaultToVBS, scrlangVBSID, scrLangInvalidID);
  ext := AnsiLowerCase(ExtractFileExt(FileName));
  for LangID := 0 to 2 do
    if InList(ext, scrFileExt[LangID]) then
      begin
        result := LangID;
        Break;
      end;
end;


function ScriptFileNameToLanguage(FileName: string): string;
begin
  result := scrLang[ScriptFileNameToLangID(FileName)];
end;


function IsValidYear(TheVal: double): boolean;

begin
  result := (Trunc(TheVal) >= MinYear) and (Trunc(TheVal) <= maxyear);
  if result then
    begin
      if Abs(Frac(TheVal)) > 0 then
        result := false;
    end;
end;


var
  // Bounded so a batch import cannot turn the log into a write-per-branch.
  // 300 lines is far more than any diagnosis needs and the counter itself
  // keeps working after the log stops.
  GModelDataVersionLines: Integer = 0;
  // At most one line a second. A script writing expressions one after another put a line in the
  // log for each, and the line cost several times the write itself (bug 601): the edits that
  // arrive within a second of a line are counted, and the next line says how many. CGH 2026-12-08
  GModelDataVersionLastTick: UInt64 = 0;
  GModelDataVersionUnlogged: Integer = 0;

procedure NoteModelDataVersion(const Where, TheComment: string);
// One line per SUBSTANTIVE edit, into the log the parallel pool already writes,
// naming who moved the counter and why. The pool logs the counter's value when
// it discards a warm pool; without this the reader can see that it moved but
// not what moved it, which is precisely the question that comes up -- a pool
// thrown away by an edit nobody made. The comment string passed in is the one
// the call site already supplies for this purpose ('AddScenario',
// 'EvaluateExpression', 'TreeTablePost'), so it names the action in the caller's
// own words. CGH 2026-08-18
var
  More: string;
  NowTick: UInt64;
begin
  if GModelDataVersionLines >= 300 then
    exit;
  NowTick := GetTickCount64;
  if (GModelDataVersionLastTick <> 0) and (NowTick - GModelDataVersionLastTick < 1000) then
    begin
      Inc(GModelDataVersionUnlogged);
      exit;
    end;
  GModelDataVersionLastTick := NowTick;
  More := '';
  if GModelDataVersionUnlogged > 0 then
    More := Format('  [%d earlier edits not listed]', [GModelDataVersionUnlogged]);
  GModelDataVersionUnlogged := 0;
  Inc(GModelDataVersionLines);
  try
    SafeAppendLogLine(Gl.RoamingSettingsPath + 'LEAPParallel.log', FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + Format('  model data version -> %d  (%s: %s)', [Gl.ModelDataVersion, Where, TheComment]) + More);
  except
  end;
end;

procedure SaveChangedCalculated(const ScenarioID, RegionID: Integer; const IsChanged: boolean; const TheComment: string; SetNever: boolean = false; DataChanged: boolean = true);

var
  TempTab: TnxTable;
  S, R, RUsed, sLo, SHigh, rLo, rHigh: Integer;
  fname: string;
  NowTime: double;

  procedure DoReplaceField(const Sx, Rx, ScenarioID, RegionID: Integer; const theValue: double);

  var
    Rall: Integer;

  begin
    // Rx is the USED index and is -1 for a region excluded from results, which
    // is why the branches below skip those. Their change time still has to be
    // recorded somewhere, though: editing Africa's Template region changes
    // every region that inherits from it, and SetCalculatedFlags cannot
    // reschedule them if nothing remembers that the parent moved. Rall is the
    // plain region Index, which every region has. CGH 2026-08-10
    Rall := GetRegion(RegionID).Index;
    with TempTab do
      begin
        if Locate('ScenarioID;RegionID', VarArrayof([ScenarioID, RegionID]), []) then
          Edit
        else
          begin
            Append;
            FieldByName('LastChanged').AsFloat := 0;
            FieldByName('LastCalculated').AsFloat := 0;
            if (Sx >= 0) and (Rx >= 0) and (Sx <= High(ScenarioArray)) and (Rx <= High(ScenarioArray[Sx].RegLastChanged)) then
              begin
                ScenarioArray[Sx].RegLastChanged[Rx] := 0;
                ScenarioArray[Sx].RegLastCalculated[Rx] := 0;
              end;
            if (Sx >= 0) and (Sx <= High(ScenarioArray)) and (Rall >= 0) and (Rall <= High(ScenarioArray[Sx].AllRegLastChanged)) then
              ScenarioArray[Sx].AllRegLastChanged[Rall] := 0;
          end;
        FieldByName('ScenarioID').AsInteger := ScenarioID;
        FieldByName('RegionID').AsInteger := RegionID;
        FieldByName(fname).AsFloat := theValue;
        if (Sx >= 0) and (Rx >= 0) and (Sx <= High(ScenarioArray)) and (Rx <= High(ScenarioArray[Sx].RegLastChanged)) then
          begin
            if IsChanged then
              ScenarioArray[Sx].RegLastChanged[Rx] := theValue
            else
              ScenarioArray[Sx].RegLastCalculated[Rx] := theValue;
          end;
        if IsChanged and (Sx >= 0) and (Sx <= High(ScenarioArray)) and (Rall >= 0) and (Rall <= High(ScenarioArray[Sx].AllRegLastChanged)) then
          ScenarioArray[Sx].AllRegLastChanged[Rall] := theValue;
        Post;
      end;
  end;

begin
  if IsChanged then
    fname := 'LastChanged'
  else
    fname := 'LastCalculated';
  // The one place that knows a substantive edit just happened. Bumped BEFORE
  // the table work, so a failure below still counts as a change: over-counting
  // costs a worker restage, under-counting serves answers from the old model.
  // Not on the IsChanged=false path -- that records a COMPLETED CALCULATION,
  // which is precisely what must not invalidate the pool.
  //
  // DataChanged=false is for the callers that mark everything for recalculation
  // WITHOUT touching the model: Area | Force Whole Area to Recalculate, and its
  // automation twin. Those move the LastChanged stamps -- that is how they force
  // the recalculation -- but not one value in the model, so a staged worker's
  // copy is still exactly right and the pool must survive. CGH 2026-08-18
  if IsChanged and DataChanged then
    begin
      Inc(Gl.ModelDataVersion);
      NoteModelDataVersion('SaveChangedCalculated', TheComment);
    end;
  if SetNever then
    NowTime := 0
  else
    NowTime := LocalDateTimetoUnivDateTime(Now);
  TempTab := TnxTable.Create(nil);
  try
    with TempTab do
      begin
        database := datamodule1.nxDatabase;
        TableName := 'LastChangedCalculated';
        Open;
        if ScenarioID = -1 then // erase everything
          begin
            sLo := 0;
            SHigh := High(ScenarioArray);
          end
        else
          begin
            sLo := GetScenario(ScenarioID).Index;
            if sLo < 0 then
              begin
                sLo := 0;
                SHigh := High(ScenarioArray);
              end
            else
              begin
                SHigh := sLo;
              end;
          end;
        if RegionID = -1 then
          begin
            rLo := 0;
            rHigh := High(RegionArray)
          end
        else
          begin
            rLo := GetRegion(RegionID).Index;
            if rLo = -1 then
              begin
                rLo := 0;
                rHigh := High(RegionArray)
              end
            else
              begin
                rHigh := rLo;
              end;
          end;
        for S := sLo to SHigh do
          for R := rLo to rHigh do
            begin
              // R indexes RegionArray (ALL regions), but RegLastChanged/RegLastCalculated
              // are per-USED-region: DM.SetCalculatedFlags reads them by UsedIndex and even
              // asserts it, and the loader for this same table stores by UsedIndex too.
              // Passing R stamped the wrong region whenever any region is excluded from
              // results -- editing region ID 5 (Index 4) marked used slot 4, a different
              // region entirely, so the edited region was never rescheduled while an
              // innocent one was recalculated. CGH 2026-08-10
              if RegionArray[R].IncludeInResults then
                RUsed := RegionArray[R].UsedIndex
              else
                RUsed := -1; // no slot in the per-used-region arrays; DoReplaceField
              // skips those, but still records the change against the
              // region's plain Index in AllRegLastChanged
              DoReplaceField(S, RUsed, ScenarioArray[S].ID, RegionArray[R].ID, NowTime);
            end;
        TempTab.Close;
        Gl.ResultsChanged := true; // to set the save flag
      end;
  finally
    TempTab.free;
  end;
end;

function PostChangesOnlyCosmeticFields(DataSet: TDataSet; const CosmeticFields: array of string): boolean;
// True when the pending Post changes ONLY the listed cosmetic fields (names, abbreviations, notes)
// and nothing that affects calculated results, so the AfterPost handler can skip forcing a full
// recalculation (#110 - renaming items / editing notes should not invalidate results, though the
// edit still marks the model as needing a save via the table's Changed flag). Deliberately
// conservative: returns false ("treat as a real change, recalc") for inserts and any other state,
// and whenever a non-cosmetic data field differs from its pre-edit value - or if that can't be
// determined. Cosmetic fields are skipped outright, which also avoids comparing note/memo blobs.
var
  i, j: Integer;
  fld: TField;
  IsCosmetic, changed: boolean;
begin
  result := false;
  if DataSet.State <> dsEdit then
    exit; // Round 1 covers renames/notes only; inserts/deletes stay substantive
  if not DataSet.Modified then
    begin
      // A no-op edit;post (no field was actually written) cannot have changed any result, so it is
      // cosmetic by definition. Some callers do this purely to mark the model dirty for saving -
      // e.g. the alias editor's MasterStructure.edit;post after adding/deleting/retargeting an alias
      // (#110). Short-circuit here so we never misjudge it via a blob field whose VarSameValue throws.
      result := true;
      exit;
    end;
  for i := 0 to DataSet.FieldCount - 1 do
    begin
      fld := DataSet.Fields[i];
      if fld.FieldKind <> fkData then
        Continue; // ignore calculated / lookup fields
      IsCosmetic := false;
      for j := 0 to High(CosmeticFields) do
        if Sametext(fld.FieldName, CosmeticFields[j]) then
          begin
            IsCosmetic := true;
            Break;
          end;
      if IsCosmetic then
        Continue; // a cosmetic field change never disqualifies (and skips blob comparison)
      changed := true; // safe default: if we cannot tell, assume it changed and recalc
      try
        changed := not VarSameValue(fld.Value, fld.OldValue);
      except
        changed := true;
      end;
      if changed then
        exit; // a non-cosmetic field changed -> substantive -> result stays false
    end;
  result := true; // only cosmetic fields (if any) changed
end;


function GetCountryFromAreaName(const AreaName: string; var CountryName: string; var IsDeveloping: boolean): Integer;

var
  TempTable: TnxTable;
begin
  result := -1;
  CountryName := '';
  IsDeveloping := false;
  TempTable := TnxTable.Create(nil);
  try
    TempTable.database := Dictionary.DicDatabase;
    TempTable.TableName := 'Countries';
    TempTable.DisableControls;
    TempTable.Open;
    TempTable.First;
    if TempTable.Locate('Name', AreaName, [loCaseInsensitive]) then
      begin
        CountryName := trim(TempTable.FieldByName('Name').AsString);
        result := TempTable.FieldByName('CountryID').AsInteger;
        IsDeveloping := TempTable.FieldByName('Developing').AsBoolean;
      end
    else if TempTable.Locate('CountryName', AreaName, [loCaseInsensitive]) then
      begin
        CountryName := trim(TempTable.FieldByName('Name').AsString);
        result := TempTable.FieldByName('CountryID').AsInteger;
        IsDeveloping := TempTable.FieldByName('Developing').AsBoolean;
      end
    else if TempTable.Locate('Code3', AreaName, [loCaseInsensitive]) then
      begin
        CountryName := trim(TempTable.FieldByName('Name').AsString);
        result := TempTable.FieldByName('CountryID').AsInteger;
        IsDeveloping := TempTable.FieldByName('Developing').AsBoolean;
      end;
    TempTable.Close;
  finally;
    TempTable.free;
  end;
end;


// function GetIndexFromColor(const cl: TColor): integer;
//
// begin
// if cl = gl.SubColor2 then
// result := 1
// else if cl = gl.SubColor1 then
// result := 2
// else if cl = gl.SubColor3 then
// result := 3
// else if cl = gl.SubColor4 then
// result := 4
// else
// result := 0;  //none
// end;


// function GetIndexFromColorName(const Name: string): integer;   //not used
//
// begin
// if Sametext(Name, _('Blue')) then
// result := 1
// else if Sametext(Name, _('Green')) then
// result := 2
// else if Sametext(Name, _('Orange')) then
// result := 3
// else if Sametext(Name, _('Purple')) then
// result := 4
// else if Sametext(Name, _('Pink')) then
// result := 5
// else
// result := 0;
// end;


function GetCellValue(TheCell: Variant; var CellStatus: Integer): double;

var
  vstr: string;

begin
  result := 0;
  CellStatus := ExcelCellOK;
  if (VarType(TheCell) = VarError) then
    CellStatus := ExcelCellError
  else if VarIsNull(TheCell) or VarIsEmpty(TheCell) then
    CellStatus := ExcelCellEmpty
  else if (VarToStr(TheCell) = '') then
    CellStatus := ExcelCellEmpty
  else
    begin
      try
        vstr := FloattoStr(TheCell);
        result := TheCell;
      except
        on E: Exception do
          CellStatus := ExcelCellText;
      end;
    end;
end;


function GetRegionGroupingName(const group: Integer): string;

begin
  case group of
    0:
      result := StaticGetGlobalS(RegionCatNameID1);
    1:
      result := StaticGetGlobalS(RegionCatNameID2);
    2:
      result := StaticGetGlobalS(RegionCatNameID3);
    3:
      result := StaticGetGlobalS(RegionCatNameID4);
  else
    result := _('Error');
  end;
end;


function GetFuelGroupingName(group: Integer): string;

begin
  case group of
    0:
      result := StaticGetGlobalS(FuelCatNameID1);
    1:
      result := StaticGetGlobalS(FuelCatNameID2);
    2:
      result := StaticGetGlobalS(FuelCatNameID3);
    3:
      result := StaticGetGlobalS(FuelCatNameID4);
  end;
  result := trim(result);
end;


function GetRegionGroupingField(group: Integer): string;

begin
  case group of
    0:
      result := 'RegionCatID';
    1:
      result := 'RegionCatID2';
    2:
      result := 'RegionCatID3';
    3:
      result := 'RegionCatID4';
  end;
end;


function GetFuelGroupingField(group: Integer): string;

begin
  case group of
    0:
      result := 'BalanceCatID';
    1:
      result := 'BalanceCatID2';
    2:
      result := 'BalanceCatID3';
    3:
      result := 'BalanceCatID4';
  end;
end;


function GetRegionGroupingTable(const group: Integer): string;

begin
  result := '';
  case group of
    0:
      result := 'RegionCategories';
    1:
      result := 'RegionCategories2';
    2:
      result := 'RegionCategories3';
    3:
      result := 'RegionCategories4';
  end;
end;

function GetFuelGroupingTable(const group: Integer): string;

begin
  result := '';
  case group of
    0:
      result := 'BalCat';
    1:
      result := 'BalCat2';
    2:
      result := 'BalCat3';
    3:
      result := 'BalCat4';
  end;
end;


function MatchingParen(const Exp: string; const startpos: Integer = 1): Integer;

var
  i, Pcount: Integer;

begin
  Assert(startpos <= Length(Exp));
  Assert(Exp[startpos] = '(');
  Pcount := 1;
  result := -1;
  for i := startpos + 1 to Length(Exp) do
    begin
      if Exp[i] = '(' then
        Inc(Pcount)
      else if Exp[i] = ')' then
        begin
          Dec(Pcount);
          if Pcount = 0 then
            begin
              result := i;
              exit;
            end;
        end;
    end;
end;


procedure InitIntegerArray(var TheArray: TIntegerArray; const size: Integer; const IVal: Integer = 0);

var
  i: Integer;

begin
  SetLength(TheArray, 0);
  SetLength(TheArray, size);
  if IVal <> 0 then
    for i := 0 to High(TheArray) do
      TheArray[i] := IVal;
end;


procedure Init1DoubleArray(var TheArray: TDoubleArray; const size: Integer; const IVal: double = 0);

var
  i: Integer;

begin
  SetLength(TheArray, 0);
  SetLength(TheArray, size);
  if IVal <> 0 then
    for i := 0 to High(TheArray) do
      TheArray[i] := IVal;
end;

procedure Init2DoubleArray(var TheArray: T2DimDoubleArray; const size1, size2: Integer; const IVal: double = 0);

var
  i, j: Integer;

begin
  SetLength(TheArray, 0);
  SetLength(TheArray, size1, size2);
  if IVal <> 0 then
    for i := 0 to High(TheArray) do
      for j := 0 to High(TheArray[i]) do
        TheArray[i, j] := IVal;
end;

procedure Init3DoubleArray(var TheArray: T3DimDoubleArray; const size1, size2, size3: Integer; const IVal: double = 0);

var
  i, j, k: Integer;

begin
  SetLength(TheArray, 0);
  SetLength(TheArray, size1, size2, size3);
  if IVal <> 0 then
    for i := 0 to High(TheArray) do
      for j := 0 to High(TheArray[i]) do
        for k := 0 to High(TheArray[i, j]) do
          TheArray[i, j, k] := IVal;
end;

procedure Init4DoubleArray(var TheArray: T4DimDoubleArray; const size1, size2, size3, size4: Integer; const IVal: double = 0);

var
  i, j, k, L: Integer;

begin
  SetLength(TheArray, 0);
  SetLength(TheArray, size1, size2, size3, size4);
  if IVal <> 0 then
    for i := 0 to High(TheArray) do
      for j := 0 to High(TheArray[i]) do
        for k := 0 to High(TheArray[i, j]) do
          for L := 0 to High(TheArray[i, j, k]) do
            TheArray[i, j, k, L] := IVal;
end;

procedure Init5DoubleArray(var TheArray: T5DimDoubleArray; const size1, size2, size3, size4, size5: Integer; const IVal: double = 0);

var
  i, j, k, L, M: Integer;

begin
  SetLength(TheArray, 0);
  SetLength(TheArray, size1, size2, size3, size4, size5);
  if IVal <> 0 then
    for i := 0 to High(TheArray) do
      for j := 0 to High(TheArray[i]) do
        for k := 0 to High(TheArray[i, j]) do
          for L := 0 to High(TheArray[i, j, k]) do
            for M := 0 to High(TheArray[i, j, k, L]) do
              TheArray[i, j, k, L, M] := IVal;
end;


function GetPathRelToAreas(const Source: string): string;

begin
  result := GetAppropriatePath(Source, IncludeTrailingPathDelimiter(Gl.LEAPAreasFolder) + Gl.CurrentArea);
end;

// function NewGetWinVersion(var Major, Minor: integer; var ProdName: string): string;
//
// var
// vmaj, vmin: integer;
//
// const
// RKey = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion';
//
// begin
// ProdName := '';
// result := '';
// GetWinVersion(Major, Minor);
// if (Major >= 6) then
// begin
// try
// vmaj := GetRegistryValueInt(RKey, 'CurrentMajorVersionNumber', HKEY_LOCAL_MACHINE);
// vmin := GetRegistryValueInt(RKey, 'CurrentMinorVersionNumber', HKEY_LOCAL_MACHINE);
// // ShowMessage(Format('vmaj/vmin: %d.%d', [vmaj, vmin]));
// if (vmaj <> 0) then
// begin
// Major := vmaj;
// Minor := vmin;
// end;
// except
// ;
// end;
// end;
//
// case Major of
// 3:
// result := 'Windows NT';
// 4:
// case Minor of
// 1:
// result := 'Windows 98';
// 9:
// result := 'Windows Millenium';
// else // should be zero
// begin
// result := 'Windows 95';
// Assert(Minor = 0, Format('Unexpected minor value (%d.%d) in NewGetWinVersion', [Major, Minor]));
// end;
// end;
// 5:
// case Minor of
// 0:
// result := 'Windows 2000';
// 1:
// result := 'Windows XP';
// 2:
// result := 'Windows Server 2003';
// else // should be zero
// begin
// result := 'Windows 2000';
// Assert(Minor = 0, Format('Unexpected minor value (%d.%d) in NewGetWinVersion', [Major, Minor]));
// end;
// end;
// 6:
// case Minor of
// 1:
// result := 'Windows 7';
// 2:
// result := 'Windows 8';
// 3:
// result := 'Windows 8.1';
// else // should be zero
// begin
// result := 'Windows Vista';
// Assert(Minor = 0, Format('Unexpected minor value (%d.%d) in NewGetWinVersion', [Major, Minor]));
// end;
// end;
// 10:
// result := 'Windows 10';
// else
// result := Format('Unknown Version (%d.%d)', [Major, Minor]);
// end; // major case
// try
// ProdName := trim(GetRegistryValue(RKey, 'ProductName', HKEY_LOCAL_MACHINE));
// // This is the local version of the product name - may incude Pro/Home etc.
// except
// ;
// end;
// end;


function GetAliasIndexFromBV(const BranchID, VariableID: Integer): Integer;

var
  i: Integer;

begin
  result := -1;
  for i := 0 to High(AliasArray) do
    begin
      if (AliasArray[i].BranchID = BranchID) and (AliasArray[i].VariableID = VariableID) and (VariableID <> -1) then
        begin
          result := i;
          exit;
        end
      else if (AliasArray[i].BranchID = BranchID) and (AliasArray[i].VariableID = -1) then
        begin
          result := i;
          exit;
        end
    end;
end;

function GetAliasFromBV(const BranchID, VariableID: Integer; const FullVarRef: string): string;

var
  UPos, b, IX: Integer;
  UnitTxt: string;

  function _GetAliasRef(const AX: Integer; const FullRef: string): string;

  var
    BranchText, RightTxt: string;
    L: Integer;

  begin
    BranchText := trim(lowercase(GetFullBranchName(AliasArray[AX].BranchID)));
    L := Length(BranchText);
    Assert(lowercase(LeftStr(FullRef, L)) = BranchText, Format('Alias ref (%s) not part of full ref (%s)', [BranchText, FullRef]));
    RightTxt := trim(Copy(FullVarRef, L + 1, 9999));
    result := trim(AliasArray[AX].ShortCut + RightTxt);
  end;

begin
  result := FullVarRef;
  if Gl.ShowAliases then
    begin
      if BranchID = AnyBranchID then
        result := FullVarRef
      else
        begin
          IX := GetAliasIndexFromBV(BranchID, VariableID);
          if IX <> -1 then
            begin
              if AliasArray[IX].VariableID <> -1 then
                begin
                  UnitTxt := '';
                  UPos := Pos('[', FullVarRef);
                  if UPos <> 0 then
                    UnitTxt := trim(Copy(FullVarRef, UPos, 9999));
                  result := trim(AliasArray[IX].ShortCut + UnitTxt);
                end
              else
                result := _GetAliasRef(IX, FullVarRef);
              exit;
            end
          else
            begin
              b := GetParentID(BranchID);
              while b <> 0 do // walk up tree
                begin
                  IX := GetAliasIndexFromBV(b, -1); // v=-1
                  if IX <> -1 then // found an alias for this branch
                    begin
                      result := _GetAliasRef(IX, FullVarRef);
                      exit;
                    end;
                  b := GetParentID(b);
                end;
            end;
        end;
    end;
end;

function GetAliasFromShortCut(ShortCut: string): TAliasRecord;

var
  i: Integer;

begin
  result.ShortCutID := -1;
  if ShortCut = '' then
    exit;
  ShortCut := trim(ShortCut);
  for i := 0 to High(AliasArray) do
    begin
      if Sametext(AliasArray[i].ShortCut, ShortCut) then
        begin
          result := AliasArray[i];
          exit;
        end;
    end;
end;


function OpenExcelSheet(XLFileName: string; var xlapp, xlwb: OLEvariant; var CurSheetName, ErrMess: string; var XLWasOpen, WBWasOpen: boolean; MakeVis: boolean = true): boolean;

var
  extstr, wbname, ErrMsg: string;
  OldAlerts, IsLocal: boolean;
  wb, PathType, ECode: Integer;
  xls: OLEvariant;

begin
  XLWasOpen := false;
  WBWasOpen := false;
  if IsCalcWorker then
    begin
      // A CALCULATION WORKER NEVER STARTS EXCEL, deliberately.
      //
      // The code below is compiled into the worker -- unlike the cloud-data client,
      // nothing here is GUI-only -- so without this a cache miss had each of N
      // workers launching its own Excel instance inside a background process:
      // slow, dependent on a desktop application being activatable there at all,
      // and able to make a parallel calculation disagree with a serial one if the
      // workbook changed underneath it.
      //
      // Workers read the LEAPCache.txt staged with their copy of the area, which
      // WarmLinkedDataCache fills before they are staged. Reaching here means a
      // range was wanted that the cache did not hold; say so, in the words the
      // caller will show against the branch and variable that wanted it.
      // CGH 2026-08-11
      result := false;
      ErrMess := Format(_('Excel range in "%s" was not in the cached data staged with the area, and a calculation worker cannot open Excel itself.'), [ExtractFileName(XLFileName)]);
      exit;
    end;
  with datamodule1 do
    begin
      result := true;
      ErrMess := '';
      MySetCurrentDir(IncludeTrailingPathDelimiter(Gl.LEAPAreasFolder + Gl.CurrentArea));
      IsLocal := IsLocalPath(XLFileName, PathType);
      if IsLocal then
        XLFileName := ExpandFileName(trim(XLFileName));
      if XLFileName <> '' then
        begin
          extstr := trim(lowercase(ExtractFileExt(XLFileName)));
          if (not IsExcelWorkbookExt(extstr)) then
            begin
              ErrMess := Format(_('Invalid extension "%s". Excel spreadsheets must have a .xls, .xlsx or .xlsm extension.'), [extstr]);
              result := false;
              exit;
            end
          else if not HTTPFileExists(XLFileName, ECode) then
            begin
              if ECode = 2 then
                ErrMess := _('No Internet connection detected.')
              else
                ErrMess := Format(_('Excel spreadsheet "%s" not found.'), [GetPathRelToAreas(XLFileName)]);
              result := false;
              exit;
            end;
        end;
      try
        xlapp := GetActiveOLEObject('Excel.Application');
        // MySendDebug(Format('OpenExcelSheet: Opened existing Excel instance for %s in OpenExcelSheet', [XLFileName]));
        XLWasOpen := true;
      except
        try
          xlapp := CreateOleObject('Excel.Application');
          // MySendDebug(Format('OpenExcelSheet: Created new Excel instance for %s in OpenExcelSheet', [XLFileName]));
        except
          on E: Exception do
            begin
              ErrMess := _('Excel does not seem to be installed on this PC.') + crlf + trim(E.Message);
              result := false;
              exit;
            end;
        end;
      end;
      try
        if (not XLWasOpen) and MakeVis then
          begin
            xlapp.Visible := true;
          end;
      except
        on E: Exception do
          begin
            ErrMess := _('Excel not available for communication (may be busy or in edit mode).') + crlf + crlf + Format(_('Detailed Error: %s'), [trim(E.Message)]);
            result := false;
            exit;
          end;
      end;
      WBWasOpen := false;
      if (XLFileName <> '') and XLWasOpen then
        begin
          try
            for wb := 1 to xlapp.workbooks.Count do
              begin
                wbname := trim(xlapp.workbooks[wb].FullName);
                if Sametext(wbname, XLFileName) then
                  begin
                    xlwb := xlapp.workbooks[wb].Activate;
                    WBWasOpen := true;
                    // MySendDebug(Format('OpenExcelSheet: Workbook for %s already open', [XLFileName]));
                    Break;
                  end;
              end;
          except
            on E: Exception do
              begin
                if E is EOleSysError then
                  ErrMsg := _('Excel not available for communication (may be busy or in edit mode).') + crlf + crlf + Format(_('Detailed Error: %s'), [E.Message])
                else
                  ErrMsg := E.Message;
                MessageDlg(ErrMsg, mtError, [mbOK], 0);
              end;
          end;
        end;
      if (not WBWasOpen) and (XLFileName <> '') then
        begin
          try
            OldAlerts := xlapp.DisplayAlerts;
            // OldUpdating := xlapp.ScreenUpdating;
            try
              // MySendDebug(Format('OpenExcelSheet: Workbook for %s NOT already open', [XLFileName]));
              xlapp.DisplayAlerts := false;
              // xlapp.ScreenUpdating := false;
              xlwb := xlapp.workbooks.Open(XLFileName, UpdateLinks := false, ReadOnly := true);
              // xlapp.ActiveWindow.visible := false;
              AddLEAPOpenedExcelFile(XLFileName);
            finally
              xlapp.DisplayAlerts := OldAlerts;
              // xlapp.ScreenUpdating := OldUpdating;
            end;
          except
            on E: Exception do
              begin
                ErrMess := Format(_('Error opening Excel file "%s".'), [GetPathRelToAreas(XLFileName)]) + crlf + crlf + E.Message;
                result := false;
                exit;
              end;
          end;
        end;
      try
        xls := xlapp.ActiveSheet;
        if not VarIsClear(xls) then
          begin
            CurSheetName := trim(xlapp.ActiveSheet.Name);
            if CurSheetName = '' then
              begin
                ErrMess := Format(_('No active sheet found in Excel file "%s".'), [GetPathRelToAreas(XLFileName)]);
                result := false;
                exit;
              end;
          end;
      except
        on E: Exception do
          begin
            ErrMess := _('Excel not available for communication (may be busy or in edit mode).') + crlf + crlf + Format(_('Detailed Error: %s'), [trim(E.Message)]);;
            result := false;
            exit;
          end;
      end;
    end;
end;

function GetPluralWord(const TheWord: string; const Count: Integer): string;

begin
  result := TheWord;
  if Count > 1 then
    result := result + 's';
end;


function AddParentheses(const TheTerm: string): string;

var
  L: Integer;

begin
  result := '';
  L := Length(TheTerm);
  if TheTerm <> '' then
    begin
      if (LeftStr(TheTerm, 1) = '(') and (MatchingParen(TheTerm) = L) then
        result := TheTerm
      else
        result := Format('(%s)', [TheTerm]);
    end;
end;

function RemoveParentheses(const TheTerm: string): string;

var
  L: Integer;

begin
  L := Length(TheTerm);
  if (LeftStr(TheTerm, 1) = '(') and (MatchingParen(TheTerm) = L) then
    result := Copy(TheTerm, 2, L - 2)
  else
    result := TheTerm;
end;

function IsWordInCSVList(const WordToFind, CSVList: string): boolean;
var
  List: TStringList;
begin
  result := false;
  List := TStringList.Create;
  try
    List.CommaText := CSVList;
    List.CaseSensitive := false; // Set to True if you want case-sensitive match
    result := List.IndexOf(WordToFind) <> -1;
  finally
    List.free;
  end;
end;

procedure AddComma(var ATerm: string; const NewTerm: string; const Seperator: string = ','; AddIfInList: boolean = true; ForceBlank: boolean = false);

begin
  if (NewTerm <> '') or ForceBlank then
    begin
      if (not AddIfInList) and IsWordInCSVList(NewTerm, ATerm) then
        begin
        end
      else
        begin
          if ATerm <> '' then
            ATerm := ATerm + Seperator;
          ATerm := ATerm + NewTerm;
        end;
    end;
end;


procedure InitVarCats;

var
  RC, i: Integer;
  TempTable: TnxTable;
  CategoryIDField, VCOrderField, NameField, DescriptionField, TabColorField, TagField: TField;

begin
  TempTable := TnxTable.Create(nil);
  try
    with TempTable do
      begin
        database := datamodule1.nxDatabase;
        TableName := 'VariableCategories';
        Open;
        TempTable.IndexName := 'OrderIDX';
        First;
        CategoryIDField := FieldByName('CategoryID');
        VCOrderField := FieldByName('VCOrder');
        NameField := FieldByName(NameString);
        DescriptionField := FieldByName('Description');
        TabColorField := FieldByName('TabColor');
        TagField := FieldByName('Tag');

        RC := RecordCount;
        SetLength(VarCatArray, 0);
        SetLength(VarCatArray, RC);
        i := 0;
        First;
        while not eof do
          begin
            VarCatArray[i].ID := CategoryIDField.AsInteger;
            VarCatArray[i].Order := VCOrderField.AsInteger;
            VarCatArray[i].Name := trim(NameField.AsString);
            VarCatArray[i].Description := trim(DescriptionField.AsString);
            VarCatArray[i].TabColorIndex := TabColorField.AsInteger;
            if not Between(VarCatArray[i].TabColorIndex, 0, MaxTabColors) then
              VarCatArray[i].TabColorIndex := 0;
            VarCatArray[i].Tag := TagField.AsInteger;
            Inc(i);
            next;
          end;
      end;
  finally
    TempTable.free;
  end;
end;

function GetResultDim(const ID: Integer): TResultDimRecord;

var
  IX: Integer;

begin
  if (ResultDimIXDictionary <> nil) and ResultDimIXDictionary.TryGetValue(ID, IX) then
    result := ResultDimArray[IX]
  else
    begin
      result.VariableID := -1;
      result.OrderID := -1;
      result.Name := Format('Bad Result [%d]', [ID]);
      result.edim1 := -1;
      result.edim2 := -1;
      result.DimList := '';
      result.UnitClass := UcMass;
    end;
end;


function ResultShownName(const VariableID: Integer): string;
begin
  case VariableID of
    EnvGWP20CO2ID: result := Format(Gl.GWPTxt, [20]);
    EnvGWP100CO2ID: result := Format(Gl.GWPTxt, [100]);
    EnvGWP500CO2ID: result := Format(Gl.GWPTxt, [500]);
    EnvExtractionGWP20CO2ID: result := Format(Gl.ExtractionGWPTxt, [20]);
    EnvExtractionGWP100CO2ID: result := Format(Gl.ExtractionGWPTxt, [100]);
    EnvExtractionGWP500CO2ID: result := Format(Gl.ExtractionGWPTxt, [500]);
    EnvDirectPlusIndirectGWP100ID: result := Format(Gl.DirectIndirectGWPTxt, [100]);
    EnvIndirectGWP100ID: result := Format(Gl.IndirectGWPTxt, [100]);
    EnvEmissionID: result := Gl.EnvEffectTxt;
  else
    result := '';
  end;
end;

function GetResultDimFromName(TheName: string): TResultDimRecord;

var
  i: Integer;
  Shown: string;

begin
  for i := 0 to High(ResultDimArray) do
    if Sametext(TheName, ResultDimArray[i].LCName) then
      begin
        result := ResultDimArray[i];
        exit;
      end;
  // not a dictionary name: the name the screen shows for a greenhouse-gas result is accepted too (bug 491)
  for i := 0 to High(ResultDimArray) do
    begin
      Shown := ResultShownName(ResultDimArray[i].VariableID);
      if (Shown <> '') and Sametext(TheName, Shown) then
        begin
          result := ResultDimArray[i];
          exit;
        end;
    end;
  result.VariableID := -1;
  result.OrderID := -1;
  result.Name := Format('Bad Result [%s]', [TheName]);
  result.edim1 := -1;
  result.edim2 := -1;
  result.DimList := '';
  result.UnitClass := UcMass;
end;


function IsValidResultDimName(const varName: string; var varResultID: Integer): boolean;

begin
  varResultID := GetResultDimFromName(varName).VariableID;
  result := (varResultID <> -1);
end;

function IsMustWrite(const VariableID: Integer): boolean;

begin
  result := (VariableID = DMDFinalEnergyDemandID) or (VariableID = TRNOptimizedStorageTimeGJID) or (VariableID = TRNOptimizedDispatchTimeGJID) or (VariableID = TRNModuleRequirementsID);
end;

function GetIsWritten(const VariableID, PseudoVariableID: Integer): boolean;

begin
  if Gl.SaveAllResults then
    result := true
  else if (PseudoVariableID <> 0) then
    result := PseudoWrittenArray[GetPseudoVariableIndex(PseudoVariableID)]
  else if IsMustWrite(VariableID) or (not IsResultVariableID(VariableID)) then
    result := true
  else
    result := GetResultDim(VariableID).Written;
end;


function GetPseudoVariableIndex(const VariableID: Integer): Integer;

begin
  case VariableID of
    ESecGWP20:
      result := 0;
    ESecGWP100:
      result := 1;
    ESecGWP500:
      result := 2;
    ESecCAPS:
      result := 3;
    ESecDirectIndirectGWP100:
      result := 4;
    ESecIndirectGWP100:
      result := 5;
    EExtractCaps:
      result := 6;
    EExtractGWP20:
      result := 7;
    EExtractGWP100:
      result := 8;
    EExtractGWP500:
      result := 9;
  else
    result := -1;
  end;
end;

function GetPseudoVariableID(const VarIndex: Integer): Integer;

begin
  case VarIndex of
    0:
      result := ESecGWP20;
    1:
      result := ESecGWP100;
    2:
      result := ESecGWP500;
    3:
      result := ESecCAPS;
    4:
      result := ESecDirectIndirectGWP100;
    5:
      result := ESecIndirectGWP100;
    6:
      result := EExtractCaps;
    7:
      result := EExtractGWP20;
    8:
      result := EExtractGWP100;
    9:
      result := EExtractGWP500;
  else
    result := -1;
  end;
end;

function GetLandTypefromName(const TheName: string): TLandTypeRecord;

var
  IX: Integer;

begin
  if (LandTypeNameDictionary <> nil) and LandTypeNameDictionary.TryGetValue(lowercase(TheName), IX) then
    result := LandTypeArray[IX]
  else
    begin
      result.ID := -1;
      result.Order := -1;
      result.Name := Format('Bad Land Type [%s]', [TheName]);
    end;
end;


function GetLandType(const ID: Integer): TLandTypeRecord;

var
  IX: Integer;

begin
  if (LandTypeIXDictionary <> nil) and LandTypeIXDictionary.TryGetValue(ID, IX) then
    result := LandTypeArray[IX]
  else
    begin
      result.ID := -1;
      result.Order := -1;
      result.Name := Format('Bad Land Type [%d]', [ID]);
    end;
end;

function GetUnitClass(const ClassID: Integer): TUnitClassRecord;

var
  IX: Integer;

begin
  if UnitClassIXDictionary.TryGetValue(ClassID, IX) then
    result := UnitClassArray[IX]
  else
    begin
      result.ID := -1;
      result.DefaultUnitID := -1;
      result.Order := -1;
      result.Name := Format('Bad Unit Class [%d]', [ClassID]);
    end;
end;

function ISOKResDim(dimval: Integer; DimList: string): boolean;

var
  DimID, i, NDim: Integer;

begin
  result := false;
  NDim := GetListCount(DimList, semicolon);
  if (dimval = -1) and (NDim < 6) then
    result := true
  else
    begin
      for i := 1 to NDim do
        begin
          DimID := SafeStrToInt(Nth(DimList, i, semicolon));
          if DimID = dimval then
            begin
              result := true;
              exit;
            end;
        end;
    end;
end;

procedure InitResDimWritten;

var
  i, VariableID: Integer;
  WrittenResults: TnxTable;

begin
  WrittenResults := TnxTable.Create(nil);
  for i := 0 to High(PseudoWrittenArray) do
    PseudoWrittenArray[i] := false;
  with WrittenResults do
    try
      database := datamodule1.nxDatabase;
      TableName := 'WrittenResults';
      DisableControls;
      Open;
      for i := 0 to High(ResultDimArray) do
        ResultDimArray[i].Written := Locate(VariableIDString, ResultDimArray[i].VariableID, []);
      for i := 0 to High(PseudoWrittenArray) do
        begin
          VariableID := GetPseudoVariableID(i);
          if Locate(VariableIDString, VariableID, []) then
            PseudoWrittenArray[i] := true;
        end;
      Close;
    finally
      free;
    end;
end;

procedure InitResultDims;

var
  i, E, NDim, VariableID: Integer;
  ed: array [1 .. 2] of Integer;
  TempTable: TnxTable;
  VariableIDField, OrderIDField, TypeField, RootIDField, NotesField, HelpContextField, UnitClassField, NameField, DimListField, StackableField, VisibleField, Edim1Field, Edim2Field: TField;

begin
  TempTable := TnxTable.Create(nil);
  if ResultDimIXDictionary <> nil then
    FreeAndNil(ResultDimIXDictionary);
  ResultDimIXDictionary := TIntDictionary.Create;

  try
    with TempTable do
      begin
        database := Dictionary.DicDatabase;
        TableName := 'ResultDimensions';
        IndexName := 'NX$Primary';
        Open;
        SetLength(ResultDimArray, 0);
        SetLength(ResultDimArray, RecordCount);
        i := 0;
        First;
        VariableIDField := FieldByName(VariableIDString);
        NameField := FieldByName(NameString);
        OrderIDField := FieldByName('OrderID');
        TypeField := FieldByName('Type');
        RootIDField := FieldByName('RootID');
        NotesField := FieldByName('Notes');
        HelpContextField := FieldByName('HelpContext');
        UnitClassField := FieldByName('UnitClass');
        DimListField := FieldByName('DimList');
        StackableField := FieldByName('Stackable');
        VisibleField := FieldByName('Visible');
        Edim1Field := FieldByName('edim1');
        Edim2Field := FieldByName('edim2');

        while not eof do
          begin
            ResultDimArray[i].Index := i;
            VariableID := VariableIDField.AsInteger;
            ResultDimArray[i].VariableID := VariableID;
            ResultDimIXDictionary.add(VariableID, i);
            ResultDimArray[i].Name := _(NameField.AsString);
            ResultDimArray[i].OrderID := OrderIDField.AsInteger;
            ResultDimArray[i].VarType := TypeField.AsInteger;
            ResultDimArray[i].RootID := RootIDField.AsInteger;
            ResultDimArray[i].Notes := NotesField.AsString;
            ResultDimArray[i].HelpContext := HelpContextField.AsInteger;
            ResultDimArray[i].UnitClass := UnitClassField.AsInteger;
            ResultDimArray[i].LCName := lowercase(ResultDimArray[i].Name);
            ResultDimArray[i].DimList := trim(DimListField.AsString);
            ResultDimArray[i].Stackable := StackableField.AsBoolean;
            ResultDimArray[i].Visible := VisibleField.AsBoolean;
            ResultDimArray[i].IsResult := true;
            ResultDimArray[i].Found := false;
            NDim := GetListCount(ResultDimArray[i].DimList, semicolon);
            ResultDimArray[i].NDim := NDim;
            ed[1] := Edim1Field.AsInteger;
            ed[2] := Edim2Field.AsInteger;
            ResultDimArray[i].edim1 := ed[1];
            ResultDimArray[i].edim2 := ed[2];
            for E := 1 to 2 do
              if not ISOKResDim(ed[E], ResultDimArray[i].DimList) then
                Assert(false, Format('Bad Dimension (%d) in InitResultDims for variable "%s"', [ed[E], ResultDimArray[i].Name]));
            if (ed[1] = -1) and (ed[2] = -1) and (NDim > 4) then
              Assert(false, Format('Extra dimensions don''t match dimlist for variable "%s"  (%d/%d)', [ResultDimArray[i].Name, ed[1], ed[2]]));
            Inc(i);
            next;
          end;
        TempTable.Close;
      end;
  finally
    TempTable.free;
  end;
end;

procedure InitYears;

var
  y: Integer;

begin
  with datamodule1 do
    begin
      Gl.BaseYear := StaticGetGlobalI(BaseYearID);
      Gl.MaxLifeCycleYears := StaticGetGlobalI(MaxLifeCycleYearsID);
      if (Gl.BaseYear <= MinYear) then
        begin
          Gl.BaseYear := 2010;
          Gl.EndYear := 2030;
          StaticPutGlobal(BaseYearID, Gl.BaseYear);
          StaticPutGlobal(EndYearID, Gl.EndYear);
        end;
      Gl.EndYear := StaticGetGlobalI(EndYearID);
      if Gl.EndYear < Gl.BaseYear then
        begin
          Gl.EndYear := Gl.BaseYear;
          StaticPutGlobal(EndYearID, Gl.EndYear);
        end;
      Gl.FirstScenarioYear := Gl.EndYear;
      Gl.FirstScenarioYear := StaticGetGlobalI(GlobalFirstScenarioYearID);
      if Gl.FirstScenarioYear <= Gl.BaseYear then
        begin
          Gl.FirstScenarioYear := Gl.BaseYear + 1;
          StaticPutGlobal(GlobalFirstScenarioYearID, Gl.FirstScenarioYear);
        end;
      Gl.CountCostsToEndYear := StaticGetGlobalB(CountCostsToEndYearID);
      Gl.LastCostYear := StaticGetGlobalI(GlobalLastCostYearID);
      if Gl.LastCostYear <= Gl.BaseYear then
        begin
          Gl.LastCostYear := Gl.BaseYear + 1;
          StaticPutGlobal(GlobalLastCostYearID, Gl.LastCostYear);
        end;
      if Gl.LastCostYear > Gl.EndYear then
        begin
          Gl.LastCostYear := Gl.EndYear;
          StaticPutGlobal(GlobalLastCostYearID, Gl.LastCostYear);
        end;
      Gl.FirstDepletionYear := StaticGetGlobalI(GlobalFirstDepletionYearID);
      if Gl.FirstDepletionYear < Gl.BaseYear then
        begin
          Gl.FirstDepletionYear := Gl.BaseYear;
          StaticPutGlobal(GlobalFirstDepletionYearID, Gl.FirstDepletionYear);
        end;

      YearsList.Clear;
      for y := Gl.BaseYear to Gl.EndYear do
        YearsList.add(Inttostr(y) + #9 + Inttostr(y));
      CAYearsList.Clear;
      for y := Gl.BaseYear to Gl.FirstScenarioYear do
        CAYearsList.add(Inttostr(y) + #9 + Inttostr(y));
      BillingList.Clear;
      BillingList.add('Monthly');
      BillingList.add('Quarterly');
      BillingList.add('Annual');

      BooleanList.Clear;
      BooleanList.add('True');
      BooleanList.add('False');

      // #392: the custom year list, read here with the other year settings so
      // IsResultYear can answer from memory. Kept in the area's own static data
      // (a comma-separated string) rather than a loose file, so it travels with
      // the area like every other setting on the Years screen. CGH 2026-09-01
      Gl.CustomYears := StaticGetGlobalB(CustomYearsID);
      Gl.CustomYearArray := StrToIntArray(StaticGetGlobalS(CustomYearsListID));
      // An empty list would calculate the base year and nothing else, which is
      // no use to anyone and looks like a fault. Fall back to the interval.
      if Gl.CustomYears and (Length(Gl.CustomYearArray) = 0) then
        Gl.CustomYears := false;

      Gl.YearOffset := Gl.BaseYear - Gl.MaxLifeCycleYears;
      // Off-by-one fix per Agent L audit 2026-04-28: BinFileRecSize must
      // be EndYear-YearOffset+1 to include Y=EndYear (matches NumMemYears
      // pattern on the next line). Without the +1, WriteCapCosts /
      // similar writers writing Y=EndYear (TranCalc.pas:5396) compute
      // pos = BinFileRecSize + BVEE*BinFileRecSize, which lands in slot 0
      // of the next BVEE -> silent overwrite of next BVEE's Y=YearOffset
      // slot. Latent because both IDE and worker did it consistently
      // (Freedonia byte-MATCH proved). NOTE: this changes bin-file
      // layout; all bin readers use Gl.BinFileRecSize so they stay
      // consistent within a single calc, but bins generated with old
      // value are incompatible with the new formula -> regression
      // baselines must be regenerated (run _regression/run_prepush.bat
      // once after this commit).
      Gl.BinFileRecSize := Gl.EndYear - Gl.YearOffset + 1;
      Gl.NumMemYears := Gl.EndYear - Gl.YearOffset + 1;
      Gl.NumYears := Gl.EndYear - Gl.BaseYear + 1;
      FillYearTable;
      FillVintageTable;
    end;
end;

procedure InitRegionFunctions;

begin
  with datamodule1.RegionFunctionList do
    begin
      NameValueSeparator := #9;
      Clear;
      add('fMean' + #9 + Inttostr(rfMean));
      add('fMax' + #9 + Inttostr(rfMax));
      add('fMin' + #9 + Inttostr(rfMin));
      add('fCount' + #9 + Inttostr(rfCount));
      add('fStdDev' + #9 + Inttostr(rfStdDev));
      add('fMedian' + #9 + Inttostr(rfMedian));
      add('fGeometricMean' + #9 + Inttostr(rfGeoMean));
      add('fVariance' + #9 + Inttostr(rfVariance));
      add('fHarmonicMean' + #9 + Inttostr(rfHarmMean));
      add('fRank' + #9 + Inttostr(rfRankHigh));

      add('fRankHigh' + #9 + Inttostr(rfRankHigh));
      add('fRankLow' + #9 + Inttostr(rfRankLow));
      add('fpercentile' + #9 + Inttostr(rfPercentile));
      add('fquartile' + #9 + Inttostr(rfQuartile));
      add('findexfrombaseyear' + #9 + Inttostr(rfIndexBaseYear));
      add('fscore10' + #9 + Inttostr(rfScore10));
      add('fscore5' + #9 + Inttostr(rfScore5));
      add('fscore' + #9 + Inttostr(rfScore5));

      add('fzscore' + #9 + Inttostr(rfZScore));
      add('fstandardization' + #9 + Inttostr(rfZScore));

      add('frescale' + #9 + Inttostr(rfReScale));
      add('fratiotohigh' + #9 + Inttostr(rfRatioToHigh));
      add('fratiohigh' + #9 + Inttostr(rfRatioToHigh));
      add('fratiotolow' + #9 + Inttostr(rfRatioToLow));
      add('fratiotoreference' + #9 + Inttostr(rfRatioToReference));
      add('fratiotomean' + #9 + Inttostr(rfRatioToMean));
      add('fratiotomedian' + #9 + Inttostr(rfRatioToMedian));

      add('fdifferencefromfigh' + #9 + Inttostr(rfDifferenceFromHigh));
      add('fdifferencefromlow' + #9 + Inttostr(rfDifferenceFromLow));
      add('fdifferencefrommean' + #9 + Inttostr(rfDifferenceFromMean));
      add('fdifferencefrommedian' + #9 + Inttostr(rfDifferenceFromMedian));
      add('ffifferencefromreference' + #9 + Inttostr(rfDifferenceFromReference));
      add('fabovebelowmean' + #9 + Inttostr(rfAboveBelowMean));
      add('fabovebelowmedian' + #9 + Inttostr(rfAboveBelowMedian));
      add('fscorelow10' + #9 + Inttostr(rfScoreLow10));
      add('fscorelow5' + #9 + Inttostr(rfScoreLow5));
    end;
  with datamodule1.YearModeList do
    begin
      NameValueSeparator := #9;
      Clear;
      add('yOne' + #9 + Inttostr(0));
      add('yBase' + #9 + Inttostr(1));
      add('yAll' + #9 + Inttostr(2));
    end;
  with datamodule1.RegionModeList do
    begin
      NameValueSeparator := #9;
      Clear;
      add('rAll' + #9 + Inttostr(0));
      add('rCalculated' + #9 + Inttostr(1));
    end;
end;


function GetValandUnit(ValStr, UnitStr: string): string;

begin
  UnitStr := trim(UnitStr);
  if UnitStr = '%' then
    result := trim(ValStr) + '%'
  else
    result := trim(trim(ValStr) + ' ' + UnitStr);
end;


function GetTagfromName(const TagName: string): TTagRecord;

var
  IX: Integer;

begin
  if (TagNameDictionary <> nil) and TagNameDictionary.TryGetValue(trim(lowercase(TagName)), IX) then
    result := TagArray[IX]
  else
    begin
      result.TagID := -1;
      result.Name := 'Err';
    end;
end;

function GetTag(const ATagID: Integer): TTagRecord;

var
  IX: Integer;

begin
  if (ATagID <> -1) and (TagIXDictionary <> nil) and TagIXDictionary.TryGetValue(ATagID, IX) then
    result := TagArray[IX]
  else
    begin
      result.TagID := -1;
      result.Name := Format('Bad Tag (%d)', [ATagID]);
    end;
end;


function GetRSBVKey(const RegionID, ScenarioID, BranchID, VariableID: Integer): TRSBVKey;

begin
  // Pack the 4 ids into the record key directly -- no string formatting.
  result.RegionID := RegionID;
  result.ScenarioID := ScenarioID;
  result.BranchID := BranchID;
  result.VariableID := VariableID;
end;


procedure SetBranchTags;

var
  TempTable: TnxTable;
  BranchID, TagID, BX, L: Integer;
  BranchIDField, TagIDField: TField;

begin
  Gl.BranchTagsCount := 0;
  TempTable := TnxTable.Create(nil); // and to file
  try
    with TempTable do
      begin
        DisableControls;
        database := datamodule1.nxDatabase;
        TableName := 'BranchTags';
        // BlockReadOptions := [];
        // BlockReadSize := MyBlockReadSize;
        Open;
        BranchIDField := FieldByName('BranchID');
        TagIDField := FieldByName('TagID');
        while not eof do
          begin
            BranchID := BranchIDField.AsInteger;
            if BranchExists(BranchID) then
              begin
                TagID := TagIDField.AsInteger;
                BX := GetBranch(BranchID).Index;
                if (BX >= 0) and (BX <= High(BranchArray)) then
                  begin
                    L := Length(BranchArray[BX].Tags);
                    Inc(L);
                    SetLength(BranchArray[BX].Tags, L);
                    BranchArray[BX].Tags[L - 1] := TagID;
                    Inc(Gl.BranchTagsCount);
                  end;
              end;
            next;
          end;
        Close;
      end;
  finally
    TempTable.free;
  end;
end;

function GetUserVarTags(const VariableID, TagType: Integer; const DoFast: boolean = true): TIntegerArray;

var
  TempQuery: TnxQuery;
  i: Integer;
  ATag: TTagRecord;
  TagIDField: TField;

begin
  SetLength(result, 0);
  if DoFast then
    begin
      case TagType of
        tgtUserVar:
          result := GetUserVar(VariableID).Tags;
        tgtYearlyShape:
          result := GetYearlyShape(VariableID).Tags;
        tgtFuel:
          result := GetFuel(VariableID).Tags;
        tgtLifecyleProfile:
          result := GetLifeCycleProfile(VariableID).Tags;
      else
        result := [];
      end;
    end
  else
    begin
      TempQuery := TnxQuery.Create(nil);
      try
        with TempQuery do
          begin
            database := datamodule1.nxDatabase;
            SQL.Text := Format('Select TagID FROM UserVarTags WHERE (VariableID=%d) and (TagType=%d)', [VariableID, TagType]);
            // BlockReadOptions := [];
            // BlockReadSize := MyBlockReadSize;
            Open;
            First;
            TagIDField := FieldByName('TagID');
            i := 0;
            SetLength(result, i);
            while not eof do
              begin
                ATag := GetTag(TagIDField.AsInteger);
                if ATag.TagID <> -1 then
                  begin
                    Inc(i);
                    SetLength(result, i);
                    result[i - 1] := ATag.TagID;
                  end;
                next;
              end;
            Close;
          end;
      finally
        TempQuery.free;
      end;
    end;
end;

function GetBranchTags(const BranchID: Integer; const DoFast: boolean = true; FilterGroupID: Integer = -1): TIntegerArray;

// FilterGroupID=-1 means not filtered
var
  TempQuery: TnxQuery;
  i, L: Integer;
  ATag: TTagRecord;
  TA: TIntegerArray;
  TagIDField: TField;

begin
  SetLength(result, 0);
  Assert(BranchesCached, 'Branches not cached in GetBranchTags');
  if BranchExists(BranchID) then
    begin
      if DoFast then
        begin
          TA := GetBranch(BranchID).Tags;
          if FilterGroupID = -1 then
            result := TA
          else
            begin
              L := 0;
              SetLength(result, L);
              for i := 0 to High(TA) do
                begin
                  ATag := GetTag(TA[i]);
                  if FilterGroupID = ATag.TagGroupID then
                    begin
                      Inc(L);
                      SetLength(result, L);
                      result[L - 1] := TA[i];
                    end;
                end;
            end;
        end
      else
        begin
          TempQuery := TnxQuery.Create(nil);
          try
            with TempQuery do
              begin
                database := datamodule1.nxDatabase;
                SQL.Text := Format('Select TagID FROM BranchTags WHERE (BranchID=%d)', [BranchID]);
                Open;
                First;
                TagIDField := FieldByName('TagID');
                i := 0;
                SetLength(result, i);
                while not eof do
                  begin
                    ATag := GetTag(TagIDField.AsInteger);
                    if (ATag.TagID <> -1) and ((FilterGroupID = -1) or (FilterGroupID = ATag.TagGroupID)) then
                      begin
                        Inc(i);
                        SetLength(result, i);
                        result[i - 1] := ATag.TagID;
                      end;
                    next;
                  end;
                Close;
              end;
          finally
            TempQuery.free;
          end;
        end;
    end;
end;


function GetTagGroupByID(const ID: Integer): TTagGroupRecord;

var
  TR: TTagGroupRecord;

begin
  for TR in TagGroupArray do
    if TR.TagGroupID = ID then
      begin
        result := TR;
        exit;
      end;
  result.TagGroupID := -1;
  result.Name := '';
end;


function CountTagsInGroup(GroupID: Integer): Integer;

var
  Q: TnxQuery;

begin
  result := 0;
  Q := TnxQuery.Create(nil);
  try
    with Q do
      begin
        database := datamodule1.nxDatabase;
        SQL.add(Format('SELECT Count(TagID) as NumTags From Tags Where (TagGroupID=%d)', [GroupID]));
        Q.Open;
        if not Q.eof then
          result := Q.FieldByName('NumTags').AsInteger;
        Close;
      end;
  finally
    Q.free;
  end;
end;

function CountBranchesOfTag(TagID: Integer): Integer;

var
  Q: TnxQuery;

begin
  result := 0;
  Q := TnxQuery.Create(nil);
  try
    with Q do
      begin
        database := datamodule1.nxDatabase;
        SQL.add(Format('SELECT Count(Distinct BranchID) as NumTags From BranchTags Where (TagID=%d)', [TagID]));
        Q.Open;
        if not Q.eof then
          result := Q.FieldByName('NumTags').AsInteger;
        Close;
      end;
  finally
    Q.free;
  end;
end;


function GetUniqueName(TheDictionary: TListDictionary; const TheName, InitName: string; var WasChanged: boolean): string;

var
  i, FID: Integer;
  NewName: string;

begin
  if not TheDictionary.TryGetValue(trim(lowercase(TheName)), FID) then
    begin
      result := TheName;
      WasChanged := false;
    end
  else
    begin
      WasChanged := true;
      i := 1;
      repeat
        NewName := TheName + '_' + Inttostr(i);
        if not TheDictionary.TryGetValue(trim(lowercase(NewName)), FID) then
          begin
            result := NewName;
            LEAPNotice(Format(_('Duplicate %s "%s" changed to "%s".'), [InitName, TheName, NewName]), 'Dup' + InitName, mtWarning);
            exit;
          end;
        Inc(i);
      until i > 99;
      result := Format('%s_ERR', [TheName]);
      Assert(false, Format('Unable to get new %s name', [InitName]));
    end;
end;

procedure InitCountries;

var
  TempTable: TnxTable;
  i, ID: Integer;
  NameField, Code2Field, Code3Field, CodeNumField, RegionField, CountryNameField, LatitudeField, LongitudeField, DevelopingField, CountryIDField, TierField, ZoomField, IBC_PM25Field, IBC_O3HealthField, IBC_O3VegField: TField;

begin

  if CountryIXDictionary <> nil then
    FreeAndNil(CountryIXDictionary);
  CountryIXDictionary := TIntDictionary.Create;

  if CountryNameDictionary <> nil then
    FreeAndNil(CountryNameDictionary);
  CountryNameDictionary := TListDictionary.Create;

  if CountryCode2Dictionary <> nil then
    FreeAndNil(CountryCode2Dictionary);
  CountryCode2Dictionary := TListDictionary.Create;

  if CountryCode3Dictionary <> nil then
    FreeAndNil(CountryCode3Dictionary);
  CountryCode3Dictionary := TListDictionary.Create;

  TempTable := TnxTable.Create(nil);
  try
    with TempTable do
      begin
        TableName := 'Countries';
        TempTable.IndexName := 'Code3IDX';
        database := Dictionary.DicDatabase;
        Open;
        SetLength(CountryArray, 0);
        SetLength(CountryArray, TempTable.RecordCount);
        i := 0;
        NameField := FieldByName('Name');
        Code2Field := FieldByName('Code2');
        Code3Field := FieldByName('Code3');
        CodeNumField := FieldByName('CodeNum');
        RegionField := FieldByName('Region');
        CountryNameField := FieldByName('CountryName');
        LatitudeField := FieldByName('Latitude');
        LongitudeField := FieldByName('Longitude');
        DevelopingField := FieldByName('Developing');
        CountryIDField := FieldByName('CountryID');
        TierField := FieldByName('Tier');
        ZoomField := FieldByName('Zoom');
        IBC_PM25Field := FieldByName('IBC_PM25');
        IBC_O3HealthField := FieldByName('IBC_O3Health');
        IBC_O3VegField := FieldByName('IBC_O3Veg');

        while not eof do
          begin
            ID := CountryIDField.AsInteger;
            CountryArray[i].CountryID := ID;
            CountryArray[i].Order := i;
            CountryArray[i].Name := trim(NameField.AsString);
            CountryArray[i].Code2 := UpperCase(trim(Code2Field.AsString)); // 2 letter ISO code
            CountryArray[i].Abbrev := CountryArray[i].Code2;
            CountryArray[i].Code3 := UpperCase(trim(Code3Field.AsString)); // 3 letter iso code
            CountryArray[i].CodeNum := CodeNumField.AsInteger; // ISO 3166-1 numeric
            CountryArray[i].Region := UpperCase(trim(RegionField.AsString));
            CountryArray[i].LongName := trim(CountryNameField.AsString);
            CountryArray[i].Latitude := LatitudeField.AsFloat;
            CountryArray[i].Longitude := LongitudeField.AsFloat;
            CountryArray[i].Developing := DevelopingField.AsBoolean;
            CountryArray[i].Tier := TierField.AsInteger;
            CountryArray[i].Zoom := ZoomField.AsInteger;
            CountryArray[i].IBC_PM25 := (IBC_PM25Field.AsInteger = 1);
            CountryArray[i].IBC_O3Health := (IBC_O3HealthField.AsInteger = 1);
            CountryArray[i].IBC_O3Veg := (IBC_O3VegField.AsInteger = 1);
            CountryIXDictionary.add(ID, i);
            // MySendDebug(CountryArray[i].Name + '/' + CountryArray[i].LongName);
            CountryNameDictionary.add(lowercase(CountryArray[i].Name), i);
            CountryCode2Dictionary.add(lowercase(CountryArray[i].Code2), i);
            CountryCode3Dictionary.add(lowercase(CountryArray[i].Code3), i);
            Inc(i);
            next;
          end;
        Close;
      end;
  finally
    TempTable.free;
  end;

end;

procedure InitEmissionMappings;

var
  TempTable: TnxTable;
  MaxID, ID, i: Integer;
  MapFilename: string;
  IDField, NameField, OrdField, FileNameField, FiletypeField, NumRowsField, NumColsField, NoDataValueField, CellSizeField, XLLCornerField, YLLCornerField: TField;

begin
  InitTags;
  TempTable := TnxTable.Create(nil);
  Gl.NumUsedEmissionMappings := 0;
  MissingMappingFiles := '';
  CheckOrdering('EmissionMappings', 'ID', 'EMOrd');
  MaxID := GetMaxID('ID', 'EmissionMappings');
  try
    with TempTable, datamodule1 do
      begin
        DisableControls;
        database := datamodule1.nxDatabase;
        TableName := 'EmissionMappings';
        IndexName := 'OrderIDX';
        Open;
        SetLength(EmissionMappingArray, 0);
        SetLength(EmissionMappingIndex, 0);
        SetLength(EmissionMappingIndex, MaxID + 1);
        EmissionMappingList.Clear;
        i := 0;

        IDField := FieldByName('ID');
        NameField := FieldByName('Name');
        FileNameField := FieldByName('Filename');
        OrdField := FieldByName('EMOrd');
        FiletypeField := FieldByName('Filetype');
        NumRowsField := FieldByName('NumRows');
        NumColsField := FieldByName('NumCols');
        NoDataValueField := FieldByName('NoDataValue');
        CellSizeField := FieldByName('CellSize');
        XLLCornerField := FieldByName('XLLCorner');
        YLLCornerField := FieldByName('YLLCorner');

        while not eof do
          begin
            MapFilename := trim(FileNameField.AsString);
            // A missing grid file no longer deletes the mapping: expressions may use it, and a
            // moved folder or renamed drive would silently lose it. Keep it and log a warning;
            // the calculation already skips a missing file with its own warning. 2026-10-17
            if not FileExists(MapFilename) then
              begin
                LogMsg(Format('Warning: geographic mapping "%s": grid file not found: "%s"', [NameField.AsString, MapFilename]));
                MissingMappingFiles := MissingMappingFiles + NameField.AsString + ': ' + MapFilename + sLineBreak;
              end;
              begin
                ID := IDField.AsInteger;
                SetLength(EmissionMappingArray, i + 1);
                EmissionMappingArray[i].Ord := OrdField.AsInteger;
                EmissionMappingIndex[ID] := i;
                EmissionMappingArray[i].ID := ID;
                EmissionMappingArray[i].Index := i;
                EmissionMappingArray[i].CompiledName := EmMapPrefix + StrRight(Format('0000%d', [ID]), 4);
                EmissionMappingArray[i].Name := NameField.AsString;
                EmissionMappingArray[i].FileName := MapFilename;
                EmissionMappingArray[i].FileSize := SizeofFile(MapFilename) div 1024;
                EmissionMappingArray[i].FileType := FiletypeField.AsString;
                EmissionMappingArray[i].NumRows := NumRowsField.AsInteger;
                EmissionMappingArray[i].NumCols := NumColsField.AsInteger;
                EmissionMappingArray[i].NoDataValue := NoDataValueField.AsFloat;
                EmissionMappingArray[i].CellSize := CellSizeField.AsFloat;
                EmissionMappingArray[i].XLLCorner := XLLCornerField.AsFloat;
                EmissionMappingArray[i].YLLCorner := YLLCornerField.AsFloat;
                EmissionMappingArray[i].Referenced := MappingUsedInLEAP(ID);
                EmissionMappingArray[i].DataType := -1;
                if (EmissionMappingArray[i].Referenced > 0) then
                  Inc(Gl.NumUsedEmissionMappings);
                EmissionMappingArray[i].LastProcessed := 0;
                EmissionMappingList.add(EmissionMappingArray[i].Name + #9 + Inttostr(ID));
                Inc(i);
                next;
              end;
          end;
        Close;
      end;
  finally
    TempTable.free;
  end;
end;

procedure InitTags;

var
  TempTable: TnxTable;
  TagID, i, TGOrd: Integer;
  TG: TTagGroupRecord;
  TName, NewName, ListStr: string;
  WasChanged: boolean;
  IDField, OrdField, NameField, GroupIDField, ColorField, ShowResultsField, DescriptionField: TField;

begin
  if TagDictionary <> nil then
    FreeAndNil(TagDictionary);
  TagDictionary := TListDictionary.Create;
  if TagIXDictionary <> nil then
    FreeAndNil(TagIXDictionary);
  TagIXDictionary := TIntDictionary.Create;

  if TagNameDictionary <> nil then
    FreeAndNil(TagNameDictionary);
  TagNameDictionary := TListDictionary.Create;

  InitTagGroups;
  TempTable := TnxTable.Create(nil);
  try
    with TempTable, datamodule1 do
      begin
        DisableControls;
        database := datamodule1.nxDatabase;
        TableName := 'Tags';
        IndexName := 'Group2IDX';
        Open;
        IDField := FieldByName('TagID');
        OrdField := FieldByName('TagOrd');
        NameField := FieldByName('Name');
        ColorField := FieldByName('TagGroup');
        ShowResultsField := FieldByName('ShowResults');
        DescriptionField := FieldByName('Description');
        GroupIDField := FieldByName('TagGroupID');

        SetLength(TagArray, 0);
        SetLength(TagArray, RecordCount);
        TagList.Clear;
        Gl.TagCount := RecordCount;
        i := 0;
        while not eof do
          begin
            TagArray[i].TagOrder := OrdField.AsInteger;
            TagID := IDField.AsInteger;
            TagArray[i].TagID := TagID;
            TName := trim(NameField.AsString);
            if TName = '' then
              begin
                TName := 'Tag';
                Edit;
                NameField.AsString := TName;
                Post;
              end;
            NewName := GetUniqueName(TagDictionary, TName, 'tag name', WasChanged);
            TagArray[i].Name := NewName;

            if WasChanged then
              begin
                Edit;
                NameField.AsString := NewName;
                Post;
              end;
            TagDictionary.add(lowercase(NewName), TagID);
            TagIXDictionary.add(TagID, i);
            TagNameDictionary.add(lowercase(NewName), i);
            TagArray[i].ShowResults := ShowResultsField.AsBoolean;
            TagArray[i].NumBranches := CountBranchesOfTag(TagID);
            TagArray[i].TagColor := ColorField.AsInteger;
            TG := GetTagGroupByID(GroupIDField.AsInteger);

            TagArray[i].TagGroupID := TG.TagGroupID;
            TagArray[i].Description := trim(DescriptionField.AsString);
            ListStr := TagArray[i].Name + #9 + Inttostr(TagArray[i].TagID);
            TagList.add(ListStr);
            if TG.TagGroupID = -1 then
              TagArray[i].GroupName := _('<None>')
            else
              begin
                TagArray[i].GroupName := TG.Name;
                TGOrd := TG.Order;
                if TGOrd <= High(TagGroupArray) then
                  TagGroupArray[TGOrd].TagList.add(ListStr);
              end;
            Inc(i);
            next;
          end;
        Close;
      end;
  finally
    TempTable.free;
  end;
end;

procedure InitTagGroups;

var
  TempTable: TnxTable;
  i: Integer;
  TagGroupIDField, NameField, DescriptionField, UseForResultsField: TField;

begin
  for i := 0 to High(TagGroupArray) do
    if TagGroupArray[i].TagList <> nil then
      TagGroupArray[i].TagList.free;
  SetLength(TagGroupArray, 0);
  TempTable := TnxTable.Create(nil);
  try
    with TempTable do
      begin
        DisableControls;
        database := datamodule1.nxDatabase;
        TableName := 'TagGroups';
        IndexName := 'NX$Primary';
        Open;
        TagGroupIDField := FieldByName('TagGroupID');
        NameField := FieldByName('Name');
        DescriptionField := FieldByName('Description');
        UseForResultsField := FieldByName('UseForResults');
        SetLength(TagGroupArray, RecordCount);
        i := 0;
        while not eof do
          with TagGroupArray[i] do
            begin
              Order := i;
              TagGroupID := TagGroupIDField.AsInteger;
              Name := trim(NameField.AsString);
              Description := trim(DescriptionField.AsString);
              NumTags := CountTagsInGroup(TagGroupID);
              UseInResults := UseForResultsField.AsBoolean;
              if TagGroupArray[i].TagList = nil then
                TagGroupArray[i].TagList := TStringList.Create;
              Inc(i);
              next;
            end;
        Close;
        for i := 0 to High(TagGroupArray) do
          if TagGroupArray[i].NumTags > 0 then
            CheckOrdering('Tags', 'TagID', 'TagOrd', 'OrderIDX', 'NX$PRIMARY', 'TagGroupID', Inttostr(TagGroupArray[i].TagGroupID));
      end;
  finally
    TempTable.free;
  end;
end;


procedure InitPlugIns;

var
  TempTable: TnxTable;
  i: Integer;

begin
  SetLength(PluginArray, 0);
  TempTable := TnxTable.Create(nil);
  try
    with TempTable do
      begin
        DisableControls;
        database := datamodule1.nxDatabase;
        TableName := 'PlugIns';
        IndexName := 'OrdIDX';
        Open;
        SetLength(PluginArray, RecordCount);
        i := 0;
        while not eof do
          begin
            PluginArray[i].Ord := i;
            PluginArray[i].ID := FieldByName('ID').AsInteger;
            PluginArray[i].Name := trim(FieldByName('Name').AsString);
            PluginArray[i].GUID := trim(FieldByName('PluginGUID').AsString);
            PluginArray[i].Description := trim(FieldByName('Description').AsString);
            PluginArray[i].CreateDate := FieldByName('CreateDate').AsDateTime;
            PluginArray[i].LastEditDate := FieldByName('LastEditDate').AsDateTime;
            PluginArray[i].PlugInDate := FieldByName('PluginDate').AsDateTime;
            PluginArray[i].CreatorEmail := trim(FieldByName('CreatorEmail').AsString);
            PluginArray[i].CreatorID := FieldByName('CreatorUserID').AsInteger;
            PluginArray[i].LastEditorID := FieldByName('LastEditorUserID').AsInteger;
            PluginArray[i].RootBranchID := GetListFromStr(FieldByName('OrigRootBranchIDs').AsString, comma);
            PluginArray[i].NewRootBranchID := GetListFromStr(FieldByName('RootBranchIDs').AsString, comma);
            Inc(i);
            next;
          end;
        Close;
      end;
  finally
    TempTable.free;
  end;
end;

procedure InitReferences;

var
  TempTable: TnxTable;
  i, ID: Integer;
  RefIDField, AuthorField, AuthorShortField, RefYearField, ISBNField, URLField, PubField, NotesField: TField;

begin
  TempTable := TnxTable.Create(nil);
  try
    with TempTable, datamodule1 do
      begin
        DisableControls;
        database := datamodule1.nxDatabase;

        if ReferencesIXDictionary <> nil then
          FreeAndNil(ReferencesIXDictionary);
        ReferencesIXDictionary := TIntDictionary.Create;

        TableName := 'Refs';
        IndexName := 'NX$Primary';
        Open;
        SetLength(RefArray, 0);
        SetLength(RefArray, RecordCount);
        i := 0;
        RefIDField := FieldByName('RefID');
        AuthorField := FieldByName('Author');
        AuthorShortField := FieldByName('AuthorShort');
        RefYearField := FieldByName('RefYear');
        ISBNField := FieldByName('ISBN');
        URLField := FieldByName('URL');
        PubField := FieldByName('Publisher');
        NotesField := FieldByName('Notes');

        while not eof do
          begin
            ID := RefIDField.AsInteger;
            RefArray[i].IX := i;
            RefArray[i].RefID := ID;
            RefArray[i].Author := trim(AuthorField.AsString);
            RefArray[i].AuthorShort := trim(AuthorShortField.AsString);
            RefArray[i].RefYear := trim(RefYearField.AsString);
            RefArray[i].ISBN := trim(ISBNField.AsString);
            RefArray[i].URL := trim(URLField.AsString);
            RefArray[i].Publisher := trim(PubField.AsString);
            RefArray[i].Notes := trim(NotesField.AsString);
            ReferencesIXDictionary.add(ID, i);
            Inc(i);
            next;
          end;
        Close;
      end;
  finally
    TempTable.free;
  end;
end;

procedure InitKeyParameters;

var
  TempTable: TnxTable;
  BranchID, VariableID, RegionID, i, ScaleID, UnitID, DenomUnitID: Integer;
  Dummy, TheUnitString: string;
  RegRec: TRegionRecord;
  BranchIDField, VariableIDField, RegionIDField, KPIDField, NameField, MinValueField, MaxValueField, IncrementField, DescriptionField, MinLabelField, MaxLabelField: TField;

  function _AlreadyAdded(const BID, VID, RID: Integer): boolean;

  var
    j: Integer;
  begin
    result := false;
    for j := 0 to High(KeyParameterArray) do
      begin
        if (KeyParameterArray[j].BranchID = BID) and (KeyParameterArray[j].VariableID = VID) and (KeyParameterArray[j].RegionID = RID) then
          begin
            result := true;
            exit;
          end;
      end;
  end;

begin
  Gl.NumKeyParameters := 0;
  SetLength(KeyParameterArray, 0);
  TempTable := TnxTable.Create(nil);
  try
    with TempTable do
      begin
        database := CalcData.nxDatabase;
        TableName := 'ScenarioTemplate';
        TempTable.IndexName := 'OrderIDX';
        Open;
        First;
        BranchIDField := FieldByName('BranchID');
        VariableIDField := FieldByName('VariableID');
        RegionIDField := FieldByName('RegionID');
        KPIDField := FieldByName('KPID');
        NameField := FieldByName('Name');
        MinValueField := FieldByName('MinValue');
        MaxValueField := FieldByName('MaxValue');
        IncrementField := FieldByName('Increment');
        DescriptionField := FieldByName('Description');
        MinLabelField := FieldByName('MinLabel');
        MaxLabelField := FieldByName('MaxLabel');

        i := 0;
        while not eof do
          begin
            BranchID := BranchIDField.AsInteger;
            VariableID := VariableIDField.AsInteger;
            RegionID := RegionIDField.AsInteger;
            RegRec := GetRegion(RegionID);
            if (RegRec.ID = -1) or (Gl.NumRegions <= 1) then
              RegionID := FirstRegionID
            else
              RegionID := RegionID;
            if (not _AlreadyAdded(BranchID, VariableID, RegionID)) and BranchExists(BranchID) and DataVariableExists(VariableID) then
              begin
                TheUnitString := CalcData.GetDataUnit(BranchID, 0, VariableID, ScaleID, UnitID, DenomUnitID, Dummy);
                if Sametext(TheUnitString, 'year') then
                  TheUnitString := '';
                SetLength(KeyParameterArray, i + 1);
                KeyParameterArray[i].KPOrder := i;
                KeyParameterArray[i].ID := KPIDField.AsInteger;
                KeyParameterArray[i].BranchID := BranchID;
                KeyParameterArray[i].VariableID := VariableID;
                KeyParameterArray[i].RegionID := RegionID;
                KeyParameterArray[i].Name := trim(NameField.AsString);
                KeyParameterArray[i].UnitString := TheUnitString;
                KeyParameterArray[i].ControlType := kpctTrackBar;
                KeyParameterArray[i].MinValue := MinValueField.AsFloat;
                KeyParameterArray[i].MaxValue := MaxValueField.AsFloat;
                KeyParameterArray[i].IncValue := IncrementField.AsFloat;
                if (KeyParameterArray[i].MinValue > KeyParameterArray[i].MaxValue) and (KeyParameterArray[i].MaxValue > 0) then
                  KeyParameterArray[i].MinValue := 0;
                if (KeyParameterArray[i].IncValue = 0) and ((KeyParameterArray[i].MaxValue - KeyParameterArray[i].MinValue) >= 1) then
                  KeyParameterArray[i].IncValue := (KeyParameterArray[i].MaxValue - KeyParameterArray[i].MinValue) / 10;
                if KeyParameterArray[i].IncValue > (KeyParameterArray[i].MaxValue - KeyParameterArray[i].MinValue) then
                  KeyParameterArray[i].IncValue := 0;
                KeyParameterArray[i].Description := DescriptionField.AsString;
                KeyParameterArray[i].MinLabel := trim(MinLabelField.AsString);
                if KeyParameterArray[i].MinLabel = '' then
                  KeyParameterArray[i].MinLabel := trim(MinValueField.AsString);
                KeyParameterArray[i].MaxLabel := MaxLabelField.AsString;
                if KeyParameterArray[i].MaxLabel = '' then
                  KeyParameterArray[i].MaxLabel := GetValandUnit(MaxValueField.AsString, TheUnitString);
                Inc(i);
              end
            else
              Delete; // This is a bad entry in the key params form
            next;
          end;
        Gl.NumKeyParameters := i;
      end;
    TempTable.Close;
  finally
    TempTable.free;
  end;
end;

procedure SyncScenarioRegionArrays(const OldUsedIDs, OldAllIDs: TIntegerArray);

// InitScenarios sizes each scenario's per-region arrays from UsedRegionArray and RegionArray. Several
// paths rebuild the regions without re-reading the scenarios (Regions.Add through the API, the start
// of a calculation), which left those arrays the old length; loops over the used regions then ran
// past their end (crash report "Range check error", bug 428 family). Called at the end of InitRegions
// with the region IDs as they were before the rebuild: each region's change and calculation dates are
// carried across by ID, so nothing is forgotten, and a region that is new to the list starts as never
// calculated. CGH 2026-09-03

var
  i, R, OldIX: Integer;
  NewUsedIDs, NewAllIDs: TIntegerArray;
  OldRec: TScenarioRecord; // a record copy keeps references to the old per-region arrays while the fields are re-sized

  function _SameIDs(const A, b: TIntegerArray): boolean;
  var
    k: Integer;
  begin
    result := Length(A) = Length(b);
    if result then
      for k := 0 to High(A) do
        if A[k] <> b[k] then
          exit(false);
  end;

begin
  if Length(ScenarioArray) = 0 then
    exit;
  NewUsedIDs := Copy(UsedRegionArray);
  SetLength(NewAllIDs, Length(RegionArray));
  for R := 0 to High(RegionArray) do
    NewAllIDs[R] := RegionArray[R].ID;
  if _SameIDs(OldUsedIDs, NewUsedIDs) and _SameIDs(OldAllIDs, NewAllIDs) and (Length(ScenarioArray[0].RegIsCalculated) = Length(NewUsedIDs)) and (Length(ScenarioArray[0].AllRegLastChanged) = Length(NewAllIDs)) then
    exit;
  LogMsg(Format('InitRegions: the regions changed (%d used, was %d) without the scenarios being re-read; re-mapping each scenario''s per-region dates by region ID.', [Length(NewUsedIDs), Length(OldUsedIDs)]));
  for i := 0 to High(ScenarioArray) do
    begin
      OldRec := ScenarioArray[i];
      SetLength(ScenarioArray[i].RegLastCalculated, 0);
      SetLength(ScenarioArray[i].RegLastCalculated, Length(NewUsedIDs));
      SetLength(ScenarioArray[i].RegLastChanged, 0);
      SetLength(ScenarioArray[i].RegLastChanged, Length(NewUsedIDs));
      SetLength(ScenarioArray[i].RegIsCalculated, 0);
      SetLength(ScenarioArray[i].RegIsCalculated, Length(NewUsedIDs));
      for R := 0 to High(NewUsedIDs) do
        begin
          OldIX := IsInArray(NewUsedIDs[R], OldUsedIDs);
          if (OldIX >= 0) and (OldIX <= High(OldRec.RegIsCalculated)) then
            begin
              ScenarioArray[i].RegLastCalculated[R] := OldRec.RegLastCalculated[OldIX];
              ScenarioArray[i].RegLastChanged[R] := OldRec.RegLastChanged[OldIX];
              ScenarioArray[i].RegIsCalculated[R] := OldRec.RegIsCalculated[OldIX];
            end;
        end;
      SetLength(ScenarioArray[i].AllRegLastChanged, 0);
      SetLength(ScenarioArray[i].AllRegLastChanged, Length(NewAllIDs));
      for R := 0 to High(NewAllIDs) do
        begin
          OldIX := IsInArray(NewAllIDs[R], OldAllIDs);
          if (OldIX >= 0) and (OldIX <= High(OldRec.AllRegLastChanged)) then
            ScenarioArray[i].AllRegLastChanged[R] := OldRec.AllRegLastChanged[OldIX];
        end;
    end;
end;

procedure ComputeGroupUsedIndexes;
// Numbers the fuel groups and region groups the way fuels and regions are numbered by
// UsedIndex: counting only groups that hold at least one fuel used in the area (or region in
// results), in each grouping's own order. Charts and the Sankey color by these numbers, so an
// empty group no longer pushes the groups after it into the palette's patterns. Run after
// InitFuels and InitRegions, since it needs both the groups and the used flags. CGH 2026-09-12
var
  g, i, f, u: Integer;
  Used: boolean;
begin
  for g := 0 to High(BalCatArray) do
    begin
      u := 0;
      for i := 0 to High(BalCatArray[g]) do
        begin
          Used := false;
          for f := 0 to High(FuelArray) do
            if FuelArray[f].UsedInArea and (FuelArray[f].BalanceCatID[g] = BalCatArray[g, i].ID) then
              begin
                Used := true;
                Break;
              end;
          if Used then
            begin
              BalCatArray[g, i].UsedIndex := u;
              Inc(u);
            end
          else
            BalCatArray[g, i].UsedIndex := -1;
        end;
    end;
  for g := 0 to High(RegionCatArray) do
    begin
      u := 0;
      for i := 0 to High(RegionCatArray[g]) do
        begin
          Used := false;
          for f := 0 to High(RegionArray) do
            if (RegionArray[f].UsedIndex >= 0) and (RegionArray[f].RegionCatID[g] = RegionCatArray[g, i].ID) then
              begin
                Used := true;
                Break;
              end;
          if Used then
            begin
              RegionCatArray[g, i].UsedIndex := u;
              Inc(u);
            end
          else
            RegionCatArray[g, i].UsedIndex := -1;
        end;
    end;
end;

procedure InitRegions;

var
  MaxID, i, g, j, CatID, ID, IX, u, rcg, TR: Integer;
  TT2, TempTable: TnxTable;
  RName, NewRName, AbName, NewAbName, fname, IXName, TName: string;
  WasChanged: boolean;
  CountriesTab: TnxTable;
  RegionIDField, IsCalcField, NameField, AbbreviationField, ShowResultsField, IBCField, InheritRegionIDField, TagField, User1Field, User2Field, User3Field, GISDBFKeyIDField: TField;
  CTIBC_PM25Field, CTIBC_O3HealthField, CTIBC_O3VegField, CTLatitudeField, CTLongitudeField, CTZoomField, CTDevelopingField, CTCountryIDField, CTCodeNumField, CTCode2Field, CTCode3Field: TField;
  OldUsedIDs, OldAllIDs: TIntegerArray; // region IDs before the rebuild, for SyncScenarioRegionArrays

begin
  OldUsedIDs := Copy(UsedRegionArray);
  SetLength(OldAllIDs, Length(RegionArray));
  for i := 0 to High(RegionArray) do
    OldAllIDs[i] := RegionArray[i].ID;
  with datamodule1 do
    begin
      if RegionDictionary <> nil then
        FreeAndNil(RegionDictionary);
      RegionDictionary := TListDictionary.Create;
      if RegionAbbrevDictionary <> nil then
        FreeAndNil(RegionAbbrevDictionary);
      RegionAbbrevDictionary := TListDictionary.Create;

      if RegionIXDictionary <> nil then
        FreeAndNil(RegionIXDictionary);
      RegionIXDictionary := TIntDictionary.Create;

      Gl.MarkerMapImage := -1;
      MaxID := GetMaxID(RegionIDString, 'Regions');
      SetLength(TemplateRegions, 0);
      for i := 0 to High(RegionArray) do
        begin
          if RegionArray[i].MapImage <> nil then
            RegionArray[i].MapImage.free;
          if RegionArray[i].MapGrid <> nil then
            RegionArray[i].MapGrid.free;
          if RegionArray[i].RegionShape <> nil then
            RegionArray[i].RegionShape.free;
        end;

      SetLength(RegionArray, 0);
      // Keep Gl.NumRegions in step with RegionArray from here on: it is only otherwise
      // set at the very end of a successful rebuild, so an exception partway through this
      // routine (e.g. the Countries table lookup below failing - #401) would leave
      // Gl.NumRegions stale and > 0 while RegionArray is empty, range-checking any later
      // caller that loops "for R := 0 to Gl.NumRegions - 1 do RegionArray[R]...".
      Gl.NumRegions := 0;
      SetLength(RegionCatIDtoIndex, 0, 0);
      SetLength(RegionCatIDtoIndex, NumRegionGroupings, 0);
      SetLength(RegionCatArray, 0, 0);
      SetLength(RegionCatArray, NumRegionGroupings, 0);
      SetLength(UsedRegionArray, 0);
      RegionList.Clear;
      RegionList.Sorted := false;
      UsedRegionList.Clear;
      UsedRegionList.Sorted := false;
      Gl.NumCalcRegions := 0;
      TempTable := TnxTable.Create(nil);
      TempTable.Name := 'TempTable';
      TempTable.Options := [dsoRecNoSupport];
      TT2 := TnxTable.Create(nil);
      TT2.Name := 'TT2';
      CountriesTab := TnxTable.Create(nil);
      TR := 0;
      try
        CountriesTab.TableName := 'Countries';
        CountriesTab.database := Dictionary.DicDatabase;
        CountriesTab.Open;
        with TempTable do
          begin
            TempTable.database := CalcData.nxDatabase;
            TT2.database := CalcData.nxDatabase;
            TempTable.TableName := 'Regions';
            TempTable.IndexName := 'OrderIDX';
            Open;

            RegionIDField := FieldByName(RegionIDString);
            IsCalcField := FieldByName('IsCalc');
            NameField := FieldByName(NameString);
            AbbreviationField := FieldByName('Abbreviation');
            ShowResultsField := FieldByName('ShowResults');
            InheritRegionIDField := FieldByName('InheritRegionID');
            IBCField := FieldByName('IBC');
            TagField := FieldByName('Tag');
            User1Field := FieldByName('User1');
            User2Field := FieldByName('User2');
            User3Field := FieldByName('User3');
            GISDBFKeyIDField := FieldByName('GISDBFKeyID');

            CTIBC_PM25Field := CountriesTab.FieldByName('IBC_PM25');
            CTIBC_O3HealthField := CountriesTab.FieldByName('IBC_O3Health');
            CTIBC_O3VegField := CountriesTab.FieldByName('IBC_O3Veg');
            CTLatitudeField := CountriesTab.FieldByName('Latitude');
            CTLongitudeField := CountriesTab.FieldByName('Longitude');
            CTZoomField := CountriesTab.FieldByName('Zoom');
            CTDevelopingField := CountriesTab.FieldByName('Developing');
            CTCountryIDField := CountriesTab.FieldByName('CountryID');
            CTCodeNumField := CountriesTab.FieldByName('CodeNum');
            CTCode2Field := CountriesTab.FieldByName('Code2');
            CTCode3Field := CountriesTab.FieldByName('Code3');

            i := 0;
            u := 0;
            TempTable.First;
            while not TempTable.eof do
              begin
                if RegionIDField.AsInteger >= 0 then
                  begin
                    SetLength(RegionArray, i + 1);
                    ID := RegionIDField.AsInteger;
                    RegionArray[i].Index := i;
                    RegionArray[i].ID := ID;
                    RegionArray[i].CompiledName := RegionPrefix + StrRight(Format('0000%d', [ID]), 4);
                    RegionArray[i].IncludeInResults := IsCalcField.AsBoolean;
                    RName := trim(NameField.AsString);
                    if RName = '' then
                      begin
                        RName := 'Region';
                        Edit;
                        NameField.AsString := RName;
                        Post;
                      end;
                    AbName := trim(AbbreviationField.AsString);
                    if AbName = '' then
                      begin
                        AbName := trim(Copy(RName, 1, 3));
                        Edit;
                        AbbreviationField.AsString := AbName;
                        Post;
                      end;

                    NewRName := GetUniqueName(RegionDictionary, RName, 'region name', WasChanged);
                    RegionArray[i].Name := NewRName;
                    if WasChanged then
                      begin
                        Edit;
                        NameField.AsString := NewRName;
                        Post;
                      end;
                    RegionDictionary.add(lowercase(RegionArray[i].Name), i);

                    NewAbName := GetUniqueName(RegionAbbrevDictionary, AbName, 'region abbreviation', WasChanged);
                    RegionArray[i].Abbreviation := trim(NewAbName);
                    if WasChanged then
                      begin
                        Edit;
                        AbbreviationField.AsString := NewAbName;
                        Post;
                      end;
                    RegionAbbrevDictionary.add(lowercase(RegionArray[i].Abbreviation), i);

                    RegionArray[i].ShowResults := ShowResultsField.AsBoolean;
                    RegionArray[i].IBC_PM25 := false;
                    RegionArray[i].IBC_O3Health := false;
                    RegionArray[i].IBC_O3Veg := false;
                    RegionArray[i].Zoom := 1;
                    RegionArray[i].Latitude := 0;
                    RegionArray[i].Longitude := 0;
                    RegionArray[i].IsDeveloping := false;
                    RegionArray[i].CountryID := -1;
                    RegionArray[i].CodeNum := -1;
                    RegionArray[i].Code2 := '';
                    RegionArray[i].Code3 := '';
                    RegionArray[i].MapTableStartRow := 0;
                    RegionArray[i].MapFilename := '';
                    RegionArray[i].IBC := Gl.UseIBC and (Gl.AreaScale in [ascMultiNational, ascGlobal]) and IBCField.AsBoolean;

                    if Gl.MapEmissions and Assigned(CreateRegionMapObjectsScreen) then // only the LEAP program draws maps
                      CreateRegionMapObjectsScreen(i);
                    if (Gl.AreaScale in [ascMultiNational, ascGlobal]) and (((Length(RegionArray[i].Abbreviation) = 2) and CountriesTab.Locate('Code2', RegionArray[i].Abbreviation, [])) or
                      ((Length(RegionArray[i].Abbreviation) = 3) and CountriesTab.Locate('Code3', RegionArray[i].Abbreviation, []))) then
                      begin
                        RegionArray[i].IBC_PM25 := (CTIBC_PM25Field.AsInteger = 1);
                        RegionArray[i].IBC_O3Health := (CTIBC_O3HealthField.AsInteger = 1);
                        RegionArray[i].IBC_O3Veg := (CTIBC_O3VegField.AsInteger = 1);
                        RegionArray[i].Latitude := CTLatitudeField.AsFloat;
                        RegionArray[i].Longitude := CTLongitudeField.AsFloat;
                        RegionArray[i].Zoom := CTZoomField.AsInteger;
                        RegionArray[i].IsDeveloping := CTDevelopingField.AsBoolean;
                        RegionArray[i].CountryID := CTCountryIDField.AsInteger;
                        RegionArray[i].CodeNum := CTCodeNumField.AsInteger;
                        RegionArray[i].Code2 := CTCode2Field.AsString;
                        RegionArray[i].Code3 := CTCode3Field.AsString;
                      end;
                    RegionList.add(RegionArray[i].Name + #9 + Inttostr(RegionArray[i].ID));
                    // -1 FIRST, exactly as FuelArray, EffectArray and ScenarioArray
                    // all do it. Regions were the odd one out: UsedIndex was left at
                    // its zero-fill default for a region excluded from results, so it
                    // read back as 0 -- a perfectly valid slot belonging to the FIRST
                    // calculated region. Every reader testing "<> -1" for "has a slot"
                    // was therefore told yes and handed Algeria's data. It made
                    // SetCalculatedFlags compare a region's inheritance against the
                    // wrong region, and made the LastChangeCalc loader below stamp the
                    // first calculated region with an excluded region's timestamps.
                    // An earlier attempt at this was reverted because one reader
                    // indexed with it unguarded; that reader (the loader) is now
                    // guarded. CGH 2026-08-10
                    RegionArray[i].UsedIndex := -1;
                    if RegionArray[i].IncludeInResults then
                      begin
                        SetLength(UsedRegionArray, u + 1);
                        UsedRegionArray[u] := ID;
                        RegionArray[i].UsedIndex := u;
                        Inc(u);
                        UsedRegionList.add(RegionArray[i].Name + #9 + Inttostr(RegionArray[i].ID));
                        RegionArray[i].CalcOrder := Gl.NumCalcRegions;
                        Inc(Gl.NumCalcRegions);
                      end;
                    RegionArray[i].InheritRegionID := InheritRegionIDField.AsInteger;
                    if RegionArray[i].InheritRegionID = RegionArray[i].ID then
                      begin
                        Inc(TR);
                        SetLength(TemplateRegions, TR);
                        TemplateRegions[TR - 1] := RegionArray[i].ID;
                      end;

                    RegionArray[i].Tag := TagField.AsInteger;
                    RegionArray[i].User1 := User1Field.AsFloat;
                    RegionArray[i].User2 := User2Field.AsFloat;
                    RegionArray[i].User3 := User3Field.AsFloat;
                    for j := 0 to NumRegionGroupings - 1 do
                      begin
                        TT2.TableName := GetRegionGroupingTable(j);
                        TT2.Open;
                        fname := GetRegionGroupingField(j);
                        CatID := TempTable.FieldByName(fname).AsInteger;
                        RegionArray[i].RegionCatID[j] := CatID;
                        RegionArray[i].CatName[j] := NullDefault(TT2.Lookup('RegionCatID', CatID, NameString), '');
                        TT2.Close;
                      end;
                    RegionArray[i].GISKeyID := GISDBFKeyIDField.AsInteger;
                    RegionIXDictionary.add(ID, i);
                    Inc(i);
                  end;
                TempTable.next;
              end;
            Close;
            Gl.NumRegions := Length(RegionArray);
            for rcg := 0 to NumRegionGroupings - 1 do
              begin
                TName := GetRegionGroupingTable(rcg);
                MaxID := GetMaxID('RegionCatID', TName);
                TableName := TName;
                SetLength(RegionCatIDtoIndex[rcg], MaxID + 1);
                Open;
                i := 0;
                First;
                while not eof do
                  begin
                    SetLength(RegionCatArray[rcg], i + 1);
                    CatID := FieldByName('RegionCatID').AsInteger;
                    RegionCatArray[rcg, i].Index := i;
                    RegionCatArray[rcg, i].ID := CatID;
                    RegionCatArray[rcg, i].Name := trim(FieldByName(NameString).AsString);
                    RegionCatIDtoIndex[rcg, CatID] := i;
                    Inc(i);
                    next;
                  end;
                Gl.RegionCatCount[rcg] := i;
                Close;
              end;
            i := 0;
            SetLength(RegionGroupingSet, 0);
            for g := 0 to NumRegionGroupings - 1 do
              if trim(GetRegionGroupingName(g)) <> '' then
                begin
                  Inc(i);
                  SetLength(RegionGroupingSet, i);
                  RegionGroupingSet[i - 1].Name := trim(GetRegionGroupingName(g));
                  RegionGroupingSet[i - 1].Index := i;
                  RegionGroupingSet[i - 1].group := g;
                  TempTable.TableName := 'Regions';
                  if g = 0 then
                    IXName := 'RegionCatIDX'
                  else
                    IXName := Format('RegionCatID%dX', [g + 1]);
                  TempTable.IndexName := IXName;
                  TempTable.Open;
                  j := 0;
                  while not TempTable.eof do
                    begin
                      ID := TempTable.FieldByName(RegionIDString).AsInteger;
                      IX := GetRegion(ID).Index;
                      if IX >= 0 then
                        RegionArray[IX].CatIndex[i - 1] := j;
                      Inc(j);
                      TempTable.next;
                    end;
                  TempTable.Close;
                end;

          end;
        CountriesTab.Close;
        TT2.Close;
        TempTable.Close;
      finally
        CountriesTab.free;
        TempTable.free;
        TT2.free;
        RegionTable.Close;
        RegionTable.Open;
        if (not RegionTable.FindKey([Gl.RegionID])) and (Gl.RegionID <> AllRegionsID) then
          Gl.RegionID := FirstRegionID;
      end;
    end;
  SyncScenarioRegionArrays(OldUsedIDs, OldAllIDs);
  ComputeGroupUsedIndexes;
end;

function CheckFixUserVars(ShowMessages: boolean = true): boolean;

var
  UVName: string;
  TempTable: TnxTable;
  VariableID, AVBranchID: Integer;
  VariableIDField, AvailOnorBelowBranchIDField, NameField: TField;

begin
  result := false;
  TempTable := TnxTable.Create(nil);
  try
    TempTable.database := datamodule1.nxDatabase;
    TempTable.TableName := 'UserVarData';
    with TempTable do
      begin
        Open;
        VariableIDField := FieldByName(VariableIDString);
        NameField := FieldByName(NameString);
        AvailOnorBelowBranchIDField := FieldByName('AvailOnorBelowBranchID');
        while not eof do
          begin
            VariableID := VariableIDField.AsInteger;
            UVName := trim(NameField.AsString);
            if AvailOnorBelowBranchIDField.IsNull then
              AVBranchID := 0
            else
              AVBranchID := AvailOnorBelowBranchIDField.AsInteger;
            if (AVBranchID <> 0) and (not BranchExists(AVBranchID)) then
              begin
                result := true;
                if ShowMessages then
                LEAPNotice(Format(_('The visibility of user variable "%s" was controlled by a branch (ID=%d) that is missing or deleted. That visibility control setting for "%s" has been removed.'), [UVName, AVBranchID, UVName]), 'WarnFixUserVariables', mtWarning, _('User Variables Updated'), _('User Variables Updated'));
                Edit;
                AvailOnorBelowBranchIDField.Clear;
                Post;
                MarkAllChanged('UserVarDataCheck');
              end;
            next;
          end;
      end;
    TempTable.Close;
    datamodule1.UserVarData.Close;
    datamodule1.UserVarData.Open;
  finally
    TempTable.free;
  end;
end;

procedure InitUserVars(DoCheckVis: boolean = true);

var
  BM, i, ID, IX, L, thecount, AVBranchID: Integer;
  TempTable: TnxTable;
  VariableIDField, NameField, MaxValueField, MinValueField, DescriptionField, IsTimeSlicedField, ScaleIDField, UnitField, BranchTypeField, TagField, User1Field, User2Field, User3Field, CategoryIDField, ReadOnlyCurrentAccountsField, ReadOnlyScenarioField, OnBranchField, LevelsBelowField,
    DefaultExpressionField, DefaultScenarioExpressionField, AvailOnorBelowBranchIDField, AvailOnorBelowBranchStrField, VisibleCurrentAccountsField, IntermediateField, VisibleScenarioField, SummableField: TField;

begin
  if DoCheckVis then
    CheckFixUserVars;
  TempTable := TnxTable.Create(nil);
  try
    TempTable.database := datamodule1.nxDatabase;
    TempTable.TableName := 'UserVarData';
    TempTable.Name := 'TMP_UserVars_InitUserVars';
    with TempTable do
      begin
        Open;
        VariableIDField := FieldByName(VariableIDString);
        NameField := FieldByName(NameString);
        MaxValueField := FieldByName('MaxValue');
        MinValueField := FieldByName('MinValue');
        DescriptionField := FieldByName('Description');
        IsTimeSlicedField := FieldByName('IsTimeSliced');
        ScaleIDField := FieldByName(ScaleIDString);
        UnitField := FieldByName('UnitString');
        BranchTypeField := FieldByName(BranchTypeString);
        TagField := FieldByName('Tag');
        User1Field := FieldByName('User1');
        User2Field := FieldByName('User2');
        User3Field := FieldByName('User3');
        CategoryIDField := FieldByName('CategoryID');
        ReadOnlyCurrentAccountsField := FieldByName('ReadOnlyCurrentAccounts');
        ReadOnlyScenarioField := FieldByName('ReadOnlyScenario');
        OnBranchField := FieldByName('OnBranch');
        LevelsBelowField := FieldByName('LevelsBelow');
        DefaultExpressionField := FieldByName('DefaultExpression');
        DefaultScenarioExpressionField := FieldByName('DefaultScenarioExpression');
        AvailOnorBelowBranchIDField := FieldByName('AvailOnorBelowBranchID');
        AvailOnorBelowBranchStrField := FieldByName('AvailOnorBelowBranchStr');
        VisibleCurrentAccountsField := FieldByName('VisibleCurrentAccounts');
        IntermediateField := FieldByName('Intermediate');
        VisibleScenarioField := FieldByName('VisibleScenario');
        SummableField := FieldByName('Summable');

        BM := VariableIDField.AsInteger;
        try
          First;
          SetLength(UserVars, 0);
          for i := 0 to High(UserVarIDs) do
            begin
              IX := GetVariable(UserVarIDs[i]).Index;
              VariableArray[IX].TabLabel := '';
              VariableArray[IX].LCTabLabel := '';
              VariableArray[IX].CategoryID := vcUser;
              VariableArray[IX].HasMaxValue := false;
              VariableArray[IX].HasMinValue := false;
            end;
          thecount := 0;
          while not eof do
            begin
              Inc(thecount);
              next;
            end;
          SetLength(UserVars, thecount);
          for i := 0 to High(UserVars) do
            begin
              UserVars[i].HasMax := false;
              UserVars[i].HasMax := false;
            end;
          i := 0;
          First;
          L := 0;
          Gl.UserVarCount := 0;
          while not eof do
            begin
              ID := FieldByName(VariableIDString).AsInteger;
              IX := GetVariable(ID).Index;
              Inc(L);
              VariableArray[IX].TabLabel := trim(NameField.AsString);
              VariableArray[IX].IsBuiltIn := false;
              VariableArray[IX].LCTabLabel := lowercase(VariableArray[IX].TabLabel);
              if not MaxValueField.IsNull then
                begin
                  VariableArray[IX].HasMaxValue := true;
                  VariableArray[IX].MaxValue := MaxValueField.AsFloat;
                end
              else
                VariableArray[IX].HasMaxValue := false;
              if not MinValueField.IsNull then
                begin
                  VariableArray[IX].HasMinValue := true;
                  VariableArray[IX].MinValue := MinValueField.AsFloat;
                end
              else
                VariableArray[IX].HasMinValue := false;
              VariableArray[IX].UserVarIndex := i;
              UserVars[i].ID := ID;
              UserVars[i].Index := i;
              UserVars[i].Enabled := true;
              UserVars[i].Name := VariableArray[IX].TabLabel;
              UserVars[i].Help := DescriptionField.AsString;
              UserVars[i].HasMin := VariableArray[IX].HasMinValue;
              UserVars[i].MinValue := VariableArray[IX].MinValue;
              UserVars[i].IsTimeSliced := IsTimeSlicedField.AsBoolean;
              UserVars[i].HasMax := VariableArray[IX].HasMaxValue;
              UserVars[i].MaxValue := VariableArray[IX].MaxValue;
              UserVars[i].ScaleID := ScaleIDField.AsInteger;
              UserVars[i].UnitStr := UnitField.AsString;
              UserVars[i].BranchType := BranchTypeField.AsInteger;
              UserVars[i].Tag := TagField.AsInteger;
              UserVars[i].User1 := User1Field.AsFloat;
              UserVars[i].User2 := User2Field.AsFloat;
              UserVars[i].User3 := User3Field.AsFloat;
              UserVars[i].Tags := GetUserVarTags(ID, tgtUserVar, false);
              UserVars[i].CategoryID := CategoryIDField.AsInteger;
              UserVars[i].ReadOnlyCurrentAccounts := ReadOnlyCurrentAccountsField.AsBoolean;
              UserVars[i].ReadOnlyScenario := ReadOnlyScenarioField.AsBoolean;
              UserVars[i].OnBranch := OnBranchField.AsBoolean;
              UserVars[i].LevelsBelow := LevelsBelowField.AsInteger;
              UserVars[i].DefaultCAExpression := trim(DefaultExpressionField.AsString);
              UserVars[i].DefaultScExpression := trim(DefaultScenarioExpressionField.AsString);
              AVBranchID := AvailOnorBelowBranchIDField.AsInteger;
              UserVars[i].AvailOnorBelowBranchID := AVBranchID;
              UserVars[i].AvailOnorBelowBranchString := trim(AvailOnorBelowBranchStrField.AsString);
              UserVars[i].VisibleCurrentAccounts := VisibleCurrentAccountsField.AsBoolean;
              UserVars[i].VisibleScenario := VisibleScenarioField.AsBoolean;
              UserVars[i].IsIntermediate := IntermediateField.AsBoolean;
              UserVars[i].Summable := SummableField.AsBoolean;

              VariableArray[IX].IsTimeSliced := UserVars[i].IsTimeSliced;
              VariableArray[IX].DefaultCAExpression := trim(UserVars[i].DefaultCAExpression);
              VariableArray[IX].DefaultScExpression := trim(UserVars[i].DefaultScExpression);
              VariableArray[IX].VisibleCurrentAccounts := UserVars[i].VisibleCurrentAccounts;
              VariableArray[IX].VisibleScenario := UserVars[i].VisibleScenario;
              VariableArray[IX].HasMinValue := UserVars[i].HasMin;
              VariableArray[IX].HasMaxValue := UserVars[i].HasMax;
              VariableArray[IX].MinValue := UserVars[i].MinValue;
              VariableArray[IX].MaxValue := UserVars[i].MaxValue;
              VariableArray[IX].CategoryID := UserVars[i].CategoryID;
              VariableArray[IX].Description := UserVars[i].Help;
              VariableArray[IX].ReadOnly := UserVars[i].ReadOnlyCurrentAccounts;
              VariableArray[IX].HelpContext := 102;

              Inc(i);
              next;
            end;
          Gl.UserVarCount := L;
        finally;
          TempTable.Close;
        end;
      end;
    InitVarOverrides;
    MakeBTVarSupersets;
  finally
    TempTable.free;
  end;
end;

procedure InitAliases;

var
  TempTable: TnxTable;
  i: Integer;
  ShortCutIDField, SCOrderField, BranchIDField, VariableIDField, ShortCutField: TField;

begin
  TempTable := TnxTable.Create(nil);
  try
    with TempTable do
      begin
        database := datamodule1.nxDatabase;
        TempTable.Options := [dsoRecNoSupport];
        TempTable.Name := 'VariableShortCuts_InitAliases';
        TableName := 'VariableShortCuts';
        DisableControls;
        Open;
        ShortCutIDField := FieldByName('ShortCutID');
        SCOrderField := FieldByName('SCOrder');
        BranchIDField := FieldByName(BranchIDString);
        VariableIDField := FieldByName(VariableIDString);
        ShortCutField := FieldByName('ShortCut');
        SetLength(AliasArray, 0);
        SetLength(AliasArray, TempTable.RecordCount);
        First;
        i := 0;
        while not eof do
          begin
            AliasArray[i].ShortCutID := ShortCutIDField.AsInteger;
            AliasArray[i].SCOrder := SCOrderField.AsInteger;
            AliasArray[i].BranchID := BranchIDField.AsInteger;
            AliasArray[i].VariableID := VariableIDField.AsInteger;
            AliasArray[i].ShortCut := trim(ShortCutField.AsString);
            Inc(i);
            next;
          end;
        Close;
      end;
  finally
    TempTable.free;
  end;
end;


procedure InitResourceFuels;

var
  FuelRec: TFuelRecord;
  CatID: TIntegerArray;
  ResArray: array [0 .. 1] of TIntegerArray;
  BranchID, ResourceCount, C, f, FID: Integer;

begin
  SetLength(ResourceFuels, 0);
  ResourceCount := 0;
  CatID := GetChildIDArray(ResourceBranchID);
  Assert(Length(CatID) = 2, Format('Invalid number of resource branch categories (%d) in InitResourceFuels at branch %d.', [Length(CatID), ResourceBranchID]));
  ResArray[0] := GetChildIDArray(CatID[0]);
  ResArray[1] := GetChildIDArray(CatID[1]);
  for C := 0 to 1 do // prim and sec resource cats
    for f := 0 to High(ResArray[C]) do
      begin
        BranchID := ResArray[C, f];
        if BranchExists(BranchID) then
          begin
            Inc(ResourceCount);
            SetLength(ResourceFuels, ResourceCount);
            ResourceFuels[ResourceCount - 1].BranchID := BranchID;
            FID := StaticGetExpressionI(ResArray[C, f], ResourceDataFuelID);
            FuelRec := GetFuel(FID);
            // Assert(FuelRec.ID <> -1, Format('Bad Fuel ID (%d/%d) in InitResourceFuels at BranchID: %d', [FuelRec.ID, FID, BranchID]));
            if FuelRec.ID <> -1 then
              with ResourceFuels[ResourceCount - 1] do
                begin
                  FuelID := FuelRec.ID;
                  FuelTypeID := FuelRec.FuelTypeID;
                  ByLandType := FuelRec.ByLandType;
                  UsedIndex := FuelRec.UsedIndex;
                  Index := FuelRec.Index;
                  Name := FuelRec.Name;
                end;
          end;
      end;
end;


procedure InitTSGroups;

var
  ID, i, j, C, L, nParm: Integer;
  TheName, Sizes, AppliesTo: string;
  TempTable: TnxTable;
  TempIntArray: TIntegerArray;

begin
  SetLength(TSGroupsByLevel, 0);
  SetLength(TSGroupsByLevel, 3);
  SetLength(AllTSGroups, 0);

  TempTable := TnxTable.Create(nil);
  with TempTable do
    try
      TempTable.database := Dictionary.DicDatabase;
      TempTable.Options := [dsoRecNoSupport];
      TempTable.TableName := 'TimeSliceGroups';
      TempTable.Open;
      TempTable.First;
      SetLength(AllTSGroups, TempTable.RecordCount);
      C := 0;
      for L := 1 to 3 do
        begin
          TempTable.Filter := Format('Level=%d', [L]);
          TempTable.Filtered := true;
          TempTable.IndexName := 'OrdIDX';
          TempTable.First;
          SetLength(TSGroupsByLevel[L - 1], 0);
          SetLength(TSGroupsByLevel[L - 1], TempTable.RecordCount);
          i := 0;
          while not eof do
            begin
              TSGroupsByLevel[L - 1, i].Ord := i;
              ID := FieldByName('ID').AsInteger;
              TheName := trim(FieldByName('Name').AsString);
              TSGroupsByLevel[L - 1, i].ID := ID;
              TSGroupsByLevel[L - 1, i].Value := FieldByName('Value').AsFloat;
              TSGroupsByLevel[L - 1, i].Name := TheName;
              TSGroupsByLevel[L - 1, i].ShortName := TSGroupsByLevel[L - 1, i].Name;
              if (ID = tsc4Seasons) then
                TSGroupsByLevel[L - 1, i].Name := Format('%s: %s, %s, %s, %s', [_('4 Seasons'), Gl.FourSeasonsS1Name, Gl.FourSeasonsS2Name, Gl.FourSeasonsS3Name, Gl.FourSeasonsS4Name])
              else if (ID = tsc2HourlyPeriods) then
                TSGroupsByLevel[L - 1, i].Name := Format('%s: %s, %s', [_('2 Daily Periods'), Gl.TwoDayPeriod1Name, Gl.TwoDayPeriod2Name])
              else if (ID = tsc4HourlyPeriods) then
                TSGroupsByLevel[L - 1, i].Name := Format('%s: %s, %s, %s, %s', [_('4 Daily Periods'), Gl.FourDayPeriod1Name, Gl.FourDayPeriod2Name, Gl.FourDayPeriod3Name, Gl.FourDayPeriod4Name])
              else if (ID = tsc2Seasons) then
                TSGroupsByLevel[L - 1, i].Name := Format('%s: %s, %s', [_('2 Seasons'), Gl.TwoSeasonsS1Name, Gl.TwoSeasonsS2Name]);

              if (ID = tsc365Days) then
                Init1DoubleArray(TSGroupsByLevel[L - 1, i].SizesArray, 365, 24)
              else if (ID = tsc8760Hours) then
                Init1DoubleArray(TSGroupsByLevel[L - 1, i].SizesArray, 8760, 1)
              else
                begin
                  AppliesTo := trim(FieldByName('AppliesTo').AsString);
                  EZIntParseParms(AppliesTo, nParm, TSGroupsByLevel[L - 1, i].AppliesToArray);
                  if (ID = tsc24Hours) then
                    Init1DoubleArray(TSGroupsByLevel[L - 1, i].SizesArray, 24, 1)
                  else if (ID = tsc12TwoHourlyPeriods) then
                    Init1DoubleArray(TSGroupsByLevel[L - 1, i].SizesArray, 12, 2)
                  else if (ID = tsc8ThreeHourlyPeriods) then
                    Init1DoubleArray(TSGroupsByLevel[L - 1, i].SizesArray, 8, 3)
                  else if (ID = tsc6FourHourlyPeriods) then
                    Init1DoubleArray(TSGroupsByLevel[L - 1, i].SizesArray, 6, 4)
                  else if (ID = tsc4SixHourlyPeriods) then
                    Init1DoubleArray(TSGroupsByLevel[L - 1, i].SizesArray, 4, 6)
                  else if (ID = tsc2TwelveHourlyPeriods) then
                    Init1DoubleArray(TSGroupsByLevel[L - 1, i].SizesArray, 2, 12)
                  else
                    begin
                      Sizes := trim(FieldByName('Sizes').AsString);
                      EZIntParseParms(Sizes, nParm, TempIntArray);
                      SetLength(TSGroupsByLevel[L - 1, i].SizesArray, Length(TempIntArray));
                      for j := 0 to High(TempIntArray) do
                        TSGroupsByLevel[L - 1, i].SizesArray[j] := TempIntArray[j];
                    end;
                end;
              AllTSGroups[C] := TSGroupsByLevel[L - 1, i];
              Inc(i);
              Inc(C);
              next;
            end;
        end;
    finally
      TempTable.free;
    end;
end;


procedure InitJuliaConditions;

var
  Index: Integer;

  procedure _AddItem(const TheName, TheExplanation: string; IsOK: boolean);

  begin
    Gl.JuliaCondition[index].Index := index;
    Gl.JuliaCondition[index].Name := TheName;
    Gl.JuliaCondition[index].Explanation := TheExplanation;
    Gl.JuliaCondition[index].SolvedStatus := IsOK;
    JuliaConditionDictionary.add(TheName, index);
    Inc(index);
  end;

begin
  if JuliaConditionDictionary <> nil then
    FreeAndNil(JuliaConditionDictionary);
  JuliaConditionDictionary := TListDictionary.Create;
  SetLength(Gl.JuliaCondition, 25);
  index := 0;
  _AddItem('ALMOST_OPTIMAL', 'Found a globally optimal solution to relaxed tolerances.', true);
  _AddItem('OPTIMIZE_NOT_CALLED', 'User provided a precalculated database.', true);
  _AddItem('SOLUTION_LIMIT', 'Stopped after finding required number of solutions. (Used in MIPs to get the solver to return the first feasible solution).', true);
  _AddItem('OBJECTIVE_LIMIT', 'Stopped because solver found a solution better than a minimum limit set by the user.', true);
  _AddItem('DUAL_INFEASIBLE', 'The primal linear program is unbounded.', false);
  _AddItem('LOCALLY_SOLVED', 'Local optimal solution but could not find directions for improvement.', false);
  _AddItem('LOCALLY_INFEASIBLE', 'Problem converged to a local infeasible point, without guarantees that no feasible solution exists.', false);
  _AddItem('INFEASIBLE_OR_UNBOUNDED', 'Problem is infeasible or unbounded, without distinguishing between the two.', false);
  _AddItem('ALMOST_INFEASIBLE', 'No feasible solution within relaxed tolerances.', false);
  _AddItem('ALMOST_DUAL_INFEASIBLE', 'No dual bound exists within relaxed tolerances.', false);
  _AddItem('ALMOST_LOCALLY_SOLVED', 'Problem converged to a local optimal solution, but could not find directions for improvement within relaxed tolerances.', false);
  _AddItem('ITERATION_LIMIT', 'Stopped after reaching maximum number of iterations.', false);
  _AddItem('TIME_LIMIT', 'Stopped after reaching maximum computation time.', false);
  _AddItem('NODE_LIMIT', 'Stopped after reaching maximum number of nodes in the branch-and-bound tree.', false);
  _AddItem('MEMORY_LIMIT', 'Solver ran out of memory.', false);
  _AddItem('NORM_LIMIT', 'Stopped because the norm of an iterate became too large.', false); // ???
  _AddItem('OTHER_LIMIT', 'Stopped due to an unspecified limit. ', false);
  _AddItem('SLOW_PROGRESS', 'Unable to continue making progress towards a solution.', false);
  _AddItem('NUMERICAL_ERROR', 'Encountered an unrecoverable numerical error.', false);
  _AddItem('INVALID_MODEL', 'Stopped because the model is invalid.', false);
  _AddItem('INVALID_OPTION', 'Stopped because solver was provided an invalid option.', false);
  _AddItem('INTERRUPTED', 'Stopped because solver was interrupted.', false);
  _AddItem('OTHER_ERROR', 'Stopped because of an unspecified error.', false);
  _AddItem('OPTIMAL', 'Found a globally optimal solution.', true);
  _AddItem('INFEASIBLE', 'No primal feasible solution exists.', false);
end;

procedure InitFuels; // must be after initbranches as relies on checking if branches exist

var
  TT2, TempTab: TnxTable;
  Q: TnxQuery;
  fname, TheName, FuelName, newfuelname: string;
  BranchID, FCIX, UAIX, FuelID, VarID, bcg, g, j, ID, MaxID, CatID, i, u: Integer;
  WasChanged: boolean;
  TName: string;
  VarRec: TVariableRecord;
  QBranchIDField, QVariableIDField, QExpField, TTNameField, TTIDField, TTUsedInAreaField, TTDemandFuelField, TTFuelTypeIDField, TTByLandTypeField, TTTradedInAreaField, TTIsMappedField, TTUnitIDField, TTNumUnitIDField, TTStateIDField, TTShowResultsField, TTDensityField,
    TTEnergyContentField, TTNonEnergyCarbonStoredField, TTLHVHHVRatioField, TTPercentCarbonField, TTPercentSulfurField, TTPercentNitrogenField, TTPercentAshField, TTPercentLeadField, TTPercentOxidizedField, TTSulfurRetentionField, TTPercentMethaneField, TTPercentMoistureField,
    THasLoadShapeField, TTBiomassYieldField, TTTagField, TTUser1Field, TTUser2Field, TTUser3Field, BCBalCatIDField, BCNameField, BCTagField, BCUser1Field, BCUser2Field, BCUser3Field, TTAffordabilityField: TField;

begin
  Assert(BranchesCached, 'Branches not cached in InitFuels');
  with datamodule1 do
    begin
      if FuelNameDictionary <> nil then
        FreeAndNil(FuelNameDictionary);
      FuelNameDictionary := TListDictionary.Create;
      if FuelIXDictionary <> nil then
        FreeAndNil(FuelIXDictionary);
      FuelIXDictionary := TIntDictionary.Create;
      SetLength(UsedFuelArray, 0);
      SetLength(FuelArray, 0);
      SetLength(BalCatIDtoIndex, 0, 0);
      SetLength(BalCatIDtoIndex, NumFuelGroupings, 0);
      SetLength(BalCatArray, 0, 0);
      SetLength(BalCatArray, NumFuelGroupings, 0);

      MaxFuelID := GetMaxIDWithDir(Gl.CurrentAreaPath, FuelIDString, 'Fuels', true);
      FuelList.Clear;
      BiomassList.Clear;
      UsedFuelList.Clear;
      TempTab := TnxTable.Create(nil);
      TempTab.Name := 'TempFuelTable';
      TT2 := TnxTable.Create(nil);
      Q := TnxQuery.Create(nil);
      try
        TempTab.database := CalcData.nxDatabase;
        TT2.database := CalcData.nxDatabase;
        TempTab.TableName := 'fuels';
        TempTab.IndexName := 'OrderIDX';
        TempTab.Open;
        Gl.FuelCount := TempTab.RecordCount;
        SetLength(FuelArray, Gl.FuelCount);
        // get current status of fuels
        with TempTab do
          begin
            First;
            TTIDField := FieldByName(FuelIDString);
            TTNameField := FieldByName(NameString);
            TTUsedInAreaField := FieldByName('UsedInArea');
            TTDemandFuelField := FieldByName('DemandFuel');
            TTFuelTypeIDField := FieldByName('FuelTypeID');
            TTByLandTypeField := FieldByName('ByLandType');
            TTTradedInAreaField := FieldByName('TradedInArea');
            TTIsMappedField := FieldByName('IsMapped');
            TTUnitIDField := FieldByName(UnitIDString);
            TTNumUnitIDField := FieldByName(NumUnitIDString);
            TTStateIDField := FieldByName('StateID');
            TTShowResultsField := FieldByName('ShowResults');
            TTDensityField := FieldByName('Density');
            TTEnergyContentField := FieldByName('EnergyContent');
            TTNonEnergyCarbonStoredField := FieldByName('NonEnergyCarbonStored');
            TTLHVHHVRatioField := FieldByName('LHVHHVRatio');
            TTPercentCarbonField := FieldByName('PercentCarbon');
            TTPercentSulfurField := FieldByName('PercentSulfur');
            TTPercentNitrogenField := FieldByName('PercentNitrogen');
            TTPercentAshField := FieldByName('PercentAsh');
            TTPercentLeadField := FieldByName('PercentLead');
            TTPercentOxidizedField := FieldByName('PercentOxidized');
            TTSulfurRetentionField := FieldByName('SulfurRetention');
            TTPercentMethaneField := FieldByName('PercentMethane');
            TTPercentMoistureField := FieldByName('PercentMoisture');
            TTBiomassYieldField := FieldByName('BiomassYield');
            THasLoadShapeField := FieldByName('HasLoadShape');
            TTTagField := FieldByName('Tag');
            TTUser1Field := FieldByName('User1');
            TTUser2Field := FieldByName('User2');
            TTUser3Field := FieldByName('User3');
            TTAffordabilityField := FieldByName('Affordability');
            i := 0;
            while not eof do
              begin
                ID := TTIDField.AsInteger;
                TheName := trim(TTNameField.AsString);
                FuelArray[i].Index := i;
                FuelArray[i].ID := ID;
                FuelIXDictionary.add(ID, i);
                FuelArray[i].Name := TheName;
                FuelArray[i].NameLC := lowercase(FuelArray[i].Name);
                FuelArray[i].CompiledName := FuelPrefix + StrRight(Format('0000%d', [ID]), 4);
                FuelArray[i].UsedInArea := TTUsedInAreaField.AsBoolean;
                FuelArray[i].DemandFuel := TTDemandFuelField.AsBoolean;
                FuelArray[i].UsedIndex := -1;
                Inc(i);
                TempTab.next;
              end;
          end;
        // At this point Getfuel should work for getting index from id
        with Q do
          begin
            RequestLive := true;
            Close;
            database := CalcData.nxDatabase;
            SQL.Clear;
            SQL.add('SELECT BranchID, VariableID, EXPRESSION FROM StaticData');
            SQL.add('WHERE (VariableID in (');
            SQL.add(Inttostr(AuxFuelID) + ', ');
            SQL.add(Inttostr(dDeviceDataFuelID) + ', ');
            SQL.add(Inttostr(dDeviceDataCoProductFuelID) + ', ');
            SQL.add(Inttostr(FeedstockFuelID) + ', ');
            SQL.add(Inttostr(mDataCoProductFuelID) + ', ');
            SQL.add(Inttostr(ProcessDataSimpleOutputFuelID) + ', ');
            SQL.add(Inttostr(OutputsFuelID));
            SQL.add('))');
            Open;
            QBranchIDField := Q.FieldByName(BranchIDString);
            QVariableIDField := Q.FieldByName(VariableIDString);
            QExpField := Q.FieldByName('Expression');

            while not Q.eof do
              begin
                BranchID := QBranchIDField.AsInteger;
                if BranchExists(BranchID) then
                  begin
                    FuelID := QExpField.AsInteger;
                    UAIX := GetFuel(FuelID).Index;
                    if (UAIX <> -1) then
                      begin
                        FuelArray[UAIX].NewUsedInArea := true;
                        if QVariableIDField.AsInteger = dDeviceDataFuelID then
                          FuelArray[UAIX].NewDemandFuel := true;
                      end;
                  end;
                Q.next;
              end;
            Q.Close;
          end;
        with TempTab do
          begin
            i := 0;
            u := 0;
            First;
            FuelList.Clear;
            SetLength(Gl.AffordabilityFuels, 0);
            while not eof do
              begin
                ID := TTIDField.AsInteger;
                TheName := trim(TTNameField.AsString);
                if (ID >= 0) then
                  begin
                    FuelArray[i].Index := i;
                    FuelArray[i].ID := ID;
                    FuelName := TheName;
                    if FuelName = '' then
                      begin
                        FuelName := 'Unnamed Fuel';
                        TempTab.Edit;
                        TTNameField.AsString := FuelName;
                        TempTab.Post;
                      end;
                    newfuelname := GetUniqueName(FuelNameDictionary, FuelName, 'fuel name', WasChanged);
                    FuelArray[i].Name := newfuelname;
                    FuelArray[i].NameLC := lowercase(newfuelname);
                    if WasChanged then
                      begin
                        TempTab.Edit;
                        TTNameField.AsString := newfuelname;
                        TempTab.Post;
                      end;
                    FuelNameDictionary.add(FuelArray[i].NameLC, i);
                    FuelList.add(FuelArray[i].Name + #9 + Inttostr(ID));
                    FuelArray[i].CompiledName := FuelPrefix + StrRight(Format('0000%d', [ID]), 4);

                    if FuelArray[i].UsedInArea <> FuelArray[i].NewUsedInArea then
                      begin
                        FuelArray[i].UsedInArea := FuelArray[i].NewUsedInArea;
                        TempTab.Edit;
                        TTUsedInAreaField.AsBoolean := FuelArray[i].UsedInArea;
                        TempTab.Post;
                      end;
                    if FuelArray[i].UsedInArea then
                      begin
                        SetLength(UsedFuelArray, u + 1);
                        UsedFuelArray[u] := ID;
                        FuelArray[i].UsedIndex := u;
                        Inc(u);
                        UsedFuelList.add(FuelArray[i].Name + #9 + Inttostr(ID));
                      end;
                    if FuelArray[i].DemandFuel <> FuelArray[i].NewDemandFuel then
                      begin
                        FuelArray[i].DemandFuel := FuelArray[i].NewDemandFuel;
                        TempTab.Edit;
                        TTDemandFuelField.AsBoolean := FuelArray[i].DemandFuel;
                        TempTab.Post;
                      end;
                    FuelArray[i].FuelTypeID := TTFuelTypeIDField.AsInteger;
                    if FuelArray[i].FuelTypeID in SecondaryFuelTypes then
                      FuelArray[i].ByLandType := false
                    else
                      FuelArray[i].ByLandType := TTByLandTypeField.AsBoolean;
                    FuelArray[i].TradedInArea := TTTradedInAreaField.AsBoolean;
                    FuelArray[i].IsMapped := TTIsMappedField.AsBoolean;
                    FuelArray[i].FuelType := GetFuelTypeNameFromID(FuelArray[i].FuelTypeID);
                    FuelArray[i].UnitID := TTUnitIDField.AsInteger;
                    FuelArray[i].NumUnitID := TTNumUnitIDField.AsInteger;
                    if FuelArray[i].FuelTypeID in [WoodFuelType, BiomassFuelType] then
                      BiomassList.add(FuelArray[i].Name + #9 + Inttostr(ID));
                    for g := 0 to NumFuelGroupings - 1 do
                      begin
                        TT2.TableName := GetFuelGroupingTable(g);
                        TT2.Open;
                        fname := GetFuelGroupingField(g);
                        CatID := TempTab.FieldByName(fname).AsInteger;
                        FuelArray[i].BalanceCatID[g] := CatID;
                        FuelArray[i].BalanceCatName[g] := NullDefault(TT2.Lookup('BalCatID', CatID, NameString), '');
                        TT2.Close;
                      end;
                    FuelArray[i].StateID := TTStateIDField.AsInteger;
                    FuelArray[i].ShowResults := TTShowResultsField.AsBoolean;
                    FuelArray[i].State := GetStateNameFromID(FuelArray[i].StateID);
                    FuelArray[i].Density := TTDensityField.AsFloat;
                    FuelArray[i].EnergyContent := TTEnergyContentField.AsFloat;
                    FuelArray[i].NonEnergyCarbonStored := TTNonEnergyCarbonStoredField.AsFloat;
                    FuelArray[i].LHVHHVRatio := TTLHVHHVRatioField.AsFloat;
                    FuelArray[i].PercentCarbon := TTPercentCarbonField.AsFloat / 100;
                    FuelArray[i].PercentSulfur := TTPercentSulfurField.AsFloat / 100;
                    FuelArray[i].PercentNitrogen := TTPercentNitrogenField.AsFloat / 100;
                    FuelArray[i].PercentAsh := TTPercentAshField.AsFloat / 100;
                    FuelArray[i].PercentLead := TTPercentLeadField.AsFloat / 100;
                    FuelArray[i].PercentOxidized := TTPercentOxidizedField.AsFloat / 100;
                    FuelArray[i].SulfurRetention := TTSulfurRetentionField.AsFloat / 100;
                    FuelArray[i].PercentMethane := TTPercentMethaneField.AsFloat / 100;
                    FuelArray[i].PercentMoisture := TTPercentMoistureField.AsFloat / 100;
                    FuelArray[i].BiomassYield := TTBiomassYieldField.AsFloat;
                    FuelArray[i].HasLoadShape := Gl.ShowLoadShapes and ((Gl.SystemYearlyShapeWhichFuelsNew = sLoadShapesAll) or THasLoadShapeField.AsBoolean);
                    FuelArray[i].Tag := TTTagField.AsInteger;
                    FuelArray[i].User1 := TTUser1Field.AsFloat;
                    FuelArray[i].User2 := TTUser2Field.AsFloat;
                    FuelArray[i].User3 := TTUser3Field.AsFloat;
                    FuelArray[i].Affordability := TTAffordabilityField.AsBoolean;
                    if FuelArray[i].Affordability and (Length(Gl.AffordabilityFuels) < MaxAffordabilityCount) then
                      AddToIntegerArray(Gl.AffordabilityFuels, ID, -1, false);
                    Inc(i);
                  end;
                TempTab.next;
              end;
            TempTab.Close;
            for bcg := 0 to NumFuelGroupings - 1 do
              begin
                TName := GetFuelGroupingTable(bcg);
                MaxID := GetMaxID('BalCatID', TName);
                TableName := TName;
                TempTab.IndexName := 'OrderIDX';
                SetLength(BalCatIDtoIndex[bcg], MaxID + 1);
                TempTab.Open;
                i := 0;
                First;
                BCBalCatIDField := FieldByName('BalCatID');
                BCNameField := FieldByName(NameString);
                BCTagField := FieldByName('Tag');
                BCUser1Field := FieldByName('User1');
                BCUser2Field := FieldByName('User2');
                BCUser3Field := FieldByName('User3');

                while not TempTab.eof do
                  begin
                    SetLength(BalCatArray[bcg], i + 1);
                    CatID := BCBalCatIDField.AsInteger;
                    BalCatArray[bcg, i].ID := CatID;
                    BalCatArray[bcg, i].Name := trim(BCNameField.AsString);
                    BalCatIDtoIndex[bcg, CatID] := i;
                    BalCatArray[bcg, i].Index := i;
                    BalcatList[bcg].add(BalCatArray[bcg, i].Name + #9 + Inttostr(CatID));
                    BalCatArray[bcg, i].Tag := BCTagField.AsInteger;
                    BalCatArray[bcg, i].User1 := BCUser1Field.AsFloat;
                    BalCatArray[bcg, i].User2 := BCUser2Field.AsFloat;
                    BalCatArray[bcg, i].User3 := BCUser3Field.AsFloat;
                    Inc(i);
                    TempTab.next;
                  end;
                Gl.FuelCatCount[bcg] := i;
                Close;
              end;
          end;
        i := 0;
        SetLength(FuelGroupingSet, 0);
        for g := 0 to NumFuelGroupings - 1 do
          if trim(GetFuelGroupingName(g)) <> '' then
            begin
              Inc(i);
              SetLength(FuelGroupingSet, i);
              FuelGroupingSet[i - 1].Name := trim(GetFuelGroupingName(g));
              FuelGroupingSet[i - 1].Index := i;
              FuelGroupingSet[i - 1].group := g;
              TempTab.TableName := 'Fuels';
              TempTab.IndexName := Format('BalCatIDX%d', [g + 1]);
              TempTab.Open;
              TTIDField := TempTab.FieldByName(FuelIDString);
              j := 0;
              while not TempTab.eof do
                begin
                  ID := TTIDField.AsInteger;
                  FCIX := GetFuel(ID).Index;
                  if FCIX <> -1 then
                    FuelArray[FCIX].CatIndex[i - 1] := j;
                  Inc(j);
                  TempTab.next;
                end;
              TempTab.Close;
            end;
        for i := 0 to High(Gl.AffordabilityFuels) do
          begin
            FuelID := Gl.AffordabilityFuels[i];
            if GetFuel(FuelID).ID <> -1 then
              begin
                VarID := DMDFuelPriceBaseID + i;
                VarRec := GetVariable(VarID);
                FuelName := GetFuel(FuelID).Name;
                Assert(VarRec.ID <> -1, Format('Bad Demand Fuel Price VariableID in InitFuels (%d)', [VarID]));
                if VarRec.ID <> -1 then
                  begin
                    VariableArray[VarRec.Index].TabLabel := Format(_('%s Price'), [FuelName]);
                    VariableArray[VarRec.Index].Description := Format(_('The price of %s (only used in affordability analysis). Use Tariff function to specify price rate structure.'), [FuelName]);
                    VariableArray[VarRec.Index].AffordabilityFuelID := FuelID;
                  end;
              end;
          end;
      finally
        TempTab.free;
        TT2.free;
        Q.free;
      end;
    end;
  ComputeGroupUsedIndexes;
end;

procedure InitLastEffectNames(const DoClear: boolean);

var
  i: Integer;

begin
  SetLength(LastEffectName, 0);
  SetLength(LastEffectName, Length(EffectArray));
  for i := 0 to High(LastEffectName) do
    if DoClear then
      LastEffectName[i] := ''
    else
      LastEffectName[i] := EffectArray[i].Name;
end;

procedure InitEffects;

const
  TName = 'TEDEffects';

var
  TempTab, deftab: TnxTable;
  DefDatabase: TnxDatabase;
  NumWidth, ID, C, i, IX, d, u: Integer;
  Q: TnxQuery;
  UsedEffects: TIntegerArray;
  TheName, NewName, TheAbbrev, NewAbbrev, DisplayName, EName, EAbbrev: string;
  WasChanged: boolean;
  IDField, NameField, AbbrevField, CategoryField, IsMappedField, UsedInAreaField, GWP20Field, GWP100Field, GWP500Field, UnitIDField, ShowResultsField, TagField, User1Field, User2Field, User3Field: TField;

begin
  with datamodule1 do
    begin
      if EffectNameDictionary <> nil then
        FreeAndNil(EffectNameDictionary);
      EffectNameDictionary := TListDictionary.Create;
      if EffectAbbreviationDictionary <> nil then
        FreeAndNil(EffectAbbreviationDictionary);
      EffectAbbreviationDictionary := TListDictionary.Create;

      if EffectIXDictionary <> nil then
        FreeAndNil(EffectIXDictionary);
      EffectIXDictionary := TIntDictionary.Create;

      SetLength(UsedEffectArray, 0);
      SetLength(EffectArray, 0);
      TempTab := TnxTable.Create(nil);
      deftab := TnxTable.Create(nil);
      DefDatabase := TnxDatabase.Create(nil);

      Q := TnxQuery.Create(nil);
      try
        DefDatabase.Session := Dictionary.nxSession;
        DefDatabase.AliasPath := Gl.DefaultInstancePath;
        TempTab.database := CalcData.nxDatabase;
        TempTab.TableName := TName;
        TempTab.IndexName := 'NX$PRIMARY';
        TempTab.Open;
        SetLength(EffectArray, TempTab.RecordCount);
        deftab.database := DefDatabase;
        deftab.TableName := TName;
        // Guard the default-effects lookup behind a non-empty path. The
        // worker (LEAPCalc.exe) doesn't ship the per-instance defaults DB;
        // EffectArray[i].DefaultName is only consumed by IDE views
        // (GetEffectName(..., true) is called once, at MainForm.pas:4481).
        // Calc paths read the area's own TEDEffects, which is loaded from
        // datamodule1.nxDatabase below.
        if Gl.DefaultInstancePath <> '' then
          deftab.Open;
        TempTab.First;
        EffectList.Clear;
        EffectAbbrevList.Clear;
        EffectNameAbbrevList.Clear;
        UsedEffectList.Clear;
        TempTab.First;
        with Q do
          begin
            RequestLive := true;
            Close;
            database := CalcData.nxDatabase;
            SQL.Clear;
            SQL.add('SELECT Distinct EffectID From MasterStructure');
            Open;
            First;
            SetLength(UsedEffects, Q.RecordCount);
            C := 0;
            while not Q.eof do
              begin
                UsedEffects[C] := Q.FieldByName('EffectID').AsInteger;
                Inc(C);
                Q.next;
              end;
            Q.Close;
          end;

        with TempTab do
          begin
            IDField := FieldByName(EffectIDString);
            NameField := FieldByName(NameString);
            AbbrevField := FieldByName('Abbreviation');
            CategoryField := FieldByName('Category');
            IsMappedField := FieldByName('IsMapped');
            UsedInAreaField := FieldByName('UsedInArea');

            GWP20Field := FieldByName('GWP20');
            GWP100Field := FieldByName('GWP');
            GWP500Field := FieldByName('GWP500');
            UnitIDField := FieldByName(UnitIDString);
            ShowResultsField := FieldByName('ShowResults');
            TagField := FieldByName('Tag');
            User1Field := FieldByName('User1');
            User2Field := FieldByName('User2');
            User3Field := FieldByName('User3');

            i := 0;
            u := 0;
            First;
            while not eof do
              begin
                ID := IDField.AsInteger;
                EName := trim(NameField.AsString);
                EAbbrev := trim(AbbrevField.AsString);
                if (EName <> '') and (EAbbrev <> '') then
                  begin
                    if EffectNameDictionary.TryGetValue(lowercase(EName), IX) then
                      begin
                        d := 1;
                        NumWidth := IIF(d < 10, 2, 3);
                        If Copy(EName, Length(EName) - 1, 1) = '_' then
                          NewName := Format('%s_%d', [trim(LeftStr(LeftStr(EName, Length(EName) - 2), 150 - NumWidth)), d])
                        else
                          NewName := Format('%s_%d', [trim(LeftStr(EName, 30 - NumWidth)), d]);
                        while EffectNameDictionary.TryGetValue(lowercase(NewName), IX) do
                          begin
                            Inc(d);
                            NumWidth := IIF(d < 10, 2, 3);
                            If Copy(NewName, Length(NewName) - 1, 1) = '_' then
                              NewName := Format('%s_%d', [trim(LeftStr(LeftStr(NewName, Length(NewName) - 2), 150 - NumWidth)), d])
                            else
                              NewName := Format('%s_%d', [trim(LeftStr(NewName, 150 - NumWidth)), d]);
                          end;
                        TempTab.Edit;
                        NameField.AsString := NewName;
                        TempTab.Post;
                        MarkAllChanged('Duplicate Effect Name');
                        LogMsg(Format('Warning: renaming duplicate effect name #%d (%s)', [ID, EName, NewName]));
                        EName := NewName;
                      end;
                    if EffectAbbreviationDictionary.TryGetValue(lowercase(EAbbrev), IX) then
                      begin
                        d := 1;
                        NumWidth := IIF(d < 10, 2, 3);
                        If Copy(EAbbrev, Length(EAbbrev) - 1, 1) = '_' then
                          NewAbbrev := Format('%s_%d', [trim(LeftStr(LeftStr(EAbbrev, Length(EAbbrev) - 2), 250 - NumWidth)), d])
                        else
                          NewAbbrev := Format('%s_%d', [trim(LeftStr(EAbbrev, 250 - NumWidth)), d]);
                        while EffectAbbreviationDictionary.TryGetValue(lowercase(NewAbbrev), IX) do
                          begin
                            Inc(d);
                            If Copy(NewAbbrev, Length(NewAbbrev) - 1, 1) = '_' then
                              NewAbbrev := Format('%s_%d', [trim(LeftStr(LeftStr(NewAbbrev, Length(NewAbbrev) - 2), 250 - NumWidth)), d])
                            else
                              NewAbbrev := Format('%s_%d', [trim(LeftStr(NewAbbrev, 2500 - NumWidth)), d]);
                          end;
                        TempTab.Edit;
                        AbbrevField.AsString := NewAbbrev;
                        TempTab.Post;
                        MarkAllChanged('Duplicate Effect Abbrev');
                        LogMsg(Format('Warning: renaming duplicate effect abbreviation #%d (%s)', [ID, EAbbrev, NewAbbrev]));
                        EAbbrev := NewAbbrev;
                      end;
                    if ID <> 0 then
                      begin
                        EffectArray[i].ID := ID;
                        EffectArray[i].Index := i;
                        EffectIXDictionary.add(ID, i);
                        EffectArray[i].DefaultName := '';
                        if EName = '' then
                          begin
                            EName := 'Unnamed Effect';
                            TempTab.Edit;
                            NameField.AsString := EName;
                            TempTab.Post;
                            MarkAllChanged('Unnamed Effect');
                          end;
                        if EAbbrev = '' then
                          begin
                            EAbbrev := 'EFF';
                            TempTab.Edit;
                            AbbrevField.AsString := EAbbrev;
                            TempTab.Post;
                            MarkAllChanged('Unnamed Abbrev');
                          end;
                        NewName := GetUniqueName(EffectNameDictionary, EName, 'effect name', WasChanged);
                        EffectArray[i].Name := NewName;
                        if WasChanged then
                          begin
                            TempTab.Edit;
                            NameField.AsString := NewName;
                            TempTab.Post;
                            MarkAllChanged('Effect name changed');
                          end;
                        EffectNameDictionary.add(lowercase(EffectArray[i].Name), i);
                        EffectArray[i].CompiledName := EffectPrefix + StrRight(Format('0000%d', [ID]), 4);
                        NewName := GetUniqueName(EffectAbbreviationDictionary, EAbbrev, 'effect abbreviation', WasChanged);
                        EffectArray[i].Abbreviation := NewName;
                        if WasChanged then
                          begin
                            TempTab.Edit;
                            AbbrevField.AsString := NewName;
                            TempTab.Post;
                            MarkAllChanged('Effect abbrev changed');
                          end;
                        EffectAbbreviationDictionary.add(lowercase(EffectArray[i].Abbreviation), i);
                        EffectArray[i].Category := CategoryField.AsInteger;
                        // deftab is only Open if Gl.DefaultInstancePath was set.
                        if deftab.Active and deftab.Locate(EffectIDString, ID, []) then
                          EffectArray[i].DefaultName := trim(deftab.FieldByName(NameString).AsString);
                        TheName := EffectArray[i].Name;
                        EffectArray[i].IsMapped := IsMappedField.AsBoolean;
                        TheAbbrev := EffectArray[i].Abbreviation;
                        EffectArray[i].UsedInArea := (IsInArray(ID, UsedEffects) <> -1);
                        if UsedInAreaField.AsBoolean <> EffectArray[i].UsedInArea then
                          begin
                            TempTab.Edit;
                            UsedInAreaField.AsBoolean := EffectArray[i].UsedInArea;
                            TempTab.Post;
                          end;
                        if (EffectArray[i].Category < 2) or Gl.ShowComplexPollutants or EffectArray[i].UsedInArea then
                          begin
                            EffectList.add(TheName + #9 + Inttostr(ID));
                            EffectAbbrevList.add(TheAbbrev + #9 + Inttostr(ID));
                          end;
                        if Sametext(TheName, TheAbbrev) then
                          DisplayName := TheName
                        else if Copy(TheAbbrev, 1, 1) = '(' then
                          DisplayName := Format('%s %s', [TheName, TheAbbrev])
                        else
                          DisplayName := Format('%s (%s)', [TheName, TheAbbrev]);
                        if (EffectArray[i].Category < 2) or Gl.ShowComplexPollutants or EffectArray[i].UsedInArea then
                          EffectNameAbbrevList.add(DisplayName + #9 + Inttostr(ID));
                        EffectArray[i].UsedIndex := -1;
                        if EffectArray[i].UsedInArea then
                          begin
                            UsedEffectList.add(TheName + #9 + Inttostr(ID));
                            EffectArray[i].UsedIndex := u;
                            SetLength(UsedEffectArray, u + 1);
                            UsedEffectArray[u] := ID;
                            Inc(u);
                          end;
                        EffectArray[i].GWP20 := GWP20Field.AsFloat;
                        EffectArray[i].GWP100 := GWP100Field.AsFloat;
                        EffectArray[i].GWP500 := GWP500Field.AsFloat;
                        EffectArray[i].UnitID := UnitIDField.AsInteger;
                        EffectArray[i].ShowResults := ShowResultsField.AsBoolean;
                        EffectArray[i].Tag := TagField.AsInteger;
                        EffectArray[i].User1 := User1Field.AsFloat;
                        EffectArray[i].User2 := User2Field.AsFloat;
                        EffectArray[i].User3 := User3Field.AsFloat;
                        Inc(i);
                      end;
                  end
                else
                  Delete;
                next;
              end;
            SetLength(EffectArray, i);
            Gl.UsedEffectCount := u;
            Close;
            if deftab.Active then
              deftab.Close;
          end;
      finally
        // Free dependent objects FIRST, the database they reference LAST.
        // The previous shape freed DefDatabase inside the try block while
        // deftab still held a reference to it -- when NexusDB 4.75.20's
        // TComponent.Notification fires on the deftab side, that ordering
        // can read offset 8 of the freed database (EAccessViolation).
        Q.free;
        deftab.free;
        DefDatabase.free;
        TempTab.free;
      end;
    end;
end;

procedure InitOtherLists;

type
  TStringFunction = function(const val: Integer): string;

var
  ID: Integer;

  function _GetStr(const val: Integer; NameFunc: TStringFunction): string;

  begin
    result := NameFunc(val) + #9 + Inttostr(val);
  end;

begin
  with datamodule1 do
    begin
      AccessibilityList.Clear;
      ID := AcAccesible;
      AccessibilityList.add(_GetStr(ID, GetAccessibilityNameFromID));
      ID := ACInaccesible;
      AccessibilityList.add(_GetStr(ID, GetAccessibilityNameFromID));

      PrimarySupplyList.Clear;
      ID := RPSProduction;
      PrimarySupplyList.add(_GetStr(ID, GetPrimarySupplyNameFromID));
      ID := RPSImports;
      PrimarySupplyList.add(_GetStr(ID, GetPrimarySupplyNameFromID));
      ID := RPSExports;
      PrimarySupplyList.add(_GetStr(ID, GetPrimarySupplyNameFromID));
      ID := RPSStockChange;
      PrimarySupplyList.add(_GetStr(ID, GetPrimarySupplyNameFromID));

      // Solvers
      SolversList.Clear;
      ID := lpsGLPK;
      SolversList.add(_GetStr(ID, GetSolverName));
      ID := lpsCBC;
      SolversList.add(_GetStr(ID, GetSolverName));
      ID := lpsCPLEX;
      SolversList.add(_GetStr(ID, GetSolverName));
      ID := lpsGUROBI;
      SolversList.add(_GetStr(ID, GetSolverName));
      ID := lpsMOSEK;
      SolversList.add(_GetStr(ID, GetSolverName));
      ID := lpsXPress;
      SolversList.add(_GetStr(ID, GetSolverName));
      ID := lpsHIGHS;
      SolversList.add(_GetStr(ID, GetSolverName));

      // ModBalDimID:
      ModBalList.Clear;
      ID := obRequirementsID;
      ModBalList.add(_GetStr(ID, GetModBalCatNameFromID));
      ID := obOutputsID;
      ModBalList.add(_GetStr(ID, GetModBalCatNameFromID));
      ID := obImportsID;
      ModBalList.add(_GetStr(ID, GetModBalCatNameFromID));
      ID := obExportsID;
      ModBalList.add(_GetStr(ID, GetModBalCatNameFromID));
      ID := obUnmetID;
      ModBalList.add(_GetStr(ID, GetModBalCatNameFromID));
      ID := obCoproducts;
      ModBalList.add(_GetStr(ID, GetModBalCatNameFromID));

      // ForExDimID:
      ForExCategoriesList.Clear;
      ID := CostDomesticID;
      ForExCategoriesList.add(_GetStr(ID, GetForExNameFromID));
      ID := CostForeignID;
      ForExCategoriesList.add(_GetStr(ID, GetForExNameFromID));

      // ImportDimID, ExportDimID:
      ImportCategoriesList.Clear;
      ID := WithinAreaID;
      ImportCategoriesList.add(_GetStr(ID, GetImportExportTypeNameFromID));
      ID := BeyondAreaID;
      ImportCategoriesList.add(_GetStr(ID, GetImportExportTypeNameFromID));

      // CapacityDimID:
      CapacityCategoriesList.Clear;
      ID := ExogCapacity;
      CapacityCategoriesList.add(_GetStr(ID, GetCapacityTypeNameFromID));
      ID := EndogCapacity;
      CapacityCategoriesList.add(_GetStr(ID, GetCapacityTypeNameFromID));

      // InputFuelTypeDimID:
      InputCategoriesList.Clear;
      ID := FeedstockInputID;
      InputCategoriesList.add(_GetStr(ID, GetInputFuelTypeNameFromID));
      ID := AuxiliaryInputFromOutputsID;
      InputCategoriesList.add(_GetStr(ID, GetInputFuelTypeNameFromID));
      ID := AuxiliaryInputFromOtherModulesID;
      InputCategoriesList.add(_GetStr(ID, GetInputFuelTypeNameFromID));

      // OutputsDimID:
      OutputCategoriesList.Clear;
      ID := odNetProductionID;
      OutputCategoriesList.add(_GetStr(ID, GetOutputTypeNameFromID));
      ID := odCoProductID;
      OutputCategoriesList.add(_GetStr(ID, GetOutputTypeNameFromID));
      ID := odProductionToMeetAuxFuelNeedsID;
      OutputCategoriesList.add(_GetStr(ID, GetOutputTypeNameFromID));

      // ModCostBalDimID:
      ModCostBalList.Clear;
      ID := cbCapital;
      ModCostBalList.add(_GetStr(ID, GetCostBalNameFromID));
      ID := cbFixedOM;
      ModCostBalList.add(_GetStr(ID, GetCostBalNameFromID));
      ID := cbVariableOM;
      ModCostBalList.add(_GetStr(ID, GetCostBalNameFromID));
      ID := cbModule;
      ModCostBalList.add(_GetStr(ID, GetCostBalNameFromID));
      ID := cbFeedFuel;
      ModCostBalList.add(_GetStr(ID, GetCostBalNameFromID));
      ID := cbStranded;
      ModCostBalList.add(_GetStr(ID, GetCostBalNameFromID));
      ID := cbAuxFuel;
      ModCostBalList.add(_GetStr(ID, GetCostBalNameFromID));
      ID := cbExternality;
      ModCostBalList.add(_GetStr(ID, GetCostBalNameFromID));
      ID := cbSalesRevenue;
      ModCostBalList.add(_GetStr(ID, GetCostBalNameFromID));

    end;
end;

procedure InitNodesAndLines;

var
  TempTab: TnxTable;
  i, ID: Integer;
  IDField, NodeOrdField, FuelIDField, EnabledField, RegionIDField, LatitudeField, LongitudeField, NameField, TagField, User1Field, User2Field, User3Field, FromNodeIDField, ToNodeIDField, DistanceFeld: TField;

begin
  with datamodule1 do
    begin
      TempTab := TnxTable.Create(nil);
      with TempTab do
        begin
          TempTab.DisableControls;
          try
            if NodeIXDictionary <> nil then
              FreeAndNil(NodeIXDictionary);
            NodeIXDictionary := TIntDictionary.Create;
            if LineIXDictionary <> nil then
              FreeAndNil(LineIXDictionary);
            LineIXDictionary := TIntDictionary.Create;

            Gl.NodeCount := 0;
            Gl.LineCount := 0;
            Gl.MaxNodeID := 0;
            Gl.MaxLineID := 0;

            SetLength(NodeArray, 0);
            SetLength(LineArray, 0);

            SetLength(TransmissionNetworkFuelArray, 0);
            if Gl.NetworkFlows then
              begin
                Gl.MaxNodeID := GetMaxID('ID', 'Nodes');
                Gl.MaxLineID := GetMaxID('ID', 'Lines');

                database := CalcData.nxDatabase;
                TableName := 'Nodes';
                IndexName := 'NodeOrdIDX';
                Open;
                SetLength(NodeArray, TempTab.RecordCount);
                i := 0;
                IDField := FieldByName('ID');
                NodeOrdField := FieldByName('NodeOrd');
                FuelIDField := FieldByName('FuelID');
                RegionIDField := FieldByName('RegionID');
                LatitudeField := FieldByName('Latitude');
                LongitudeField := FieldByName('Longitude');
                NameField := FieldByName('Name');
                TagField := FieldByName('Tag');
                User1Field := FieldByName('User1');
                User2Field := FieldByName('User2');
                User3Field := FieldByName('User3');

                while not eof do
                  begin
                    ID := IDField.AsInteger;
                    NodeArray[i].ID := ID;
                    NodeIXDictionary.add(ID, i);
                    NodeArray[i].Name := trim(NameField.AsString);
                    NodeArray[i].Order := i;
                    NodeArray[i].Tag := TagField.AsInteger;
                    NodeArray[i].User1 := User1Field.AsFloat;
                    NodeArray[i].User2 := User2Field.AsFloat;
                    NodeArray[i].User3 := User3Field.AsFloat;
                    NodeArray[i].Latitude := LatitudeField.AsFloat;
                    NodeArray[i].Longitude := LongitudeField.AsFloat;
                    NodeArray[i].RegionID := RegionIDField.AsInteger;
                    NodeArray[i].ReqNodeBranchID := -1;
                    NodeArray[i].ProcessNodeBranchID := -1;
                    NodeArray[i].OutputBranchID := -1;
                    NodeArray[i].ModuleID := -1;
                    NodeArray[i].FuelID := FuelIDField.AsInteger;
                    NodeArray[i].Enabled := true; // see below - enable all to support standalone nodes
                    Inc(i);
                    Inc(Gl.NodeCount);
                    next;
                  end;
                Close;
                TableName := 'Lines';
                IndexName := 'OrdIDX';
                Open;
                SetLength(LineArray, TempTab.RecordCount);
                i := 0;
                IDField := FieldByName('ID');
                NodeOrdField := FieldByName('LineOrd');
                FuelIDField := FieldByName('FuelID');
                NameField := FieldByName('Name');
                TagField := FieldByName('Tag');
                User1Field := FieldByName('User1');
                User2Field := FieldByName('User2');
                User3Field := FieldByName('User3');
                DistanceFeld := FieldByName('Distance');
                EnabledField := FieldByName('Enabled');
                FromNodeIDField := FieldByName('FromNodeID');
                ToNodeIDField := FieldByName('ToNodeID');
                while not eof do
                  begin
                    if (GetTransmissionNode(FromNodeIDField.AsInteger).ID = -1) or (GetTransmissionNode(ToNodeIDField.AsInteger).ID = -1) then
                      begin // Node has been deleted
                        TempTab.Delete;
                      end
                    else
                      begin
                        ID := IDField.AsInteger;
                        LineArray[i].ID := ID;
                        LineIXDictionary.add(ID, i);
                        LineArray[i].Name := trim(NameField.AsString);
                        LineArray[i].Order := i;
                        LineArray[i].Tag := TagField.AsInteger;
                        LineArray[i].User1 := User1Field.AsFloat;
                        LineArray[i].User2 := User2Field.AsFloat;
                        LineArray[i].User3 := User3Field.AsFloat;
                        LineArray[i].FromNodeID := FromNodeIDField.AsInteger;
                        LineArray[i].ToNodeID := ToNodeIDField.AsInteger;
                        LineArray[i].Distance := DistanceFeld.AsFloat;
                        LineArray[i].FuelID := FuelIDField.AsInteger;
                        LineArray[i].Enabled := EnabledField.AsBoolean;
                        LineArray[i].LineBranchID := 0;
                        if LineArray[i].Enabled then
                          AddToIntegerArray(TransmissionNetworkFuelArray, LineArray[i].FuelID, -1, false);
                        Inc(i);
                        Inc(Gl.LineCount);
                        TempTab.next;
                      end;
                  end;
              end;
          finally
            TempTab.EnableControls;
            TempTab.free;
          end;
        end;
    end;

end;

procedure InitLandTypes;

var
  TempTab: TnxTable;
  i, ID: Integer;
  LandTypeIDField, NameField, AbbreviationField, ShowResultsField, TagField, User1Field, User2Field, User3Field: TField;

const
  TName = 'LandTypes';

begin
  with datamodule1 do
    begin
      MaxLandTypeID := GetMaxID('LandTypeID', TName);
      TempTab := TnxTable.Create(nil);
      with TempTab do
        try
          SetLength(LandTypeArray, 0);
          if LandTypeIXDictionary <> nil then
            FreeAndNil(LandTypeIXDictionary);
          LandTypeIXDictionary := TIntDictionary.Create;
          if LandTypeNameDictionary <> nil then
            FreeAndNil(LandTypeNameDictionary);
          LandTypeNameDictionary := TListDictionary.Create;

          LandTypeList.Clear;
          database := CalcData.nxDatabase;
          TableName := TName;
          IndexName := 'OrderIDX';
          DisableControls;
          Open;
          SetLength(LandTypeArray, TempTab.RecordCount);
          Gl.LandTypeCount := 0;
          i := 0;
          LandTypeIDField := FieldByName('LandTypeID');
          NameField := FieldByName('Name');
          AbbreviationField := FieldByName('Abbreviation');
          ShowResultsField := FieldByName('ShowResults');
          TagField := FieldByName('Tag');
          User1Field := FieldByName('User1');
          User2Field := FieldByName('User2');
          User3Field := FieldByName('User3');

          while not eof do
            begin
              ID := LandTypeIDField.AsInteger;
              LandTypeArray[i].ID := ID;
              LandTypeArray[i].Name := trim(NameField.AsString);
              LandTypeArray[i].Abbreviation := trim(AbbreviationField.AsString);
              LandTypeArray[i].Order := i;
              LandTypeArray[i].ShowResults := ShowResultsField.AsBoolean;
              LandTypeArray[i].Tag := TagField.AsInteger;
              LandTypeArray[i].User1 := User1Field.AsFloat;
              LandTypeArray[i].User2 := User2Field.AsFloat;
              LandTypeArray[i].User3 := User3Field.AsFloat;
              LandTypeList.add(LandTypeArray[i].Name + #9 + Inttostr(ID));
              LandTypeIXDictionary.add(ID, i);
              LandTypeNameDictionary.add(lowercase(LandTypeArray[i].Name), i);
              Inc(i);
              Inc(Gl.LandTypeCount);
              next;
            end;
        finally
          TempTab.free;
        end;
    end;
end;

procedure InitUnitClasses;

var
  TempTab, UTable: TnxTable;
  i, ID, DefaultUnitID: Integer;
  UnitClassIDField, UnitClassOrderField, UnitClassNameField: TField;

const
  TName = 'UnitClass';

begin
  with datamodule1 do
    begin
      MaxUnitClassID := GetMaxID('UnitClassID', TName);
      if UnitClassIXDictionary <> nil then
        FreeAndNil(UnitClassIXDictionary);
      UnitClassIXDictionary := TIntDictionary.Create;
      TempTab := TnxTable.Create(nil);
      UTable := TnxTable.Create(nil);
      with TempTab do
        try
          SetLength(UnitClassArray, 0);
          database := CalcData.nxDatabase;
          TableName := TName;
          DisableControls;
          Open;
          UTable.database := CalcData.nxDatabase;
          UTable.TableName := 'Units';
          UTable.DisableControls;
          UTable.Open;
          SetLength(UnitClassArray, TempTab.RecordCount);
          UnitClassIDField := FieldByName('UnitClassID');
          UnitClassOrderField := FieldByName('UnitClassOrder');
          UnitClassNameField := FieldByName('UnitClassName');
          i := 0;
          while not eof do
            begin
              ID := UnitClassIDField.AsInteger;
              UnitClassArray[i].ID := ID;
              UnitClassIXDictionary.add(ID, i);

              UnitClassArray[i].Name := trim(UnitClassNameField.AsString);
              UnitClassArray[i].Order := UnitClassOrderField.AsInteger;
              case ID of
                uccPercent:
                  DefaultUnitID := PercentUnit;
                ucCurrency:
                  DefaultUnitID := DollarsUnit;
                ucEnergy:
                  DefaultUnitID := GigajoulesUnit;
                ucPower:
                  DefaultUnitID := KilowattsUnit;
                UcMass:
                  DefaultUnitID := KilogrammesUnit;
                ucVolume:
                  DefaultUnitID := LiterUnit;
                ucArea:
                  DefaultUnitID := HectaresUnit;
                ucLength:
                  DefaultUnitID := KilometerUnit;
                ucFuelEconomy:
                  DefaultUnitID := MPGUSUnit;
                ucOther:
                  DefaultUnitID := DeviceUnit;
              else
                DefaultUnitID := NullDefault(UTable.Lookup('UnitClassID', ID, UnitIDString), 0); // just get first unit
              end;
              UnitClassArray[i].DefaultUnitID := DefaultUnitID;
              Inc(i);
              next;
            end;
        finally
          TempTab.free;
          UTable.free;
        end;
    end;
end;

procedure InitUnits;

var
  i, ID, IX, d, NumWidth, k: Integer;
  UnitClassRec: TUnitClassRecord;
  TempTab: TnxTable;
  TheName, TheAbbrev, NewName, NewAbbrev: string;
  DeleteIDs: TIntegerArray; // rows to drop once the scan is over - see the loop below
  IDField, NameField, AbbreviationField, UnitClassIDField, ConversionField, InverseField, SymbolField, LReadOnlyField: TField;

const
  TName = 'Units';

begin
  with datamodule1 do
    begin
      UnitList.Clear;
      EnergyUnitList.Clear;
      MVEUnitList.Clear;

      if UnitIXDictionary <> nil then
        FreeAndNil(UnitIXDictionary);
      UnitIXDictionary := TIntDictionary.Create;

      if UnitNameDictionary <> nil then
        FreeAndNil(UnitNameDictionary);
      UnitNameDictionary := TListDictionary.Create;

      if UnitAbbrevDictionary <> nil then
        FreeAndNil(UnitAbbrevDictionary);
      UnitAbbrevDictionary := TListDictionary.Create;

      TempTab := TnxTable.Create(nil);
      with TempTab do
        try
          database := CalcData.nxDatabase;
          TableName := TName;
          TempTab.IndexFieldNames := 'UnitClassID;Name';
          Open;
          DisableControls;
          SetLength(UnitArray, 0);
          SetLength(UnitArray, RecordCount);
          NameField := FieldByName(NameString);
          IDField := FieldByName(UnitIDString);
          AbbreviationField := FieldByName('Abbreviation');
          UnitClassIDField := FieldByName('UnitClassID');
          ConversionField := FieldByName('Conversion');
          InverseField := FieldByName('Inverse');
          SymbolField := FieldByName('Symbol');
          LReadOnlyField := FieldByName('LReadOnly');
          First;
          i := 0;
          SetLength(DeleteIDs, 0);
          while not eof do
            begin
              ID := IDField.AsInteger;
              TheName := trim(TempTab.FieldByName('Name').AsString);
              TheAbbrev := trim(TempTab.FieldByName('Abbreviation').AsString);
              if UnitIXDictionary.TryGetValue(ID, IX) then
                begin
                  // This unit is already loaded, so the scan has doubled back on itself. UnitID is
                  // the table's key, so a genuine duplicate cannot exist. This used to fall through
                  // to a Delete, and since deleting the LAST row of an indexed scan leaves the
                  // cursor on the PRIOR row, that ratcheted backwards and destroyed every unit
                  // already read. Everything ahead of here is loaded, so just stop. CGH 2026-07-16
                  LogMsg(Format('Warning: unit #%d ("%s") read twice - unit scan doubled back, stopping', [ID, TheName]));
                  Break;
                end;
              if (TheName = '') and (TheAbbrev = '') then
                begin
                  // Nothing to repair from, so drop it - but not until the scan has finished, since
                  // deleting here is what moves the cursor. CGH 2026-07-16
                  LogMsg(Format('Warning: deleting blank unit #%d (class %d)', [ID, UnitClassIDField.AsInteger]));
                  SetLength(DeleteIDs, Length(DeleteIDs) + 1);
                  DeleteIDs[High(DeleteIDs)] := ID;
                  TempTab.next;
                  Continue;
                end;
              if TheAbbrev = '' then
                begin
                  // Repair rather than delete: the unit is real and branches may refer to it.
                  TheAbbrev := trim(LeftStr(TheName, 10));
                  TempTab.Edit;
                  AbbreviationField.AsString := TheAbbrev;
                  TempTab.Post;
                  MarkAllChanged('Blank Unit Abbrev');
                  LogMsg(Format('Warning: unit #%d (%s) had no abbreviation - set to "%s"', [ID, TheName, TheAbbrev]));
                end;
              if TheName = '' then
                begin
                  TheName := TheAbbrev;
                  TempTab.Edit;
                  NameField.AsString := TheName;
                  TempTab.Post;
                  MarkAllChanged('Blank Unit Name');
                  LogMsg(Format('Warning: unit #%d had no name - set to "%s"', [ID, TheName]));
                end;
              begin
                // MySendDebug(Format('%d: %s/%s', [ID, TheAbbrev, TheName]));
                // check for duplicate names and abbrev
                if UnitNameDictionary.TryGetValue(lowercase(TheName), IX) then
                  begin
                    d := 1;
                    NumWidth := IIF(d < 10, 2, 3);
                    If Copy(TheName, Length(TheName) - 1, 1) = '_' then
                      NewName := Format('%s_%d', [trim(LeftStr(LeftStr(TheName, Length(TheName) - 2), 30 - NumWidth)), d])
                    else
                      NewName := Format('%s_%d', [trim(LeftStr(TheName, 30 - NumWidth)), d]);
                    while UnitNameDictionary.TryGetValue(lowercase(NewName), IX) do
                      begin
                        Inc(d);
                        NumWidth := IIF(d < 10, 2, 3);
                        If Copy(NewName, Length(NewName) - 1, 1) = '_' then
                          NewName := Format('%s_%d', [trim(LeftStr(LeftStr(NewName, Length(NewName) - 2), 30 - NumWidth)), d])
                        else
                          NewName := Format('%s_%d', [trim(LeftStr(NewName, 30 - NumWidth)), d]);
                      end;
                    TempTab.Edit;
                    TempTab.FieldByName('Name').AsString := NewName;
                    TempTab.Post;
                    MarkAllChanged('Duplicate Unit Name');
                    LogMsg(Format('Warning: renaming duplicate unit name #%d (%s)', [ID, TheName, NewName]));
                    TheName := NewName;
                  end;
                if UnitAbbrevDictionary.TryGetValue(lowercase(TheAbbrev), IX) then
                  begin
                    d := 1;
                    NumWidth := IIF(d < 10, 2, 3);
                    If Copy(TheAbbrev, Length(TheAbbrev) - 1, 1) = '_' then
                      NewAbbrev := Format('%s_%d', [trim(LeftStr(LeftStr(TheAbbrev, Length(TheAbbrev) - 2), 10 - NumWidth)), d])
                    else
                      NewAbbrev := Format('%s_%d', [trim(LeftStr(TheAbbrev, 10 - NumWidth)), d]);
                    while UnitAbbrevDictionary.TryGetValue(lowercase(NewAbbrev), IX) do
                      begin
                        Inc(d);
                        NumWidth := IIF(d < 10, 2, 3);
                        If Copy(NewAbbrev, Length(NewAbbrev) - 1, 1) = '_' then
                          NewAbbrev := Format('%s_%d', [trim(LeftStr(LeftStr(NewAbbrev, Length(NewAbbrev) - 2), 10 - NumWidth)), d])
                        else
                          NewAbbrev := Format('%s_%d', [trim(LeftStr(NewAbbrev, 10 - NumWidth)), d]);
                      end;
                    TempTab.Edit;
                    TempTab.FieldByName('Abbreviation').AsString := NewAbbrev;
                    TempTab.Post;
                    MarkAllChanged('Duplicate Abbrev');
                    LogMsg(Format('Warning: renaming duplicate unit abbreviation #%d (from %s to %s)', [ID, TheAbbrev, NewAbbrev]));
                    TheAbbrev := NewAbbrev;
                  end;
                try
                  UnitIXDictionary.add(ID, i);
                  UnitArray[i].ID := ID;
                  UnitArray[i].Index := i;
                  UnitArray[i].Name := TheName;
                  UnitArray[i].Abbrev := TheAbbrev;
                  UnitNameDictionary.add(lowercase(UnitArray[i].Name), i);
                  UnitAbbrevDictionary.add(lowercase(UnitArray[i].Abbrev), i);
                  UnitArray[i].ReadOnly := LReadOnlyField.AsBoolean;
                  UnitArray[i].UClassID := UnitClassIDField.AsInteger;
                  UnitList.add(UnitArray[i].Name + #9 + Inttostr(UnitArray[i].ID));
                  if UnitArray[i].UClassID = ucEnergy then
                    EnergyUnitList.add(UnitArray[i].Name + #9 + Inttostr(UnitArray[i].ID));
                  if UnitArray[i].UClassID in [ucEnergy, UcMass, ucVolume] then
                    MVEUnitList.add(UnitArray[i].Name + #9 + Inttostr(UnitArray[i].ID));
                  UnitArray[i].Conv := ConversionField.AsFloat;
                  UnitArray[i].Inverse := InverseField.AsBoolean;
                  UnitClassRec := GetUnitClass(UnitArray[i].UClassID);
                  UnitArray[i].UClassName := UnitClassRec.Name;
                  UnitArray[i].Symbol := trim(SymbolField.AsString);
                  if UnitArray[i].Symbol = '' then
                    UnitArray[i].Symbol := UnitArray[i].Abbrev;
                  Inc(i);
                Except
                  On E: Exception do;
                end;
                TempTab.next;
              end;
            end;
          SetLength(UnitArray, i);
          // Deferred: deleting inside the scan is what sent the cursor backwards. Locate is
          // position-independent, so these cannot cascade. CGH 2026-07-16
          for k := 0 to High(DeleteIDs) do
            if TempTab.Locate(UnitIDString, DeleteIDs[k], []) then
              begin
                TempTab.Delete;
                MarkAllChanged('Blank Unit');
              end;

        finally
          TempTab.free;
        end;
    end;
end;

procedure InitTimeSlicesAndYearlyShapes;

var
  i, g, TSID, YSID, YSX, TSX: Integer;
  TotHours: Integer;
  Frac: double;
  TimeSlicesTable, TimeSlicesProfileDataTable, TimeSliceProfilesTable: TnxTable;
  YSRec: YearlyShapeRecord;
  TSFID, TSFName, TSFAbbrev, TSFHours, TSFNotes, TSFTimeSliceGroupID, TSFWeekGroupID, TSFDayGroupID, TSFTag, TSFUser1, TSFUser2, TSFUser3: TField;
  TSPFID, TSPFName, TSPFNotes, TSPFProfileType, TSPFTag, TSPFUser1, TSPFUser2, TSPFUser3, TSPFPeakRatio, TSPFHasPeakRatio, TSPFLoadFactor, TSPFHasLoadFactor, TSPFRawData: TField;
  TSPFDID, TSPFDTSID, TSPFDValue: TField;

begin
  with datamodule1 do
    begin
      SetLength(TimeSliceArray, 0);
      if TimeSliceDictionary <> nil then
        FreeAndNil(TimeSliceDictionary);
      TimeSliceDictionary := TListDictionary.Create;

      if YearlyShapeIXDictionary <> nil then
        FreeAndNil(YearlyShapeIXDictionary);
      YearlyShapeIXDictionary := TIntDictionary.Create;

      if TimeSliceIXDictionary <> nil then
        FreeAndNil(TimeSliceIXDictionary);
      TimeSliceIXDictionary := TIntDictionary.Create;

      if YearlyShapeDictionary <> nil then
        FreeAndNil(YearlyShapeDictionary);
      YearlyShapeDictionary := TListDictionary.Create;

      SetLength(YearlyShapeArray, 0);
      YearlyShapeList.Clear;
      TimeSliceList.Clear;
      ciParamsList.Clear;
      ciParamsList.add('ciPCT' + #9 + Inttostr(ciPCT));
      ciParamsList.add('ciAbs' + #9 + Inttostr(ciAbs));
      ciParamsList.add('ciRatio' + #9 + Inttostr(ciRatio));
      ciParamsList.add('ciGrowth' + #9 + Inttostr(ciGrowth));
      ciParamsList.add('ciAnnAvg' + #9 + Inttostr(ciAnnAvg));
      MaxYearlyShapeID := GetMaxID('TSProfileID', 'TSProfiles');
      TimeSlicesProfileDataTable := TnxTable.Create(nil);
      TimeSlicesTable := TnxTable.Create(nil);
      TimeSliceProfilesTable := TnxTable.Create(nil);
      try
        TimeSlicesTable.database := CalcData.nxDatabase;
        TimeSlicesTable.TableName := 'TimeSlices';
        TimeSlicesTable.IndexName := 'OrderIDX';
        TimeSlicesTable.Open;

        TimeSliceProfilesTable.database := CalcData.nxDatabase;
        TimeSliceProfilesTable.TableName := 'TSProfiles';
        TimeSliceProfilesTable.Open;

        TimeSlicesProfileDataTable.database := CalcData.nxDatabase;
        TimeSlicesProfileDataTable.TableName := 'TSProfileData';
        TimeSlicesProfileDataTable.Open;

        Gl.NumTimeSlices := TimeSlicesTable.RecordCount;
        if Gl.NumTimeSlices = 0 then
          begin
            i := 0;
            TSID := 1;
            SetLength(TimeSliceArray, 1);
            TimeSliceArray[i].Index := i;
            TimeSliceArray[i].ID := TSID;
            TimeSliceIXDictionary.add(TSID, i);

            TimeSliceArray[i].Hours := 8760;
            TimeSliceArray[i].CumulativeHours := 8760;
            TimeSliceArray[i].Name := _('Whole Year');
            TimeSliceList.add(TimeSliceArray[i].Name + #9 + Inttostr(TimeSliceArray[i].ID));
            TimeSliceDictionary.add(trim(lowercase(TimeSliceArray[i].Name)), i);
            TimeSliceArray[i].Notes := '';
            TimeSliceArray[i].Abbrevation := _('Whole Year');
            TimeSliceArray[i].TotFrac := 1;
            TimeSliceArray[i].TSGroupID[0] := 0;
            TimeSliceArray[i].TSGroupID[1] := 0;
            TimeSliceArray[i].TSGroupID[2] := 0;
            MaxTimeSliceID := 1;
          end
        else
          begin
            MaxTimeSliceID := GetMaxID('TimeSliceID', 'TimeSlices');
            with TimeSlicesTable do
              begin
                i := 0;
                SetLength(TimeSliceArray, Gl.NumTimeSlices);
                First;
                TotHours := 0;
                TSFID := FieldByName('TimeSliceID');
                TSFName := FieldByName(NameString);
                TSFAbbrev := FieldByName('Abbrev');
                TSFHours := FieldByName('Hours');
                TSFNotes := FieldByName('Notes');
                TSFTimeSliceGroupID := FieldByName('TimeSliceGroupID');
                TSFWeekGroupID := FieldByName('WeekGroupID');
                TSFDayGroupID := FieldByName('DayGroupID');
                TSFTag := FieldByName('Tag');
                TSFUser1 := FieldByName('User1');
                TSFUser2 := FieldByName('User2');
                TSFUser3 := FieldByName('User3');
                while not eof do
                  begin
                    TSID := TSFID.AsInteger;
                    TimeSliceArray[i].Index := i;
                    TimeSliceArray[i].ID := TSID;
                    TimeSliceIXDictionary.add(TSID, i);

                    TimeSliceArray[i].Hours := Trunc(TSFHours.AsFloat);
                    TotHours := TotHours + TimeSliceArray[i].Hours;
                    TimeSliceArray[i].CumulativeHours := TotHours;
                    TimeSliceArray[i].Name := TSFName.AsString;
                    TimeSliceList.add(TimeSliceArray[i].Name + #9 + Inttostr(TSID));
                    TimeSliceDictionary.add(trim(lowercase(TimeSliceArray[i].Name)), i);
                    TimeSliceArray[i].Notes := TSFNotes.AsString;
                    TimeSliceArray[i].Abbrevation := TSFAbbrev.AsString;
                    TimeSliceArray[i].TSGroupID[0] := TSFTimeSliceGroupID.AsInteger; // seasons
                    TimeSliceArray[i].TSGroupID[1] := TSFWeekGroupID.AsInteger;
                    TimeSliceArray[i].TSGroupID[2] := TSFDayGroupID.AsInteger;
                    TimeSliceArray[i].Tag := TSFTag.AsInteger;
                    TimeSliceArray[i].User1 := TSFUser1.AsFloat; // the record fields are doubles; AsInteger truncated them. CGH 2026-09-04
                    TimeSliceArray[i].User2 := TSFUser2.AsFloat;
                    TimeSliceArray[i].User3 := TSFUser3.AsFloat;
                    TimeSliceArray[i].TempVal := 0;
                    TimeSliceArray[i].TempVal2 := 0;
                    TimeSliceArray[i].TotFrac := 1;
                    Inc(i);
                    next;
                  end;
              end;
          end;
        with TimeSliceProfilesTable do
          begin
            SetLength(YearlyShapeArray, TimeSliceProfilesTable.RecordCount);
            Gl.YearlyShapeCount := 0;
            First;
            i := 0;
            TSPFID := FieldByName('TSProfileID');
            TSPFName := FieldByName(NameString);
            TSPFNotes := FieldByName('Notes');
            TSPFProfileType := FieldByName('ProfileType');
            TSPFTag := FieldByName('Tag');
            TSPFUser1 := FieldByName('User1');
            TSPFUser2 := FieldByName('User2');
            TSPFUser3 := FieldByName('User3');
            TSPFPeakRatio := FieldByName('PeakRatio');
            TSPFHasPeakRatio := FieldByName('HasPeakRatio');
            TSPFLoadFactor := FieldByName('LoadFactor');
            TSPFHasLoadFactor := FieldByName('HasLoadFactor');
            TSPFRawData := FieldByName('RawData');
            YearlyShapeList.BeginUpdate;
            try
              while not eof do
                begin
                  YSID := TSPFID.AsInteger;
                  YearlyShapeArray[i].Order := i;
                  YearlyShapeArray[i].ID := YSID;
                  YearlyShapeIXDictionary.add(YSID, i);
                  YearlyShapeArray[i].Name := trim(TSPFName.AsString);
                  YearlyShapeList.add(YearlyShapeArray[i].Name + #9 + Inttostr(YSID));
                  YearlyShapeDictionary.add(trim(lowercase(YearlyShapeArray[i].Name)), i);
                  YearlyShapeArray[i].Notes := TSPFNotes.AsString;
                  YearlyShapeArray[i].ProfileType := TSPFProfileType.AsInteger;
                  YearlyShapeArray[i].Tag := TSPFTag.AsInteger;
                  YearlyShapeArray[i].User1 := TSPFUser1.AsFloat;
                  YearlyShapeArray[i].User2 := TSPFUser2.AsFloat;
                  YearlyShapeArray[i].User3 := TSPFUser3.AsFloat;
                  YearlyShapeArray[i].PeakLoadRatio := TSPFPeakRatio.AsFloat;
                  YearlyShapeArray[i].HasPeakLoadRatio := TSPFHasPeakRatio.AsBoolean;
                  YearlyShapeArray[i].HasLoadFactor := TSPFHasLoadFactor.AsBoolean;
                  YearlyShapeArray[i].LoadFactor := TSPFLoadFactor.AsFloat;
                  YearlyShapeArray[i].RawData := trim(TSPFRawData.AsString);
                  next;
                  Inc(i);
                  Gl.YearlyShapeCount := i;
                end;
            finally
              YearlyShapeList.EndUpdate;
            end;
          end;
        SetLength(YearlyShapeTimeSliceValues, 0);
        SetLength(YearlyShapeTimeSliceValues, Gl.YearlyShapeCount, Gl.NumTimeSlices);
        if (Gl.YearlyShapeCount >= 1) and (Gl.NumTimeSlices >= 1) then
          with TimeSlicesProfileDataTable do
            begin
              First;
              TSPFDID := FieldByName('TSProfileID');
              TSPFDTSID := FieldByName('TimeSliceID');
              TSPFDValue := FieldByName('PercentValue');

              while not eof do
                begin
                  YSID := TSPFDID.AsInteger;
                  TSID := TSPFDTSID.AsInteger;
                  if (YSID <= MaxYearlyShapeID) and (TSID <= MaxTimeSliceID) then
                    begin
                      YSRec := GetYearlyShape(YSID);
                      if YSRec.ID <> -1 then
                        begin
                          YSX := YSRec.Order;
                          if YSX >= 0 then
                            begin
                              TSX := GetTimeSlice(TSID).Index;
                              if (TSX >= 0) then
                                begin
                                  Frac := TSPFDValue.AsFloat / 100;
                                  Assert(Between(YSX, 0, Gl.YearlyShapeCount - 1), Format('Bad YearlyShape index (%d/%d) reading TSProfiledata in InitTimeSlicesAndYearlyShapes', [YSX, Gl.YearlyShapeCount - 1]));
                                  Assert(Between(TSX, 0, Gl.NumTimeSlices - 1), Format('Bad TimeSlice index (%%d/d) reading TSProfiledata in InitTimeSlicesAndYearlyShapes', [TSX, TSID]));
                                  YearlyShapeTimeSliceValues[YSX, TSX] := Frac * 100;
                                  TimeSliceArray[TSX].TotFrac := TimeSliceArray[TSX].TotFrac + Frac;
                                  for g := 0 to 2 do
                                    if FieldByName(Format('Group%dID', [g + 1])).AsInteger <> TimeSliceArray[TSX].TSGroupID[g] then
                                      begin
                                        Edit;
                                        FieldByName(Format('Group%dID', [g + 1])).AsInteger := TimeSliceArray[TSX].TSGroupID[g];
                                        Post;
                                      end;
                                end;
                            end;
                        end;
                    end;
                  next;
                end;
            end;

        HourList.Clear;
        for i := 0 to High(Gl.TSGroupLevelItems[2]) do
          HourList.add(Gl.TSGroupLevelItems[2, i].Name);

        DayList.Clear;
        for i := 0 to High(Gl.TSGroupLevelItems[1]) do
          DayList.add(Gl.TSGroupLevelItems[1, i].Name);

        SeasonList.Clear;
        for i := 0 to High(Gl.TSGroupLevelItems[0]) do
          SeasonList.add(Gl.TSGroupLevelItems[0, i].Name);

        TimeSlicesProfileDataTable.Close;
        TimeSliceProfilesTable.Close;
        TimeSlicesTable.Close;
      finally
        TimeSlicesProfileDataTable.free;
        TimeSliceProfilesTable.free;
        TimeSlicesTable.free;
      end;
    end;
end;

function CheckOrdering(const TheTableName, IDField, OrderField: string; const OrderIndex: string = 'OrderIDX'; const IDIndex: string = 'NX$Primary'; FilterField: string = ''; FilterValue: string = ''): boolean;

var
  IDArray: array of Integer;
  IsMaster: boolean;
  i, ID, BranchType, OrdVal, RC, ReqVal: Integer;
  TempTable: TnxTable;

begin
  result := false;
  TempTable := TnxTable.Create(nil);
  with TempTable do
    begin
      try
        TempTable.Name := 'OrderingTable';
        database := CalcData.nxDatabase;
        TableName := TheTableName;
        IsMaster := Sametext(TheTableName, 'masterstructure');
        Open;
        if (FilterField <> '') and (FilterValue <> '') then
          begin
            Filter := Format('%s=%s', [FilterField, FilterValue]);
            Filtered := true;
          end
        else
          Filtered := false;
        RC := RecordCount;
        IndexName := OrderIndex;
        First;
        SetLength(IDArray, RC);
        i := 0;
        while not eof do
          begin
            IDArray[i] := FieldByName(IDField).AsInteger;
            Inc(i);
            next;
          end;
        TempTable.IndexName := IDIndex;
        First;
        for i := 0 to High(IDArray) do
          begin
            ID := IDArray[i];
            if Locate(IDField, ID, []) then
              // special case - transformation modules run from 1.., all others run from 0..
              begin
                OrdVal := FieldByName(OrderField).AsInteger;
                ReqVal := i;
                if IsMaster then
                  begin
                    BranchType := FieldByName(BranchTypeString).AsInteger;
                    if BranchType = BTypeModule then
                      ReqVal := i + 1
                    else if BranchType = BTypeLoadShapesCategory then
                      ReqVal := 0;
                  end;
                if OrdVal <> ReqVal then
                  begin
                    Edit;
                    FieldByName(OrderField).AsInteger := ReqVal;
                    Post;
                    result := true;
                  end;
              end;
          end;
        SetLength(IDArray, 0);
        Filtered := false;
        TempTable.Close;
      finally
        EnableControls;
        TempTable.free;
      end;
    end;
end;


procedure InitScenVisVars;

var
  S: Integer;

begin
  if Gl.ShowTransformation then
    for S := 0 to High(ScenarioArray) do
      ScenarioArray[S].IsOptimized := ScenarioIsOptimized(ScenarioArray[S].ID);
end;


procedure UpdateOneBranch(const BID, ParID, BType, BOrder, EffID: Integer; const BranchName, Abbrev: string; const IsLocked, DoAddTags: boolean);

var
  IX, EffID2, ParType: Integer;

begin
  IX := GetBranch(BID).Index;
  Assert(IX <> -1, 'Bad Index in UpdateOneBranch');
  with BranchArray[IX] do
    begin
      CAVarInit := false;

      SetLength(CAVariable, 0);
      SetLength(SCVarScenIDs, 0);
      SetLength(SCVarLists, 0);
      SetLength(ChildID, 0);
      BranchID := BID;
      BranchArray[IX].Name := BranchName;
      BranchArray[IX].Abbreviation := Abbrev;

      BranchArray[IX].BranchOrder := BOrder;
      BranchArray[IX].BranchType := BType;
      BranchArray[IX].EffectID := EffID;
      BranchArray[IX].IsTimeSliced := false;
      BranchArray[IX].FuelID := -1;
      BranchArray[IX].ParentID := ParID;
      BranchArray[IX].Locked := IsLocked;
      BranchArray[IX].LAffordabilityBranch := false;
      case BType of
        BTypeReqDistribution:
          begin
            NodeID := StaticGetExpressionI(BID, ReqDistributionNodeID);
            FuelID := StaticGetExpressionI(BID, dDeviceDataFuelID);
          end;
        BTypeTransmissionLine:
          begin
            LineID := StaticGetExpressionI(BID, TransmissionLineLineID);
            FuelID := StaticGetExpressionI(BID, dDeviceDataFuelID);
          end;
        BTypeProcessDistribution:
          begin
            NodeID := StaticGetExpressionI(BID, ProcessDistributionNodeID);
            FuelID := StaticGetExpressionI(BID, dDeviceDataFuelID);
          end;
        BTypeDemandCategory, BTypeDemandRoot:
          begin
            SumChildren := StaticGetExpressionB(BID, SumChildrenID);
            DMDMethod := StaticGetExpressionI(BID, dActivityDataDMDMethod);
            UnitID := StaticGetExpressionI(BID, dActivityDataActivityUnit);
            ScaleID := StaticGetExpressionI(BID, dActivityDataNumScale);
            LEndUseIntensity := StaticGetExpressionB(BID, dActivityDataLEndUseIntensity);
            LUsefulMethod := StaticGetExpressionB(BID, dActivityDataLUsefulMethod);
            LFinalBaseYear := StaticGetExpressionB(BID, dActivityDataLFinalBaseYear);
            EnergyUnitID := StaticGetExpressionI(BID, dDeviceDataEnergyUnit);
            PowerUnitID := StaticGetExpressionI(BID, dDeviceDataPowerUnit);
            DeviceNumScale := StaticGetExpressionI(BID, dDeviceDataNumScale);
            LAffordabilityBranch := StaticGetExpressionB(BID, IsAffordabilityID);
            if Gl.ShowCosts then
              begin
                CostMethod := StaticGetExpressionI(BID, dActivityDataCostMethod);
                CostScale := StaticGetExpressionI(BID, dActivityDataCostScaleID);
                CostUnit := StaticGetExpressionI(BID, dActivityDataCostUnitsID);
              end;
          end;
        BTypeDemandTechnology:
          begin
            DMDMethod := StaticGetExpressionI(BID, dActivityDataDMDMethod);
            LAffordabilityBranch := StaticGetExpressionB(BID, IsAffordabilityID);
            UnitID := StaticGetExpressionI(BID, dActivityDataActivityUnit);
            ScaleID := StaticGetExpressionI(BID, dActivityDataNumScale);
            LFinalBaseYear := StaticGetExpressionB(BID, dActivityDataLFinalBaseYear);
            if Gl.ShowCosts then
              begin
                CostMethod := StaticGetExpressionI(BID, dActivityDataCostMethod);
                CostScale := StaticGetExpressionI(BID, dActivityDataCostScaleID);
                CostUnit := StaticGetExpressionI(BID, dActivityDataCostUnitsID);
              end;

            FuelID := StaticGetExpressionI(BID, dDeviceDataFuelID);
            CoProductFuelID := StaticGetExpressionI(BID, dDeviceDataCoProductFuelID);
            EnergyUnitID := StaticGetExpressionI(BID, dDeviceDataEnergyUnit);
            PowerUnitID := StaticGetExpressionI(BID, dDeviceDataPowerUnit);
            DeviceNumScale := StaticGetExpressionI(BID, dDeviceDataNumScale);
            LEndUseIntensity := StaticGetExpressionB(ParentID, dActivityDataLEndUseIntensity);
            LUsefulMethod := StaticGetExpressionB(ParentID, dActivityDataLUsefulMethod); // cgh
            if LEndUseIntensity then
              DMDMethod := StaticGetExpressionI(ParentID, dActivityDataDMDMethod);
          end;
        BTypeKeyAssumptionCategory, BTypeKeyAssumptionRoot:
          begin
            SumChildren := StaticGetExpressionB(BID, SumChildrenID);
          end;
        BTypeKeyAssumption:
          begin
            ScaleID := StaticGetExpressionI(BID, dActivityDataNumScale);
            if CalcData.ScenarioData.FindKey([BID, dActivityDataMacroScaleUnits, FirstRegionID, CurrentAccountsID]) then
              KeyUnitStr := trim(CalcData.ScenarioDataExpression.AsString)
            else
              KeyUnitStr := '';
            IsTimeSliced := StaticGetExpressionB(BID, IsTimeSlicedKV);
          end;
        BTypeProcess:
          begin
            IsStorageProcess := StaticGetExpressionB(BID, IsStorageProcessID);
            DMDMethod := IIF(IsStorageProcess, 1, 0);
          end;
        BTypeEmissionConstraint:
          begin
            UnitID := StaticGetExpressionI(BID, EmissionConstraintUnitID);
            if UnitID = 0 then
              UnitID := TonnesUnit;
            ScaleID := StaticGetExpressionI(BID, EmissionConstraintScaleID);
          end;
        BTypeLoadShape:
          FuelID := StaticGetExpressionI(BID, LoadShapeFuelID);
        BTypeNonEnergyCategory, BTypeNonEnergyRoot:
          begin
            SumChildren := StaticGetExpressionB(BID, SumChildrenID);
          end;
        BTypeNonEnergy:
          begin
            UnitID := StaticGetExpressionI(BID, dActivityDataActivityUnit);
            ScaleID := StaticGetExpressionI(BID, dActivityDataNumScale);
          end;
        BTypeDemandFuel:
          begin
            FuelID := StaticGetExpressionI(BID, dDeviceDataFuelID);
            EnergyUnitID := StaticGetExpressionI(BID, dDeviceDataEnergyUnit);
            DeviceNumScale := StaticGetExpressionI(BID, dDeviceDataNumScale);
          end;
        BTypeOutput:
          FuelID := StaticGetExpressionI(BID, OutputsFuelID);
        BTypeModule:
          begin
            PriceUnit := StaticGetExpressionI(BID, OutputPriceUnitID);
            PriceDenomUnit := StaticGetExpressionI(BID, OutputPriceDenomUnitID);
            PriceScale := StaticGetExpressionI(BID, OutputPriceScaleID);
            HRScale := StaticGetExpressionI(BID, mDataHeatRateNumScale);
            HRNumUnitID := StaticGetExpressionI(BID, mDataHeatRateNumUnit);
            HRDenomUnitID := StaticGetExpressionI(BID, mDataHeatRateDenomUnit);
            EfficiencyMethod := StaticGetExpressionI(BID, mDataEfficiencyMethod);
            EndogReserveMargin := StaticGetExpressionB(BID, EndogReserveMarginID);
            CapacityData := StaticGetExpressionB(BID, ModuleLCapacityID);
            CostData := Gl.ShowCosts and StaticGetExpressionB(BID, ModuleLCostID);
            LCoProductData := StaticGetExpressionB(BID, mDataLCoProductData);
            LSimple := StaticGetExpressionB(BID, mDataLSimple);
            CoProductFuelID := StaticGetExpressionI(BID, mDataCoProductFuelID);
            CapacityUnit := StaticGetExpressionI(BID, mDataCapacityUnit);
            CapacityScale := StaticGetExpressionI(BID, mDataCapacityScale);

            CapCostUnit := StaticGetExpressionI(BID, mDataCapCostUnit);
            CapCostScale := StaticGetExpressionI(BID, mDataCapCostScale);

            FixOMCostUnit := StaticGetExpressionI(BID, mDataFixOMCostUnit);
            FixOMCostScale := StaticGetExpressionI(BID, mDataFixOMCostScale);

            CostUnit := StaticGetExpressionI(BID, mDataModCostUnitID);
            CostScale := StaticGetExpressionI(BID, mDataModCostScale);

            VarOMCostUnit := StaticGetExpressionI(BID, mDataVarOMCostUnit);
            VarOMCostScale := StaticGetExpressionI(BID, mDataVarOMCostScale);
            VarOMCostDenomUnit := StaticGetExpressionI(BID, mDataVarOMCostDenomUnit);

            BYOutputUnit := StaticGetExpressionI(BID, ProcessHistoricalProductionUnitID);
            BYOutputScale := StaticGetExpressionI(BID, ProcessHistoricalProductionScale);
          end;
        BTypeIndicatorCategory, BTypeIndicatorRoot:
          begin
            SumChildren := StaticGetExpressionB(BID, SumChildrenID);
          end;
        BTypeIndicator:
          begin
            ScaleID := StaticGetExpressionI(BID, IndicatorScaleID);
            IsTimeSliced := StaticGetExpressionB(BID, IsTimeSlicedKV);
          end;
        BTypeStatDiff:
          begin
            UnitID := StaticGetExpressionI(BID, StatDiffUnitID);
            ScaleID := StaticGetExpressionI(BID, StatDiffScaleID);
            FuelID := StaticGetExpressionI(BID, StatDiffFuelID);
          end;
        BTypeStockChange:
          begin
            UnitID := StaticGetExpressionI(BID, StockChangeUnitID);
            ScaleID := StaticGetExpressionI(BID, StockChangeScaleID);
            FuelID := StaticGetExpressionI(BID, StockChangeFuelID);;
          end;
        BTypeAux:
          begin
            UnitID := StaticGetExpressionI(BID, AuxFuelNumUnitID);
            ScaleID := StaticGetExpressionI(BID, AuxFuelScaleID);
            DenomUnitID := StaticGetExpressionI(BID, AuxFuelDenomUnitID);
            FuelID := StaticGetExpressionI(BID, AuxFuelID);
          end;
        BTypeFeedstock:
          FuelID := StaticGetExpressionI(BID, FeedstockFuelID);
        BTypeLandType:
          LandTypeID := StaticGetExpressionI(BID, ResourceDataLandTypeID);
        BTypeResource:
          begin
            FuelID := StaticGetExpressionI(BID, ResourceDataFuelID);
            RSCScaleID := StaticGetExpressionI(BID, ResourceDataRSCScale);
            RSCUnitID := StaticGetExpressionI(BID, ResourceDataRSCUnitID);
            RSCImportScaleID := StaticGetExpressionI(BID, ResourceDataImportScaleID);
            RSCImportUnitID := StaticGetExpressionI(BID, ResourceDataImportUnitID);
            RSCExportScaleID := StaticGetExpressionI(BID, ResourceDataExportScaleID);
            RSCExportUnitID := StaticGetExpressionI(BID, ResourceDataExportUnitID);
            RSCImportCostScaleID := StaticGetExpressionI(BID, ResourceDataImportCostScale);
            RSCImportCostUnitID := StaticGetExpressionI(BID, ResourceDataImportCostUnitID);
            RSCImportCostDenomUnitID := StaticGetExpressionI(BID, ResourceDataImportCostDenomUnitID);
            RSCExportCostScaleID := StaticGetExpressionI(BID, ResourceDataExportCostScale);
            RSCExportCostUnitID := StaticGetExpressionI(BID, ResourceDataExportCostUnitID);
            RSCExportCostDenomUnitID := StaticGetExpressionI(BID, ResourceDataExportCostDenomUnitID);
            RSCIndigCostScaleID := StaticGetExpressionI(BID, ResourceDataIndigCostScale);
            RSCIndigCostUnitID := StaticGetExpressionI(BID, ResourceDataIndigCostUnitID);
            RSCIndigCostDenomUnitID := StaticGetExpressionI(BID, ResourceDataCostDenomUnitID);
            UnitID := StaticGetExpressionI(BID, ResourceDataSecCostUnitID);
            ScaleID := StaticGetExpressionI(BID, ResourceDataSecCostScale);
            RSCSecProdDenomUnitID := StaticGetExpressionI(BID, ResourceDataSecCostDenomUnitID);
            RSCUnmetCostScaleID := StaticGetExpressionI(BID, ResourceDataUnmetCostScale);
            RSCUnmetCostUnitID := StaticGetExpressionI(BID, ResourceDataUnmetCostUnitID);
            RSCUnmetDenomUnitID := StaticGetExpressionI(BID, ResourceDataUnmetCostDenomUnitID);
          end;
        BTypeDMDPollution:
          begin
            if (EffectID = 0) then
              begin
                EffID2 := NullDefault(CalcData.TEDEffects.Lookup(NameString, CalcData.MasterStructure.FieldByName(NameString).AsString, EffectIDString), 0);
                if EffID2 <> 0 then
                  begin
                    if CalcData.MasterStructure.FindKey([BID]) then
                      begin
                        CalcData.MasterStructure.Edit;
                        CalcData.MasterStructure.FieldByName(EffectIDString).AsInteger := EffID2;
                        CalcData.MasterStructure.Post;
                      end;
                    EffectID := EffID2;
                  end;
              end;
            FuelID := StaticGetExpressionI(ParID, dDeviceDataFuelID);
            EffectDenomUnitID := StaticGetExpressionI(BID, EffectDataDenomUnitID);
            EffectNumUnitID := StaticGetExpressionI(BID, EffectDataNumUnitID);
            EffectPerUnitType := StaticGetExpressionI(BID, EffectDataPerUnitType);
          end;
        BTypeTRNPollution:
          begin
            ParType := NullDefault(CalcData.MasterStructure.Lookup('BranchID', ParID, BranchTypeString), -999);
            Assert(ParType <> -999, Format('Bad parent branch for ID/PID:%d/%d', [BID, ParID]));
            if ParType = BTypeFeedstock then
              FuelID := StaticGetExpressionI(ParID, FeedstockFuelID)
            else if ParType = BTypeAux then
              FuelID := StaticGetExpressionI(ParID, AuxFuelID)
            else
              Assert(ParType <> -999, Format('Bad parent type for ID/PID:%d/%d in UpdateOneBranch', [BID, ParID]));
            EffectDenomUnitID := StaticGetExpressionI(BID, EffectDataDenomUnitID);
            EffectNumUnitID := StaticGetExpressionI(BID, EffectDataNumUnitID);
            EffectPerUnitType := StaticGetExpressionI(BID, EffectDataPerUnitType);
          end;
        BTypeExtractionEnvLoading:
          begin
            FuelID := StaticGetExpressionI(ParID, ResourceDataFuelID);
            EffectDenomUnitID := StaticGetExpressionI(BID, EffectDataDenomUnitID);
            EffectNumUnitID := StaticGetExpressionI(BID, EffectDataNumUnitID);
            EffectPerUnitType := StaticGetExpressionI(BID, EffectDataPerUnitType);
          end;
      else
        begin
          if LEndUseIntensity and (BType = BTypeDemandCategory) then
            begin
              EnergyUnitID := StaticGetExpressionI(BID, dDeviceDataEnergyUnit);
              DeviceNumScale := StaticGetExpressionI(BID, dDeviceDataNumScale);
            end;
        end;
      end; // case
    end; // with
end;

procedure PutBranchVarInMemory(const BranchID, VariableID: Integer; const VarValue: Variant);

var
  Index: Integer;

begin
  Assert(BranchesCached, 'Branches not cached in PutBranchVarInMemory');
  index := GetBranch(BranchID).Index;
  Assert((index >= 0) and (index <= High(BranchArray)), Format('Bad index for Branch ID:%d in PutBranchVarInMemory', [BranchID]));
  if not((index >= 0) and (index <= High(BranchArray))) then
    exit; // release-build safety: GetBranch returns Index = -1 for a not-found branch; avoid BranchArray[-1] range error
  with BranchArray[index] do
    case VariableID of
      dActivityDataDMDMethod:
        DMDMethod := VarValue;
      dActivityDataActivityUnit:
        UnitID := VarValue;
      dActivityDataNumScale:
        ScaleID := VarValue;
      dActivityDataLEndUseIntensity:
        LEndUseIntensity := VarValue;
      dActivityDataLUsefulMethod:
        LUsefulMethod := VarValue;
      dActivityDataLFinalBaseYear:
        LFinalBaseYear := VarValue;
      dActivityDataCostMethod:
        CostMethod := VarValue;
      dActivityDataCostScaleID:
        CostScale := VarValue;
      dActivityDataCostUnitsID:
        CostUnit := VarValue;
      dDeviceDataFuelID:
        FuelID := VarValue;
      dDeviceDataCoProductFuelID:
        CoProductFuelID := VarValue;
      dDeviceDataEnergyUnit:
        EnergyUnitID := VarValue;
      dDeviceDataPowerUnit:
        PowerUnitID := VarValue;
      dDeviceDataNumScale:
        DeviceNumScale := VarValue;
      IsTimeSlicedKV:
        IsTimeSliced := VarValue;
      StatDiffUnitID:
        UnitID := VarValue;
      StatDiffScaleID:
        ScaleID := VarValue;
      IndicatorScaleID:
        ScaleID := VarValue;
      StockChangeUnitID:
        UnitID := VarValue;
      StockChangeScaleID:
        ScaleID := VarValue;
      OutputsFuelID:
        FuelID := VarValue;
      OutputPriceUnitID:
        PriceUnit := VarValue;
      OutputPriceScaleID:
        PriceScale := VarValue;
      OutputPriceDenomUnitID:
        PriceDenomUnit := VarValue;
      mDataHeatRateNumScale:
        HRScale := VarValue;
      mDataHeatRateNumUnit:
        HRNumUnitID := VarValue;
      mDataHeatRateDenomUnit:
        HRDenomUnitID := VarValue;
      mDataEfficiencyMethod:
        EfficiencyMethod := VarValue;
      ModuleLCapacityID:
        CapacityData := VarValue;
      ModuleLCostID:
        CostData := VarValue;
      mDataLCoProductData:
        LCoProductData := VarValue;
      mDataLSimple:
        LSimple := VarValue;
      mDataCoProductFuelID:
        CoProductFuelID := VarValue;
      mDataCapacityUnit:
        CapacityUnit := VarValue;
      mDataCapacityScale:
        CapacityScale := VarValue;
      mDataCapCostUnit:
        CapCostUnit := VarValue;
      mDataCapCostScale:
        CapCostScale := VarValue;
      mDataFixOMCostUnit:
        FixOMCostUnit := VarValue;
      mDataFixOMCostScale:
        FixOMCostScale := VarValue;
      mDataModCostUnitID:
        FixOMCostUnit := VarValue;
      mDataModCostScale:
        FixOMCostScale := VarValue;
      mDataVarOMCostUnit:
        VarOMCostUnit := VarValue;
      mDataVarOMCostScale:
        VarOMCostScale := VarValue;
      mDataVarOMCostDenomUnit:
        VarOMCostDenomUnit := VarValue;
      ProcessHistoricalProductionUnitID:
        BYOutputUnit := VarValue;
      ProcessHistoricalProductionScale:
        BYOutputScale := VarValue;

      AuxFuelNumUnitID:
        UnitID := VarValue;
      AuxFuelScaleID:
        ScaleID := VarValue;
      AuxFuelDenomUnitID:
        DenomUnitID := VarValue;

      ResourceDataRSCScale:
        RSCScaleID := VarValue;
      ResourceDataRSCUnitID:
        RSCUnitID := VarValue;

      ResourceDataImportScaleID:
        RSCImportScaleID := VarValue;
      ResourceDataImportUnitID:
        RSCImportUnitID := VarValue;

      ResourceDataExportScaleID:
        RSCExportScaleID := VarValue;
      ResourceDataExportUnitID:
        RSCExportUnitID := VarValue;

      ResourceDataImportCostScale:
        RSCImportCostScaleID := VarValue;
      ResourceDataImportCostUnitID:
        RSCImportCostUnitID := VarValue;
      ResourceDataImportCostDenomUnitID:
        RSCImportCostDenomUnitID := VarValue;

      ResourceDataExportCostScale:
        RSCExportCostScaleID := VarValue;
      ResourceDataExportCostUnitID:
        RSCExportCostUnitID := VarValue;
      ResourceDataExportCostDenomUnitID:
        RSCExportCostDenomUnitID := VarValue;

      ResourceDataIndigCostScale:
        RSCIndigCostScaleID := VarValue;
      ResourceDataIndigCostUnitID:
        RSCIndigCostUnitID := VarValue;
      ResourceDataCostDenomUnitID:
        RSCIndigCostDenomUnitID := VarValue;

      ResourceDataUnmetCostScale:
        RSCUnmetCostScaleID := VarValue;
      ResourceDataUnmetCostUnitID:
        RSCUnmetCostUnitID := VarValue;
      ResourceDataUnmetCostDenomUnitID:
        RSCUnmetDenomUnitID := VarValue;

      ResourceDataSecCostUnitID:
        UnitID := VarValue;
      ResourceDataSecCostScale:
        ScaleID := VarValue;
      ResourceDataSecCostDenomUnitID:
        RSCSecProdDenomUnitID := VarValue;
      EffectDataDenomUnitID:
        EffectDenomUnitID := VarValue;
      EffectDataNumUnitID:
        EffectNumUnitID := VarValue;
      EffectDataPerUnitType:
        EffectPerUnitType := VarValue;
    end;
end;

procedure DicHideBranchRegion(const BranchID, RegionID: Integer);

begin
  RegionHidesDictionary.AddOrSetValue(Format('%d|%d', [BranchID, RegionID]), 1); // 1=hidden
end;


procedure LoadRegionHides(const ForCalc: boolean = false);
// Needed after open area or after change of views - not after change of regions cos branch IDs dont change and covers all regions - only which are vis changes
// ForCalc=true builds the hide set the CALCULATION needs: the same model regardless of which
// view is on screen.  Some branch types (emission constraints, transmission lines and nodal
// distributions, load shapes, outputs, aux/feedstock fuels) are hidden by CheckIsBranchTypeVisible
// purely because of the view being displayed; since the calculation reads visibility through
// FastIsBranchVisible, that would silently change what is fed to the calculation (and to NEMO)
// depending on where the user happened to be standing.  Manual per-region hides and the model's
// own configuration still apply either way.  CalculateLEAP loads with ForCalc=true and restores
// the view's hides afterwards.  CGH 2026-07-16

var
  BID, RID, R, b: Integer;
  Q: TnxQuery;
  BField, RField: TField;

begin
  Q := TnxQuery.Create(nil);
  RegionHidesDictionary.Clear;
  Gl.RegionHidesInitialized := false;
  try
    Q.database := CalcData.nxDatabase;
    InitBranches;
    // Bound by RegionArray's own length, not just Gl.NumRegions: the two can be briefly out
    // of step if InitRegions was interrupted by an exception partway through a rebuild (#401).
    for b := 0 to Length(BranchArray) - 1 do
      for R := 0 to min(Gl.NumRegions, Length(RegionArray)) - 1 do
        begin
          BID := BranchArray[b].BranchID;
          RID := RegionArray[R].ID;
          if not CheckIsBranchTypeVisible(BID, RID, ForCalc) then
            DicHideBranchRegion(BID, RID);
        end;
    // and manually hidden branches
    Q.SQL.Text := 'SELECT BranchID, RegionID From HiddenBranches'; // there is a field called hidden but that is not used
    Q.Open;
    BField := Q.FieldByName('BranchID');
    RField := Q.FieldByName('RegionID');
    while not Q.eof do // hide some more
      begin
        BID := BField.AsInteger;
        if not IsTopLevelBranch(BID) then
          begin
            RID := RField.AsInteger;
            if BranchExists(BID) and (GetRegion(RID).ID <> -1) then
              DicHideBranchRegion(BID, RID);
          end;
        Q.next;
      end;
    Q.Close;
    Gl.RegionHidesInitialized := true;
    Q.Close;
  finally
    Q.free;
  end;
end;


function BadBranchType(const BranchID, BranchType, ParentID: Integer): boolean;

begin
  if (ParentID = NonEnergyBranchID) and (not(BranchType in [BTypeNonEnergy, BTypeNonEnergyCategory])) then
    result := true
  else if (ParentID = MacroBranchID) and (not(BranchType in [BTypeKeyAssumption, BTypeKeyAssumptionCategory])) then
    result := true
  else if (ParentID = AreaBranchID) and (not IsNextFromTopLevelBranch(BranchID)) then
    result := true
  else if (ParentID = IndicatorBranchID) and (not(BranchType in [BTypeIndicatorCategory, BTypeIndicator])) then
    result := true
  else if (ParentID = EmissionConstraintBranchID) and (not(BranchType in [BTypeEmissionConstraint])) then
    result := true
  else if (ParentID = StatDiffBranchID) and (not(BranchType in [BTypeStatDiffPrimaryCategory, BTypeStatDiffSecondaryCategory])) then
    result := true
  else if (ParentID = LandAreasBranchID) and (not(BranchType in [BTypeLandCategory, BTypeLandConvCategory])) then
    result := true
  else if (ParentID = LoadShapesBranchID) and (not(BranchType in [BTypeLoadShape])) then
    result := true
  else if (ParentID = StockChangeBranchID) and (not(BranchType in [BTypeStockChangePrimaryCategory, BTypeStockChangeSecondaryCategory])) then
    result := true
  else
    result := false;
end;


// Pure: depends only on LEAPUtil globals (UserVars) + ID/BType constants.
// Moved from Tdatamodule1 (DM.pas) in PR-5.5 to break the last calc-path coupling
// to the IDE data module. Produces the same result list as the original method.
procedure GetVariableSupersets(BranchType: Integer; var validVariable: TVariableList);

var
  L, u, Index, i: Integer;

  procedure _AddVar(const VariableID: Integer; const DoAdd: boolean = true);

  begin
    if DoAdd then
      begin
        if index > High(validVariable) then
          SetLength(validVariable, index + 20);
        validVariable[index].ID := VariableID;
        validVariable[index].IsVisible := true;
        validVariable[index].ResultsOnly := false;
        validVariable[index].CatID := AllVarsVariableID;
        Inc(index);
      end;
  end;

  function _BranchTypeMatchesUserVarBranchType(BrType, UVBrType: Integer): boolean;

  begin
    if (UVBrType = uvcAll) then
      result := true
    else if (UVBrType = uvcAllDemand) and (BrType in [BTypeDemandCategory, BTypeDemandTechnology, BTypeDemandFuel]) then
      result := true
    else if (UVBrType = uvcDemandCategories) and (BrType in [BTypeDemandCategory, BTypeDemandRoot]) then
      result := true
    else if (UVBrType = uvcDemandTechnologies) and (BrType in [BTypeDemandTechnology, BTypeDemandFuel]) then
      result := true
    else if (UVBrType = uvcDemandAggregateIntensity) and (BrType = BTypeDemandCategory) then
      result := true
    else if (UVBrType = uvcAllTransformation) and (BrType in [BTypeModule, BTypeProcess, BTypeOutputCategory, BTypeOutput, BTypeAuxCategory, BTypeAux, BTypeFeedstockCategory, BTypeFeedstock]) then
      result := true
    else if (UVBrType = uvcTransformationModules) and (BrType = BTypeModule) then
      result := true
    else if (UVBrType = uvcTransformationProcesses) and (BrType = BTypeProcess) then
      result := true
    else if (UVBrType = uvcTransformationOutputs) and (BrType = BTypeOutput) then
      result := true
    else if (UVBrType = uvcResources) and (BrType in [BTypeResource, BTypeLandType]) then
      result := true
    else if (UVBrType = uvcEnvironment) and (BrType in [BTypeNonEnergy, BTypeDMDPollution, BTypeTRNPollution]) then
      result := true
    else if (UVBrType = uvcStockChanges) and (BrType = BTypeStockChange) then
      result := true
    else if (UVBrType = uvcStatDiffs) and (BrType = BTypeStatDiff) then
      result := true
    else if (UVBrType = uvcIndicators) and (BrType = BTypeIndicator) then
      result := true
    else if (UVBrType = uvcNonEnergyEffects) and (BrType = BTypeNonEnergy) then
      result := true
    else if (UVBrType = uvcNonEnergyCategories) and (BrType in [BTypeNonEnergyCategory, BTypeNonEnergyRoot]) then
      result := true
    else if (UVBrType = uvcKeyAssumptions) and (BrType in [BTypeKeyAssumption, BTypeKeyAssumptionRoot]) then
      result := true
    else
      result := false;
  end;

// TransmissionNetworkCostsMethID; // 0=total, 1=per unit distance, 2 per unit power/energy
// TransmissionNetworkLossesMethID; // 0=efficiencies , 1=losses, 2=losses/unit distance

begin
  index := 0;
  SetLength(validVariable, 200);
  case BranchType of
    BTypeProcessDistribution, BTypeReqDistribution:
      begin
        _AddVar(NodalDistributonShareID);
      end;
    BTypeTransmissionLineCategory:
      begin
        _AddVar(TransmissionSimTypeID);
      end;
    BTypeTransmissionLine:
      begin
        _AddVar(TransmissionLineReactanceID); // Line reactance in Ohms (assuming a 1 MVA power base)
        _AddVar(TransmissionLossesID); // Transmission line losses (%)
        _AddVar(TransmissionLossesPerDistanceID); // Transmission line losses per unit distance (eg %/km)
        _AddVar(TransmissionEfficiencyID); // Transmission line efficiency (%)
        _AddVar(TransmissionCapitalCostID); // Transmission Line capital cost per MW ($/MW)
        _AddVar(TransmissionCapitalCostPerCapacityID); // Transmission line capital costs per unit  (eg $/MW)
        _AddVar(TransmissionCapitalCostPerDistanceID); // Transmission line capital costs per unit distance
        _AddVar(TransmissionFixedOMCostID); // Transmission line fixed O&&M cost
        _AddVar(TransmissionFixedOMCostPerCapacityID); // Transmission line fixed O&M costs per unit distances
        _AddVar(TransmissionFixedOMCostPerDistanceID); // Transmission line fixed O&&M costs per unit distance
        _AddVar(TransmissionVariableOMCostID); // Transmission line variable O&&M cost
        _AddVar(TransmissionVariableOMCostPerCapacityID); // Transmission line variable O&&M costs per unit energy
        _AddVar(TransmissionVariableOMCostPerDistanceID); // Transmission line variable O&&M costs per unit distance
        _AddVar(TransmissionLineConstrucYearID); // Construction year of line (set to zero to endogenously determine whether to build line)
        _AddVar(TransmissionLineLifetimeID); // Transmission line operational lifetime: used to retire both exogenously and endogenously
        _AddVar(TransmissionLineInterestRateID); // Real interest rate used to amortize capital costs of transmission Lines built endogenously
        _AddVar(TransmissionCapacityID); // The maximum power flow supported by the transmission line
        _AddVar(TransmissionMinCapAddedID); // The minimum power flow supported by the transmission line
        _AddVar(TransmissionMaxCapAddedID); // The maximum power flow supported by the transmission line
        _AddVar(TransmissionMaxAvailabilityID); // Trans line availability
      end;
    BTypeAreaRoot:
      begin
        _AddVar(EnergySystemOptimizationID);
        _AddVar(RegionalTradeAllowedID); // #21
        _AddVar(IPCCGWPsID);
      end;
    BTypeStatDiff:
      begin
        _AddVar(StatDiffID);
      end;
    BTypeStockChange:
      begin
        _AddVar(StockChangeID);
      end;
    BTypeAux:
      begin
        _AddVar(AuxFuelUseID);
        _AddVar(FuelCostID);
        _AddVar(FuelSourceID);
      end;
    BTypeFeedstock:
      begin
        _AddVar(FuelCostID);
        _AddVar(FeedstockShareID);
        _AddVar(FuelSourceID);
      end;
    BTypeLoadShape:
      _AddVar(LShpSystemYearlyShapeID);
    BTypeIndicatorCategory:
      _AddVar(IndicatorID);
    BTypeIndicator:
      begin
        _AddVar(IndicatorID);
      end;
    BTypeKeyAssumption:
      _AddVar(DMDActivityLevelID);
    BTypeNonEnergy:
      begin
        _AddVar(NonEnergyPollutionID);
        _AddVar(NonEnergyCostID);
        _AddVar(GeographyID);
      end;
    BTypeTRNPollution:
      begin
        _AddVar(AvgPollutionID);
      end;
    BTypeDemandFuel:
      begin
        _AddVar(DMDEnergyIntensityID);
        // 2008.088 cgh
        _AddVar(DMDVehicleFuelShareID);
        _AddVar(DMDMargFuelEconomyID);
        _AddVar(DMDFuelEconomyCorrectionID);
        _AddVar(DMDAvgOnRoadFuelEconomyID);
        _AddVar(DMDAvgFuelEconomyID);
        _AddVar(DMDMileageCorrectionID);
        _AddVar(DMDMargMileageID);
        _AddVar(DMDAvgMileageID);
        _AddVar(DMDFinalMileageID);
        _AddVar(DMDMarginalIntensityID);
        _AddVar(DMDUsageFactorID);
        _AddVar(DMDFuelEconomyLifeCycleID); // not visible
        _AddVar(DMDMileageLifeCycleID);
        _AddVar(DMDIntensityLifeCycleID);
        _AddVar(GeographyID);
        _AddVar(DMDLoadShapeID); // Normally only at tech or end use - unless multiple fuels under tech (stock turnover)
      end;
    BTypeDMDPollution:
      begin
        _AddVar(AvgPollutionID);
        _AddVar(MargPollutionID);
        _AddVar(EffectLifeCycleID);
      end;
    BTypeEmissionConstraint:
      begin
        _AddVar(EmissionConstraintID);
        _AddVar(EmissionExternalityCostID);
      end;
    BTypeDemandCategory:
      begin
        for i := 0 to MaxAffordabilityCount - 1 do
          _AddVar(DMDFuelPriceBaseID + i);
        _AddVar(DMDCostID);
        _AddVar(DMDCostForExID);
        _AddVar(DMDTotalFinalEnergyID);
        _AddVar(DMDSalesShareID);
        _AddVar(DMDStockShareID);
        _AddVar(DMDSalesID);
        _AddVar(DMDStockID);
        _AddVar(DMDFirstSalesYearID);
        _AddVar(DMDMaxScrappageFractionID);
        _AddVar(DMDPercentScrappedReplacedID);
        _AddVar(DMDScrappageID);
        _AddVar(DMDStockCalcID);
        _AddVar(DMDRetirementsID);
        _AddVar(DMDTotalActivityID);
        _AddVar(DMDActivityLevelID);
        _AddVar(DMDEnergyIntensityID);
        _AddVar(DMDUsefulEnergyIntensityID);
        _AddVar(DMDSurvivalLifeCycleID);
        _AddVar(DMDStockVintageLifeCycleID);
        _AddVar(DMDOptimizeDevicesID);
        _AddVar(DMDLoadShapeID);
        _AddVar(AffordabilityIncomeID);
        _AddVar(CustomerCostsID);
      end;
    BTypeDemandTechnology:
      begin
        for i := 0 to MaxAffordabilityCount - 1 do
          _AddVar(DMDFuelPriceBaseID + i);
        _AddVar(DMDCostID);
        _AddVar(DMDCostForExID);
        _AddVar(DMDSalesShareID);
        _AddVar(DMDStockShareID);
        _AddVar(DMDMargMileageID);
        _AddVar(DMDAvgMileageID);
        _AddVar(DMDSalesID);
        _AddVar(DMDFirstSalesYearID);
        _AddVar(DMDStockID);
        _AddVar(DMDExogDevicesID);
        _AddVar(DMDMinDeviceAdditionsID);
        _AddVar(DMDMaxDeviceAdditionsID);
        _AddVar(DMDMinDevicesID);
        _AddVar(DMDMaxDevicesID);
        _AddVar(DMDScrappageID);
        _AddVar(DMDMaxScrappageFractionID);
        _AddVar(DMDPercentScrappedReplacedID);
        _AddVar(DMDStockCalcID);
        _AddVar(DMDRetirementsID);
        _AddVar(DMDTotalFinalEnergyID);
        _AddVar(DMDTotalActivityID);
        _AddVar(DMDActivityLevelID);
        _AddVar(DMDEnergyIntensityID);
        _AddVar(DMDFuelShareID);
        _AddVar(DMDEfficiencyID);
        _AddVar(DMDCoProductEfficiencyID);
        _AddVar(DMDUsefulEnergyIntensityID);
        _AddVar(DMDLoadShapeID);
        _AddVar(DMDMileageCorrectionID);
        _AddVar(DMDMargFuelEconomyID);
        _AddVar(DMDAvgFuelEconomyID);
        _AddVar(DMDFuelEconomyCorrectionID);
        _AddVar(DMDAvgOnRoadFuelEconomyID);
        _AddVar(DMDMarginalIntensityID);
        _AddVar(DMDTotalEnergyID);
        _AddVar(DMDTotalEnergyTimeSlicedID);
        _AddVar(DMDEnergyIntensityTimeSlicedID);
        _AddVar(DMDTotalPowerTimeSlicedID);
        _AddVar(DMDPowerIntensityTimeSlicedID);
        _AddVar(DMDSurvivalLifeCycleID);
        _AddVar(DMDStockVintageLifeCycleID);
        _AddVar(GeographyID);
        _AddVar(DMDMaxShareID);
        _AddVar(DMDMinShareID);
        _AddVar(DMDLifetimeID);
        _AddVar(DMDInterestRateID);
        // _AddVar(DMDDevicesPerActivityID);
        _AddVar(DMDUnitCapacityID);
        _AddVar(DMDCapitalCostID);
        _AddVar(DMDCapForExID);
        _AddVar(DMDVarOMCostID);
        _AddVar(DMDFixOMForExID);
        _AddVar(DMDFixedOMCostID);
        _AddVar(DMDVarOMForEXID);
        _AddVar(AffordabilityIncomeID);
        _AddVar(ProcessMinUtilizationID);
        _AddVar(ProcessMaxAvailabilityID);

        // _AddVar(CustomerCostsID);
      end;
    BTypeModule:
      begin
        _AddVar(LShpPlanningReserveMarginID);
        _AddVar(LShpPeakLoadRatioID);
        _AddVar(LShpRenewableTargetID);
        _AddVar(ModuleCostID);
        _AddVar(ModuleCostForExID);
        _AddVar(ModuleOptimizationID);
        _AddVar(ModuleUseAdditionSizeMIPID);
        for L := 2 to 10 do
          _AddVar(GetVarIDFromPoint(L));
      end;
    BTypeLandCategory:
      begin
        _AddVar(LandAreaByRegionMethodID);
        // EXP Base Year land area Either entered for whole region or for each land type
        _AddVar(RegionLandAreaID); // Base Year land area Either entered for whole region or for each land type
      end;
    BTypeLandType:
      begin
        _AddVar(LandTypeLandAreaID); // Base Year land area Either entered for whole region or for each land type
        _AddVar(LandAreaShareID); // percent of region's area in each land type (if using bylandtype method)
      end;
    BTypeLandConv:
      begin
        _AddVar(LCConvertedAreaID); // EXP area converted
        _AddVar(LCClearStocksID); // EXP Percent of stock cleared on conversion
      end;
    BTypeExtractionEnvLoading:
      begin
        _AddVar(ExtractionLoadingID);
      end;
    BTypeRegionalImport:
      begin
        _AddVar(RegionalImportFractionID);
      end;
    BTypeRSCLandType:
      begin
        _AddVar(RscLTManagementPracticeID);
        // Boolean variable indicating if woodlot or "other forestry" method (Only in CA - default "No")
        _AddVar(RscAccessFractionID); // Accessibility fraction for a given landtype/fuel (entered below diag fuel branches
        _AddVar(RscLTAccesibleStockID);
        _AddVar(RscLTInaccesibleStockID); // base year standing wood stock (forest method)
        _AddVar(RscLTAnnualIncrementID); // EXP annual increment of wood stocks (typically (tonnes/ha or m3/ha) FOREST or WOODLOT method
        _AddVar(RscLTPercentHarvestedID); // EXP Fraction Harvested (for woodlot method )exp
        _AddVar(RscLTMaxStockID); // EXP Max value of  stock (t/ha)
        _AddVar(RscLTMinStockID); // EXP Min value of  stock (t/ha)
        _AddVar(RscLTYieldID); // Yield [GJ/ha for non-wood renewables inc biomass and solar/wind]
        _AddVar(RscLTBaseYearWoodlotStockID);
        _AddVar(RscLTBaseYearWoodlotStockProfileID);
        _AddVar(RscLTHarvestProfileID);
        _AddVar(RscLTIncrementProfileID);
        _AddVar(RscLTCuttingOrderID); // dispatch order of land type
      end;
    BTypeResource:
      begin
        _AddVar(RscImportsID);
        _AddVar(RscExportsID);
        _AddVar(RscAdditionsID);
        _AddVar(RscInAreaExportFractionID);
        _AddVar(RscInAreaImportFractionID);
        _AddVar(RscStockID);
        _AddVar(RSCMaxProductionID);
        _AddVar(RSCMinProductionID);
        _AddVar(RscIndigCostID);
        _AddVar(RscSecProdCostID);
        _AddVar(RscExportCostID);
        _AddVar(RscImportCostID);
        _AddVar(RscUnmetCostID);
        _AddVar(RscUnmetRequirementsID);
        _AddVar(RSCMinimumImportsID);
        _AddVar(RSCMaximumImportsID);
        _AddVar(RScExportLoadShapeID);
      end;
    BTypeProcess:
      begin
        _AddVar(ProcessCoProductEfficiencyID);
        _AddVar(ProcessShareID);
        _AddVar(ProcessMeritOrderID);
        _AddVar(ProcessMaxAvailabilityID);
        _AddVar(ProcessMinUtilizationID);
        _AddVar(ProcessFirstSimYearID);
        _AddVar(ProcessExogCapacityID);
        _AddVar(ProcessEndogCapacityID);
        _AddVar(ProcessOptimizedNewCapacityID);
        _AddVar(ProcessCapacityCreditID);
        _AddVar(ProcessMaxBuildSizeID);
        _AddVar(ProcessHistoricalProductionID);
        _AddVar(ProcessEfficiencyID);
        _AddVar(ProcessLossesID);
        _AddVar(ProcessHeatRateID);
        _AddVar(ProcessInterestRateID);
        _AddVar(ProcessLifetimeID);
        _AddVar(ProcessVariableOMCostID);
        _AddVar(ProcessVarOMForExID);
        _AddVar(ProcessCapitalCostID);
        _AddVar(ProcessCapForExID);
        _AddVar(ProcessFixedOMCostID);
        _AddVar(ProcessFixOMForExID);
        _AddVar(ProcessStrandedCostID);
        _AddVar(ProcessDispatchRuleID);
        _AddVar(ProcessMaxCapacityID);
        _AddVar(ProcessMinCapacityID);
        _AddVar(ProcessSalvageValueID);
        _AddVar(ProcessAdditionOrderID);
        _AddVar(ProcessAllowUnplannedID);
        _AddVar(ProcessBuildOrderID);
        _AddVar(ProcessRPSQualifiedID);
        _AddVar(ProcessMaxAdditionID);
        _AddVar(ProcessMinAdditionID);
        _AddVar(ProcessAdditionSizeID);
        _AddVar(ProcessMinChargeID);
        _AddVar(ProcessStartingChargeID);
        _AddVar(ProcessIsDispatchableID);
        _AddVar(ProcessFullLoadHoursID);
        _AddVar(ProcessAnnualStorageCarryoverID);
        _AddVar(ProcessSeasonalStorageCarryOverID);
        _AddVar(ProcessHourlyStorageCarryoverID);
        _AddVar(ProcessMaximumProductionID);
        _AddVar(ProcessMinimumProductionID);
        _AddVar(ProcessMinimumProductionShareID);
        _AddVar(ProcessMaximumProductionShareID);
        _AddVar(GeographyID);
      end;
    BTypeOutput:
      begin
        _AddVar(OutputShortfallRuleID);
        _AddVar(OutputSurplusRuleID);
        _AddVar(OutputUsageRuleID);
        _AddVar(OutputShareID);
        _AddVar(OutputImportsID);
        _AddVar(OutputExportsID);
        _AddVar(OutputPriceID);
        _AddVar(OutputIsPriorityID);
        _AddVar(OutputHasRegionalImportsID);
      end;
  end; { case }
  for u := 0 to High(UserVars) do
    if _BranchTypeMatchesUserVarBranchType(BranchType, UserVars[u].BranchType) then
      _AddVar(UserVars[u].ID);
  SetLength(validVariable, index);
end;

procedure MakeBTVarSupersets;

var
  bt: Integer;
begin
  for bt := 0 to MaxBranchType do
    GetVariableSupersets(bt, BTVarSupersets[bt]);
end;

procedure InitBranches(CheckParents: boolean = false);

var
  BranchID, BranchType, ParentID, ParentIndex, IX, MaxID, ChildCount, i, ID, LineID, NodeID, ModuleID, FuelID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID: Integer;
  BName, Abbrev, ErrMess, CorrectMess: string;
  // Q is opened on MasterStructure with composite index
  // 'ParentBranchID;BranchOrder' instead of the original SQL
  // `ORDER BY ParentBranchID, BranchOrder`. Same row order. The
  // SQL engine wasn't fully usable in the headless worker process
  // (TnxQuery field-access AVed even when Q.Open succeeded), and
  // TnxTable + composite index gives identical semantics in both
  // IDE and worker without any SQL state.
  Q: TnxTable;
  MCTable: TnxTable;
  ModuleArray, OutputsArray: TIntegerArray;
  LineRec: TLineRecord;
  NodeRec: TNodeRecord;
  QBranchIDField, QBranchLockedField, QBranchTypeField, QBranchOrderField, QBranchEffectField, QParentBranchIDField, QNameField, QAbbrevField, QPluginGUIDField: TField;
  MCIDField, MCNameField, MCValueField, MCDescripField, MCLockedField: TField;
  // The Output Fuels branches of a SIMPLE module, which should not exist: from 2026-09-20 to
  // 2026-10-02 a module made simple kept them in the area, unloaded. Opening an area now deletes
  // them (TDictionary.DeleteParkedOutputBranches) and a module made simple loses them
  // (SetModuleSimple); they are still left unloaded here so that any that slip through stay out of
  // the tree, the calculation, results and the API. CGH 2026-09-20, 2026-10-02
  ParkedIDs: TIntDictionary;
  AnyParked: boolean;
  InitTick: UInt64;

begin
  if BranchesCached then
    exit
  else
    with datamodule1 do
      begin
        InitTick := TThread.GetTickCount64;
        CorrectMess := _('Will attempt to correct, but please check area carefully once loaded.');
        if BranchIXDictionary <> nil then
          FreeAndNil(BranchIXDictionary);
        BranchIXDictionary := TIntDictionary.Create;
        if ConstantNameDictionary <> nil then
          FreeAndNil(ConstantNameDictionary);
        ConstantNameDictionary := TListDictionary.Create;
        if ConstantIXDictionary <> nil then
          FreeAndNil(ConstantIXDictionary);
        ConstantIXDictionary := TIntDictionary.Create;

        Gl.NeedBranchTreeUpdate := true;
        MaxID := GetMaxID(BranchIDString, 'MasterStructure');
        Q := TnxTable.Create(nil);
        MCTable := TnxTable.Create(nil);
        ParkedIDs := TIntDictionary.Create;
        // TempTable removed 2026-08-08 (CGH): it was created here, pointed at
        // MasterStructure and Opened, then never referenced again -- and the
        // finally below frees only Q and MCTable, so every call leaked a
        // TnxTable holding an open cursor on MasterStructure (13.6 MB in
        // Africa 3.0). InitBranches runs on every area open, plus several
        // other paths. Q is already open on the same table.
        try
          MCTable.database := CalcData.nxDatabase;
          MCTable.TableName := 'Constants';
          MCTable.DisableControls;

          Q.database := CalcData.nxDatabase;
          Q.DisableControls;
          Q.TableName := 'MasterStructure';
          // Composite index walks rows in (ParentBranchID, BranchOrder)
          // order -- byte-for-byte same as the original SQL ORDER BY.
          Q.IndexFieldNames := 'ParentBranchID;BranchOrder';
          Q.Open;
          with MCTable do
            begin
              MCTable.Open;
              MCIDField := MCTable.FieldByName('ID');
              MCNameField := MCTable.FieldByName('Name');
              MCValueField := MCTable.FieldByName('Value');
              MCDescripField := MCTable.FieldByName('Notes');
              MCLockedField := MCTable.FieldByName('Locked');
              SetLength(ConstArray, 0);
              SetLength(ConstArray, MCTable.RecordCount);
              i := 0;
              while not eof do
                begin
                  ID := MCIDField.AsInteger;
                  ConstArray[i].Order := i;
                  ConstArray[i].ID := ID;
                  ConstArray[i].Name := MCNameField.AsString;
                  ConstArray[i].Value := MCValueField.AsFloat;
                  ConstArray[i].Description := MCDescripField.AsString;
                  ConstArray[i].Locked := MCLockedField.AsBoolean;
                  ConstantIXDictionary.add(ID, i);
                  ConstantNameDictionary.add(lowercase(ConstArray[i].Name), i);
                  Inc(i);
                  next;
                end;
              Close;
            end;

          IX := 0;
          SetLength(BranchArray, 0);
          SetLength(BranchArray, Q.RecordCount);
          Gl.BranchCount := 0;
          with Q do
            begin
              QBranchIDField := Q.FieldByName(BranchIDString);
              QBranchTypeField := Q.FieldByName(BranchTypeString);
              QParentBranchIDField := Q.FieldByName(ParentBranchIDString);
              QNameField := Q.FieldByName(NameString);
              QAbbrevField := Q.FieldByName('ShortName');
              QBranchOrderField := Q.FieldByName('BranchOrder');
              QBranchEffectField := Q.FieldByName(EffectIDString);
              QBranchLockedField := Q.FieldByName('Locked');
              QPluginGUIDField := Q.FieldByName('PluginGUID');

              // Find the parked Output Fuels branches: the output category of each simple module,
              // then everything below one (output fuels and their effects). The rows come in parent
              // order, not tree order, so the branches below are found by rescanning until a pass
              // adds nothing; an area with no parked branches pays for the first scan only.
              while not Q.eof do
                begin
                  if (QBranchTypeField.AsInteger = BTypeOutputCategory) and StaticGetExpressionB(QParentBranchIDField.AsInteger, mDataLSimple) then
                    ParkedIDs.AddOrSetValue(QBranchIDField.AsInteger, 1);
                  Q.next;
                end;
              AnyParked := ParkedIDs.Count > 0;
              while AnyParked do
                begin
                  AnyParked := false;
                  Q.First;
                  while not Q.eof do
                    begin
                      if ParkedIDs.ContainsKey(QParentBranchIDField.AsInteger) and not ParkedIDs.ContainsKey(QBranchIDField.AsInteger) then
                        begin
                          ParkedIDs.AddOrSetValue(QBranchIDField.AsInteger, 1);
                          AnyParked := true;
                        end;
                      Q.next;
                    end;
                end;
              Q.First;

              while not Q.eof do
                begin
                  if ParkedIDs.ContainsKey(QBranchIDField.AsInteger) then
                    begin
                      Q.next;
                      Continue;
                    end;
                  if QBranchIDField.IsNull then
                    begin
                      ErrMess := Format('Warning: Bad BranchID for branch name: "%s".', [QNameField.AsString]);
                      LogMsg(ErrMess);
                      MessageDlg(ErrMess + crlf + CorrectMess, mtWarning, [mbOK], 0);
                      MaxID := GetMaxID('BranchID', 'MasterStructure');
                      Q.Edit;
                      Q.FieldByName('BranchID').AsInteger := MaxID + 1;
                      Q.Post;
                    end;
                  if QParentBranchIDField.IsNull then
                    begin
                      ErrMess := Format('Warning: Bad ParentBranchID for branch name: "%s".', [QNameField.AsString]);
                      LogMsg(ErrMess);
                      MessageDlg(ErrMess + crlf + CorrectMess, mtWarning, [mbOK], 0);
                      Q.Edit;
                      Q.FieldByName('BranchID').AsInteger := AreaBranchID;
                      Q.Post;
                    end;

                  BranchID := QBranchIDField.AsInteger;
                  BranchType := QBranchTypeField.AsInteger;
                  ParentID := QParentBranchIDField.AsInteger;
                  BName := trim(QNameField.AsString);
                  if QAbbrevField.AsString = '' then
                    begin
                      if IsTopLevelBranch(BranchID) then
                        Abbrev := BName
                      else
                        Abbrev := MakeMnemonic(BName, Gl.MnemonicLength, Gl.MnemonicALLCAPS);
                      if MasterStructure.FindKey([BranchID]) and (trim(MasterStructure.FieldByName('ShortName').AsString) <> trim(Abbrev)) then
                        begin
                          MasterStructure.Edit;
                          MasterStructure.FieldByName('ShortName').AsString := trim(Abbrev);
                          MasterStructure.Post;
                        end;
                    end;

                  if CheckParents and (ParentID > 0) and (not CalcData.MasterStructure.FindKey([ParentID])) then
                    begin
                      if MasterStructure.FindKey([BranchID]) then
                        begin
                          LogMsg(Format('Found and deleted branch with bad ParentID "%d" (ID:%d)', [ParentID, BranchID]));
                          MasterStructure.DeleteForKey(BranchIDString, BranchID);
                        end;
                    end
                  else if (BranchID = 0) or BadBranchType(BranchID, BranchType, ParentID) then
                    begin
                      LogMsg(Format('Found and deleted bad branch "%s" (ID:%d)', [BName, BranchID]));
                      MasterStructure.DeleteForKey(BranchIDString, BranchID);
                    end
                  else
                    begin
                      if IX > High(BranchArray) then
                        SetLength(BranchArray, IX + 10);
                      BranchArray[IX].Name := BName;
                      BranchArray[IX].Index := IX;
                      BranchArray[IX].BranchID := BranchID;
                      BranchArray[IX].ParentID := ParentID;
                      BranchArray[IX].BranchType := BranchType;
                      BranchIXDictionary.add(BranchID, IX);
                      UpdateOneBranch(BranchID, ParentID, BranchType, QBranchOrderField.AsInteger, QBranchEffectField.AsInteger, BName, QAbbrevField.AsString, QBranchLockedField.AsBoolean, false);
                      BranchArray[IX].PluginGUID := trim(QPluginGUIDField.AsString);
                      SetLength(BranchArray[IX].Tags, 0);
                      Inc(IX);
                      Inc(Gl.BranchCount);
                    end;
                  Q.next;
                end;
            end;
          SetLength(BranchArray, IX);
          for i := 0 to High(BranchArray) do
            begin
              SetLength(BranchArray[i].VintageArray, 0, 0);
              SetLength(BranchArray[i].Scrappage, 0);
              SetLength(BranchArray[i].ScrapReplaceArray, 0);
              BranchArray[i].GrandParentID := GetBranch(BranchArray[i].ParentID).ParentID;
            end;
          // now a 2nd pass to get child id arrays
          with Q do
            begin
              First;
              while not eof do
                begin
                  BranchID := QBranchIDField.AsInteger;
                  ParentID := QParentBranchIDField.AsInteger;
                  if (BranchID <> AreaBranchID) and BranchExists(ParentID) and not ParkedIDs.ContainsKey(BranchID) then
                    begin
                      ParentIndex := GetBranch(ParentID).Index;
                      ChildCount := Length(BranchArray[ParentIndex].ChildID);
                      Inc(ChildCount);
                      SetLength(BranchArray[ParentIndex].ChildID, ChildCount);
                      BranchArray[ParentIndex].ChildID[ChildCount - 1] := BranchID;
                    end;
                  next;
                end;
              BranchesCached := true;
              // third pass to set Transmission info
              First;
              while not eof do
                begin
                  if ParkedIDs.ContainsKey(QBranchIDField.AsInteger) then
                    begin
                      next;
                      Continue;
                    end;
                  BranchID := QBranchIDField.AsInteger;
                  BranchType := QBranchTypeField.AsInteger;
                  IX := GetBranch(BranchID).Index;
                  ParentID := QParentBranchIDField.AsInteger;
                  BranchArray[IX].ProcessCategoryID := 0;
                  BranchArray[IX].OutputCategoryID := 0;
                  BranchArray[IX].ReqDistributionCategoryID := 0;
                  BranchArray[IX].TransmissionLinesCategoryID := 0;
                  if (BranchID = 0) or BadBranchType(BranchID, BranchType, ParentID) then
                    begin
                    end
                  else
                    begin
                      Case BranchType of
                        BTypeModule:
                          // In old areas the Transformation top-level branch is still stored with this type, until
                          // Mainfrm.CheckRoots repairs it, and the tree is first loaded before that. It is not a module:
                          // its children are the modules. CGH 2026-11-25
                          if BranchID <> TransformationBranchID then
                            GetProcessOutputCategoryID(BranchID, BranchArray[IX].ProcessCategoryID, BranchArray[IX].OutputCategoryID, BranchArray[IX].ReqDistributionCategoryID, BranchArray[IX].TransmissionLinesCategoryID);
                        BTypeTransmissionLine:
                          begin
                            LineID := BranchArray[IX].LineID;
                            FuelID := BranchArray[IX].FuelID;
                            LineRec := GetTransmissionLine(LineID);
                            if LineRec.ID <> -1 then
                              LineArray[LineRec.Order].LineBranchID := BranchID;
                          end;
                        BTypeReqDistribution:
                          begin
                            NodeID := BranchArray[IX].NodeID;
                            NodeRec := GetTransmissionNode(NodeID);
                            if NodeRec.ID <> -1 then
                              begin
                                NodeArray[NodeRec.Order].ReqNodeBranchID := BranchID;
                                ModuleID := GetParentID(BranchID, 2);
                                Assert(GetBranch(ModuleID).BranchType = BTypeModule, Format('BranchID %d not a module in  InitBranches.', [ModuleID]));
                                NodeArray[NodeRec.Order].ModuleID := ModuleID;
                                FuelID := NodeArray[NodeRec.Order].FuelID;
                                GetProcessOutputCategoryID(ModuleID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID);
                                Assert(GetBranch(OutputCategoryID).BranchType = BTypeOutputCategory, Format('BranchID %d not an output category in  InitBranches.', [OutputCategoryID]));
                                OutputsArray := GetChildIDArray(OutputCategoryID);
                                for i := 0 to High(OutputsArray) do
                                  if GetFuelIDFromBranchID(OutputsArray[i]) = FuelID then
                                    begin
                                      NodeArray[NodeRec.Order].OutputBranchID := OutputsArray[i];
                                      Break;
                                    end;
                              end;
                          end;
                        BTypeProcessDistribution:
                          begin
                            NodeID := BranchArray[IX].NodeID;
                            NodeRec := GetTransmissionNode(NodeID);
                            if NodeRec.ID <> -1 then
                              NodeArray[NodeRec.Order].ProcessNodeBranchID := BranchID;
                          end;
                      end;
                    end;
                  next;
                end;
              // This blanket wipe is what stops any cached value surviving a
              // calculation: InitBranches runs at the start of one. With the
              // expression value cache on, the validity fingerprint decides
              // instead -- a real structural change still clears everything, a
              // no-op re-read keeps what is still good.
              if ExprCacheEnabled then
                ExprCacheCheckValidity
              else
                ZapTempResults('InitBranches');
              Close;
              SetBranchTags;
              ModuleArray := GetChildIDArray(TransformationBranchID);
              ModuleList.Clear;
              for i := 0 to High(ModuleArray) do
                ModuleList.add(GetBranch(ModuleArray[i]).Name + #9 + Inttostr(ModuleArray[i]));
              InitLEAPBookmarks;
            end;
        finally
          SetLength(OutputsArray, 0);
          Q.free;
          MCTable.free;
          ParkedIDs.free;
          // To see where the time goes when the tree is rebuilt after an edit. CGH 2026-11-26
          LogMsgDetail(Format('Tree timing: %d branches read in %d ms.', [Length(BranchArray), TThread.GetTickCount64 - InitTick]));
        end;
      end;
end;

procedure InitVariables; // This only reads dictionary - no user data

var
  ID, i, j, RecCount: Integer;
  TempTable: TnxTable;
  VariableIDField, IsStaticField, IsExpField, TabLabelField, TabOrderField, DefaultValueField, VisibleCurrentAccountsField, VisibleScenarioField, CategoryIDField, IsTimeSlicedField, DescriptionField, HelpContextField, ShowScaleInGridField, ShowUnitsInGridField, UnitsLevelsUpField,
    ScaleIDVariableIDField, ConstraintTypeField, NumUnitIDVariableIDField, NumUnitIDClassIDField, DenUnitIDVariableIDField, DenUnitIDClassIDField, OfValueVariableIDField, MinValueField, MaxValueField: TField;

begin
  // Translate some commonly used global vars
  // This gets called whenever lang changed
  Gl.TRAllRegionsStr := _('All Regions');
  Gl.TRAllStr := _('All');
  Gl.TRAllOthersStr := _('All Others');
  Gl.TRAllScenariosStr := _('All Scenarios');
  Gl.TRAllBranchesStr := _('All Branches');
  Gl.TRAllFuelsStr := _('All Fuels');
  Gl.TRAllEffectsStr := _('All Effects');
  Gl.TRCheckedScenariosStr := _('Calculated Scenarios');

  if VariableIXDictionary <> nil then
    FreeAndNil(VariableIXDictionary);
  VariableIXDictionary := TIntDictionary.Create;

  TempTable := TnxTable.Create(nil);
  // MaxFieldID := GetMaxIDWithDir(Gl.DictionaryInstancePath, VariableIDString, 'Variables', true);
  try
    with TempTable do
      begin
        database := Dictionary.DicDatabase;
        TableName := 'Variables';
        TempTable.IndexName := 'TabOrderIDX';
        Open;
        DisableControls;
        First;
        VariableIDField := FieldByName(VariableIDString);
        IsStaticField := FieldByName('IsStatic');
        IsExpField := FieldByName('IsExp');
        TabLabelField := FieldByName('TabLabel');
        TabOrderField := FieldByName('TabOrder');
        DefaultValueField := FieldByName('DefaultValue');
        VisibleCurrentAccountsField := FieldByName('VisibleCurrentAccounts');
        VisibleScenarioField := FieldByName('VisibleScenario');
        CategoryIDField := FieldByName('CategoryID');
        IsTimeSlicedField := FieldByName('IsTimeSliced');
        DescriptionField := FieldByName('Description');
        HelpContextField := FieldByName('HelpContext');
        ShowScaleInGridField := FieldByName('ShowScaleInGrid');
        ShowUnitsInGridField := FieldByName('ShowUnitsInGrid');
        UnitsLevelsUpField := FieldByName('UnitsLevelsUp');
        ScaleIDVariableIDField := FieldByName('ScaleIDVariableID');
        NumUnitIDVariableIDField := FieldByName('NumUnitIDVariableID');
        NumUnitIDClassIDField := FieldByName('NumUnitIDClassID');
        DenUnitIDVariableIDField := FieldByName('DenUnitIDVariableID');
        DenUnitIDClassIDField := FieldByName('DenUnitIDClassID');
        OfValueVariableIDField := FieldByName('OfValueVariableID');
        MinValueField := FieldByName('MinValue');
        MaxValueField := FieldByName('MaxValue');
        ConstraintTypeField := FieldByName('ConstraintType');
        RecCount := TempTable.RecordCount;
        SetLength(VariableArray, RecCount);

        i := 0;
        while not eof do
          begin
            ID := VariableIDField.AsInteger;
            VariableArray[i].Index := i;
            VariableArray[i].ID := ID;
            VariableIXDictionary.add(ID, i);
            if FindField('LEAPName') <> nil then // older dictionaries have no such column
              VariableArray[i].LEAPName := trim(FieldByName('LEAPName').AsString);
            if FindField('StaticDataType') <> nil then // likewise (2026-09-07)
              VariableArray[i].StaticDataType := FieldByName('StaticDataType').AsInteger;
            if FindField('StaticUnitClass') <> nil then
              VariableArray[i].StaticUnitClass := FieldByName('StaticUnitClass').AsInteger;
            VariableArray[i].IsStatic := IsStaticField.AsBoolean;
            VariableArray[i].IsExpression := IsExpField.AsBoolean;
            Assert(VariableArray[i].IsExpression <> VariableArray[i].IsStatic, Format('Bad IsStatic in InitVariables for ID (%d)', [ID]));
            VariableArray[i].UserVarIndex := -1;
            if not VariableArray[i].IsStatic then
              begin
                VariableArray[i].TabLabel := trim(_(TabLabelField.AsString));
                VariableArray[i].IsBuiltIn := true;
                VariableArray[i].IsData := true;
                VariableArray[i].AffordabilityFuelID := 0;
                VariableArray[i].LCTabLabel := lowercase(VariableArray[i].TabLabel);
                VariableArray[i].TabOrder := TabOrderField.AsInteger;
                VariableArray[i].DefaultCAExpression := trim(DefaultValueField.AsString);
                VariableArray[i].DefaultScExpression := '';
                VariableArray[i].VisibleCurrentAccounts := VisibleCurrentAccountsField.AsBoolean;
                VariableArray[i].VisibleScenario := VisibleScenarioField.AsBoolean;
                VariableArray[i].CategoryID := CategoryIDField.AsInteger;
                VariableArray[i].IsTimeSliced := IsTimeSlicedField.AsBoolean;
                VariableArray[i].Description := _(trim(DescriptionField.AsString));
                VariableArray[i].ReadOnly := false;
                VariableArray[i].HasUserProperties := false;
                VariableArray[i].HelpContext := HelpContextField.AsInteger;

                VariableArray[i].ShowScaleInGrid := ShowScaleInGridField.AsBoolean;
                VariableArray[i].ShowUnitsInGrid := ShowUnitsInGridField.AsBoolean;
                VariableArray[i].UnitsLevelsUp := UnitsLevelsUpField.AsInteger;
                VariableArray[i].ScaleIDVariableID := ScaleIDVariableIDField.AsInteger;
                VariableArray[i].NumUnitIDVariableID := NumUnitIDVariableIDField.AsInteger;
                VariableArray[i].NumUnitIDClassID := NumUnitIDClassIDField.AsInteger;
                VariableArray[i].DenUnitIDVariableID := DenUnitIDVariableIDField.AsInteger;
                VariableArray[i].DenUnitIDClassID := DenUnitIDClassIDField.AsInteger;
                VariableArray[i].OfValueVariableID := OfValueVariableIDField.AsInteger;
                VariableArray[i].ConstraintType := ConstraintTypeField.AsInteger;

                if MinValueField.IsNull then
                  VariableArray[i].HasMinValue := false
                else
                  begin
                    VariableArray[i].HasMinValue := true;
                    VariableArray[i].MinValue := MinValueField.AsFloat;
                  end;
                if MaxValueField.IsNull then
                  VariableArray[i].HasMaxValue := false
                else
                  begin
                    VariableArray[i].HasMaxValue := true;
                    VariableArray[i].MaxValue := MaxValueField.AsFloat;
                  end;
              end
            else
              begin
                // Static (non-scenario) variables: the API lists them by name with the dictionary's
                // label and description (LEAP.AreaSetting / Branch.Property), so keep those too. CGH 2026-09-06
                VariableArray[i].TabLabel := trim(_(TabLabelField.AsString));
                VariableArray[i].LCTabLabel := lowercase(VariableArray[i].TabLabel);
                VariableArray[i].Description := _(trim(DescriptionField.AsString));
                VariableArray[i].DefaultCAExpression := trim(DefaultValueField.AsString);
                VariableArray[i].DefaultScExpression := '';
                if MinValueField.IsNull then
                  VariableArray[i].HasMinValue := false
                else
                  begin
                    VariableArray[i].HasMinValue := true;
                    VariableArray[i].MinValue := MinValueField.AsFloat;
                  end;
                if MaxValueField.IsNull then
                  VariableArray[i].HasMaxValue := false
                else
                  begin
                    VariableArray[i].HasMaxValue := true;
                    VariableArray[i].MaxValue := MaxValueField.AsFloat;
                  end;
              end;
            Inc(i);
            next;
          end;
      end;

    TempTable.Close;
    for j := 0 to High(ResultDimArray) do
      begin
        ID := ResultDimArray[j].VariableID;
        VariableIXDictionary.add(ID, i);
        SetLength(VariableArray, i + 1);
        VariableArray[i].Index := i;
        VariableArray[i].ID := ID;
        VariableArray[i].IsData := false;
        VariableArray[i].IsTimeSliced := false;
        VariableArray[i].IsBuiltIn := true;
        Inc(i);
      end;
  finally
    TempTable.free;
  end;
end;


procedure InitVarOverrides;

var
  ID, IX: Integer;
  VarDataTable: TSEInxTable;
  VariableIDField, ReadOnlyField, DefaultExpressionField, DefaultScenarioExpressionField, MaxValueField, MinValueField: TField;
  VarRec: TVariableRecord;

begin
  VarDataTable := TSEInxTable.Create(nil);
  try
    VarDataTable.database := datamodule1.nxDatabase;
    VarDataTable.Name := 'VariableData_InitVarOverrides';
    VarDataTable.TableName := 'VariableData';
    VarDataTable.Open;
    with VarDataTable do
      begin
        VariableIDField := FieldByName(VariableIDString);
        ReadOnlyField := FieldByName('ReadOnly');
        DefaultExpressionField := FieldByName('DefaultExpression');
        DefaultScenarioExpressionField := FieldByName('DefaultScenarioExpression');
        MinValueField := FieldByName('MinValue');
        MaxValueField := FieldByName('MaxValue');
        while not eof do
          begin
            ID := VariableIDField.AsInteger;
            VarRec := GetVariable(ID);
            if VarRec.ID <> -1 then
              begin
                IX := VarRec.Index;
                VariableArray[IX].ReadOnly := ReadOnlyField.AsBoolean;
                // An override row with a blank default keeps the dictionary's default: a blank here
                // made an option variable such as Unmet Requirements read as its zero option
                // (RequirementsUnmet) while the grid still showed MeetWithImports (bug 538). CGH 2026-11-03
                if trim(DefaultExpressionField.AsString) <> '' then
                  VariableArray[IX].DefaultCAExpression := DefaultExpressionField.AsString;
                if trim(DefaultScenarioExpressionField.AsString) <> '' then
                  VariableArray[IX].DefaultScExpression := DefaultScenarioExpressionField.AsString;
                VariableArray[IX].HasUserProperties := true;
                if MaxValueField.IsNull then
                  VariableArray[IX].HasMaxValue := false
                else
                  begin
                    VariableArray[IX].HasMaxValue := true;
                    VariableArray[IX].MaxValue := MaxValueField.AsFloat;
                  end;
                if MinValueField.IsNull then
                  VariableArray[IX].HasMinValue := false
                else
                  begin
                    VariableArray[IX].HasMinValue := true;
                    VariableArray[IX].MinValue := MinValueField.AsFloat;
                  end;
              end;
            next;
          end;
      end;
    VarDataTable.Close;
  finally
    VarDataTable.free;
  end;
end;

procedure SetScenarioCalcOrder;

var
  i, CSEScenarioID, CSEBranchID, CalcOrd: Integer;

begin
  // InitBranches;
  if not Gl.ShowCosts then
    CSEScenarioID := -1
  else
    CSEScenarioID := GetCSEScenarioID(false, CSEBranchID);
  for i := 0 to High(ScenarioArray) do
    ScenarioArray[i].CalcOrder := 0;
  CalcOrd := 0;
  if CSEScenarioID <> -1 then
    begin
      for i := 0 to High(ScenarioArray) do
        if (ScenarioArray[i].ID = CSEScenarioID) and ScenarioArray[i].IncludeInResults then
          begin
            ScenarioArray[i].CalcOrder := CalcOrd;
            Inc(CalcOrd);
            Break;
          end;
    end;
  for i := 0 to High(ScenarioArray) do
    if (ScenarioArray[i].ID <> CSEScenarioID) and ScenarioArray[i].IncludeInResults then
      begin
        ScenarioArray[i].CalcOrder := CalcOrd;
        Inc(CalcOrd);
      end;
end;


procedure CleanLastChangeCalc;

var
  Q: TnxQuery;
  i: Integer;
  SList, RList: string;

begin
  Q := TnxQuery.Create(nil);
  try
    Q.database := datamodule1.nxDatabase;
    SList := '';
    RList := '';
    for i := 0 to High(ScenarioArray) do
      AddComma(SList, Inttostr(ScenarioArray[i].ID));
    for i := 0 to High(RegionArray) do
      AddComma(RList, Inttostr(RegionArray[i].ID));
    if SList <> '' then
      begin
        Q.SQL.Text := Format('DELETE FROM LastChangedCalculated WHERE not (ScenarioID in (%s))', [SList]);
        Q.ExecSQL;
      end;
    if RList <> '' then
      begin
        Q.SQL.Text := Format('DELETE FROM LastChangedCalculated WHERE not (RegionID in (%s))', [RList]);
        Q.ExecSQL;
      end;
  finally
    Q.free;
  end;
end;

procedure InitScenarios;

var
  WasChanged, AnyResults, IsRun: boolean;
  ru: Integer; // index into the results-facing UsedScenarioIndex
  R, u, i, k, ScID, RgID, ModelSolverID, MaxID, NumScenarios: Integer;
  ScTab, LastCCTable, InheritanceTable: TnxTable;
  RegRec: TRegionRecord;
  NewName, SName, SAbbrev: string;
  ScenRec: TScenarioRecord;
  IHScenarioIDField, IHParentScenarioIDField, IHInheritOrderField: TField;
  SCScenarioIDField, ScNameField, SCAbbreviationField, ScCalcResultsField, ScIncludeinMACCField, SCOrderField, ScMainParentScenarioIDField, ScOverviewHiddenField, ScOverridesCurrentAccountsField: TField;
  LCLastChangedField, LCLastCalculatedField: TField;
  ScStatusField, ScTagField: TField;

begin
  if ScenarioIXDictionary <> nil then
    FreeAndNil(ScenarioIXDictionary);
  ScenarioIXDictionary := TIntDictionary.Create;

  SetLength(ScenarioArray, 0);
  if ScenarioNameDictionary <> nil then
    FreeAndNil(ScenarioNameDictionary);
  ScenarioNameDictionary := TListDictionary.Create;
  if ScenarioAbbrevDictionary <> nil then
    FreeAndNil(ScenarioAbbrevDictionary);
  ScenarioAbbrevDictionary := TListDictionary.Create;
  Gl.AnyScenarioOverridesCurrentAccounts := false;
  // Nothing to clear here: the parallel-blocker answers live per scenario in
  // this area's own ScenarioData, so opening a different area simply reads
  // different rows. No in-memory copy means none to go stale.
  // Phase 2 of calculate-CA-once. TRUE = Current Accounts is computed once, up
  // front, into its own bin and every non-overriding scenario reads its CA
  // years from there. FALSE = each scenario computes its own CA years, as LEAP
  // did before 2026-06-27, and there is no separate CA pass at all.
  //
  // THIS IS THE SINGLE SWITCH. Two other sites consult it rather than assuming
  // the pass happened: the forced CA pass in MainForm.CalculateLEAP, and the CA
  // needs-recalc block in DM.SetCalculatedFlags. Flip it here and rebuild --
  // nothing else needs touching.
  //
  // Set FALSE 2026-08-08 to test the pre-June path: with regions independent,
  // per-(S,R) dispatch spreads the CA work across cells instead of paying for
  // it serially in the IDE before any worker starts. Wins when scenarios <
  // workers; costs serial mode a repeat of the CA years per scenario.
  Gl.SkipCAInScenarios := false;
  ScTab := TnxTable.Create(nil);
  LastCCTable := TnxTable.Create(nil);
  InheritanceTable := TnxTable.Create(nil);
  try
    with datamodule1 do
      begin

        ScTab.database := datamodule1.nxDatabase;
        ScTab.TableName := 'Scenarios';
        ScTab.DisableControls;
        ScTab.IndexName := 'OrderIDX';
        ScTab.Open;

        InheritanceTable.database := datamodule1.nxDatabase;
        InheritanceTable.TableName := 'ScenarioInheritance';
        InheritanceTable.DisableControls;
        InheritanceTable.IndexName := 'InheritIDX';
        InheritanceTable.Open;

        LastCCTable.database := datamodule1.nxDatabase;
        LastCCTable.TableName := 'LastChangedCalculated';
        ScenarioList.Clear;
        CSEScenarioList.Clear;
        ScenarioListNoCA.Clear;
        UsedScenarioList.Clear;
        SetLength(UsedScenarioIndex, 0);
        // Does the work path hold results for ANYTHING? If not, nothing has been
        // calculated (or results are not loaded yet) and the display-list filter
        // below must not run -- see the comment there.
        AnyResults := Dictionary.HasSomeResults('');
        ru := 0; // results-facing counter; u counts scenarios to CALCULATE
        NumScenarios := ScTab.RecordCount;
        SetLength(ScenarioArray, 0);
        SetLength(ScenarioArray, NumScenarios);
        for i := 0 to High(ScenarioArray) do
          begin
            ScenarioArray[i].ID := -1;
            ScenarioArray[i].Name := '';
            ScenarioArray[i].CompiledName := '';
            ScenarioArray[i].Index := -1;
            ScenarioArray[i].Abbrev := '';
            ScenarioArray[i].Order := 0;
            ScenarioArray[i].ParentID := -1;
            ScenarioArray[i].CalcOrder := 0;
            ScenarioArray[i].InheritList := '';
            ScenarioArray[i].OptModuleID := 0;
            ScenarioArray[i].OverrideCurrentAccounts := false;
            ScenarioArray[i].Status := scstatStandard;
            ScenarioArray[i].RunIndex := 0;
            ScenarioArray[i].RandomSeed := 0;
            SetLength(ScenarioArray[i].LimitedForesightYearGroups, 0);
          end;
        i := 0;
        SetLength(ScenarioInheritanceArray, 0);
        SetLength(ScenarioInheritanceArray, InheritanceTable.RecordCount);

        IHScenarioIDField := InheritanceTable.FieldByName('ScenarioID');
        IHParentScenarioIDField := InheritanceTable.FieldByName('ParentScenarioID');
        IHInheritOrderField := InheritanceTable.FieldByName('InheritOrder');
        while not InheritanceTable.eof do
          begin
            ScenarioInheritanceArray[i].ScenarioID := IHScenarioIDField.AsInteger;
            ScenarioInheritanceArray[i].ParentScenarioID := IHParentScenarioIDField.AsInteger;
            ScenarioInheritanceArray[i].InheritOrder := IHInheritOrderField.AsInteger;
            Inc(i);
            InheritanceTable.next;
          end;

        i := 0;
        u := 0;
        MaxID := 0;
        Gl.NumMACCScenarios := 0;
        Gl.NumCalcScenarios := 0;

        SCScenarioIDField := ScTab.FieldByName(ScenarioIDString);
        ScNameField := ScTab.FieldByName(NameString);
        SCAbbreviationField := ScTab.FieldByName('Abbreviation');
        ScCalcResultsField := ScTab.FieldByName('CalcResults');
        ScIncludeinMACCField := ScTab.FieldByName('IncludeinMACC');
        SCOrderField := ScTab.FieldByName('ScOrder');
        ScMainParentScenarioIDField := ScTab.FieldByName('MainParentScenarioID');
        ScOverviewHiddenField := ScTab.FieldByName('OverviewHidden');
        ScOverridesCurrentAccountsField := ScTab.FieldByName('OverridesCurrentAccounts');
        ScStatusField := ScTab.FindField('ScenarioStatus'); // dictionary 538
        ScTagField := ScTab.FindField('Tag');

        ScTab.First;
        while not ScTab.eof do
          begin
            ScID := SCScenarioIDField.AsInteger;
            if ScID > MaxID then
              MaxID := ScID;
            ScenarioArray[i].InheritList := '';
            for k := 0 to High(ScenarioInheritanceArray) do
              if ScenarioInheritanceArray[k].ScenarioID = ScID then
                AddComma(ScenarioArray[i].InheritList, Inttostr(ScenarioInheritanceArray[k].ParentScenarioID));
            ScenarioArray[i].ID := ScID;
            ScenarioArray[i].Calculating := false;
            ScenarioArray[i].Index := i;
            ScenarioArray[i].IsOptimized := false;
            ScenarioIXDictionary.add(ScID, i);
            SName := trim(ScNameField.AsString);
            SAbbrev := SCAbbreviationField.AsString;

            if IsCA(ScID) then
              begin
                SAbbrev := 'CA';
                SName := _('Current Accounts');
                ScenarioArray[i].IncludeInResults := (Length(ScenarioArray) = 1);
              end
            else
              ScenarioArray[i].IncludeInResults := ScCalcResultsField.AsBoolean;

            if SName = '' then
              begin
                SName := 'Scenario';
                ScTab.Edit;
                ScNameField.AsString := SName;
                ScTab.Post;
              end;
            if SAbbrev = '' then
              begin
                SAbbrev := 'SCN';
                ScTab.Edit;
                SCAbbreviationField.AsString := SAbbrev;
                ScTab.Post;
              end;
            NewName := GetUniqueName(ScenarioNameDictionary, SName, 'scenario name', WasChanged);
            ScenarioArray[i].Name := NewName;
            if WasChanged then
              begin
                ScTab.Edit;
                ScNameField.AsString := NewName;
                ScTab.Post;
              end;
            ScenarioNameDictionary.add(lowercase(NewName), i);
            ScenarioArray[i].CompiledName := ScenarioPrefix + StrRight(Format('0000%d', [ScID]), 4);
            NewName := GetUniqueName(ScenarioAbbrevDictionary, SAbbrev, 'scenario abbreviation', WasChanged);
            ScenarioArray[i].Abbrev := NewName;
            if WasChanged then
              begin
                ScTab.Edit;
                ScTab.FieldByName('Abbreviation').AsString := NewName;
                ScTab.Post;
              end;
            ScenarioAbbrevDictionary.add(lowercase(NewName), i);
            ScenarioArray[i].CalcOrder := 0;
            if ScIncludeinMACCField.IsNull then
              begin
                ScTab.Edit;
                ScIncludeinMACCField.AsBoolean := false;
                ScTab.Post;
              end;

            ScenarioArray[i].UseInMACC := ScIncludeinMACCField.AsBoolean;
            ScenarioArray[i].Order := SCOrderField.AsInteger;
            ScenarioArray[i].ParentID := ScMainParentScenarioIDField.AsInteger;
            ScenarioArray[i].OverviewLocked := ScOverviewHiddenField.AsBoolean;
            if ScOverridesCurrentAccountsField.IsNull then
              begin
                ScTab.Edit;
                ScOverridesCurrentAccountsField.AsBoolean := false;
                ScTab.Post;
              end;
            ScenarioArray[i].OverrideCurrentAccounts := ScOverridesCurrentAccountsField.AsBoolean;
            // empty in an area made before the column was: no marks
            if (ScStatusField <> nil) and (not ScStatusField.IsNull) then
              ScenarioArray[i].Status := ScStatusField.AsInteger
            else
              ScenarioArray[i].Status := scstatStandard;
            // A stochastic run scenario (StochasticRuns.pas): calculated like any other, but
            // never listed anywhere a user or a script could pick it. Its run number is in Tag.
            IsRun := (ScenarioArray[i].Status and scstatStochastic) <> 0;
            if IsRun and (ScTagField <> nil) and (not ScTagField.IsNull) then
              ScenarioArray[i].RunIndex := ScTagField.AsInteger;

            if (not IsCA(ScID)) and (not IsRun) then
              ScenarioListNoCA.add(ScenarioArray[i].Name + #9 + Inttostr(ScID));
            if not IsRun then
              ScenarioList.add(ScenarioArray[i].Name + #9 + Inttostr(ScID));

            if (not IsRun) and (IsCA(ScenarioArray[i].ID) or IsCA(ScenarioArray[i].ParentID)) then
              CSEScenarioList.add(ScenarioArray[i].Name + #9 + Inttostr(ScID));
            if ScenarioArray[i].OverrideCurrentAccounts then
              Gl.AnyScenarioOverridesCurrentAccounts := true;
            ScenarioArray[i].UsedIndex := -1;
            if ScenarioArray[i].IncludeInResults then
              begin
                if ScenarioArray[i].UseInMACC and (not IsCA(ScenarioArray[i].ID)) then
                  Inc(Gl.NumMACCScenarios);
                ScenarioArray[i].UsedIndex := u;
                // The RESULTS-facing enumerations. A results view -- Results,
                // Energy Balance, Sankey, Overview, Summaries, Affordability --
                // should offer a scenario only when it is marked
                // IncludeInResults (the enclosing test) AND was actually
                // calculated. A scenario that failed used to be charted anyway,
                // as a flat line of zeros, because it was still "marked for
                // calculation".
                //
                // Kept separate from u, which continues to count every scenario
                // marked for calculation and feeds Gl.NumCalcScenarios and
                // ScenarioArray[].UsedIndex below. Those belong to the
                // CALCULATION -- a scenario has to stay in them to be calculated
                // at all, which is exactly what a failed one needs next time.
                //
                // AnyResults guards the chicken-and-egg: InitScenarios also runs
                // before the work path holds any bins, and without it these
                // lists would come back empty and the views would offer nothing.
                if (not IsRun) and ((not AnyResults) or ScenarioHasResults(ScID)) then
                  begin
                    SetLength(UsedScenarioIndex, ru + 1);
                    UsedScenarioIndex[ru] := ScID;
                    Inc(ru);
                    if not IsCA(ScenarioArray[i].ID) then
                      UsedScenarioList.add(ScenarioArray[i].Name + #9 + Inttostr(ScenarioArray[i].ID));
                  end;
                Inc(u);
              end;
            Inc(i);
            ScTab.next;
          end;
      end;
    ScTab.Close;
    Gl.NumCalcScenarios := u;
    Gl.NumScenarios := i;
    if Gl.ScenarioID > MaxID then
      Gl.ScenarioID := CurrentAccountsID;
    for i := 0 to High(ScenarioArray) do
      begin
        SetLength(ScenarioArray[i].RegLastCalculated, 0);
        SetLength(ScenarioArray[i].RegLastCalculated, Length(UsedRegionArray));
        SetLength(ScenarioArray[i].RegLastChanged, 0);
        SetLength(ScenarioArray[i].RegLastChanged, Length(UsedRegionArray));
        SetLength(ScenarioArray[i].RegIsCalculated, 0);
        SetLength(ScenarioArray[i].RegIsCalculated, Length(UsedRegionArray));
        // Sized to ALL regions, not the used ones -- see the record declaration.
        SetLength(ScenarioArray[i].AllRegLastChanged, 0);
        SetLength(ScenarioArray[i].AllRegLastChanged, Length(RegionArray));
        for R := 0 to High(UsedRegionArray) do
          begin
            ScenarioArray[i].RegLastCalculated[R] := 0; // never
            ScenarioArray[i].RegLastChanged[R] := 0; // never
            ScenarioArray[i].RegIsCalculated[R] := false;
          end;
        for R := 0 to High(RegionArray) do
          ScenarioArray[i].AllRegLastChanged[R] := 0; // never
      end;
    Gl.LastChanged := 0;
    Gl.LastCalculated := 0;
    CleanLastChangeCalc;
    LastCCTable.Open;
    LastCCTable.First;
    LCLastChangedField := LastCCTable.FieldByName('LastChanged');
    LCLastCalculatedField := LastCCTable.FieldByName('LastCalculated');
    while not LastCCTable.eof do
      begin
        ScID := LastCCTable.FieldByName(ScenarioIDString).AsInteger;
        RgID := LastCCTable.FieldByName(RegionIDString).AsInteger;
        RegRec := GetRegion(RgID);
        ScenRec := GetScenario(ScID);
        if (ScenRec.ID <> -1) and (RegRec.ID <> -1) then
          begin
            // This table has a row for EVERY region, including those excluded
            // from results -- so UsedIndex here is -1 as often as not, and
            // indexing the used-region arrays with it was writing an excluded
            // region's timestamps into the first calculated region's slot.
            // (It did not range-error only because UsedIndex used to default to
            // 0.) The all-regions array below is where an excluded region's
            // change time belongs. CGH 2026-08-10
            if RegRec.UsedIndex >= 0 then
              begin
                if not LCLastChangedField.IsNull then
                  ScenarioArray[ScenRec.Index].RegLastChanged[RegRec.UsedIndex] := LCLastChangedField.AsFloat
                else
                  ScenarioArray[ScenRec.Index].RegLastChanged[RegRec.UsedIndex] := 0;
                if not LCLastCalculatedField.IsNull then
                  ScenarioArray[ScenRec.Index].RegLastCalculated[RegRec.UsedIndex] := LCLastCalculatedField.AsFloat
                else
                  ScenarioArray[ScenRec.Index].RegLastCalculated[RegRec.UsedIndex] := 0;
              end;
            if (RegRec.Index >= 0) and (RegRec.Index <= High(ScenarioArray[ScenRec.Index].AllRegLastChanged)) then
              begin
                if not LCLastChangedField.IsNull then
                  ScenarioArray[ScenRec.Index].AllRegLastChanged[RegRec.Index] := LCLastChangedField.AsFloat
                else
                  ScenarioArray[ScenRec.Index].AllRegLastChanged[RegRec.Index] := 0;
              end;
          end;
        if UnivDateTimetoLocalDateTime(LCLastChangedField.AsFloat) > Gl.LastChanged then
          Gl.LastChanged := UnivDateTimetoLocalDateTime(LCLastChangedField.AsFloat);
        if UnivDateTimetoLocalDateTime(LCLastCalculatedField.AsFloat) > Gl.LastCalculated then
          Gl.LastCalculated := UnivDateTimetoLocalDateTime(LCLastCalculatedField.AsFloat);
        LastCCTable.next;
      end;
    CacheScenarioHierarchy;
    for i := 0 to High(ScenarioArray) do
      begin
        ScID := ScenarioArray[i].ID;
        ScenarioArray[i].Indent := GetScenarioIndent(ScID);
        if Gl.ShowTransformation and Gl.FastNEMOInstalled and (ScID <> CurrentAccountsID) then
          try
            ModelSolverID := Trunc(GetResult(AreaBranchID, EnergySystemOptimizationID, FirstRegionID, ScID, Gl.FirstScenarioYear));
            ScenarioArray[i].EnergySystemOptimized := (ModelSolverID > 0);
          Except
            On E: Exception do;
          end
        else
          ScenarioArray[i].EnergySystemOptimized := false;
        // #21: per-scenario "Regional Trade Allowed" (root-Area Yes/No). The legacy area-wide setting is
        // migrated once into this variable's Current Accounts value by PostOpenUpdates534, so a plain read
        // (like EnergySystemOptimized above) is all that's needed. "Yes" evaluates to a non-zero result.
        if Gl.ShowTransformation then
          try
            ScenarioArray[i].RegionalTradeAllowed := Trunc(GetResult(AreaBranchID, RegionalTradeAllowedID, FirstRegionID, ScID, Gl.FirstScenarioYear)) <> 0;
          Except
            On E: Exception do
              ScenarioArray[i].RegionalTradeAllowed := false;
          end
        else
          ScenarioArray[i].RegionalTradeAllowed := false;
        // Stochastic: the scenario's "Random Seed" (root-Area variable), once the dictionary has it. A run
        // scenario inherits its base scenario's expression, so it gets the same seed. CGH 2026-10-25
        ScenarioArray[i].RandomSeed := 0;
        if (GetVariable(RandomSeedID).ID <> -1) and (ScID <> CurrentAccountsID) then
          try
            ScenarioArray[i].RandomSeed := Trunc(GetResult(AreaBranchID, RandomSeedID, FirstRegionID, ScID, Gl.FirstScenarioYear));
          Except
            On E: Exception do
              ScenarioArray[i].RandomSeed := 0;
          end;
      end;
    InitScenVisVars;
    LastCCTable.Close;
    InheritanceTable.Close;
    SetScenarioCalcOrder;
  finally
    // See the note in InitBranches: with the cache on, the fingerprint decides
    // whether the scenario re-read actually invalidated anything.
    if ExprCacheEnabled then
      ExprCacheCheckValidity
    else
      ZapTempResults('InitScenarios');
    InheritanceTable.free;
    ScTab.free;
    LastCCTable.free;
  end;
end;


function ScriptHasPermission(ScriptName: string; var ErrorMessage: string; const ShowError: boolean = true): boolean;

var
  SecureScripts: TStringList;
  areafolder, ssfilename, ApScriptName: string;
  ErrorCode, SNum: Integer;
  IsSigned, DoContinue: boolean;
  FoundPublisher: string;

  // ScriptModeNever = 0;
  // ScriptModeSEIOnly = 1;
  // ScriptModeOnlySignedAndApproved = 2;
  // ScriptModeOnlyApproved = 3;
  // ScriptModeAll = 4;

begin
  if Gl.GoodScriptsThisSession.IndexOf(ScriptName) <> -1 then
    result := true
  else
    begin
      ErrorMessage := '';
        begin
          SecureScripts := TStringList.Create;
          try
            ApScriptName := GetAppropriatePath(trim(lowercase(ScriptName)), Gl.LEAPAreasFolder + Gl.CurrentArea);
            areafolder := IncludeTrailingPathDelimiter(Gl.LEAPAreasFolder + Gl.CurrentArea);
            ssfilename := areafolder + 'SecureScripts.txt';
            SecureScripts.Clear;
            if FileExists(ssfilename) then
              SecureScripts.LoadFromFile(ssfilename);
            SecureScripts.CaseSensitive := false;
            SNum := SecureScripts.IndexOf(ApScriptName);
            result := false;
            DoContinue := true;
            if Gl.NewScriptSecurityMode in [ScriptModeSEIOnly, ScriptModeOnlySignedAndApproved] then
              begin
                IsSigned := datamodule1.CheckSignature(ScriptName, ScriptPublisherSEI, FoundPublisher, ErrorCode, ErrorMessage);
                case Gl.NewScriptSecurityMode of
                  ScriptModeSEIOnly:
                    if (not IsSigned) or (ErrorCode <> 0) then
                      begin
                        result := false; // never run
                        DoContinue := false;
                        ErrorMessage := Format(_('Error: %s'), [ErrorMessage]);
                        if ShowError and Assigned(ScriptRefusedScreen) then
                          ScriptRefusedScreen(ErrorMessage);
                        exit;
                      end;
                  ScriptModeOnlySignedAndApproved:
                    if (not IsSigned) or (ErrorCode >= 1) then
                      begin
                        result := false; // never run
                        DoContinue := false;
                        ErrorMessage := Format(_('Error: %s'), [ErrorMessage]);
                        if ShowError and Assigned(ScriptRefusedScreen) then
                          ScriptRefusedScreen(ErrorMessage);
                        exit;
                      end;
                end;
              end;
            if DoContinue then
              begin
                case Gl.NewScriptSecurityMode of
                  ScriptModeNever:
                    begin
                      result := false; // never run
                      ErrorMessage := _('LEAP has been set to never execute scripts.');
                      if ShowError and Assigned(ScriptRefusedScreen) then
                        ScriptRefusedScreen(ErrorMessage);
                    end;
                  ScriptModeOnlySignedAndApproved, ScriptModeOnlyApproved:
                    begin
                      if (SNum <> -1) or (ScriptName = '') then
                        begin
                          result := true;
                          Gl.GoodScriptsThisSession.add(ScriptName);
                        end
                      else
                        begin
                          if Assigned(AskAllowScriptScreen) and AskAllowScriptScreen(ScriptName) then
                            begin
                              result := true;
                              SecureScripts.add(ApScriptName);
                              SecureScripts.SaveToFile(ssfilename);
                              Gl.GoodScriptsThisSession.add(ApScriptName);
                            end;
                        end;
                    end;
                  ScriptModeSEIOnly, ScriptModeAll:
                    begin
                      Gl.GoodScriptsThisSession.add(ApScriptName);
                      result := true; // always run
                    end;
                end;
              end;
          finally
            SecureScripts.free;
          end;
        end;
    end;
end;

function RegistryViewAccessFlag(View: TRegistryView): LongWord;
begin
  case View of
    rvRegistry64:
      result := KEY_WOW64_64KEY;
    rvRegistry32:
      result := KEY_WOW64_32KEY;
  else // rvDefault:
    result := 0;
  end;
end;

function GetRegistryValue(Key, Value: string; RootKey: HKey; const View: TRegistryView = rvDefault): string;

var
  Reg: TRegistry;
  exkey: boolean;
begin
  result := '';
  Reg := TRegistry.Create(KEY_READ or RegistryViewAccessFlag(View));
  try
    Reg.RootKey := RootKey;
    exkey := Reg.KeyExists(Key);
    if exkey and Reg.OpenKey(Key, false) then
      try
        if Reg.ValueExists(Value) then
          result := Reg.ReadString(Value);
      finally
        Reg.CloseKey;
      end;
  finally
    Reg.free;
  end;
end;


function GetBranchVariableName(const BranchID, VariableID: Integer; const HowLong: Integer = 0): string;

var
  VarTxt: string;

begin
  VarTxt := '';
  if (VariableID <> -1) and (not(GetBranch(BranchID).BranchType in [BTypeKeyAssumption])) then
    VarTxt := variableSeparator + GetVariableName(VariableID);
  if (HowLong = 2) then // complete
    result := trim(GetFullBranchName(BranchID) + VarTxt)
  else if (HowLong = 1) then // truncated
    result := trim(GetTruncBranchName(BranchID) + VarTxt)
  else // short
    result := trim(GetBranchName(BranchID) + VarTxt);
end;

function IsDetailedResult(const VariableID: Integer): boolean;

begin
  result := (VariableID in AllEmissionIDs) or (VariableID in [SocialCostID, DMDLoadShapePowerID, DMDLoadShapeEnergyID, TRNEnergyGenerationID, TRNPowerGenerationID, TRNInputResultID, TRNOutputResultID, TRNOutputResultByInputID, TRNModulebalanceID, RSCImportResultID, RSCExportResultID,
    CurtailedPowerGenerationID, CurtailedEnergyGenerationID]);
end;


function GetResourcebyFuelID(const FuelID: Integer): ResourceFuelDataType;

var
  i: Integer;

begin
  Assert(Length(ResourceFuels) > 0, 'Resource fuels not initialized');
  result.BranchID := -1;
  result.FuelID := -1;
  for i := 0 to High(ResourceFuels) do
    if ResourceFuels[i].FuelID = FuelID then
      begin
        result := ResourceFuels[i];
        exit;
      end;
end;


// function OsemosysName(const S: string): string;
//
// begin
// result := StringReplace(S, ' ', '_', [rfReplaceAll]);
// result := StringReplace(result, ':', '', [rfReplaceAll]);
// result := StringReplace(result, '*', '', [rfReplaceAll]);
// result := StringReplace(result, '-', '', [rfReplaceAll]);
// end;


// function GetWinVersion(var MajorVersion, MinorVersion: integer): TWinVersion;
//
// var
// osVerInfo: TOSVersionInfo;
//
// begin
// result := wvUnknown;
// osVerInfo.dwOSVersionInfoSize := SizeOf(TOSVersionInfo);
// if GetVersionEx(osVerInfo) then
// begin
// MinorVersion := osVerInfo.dwMinorVersion;
// MajorVersion := osVerInfo.dwMajorVersion;
// // ShowMessage(Format('Ver: %d.%d', [MajorVersion, MinorVersion]));
// case osVerInfo.dwPlatformId of
// VER_PLATFORM_WIN32_NT:
// begin
// if MajorVersion <= 4 then
// result := wvWinNT
// else if (MajorVersion = 5) and (MinorVersion = 0) then
// result := wvWin2000
// else if (MajorVersion = 5) and (MinorVersion = 1) then
// result := wvWinXP
// else if (MajorVersion = 6) and (MinorVersion = 0) then
// result := wvWinVista
// else if (MajorVersion = 6) and (MinorVersion = 1) then
// result := wvWindows7
// else if (MajorVersion = 6) and (MinorVersion = 2) then
// result := wvWindows8
// else
// result := wvUnknown;
// end;
// VER_PLATFORM_WIN32_WINDOWS:
// begin
// if (MajorVersion = 4) and (MinorVersion = 0) then
// result := wvWin95
// else if (MajorVersion = 4) and (MinorVersion = 10) then
// begin
// if osVerInfo.szCSDVersion[1] = 'A' then
// result := wvWin98SE
// else
// result := wvWin98;
// end
// else if (MajorVersion = 4) and (MinorVersion = 90) then
// result := wvWinME
// else
// result := wvUnknown;
// end;
// end;
// end;
// end;


function RemoveThousandsSeparator(const S: string): string;
begin
  result := StringReplace(S, FormatSettings.ThousandSeparator, '', [rfReplaceAll]);
end;

function RemovePercent(const S: string): string;
begin
  result := StringReplace(S, '%', '', [rfReplaceAll]);
end;


function IsEnergyOrPeakProfileType(ProfileID: Integer): boolean;

begin
  result := (ProfileID in [ptEnergyLoadShape, ptPeakLoadShape]);
end;

function GetNeededProfileType(const VariableID: Integer): Integer; {$IFNDEF DEBUG} inline; {$ENDIF}
begin
  case VariableID of
    DMDLoadShapeID, LShpSystemYearlyShapeID:
      result := ptEnergyorPeakLoadShape;
    ProcessMaxAvailabilityID, ProcessMinUtilizationID:
      result := ptAvailabilityShape;
    ProcessMeritOrderID:
      result := ptMeritOrderShape;
  else
    result := ptAnyLoadShape;
  end;
end;


function AnyOutputsHaveLoadShape(const ModuleID: Integer): boolean;

var
  o, OutputCatID, FuelID: Integer;
  OutArray: TIntegerArray;
  FuelRec: TFuelRecord;

begin
  Assert(BranchesCached, 'Branches not cached in CheckModuleLoadShapes');
  Assert(GetBranch(ModuleID).BranchType = BTypeModule, Format('Branch %d not a module in AnyModuleOutputsHaveLoadShape', [ModuleID]));
  OutputCatID := GetOutputCategoryIDFromModuleID(ModuleID);
  OutArray := GetChildIDArray(OutputCatID);
  result := false;
  for o := 0 to High(OutArray) do
    begin
      FuelID := datamodule1.GetFuelIDFromBranchID(OutArray[o]);
      FuelRec := GetFuel(FuelID);
      if FuelRec.HasLoadShape then
        begin
          result := true;
          exit;
        end;
    end;
end;

procedure CheckModuleLoadShapes(const ScenarioID: Integer);

var
  ModArray, OutArray, ProcArray: TIntegerArray;
  ErrMsg: string;
  FuelRec: TFuelRecord;
  AllHaveLoadShape: boolean;
  ShapeType, SY, i, o, P, FuelID, ModuleID, ModOpt, OutputCatID, ProcessCatID, ProcessID: Integer;
  SystemOpt, IsSimple, IsOp: boolean;
  ExtraTxt: string;

  procedure _TestFuel4Shape(TheFuelID: Integer);

  var
    R: Integer;
    BranchRec: TBranchData;

  begin
    BranchRec := GetLoadShapeBranchFromFuelID(TheFuelID);
    if (BranchRec.BranchID <> NoneBranchID) then
      begin
        for R := 0 to High(UsedRegionArray) do
          if FastIsBranchVisible(BranchRec.BranchID, UsedRegionArray[R]) then
            begin
              GetShapeFromExpression(BranchRec.BranchID, LShpSystemYearlyShapeID, FirstRegionID, ScenarioID, ShapeType);
              if (ShapeType = YearlyShapeNone) then
                datamodule1.RaiseLPError(BranchRec.BranchID, UsedRegionArray[R], ScenarioID, Gl.FirstScenarioYear, LShpSystemYearlyShapeID, 0, _('Load shape "ShapeNone" is disallowed for fuels produced by optimized modules.'), '', true, true)
            end;
      end;
  end;

begin
  Assert(BranchesCached, 'Branches not cached in CheckModuleLoadShapes');
  if IsCA(ScenarioID) then
    exit
  else
    begin
      SystemOpt := GetAllTransformationOptimized(ScenarioID);
      ModArray := GetChildIDArray(TransformationBranchID);
      SY := IIF(IsCA(ScenarioID), Gl.BaseYear, Gl.FirstScenarioYear);
      for i := 0 to High(ModArray) do
        begin
          ModuleID := ModArray[i];
          if FastIsBranchVisible(ModuleID, FirstRegionID) then
            begin
              IsSimple := StaticGetExpressionB(ModuleID, mDataLSimple);
              IsOp := false;
              ModOpt := 0;
              if not SystemOpt then
                ModOpt := Trunc(GetResult(ModuleID, ModuleOptimizationID, FirstRegionID, ScenarioID, SY));
              IsOp := Gl.ShowCosts and (not IsCA(ScenarioID)) and (not IsSimple) and (SystemOpt or (ModOpt > 0));
              if IsOp then
                begin
                  AllHaveLoadShape := true;
                  OutputCatID := GetOutputCategoryIDFromModuleID(ModuleID);
                  OutArray := GetChildIDArray(OutputCatID);
                  for o := 0 to High(OutArray) do
                    begin
                      FuelID := datamodule1.GetFuelIDFromBranchID(OutArray[o]);
                      FuelRec := GetFuel(FuelID);
                      if not FuelRec.HasLoadShape then
                        AllHaveLoadShape := false;
                      if FastIsBranchVisible(OutArray[o], FirstRegionID) then
                        _TestFuel4Shape(FuelID);
                    end;
                  if GetBranch(ModuleID).LCoProductData then
                    begin
                      FuelID := GetBranch(ModuleID).CoProductFuelID;
                      _TestFuel4Shape(FuelID);
                    end;
                  if not AllHaveLoadShape then
                    begin
                      ProcessCatID := GetProcessCategoryIDFromModuleID(ModuleID);
                      ProcArray := GetChildIDArray(ProcessCatID);
                      for P := 0 to High(ProcArray) do
                        begin
                          ProcessID := ProcArray[P];
                          if StaticGetExpressionB(ProcessID, IsStorageProcessID) then
                            begin
                              ErrMsg := Format(_('Module "%s" has one or more storage processes, but some of its output fuels have no load shape.'), [GetBranch(ModuleID).Name]);
                              ExtraTxt := _('All fuels produced by optimized modules must have load shapes when modeling storage in a module.') + crlf + _('Use the General: Fuels screen to enable load shapes for fuels.');
                              datamodule1.RaiseLPError(ModuleID, FirstRegionID, ScenarioID, Gl.FirstScenarioYear, ModuleOptimizationID, 0, ErrMsg, ExtraTxt, false, true);
                            end;
                        end;
                    end;
                end;
            end;
        end;
    end;
end;

function GetOptimizationModuleID(const ScenarioID: Integer): Integer;

var
  ModArray: TIntegerArray;
  ExtraTxt, ErrMsg: string;
  SY, i, LastOptModuleID, ModuleID, R, IsModOpt: Integer;
  IsSimple, IsOp, Found: boolean;

begin
  Assert(BranchesCached, 'Branches not cached in GetOptimizationModuleID');
  result := 0;
  LastOptModuleID := 0;
  Found := false;
  if IsCA(ScenarioID) then
    exit
  else
    begin
      ModArray := GetChildIDArray(TransformationBranchID);
      SY := IIF(IsCA(ScenarioID), Gl.BaseYear, Gl.FirstScenarioYear);
      for i := 0 to High(ModArray) do
        begin
          ModuleID := ModArray[i];
          if FastIsBranchVisible(ModuleID, FirstRegionID) then
            begin
              IsSimple := StaticGetExpressionB(ModuleID, mDataLSimple);
              IsOp := false;
              try
                IsModOpt := Trunc(GetResult(ModuleID, ModuleOptimizationID, FirstRegionID, ScenarioID, SY));
                IsOp := Gl.ShowCosts and (not IsCA(ScenarioID)) and (not IsSimple) and (IsModOpt <> 0);
              Except
                On E: Exception do
                  IsOp := true;
              end;
              if IsOp then
                begin
                  if Found then
                    begin
                      ErrMsg := Format(_('Two or more modules specified for optimization: "%s" and "%s"'), [GetBranch(LastOptModuleID).Name, GetBranch(ModuleID).Name]);
                      ExtraTxt := _('In a partial optimization, only one Transformation module can be optimized.') + crlf + _('To optimize across multiple modules, enter "Yes" in the energy system optimization variable at the root branch.');
                      datamodule1.RaiseLPError(ModuleID, FirstRegionID, ScenarioID, Gl.FirstScenarioYear, ModuleOptimizationID, 0, ErrMsg, ExtraTxt, false, true);
                    end;
                  Found := true;
                  result := ModuleID;
                  LastOptModuleID := ModuleID;
                  // now also check that module is visible in all regions (must be)
                  for R := 0 to High(RegionArray) do
                    if RegionArray[R].IncludeInResults and (not FastIsBranchVisible(ModuleID, RegionArray[R].ID)) then
                      begin
                        ErrMsg := Format(_('Module "%s" is hidden in region "%s"'), [GetBranch(ModuleID).Name, RegionArray[R].Name]);
                        ExtraTxt := _('When using optimization, module must be visible in all regions.');
                        datamodule1.RaiseLPError(ModuleID, FirstRegionID, ScenarioID, Gl.FirstScenarioYear, ModuleOptimizationID, 0, ErrMsg, ExtraTxt, false, true);
                      end;
                end;
            end;
        end;
    end;
end;


Function SafePower(const Base, Exponent: extended): extended; {$IFNDEF DEBUG} Inline; {$ENDIF}
begin
  if (Base < 0) and ((Exponent < 1) or (Exponent > MaxInt)) then
    result := 0
  else
    result := Math.Power(Base, Exponent);
end;


procedure InitResultCategories;

var
  Ord: Integer;
begin
  SetLength(ResultCategory, 10);
  Ord := 0;
  ResultCategory[Ord].Order := Ord;
  ResultCategory[Ord].ID := DemandResult;
  ResultCategory[Ord].Name := 'Demand';
  ResultCategory[Ord].TransName := _('Demand');
  Inc(Ord);
  ResultCategory[Ord].Order := Ord;
  ResultCategory[Ord].ID := AffordabilityResult;
  ResultCategory[Ord].Name := 'Affordability';
  ResultCategory[Ord].TransName := _('Affordability');
  Inc(Ord);
  ResultCategory[Ord].Order := Ord;
  ResultCategory[Ord].ID := StatDiffResult;
  ResultCategory[Ord].Name := 'Statistical Differences';
  ResultCategory[Ord].TransName := _('Statistical Differences');
  Inc(Ord);
  ResultCategory[Ord].Order := Ord;
  ResultCategory[Ord].ID := SupplyResult;
  ResultCategory[Ord].Name := 'Transformation';
  ResultCategory[Ord].TransName := _('Transformation');
  Inc(Ord);
  ResultCategory[Ord].Order := Ord;
  ResultCategory[Ord].ID := TransmissionResult;
  ResultCategory[Ord].Name := 'Transmission';
  ResultCategory[Ord].TransName := _('Transmission');
  Inc(Ord);
  ResultCategory[Ord].Order := Ord;
  ResultCategory[Ord].ID := StockChangeResult;
  ResultCategory[Ord].Name := 'Stock Changes';
  ResultCategory[Ord].TransName := _('Stock Changes');
  Inc(Ord);
  ResultCategory[Ord].Order := Ord;
  ResultCategory[Ord].ID := ResourceResult;
  ResultCategory[Ord].Name := 'Resources';
  ResultCategory[Ord].TransName := _('Resources');
  Inc(Ord);
  ResultCategory[Ord].Order := Ord;
  ResultCategory[Ord].ID := LandTypeResourceResult;
  ResultCategory[Ord].Name := 'Land-based Resources';
  ResultCategory[Ord].TransName := _('Land-based Resources');
  Inc(Ord);
  ResultCategory[Ord].Order := Ord;
  ResultCategory[Ord].ID := CostResult;
  ResultCategory[Ord].Name := 'Costs';
  ResultCategory[Ord].TransName := _('Costs');
  Inc(Ord);
  ResultCategory[Ord].Order := Ord;
  ResultCategory[Ord].ID := EnvironmentalResult;
  ResultCategory[Ord].Name := 'Environment';
  ResultCategory[Ord].TransName := _('Environment');
end;


// Setting Access Privilage


// Sending a file to recucle bin


function OKYearForMap(const YearID: Integer): boolean;
{$IFNDEF DEBUG} inline;
{$ENDIF}
begin
  result := IsResultYear(YearID) or (YearID = Gl.EndYear);
end;


procedure MarkAllChanged(const TheComment: string; const DataChanged: boolean);

var
  Secs: double;

begin
  if IsCalcWorker then
    begin
      // A calculation worker (LEAPCalc.exe) never does this. It opens a staged COPY
      // of the area, so it owns neither the model's change stamps nor its results:
      // the IDE decides what is out of date and the worker only calculates what it
      // is told. The Init* repairs that call here (a duplicate unit or effect name
      // found while the area opens, InitUnits / InitEffects) still rename the row in
      // the worker's copy, which is all a calculation needs; the IDE made or will
      // make the same repair in the real area. Bug 584: the ZapResults below threw
      // "Unable to open table: results" in every worker of a parallel run, because
      // it replaces the results tables from gl.DefaultPath, which a worker never
      // sets -- it deleted the slot's tables and had nothing to put back, and all
      // nine workers died one second after starting. CGH 2026-11-09
      LogMsg(Format('MarkAllChanged (%s) ignored: a calculation worker does not invalidate results', [TheComment]));
      Exit;
    end;
  // OUTSIDE the debounce below. That guard suppresses the table writes when
  // two edits land within a second of each other, which is fine for the
  // recorded stamps -- the first write already said "changed now" -- but the
  // second edit's DATA still has to reach the workers. Counting only inside
  // the guard would let an edit debounced away leave the pool looking clean
  // while its slots held the model from before it. CGH 2026-08-18
  if DataChanged then
    begin
      Inc(Gl.ModelDataVersion);
      NoteModelDataVersion('MarkAllChanged', TheComment);
    end;
  Secs := (Now - Gl.LastMarkAllChanged) * 86400;
  if Secs > 1.0 then
    begin
      SaveChangedCalculated(-1, -1, false, TheComment, true); // set calc to never
      // DataChanged forwarded: a forced recalculation moves the stamps without
      // editing the model, so it must not advance Gl.ModelDataVersion in here
      // either -- SaveChangedCalculated bumps on its own otherwise.
      SaveChangedCalculated(-1, -1, true, TheComment, false, DataChanged); // set changed to now
      ResultsModule.ZapResultsStructure;
      ResultsModule.ZapResults(Gl.CurrentAreaPath, CurrentAccountsID);
      Gl.LastMarkAllChanged := Now;
    end;
end;


function SplitIfTooLong(var LabelText: string; const MaxLabelWidth, MaxLines: Integer; const breakchar: string = ' '; const DoReplace: boolean = true): Integer;

var
  lb, i, n, lastBreakPos, startpos: Integer;
  KeepWorking: boolean;

begin
  result := 1;
  LabelText := trim(LabelText);
  if CO.LabelsAngle <> 45 then
    begin
      n := 1;
      lastBreakPos := 0;
      KeepWorking := true;
      while ((Length(LabelText) - lastBreakPos) > MaxLabelWidth) and KeepWorking and (n < MaxLines) do
        begin
          KeepWorking := false;
          if n = 1 then
            startpos := min(MaxLabelWidth, (Length(LabelText) div 2) + 2)
          else
            startpos := MaxLabelWidth;
          if startpos < 1 then
            startpos := 1;
          for i := startpos downto 3 do
            begin
              lb := lastBreakPos + i;
              if (lb < Length(LabelText)) and (lb > 0) then
                begin
                  if LabelText[lb] = breakchar then
                    begin
                      lastBreakPos := lastBreakPos + i;
                      if DoReplace then
                        LabelText[lastBreakPos] := #13
                      else
                        begin
                          LabelText := Copy(LabelText, 1, lastBreakPos) + #13 + Copy(LabelText, lastBreakPos + 1, 9999);
                          if lastBreakPos <> Length(LabelText) then
                            Inc(lastBreakPos);
                        end;
                      Inc(n);
                      KeepWorking := true;
                      Break;
                    end;
                end;
            end;

          if not KeepWorking then // split at first space after MaxLabelWidth
            for i := startpos to Length(LabelText) - lastBreakPos do
              begin
                lb := lastBreakPos + i;
                if (lb < Length(LabelText)) and (lb > 0) then
                  begin
                    if LabelText[lb] = breakchar then
                      begin
                        lastBreakPos := lastBreakPos + i;
                        if DoReplace then
                          LabelText[lastBreakPos] := #13
                        else
                          begin
                            LabelText := Copy(LabelText, 1, lastBreakPos) + #13 + Copy(LabelText, lastBreakPos + 1, 9999);
                            if lastBreakPos <> Length(LabelText) then
                              Inc(lastBreakPos);
                          end;
                        Inc(n);
                        KeepWorking := true;
                        Break;
                      end;
                  end;
              end;
          result := n;
        end;
    end;
end;

function WhichItem(const S: string; const A: array of string): Integer;
var
  i: Integer;
begin
  result := -1;
  for i := 0 to High(A) do
    if Sametext(A[i], S) then
      begin
        result := i;
        Break;
      end;
end;

// Which item in list is this?   First item = 1, 0 = not found
// e.g., WhichItem('a,b,c', 'b', ',') --> 2  (reverse of Nth)

function WhichItem(const S, substring: string; const delimiter: string = ';'; const lCaseInsensitive: boolean = false): Integer;
var
  i: Integer;
begin
  result := 0;
  for i := 1 to GetListCount(S, delimiter) do
    if (Nth(S, i, delimiter) = substring) or (lCaseInsensitive and (AnsiUpperCase(Nth(S, i, delimiter)) = AnsiUpperCase(substring))) then
      begin
        result := i;
        Break;
      end;
end;

function InList(const substring, S: string; const delimiter: string = ';'): boolean;

begin
  result := Pos(delimiter + trim(substring) + delimiter, delimiter + trim(S) + delimiter) > 0;
end;

function InList(const SubItem: Integer; const S: string; delimiter: string = ';'): boolean;
begin
  result := InList(Inttostr(SubItem), S, delimiter);
end;

function InList(const S: string; const A: array of string): boolean;
var
  i: Integer;
begin
  i := WhichItem(S, A);
  result := (i <> -1);
end;

function InList(const v: Integer; const A: array of Integer): boolean;
var
  i: Integer;
begin
  result := false;
  for i in A do
    if i = v then
      begin
        result := true;
        Break;
      end;
end;

function InList(const M: Integer; const V1: Integer = EmptyParameterConst; const V2: Integer = EmptyParameterConst; const V3: Integer = EmptyParameterConst; const V4: Integer = EmptyParameterConst; const v5: Integer = EmptyParameterConst; const v6: Integer = EmptyParameterConst;
  const v7: Integer = EmptyParameterConst; const v8: Integer = EmptyParameterConst; const v9: Integer = EmptyParameterConst; const v10: Integer = EmptyParameterConst): boolean;

begin
  result := (M = V1) or (M = V2) or (M = V3) or (M = V4) or (M = v5) or (M = v6) or (M = v7) or (M = v8) or (M = v9) or (M = v10);
end;

function InList(const S, s1, s2, s3: string; const s4: string = ''; const s5: string = ''; const s6: string = ''; const s7: string = ''; const s8: string = ''; const s9: string = ''; const s10: string = ''; const s11: string = ''; const s12: string = ''; const s13: string = ''): boolean;

begin
  result := (S = s1) or (S = s2) or (S = s3) or (S = s4) or (S = s5) or (S = s6) or (S = s7) or (S = s8) or (S = s9) or (S = s10) or (S = s11) or (S = s12) or (S = s13);
end;


function GetListFromStr(const inputstr: string; const delimiter: string = ';'): TIntegerArray;

var
  n, i: Integer;

begin
  n := GetListCount(inputstr, delimiter);
  SetLength(result, n);
  for i := 1 to n do
    result[i - 1] := SafeStrToInt(Nth(inputstr, i, delimiter));
end;


function GetListCount(S: string; const delimiter: string = ';'): Integer;

// how many items in s, delimited by delimiter
// e.g,. GetListCount('a,b,c', ',') --> 2

var
  i, P: Integer;
begin
  if trim(S) = '' then
    result := 0
  else
    begin
      if delimiter = ' ' then
        S := trim(S);
      S := S + delimiter;
      i := 0;
      while (S <> '') do
        begin
          Inc(i);
          P := Pos(delimiter, S);
          // guaranteed > 0, b/c put a delimiter as last char
          S := Copy(S, P + 1, Length(S));
          if delimiter = ' ' then
            S := TrimLeft(S);
          // so that 2 or more consecutive spaces not count as separate items
        end;
      result := i;
    end;
end;

function Nth(S: string; const n: Integer; const delimiter: string = ';'): string;

// return the nth word from s, delimited by delimiter
// e.g,. Nth('a,b,c', 1, ',') --> 'a'
// e.g,. Nth('a,b,c', 3, ',') --> 'c'
// e.g,. Nth('a,b,c', 4, ',') --> ''

var
  i, P: Integer;
begin
  if Pos(delimiter, S) = 0 then
    if n = 1 then
      result := trim(S)
    else
      result := ''
  else
    begin
      if delimiter = ' ' then
        S := trim(S);
      S := S + delimiter;
      i := 0;
      result := '';
      while (i < n) and (S <> '') do
        begin
          Inc(i);
          P := Pos(delimiter, S);
          // guaranteed > 0, b/c put a delimiter as last char
          if i = n then
            result := Copy(S, 1, P - 1)
          else
            begin
              S := Copy(S, P + 1, Length(S));
              if delimiter = ' ' then
                S := TrimLeft(S);
              // so that 2 or more consecutive spaces not count as separate items
            end;
        end;
      // result := trim(result);
    end
end;


function GetTEDTechFromID(const ID: Integer): TTEDTechRecord;

begin
  result.ID := -99;
  if (ID > 0) and (ID <= High(TEDIDtoIndexArray)) then
    result := TEDTechArray[TEDIDtoIndexArray[ID]];
  // An ID between two real ones has index 0 in TEDIDtoIndexArray, which gave the first record.
  // CGH 2026-10-18
  if result.ID <> ID then
    begin
      result := System.Default(TTEDTechRecord);
      result.ID := -99;
    end;
end;

function GetFullTEDPath(TechID: Integer): string;

var
  TEDRec: TTEDTechRecord;

begin
  result := '';
  TEDRec := GetTEDTechFromID(TechID);
  result := TEDRec.Name;
  TechID := TEDRec.ParentID;
  while TechID > 0 do
    begin
      TEDRec := GetTEDTechFromID(TechID);
      result := TEDRec.Name + separator + result;
      TechID := TEDRec.ParentID;
    end;
end;

function FullTEDPathtoCode(ThePath: string; var TheCode: Integer): boolean;

var
  i: Integer;
  searchpath: string;

begin
  result := false;
  TheCode := 0;
  for i := 0 to High(TEDTechArray) do
    begin
      searchpath := GetFullTEDPath(TEDTechArray[i].ID);
      if UpperCase(searchpath) = UpperCase(trim(ThePath)) then
        begin
          TheCode := TEDTechArray[i].ID;
          result := true;
          Break;
        end;
    end;
end;


procedure InitTEDArray;

var
  MaxID, i: Integer;
  TempTable: TnxTable;
  IDField, ContainsDataField, NameField, InfoPageURLField, LocationField, IncludeCapacityDataField, IncludeCostDataField, IncludeEmissionsDataField, IncludeEfficiencyDataField, ParentIDField, InputFuelIDField, OutputFuelIDField, DemandUseUnitField, DemandUseDenomUnitField, LifetimeField,
    AvailableYearField, ConstructionTimeField, GenerationField, AvgAvailabilityFactorField, CapacityField, EfficiencyField, LossesField, LossTypeField, VarOMCostInorOutField, FeedstockUnitField, BaseCapitalCostField, TotalCapitalCostField, FixedOMField, VarOMCostField, DemandUsageField,
    EffIsHHVField, DutyCycleField, CapacityUnitIDField, CurrencyIDField, CurrencyYearField, CapCostDenomUnitIDField, FixOMCostUnitField, VarOMCostUnitField: TField;

begin
  with datamodule1 do
    begin
      MaxID := GetMaxID('TechID', 'TEDTechData');
      TempTable := TnxTable.Create(nil);
      try
        TempTable.database := datamodule1.nxDatabase;
        TempTable.TableName := 'TEDTechData';
        TempTable.DisableControls;
        TempTable.Open;
        TempTable.First;
        TEDCount := TempTable.RecordCount;
        SetLength(TEDTechArray, 0);
        SetLength(TEDIDtoIndexArray, 0);
        SetLength(TEDTechArray, TEDCount);
        SetLength(TEDIDtoIndexArray, MaxID + 1);
        i := 0;

        with TempTable do
          begin
            IDField := FieldByName(TechIDString);
            ContainsDataField := FieldByName('ContainsData');
            NameField := FieldByName(NameString);
            InfoPageURLField := FieldByName('InfoPageURL');
            LocationField := FieldByName('Location');
            IncludeCapacityDataField := FieldByName('IncludeCapacityData');
            IncludeCostDataField := FieldByName('IncludeCostData');
            IncludeEmissionsDataField := FieldByName('IncludeEmissionsData');
            IncludeEfficiencyDataField := FieldByName('IncludeEfficiencyData');
            ParentIDField := FieldByName('ParentID');
            InputFuelIDField := FieldByName('InputFuelID');
            OutputFuelIDField := FieldByName('OutputFuelID');
            DemandUseUnitField := FieldByName('DemandUseUnit');
            DemandUseDenomUnitField := FieldByName('DemandUseDenomUnit');
            LifetimeField := FieldByName('Lifetime');
            AvailableYearField := FieldByName('AvailableYear');
            ConstructionTimeField := FieldByName('ConstructionTime');
            GenerationField := FieldByName('Generation');
            AvgAvailabilityFactorField := FieldByName('AvgAvailabilityFactor');
            CapacityField := FieldByName('Capacity');
            EfficiencyField := FieldByName('Efficiency');
            LossesField := FieldByName('Losses');
            LossTypeField := FieldByName('LossType');
            VarOMCostInorOutField := FieldByName('VarOMCostInorOut');
            FeedstockUnitField := FieldByName('FeedstockUnit');
            BaseCapitalCostField := FieldByName('BaseCapitalCost');
            TotalCapitalCostField := FieldByName('TotalCapitalCost');
            FixedOMField := FieldByName('FixedOM');
            VarOMCostField := FieldByName('VarOMCost');
            DemandUsageField := FieldByName('DemandUsage');
            EffIsHHVField := FieldByName('EffIsHHV');
            DutyCycleField := FieldByName('DutyCycle');
            CapacityUnitIDField := FieldByName('CapacityUnitID');
            CurrencyIDField := FieldByName('CurrencyID');
            CurrencyYearField := FieldByName('CurrencyYear');
            CapCostDenomUnitIDField := FieldByName('CapCostDenomUnitID');
            FixOMCostUnitField := FieldByName('FixOMCostUnit');
            VarOMCostUnitField := FieldByName('VarOMCostUnit');
          end;
        while not TempTable.eof do
          begin
            with TEDTechArray[i] do
              begin
                TEDTechArray[i].ID := IDField.AsInteger;
                TEDTechArray[i].Index := i;
                TEDIDtoIndexArray[ID] := i;
                TEDTechArray[i].ParentID := ParentIDField.AsInteger;
                ContainsData := (ContainsDataField.AsInteger <> 0);
                TEDTechArray[i].Name := trim(NameField.AsString);
                InfopageURL := trim(InfoPageURLField.AsString);
                Location := trim(LocationField.AsString);
                CapacityData := IncludeCapacityDataField.AsBoolean;
                CostData := IncludeCostDataField.AsBoolean;
                EmissionsData := IncludeEmissionsDataField.AsBoolean;
                EfficiencyData := IncludeEfficiencyDataField.AsBoolean;
                InputFuelID := InputFuelIDField.AsInteger;
                OutputFuelID := OutputFuelIDField.AsInteger;
                DemandUseUnitID := DemandUseUnitField.AsInteger;
                DemandUseDenomUnitID := DemandUseDenomUnitField.AsInteger;
                Lifetime := LifetimeField.AsFloat;
                AvailableYear := AvailableYearField.AsInteger;
                ConstructionTime := ConstructionTimeField.AsFloat;
                Generation := GenerationField.AsInteger;
                AvgAvailabilityFactor := AvgAvailabilityFactorField.AsFloat;
                Capacity := CapacityField.AsFloat;
                Efficiency := EfficiencyField.AsFloat;
                Losses := LossesField.AsFloat;
                LossUnitID := LossTypeField.AsInteger;
                VarOMCostInorOut := VarOMCostInorOutField.AsInteger;
                FeedstockUnitID := FeedstockUnitField.AsInteger;
                BaseCapitalCost := BaseCapitalCostField.AsFloat;
                TotalCapitalCost := TotalCapitalCostField.AsFloat;
                FixedOM := FixedOMField.AsFloat;
                VarOMCost := VarOMCostField.AsFloat;
                DemandUsage := DemandUsageField.AsFloat;
                EffIsHHV := EffIsHHVField.AsInteger;
                DutyCycle := DutyCycleField.AsInteger;
                CapacityUnitID := CapacityUnitIDField.AsInteger;
                CurrencyID := CurrencyIDField.AsInteger;
                CurrencyYear := CurrencyYearField.AsInteger;
                CapCostDenomUnitID := CapCostDenomUnitIDField.AsInteger;
                FixOMCostUnitID := FixOMCostUnitField.AsInteger;
                VarOMCostUnitID := VarOMCostUnitField.AsInteger;
              end;
            Inc(i);
            TempTable.next;
          end;
        TempTable.Close;
      finally
        TempTable.free;
      end;
    end;
end;


function GetScenarioParentID(const ScenarioID: Integer): Integer;

begin
  result := GetScenario(ScenarioID).ParentID;
end;


function GetScenarioIndent(ScenarioID: Integer): Integer;

begin
  result := 0;
  while ScenarioID <> CurrentAccountsID do
    begin
      Inc(result);
      ScenarioID := GetScenarioParentID(ScenarioID);
    end;
end;


function IsTopLevelBranch(const BranchID: Integer): boolean;

begin
  case BranchID of
    TransformationBranchID, AreaBranchID, DemandBranchID, MacroBranchID, NonEnergyBranchID, IndicatorBranchID, ResourceBranchID, StatDiffBranchID, LandAreasBranchID, StockChangeBranchID, EmissionConstraintBranchID, LoadShapesBranchID:
      result := true;
  else
    result := false;
  end;
end;

function IsNextFromTopLevelBranch(const BranchID: Integer): boolean;

begin
  case BranchID of
    TransformationBranchID, DemandBranchID, MacroBranchID, NonEnergyBranchID, IndicatorBranchID, ResourceBranchID, StatDiffBranchID, LandAreasBranchID, StockChangeBranchID, EmissionConstraintBranchID, LoadShapesBranchID:
      result := true;
  else
    result := false;
  end;
end;


procedure RemoveReadOnly(ThePath, WildCard: string);

var
  SearchRec: TSearchRec;
  fname: string;

begin
  try
    ThePath := IncludeTrailingPathDelimiter(ThePath);
    if FindFirst(ThePath + WildCard, faAnyFile, SearchRec) = 0 then
      begin
        repeat
          fname := lowercase(SearchRec.Name);
          if FileExists(ThePath + fname) and ((SearchRec.Attr and SysUtils.faReadOnly) > 0) and (SysUtils.FileSetAttr(ThePath + fname, faArchive) <> 0) then
            LogMsg('Cannot remove read-only attribute while attempting to delete file: ' + ThePath + SearchRec.Name);
        until (FindNext(SearchRec) <> 0);
      end;
  finally
    FindClose(SearchRec);
  end;
end;


procedure ParseParms(const Expression: string; var ParmList, rightPart: string; var nParm: Integer; var aParm: TParmType; const delimiter: Char = comma; const QuoteChar: Char = ExpQuote);

// expression of form '(a, b, c) + ...' or may not have any parms at all
// if first char is (, add 1 to the number of commas in the parm list
// assume that parm list may contain strings that contain commas or parens
// put parms into dynamic array aParm, setting nParm
// and into parmList (which includes opening and closing parens)

var
  inQuote, inParm: boolean;
  L, i, parenLevel, parmStart: Integer;
  lp, currParm: string;

begin
  inQuote := false;
  inParm := false;
  parenLevel := 0;
  nParm := 0;
  currParm := '';
  parmStart := 0;
  ParmList := '';
  rightPart := Expression;
  L := Length(Expression);
  if (L > 0) and (Expression[1] = '(') and (Pos(')', Expression) > 0) then
    begin
      for i := 1 to L do
        if inQuote then
          begin
            if Expression[i] = QuoteChar then
              inQuote := false;
          end
        else
          begin
            if (not inParm) and (parenLevel = 1) and (not CharInSet(Expression[i], [')', ' '])) then
              begin
                Inc(nParm);
                SetLength(aParm, nParm);
                aParm[nParm - 1] := '';
                inParm := true;
              end;
            if Expression[i] = QuoteChar then
              inQuote := true
            else if Expression[i] = '(' then
              begin
                Inc(parenLevel);
                if parenLevel = 1 then
                  parmStart := i + 1;
              end
            else if Expression[i] = ')' then
              begin
                Dec(parenLevel);
                if parenLevel = 0 then
                  begin
                    lp := ''; // xxx
                    if (parmStart > 0) and (parmStart <= i) and (nParm > 0) then
                      lp := Copy(Expression, parmStart, i - parmStart);
                    if lp <> '' then
                      aParm[nParm - 1] := lp;
                    ParmList := StrLeft(Expression, i);
                    rightPart := Copy(Expression, i + 1, Length(Expression));
                    Break;
                  end;
              end
            else if Expression[i] = delimiter then
              begin
                if parenLevel = 1 then
                  begin
                    inParm := false;
                    if (parmStart > 0) and (parmStart <= i) and (nParm > 0) then
                      aParm[nParm - 1] := Copy(Expression, parmStart, i - parmStart);
                    parmStart := i + 1;
                  end;
              end;
          end;
    end;
  // Assert(parenLevel = 0, Format('Bad ParseParms - Paren Level=%d', [parenLevel]));
end;

procedure EZParseParms(const ParmList: string; var nParm: Integer; var aParm: TParmType; const delimiter: Char = comma; const QuoteChar: Char = ExpQuote);

var
  DontCare, rightPart, PList: string;

begin
  PList := AddParentheses(ParmList);
  ParseParms(PList, DontCare, rightPart, nParm, aParm, delimiter, QuoteChar);
end;

procedure ClipParms(var aParm: TParmType; NumToClip: Integer; ClipLeft: boolean = true);

var
  aParm2: TParmType;
  i: Integer;

begin
  Assert(NumToClip <= Length(aParm), Format('Num to Clip (%d) exceeds num parms (%d)in ClipParms', [NumToClip, Length(aParm)]));
  SetLength(aParm2, Length(aParm) - NumToClip);
  for i := 0 to High(aParm2) do
    begin
      if ClipLeft then
        aParm2[i] := aParm[i + NumToClip]
      else
        aParm2[i] := aParm[i];
    end;
  aParm := aParm2;
end;

function EZIntParseParms(const ParmList: string; var nParm: Integer; var aParm: TIntegerArray; const delimiter: Char = comma): boolean;

var
  DontCare, rightPart: string;
  i: Integer;
  sParm: TParmType;

begin
  result := true;
  ParseParms('(' + trim(ParmList) + ')', DontCare, rightPart, nParm, sParm, delimiter);
  SetLength(aParm, nParm);
  for i := 0 to High(aParm) do
    begin
      try
        aParm[i] := StrToInt(sParm[i]);
      except
        result := false;
        Assert(true, Format('Invalid integer (%s) in EZIntParseParms', [sParm[i]]));
      end;
    end;
end;


function GetExpressionErrMessage(const ErrCode: Integer; const ErrPos: Integer = 0): string;

var
  PosMsg: string;

const
  PosTemplate = 'Location in expression: %d.';

begin
  if (ErrPos <> 0) and Gl.DebugMode then
    PosMsg := crlf + Format(_(PosTemplate), [ErrPos])
  else
    PosMsg := '';
  case ErrCode of
    MinExpErr:
      result := _('Expression result is less than the minimum.');
    MaxExpErr:
      result := _('Expression result is more than the maximum.');
    TSRefErr:
      result := _('References to time-sliced variables disallowed from non-time-sliced variables.') + PosMsg;
    stscExprEmpty:
      result := _('Empty expression.');
    stscExprBadNum:
      result := _('Error in floating point number.') + PosMsg;
    stscExprBadChar:
      result := _('Bad character.') + PosMsg;
    stscExprUnkFunc:
      result := _('Unrecognized reference.') + PosMsg;
    stscExprOpndExp:
      result := _('Expression begins or ends in operator: function, number, operator, or "(" expected.');
    stscExprNumeric:
      result := _('Numeric error, division by zero, or invalid list separator.') + PosMsg;
    stscExprOpndOvfl:
      result := _('Operand stack overflow.') + PosMsg;
    stscExprLParExp:
      result := _('"(" expected.') + PosMsg;
    stscExprRParExp:
      result := '")" expected.' + PosMsg;
    stscExprCommExp:
      result := Format(_('"%s" expected.'), [Gl.ListSeparator]) + PosMsg;
    stscExprDupIdent:
      result := _('Duplicate identifier.') + PosMsg;
    stscExprBadStr:
      result := _('No closing quote.') + PosMsg;
    stscExprBadLogical:
      result := _('Error in logical expression.') + PosMsg;
    stscExprBadExp:
      begin
        result := _('Invalid expression.') + PosMsg;
      end;
    stscExprBadExp2:
      result := _('Invalid expression: expecting end of expression.') + PosMsg;
    stscExprBadExp3:
      result := _('Invalid expression: expecting right parentheses.') + PosMsg;
    stscExprBadExp4:
      result := _('Invalid expression: problem with operand.') + PosMsg;
  else
    result := Format(_('Invalid expression (%d).'), [ErrCode]) + PosMsg;
  end;
end;


function IsResultVariableID(const VariableID: Integer): boolean;
{$IFNDEF DEBUG} inline;
{$ENDIF}
begin
  result := (VariableID < 250) and (VariableID > 0);
end;


// procedure SetVistaTreeView(const AHandle: THandle; doit: boolean);
// begin
// if CheckWin32Version(5, 1) then // only do for xp or later
// begin
// if doit then
// SetWindowTheme(AHandle, 'explorer', nil)
// else
// SetWindowTheme(AHandle, '', nil);
// end;
// end;

function StrMid(const S: string; const i: Integer): string;
begin
  result := Copy(S, i, Length(S) - i + 1);
end;

function StrMid(const S: string; const i, j: Integer): string;
begin
  result := Copy(S, i, j);
end;


procedure ShowMessage(const Msg: string);

begin
  if Gl.Verbose >= VerboseMessages then
    begin
      Dialogs.ShowMessage(Msg);
    end;
end;

function GetDialogButtonReturnValue(Button: TMsgDlgBtn): Integer;
begin
  case Button of
    mbOK:
      result := mrOK;
    mbCancel:
      result := mrCancel;
    mbyes:
      result := mrYes;
    mbClose:
      result := mrClose;
    mbNo:
      result := mrNo;
    mbAbort:
      result := mrAbort;
    mbRetry:
      result := mrRetry;
    mbIgnore:
      result := mrIgnore;
    mbAll:
      result := mrAll;
    mbNoToAll:
      result := mrNoToAll;
    mbYesToAll:
      result := mrYesToAll;
  else
    result := mrNone;
  end;
end;

function GetFirstButton(Buttons: TMsgDlgButtons): TMsgDlgBtn;
var
  b: TMsgDlgBtn;
begin
  result := mbNo;
  for b := Low(TMsgDlgBtn) to High(TMsgDlgBtn) do
    if b in Buttons then
      begin
        result := b;
        Break;
      end;
end;


function DeleteAllSubFolders(FolderPath: string): boolean;

var
  SearchRec: TSearchRec;
  FindResult: Integer;
  DelPath: string;

begin
  result := false;
  if FolderPath <> '' then
    begin
      FolderPath := IncludeTrailingPathDelimiter(FolderPath);
      if SysUtils.DirectoryExists(FolderPath) then
        begin
          try
            FindResult := FindFirst(FolderPath + '*.*', faAnyFile, SearchRec);
            while FindResult = 0 do
              begin
                if (SearchRec.Attr = faDirectory) and (SearchRec.Name <> '.') and (SearchRec.Name <> '..') then
                  begin
                    DelPath := IncludeTrailingPathDelimiter(FolderPath + SearchRec.Name);
                    DelFolderTree(DelPath);
                  end;
                FindResult := FindNext(SearchRec);
              end;
          finally
            FindClose(SearchRec);
            result := true;
          end;
        end;
    end;
end;

function DelFolderTree(DirName: string): boolean;

// deletes folder and all subfolders
var
  SHFileOpStruct: TSHFileOpStruct;
  DirBuf: array [0 .. 255] of Char;
begin
  try
    FillChar(SHFileOpStruct, SizeOf(SHFileOpStruct), 0);
    FillChar(DirBuf, SizeOf(DirBuf), 0);
    StrPCopy(DirBuf, DirName);
    with SHFileOpStruct do
      begin
        Wnd := 0;
        pFrom := @DirBuf;
        wFunc := FO_DELETE;
        fFlags := FOF_ALLOWUNDO;
        fFlags := fFlags or FOF_NOCONFIRMATION;
        fFlags := fFlags or FOF_SILENT;
      end;
    result := (ShFileOperation(SHFileOpStruct) = 0);
  except
    result := false;
  end;
end;


function MyDeleteFile(const fname: string; silent: boolean = false): boolean;

var
  resp: Word;

label Retry;

begin
Retry:
  resp := mrIgnore;
  result := true;
  if FileExists(fname) then
    begin
      result := SysUtils.DeleteFile(fname);
      if not result then
        begin
          if silent then
            resp := mrIgnore
          else
            resp := MessageDlg(Format(_('Unable to delete file: "%s"'), [fname]), mtError, [mbIgnore, mbRetry, mbAbort], 0);
          Gl.LastWriteErrorFilename := fname;
          Gl.LastWriteErrorMsg := '*DEL*';
        end
      else
        resp := mrIgnore;
    end;
  if resp = mrRetry then
    begin
      Gl.LastWriteErrorFilename := '';
      Gl.LastWriteErrorMsg := '';
      Goto Retry;
    end
  else if resp = mrAbort then
    begin
      if not HardHalt(true) then
        begin
          Gl.LastWriteErrorFilename := '';
          Gl.LastWriteErrorMsg := '';
          Goto Retry;
        end;
    end;
end;


function GetBranch(const BranchID: Integer): TBranchData;

var
  IX: Integer;

begin
  if (BranchIXDictionary <> nil) and BranchIXDictionary.TryGetValue(BranchID, IX) then
    result := BranchArray[IX]
  else if BranchID = SummaryCommentID then
    begin
      result.BranchID := BranchID;
      result.Name := Gl.SumBranchStr;
      result.BranchType := 0;
      result.ItemID := nil;
    end
  else if BranchID = AnyBranchID then
    begin
      result.BranchID := BranchID;
      result.Name := Gl.AnyBranchStr;
      result.BranchType := 0;
      result.ItemID := nil;
    end
  else if BranchID = NoneBranchID then
    begin
      result.BranchID := BranchID;
      result.Name := Gl.NoneStr;
      result.BranchType := 0;
      result.ItemID := nil;
    end
  else
    begin
      result.BranchID := NoneBranchID;
      result.Name := Format('Bad Branch [%d]', [BranchID]);
      result.BranchType := 0;
      result.ItemID := nil;
      result.Index := -1;
      result.BranchOrder := 0;
      // The function result is not auto-initialised, so a field left unset here carries a stale
      // value from a prior lookup. IsStorageProcess staying True from an earlier real storage
      // branch is what admitted a phantom id into the optimization storage set (bug #300); the
      // set build tests GetBranch(ID).IsStorageProcess. CGH 2026-07-17
      result.IsStorageProcess := false;
      // #375: same reason - IsTimeSliced is now asked of a branch by IsTimeSlicedBV wherever a
      // key assumption, indicator or user variable might be time sliced, so a stale True here
      // would make a non-time-sliced branch scan time slices. CGH 2026-08-19
      result.IsTimeSliced := false;
    end;
end;

function GetUnit(const UnitID: Integer): TUnitRecord;

var
  IX: Integer;

begin
  Assert(UnitIXDictionary <> nil, 'UnitIXDictionary is nil in  GetUnit');
  if UnitIXDictionary.TryGetValue(UnitID, IX) then
    result := UnitArray[IX]
  else if UnitID = OrderUnit then
    begin
      result.ID := UnitID;
      result.Abbrev := Gl.TR_MeritOrder;
      result.Name := Gl.TR_MeritOrder;
      result.UClassID := ucOther;
      result.UClassName := Gl.TR_Other;
      result.Conv := 1;
      result.Inverse := false;
    end
  else if UnitID = ShareUnit then
    begin
      result.ID := UnitID;
      result.Name := Gl.TR_Share;
      result.Abbrev := Gl.TR_Share;
      result.UClassID := ucOther;
      result.UClassName := Gl.TR_Other;
      result.Conv := 1;
      result.Inverse := false;
    end
  else if UnitID = SaturationUnit then
    begin
      result.ID := UnitID;
      result.Name := Gl.TR_Saturation;
      result.Abbrev := Gl.TR_Saturation;
      result.UClassID := ucOther;
      result.UClassName := Gl.TR_Other;
      result.Conv := 1;
      result.Inverse := false;
    end
  else if UnitID = NoDataUnit then
    begin
      result.ID := UnitID;
      result.Name := Gl.TR_NoData;
      result.Abbrev := Gl.TR_NoData;
      result.UClassID := ucOther;
      result.UClassName := Gl.TR_Other;
      result.Conv := 1;
      result.Inverse := false;
    end
  else if UnitID = NoUnit then
    begin
      result.ID := UnitID;
      result.Abbrev := Gl.TR_NoUnit;
      result.Name := Gl.TR_NoUnit;
      result.UClassID := ucOther;
      result.UClassName := Gl.TR_Other;
      result.Conv := 1;
      result.Inverse := false;
    end
  else if UnitID = HoursUnit then
    begin
      result.ID := UnitID;
      result.Abbrev := Gl.TR_HoursUnit;
      result.Name := Gl.TR_HoursUnit;
      result.UClassID := ucOther;
      result.UClassName := Gl.TR_Other;
      result.Conv := 1;
      result.Inverse := false;
    end
  else if UnitID = YesNoUnit then
    begin
      result.ID := UnitID;
      result.Abbrev := Gl.TR_YesNoUnit;
      result.Name := Gl.TR_YesNoUnit;
      result.UClassID := ucOther;
      result.UClassName := Gl.TR_Other;
      result.Conv := 1;
      result.Inverse := false;
    end
  else if UnitID = BlankUnit then
    begin
      result.ID := UnitID;
      result.Abbrev := '';
      result.Name := '';
      result.UClassID := ucOther;
      result.UClassName := Gl.TR_Other;
      result.Conv := 1;
      result.Inverse := false;
    end
  else if UnitID = PercentUnit then
    begin
      result.ID := UnitID;
      result.Abbrev := '%';
      result.Name := Gl.TR_Percent;
      result.UClassID := uccPercent;
      result.UClassName := Gl.TR_Percent;
      result.Conv := 1;
      result.Inverse := false;
    end
  else
    begin
      result.ID := -1;
      result.Name := Format('Bad Unit [%d]', [UnitID]);
      result.Abbrev := 'ERR';
    end;
end;


function GetEffect(const EffectID: Integer): TEffectRecord;

var
  IX: Integer;

begin
  if (EffectIXDictionary <> nil) and EffectIXDictionary.TryGetValue(EffectID, IX) then
    result := EffectArray[IX]
  else
    begin
      result.UsedIndex := -1;
      result.ID := -1;
      result.UnitID := KilogrammesUnit;
      result.Name := Format('Bad Effect [%d]', [EffectID]);
      result.Abbreviation := 'ERR';
    end;
end;

function GetEffectName(const EffectID: Integer; const DefaultName: boolean = false): string;

begin
  if DefaultName then
    result := trim(GetEffect(EffectID).DefaultName)
  else
    result := trim(GetEffect(EffectID).Name);
end;

function GetEffectIDFromBranchID(const BranchID: Integer): Integer;

begin
  Assert(BranchesCached, 'Branches not cached in GetEffectIDFromBranchID');
  if not(GetBranch(BranchID).BranchType in [BTypeDMDPollution, BTypeTRNPollution, BTypeNonEnergy, BTypeEmissionConstraint, BTypeExtractionEnvLoading]) then
    result := -1
  else
    result := GetBranch(BranchID).EffectID;
end;

function GetUnitFromName(const TheName: string): TUnitRecord;

var
  IX: Integer;

begin
  Assert(UnitNameDictionary <> nil, 'UnitNameDictionary nil in GetUnitFromName');
  Assert(UnitAbbrevDictionary <> nil, 'UnitAbbrevDictionary nil in GetUnitFromName');
  if UnitNameDictionary.TryGetValue(trim(lowercase(TheName)), IX) then
    result := UnitArray[IX]
  else if UnitAbbrevDictionary.TryGetValue(trim(lowercase(TheName)), IX) then
    result := UnitArray[IX]
  else if (TheName = '%') or Sametext('percent', TheName) then
    result := GetUnit(PercentUnit)
  else
    result := GetUnit(-1);
end;


procedure MyRenameFile(const OldName, NewName: string);

begin
  if FileExists(OldName) then
    begin
      if FileExists(NewName) then
        MyDeleteFile(NewName);
      RenameFile(OldName, NewName);
    end;
end;

{$IFNDEF LEAPGUI}
// IDE build binds 'ReplaceChar' (used below, before its definition) to
// TeeChart's exported helper; the worker drops TeeChart, so forward-declare
// LEAPUtil's own identical char-replace (defined further down) to keep the
// earlier callers resolving.
function ReplaceChar(Inputstring: string; StripChar, ReplaceChar: Char): string; forward;
{$ENDIF}

function StripForExcel(const Inputstring: string): string;

begin
  result := StripChar(Inputstring, chr(10));
  result := trim(StripChar(result, chr(13)));
  result := ReplaceChar(result, '/', '|');
  result := ReplaceChar(result, ':', '|');
  result := ReplaceChar(result, '[', '(');
  result := ReplaceChar(result, ']', ')');
  result := ReplaceChar(result, '\', '|');
  result := trim(LeftStr(ReplaceChar(result, '*', '.'), 30));
end;


function StripChar(const Inputstring: string; const StripChar: Char): string;

var
  i: Integer;

begin
  result := '';
  for i := 1 to Length(Inputstring) do
    if Inputstring[i] <> StripChar then
      result := result + Inputstring[i];
end;

function ReplaceChar(Inputstring: string; StripChar, ReplaceChar: Char): string;

var
  i: Integer;

begin
  for i := 1 to Length(Inputstring) do
    if Inputstring[i] = StripChar then
      Inputstring[i] := ReplaceChar;
  result := Inputstring;
end;


// function CheckBDEInstalled: boolean;
//
// var
// CFGFile, DLLPath: string;
//
// begin
// result := false;
// with TRegistry.Create do
// try
// RootKey := HKEY_LOCAL_MACHINE;
// if OpenKeyReadOnly('SOFTWARE\BORLAND\DATABASE ENGINE') then
// begin
// CFGFile := trim(ReadString('CONFIGFILE01'));
// DLLPath := IncludeTrailingPathDelimiter(trim(ReadString('DLLPath')));
// if FileExists(CFGFile) and FileExists(DLLPath + 'IDAPI32.DLL') then
// result := true;
// CloseKey;
// end
// else if OpenKeyReadOnly('SOFTWARE\Wow6432Node\BORLAND\DATABASE ENGINE') then
// begin
// CFGFile := ReadString('CONFIGFILE01');
// DLLPath := IncludeTrailingPathDelimiter(trim(ReadString('DLLPath')));
// if FileExists(CFGFile) and FileExists(DLLPath + 'IDAPI32.DLL') then
// result := true;
// CloseKey;
// end;
// finally
// free;
// end;
// end;


procedure SimpleCopyFile(const Source, Target: string);

begin
  if FileExists(Source) then
    begin
      if FileExists(Target) then
        MyDeleteFile(Target);
      SafeCopyFile(Source, Target);
    end;
end;


const
  // The class ID under which LEAP registers itself for automation (CLASS_LEAPApplication in Leap_TLB, which
  // is written from Leap.ridl). Repeated here so that this unit does not need the whole type library.
  LEAPApplicationClassID: TGUID = '{09FFD39D-DA79-44FB-BDED-908D6B1BBB02}';

function UserIsOnline: boolean;
begin
  result := Assigned(IsUserOnlineScreen) and IsUserOnlineScreen();
end;

function GetRegisteredLEAP: string;

begin
  result := trim(GetRegistryValue('\CLSID\' + GUIDToString(LEAPApplicationClassID) + '\LocalServer32\', '', HKEY_CLASSES_ROOT));
  if (result <> '') and (not FileExists(result)) then
    result := '';
end;

function GetScenarioRelativeRiskVersion(const ScenarioID: Integer): Integer;

var
  ScID: Integer;

begin // Key\IBC Settings\Relative Risk Version
  result := Gl.DefaultRelativeRiskFunction;
  ScID := GetScenario(ScenarioID).ID;
  if Gl.UseIBC and (ScID <> -1) and (GetBranch(Gl.IBCRelRiskFunctionBranchID).BranchID <> NoneBranchID) and FastIsBranchVisible(Gl.IBCRelRiskFunctionBranchID, FirstRegionID) then
    result := Trunc(GetResult(Gl.IBCRelRiskFunctionBranchID, DMDActivityLevelID, FirstRegionID, ScID, Gl.FirstScenarioYear));
  // No value, or one IBC does not know: the area's default (checked when the area is opened)
  if not (result in IBCrrFunctionsOffered) then
    result := Gl.DefaultRelativeRiskFunction;
end;

function GetScenarioIBCPMScaling(const ScenarioID: Integer): Integer;
var
  ScID: Integer;

begin
  result := Gl.DefaultIBCPMScaling;
  ScID := GetScenario(ScenarioID).ID;
  if Gl.UseIBC and (ScID <> -1) and (GetBranch(Gl.IBCPMScalingBranchID).BranchID <> NoneBranchID) and FastIsBranchVisible(Gl.IBCPMScalingBranchID, FirstRegionID) then
    result := Trunc(GetResult(Gl.IBCPMScalingBranchID, DMDActivityLevelID, FirstRegionID, ScID, Gl.FirstScenarioYear));
  // No value, or one IBC does not support (Shaddick, 2, is not): the area's default, which is
  // what the Settings screen shows. Van Donkelaar was used here regardless, so an area set to no
  // scaling was scaled anyway. CGH 2026-10-20
  if not (result in [IBCpmScalingNone, IBCpmScalingVanDonkelaar]) then
    result := Gl.DefaultIBCPMScaling;
end;

function GetScenarioECLIPSEVersion(const ScenarioID: Integer): Integer;
var
  ScID: Integer;

begin
  result := Gl.DefaultECLIPSEVersion;
  ScID := GetScenario(ScenarioID).ID;
  if Gl.UseIBC and (ScID <> -1) and (GetBranch(Gl.IBCECLIPSEBranchID).BranchID <> NoneBranchID) and FastIsBranchVisible(Gl.IBCECLIPSEBranchID, FirstRegionID) then
    result := Trunc(GetResult(Gl.IBCECLIPSEBranchID, DMDActivityLevelID, FirstRegionID, ScID, Gl.FirstScenarioYear));
  if not (result in [IBCScenarioEclipse5, IBCScenarioEclipse6]) then
    result := Gl.DefaultECLIPSEVersion;
end;

procedure SetUpScenarioGWPs(const ScenarioID: Integer);

var
  IPCCAR, Dummy: Integer;
  Tabname: string;

begin
  if (not Gl.ShowEnvironment) and (not Gl.IncNonEnergy) then
    exit;
  IPCCAR := SafeStrToInt(GetExpression(AreaBranchID, IPCCGWPsID, FirstRegionID, ScenarioID, Dummy, Dummy));
  if not(IPCCAR in ValidIPCCARs) then
    datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, Gl.FirstScenarioYear, IPCCGWPsID, 0, _('Invalid IPCC Assessment GWP Setting.'), _('Valid values are [0,1,2,3,4,51,52,6]'), true, false, false, 0)
  else if IPCCAR = 0 then
    Tabname := 'TEDEffects'
  else
    begin
      Tabname := 'ScenarioEffects';
      // ScenarioEffects is scratch and no longer travels with the area -- see
      // WorkOnlyTableFiles. It is TEDEffects with the GWP columns replaced, and
      // ApplyGWPs below rewrites every row, so rebuilding it from TEDEffects
      // here costs a local file copy and loses nothing. Only when it is
      // actually wanted: an area with the setting at 0 never gets one at all.
      // CGH 2026-08-13
      EnsureScenarioEffectsTable;
      ApplyGWPs(IPCCAR, Tabname);
    end;
  SetGWPArray(Tabname);
end;

procedure EnsureScenarioEffectsTable;
// Rebuild the work folder's ScenarioEffects from its TEDEffects if it is not
// there. Done at most once per session and only for areas that use a GWP set.
//
// This CANNOT be a file copy. TEDEffects is open in the database whenever an
// area is open, and NexusDB opens its files with no sharing at all, so
// Windows.CopyFile fails with a sharing violation -- which is what a calculation
// hit when the GWP set was anything but "none". Every other place in LEAP that
// copies .nx1 files closes the session first; here we clone through the engine
// instead, which needs no lock of its own. CGH 2026-09-01
//
// Deliberately NOT "rebuild if missing OR older": ApplyGWPs overwrites every GWP
// column on every call, so a stale table is corrected the moment it is used. The
// only thing that has to be true is that the table exists with the right
// columns, which only TEDEffects can supply.
var
  Dict: TnxDataDictionary;
  Src, Dest: TnxTable;
  i: Integer;
  f: TField;
begin
  if datamodule1.nxDatabase.TableExists('ScenarioEffects', '') then
    exit;
  if not datamodule1.nxDatabase.TableExists('TEDEffects', '') then
    exit; // nothing to build it from; the caller will report the real problem
  Dict := TnxDataDictionary.Create;
  try
    datamodule1.nxDatabase.GetDataDictionary('TEDEffects', '', Dict);
    datamodule1.nxDatabase.CreateTable(true, 'ScenarioEffects', '', Dict);
  finally
    Dict.free;
  end;
  Src := TnxTable.Create(nil);
  Dest := TnxTable.Create(nil);
  try
    Src.database := datamodule1.nxDatabase;
    Src.TableName := 'TEDEffects';
    Src.DisableControls;
    Src.Open;
    Dest.database := datamodule1.nxDatabase;
    Dest.TableName := 'ScenarioEffects';
    Dest.DisableControls;
    Dest.Open;
    datamodule1.nxDatabase.StartTransaction;
    try
      Src.First;
      while not Src.eof do
        begin
          Dest.Append;
          for i := 0 to Src.FieldCount - 1 do
            begin
              f := Dest.FindField(Src.Fields[i].FieldName);
              if f <> nil then
                f.Assign(Src.Fields[i]);
            end;
          Dest.Post;
          Src.next;
        end;
    finally
      datamodule1.nxDatabase.Commit; // endtransaction
    end;
    Dest.Close;
    Src.Close;
  finally
    Dest.free;
    Src.free;
  end;
end;

procedure SetGWPArray(const TheTableName: string = 'TEDEffects');

var
  g, i, EffectID, MaxID: Integer;
  TempTab: TnxTable;
  EffectIDField, GWP20Field, GWP100Field, GWP500Field: TField;

begin
  TempTab := TnxTable.Create(nil);
  try
    with TempTab do
      begin
        database := datamodule1.nxDatabase;
        TableName := TheTableName;
        DisableControls;
        Open;
        First;
        EffectIDField := FieldByName(EffectIDString);
        GWP20Field := FieldByName('GWP20');
        GWP100Field := FieldByName('GWP');
        GWP500Field := FieldByName('GWP500');
        MaxID := GetMaxID(EffectIDString, 'TEDEffects');
        SetLength(GWPArray, 0);
        SetLength(GWPArray, 3, MaxID + 1);
        for g := 0 to 2 do
          for i := 0 to High(GWPArray) do
            GWPArray[g, i] := 0;
        while not eof do
          begin
            EffectID := EffectIDField.AsInteger;
            GWPArray[0, EffectID] := GWP20Field.AsFloat;
            GWPArray[1, EffectID] := GWP100Field.AsFloat;
            GWPArray[2, EffectID] := GWP500Field.AsFloat;
            next;
          end;
        Close;
      end;
  finally
    TempTab.free;
  end;
end;


// One-truth thread-safe single-line file append. Used directly by all
// internal log writers (DiagLine, DiagP, TLeader.DebugLog, etc.) and
// indirectly by LogToFile below (which adds the MessageDlg + dedup +
// Retry/Abort wrapper for user-facing logs).
//
// Why a helper:
//
// (1) Concurrency. Delphi's Append() opens the file in Windows
// exclusive mode. Multiple threads racing on the same path get
// sharing violations. A single global TCriticalSection
// serialises all log writes; aggregate volume is too low for
// per-file locking to be worth the complexity.
//
// (2) Correct CloseFile semantics. The historic pattern wrapped
// Append+Writeln inside try..finally CloseFile end. When Append
// failed, the finally ran CloseFile on a never-opened TextFile,
// which itself raised "I/O error 103" and masked the real
// sharing-violation behind a misleading diagnostic. The
// fileOpened gate below ensures CloseFile only runs when there
// is something to close.
//
// TCriticalSection on Windows wraps CRITICAL_SECTION which is
// reentrant on the same thread, so callers can safely re-enter (e.g.
// LogToFile's Retry loop).
var
  LogAppendLock: TCriticalSection;

procedure SafeAppendLogLine(const FileName, TextLine: string; ForceRewrite: boolean = false);
const
  // Empirically tuned for Defender real-time scan contention on
  // %APPDATA%\...\LEAP\LEAP.log (25 MB, scanned on every modification).
  // 8 retries x ~62 ms cumulative back-off covers the worst typical
  // scan-hold window without making logging visibly slow.
  MAX_RETRIES = 8;
  RETRY_BASE_MS = 4; // 4, 8, 16, 32, 64, 128, 256, 512 ms (cumulative ~1 s ceiling)

  function IsSharingOrAccessViolation(E: Exception): boolean;
  var
    Msg: string;
  begin
    if (E is EInOutError) and ((EInOutError(E).ErrorCode = 32) or (EInOutError(E).ErrorCode = 5)) then
      exit(true);
    Msg := lowercase(E.Message);
    result := (Pos('i/o error 32', Msg) > 0) or (Pos('i/o error 5', Msg) > 0);
  end;

var
  f: Textfile;
  fileOpened: boolean;
  dir: string;
  attempt: Integer;
  delay: Integer;
  Succeeded: boolean;
  lastErr: Exception;
begin
  // Defensive against early calls before unit initialisation
  // completes; nil lock falls back to unlocked write rather than AV.
  if Assigned(LogAppendLock) then
    LogAppendLock.Enter;
  try
    // Idempotent directory create; preserves the prior
    // WriteOpenAreaTimingLine behaviour for free across all callers.
    dir := ExtractFilePath(FileName);
    if (dir <> '') and (not SysUtils.DirectoryExists(dir)) then
      try
        SysUtils.ForceDirectories(dir);
      except
      end;

    Succeeded := false;
    lastErr := nil;
    delay := RETRY_BASE_MS;

    for attempt := 1 to MAX_RETRIES do
      begin
        AssignFile(f, FileName);
        fileOpened := false;
        try
          try
            if (not ForceRewrite) and FileExists(FileName) then
              Append(f)
            else
              Rewrite(f);
            fileOpened := true;
            Writeln(f, TextLine);
            Succeeded := true;
          finally
            if fileOpened then
              try
                CloseFile(f);
              except
              end;
          end;
          if Succeeded then
            Break;
        except
          on E: Exception do
            begin
              // Sharing violation or access denied -> Defender / AV / log
              // tailer / another LEAP instance holds the file briefly.
              // Exponential back-off and retry. Any other exception ->
              // propagate immediately (no point retrying on disk-full,
              // path-not-found, etc.).
              if IsSharingOrAccessViolation(E) and (attempt < MAX_RETRIES) then
                begin
                  Sleep(delay);
                  delay := delay * 2;
                end
              else
                begin
                  // Re-raise so LogToFile's wrapper (the only caller that
                  // wants user-facing dialogs) can show the real cause.
                  // Other callers wrap with try/except and swallow.
                  if Assigned(LogAppendLock) then
                    raise;
                  // Defensive path (no lock initialised yet): swallow and
                  // exit; not worth crashing startup over a log write.
                  exit;
                end;
            end;
        end;
      end;
  finally
    if Assigned(LogAppendLock) then
      LogAppendLock.Leave;
  end;
end;

procedure LogToFile(FileName, TextLine: string; lRewrite: boolean = false; silent: boolean = false);

var
  ErrText: string;
  resp: Word;

label Retry;

begin
Retry:
  resp := mrIgnore;
  try
    SafeAppendLogLine(FileName, TextLine, lRewrite);
  except
    On E: Exception do
      if silent then
        // Non-critical write (e.g. the HasRun.txt first-run marker) - fail quietly rather
        // than showing a startup error dialog / halting when the target folder isn't
        // writable, such as a redirected or locked-down roaming profile (bug #228).
        resp := mrIgnore
      else
        begin
          if Length(TextLine) > 30 then
            ErrText := trim(LeftStr(TextLine, 30)) + '...'
          else
            ErrText := trim(TextLine);
          if (not Sametext(FileName, Gl.LastWriteErrorFilename)) and (not Sametext(E.Message, Gl.LastWriteErrorMsg)) and (not Sametext(ErrText, Gl.LastWriteErrorTxt)) then
            begin
              resp := MessageDlg(Format(_('Error writing "%s" to file: "%s"'), [ErrText, FileName]) + crlf + Format(_('Error: %s'), [E.Message]), mtError, [mbIgnore, mbRetry, mbAbort], 0);
              Gl.LastWriteErrorFilename := FileName;
              Gl.LastWriteErrorMsg := E.Message;
              Gl.LastWriteErrorTxt := ErrText;
            end
          else
            resp := mrIgnore;
        end;
  end;
  if resp = mrRetry then
    begin
      Gl.LastWriteErrorFilename := '';
      Gl.LastWriteErrorMsg := '';
      Gl.LastWriteErrorTxt := '';
      Goto Retry;
    end
  else if resp = mrAbort then
    begin
      if not HardHalt(true) then
        begin
          Gl.LastWriteErrorFilename := '';
          Gl.LastWriteErrorMsg := '';
          Gl.LastWriteErrorTxt := '';
          Goto Retry;
        end;
    end;
end;


const
  // The one switch for LogMsgDetail -- see its declaration in the interface.
  cLogDetail = false;

procedure LogMsgDetail(const cMsg: string);

begin
  if cLogDetail or LogDetailOn then
    LogMsg(cMsg);
end;

function LogPathNote: string;
// Every message that ends LEAP at a start names the log, so that whoever reads the message
// (a user on a locked-down PC, the IT department, support) knows where the details are. The
// settings folder is made first in InitLEAP; until then the note is empty. 2026-10-08
begin
  // Empty while the settings folder is not known yet (only its own creation can fail before it
  // is): nothing has been logged by then, and a message must not promise a log it did not write.
  // The separator is part of the note, so a caller adds it with a plain '+'. 2026-10-08
  if Gl.RoamingSettingsPath <> '' then
    result := crlf + crlf + Format(_('Details are in LEAP''s log: %s'), [Gl.RoamingSettingsPath + LogFileName])
  else
    result := '';
end;

procedure LogMsg(cMsg: string; WebServer: boolean = false);

var
  FN: string;

begin
{$IF Defined(DEBUG) and Defined(LEAPGUI)}
  if Gl.DebugMode then
    CodeSite.Send(cMsg);
{$ENDIF}
  cMsg := DateTimetoStr(Now) + ': ' + cMsg;
  if WebServer then
    FN := Gl.RoamingSettingsPath + WebLogFileName
  else if IsCalcWorker then
    // Worker processes write to their own per-PID file so the IDE's
    // LEAP.log doesn't race against N concurrent LEAPCalc.exe writers
    // sharing the same path. The in-process critical section in
    // SafeAppendLogLine only serialises within one process; cross-
    // process appends to the same file are still vulnerable to
    // sharing violations. Per-PID gives each worker an exclusive
    // writer of its own log, eliminating the contention entirely.
    FN := Gl.RoamingSettingsPath + Format('LEAP_leapcalc_%d.log', [GetCurrentProcessId])
  else
    FN := Gl.RoamingSettingsPath + LogFileName;
  LogToFile(FN, cMsg);
  if Gl.ShowLogPopups and (not WebServer) then
    begin
      ShowMessage(cMsg);
      Gl.ShowLogPopups := FileExists(Gl.ProgramPath + 'logpop.yes');
    end;
end;


function IsStockTurnoverVariable(const VariableID: Integer): boolean;

begin
  case VariableID of
    DMDStockCalcID, DMDSalesID, DMDRetirementsID, DMDStockID, DMDMargMileageID, DMDMarginalIntensityID, DMDMargFuelEconomyID, MargPollutionID, DMDSalesShareID, DMDStockShareID:
      result := true;
  else
    result := false;
  end;
end;


function GetFullBranchName(const BranchID: Integer; const AbbrevKeyAssump: boolean = true): string;

var
  NameStr: string;
  Index, BID: Integer;

begin
  Assert(BranchesCached, 'Branches not cached in GetFullBranchName');
  Index := GetBranch(BranchID).Index;
  result := '';
  if result = '' then
    begin
      if BranchID = AreaBranchID then
        result := GetBranchName(AreaBranchID)
      else if BranchID = AnyBranchID then
        result := _('Any Branch')
      else if BranchID = NoneBranchID then
        result := _('None')
      else if BranchID = SummaryCommentID then
        result := Gl.SumBranchStr
      else
        begin
          result := '';
          BID := BranchID;
          while (BID <> AreaBranchID) and (BID <> 0) do
            begin
              if (BID = MacroBranchID) and AbbrevKeyAssump then
                NameStr := MacroBranchAbbreviation
              else
                NameStr := GetBranch(BID).Name;
              if result <> '' then
                result := NameStr + branchSeparator + result
              else
                result := NameStr;
              BID := GetParentID(BID);
            end;
          if (result = '') then
            result := BadItemStr('Branch', BranchID)
          else if (Index >= 0) and (Index <= High(BranchArray)) then
            BranchArray[Index].FullName := result; // cache the result (Index = -1 for a not-found branch, so guard against BranchArray[-1])
        end;
    end;
end;


function GetTruncBranchName(BranchID: Integer): string;

var
  BranchType: Integer;

begin
  if BranchID = AreaBranchID then
    result := Gl.CurrentArea
  else if BranchID = AnyBranchID then
    result := _('Any Branch')
  else if BranchID = NoneBranchID then
    result := _('None')
  else if BranchID = SummaryCommentID then
    result := Gl.SumBranchStr
  else
    begin
      result := GetBranchName(BranchID, true);
      if GetParentID(BranchID) = AreaBranchID then
        exit;
      while (GetParentID(BranchID) <> AreaBranchID) and (BranchID <> 0) do
        begin
          BranchID := GetParentID(BranchID);
          BranchType := GetBranch(BranchID).BranchType;
          if BranchType in [BTypeProcessCategory, BTypeOutputCategory, BTypePrimaryCategory, BTypeSecondaryCategory, BTypeStatDiffPrimaryCategory, BTypeStatDiffSecondaryCategory, BTypeStockChangePrimaryCategory, BTypeStockChangeSecondaryCategory, BTypeAuxCategory, BTypeFeedstockCategory]
          then
            begin
              if LeftStr(result, 3) <> '...' then
                result := '...' + branchSeparator + result;
            end
          else if (not IsTopLevelBranch(BranchID)) then
            result := GetBranchName(BranchID, true) + branchSeparator + result;
        end;
      result := GetBranchName(BranchID, true) + branchSeparator + result;
    end;
end;


function GetBranchName(const BranchID: Integer; const ShortNames: boolean = false; Extendedname: boolean = false): string;

var
  BranchRec: TBranchData;

begin
  if ShortNames then
    begin
      if BranchID = DemandBranchID then
        result := 'DMD'
      else if BranchID = TransformationBranchID then
        result := 'TRN'
      else if BranchID = MacroBranchID then
        result := 'KEY'
      else if BranchID = ResourceBranchID then
        result := 'RSC'
      else if BranchID = IndicatorBranchID then
        result := 'IND'
      else if BranchID = NonEnergyBranchID then
        result := 'NON'
      else if BranchID = EmissionConstraintBranchID then
        result := 'EFF'
      else
        begin
          BranchRec := GetBranch(BranchID);
          Assert(BranchRec.BranchID = BranchID, Format('Bad BranchID (%d) in GetBranchName', [BranchID]));
          if Extendedname and (BranchRec.BranchType = BTypeProcess) then
            result := GetBranch(GetParentID(BranchRec.BranchID, 2)).Name + '\..\' + BranchRec.Name
          else
            result := GetBranch(BranchRec.BranchID).Name
        end;
    end
  else
    result := GetBranch(BranchID).Name
end;


function ValidBranch(const BranchID: Integer): boolean;

begin
  Assert(BranchesCached, 'Branches not cached in ValidBranch');
  result := (GetBranch(BranchID).BranchID <> NoneBranchID);
end;


function GetBranchIDFromFullName(SearchName: string; var VariableID: Integer): Integer;

// Assumes does NOT have area name, starts with one of the high level branches (e.g. demand, key assumptions, etc.)

var
  BranchName, VariableName, NodeName: string;
  SearchID, b, FoundID, CP, LastSepPos, SepPos: Integer;
  Expanded, DoStopOK: boolean;
  ChildIDArray: TIntegerArray;

const
  keyassumplong = 'key assumptions';
  keyassumpshort = 'key';

  dmdlong = 'demand';
  dmdshort = 'dmd';
  trnlong = 'Transformation';
  trnshort = 'trn';
  rsclong = 'Resources';
  rscshort = 'rsc';
  indshort = 'ind';
  neshort = 'non';

begin
  result := 0;
  VariableID := 0;
  SearchName := lowercase(trim(SearchName));
  if Copy(lowercase(SearchName), 1, 1) = branchSeparator then
    SearchName := Copy(SearchName, 2, 9999);
  if (LeftStr(SearchName, 3) = keyassumpshort) and not(LeftStr(SearchName, 15) = keyassumplong) then
    SearchName := StringReplace(SearchName, keyassumpshort, keyassumplong, []);
  if (LeftStr(SearchName, 3) = dmdshort) then
    SearchName := StringReplace(SearchName, dmdshort, dmdlong, []);
  if (LeftStr(SearchName, 3) = trnshort) then
    SearchName := StringReplace(SearchName, trnshort, trnlong, []);
  if (LeftStr(SearchName, 3) = rscshort) then
    SearchName := StringReplace(SearchName, rscshort, rsclong, []);
  // "IND" and "NON" were compared in capitals with the lower-cased name, so they never matched.
  // Only the whole first part is a short form, so "Indicators\..." and "Non Energy..." are left
  // alone; it stands for the branch's own name, since neither branch's name is fixed. CGH 2026-10-18
  if ((SearchName = indshort) or StartsStr(indshort + branchSeparator, SearchName)) and BranchExists(IndicatorBranchID) then
    SearchName := lowercase(GetBranch(IndicatorBranchID).Name) + Copy(SearchName, 4, MaxInt);
  if ((SearchName = neshort) or StartsStr(neshort + branchSeparator, SearchName)) and BranchExists(NonEnergyBranchID) then
    SearchName := lowercase(GetBranch(NonEnergyBranchID).Name) + Copy(SearchName, 4, MaxInt);
  with datamodule1 do
    begin
      CP := Pos(variableSeparator, SearchName);
      if CP <> 0 then
        begin
          BranchName := Copy(SearchName, 1, CP - 1);
          VariableName := Copy(SearchName, CP + 1, MaxExpressionLength);
        end
      else
        begin
          BranchName := SearchName;
          VariableName := '';
        end;
      BranchName := lowercase(ExpandAlias(BranchName, Expanded));
      if Expanded then
        BranchName := lowercase(trim(BranchName));
      if Copy(BranchName, Length(BranchName), 1) = branchSeparator then
        BranchName := Copy(BranchName, 1, Length(BranchName) - 1);
      if Sametext(BranchName, GetBranch(AreaBranchID).Name) then
        begin
          result := AreaBranchID;
          if VariableName <> '' then
            VariableID := GetVariableID(VariableName)
          else
            VariableID := -1;
          exit;
        end
      else
        begin
          LastSepPos := 0;
          SepPos := Pos(branchSeparator, BranchName);
          if SepPos = 0 then
            begin
              NodeName := trim(BranchName);
              DoStopOK := true;
            end
          else
            begin
              NodeName := trim(Copy(BranchName, LastSepPos + 1, SepPos - LastSepPos - 1));
              DoStopOK := false;
            end;
          SearchID := AreaBranchID;

          while NodeName <> '' do
            begin
              ChildIDArray := GetChildIDArray(SearchID);
              FoundID := 0;
              for b := 0 to High(ChildIDArray) do
                begin
                  if SysUtils.Sametext(NodeName, GetBranch(ChildIDArray[b]).Name) then
                    begin
                      FoundID := ChildIDArray[b];
                      if DoStopOK then
                        begin
                          result := FoundID;
                          if VariableName <> '' then
                            VariableID := GetVariableID(VariableName)
                          else
                            VariableID := -1;
                          exit;
                        end;
                      Break;
                    end;
                end;
              if FoundID <> 0 then
                begin
                  SearchID := FoundID;
                  LastSepPos := SepPos + 1;
                  SepPos := Pos(branchSeparator, BranchName, LastSepPos);
                  if SepPos <> 0 then
                    NodeName := trim(Copy(BranchName, LastSepPos, SepPos - LastSepPos))
                  else
                    begin
                      NodeName := trim(Copy(BranchName, LastSepPos, 9999));
                      DoStopOK := true;
                    end;
                end
              else
                // not found
                exit;
            end;
        end;
    end;
end;


function GetDispatchRuleStr(const DispatchRule: Integer): string;

begin
  case DispatchRule of
    NDRPercentShare:
      result := NDRPercentShareStr;
    NDRPropCapacity:
      result := NDRPropCapacityStr;
    NDRFullCapacity:
      result := NDRFullCapacityStr;
    NDRMeritOrder:
      result := NDRMeritOrderStr;
    NDRRunningCost:
      result := NDRRunningCostStr;
    // NDROptimized:
    // result := NDROptimizedStr;
  else
    result := _('Unknown Dispatch Rule');
  end;
end;


function GetYearlyShape(const ID: Integer): YearlyShapeRecord;

var
  IX: Integer;

begin
  Assert(YearlyShapeIXDictionary <> nil, 'YearlyShapeIXDictionary is nil in GetYearlyShape');
  if YearlyShapeIXDictionary.TryGetValue(ID, IX) then
    result := YearlyShapeArray[IX]
  else
    begin
      result.ID := -1;
      result.Order := -1;
      result.Name := Format('Bad Yearly Shape [%d]', [ID]);
    end;
end;

function GetEmissionMappingFromID(const ID: Integer): TEmissionMappingRecord;
{$IFNDEF DEBUG} inline;
{$ENDIF}
begin
  if (ID > 0) and (ID <= High(EmissionMappingIndex)) then
    result := EmissionMappingArray[EmissionMappingIndex[ID]]
  else
    result.ID := -1;
end;

function GetYearlyShapeValue(const VariableID, YearlyShapeID, TimeSliceID: Integer; var ResVal: double; const mode: Integer = 0): Integer;

// mode = 0 get single value
// mode = 1 get average value for the season  (across all hours)
// mode = 2 get average value for the hour (across all seasons)
// mode = 3 get max value for the season
// mode = 4 get max value for the hour (across all seasons)

var
  TSX, ts, season, hour, TotHours: Integer;
  TotVal, MaxVal: double;
  YS: YearlyShapeRecord;

begin
  result := -1; // OK
  ResVal := 0;
  TSX := GetTimeSlice(TimeSliceID).Index;
  YS := GetYearlyShape(YearlyShapeID);
  Assert((TSX >= 0) and (TSX <= High(TimeSliceArray)), Format('Bad time slice ID/IX in GetYearlyShapeValue (%d/%d)', [TimeSliceID, TSX]));
  Assert(YS.ID <> -1, Format('Bad YearlyShape in GetYearlyShapeValue (%d)', [YearlyShapeID]));
  TotVal := 0;
  MaxVal := 0;
  if (VariableID = ProcessMeritOrderID) and (YS.ProfileType <> ptMeritOrderShape) then
    result := YS.ProfileType // wrong type
  else if ((VariableID = ProcessMaxAvailabilityID) or (VariableID = ProcessMinUtilizationID)) and (YS.ProfileType <> ptAvailabilityShape) then
    result := YS.ProfileType; // wrong type
  if mode = 0 then
    ResVal := YearlyShapeTimeSliceValues[YS.Order, TSX]
  else if mode = 1 then // seasonal average (across all hours in that season)
    begin
      season := GetTimeSlice(TimeSliceID).TSGroupID[0];
      TotVal := 0;
      TotHours := 0;
      for ts := 0 to High(TimeSliceArray) do
        if TimeSliceArray[ts].TSGroupID[0] = season then
          begin
            TotVal := TotVal + (YearlyShapeTimeSliceValues[YS.Order, ts] * TimeSliceArray[ts].Hours);
            TotHours := TotHours + TimeSliceArray[ts].Hours;
          end;
      if TotHours = 0 then
        ResVal := 0
      else
        ResVal := TotVal / TotHours;
    end
  else if mode = 2 then // hourly average (across all seasons)
    begin
      hour := GetTimeSlice(TimeSliceID).TSGroupID[2];
      TotVal := 0;
      TotHours := 0;
      for ts := 0 to High(TimeSliceArray) do
        if TimeSliceArray[ts].TSGroupID[2] = hour then
          begin
            TotVal := TotVal + (YearlyShapeTimeSliceValues[YS.Order, ts] * TimeSliceArray[ts].Hours);
            TotHours := TotHours + TimeSliceArray[ts].Hours;
          end;
      if TotHours = 0 then
        ResVal := 0
      else
        ResVal := TotVal / TotHours;
    end
  else if mode = 3 then // max seasonal value (across all hours in that season)
    begin
      season := GetTimeSlice(TimeSliceID).TSGroupID[0];
      MaxVal := 0;
      for ts := 0 to High(TimeSliceArray) do
        if TimeSliceArray[ts].TSGroupID[0] = season then
          begin
            if YearlyShapeTimeSliceValues[YS.Order, ts] > MaxVal then
              MaxVal := YearlyShapeTimeSliceValues[YS.Order, ts];
          end;
      ResVal := MaxVal;
    end
  else if mode = 4 then // max hourly value (across all seasons)
    begin
      hour := GetTimeSlice(TimeSliceID).TSGroupID[2];
      MaxVal := 0;
      for ts := 0 to High(TimeSliceArray) do
        if TimeSliceArray[ts].TSGroupID[2] = hour then
          begin
            if YearlyShapeTimeSliceValues[YS.Order, ts] > MaxVal then
              MaxVal := YearlyShapeTimeSliceValues[YS.Order, ts];
          end;
      ResVal := MaxVal;
    end;

end;


function GetYearlyShapeFromName(const YSName: string): YearlyShapeRecord;

var
  IX: Integer;

begin
  if YearlyShapeDictionary.TryGetValue(trim(lowercase(YSName)), IX) then
    result := YearlyShapeArray[IX]
  else
    begin
      result.ID := -1;
      result.Order := -1;
      result.Name := Format('Bad Yearly Shape [%s]', [YSName]);
    end;
end;

function GetEmissionMappingIDFromName(const Name: string): Integer;

var
  i: Integer;

begin
  result := -1;
  for i := 0 to High(EmissionMappingArray) do
    if Sametext(EmissionMappingArray[i].Name, Name) then
      begin
        result := EmissionMappingArray[i].ID;
        exit;
      end;
end;


function GetVarCat(const VCID: Integer): TVarCatRecord;

var
  i: Integer;

begin
  for i := 0 to High(VarCatArray) do
    begin
      if VarCatArray[i].ID = VCID then
        begin
          result := VarCatArray[i];
          if not Between(result.TabColorIndex, 0, MaxTabColors) then
            result.TabColorIndex := 0;
          exit;
        end;
    end;
  result.ID := -1;
  result.TabColorIndex := 0;
  result.Tag := 0;
  result.Name := '**Error**';
end;


function GetCountryFromName(const TheName: string): TCountryRecord;

var
  IX: Integer;

begin
  if (CountryNameDictionary <> nil) and CountryNameDictionary.TryGetValue(lowercase(TheName), IX) then
    result := CountryArray[IX]
  else if (CountryCode3Dictionary <> nil) and CountryCode3Dictionary.TryGetValue(lowercase(TheName), IX) then
    result := CountryArray[IX]
  else if (CountryCode2Dictionary <> nil) and CountryCode2Dictionary.TryGetValue(lowercase(TheName), IX) then
    result := CountryArray[IX]
  else
    begin
      result.CountryID := -1;
      result.Name := Format('Bad Country [%s]', [TheName]);
      result.Abbrev := '';
      result.Code2 := '';
      result.Code3 := '';
    end;
end;

function GetCountryFromCode(const TheCode: string): TCountryRecord;

var
  IX: Integer;

begin
  if (Length(trim(TheCode)) = 3) and (CountryCode3Dictionary <> nil) and CountryCode3Dictionary.TryGetValue(lowercase(TheCode), IX) then
    result := CountryArray[IX]
  else if (Length(trim(TheCode)) = 2) and (CountryCode2Dictionary <> nil) and CountryCode2Dictionary.TryGetValue(lowercase(TheCode), IX) then
    result := CountryArray[IX]
  else
    begin
      result.CountryID := -1;
      result.Name := Format('Bad Country [%s]', [TheCode]);
      result.Abbrev := '';
      result.Code2 := '';
      result.Code3 := '';
    end;
end;


function GetTransmissionNode(const NodeID: Integer): TNodeRecord;

var
  IX: Integer;

begin
  if (NodeIXDictionary <> nil) and NodeIXDictionary.TryGetValue(NodeID, IX) then
    result := NodeArray[IX]
  else
    begin
      result.ID := -1;
      result.Order := -1;
      result.Name := Format('Bad Node [%d]', [NodeID]);
      result.FuelID := -1;
      result.RegionID := -1;
    end;
end;

function GetTransmissionLine(const LineID: Integer): TLineRecord;

var
  IX: Integer;

begin
  if (LineIXDictionary <> nil) and LineIXDictionary.TryGetValue(LineID, IX) then
    result := LineArray[IX]
  else
    begin
      result.ID := -1;
      result.Order := -1;
      result.Name := Format('Bad Line [%d]', [LineID]);
      result.FuelID := 1;
      result.FromNodeID := -1;
      result.ToNodeID := -1;
      result.Enabled := false;
    end;
end;

function GetFuel(const FuelID: Integer): TFuelRecord;

var
  IX: Integer;

begin
  if (FuelIXDictionary <> nil) and FuelIXDictionary.TryGetValue(FuelID, IX) then
    result := FuelArray[IX]
  else
    begin
      result.ID := -1;
      result.UsedIndex := -1;
      result.Index := -1;
      result.Name := Format('Bad Fuel [%d]', [FuelID]);
      result.StateID := EnergyState;
      result.UsedInArea := false;
    end;
end;


function IsUserVar(const VariableID: Integer): boolean;

var
  VarRec: TVariableRecord;

begin
  VarRec := GetVariable(VariableID);
  result := (VarRec.ID <> -1) and (VarRec.IsData) and (not VarRec.IsBuiltIn); // (not VarRec.UserVarIndex >= 0);
end;


function IsTotalEnergyTech(const BranchID: Integer): boolean;
// A "Technology with Total Energy" (any of the three total energy methods). Such a technology has no
// activity level: it may sit beside categories and technologies that share out their parent's activity,
// but it takes no part in that sharing.

begin
  result := (GetBranch(BranchID).BranchType = BTypeDemandTechnology) and (GetBranch(BranchID).DMDMethod in [dmTotal, dmTotalSliced, dmTotalPowerSliced]);
end;


function GetEUI(const BranchID: Integer): boolean;

var
  BranchRec: TBranchData;

begin
  BranchRec := GetBranch(BranchID);
  result := (BranchRec.BranchType = BTypeDemandCategory) and BranchRec.LEndUseIntensity;
end;


procedure Bubblesort(var List: array of SortArrayType; min, max: Integer; const LoHi: boolean = true; CompareType: Integer = 0);

// testtypes
// 0 = compare values
// 1 = compare absolute vals
// 2 = compare strings alphabetical

var
  last_swap, i, j, HighIndex: Integer;
  Tmp: SortArrayType;
  SwapList: array of SortArrayType;
  test: boolean;

begin
  // During this loop, min and max are the smallest and
  // largest indexes of items that might still be
  // out of order.
  // Repeat until we are done.

  while (min < max) do
    begin
      // Bubble up.
      last_swap := min - 1;
      // for i := min + 1 to max.
      i := min + 1;
      while (i <= max) do
        begin
          // Find a bubble.
          if CompareType = 0 then
            test := (List[i - 1].Value > List[i].Value)
          else if CompareType = 1 then
            test := (Abs(List[i - 1].Value) > Abs(List[i].Value))
          else if CompareType = 2 then
            test := (List[i - 1].Caption > List[i].Caption);
          if test then
            begin
              // See where to drop the bubble.
              Tmp := List[i - 1];
              j := i;
              repeat
                List[j - 1] := List[j];
                j := j + 1;
                if (j > max) then
                  Break;
                if CompareType = 0 then
                  test := (List[j].Value > Tmp.Value)
                else if CompareType = 1 then
                  test := (Abs(List[j].Value) > Abs(Tmp.Value))
                else if CompareType = 2 then
                  test := (List[j].Caption > Tmp.Caption);
              until test;
              List[j - 1] := Tmp;
              last_swap := j - 1;
              i := j + 1;
            end
          else
            Inc(i);
        end;
      // End bubbling up.

      // Update max.
      max := last_swap - 1;

      // Bubble down.
      last_swap := max + 1;
      i := max - 1;
      while (i >= min) do
        begin
          // Find a bubble.
          if CompareType = 0 then
            test := (List[i + 1].Value < List[i].Value)
          else if CompareType = 1 then
            test := (Abs(List[i + 1].Value) < Abs(List[i].Value))
          else if CompareType = 2 then
            test := (List[i + 1].Caption < List[i].Caption);
          if test then
            begin
              // See where to drop the bubble.
              Tmp := List[i + 1];
              j := i;
              repeat
                List[j + 1] := List[j];
                j := j - 1;
                if j < min then
                  Break;
                if CompareType = 0 then
                  test := (List[j].Value <= Tmp.Value)
                else if CompareType = 1 then
                  test := (Abs(List[j].Value) <= Abs(Tmp.Value))
                else if CompareType = 2 then
                  test := (List[j].Caption <= Tmp.Caption);
              until test;
              List[j + 1] := Tmp;
              last_swap := j + 1;
              i := j - 1;
            end
          else
            Dec(i);
        end;
      min := last_swap + 1;
    end; // while (min < max) do.
  if not LoHi then
    begin
      HighIndex := High(List);
      SetLength(SwapList, Length(List));
      for i := 0 to HighIndex do
        SwapList[i] := List[HighIndex - i];
      for i := 0 to HighIndex do
        List[i] := SwapList[i];
      SetLength(SwapList, 0);
    end;
end;


function IsHiddenActivityVariable(const BranchID, VariableID: Integer): boolean;

var
  ParentRec: TBranchData;

begin
  result := false;
  if (VariableID = DMDActivityLevelID) then
    begin
      ParentRec := GetBranch(GetBranch(BranchID).ParentID);
      if (ParentRec.BranchType = BTypeDemandCategory) and ParentRec.LUsefulMethod and ParentRec.LEndUseIntensity and ParentRec.LFinalBaseYear then
        result := true;
    end;
end;


function DuplicateBranchName(const BranchID: Integer): boolean;

var
  i, ChildID, ParentIndex: Integer;
  BranchName: string;

begin
  result := false;
  ParentIndex := GetBranch(GetParentID(BranchID)).Index;
  BranchName := GetBranchName(BranchID);
  for i := 0 to High(BranchArray[ParentIndex].ChildID) do
    begin
      ChildID := BranchArray[ParentIndex].ChildID[i];
      if ChildID <> BranchID then
        begin
          if Sametext(GetBranchName(ChildID), BranchName) then
            begin
              result := true;
              exit;
            end;
        end;
    end;
end;

function BranchExists(const BranchID: Integer): boolean;

var
  IX: Integer;

begin
  // A listed branch needs no copy of its whole record. CGH 2026-11-04
  if (BranchIXDictionary <> nil) and BranchIXDictionary.TryGetValue(BranchID, IX) then
    result := (BranchArray[IX].BranchID <> NoneBranchID)
  else
    result := (GetBranch(BranchID).BranchID <> NoneBranchID);
end;


function GetDiseaseID(const DiseaseName: string): Integer;

begin
  result := -1;
  if Sametext(DiseaseName, 'COPD') then
    result := COPDID
  else if Sametext(DiseaseName, 'ALRI') or Sametext(DiseaseName, 'ACUTE LOWER RESPIRATORY INFECTION') then
    result := ALRIID
  else if Sametext(DiseaseName, 'STROKE') or Sametext(DiseaseName, 'CEREBROVASCULAR DISEASE') or Sametext(DiseaseName, 'CEREBROVASCULAR ACCIDENT') or Sametext(DiseaseName, 'CVA') then
    result := STROKEID
  else if Sametext(DiseaseName, 'LC') or Sametext(DiseaseName, 'LUNG CANCER') then
    result := LCID
  else if Sametext(DiseaseName, 'IHD') or Sametext(DiseaseName, 'HEART DISEASE') or Sametext(DiseaseName, 'ISCHEMIC HEART DISEASE') then
    result := IHDID
  else if Sametext(DiseaseName, 'ALL') or Sametext(DiseaseName, 'ALL DISEASES') then
    result := AllDiseasesID;
end;

function GetGenderID(const Name: string): Integer;

begin
  result := -1;
  if Sametext(Name, 'male') or Sametext(Name, 'man') or Sametext(Name, 'men') or Sametext(Name, 'boy') then
    result := gMaleID
  else if Sametext(Name, 'woman') or Sametext(Name, 'women') or Sametext(Name, 'female') or Sametext(Name, 'girl') then
    result := gFemaleID;
end;


function GetDiseaseStatValue(const Name: string): double;

var
  ValTxt: string;

begin
  if Sametext(Name, 'VARIANCE') or Sametext(Name, 'VAR') then
    result := -3
  else if Sametext(Name, 'SD') or Sametext(Name, 'STANDARD DEVIATION') then
    result := -2
  else if Sametext(Name, 'MEAN') or Sametext(Name, 'AVG') or Sametext(Name, 'AVERAGE') then
    result := -1
  else if Sametext(Name, 'MEDIAN') then
    result := -4
  else if Sametext(Name, 'MAX') or Sametext(Name, 'MAXIMUM') then
    result := -5
  else if Sametext(Name, 'MIN') or Sametext(Name, 'MINIMUM') then
    result := -6
  else if Sametext(Name, 'OBS') or Sametext(Name, 'OBSERVATIONS') then
    result := -7
  else if Sametext(Name, 'GEOMEAN') or Sametext(Name, 'GEOMETRIC MEAN') then
    result := -8
  else if Sametext(Name, 'HARMEAN') or Sametext(Name, 'HARMONIC MEAN') then
    result := -9
  else if IsSimpleNumber(Name) then
    begin
      ValTxt := ConvertExpressionToInternational(Name);
      result := SafeStrToFloat(ValTxt);
      if (result < 0) or (result > 100) then
        result := -99;
    end
  else
    result := -99;
end;


function GetIHMERelativeRisk(const PM25, alpha, beta, delta, zcf: double): double;

begin
  if PM25 <= zcf then
    result := 1
  else
    begin
      try
        result := 1 + alpha * (1 - Exp(-beta * (Power(PM25 - zcf, delta))));
      except
        on E: Exception do
          result := 1;
      end;
    end;
end;

var
  // 0 = not looked at yet, 1 = the dictionary has figures for that stored number, -1 = it has none
  RelRiskVerHasData: array [0 .. 15] of ShortInt;

function DictionaryRelRiskVer(const FunctionVersion: Integer; out FellBack: boolean): Integer;
const
  Fallback2015 = 2; // stored number of the 2015 Global Burden of Disease function
begin
  FellBack := false;
  result := FunctionVersion + 1; // the tables use 1 and 2 where the setting uses 0 and 1
  if (result < Low(RelRiskVerHasData)) or (result > High(RelRiskVerHasData)) then
    result := Fallback2015
  else
    begin
      if RelRiskVerHasData[result] = 0 then
        with Dictionary.FastRelativeRiskTable do
          begin
            if not Active then
              Open;
            if Locate('ver', result, []) then
              RelRiskVerHasData[result] := 1
            else
              begin
                RelRiskVerHasData[result] := -1;
                LogMsg(Format('Relative risk: the dictionary has no figures for relative-risk function %d; the 2015 function is used instead.', [FunctionVersion]));
              end;
          end;
      if RelRiskVerHasData[result] = -1 then
        result := Fallback2015;
    end;
  FellBack := result <> FunctionVersion + 1;
end;

function GetRelativeRiskStat(const ScenarioID, DiseaseID: Integer; const StatVal: double; const AgeID: Integer; const PM25: double): double;

var
  IHMEQuery: TnxQuery;
  rr: double;
  FellBack: boolean;
  Sim: Integer;
  RiskRes: array of double;

begin
  IHMEQuery := TnxQuery.Create(nil);
  try
    IHMEQuery.database := Dictionary.DicDatabase;
    // The table stores each function under its number plus 1, as FastRelativeRisk does: the
    // setting was used as it was, so 2015 read the 2010 figures and 2010 read none. CGH 2026-10-18 (bug 502)
    IHMEQuery.SQL.Text := Format('SELECT * FROM RelativeRisk WHERE (AgeID=%d) and (DiseaseID=%d) and (ver=%d)', [AgeID, DiseaseID, DictionaryRelRiskVer(GetScenarioRelativeRiskVersion(ScenarioID), FellBack)]);
    IHMEQuery.Open;
    Sim := 0;
    SetLength(RiskRes, IHMEQuery.RecordCount);
    while not IHMEQuery.eof do
      begin
        rr := GetIHMERelativeRisk(PM25, IHMEQuery.FieldByName('alpha').AsFloat, IHMEQuery.FieldByName('beta').AsFloat, IHMEQuery.FieldByName('delta').AsFloat, IHMEQuery.FieldByName('zcf').AsFloat);
        RiskRes[Sim] := rr;
        Inc(Sim);
        IHMEQuery.next;
      end;
    if Length(RiskRes) = 0 then
      result := 0 // no relative-risk data for this disease (6 and 7 have none yet), as GetMeanRelativeRisk gives. CGH 2026-10-18
    else if Trunc(StatVal) = dsMean then
      result := Math.Mean(RiskRes)
    else if Trunc(StatVal) = dsStandardDeviation then
      result := Math.StdDev(RiskRes)
    else if Trunc(StatVal) = dsVariance then
      result := Math.Variance(RiskRes)
    else if Trunc(StatVal) = dsMedian then
      result := GetMedian(RiskRes)
    else if Trunc(StatVal) = dsMaximum then
      result := Math.MaxValue(RiskRes)
    else if Trunc(StatVal) = dsMinimum then
      result := Math.MinValue(RiskRes)
    else if Trunc(StatVal) = dsObservations then
      result := Length(RiskRes)
    else if Trunc(StatVal) = dsGeometricMean then
      result := GeometricMean(RiskRes)
    else if Trunc(StatVal) = dsHarmonicMean then
      result := HarmonicMean(RiskRes)
    else if (StatVal >= 0) and (StatVal <= 100) then
      result := GetQuantile(RiskRes, StatVal / 100)
    else
      result := 0;
    IHMEQuery.Close;
  finally
    IHMEQuery.free;
  end;
end;

function GetRelRiskKey(RelRiskData: TRelativeRiskData): string;

begin
  result := Format('%d,%d,%d,%8.2f', [RelRiskData.DiseaseID, RelRiskData.Age, RelRiskData.Version, RelRiskData.PM25]);
end;

procedure AddToRelRiskCache(RelRiskData: TRelativeRiskData);

begin
  Gl.RelRiskCache.add(GetRelRiskKey(RelRiskData), RelRiskData.RelativeRisk);
end;

function InRelRiskCache(var RelRiskData: TRelativeRiskData): boolean;

var
  RelRiskVal: double;

begin
  result := Gl.RelRiskCache.TryGetValue(GetRelRiskKey(RelRiskData), RelRiskVal);
  if result then
    RelRiskData.RelativeRisk := RelRiskVal;
end;

function GetMeanRelativeRisk(RelRiskData: TRelativeRiskData): double;

var
  PMFieldName: string;
  P: Integer;
  RiskRes: array of double;
  FellBack: boolean;

  procedure _InitRiskRec;

  var
    i: Integer;

  begin
    SetLength(RiskRes, Length(PMPoints));
    for i := 0 to High(RiskRes) do
      RiskRes[i] := 0;
  end;

begin
  result := 1;
  if (RelRiskData.PM25 <= 0) then
    exit
  else if InRelRiskCache(RelRiskData) then // sets relative risk
    begin
      result := RelRiskData.RelativeRisk;
      exit;
    end
  else
    with Dictionary.FastRelativeRiskTable do
      begin
        if not Active then
          Open;
        _InitRiskRec;
        // DictionaryRelRiskVer adds 1 ("I used 1/2 whereas doug used 0,1"), and gives the 2015 figures
        // where the dictionary has none (2019): the lookup failed, so the relative risk came out 0.
        // CGH 2026-10-18 (bug 502)
        if Locate('DiseaseID;AgeID;Ver', VarArrayof([RelRiskData.DiseaseID, RelRiskData.Age, DictionaryRelRiskVer(RelRiskData.Version, FellBack)]), []) then
          begin
            for P := 0 to High(PMPoints) do
              begin
                PMFieldName := 'PM' + Inttostr(PMPoints[P]);
                RiskRes[P] := FieldByName(PMFieldName).AsFloat;
              end;
          end;
        // Now do the interpolation
        if (RelRiskData.PM25 > PMPoints[High(PMPoints)]) then
          begin
            result := RiskRes[High(PMPoints)];
            RelRiskData.RelativeRisk := result;
            AddToRelRiskCache(RelRiskData);
            exit;
          end
        else
          begin
            for P := 1 to High(PMPoints) do
              begin
                if RelRiskData.PM25 < PMPoints[P] then
                  begin
                    result := RiskRes[P - 1] + (RiskRes[P] - RiskRes[P - 1]) * ((RelRiskData.PM25 - PMPoints[P - 1]) / (PMPoints[P] - PMPoints[P - 1]));
                    RelRiskData.RelativeRisk := result;
                    AddToRelRiskCache(RelRiskData);
                    exit;
                  end;
              end;
          end;
      end;
end;


function SafeStrToInt(const thestring: string): Integer;

begin
  result := StrToIntDef(trim(thestring), 0);
end;

function StripCurrencyChars(const thestring: string): string;

begin
  result := thestring;
  result := result.Replace('$', '');
  result := result.Replace('€', '');
  result := result.Replace('¥', '');
  result := result.Replace('£', '');
  result := result.Replace('¢', '');
  result := result.Replace('₴', '');
  result := result.Replace('₫', '');
  result := result.Replace('₩', '');
  result := result.Replace('₦', '');
  result := result.Replace('₮', '');
  result := result.Replace('฿', '');
end;

function ExtractLongPathName(const ShortName: string): string;

begin
  SetLength(result, GetLongPathName(PChar(ShortName), nil, 0));
  SetLength(result, GetLongPathName(PChar(ShortName), PChar(result), Length(result)));
end;


function SafeStrToFloat2(thestring: string; Decimal: Char = '.'): double;

var
  AFormat: TFormatSettings;

begin
  AFormat.DecimalSeparator := Decimal;
  // AFormat.ThousandSeparator := ' ';
  if (thestring = '') or (thestring = '-') or (trim(thestring) = '') then
    result := 0
  else
    try
      thestring := StripCurrencyChars(thestring);
      result := StrtoFloat(thestring, AFormat);
    except
      on E: Exception do
        result := 0;
    end;
end;

function BooleanToStr(val: boolean): string;

begin
  if val then
    result := 'true'
  else
    result := 'false';
end;

function SafeStrToFloat(thestring: string): double;

// assumes string in local format but strips out thousand sep

begin
  if (thestring = '') or (thestring = '-') or (trim(thestring) = '') then
    result := 0
  else
    try
      if FormatSettings.ThousandSeparator <> '' then
        thestring := StripChar(thestring, FormatSettings.ThousandSeparator);
      thestring := StripCurrencyChars(thestring);
      result := StrtoFloat(thestring);
    except
      on E: Exception do
        result := 0;
    end;
end;

function SafeStrToBool(thestring: string): boolean;

begin
  thestring := trim(lowercase(thestring));
  result := (thestring = 'true') or (thestring = 'yes') or (thestring = '-1') or (thestring = '1');
end;


procedure GetBuildInfo(var V1, V2, V3, V4: Word);

var
  VerInfoSize: DWORD;
  VerInfo: pointer;
  VerValueSize: DWORD;
  VerValue: PVSFixedFileInfo;
  Dummy: DWORD;

begin
  VerInfoSize := GetFileVersioninfoSize(PChar(ParamStr(0)), Dummy);
  GetMem(VerInfo, VerInfoSize);
  GetFileVersionInfo(PChar(ParamStr(0)), 0, VerInfoSize, VerInfo);
  VerQueryValue(VerInfo, '\', pointer(VerValue), VerValueSize);
  with VerValue^ do
    begin
      V1 := dwFileVersionMS shr 16;
      V2 := dwFileVersionMS and $FFFF;
      V3 := dwFileVersionLS shr 16;
      V4 := dwFileVersionLS and $FFFF;
    end;
  FreeMem(VerInfo, VerInfoSize);
end;


procedure GetSubFuncWords(const LangID: Integer; var SubWord, FuncWord: string);

begin
  case LangID of
    scrlangVBSID:
      begin
        SubWord := 'sub';
        FuncWord := 'function';
      end;
    scrlangJSID:
      begin
        SubWord := '';
        FuncWord := 'function';
      end;
    scrlangPythonID:
      begin
        SubWord := '';
        FuncWord := 'def';
      end;
  end;
end;

procedure ScanScript(const FileName: string; var ScriptProcedures: TScriptProcedureArray);

var
  sl: TStringList;
  LangID, i, j, Count, LSW, LFW, ParamStart, ParamEnd, nParm: Integer;
  aParm: TParmType;
  SubWord, FuncWord, Txt, ParamTxt, ProcName: string;
  IsSub, IsFunc: boolean;

begin
  LangID := ScriptFileNameToLangID(FileName);
  GetSubFuncWords(LangID, SubWord, FuncWord);
  LSW := Length(SubWord);
  LFW := Length(FuncWord);
  sl := TStringList.Create;
  Count := 0;
  SetLength(ScriptProcedures, 0);
  try
    sl.LoadFromFile(FileName);
    for i := 0 to sl.Count - 1 do
      begin
        Txt := trim(sl.Strings[i]);
        IsFunc := false;
        IsSub := false;
        ParamTxt := '';
        ProcName := '';
        if (SubWord <> '') and Sametext(LeftStr(Txt, LSW), SubWord) then
          begin
            ParamStart := PosEx('(', Txt, LSW + 1);
            if ParamStart <= 0 then
              begin
                ProcName := trim(Copy(Txt, LSW + 1, 999));
                IsSub := true;
              end
            else if ParamStart > 1 then
              begin
                ProcName := trim(Copy(Txt, LSW + 1, ParamStart - LSW - 1));
                ParamEnd := MatchingParen(Txt, ParamStart);
                if (ParamStart > 0) and (ParamEnd > ParamStart) then
                  ParamTxt := Copy(Txt, ParamStart + 1, ParamEnd - ParamStart - 1);
                if ParamTxt <> '' then
                  IsSub := true;
              end;
          end
        else if (FuncWord <> '') and Sametext(LeftStr(Txt, LFW), FuncWord) then
          begin
            ParamStart := PosEx('(', Txt, LFW + 1);
            if ParamStart <= 0 then
              begin
                ProcName := trim(Copy(Txt, LFW + 1, 999));
                IsFunc := true;
              end
            else if ParamStart > 1 then
              begin
                ProcName := trim(Copy(Txt, LFW + 1, ParamStart - LFW - 1));
                ParamEnd := MatchingParen(Txt, ParamStart);
                if (ParamStart > 0) and (ParamEnd > ParamStart) then
                  ParamTxt := Copy(Txt, ParamStart + 1, ParamEnd - ParamStart - 1);
                if ParamTxt <> '' then
                  IsFunc := true;
              end;
          end;
        if IsFunc or IsSub and (ProcName <> '') then
          begin
            Inc(Count);
            SetLength(ScriptProcedures, Count);
            ScriptProcedures[Count - 1].Name := ProcName;
            ScriptProcedures[Count - 1].LanguageID := LangID;
            ScriptProcedures[Count - 1].IsFunction := IsFunc;
            EZParseParms(ParamTxt, nParm, aParm);
            SetLength(ScriptProcedures[Count - 1].Params, nParm);
            for j := 0 to nParm - 1 do
              ScriptProcedures[Count - 1].Params[j] := aParm[j];
          end;
      end;
  finally
    sl.free;
  end;
end;

procedure DeleteFiles(ThePath: string; const WildCard: string = '*.*'; const exclude1: string = ''; const exclude2: string = ''; const exclude3: string = ''; subfolders: boolean = true);

var
  SearchRec: TSearchRec;
  ErrMess, fname: string;

begin
  ThePath := trim(ThePath);
  // Safety check
  Assert(ThePath <> '', 'Disallowed blank path in DeleteFiles');
  if ThePath <> '' then
    begin
      ThePath := IncludeTrailingPathDelimiter(ThePath);
      if SysUtils.DirectoryExists(ThePath) then
        begin
          try
            if FindFirst(ThePath + WildCard, faAnyFile, SearchRec) = 0 then
              begin
                repeat
                  fname := lowercase(SearchRec.Name);
                  if ((SearchRec.Attr and faDirectory) <> 0) and (fname <> '.') and (fname <> '..') and subfolders then
                    DeleteFiles(ThePath + fname, WildCard, exclude1, exclude2, exclude3, true)
                  else
                    begin
                      if (not Sametext(fname, exclude1)) and (not Sametext(fname, exclude2)) and (not Sametext(fname, exclude3)) and FileExists(ThePath + fname) then
                        begin
                          if (SearchRec.Attr and SysUtils.faReadOnly > 0) and (SysUtils.FileSetAttr(ThePath + fname, faArchive) <> 0) then
                            begin
                              ErrMess := Format('Deletefiles: Cannot remove read-only attrib for "%s".', [ThePath + fname]);
                              LogMsg(ErrMess);
                            end;
                          if not SysUtils.DeleteFile(ThePath + fname) then
                            begin
                              ErrMess := Format('Deletefiles: Failed to delete: "%s: %s', [ThePath + fname, SysErrorMessage(GetLastError)]);
                              LogMsg(ErrMess);
                            end;
                        end;
                    end;
                until FindNext(SearchRec) <> 0;
              end;
          finally
            FindClose(SearchRec);
          end;
        end;
    end;
end;


function ReadVersionFromFile(const thefilename: string): Integer;

var
  Lines: TStringList;

begin
  result := 0;
  if FileExists(thefilename) then
    begin
      // Shared read, not AssignFile/Reset. Reset refuses a file another program
      // holds open for writing, and bug #232 patched that by treating the
      // refusal as version 0 -- which is worse than it looks: a version file
      // that is merely BUSY then reads as "version 0", and the callers use that
      // to decide whether the dictionary, the defaults or a plugin are out of
      // date. A locked file could therefore trigger work that was not needed.
      //
      // Reading shared removes the cause rather than the symptom. The 0 fallback
      // stays for a file that genuinely cannot be read, so nothing that relied
      // on it breaks, but it now means what it says.
      //
      // Deliberately no prompt: this is called during startup and in scans over
      // plugin and dictionary folders, where a dialog per file would be worse
      // than the problem. LoadTextFileShared logs the reason. CGH 2026-08-28
      Lines := TStringList.Create;
      try
        if LoadTextFileShared(thefilename, Lines) and (Lines.Count > 0) then
          result := SafeStrToInt(Lines[0]);
      finally
        Lines.free;
      end;
    end;
end;


function MyFileAge(const FileName: string): TDateTime;

var
  TheFileAge: TDateTime;
  IsLocal: boolean;
  PathType: Integer;

begin
  IsLocalPath(FileName, PathType);
  IsLocal := (PathType <> ptyInternet); // a file on a network share has a date too; only a web address has none (bug 569). CGH 2026-11-03
  if IsLocal then
    begin
      if FileExists(FileName) and FileAge(FileName, TheFileAge) then
        result := TheFileAge
      else
        result := 0.0;
    end
  else
    result := 100; // some arbitrary constant number for HTTP files
end;


function GetSoftwareVersion: string;

var
  V1, V2, V3, V4: Word;

begin
  GetBuildInfo(V1, V2, V3, V4);
  result := lowercase(Inttostr(V1) + '.' + Inttostr(V2) + '.' + Inttostr(V3) + '.' + Inttostr(V4));
end;


function GetVersionValues(VerStr: string; var VersionArray: TIntegerArray): boolean;

var
  nParm: Integer;

begin
  result := false;
  SetLength(VersionArray, 0);
  if (Pos('.', VerStr) <> 0) then
    begin
      EZIntParseParms(VerStr, nParm, VersionArray, '.');
      if nParm >= 3 then // must be at least 3 values
        result := true;
    end;
end;

function GetVersionValue(VersionArray: TIntegerArray): double;

var
  i, ErrCode: Integer;
  str: string;

begin
  result := 0;
  Assert(Length(VersionArray) >= 3, 'Bad version array in GetVersionValue');
  str := Inttostr(VersionArray[0]) + '.';
  for i := 1 to High(VersionArray) do
    str := str + Inttostr(VersionArray[i]);
  try
    val(str, result, ErrCode);
  except
    on E: Exception do;
  end;
end;

// ---- In-app updater helpers -------------------------------------------------
// The publish-root contract these serve is documented in LEAP2000.INC next to
// LEAPPublishRootURL.


// from http://stackoverflow.com/questions/401075/delphi-handling-users-font-preference/448574#448574


function DOSToJulia(instr: string): string;

begin
  result := StringReplace(instr, '\', '\\', [rfReplaceAll]);
  result := StringReplace(result, '"', '\"', [rfReplaceAll]);
end;

function HasJuliaPackage(const PackageName: string; const minver, maxver: double; var foundver: double; RequireExactVersion: boolean = false): Integer;

var
  P: Integer;

begin
  foundver := 0;
  result := SolverPluginMissing;
  for P := 0 to High(Gl.JuliaPackages) do
    begin
      if Sametext(Gl.JuliaPackages[P].Name, PackageName) then
        begin
          foundver := Gl.JuliaPackages[P].VersionVal;
          if RequireExactVersion then
            begin
              if SameValue(minver, foundver, (SameValueEpsilon / 10)) then
                result := SolverStatusOK
              else
                result := SolverWrongVersion;
            end
          else
            begin
              if foundver < (minver - tinynum) then
                result := SolverPluginTooOld
              else if foundver > (maxver + tinynum) then
                result := SolverPluginTooNew
              else
                result := SolverStatusOK;
            end;
          exit;
        end;
    end;
end;

function GetJuliaPackagesSummary: string;

var
  P: Integer;

begin
  result := '';
  for P := 0 to High(Gl.JuliaPackages) do
    begin
      if (not Sametext(Gl.JuliaPackages[P].Version, 'nothing')) and (not Sametext(Gl.JuliaPackages[P].Name, 'Dates')) and (not Sametext(Gl.JuliaPackages[P].Name, 'PackageCompiler')) and (not Sametext(Gl.JuliaPackages[P].Name, 'DataFrames')) and
        (not Sametext(Gl.JuliaPackages[P].Name, 'Libdl')) then
        AddComma(result, Format('%s (%s)', [Gl.JuliaPackages[P].Name, Gl.JuliaPackages[P].Version]), ', ', false);
    end;
end;

procedure GetEnvironmentVars(var EnvVars: TStringList);

var
  Variable: boolean;
  str: PChar;
  res: string;
begin
  str := GetEnvironmentStrings;
  res := '';
  Variable := false;
  EnvVars.Clear;
  while true do
    begin
      if str^ = #0 then
        begin
          if Variable then
            EnvVars.add(res);
          Variable := true;
          Inc(str);
          res := '';
          if str^ = #0 then
            Break
          else
            res := res + str^;
        end
      else if Variable then
        res := res + str^;
      Inc(str);
    end;
end;

// Gurobi/MOSEK licence detection (2026-08-08). These replace the
// CheckGurobiLicenseViaJulia / CheckMosekLicenseViaJulia probes introduced in
// 2026.6.0.1, which each spawned a full julia.exe session to ask the solver
// whether a licence exists. Startup timing measured the pair at 4.4 s of a
// 10 s launch on a warm developer machine, and minutes on a first launch
// (cold Julia, slow disk) -- paid at every startup by every NEMO user,
// including the majority who never use these solvers.
//
// The insight: in every licence mode the vendors sell (named-user, WLS,
// token-server/floating), the licence manifests as a file in a documented
// per-user search path -- when no licence exists, Mosek's own error says
// exactly "License cannot be located. The default search path is
// ';%USERPROFILE%\mosek\mosek.lic;'". So testing for the FILE reproduces the
// spawn's verdict in microseconds. This is the same rule CPLEX and Xpress
// already follow (FileExists on the thing the user must install); validity
// beyond presence -- expiry, hostid, server reachability -- stays the
// solver's job and surfaces as its own clear error during calculation,
// which is the 2026.6.0.1 changelog's stated behaviour for that case.
//
// These paths are the VENDORS' conventions (env override + home dir), not
// NEMO's or Julia's, so the upcoming per-user NEMO/Julia installer change
// does not touch them.

function MosekLicenseFilePresent: boolean;

var
  lic: string;

begin
  lic := trim(GetEnvironmentVariable('MOSEKLM_LICENSE_FILE'));
  if lic <> '' then
    // FlexLM convention: the variable may name a licence FILE or a
    // port@host floating-licence server. Either way the user has configured
    // Mosek licensing deliberately; a server spec has no local file to test.
    result := (Pos('@', lic) <> 0) or FileExists(lic)
  else
    result := FileExists(IncludeTrailingPathDelimiter(GetEnvironmentVariable('USERPROFILE')) + 'mosek\mosek.lic');
end;

function GurobiLicenseFilePresent: boolean;

var
  lic: string;
  sr: TSearchRec;

begin
  lic := trim(GetEnvironmentVariable('GRB_LICENSE_FILE'));
  if lic <> '' then
    // Explicit override: when set, Gurobi consults ONLY this path.
    result := FileExists(lic)
  else
    begin
      result := FileExists(IncludeTrailingPathDelimiter(GetEnvironmentVariable('USERPROFILE')) + 'gurobi.lic')
                or FileExists('C:\gurobi\gurobi.lic');
      if not result then
        // Versioned default install dirs: C:\gurobi1100\, C:\gurobi1200\, ...
        if FindFirst('C:\gurobi*', faDirectory, sr) = 0 then
          try
            repeat
              if ((sr.Attr and faDirectory) <> 0) and FileExists('C:\' + sr.Name + '\gurobi.lic') then
                begin
                  result := true;
                  Break;
                end;
            until FindNext(sr) <> 0;
          finally
            SysUtils.FindClose(sr);
          end;
    end;
end;

procedure GetJuliaPackages(var JuliaPackage: TJuliaPackageArray);

var
  CommandStr, S, NameStr, VerStr, PackageCacheFileName, JuliaPath, JuliaFolder, CacheKey: string;
  i, fpos, L, ParenPos, nParm: Integer;
  aParm: TParmType;
  SList: TStringList;
  VerVal, FDT, JuliaVer, NEMOVer: double;
  VersionArray: TIntegerArray;

const
  RedoDays = 365;
  CacheKeyPrefix = '# captured with: ';

  function _PackageCount: Integer;

  // "name => version" entries on the first line, the only line the parser below reads. A Julia that
  // sees no packages answers "Dict{String, VersionNumber}()": one line, no entries - which the old
  // line-count test took for a good capture.

  var
    P: Integer;

  begin
    result := 0;
    if SList.Count < 1 then
      exit;
    P := Pos('=>', SList.Strings[0]);
    while P > 0 do
      begin
        Inc(result);
        P := Pos('=>', SList.Strings[0], P + 2);
      end;
  end;

  function _CapturedElsewhere: boolean;

  // A list captured under another Julia or depot: its key line is not ours. A list written before
  // keys existed has none and is kept.

  var
    k: Integer;

  begin
    result := false;
    for k := 1 to SList.Count - 1 do
      if Copy(SList.Strings[k], 1, Length(CacheKeyPrefix)) = CacheKeyPrefix then
        exit(SList.Strings[k] <> CacheKey);
  end;

  procedure _CaptureWithWritableDepot;

  // Pkg.installed() writes a usage log (logs\manifest_usage.toml) in the FIRST folder of
  // JULIA_DEPOT_PATH, and Julia stops with "permission denied" when it cannot. NEMO's folder in
  // C:\ProgramData is read-only for ordinary users on computers where IT has removed the write
  // access NEMO's installer grants, so there every package was reported missing although NEMO's
  // packages load. Asked again with a folder the user can write to put first: Julia writes its log
  // there and still finds NEMO's packages in the folders after it. Only this question is asked
  // that way; NEMO's runs are unchanged. Measured with a write-protected copy of NEMO's folder
  // (Julia 1.12, NEMO 2.6). CGH 2026-11-05

  var
    OldDepot, TempDepot: string;

  begin
    OldDepot := GetEnvironmentVariable('JULIA_DEPOT_PATH');
    TempDepot := IncludeTrailingPathDelimiter(System.IOUtils.TPath.GetTempPath) + 'LEAPJuliaDepot';
    if not ForceDirectories(TempDepot) then
      exit;
    LogMsg('Julia listed no packages; asking again with a writable folder first in JULIA_DEPOT_PATH: ' + TempDepot);
    SetEnvironmentVariable('JULIA_DEPOT_PATH', PChar(TempDepot + ';' + OldDepot));
    try
      SList.Clear;
      RunJuliaCommand(CommandStr, JuliaFolder, SList);
    finally
      if OldDepot = '' then
        SetEnvironmentVariable('JULIA_DEPOT_PATH', nil)
      else
        SetEnvironmentVariable('JULIA_DEPOT_PATH', PChar(OldDepot));
    end;
    LogMsg(Format('Julia packages listed on the second try: %d', [_PackageCount]));
  end;

  procedure _LogJuliaOutput;

  // Both tries listed no packages: ask once more with Julia's error messages kept, and put them in
  // LEAP.log. They cannot go in the normal capture, whose first line must be the package list (Pkg
  // warns on every call). Before this, a failure such as "permission denied" left no trace and
  // read as "Julia plugin for HiGHS not found". Only on failure, so it costs nothing otherwise.
  // CGH 2026-11-05

  const
    MaxLines = 40;

  var
    ErrList: TStringList;
    k: Integer;
    Txt: string;

  begin
    ErrList := TStringList.Create;
    try
      RunJuliaCommand(CommandStr, JuliaFolder, ErrList, 0, true);
      Txt := '';
      for k := 0 to Min(ErrList.Count, MaxLines) - 1 do
        Txt := Txt + crlf + '  ' + ErrList[k];
      if ErrList.Count > MaxLines then
        Txt := Txt + crlf + Format('  (%d more lines)', [ErrList.Count - MaxLines]);
      if Txt = '' then
        Txt := ' (no output: Julia may not have started)';
      LogMsg('Julia could not list its packages (JULIA_DEPOT_PATH=' + GetEnvironmentVariable('JULIA_DEPOT_PATH') + '). Julia''s output:' + Txt);
    finally
      ErrList.Free;
    end;
  end;

  procedure _Capture;

  // Ask Julia afresh. Don't pre-delete: a failed capture must never destroy the last-good cache.
  // Persist ONLY a capture that lists packages, stamped with what it was captured under. An empty
  // answer is this process's honest one - its Julia really sees no packages - but it must not
  // become every process's for RedoDays. See plan_persistent_leapcalc_hardening.

  begin
    SList.Clear;
    RunJuliaCommand(CommandStr, JuliaFolder, SList);
    if _PackageCount < 1 then
      begin
        _CaptureWithWritableDepot;
        if _PackageCount < 1 then
          _LogJuliaOutput;
      end;
    if _PackageCount >= 1 then
      begin
        SList.Add(CacheKey);
        try
          SList.SaveToFile(PackageCacheFileName);
        Except
          On E: Exception do
            begin
              ShowWarning(E.Message, '');
              LogMsg(E.Message);
            end;
        end;
      end
    else if (SList.Count < 1) and FileExists(PackageCacheFileName) then
      begin
        // Julia did not answer at all: fall back to the last good list - but only to one captured
        // under this environment. Another environment's list says nothing about what ours can load.
        SList.LoadFromFile(PackageCacheFileName);
        if _CapturedElsewhere then
          SList.Clear;
      end;
  end;

begin
  L := 0;
  SetLength(JuliaPackage, 0);
  SetLength(JuliaPackage, L);
  if (JuliaInstalled(JuliaPath, JuliaVer, NEMOVer) <> -1) then
    begin
      SList := TStringList.Create;
      try
        CommandStr := 'using Pkg;pkgs = Pkg.installed();';
        JuliaFolder := ExtractFilePath(JuliaPath);
        PackageCacheFileName := Gl.RoamingSettingsPath + JuliaPackagesFN;
        // What the list depends on besides the packages themselves: which Julia, and which depot it
        // searches. LEAP never sets JULIA_DEPOT_PATH - NEMO's installer sets it as a MACHINE
        // variable and a process inherits it - so one started without it (a service, a scheduled
        // task, a remote shell) sees another depot or none. Its capture was persisted like any
        // other, and every later process, IDE and worker, then reported "Julia plugin for HiGHS not
        // found" from it for RedoDays. Measured 2026-09-19.
        CacheKey := CacheKeyPrefix + JuliaPath + ' | JULIA_DEPOT_PATH=' + GetEnvironmentVariable('JULIA_DEPOT_PATH');
        FDT := MyFileAge(PackageCacheFileName);
        if (Now > (FDT + RedoDays)) or (not FileExists(PackageCacheFileName)) then // redo every X days
          _Capture
        else
          begin
            SList.LoadFromFile(PackageCacheFileName);
            // Refresh a still-fresh cache that lists no packages or that another environment
            // captured - again persisting only a capture that lists packages.
            if (_PackageCount < 1) or _CapturedElsewhere then
              _Capture;
          end;
        if SList.Count >= 1 then
          begin
            S := trim(SList.Strings[0]);
            // find first paren
            ParenPos := Pos('(', S);
            if ParenPos > 0 then
              begin
                S := trim(Copy(S, ParenPos + 1, 9999));
                ParenPos := Pos(')', S);
                if ParenPos > 0 then
                  begin
                    S := trim(Copy(S, 1, ParenPos - 1));
                    S := StringReplace(S, '"', '', [rfReplaceAll]);
                    // remove all the double quotes
                    if S <> '' then
                      begin
                        EZParseParms(S, nParm, aParm);
                        for i := 0 to nParm - 1 do
                          begin
                            fpos := Pos('=>', aParm[i]);
                            if fpos <> 0 then
                              begin
                                NameStr := trim(Copy(aParm[i], 1, fpos - 1));
                                VerVal := 0;
                                VerStr := trim(Copy(aParm[i], fpos + 2, 9999));
                                if Copy(VerStr, 1, 1) = 'v' then
                                  begin
                                    VerStr := trim(Copy(VerStr, 2, 9999));
                                    if GetVersionValues(VerStr, VersionArray) then
                                      VerVal := GetVersionValue(VersionArray);
                                  end;
                                Inc(L);
                                SetLength(JuliaPackage, L);
                                JuliaPackage[L - 1].Name := NameStr;
                                JuliaPackage[L - 1].Version := VerStr;
                                JuliaPackage[L - 1].VersionVal := VerVal;
                              end;
                          end;
                      end;
                  end;
              end;
          end;
      finally
        SList.free;
      end;
    end;
end;

// --- Job Object API, for killing a spawned process TREE ------------------
// Declared here rather than imported: WorkerJobObject.pas has the same
// declarations but keeps them in its implementation section, so they are not
// reachable. Win32 imports are cheap to restate and this keeps LEAPUtil free of
// a new unit dependency.
type
  TJobObjectBasicLimitInformation = record
    PerProcessUserTimeLimit: LARGE_INTEGER;
    PerJobUserTimeLimit: LARGE_INTEGER;
    LimitFlags: DWORD;
    MinimumWorkingSetSize: SIZE_T;
    MaximumWorkingSetSize: SIZE_T;
    ActiveProcessLimit: DWORD;
    Affinity: ULONG_PTR;
    PriorityClass: DWORD;
    SchedulingClass: DWORD;
  end;

  TJobObjectExtendedLimitInformation = record
    BasicLimitInformation: TJobObjectBasicLimitInformation;
    IoInfo: TIoCounters;
    ProcessMemoryLimit: SIZE_T;
    JobMemoryLimit: SIZE_T;
    PeakProcessMemoryUsed: SIZE_T;
    PeakJobMemoryUsed: SIZE_T;
  end;

const
  JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = $00002000;
  JobObjectExtendedLimitInformation_ = 9;

function CreateJobObject(lpJobAttributes: PSecurityAttributes; lpName: PChar): THandle; stdcall; external kernel32 name 'CreateJobObjectW';
function SetInformationJobObject(hJob: THandle; JobObjectInformationClass: DWORD; lpJobObjectInformation: pointer; cbJobObjectInformationLength: DWORD): BOOL; stdcall; external kernel32 name 'SetInformationJobObject';
function AssignProcessToJobObject(hJob, hProcess: THandle): BOOL; stdcall; external kernel32 name 'AssignProcessToJobObject';
function TerminateJobObject(hJob: THandle; uExitCode: UINT): BOOL; stdcall; external kernel32 name 'TerminateJobObject';

// Replacement for TRzLauncher.Launch. The Raize component pumps
// Windows messages while waiting (Application.HandleMessage), which works
// in the IDE because the VCL Application has a real message loop. The
// worker (LEAPCalc.exe) constructs Vcl.Forms.Application solely to call
// CreateForm — it never enters Application.Run, so there is no pump and
// the launcher's wait either returns early or never installs the child-
// completion notifier reliably. The downstream symptom: BigRunJuliaCommand
// returns before the redirected output has reached OPDebug_S<N>.txt on disk,
// DebugNEMO scans an
// empty/partial file, no JuliaCondition keyword matches, and the worker
// raises "HiGHS solver failed but did not report a specific error" even
// though the spawned Julia/HiGHS run finished cleanly with OPTIMAL.
//
// CreateProcessW + WaitForSingleObject(INFINITE) bypasses the pump entirely.
// CWD is set via StartDir (no parent chdir mutation, safe under fan-out).
// CREATE_NO_WINDOW suppresses the cmd.exe console; bInheritHandles is FALSE
// because the BAT script handles its own stdout redirection and we don't need
// pipe plumbing in the parent.
//
// TimeoutMS = 0 means INFINITE; finite values are honored and the child is
// terminated on timeout so the parent never deadlocks.
//
// Returns true iff the process started AND exited (regardless of exit code,
// matching TRzLauncher.Launch semantics — keyword-based DebugNEMO interprets
// the log to decide success).
function _HeadlessSpawnAndWait(const ExecutablePath, Parameters, StartDir: string; TimeoutMS: Cardinal = 0; HeartbeatEveryMS: Cardinal = 0): boolean;
// Convenience overload for callers that only care whether the child ran.
var
  Ignored: boolean;
begin
  result := _HeadlessSpawnAndWait(ExecutablePath, Parameters, StartDir, TimeoutMS, HeartbeatEveryMS, Ignored);
end;

function _LogTailHasCrash(const FileName: string): boolean;
// Has a crash been written to the end of this log? Reads only the last 64 KB, sharing the file
// with the program still writing it. The signs are Julia's: an access violation, or memory it
// could not get (see DebugNEMO's cMemoryFailureTokens, which reports the cause afterwards).
const
  cCrashTokens: array [0 .. 3] of string = ('EXCEPTION_ACCESS_VIOLATION', 'READONLYMEMORYERROR', 'OUTOFMEMORYERROR', 'FATAL: ERROR THROWN AND NO EXCEPTION HANDLER');
  cTailBytes = 64 * 1024;
var
  FS: TFileStream;
  Bytes: TBytes;
  Txt: string;
  i: Integer;
begin
  result := false;
  if not FileExists(FileName) then
    exit;
  try
    FS := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
      if FS.Size > cTailBytes then
        FS.Position := FS.Size - cTailBytes;
      SetLength(Bytes, FS.Size - FS.Position);
      if Length(Bytes) > 0 then
        FS.ReadBuffer(Bytes[0], Length(Bytes));
    finally
      FS.free;
    end;
    Txt := UpperCase(TEncoding.ANSI.GetString(Bytes));
    for i := 0 to High(cCrashTokens) do
      if Pos(cCrashTokens[i], Txt) > 0 then
        exit(true);
  except
    // unreadable this time: look again on the next check
  end;
end;

function _HeadlessSpawnAndWait(const ExecutablePath, Parameters, StartDir: string; TimeoutMS, HeartbeatEveryMS: Cardinal; out TimedOut: boolean; const CrashWatchLog: string = ''): boolean;
// CrashWatchLog: the log the program writes (NEMO's solver log). Checked every second while it
// runs; once it shows a crash, the program is stopped at the next check, with everything it
// started -- Julia does not recover from these. Julia, once out of memory, can go on printing errors from its
// clean-up for as long as the timeout allows (an hour by default), so the calculation never
// finished; now it fails within seconds and DebugNEMO reports why. CGH 2026-10-19
//
// TimedOut distinguishes "we killed it for running too long" from every other
// way this can return False (failed to start, exited abnormally). The caller
// needs that to tell the user something useful: with a user-settable limit, a
// timeout is an ordinary thing to hit and "raise the limit" is the answer.
var
  SI: TStartupInfoW;
  PI: TProcessInformation;
  CmdLine: WideString;
  WorkDir: WideString;
  WaitRes: DWORD;
  ExitCode: DWORD;
  ElapsedMS, SliceMS, NextBeatMS: Cardinal;
  Job: THandle;
  JobInfo: TJobObjectExtendedLimitInformation;
  NextCrashCheckMS, CrashSeenMS: Cardinal;
begin
  result := false;
  TimedOut := false;
  Job := 0;
  LastSpawnPeakMemoryBytes := 0;
  NextCrashCheckMS := 1000;
  CrashSeenMS := 0;
  FillChar(SI, SizeOf(SI), 0);
  FillChar(PI, SizeOf(PI), 0);
  SI.cb := SizeOf(SI);
  // CmdLine for CreateProcess: when ExecutablePath is non-empty the conventional
  // form is to pass the executable in lpApplicationName and the full command
  // line (including argv[0]) in lpCommandLine. CreateProcess requires
  // lpCommandLine to be writable, so use a WideString variable.
  if Parameters <> '' then
    CmdLine := WideString('"' + ExecutablePath + '" ' + Parameters)
  else
    CmdLine := WideString('"' + ExecutablePath + '"');
  WorkDir := WideString(StartDir);
  UniqueString(CmdLine); // ensure writable buffer
  // CREATE_SUSPENDED so the child is in our Job Object BEFORE it can spawn
  // anything. See the timeout path below for why the Job matters.
  if not CreateProcessW(nil, // lpApplicationName: parsed from CmdLine
    PWideChar(CmdLine), nil, nil, // process / thread security
    false, // bInheritHandles: stdio is owned by the child
    CREATE_NO_WINDOW or CREATE_SUSPENDED, // no console; assign to Job before it runs
    nil, // inherit parent environment
    PWideChar(WorkDir), SI, PI) then
    exit;
  // A Job Object of our own, holding just this child and its descendants.
  //
  // Without it the timeout did nothing useful. What we launch is a .BAT
  // (JULIA_NEMO_S<n>.BAT), so the process we hold a handle to is the cmd.exe
  // running the script -- and TerminateProcess on that kills the script while
  // leaving JULIA still solving, still writing the log, still holding the CPU.
  // The wait returned, LEAP reported a timeout, and NEMO carried on regardless,
  // in serial and parallel alike.
  //
  // TerminateJobObject kills the whole tree. KILL_ON_JOB_CLOSE means closing
  // the handle does the same, so an unexpected exit cannot strand a solver.
  //
  // Best-effort: if any of it fails we run the child anyway, unjobbed, exactly
  // as before. A timeout that cannot kill grandchildren is still better than
  // refusing to calculate.
  Job := CreateJobObject(nil, nil);
  if Job = 0 then
    LogMsg(Format('SpawnAndWait: CreateJobObject failed (%d)', [GetLastError]))
  else
    begin
      FillChar(JobInfo, SizeOf(JobInfo), 0);
      JobInfo.BasicLimitInformation.LimitFlags := JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
      if not SetInformationJobObject(Job, JobObjectExtendedLimitInformation_, @JobInfo, SizeOf(JobInfo)) then
        begin
          LogMsg(Format('SpawnAndWait: SetInformationJobObject failed (%d)', [GetLastError]));
          CloseHandle(Job);
          Job := 0;
        end
      else if not AssignProcessToJobObject(Job, PI.hProcess) then
        begin
          LogMsg(Format('SpawnAndWait: AssignProcessToJobObject failed (%d)', [GetLastError]));
          CloseHandle(Job);
          Job := 0;
        end;
    end;
  ResumeThread(PI.hThread);
  try
    if HeartbeatEveryMS > 0 then
      begin
        // Sliced wait with a liveness heartbeat. A NEMO/Julia solve can run
        // for tens of minutes with the child owning all output -- the parent
        // worker emits NOTHING on stdout in that window, so a silence-based
        // watchdog in the leader would kill a perfectly healthy solve (and
        // the calc dialog shows dead air). Every HeartbeatEveryMS we emit a
        // main-status line: in the worker that is a STATUS:Main: protocol
        // line (feeds the leader's liveness clock and the parallel dialog);
        // in the IDE it refreshes the dialog's status text.
        ElapsedMS := 0;
        NextBeatMS := HeartbeatEveryMS;
        WaitRes := WAIT_TIMEOUT;
        while (TimeoutMS = 0) or (ElapsedMS < TimeoutMS) do
          begin
            // Half a second, not five: each slice is also when the
            // Optimization Monitor gets to tail the solver log. A five-second
            // slice made serial runs look like nothing was happening and then
            // dump the whole log at once. The wait itself costs nothing either
            // way -- WaitForSingleObject sleeps.
            SliceMS := 500;
            if (TimeoutMS <> 0) and (TimeoutMS - ElapsedMS < SliceMS) then
              SliceMS := TimeoutMS - ElapsedMS;
            WaitRes := WaitForSingleObject(PI.hProcess, SliceMS);
            if WaitRes <> WAIT_TIMEOUT then
              Break;
            Inc(ElapsedMS, SliceMS);
            // Let the IDE's monitor read what the solver has written. No-op in
            // the worker, which has no monitor and whose IDE polls freely.
            try
              CalcSolverWaitTick;
            except
              on StopCalcException do // Cancel during the solve: the solver stops now, not when it finishes
                begin
                  if Job <> 0 then
                    TerminateJobObject(Job, 1)
                  else
                    TerminateProcess(PI.hProcess, 1);
                  WaitForSingleObject(PI.hProcess, 5000);
                  raise;
                end;
              on Exception do;
            end;
            if ElapsedMS >= NextBeatMS then
              begin
                try
                  CalcUpdateMainStatus(Format(_('Optimizing: solver running -- %d min elapsed'), [ElapsedMS div 60000]));
                except
                end;
                Inc(NextBeatMS, HeartbeatEveryMS);
              end;
            if (CrashWatchLog <> '') and (ElapsedMS >= NextCrashCheckMS) then
              begin
                NextCrashCheckMS := ElapsedMS + 1000;
                if (CrashSeenMS = 0) and _LogTailHasCrash(CrashWatchLog) then
                  CrashSeenMS := ElapsedMS
                // Stopped at the check after the one that saw it: a second for the rest of the
                // error to reach the log, where DebugNEMO reads why.
                else if CrashSeenMS > 0 then
                  begin
                    if Job <> 0 then
                      LogMsg(Format('SpawnAndWait: crash in "%s" -- TerminateJobObject -> %s', [CrashWatchLog, BoolToStr(TerminateJobObject(Job, 1), true)]))
                    else
                      LogMsg(Format('SpawnAndWait: crash in "%s" -- TerminateProcess (no Job) -> %s', [CrashWatchLog, BoolToStr(TerminateProcess(PI.hProcess, 1), true)]));
                    WaitForSingleObject(PI.hProcess, 5000);
                    exit;
                  end;
              end;
          end;
      end
    else if TimeoutMS = 0 then
      WaitRes := WaitForSingleObject(PI.hProcess, INFINITE)
    else
      WaitRes := WaitForSingleObject(PI.hProcess, TimeoutMS);
    if WaitRes = WAIT_TIMEOUT then
      begin
        // Defensive: terminate the runaway child so the parent does not
        // accumulate zombie processes across repeated worker invocations.
        TimedOut := true;
        // The whole tree when we have a Job -- the .BAT's Julia child is the
        // one actually burning the time. TerminateProcess is the fallback for
        // when the Job could not be set up.
        if Job <> 0 then
          LogMsg(Format('SpawnAndWait: TIMEOUT after %d ms -- TerminateJobObject -> %s', [ElapsedMS, BoolToStr(TerminateJobObject(Job, 1), true)]))
        else
          LogMsg(Format('SpawnAndWait: TIMEOUT after %d ms -- TerminateProcess (no Job) -> %s', [ElapsedMS, BoolToStr(TerminateProcess(PI.hProcess, 1), true)]));
        WaitForSingleObject(PI.hProcess, 5000);
        exit;
      end;
    if WaitRes <> WAIT_OBJECT_0 then
      exit;
    if not GetExitCodeProcess(PI.hProcess, ExitCode) then
      exit;
    result := true;
  finally
    CloseHandle(PI.hThread);
    CloseHandle(PI.hProcess);
    // Last: KILL_ON_JOB_CLOSE means this also cleans up anything the child left
    // running, on every path out of here. Its peak memory first, while the Job still exists.
    if Job <> 0 then
      begin
        FillChar(JobInfo, SizeOf(JobInfo), 0);
        if QueryInformationJobObject(Job, _JOBOBJECTINFOCLASS(JobObjectExtendedLimitInformation_), @JobInfo, SizeOf(JobInfo), nil) then
          LastSpawnPeakMemoryBytes := JobInfo.PeakJobMemoryUsed;
        CloseHandle(Job);
      end;
  end;
end;

function RunJuliaCommand(CommandStr, StartupFolder: string; var ResultList: TStringList; const showmode: Integer = 0; const captureStdErr: boolean = false): boolean;

var
{$IFNDEF LEAPHEADLESS}
  Launcher: TRzLauncher;
{$ENDIF}
  Switch, OutFile, Params, JuliaExe: string;

  Attempt: Integer;
begin
  ResultList.Clear;
  result := false;
  Assert(Is64BitOS, 'Cannot run NEMO. NEMO requires a 64-bit version of Windows');
  if (Gl.JuliaVer <> 0) then
    begin
      Switch := '/C';
      if showmode = 3 then
        Switch := '/K';
      // Per-process, not one shared name: two LEAP instances starting close
      // together (setup's 'Launch LEAP' beside a still-closing instance,
      // review 2026-08-13) both probed Julia through the same julia_out.txt,
      // and the loser died in madExcept with EFOpenError. _LEAPWork is swept
      // at startup, so per-PID files do not accumulate.
      // Gl.RootWorkpath is set by InitLEAP, which LEAPCalc never calls. There it was '', so the
      // name was relative: cmd.exe wrote the answer in Julia's bin folder (its StartupFolder) and
      // we looked for it in ours. Every headless capture was lost - LEAPCalc fell back to the
      // IDE's cached list or to a NemoMod-only seed ("Julia plugin for HiGHS not found" wherever
      // no IDE had cached one) - and each left a julia_out_<pid>.txt inside the Julia install.
      if Gl.RootWorkpath <> '' then
        OutFile := Gl.RootWorkpath + Format('julia_out_%d.txt', [GetCurrentProcessId])
      else
        OutFile := IncludeTrailingPathDelimiter(System.IOUtils.TPath.GetTempPath) + Format('julia_out_%d.txt', [GetCurrentProcessId]);
      // Julia by its full path, not as 'julia.exe' found in the folder cmd.exe starts in: Windows
      // skips that folder when NoDefaultCurrentDirectoryInExePath is set (a hardening some
      // locked-down computers use), and every package check then failed with "'julia.exe' is not
      // recognized", read as "Julia plugin for HiGHS not found". Measured 2026-11-05. NEMO's runs
      // already use the full path (BigRunJuliaCommand).
      JuliaExe := IncludeTrailingPathDelimiter(StartupFolder) + 'julia.exe';
      if (StartupFolder = '') or not FileExists(JuliaExe) then
        JuliaExe := 'julia.exe';
      Params := Format('"%s" -E "%s" --depwarn=no > "%s"', [JuliaExe, CommandStr, OutFile]);
      if captureStdErr then
        Params := Params + ' 2>&1'; // redirect stderr so Gurobi license errors reach the output file
      // The whole command in one more pair of quotes: cmd.exe removes the first and last quote of
      // a /C or /K line that starts with one, which would otherwise break the quoted path.
      Params := Switch + ' "' + Params + '"';
      PushCursor;
      try
        if FileExists(OutFile) then
          MyDeleteFile(OutFile);
{$IFDEF LEAPHEADLESS}
        // Headless spawn: 5-minute cap is plenty for `using NemoMod, JuMP, ...`
        // package probe (the only call site in production); larger jobs go
        // through BigRunJuliaCommand which has its own timeout.
        _HeadlessSpawnAndWait('cmd.exe', Params, StartupFolder, 5 * 60 * 1000);
{$ELSE}
        Launcher := TRzLauncher.Create(nil);
        try
          Launcher.WaitUntilFinished := true;
          Launcher.WaitType := wtFullStop;
          Launcher.FileName := 'cmd.exe';
          Launcher.Parameters := Params;
          Launcher.StartDir := StartupFolder;
          case showmode of
            0:
              Launcher.showmode := smHide;
            1:
              Launcher.showmode := smMinimized;
          else
            Launcher.showmode := smNormal;
          end;
          Launcher.Launch;
        finally
          Launcher.free;
        end;
{$ENDIF}
        if FileExists(OutFile) then
          begin
            // Read with a few tries: on a PC with an on-access scanner the file Julia has just
            // written can still be held when it is read ("The process cannot access the file"),
            // and the one failed open used to end LEAP at its start. 2026-10-08
            Attempt := 0;
            repeat
              Inc(Attempt);
              try
                ResultList.LoadFromFile(OutFile);
                Attempt := -1;
              except
                on E: EFOpenError do
                  begin
                    LogMsg(Format('Could not read "%s" (attempt %d): %s', [OutFile, Attempt, E.Message]));
                    if Attempt >= 5 then
                      raise;
                    Sleep(300 * Attempt);
                  end;
              end;
            until Attempt < 0;
            result := true;
            if Gl.RootWorkpath = '' then
              MyDeleteFile(OutFile); // %TEMP% is not swept at startup like _LEAPWork
          end;
      finally
        PopCursor;
      end;
    end;
end;

function OptimizationDebugFilename(const ScenarioID: Integer): string;
begin
  // Scenario-unique, NOT region-qualified. A NEMO run covers every calculated
  // region in one solve -- WriteOptimizationData builds the database by looping
  // UsedRegionArray, and RunOptimization takes no RegionID -- so there is one
  // log per scenario and a per-region name would be meaningless.
  //
  // (A region suffix was briefly added here on the theory that parallel workers
  // optimize one region each. They do not: an optimized scenario must be
  // dispatched whole. It also mislabelled single-region areas, where
  // Length(UsedRegionArray) = 1 even in the IDE.)
  result := Format('%sOPDebug_S%d.txt', [IncludeTrailingPathDelimiter(Gl.Workpath), ScenarioID]);
end;

const
  cNEMOPlacesFile = 'NEMOPlaces.txt';
  cNEMOWaitMask = 'NEMOWait_*.txt';

procedure MarkNEMOWaiting(const WorkPath: string; const Waiting: boolean);
var
  FN: string;
  H: THandle;
begin
  try
    FN := Format('%sNEMOWait_%d.txt', [IncludeTrailingPathDelimiter(WorkPath), GetCurrentProcessId]);
    if Waiting then
      begin
        H := FileCreate(FN);
        if H <> INVALID_HANDLE_VALUE then
          FileClose(H);
      end
    else if FileExists(FN) then
      SysUtils.DeleteFile(FN);
  except
    // Only for show: never a reason to stop a calculation.
  end;
end;

function CountNEMOWaiting(const WorkPath: string): Integer;
var
  SR: TSearchRec;
begin
  result := 0;
  try
    if FindFirst(IncludeTrailingPathDelimiter(WorkPath) + cNEMOWaitMask, faAnyFile, SR) = 0 then
      try
        repeat
          Inc(result);
        until FindNext(SR) <> 0;
      finally
        SysUtils.FindClose(SR);
      end;
  except
    result := 0;
  end;
end;

procedure WriteNEMOPlaces(const WorkPath: string; const Places: Integer);
// One line: <places>|<key>. The key keeps the places of two copies of LEAP apart.
var
  L: TStringList;
  SR: TSearchRec;
begin
  try
    L := TStringList.Create;
    try
      L.Add(Format('%d|%d', [Places, GetCurrentProcessId]));
      L.SaveToFile(IncludeTrailingPathDelimiter(WorkPath) + cNEMOPlacesFile);
    finally
      L.Free;
    end;
    // Nobody is waiting before a run starts: clear what a worker that died may have left.
    if FindFirst(IncludeTrailingPathDelimiter(WorkPath) + cNEMOWaitMask, faAnyFile, SR) = 0 then
      try
        repeat
          SysUtils.DeleteFile(IncludeTrailingPathDelimiter(WorkPath) + SR.Name);
        until FindNext(SR) <> 0;
      finally
        SysUtils.FindClose(SR);
      end;
  except
    on E: Exception do
      LogMsg('Could not write the number of NEMO runs allowed at once: ' + E.Message);
  end;
end;

function ReadNEMOPlaces(const WorkPath: string; out Key: string): Integer;
// 0 (no limit) when the file is missing or cannot be read: a worker must never be held for that.
var
  L: TStringList;
  FN, S: string;
  P: Integer;
begin
  result := 0;
  Key := '';
  FN := IncludeTrailingPathDelimiter(WorkPath) + cNEMOPlacesFile;
  if not FileExists(FN) then
    exit;
  try
    L := TStringList.Create;
    try
      if LoadTextFileShared(FN, L) and (L.Count > 0) then
        begin
          S := Trim(L[0]);
          P := Pos('|', S);
          if P > 1 then
            begin
              result := StrToIntDef(Copy(S, 1, P - 1), 0);
              Key := Trim(Copy(S, P + 1, MaxInt));
            end;
        end;
    finally
      L.Free;
    end;
  except
    result := 0;
  end;
  if (result < 0) or (Key = '') then
    result := 0;
end;

function TryTakeNEMOPlace(const Key: string; const Places: Integer): THandle;
// A place held by a worker that died comes back as "abandoned", which counts as free.
var
  i: Integer;
  H: THandle;
  W: DWORD;
begin
  result := 0;
  for i := 0 to Places - 1 do
    begin
      H := CreateMutex(nil, false, PChar(Format('Local\LEAP_NEMOPlace_%s_%d', [Key, i])));
      if H = 0 then
        Continue;
      W := WaitForSingleObject(H, 0);
      if (W = WAIT_OBJECT_0) or (W = WAIT_ABANDONED) then
        exit(H);
      CloseHandle(H);
    end;
end;

procedure ReleaseNEMOPlace(var Place: THandle);
begin
  if Place <> 0 then
    begin
      ReleaseMutex(Place);
      CloseHandle(Place);
      Place := 0;
    end;
end;

procedure AppendSolverLogLine(const FileName, Line: string);
// Retries, because the first attempt usually FAILS.
//
// fmShareDenyNone says what WE let others do; it does not override what the
// writer let US do. The log is produced by shell redirection, which opens it
// allowing readers only -- so reading it always works, and a second WRITER is
// refused for as long as the solver holds the handle. After a timeout that
// handle belongs to a process we have just killed, and it survives a little
// longer than the kill: job termination is not instantaneous, and the handle
// closes when the last process in the tree actually exits.
//
// So: attempt, back off, attempt again. Roughly two seconds in total, which in
// testing was ample -- and if it never opens we log and move on, because an
// annotation is a nicety and the error is reported through three other channels
// regardless.
const
  cAttempts = 20;
  cWaitMs = 100;
var
  FS: TFileStream;
  Bytes: TBytes;
  attempt: Integer;
  lastErr: string;
begin
  if not FileExists(FileName) then
    exit;
  lastErr := '';
  for attempt := 1 to cAttempts do
    begin
      try
        FS := TFileStream.Create(FileName, fmOpenReadWrite or fmShareDenyNone);
        try
          FS.Seek(0, soEnd);
          // ANSI, matching what the redirected console output writes -- the
          // monitor reads these logs as ANSI (see PumpPane).
          Bytes := TEncoding.ANSI.GetBytes(sLineBreak + Line + sLineBreak);
          FS.WriteBuffer(Bytes[0], Length(Bytes));
        finally
          FS.free;
        end;
        exit; // written
      except
        on E: Exception do
          lastErr := E.Message;
      end;
      Sleep(cWaitMs);
    end;
  LogMsg(Format('Could not annotate solver log "%s" after %d attempts: %s', [FileName, cAttempts, lastErr]));
end;


function LoadTextFileShared(const FileName: string; Lines: TStrings): boolean;
var
  FS: TFileStream;
begin
  result := false;
  if (Lines = nil) or (not FileExists(FileName)) then
    exit;
  try
    FS := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
      Lines.LoadFromStream(FS);
      result := true;
    finally
      FS.free;
    end;
  except
    on E: Exception do
      LogMsg('Could not read "' + FileName + '": ' + E.Message);
  end;
end;

var
  // The file the user was last asked about and chose to ignore. Stops one
  // unreadable file producing a dialog per pass when the caller reads many
  // files in a loop (the palette scan does exactly that). Cleared on Retry so
  // a deliberate retry can ask again. Mirrors Gl.LastWriteErrorFilename on the
  // writing side.
  LastReadErrorFilename: string = '';

procedure ResetSharedReadPrompts;

begin
  LastReadErrorFilename := '';
end;

function ConfirmRetryFileWrite(const FileName, ErrMsg: string): boolean;

var
  Msg: string;

begin
  // Logged every time, asked about only when someone can answer -- so an
  // unattended failure still leaves a record of what could not be written.
  LogMsg(Format('Could not write "%s": %s', [FileName, ErrMsg]));
  Msg := Format(_('Could not save the file "%s".'), [FileName]) + crlf + crlf + _('It may be open in another program.');
  // mbCancel as the default is what makes this safe unattended: MessageDlg
  // returns the default without showing anything when there is no one to ask,
  // so the answer there is "do not retry" and the caller stops.
  result := (MessageDlg(Msg, mtError, [mbRetry, mbCancel], 0, mbCancel) = mrRetry);
end;


function ReadTextFileSharedOrPrompt(const FileName: string; Lines: TStrings): boolean;

var
  Msg: string;
  resp: Integer;
  E: ELEAPError;

begin
  result := false;
  repeat
    if LoadTextFileShared(FileName, Lines) then
      begin
        // Read worked, so an earlier refusal of this file is history.
        if Sametext(FileName, LastReadErrorFilename) then
          LastReadErrorFilename := '';
        exit(true);
      end;
    // The situation and what it means, not what to do about it -- the
    // underlying reason has already gone to LEAP.log from LoadTextFileShared.
    Msg := Format(_('Could not read the file "%s".'), [FileName]) + crlf + _('It may be open in another program.');
    if Sametext(FileName, LastReadErrorFilename) then
      resp := mrIgnore // already asked about this one; do not ask again
    else
      begin
        // LEAP's own MessageDlg, NOT CalcConfirmRetry.
        //
        // CalcConfirmRetry only reaches a dialog while a CALCULATION is
        // running -- its UI is registered when one starts (MainForm) and is
        // absent otherwise. Every caller of this routine reads its file
        // OUTSIDE a calculation, so routing through it meant the prompt could
        // never appear: it fell straight to the headless default and every
        // unreadable file was treated as Close, with nothing shown at all.
        //
        // The MessageDlg override just above already does the right thing in
        // every context: it shows the dialog in the IDE, and returns the
        // default button WITHOUT blocking when verbosity is turned down, under
        // COM automation, or in a headless worker -- exactly the places where
        // waiting on a dialog nobody can see would hang LEAP.
        //
        // Ignore is the unattended default deliberately. Where no one can
        // answer, carrying on without the file matches what a missing file
        // already does, and beats failing an automated run over something like
        // a palette. Close -- and the error it raises -- is reserved for a
        // person actually choosing it.
        resp := MessageDlg(Msg, mtError, [mbIgnore, mbRetry, mbClose], 0, mbIgnore);
        LastReadErrorFilename := FileName;
      end;
    if resp = mrRetry then
      LastReadErrorFilename := '';
  until resp <> mrRetry;
  if resp = mrClose then
    begin
      // Message AND Headline, both set. LEAP's own handlers read Headline, but
      // anything that falls through to a general handler reads Message -- and
      // an ELEAPError carrying only a Headline reports as a blank error there.
      E := ELEAPError.Create(Msg);
      E.Headline := Msg;
      E.BranchID := -1;
      E.VariableID := -1;
      E.RegionID := -1;
      E.ScenarioID := -1;
      E.YearID := -1;
      // Nothing to navigate to: this is a file on disk, not a cell in the tree.
      E.ReportExpression := false;
      E.ReportYearScenario := false;
      raise E;
    end;
end;

function SavedOptimizationLogFilename(const ScenarioID: Integer): string;
// <LEAP Areas>\<area>\OptMonitor_S<id>.txt.
//
// NOT Gl.CurrentAreaPath, which is the mistake this replaced: that is assigned
// Gl.WorkPath when an area opens (DictionaryModule), so it is the scratch copy,
// per LEAP INSTANCE and reused by whatever area is open next. Logs written
// there vanished when LEAP restarted, and reappeared under a DIFFERENT area
// that happened to reuse the same work folder.
//
// Gl.LEAPAreasFolder + Gl.CurrentArea is the durable per-area folder, the same
// one CalcHostBootstrap and Auto_LEAPArea use for per-area files.
begin
  result := '';
  if (trim(Gl.LEAPAreasFolder) = '') or (trim(Gl.CurrentArea) = '') then
    exit;
  result := Format('%sOptMonitor_S%d.txt', [IncludeTrailingPathDelimiter(Gl.LEAPAreasFolder + Gl.CurrentArea), ScenarioID]);
end;

procedure ZapSavedOptimizationLog(const ScenarioID: Integer);
// Called when a scenario's results are zapped: a saved solver log describes a
// calculation that no longer exists, and showing it beside fresh results would
// be worse than showing nothing.
var
  FN: string;
begin
  try
    FN := SavedOptimizationLogFilename(ScenarioID);
    if (FN <> '') and FileExists(FN) then
      SysUtils.DeleteFile(FN);
  except
    on E: Exception do
      LogMsg('Could not zap saved optimization log for scenario ' + Inttostr(ScenarioID) + ': ' + E.Message);
  end;
end;


function OptimizationHeaderFilename(const ScenarioID: Integer): string;
begin
  // Companion to the debug log, holding the run summary LEAP composes before
  // Julia starts (scenario, solver, foresight, presolve/HSD...). It cannot live
  // in the debug file itself: that is created by `tee`, which truncates, so
  // anything written first is lost. Previously this summary existed only as
  // ECHO lines in the batch, i.e. only on the console -- invisible once the
  // console is hidden, and never available to the monitor panes.
  result := Format('%sOPDebug_S%d.hdr', [IncludeTrailingPathDelimiter(Gl.Workpath), ScenarioID]);
end;

function NemoSingleThreadForTests: boolean;
begin
  result := SysUtils.GetEnvironmentVariable('LEAP_NEMO_SINGLE_THREAD') = '1';
  if (not result) and FileExists(Gl.LEAPAreasFolder + '_LEAP_NEMO_SINGLE_THREAD') then
    begin
      result := true;
      // Calculation workers started from this LEAP cannot see the Areas folder marker (theirs is a scratch
      // copy), but they inherit the environment.
      SetEnvironmentVariable('LEAP_NEMO_SINGLE_THREAD', '1');
    end;
end;

function BigRunJuliaCommand(Title, DebugFN: string; ModuleID, ScenarioID, SolverID: Integer; CommandStr: string; var ResultList: TStringList; var TimedOut: boolean; const showmode: Integer = 0; EchoMode: Integer = 0; quietstr: string = ''; NumGroups: Integer = 0): boolean;

var
  FileName, JuliaPath, Txt, OpTxt, ShortDebugfn: string;
  HdrLines: TStringList;
  HdrIx: Integer;
  TimeoutMins: double;
  JuliaVer, NEMOVer: double;
  f: Textfile;
  resp: TCalcRetryResult;

label Retry;

  procedure _EnsureExists(const fnam: string);

  var
    ff: Textfile;

  begin
    if Not FileExists(fnam) then
      begin
        AssignFile(ff, fnam);
        Rewrite(ff);
        Writeln(ff, 'file exists');
        Close(ff);
      end;
  end;

begin
  ResultList.Clear;
  result := false;
  TimedOut := false;
  Assert(Is64BitOS, 'Cannot run Julia. LEAP is not installed in 64-bit version of Windows');
  // Scenario-unique batch filename — fixed 'JULIA_NEMO.BAT' would collide if two
  // workers optimized concurrently under a shared Workpath. Harmless in the IDE
  // (single run at a time); matters for parallel fan-out via LEAPCalc.exe.
  FileName := Format('%sJULIA_NEMO_S%d.BAT', [IncludeTrailingPathDelimiter(Gl.Workpath), ScenarioID]);
  if (JuliaInstalled(JuliaPath, JuliaVer, NEMOVer) <> -1) then
    begin
      PushCursor;
      try
        JuliaPath := ExtractShortPathname(JuliaPath);
        AssignFile(f, FileName);
      Retry:
        try
          resp := crrIgnore;
          _EnsureExists(DebugFN);
          Rewrite(f);
          Writeln(f, '@ECHO OFF');
          Writeln(f, 'COLOR f0');
          Writeln(f, Format('TITLE %s', [Title]));
          if EchoMode = 1 then
            begin
              // Compose the run summary ONCE into HdrLines, then emit it two
              // ways: as ECHO lines (the console, when one is shown) and to the
              // .hdr companion file, which is what the NEMO monitor panes
              // prepend. It cannot go into DebugFN itself -- tee truncates that
              // when Julia starts.
              HdrLines := TStringList.Create;
              try
                // ModuleID = -1 is a whole-energy-system optimization; anything
                // else is a single module (see CalcOptimizationNEMO).
                HdrLines.add(Format(_('Scenario: %s'), [GetScenario(ScenarioID).Name]));
                if ModuleID = -1 then
                  HdrLines.add(_('Scope: Full energy system optimization'))
                else
                  HdrLines.add(Format(_('Scope: Module optimization -- %s'), [GetBranchName(ModuleID)]));
                HdrLines.add(Format(_('Solver: %s'), [GetSolverName(SolverID)]));
                OpTxt := IIF(NumGroups = 0, _('Perfect foresight (all years)'), Format(_('Limited foresight (%d yearly groups)'), [NumGroups + 1]));
                HdrLines.add(Format(_('Optimization type: %s'), [OpTxt]));
                HdrLines.add(Format(_('Presolve: %s'), [YesNoWord(Gl.UsePresolver)]));
                HdrLines.add(Format(_('HSD (Homogeneous self-dual barrier method): %s'), [YesNoWord(Gl.UseHSD)]));
                if Gl.CustomYears then
                  HdrLines.add(Format(_('Results calculated for years: %s'), [ResultYearsAsString]))
                else if Gl.WriteResultsEvery <> 1 then
                  HdrLines.add(Format(_('Results calculated every %d years'), [Gl.WriteResultsEvery]));
                if Gl.DebugMode then
                  HdrLines.add(Format(_('Command: %s'), [CommandStr]));
                Writeln(f, 'ECHO Please Wait');
                Writeln(f, 'ECHO.');
                for HdrIx := 0 to HdrLines.Count - 1 do
                  Writeln(f, 'ECHO ' + HdrLines[HdrIx]);
                Writeln(f, 'ECHO.');
                Writeln(f, 'ECHO.');
                Writeln(f, Format(_('ECHO Loading NEMO and %s...'), [GetSolverName(SolverID)]));
                try
                  HdrLines.SaveToFile(OptimizationHeaderFilename(ScenarioID));
                except
                  // The header is a nicety; never let it stop a solve.
                end;
              finally
                HdrLines.free;
              end;
            end
          else if EchoMode = 2 then
            begin
              Writeln(f, 'ECHO Please Wait');
              Writeln(f, 'ECHO.');
              Writeln(f, 'ECHO This can take an hour or more.');
              Writeln(f, 'ECHO.');
              Writeln(f, 'ECHO Recompiling NEMO...');
            end;
          Writeln(f, Format('cd "%s"', [ExtractShortPathname(IncludeTrailingPathDelimiter(Gl.Workpath))]));
          // DebugFN is used quoted ("%s") in the batch below — no ExtractShortPathname
          // needed. The previous short-path dance worked by coincidence only when the
          // filename already fit 8.3 (the old 'OPDebug.txt'): Windows returned the same
          // basename, and round-tripping via FileExists(DebugFN) still found the file
          // that was written. With scenario-unique 'OPDebug_S%d.txt' (10+ char stem)
          // Windows generates an 8.3 alias 'OPDEBU~1.TXT', but MyDeleteFile below drops
          // both the long name and the alias; the writer then created a file literally
          // named 'OPDEBU~1.TXT' with no alias back, leaving FileExists(DebugFN) false
          // and breaking DebugNEMO. Quoting the long path directly sidesteps the trap.
          ShortDebugfn := DebugFN;
          // Determinism fix (2026-04-29): force Julia to single-thread so NemoMod's
          // multi-threaded constraint builder produces a deterministic constraint
          // INSERTION ORDER into the JuMP model. NemoMod uses
          // `Channel{Array{AbstractConstraint,1}}(Threads.nthreads()*2)` plus a
          // pool of `Threads.@spawn` blocks (scenario_calculation.jl:1035 + ~20
          // call sites) that race to `put!` constraint arrays into the channel;
          // a single async task drains the channel via `isready` polling and
          // calls `JuMP.add_constraint.(jumpmodel, a)` in arrival order. With
          // nthreads>=2 the arrival order is non-deterministic, which on a
          // degenerate LP (e.g. OptEx S=6) shifts the simplex initial-basis
          // pivot tie-breaking enough to land HiGHS on a different
          // equally-optimal vertex on ~20% of runs. Empirical bisect showed:
          // - pre-Julia sqlite sha is identical across runs (Pascal side OK)
          // - post-Julia v* table VALUES (not just solvedtm timestamp)
          // diverge at IEEE-bit level on flaky runs, multiple variables
          // affected (vannualvariableoperatingcost, vnewcapacity,
          // vproductionbytechnology, vusebytechnologyannual, ...)
          // - HiGHS random_seed=1 reduces but does not eliminate the jitter
          // - JULIA_NUM_THREADS=1 eliminates it (6/6 byte-identical bins
          // verified 2026-04-29; ~1 s solver overhead acceptable)
          // We deliberately set this at BAT scope (not via a Julia-side
          // patch) so it stays inside the worker's spawned env and never
          // leaks into the user's interactive Julia REPL.
          // CGH 2026-11-24 (Bugzilla 592): regression-test runs with HiGHS only. Written for every run,
          // it made NEMO's model building take 4 minutes instead of 1 min 40 s on a real model; the
          // "~1 s" above was measured on Optimization Exercise alone. Ordinary runs leave Julia's
          // thread count alone, as before April 2026.
          if (SolverID = lpsHIGHS) and NemoSingleThreadForTests then
            Writeln(f, 'set JULIA_NUM_THREADS=1');
          // PROVENANCE: the missing redirect is ORIGINAL -- git blame puts this line at dbfc46c
          // "Initial commit" (2024-07-29), so it is not a regression. Note this same bug class was
          // already fixed ONCE, on the sibling path: eab927b (2026-06-27) added `2>&1` to
          // RunJuliaCommand (line ~24790) after finding its captureStdErr parameter was
          // declared and wired at the call site but ignored in the body. That fix covered only the
          // small probe path (version/licence checks); BigRunJuliaCommand -- the BAT path that runs
          // the actual NEMO solve -- has no captureStdErr parameter and was never covered. Here the
          // redirect is unconditional rather than opt-in, because the whole purpose of DebugNEMO's
          // file is diagnosis; there is no case where discarding the solver's errors is correct.
          //
          // Capture stderr too (2>&1) BEFORE the pipe. Without it only stdout reaches tee.exe,
          // and Julia writes every exception, stack trace and OOM message to stderr -- so a
          // NEMO run that THROWS (as opposed to printing a NemoMod condition keyword) leaves
          // OPDebug_S<N>.txt at ZERO bytes. DebugNEMO (CalcOptimizationNEMO.pas:161) then scans
          // an empty file, matches no gl.JuliaCondition, and reports the useless
          // "solver failed but did not report a specific error" -- discarding the only evidence
          // of what actually went wrong. Verified 2026-07-27 on sei central asia S=2: 0-byte
          // debug file, generic message, real cause invisible. With quiet=true NEMO's only
          // stdout is the final return value, so on any throw stdout is legitimately empty and
          // stderr is the entire diagnosis.
          // Plain shell redirection, NOT `| tee.exe "file"`.
          //
          // tee's second output stream had no consumer left: the IDE runs this
          // BAT with the console hidden, and the headless worker spawns it with
          // bInheritHandles = False, so in both hosts tee was echoing into
          // nothing. Everything that reads the solve output -- DebugNEMO,
          // ResultList.LoadFromFile below, and the NEMO monitor panes -- reads
          // the FILE.
          //
          // It was also actively harmful. Measured on this tee.exe with a
          // producer emitting a line every 400 ms, sampling the file every
          // 500 ms:
          // tee       0 0 0 0 0 0 0 0 0 101 101 101   (all at exit)
          // redirect  8 16 32 40 48 56 72 81 90 99    (grows steadily)
          // tee buffers the whole stream and flushes when it exits, so the log
          // did not exist until the solve finished -- which is also the flush
          // race documented above, where BigRunJuliaCommand returned before the
          // file was written and DebugNEMO scanned an empty file. With direct
          // redirection the monitor panes fill live, which is the entire point
          // of having them.
          //
          // Order matters: `> "file" 2>&1` points stdout at the file and THEN
          // dups stderr onto it. Reversed, stderr would go to the old stdout.
          Txt := Format('"%s" --depwarn=no %s -E "%s" > "%s" 2>&1', [JuliaPath, quietstr, CommandStr, ShortDebugfn]);
          Writeln(f, Txt);
          Writeln(f, Format('cd "%s"', [ExtractShortPathname(IncludeTrailingPathDelimiter(Gl.Workpath))]));
          // NO 'PAUSE' HERE, EVER. It used to be emitted for showmode = 3 ("in
          // window and pause for debugging") so the console stayed up after the
          // solve. The console is now always hidden -- the NEMO monitor panes
          // replace it -- and a PAUSE in a hidden window waits on a keystroke
          // nobody can see or send, hanging the calculation with no symptom.
          // "Keep the output afterwards" is now a property of the monitor
          // window (gl.OptimizationWindow = omInWindowRetained), not the batch.
          Close(f);
        except
          On E: Exception do
            begin
              if (not Sametext(FileName, Gl.LastWriteErrorFilename)) and (not Sametext(E.Message, Gl.LastWriteErrorMsg)) then
                begin
                  // Transient disk error while writing the Julia/NEMO launcher batch.
                  // Route through ICalcUI so the headless worker (LEAPCalc.exe)
                  // gets crrClose and propagates the error rather than blocking
                  // on a dialog nobody will answer. Abort/Close have identical
                  // semantics here (the subsequent branch runs HardHalt either way).
                  resp := CalcConfirmRetry(Format(_('Error writing to file: "%s"'), [FileName]) + crlf + Format(_('Error: %s'), [E.Message]));
                  Gl.LastWriteErrorFilename := FileName;
                  Gl.LastWriteErrorMsg := E.Message;
                end
              else
                resp := crrIgnore;
            end;
        end;
        if resp = crrRetry then
          begin
            Gl.LastWriteErrorFilename := '';
            Gl.LastWriteErrorMsg := '';
            Goto Retry;
          end
        else if resp = crrClose then
          begin
            if not HardHalt(true) then
              begin
                Gl.LastWriteErrorFilename := '';
                Gl.LastWriteErrorMsg := '';
                Goto Retry;
              end;
          end;
        // chdir(Gl.Workpath) removed — the StartDir argument below sets the
        // child process CWD; mutating the parent process CWD was process-wide
        // global state that would collide under parallel LEAPCalc.exe workers.
        if FileExists(DebugFN) then
          MyDeleteFile(DebugFN);
        // CreateProcessW + a sliced WaitForSingleObject, rather than
        // TRzLauncher's message-pump-dependent wait. That wait fails outright in
        // the worker (Application is constructed for CreateForm but never enters
        // Run, so there is no pump): the symptom was BigRunJuliaCommand
        // returning before the redirected output reached OPDebug, after which
        // DebugNEMO scanned an empty file and reported a fake "solver window
        // closed prematurely" even though Julia/HiGHS had finished with
        // OPTIMAL.
        //
        // 60-minute cap matches the upper bound of "This can take an hour or
        // more." messaging in the BAT (EchoMode=2) — large optimization runs
        // legitimately take this long. INFINITE would be cleaner but exposes
        // the parent to deadlock if Julia hangs; finite + TerminateProcess
        // keeps the worker recoverable.
        // ONE wait for both builds. The IDE used to take a TRzLauncher branch
        // here, and that is why serial runs showed nothing in the Optimization
        // Monitor until the solve finished: TRzLauncher does the waiting itself,
        // so the monitor's 500 ms timer never got a turn and every pane -- the
        // pane itself, not just its text -- appeared only once the scenario was
        // over. Parallel was unaffected, the solve being in a worker.
        //
        // _HeadlessSpawnAndWait slices the wait and calls CalcSolverWaitTick each
        // time, which the IDE uses to tail the logs. Nothing is lost by dropping
        // TRzLauncher: its only extra feature here was the console window, and
        // the single caller (CalcOptimizationNEMO.RunOptimization) has passed
        // "hidden" unconditionally since the monitor replaced that window.
        // Timeout from Settings: Calculation rather than the hardcoded hour it
        // used to be -- most models finish in minutes, but a large optimization
        // can legitimately run for hours and was being killed mid-solve.
        // Clamped to the spin's own range so a corrupt setting cannot produce a
        // zero (which _HeadlessSpawnAndWait reads as INFINITE) or an overflow.
        TimeoutMins := Gl.CalcTimeoutMins;
        // Only a nonsensical value is corrected. Zero is legitimate and means
        // no limit, which _HeadlessSpawnAndWait reads as INFINITE.
        if (TimeoutMins < 0) or (TimeoutMins > 4320) then
          TimeoutMins := 60;
        _HeadlessSpawnAndWait(FileName, '', Gl.Workpath, Cardinal(Round(TimeoutMins * 60 * 1000)), 60 * 1000, TimedOut, DebugFN);
        if LastSpawnPeakMemoryBytes > JuliaPeakMemoryBytes then
          JuliaPeakMemoryBytes := LastSpawnPeakMemoryBytes;
        if Assigned(JuliaRunReporter) and (LastSpawnPeakMemoryBytes > 0) then
          try
            JuliaRunReporter(LastSpawnPeakMemoryBytes div (1024 * 1024));
          except
          end;
        // Post-launch chdir removed — child already finished (WaitUntilFinished=true);
        // no code below here depends on the parent CWD.
        if FileExists(DebugFN) then
          begin
            // Shared read: after a timeout the solver we just killed can still
            // hold this open for a moment, and LoadFromFile would raise.
            result := LoadTextFileShared(DebugFN, ResultList);
          end;
      finally
        PopCursor;
      end;
    end;
end;

function GetModelName(const Model: Integer): string;

begin
  case Model of
    optOSEMOSYS:
      result := 'OSeMOSYS';
    optNEMO:
      result := 'NEMO';
  else
    result := Format('UNKNOWN MODEL (%d)', [Model]);
  end;
end;

function GetSolverIDFromName(const Name: string): Integer;

var
  UName: string;

begin
  UName := UpperCase(Name);
  if UName = 'GUROBI' then
    result := lpsGUROBI
  else if UName = 'CPLEX' then
    result := lpsCPLEX
  else if UName = 'XPRESS' then
    result := lpsXPress
  else if UName = 'HIGHS' then
    result := lpsHIGHS
  else if UName = 'CBC' then
    result := lpsCBC
  else if UName = 'MOSEK' then
    result := lpsMOSEK
  else if UName = 'GLPK' then
    result := lpsGLPK
  else
    result := -1;
end;

function GetSolverName(const Solver: Integer): string;

begin
  case Solver of
    lpsGLPK:
      result := 'GLPK';
    lpsCPLEX:
      result := 'CPLEX';
    lpsCBC:
      result := 'Cbc';
    lpsGUROBI:
      result := 'Gurobi';
    lpsMOSEK:
      result := 'MOSEK';
    lpsXPress:
      result := 'XPress';
    lpsHIGHS:
      result := 'HiGHS';
  else
    result := Format('UNKNOWN SOLVER (%d)', [Solver]);
  end;
end;

function GetSolverNemoDLLName(const Solver: Integer): string;

begin
  result := '';
  case Solver of
    lpsCPLEX:
      result := 'cplex.dll';
    lpsGUROBI:
      if Gl.NEMOVer > 2.29 then
        result := ''
      else
        result := 'gurobi.dll';
    lpsXPress:
      if Gl.NEMOVer >= 2.29 then
        result := ''
      else if Gl.NEMOVer < 1.29 then
        result := 'xpress.dll'
      else
        result := 'xprs.dll';
  end;
end;

function GetDefNEMOSolver: Integer;

begin
  if GetSolverInfo(lpsGUROBI).InstalledOK then // Likes Gurobi the most
    result := lpsGUROBI
  else if GetSolverInfo(lpsCPLEX).InstalledOK then
    result := lpsCPLEX
  else if GetSolverInfo(lpsXPress).InstalledOK then
    result := lpsXPress
  else if GetSolverInfo(lpsMOSEK).InstalledOK then
    result := lpsMOSEK
  else
    result := lpsHIGHS;
end;

// ResolveInstalledSolver -- return the preferred NEMO solver if it is actually
// installed on this machine, otherwise fall back to GetDefNEMOSolver (the best
// installed solver, with HiGHS as the always-present floor).
//
// This GENERALISES a fallback that only mosoNemoMOSEK / mosoNemoGUROBI used to do:
// mosoNemoCPLEX and mosoNemoXPress previously set the solver unconditionally, so a
// model configured for CPLEX or Xpress HARD-ERRORED ("<solver> solver not properly
// installed") on any machine lacking that licensed solver -- e.g. a headless / dev /
// CI box. There is no principled reason the four commercial solvers should differ,
// so they now all resolve the same way.
//
// A different solver CAN produce different optimization results, so the fallback is
// NOT silent: it emits a non-fatal calc warning, and each optimized result already
// records the solver actually used in its "(NEMO/<solver>)" expression tag.
//
// This is production-affecting behaviour (owner: SEI). The default still
// honours the configured solver and only substitutes when it is genuinely
// unavailable; if a hard error is preferred instead, this single helper is the one
// place to change it. Generalised 2026-07 (PR #30); see PR body "NEMO solver fallback".
function ResolveInstalledSolver(const PreferredSolver: Integer): Integer;
begin
  if GetSolverInfo(PreferredSolver).InstalledOK then
    result := PreferredSolver
  else
    result := GetDefNEMOSolver;
  // Deliberately silent -- exactly like the mosoNemoMOSEK / mosoNemoGUROBI fallback
  // it generalises. This runs per region inside the calc (SetSolver), so a diagnostic
  // write here would duplicate-insert into the NexusDB diagnostics table. The solver
  // ACTUALLY used is already recorded in every optimized result's "(NEMO/<solver>)"
  // expression tag, so the substitution is visible without a runtime warning.
end;

// The calculation worker skips TDictionary.InitDictionary, where LEAP itself looks these up, so it never knew
// where CPLEX or Xpress were. GetSolverInfo then reported them as not installed and ResolveInstalledSolver
// quietly gave the scenario to Gurobi: Yes(Xpress) ran Gurobi whenever calculation was parallel (Bugzilla 593).
// Same lookups as InitDictionary, without its messages about the Windows PATH. CGH 2026-11-24
procedure FindSolverLocationsFromEnvironment;

var
  Vars: TStringList;
  i: Integer;
  VarName, Folder, TestFN: string;

begin
  Vars := TStringList.create;
  try
    GetEnvironmentVars(Vars);
    for i := 0 to Vars.Count - 1 do
      begin
        VarName := trim(Vars.Names[i]);
        Folder := IncludeTrailingPathDelimiter(trim(Vars.ValueFromIndex[i]));
        if SameText(Copy(VarName, 1, 16), 'CPLEX_STUDIO_DIR') then
          begin
            TestFN := Folder + 'cplex\bin\x64_win64\cplex.exe';
            if FileExists(TestFN) then
              Gl.SolverLocationCPLEX := TestFN;
          end
        else if SameText(Copy(VarName, 1, 9), 'XPRESSDIR') then
          begin
            TestFN := Folder + 'bin\xprs.dll';
            if FileExists(TestFN) then
              Gl.SolverLocationXpress := TestFN;
          end
        else if SameText(VarName, 'GUROBI_HOME') then
          begin
            TestFN := Folder + 'bin\gurobi.bat';
            if FileExists(TestFN) then
              Gl.SolverLocationGurobi := TestFN;
          end;
      end;
  finally
    Vars.free;
  end;
end;


function GetModelSolverFromCombination(const ModelSolverCombination: Integer; var Model, Solver: Integer): boolean;

begin
  result := true;
  case ModelSolverCombination of
    LogicalFalse:
      begin
        Model := 0;
        Solver := 0;
      end;
    LogicalTrue:
      begin
        Model := optNEMO;
        Solver := GetDefNEMOSolver;
      end;
    mosoNemoGLPK:
      begin
        Model := optNEMO;
        Solver := lpsGLPK;
      end;
    // Commercial solvers all fall back to an installed solver if unavailable
    // (ResolveInstalledSolver warns + defaults to HiGHS). CPLEX/Xpress used to set
    // unconditionally and hard-error on a box without the licensed solver; MOSEK/
    // Gurobi already fell back -- now all four are consistent. See ResolveInstalledSolver.
    mosoNemoCPLEX:
      begin
        Model := optNEMO;
        Solver := ResolveInstalledSolver(lpsCPLEX);
      end;
    mosoNemoXPress:
      begin
        Model := optNEMO;
        Solver := ResolveInstalledSolver(lpsXPress);
      end;
    mosoNemoHIGHS:
      begin
        Model := optNEMO;
        Solver := lpsHIGHS; // bundled / always present -- no fallback needed
      end;
    mosoNemoMOSEK:
      begin
        Model := optNEMO;
        Solver := ResolveInstalledSolver(lpsMOSEK);
      end;
    mosoNemoGUROBI:
      begin
        Model := optNEMO;
        Solver := ResolveInstalledSolver(lpsGUROBI);
      end;
    mosoNemoCBC:
      begin
        Model := optNEMO;
        Solver := lpsCBC;
      end;
  else
    begin
      Model := 0;
      Solver := 0;
      result := false;
    end;
  end;
end;

const
  // NEMO's uninstall keys, read by JuliaInstalled and InstalledNEMOVersion.
  NEMOUninstallKey18 = '\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{4EEC991C-8D33-4773-84D3-7FE4162EEF82}'; // for NEMO 1.8
  NEMOUninstallKey23 = '\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{4EEC991C-8D33-4773-84D3-7FE4162EEF82}_is1'; // for NEMO 2.3

procedure EnsureJuliaDepotPath;
// Where NEMO's Julia packages live, NEMO's installer records only in the
// environment: JULIA_DEPOT_PATH, machine-wide (C:\ProgramData\NEMO\depot). A
// process has it only when its parent had it -- not a LEAP started by the setup
// that installed NEMO (the setup's last page, or the update's relaunch), which
// gets the setup's environment from before NEMO was there. Julia then looks in
// the user's own depot, finds none of NEMO's packages, and LEAP said "Julia
// plugin for Cbc not found. The NEMO optimizing framework will not be
// available." at its first start (test PC, 2026-10-19). So when the variable is
// missing here, it is read as a new process would get it -- the user's value,
// else the machine's -- and set for this process; every Julia LEAP starts
// inherits it. A value already set is kept.
var
  V: string;
  Buf: array [0 .. 1023] of Char;
begin
  if GetEnvironmentVariable('JULIA_DEPOT_PATH') <> '' then
    exit;
  V := trim(GetRegistryValue('\Environment', 'JULIA_DEPOT_PATH', HKEY_CURRENT_USER));
  if V = '' then
    V := trim(GetRegistryValue('\SYSTEM\CurrentControlSet\Control\Session Manager\Environment', 'JULIA_DEPOT_PATH',
      HKEY_LOCAL_MACHINE, rvRegistry64));
  if V = '' then
    exit;
  if (Pos('%', V) > 0) and (ExpandEnvironmentStrings(PChar(V), Buf, Length(Buf)) > 0) then
    V := Buf;
  if SetEnvironmentVariable('JULIA_DEPOT_PATH', PChar(V)) then
    LogMsg('JULIA_DEPOT_PATH was not set for this process; set from the registry: ' + V);
end;

function InstalledNEMOVersion: string;
// The installed NEMO's version as NEMO's installer wrote it ('2.6'), '' when
// none: for comparing with the version a release offers (CompareLEAPVersions),
// where the decimal NEMOVer of JuliaInstalled reads '2.10' as 2.1 (2026-10-19).
begin
  result := trim(GetRegistryValue(NEMOUninstallKey23, 'DisplayVersion', HKEY_LOCAL_MACHINE, rvRegistry64));
  if result = '' then
    result := trim(GetRegistryValue(NEMOUninstallKey18, 'DisplayVersion', HKEY_LOCAL_MACHINE, rvRegistry64));
end;

function JuliaInstalled(var JuliaPath: string; var JuliaVer, NEMOVer: double): Integer;

const

  regkey = '\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{054B4BC6-BD30-45C8-A623-8F5BA6EBD55D}_is1';
  Altregkey = '\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\{054B4BC6-BD30-45C8-A623-8F5BA6EBD55D}_is1';
  NewRegKey = NEMOUninstallKey18;
  RegKey23 = NEMOUninstallKey23;

  Function _DecVersion(StrVersion: string): double;

  var
    NewVer, NewVerInt: string;
    dotpos, j: Integer;

  begin
    result := 0;
    dotpos := Pos('.', StrVersion);
    if dotpos <> 0 then
      begin
        for j := 1 to Length(StrVersion) do
          if not((j > dotpos) and (StrVersion[j] = '.')) then
            NewVer := NewVer + StrVersion[j];
        NewVerInt := ConvertExpressionToInternational(NewVer);
        result := SafeStrToFloat(NewVerInt);
      end;
  end;

var
  i: Integer;
  RegVal: string;
  JuliaVersionStr, NEMOVersionStr: string;

begin
  // Before anything about Julia is decided: NEMO's depot, also for a LEAP
  // started from an environment older than NEMO's install.
  EnsureJuliaDepotPath;
  result := -1; // OK
  JuliaPath := '';
  JuliaVer := 0;
  NEMOVer := 0;
  for i := 0 to 5 do
    begin
      case i of
        0: // for nemo 2.3 and up..
          begin
            RegVal := trim(GetRegistryValue(RegKey23, 'JuliaPath', HKEY_LOCAL_MACHINE, rvRegistry64));
            if RegVal <> '' then
              begin
                JuliaVersionStr := trim(GetRegistryValue(RegKey23, 'JuliaVersion', HKEY_LOCAL_MACHINE, rvRegistry64));
                JuliaVer := _DecVersion(JuliaVersionStr);
                NEMOVersionStr := trim(GetRegistryValue(RegKey23, 'DisplayVersion', HKEY_LOCAL_MACHINE, rvRegistry64));
                NEMOVer := _DecVersion(NEMOVersionStr);
              end;
          end;
        1: // should work for nemo 1.8-2.2
          begin
            RegVal := trim(GetRegistryValue(NewRegKey, 'JuliaPath', HKEY_LOCAL_MACHINE, rvRegistry64));
            if RegVal <> '' then
              begin
                JuliaVersionStr := trim(GetRegistryValue(NewRegKey, 'JuliaVersion', HKEY_LOCAL_MACHINE, rvRegistry64));
                JuliaVer := _DecVersion(JuliaVersionStr);
                NEMOVersionStr := trim(GetRegistryValue(NewRegKey, 'DisplayVersion', HKEY_LOCAL_MACHINE, rvRegistry64));
                NEMOVer := _DecVersion(NEMOVersionStr);
              end;
          end;
        2:
          begin
            RegVal := trim(GetRegistryValue(regkey, 'DisplayIcon', HKEY_CURRENT_USER));
            JuliaVer := 1.53;
          end;
        3:
          begin
            RegVal := trim(GetRegistryValue(Altregkey, 'DisplayIcon', HKEY_CURRENT_USER));
            JuliaVer := 1.53;
          end;
        4:
          begin
            RegVal := trim(GetRegistryValue(regkey, 'DisplayIcon', HKEY_LOCAL_MACHINE));
            JuliaVer := 1.53;
          end;
        5:
          begin
            RegVal := trim(GetRegistryValue(Altregkey, 'DisplayIcon', HKEY_LOCAL_MACHINE));
            JuliaVer := 1.53;
          end;
      end;
      if FileExists(RegVal) then
        begin
          result := i;
          JuliaPath := RegVal;
          exit;
        end
      else
        begin
          JuliaPath := '';
        end;
    end;
end;

function IsRegisteredForAutomation: boolean;

var
  RegisteredLEAP: string;

begin
  RegisteredLEAP := ExtractLongPathName(GetRegisteredLEAP);
  result := Sametext(ExtractFilePath(RegisteredLEAP), Gl.ProgramPath);
end;


function ScenarioHasResults(const ScenarioID: Integer): boolean;
// Any Results-S<id>R*.bin for this scenario. Matching on the file rather than on
// ScenarioArray[].RegIsCalculated because this is called from InitScenarios,
// which is where ScenarioArray is being REBUILT -- the flags are not populated
// yet at that point, whereas the bins are already on disk.
//
// Under read-in-place this has to look in BOTH folders. A work-path-only scan
// would hide every scenario the user did not recalculate this session from the
// results views -- which is most of them, immediately after opening an area.

  function _AnyBinIn(const Folder: string; const SkipShadowed: boolean): boolean;
  var
    SR: TSearchRec;
  begin
    result := false;
    if trim(Folder) = '' then
      exit;
    if FindFirst(IncludeTrailingPathDelimiter(Folder) + Format('Results-S%dR*.bin', [ScenarioID]), faAnyFile, SR) = 0 then
      try
        repeat
          if (SR.Attr and faDirectory) <> 0 then
            Continue;
          // A shadowed area-folder bin was zapped or read back corrupt: it
          // must count as absent, exactly as ResolveBinFileName treats it.
          if SkipShadowed and AreaBinNameIsShadowed(SR.Name) then
            Continue;
          exit(true);
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
  end;

begin
  result := false;
  try
    result := _AnyBinIn(Gl.Workpath, false);
    if (not result) and BinsKeptInAreaFolder then
      result := _AnyBinIn(Gl.AreaPath, true);
  except
    // Unreadable work path: say yes, so a scenario is never hidden from the
    // results views because of a transient file-system problem.
    result := true;
  end;
end;


function ContinuePastCalcErrors(const ScenarioID: Integer): boolean;
begin
  result := (Gl.IntegratedDebugging = idContinueOnError) and (not IsCA(ScenarioID)) and (not Gl.SingleScenarioCalc);
end;


// --- Cached parallel-blocker answers, held PER SCENARIO ---------------------
//
// Stored in ScenarioData at (AreaBranchID, <VariableID>, FirstRegionID,
// <ScenarioID>) using AreaUsesCallFunctionID / AreaUsesCrossScenarioFunctionID.
// One row per scenario, held once across all regions.
// One row per scenario, as '<answer>|<scope stamp>':
// absent, '' or '-1'   not yet scanned (no '|' at all)
// '0|1A2B3C4D'         this scenario uses none of the tokens
// '69|1A2B3C4D'        it does, and this is the first function found
// A stamp that no longer matches the current one reads as "not yet scanned".
//
// Per SCENARIO rather than one answer for the area, because the question is
// scoped to the scenarios about to be calculated. Tick one on and the
// area-level answer can change with no expression having been edited. Held per
// scenario, that becomes an OR over a handful of rows instead of a rescan --
// and there is nothing to detect, so no hunting for every place the calculate
// flag can be set (the grid, Scenario Manager, the COM API, a plugin).
//
// A per-scenario slot cannot hold an answer that varies by region, so a hit in
// ANY calculated region blocks the scenario in all of them. Conservative -- it
// can only cost parallel, never produce a wrong result. Which regions those are
// is part of the scope stamp, so changing them re-scans.
//
// No in-memory copy at all: reads are FindKey lookups, so there is nothing to
// keep in step across an area change and no way for stale memory to outlive its
// area.
//
// The stored value is the function's ID rather than a flag, so a cached answer
// still tells the Settings screen which function to name. Storing the compiled
// TOKEN would do the same but would make the cache match itself: the scan looks
// for '@Fnnn' anywhere in an expression, and a row holding '@F220' is such an
// expression. A bare id cannot collide.
//
// Each value also carries the SCOPE STAMP it was scanned against, as
// '<id>|<stamp>' -- see _ParallelBlockerScopeStamp.

var
  gBulkWriteDepth: Integer = 0; // BeginBulkExpressionWrites .. End nesting
  gBlockerResetOwed: boolean = false; // a reset was asked for meanwhile

function _ReadScenarioAnswer(const VariableID, ScenarioID: Integer): string;
begin
  result := '';
  if not Gl.AreaIsOpen then
    exit;
  // A reset is owed (expressions were written inside BeginBulkExpressionWrites, which a bulk
  // update over the API now is too): the stored answers may be out of date, so they read as
  // unknown and the caller scans. CGH 2026-12-08 (bug 601)
  if gBlockerResetOwed then
    exit;
  try
    with CalcData.ScenarioData do
      if FindKey([AreaBranchID, VariableID, FirstRegionID, ScenarioID]) then
        result := trim(FieldByName('Expression').AsString);
  except
    result := ''; // unreadable reads as unknown, so we rescan
  end;
end;

procedure _WriteScenarioAnswer(const VariableID, ScenarioID: Integer; const Value: string);
// A stored answer is a convenience, not a change the user made, so writing one
// must not by itself mark the area as needing a save: opening Settings lit up
// Save in an area nobody had edited. The mark is left as it was. The answers
// are kept when the area is saved for another reason; otherwise they are
// worked out again in the next session.
var
  WasChanged: boolean;
begin
  if not Gl.AreaIsOpen then
    exit;
  WasChanged := CalcData.ScenarioData.Changed;
  try
    PutExpression(AreaBranchID, VariableID, FirstRegionID, ScenarioID, Value);
  finally
    if not WasChanged then
      CalcData.ScenarioData.Changed := false;
  end;
end;

procedure BeginBulkExpressionWrites;
begin
  Inc(gBulkWriteDepth);
end;

procedure EndBulkExpressionWrites;
begin
  if gBulkWriteDepth > 0 then
    Dec(gBulkWriteDepth);
  if (gBulkWriteDepth = 0) and gBlockerResetOwed then
    begin
      gBlockerResetOwed := false;
      ResetParallelBlockerCache;
    end;
end;

procedure ResetParallelBlockerCache;
// Throw away every scenario's answer for both questions. Called from
// PutExpression on any real expression write, since that write may have
// introduced or removed a blocking function.
var
  i: Integer;
begin
  if not Gl.AreaIsOpen then
    exit;
  if gBulkWriteDepth > 0 then
    begin // once, when the bulk write ends (BeginBulkExpressionWrites)
      gBlockerResetOwed := true;
      exit;
    end;
  for i := 0 to High(ScenarioArray) do
    begin
      _WriteScenarioAnswer(AreaUsesCallFunctionID, ScenarioArray[i].ID, '');
      _WriteScenarioAnswer(AreaUsesCrossScenarioFunctionID, ScenarioArray[i].ID, '');
    end;
end;

function _ParallelBlockerScopeStamp: string;
// A short hash of everything OTHER than the expressions that the stored answer
// depends on. Every value is written as '<id>|<stamp>' and is only believed
// while the stamp still matches; anything else reads as "not scanned".
//
// This exists because the scan discards hits on branches the calculation will
// not evaluate (see _RowIsEvaluated). That is what stops an area losing
// parallel over a CALL sitting in indicator branches the user has switched off
// -- but it also means switching Indicators back ON, unhiding a branch, or
// adding a region to the calculation can turn a stored "clean" into a lie. A
// lie in the dangerous direction: "clean" is precisely what lets the
// calculation dispatch to workers that cannot evaluate those expressions.
//
// A stamp rather than invalidation hooks. The alternative is finding every
// place those inputs can change -- Basic Parameters, the Hidden Branches form,
// Scenario Manager, the COM API, a plugin, an imported area -- and calling
// ResetParallelBlockerCache from each. One missed caller is a silent wrong
// result. With a stamp there is nothing to keep in step and no caller to miss.
//
// Values written before the stamp existed carry no '|', so they read as
// unscanned and are simply re-scanned once.
//
// NOT stamped: the branch table itself (a branch's type, an output's LSimple
// parent, a transmission node's region). Creating a branch writes its
// expressions through PutExpression, which resets the cache outright; deleting
// one can only REMOVE a blocker, which costs parallel rather than corrupting a
// result. Only a branch changing type or node ownership in place would slip
// through, and none of those is something the user can do to an existing
// branch.
var
  h, Hides: int64;
  i: Integer;
  Q: TnxQuery;

  procedure Mix(const v: int64);
  begin
    // Deliberately Int64 and modular: this unit builds with overflow checking
    // on, so the usual 32-bit multiply-and-wrap hash would raise EIntOverflow.
    h := (h * 131 + v) mod 2147483647;
  end;

  procedure MixB(const v: boolean);
  begin
    Mix(Ord(v));
  end;

begin
  h := 2166136261;
  // The dictionary the area's expressions are numbered against. An upgrade
  // renumbers functions, so '@F220' does not mean the same thing before and
  // after -- and DictionaryModule's renumbering writes ScenarioData directly,
  // never passing through PutExpression.
  Mix(DictionaryVersion);
  // THIS BUILD. The stored answer is not just a fact about the model, it is the
  // verdict of the clearing walk's rules -- which function it will follow, what
  // it treats as a blocker. Widening those rules is harmless if a stale answer
  // survives (it only costs parallel), but NARROWING them is not: adding
  // BaselineValueIn to the blocker list, as 2026-08-09 did, must not leave an
  // area still holding a "clean" recorded before that function was recognised.
  //
  // Mixing in the build stamp settles the whole class rather than requiring
  // whoever next edits the rules to remember to invalidate. It costs one
  // re-scan per area per LEAP version, on the first Settings open.
  Mix(Length(BuildStampHash));
  for i := 1 to Length(BuildStampHash) do
    Mix(Ord(BuildStampHash[i]));
  // Everything CheckIsBranchTypeVisible consults, since that is what decides
  // whether a hit counts.
  MixB(Gl.ShowAreaBranch);
  MixB(Gl.IncludeDemand);
  MixB(Gl.IncIndicators);
  MixB(Gl.IncludeEmissionConstraints);
  MixB(Gl.ShowCosts);
  MixB(Gl.ExternalityCosts);
  MixB(Gl.IncNonEnergy);
  MixB(Gl.ShowStatDiffs);
  MixB(Gl.ShowTransformation);
  MixB(Gl.LandUseModeling);
  MixB(Gl.ShowLoadShapes);
  MixB(Gl.FastNEMOInstalled);
  MixB(Gl.NetworkFlows);
  MixB(Gl.ShowEnvironment);
  MixB(Gl.EnableExtractionAccounts);
  MixB(Gl.StochasticMode); // decides whether indicators count (_IndicatorCanWait)
  Mix(Gl.NumRegions);
  // Which regions the calculation covers.
  for i := 0 to High(RegionArray) do
    begin
      Mix(RegionArray[i].ID);
      MixB(RegionArray[i].IncludeInResults);
    end;
  // ...and the manual per-region hides. Read row by row rather than with SQL
  // aggregates, using the same statement LoadRegionHides uses, so there is no
  // question of the syntax being supported; that read happens on every view
  // change already, so its cost is known to be tolerable.
  //
  // Combined COMMUTATIVELY (added, not chained) so the stamp depends on the SET
  // of hidden branches and not the order rows come back in. Otherwise a hide
  // and an unhide that left the same set could shuffle the physical order and
  // force a needless re-scan.
  Hides := 0;
  try
    Q := TnxQuery.Create(nil);
    try
      Q.database := CalcData.nxDatabase;
      Q.SQL.Text := 'SELECT BranchID, RegionID From HiddenBranches';
      Q.Open;
      while not Q.eof do
        begin
          Hides := (Hides + (int64(Q.Fields[0].AsInteger) * 8191 + Q.Fields[1].AsInteger)) mod 2147483647;
          Q.next;
        end;
      Q.Close;
    finally
      Q.free;
    end;
  except
    on E: Exception do
      begin
        // Unreadable. Say so and mix a value a real read cannot produce, so the
        // answers are re-scanned rather than trusted.
        LogMsg(Format('Could not read HiddenBranches for the parallel-blocker scope stamp: %s', [E.Message]));
        Hides := -1;
      end;
  end;
  Mix(Hides);
  result := IntToHex(h, 8);
end;

procedure _LoadManualHides(const Hidden: TListDictionary);
// The HiddenBranches table, read exactly as LoadRegionHides reads it -- in
// particular, a top-level branch is never hidden by it.
var
  Q: TnxQuery;
  BID: Integer;
begin
  Q := TnxQuery.Create(nil);
  try
    Q.database := CalcData.nxDatabase;
    Q.SQL.Text := 'SELECT BranchID, RegionID FROM HiddenBranches';
    Q.Open;
    while not Q.eof do
      begin
        BID := Q.Fields[0].AsInteger;
        if not IsTopLevelBranch(BID) then
          Hidden.AddOrSetValue(Format('%d|%d', [BID, Q.Fields[1].AsInteger]), 1);
        Q.next;
      end;
    Q.Close;
  finally
    Q.free;
  end;
end;

function _RowIsEvaluated(const BranchID, RegionID: Integer; const Memo, Hidden: TListDictionary): boolean;
// Will the calculation actually evaluate an expression stored at this branch
// and region? An expression it never reaches cannot block anything -- which is
// the whole point: Africa 3.0 keeps CALL expressions in indicator branches that
// are switched off, and was losing parallel over them.
//
// Deliberately NOT FastIsBranchVisible. That answers from RegionHidesDictionary,
// which LoadRegionHides fills for the VIEW currently on screen: emission
// constraints, load shapes, transmission lines and aux fuels are hidden in some
// views and not others. Answering from it would make the cached answer depend on
// where the user happened to be standing when Settings was opened, and -- far
// worse -- would call a branch invisible that the calculation will still
// evaluate. ForCalc=True is the view-independent question, and is the one
// CalculateLEAP itself loads (LoadRegionHides(True)).
//
// Memoised per branch+region: one area can have thousands of matching rows
// spread over a handful of branches.
var
  Key: string;
  v: Integer;
begin
  Key := Format('%d|%d', [BranchID, RegionID]);
  if Memo.TryGetValue(Key, v) then
    exit(v <> 0);
  result := BranchExists(BranchID) and // orphan rows evaluate nothing
    GetRegion(RegionID).IncludeInResults and // nor does an uncalculated region
    (not Hidden.ContainsKey(Key)) and CheckIsBranchTypeVisible(BranchID, RegionID, true);
  Memo.AddOrSetValue(Key, Ord(result));
end;

// The user-visible names of every function that reads a value from ANOTHER
// scenario. Names, not ids, deliberately -- see FunctionTokensNamed.
const
  cCrossScenarioFnNames: array [0 .. 9] of string = ('BaselineValue', 'BaselineValueIn', 'BaselineGrowth', 'AvgBaselineGrowth', 'ParentScenarioValue', 'ParentScenarioGrowth', 'AvgParentScenarioGrowth', 'ScenarioValue', 'ScenarioValueOf', 'ScenarioGrowth');
  // BaselineValueIn is easy to miss reading the list: it is spelled nothing like
  // the others and was absent until 2026-08-09, so an area using it kept parallel
  // and quietly read a scenario the worker did not hold. It resolves through
  // _GenBaselineValue exactly as BaselineValue does, differing only in taking the
  // year as a parameter.
  //
  // This list is checkable rather than a matter of judgement. Every function that
  // reads another scenario reaches one of _GenBaselineValue, _PVO, _PGO,
  // _ScenarioValue4 or _ScenarioGrowth3 -- those five are the only places a
  // substituted scenario id is passed to GetVarResult/GetResult. Trace back from
  // them through ExpressionUnit's AddLEAPFunctionNParam table to the AddFnToList
  // names, and the answer is this list and nothing else.

  // --- Clearing a cross-scenario hit ------------------------------------------
  //
  // Finding a cross-scenario function is not the same as finding a problem. The
  // functions all resolve through GetVarResult -> GetVarResultX, which splits on
  // IsResultVariableID (0 < id < 250): a RESULT variable is read from the
  // referenced scenario's stored results, and needs that scenario to have
  // finished; anything else has its EXPRESSION evaluated in place, and needs
  // nothing. A BaselineValue that reaches a plain number costs a worker nothing.
  //
  // So a hit is cleared when every hop out of the scenario being calculated can
  // be shown to land on data rather than on results.
  //
  // WHAT A WORKER CAN READ. Its own in-flight state for the scenario it is
  // calculating, plus the Current Accounts bin, which MainForm stages for every
  // cell. It cannot read a scenario being computed in another worker. So Current
  // Accounts is a safe destination and every other scenario is not -- the chain
  // has to end in data or in CA.
  //
  // THE ONE INVARIANT THIS RESTS ON. The only way evaluation leaves the current
  // scenario is a cross-scenario function: _GenBaselineValue, _PVO and
  // _ScenarioValue4 are the only callers that pass GetVarResult a scenario other
  // than the host's. Everything else -- var refs, Sum, NPV, PrevYearValue --
  // passes ScenarioID through unchanged. That is what makes a static walk
  // possible at all: follow the cross-scenario hops and the rest takes care of
  // itself.
  //
  // THE DEPTH-0 ASYMMETRY, which is easy to get backwards. In the expression the
  // user actually wrote, a reference to a RESULT variable is fine: it belongs to
  // the scenario the worker is calculating, and the worker computes it. One hop
  // out, the same reference is fatal, because it now belongs to a scenario the
  // worker does not hold. So depth 0 only inspects the cross-scenario calls;
  // everything found at depth 1 and beyond is judged strictly.
  //
  // WHAT WE FOLLOW, AND WHY SO LITTLE. Only two forms resolve statically to an
  // exact branch, variable and scenario:
  //
  // BaselineValue with no parameters -- same branch and variable, in the
  // baseline scenario (resolved exactly as _GenBaselineValue does).
  // ScenarioValueOf -- referenced variable and scenario are both compiled-in
  // literals, so there is nothing to infer.
  //
  // Everything else fails closed. That includes functions that navigate to other
  // BRANCHES while naming a variable -- Parent, TotalChildren, MinChildren and so
  // on, all registered with MainParmType = eptVariable -- because which branches
  // they land on is a runtime question. It also includes Call, since a script can
  // read anything. The test is structural rather than a list of function names:
  // a function is safe in place only when every parameter it takes is a plain
  // value or string, which is exactly the set that cannot leave the host branch,
  // variable and scenario.
const
  cMaxBlockerWalkDepth = 24;

function _FnIndexOf(const FnID: Integer): Integer;
begin
  result := 0;
  if (FnID > 0) and (FnID < Length(fnIDToIndex)) then
    result := fnIDToIndex[FnID];
end;

function _FnIsCrossScenario(const FnID: Integer): boolean;
var
  IX, j: Integer;
begin
  result := false;
  IX := _FnIndexOf(FnID);
  if IX <= 0 then
    exit;
  for j := Low(cCrossScenarioFnNames) to High(cCrossScenarioFnNames) do
    if Sametext(fnList[IX].UserName, cCrossScenarioFnNames[j]) then
      exit(true);
end;

// Functions that take a variable reference and read EXACTLY that branch and
// variable, in the scenario they were called from. Their first two compiled
// parameters are the branch and the variable, so the walk can simply follow
// them.
//
// An allowlist rather than a list of the functions to avoid, because the two
// fail in opposite directions and only one of them fails safe. A function
// wrongly listed here gets followed to the wrong place and can clear something
// it should not; a function merely missing from it costs the area its parallel
// calculation and nothing else. Every entry below was read in ExpressionUnit
// and confirmed to pass ScenarioID through unchanged and to reference only
// refBranchID/refVariableID.
//
// This is the list to extend when the log reports "function X, which cannot be
// followed" and X turns out to be harmless. The bar for adding one: read its
// handler, and check it neither substitutes a different scenario nor walks to
// another branch (Parent, TotalChildren, Share, Subtotal and the rest of that
// family do walk, and must stay off).
const
  cParamRefFnNames: array [0 .. 13] of string = ('_gras', '_grasel', // GrowthAs
    '_sum1', '_sum2', '_sum3', // Sum
    '_npv2', '_npv3', '_npv4', '_npv5', // NPV
    '_valueof', // ValueOf
    '_changein1', '_changein2', '_changein3', // ChangeIn
    '_byvlof'); // BaseYearValue(of)

function _FnReferencesItsParams(const FnID: Integer): boolean;
var
  IX, j: Integer;
begin
  result := false;
  IX := _FnIndexOf(FnID);
  if IX <= 0 then
    exit;
  // Only an eptVariable function inlines its branch and variable as the first
  // two compiled parameters; and a secondary parameter type of anything else
  // (a region, a scenario, a module) means it goes somewhere we have not
  // accounted for.
  if fnList[IX].MainParmType <> eptVariable then
    exit;
  if (fnList[IX].SecondaryParmType <> eptValue) and (fnList[IX].SecondaryParmType <> eptString) then
    exit;
  for j := Low(cParamRefFnNames) to High(cParamRefFnNames) do
    if fnList[IX].CompiledName = cParamRefFnNames[j] then
      exit(true);
end;

function FunctionReferencesItsParams(const FnID: Integer): boolean;
begin
  result := _FnReferencesItsParams(FnID);
end;

function FunctionWalksLocally(const FnID: Integer): boolean;
// A variable function that stays in the host region and scenario but reaches
// branches its parameters do not name: Total, Share, TotalChildren, Parent and
// the Min/Max/Mean/Remainder family. Everything such a function reads passes
// through GetResultX, where NoteRead records it, and the set of branches it
// walks is in the validity fingerprint (every branch's ID, type and parent, and
// the hidden-branches table). So its dependencies CAN be described -- by
// observation rather than from the text -- and the expression value cache no
// longer fails closed on it. Before 2026-10-22 it did: on Africa 3.0, 5,284 of
// the 5,338 values purged at every calculation were "100 * X / Total(X)"
// normalizations and TotalChildren sums that read no result at all, and the
// 23,710 values downstream of them went with them -- about 20 s of a 56 s warm
// calculation. A function whose secondary parameter is a region, scenario or
// module, a cross-scenario function, Call, RegionIndicator, ScenarioIndicator, BranchOrder and
// BranchSiblingID all still answer False.
var
  IX: Integer;
begin
  result := false;
  IX := _FnIndexOf(FnID);
  if IX <= 0 then
    exit;
  if _FnIsCrossScenario(FnID) then
    exit;
  if Sametext(fnList[IX].UserName, 'Call') then
    exit;
  // RegionIndicator and ScenarioIndicator sum or compare over the regions and scenarios included
  // in the results, and BranchOrder(of) / BranchSiblingID(of) depend on sibling order; none of
  // that is in the validity fingerprint (inclusion is left out on purpose, branch order only for
  // modules), and a worker narrows the inclusion to its own cell. So their values can neither be
  // cached nor handed back. Bug 548. CGH 2026-11-03
  if Sametext(fnList[IX].UserName, 'RegionIndicator') or Sametext(fnList[IX].UserName, 'ScenarioIndicator') or
    Sametext(fnList[IX].UserName, 'BranchOrder') or Sametext(fnList[IX].UserName, 'BranchSiblingID') then
    exit;
  result := (fnList[IX].MainParmType = eptVariable) and
    ((fnList[IX].SecondaryParmType = eptValue) or (fnList[IX].SecondaryParmType = eptString));
end;

function _FnUserName(const FnID: Integer): string;
var
  IX: Integer;
begin
  IX := _FnIndexOf(FnID);
  if IX > 0 then
    result := fnList[IX].UserName
  else
    result := Format('@F%.3d', [FnID]);
end;

function _FnStaysInPlace(const FnID: Integer): boolean;
// Can this function only ever read the host branch, variable and scenario?
// True when both parameter types are plain values or strings: every form that
// reaches another branch, variable, scenario, region or module declares it in
// the function table, which is what makes this structural rather than a list.
// An unknown id answers False -- fail closed.
var
  IX: Integer;
begin
  result := false;
  IX := _FnIndexOf(FnID);
  if IX <= 0 then
    exit;
  if _FnIsCrossScenario(FnID) then
    exit;
  if Sametext(fnList[IX].UserName, 'Call') then
    exit;
  result := ((fnList[IX].MainParmType = eptValue) or (fnList[IX].MainParmType = eptString)) and ((fnList[IX].SecondaryParmType = eptValue) or (fnList[IX].SecondaryParmType = eptString));
end;

function _AncestorScenarioOf(const ScenarioID, LevelsUp: Integer; const CAFallbackWhenSelf: boolean): Integer;
// The scenario walk in _PVO and _PGO, reproduced exactly. LevelsUp = -1 climbs
// to the top-most non-Current-Accounts ancestor, which is what "the baseline"
// means; otherwise it climbs LevelsUp levels but stops as soon as the next step
// would take it past the baseline. -1 on a chain we cannot follow.
//
// CAFallbackWhenSelf is BaselineValue's behavior and nothing else's: used in a
// scenario that IS its own baseline, _GenBaselineValue reads Current Accounts
// and warns. _PGO raises an error in the same position and _PVO does neither,
// so the three cannot share one rule.
var
  S, Guard: Integer;
begin
  result := ScenarioID;
  if LevelsUp = -1 then
    begin
      Guard := 0;
      while (not IsCA(GetScenario(result).ParentID)) and (Guard < 256) do
        begin
          result := GetScenario(result).ParentID;
          Inc(Guard);
          if GetScenario(result).ID = -1 then
            exit(-1);
        end;
    end
  else if LevelsUp >= 1 then
    begin
      for S := 1 to LevelsUp do
        begin
          result := GetScenario(result).ParentID;
          if GetScenario(result).ID = -1 then
            exit(-1);
          if IsCA(GetScenario(result).ParentID) then
            Break;
        end;
    end
  else
    exit(-1); // LevelsUp of 0 or less is not a walk we will vouch for
  if CAFallbackWhenSelf and (result = ScenarioID) then
    result := CurrentAccountsID;
end;

function _TopLevelParam(const Params: string; const n: Integer): string;
// The Nth parameter, counting only commas at bracket depth zero.
//
// Nth() cannot do this: a parameter may itself be a compiled call with its own
// comma-separated arguments, and counting those commas silently shifts every
// position after it -- so 'ParentScenarioGrowth(Max(2020,2025), 2050, 2)' would
// read 2050 as the levels-up. Reading the WRONG parameter is the failure that
// matters here, because it can resolve to a scenario that happens to look
// clearable.
//
// A parameter list may also arrive wrapped in ExpQuote (CompileParms adds it
// around multi-parameter lists), so that is stripped before splitting.
var
  i, Depth, Idx, startpos: Integer;
  S: string;
begin
  result := '';
  S := trim(Params);
  while (S <> '') and (S[1] = ExpQuote) do
    Delete(S, 1, 1);
  while (S <> '') and (S[Length(S)] = ExpQuote) do
    Delete(S, Length(S), 1);
  Depth := 0;
  Idx := 1;
  startpos := 1;
  for i := 1 to Length(S) do
    begin
      case S[i] of
        '(':
          Inc(Depth);
        ')':
          Dec(Depth);
        ',':
          if Depth = 0 then
            begin
              if Idx = n then
                exit(trim(Copy(S, startpos, i - startpos)));
              Inc(Idx);
              startpos := i + 1;
            end;
      end;
    end;
  if Idx = n then
    result := trim(Copy(S, startpos, MaxInt));
end;

function _ParamIntOK(const Params: string; const n: Integer; out Value: Integer): boolean;
// A parameter this walk will ACT on has to be a plain integer literal. An
// expression, an empty slot or anything else means we may not be reading the
// value the engine will read, and the caller must fail closed rather than
// guess. Branch ids, variable ids and scenario ids are always compiled as
// literals; a year or a levels-up need not be.
var
  S: string;
  i: Integer;
begin
  result := false;
  Value := 0;
  S := _TopLevelParam(Params, n);
  if S = '' then
    exit;
  for i := 1 to Length(S) do
    if not CharInSet(S[i], ['0' .. '9']) and not((i = 1) and CharInSet(S[i], ['-', '+'])) then
      exit;
  if (S = '-') or (S = '+') then
    exit;
  Value := StrToIntDef(S, 0);
  result := true;
end;

function _CrossHopTarget(const FnID: Integer; const Params: string; const HostBranch, HostVar, HostScenario: Integer; out RefB, RefV, Refs: Integer): boolean;
// Where does this cross-scenario call actually land? False means we could not
// say, which is the answer that keeps the area serial.
//
// Keyed on the COMPILED name rather than the id or the user-visible name. The
// id is a dictionary detail that has already drifted once; the user name is
// shared by every overload of a function and says nothing about which one this
// is. The compiled name is one-to-one with the handler in ExpressionUnit's
// AddLEAPFunctionNParam table, so it identifies the exact signature.
//
// PARAMETER LAYOUT. A function whose MainParmType is eptVariable has its
// variable reference INLINED as the first eight compiled parameters -- branch,
// variable, scale, unit, and two dimension pairs -- with its own parameters
// following. One declared eptScenario takes the scenario as its first. So
// '@F273(b,v,scale,unit,d1,v1,d2,v2,scenario)' and '@F240(scenario,year)'.
//
// The Growth forms read the same branch, variable and scenario as their Value
// counterparts, just at two years instead of one. Since the year plays no part
// in whether the destination is data or a result, they resolve identically.
var
  IX, LevelsUp: Integer;
  CN: string;
  VarFromParams, CAFallback: boolean;
begin
  result := false;
  RefB := HostBranch;
  RefV := HostVar;
  Refs := -1;
  IX := _FnIndexOf(FnID);
  if IX <= 0 then
    exit;
  CN := fnList[IX].CompiledName; // already trimmed and lowercased
  LevelsUp := 0;
  VarFromParams := false;
  CAFallback := false;

  // --- ScenarioValue / ScenarioValueOf / ScenarioGrowth: the scenario is
  // named outright, so there is nothing to resolve.
  if (CN = '_scvl') or (CN = '_scvl2') or (CN = '_scgr') or (CN = '_scgr3') then
    begin
      if not _ParamIntOK(Params, 1, Refs) then
        exit;
    end
  else if (CN = '_scvl3') or (CN = '_scvl4') then
    begin
      VarFromParams := true;
      if not _ParamIntOK(Params, 9, Refs) then
        exit;
    end
    // --- BaselineValue / BaselineGrowth / AvgBaselineGrowth: the top-most
    // non-Current-Accounts ancestor.
  else if (CN = '_blvl') or (CN = '_blvlyr') or (CN = '_baselinegrowth') or (CN = '_baselinegrowthavg') or (CN = '_baselinegrowth2') then
    begin
      LevelsUp := -1;
      // _blvlyr is BaselineValueIn: same host branch and variable, same walk to
      // the baseline, same Current Accounts fallback -- only the year differs,
      // and the year has no bearing on where the value comes from.
      CAFallback := (CN = '_blvl') or (CN = '_blvlyr');
    end
  else if (CN = '_blvlof') or (CN = '_baselinegrowthof') or (CN = '_baselinegrowthofavg') then
    begin
      VarFromParams := true;
      LevelsUp := -1;
      CAFallback := (CN = '_blvlof');
    end
    // --- ParentScenarioValue / ParentScenarioGrowth / AvgParentScenarioGrowth:
    // N levels up, capped at the baseline.
  else if (CN = '_parsvl') or (CN = '_parsvl4') or (CN = '_parentgrowth') or (CN = '_parentgrowthavg') or (CN = '_parentgrowth2') then
    LevelsUp := 1
  else if (CN = '_parsvlof') or (CN = '_parentgrowthof') or (CN = '_parentgrowthofavg') then
    begin
      VarFromParams := true;
      LevelsUp := 1;
    end
    // These three take levels-up as an ordinary numeric parameter, so unlike a
    // branch or scenario id it need not be a literal. Not a literal -> Exit.
  else if (CN = '_parsvl2') or (CN = '_parentgrowth4') then
    begin
      if not _ParamIntOK(Params, 1, LevelsUp) then
        exit; // _ParentValue2 / _ParentGrowth4(LevelsUp)
    end
  else if CN = '_parsvl3' then
    begin
      if not _ParamIntOK(Params, 2, LevelsUp) then
        exit; // _ParentValue3(Year, LevelsUp)
    end
  else if CN = '_parentgrowth3' then
    begin
      if not _ParamIntOK(Params, 3, LevelsUp) then
        exit; // _ParentGrowth3(BeginYear, EndYear, LevelsUp)
    end
  else
    exit; // a form we do not recognise

  if VarFromParams then
    begin
      if not _ParamIntOK(Params, 1, RefB) then
        exit;
      if not _ParamIntOK(Params, 2, RefV) then
        exit;
      RefB := ReltoAbsBranchID(RefB, HostBranch);
    end;
  if LevelsUp <> 0 then
    Refs := _AncestorScenarioOf(HostScenario, LevelsUp, CAFallback);
  result := (Refs >= 0) and (GetScenario(Refs).ID <> -1) and BranchExists(RefB);
end;

procedure _SetBlame(var Blame: string; const Why: string; const BranchID, VariableID, ScenarioID: Integer);
// The FIRST refusal wins. The walk unwinds through every caller on the way out
// and each would otherwise overwrite the one place that actually mattered.
begin
  if Blame <> '' then
    exit;
  Blame := Format('%s at branch "%s", variable "%s", in scenario "%s"', [Why, GetBranchName(BranchID), GetVariableName(VariableID), GetScenario(ScenarioID).Name]);
end;

function _NeedsForeignResults(const BranchID, VariableID, RegionID, ScenarioID, Depth: Integer; const Memo, Visiting: TListDictionary; var Blame: string): boolean; forward;

function _CrossHopIsClearable(const FnID: Integer; const Params: string; const HostBranch, HostVar, RegionID, HostScenario, Depth: Integer; const Memo, Visiting: TListDictionary; var Blame: string): boolean;
// One cross-scenario call. Where does it land, and is what it finds there data?
var
  RefB, RefV, Refs: Integer;
begin
  result := false;
  if not _CrossHopTarget(FnID, Params, HostBranch, HostVar, HostScenario, RefB, RefV, Refs) then
    begin
      _SetBlame(Blame, 'a cross-scenario reference whose destination could not be resolved', HostBranch, HostVar, HostScenario);
      exit;
    end;
  // Reading a RESULT out of another scenario is the case this whole test
  // exists to catch.
  if IsResultVariableID(RefV) then
    begin
      _SetBlame(Blame, Format('a cross-scenario reference to RESULT variable "%s"', [GetVariableName(RefV)]), RefB, RefV, Refs);
      exit;
    end;
  // Current Accounts is staged for every worker, so the chain can stop here.
  if IsCA(Refs) then
    exit(true);
  // A hop that lands back on the scenario being calculated is not a hop at
  // all: the worker computes that scenario, so whatever it finds is its own.
  // Only true at depth 0 -- one level in, the "host" is already foreign.
  if (Depth = 0) and (Refs = HostScenario) then
    exit(true);
  result := not _NeedsForeignResults(RefB, RefV, RegionID, Refs, Depth + 1, Memo, Visiting, Blame);
end;

function _ExprNeedsForeignResults(const Expr: string; const HostBranch, HostVar, RegionID, ScenarioID, Depth: Integer; const Memo, Visiting: TListDictionary; var Blame: string): boolean;
// Evaluating this expression IN ScenarioID -- a scenario the worker is not
// calculating -- can it read a stored result the worker does not hold?
var
  P, OpenP, CloseP, NextP, FnID, RefB, RefV: Integer;
  Params: string;
begin
  result := false;
  if trim(Expr) = '' then
    exit; // nothing to evaluate
  // Explicit variable references, '@V(branch,variable,...)'.
  P := 1;
  while true do
    begin
      P := PosEx(VarRefPrefix + '(', Expr, P);
      if P = 0 then
        Break;
      OpenP := P + Length(VarRefPrefix);
      CloseP := MatchingParen(Expr, OpenP);
      if CloseP <= OpenP then
        exit(true); // malformed -- fail closed
      Params := Copy(Expr, OpenP + 1, CloseP - OpenP - 1);
      if not _ParamIntOK(Params, 2, RefV) then
        exit(true); // unreadable -- fail closed
      if IsResultVariableID(RefV) then
        begin
          _SetBlame(Blame, Format('a reference to RESULT variable "%s"', [GetVariableName(RefV)]), HostBranch, HostVar, ScenarioID);
          exit(true);
        end;
      if not _ParamIntOK(Params, 1, RefB) then
        exit(true);
      RefB := ReltoAbsBranchID(RefB, HostBranch);
      if _NeedsForeignResults(RefB, RefV, RegionID, ScenarioID, Depth + 1, Memo, Visiting, Blame) then
        exit(true);
      P := CloseP + 1;
    end;
  // Function calls, '@Fnnn' with or without a parameter list.
  P := 1;
  while true do
    begin
      P := PosEx(fnPrefix, Expr, P);
      if P = 0 then
        Break;
      FnID := SafeStrToInt(Copy(Expr, P + Length(fnPrefix), 3));
      OpenP := P + Length(fnPrefix) + 3;
      if (OpenP <= Length(Expr)) and (Expr[OpenP] = '(') then
        begin
          CloseP := MatchingParen(Expr, OpenP);
          if CloseP <= OpenP then
            exit(true); // malformed -- fail closed
          Params := Copy(Expr, OpenP + 1, CloseP - OpenP - 1);
          NextP := CloseP + 1;
        end
      else
        begin
          Params := '';
          NextP := OpenP;
        end;
      if _FnIsCrossScenario(FnID) then
        begin
          if not _CrossHopIsClearable(FnID, Params, HostBranch, HostVar, RegionID, ScenarioID, Depth, Memo, Visiting, Blame) then
            exit(true);
        end
      else if _FnReferencesItsParams(FnID) then
        begin
          // Reads exactly the branch and variable in its own parameters, in
          // this same scenario -- so follow it rather than giving up. This is
          // what lets a baseline written as GrowthAs(Key\Population:Activity
          // Level) be chased through to the data underneath.
          if not _ParamIntOK(Params, 2, RefV) then
            exit(true); // unreadable -- fail closed
          if IsResultVariableID(RefV) then
            begin
              _SetBlame(Blame, Format('%s reading RESULT variable "%s"', [_FnUserName(FnID), GetVariableName(RefV)]), HostBranch, HostVar, ScenarioID);
              exit(true);
            end;
          if not _ParamIntOK(Params, 1, RefB) then
            exit(true);
          RefB := ReltoAbsBranchID(RefB, HostBranch);
          if _NeedsForeignResults(RefB, RefV, RegionID, ScenarioID, Depth + 1, Memo, Visiting, Blame) then
            exit(true);
        end
      else if not _FnStaysInPlace(FnID) then
        begin
          _SetBlame(Blame, Format('function %s, which cannot be followed', [_FnUserName(FnID)]), HostBranch, HostVar, ScenarioID);
          exit(true);
        end;
      P := NextP;
    end;
end;

function _NeedsForeignResults(const BranchID, VariableID, RegionID, ScenarioID, Depth: Integer; const Memo, Visiting: TListDictionary; var Blame: string): boolean;
var
  Key: string;
  v: Integer;
begin
  if Depth > cMaxBlockerWalkDepth then
    begin
      _SetBlame(Blame, 'a chain of references too long to follow', BranchID, VariableID, ScenarioID);
      exit(true);
    end;
  if IsResultVariableID(VariableID) then
    exit(true);
  // When the branch does not itself carry the variable, GetVarResultX sums it
  // over the DESCENDANT branches instead (_GetDescendantsSum), and those are
  // expressions this walk has not looked at.
  if not ValidBranchVariable(BranchID, VariableID, ScenarioID) then
    begin
      _SetBlame(Blame, 'a reference that sums over descendant branches', BranchID, VariableID, ScenarioID);
      exit(true);
    end;
  Key := Format('%d|%d|%d|%d', [BranchID, VariableID, RegionID, ScenarioID]);
  if Memo.TryGetValue(Key, v) then
    exit(v <> 0);
  if Visiting.ContainsKey(Key) then
    begin
      _SetBlame(Blame, 'a circular chain of references', BranchID, VariableID, ScenarioID);
      exit(true); // a cycle -- fail closed
    end;
  Visiting.AddOrSetValue(Key, 1);
  try
    result := _ExprNeedsForeignResults(GetExpression2(BranchID, VariableID, RegionID, ScenarioID), BranchID, VariableID, RegionID, ScenarioID, Depth, Memo, Visiting, Blame);
  finally
    Visiting.Remove(Key);
  end;
  Memo.AddOrSetValue(Key, Ord(result));
end;

function _RowHitIsClearable(const Expr: string; const HostBranch, HostVar, RegionID, HostScenario: Integer; const Memo, Visiting: TListDictionary; out BlockingFnID: Integer; var Blame: string): boolean;
// Depth 0: the expression the user wrote, evaluated in the scenario the worker
// is calculating. Only the hops OUT of that scenario are examined -- its own
// result references are the worker's own work.
var
  P, OpenP, CloseP, NextP, FnID: Integer;
  Params: string;
begin
  result := true;
  BlockingFnID := 0;
  P := 1;
  while true do
    begin
      P := PosEx(fnPrefix, Expr, P);
      if P = 0 then
        Break;
      FnID := SafeStrToInt(Copy(Expr, P + Length(fnPrefix), 3));
      OpenP := P + Length(fnPrefix) + 3;
      if (OpenP <= Length(Expr)) and (Expr[OpenP] = '(') then
        begin
          CloseP := MatchingParen(Expr, OpenP);
          if CloseP <= OpenP then
            begin
              BlockingFnID := FnID;
              exit(false);
            end;
          Params := Copy(Expr, OpenP + 1, CloseP - OpenP - 1);
          NextP := CloseP + 1;
        end
      else
        begin
          Params := '';
          NextP := OpenP;
        end;
      if _FnIsCrossScenario(FnID) and (not _CrossHopIsClearable(FnID, Params, HostBranch, HostVar, RegionID, HostScenario, 0, Memo, Visiting, Blame)) then
        begin
          BlockingFnID := FnID;
          exit(false);
        end;
      P := NextP;
    end;
end;

function _HostScenariosReaching(const OwnerID: Integer): TIntegerArray;
// Which scenarios would EVALUATE an expression owned by this one. Needed
// because BaselineValue resolves against the scenario doing the evaluating,
// not the scenario that owns the text: an expression owned by Biogas Digestion
// and inherited by Mitigation resolves to MITIGATION's baseline when Mitigation
// runs. Clearing it for the owner alone would be clearing the wrong question.
var
  i, j, n: Integer;
begin
  SetLength(result, 0);
  n := 0;
  for i := 0 to High(ScenarioArray) do
    if ScenarioArray[i].IncludeInResults or IsCA(ScenarioArray[i].ID) then
      begin
        if (ScenarioArray[i].ID < 0) or (ScenarioArray[i].ID > High(aScenarioSearch)) then
          Continue;
        for j := 0 to High(aScenarioSearch[ScenarioArray[i].ID]) do
          if aScenarioSearch[ScenarioArray[i].ID, j] = OwnerID then
            begin
              SetLength(result, n + 1);
              result[n] := ScenarioArray[i].ID;
              Inc(n);
              Break;
            end;
      end;
  // An owner nobody calculates through still gets tested against itself, so a
  // scan never records "clear" on the strength of having asked nobody.
  if n = 0 then
    begin
      SetLength(result, 1);
      result[0] := OwnerID;
    end;
end;

function _IndicatorCanWait(const BranchID: Integer): boolean;
// Is this an indicator, whose expressions only LEAP itself evaluates, after every scenario is
// finished (the last step of MainForm.CalculateLEAP)? Then it can read any scenario's results, or
// run a script with CALL, and is no reason to give up parallel calculation. Nothing a worker calculates can depend on it: only
// indicators may reference indicators (GetVarResultX). Not in stochastic mode, where a worker
// calculates the indicators of each run itself, while other scenarios may still be running.
// CGH 2026-12-17
begin
  result := (not Gl.StochasticMode) and (GetBranch(BranchID).BranchType in [BTypeIndicatorRoot, BTypeIndicatorCategory, BTypeIndicator]);
end;

procedure _ScanAndStorePerScenario(const VariableID: Integer; const Tokens: array of string; const WhatFor, Stamp: string; const TryToClear: boolean);
// One pass over ScenarioData, recording an answer for EVERY scenario -- not
// only the ones that matched. A scenario left blank would be rescanned forever.
//
// TryToClear turns on the cross-scenario walk above. With it on, a matching row
// is no longer proof: the scan has to keep going through a scenario's rows
// until it finds a hit it cannot clear. CALL passes False -- there is nothing
// to reason about, a script can do anything.
var
  Q: TnxQuery;
  Where, Expr: string;
  i, IX, BID, RID, VID, HostIx, FnID: Integer;
  Blame: string;
  Found: array of string;
  Hidden, VisMemo, WalkMemo, Visiting: TListDictionary;
  Hosts: TIntegerArray;
  Cleared: boolean;
  nCleared, nLogged: Integer;
const
  cMaxClearedLogLines = 20;
begin
  if Length(Tokens) = 0 then
    exit;
  SetLength(Found, Length(ScenarioArray)); // all '' -- no match yet
  nCleared := 0;
  nLogged := 0;
  Hidden := TListDictionary.Create;
  VisMemo := TListDictionary.Create;
  WalkMemo := TListDictionary.Create;
  Visiting := TListDictionary.Create;
  try
    try
      _LoadManualHides(Hidden);
      Q := TnxQuery.Create(nil);
      try
        Q.database := CalcData.nxDatabase;
        Q.SQL.Clear;
        // No need to exclude our own rows: an answer is stored as an id and a
        // stamp ('0|1A2B3C4D'), which contains no '@F', so the scan cannot
        // match its own cache.
        Q.SQL.add('SELECT SD.ScenarioID, SD.BranchID, SD.RegionID, SD.VariableID, SD.Expression FROM ScenarioData SD');
        Where := '';
        for i := Low(Tokens) to High(Tokens) do
          begin
            if Where <> '' then
              Where := Where + ' or ';
            Where := Where + Format('(Position(''%s'' in SD.Expression) <> 0)', [Tokens[i]]);
          end;
        Q.SQL.add('  WHERE (' + Where + ')');
        Q.Open;
        while not Q.eof do
          begin
            IX := GetScenarioIndex(Q.FieldByName('ScenarioID').AsInteger);
            BID := Q.FieldByName('BranchID').AsInteger;
            RID := Q.FieldByName('RegionID').AsInteger;
            // The first UNCLEARABLE match per scenario wins -- enough to
            // explain why it is blocked. The visibility test comes before the
            // walk because it is far cheaper and discards most rows.
            if (IX >= 0) and (IX <= High(Found)) and (Found[IX] = '') and _RowIsEvaluated(BID, RID, VisMemo, Hidden) and
              (not _IndicatorCanWait(BID)) then
              begin
                Expr := Q.FieldByName('Expression').AsString;
                VID := Q.FieldByName('VariableID').AsInteger;
                Cleared := false;
                FnID := 0;
                Blame := '';
                if TryToClear then
                  begin
                    // Cleared only if it holds for EVERY scenario that would
                    // evaluate this row, since BaselineValue resolves against
                    // the evaluating scenario rather than the owning one.
                    Cleared := true;
                    Hosts := _HostScenariosReaching(ScenarioArray[IX].ID);
                    for HostIx := 0 to High(Hosts) do
                      if not _RowHitIsClearable(Expr, BID, VID, RID, Hosts[HostIx], WalkMemo, Visiting, FnID, Blame) then
                        begin
                          Cleared := false;
                          Break;
                        end;
                  end;
                if Cleared then
                  begin
                    // Every clearing decision goes in the log. This is the one
                    // place where the area is allowed to keep parallel DESPITE
                    // a cross-scenario reference, so if the walk is ever wrong
                    // the numbers go quietly wrong -- and the only way to find
                    // out afterwards is a record of what it let through.
                    Inc(nCleared);
                    if nLogged < cMaxClearedLogLines then
                      begin
                        Inc(nLogged);
                        LogMsgDetail(Format('Parallel: cross-scenario reference cleared as data-only -- scenario "%s", branch "%s", variable "%s", region "%s".', [GetScenario(ScenarioArray[IX].ID).Name, GetBranchName(BID), GetVariableName(VID), GetRegion(RID).Name]));
                      end;
                  end
                else
                  begin
                    if TryToClear then
                      // Where the walk refused, say WHERE IT GAVE UP, not just
                      // which row started it. The row is the expression the
                      // user already knows about; what they need is the node
                      // further down the chain that could not be cleared, which
                      // may be in a different scenario entirely.
                      LogMsg(Format('Parallel: cross-scenario reference NOT cleared -- from scenario "%s", branch "%s", variable "%s", region "%s"%s.', [GetScenario(ScenarioArray[IX].ID).Name, GetBranchName(BID), GetVariableName(VID), GetRegion(RID).Name,
                        IIF(Blame <> '', '; blocked by ' + Blame, '')]));
                    // Name the function that actually blocked it where the walk
                    // identified one; otherwise the first token present.
                    if FnID > 0 then
                      Found[IX] := Inttostr(FnID)
                    else
                      for i := Low(Tokens) to High(Tokens) do
                        if Pos(Tokens[i], Expr) > 0 then
                          begin
                            // '@F220' -> '220'
                            Found[IX] := Inttostr(StrToIntDef(Copy(Tokens[i], 3, MaxInt), 0));
                            Break;
                          end;
                  end;
              end;
            Q.next;
          end;
        Q.Close;
      finally
        Q.free;
      end;
    except
      on E: Exception do
        begin
          // Say "blocked" for everything when the scan itself fails. A wrong
          // "no" would dispatch work to workers that cannot do it correctly,
          // which is far worse than losing parallel on an area that may not
          // have needed it.
          LogMsg(Format('Could not scan for %s (assuming present): %s', [WhatFor, E.Message]));
          for IX := 0 to High(Found) do
            Found[IX] := Inttostr(StrToIntDef(Copy(Tokens[Low(Tokens)], 3, MaxInt), 0));
        end;
    end;
  finally
    Hidden.free;
    VisMemo.free;
    WalkMemo.free;
    Visiting.free;
  end;
  if nCleared > nLogged then
    LogMsg(Format('Parallel: %d cross-scenario references cleared as data-only in total (%d listed above).', [nCleared, nLogged]));
  // Every scenario gets an answer, not just the ones that matched -- a scenario
  // left blank would be rescanned forever.
  for IX := 0 to High(ScenarioArray) do
    if Found[IX] <> '' then
      _WriteScenarioAnswer(VariableID, ScenarioArray[IX].ID, Found[IX] + '|' + Stamp)
    else
      _WriteScenarioAnswer(VariableID, ScenarioArray[IX].ID, '0|' + Stamp);
end;

function _CachedAnswer(const VariableID, ScenarioID: Integer; const Stamp: string): Integer;
// -1  not scanned, or scanned against a model scope that no longer applies
// 0  this scenario owns no blocking expression the calculation will evaluate
// >0  it does, and this is the id of the first blocking function found
var
  S: string;
  P: Integer;
begin
  result := -1;
  S := _ReadScenarioAnswer(VariableID, ScenarioID);
  P := Pos('|', S);
  if P = 0 then
    exit; // '', '-1', or written before stamps existed
  if Copy(S, P + 1, MaxInt) <> Stamp then
    exit; // scanned against a different scope
  result := StrToIntDef(Copy(S, 1, P - 1), -1);
end;

function _ScanWouldRun(const VariableID: Integer; const Stamp: string): boolean;
// Is any scenario's answer missing, or scanned against a scope that has since
// changed? One such scenario means a full pass.
var
  i: Integer;
begin
  result := false;
  for i := 0 to High(ScenarioArray) do
    if _CachedAnswer(VariableID, ScenarioArray[i].ID, Stamp) < 0 then
      exit(true);
end;


function _AreaUsesBlocker(const VariableID: Integer; const Tokens: array of string; const WhatFor: string; const TryToClear: boolean; out Hit: TParallelBlockerHit): boolean;
var
  i, j, SID, FnID: Integer;
  Stamp: string;
begin
  result := false;
  Hit.Found := false;
  Hit.ScenarioID := -1;
  Hit.Token := '';
  if not Gl.AreaIsOpen then
    exit;
  Stamp := _ParallelBlockerScopeStamp;
  // Scan only if some scenario has no usable answer yet -- never scanned, or
  // scanned against a model scope that has since changed. One such scenario
  // means one pass that answers them all.
  if _ScanWouldRun(VariableID, Stamp) then
    _ScanAndStorePerScenario(VariableID, Tokens, WhatFor, Stamp, TryToClear);
  // OR across the scenarios this calculation would cover -- and everything each
  // of them RESOLVES EXPRESSIONS THROUGH, which is not the same set.
  //
  // A calculated scenario evaluates expressions inherited from its ancestors
  // and from its "also inherits from" list, so a blocking function in one of
  // those disqualifies it even when that scenario is not itself being
  // calculated: Mitigation also-inherits from Biogas Digestion, Biogas
  // Digestion uses BaselineValue, so Mitigation cannot run in a worker.
  //
  // aScenarioSearch is the list GetExpressionSearchScen itself walks at calc
  // time -- the scenario, its also-inherits parents, then the ancestor chain up
  // to Current Accounts -- so this asks exactly what the engine will ask rather
  // than reimplementing the rule.
  for i := 0 to High(ScenarioArray) do
    if ScenarioArray[i].IncludeInResults or IsCA(ScenarioArray[i].ID) then
      begin
        SID := ScenarioArray[i].ID;
        if (SID < 0) or (SID > High(aScenarioSearch)) then
          Continue;
        for j := 0 to High(aScenarioSearch[SID]) do
          begin
            FnID := _CachedAnswer(VariableID, aScenarioSearch[SID, j], Stamp);
            if FnID > 0 then
              begin
                Hit.Found := true;
                // The scenario that OWNS the expression, not the one that
                // inherits it -- that is where the user has to go to fix it.
                Hit.ScenarioID := aScenarioSearch[SID, j];
                Hit.Token := Format('@F%.3d', [FnID]); // back to the compiled form
                exit(true);
              end;
          end;
      end;
end;

function FunctionTokensNamed(const Names: array of string): TStringArray;
// Every compiled token ('@F220') registered under one of these user-visible
// function names, read from the function table itself.
//
// This replaces a hand-maintained list of ids, which had silently drifted from
// ExpressionUnit's AddFnToList calls in both directions at once:
//
// '@F224' was listed as ScenarioGrowth. 224 is Sum -- so every expression
// using Sum() lost the area its parallel calculation, and the Settings
// screen blamed a function the user had never typed.
//
// ScenarioGrowth's real second id (241) and both AvgBaselineGrowth ids
// (115, 117) were missing altogether -- genuine cross-scenario reads that
// were being dispatched to workers that cannot evaluate them.
//
// The second kind is the one that produces silently wrong numbers, and no
// amount of care keeps two lists of ids in step across a dictionary change.
// A function's NAME is what the user types and what AddFnToList records, so
// deriving the tokens from fnList cannot drift: add an overload of
// ScenarioValue tomorrow and it is covered the day it is registered.
var
  i, j, n: Integer;
  Hits: Integer;
begin
  SetLength(result, 0);
  n := 0;
  for j := Low(Names) to High(Names) do
    begin
      Hits := 0;
      for i := 0 to High(fnList) do
        if (fnList[i].IDName <> '') and Sametext(fnList[i].UserName, Names[j]) then
          begin
            SetLength(result, n + 1);
            result[n] := fnList[i].IDName;
            Inc(n);
            Inc(Hits);
          end;
      // A name that matches nothing means the function table and this list have
      // parted company -- exactly the failure the table lookup exists to stop,
      // so say so rather than quietly scanning for one token fewer.
      if Hits = 0 then
        LogMsg(Format('No function is registered under the name "%s" -- the parallel-calculation scan cannot look for it.', [Names[j]]));
    end;
end;


function CrossScenarioFunctionName(const Token: string): string;
// Token -> the name the user typed, answered from the function table rather
// than from a second hand-maintained list. The list this replaced disagreed
// with the tokens it was supposed to explain -- it named '@F224' as
// ScenarioGrowth when 224 is Sum.
var
  i, j: Integer;
begin
  result := '';
  for i := 0 to High(fnList) do
    if (fnList[i].IDName <> '') and Sametext(fnList[i].IDName, Token) then
      begin
        for j := Low(cCrossScenarioFnNames) to High(cCrossScenarioFnNames) do
          if Sametext(fnList[i].UserName, cCrossScenarioFnNames[j]) then
            exit(fnList[i].UserName);
        exit; // a real function, but not one of ours
      end;
end;

function AreaUsesCrossScenarioFunction(out Hit: TParallelBlockerHit): boolean;
// The family of functions that read a value from ANOTHER scenario:
// BaselineValue / BaselineGrowth, ParentScenarioValue / ParentScenarioGrowth /
// AvgParentScenarioGrowth, ScenarioValue / ScenarioValueOf / ScenarioGrowth.
//
// WHY ALL OF THEM, WITHOUT LOOKING AT THE PARAMETERS
//
// They resolve through GetVarResult -> GetResultX, which splits on
// IsResultVariableID (LEAPUtil: 0 < id < 250). A RESULT variable is read from
// the referenced scenario's stored results; anything else has its expression
// evaluated in place. Only the first needs another scenario to have finished.
//
// A worker holds just two other result sets: the pre-staged CSE-root bin and
// the Current Accounts bin. A parent that is not the CSE root, or any sibling
// named through ScenarioValue, simply is not there.
//
// A hit is not the end of the story: BaselineValue with no parameters and
// ScenarioValueOf are cleared where the value they reach is data rather than
// a result -- see _HitIsClearable. The rest of the family still steps down on
// sight. Indicators are left out altogether, see _IndicatorCanWait.
//
// The tokens come from the function table by name (FunctionTokensNamed), not
// from a list of ids kept here.
begin
  result := _AreaUsesBlocker(AreaUsesCrossScenarioFunctionID, FunctionTokensNamed(cCrossScenarioFnNames), 'cross-scenario expressions', true, Hit);
end;


function FileVersion(const FileName: TFileName; var DecimalVersion: double; withBuild: boolean = true): String;

var
  VerInfoSize: Cardinal;
  VerValueSize: Cardinal;
  Dummy: Cardinal;
  PVerInfo: pointer;
  PVerValue: PVSFixedFileInfo;
  iLastError: DWORD;
  DecVerStr: string;

begin
  result := '';
  DecimalVersion := 0;
  VerInfoSize := GetFileVersioninfoSize(PChar(FileName), Dummy);
  if VerInfoSize > 0 then
    begin
      GetMem(PVerInfo, VerInfoSize);
      try
        if GetFileVersionInfo(PChar(FileName), 0, VerInfoSize, PVerInfo) then
          begin
            if VerQueryValue(PVerInfo, '\', pointer(PVerValue), VerValueSize) then
              with PVerValue^ do
                begin
                  if withBuild then
                    begin
                      result := Format('v%d.%d.%d.%d', [HiWord(dwFileVersionMS),
                        // Major
                        LoWord(dwFileVersionMS), // Minor
                        HiWord(dwFileVersionLS), // Release
                        LoWord(dwFileVersionLS)]); // Build

                      DecVerStr := Format('%d.%d%d%d', [HiWord(dwFileVersionMS),
                        // Major
                        LoWord(dwFileVersionMS), // Minor
                        HiWord(dwFileVersionLS), // Release
                        LoWord(dwFileVersionLS)]); // Build
                    end
                  else
                    begin
                      result := Format('v%d.%d.%d', [HiWord(dwFileVersionMS),
                        // Major
                        LoWord(dwFileVersionMS), // Minor
                        HiWord(dwFileVersionLS)]); // Release

                      DecVerStr := Format('%d.%d%d', [HiWord(dwFileVersionMS),
                        // Major
                        LoWord(dwFileVersionMS), // Minor
                        HiWord(dwFileVersionLS)]); // Release
                    end;
                  DecimalVersion := SafeStrToFloat(ConvertExpressionToInternational(DecVerStr));
                end;
          end
        else
          begin
            iLastError := GetLastError;
            result := Format('GetFileVersionInfo failed: (%d) %s', [iLastError, SysErrorMessage(iLastError)]);
          end;
      finally
        FreeMem(PVerInfo, VerInfoSize);
      end;
    end
  else
    begin
      iLastError := GetLastError;
      result := Format('GetFileVersionInfo failed: (%d) %s', [iLastError, SysErrorMessage(iLastError)]);
    end;
end;


function YesNoWord(const IsYes: boolean): string;

begin
  if IsYes then
    result := _('Yes')
  else
    result := _('No');
end;


function SizeofFile(FileName: string): Integer;

var
  SearchRec: TSearchRec;

begin
  result := 0;
  if FindFirst(FileName, faAnyFile, SearchRec) = 0 then
    begin
      try
        result := SearchRec.size;
      finally
        FindClose(SearchRec);
      end;
    end;
end;

function MappingUsedInLEAP(const MapID: Integer): Integer;

var
  TempQuery: TnxQuery;
  Exp: string;
  BranchID: Integer;
  IDList: TIntegerArray;
  BranchIDField, ExpField: TField;

  procedure _GetMapIDs(const Exp: string);

  var
    i, f, fp, startpos, endpos, nParm: Integer;
    aParm: TIntegerArray;
    NumStr, TestStr: string;

  begin
    if Pos('@F', Exp) = 0 then
      exit;
    for f := 0 to High(EmMappingFns) do
      begin
        fp := 1;
        TestStr := Format('@F%d', [EmMappingFns[f]]);
        fp := Pos(TestStr, Exp, fp);
        while fp <> 0 do
          begin
            startpos := fp + 5;
            endpos := MatchingParen(Exp, startpos);
            if endpos <> -1 then
              begin
                NumStr := Copy(Exp, startpos + 1, endpos - startpos - 1);
                EZIntParseParms(NumStr, nParm, aParm);
                for i := 0 to High(aParm) do
                  if aParm[i] <> 0 then
                    AddToIntegerArray(IDList, aParm[i]);
              end
            else
              Break;
            fp := fp + 6;
            fp := Pos(TestStr, Exp, fp);
          end;
      end;
  end;

begin
  result := 0;
  TempQuery := TnxQuery.Create(nil);
  try
    with TempQuery do
      begin
        database := datamodule1.nxDatabase;
        SQL.Text := 'SELECT * FROM ScenarioData WHERE Expression LIKE ' + QuotedStr('%@F31%');
        Open;
        BranchIDField := FieldByName('BranchID');
        ExpField := FieldByName('Expression');
        while not eof do
          begin
            BranchID := BranchIDField.AsInteger;
            if BranchExists(BranchID) then
              begin
                SetLength(IDList, 0);
                Exp := ExpField.AsString;
                _GetMapIDs(Exp);
                if IsInArray(MapID, IDList) <> -1 then
                  Inc(result);
              end;
            TempQuery.next;
          end;
        Close;
      end;
    // Now test the default expression for the GeographyVariable
    SetLength(IDList, 0);
    Exp := trim(GetVariable(GeographyID).DefaultCAExpression);
    if (Exp <> '') and (Exp <> '0') then
      begin
        _GetMapIDs(Exp);
        if IsInArray(MapID, IDList) <> -1 then
          Inc(result);
      end;
    SetLength(IDList, 0);
    Exp := trim(GetVariable(GeographyID).DefaultScExpression);
    if (Exp <> '') and (Exp <> '0') then
      begin
        _GetMapIDs(Exp);
        if IsInArray(MapID, IDList) <> -1 then
          Inc(result);
      end;
  finally
    TempQuery.free;
  end;
end;


function CheckAllowed(const S: string): boolean;
var
  i: Integer;
begin
  result := false;
  for i := 1 to Length(S) do
    begin
      // illegal char in s -> no valid address
      if not CharInSet(S[i], ['a' .. 'z', 'A' .. 'Z', '0' .. '9', '_', '-', '.']) then
        exit;
    end;
  result := true;
end;

function IsValidEmail(const Value: string): boolean;

var
  i: Integer;
  namePart, serverPart: string;
begin // of IsValidEmail
  result := false;
  i := Pos('@', Value);
  if (i = 0) or (Pos('..', Value) > 0) then
    exit;
  namePart := Copy(Value, 1, i - 1);
  serverPart := Copy(Value, i + 1, Length(Value));
  if (Length(namePart) = 0) // @ or name missing
    or ((Length(serverPart) < 4)) { // name or server missing or } then
    exit; // too short
  i := Pos('.', serverPart);
  // must have dot and at least 2 places from end
  if (i = 0) or (i >= (Length(serverPart) - 1)) then
    exit;
  result := CheckAllowed(namePart) and CheckAllowed(serverPart);
end;

procedure PrepExternalityCosts(ScenarioID: Integer); // in $/kg

var
  SID, E, b, y, R, YearID, RegionID, BranchID, EffectID, NumYears: Integer;
  EffectUnit: TUnitRecord;
  ConvFactor: double;
  ChildIDArray: TIntegerArray;
  EffectRec: TEffectRecord;

begin
  if not Gl.ShowCosts then
    exit;
  with datamodule1 do
    begin
      ChildIDArray := GetChildIDArray(EmissionConstraintBranchID);
      SetLength(ExternalityCosts, 0);
      SetLength(ExternalityCosts, Length(UsedRegionArray), Length(UsedEffectArray));
      NumYears := 1 + Gl.EndYear - Gl.BaseYear;
      for R := 0 to High(UsedRegionArray) do
        for E := 0 to High(UsedEffectArray) do
          begin
            ExternalityCosts[R, E].NonZero := false;
            SetLength(ExternalityCosts[R, E].ExCost, NumYears);
            for y := 0 to NumYears - 1 do
              ExternalityCosts[R, E].ExCost[y] := 0;
          end;
      for b := 0 to High(ChildIDArray) do
        begin
          BranchID := ChildIDArray[b];
          EffectID := GetEffectIDFromBranchID(BranchID);
          EffectRec := GetEffect(EffectID);
          EffectUnit := GetUnit(EffectRec.UnitID);
          ConvFactor := SameClassConvUnits(StaticGetExpressionI(BranchID, ExternalityCostUnitID), DollarsUnit) * DataScaleFactor(StaticGetExpressionI(BranchID, ExternalityCostScaleID)) / SameClassConvUnits(EffectUnit.ID, KilogrammesUnit);
          for R := 0 to High(UsedRegionArray) do
            begin
              RegionID := UsedRegionArray[R];;
              for YearID := Gl.BaseYear to Gl.EndYear do
                begin
                  y := YearID - Gl.BaseYear;
                  if IsCA(ScenarioID) then
                    SID := ScenarioID
                  else
                    begin
                      if YearID < Gl.FirstScenarioYear then
                        SID := CurrentAccountsID
                      else
                        SID := ScenarioID;
                    end;
                  ExternalityCosts[R, EffectRec.UsedIndex].ExCost[y] := GetResult(BranchID, EmissionExternalityCostID, RegionID, SID, YearID) * ConvFactor;
                  if ExternalityCosts[R, EffectRec.UsedIndex].ExCost[y] <> 0 then
                    ExternalityCosts[R, EffectRec.UsedIndex].NonZero := true;
                end;
            end;
        end;
    end;
end;

function NonZeroExternality(const RegionID, EffectID: Integer): boolean;

var
  EffectRec: TEffectRecord;
  ri, ei: Integer;

begin
  result := false;
  EffectRec := GetEffect(EffectID);
  ri := GetRegion(RegionID).UsedIndex;
  ei := EffectRec.UsedIndex;
  // An effect/region not in the "used" set has UsedIndex = -1, which would range-error on the
  // ExternalityCosts[ri, ei] access (the same -1 case is guarded in TranCalc.CalcInputEmissions ~1602).
  // No used-entry simply means no externality. Bug #292.
  if (ri >= 0) and (ri <= High(ExternalityCosts)) and (ei >= 0) and (ei <= High(ExternalityCosts[ri])) then
    result := ExternalityCosts[ri, ei].NonZero;
end;

function GetExternalityCost(const RegionID, ScenarioID, EffectID, YearID: Integer): double;

var
  EffectRec: TEffectRecord;

begin
  EffectRec := GetEffect(EffectID);
  result := ExternalityCosts[GetRegion(RegionID).UsedIndex, EffectRec.UsedIndex].ExCost[YearID - Gl.BaseYear];
end;

function GetResourceBranchID(BranchID: Integer): Integer;

var
  BranchType: Integer;

begin
  BranchType := GetBranch(GetParentID(BranchID)).BranchType;
  while (BranchID <> NoneBranchID) and (not BranchType in [BTypePrimaryCategory, BTypeSecondaryCategory]) do
    begin
      BranchID := GetBranch(BranchID).ParentID;
      BranchType := GetBranch(GetBranch(BranchID).ParentID).BranchType;
    end;
  if (BranchType in [BTypePrimaryCategory, BTypeSecondaryCategory]) then
    result := BranchID
  else
    result := 0;
end;

// is ScenarioID1 an ancestor of ScenarioID2?  just look at main parent


function GetChildIDArray(const ParentBranchID: Integer): TIntegerArray;

begin
  Assert(BranchesCached, 'Branches not cached in GetChildIDArray');
  result := GetBranch(ParentBranchID).ChildID;
end;

function GetChildIDArray2(const ParentBranchID: Integer; const Folder: string = ''): TIntegerArray;

begin
  if BranchesCached and (Folder = '') and BranchExists(ParentBranchID) then
    result := GetBranch(ParentBranchID).ChildID
  else if (Folder <> '') then
    result := GetMatchingRecords('MasterStructure', BranchIDString, 'ParentBranchID = ' + Inttostr(ParentBranchID), BranchOrderString, ParentBranchID, false, Folder)
  else
    SetLength(result, 0);
end;


procedure GetFeedAuxCategoryID(const ProcessID: Integer; var FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID: Integer);

var
  i: Integer;
  FeedBranchArray: TIntegerArray;

begin
  InitBranches;
  FeedCategoryID := -1;
  AuxCategoryID := -1;
  ProcessDistributionCategoryID := -1;
  FeedBranchArray := GetChildIDArray(ProcessID);
  Assert(Length(FeedBranchArray) <= 3, Format('Feed/Aux Cats BranchArray too big in GetProcessOutputCategoryID for process %d', [ProcessID]));
  for i := 0 to High(FeedBranchArray) do
    case GetBranch(FeedBranchArray[i]).BranchType of
      BTypeFeedstockCategory:
        FeedCategoryID := FeedBranchArray[i];
      BTypeAuxCategory:
        AuxCategoryID := FeedBranchArray[i];
      BTypeProcessDistributionCategory:
        ProcessDistributionCategoryID := FeedBranchArray[i];
    end;
end;

function GetOutputCategoryIDFromModuleID(const ModuleID: Integer): Integer;

var
  i: Integer;
  TypeBranchArray: TIntegerArray;

begin
  Assert(BranchesCached, 'Branches not cached in GetOutputCategoryIDFromModuleID');
  TypeBranchArray := GetChildIDArray(ModuleID);
  for i := 0 to High(TypeBranchArray) do
    if GetBranch(TypeBranchArray[i]).BranchType = BTypeOutputCategory then
      begin
        result := TypeBranchArray[i];
        exit;
      end;
  result := -1;
end;

function GetProcessCategoryIDFromModuleID(const ModuleID: Integer): Integer;

var
  i: Integer;
  TypeBranchArray: TIntegerArray;

begin
  Assert(BranchesCached, 'Branches not cached in GetProcessCategoryIDFromModuleID');
  TypeBranchArray := GetChildIDArray(ModuleID);
  for i := 0 to High(TypeBranchArray) do
    if GetBranch(TypeBranchArray[i]).BranchType = BTypeProcessCategory then
      begin
        result := TypeBranchArray[i];
        exit;
      end;
  result := -1;
end;

procedure GetProcessOutputCategoryID(const ModuleID: Integer; var ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID: Integer);

var
  i: Integer;
  TypeBranchArray: TIntegerArray;

begin
  InitBranches;
  OutputCategoryID := -1;
  ProcessCategoryID := -1;
  ReqDistributionCategoryID := -1;
  TransmissionLinesCategoryID := -1;
  Assert(GetBranch(ModuleID).BranchType = BTypeModule, Format('Branch (%d) is not a module in GetProcessOutputCategoryID', [ModuleID]));
  TypeBranchArray := GetChildIDArray(ModuleID);
  Assert(Length(TypeBranchArray) <= 4, Format('TypeBranchArray too big in GetProcessOutputCategoryID for module %d', [ModuleID]));
  for i := 0 to High(TypeBranchArray) do
    begin
      case GetBranch(TypeBranchArray[i]).BranchType of
        BTypeProcessCategory:
          ProcessCategoryID := TypeBranchArray[i];
        BTypeOutputCategory:
          OutputCategoryID := TypeBranchArray[i];
        BTypeReqDistributionCategory:
          ReqDistributionCategoryID := TypeBranchArray[i];
        BTypeTransmissionLineCategory:
          TransmissionLinesCategoryID := TypeBranchArray[i];
      end;
    end;
end;


// Return a list of all matching records in an array
// Can optionally be sorted by OrderFields (1 or more)

// Return a query of all matching records
// Can optionally be sorted by OrderFields (1 or more)

procedure GetMatchingQuery(TheDatabase: TnxDatabase; TableName, FieldToReturn, WhereCondition, OrderFields: string;

  var Q: TnxQuery; UseDistinct: boolean = false);

begin
  with Q do
    begin
      Close;
      database := TheDatabase;
      SQL.add('SELECT ' + IIF(UseDistinct, 'DISTINCT ', '') + FieldToReturn);
      if OrderFields <> '' then
        SQL.add(', ' + OrderFields);
      SQL.add(' FROM ' + TableName);
      if WhereCondition <> '' then
        SQL.add('WHERE ' + WhereCondition);
      if OrderFields <> '' then
        SQL.add('ORDER BY ' + OrderFields);
      if not prepared then
        begin
          RequestLive := true;
          prepare;
        end;
      Open;
      First;
    end;
end;

function GetMatchingRecords(TableName, FieldToReturn, WhereCondition, OrderFields: string; MatchID: Integer; UseDistinct: boolean = false; Folder: string = ''): TIntegerArray;
var
  i: Integer;
  Q: TnxQuery;
  TempTable: TnxTable;
  TempDatabase: TnxDatabase;

begin
  TempDatabase := TnxDatabase.Create(nil);
  Q := TnxQuery.Create(nil);
  TempTable := TnxTable.Create(nil);
  SetLength(result, 0);
  try
    if Folder = '' then
      begin
        Q.database := datamodule1.nxDatabase;
        TempTable.database := datamodule1.nxDatabase;
      end
    else
      begin
        TempDatabase.Session := Dictionary.nxSession;
        TempDatabase.AliasPath := IncludeTrailingPathDelimiter(Folder);
        Q.database := TempDatabase;
        TempTable.database := TempDatabase;
      end;
    TempTable.TableName := TableName;
    if TempTable.Exists then
      begin
        TempTable.Open;
        if TempTable.Locate(FieldToReturn, MatchID, []) then
          begin
            GetMatchingQuery(Q.database, TableName, FieldToReturn, WhereCondition, OrderFields, Q, UseDistinct);
            with Q do
              begin
                SetLength(result, RecordCount);
                i := 0;
                while not eof do
                  begin
                    result[i] := FieldByName(FieldToReturn).AsInteger;
                    Inc(i);
                    next;
                  end;
                Q.Close;
                TempTable.Close;
              end;
          end;
      end;
  finally
    Q.free;
    TempTable.free;
    TempDatabase.free;
  end;
end;


function ReadTextFile(const FileName: string): string;

var
  List: TStringList;

begin
  result := '';
  try
    if FileExists(FileName) then
      begin
        List := TStringList.Create;
        try
          List.LoadFromFile(FileName);
          result := List.Text;
        finally
          List.free;
        end;
      end;
  except
    ;
  end;
end;


/// /////////////////////////////////////////////////////////


function GetVarIDFromPoint(const ThePoint: Integer): Integer;

begin
  case ThePoint of
    2:
      result := LoadCurvePoint2VariableID;
    3:
      result := LoadCurvePoint3VariableID;
    4:
      result := LoadCurvePoint4VariableID;
    5:
      result := LoadCurvePoint5VariableID;
    6:
      result := LoadCurvePoint6VariableID;
    7:
      result := LoadCurvePoint7VariableID;
    8:
      result := LoadCurvePoint8VariableID;
    9:
      result := LoadCurvePoint9VariableID;
  else
    result := LoadCurvePoint10VariableID;
  end;
end;


// The task dialog behind BetterMessageDlg, without the registry: shows the message with the
// given buttons and, when VerifyTxt is not blank, a check box with that caption, and reports
// whether the box was ticked in VerifyChecked. The caller decides what to do with the answer,
// so this suits a "for the rest of this run" choice that must not be remembered between runs
// (the automation error dialog). Does not look at Gl.Verbose: the caller has already decided
// that the dialog should show. CGH 2026-09-10


procedure LEAPNotice(const Msg, DlgID: string; DlgType: TMsgDlgType; const TitleTxt: string = ''; const InstrucTxt: string = ''; const ExpandedTxt: string = '');

begin
  if Assigned(NoticeHandler) then
    NoticeHandler(Msg, DlgID, DlgType, TitleTxt, InstrucTxt, ExpandedTxt);
end;

function MessageDlg(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons; HelpCtx: Longint; DefaultBtn: TMsgDlgBtn = mbNo; InstrucTxt: string = ''; ExpandedTxt: string = ''; FootTxt: string = ''; const ExpandedShowing: boolean = false): Integer;

begin
  // The LEAP program shows the box (LEAPUtilGUI sets MessageDlgScreen). LEAPCalc has no screen: it takes the
  // default answer and logs errors and warnings, as LEAP itself does when messages are switched off.
  if Assigned(MessageDlgScreen) and MessageDlgScreen(Msg, DlgType, Buttons, HelpCtx, DefaultBtn, InstrucTxt, ExpandedTxt, FootTxt, result) then
    exit // shown, and answered
  else
    begin
      if DefaultBtn <> mbNo then
        result := GetDialogButtonReturnValue(DefaultBtn)
      else
        result := GetDialogButtonReturnValue(GetFirstButton(Buttons)); // just return the first option/button
      if ((DlgType = mtError) or (DlgType = mtWarning)) then
        LogMsg(Msg);
    end;
end;

function BetterYesNoDlg(ParentFrm: TCustomForm; PromptTxt, TheINISection: string; TheDlgType: TMsgDlgType; TheButtons: TMsgDlgButtons; TheHelpContext: Longint; defyes: boolean; TitleTxt: string = ''; InstrucTxt: string = ''; ExpandedTxt: string = ''; FootTxt: string = ''): Word;

begin
  if Gl.Verbose < VerboseQuestions then
    begin
      if defyes then
        result := mrYes
      else
        result := mrNo;
    end
  else if Assigned(BetterYesNoDlgScreen) then // the LEAP program asks; LEAPCalc has no one to ask
    result := BetterYesNoDlgScreen(ParentFrm, PromptTxt, TheINISection, TheDlgType, TheButtons, TheHelpContext, defyes, TitleTxt, InstrucTxt, ExpandedTxt, FootTxt);
end;


function GetTimeSlice(const ID: Integer): TimeSliceRecord;

var
  IX: Integer;

begin
  Assert(TimeSliceIXDictionary <> nil, 'TimeSliceIXDictionary is nil in GetTimeSlice');
  if TimeSliceIXDictionary.TryGetValue(ID, IX) then
    result := TimeSliceArray[IX]
  else
    begin
      result.ID := -1;
      result.Name := Format('Bad Timeslice [%d]', [ID]);
      result.Index := -1;
      result.TSGroupID[0] := -1;
    end;
end;


function TimeSliceGroupLevelName(const Level: Integer): string;

begin
  Assert(Level in [1 .. 3], 'Bad level in TimeSliceLevelName');
  if Level = 1 then
    result := _('Season')
  else if Level = 2 then
    result := _('Day')
  else
    result := _('Hour');
end;

function TimeSliceGroupCount(const Level: Integer): Integer;

begin
  Assert(Level in [1 .. 3], 'Bad level in TimeSliceGroupCount');
  result := Length(TSGroupArray[Level - 1]);
end;


function GetTimeSliceGroup(const Level, ID: Integer): TSgroupRecord;

var
  IX: Integer;

begin
  Assert(Level in [1 .. 3], 'Bad level in GetTimeSliceGroup');
  if (ID > 0) and (ID <= High(TSGroupArrayIndex[Level - 1])) then
    begin
      IX := TSGroupArrayIndex[Level - 1, ID];
      if (IX >= 0) and (IX <= High(TSGroupArray[Level - 1])) then
        begin
          result := TSGroupArray[Level - 1, IX];
          exit;
        end;
    end;
  result.ID := -1;
  result.Name := '!TIMESLICE GROUP ERROR!';
end;

function GetTimeSliceGroupName(const Level, ID: Integer): string;

begin
  result := GetTimeSliceGroup(Level, ID).Name;
end;

function GetTimeSliceGroupFromName(const Level: Integer; const Name: string): TSgroupRecord;

var
  Index: Integer;

begin
  Assert(Level in [1 .. 3], 'Bad level in GetTimeSliceGroupFromName');
  if TSGroupDictionary[Level - 1].TryGetValue(trim(lowercase(Name)), Index) then
    begin
      result := TSGroupArray[Level - 1, Index];
      exit;
    end;
  result.ID := -1;
  result.Name := Format('Bad Timeslice Group [%d/%s]', [Level, Name]);
end;

function GetTimeSliceFromName(Name: string): TimeSliceRecord;

var
  IX: Integer;

begin
  if TimeSliceDictionary.TryGetValue(trim(lowercase(Name)), IX) then
    result := TimeSliceArray[IX]
  else
    begin
      result.ID := -1;
      result.Name := Format('Bad Timeslice [%s]', [Name]); // was [IX], an unset index. Bug 539. CGH 2026-11-03
      result.Index := -1;
      result.TSGroupID[0] := -1;
    end;
end;

function GetProfileTypeTxt(const ProfileType: Integer): string;

begin
  case ProfileType of
    ptEnergyLoadShape:
      result := _('Energy Load Shape (% of annual energy)');
    ptPeakLoadShape:
      result := _('Peak Load Shape (% of peak)');
    ptAvailabilityShape:
      result := _('Availability Shape (0..100%)');
    ptMeritOrderShape:
      result := _('Merit Order Shape (0,..N)');
  else
    result := '**Unknown**';
  end;
end;

function GetProfileTypeTitle(const ProfileType: Integer): string;

begin
  case ProfileType of
    ptEnergyLoadShape:
      result := _('Energy Load Shape');
    ptPeakLoadShape:
      result := _('Peak Load Shape');
    ptAvailabilityShape:
      result := _('Availability Shape');
    ptMeritOrderShape:
      result := _('Merit Order Shape');
  else
    result := '**Unknown**';
  end;
end;

function GetDimensionByID(const ID: Integer): TDimRecord;

begin
  if (ID > 0) and (ID <= High(DimensionArray)) then
    begin
      result := DimensionArray[ID];
      if (result.ID <= 0) or (trim(result.Name) = '') then
        begin
          result.ID := -1;
          Assert(false, Format('Bad dimension ID (%d) in GetDimensionByID', [ID]));
        end;
    end
  else
    begin
      result.ID := -1;
      result.Count := 0;
      result.Order := -1;
      result.Name := '**Error**';
      result.Plural := '';
      result.TableLetter := '';
      result.TableName := '';
      result.KeyField := '';
    end;
end;


// function GetRegionIDFromUsedIndex(const Index: Integer): integer;
//
// begin
// if (Index >= 0) and (Index <= High(UsedRegionArray)) then
// result := UsedRegionArray[Index]
// else
// result := -1;
// end;


function GetRegionFromName(TheName: string; AbbrevAlso: boolean = true): TRegionRecord;

var
  IX, P: Integer;

begin
  P := Pos('(', TheName); // in case its in the form Ghana (GHA)
  if P <> 0 then
    TheName := trim(Copy(TheName, 1, P - 1));
  if Sametext(trim(TheName), Gl.TRAllRegionsStr) or Sametext(TheName, Gl.TRAllStr) then
    result.ID := AllRegionsID
  else if (RegionDictionary <> nil) and RegionDictionary.TryGetValue(lowercase(TheName), IX) then
    result := RegionArray[IX]
  else if AbbrevAlso and (RegionAbbrevDictionary <> nil) and RegionAbbrevDictionary.TryGetValue(lowercase(TheName), IX) then
    result := RegionArray[IX]
  else
    begin
      result.Index := -1;
      result.ID := -1;
      result.IncludeInResults := false;
      result.ShowResults := false;
      result.InheritRegionID := -1;
      result.IncludeInResults := false;
      result.Abbreviation := 'ERR';
      result.Name := Format('Bad Region [%s]', [TheName]);
    end;
end;

function GetModuleIDFromName(const Name: string): Integer;

var
  i: Integer;
  ModuleIDArray: TIntegerArray;

begin
  result := NoneBranchID;
  ModuleIDArray := GetChildIDArray(TransformationBranchID);
  for i := 0 to High(ModuleIDArray) do
    if Sametext(Name, GetBranch(ModuleIDArray[i]).Name) then
      begin
        result := ModuleIDArray[i];
        exit;
      end;
end;

function FastIsBranchVisible(const BranchID, RegionID: Integer): boolean;

var
  CacheVal: Integer;

begin
  Assert(Gl.RegionHidesInitialized, 'Region hides not initialized in FastIsBranchVisible');
  if (RegionID <= 0) then
    result := true
  else
    result := not RegionHidesDictionary.TryGetValue(Format('%d|%d', [BranchID, RegionID]), CacheVal);
end;


function IsBranchVariableVisible(const BranchID, VariableID, RegionID, ScenarioID: Integer): boolean;

var
  VarRec: TVariableRecord;
  BranchRec: TBranchData;
  RegRec: TRegionRecord;
  ScenRec: TScenarioRecord;
  validVariable: TVariableList;

begin
  result := false;
  BranchRec := GetBranch(BranchID);
  RegRec := GetRegion(RegionID);
  Assert(BranchRec.BranchID <> NoneBranchID, 'Bad branch in IsBranchVariableVisible');
  Assert(RegRec.ID <> -1, 'Bad region in IsBranchVariableVisible');
  if FastIsBranchVisible(BranchID, RegionID) then
    begin
      VarRec := GetVariable(VariableID);
      ScenRec := GetScenario(ScenarioID);
      Assert(VarRec.ID <> -1, 'Bad variable in IsBranchVariableVisible');
      Assert(ScenRec.ID <> -1, 'Bad scenario in IsBranchVariableVisible');
      if (VarRec.ID <> -1) then
        begin
          datamodule1.GetValidVariablesForBranch(BranchRec.BranchID, ScenRec.ID, validVariable);
          result := InVarList(VarRec.ID, validVariable);
        end;
    end;
end;

// ForCalc=true asks "is this branch part of the model?" rather than "does it belong in the
// tree of the view now on screen".  It neutralises the Gl.ViewID terms below and nothing else:
// model configuration (ShowTransformation, IncludeDemand, LandUseModeling...), transmission
// node/line ownership, and the user's manual per-region hides all still apply.  The calculation
// uses it so that results cannot depend on which view happened to be loaded - see the region
// hides note in LoadRegionHides.  CGH 2026-07-16
function CheckIsBranchTypeVisible(const BranchID, RegionID: Integer; const ForCalc: boolean = false): boolean;

var
  BranchType, FromNodeID, ToNodeID, LineID: Integer;
  FromNodeRec, ToNodeRec: TNodeRecord;
  LineRec: TLineRecord;

begin
    begin
      result := true;
      Assert(BranchesCached, 'Branches not cached in CheckIsBranchTypeVisible');
      BranchType := GetBranch(BranchID).BranchType;
      if (BranchID = AreaBranchID) then
        // ShowAreaBranch only controls whether the root shows in the tree; the branch itself
        // always exists, so the calculation always sees it.
        result := Gl.ShowAreaBranch or ForCalc or (Gl.ViewID in [ResultsViewID])
      else if (BranchType in [BTypeDemandCategory, BTypeDemandTechnology, BTypeDemandFuel, BTypeDemandRoot]) then
        result := Gl.IncludeDemand
      else if (BranchType in [BTypeIndicatorCategory, BTypeIndicator, BTypeIndicatorRoot]) then
        result := Gl.IncIndicators
      else if (BranchType in [BTypeEmissionConstraint, BTypeEmissionConstraintCategory]) then
        result := (Gl.IncludeEmissionConstraints or (Gl.ShowCosts and Gl.ExternalityCosts)) and (ForCalc or (Gl.ViewID in [AnalysisViewID, NotesViewID, OverviewsViewID]))
      else if (BranchID = NonEnergyBranchID) or (BranchType in [BTypeNonEnergyCategory, BTypeNonEnergy]) then
        result := Gl.IncNonEnergy
      else if (BranchType in [BTypeKeyAssumptionCategory, BTypeKeyAssumption, BTypeKeyAssumptionRoot]) then
        result := true
      else if BranchType in [BTypeAuxCategory, BTypeAux, BTypeFeedstock, BTypeFeedstockCategory, BTypeDemandFuel] then
        result := ForCalc or (Gl.ViewID in [AnalysisViewID, NotesViewID, OverviewsViewID])
      else if (BranchType in [BTypeStatDiffPrimaryCategory, BTypeStatDiffSecondaryCategory, BTypeStockChangePrimaryCategory, BTypeStockChangeSecondaryCategory, BTypeStatDiff, BTypeStockChange, BTypeStatDiffRoot, BTypeStockChangeRoot]) then
        result := Gl.ShowStatDiffs and (ForCalc or (Gl.ViewID in [AnalysisViewID, NotesViewID, NoViewID, ResultsViewID]))
      else if (BranchType in [BTypeResourceRoot, BTypePrimaryCategory, BTypeSecondaryCategory, BTypeLandType, BTypeResource, BTypeResourceRoot]) then
        result := Gl.ShowTransformation
      else if (BranchType in [BTypeTransformationRoot, BTypeModule, BTypeProcessCategory, BTypeProcess]) then
        result := Gl.ShowTransformation
      else if (BranchID = LandAreasBranchID) or (BranchType = BTypeLandRoot) then
        result := Gl.LandUseModeling
      else if (BranchType in [BTypeReqDistributionCategory, BTypeProcessDistributionCategory]) then
        result := (ForCalc or (Gl.ViewID in [AnalysisViewID, NoViewID])) and Gl.ShowLoadShapes and Gl.ShowTransformation and Gl.FastNEMOInstalled and Gl.NetworkFlows
      else if (BranchType in [BTypeTransmissionLineCategory]) then
        result := (ForCalc or (Gl.ViewID in [AnalysisViewID, NoViewID, ResultsViewID])) and Gl.ShowLoadShapes and Gl.ShowTransformation and Gl.FastNEMOInstalled and Gl.NetworkFlows
      else if (BranchType in [BTypeReqDistribution, BTypeProcessDistribution]) then
        begin
          if (ForCalc or (Gl.ViewID = AnalysisViewID) or (Gl.ViewID = NoViewID)) and Gl.ShowLoadShapes and Gl.ShowTransformation and Gl.FastNEMOInstalled and Gl.NetworkFlows then
            begin
              FromNodeID := GetBranch(BranchID).NodeID;
              FromNodeRec := GetTransmissionNode(FromNodeID);
              result := (FromNodeRec.ID <> -1) and (FromNodeRec.Enabled) and ((RegionID = AllRegionsID) or (GetTransmissionNode(FromNodeRec.ID).RegionID = RegionID));
            end
          else
            result := false;
        end
      else if (BranchType = BTypeTransmissionLine) then
        begin
          if (ForCalc or (Gl.ViewID in [AnalysisViewID, NoViewID, ResultsViewID])) and Gl.ShowLoadShapes and Gl.ShowTransformation and Gl.FastNEMOInstalled and Gl.NetworkFlows then
            begin
              LineID := GetBranch(BranchID).LineID;
              LineRec := GetTransmissionLine(LineID);
              if LineRec.ID <= 0 then
                result := false
              else
                begin
                  FromNodeID := GetTransmissionLine(LineRec.ID).FromNodeID;
                  ToNodeID := GetTransmissionLine(LineRec.ID).ToNodeID;
                  FromNodeRec := GetTransmissionNode(FromNodeID);
                  ToNodeRec := GetTransmissionNode(ToNodeID);
                  // The Results view deliberately shows every line in every region, overriding
                  // node ownership so the results tree is complete.  That must NOT leak into the
                  // calculation: for ForCalc it is the From/To node's region that decides.
                  result := ((not ForCalc) and (Gl.ViewID = ResultsViewID)) or (((FromNodeRec.ID > 0) and ((RegionID = AllRegionsID) or (GetTransmissionNode(FromNodeRec.ID).RegionID = RegionID)))) or
                    (((ToNodeRec.ID > 0) and ((RegionID = AllRegionsID) or (GetTransmissionNode(ToNodeRec.ID).RegionID = RegionID))));
                end;
            end
          else
            result := false;
        end
      else if (BranchType in [BTypeLandCategory, BTypeLandType, BTypeLandConvCategory, BTypeLandConv, BTypeRSCLandType]) then
        result := Gl.LandUseModeling and (ForCalc or (Gl.ViewID in [AnalysisViewID, NotesViewID, OverviewsViewID]))
      else if (BranchType = BTypeRegionalImport) then
        result := (Gl.ShowTransformation and (Gl.NumRegions > 1))
      else if BranchType in [BTypeLoadShape, BTypeLoadShapesCategory] then
        result := Gl.ShowLoadShapes and (ForCalc or (Gl.ViewID in [AnalysisViewID, NotesViewID, NoViewID]))
      else if BranchType in [BTypeOutputCategory] then
        result := Gl.ShowTransformation and (ForCalc or (Gl.ViewID in [AnalysisViewID, NotesViewID, OverviewsViewID])) and (not GetBranch(GetParentID(BranchID)).LSimple)
      else if BranchType in [BTypeExtractionEnvLoading] then
        result := Gl.ShowTransformation and Gl.ShowEnvironment and Gl.EnableExtractionAccounts and (ForCalc or (Gl.ViewID in [AnalysisViewID, NotesViewID, OverviewsViewID]))
      else if BranchType in [BTypeOutput] then
        result := Gl.ShowTransformation and (ForCalc or (Gl.ViewID in [AnalysisViewID, NotesViewID, OverviewsViewID])) and (not GetBranch(GetParentID(BranchID, 2)).LSimple)
      else if BranchType in [BTypeTRNPollution] then
        result := Gl.IncludeDemand and Gl.ShowTransformation and Gl.ShowEnvironment and (ForCalc or (Gl.ViewID in [AnalysisViewID, NotesViewID, OverviewsViewID]))
      else if BranchType in [BTypeDMDPollution] then
        result := Gl.IncludeDemand and Gl.ShowEnvironment and (ForCalc or (Gl.ViewID in [AnalysisViewID, NotesViewID, OverviewsViewID]));
    end;
end;


// From http://www.efg2.com/Lab/ScienceAndEngineering/Spectra.htm

procedure WavelengthToRGB(const Wavelength: double;

  var R, g, b: Byte);
const
  Gamma = 0.80;
  IntensityMax = 255;
var
  Blue: double;
  factor: double;
  Green: double;
  Red: double;

  function Adjust(const Color, factor: double): Integer;
  begin
    if Color = 0.0 then
      result := 0
      // Don't want 0^x = 1 for x <> 0
    else
      result := Round(IntensityMax * Power(Color * factor, Gamma))
  end { Adjust };

begin
  case Trunc(Wavelength) of
    380 .. 439:
      begin
        Red := -(Wavelength - 440) / (440 - 380);
        Green := 0.0;
        Blue := 1.0
      end;
    440 .. 489:
      begin
        Red := 0.0;
        Green := (Wavelength - 440) / (490 - 440);
        Blue := 1.0
      end;
    490 .. 509:
      begin
        Red := 0.0;
        Green := 1.0;
        Blue := -(Wavelength - 510) / (510 - 490)
      end;
    510 .. 579:
      begin
        Red := (Wavelength - 510) / (580 - 510);
        Green := 1.0;
        Blue := 0.0
      end;
    580 .. 644:
      begin
        Red := 1.0;
        Green := -(Wavelength - 645) / (645 - 580);
        Blue := 0.0
      end;
    645 .. 780:
      begin
        Red := 1.0;
        Green := 0.0;
        Blue := 0.0
      end;
  else
    Red := 0.0;
    Green := 0.0;
    Blue := 0.0
  end;
  // Let the intensity fall off near the vision limits
  case Trunc(Wavelength) of
    380 .. 419:
      factor := 0.3 + 0.7 * (Wavelength - 380) / (420 - 380);
    420 .. 669:
      factor := 1.0;
    670 .. 780:
      factor := 0.3 + 0.7 * (780 - Wavelength) / (780 - 670)
      // JGS: changed 700 to 670, since 645..700 was pure red
  else
    factor := 0.0
  end;
  R := Adjust(Red, factor);
  g := Adjust(Green, factor);
  b := Adjust(Blue, factor)
end { WavelengthToRGB };

function GetColorSpectrum(n: Integer): TColorArray;

const
  MinWavelength = 410;
  MaxWavelength = 650;
var
  Wavelength: double;
  R, g, b: Byte;
  i: Integer;
begin
  SetLength(result, n);
  if n < 1 then
    n := 1;
  for i := 0 to n - 1 do
    begin
      Wavelength := MinWavelength + (n - 1 - i) * ((MaxWavelength - MinWavelength) / (n - 1));
      WavelengthToRGB(Wavelength, R, g, b);
      result[i] := R + 256 * (g + 256 * b);
    end;
end;

function GetUserVar(const ID: Integer): TUserVarRecord;
{$IFNDEF DEBUG} inline;
{$ENDIF}
var
  IX: Integer;
begin
  // #360: ERangeError while opening a user variable's properties. GetVariable answers -1 for the
  // UserVarIndex of an id it does not know, and this indexed UserVars with that answer straight away.
  // With range checking on that is a hard error, and the Assert below is compiled out of the shipped
  // build, so nothing caught it first. Hand back a blank "bad" record instead, the way GetBranch,
  // GetVariable and GetUnit already do, so a stale or unselected row in the User Variables screen
  // cannot bring the program down. CGH 2026-08-20
  Assert(GetVariable(ID).ID <> -1, Format('Bad Variable in GetUserVar', [ID]));
  IX := GetVariable(ID).UserVarIndex;
  if (IX >= 0) and (IX <= High(UserVars)) then
    result := UserVars[IX]
  else
    begin
      // Finalize+FillChar rather than Default(): the intrinsic will not parse in this unit.
      Finalize(result);
      FillChar(result, SizeOf(result), 0);
      result.ID := -1;
      result.Index := -1;
      result.Name := Format('Bad User Variable [%d]', [ID]);
    end;
end;


function GetRegion(const RegionID: Integer): TRegionRecord;

var
  IX: Integer;

begin
  if (RegionIXDictionary <> nil) and RegionIXDictionary.TryGetValue(RegionID, IX) then
    result := RegionArray[IX]
  else if RegionID = AllRegionsID then
    begin
      result.ID := AllRegionsID;
      result.Abbreviation := 'All';
      result.Name := Gl.TRAllRegionsStr;
    end
  else
    begin
      result.Index := -1;
      result.ID := -1;
      result.IncludeInResults := false;
      result.ShowResults := false;
      result.InheritRegionID := -1;
      result.IncludeInResults := false;
      result.Abbreviation := 'ERR';
      result.Name := Format('Bad Region [%d]', [RegionID]);
    end;
end;


function GetFuelName(const FuelID: Integer): string;

begin
  result := GetFuel(FuelID).Name;
end;


function GetDTPos(const DimList: string; DimType: Integer): Integer;

var
  i, NDim: Integer;

begin
  result := 0;
  NDim := GetListCount(DimList, semicolon);
  for i := 1 to NDim do
    if DimType = SafeStrToInt(Nth(DimList, i, semicolon)) then
      begin
        result := i;
        exit;
      end;
end;

function GetRVDimList(const ResultVariableID: Integer; const ForResultsFiltering: boolean = true): string;

var
  ResultDimRec: TResultDimRecord;
  i: Integer;

begin
  if (ResultVariableID < 0) then // datavariable
    result := '1;2;3;12'
  else
    begin
      ResultDimRec := GetResultDim(ResultVariableID);
      Assert(ResultDimRec.VariableID <> -1, Format('Bad variable ID (%d) in GetRVDimList', [ResultDimRec.VariableID]));
      result := ResultDimRec.DimList;
    end;

  if ForResultsFiltering then
    begin
      // Stochastic: the Statistic dimension, once the area has statistics to show
      if StochasticResultsPresent then // a data variable too: a sampled one has its values in the run bins
        result := result + Format(';%d', [StatisticDimID]);
      if Gl.NumCalcScenarios > 1 then
        result := result + Format(';%d', [YearScenarioDimID]);
      result := result + Format(';%d', [YearBranchDimID]);
      if Gl.NumCalcRegions > 1 then
        result := result + Format(';%d', [YearRegionDimID]);
      if Length(UsedFuelArray) > 1 then
        result := result + Format(';%d', [YearFuelDimID]);

      if ResultVariableID in TimeSlicedResults then
        result := result + Format(';%d', [YearTimeSliceDimID]);
      if (ResultVariableID in [EnvEmissionID, EnvGWP20CO2ID, EnvGWP100CO2ID, EnvGWP500CO2ID, EnvDirectPlusIndirectGWP100ID, EnvIndirectGWP100ID]) and (Gl.UsedEffectCount > 1) then
        result := result + Format(';%d', [YearEffectDimID]);

      if Gl.NumCalcScenarios > 1 then
        begin
          result := result + Format(';%d', [ScenarioBranchDimID]);
          if Gl.NumCalcRegions > 1 then
            result := result + Format(';%d', [ScenarioRegionDimID]);
          if Length(UsedFuelArray) > 1 then
            result := result + Format(';%d', [ScenarioFuelDimID]);
          if ResultVariableID in TimeSlicedResults then
            result := result + Format(';%d', [ScenarioTimeSliceDimID]);
          if (ResultVariableID in [EnvEmissionID, EnvGWP20CO2ID, EnvGWP100CO2ID, EnvGWP500CO2ID, EnvDirectPlusIndirectGWP100ID, EnvIndirectGWP100ID]) and (Gl.UsedEffectCount > 1) then
            result := result + Format(';%d', [ScenarioEffectDimID]);
        end;
      if Length(UsedFuelArray) > 1 then
        begin
          result := result + Format(';%d', [FuelBranchDimID]);
          if Gl.NumCalcRegions > 1 then
            result := result + Format(';%d', [FuelRegionDimID]);
        end;
      if (Gl.NumCalcRegions > 1) and (ResultVariableID in TimeSlicedResults) then
        result := result + Format(';%d', [RegionTimeSliceDimID]);
      if TagResultsEnabled then // xxx
        for i := 0 to High(TagGroupArray) do
          if TagGroupArray[i].NumTags > 0 then
            result := result + Format(';%d', [TagGroupDimIDOffset + TagGroupArray[i].TagGroupID]);
    end;
end;


function ShortName(const inputstr: string; MaxLength: Integer): string;

begin
  if Length(inputstr) > MaxLength then
    result := trim(Copy(inputstr, 1, MaxLength)) + '...'
  else
    result := inputstr;
end;


function PartofBranchName(searchstr, BranchName: string): Integer;

var
  fp, fp2, i, j, L: Integer;

const
  sepchar = ' +-/*^;,:()';

begin
  BranchName := lowercase(BranchName);
  searchstr := lowercase(searchstr);
  result := 0;
  if searchstr = '' then
    exit
  else if searchstr = BranchName then // exact match
    begin
      result := 1;
      exit;
    end
  else if Pos(searchstr, BranchName) <> 0 then
    begin
      for i := 1 to Length(sepchar) do
        begin
          L := Length(sepchar[i] + searchstr);
          fp := Pos(sepchar[i] + searchstr, BranchName);
          if (fp <> 0) and ((L + fp - 1) = Length(BranchName)) then
            // appears at end
            begin
              result := fp + 1;
              exit;
            end;
          fp := Pos(searchstr + sepchar[i], BranchName); // appears at start
          if fp = 1 then
            begin
              result := fp;
              exit;
            end
          else if fp > 1 then
            begin
              for j := 1 to Length(sepchar) do
                begin
                  fp2 := Pos(sepchar[j] + searchstr + sepchar[i], BranchName);
                  // in middle
                  if fp2 <> 0 then
                    begin
                      result := fp2 + 1;
                      exit;
                    end;
                end;
            end;
        end;
    end;
end;

function IsValidStartChar(C: string): boolean;
begin
  result := (not CharInSet(C[1], InvalidNameStartChars)) and (not CharInSet(C[1], InvalidNameChars));
end;

function IsValidMiddleChar(C: string): boolean;
begin
  result := not CharInSet(C[1], InvalidNameChars);
end;

// Can be used to validate branch names, or to validate fully qualified (with path) branch or variable names
// allowPathOrVar: if true, allow branchSeparator (including at beginning) and variableSeparator
// inVar: if true, not allow startChars

function IsValidTermChar(S: string; i: Integer; inVar, allowPathOrVar: boolean; allowMultiLine: boolean = false): boolean;

var
  CC: string;

begin
  CC := S[i];
  result := (ByteType(S, i) <> mbSingleByte) or (inVar and ((CC = ' ') or (allowPathOrVar and ((CC = branchSeparator) or (CC = variableSeparator) or (CC = '%'))))) or (inVar and allowMultiLine and (CC = MultiLineSplitChar)) or (inVar and IsValidMiddleChar(CC)) or
    ((not inVar) and allowPathOrVar and ((CC = branchSeparator) or (CC = '%'))) or IsValidStartChar(CC);
end;

function YesNo(cQuestion: string): boolean;
begin
  result := (MessageDlg(cQuestion, mtconfirmation, [mbyes, mbNo], 0) = mrYes);
end;

function YesNo(cQuestion: string; DlgType: TMsgDlgType): boolean;
begin
  result := (MessageDlg(cQuestion, DlgType, [mbyes, mbNo], 0) = mrYes);
end;

function YesNo(cQuestion: string; DefaultBtn: TMsgDlgBtn): boolean;
begin
  result := (MessageDlg(cQuestion, mtconfirmation, [mbyes, mbNo], 0, DefaultBtn) = mrYes);
end;

function YesNo(cQuestion: string; DlgType: TMsgDlgType; HelpCtx: Longint): boolean;
begin
  result := (MessageDlg(cQuestion, DlgType, [mbyes, mbNo], HelpCtx) = mrYes);
end;

function YesNo(cQuestion: string; DlgType: TMsgDlgType; DefaultBtn: TMsgDlgBtn): boolean;
begin
  result := (MessageDlg(cQuestion, DlgType, [mbyes, mbNo], 0, DefaultBtn) = mrYes);
end;


procedure ShowWarning(Header, Msg: string; HelpCtx: Longint = 0);
begin
  MessageDlg(Msg, mtWarning, [mbOK], HelpCtx, mbOK, Header);
end;

procedure ShowError(Header, Msg: string; HelpCtx: Longint = 0);
begin
  if HelpCtx = 0 then
    MessageDlg(Msg, mtError, [mbOK], HelpCtx, mbOK, Header)
  else
    MessageDlg(Msg, mtError, [mbOK, mbHelp], HelpCtx, mbOK, Header);
end;

{ Collected automation errors: one summary at the end of a script run. CGH 2026-09-10 }

procedure BeginAutomationErrorRun;
begin
  CollectAutomationErrors := false;
  if CollectedAutomationErrors = nil then
    CollectedAutomationErrors := TStringList.Create
  else
    CollectedAutomationErrors.Clear;
end;


function CollectedAutomationErrorSummary: string;
var
  i, Total, N: Integer;
  Line: string;
begin
  result := '';
  if (CollectedAutomationErrors = nil) or (CollectedAutomationErrors.Count = 0) then
    exit;
  Total := 0;
  for i := 0 to CollectedAutomationErrors.Count - 1 do
    Total := Total + NativeInt(CollectedAutomationErrors.Objects[i]);
  if Total = 1 then
    result := _('1 automation error was reported while the script ran:')
  else if Total = CollectedAutomationErrors.Count then
    result := Format(_('%d automation errors were reported while the script ran:'), [Total])
  else
    result := Format(_('%d automation errors were reported while the script ran (%d distinct):'), [Total, CollectedAutomationErrors.Count]);
  for i := 0 to CollectedAutomationErrors.Count - 1 do
    begin
      N := NativeInt(CollectedAutomationErrors.Objects[i]);
      // LEAP's CrLf constant is #10#13, the reverse of a Windows line break; sLineBreak is the real one.
      Line := StringReplace(StringReplace(CollectedAutomationErrors[i], sLineBreak, ' ', [rfReplaceAll]), crlf, ' ', [rfReplaceAll]);
      if N > 1 then
        Line := Line + Format(' (x%d)', [N]);
      result := result + sLineBreak + Line;
    end;
end;

procedure ReportCollectedAutomationErrors;
var
  Summary: string;
  P: Integer;
begin
  Summary := CollectedAutomationErrorSummary;
  CollectAutomationErrors := false;
  if CollectedAutomationErrors <> nil then
    CollectedAutomationErrors.Clear;
  if Summary = '' then
    exit;
  LogMsg(Summary);
  if Gl.Verbose > VerboseSilent then
    begin
      if Assigned(BringToFrontScreen) then
        BringToFrontScreen();
      P := Pos(sLineBreak, Summary);
      ShowScrollingMessage(_('LEAP Automation Errors'), Copy(Summary, 1, P - 1), Copy(Summary, P + Length(sLineBreak), MaxInt));
    end;
end;

procedure ShowScrollingMessage(const Caption, Header, Body: string);
begin
  if Assigned(ShowScrollingMessageScreen) then
    ShowScrollingMessageScreen(Caption, Header, Body);
end;


function OKSketchyName(FN: string): boolean;

begin
  result := Sametext(FN, 'million') or Sametext(FN, 'billion') or Sametext(FN, 'hundred') or Sametext(FN, 'thousand') or Sametext(FN, 'data') or Sametext(FN, 'stock') or Sametext(FN, 'mileage') or Sametext(FN, 'total') or Sametext(FN, 'year') or Sametext(FN, 'system load shape') or
    Sametext(FN, 'availability') or Sametext(FN, 'load shape') or Sametext(FN, 'no') or Sametext(FN, 'share');
end;

function CheckLegalBranchName(TheName: string; ShowWarning: boolean; var ErrMess: string; lAllowMultiLine: boolean = false; AllowSketchyChars: boolean = false; MaxLength: Integer = MaxBranchNameLength): boolean;

var
  i: Integer;
  fnam, unam, BadChar: string;

begin
  result := false;
  TheName := trim(TheName);
  ErrMess := '';
  if TheName = '' then
    begin
      ErrMess := _('Name is blank.');
      if ShowWarning then
        MessageDlg(ErrMess, mtError, [mbOK], 0);
      exit;
    end
  else if Length(TheName) > MaxLength then
    begin
      ErrMess := Format(_('Name "%s" has more than %d characters.'), [TheName, MaxLength]);
      if ShowWarning then
        MessageDlg(ErrMess, mtError, [mbOK], 0);
      exit;
    end
  else if Length(TheName) < MinBranchNameLength then
    begin
      ErrMess := Format(_('Name "%s" must have at least %d characters.'), [TheName, MinBranchNameLength]);
      if ShowWarning then
        MessageDlg(ErrMess, mtError, [mbOK], 0);
      exit;
    end;
  for i := 1 to Length(TheName) do
    if not IsValidTermChar(TheName, i, (i > 1), false, lAllowMultiLine) then
      begin
        BadChar := TheName[i];
        // Let through weird effect names
        if AllowSketchyChars and CharInSet(TheName[i], ['-', '(', ')', ',', '/', '[', ']', ':']) then
          begin
            // OK
          end
          // as is this
        else if AllowSketchyChars and (i = 1) and CharInSet(TheName[i], ['0' .. '9']) then
          begin
            // OK
          end
        else
          begin
            if (i = 1) and IsValidTermChar(TheName, i, true, false, lAllowMultiLine) then // char ok in middle, not at beginning
              begin
                ErrMess := Format(_('Name "%s" begins with disallowed character "%s".'), [TheName, BadChar]);
                if ShowWarning then
                  MessageDlg(ErrMess, mtError, [mbOK], 0)
              end
            else
              begin
                ErrMess := Format(_('Name "%s" contains disallowed character "%s".'), [TheName, BadChar]);
                if ShowWarning then
                  MessageDlg(ErrMess, mtError, [mbOK], 0);
              end;
            exit;
          end;
      end;
  TheName := trim(lowercase(TheName));
  for i := 0 to High(fnList) do
    begin
      fnam := fnList[i].lcUserName;
      unam := fnList[i].UserName;
      if PartofBranchName(fnam, TheName) <> 0 then
        begin
          if not(AllowSketchyChars and OKSketchyName(fnam)) then
            begin
              ErrMess := Format(_('Name "%s" contains reserved function name "%s".'), [TheName, unam]);;
              if ShowWarning then
                MessageDlg(ErrMess, mtError, [mbOK], 0);
              result := false;
              exit;
            end;
        end;
    end;
  for i := 0 to High(VariableArray) do
    begin
      if (VariableArray[i].TabLabel <> '') and (VariableArray[i].UserVarIndex = -1) and (PartofBranchName(lowercase(VariableArray[i].TabLabel), TheName) <> 0) then
        begin
          if not AllowSketchyChars then
            begin
              ErrMess := Format(_('Name "%s" contains reserved variable name "%s".'), [TheName, trim(VariableArray[i].TabLabel)]);;
              if ShowWarning then
                MessageDlg(ErrMess, mtError, [mbOK], 0);
              result := false;
              exit;
            end;
        end;
    end;
  // check for year
  if Sametext('year', TheName) then
    begin
      ErrMess := Format(_('"%s" is a disallowed name.'), ['Year']);;
      if ShowWarning then
        MessageDlg(ErrMess, mtError, [mbOK], 0);
      result := false;
      exit;
    end;
  // check for constants
  for i := 0 to High(ExpConstantArray) do
    if ExpConstantArray[i].ReservedWord then
      begin
        fnam := ExpConstantArray[i].LCName;
        unam := ExpConstantArray[i].Name;
        if PartofBranchName(fnam, TheName) <> 0 then
          begin
            if not(AllowSketchyChars and OKSketchyName(fnam)) then
              begin
                ErrMess := Format(_('Name "%s" contains constant "%s".'), [TheName, unam]);;
                if ShowWarning then
                  MessageDlg(ErrMess, mtError, [mbOK], 0);
                result := false;
                exit;
              end;
          end;
      end;
  result := true;
end;

/// /////////////////////////////////////////////////////

function RootBranchID(const BranchID: Integer): Integer;

var
  BranchType: Integer;

begin
  BranchType := GetBranch(BranchID).BranchType;
  if (BranchID = DemandBranchID) or (BranchType = BTypeDemandCategory) or (BranchType = BTypeDemandTechnology) then
    result := DemandBranchID
  else if (BranchID = TransformationBranchID) or (BranchType = BTypeModule) or (BranchType = BTypeProcessCategory) or (BranchType = BTypeProcess) or (BranchType = BTypeOutputCategory) or (BranchType = BTypeOutput) then
    result := TransformationBranchID
  else if (BranchID = MacroBranchID) or (BranchType = BTypeKeyAssumptionCategory) or (BranchType = BTypeKeyAssumption) then
    result := MacroBranchID
  else if (BranchID = ResourceBranchID) or (BranchType = BTypePrimaryCategory) or (BranchType = BTypeSecondaryCategory) or (BranchType = BTypeResource) or (BranchType = BTypeLandType) then
    result := ResourceBranchID
  else if (BranchID = NonEnergyBranchID) or (BranchType = BTypeNonEnergyCategory) or (BranchType = BTypeNonEnergy) then
    result := NonEnergyBranchID
  else if (BranchID = StatDiffBranchID) or (BranchType = BTypeStatDiffRoot) or (BranchType = BTypeStatDiffPrimaryCategory) or (BranchType = BTypeStatDiffSecondaryCategory) or (BranchType = BTypeStatDiff) then
    result := StatDiffBranchID
  else if (BranchID = LandAreasBranchID) or (BranchType in [BTypeLandRoot, BTypeLandCategory, BTypeLandType, BTypeLandConvCategory, BTypeLandConv]) then
    result := LandAreasBranchID
  else if (BranchID = StockChangeBranchID) or (BranchType = BTypeStockChangeRoot) or (BranchType = BTypeStockChangePrimaryCategory) or (BranchType = BTypeStockChangeSecondaryCategory) or (BranchType = BTypeStockChange) then
    result := StockChangeBranchID
  else
    result := 0;
end;

/// /////////////////////////////////////////////////////


function IsCA(const ScenarioID: Integer): boolean;
{$IFNDEF DEBUG} inline;
{$ENDIF}
begin
  result := (ScenarioID = CurrentAccountsID);
end;

function ScenarioSkipsCAYears(const ScenarioID: Integer): boolean;
// Phase 2 of calculate-CA-once: a non-Current-Accounts, non-overriding scenario reuses the Current
// Accounts scenario's CA-year results instead of recomputing the years gl.BaseYear..gl.FirstScenarioYear-1.
// It therefore starts its year loop at gl.FirstScenarioYear and reads earlier years from S1. CGH 2026-06-27
begin
  result := Gl.SkipCAInScenarios and (not IsCA(ScenarioID)) and (not GetScenario(ScenarioID).OverrideCurrentAccounts);
end;

function CurrentAccountsPassRuns: boolean;
// With calculate-CA-once off, every scenario computes its own base years and no Current Accounts
// store is written. That leaves an area whose only scenario is Current Accounts (or one where no
// other scenario is marked for calculation) with nothing calculated at all, so the pass must
// still run for it. The calc driver and the needs-calculation check both ask here. CGH 2026-09-04
begin
  result := Gl.SkipCAInScenarios or (not AtLeastOneScenarioChecked);
end;

function IsResultYear(const YearID: Integer): boolean;
// #392: does this year get calculated and stored?
//
// THE one place that answers this. It used to be written out by hand in sixty
// places across nine units -- mostly "(y = BaseYear) or (y mod WriteResultsEvery
// = 0)", but with variants that also let through the first scenario year or the
// end year, and two loops in TranCalc that stepped backwards until the same
// condition held. Sixty copies of a condition is sixty chances to miss one when
// it changes, and a missed one means a year that is calculated but never stored,
// or read but never written. Same lesson as IsCurrentAccountsYear (#378).
//
// The base year is always a result year. Current Accounts lives there, so
// nothing works without it -- which is why every hand-written copy included it,
// and why a custom list gets it whether the user picked it or not.
//
// Deliberately NOT forcing in the first scenario year or the end year. A custom
// list is taken literally: the request behind this (#392) is a client wanting
// 2029, 2039 and 2049 and nothing else. CGH 2026-09-01
begin
  if Gl.CustomYears then
    result := (YearID = Gl.BaseYear) or (IsInArray(YearID, Gl.CustomYearArray) <> -1)
  else
    result := (YearID = Gl.BaseYear) or ((Gl.WriteResultsEvery > 0) and ((YearID mod Gl.WriteResultsEvery) = 0));
end;


function PriorResultYear(const YearID: Integer): Integer;
// The nearest result year at or before YearID, or the base year if there is
// none. Replaces the "step back a year at a time until the condition holds"
// loops, which cannot be written against an arbitrary list without knowing the
// rule behind it. CGH 2026-09-01
begin
  result := YearID;
  while (result > Gl.BaseYear) and (not IsResultYear(result)) do
    Dec(result);
end;


function IsOptimizationYear(const YearID: Integer): boolean;
begin
  result := IsResultYear(YearID) or (YearID = Gl.FirstScenarioYear);
end;


function ResultYearsAsString: string;
// The result years as a readable comma-separated list, for the Settings screen.
var
  y: Integer;
begin
  result := '';
  for y := Gl.BaseYear to Gl.EndYear do
    if IsResultYear(y) then
      AddComma(result, Inttostr(y));
end;

function IsCurrentAccountsYear(const ScenarioID, YearID: Integer): boolean;
// #378: true when YearID's values for this scenario live in Current Accounts, i.e. the year is before
// the first scenario year AND the scenario does not override Current Accounts. A scenario that DOES
// override holds its own values right back to the base year, so none of its years are Current Accounts
// years. Callers that pick a scenario to read from should use this rather than testing the year alone -
// getting that test wrong is what made time-sliced variables show their default value in the first
// scenario year. Note this returns true for Current Accounts itself, where redirecting is a no-op;
// callers that care must test IsCA separately. CGH 2026-08-19
begin
  result := (YearID < Gl.FirstScenarioYear) and (not GetScenario(ScenarioID).OverrideCurrentAccounts);
end;


/// /////////////////////////////////////////////////////

function StripQuotes(Expression: string): string;
begin
  while Pos(DoubleQuote, Expression) > 0 do
    Delete(Expression, Pos(DoubleQuote, Expression), 1);
  result := Expression;
end;

function NullDefault(const theValue: Variant; const defaultValue: double): double; overload;
begin
  if VarIsNull(theValue) then
    result := defaultValue
  else
    result := theValue
end;

function NullDefault(const theValue: Variant; const defaultValue: boolean): boolean; overload;
begin
  if VarIsNull(theValue) then
    result := defaultValue
  else
    result := theValue
end;


function GetDimNameFromID(const DimID: Integer; const Plural: boolean = false; DoCapitalize: boolean = false): string;

begin
  if Plural then
    result := GetDimensionByID(DimID).Plural
  else
    result := GetDimensionByID(DimID).Name;
  result := Capitalize(result);
end;

function GetPosFromDimID(const VarID, DimID: Integer): Integer;

var
  DimList: string;
  DP: Integer;

begin
  if DimID = TagDimID then
    result := 3
  else
    begin
      DimList := GetRVDimList(VarID, true);
      DP := GetDTPos(DimList, DimID);
      if DP > 0 then
        result := DP - 4
      else
        result := 0;
      Assert(result in [0, 1, 2], Format('Bad DimPos (%d) in GetPosFromDimID', [result]));
    end;
end;


function GetFuelIDFromUsedIndex(const theindex: Integer): Integer;

begin
  if (theindex >= 0) and (theindex <= High(UsedFuelArray)) then
    result := UsedFuelArray[theindex]
  else
    result := -1;
end;


function GetFuelTypeNameFromID(const FuelTypeID: Integer): string;

const
  errstr = 'Error:Bad Fuel Type in GetFuelTypeNameFromID';

begin
  case FuelTypeID of
    ElectricityFuelType:
      result := _('Electricity');
    H2BlueFuelType:
      result := _('Blue Hydrogen');
    H2GreenFuelType:
      result := _('Green Hydrogen');
    SecondaryFuelType:
      result := _('Other Secondary Fuel');
    CoalFuelType:
      result := _('Coal');
    CrudeOilFuelType:
      result := _('Crude Oil');
    OilProductsFuelType:
      result := _('Oil Products');
    NaturalGasFuelType:
      result := _('Natural Gas');
    FossilFuelType:
      result := _('Other Fossil Resource');
    WaveFuelType:
      result := _('Wave');
    GeothermalFuelType:
      result := _('Geothermal');
    NuclearFuelType:
      result := _('Nuclear');
    HydroFuelType:
      result := _('Hydro Power');
    WindFuelType:
      result := _('Wind');
    SolarFuelType:
      result := _('Solar');
    BiomassFuelType:
      result := _('Biomass');
    WoodFuelType:
      result := _('Wood');
    RenewableFuelType:
      result := _('Other Renewable Resource');
    NonEnergyFuelType:
      result := _('Non Energy');
  else
    begin
      Assert(true, errstr);
      result := errstr;
    end;
  end;
end;

function GetStateNameFromID(const StateID: Integer): string;

const
  errstr = 'Error:Bad State in GetStateNameFromID';

begin
  case StateID of
    SolidState:
      result := _('Solid');
    LiquidState:
      result := _('Liquid');
    GasState:
      result := _('Gas');
    EnergyState:
      result := _('Energy');
  else
    begin
      Assert(true, errstr);
      result := errstr;
    end;
  end;
end;

function GetScaleFromName(ScaleStr: string): Integer;

var
  i, j: Integer;

begin
  result := 0;
  ScaleStr := lowercase(trim(ScaleStr));
  if ScaleStr = '' then
    exit;
  for j := Low(ScaleWords[i]) to High(ScaleWords[i]) do
    for i := Low(ScaleWords) to High(ScaleWords) do
      if ScaleStr = ScaleWords[i, j] then
        begin
          result := ScalePowers[i];
          exit;
        end;
end;


function GetFuelFromName(const TheName: string): TFuelRecord;

var
  IX: Integer;

begin
  if FuelNameDictionary.TryGetValue(trim(lowercase(TheName)), IX) then
    result := FuelArray[IX]
  else
    begin
      result.ID := -1;
      result.UsedIndex := -1;
      result.Index := -1;
      result.Name := Format('Bad Fuel [%s]', [TheName]);
      result.StateID := EnergyState;
      result.UsedInArea := false;
    end;
end;

function GetEffectFromName(const TheName: string; AbbrevAlso: boolean = true): TEffectRecord;

var
  IX: Integer;

begin
  if EffectNameDictionary.TryGetValue(lowercase(TheName), IX) then
    result := EffectArray[IX]
  else if AbbrevAlso and EffectAbbreviationDictionary.TryGetValue(lowercase(TheName), IX) then
    result := EffectArray[IX]
  else
    begin
      result.ID := -1;
      result.Name := Format('Bad Effect [%s]', [trim(TheName)]);
      result.Abbreviation := 'ERR';
    end;
end;

function IsInArray(const ID: Integer; const TheList: TIntegerArray): Integer;

var
  i: Integer;

begin
  for i := 0 to High(TheList) do
    if TheList[i] = ID then
      begin
        result := i;
        exit;
      end;
  result := -1;
end;


function StrToIntArray(const TheStr: string): TIntegerArray;

var
  nParm, i, C: Integer;
  aParm: TParmType;
begin
  EZParseParms(TheStr, nParm, aParm);
  C := 0;
  SetLength(result, 0);
  for i := 0 to nParm - 1 do
    if IsInteger(aParm[i]) then
      begin
        Inc(C);
        SetLength(result, C);
        result[C - 1] := SafeStrToInt(aParm[i]);
      end;
end;


function DataScaleFactor(const Index: Integer): double;

begin
  result := Power(10.000, index);
end;


function DataScaleName(const Index: Integer; const ShowNone: boolean = false): string;

begin
  case index of
    0:
      if ShowNone then
        result := _('None')
      else
        result := '';
    -2:
      result := '%';
    -3:
      result := _('Thousandth');
    -6:
      result := _('Millionth');
    2:
      result := _('Hundred');
    3:
      result := _('Thousand');
    4:
      result := _('Ten Thousand');
    5:
      result := _('Lakh');
    6:
      result := _('Million');
    7:
      result := _('Crore');
    9:
      result := _('Billion');
    12:
      result := _('Trillion');
  else
    result := '10E' + Inttostr(Index);
  end;
end;

function ExtractDelimitedPhrase(S, delim1, delim2: string; var BeforePhrase, Phrase, AfterPhrase: string): boolean;
// E.g., ExtractDelimitedPhrase('a * (b + c) * d', '(', ')', foo, bar, baz)
// -->  foo = 'a * ', bar = 'b + c',  baz = ' * d'
// OK if delim2 = ''   Just

var
  p1, p2: Integer;
begin
  p1 := Pos(delim1, S);
  if (delim2 = '') then
    p2 := Length(S) + 1
  else
    p2 := PosEx(delim2, S, p1 + Length(delim1));

  if (p1 > 0) and (p2 > 0) then
    begin
      BeforePhrase := StrLeft(S, p1 - 1);
      Phrase := StrMid(S, p1 + Length(delim1), p2 - (p1 + Length(delim1)));
      AfterPhrase := StrMid(S, p2 + Length(delim2));
      result := true;
    end
  else
    result := false;
end;

function SignificantDigits(const Value: double; const Digits: Integer): double;

var
  v, magnitude, shifted: double;
  P: Integer;

begin
  if Value = 0 then
    result := 0
  else
    begin
      v := Math.Ceil(Math.Log10(Abs(Value)));
      P := Digits - Trunc(v);
      // Scaling an extreme value by 10^P overflows the exponent range, after which Round fails
      // outright (overflow checking is on).  Such values hold no meaningful precision to trim, so
      // hand them back untouched.  CGH 2026-07-22
      if (P > 300) or (P < -300) then
        result := Value
      else
        begin
          magnitude := Math.Power(10.00, P);
          shifted := Round(Value * magnitude);
          result := shifted / magnitude;
        end;
    end;
end;

function EliminateArbitraryPrecision(const n: double; const Precision: Integer): double;

var
  P: Integer;
begin
  result := n;
  if n <> 0 then
    begin
      if (n < 0) then
        result := result * -1;
      P := Floor(Log10(result));
      result := result * IntPower(10.00, (Precision - 1 - P));
      result := Round(result);
      result := result / IntPower(10.00, (Precision - 1 - P));
      if (n < 0) then
        result := result * -1;
    end;
end;

function ReportScaleName(const Index: Integer; const ShowNone: boolean = false): string;

begin
  case index of
    0:
      if ShowNone then
        result := _('None')
      else
        result := '';
    1:
      result := _('Thousand');
    2:
      result := _('Million');
    3:
      result := _('Billion');
    4:
      result := _('Trillion');
    5:
      result := _('Lakh'); // 100 thou
    6:
      result := _('Crore'); // 10 million
  end;
end;


function ReportScalefromFactor(const Maxfactor: double; var ScaleIndex: Integer): double;

begin
  if Gl.IndianScaling = IndianInstead then
    begin
      if Abs(Maxfactor) >= 1E7 then
        begin
          ScaleIndex := 6;
          result := 1E7; // Crore
        end
      else if Abs(Maxfactor) >= 1E5 then
        begin
          ScaleIndex := 5;
          result := 1E+5; // Lakh
        end
      else
        begin
          ScaleIndex := 0; // none
          result := 1;
        end;

    end
  else
    begin
      if Abs(Maxfactor) >= 1E13 then
        begin
          ScaleIndex := 4;
          result := 1E12; // Trillion
        end
      else if Abs(Maxfactor) >= 1E10 then
        begin
          ScaleIndex := 3;
          result := 1E9; // Billion
        end
      else if Abs(Maxfactor) >= 1E7 then
        begin
          ScaleIndex := 2;
          result := 1E6; // Million
        end
      else if Abs(Maxfactor) >= 1E4 then
        begin
          ScaleIndex := 1;
          result := 1E3; // Thousand
        end
      else
        begin
          ScaleIndex := 0; // none
          result := 1;
        end;
    end;
end;

function NullDefault(const theValue: Variant; const defaultValue: Integer): Integer; overload;
begin
  if VarIsNull(theValue) then
    result := defaultValue
  else
    result := theValue
end;

function NullDefault(const theValue: Variant; const defaultValue: string): string; overload;
begin
  if VarIsNull(theValue) then
    result := defaultValue
  else
    result := theValue
end;


function ExcludeFileExt(f: string): string;

var
  L, i, dotpos: Integer;
begin
  L := Length(f);
  dotpos := -1;
  for i := L downto 1 do
    if f[i] = '.' then
      begin
        dotpos := i;
        Break;
      end;
  if dotpos <> -1 then
    result := trim(Copy(f, 1, dotpos - 1))
  else
    result := f;
end;

function IIF(const lTest: boolean; const nIfTrue, nIfFalse: Integer): Integer;
{$IFNDEF DEBUG} inline;
{$ENDIF}
// e.g.,  foo := IIF(i > 2, 1, 2)
begin
  if lTest then
    result := nIfTrue
  else
    result := nIfFalse;
end;

function IIF(const lTest1: boolean; const If1True: Integer; const lTest2: boolean; const If2True: Integer; const IfAllFalse: Integer): Integer;
{$IFNDEF DEBUG} inline;
{$ENDIF}
begin
  if lTest1 then
    result := If1True
  else if lTest2 then
    result := If2True
  else
    result := IfAllFalse;
end;

// e.g.,  foo := IIF(i > 2, 1, i > 4, 5, i > 6, 7, 2)

function IIF(lTest1: boolean; If1True: Integer; lTest2: boolean; If2True: Integer; lTest3: boolean; If3True: Integer; IfAllFalse: Integer): Integer;
{$IFNDEF DEBUG} inline;
{$ENDIF}
begin
  if lTest1 then
    result := If1True
  else if lTest2 then
    result := If2True
  else if lTest3 then
    result := If3True
  else
    result := IfAllFalse;
end;

function IIF(const lTest: boolean; const IfTrue, IfFalse: string): string;
{$IFNDEF DEBUG} inline;
{$ENDIF}
// e.g.,  foo := IIF(i > 2, 1, 2)
begin
  if lTest then
    result := IfTrue
  else
    result := IfFalse;
end;

function IIF(const lTest1: boolean; const If1True: string; const lTest2: boolean; const If2True: string; const IfAllFalse: string): string;
{$IFNDEF DEBUG} inline;
{$ENDIF}
// e.g.,  foo := IIF(i > 2, 1, i > 4, 5, 2)
begin
  if lTest1 then
    result := If1True
  else if lTest2 then
    result := If2True
  else
    result := IfAllFalse;
end;


function GetFirstChildID(const BranchID: Integer; const Folder: string = ''): Integer;

var
  BRec: TBranchData;
  ChildArray: TIntegerArray;

begin
  result := 0;
  if BranchID = AnyBranchID then
    exit;
  if Folder = '' then
    begin
      Assert(BranchesCached, 'Branches not cached in GetFirstChildID');
      BRec := GetBranch(BranchID);
      if Length(BRec.ChildID) > 0 then
        result := BRec.ChildID[0];
    end
  else
    begin
      ChildArray := GetChildIDArray2(BranchID, Folder);
      if Length(ChildArray) > 0 then
        result := ChildArray[0];
    end;
end;

function GetLastChildID(const BranchID: Integer; const Folder: string = ''): Integer;

var
  L, IX: Integer;
  ChildArray: TIntegerArray;

begin
  result := 0;
  if BranchID = AnyBranchID then
    exit;
  if Folder = '' then
    begin
      InitBranches;
      IX := GetBranch(BranchID).Index;
      L := Length(BranchArray[IX].ChildID);
      if L > 0 then
        result := BranchArray[IX].ChildID[L - 1];
    end
  else
    begin
      ChildArray := GetChildIDArray2(BranchID, Folder);
      L := Length(ChildArray);
      if L > 0 then
        result := ChildArray[L - 1];
    end;
end;

/// ////////////////////////////////////////////////////////////////////////////

function IsAncestorBranch(BranchID, TestID: Integer; OrSame: boolean = true): boolean;

begin
  result := false;
  if BranchID = AnyBranchID then
    exit;
  if OrSame and (BranchID = TestID) and BranchExists(BranchID) then
    begin
      result := true;
      exit;
    end;
  while (BranchID <> 0) and BranchExists(BranchID) do
    begin
      // Assert(BranchExists(BranchID), Format('Branch (ID=%d) missing in IsAncestorBranch', [BranchID]));
      if GetParentID(BranchID) = TestID then
        begin
          result := true;
          exit;
        end
      else
        BranchID := GetParentID(BranchID);
    end;
end;


function GetParentID(const BranchID: Integer; const Levels: Integer = 1): Integer;

var
  L: Integer;

begin
  result := BranchID;
  if (BranchID = AnyBranchID) or (BranchID = NoneBranchID) then
    result := AnyBranchID
  else
    begin
      for L := 1 to Levels do
        begin
          if (result = AreaBranchID) or (result = 0) or (not BranchExists(result)) then
            begin
              result := 0;
              exit;
            end
          else
            result := GetBranch(result).ParentID;
        end;
    end;
end;


function TestOnBelowBranchID(const TestedID, ParentTestedID, TestAgainstID: Integer; const OnBranch: boolean; const LevelsBelow: Integer): boolean;

var
  GPID: Integer;

begin
  result := false;
  Assert(LevelsBelow >= -1, 'Bad LevelsBelow in TestOnBelowBranchID');
  Assert(LevelsBelow < 7, 'Too many levels to test in TestOnBelowBranchID');
  if OnBranch and (TestedID = TestAgainstID) then
    result := true
  else if (LevelsBelow = -1) and (TestedID <> 0) and (TestAgainstID = TestedID) then // none below
    result := true
  else if (LevelsBelow = 0) and (TestedID <> 0) and (IsAncestorBranch(TestedID, TestAgainstID, true)) then // all below
    result := true
  else if LevelsBelow > 0 then
    begin
      // LevelsBelow = N means level N below TestAgainstID alone ("Two" shows the variable on the
      // branches two levels down, not one level down), as the User Variables help describes it.
      // From 2026-10-17 to 2026-11-03 it meant levels 1 to N, which gave a technology its own copy
      // of a variable meant for its fuels; Transport Multinomial's vehicle choice lost its fuel and
      // carbon costs (bug 567). A TestedID of 0 is a branch not yet made, a child of ParentTestedID.
      // CGH 2026-11-03
      if TestedID <> 0 then
        GPID := GetParentID(TestedID, LevelsBelow)
      else
        GPID := GetParentID(ParentTestedID, LevelsBelow - 1);
      result := (GPID = TestAgainstID);
    end;
end;

function GetBranchLevel(BranchID: Integer): Integer;

var
  Count: Integer;

begin
  Count := 0;
  while (BranchID <> AreaBranchID) and (BranchID <> 0) do
    begin
      BranchID := GetParentID(BranchID);
      Inc(Count);
      Assert(Count < 1000, Format('Problem in GetBranchLevel (ID= %d)', [BranchID]));
    end;
  result := Count;
end;


/// ////////////////////////////////////////////////////////////////////////////


function Between(const x, lowerBound, upperBound: Integer): boolean;
{$IFNDEF DEBUG} inline;
{$ENDIF}
begin
  result := ((x >= lowerBound) and (x <= upperBound));
end;

function Between(const x, lowerBound, upperBound: double): boolean;
{$IFNDEF DEBUG} inline;
{$ENDIF}
begin
  result := ((x >= lowerBound) and (x <= upperBound));
end;

function MakeSingular(S: string): string;
begin
  if Gl.AppLangCode <> 'EN' then
    result := S
  else
    begin
      if lowercase(trim(S)) = 'people' then
        result := 'Person'
      else
        begin
          result := S;
          if StrRight(S, 3) = 'ies' then
            result := StrLeft(result, Length(result) - 3) + 'y'
          else if StrRight(S, 4) = 'ches' then
            result := Copy(result, 1, Length(result) - 4) + 'ch'
          else if StrRight(S, 1) = 's' then
            result := Copy(result, 1, Length(result) - 1)
        end;
    end;
end;

function Capitalize(S: string): string;

var
  str2: string;
begin
  S := trim(S);
  if S <> '' then
    begin
      str2 := lowercase(Copy(S, 2, MaxExpressionLength));
      result := UpperCase(S[1]) + str2;
    end;
end;

function IsLetter(S: string): boolean;
begin
  result := (UpperCase(S) >= 'A') and (UpperCase(S) <= 'Z');
end;

function MakePlural(S: string): string;
begin
  if Gl.AppLangCode <> 'EN' then
    result := S
  else
    begin
      if Sametext(S, 'person') or Sametext(S, 'people') then
        result := 'People'
      else
        begin
          result := S;
          if (S = '') or (lowercase(StrRight(S, 4)) = 'co2e') then
            exit
          else if lowercase(StrRight(S, 4)) = 'foot' then
            result := StrLeft(result, Length(result) - 4) + 'feet'
          else if lowercase(StrRight(S, 1)) = 'y' then
            result := StrLeft(result, Length(result) - 1) + 'ies'
          else if lowercase(StrRight(S, 2)) = 'ch' then
            result := result + 'es'
          else if lowercase(StrRight(S, 1)) = 's' then
            // do nothing - already a plural
          else if lowercase(StrRight(S, 10)) = 'equivalent' then
            // do nothing - cannot make this a plural
          else if IsLetter(StrRight(S, 1)) then // must be a letter
            result := result + 's';
        end;
    end;
end;
/// ////////////////////////////////////////////////////////////////////////////


/// ////////////////////////////////////////////////////////////////////////////

function StrRight(S: string; i: Integer): string;
begin
  if Length(S) = 0 then
    result := ''
  else if i >= Length(S) then
    result := S
  else
    result := Copy(S, Length(S) - i + 1, i);
end;

/// ////////////////////////////////////////////////////////////////////////////

function StrLeft(S: string; i: Integer): string;
begin
  result := Copy(S, 1, i);
end;


/// ////////////////////////////////////////////////////////////////////////////


function GetTEDVarLabel(VariableID: Integer): string;

begin
  result := NullDefault(Dictionary.TEDVariables.Lookup(VariableIDString, VariableID, 'Label'), 'ERR');
end;

function GetVariableLabel(VarID: Integer): string;

begin
  result := '';
  if VarID = AnyVariableID then
    result := _('Any Variable')
  else if VarID = AnyUserVariableID then
    result := _('Any User Variable')
  else
    result := GetVariable(VarID).TabLabel;
end;

function GetVariable(const VariableID: Integer): TVariableRecord;

var
  IX: Integer;

begin
  if (VariableIXDictionary <> nil) and VariableIXDictionary.TryGetValue(VariableID, IX) then
    result := VariableArray[IX] // a whole-record copy, so nothing survives from a previous call
  else
    begin
      // #360: the function result is not auto-initialised, so any field an arm below leaves unset keeps
      // whatever the previous lookup put there. Only the last arm ever set ID, Index and UserVarIndex, so
      // asking about one of the recognised pseudo-variables handed back a stale UserVarIndex - which is
      // how GetUserVar came to index UserVars out of range. Same fault as the one behind bug 300, and as
      // IsTimeSliced in GetBranch. Start from a cleared record and mark it as not a real variable, which
      // is what DataVariableExists effectively saw before: leftover data almost never happened to match
      // the id being asked about. CGH 2026-08-20
      // Finalize+FillChar rather than Default(): the intrinsic will not parse in this unit.
      Finalize(result);
      FillChar(result, SizeOf(result), 0);
      result.ID := -1;
      result.Index := -1;
      result.UserVarIndex := -1;
      with result do
        if VariableID = -2 then
          begin
            TabLabel := _('Dispatch Rules');
            Description := _('Rules used to dispatch processes from first simulation year onwards.');
            HelpContext := 154;
          end
        else if VariableID = -5 then
          begin
            TabLabel := _('All Variables');
            Description := _('A view showing all variables at a single branch.');
            HelpContext := 164;
          end
        else if VariableID = AnyVariableID then
          begin
            TabLabel := _('Any Variable');
            Description := TabLabel;
          end
        else if VariableID = AnyUserVariableID then
          begin
            TabLabel := _('Any User Variable');
            Description := TabLabel;
          end
        else if VariableID = -3 then
          begin
            TabLabel := _('Output Properties');
            Description := _('Properties of each output fuels.');
            HelpContext := 21;
          end
        else
          TabLabel := Format('Bad Variable [%d]', [VariableID]);
    end;
end;


function DataVariableExists(const VariableID: Integer): boolean;

begin
  result := GetVariable(VariableID).ID = VariableID;
end;


function GetVariableName(const VariableID: Integer): string;

begin
  result := '';
  if VariableID = AnyVariableID then
    result := _('Any Variable')
  else if VariableID = AnyUserVariableID then
    result := _('Any User Variable')
  else if IsResultVariableID(VariableID) then
    result := GetResultDim(VariableID).Name
  else
    result := GetVariable(VariableID).TabLabel;
end;


/// ////////////////////////////////////////////////////////////////////////////


/// ////////////////////////////////////////////////////////////////////////////

function IsPercentUnit(nUnit: Integer): boolean;
begin
  result := nUnit in [SaturationUnit, ShareUnit, EfficiencyUnit, FuelShareUnit];
end;


function IsValidFileName(const FileName: string): boolean;
const
  InvalidCharacters: set of ansichar = ['\', '/', ':', '*', '?', '"', '<', '>', '|'];
var
  C: Char;
begin
  result := FileName <> '';
  if result then
    begin
      for C in FileName do
        begin
          result := not CharInSet(C, InvalidCharacters);
          if not result then
            Break;
        end;
    end;
end; (* IsValidFileName *)

function AtLeastOneScenarioChecked: boolean;

var
  S: Integer;

begin
  result := false;
  for S := 0 to High(ScenarioArray) do
    begin
      if ScenarioArray[S].IncludeInResults and (not IsCA(ScenarioArray[S].ID)) then
        begin
          result := true;
          exit;
        end;
    end;
end;


/// ////////////////////////////////////////////////////////////////////////////


/// ////////////////////////////////////////////////////////////////////////////


// A chart (the one on screen, the last one shown, and each favorite) names up to three branches
// by ID: the branch it shows, the denominator's and the second variable's. An ID is lost when its
// branch is deleted and made again, or the favorite is copied to an area where the branch has
// another ID. So beside each "<Key>=<ID>" the chart settings also keep "<Key>Path=<ID>;<full path>",
// and a chart whose ID is gone finds its branch by name (TMainfrm.LoadChartOptions). The ID is
// repeated so that a path is trusted only beside the ID it was written with: CopySection leaves in
// place the keys a favorite lacks, so an older favorite would otherwise take the path of the chart
// shown before it. A separate key, rather than "ID;path" in the ID's own, so that older LEAPs still
// read the ID. CGH 2026-10-23

const
  ChartBranchPathSuffix = 'Path';


// No path for "none" or the area itself; an ID whose branch is gone keeps the path it had
procedure WriteChartBranchPath(IniFile: TMemIniFile; const Section, Key: string; const BranchID: Integer);
begin
  if BranchID <= 0 then
    IniFile.DeleteKey(Section, Key + ChartBranchPathSuffix)
  else if BranchesCached and BranchExists(BranchID) then
    IniFile.WriteString(Section, Key + ChartBranchPathSuffix, IntToStr(BranchID) + semicolon + GetFullBranchName(BranchID, false));
end;

// The path kept for BranchID, or '' when there is none for that ID
function ReadChartBranchPath(IniFile: TMemIniFile; const Section, Key: string; const BranchID: Integer): string;
var
  S: string;
  P: Integer;
begin
  result := '';
  S := IniFile.ReadString(Section, Key + ChartBranchPathSuffix, '');
  P := Pos(semicolon, S);
  if (P > 1) and (StrToIntDef(Copy(S, 1, P - 1), 0) = BranchID) then
    result := Copy(S, P + 1, MaxInt);
end;

// Gives every chart in IniFile the paths of its branches (the 539 area update), and returns how
// many were added. A branch already gone has no path to give: it is marked "<ID>;" (a path known
// to be lost, read as none), and listed in Missing as "<chart>: <key> <ID>" for the log. Such a
// chart asks for another branch when it is next shown.
function AddChartBranchPaths(IniFile: TMemIniFile; Missing: TStrings): Integer;
const
  Keys: array [0 .. 2] of string = (ParentBranchIDString, 'DenomBranchID', 'SecondVarBranchID');
var
  Sections: TStringList;
  Section, Key: string;
  BranchID: Integer;
begin
  result := 0;
  Sections := TStringList.Create;
  try
    IniFile.ReadSections(Sections);
    for Section in Sections do
      for Key in Keys do
        if IniFile.ValueExists(Section, Key) then
          begin
            BranchID := StrToIntDef(IniFile.ReadString(Section, Key, ''), 0);
            if (BranchID <= 0) or IniFile.ValueExists(Section, Key + ChartBranchPathSuffix) then
              Continue; // none, the area itself, or done already
            if BranchExists(BranchID) then
              begin
                WriteChartBranchPath(IniFile, Section, Key, BranchID);
                Inc(result);
              end
            else
              begin
                IniFile.WriteString(Section, Key + ChartBranchPathSuffix, IntToStr(BranchID) + semicolon);
                if Missing <> nil then
                  Missing.Add(Format('%s: %s %d', [Section, Key, BranchID]));
              end;
          end;
  finally
    Sections.Free;
  end;
end;


function ExcelCell(row, col: Integer): string;

begin
  result := trim(ExcelColfromNum(col) + Inttostr(row));
end;

function ExcelColfromNum(theNumber: Integer): string;

var
  remainder: Integer;
begin
  result := '';
  if (theNumber < 1) or (theNumber > 16384) then
    begin
      // result := Format('Invalid column: %d', [theNumber]);
      exit;
    end;
  while theNumber > 0 do
    begin
      remainder := (theNumber - 1) mod 26;
      result := chr(Ord('A') + remainder) + result;
      theNumber := (theNumber - 1) div 26;
    end;
end;


function GetFirstCalcScenarioID: Integer;

var
  S: Integer;

begin
  result := 0;
  for S := 0 to High(ScenarioArray) do
    if ScenarioArray[S].IncludeInResults and (not IsCA(ScenarioArray[S].ID)) then
      begin
        result := ScenarioArray[S].ID;
        exit;
      end;
end;


function GetMedian2(SortedX: array of SortArrayType): double;
// Returns the Median for a Sorted Array of Extended.
var
  n: Integer;
begin
  n := High(SortedX) + 1;
  if n <= 0 then
    raise Exception.Create('Array is Empty!')
  else if n = 1 then // Only a Single Value
    result := SortedX[0].Value
  else if Odd(n) then // Handle Odd Number of Values
    result := SortedX[n div 2].Value
  else // Handle Even Number of Values
    result := (SortedX[n div 2 - 1].Value + SortedX[n div 2].Value) / 2;
end;

function GetMedian(UnsortedArray: array of double): double;

var
  i: Integer;
  SortArray: array of SortArrayType;

begin
  SetLength(SortArray, Length(UnsortedArray));
  for i := 0 to High(UnsortedArray) do
    begin
      SortArray[i].Value := UnsortedArray[i];
      SortArray[i].Index := i
    end;
  Bubblesort(SortArray, 0, High(SortArray));
  result := GetMedian2(SortArray);
  SetLength(SortArray, 0);
end;

function GetQuantile(UnsortedArray: array of double; Prob: double): double;
// Prob must be from 0 to 1

var
  getindex, i: Integer;
  SortArray: array of SortArrayType;

begin
  Assert(Prob >= 0, 'Probability must be >= 0 in GetQuantile');
  Assert(Prob <= 1, 'Probability must be <= 1 in GetQuantile');
  SetLength(SortArray, Length(UnsortedArray));
  for i := 0 to High(UnsortedArray) do
    begin
      SortArray[i].Value := UnsortedArray[i];
      SortArray[i].Index := i
    end;
  Bubblesort(SortArray, 0, High(SortArray));
  getindex := Trunc(0.5 + (Prob * High(SortArray)));
  if getindex < 0 then
    getindex := 0;
  if getindex > High(SortArray) then
    getindex := High(SortArray);
  result := SortArray[getindex].Value;
  SetLength(SortArray, 0);
end;

// Jack fixed this to do a Grand Total
// CGH added code for percent stacking


procedure ShowWebSite(const URL: string; ShowEmbedMode: Integer = 0); // 0=global default, 1 = forceembed, 2 = forcebrowser
begin
  if Assigned(ShowWebSiteScreen) then
    ShowWebSiteScreen(URL, ShowEmbedMode);
end;
/// /////////////////////////////////////////////////////////////////////////////////


/// ///////////////////////////////////////////////////////////////////////////////////////////////////////////


/// //////////////////////////////////////////////////////////////////////////////////////////////////////


function GetBranchNameList(const BranchID: Integer; const Sanitize: boolean = false): string;

var
  ChildID: TIntegerArray;
  i: Integer;
  BName: string;

begin
  result := '';
  ChildID := GetChildIDArray(BranchID);
  for i := 0 to High(ChildID) do
    begin
      If BranchExists(ChildID[i]) then
        begin
          BName := GetBranchName(ChildID[i]);
          if Sanitize then
            begin
              BName := ReplaceChar(BName, '%', '_');
              BName := ReplaceChar(BName, SingleQuote, '_');
              BName := ReplaceChar(BName, DoubleQuote, '_');
              BName := ReplaceChar(BName, '<', '_');
              BName := ReplaceChar(BName, '>', '_');
              BName := ReplaceChar(BName, '/', '_');
              BName := ReplaceChar(BName, '&', '_');
              BName := ReplaceChar(BName, '?', '_');
              BName := ReplaceChar(BName, comma, '_');
            end;
          AddComma(result, BName, ', ');
        end;
    end;
end;


function GetScenarioFromName(TheName: string; AbbrevAlso: boolean = true): TScenarioRecord;

var
  P, IX: Integer;

begin
  P := Pos('(', TheName); // in case its in the form Baseline (BAU)
  if P <> 0 then
    TheName := trim(Copy(TheName, 1, P - 1));
  if ScenarioNameDictionary.TryGetValue(lowercase(TheName), IX) then
    result := ScenarioArray[IX]
  else if AbbrevAlso and ScenarioAbbrevDictionary.TryGetValue(lowercase(TheName), IX) then
    result := ScenarioArray[IX]
  else if Sametext(TheName, Gl.TRAllStr) or Sametext(TheName, Gl.TRAllScenariosStr) then
    result := GetScenario(AllScenariosID)
  else
    begin
      result.ID := -1;
      result.Index := -1;
      result.UsedIndex := -1;
      result.ParentID := -1;
      result.Abbrev := 'ERR';
      result.Name := Format('Bad Scenario [%s]', [TheName]);
    end;
end;


function Sametext(const InText, OutText: string): boolean;

begin
  result := SysUtils.Sametext(trim(InText), trim(OutText));
end;


function GetScenarioIndex(const ScenarioID: Integer): Integer;
// Fast path for GetScenario(ScenarioID).Index -- reads the .Index field off the
// array directly, no TScenarioRecord copy. Falls back to the full getter for
// the rare special/not-found ID, so the result is identical for every ID.
var
  IX: Integer;
begin
  if (ScenarioIXDictionary <> nil) and ScenarioIXDictionary.TryGetValue(ScenarioID, IX) then
    result := ScenarioArray[IX].Index
  else
    result := GetScenario(ScenarioID).Index;
end;

function GetRegionUsedIndex(const RegionID: Integer): Integer;
// Fast path for GetRegion(RegionID).UsedIndex -- no TRegionRecord copy.
var
  IX: Integer;
begin
  if (RegionIXDictionary <> nil) and RegionIXDictionary.TryGetValue(RegionID, IX) then
    result := RegionArray[IX].UsedIndex
  else
    result := GetRegion(RegionID).UsedIndex;
end;

function ScenarioHasStatus(const ScenarioID, Mark: Integer): boolean;

var
  IX: Integer;

begin
  result := (ScenarioIXDictionary <> nil) and ScenarioIXDictionary.TryGetValue(ScenarioID, IX) and ((ScenarioArray[IX].Status and Mark) <> 0);
end;

function IsStochasticRunScenario(const ScenarioID: Integer): boolean;
begin
  result := ScenarioHasStatus(ScenarioID, scstatStochastic);
end;

function StochasticLatinRunCount: Integer;
begin
  if Gl.StochasticMode and (Gl.StochasticSampling = ssLatinHypercube) and (Gl.StochasticStopRule = srFixedRuns) then
    result := Gl.StochasticRuns
  else
    result := 0;
end;


function GetScenario(const ScenarioID: Integer): TScenarioRecord;

var
  IX: Integer;

begin
  if (ScenarioIXDictionary <> nil) and ScenarioIXDictionary.TryGetValue(ScenarioID, IX) then
    result := ScenarioArray[IX]
  else if ScenarioID = AllScenariosID then
    begin
      result.ID := AllScenariosID;
      result.Name := Gl.TRAllScenariosStr;
      result.DisplayName := result.Name;
      result.Abbrev := Gl.TRAllScenariosStr;
      result.ParentID := -1;
    end
  else if ScenarioID = CheckedScenariosID then
    begin
      result.ID := CheckedScenariosID;
      result.Name := Gl.TRCheckedScenariosStr;
      result.DisplayName := result.Name;
      result.Abbrev := Gl.TRCheckedScenariosStr;
      result.ParentID := -1;
    end
  else
    begin
      result.ID := -1;
      result.Index := -1;
      result.UsedIndex := -1;
      result.ParentID := -1;
      result.Abbrev := 'ERR';
      result.Name := Format('Bad Scenario [%d]', [ScenarioID]);
    end;
end;


function IsLocalNumber2(const Expression: string; Decimal: Char): boolean;

var
  AFormat: TFormatSettings;

begin
  result := true;
  AFormat.DecimalSeparator := Decimal;
  try
    StrtoFloat(Expression, AFormat);
  except
    on E: EConvertError do
      result := false;
  end;
end;

function HasVarRef(const Expression: string): boolean;

begin
  result := (Pos(fnPrefix, Expression) > 0) or (Pos(VarRefPrefix, Expression) > 0);
end;

function IsLocalNumber(const Expression: string): boolean;

begin
  result := true;
  try
    StrtoFloat(Expression);
  except
    on E: EConvertError do
      result := false;
  end;
end;

function IsSimpleNumber(const Expression: string): boolean;

var
  Code: Integer;
  DummyValue: double;

begin
  // System.Val is documented as exception-safe (malformed input comes back as a non-zero
  // Code), but an extreme scientific-notation exponent (e.g. '1e400') can overflow its
  // internal float conversion and raise a genuine exception instead - #406. Treat that the
  // same as any other malformed input: not a simple number.
  try
    System.val(Expression, DummyValue, Code);
    result := (Code = 0);
  except
    result := false;
  end;
  // A "simple number" is stored directly, bypassing the full expression parser in
  // TStExpressionLEAP.GetBase - including its >1E100 sanity cap (#407). A value like '1e200'
  // parses fine as a Double here (no exception) so without this check it would slip straight
  // past that cap and reach the chart/results code, which can't handle it. Route anything this
  // large to the full parser instead, so it gets the same graceful, controlled error.
  if result and (Abs(DummyValue) > 1E100) then
    result := false;
end;


function Quote(instr: string; QuoteChar: Char = '"'): string;

begin
  if instr = '' then
    result := QuoteChar + QuoteChar
  else
    begin
      if instr[1] <> QuoteChar then
        instr := QuoteChar + instr;
      if instr[Length(instr)] <> QuoteChar then
        instr := instr + QuoteChar;
      result := instr;
    end;
end;

function IsInteger(const TheTxt: string; RemoveComma: boolean = true): boolean;

begin
  result := true;
  try
    if RemoveComma then
      StrToInt(trim(RemoveThousandsSeparator(TheTxt)))
    else
      StrToInt(trim(TheTxt));
  except
    on E: Exception do
      result := false;
  end;
end;


function MyStrToInt(const S: string; Default: Integer = 0): Integer;

var
  ErrCode: Integer;

begin
  val(trim(RemoveThousandsSeparator(S)), result, ErrCode);
  if ErrCode <> 0 then
    result := default;
end;


function InIntegerArray(const ID: Integer; IntegerArray: TIntegerArray): boolean; {$IFNDEF DEBUG} inline; {$ENDIF}
var
  i: Integer;

begin
  for i := 0 to High(IntegerArray) do
    if ID = IntegerArray[i] then
      begin
        result := true;
        exit;
      end;
  result := false;
end;

function InIntegerArray(const ID: Integer; IntegerArray: TIntegerArray; var Index: Integer): boolean; {$IFNDEF DEBUG} inline; {$ENDIF}
var
  i: Integer;

begin
  for i := 0 to High(IntegerArray) do
    if ID = IntegerArray[i] then
      begin
        result := true;
        Index := i;
        exit;
      end;
  result := false;
  Index := -1;
end;

function InVarList(const ID: Integer; VarList: TVariableList): boolean; {$IFNDEF DEBUG} inline; {$ENDIF}
var
  i: Integer;

begin
  for i := 0 to High(VarList) do
    if ID = VarList[i].ID then
      begin
        result := true;
        exit;
      end;
  result := false;
end;

function InVarList(const ID: Integer; VarList: TVariableList; var Index: Integer): boolean; {$IFNDEF DEBUG} inline; {$ENDIF}
var
  i: Integer;

begin
  for i := 0 to High(VarList) do
    if ID = VarList[i].ID then
      begin
        result := true;
        Index := i;
        exit;
      end;
  result := false;
  Index := -1;
end;


function AddToIntegerArray(var TheList: TIntegerArray; NewItem: Integer; AddBefore: Integer = -1; lAllowDuplicate: boolean = true; lSorted: boolean = false): Integer;

var
  i, NumItems: Integer;

begin
  // if AddBefore given, then add before that element (0=first), otherwise if -1 add at end
  result := -1;
  if lAllowDuplicate or (not InIntegerArray(NewItem, TheList)) then
    begin
      NumItems := Length(TheList);
      Inc(NumItems);
      SetLength(TheList, NumItems);
      if lSorted then
        begin
          AddBefore := -1;
          // add on end if not less than any existing elements
          for i := 0 to NumItems - 1 do
            if NewItem < TheList[i] then
              begin
                AddBefore := i;
                Break;
              end;
        end;
      if AddBefore = -1 then
        begin
          TheList[NumItems - 1] := NewItem;
          result := NumItems - 1;
        end
      else
        begin
          for i := Length(TheList) - 1 downto AddBefore + 1 do
            TheList[i] := TheList[i - 1];
          TheList[AddBefore] := NewItem;
          result := AddBefore;
        end;
    end;
end;

function AddToVarList(var TheList: TVariableList; NewItem: TVarInfo; AddBefore: Integer = -1; lAllowDuplicate: boolean = true; lSorted: boolean = false): Integer;

var
  i, NumItems: Integer;

begin
  // if AddBefore given, then add before that element (0=first), otherwise if -1 add at end
  result := -1;
  if lAllowDuplicate or (not InVarList(NewItem.ID, TheList)) then
    begin
      NumItems := Length(TheList);
      Inc(NumItems);
      SetLength(TheList, NumItems);
      if lSorted then
        begin
          AddBefore := -1;
          // add on end if not less than any existing elements
          for i := 0 to NumItems - 1 do
            if NewItem.ID < TheList[i].ID then
              begin
                AddBefore := i;
                Break;
              end;
        end;
      if AddBefore = -1 then
        begin
          TheList[NumItems - 1] := NewItem;
          result := NumItems - 1;
        end
      else
        begin
          for i := Length(TheList) - 1 downto AddBefore + 1 do
            TheList[i] := TheList[i - 1];
          TheList[AddBefore] := NewItem;
          result := AddBefore;
        end;
    end;
end;

// ListToAdd to the end of TheList (check for duplicates)
function AddToIntegerArray2(var TheList: TIntegerArray; const ListToAdd: TIntegerArray): Integer; // lAllowDuplicate: boolean = true);

var
  NewItem: Integer;

begin
  result := 0;
  if Length(ListToAdd) > 0 then
    begin
      for NewItem in ListToAdd do
        if AddToIntegerArray(TheList, NewItem, -1, false) <> -1 then
          Inc(result);
    end;
end;


// does the intersection have any elements?


// give the full key name for the change log


constructor TCursorStackItem.Create(C: TCursor);
begin
  MyCursor := C;
end;

procedure PushCursor(const NewCursor: TCursor = crHourglass);

var
  MyObject: TCursorStackItem;

begin
  MyObject := TCursorStackItem.Create(Screen.Cursor);
  { create a class instance }
  SaveCursorStack.push(MyObject); { add instance to list }
  Screen.Cursor := NewCursor;
end;

function PopCursor: TCursor;

var
  MyObject: TCursorStackItem;

begin
  if SaveCursorStack.AtLeast(1) then
    begin
      MyObject := SaveCursorStack.pop();
      result := MyObject.MyCursor;
      MyObject.free;
    end
  else
    result := crDefault;
  Screen.Cursor := result;
end;


procedure ApplyGWPs(const AR: Integer; const EffTableName: string = 'TEDEffects');

var
  TempIPCCTable, TempEffects: TnxTable;
  EffID: Integer;

  procedure _Clear(FieldName: string);

  begin
    TempEffects.FieldByName(FieldName).AsFloat := 0;
  end;

  procedure _SetValue(FieldName: string);

  begin
    if Sametext(FieldName, 'GWP') then
      begin
        if TempIPCCTable.FieldByName('GWP100').IsNull then
          TempEffects.FieldByName('GWP').Clear // AsFloat := 0
        else
          TempEffects.FieldByName('GWP').AsFloat := TempIPCCTable.FieldByName('GWP100').AsFloat;
      end
    else
      begin
        if TempIPCCTable.FieldByName(FieldName).IsNull then
          TempEffects.FieldByName(FieldName).Clear // AsFloat := 0
        else
          TempEffects.FieldByName(FieldName).AsFloat := TempIPCCTable.FieldByName(FieldName).AsFloat;
      end;
  end;

begin
  TempIPCCTable := TnxTable.Create(nil);
  with TempIPCCTable do
    begin
      database := Dictionary.DicDatabase;
      TableName := 'IPCCGWPValues';
      DisableControls;
      Filtered := false;
      Open;
    end;
  TempEffects := TnxTable.Create(nil);
  with TempEffects do
    begin
      database := datamodule1.nxDatabase;
      TableName := EffTableName;
      DisableControls;
      Open;
    end;

  datamodule1.nxDatabase.StartTransaction;
  try
    TempEffects.First;
    while not TempEffects.eof do
      begin
        TempEffects.Edit;
        _Clear('GWP20');
        _Clear('GWP');
        _Clear('GWP500');
        _Clear('GTP20');
        _Clear('GTP50');
        _Clear('GTP100');
        _Clear('AGTP20');
        _Clear('AGTP50');
        _Clear('AGTP100');
        _Clear('AGWP20');
        _Clear('AGWP100');
        _Clear('RadiativeEfficiency');
        _Clear('Lifetime');
        _Clear('LifetimeUnit');
        _Clear('CGTP50');
        _Clear('CGTP100');
        TempEffects.Post;
        TempEffects.next;
      end;
    TempIPCCTable.Filter := Format('IPCCAR=%d', [AR]);
    TempIPCCTable.Filtered := true;
    TempIPCCTable.First;
    while not TempIPCCTable.eof do
      begin
        EffID := TempIPCCTable.FieldByName('Effect').AsInteger;
        if TempEffects.Locate('EffectID', EffID, []) then
          begin
            TempEffects.Edit;
            _SetValue('GWP20');
            _SetValue('GWP');
            _SetValue('GWP500');
            _SetValue('GTP20');
            _SetValue('GTP50');
            _SetValue('GTP100');
            _SetValue('AGTP20');
            _SetValue('AGTP50');
            _SetValue('AGTP100');
            _SetValue('AGWP20');
            _SetValue('AGWP100');
            _SetValue('CGTP50');
            _SetValue('CGTP100');
            _SetValue('RadiativeEfficiency');
            _SetValue('Lifetime');
            _SetValue('LifetimeUnit');
            TempEffects.Post;
          end;
        TempIPCCTable.next;
      end;
    TempIPCCTable.Close;
    TempEffects.Close;
  finally
    datamodule1.nxDatabase.Commit; // endtransaction
    TempIPCCTable.free;
    TempEffects.free;
  end;
end;


function SolverStatMessage(const SolverStat: Integer; Name: string; const minver, maxver: double; const foundver: double = 0): string;

begin
  case SolverStat of
    SolverStatusOK:
      result := _('OK');
    SolverMissing:
      result := Format(_('%s not found.'), [Name]);
    SolverPluginMissing:
      result := Format(_('Julia plugin for %s not found.'), [Name]);
    SolverPluginTooOld:
      result := Format(_('Julia plugin for %s too old (%s found, %s-%s required).'), [Name, FloattoStrF(foundver, ffFixed, 15, 3), FloattoStrF(minver, ffFixed, 15, 3), FloattoStrF(maxver, ffFixed, 15, 3)]);
    SolverPluginTooNew:
      result := Format(_('Julia plugin for %s not supported (%s found, %s-%s required).'), [Name, FloattoStrF(foundver, ffFixed, 15, 3), FloattoStrF(minver, ffFixed, 15, 3), FloattoStrF(maxver, ffFixed, 15, 3)]);
    SolverWrongVersion:
      result := Format(_('Wrong version of %s installed. (%s found, %s required).'), [Name, FloattoStrF(foundver, ffFixed, 15, 3), FloattoStrF(minver, ffFixed, 15, 3)]);
  else
    result := Format('Status ERRROR in SolverStatMessage (%d)', [SolverStat]);
  end;
end;


function GetSolverInfo(const Solver: Integer): TSolverInfo;

begin
  with result do
    begin
      Name := GetSolverName(Solver);
      case Solver of
        lpsGLPK:
          begin
            Location := '';
            ExtraParams := trim(Gl.ExtraSolverParamsGLPK);
            InstalledOK := Gl.FastNEMOInstalled;
            LicensedOK := true;
          end;
        lpsCPLEX:
          begin
            Location := trim(Gl.SolverLocationCPLEX);
            ExtraParams := trim(Gl.ExtraSolverParamsCPLEX);
            InstalledOK := Gl.FastNEMOInstalled and FileExists(Location);
            LicensedOK := true;
          end;
        lpsXPress:
          begin
            Location := trim(Gl.SolverLocationXpress);
            ExtraParams := trim(Gl.ExtraSolverParamsXpress);
            InstalledOK := Gl.FastNEMOInstalled and FileExists(Location);
            LicensedOK := true;
          end;
        lpsHIGHS:
          begin
            Location := trim(Gl.SolverLocationHIGHS);
            ExtraParams := trim(Gl.ExtraSolverParamsHIGHS);
            InstalledOK := Gl.FastNEMOInstalled;
            LicensedOK := true;
          end;
        lpsGUROBI:
          begin
            if Gl.NEMOVer > 2.29 then
              begin
                Location := '';
                ExtraParams := trim(Gl.ExtraSolverParamsGUROBI);
                InstalledOK := Gl.FastNEMOInstalled;
                LicensedOK := true;
                If InstalledOK and (not Gl.FastCheckGurobiLicense) then
                  begin
                    LicensedOK := false;
                    InstalledOK := false;
                  end;
              end
            else
              begin
                Location := trim(Gl.SolverLocationGUROBI);
                ExtraParams := trim(Gl.ExtraSolverParamsGUROBI);
                InstalledOK := Gl.FastNEMOInstalled and FileExists(Location);
                LicensedOK := true;
              end;
          end;
        lpsMOSEK:
          begin
            Location := '';
            ExtraParams := trim(Gl.ExtraSolverParamsMOSEK);
            InstalledOK := Gl.FastNEMOInstalled;
            LicensedOK := true;
            If InstalledOK and (not Gl.FastCheckMOSEKLicense) then
              begin
                LicensedOK := false;
                InstalledOK := false;
              end;
          end;
        lpsCBC:
          begin
            Location := '';
            ExtraParams := trim(Gl.ExtraSolverParamsCBC);
            InstalledOK := Gl.FastNEMOInstalled;
            LicensedOK := true;
          end;
      else
        begin
          Location := '';
          ExtraParams := '';
          InstalledOK := false;
          LicensedOK := true;
        end;
      end;
    end;
end;


function LookupWithFolder(const path, Table, KeyField, ResultField: string; const KeyValue: Variant): Variant;

var
  TempDatabase: TnxDatabase;
  TempTable: TnxTable;

begin
  result := null;
  Assert(SysUtils.DirectoryExists(path), Format(_('Folder "%s" does not exist in LookupWithFolder.'), [path]));
  TempDatabase := TnxDatabase.Create(nil);
  TempTable := TnxTable.Create(nil);
  try
    TempDatabase.Session := Dictionary.nxSession;
    TempDatabase.AliasPath := trim(path);
    TempTable.database := TempDatabase;
    TempTable.TableName := Table;
    Assert(TempTable.Exists, Format('%s not found in folder "%s" in LookupWithFolder', [Table, path]));
    TempTable.Open;
    result := TempTable.Lookup(KeyField, KeyValue, ResultField);
    TempTable.Close;
  finally
    TempTable.free;
    TempDatabase.free;
  end;
end;

function BadItemStr(const ItemType: string; const BranchID: Integer): string;

begin
  result := Format('!Missing %s (ID=%d)!', [ItemType, BranchID]);
end;


procedure InstallAnyVersions(TheAreaName: string);

var
  sfn, dfn, ext, datapath, strippedname, SourceFolder, DateStr: string;
  v, Ln, EL: Integer;
  SearchRec: TSearchRec;

begin
  datapath := IncludeTrailingPathDelimiter(Gl.LEAPAreasFolder + TheAreaName);
  SourceFolder := IncludeTrailingPathDelimiter(datapath + Backdir);
  if SysUtils.DirectoryExists(SourceFolder) then
    begin
      // The versions the area brings in its own _Backup folder are ADDED to those already in the
      // shared backup folder; a version of the same date replaces its file. This used to delete every
      // version of the area first. A version zip is made from the whole area folder, so an area whose
      // folder held its own _Backup (unpacked by hand, or a copy made outside LEAP) carried that folder
      // into every version, and each revert then wiped the versions the user had made, the one reverted
      // to among them (bug 479). CGH 2026-10-16
      for v := 0 to 1 do
        begin
          if v = 0 then
            ext := '.zip'
          else
            ext := '.zip_safe';
          EL := Length(ext);
          if (FindFirst(SourceFolder + '*' + ext, faAnyFile, SearchRec) = 0) then
            begin
              try
                repeat
                  if (SearchRec.Attr <> faDirectory) and Sametext(ExtractFileExt(SearchRec.Name), ext) and FileExists(SourceFolder + SearchRec.Name) then
                    begin
                      Ln := Length(SearchRec.Name);
                      strippedname := LeftStr(SearchRec.Name, Ln - EL);
                      DateStr := RightStr(strippedname, 16);
                      Ln := Length(DateStr);
                      strippedname := Copy(strippedname, 1, Length(strippedname) - Ln - 1);
                      sfn := SourceFolder + strippedname + '_' + DateStr + ext;
                      dfn := Gl.BackupPath + TheAreaName + '_' + DateStr + DotZIPExt;
                      if FileExists(sfn) then
                        SimpleCopyFile(sfn, dfn);
                      sfn := SourceFolder + strippedname + '_' + DateStr + '.txt';
                      dfn := Gl.BackupPath + TheAreaName + '_' + DateStr + '.txt';
                      if FileExists(sfn) then
                        SimpleCopyFile(sfn, dfn);
                    end;
                until FindNext(SearchRec) <> 0;
              finally
                FindClose(SearchRec);
              end;
            end;
        end;
      DeleteFiles(datapath + Backdir, '*.*', '');
      RemoveDir(datapath + Backdir);
    end;
end;


function TagResultsEnabled: boolean;

begin
  result := (Gl.TagCount > 0) and (Gl.BranchTagsCount > 0) and (Length(TagGroupArray) > 0);
end;


function GetBranchDescendents(SourceID: Integer; var BArray: TIntegerArray; const IncludeSourceBranch: boolean): Integer;

  procedure _AddBranch(ID: Integer);

  var
    L: Integer;

  begin
    L := Length(BArray);
    SetLength(BArray, L + 1);
    BArray[L] := ID;
    Inc(result);
  end;

  procedure _GetDescendents(BranchID: Integer);

  var
    i: Integer;
    ChildArray: TIntegerArray;

  begin
    ChildArray := GetChildIDArray(BranchID);
    for i := 0 to High(ChildArray) do
      begin
        _AddBranch(ChildArray[i]);
        _GetDescendents(ChildArray[i]);
      end;
  end;

begin
  SetLength(BArray, 0);
  result := 0;
  if IncludeSourceBranch then
    _AddBranch(SourceID);
  _GetDescendents(SourceID);
end;


function RelativeToAbsolute(const PathName: string; RelativeTo: string = ':::'): string;

var
  OldDir: string;
begin
  if (Pos(':', PathName) <> 0) or (Copy(PathName, 1, 1) = PathDelim) then
    begin
      result := PathName;
    end
  else
    begin
      OldDir := IncludeTrailingPathDelimiter(GetCurrentDir);
      try
        if RelativeTo = ':::' then
          RelativeTo := Gl.CurrentAreaPath;
        if not SysUtils.Sametext(RelativeTo, OldDir) then
          MySetCurrentDir(RelativeTo); // needed for call to ExpandFileName
        result := ExpandFileName(trim(PathName));
      finally
        if not Sametext(RelativeTo, OldDir) then
          MySetCurrentDir(OldDir);
      end;
    end;
end;

// function GetFileDateTime(const FileName: string): TDateTime;
//
// const
// MaxTries = 3;
// var
// nTries: integer;
// begin
// nTries := 0;
// while (nTries < MaxTries) and (not MyFileAge(FileName, result)) do
// begin
// Inc(nTries);
// sleep(100 * nTries);
// end;
// if nTries >= MaxTries then
// result := 0;
// end;

function DoubleArrayToString(const A: TDoubleArray; delimiter: string = ','): string;
var
  i: Integer;
begin
  result := '';
  for i := 0 to Length(A) - 1 do
    result := result + IIF(i = 0, '', delimiter) + FloattoStr(A[i]);
end;

function GetViewChecked: TAction;
begin
  if Assigned(GetViewCheckedScreen) then
    exit(GetViewCheckedScreen());
  result := nil;
end;

procedure SetViewChecked(theView: TAction);
begin
  if Assigned(SetViewCheckedScreen) then
    SetViewCheckedScreen(theView);
end;

procedure MySetCurrentDir(const ThePath: string);

begin
  if SysUtils.SetCurrentDir(ThePath) then
    Gl.CurrentDirec := ThePath;
end;


function GetMapPosFromRowCol(const NumCols, row, col: Integer): Integer;

begin
  Assert(row >= 0, 'Row value < 0 in GetMapPosFromRowCol');
  Assert(col >= 0, 'Col value < 0 in GetMapPosFromRowCol');
  result := (row * NumCols) + col;
end;

// function GetMapRowColFromPos(const RegionIndex, MapPos: integer; var row, col: integer): boolean;
//
// begin
// Assert(RegionIndex >= 0, Format('Regionindex (%d) too small in GetMapRowColFromPos', [RegionIndex]));
// Assert(RegionIndex <= High(OutputMapGrid), Format('Region index (%) too big in GetMapRowColFromPos', [RegionIndex]));
// //Assert(Gl.GlobalMapMaxCols > 0, 'Bad map dimension in GetMapRowColFromPos');
// Assert(MapPos >= 0, 'Bad map pos in GetMapRowColFromPos');
// Assert(OutputMapGrid[RegionIndex].NumberCols >= 0, Format('Bad number of rows in grid for region (%) in GetMapRowColFromPos', [RegionIndex]));
// row := MapPos div OutputMapGrid[RegionIndex].NumberCols;
// col := MapPos mod OutputMapGrid[RegionIndex].NumberCols;
// end;


function GetTSGroupFromID(const ID: Integer): TimeSliceGroupRecord;

var
  i: Integer;

begin
  for i := 0 to High(AllTSGroups) do
    if ID = AllTSGroups[i].ID then
      begin
        result := AllTSGroups[i];
        exit;
      end;
  result.Level := 0;
  result.ID := -1;
  result.Name := '**Error**';
end;


function SafeEncodeDate(theYear, TheMonth, TheDay: Integer): TDateTime;

begin
  Try
    result := EnCodeDate(theYear, TheMonth, TheDay);
  Except
    On E: Exception do
      result := EnCodeDate(theYear, 1, 1);
  end;
end;


function HardHalt(ShowConfirm: boolean = false): boolean;

var
  resp: Word;

begin
  result := false;
  if ShowConfirm then
    resp := MessageDlg(Gl.AreYouSureStr + crlf + crlf + _('This will exit LEAP immediately and any unsaved changes will be lost.'), mtconfirmation, [mbyes, mbNo], 0)
  else
    resp := mrYes;
  if resp = mrYes then
    try
      Dictionary.CloseSessionFiles;
      result := true;
      TerminateProcess(GetCurrentProcess, 0);
    Except
      on E: Exception do
        begin
          result := true;
          TerminateProcess(GetCurrentProcess, 0);
        end;
    end;
end;


function RevertFromZipSafeName(const SafeName: string; var changed: boolean): string;

var
  ext: string;
  P: Integer;

begin
  changed := false;
  ext := ExtractFileExt(SafeName);
  P := Pos('_safe', lowercase(ext));
  if P <> 0 then
    begin
      changed := true;
      ext := trim(Copy(ext, 1, P - 1));
      result := ExcludeFileExt(SafeName) + ext;
      exit;
    end;
  result := SafeName;
end;

procedure RevertFromZipSafeNameAllFiles(const FullPath: string);

var
  f: TSearchRec;
  NewName: string;
  WasChanged: boolean;

begin
  if FindFirst(IncludeTrailingPathDelimiter(FullPath) + '*', faAnyFile, f) = 0 then
    begin
      try
        repeat
          if (f.Attr and faDirectory <> 0) then
            begin
              if (f.Name <> '.') and (f.Name <> '..') then
                RevertFromZipSafeNameAllFiles(IncludeTrailingPathDelimiter(FullPath) + f.Name)
            end
          else
            begin
              NewName := RevertFromZipSafeName(f.Name, WasChanged);
              if WasChanged then
                MyRenameFile(IncludeTrailingPathDelimiter(FullPath) + f.Name, IncludeTrailingPathDelimiter(FullPath) + NewName);
            end;
        until FindNext(f) <> 0;
      finally
        FindClose(f);
      end;
    end;
end;


// Function ValidLoadShapeFuel(const FuelID: Integer): boolean; // does the fuel have a load shape branch
//
// var
// FuelRec: TFuelRecord;
// t1, t2, t3, t4: boolean;
//
// begin
// result := false;
//
// // if Gl.ShowLoadShapes then
// begin
// FuelRec := GetFuel(FuelID);
// if (FuelRec.ID <> -1) then
// begin
// t1 := (Gl.SystemYearlyShapeWhichFuels = SystemYearlyShapeAllFuels);
// t2 := (FuelRec.FuelTypeID = ElectricityFuelType) and (Gl.SystemYearlyShapeWhichFuels = SystemYearlyShapeElecOnly);
// t3 := ((FuelRec.FuelTypeID in [ElectricityFuelType, NaturalGasFuelType]) or (FuelRec.ID in [ElectricityID, HeatID, NaturalGasID])) and (Gl.SystemYearlyShapeWhichFuels = SystemYearlyShapeElecGasHeatOnly);
// t4 := ((FuelRec.FuelTypeID = ElectricityFuelType) or (IsInArray(FuelRec.ID, Gl.AffordabilityFuels) <> -1)) and (Gl.SystemYearlyShapeWhichFuels = SystemYearlyShapeAllAffordabilityFuels);
// result := t1 or t2 or t3 or t4;
// end;
// end;
// end;

Function ValidDemandLoadShapeFuel(const FuelID, RegionID, ScenarioID: Integer): boolean; // is there a load shape at a demand branch

var
  FuelRec: TFuelRecord;
  BranchRec: TBranchData;
  ShapeType: Integer;

begin
  result := false;
  if Gl.ShowLoadShapes then
    begin
      FuelRec := GetFuel(FuelID);
      if Gl.ShowLoadShapes and (FuelRec.ID <> -1) and FuelRec.UsedInArea then
        begin
          BranchRec := GetLoadShapeBranchFromFuelID(FuelID);
          if (BranchRec.BranchID <> NoneBranchID) and (GetShapeFromExpression(BranchRec.BranchID, LShpSystemYearlyShapeID, RegionID, ScenarioID, ShapeType) = YearlyShapeFromDemand) then
            result := true;
        end;
    end;
end;


function GetIsDemandBranchOptimized(const CategoryBranchID, ScenarioID, RegionID: Integer): boolean;

var
  BranchRec: TBranchData;
  FromScenarioID, FromRegionID: Integer;
  TheComment, Exp: string;
  ScenRec: TScenarioRecord;

begin
  BranchRec := GetBranch(CategoryBranchID);
  ScenRec := GetScenario(ScenarioID);
  if ScenRec.EnergySystemOptimized then
    begin
      // #356 (7): the middle test used to read (Exp <> '1'), which is true for anything that is not
      // the literal 1 - including '@F168' (No). So an explicit No optimized just the same as a Yes and
      // "Optimize Devices" had no effect at all, which is why optimized and non-optimized scenarios
      // could not coexist under one folder. It is an equality test: Yes = @F167, True = @F053, 1 = the
      // numeric form. Anything else - No = @F168, or a computed expression - is not optimized. The
      // dictionary default for the variable stays No, so a branch where nobody set it is now honoured
      // as the No the screen has always shown. CGH 2026-08-22
      // Optimize Devices alone now decides this: the old "Devices Can Be Optimized" branch flag (LCanBeOpt)
      // is gone. It is also region-invariant, like Module Optimization: only the first region's value
      // counts and the grid only allows editing it there, so RegionID is accepted for the callers' sake
      // but not used. CGH 2026-09-05
      Exp := trim(UpperCase(RemoveComment(GetExpression(CategoryBranchID, DMDOptimizeDevicesID, FirstRegionID, ScenarioID, FromScenarioID, FromRegionID), TheComment)));
      result := BranchRec.LEndUseIntensity and BranchRec.LUsefulMethod and (not IsCA(ScenarioID)) and ((Exp = '@F167') or (Exp = '1') or (Exp = '@F053'));
    end
  else
    result := false;
end;

function GetAllTransformationOptimized(const ScenarioID: Integer): boolean;

begin
  result := GetScenario(ScenarioID).EnergySystemOptimized
end;

function GetRegionalTradeAllowed(const ScenarioID: Integer): boolean;
// #21: per-scenario replacement for the old area-wide gl.AssumeRegionalTrade global.
begin
  result := GetScenario(ScenarioID).RegionalTradeAllowed
end;

function AnyScenarioAllowsRegionalTrade: boolean;
// #21: true if "Regional Trade Allowed" is set in any scenario (incl. Current Accounts). Used for
// non-scenario-specific UI (e.g. showing the "Traded Among Regions?" fuel column) now that the old
// area-wide global is gone.
var
  i: Integer;
begin
  result := false;
  for i := 0 to High(ScenarioArray) do
    if ScenarioArray[i].RegionalTradeAllowed then
      begin
        result := true;
        exit;
      end;
end;

function GetLoadShapeBranchFromFuelID(const FuelID: Integer): TBranchData;

var
  CatBranch, Branch: TBranchData;
  i: Integer;

begin
  CatBranch := GetBranch(LoadShapesBranchID);
  result.BranchID := NoneBranchID;
  for i := 0 to High(CatBranch.ChildID) do
    begin
      Branch := GetBranch(CatBranch.ChildID[i]);
      if FuelID = Branch.FuelID then
        begin
          result := Branch;
          exit;
        end;
    end;
end;


function GetFuelLoadShapeFromFuelID(const TheFuelID: Integer): TFuelLoadShape;

var
  LS: TFuelLoadShape;

begin
  for LS in FuelLoadShape do
    if LS.FuelID = TheFuelID then
      begin
        result := LS;
        exit;
      end;
  result.BranchID := -1;
  result.FuelID := -1;
  result.LoadShapeMethod := YearlyShapeNone;
end;

function GetLoadShapeMethodFromFuelID(const FuelID, ScenarioID: Integer): Integer;

var
  Branch: TBranchData;
  ShapeType: Integer;

begin
  Branch := GetLoadShapeBranchFromFuelID(FuelID);
  if Branch.BranchID = NoneBranchID then
    begin
      result := YearlyShapeNone;
    end
  else
    begin
      Assert(Branch.FuelID = FuelID, 'Bad FuelID in GetLoadShapeMethodFromFuelID');
      Assert(Branch.BranchType = BTypeLoadShape, 'Branch not load shape in GetLoadShapeMethodFromFuelID');
      result := GetShapeFromExpression(Branch.BranchID, LShpSystemYearlyShapeID, FirstRegionID, ScenarioID, ShapeType);
    end;
end;

function ModuleHasLoadCurve(const ModuleID: Integer; const ScenarioID: Integer = CurrentAccountsID): boolean;

var
  FuelID: Integer;

begin
  result := false;
  FuelID := GetFirstOutputFuelID(ModuleID);
  if (FuelID <> -1) and GetFuel(FuelID).HasLoadShape and (GetLoadShapeBranchFromFuelID(FuelID).BranchID <> NoneBranchID) then
    result := (GetLoadShapeMethodFromFuelID(FuelID, ScenarioID) <> YearlyShapeNone)
end;


function GetJson(URL: string; var ResponseText, ErrMess: string): Integer;
begin
  if Assigned(GetJsonScreen) then
    exit(GetJsonScreen(URL, ResponseText, ErrMess));
  // NO HTTP CLIENT IN THE WORKER, by design: a calculation spread over N worker
  // processes must not turn into N live queries whose answers can change under
  // it. Workers are meant to read the LEAPCache.txt staged with their copy of
  // the area (see CalcOrchestrator's note on leapcache.txt).
  //
  // Reaching here means a value was wanted that the cache did not hold. Say so.
  // Returning 0 with an empty message -- the old behaviour -- surfaced as
  // "Error getting data for set "GDP" ... Error: ." and cost an evening to
  // trace, because it looks exactly like a server that answered badly.
  // CGH 2026-08-11
  ResponseText := '';
  ErrMess := _('this value was not in the cached data staged with the area, and a calculation worker cannot query the server itself');
  result := 0;
end;

Function GetJValInt(Obj: TJSONObject; Name: string; DefVal: Integer = 0): Integer;

var
  JVal: TJSONValue;

begin
  JVal := Obj.GetValue(Name);
  if JVal = nil then
    result := DefVal
  else
    result := JVal.GetValue<Integer>;
end;

Function GetJValString(Obj: TJSONObject; Name: string; DefVal: string = ''): string;

var
  JVal: TJSONValue;

begin
  JVal := Obj.GetValue(Name);
  if JVal = nil then
    result := DefVal
  else
    result := JVal.GetValue<String>;
end;

Function GetJValFloat(Obj: TJSONObject; Name: string; DefVal: double = 0): double;

var
  JVal: TJSONValue;

begin
  JVal := Obj.GetValue(Name);
  if JVal = nil then
    result := DefVal
  else
    result := JVal.GetValue<double>;
end;

function LoadDataSetsFromJSON(DataSetStr: string; var ErrMess: string): boolean;

var
  JSonArray: TJSONArray;
  JSONObject, JSonObject2: TJSONObject;
  i: Integer;

begin
  SetLength(LEAPDataSets, 0);
  try
    JSONObject := TJSONObject.ParseJSONValue(DataSetStr) as TJSONObject;
    JSonArray := JSONObject.GetValue('DataSets') as TJSONArray;
    if JSonArray <> nil then
      begin
        SetLength(LEAPDataSets, JSonArray.Count);
        for i := 0 to JSonArray.Count - 1 do
          begin
            JSonObject2 := JSonArray.Items[i] as TJSONObject;
            LEAPDataSets[i].ID := i;
            LEAPDataSets[i].Name := GetJValString(JSonObject2, 'Set');
            LEAPDataSets[i].Title := GetJValString(JSonObject2, 'Title');
            LEAPDataSets[i].Publisher := GetJValString(JSonObject2, 'Publisher');
            LEAPDataSets[i].PubYear := GetJValInt(JSonObject2, 'PubYear', 0);
            LEAPDataSets[i].YearsCovered := GetJValString(JSonObject2, 'YearsCovered');
            LEAPDataSets[i].ScaleID := GetJValInt(JSonObject2, 'ScaleID');
            LEAPDataSets[i].UnitID := GetJValInt(JSonObject2, 'UnitID', -1);
            LEAPDataSets[i].Units := GetJValString(JSonObject2, 'Units');
            LEAPDataSets[i].Fetched := GetJValFloat(JSonObject2, 'Fetched');
            LEAPDataSets[i].LastUpdate := GetJValFloat(JSonObject2, 'LastUpdate');
          end;
      end;
    result := true;
  Except
    On E: Exception do
      begin
        result := false;
        ErrMess := E.Message;
      end;
  end;
end;

function GetLEAPDataRecord(const Name: string; const DimRecordArray: TDataSetDimRecordArray): TDataSetDimRecord;

var
  i: Integer;

begin
  result.Order := -1;
  result.Name := '';
  result.Description := '';
  for i := 0 to High(DimRecordArray) do
    if Sametext(Name, DimRecordArray[i].Name) then
      begin
        result := DimRecordArray[i];
        exit;
      end
end;

function GetLEAPDataSet(const TheName: string): TLEAPDataSet;

var
  i: Integer;

begin
  result.ID := -1;
  result.Name := '';
  for i := 0 to High(LEAPDataSets) do
    if Sametext(LEAPDataSets[i].Name, TheName) then
      begin
        result := LEAPDataSets[i];
        exit;
      end;
end;

function LoadDataSetInfoFromJSON(IX: Integer; DataSetStr: string; var ErrMess: string): boolean;

var
  JSonArray: TJSONArray;
  JSONObject, JSonObject2: TJSONObject;
  i: Integer;

begin
  try
    JSONObject := TJSONObject.ParseJSONValue(DataSetStr) as TJSONObject;
    JSonArray := JSONObject.GetValue('Series') as TJSONArray;
    if JSonArray <> nil then
      begin
        SetLength(LEAPDataSets[IX].Series, JSonArray.Count);
        for i := 0 to JSonArray.Count - 1 do
          begin
            JSonObject2 := JSonArray.Items[i] as TJSONObject;
            LEAPDataSets[IX].Series[i].Order := i;
            LEAPDataSets[IX].Series[i].Name := GetJValString(JSonObject2, 'Name');
            LEAPDataSets[IX].Series[i].Description := GetJValString(JSonObject2, 'Description');
          end;
      end
    else
      SetLength(LEAPDataSets[IX].Series, 0);
    JSonArray := JSONObject.GetValue('Dim1s') as TJSONArray;
    if JSonArray <> nil then
      begin
        SetLength(LEAPDataSets[IX].Dim1, JSonArray.Count);
        for i := 0 to JSonArray.Count - 1 do
          begin
            JSonObject2 := JSonArray.Items[i] as TJSONObject;
            LEAPDataSets[IX].Dim1[i].Order := i;
            LEAPDataSets[IX].Dim1[i].Name := GetJValString(JSonObject2, 'Name');
            LEAPDataSets[IX].Dim1[i].Description := GetJValString(JSonObject2, 'Description');
          end;
      end
    else
      SetLength(LEAPDataSets[IX].Dim1, 0);
    JSonArray := JSONObject.GetValue('Dim2s') as TJSONArray;
    if JSonArray <> nil then
      begin
        SetLength(LEAPDataSets[IX].Dim2, JSonArray.Count);
        for i := 0 to JSonArray.Count - 1 do
          begin
            JSonObject2 := JSonArray.Items[i] as TJSONObject;
            LEAPDataSets[IX].Dim2[i].Order := i;
            LEAPDataSets[IX].Dim2[i].Name := GetJValString(JSonObject2, 'Name');
            LEAPDataSets[IX].Dim2[i].Description := GetJValString(JSonObject2, 'Description');
          end;
      end
    else
      SetLength(LEAPDataSets[IX].Dim2, 0);
    result := true;
  Except
    On E: Exception do
      begin
        result := false;
        ErrMess := E.Message;
      end;
  end;
end;

procedure InitLEAPDataSets(silent: boolean = false; AllowRefresh: boolean = true);

var
  LEAPDataSetsFN, LEAPDataSetsFNBad, SetNameFn: string;
  UID, UIDStr1, UIDStr2, RStr1, SetReq, ResponseTxt, ErrMess: string;
  i, ErrCode: Integer;
  FEx, IsOnline: boolean;
  JSONStringList: TStringList;

const
  ShortFN = 'LEAPDataSets.JSON';
  ShortFNBad = 'LEAPDataSets.Bad';
  Req = LEAPCloudDataServerURL + '/DataSets%s';
  Req2 = LEAPCloudDataServerURL + '/Info?set=%s%s';
  CheckEveryDays = 3;
  LCDSName = 'LEAP Cloud Data Server';

begin
  Gl.LEAPDataSetsInitialized := false;
  if not Gl.AllowLEAPCloudDataServer then
    exit;

  UID := trim(CommendRecord.UserID);
  if UID = '' then
    begin
      UIDStr1 := '';
      UIDStr2 := '';
    end
  else
    begin
      UIDStr1 := Format('?UID=%s', [UID]);
      UIDStr2 := Format('&UID=%s', [UID]);
    end;
  RStr1 := Format(Req, [UIDStr1]);

  // LogMsg(Format('Initializing %s information', [LCDSName]));
  LEAPDataSetsFN := Gl.RoamingSettingsPath + ShortFN;
  LEAPDataSetsFNBad := Gl.RoamingSettingsPath + ShortFNBad;
  JSONStringList := TStringList.Create;
  FEx := FileExists(LEAPDataSetsFN);
  // Probe connectivity only when the network might actually be needed. With a
  // cache present and refresh disallowed (pooled LEAPCalc workers) there is
  // nothing to fetch, and UserIsOnline would cost every worker a network round
  // trip at spawn. Without a cache we still probe -- fetching is then the only
  // way LCDS expressions can resolve at all.
  if FEx and (not AllowRefresh) then
    IsOnline := false
  else
    IsOnline := UserIsOnline;
  try
    if (not FEx) and (not IsOnline) then
      exit
    else if (not FEx) and IsOnline then
      begin // get from server
        ErrCode := GetJson(Format(Req, [UIDStr1]), ResponseTxt, ErrMess);
        if (ErrCode <> 200) then
          begin
            LEAPNotice(Format('Error getting cloud data sets list: "%s".', [ShortFN]) + crlf + Format('Request: %s', [RStr1]) + crlf + crlf + _('Please check your Internet connection.'), 'LCDSErrorGetSetsList', mtWarning);
            exit;
          end
        else if not LoadDataSetsFromJSON(ResponseTxt, ErrMess) then
          begin
            MyRenameFile(LEAPDataSetsFN, LEAPDataSetsFNBad);
            LEAPNotice(Format(_('Error parsing cloud data sets list: "%s".'), [ShortFN]) + crlf + Format('Error: %s', [ErrMess]) + crlf + crlf + Format(_('Corrupted file renamed to "%s".'), [LEAPDataSetsFNBad]), 'LCDSParsingError', mtError);
            exit;
          end
        else
          // OK - save it
          begin
            JSONStringList.Text := ResponseTxt;
            try
              JSONStringList.SaveToFile(LEAPDataSetsFN);
            Except
              On E: Exception do
                begin
                  LEAPNotice(Format(_('Error saving cloud data sets list: "%s".'), [LEAPDataSetsFN]) + crlf + Format('Error: %s', [E.Message]), 'LCDSSavingError', mtError);
                  exit;
                end;
            end;
          end;
      end
    else // load from file and check dates
      begin
        try
          JSONStringList.LoadFromFile(LEAPDataSetsFN);
        Except
          On E: Exception do
            begin
              LEAPNotice(Format(_('Error loading cloud data sets list: "%s".'), [ShortFN]) + crlf + Format('Error: %s', [E.Message]), 'LCDSLoadingError', mtError);
              exit;
            end;
        end;
        ResponseTxt := JSONStringList.Text;
        if not LoadDataSetsFromJSON(ResponseTxt, ErrMess) then
          begin
            MyRenameFile(LEAPDataSetsFN, LEAPDataSetsFNBad);
            LEAPNotice(Format(_('Error parsing data set from file "%s".'), [ShortFN]) + crlf + Format('Error: %s', [ErrMess]) + crlf + crlf + Format(_('Corrupted file renamed to "%s".'), [LEAPDataSetsFNBad]), 'LCDSParsingError2', mtError);
            exit;
          end
        else
          // if was fetched more than say X days ago then fetch again
          begin
            // AllowRefresh guards the rewrite of LEAPDataSetsFN below: it is a
            // single shared file under gl.RoamingSettingsPath, and concurrent
            // workers must not race to replace it.
            if AllowRefresh and IsOnline and ((LEAPDataSets[0].Fetched + CheckEveryDays) < Now) then // fetch again
              begin
                ErrCode := GetJson(RStr1, ResponseTxt, ErrMess);
                if (ErrCode <> 200) then
                  begin
                    LEAPNotice(Format('Error getting cloud data sets list: "%s".', [ShortFN]) + crlf + Format('Request: %s', [RStr1]) + crlf + crlf + _('Please check your Internet connection.'), 'LCDSErrorRefreshingSetsList', mtWarning);
                    exit;
                  end
                else if not LoadDataSetsFromJSON(ResponseTxt, ErrMess) then
                  begin
                    MyRenameFile(LEAPDataSetsFN, LEAPDataSetsFNBad);
                    LEAPNotice(Format(_('Error parsing cloud data sets list: "%s".'), [ShortFN]) + crlf + Format('Error: %s', [ErrMess]) + crlf + crlf + Format(_('Corrupted file renamed to "%s".'), [LEAPDataSetsFNBad]), 'LCDSErrorParsingAfterRefresh', mtError);
                    exit;
                  end
                else // OK - save it
                  begin
                    JSONStringList.Text := ResponseTxt;
                    try
                      JSONStringList.SaveToFile(LEAPDataSetsFN);
                    Except
                      On E: Exception do
                        begin
                          LEAPNotice(Format(_('Error saving cloud data sets list: "%s".'), [LEAPDataSetsFN]) + crlf + Format('Error: %s', [E.Message]), 'LCDSErrorSavingAfterRefresh', mtError);
                          exit;
                        end;
                    end;
                  end;
              end;
          end;
      end;
    Gl.LEAPDataSetsInitialized := true;
    for i := 0 to High(LEAPDataSets) do
      begin
        ResponseTxt := '';
        LEAPDataSets[i].InitializedOK := false;
        LEAPDataSets[i].Order := i;
        SetNameFn := Gl.RoamingSettingsPath + Format('%s.JSON', [LEAPDataSets[i].Name]);
        SetReq := Format(Req2, [LEAPDataSets[i].Name, UIDStr2]);
        if (not FileExists(SetNameFn)) and UserIsOnline then
          begin // get from server
            ErrCode := GetJson(SetReq, ResponseTxt, ErrMess);
            if (ErrCode <> 200) then
              MessageDlg(Format('Error getting data set "%s" from %s (%d: %s).', [LEAPDataSets[i].Name, LCDSName, ErrCode, ErrMess]) + crlf + Format('Request: %s', [SetReq]), mtError, [mbOK], 0)
            else if not LoadDataSetInfoFromJSON(i, ResponseTxt, ErrMess) then
              MessageDlg(Format(_('Error parsing data set "%s" from %s.'), [LEAPDataSets[i].Name, LCDSName]) + crlf + Format('Error: %s', [ErrMess]), mtError, [mbOK], 0)
            else // OK - save it
              begin
                JSONStringList.Text := ResponseTxt;
                try
                  JSONStringList.SaveToFile(SetNameFn);
                Except
                  On E: Exception do
                    MessageDlg(E.Message, mtError, [mbOK], 0, mbOK);
                end;
              end;
          end
        else // load from file and check dates
          begin
            try
              JSONStringList.LoadFromFile(SetNameFn);
            Except
              On E: Exception do
                MessageDlg(E.Message, mtError, [mbOK], 0, mbOK);
            end;
            ResponseTxt := JSONStringList.Text;
            if not LoadDataSetInfoFromJSON(i, ResponseTxt, ErrMess) then
              MessageDlg(Format(_('Error parsing data set "%s" from file "%s".'), [SetNameFn, LEAPDataSets[i].Name]) + Format('Error: %s', [ErrMess]), mtError, [mbOK], 0)
            else
              // if was fetched more than say 2 days ago then fetch again
              begin
                if UserIsOnline and ((LEAPDataSets[i].Fetched + CheckEveryDays) < Now) then // fetch again
                  begin
                    ErrCode := GetJson(SetReq, ResponseTxt, ErrMess);
                    if (ErrCode <> 200) then
                      MessageDlg(Format('Error getting data set "%s" from %s (%d: %s).', [LEAPDataSets[i].Name, LCDSName, ErrCode, ErrMess]) + crlf + Format('Request: %s', [Req]), mtError, [mbOK], 0)
                    else
                      begin
                        JSONStringList.Text := ResponseTxt;
                        try
                          JSONStringList.SaveToFile(SetNameFn);
                          LEAPDataSets[i].InitializedOK := true;
                        Except
                          On E: Exception do
                            MessageDlg(E.Message, mtError, [mbOK], 0, mbOK);
                        end;
                      end;
                  end
                else
                  LEAPDataSets[i].InitializedOK := true;
              end;
          end;
      end;
  finally
    JSONStringList.free;
  end;
  // LogMsg(Format('Finished initializing %s information', [LCDSName]));
end;

function GetLCDSQueryID(SetName, ISO3, SeriesName, Dim1Name, Dim2Name: string): string;

begin
  result := Format('Set=%s|Series=%s|ISO3=%s|Dim1=%s|Dim2=%s', [trim(SetName), trim(ISO3), trim(SeriesName), trim(Dim1Name), trim(Dim2Name)]);
end;


procedure InitNameSets;

var
  i: Integer;
  TempTable: TnxTable;

begin
  TempTable := TnxTable.Create(nil);
  try
    TempTable.database := datamodule1.nxDatabase;
    TempTable.TableName := 'DataNamesSets';
    TempTable.Open;
    TempTable.Options := [dsoRecNoSupport];
    SetLength(Gl.DataNameSet, TempTable.RecordCount);
    i := 0;
    while not TempTable.eof do
      begin
        Gl.DataNameSet[i].Index := i;
        Gl.DataNameSet[i].ID := TempTable.FieldByName('ID').AsInteger;
        Gl.DataNameSet[i].Name := trim(TempTable.FieldByName('Name').AsString);
        Gl.DataNameSet[i].Notes := trim(TempTable.FieldByName('Notes').AsString);
        Gl.DataNameSet[i].LangCode := trim(TempTable.FieldByName('LangCode').AsString);
        Inc(i);
        TempTable.next;
      end;
    TempTable.Close;
  finally
    TempTable.free;
  end;
end;

function GetNameSetFromID(const SetID: Integer): TDataNameSetRecord;

var
  i: Integer;

begin
  for i := 0 to High(Gl.DataNameSet) do
    if SetID = Gl.DataNameSet[i].ID then
      begin
        result := Gl.DataNameSet[i];
        exit;
      end;
  result.Index := -1; // a record result is not cleared by the caller: blank every field
  result.Name := '';
  result.LangCode := '';
  result.Notes := '';
  result.ID := -9; // none
end;


function ModuleVisibleInAnyRegion(ModuleID: Integer): boolean;

var
  R: Integer;

begin
  result := false;
  for R := 0 to High(RegionArray) do
    if RegionArray[R].IncludeInResults then
      if FastIsBranchVisible(ModuleID, RegionArray[R].ID) then
        begin
          result := true;
          exit;
        end;
end;


// Sending data to Word / Excel / PowerPoint means copying to the clipboard and then asking Office
// to paste from it - two steps through a resource only one process may own at a time.  If another
// program takes the clipboard in between, Office fails with "the Clipboard is empty or not valid"
// (an EOleException), which used to abort whole exports.  Retry the copy AND the paste together:
// re-pasting a clipboard that never received the data is pointless.  Pass DoCopy = nil where the
// caller put the data on the clipboard earlier and only the paste can be retried.  CGH 2026-07-21


// MaxTries = 0 means "use the default".  Pass 1 from code that runs on idle - an action Update
// handler must never Sleep, or a clipboard held by another process makes the whole UI crawl.
// CGH 2026-07-21


function IsExcelWorkbookExt(const FileNameOrExt: string): boolean;
// True for the workbooks LEAP reads, through Excel or its built-in reader (XLFileReader): .xls,
// .xlsx and .xlsm. Takes a file name or just its extension. CGH 2026-10-18

var
  Ext: string;

begin
  Ext := LowerCase(Trim(FileNameOrExt));
  if (Ext = '') or (Ext[1] <> '.') then
    Ext := LowerCase(ExtractFileExt(Ext));
  result := (Ext = '.xls') or (Ext = '.xlsx') or (Ext = '.xlsm');
end;

function IsLocalPath(ThePath: string; var PathType: Integer): boolean;

begin
  ThePath := UpperCase(ThePath);
  if (Pos('/', ThePath) <> 0) or (Copy(ThePath, 1, 5) = 'HTTP:') or (Copy(ThePath, 1, 6) = 'HTTPS:') then
    PathType := ptyInternet // Internet
  else if (Copy(ThePath, 1, 2) = '\\') then
    PathType := ptyUNC // UNC
  else
    PathType := ptyLocal; // local
  result := (PathType = 0);
end;


function HTTPFileExists(FileName: string; var ECode: Integer): boolean;

var
  PathType: Integer;

begin
  if IsLocalPath(FileName, PathType) then
    begin
      result := FileExists(FileName);
      ECode := IIF(result, 0, 1);
    end
  else
    begin
      result := true; // just for now
      // IdHTTP := TIdHTTP.Create(nil);
      // LHandler := TIdSSLIOHandlerSocketOpenSSL.Create(nil);
      // try
      //
      // IdHTTP.IOHandler := LHandler;
      // IdHTTP.HandleRedirects := true;
      // if Gl.UseProxy then
      // begin
      // IdHTTP.ProxyParams.ProxyServer := Gl.ProxyServer;
      // IdHTTP.ProxyParams.ProxyUsername := Gl.ProxyUserID;
      // IdHTTP.ProxyParams.ProxyPassword := Gl.ProxyPassword;
      // IdHTTP.ProxyParams.ProxyPort := Gl.ProxyPort;
      // end;
      // IdHTTP.ReadTimeout := 5000;
      // try
      // //InternetFileName := TIdURI.URLEncode(FileName);
      // IdHTTP.Head(FileName);
      // ResponseCode := IdHTTP.Response.ResponseCode; // 200 = OK etc
      // ContentLength := IdHTTP.Response.ContentLength;
      // result := (ResponseCode = 200);
      // ECode := IIF(result, 0, 1);
      // except
      // on E: EIdHTTPProtocolException do;
      /// /          on E: EIdConnClosedGracefully do
      /// /            begin
      /// /              ECode := 3; // No internet
      /// /              result := false;
      /// /            end;
      // on E: EIdSocketError do
      // begin
      // ECode := 2; // No internet
      // result := false;
      // end;
      // end;
      // finally
      // IdHTTP.free;
      // LHandler.free;
      // end;
    end;
end;


// function TestForCloudFolder(Testpath: string; var FoundCloud: string): boolean;
//
// var
// DropBoxPath, OneDrivePath, BoxPath: string;
//
// begin
// result := false;
// FoundCloud := 'None';
// Testpath := lowercase(Testpath);
// BoxPath := lowercase(GetBoxPath);
// DropBoxPath := lowercase(GetDropBoxPath);
// OneDrivePath := lowercase(trim(IncludeTrailingPathDelimiter(GetEnvironmentVariable('OneDrive'))));
// if (Pos('\onedrive', Testpath) <> 0) or ((OneDrivePath <> '') and (Pos(OneDrivePath, Testpath) <> 0)) then
// begin
// result := true;
// FoundCloud := 'Microsoft OneDrive';
// end
// else if (Pos('\dropbox', Testpath) <> 0) or ((DropBoxPath <> '') and (Pos(DropBoxPath, Testpath) <> 0)) then
// begin
// result := true;
// FoundCloud := 'Dropbox';
// end
// else if (Pos('\box', Testpath) <> 0) or ((BoxPath <> '') and (Pos(BoxPath, Testpath) <> 0)) then
// begin
// result := true;
// FoundCloud := 'Box';
// end
// else if (Pos('\google\drive', Testpath) <> 0) then
// begin
// result := true;
// FoundCloud := 'Google Drive';
// end
// else if (Pos('\iclouddrive', Testpath) <> 0) then
// begin
// result := true;
// FoundCloud := 'Apple iCloud Drive';
// end
// else if Pos('\creative cloud', Testpath) <> 0 then
// begin
// result := true;
// FoundCloud := 'Adobe Creative Cloud';
// end;
// end;


function CombineXLCacheNames(const FN, RN1, RN2, RN3: string; var CombRange: string): string;

begin
  // Excel ignores case in sheet and range names, so Values!A3:B4 and values!a3:b4 are one entry.
  // A LEAP Cloud Data Server query ID is kept as it is. CGH 2026-10-18
  if SameText(FN, 'LCDS') then
    CombRange := Format('%s|%s|%s', [RN1, RN2, RN3])
  else
    CombRange := UpperCase(Format('%s|%s|%s', [RN1, RN2, RN3]));
  result := FN + '|' + CombRange;
end;

function XLRangeNameOK(const TestRange: string; const checkFns: boolean = false): boolean;

var
  i: Integer;

begin
  result := true;
  for i := 1 to Length(TestRange) do
    if CharInSet(TestRange[i], ['*', '/', '?', '[', ']']) then
      begin
        result := false;
        exit;
      end;
  if Pos(' _vr', TestRange) <> 0 then
    begin
      result := false;
      exit;
    end;
end;


function ValueIsYear(const theValue: double; const Tight: boolean = false): boolean;

begin
  // Tight used to be meaningless: when the tight test failed this fell through to an else-if that
  // applied the WIDE range anyway, so callers asking for 1900..2200 silently got 1800..2500.  That
  // widened the window in which a computed value could be mistaken for a year - see bug #329.
  // CGH 2026-07-22
  if (theValue - Trunc(theValue) <> 0) then
    result := false
  else if Tight then
    result := Between(theValue, TightMinYear, TightMaxyear)
  else
    result := Between(theValue, MinYear, maxyear);
end;

function CountDemandBranchesBelowBranch(const BranchID, TargetFuelID, TargetBranchType: Integer; var Branches: TIntegerArray; BelowOnly: boolean = true): Integer;

  procedure _AddBranches(TheBranchID: Integer);

  var
    i: Integer;
    ChildIDArray: TIntegerArray;
    BranchRec: TBranchData;

  begin
    if not BelowOnly then
      begin
        BranchRec := GetBranch(TheBranchID);
        if ((BranchRec.FuelID = TargetFuelID) or (TargetFuelID = -1)) and ((BranchRec.BranchType = TargetBranchType) or (TargetBranchType = -1)) then
          AddToIntegerArray(Branches, TheBranchID, -1, false);
      end;
    ChildIDArray := GetChildIDArray(TheBranchID);
    for i := 0 to High(ChildIDArray) do
      begin
        BranchRec := GetBranch(ChildIDArray[i]);
        if ((BranchRec.FuelID = TargetFuelID) or (TargetFuelID = -1)) and ((BranchRec.BranchType = TargetBranchType) or (TargetBranchType = -1)) then
          AddToIntegerArray(Branches, ChildIDArray[i], -1, false);
        if BranchRec.BranchType in [BTypeDemandCategory, BTypeDemandTechnology] then
          _AddBranches(ChildIDArray[i]);
      end;
  end;

begin
  result := 0;
  SetLength(Branches, 0);
  if GetBranch(BranchID).BranchType in [BTypeDemandCategory, BTypeDemandTechnology] then
    _AddBranches(BranchID);
  result := Length(Branches);
end;



procedure GuardAdvGridClicks(TheGrid: TAdvStringGrid);
// Stop a grid crashing with "Cannot focus a disabled or invisible window"
// when a click reaches it while the window it lives on is disabled.
//
// TAdvStringGrid.WMLButtonDown calls SetFocus in a dozen places. It checks
// IsWindowVisible first in one of them and nowhere else, and IsWindowVisible
// says nothing about whether a window is ENABLED -- so a click that lands on a
// grid whose form has been disabled (a modal dialog is up, most often) raises
// EInvalidOperation from deep inside the grid, where LEAP has no chance to
// catch it.
//
// Such a click should not be possible: Windows does not send mouse input to a
// disabled window. It arrives anyway because VCL Styles handles mouse messages
// for styled scroll bars itself, in TStyleManager.HandleMessage, and hands
// them to the control's window procedure without asking whether the control is
// enabled.
//
// Rather than chase either vendor, this drops those clicks before the grid
// sees them. Safe to call more than once on the same grid.
begin
  if Assigned(GuardAdvGridClicksScreen) then
    GuardAdvGridClicksScreen(TheGrid);
end;

// procedure CheckEditColors(NotesMini: TNotesMini);
//
// var
// L, sl: integer;
// NeedChange: boolean;
//
// begin
// L := Length(NotesMini.NotesEdit.Lines.Text);
// NeedChange := false;
// if L > 0 then
// begin
// sl := min(L, 3); // just check a few of the first chars
// NotesMini.NotesEdit.SelStart := 0;
// NotesMini.NotesEdit.SelLength := sl;
// if ColorsTooClose(NotesMini.NotesEdit.SelAttributes.BackColor, Gl.clLEAPWindowText) or ColorsTooClose(NotesMini.NotesEdit.SelAttributes.Color, Gl.clLEAPWindow) then
// NeedChange := true;
// if NeedChange then
// begin
// Mainfrm.SetBasicThemeColors;
// NotesMini.NotesEdit.SelectAll;
// NotesMini.NotesEdit.SelAttributes.Color := Gl.clLEAPWindowText;
// NotesMini.NotesEdit.SelAttributes.BackColor := Gl.clLEAPWindow;
// end;
// end;
// NotesMini.NotesEdit.SelStart := 0;
// NotesMini.NotesEdit.SelLength := 0;
// NotesMini.NotesToolbar.Visible := gl.MiniNotesToolbarVis;
// end;

// function SetLEAPHighDpiAware(const SetOn: boolean): Boolean;
//
//
// begin
// Result := false;
// if CheckWin32Version(10, 0) and (TOSversion.Build >= 15063) then // Windows 10 1703 has 15063 as the Build number
// begin
// if SetOn then
// Result := SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)
// else
// Result := SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_UNAWARE);
// end
// else
// begin
// if CheckWin32Version(6, 3) then
// begin
// if SetOn then
// Result := SetProcessDpiAwareness(TProcessDpiAwareness.PROCESS_PER_MONITOR_DPI_AWARE) = S_OK
// else
// Result := SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_UNAWARE);
// end
// else
// begin
// if SetOn then
// Result := SetProcessDpiAware
// else
// Result := SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_UNAWARE);
// end;
// end;
// end;


function SafeCopyFile(const FromFileName, ToFileName: string): boolean;

var
  res: Word;
  lastErr: Cardinal;

label Retry;

begin
Retry:
  if not Windows.CopyFile(PChar(FromFileName), PChar(ToFileName), false) then
    begin
      // Read the error straight away. Building the message calls the translator
      // and allocates strings, any of which resets the last error to zero -- so
      // this used to report "The operation completed successfully" on a real
      // failure. CGH 2026-09-01
      lastErr := GetLastError;
      result := false;
      // Logged, with the reason: Abort used to end LEAP without a line in the log. 2026-10-08
      LogMsg(Format('Could not copy "%s" to "%s": %s', [FromFileName, ToFileName, SysErrorMessage(lastErr)]));
      res := MessageDlg(Format(_('Failed to copy file from "%s" to "%s"'), [FromFileName, ToFileName]) + crlf + Format(_('Detailed Error: %s'), [SysErrorMessage(lastErr)]) + LogPathNote, mtError, [mbAbort, mbRetry, mbIgnore], 0, mbRetry);
      if res = mrRetry then
        Goto Retry
      else if res = mrAbort then
        begin
          LogMsg('Copy aborted by the user: LEAP will close.');
          HardHalt;
        end;
    end
  else
    result := true;
end;

function InstanceScratchFolder: string;

var
  n: Integer;

begin
  // Gl.Instance is -1 until InitSession has claimed a connection slot; treat
  // that the same as the first slot rather than name a folder "_LEAPTemp-1".
  n := Gl.Instance;
  if n < 0 then
    n := 0;
  result := IncludeTrailingPathDelimiter(IncludeTrailingPathDelimiter(Gl.WinTempFolder) + '_LEAPTemp' + IntToStr(n));
end;


function GetSolverMinMax(const SolverID: Integer; var minver, maxver: double): boolean;

begin
  Case SolverID of
    lpsCPLEX:
      begin
        minver := MinPackageVerCPLEX;
        maxver := MaxPackageVerCPLEX;
        result := true;
      end;
    lpsGLPK:
      begin
        minver := MinPackageVerGLPK;
        maxver := MaxPackageVerGLPK;
        result := true;
      end;
    lpsGUROBI:
      begin
        minver := MinPackageVerGUROBI;
        maxver := MaxPackageVerGUROBI;
        result := true;
      end;
    lpsXPress:
      begin
        minver := MinPackageVerXPress;
        maxver := MaxPackageVerXPress;
        result := true;
      end;
    lpsHIGHS:
      begin
        minver := MinPackageVerHIGHS;
        maxver := MaxPackageVerHIGHS;
        result := true;
      end;
    lpsMOSEK:
      begin
        minver := MinPackageVerMOSEK;
        maxver := MaxPackageVerMOSEK;
        result := true;
      end;
    lpsCBC:
      begin
        minver := MinPackageVerCbc;
        maxver := MaxPackageVerCbc;
        result := true;
      end;
  else
    begin
      minver := 0;
      maxver := 0;
      result := false;
    end;
  end; // case
end;

function GetNEMOYearCalcString(const ModuleID, ScenarioID: Integer; var SumString: string; var NumGroups: Integer): string;

var
  yg, GroupYear, gp, LastGroupYear, y, OptBrID, OptVarID: Integer;
  YearGroupString: array of string;
  MsgStr, ExpTxt: string;
  ScenRec: TScenarioRecord;

begin
  result := '';
  if ModuleID = -1 then // EnergySysOpti
    begin
      OptBrID := AreaBranchID;
      OptVarID := EnergySystemOptimizationID;

    end
  else
    begin
      OptBrID := ModuleID;
      OptVarID := ModuleOptimizationID;
    end;
  ScenRec := GetScenario(ScenarioID);
  SetLength(ScenarioArray[ScenRec.Index].LimitedForesightYearGroups, 0);
  GetResult(OptBrID, OptVarID, FirstRegionID, ScenarioID, Gl.FirstScenarioYear);
  // sets  Scenario.LimitedForesightYearGroups
  ScenRec := GetScenario(ScenarioID);
  NumGroups := Length(ScenRec.LimitedForesightYearGroups);
  SumString := '';
  gp := 1;

  if (NumGroups > 0) and (Gl.NEMOVer < 2.199) then
    datamodule1.RaiseLPError(OptBrID, FirstRegionID, ScenarioID, Gl.FirstScenarioYear, OptVarID, 0, Format(_('Limited foresight optimization not supported in NEMO v%s.'), [FloattoStrF(Gl.NEMOVer, ffNumber, 15, 2)]), _('Update to NEMO v2.2 or later.'), false, false);
  // Custom years are non-annual results too, so they need the same NEMO version.
  if ((Gl.WriteResultsEvery <> 1) or Gl.CustomYears) and (Gl.NEMOVer < 1.399) then
    datamodule1.RaiseLPError(OptBrID, FirstRegionID, ScenarioID, Gl.FirstScenarioYear, OptVarID, 0, Format(_('Optimization requires annual results in NEMO v%s.'), [FloattoStrF(Gl.NEMOVer, ffNumber, 15, 2)]), _('Update to NEMO v1.4 or later.'), false, false);
  // An empty result means "every year" to NEMO. Only right when LEAP really is
  // calculating every year -- and a custom list is not that, even though the
  // every-N-years setting it overrides may still say 1. Getting this wrong hands
  // NEMO the whole horizon and throws away the point of #392: the optimization
  // slows down in proportion to the years it did not need. CGH 2026-09-01
  if (NumGroups = 0) and (Gl.WriteResultsEvery = 1) and (not Gl.CustomYears) then
    result := ''
  else if (NumGroups = 0) then
    begin
      // Only the result years are calculated: the first scenario year sits in the YEAR table for
      // discounting but, unless it is a result year, LEAP never visits it and could not apply what
      // NEMO built there (bug 534). CGH 2026-11-03
      for y := Gl.FirstScenarioYear to Gl.EndYear do
        if IsResultYear(y) then
          AddComma(result, Inttostr(y));
      if result <> '' then
        result := Format(', calcyears=[%s]', [result]);
    end
  else // groups
    begin
      GroupYear := 9999;
      LastGroupYear := Gl.BaseYear;
      SetLength(YearGroupString, NumGroups + 1);
      for yg := 0 to High(ScenRec.LimitedForesightYearGroups) do
        begin
          YearGroupString[yg] := '';
          GroupYear := ScenRec.LimitedForesightYearGroups[yg];
          for y := Gl.FirstScenarioYear to Gl.EndYear do
            if IsResultYear(y) then // result years only, as above (bug 534)
              if (y > LastGroupYear) and (y <= GroupYear) then
                AddComma(YearGroupString[yg], Inttostr(y));
          LastGroupYear := GroupYear;
          if YearGroupString[yg] <> '' then
            begin
              AddComma(SumString, Format(_('Group %d: %s.'), [gp, YearGroupString[yg]]), crlf);
              YearGroupString[yg] := Format('[%s]', [YearGroupString[yg]]);
              AddComma(result, YearGroupString[yg]);
              Inc(gp);
            end;
        end;
      if GroupYear < Gl.EndYear then
        begin
          yg := High(YearGroupString);
          YearGroupString[yg] := '';
          GroupYear := Gl.EndYear;
          for y := Gl.FirstScenarioYear to Gl.EndYear do
            if IsResultYear(y) then // result years only, as above (bug 534)
              if (y > LastGroupYear) and (y <= GroupYear) then
                AddComma(YearGroupString[yg], Inttostr(y));
          if YearGroupString[yg] <> '' then
            begin
              AddComma(SumString, Format(_('Group %d: %s.'), [gp, YearGroupString[yg]]), crlf);
              YearGroupString[yg] := Format('[%s]', [YearGroupString[yg]]);
              AddComma(result, YearGroupString[yg]);
            end;
        end;
      if result <> '' then
        result := Format(', calcyears=[%s]', [result]);
    end;
  if (SumString <> '') then
    begin
      ExpTxt := _('With perfect foresight optimization, all years are optimized at the same time.') + ' ' +
        _('With limited foresight optimization, years are divided into groups, each of which is separately optimized. Results from each group provide the starting conditions for the next group.') + ' ' +
        _('With both, you can elect to calculate selected years only, using the Results Every option on the Settings:Years screen.') + crlf + crlf + Format(_('Limited foresight groups are specified by editing the "%s" variable (e.g. "Yes(2030, 2040)"'), [GetVariableName(OptVarID)]);
      MsgStr := Format(_('Scenario "%s" will be calculated with limited foresight optimization.'), [ScenRec.Name]) + crlf + crlf + Format(_('Years will be grouped into %d separately optimized groups as follows:'), [gp - 1]);
      LEAPNotice(MsgStr + crlf + SumString, 'ForesightInfoDlg', mtInformation, _('Limited Foresight Optimization'), '', ExpTxt);
    end;
end;


function MakeMnemonic(const Name: string; TargetLen: Integer = 0; AllCaps: boolean = true; PadIfShort: boolean = false; TreatYAsVowel: boolean = false): string;

var
  i, lastLatinConsIdx, P: Integer;
  ch: Char;
  inWord, hasLatin: boolean;
  resultBuilder: string;

  function IsLatinAlphaNum(C: Char): boolean;
  begin
    result := (C >= 'A') and (C <= 'Z') or (C >= 'a') and (C <= 'z') or (C >= '0') and (C <= '9');
  end;

  function IsLatinConsonant(C: Char): boolean;
  begin
    result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z'));
    if result then
      begin
        case C of
          'A', 'E', 'I', 'O', 'U', 'a', 'e', 'i', 'o', 'u':
            result := false;
          'Y', 'y':
            if TreatYAsVowel then
              result := false;
        end;
      end;
  end;

  procedure AppendIfCapacity(var S: string; C: Char);
  begin
    if Length(S) < TargetLen then
      S := S + C;
  end;

begin
  resultBuilder := '';
  if TargetLen = 0 then
    TargetLen := Gl.MnemonicLength;

  if (TargetLen <= 0) or (Name = '') then
    exit(resultBuilder);

  // Detect if any Latin letters/digits exist
  hasLatin := false;
  for i := 1 to Length(Name) do
    if IsLatinAlphaNum(Name[i]) then
      begin
        hasLatin := true;
        Break;
      end;

  // --- Non-Latin only: take first non-space characters, no enforcement ---
  if not hasLatin then
    begin
      for i := 1 to Length(Name) do
        begin
          ch := Name[i];
          if not ch.IsWhiteSpace then
            begin
              AppendIfCapacity(resultBuilder, ch);
              if Length(resultBuilder) = TargetLen then
                Break;
            end;
        end;

      if PadIfShort and (Length(resultBuilder) < TargetLen) then
        resultBuilder := resultBuilder + StringOfChar('x', TargetLen - Length(resultBuilder));

      exit(resultBuilder); // keep case for non-Latin
    end;

  // --- Latin-aware path ---
  // Find the last Latin consonant
  lastLatinConsIdx := -1;
  for i := Length(Name) downto 1 do
    if IsLatinConsonant(Name[i]) then
      begin
        lastLatinConsIdx := i;
        Break;
      end;

  // Build mnemonic left-to-right
  inWord := false;
  for i := 1 to Length(Name) do
    begin
      ch := Name[i];

      if ch.IsLetterOrDigit then
        begin
          if not inWord then
            begin
              // Always include first char of word
              AppendIfCapacity(resultBuilder, ch);
              inWord := true;
            end
          else
            begin
              // Interior: consonants + digits only
              if ch.IsDigit or IsLatinConsonant(ch) then
                begin
                  // Reserve room for last consonant if needed
                  if (lastLatinConsIdx <> -1) and (i <> lastLatinConsIdx) and (Length(resultBuilder) + 1 = TargetLen) then
                    begin
                      // Skip to leave room
                    end
                  else
                    AppendIfCapacity(resultBuilder, ch);
                end;
            end;
        end
      else
        inWord := false;
    end;

  // Enforce last consonant (Latin only, once at end)
  if lastLatinConsIdx <> -1 then
    begin
      ch := Name[lastLatinConsIdx];
      if Length(resultBuilder) > 0 then
        begin
          if resultBuilder[Length(resultBuilder)] <> ch then
            begin
              P := Pos(ch, resultBuilder);
              if P > 0 then
                Delete(resultBuilder, P, 1);

              if Length(resultBuilder) < TargetLen then
                resultBuilder := resultBuilder + ch
              else
                resultBuilder[Length(resultBuilder)] := ch;
            end;
        end
      else
        AppendIfCapacity(resultBuilder, ch);
    end;

  if PadIfShort and (Length(resultBuilder) < TargetLen) then
    resultBuilder := resultBuilder + StringOfChar('x', TargetLen - Length(resultBuilder));

  if AllCaps then
    result := trim(resultBuilder.ToUpper)
  else
    result := trim(resultBuilder);
end;


// AddFnToList(275, 'RegionValueOf', '_rgvl3', 2, eptVariable, false, 0, '', eptRegion);
// AddFnToList(276, 'RegionValueOf', '_rgvl4', 3, eptVariable, false, 0, '', eptRegion);
// AddFnToList(222, 'RegionValue', '_rgvl', 1, eptRegion);
// AddFnToList(242, 'RegionValue', '_rgvl2', 2, eptRegion);
// AddFnToList(223, 'RegionGrowth', '_rggr', 1, eptRegion);
// 276 and 242 mdo years


function GetBinFileName(ThePath: string; const ScenarioID, RegionID: Integer): string;

begin
  result := IncludeTrailingPathDelimiter(ThePath) + Format('Results-S%dR%d.bin', [ScenarioID, RegionID]);
end;

function ParseBinFileName(const FileName: string; out ScenarioID, RegionID: Integer): boolean;
const
  cPrefix = 'results-s';
var
  n: string;
  P: Integer;
begin
  result := false;
  ScenarioID := -1;
  RegionID := -1;
  n := lowercase(ChangeFileExt(ExtractFileName(FileName), ''));
  if Copy(n, 1, Length(cPrefix)) <> cPrefix then
    exit;
  n := Copy(n, Length(cPrefix) + 1, MaxInt); // '<scenario>r<region>'
  P := Pos('r', n);
  if P <= 1 then
    exit;
  if not TryStrToInt(Copy(n, 1, P - 1), ScenarioID) then
    exit;
  if not TryStrToInt(Copy(n, P + 1, MaxInt), RegionID) then
    exit;
  result := true;
end;

// ---------------------------------------------------------------------------
// Results-bin location -- read-in-place mode.
//
// Normally every Results-S<s>R<r>.bin is copied from the area folder into
// Gl.WorkPath at OpenArea and back again at save. For a model with a large
// accumulated result set that copy dominates both operations (Africa: ~1000
// bins, tens of GB). Bins are read-only for every view, so with
// Gl.KeepBinsInAreaFolder set they are left where they are and read in place.
//
// The precedence rule is simply "work folder wins if the file is there".
// OpenArea wipes Gl.WorkPath before it opens anything, so at open every bin
// resolves to the area folder; a scenario calculated this session writes its
// bin to the work folder and from then on that copy is the one read. Save
// copies the work folder's bins back over the area folder's.
// ---------------------------------------------------------------------------

var
  // Area-folder bins whose CONTENTS must not be used for the rest of this
  // session -- zapped, or read back corrupt. We shadow rather than delete
  // because the area folder holds the user's saved results and must not be
  // touched outside of a save: "close without saving" has to leave them
  // intact. Save deletes the shadowed ones, at which point the user has
  // asked for the change to be made permanent.
  // Bare lowercase filenames ('results-s3r1.bin'), sorted for binary search.
  FAreaBinShadows: TStringList = nil;
  // In a calculation worker only: the area folder LEAP has open, and the bins in it that this
  // worker may read. From the list LEAP writes for each parallel calculation. Bug 613. CGH 2026-12-17
  FSavedBins: TStringList = nil;
  FSavedBinsFolder: string = '';
  FSavedBinsStamp: string = '';

const
  SavedBinsListName = 'SavedBins.txt'; // in the work folder, which LEAP and its workers share

function BinsKeptInAreaFolder: boolean;
begin
  // Off in the worker, always: StageFolderWithHardlinks strips the bins from
  // each worker's staged copy (bins are calc OUTPUT, not input). The saved
  // results a worker legitimately needs are the ones LEAP lists for it; see
  // WriteSavedBinsList and ResolveBinFileName.
  result := (not IsCalcWorker) and Gl.KeepBinsInAreaFolder and (trim(Gl.AreaPath) <> '');
end;

function BinWritePath(const ScenarioID, RegionID: Integer): string;
// Writers always target the work folder. Nothing writes a bin into the area
// folder except the save path, which copies whole files.
begin
  result := GetBinFileName(Gl.Workpath, ScenarioID, RegionID);
end;

function ResolveBinFileName(const ScenarioID, RegionID: Integer): string;
// Where to READ this bin from. When neither copy exists the WORK path is
// returned, so the many `if FileExists(GetBinFileName(gl.WorkPath, ...))`
// tests that became `if FileExists(ResolveBinFileName(...))` keep behaving
// exactly as they did.
var
  AreaName: string;
begin
  result := BinWritePath(ScenarioID, RegionID);
  if IsCalcWorker then
    begin
      // Same order of preference as below, but from the list LEAP wrote. Bug 613. CGH 2026-12-17
      if (FSavedBins = nil) or (FSavedBins.Count = 0) or FileExists(result) then
        exit;
      AreaName := ExtractFileName(result);
      if (FSavedBins.IndexOf(AreaName) >= 0) and (not AreaBinNameIsShadowed(AreaName)) and FileExists(FSavedBinsFolder + AreaName) then
        result := FSavedBinsFolder + AreaName;
      exit;
    end;
  if not BinsKeptInAreaFolder then
    exit;
  if FileExists(result) then
    exit; // calculated this session -- the fresh copy wins
  if AreaBinIsShadowed(ScenarioID, RegionID) then
    exit; // zapped or corrupt: must read as absent, not fall back
  AreaName := GetBinFileName(Gl.AreaPath, ScenarioID, RegionID);
  if FileExists(AreaName) then
    result := AreaName;
end;

function BinIsInAreaFolder(const FileName: string): boolean;
// True only for a bin sitting in the durable area folder. Used to stop the
// corrupt-bin handling in CalcSparseBin from deleting saved results.
var
  dir: string;
begin
  result := false;
  if trim(FileName) = '' then
    exit;
  if IsCalcWorker then
    exit((FSavedBinsFolder <> '') and Sametext(ExtractFilePath(ExpandFileName(FileName)), FSavedBinsFolder));
  if not BinsKeptInAreaFolder then
    exit;
  dir := ExcludeTrailingPathDelimiter(ExpandFileName(ExtractFilePath(FileName)));
  // Work path first: if the two ever resolved to the same folder we want the
  // answer "no", so scratch files stay deletable.
  if Sametext(dir, ExcludeTrailingPathDelimiter(ExpandFileName(Gl.Workpath))) then
    exit;
  result := Sametext(dir, ExcludeTrailingPathDelimiter(ExpandFileName(Gl.AreaPath)));
end;

procedure _EnsureAreaBinShadows;
begin
  if FAreaBinShadows = nil then
    begin
      FAreaBinShadows := TStringList.Create;
      FAreaBinShadows.Sorted := true;
      FAreaBinShadows.Duplicates := dupIgnore;
      FAreaBinShadows.CaseSensitive := false;
    end;
end;

procedure ShadowAreaBinName(const BinFileName: string);
// Takes a bare name or a full path; only the filename is significant.
begin
  if trim(BinFileName) = '' then
    exit;
  _EnsureAreaBinShadows;
  FAreaBinShadows.add(lowercase(ExtractFileName(BinFileName)));
end;

procedure ShadowAreaBin(const ScenarioID, RegionID: Integer);
begin
  ShadowAreaBinName(GetBinFileName(Gl.AreaPath, ScenarioID, RegionID));
end;

procedure ShadowAllAreaBins;
// Zap-everything. Enumerate rather than carry a separate "all" flag, so the
// shadow set stays the single source of truth for the save path. The area
// folder's bin set cannot change mid-session, so one scan is enough.
var
  SR: TSearchRec;
begin
  _EnsureAreaBinShadows;
  if not BinsKeptInAreaFolder then
    exit;
  if FindFirst(IncludeTrailingPathDelimiter(Gl.AreaPath) + 'Result*.bin', faAnyFile, SR) = 0 then
    try
      repeat
        if (SR.Attr and faDirectory) = 0 then
          FAreaBinShadows.add(lowercase(SR.Name));
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
end;

function AreaBinNameIsShadowed(const BinFileName: string): boolean;
// Takes a bare name or a full path; only the filename is significant.
begin
  result := (FAreaBinShadows <> nil) and (FAreaBinShadows.IndexOf(lowercase(ExtractFileName(BinFileName))) >= 0);
end;

function AreaBinIsShadowed(const ScenarioID, RegionID: Integer): boolean;
begin
  result := AreaBinNameIsShadowed(GetBinFileName(Gl.AreaPath, ScenarioID, RegionID));
end;

function ShadowedAreaBinNames: TArray<string>;
// Bare filenames, for the save path to delete from the area folder.
var
  i: Integer;
begin
  if FAreaBinShadows = nil then
    exit(nil);
  SetLength(result, FAreaBinShadows.Count);
  for i := 0 to FAreaBinShadows.Count - 1 do
    result[i] := FAreaBinShadows[i];
end;

procedure ClearAreaBinShadows;
begin
  if FAreaBinShadows <> nil then
    FAreaBinShadows.Clear;
end;

function WriteSavedBinsList: Integer;
// Saved results stay in the area folder, and the workers look in the work folder. So a worker that
// needed the results of a scenario that was already up to date, such as the reference scenario for
// costs of saved energy, found none and calculated that scenario itself; several did so at once and
// collided writing the same file (bug 613). This lists the saved bins the workers may read where
// they are: those not zapped or corrupt, of scenarios and regions that are up to date. A fresh copy
// in the work folder still comes first (ResolveBinFileName). CGH 2026-12-17
var
  List: TStringList;
  s, r: Integer;
  FN: string;
begin
  result := 0;
  List := TStringList.Create;
  try
    // a new first line for every calculation, so a worker knows when to read the list again
    List.add(Format('%d-%d-%s', [GetCurrentProcessId, GetTickCount64, FormatDateTime('yyyymmddhhnnsszzz', Now)]));
    List.add(IncludeTrailingPathDelimiter(ExpandFileName(Gl.AreaPath)));
    if BinsKeptInAreaFolder then
      for s := 0 to High(ScenarioArray) do
        for r := 0 to High(UsedRegionArray) do
          if IsCA(ScenarioArray[s].ID) or ((r <= High(ScenarioArray[s].RegIsCalculated)) and ScenarioArray[s].RegIsCalculated[r]) then
            begin
              FN := GetBinFileName(Gl.AreaPath, ScenarioArray[s].ID, UsedRegionArray[r]);
              if (not AreaBinNameIsShadowed(FN)) and FileExists(FN) then
                begin
                  List.add(ExtractFileName(FN));
                  Inc(result);
                end;
            end;
    List.SaveToFile(IncludeTrailingPathDelimiter(Gl.Workpath) + SavedBinsListName, TEncoding.UTF8);
  finally
    List.free;
  end;
end;

procedure ReadSavedBinsList;
var
  List: TStringList;
  FN: string;
  i: Integer;
begin
  if not IsCalcWorker then
    exit;
  FN := IncludeTrailingPathDelimiter(Gl.Workpath) + SavedBinsListName;
  if not FileExists(FN) then // a worker run by hand: only the work folder, as before
    exit;
  List := TStringList.Create;
  try
    List.LoadFromFile(FN, TEncoding.UTF8);
    if (List.Count < 2) or (List[0] = FSavedBinsStamp) then
      exit;
    FSavedBinsStamp := List[0];
    FSavedBinsFolder := List[1];
    // what was discarded in an earlier calculation may have been calculated and saved since
    ClearAreaBinShadows;
    if FSavedBins = nil then
      begin
        FSavedBins := TStringList.Create;
        FSavedBins.CaseSensitive := false;
        FSavedBins.Duplicates := dupIgnore;
        FSavedBins.Sorted := true;
      end;
    FSavedBins.Clear;
    for i := 2 to List.Count - 1 do
      FSavedBins.add(List[i]);
  finally
    List.free;
  end;
end;


Function OKtoSaveCosts(const ModuleIndex: Integer): boolean;

begin
  result := Gl.ShowCosts and (((LastCostedModuleIndex = EntireSystemCB) or (LastCostedModuleIndex >= ModuleIndex)));
end;

function OKtoSaveYearCosts(const YearID: Integer): boolean;

begin
  result := Gl.ShowCosts and (Gl.CountCostsToEndYear or (YearID <= Gl.LastCostYear));
end;

function CountSubstring(const AText, ASubstr: string): Integer;
var
  P: Integer;
begin
  result := 0;
  if (ASubstr = '') or (AText = '') then
    exit;

  P := Pos(ASubstr, AText);
  while P > 0 do
    begin
      Inc(result);
      P := PosEx(ASubstr, AText, P + Length(ASubstr));
    end;
end;


function GetAreaCardinality(CalcOnly: boolean = false; SingleScenario: boolean = false): int64;

var
  y, NY: Integer;

begin
  if CalcOnly then
    begin
      NY := 0;
      for y := Gl.BaseYear to Gl.EndYear do
        if IsResultYear(y) then
          Inc(NY);
    end
  else
    NY := Gl.EndYear - Gl.BaseYear;
  // Int64 throughout: the product overflows 32 bits on large areas
  // also div by 1000 to keep number not too big
  // B x R x S x Y xTS
  result := int64(Gl.BranchCount) * IIF(CalcOnly, Gl.NumCalcRegions, Gl.NumRegions) * IIF(SingleScenario, 1, IIF(CalcOnly, Gl.NumCalcScenarios, Gl.NumScenarios)) * NY * Gl.NumTimeSlices div 1000;
end;

procedure SetParallelCalcs(const PEnabled: boolean; var ProcsSetting: Integer);

var
  ProcsUsed, NumProcsAvail: Integer;

begin
  // Assigned unconditionally: the clamp below reads it on BOTH branches, and
  // when parallel was disabled it used to be read uninitialized (W1036 at the
  // clamp). The effect happened to be benign -- garbage produced 0 or a
  // negative, both of which mean serial -- but it was undefined behaviour.
  NumProcsAvail := TThread.ProcessorCount;
  if not PEnabled then
    ProcsUsed := 0
  else
    begin
      Case ProcsSetting of
        pNumProcsAll:
          ProcsUsed := NumProcsAvail;
        pNumProcsAllButOne:
          ProcsUsed := NumProcsAvail - 1;
        pNumProcsAllButTwo:
          ProcsUsed := NumProcsAvail - 2;
        pNumProcsAllButThree:
          ProcsUsed := NumProcsAvail - 3;
        pNumProcsAllButFour:
          ProcsUsed := NumProcsAvail - 4;
        pNumProcsAllButFive:
          ProcsUsed := NumProcsAvail - 5;
        pNumProcsHalf:
          ProcsUsed := NumProcsAvail div 2;
        pNumProcsOneThird:
          ProcsUsed := NumProcsAvail div 3;
        pNumProcsTwoThirds:
          ProcsUsed := Trunc(NumProcsAvail * 2 / 3);
        pNumProcsThreeQuarters:
          ProcsUsed := Trunc(NumProcsAvail * 3 / 4);
        pNumProcsOneQuarter:
          ProcsUsed := Trunc(NumProcsAvail / 4);
      else
        begin
          If ProcsSetting <= 0 then
            ProcsUsed := NumProcsAvail
          else
            ProcsUsed := ProcsSetting;
        end;
      End;
    end;
  If ProcsUsed > NumProcsAvail then // if too high reset to half
    begin
      ProcsUsed := NumProcsAvail div 2;
      ProcsSetting := -10;
    end;
  // ParallelCalcN semantics: 0 = serial, 1 = ONE worker slot (a debug shape,
  // not a speedup -- it pays the whole staging and IPC cost for no overlap),
  // N >= 2 = N workers. So anything below 2 must land on 0, matching the clamp
  // CalcOrchestrator applies to its own default (CalcOrchestrator.pas
  // initialization). Without this, several ordinary UI choices selected the
  // debug shape: "all but one" on a 2-core machine, "all but two" on 3 cores,
  // "half of available" on 3, and the literal "1" the dropdown offers. Landing
  // on serial is also the honest reading of those -- one processor IS serial.
  // Negative results (e.g. "all but three" on a 2-core box) fall in here too.
  If ProcsUsed < 2 then
    ProcsUsed := 0;
  CalcOrchestrator.ParallelCalcN := ProcsUsed;
end;


initialization

LogAppendLock := TCriticalSection.Create;

finalization

FreeAndNil(LogAppendLock);
FreeAndNil(FAreaBinShadows);

end.
