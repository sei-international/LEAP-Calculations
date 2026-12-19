// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       DM
//  Purpose:    Data module for the open area: its data tables and the routines that read and write them.
//  Form file:  DM.dfm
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

unit DM;

interface

{$I LEAPDEFINES.INC}

uses
  // --- Shared (IDE + LEAPCalc) ---
  SysUtils, Windows, Messages, Classes, Graphics, Controls, Forms, Dialogs,
  Db, FileCtrl, comctrls, dbctrls, StrUtils, Variants, System.Generics.Collections,
  ExtCtrls, Math, gnugettext, LEAPUtil, Clipbrd,
  nxdb, nxllComponent, nxsdServerEngine, CommCtrl,
  nxsrServerEngine, nxseAutoComponent, SEInxTable, ShellAPI, COMObj, VarUtils,
{$IFDEF LEAPGUI}VCLTee.TeEngine, VCLTee.Series, VCLTee.TeeProcs, VCLTee.Chart, {$ELSE}LEAPViewTypes, {$ENDIF}{$IFDEF LEAPGUI}CodeSiteLogging, {$ENDIF}
  MapWinGIS_TLB, Vcl.OleServer, ActiveX,
  FireDAC.Stan.ExprFuncs, FireDAC.Phys.SQLiteDef, FireDAC.Stan.Intf,
  FireDAC.Stan.Option, FireDAC.Stan.Param, FireDAC.Stan.Error, FireDAC.DatS, FireDAC.Phys.Intf, FireDAC.DApt.Intf, FireDAC.Stan.Async, FireDAC.DApt, FireDAC.Comp.DataSet,
  FireDAC.Comp.Client, FireDAC.Phys, FireDAC.Phys.SQLite, FireDAC.UI.Intf, FireDAC.Stan.Def, FireDAC.Stan.Pool, FireDAC.Phys.SQLiteWrapper.Stat,
  // FireDAC.VCLUI.Wait is NOT wrapped in {$IFDEF LEAPGUI}: the FireDAC design-time package
  // re-adds it here every time the data module is saved, and it ignores the gate. CGH 2026-08-20
  System.DateUtils, Threading, FireDAC.VCLUI.Wait
  // --- IDE-only (LEAPGUI); omitted from LEAPCalc link ---
{$IFDEF LEAPGUI}
    , wwdbigrd, Wwdbgrid, RZTABs,
  IdBaseComponent, IdRawBase, wwDBComb, wwrcdpnl, IdTCPConnection, idThread, IdTCPClient,
  RzLaunch,
  IdHTTP,
  Vcl.TMSFNCCustomComponent, Vcl.TMSFNCCloudBase, Vcl.TMSFNCCloudTranslation,
  RzTreeVw, IdComponent, ProgDlg, webcopy,
  Vcl.wwintl // wwInternational -- see GridMaskValidationError
{$ENDIF};

// No extended run-time type information for the classes of this unit: nothing looks their methods up by
// name, and without it the linker can leave out methods a program does not call. OpenCode phase 5
{$RTTI EXPLICIT METHODS([]) PROPERTIES([]) FIELDS([])}

type
  BatchTranslateRecord = record
    TableID, SetID, FieldID: integer;
    TableName, Source, Target, AbbrevSource, AbbrevTarget: string;
  end;

  TTranslateLocator = record
    TableName, Abbreviation: string;
    TableID, SetID, FieldID: integer;
  end;

  TTranslateBatch = record
    Source, Target: TStringList;
    Locator: array of TTranslateLocator;
    Status: integer;
    Task: TTask;
    CTran: TTMSFNCCloudTranslation;
  end;

  ETEDError = class(Exception)
    TechID: integer;
  end;

  TechRecordType = record
    Name: string;
    Ord, ID, TechType: integer;
    IsImportVal: integer;
  end;

  Tdatamodule1 = class(TDataModule)
    MasterStructure: TSEInxTable;
    Scenarios: TSEInxTable;
    UnitsTable: TSEInxTable;
    FuelTable: TSEInxTable;
    ScenarioInheritance: TSEInxTable;
    BalCatTable: TSEInxTable;
    RefsTable: TSEInxTable;
    TEDTechRefsTable: TSEInxTable;
    TEDEnvData: TSEInxTable;
    TEDEffects: TSEInxTable;
    BranchRefs: TSEInxTable;
    UnitsEditTable: TSEInxTable;
    LifeCycleTimeData: TSEInxTable;
    LifeCycleData: TSEInxTable;
    ConstantsTable: TSEInxTable;
    UserVarData: TSEInxTable;
    RegionTable: TSEInxTable;
    RegionCatTable: TSEInxTable;
    ScenarioData: TSEInxTable;
    UnitsTable2: TSEInxTable;
    StaticData: TSEInxTable;
    TSProfiles: TSEInxTable;
    HiddenBranches: TSEInxTable;
    RegionTablerOrder: TSmallintField;
    nxDatabase: TnxDatabase;
    StaticDataBranchID: TIntegerField;
    StaticDataVariableID: TSmallintField;
    StaticDataExpression: TFloatField;
    FuelTableFuelID: TSmallintField;
    FuelTableName: TWideStringField;
    FuelTableEnergyContent: TFloatField;
    FuelTableLHVHHVRatio: TFloatField;
    FuelTableBalanceCatID: TSmallintField;
    FuelTableStateID: TSmallintField;
    FuelTableNumUnitID: TSmallintField;
    FuelTableUnitID: TSmallintField;
    FuelTableDensity: TFloatField;
    FuelTablePercentCarbon: TFloatField;
    FuelTablePercentSulfur: TFloatField;
    FuelTablePercentNitrogen: TFloatField;
    FuelTablePercentAsh: TFloatField;
    FuelTablePercentLead: TFloatField;
    FuelTablePercentMoisture: TFloatField;
    FuelTablePercentOxidized: TFloatField;
    FuelTableFuelTypeID: TSmallintField;
    FuelTableNotes: TBlobField;
    FuelTableSulfurRetention: TFloatField;
    FuelTableBiomassYield: TFloatField;
    FuelTablePercentMethane: TFloatField;
    FuelTableShowResults: TBooleanField;
    FuelTableUsedInArea: TBooleanField;
    FuelTableDemandFuel: TBooleanField;
    FuelTablePrimaryEfficiency: TFloatField;
    FuelTableUpstreamCO2: TFloatField;
    FuelTableNonEnergyCarbonStored: TFloatField;
    FuelTableTag: TSmallintField;
    FuelTableUser1: TFloatField;
    FuelTableUser2: TFloatField;
    FuelTableUser3: TFloatField;
    FuelTableBalCatName: TWideStringField;
    FuelTableStateName: TWideStringField;
    FuelTableNumUnitName: TWideStringField;
    FuelTableDenomUnitName: TWideStringField;
    RefsTableRefID: TSmallintField;
    RefsTableAuthor: TWideStringField;
    RefsTableAuthorShort: TWideStringField;
    RefsTableRefYear: TWideStringField;
    RefsTableTitle: TWideStringField;
    RefsTablePublisher: TWideStringField;
    RefsTableURL: TWideStringField;
    RefsTableNotes: TBlobField;
    RefsTableISBN: TWideStringField;
    RefsTableSummary: TWideStringField;
    ScenariosScenarioID: TSmallintField;
    ScenariosDescription: TBlobField;
    ScenariosMainParentScenarioID: TSmallintField;
    ScenariosName: TWideStringField;
    ScenariosAbbreviation: TWideStringField;
    ScenariosShowResults: TBooleanField;
    ScenariosIsCalculated: TBooleanField;
    ScenariosCalcResults: TBooleanField;
    ScenariosLastChanged: TDateTimeField;
    ScenariosLastCalculated: TDateTimeField;
    ScenariosShowWizardB4Calc: TBooleanField;
    ScenariosTag: TSmallintField;
    ScenariosUser1: TFloatField;
    ScenariosUser2: TFloatField;
    ScenariosUser3: TFloatField;
    ScenariosDisplayName: TWideStringField;
    ScenarioInheritanceScenarioID: TSmallintField;
    ScenarioInheritanceParentScenarioID: TSmallintField;
    ScenarioInheritanceInheritOrder: TSmallintField;
    ScenarioInheritanceParentScenarioName: TWideStringField;
    BranchRefsBranchID: TIntegerField;
    BranchRefsRefID: TSmallintField;
    BranchRefsSummary2: TWideStringField;
    RegionTableRegionID: TSmallintField;
    RegionTableName: TWideStringField;
    RegionTableShowResults: TBooleanField;
    RegionTableRegionOrder: TSmallintField;
    RegionTableInheritRegionID: TSmallintField;
    RegionTableRegionCatID: TSmallintField;
    RegionTableIsCalc: TBooleanField;
    RegionTableUser1: TFloatField;
    RegionTableUser2: TFloatField;
    RegionTableUser3: TFloatField;
    RegionTableTag: TSmallintField;
    RegionTableInheritRegionName: TWideStringField;
    RegionTableRegionCatName: TWideStringField;
    UnitsEditTableUnitID: TSmallintField;
    UnitsEditTableName: TWideStringField;
    UnitsEditTableConversion: TFloatField;
    UnitsEditTableAbbreviation: TWideStringField;
    UnitsEditTableUnitClassID: TSmallintField;
    UnitsEditTableUnitOrder: TSmallintField;
    UnitsEditTableLReadOnly: TBooleanField;
    UnitsEditTableInverse: TBooleanField;
    UnitsEditTableClassName2: TWideStringField;
    UnitsEditTableConvToName: TWideStringField;
    TEDEffectsEffectID: TSmallintField;
    TEDEffectsCategory: TSmallintField;
    TEDEffectsUnitID: TSmallintField;
    TEDEffectsNotes: TBlobField;
    TEDEffectsShowResults: TBooleanField;
    TEDEffectsGWP500: TFloatField;
    TEDEffectsCost: TFloatField;
    TEDEffectsCostEscalationRate: TFloatField;
    TEDEffectsCostUnitID: TSmallintField;
    TEDEffectsCostScaleID: TSmallintField;
    TEDEffectsTag: TIntegerField;
    TEDEffectsUser1: TFloatField;
    TEDEffectsUser2: TFloatField;
    TEDEffectsUser3: TFloatField;
    TEDEffectsUnitName2: TWideStringField;
    TEDEffectsCostDenomName: TWideStringField;
    TEDEffectsCostUnitName2: TWideStringField;
    TEDTechRefsTableTechID: TSmallintField;
    TEDTechRefsTableRefID: TSmallintField;
    TEDTechRefsTableSummary: TWideStringField;
    DiagnosticTable: TnxTable;
    DiagnosticTableBranchID: TIntegerField;
    DiagnosticTableScenarioID: TSmallintField;
    DiagnosticTableRegionID: TSmallintField;
    DiagnosticTableYearID: TSmallintField;
    DiagnosticTableMessage: TWideMemoField;
    DiagnosticTableMessageType: TSmallintField;
    NotesTable: TSEInxTable;
    ScenarioInheritanceParentScenarioAbbrev: TWideStringField;
    ScenarioDataBranchID: TIntegerField;
    ScenarioDataScenarioID: TSmallintField;
    ScenarioDataRegionID: TSmallintField;
    ScenarioDataVariableID: TSmallintField;
    ScenarioDataExpression: TWideMemoField;
    BalCatTableBalCatID: TSmallintField;
    BalCatTableName: TWideStringField;
    BalCatTableShowResults: TBooleanField;
    BalCatTableBalCatOrder: TSmallintField;
    BalCatTableTag: TSmallintField;
    BalCatTableUser1: TFloatField;
    BalCatTableUser2: TFloatField;
    BalCatTableUser3: TFloatField;
    RefsTablePubType: TWideStringField;
    RefsTableKeywords: TWideStringField;
    RefsTableJournal: TWideStringField;
    RefsTableVolume: TSmallintField;
    RefsTableStartPage: TSmallintField;
    RefsTableEndPage: TSmallintField;
    TEDEffectsUsedInArea: TBooleanField;
    RegionTableGISDBFKeyID: TIntegerField;
    RegionTableLastChanged: TDateTimeField;
    RegionTableLastCalculated: TDateTimeField;
    DiagnosticTableOrder: TIntegerField;
    RegionTableNotes: TBlobField;
    RegionTableRegionCatID2: TSmallintField;
    RegionTableRegionCatID3: TSmallintField;
    RegionTableRegionCatID4: TSmallintField;
    FuelTableFuelOrder: TSmallintField;
    FuelTableBalanceCatID2: TSmallintField;
    FuelTableBalanceCatID3: TSmallintField;
    FuelTableBalanceCatID4: TSmallintField;
    TEDTreeTable: TSEInxTable;
    TEDTreeTableTechID: TSmallintField;
    TEDTreeTableParentID: TSmallintField;
    TEDTreeTableName: TWideStringField;
    TEDTreeTableDisplayOrder: TSmallintField;
    TEDTreeTableContainsData: TSmallintField;
    TEDTreeTableInfoPageURL: TWideMemoField;
    TEDTreeTableTechType: TSmallintField;
    TEDTreeTableControlTechnology: TSmallintField;
    TEDTreeTableControlTechnology2: TSmallintField;
    TEDTreeTableControlTechnology3: TSmallintField;
    TEDTreeTableDateEdited: TDateField;
    TEDTreeTableGeneration: TSmallintField;
    TEDTreeTableLocation: TWideStringField;
    TEDTreeTableAvailableYear: TSmallintField;
    TEDTreeTableLifetime: TFloatField;
    TEDTreeTableAvgAvailabilityFactor: TFloatField;
    TEDTreeTableCapacity: TFloatField;
    TEDTreeTableEfficiency: TFloatField;
    TEDTreeTableEffisHHV: TSmallintField;
    TEDTreeTableCapacityUnitID: TSmallintField;
    TEDTreeTableCapSizeInorOut: TSmallintField;
    TEDTreeTableLosses: TFloatField;
    TEDTreeTableLossType: TSmallintField;
    TEDTreeTableCurrencyID: TSmallintField;
    TEDTreeTableCurrencyYear: TSmallintField;
    TEDTreeTableBaseCapitalCost: TFloatField;
    TEDTreeTableTotalCapitalCost: TFloatField;
    TEDTreeTableFixedOM: TFloatField;
    TEDTreeTableFeedstockUnit: TSmallintField;
    TEDTreeTableVarOMCost: TFloatField;
    TEDTreeTableVarOMCostInorOut: TSmallintField;
    TEDTreeTableNotes: TBlobField;
    TEDTreeTableDemandUsage: TFloatField;
    TEDTreeTableDemandUseUnit: TSmallintField;
    TEDTreeTableDemandUseDenomUnit: TSmallintField;
    TEDTreeTableConstructionTime: TFloatField;
    TEDTreeTableDutyCycle: TSmallintField;
    TEDTreeTableVarOMCostUnit: TSmallintField;
    TEDTreeTableFixOMCostUnit: TSmallintField;
    TEDTreeTableIncludeCapacityData: TBooleanField;
    TEDTreeTableIncludeEfficiencydata: TBooleanField;
    TEDTreeTableIncludeCostdata: TBooleanField;
    TEDTreeTableIncludeEmissionsData: TBooleanField;
    TEDTreeTableCheckBox: TBooleanField;
    TEDTreeTableCapCostDenomUnitID: TSmallintField;
    TEDTreeTableEffDenomUnitType: TSmallintField;
    TEDTreeTableInputFuelID: TSmallintField;
    TEDTreeTableOutputFuelID: TSmallintField;
    UserVarDataDescription: TWideStringField;
    UserVarDataEnabled: TBooleanField;
    UserVarDataBranchType: TSmallintField;
    UserVarDataUnitString: TWideStringField;
    UserVarDataScaleID: TSmallintField;
    UserVarDataMinValue: TFloatField;
    UserVarDataMaxValue: TFloatField;
    UserVarDataDefaultValue: TFloatField;
    UserVarDataVariableID: TSmallintField;
    UserVarDataTag: TSmallintField;
    UserVarDataUser1: TFloatField;
    UserVarDataUser2: TFloatField;
    UserVarDataUser3: TFloatField;
    UserVarDataIsTimeSliced: TBooleanField;
    UserVarDataAvailOnorBelowBranchID: TIntegerField;
    UserVarDataDefaultExpression: TWideStringField;
    UserVarDataDefaultScenarioExpression: TWideStringField;
    UserVarDataReadOnly: TBooleanField;
    UserVarDataAvailBranch: TWideStringField;
    UserVarDataTabColor: TIntegerField;
    TEDEffectsGWP20: TFloatField;
    TEDEffectsEffOrder: TIntegerField;
    TEDEffectsURL: TWideStringField;
    FuelTableURL: TWideStringField;
    UserVarDataVisibleCurrentAccounts: TBooleanField;
    UserVarDataVisibleScenario: TBooleanField;
    UserVarDataOnBranch: TBooleanField;
    UserVarDataBelowBranch: TBooleanField;
    UserVarDataLevelsBelow: TSmallintField;
    UserVarDataName: TWideStringField;
    UserVarDataCategoryID: TIntegerField;
    UserVarDataReadOnlyCurrentAccounts: TBooleanField;
    UserVarDataReadOnlyScenario: TBooleanField;
    UserVarDataCategoryName: TWideStringField;
    UserVarDataUVOrder: TSmallintField;
    UserVarDataCatColor: TIntegerField;
    UserVarDataTabOrder: TSmallintField;
    ScenariosScOrder: TSmallintField;
    TEDEffectsDisplayName: TWideStringField;
    UnitsTableUnitID: TSmallintField;
    UnitsTableName: TWideStringField;
    UnitsTableConversion: TFloatField;
    UnitsTableAbbreviation: TWideStringField;
    UnitsTableUnitClassID: TSmallintField;
    UnitsTableUnitOrder: TSmallintField;
    UnitsTableLReadOnly: TBooleanField;
    UnitsTableInverse: TBooleanField;
    UnitsTableDisplayName: TWideStringField;
    UnitsTable2UnitID: TSmallintField;
    UnitsTable2Name: TWideStringField;
    UnitsTable2Conversion: TFloatField;
    UnitsTable2Abbreviation: TWideStringField;
    UnitsTable2UnitClassID: TSmallintField;
    UnitsTable2UnitOrder: TSmallintField;
    UnitsTable2LReadOnly: TBooleanField;
    UnitsTable2Inverse: TBooleanField;
    UnitsTable2DisplayName: TWideStringField;
    UnitsEditTableDisplayName: TWideStringField;
    TEDEffectsColor: TWideStringField;
    DiagnosticTableBranchName: TWideStringField;
    UserVarDataCategory: TWideStringField;
    UserVarDataOrder: TSmallintField;
    UserVarDataIntermediate: TBooleanField;
    UserVarDataSummable: TBooleanField;
    RegionCatTableRegionCatID: TSmallintField;
    RegionCatTableName: TWideStringField;
    RegionCatTableRegionCatOrder: TSmallintField;
    RegionCatTableTag: TSmallintField;
    RegionCatTableUser1: TFloatField;
    RegionCatTableUser2: TFloatField;
    RegionCatTableUser3: TFloatField;
    RegionCatTableColor: TWideStringField;
    BalCatTableColor: TWideStringField;
    ScenariosOverviewHidden: TBooleanField;
    RegionTableAbbreviation: TWideStringField;
    LifeCycleDataLifeCycleID: TSmallintField;
    LifeCycleDataName: TWideStringField;
    LifeCycleDataAsData: TSmallintField;
    LifeCycleDataConstant: TFloatField;
    LifeCycleDataMaxTimeID: TSmallintField;
    LifeCycleDataNotes: TBlobField;
    LifeCycleDataTheOrder: TSmallintField;
    DiagnosticTableRegionName: TWideStringField;
    DiagnosticTableScenarioName: TWideStringField;
    DiagnosticTableMessageTypeTxt: TWideStringField;
    MasterFuelTable: TSEInxTable;
    TEDEffectsGWP: TFloatField;
    TEDEffectsGTP20: TFloatField;
    TEDEffectsGTP50: TFloatField;
    TEDEffectsGTP100: TFloatField;
    TEDEffectsAGTP20: TFloatField;
    TEDEffectsAGTP50: TFloatField;
    TEDEffectsAGTP100: TFloatField;
    TEDEffectsAGWP20: TFloatField;
    TEDEffectsAGWP100: TFloatField;
    TEDEffectsRadiativeEfficiency: TFloatField;
    TEDEffectsLifetime: TFloatField;
    TEDEffectsLifetimeUnit: TIntegerField;
    TEDEffectsName: TWideStringField;
    TEDEffectsAbbreviation: TWideStringField;
    FuelTableByLandType: TBooleanField;
    FuelTableTradedInArea: TBooleanField;
    NEMOConnection: TFDConnection;
    TimeSlices: TSEInxTable;
    ScenariosIncludeinMACC: TBooleanField;
    VarCats: TSEInxTable;
    VarCatsCategoryID: TIntegerField;
    VarCatsVCOrder: TIntegerField;
    VarCatsName: TWideStringField;
    VarCatsDescription: TWideStringField;
    VarCatsTabColor: TIntegerField;
    VarCatsTag: TIntegerField;
    FuelTableIsMapped: TBooleanField;
    ScenariosOverridesCurrentAccounts: TBooleanField;
    TSProfilesTSProfileID: TSmallintField;
    TSProfilesProfileOrder: TSmallintField;
    TSProfilesName: TWideStringField;
    TSProfilesAbbreviation: TWideStringField;
    TSProfilesNotes: TWideMemoField;
    TSProfilesProfileType: TSmallintField;
    TSProfilesTag: TSmallintField;
    TSProfilesUser1: TFloatField;
    TSProfilesUser2: TFloatField;
    TSProfilesUser3: TFloatField;
    TSProfilesMinimum: TFloatField;
    TSProfilesMaximum: TFloatField;
    TSProfilesImported: TBooleanField;
    TSProfilesNumValues: TIntegerField;
    TSProfilesRawData: TnxMemoField;
    TSProfilesDataOffset: TIntegerField;
    UserVarDataAvailOnorBelowBranchStr: TWideStringField;
    nxQuery1: TnxQuery;
    TranslateTimer: TTimer;
    FuelTableAffordability: TBooleanField;
    BookmarksTable: TSEInxTable;
    FDQuery1: TFDQuery;
    LifeCycleDataPluginGUID: TnxStringField;
    LifeCycleDataNotesHTML: TnxWideMemoField;
    UnitsTableSymbol: TWideStringField;
    UnitsTablePluginGUID: TnxStringField;
    UnitsTableNotesHTML: TnxWideMemoField;
    UnitsTable2Symbol: TWideStringField;
    UnitsTable2PluginGUID: TnxStringField;
    UnitsTable2NotesHTML: TnxWideMemoField;
    ScenariosPluginGUID: TnxStringField;
    ScenariosNotesHTML: TnxWideMemoField;
    UnitsEditTableSymbol: TWideStringField;
    UnitsEditTablePluginGUID: TnxStringField;
    UnitsEditTableNotesHTML: TnxWideMemoField;
    RefsTablePluginGUID: TnxStringField;
    RefsTableNotesHTML: TnxWideMemoField;
    TEDEffectsIsMapped: TBooleanField;
    TEDEffectsNotesHTML: TnxWideMemoField;
    TSProfilesEdited: TBooleanField;
    TSProfilesPeakRatio: TFloatField;
    TSProfilesHasPeakRatio: TBooleanField;
    TSProfilesLoadFactor: TFloatField;
    TSProfilesHasLoadFactor: TBooleanField;
    TSProfilesPluginGUID: TnxStringField;
    TSProfilesNotesHTML: TnxWideMemoField;
    UserVarDataEnglishName: TWideStringField;
    UserVarDataPluginGUID: TnxStringField;
    UserVarDataNotesHTML: TnxWideMemoField;
    NotesSource: TDataSource;
    NotesTableBranchID: TIntegerField;
    NotesTableNotesHTML: TnxWideMemoField;
    TEDEffectsAGWP500: TFloatField;
    TEDEffectsCGTP50: TFloatField;
    TEDEffectsCGTP100: TFloatField;
    FuelTableImageIndex: TSmallintField;
    FuelTablePluginGUID: TnxStringField;
    FuelTableNotesHTML: TnxWideMemoField;
    FuelTableAbbreviation: TWideStringField;
    FuelTableHasLoadShape: TBooleanField;
    DiagnosticTableVariableID: TSmallintField;
    LifeCycleTimeDataLifeCycleID: TSmallintField;
    LifeCycleTimeDataTimeID: TSmallintField;
    LifeCycleTimeDataLFValue: TFloatField;

    procedure TEDTreeTableNewRecord(DataSet: TDataSet);
    procedure RefsTableAuthorShortValidate(Sender: TField);
    procedure FuelTableNewRecord(DataSet: TDataSet);
    procedure RefsTableNewRecord(DataSet: TDataSet);
    procedure TEDEffectsNewRecord(DataSet: TDataSet);

    procedure TEDEffectsCalcFields(DataSet: TDataSet);
    procedure UnitsEditTableCalcFields(DataSet: TDataSet);
    procedure UnitsEditTableAbbreviationValidate(Sender: TField);
    procedure FuelTableCalcFields(DataSet: TDataSet);
    procedure BalCatTableNameValidate(Sender: TField);
    procedure MasterStructureNewRecord(DataSet: TDataSet);
    procedure RegionCatTableNameValidate(Sender: TField);

    procedure RegionTableCalcFields(DataSet: TDataSet);

    procedure DataModuleCreate(Sender: TObject);
    procedure DataModuleDestroy(Sender: TObject);
    procedure FuelTableAfterPost(DataSet: TDataSet);
    procedure FuelTableAfterDelete(DataSet: TDataSet);
    procedure MasterStructureAfterPost(DataSet: TDataSet);
    procedure MasterStructureAfterDelete(DataSet: TDataSet);
    procedure UnitsTable2AfterPost(DataSet: TDataSet);
    procedure UnitsTable2AfterDelete(DataSet: TDataSet);
    procedure TEDTreeTableAfterPost(DataSet: TDataSet);
    procedure TEDTreeTableAfterDelete(DataSet: TDataSet);
    procedure TEDEffectsAfterPost(DataSet: TDataSet);
    procedure TEDEffectsAfterDelete(DataSet: TDataSet);
    procedure UnitsEditTableAfterPost(DataSet: TDataSet);
    procedure UnitsEditTableAfterDelete(DataSet: TDataSet);
    procedure UnitsTableAfterPost(DataSet: TDataSet);
    procedure UnitsTableAfterDelete(DataSet: TDataSet);
    procedure ConstantsTableAfterPost(DataSet: TDataSet);
    procedure ConstantsTableAfterDelete(DataSet: TDataSet);
    procedure LifeCycleDataAfterPost(DataSet: TDataSet);
    procedure LifeCycleDataAfterDelete(DataSet: TDataSet);
    procedure TSProfilesAfterPost(DataSet: TDataSet);
    procedure TSProfilesAfterDelete(DataSet: TDataSet);
    procedure TEDEnvDataAfterPost(DataSet: TDataSet);
    procedure ConstantsTableNewRecord(DataSet: TDataSet);
    procedure RefsTableAfterPost(DataSet: TDataSet);
    procedure RefsTableAfterDelete(DataSet: TDataSet);
    procedure FuelTableAfterInsert(DataSet: TDataSet);
    procedure RefsTableCalcFields(DataSet: TDataSet);
    procedure UserVarDataCalcFields(DataSet: TDataSet);
    procedure UserVarDataDefaultExpressionValidate(Sender: TField);
    procedure UnitsEditTableNameValidate(Sender: TField);
    procedure UnitsTableCalcFields(DataSet: TDataSet);
    procedure DiagnosticTableCalcFields(DataSet: TDataSet);
    procedure NotesTableAfterPost(DataSet: TDataSet);
    procedure LifeCycleTimeDataAfterDelete(DataSet: TDataSet);
    procedure LifeCycleTimeDataAfterPost(DataSet: TDataSet);
    procedure LifeCycleDataNameValidate(Sender: TField);
    procedure TranslateTimerTimer(Sender: TObject);
    procedure BalCatTableAfterPost(DataSet: TDataSet);
    procedure BalCatTableAfterDelete(DataSet: TDataSet);
    procedure BalCatTableAfterInsert(DataSet: TDataSet);
    procedure RegionCatTableAfterPost(DataSet: TDataSet);
    procedure RegionCatTableAfterDelete(DataSet: TDataSet);
    procedure RegionCatTableAfterInsert(DataSet: TDataSet);
    procedure UserVarDataAfterPost(DataSet: TDataSet);
    procedure ScenariosAfterPost(DataSet: TDataSet);
    procedure ScenariosAfterDelete(DataSet: TDataSet);
    procedure ScenariosAfterInsert(DataSet: TDataSet);

  public
    // Not named in the form file, so public: the linker can then leave out the ones a program does not call. OpenCode phase 4
    function SameClassConvUnits(ConvFromUnit, ConvToUnit: integer;
      SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): double;
    function FuelConvUnits(ConvFromUnit, ConvToUnit: integer; FuelID: integer;
     SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): double;
    function ConvertUnits(ConvFromUnit, ConvToUnit: integer; EnergyContent, Density, TransportFuelUse: double; EnergyContentNumUnit, EnergyContentDenomUnit, TransportFuelUseNumUnit: integer; IsEnergy: boolean; var theresult: double; FuelID: integer = 0;
      SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): boolean;
    function ConvertFuelEconomy(FEVal: double; FromUnit, ToUnit: integer): double;
    procedure GetScenarioDisplayNames;
    function GetValidVariablesForBranch(BranchID, ScenarioID: integer; var validVariable: TVariableList): boolean;
    function BuildValidVariablesForBranch(BranchID, ScenarioID: integer; var validVariable: TVariableList): boolean;
    procedure RaiseLPError(BranchID, RegionID, ScenarioID, YearID, VariableID, ErrorCode: integer; Headline, Messagestring: string; ReportExpression: boolean = true; ReportYearScenario: boolean = true; ShowDebugTxt: boolean = false; GotoSupportingScreen: integer = spScnNone;
      ErrorPage: integer = 0; ExtraFN: string = ''; IsCirc: boolean = false; HandleSilently: boolean = false; ForceReportVariable: boolean = false);
    procedure RaiseTEDError(TechID: integer; Messagestring: string);
    procedure HandleLPException(E: ELEAPError; IsBuilder: boolean = false);
    procedure AddDiagnosticMessage(const BranchID, VariableID, RegionID, ScenarioID, YearID: integer; const MsgType: TMsgDlgType; const TheMessage: string; AddSimilar: boolean = false);
    function GetMaxDispatchPeriod: integer;
    function GetValidResultVariablesforBranch(BranchID, ScenarioID: integer; var validResult: TLEAPResultList): boolean;
    function GetDataUnit(BranchID, ParentID, VariableID: integer; var ScaleID, UnitID, DenomUnitID: integer; var UnitString: string): string;
    procedure GetAcUnitWords(fromvarid, BranchID: integer; var perword, numstring, denomstring, fullstring, perdenomstring: string);
    procedure TRNGetUnitsandStacking(BranchID, VariableID: integer; var AxName: string; var stackable: boolean; var ScaleID, UnitID, DenomUnitID: integer);
    procedure DisableAll;
    procedure EnableAll;
    procedure GetAcUnitIDs(BranchID: integer; var ScaleID, numunitid, DenomUnitID: integer);
    function GetFuelIDFromBranchID(const BranchID: integer; GetNEMOID: boolean = false): integer;
    function UsefulDemandIsTimeSliced(const UsefulBranchID: integer): boolean;
    function UsefulDemandTakesShapeFromDemand(const UsefulBranchID, ScenarioID: integer): boolean;
    function IsValidLEAPVar(BranchID, ScenarioID, TheVarID: integer): boolean;
    procedure FuelTableBeforeDelete(DataSet: TDataSet);
    procedure CosmeticEditBeforePost(DataSet: TDataSet);
    procedure CosmeticOrNewItemBeforePost(DataSet: TDataSet);
    procedure BranchRefsBeforePost(DataSet: TDataSet);
    function GetRscBranchIDFromFuelID(const SearchFuelID: integer): integer;
    procedure WriteOptimizationData(const Model, Solver, ScenarioID: integer; const OneModule: boolean; const TargetModuleID: integer);
    procedure RunOptimization(const Solver, ModuleID, ScenarioID: integer; const ShowMode: integer; Presolve: boolean = true; HSD: boolean = false);
    function DebugNEMO(const Solver, ModuleID, ScenarioID: integer; TheFilename: string; var ErrMess: string; var ShowDebugTxt: boolean): boolean;
    Procedure CalcOptimization(const ModuleID, ScenarioID, LPLoop: integer);
    function TechFromName(TechName: string): TechRecordType;
    procedure ReadNEMOResults(const Solver, ModuleID, ScenarioID, LPLoop: integer; var ErrMess: string);
    procedure InitTSGroupArray;
    // procedure InitOutputMapGrid;
    // function SaveMapGrids(const RegionID, ScenarioID, YearID: integer; const GridExtension: string): boolean;
    function LoadInputMapGrids(const GridExtension: string): boolean;
    function CheckSignature(const filename: string; WantedPublisher: string; var FoundPublisher: string; var ErrorCode: integer; var ErrorMsg: string): boolean;
    function CheckModelSolver(const ModuleID, ScenarioID: integer; var Model, Solver: integer): boolean;
    function GetOptimizedDemandBranches(const OptOneModule: boolean; const ScenarioID: integer; const GetUsefulBranches: boolean): TIntegerArray;
    function GetLEAPBookmark(const BMNumber: integer; var BranchID, VariableID, ScenarioID, RegionID: integer): boolean;
    function GetLEAPBookmarkByBranchID(BranchID: integer): integer;
    procedure InitLEAPBookmarks;
    function CheckAllRegionsSameasFirst(const BranchID, VariableID, ScenarioID: integer; var ErrMess: string): integer;
    procedure AddNametoSet(const TheTableName: string; VarID: integer; TheVal: string; IsName: boolean = true);
    procedure AddNametoSet2(TheDataSet: TDataSet; const IDField, ValField: string; const IsName: boolean = true);

  protected // not private: DMGUI holds methods of this class that use these
    function GetCostUnitString(BranchID: integer): string;
    function TestUV(BranchID, ParentID, VariableID, ScenarioID: integer): boolean;
    // procedure DoBatchTranslate(const ARequest: TTMSFNCCloudTranslationRequest; const ARequestResult: TTMSFNCCloudBaseRequestResult);
    procedure CheckTransmission(const ScenarioID: integer);
    function CheckFromToRegionsforTransmission(var SourceBranchID, SourceLineID, ErrBranchID, ErrLineID: integer): boolean;
    function HasStockMethodbelow(const BranchID: integer): boolean;

    { Private declarations }
  public
    { Public declarations }

    BatchTranslateArray: array of BatchTranslateRecord;
    TranslateBatch: array of TTranslateBatch;
    AutoEnglishSetID: integer; // > 0 while LEAP's own English translation (StartAutoEnglishTranslation) is running
    LangDetector: TTMSFNCCloudTranslation; // asks Google which language a name set is in
    NumTranslateBatches: integer;
    TranslationMessages: TStringList;
    WebDownloadAborted: integer;

    QueryUpdates: boolean;
    GridGraphVariable, TotTranslateTime, OverallTranslateStatus: integer;
    AxisName: string;
    CurrentGraph: TChart;
    CurrentGraphMinValue: double;
    PaletteList, AreaList, FuelList, BiomassList, ciParamsList, TimeSliceList, YearlyShapeList, ScenarioList, CSEScenarioList, ScenarioListNoCA, YearsList, CAYearsList, SolversList, UsedScenarioList, EffectAbbrevList, EffectList, EffectNameAbbrevList, MVEUnitList, EnergyUnitList, UnitList,
      RegionList, UsedRegionList, UsedFuelList, UsedEffectList, RegionFunctionList, YearModeList, EmissionMappingList, ModuleList, RegionModeList, LandTypeList, CostDimList, ModCostBalList, AccessibilityList, PrimarySupplyList, ModBalList, TagList, OutputCategoriesList,
      CapacityCategoriesList, InputCategoriesList, ImportCategoriesList, ExportCategoriesList, ForExCategoriesList, DiseaseList, DiseaseStatList, PollutionStatList, BillingList, BooleanList, HourList, DayList, SeasonList: TStringList;
    TagGroupList: array [0 .. MaxTagGroups - 1] of TStringList;
    BalCatList: array [0 .. NumFuelGroupings - 1] of TStringList;

    procedure CheckTransformationHides(const ScenarioID: integer);
  end;

{$I LEAP2000.INC}

  // PR-5.8b: The following NEMO-related declarations were promoted from the
  // implementation section so the extracted CalcOptimizationNEMO.pas unit can
  // reach them without going through Tdatamodule1 methods. They are not part
  // of LEAP's public API and should be treated as an implementation detail of
  // the NEMO surface.
Type
  TSetItemRecord = Record
    Name, LongName: string;
    ID, LEAPFuelID: integer;
    Tag, Tag2, Tag3: integer;
    TimeSliced: integer; // used to indicate if fuelis timesliced 0 = false, 1 = true
  end;

  TSetItemsArray = array of TSetItemRecord;

  TSetRecord = Record
    Items: TSetItemsArray;
    Name, SetStr, Description: string;
  end;

  SetArrayType = array [1 .. 22] of TSetRecord;

var
  SetArray: SetArrayType;
  gFuelDeleteWasUsed: boolean = false; // #110 r3: set by FuelTableBeforeDelete, read by FuelTableAfterDelete

function GetOrdFromSetItems(const ID: integer; const SetRec: TSetRecord): integer;
function GetSetItemByID(const SetID, ItemID: integer; var ItemIndex: integer): TSetItemRecord;

var
  datamodule1: Tdatamodule1;
  DownloadProgDialog: TL2KProgressDialog;
  DownloadZipSize: integer;

// Set by DMGUI when the LEAP program starts; nil in LEAPCalc. See the routines that call them.
var
  LPErrorScreen: procedure(E: ELEAPError; IsBuilder: boolean) = nil;
  TranslateTimerScreen: procedure(Sender: TObject) = nil;
  DataModuleCreateScreen: procedure(DMod: Tdatamodule1) = nil;

implementation

uses
  {$IFDEF LEAPGUI}LEAPUtilGUI, {$ENDIF}StochasticStats, // ResultStatisticName: the ##Statistics dimension table. CGH 2026-10-25
  // --- Shared (IDE + LEAPCalc) ---
  System.JSON,
  DictionaryModule, ExpressionUnit, Results, CalcResults, TranCalc,
  LEAPSignature, GeneralDef, ScenarioExprCache, CalcDataAccess, CalcDiagnostics, CalcOptimizationNEMO,
  CalcSparseBin, // cSparseBinMagic/Version -- bin-header probe in SetCalculatedFlags
  System.IOUtils
  // --- IDE-only (LEAPGUI); omitted from LEAPCalc link ---
{$IFDEF LEAPGUI}
  , DMGUI // the parts of this unit that only the LEAP program uses
  , DictionaryModuleGUI
  , ResultsGUI
    , MainForm, ScriptManager, GridForm, FuelsDBForm, ResultsForm,
  SimpleListForm, GeneralDiagForm, IsOnlineUnit,
  OptimizationMonitorForm // reveal the failing scenario's pane before the error dialog
{$ENDIF};

{$R *.DFM}

// -------------------------------------------------------------------------------------------------
//  Loads the area's time-slice groupings (seasons, day types, hours and the like) into memory.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.InitTSGroupArray;

var
  TSGroupTable: TnxTable;
  theName: string;
  ID, Level, Count, MaxID: integer;

begin
  SetLength(TSGroupArray, 0);
  SetLength(TSGroupArray, 3, 0);
  SetLength(TSGroupArrayIndex, 0);
  SetLength(TSGroupArrayIndex, 3, 0);
  TSGroupTable := TnxTable.create(nil);
  try
    for Level := 1 to 3 do
      begin
        with TSGroupTable do
          begin
            MaxID := 0;
            if TSGroupDictionary[Level - 1] <> nil then
              TSGroupDictionary[Level - 1].free;
            TSGroupDictionary[Level - 1] := TListDictionary.create;
            database := datamodule1.nxDatabase;
            TableName := Format('TSGroups%d', [Level]);
            IndexName := 'OrdIDX';
            Open;
            First;
            Count := 0;
            while not eof do
              begin
                Inc(Count);
                SetLength(TSGroupArray[Level - 1], Count);
                TSGroupArray[Level - 1, Count - 1].index := Count - 1;
                ID := FieldByName('ID').AsInteger;
                if ID > MaxID then
                  MaxID := ID;
                theName := trim(FieldByName(NameString).AsString);
                if ID >= Length(TSGroupArrayIndex[Level - 1]) then
                  SetLength(TSGroupArrayIndex[Level - 1], ID + 10);
                TSGroupArray[Level - 1, Count - 1].ID := ID;
                TSGroupArray[Level - 1, Count - 1].Name := theName;
                TSGroupArray[Level - 1, Count - 1].Hours := FieldByName('Hours').AsFloat;
                TSGroupArray[Level - 1, Count - 1].Multiplier := FieldByName('NEMOMultiplier').AsFloat;
                TSGroupDictionary[Level - 1].Add(Lowercase(theName), Count - 1);
                TSGroupArrayIndex[Level - 1, ID] := Count - 1;
                Next;
              end;
            SetLength(TSGroupArrayIndex[Level - 1], MaxID + 1);
            Close;
          end;
      end;
  finally
    TSGroupTable.free;
  end;
end;


// -------------------------------------------------------------------------------------------------
//  Passes the call to RunOptimization in CalcOptimizationNEMO, where the code now lives.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.RunOptimization(const Solver, ModuleID, ScenarioID: integer; const ShowMode: integer; Presolve: boolean = true; HSD: boolean = false);
begin
  // PR-5.8b: body moved to CalcOptimizationNEMO.pas.
  CalcOptimizationNEMO.RunOptimization(Solver, ModuleID, ScenarioID, ShowMode, Presolve, HSD);
end;

// -------------------------------------------------------------------------------------------------
//  Passes the call to DebugNEMO in CalcOptimizationNEMO, where the code now lives.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.DebugNEMO(const Solver, ModuleID, ScenarioID: integer; TheFilename: string; var ErrMess: string; var ShowDebugTxt: boolean): boolean;
begin
  // PR-5.8b: body moved to CalcOptimizationNEMO.pas.
  result := CalcOptimizationNEMO.DebugNEMO(Solver, ModuleID, ScenarioID, TheFilename, ErrMess, ShowDebugTxt);
end;

// -------------------------------------------------------------------------------------------------
//  Checks that a variable at a branch has the same value in every calculated region as in the first
//  region, and returns the first region where it differs (-1 if none does).
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.CheckAllRegionsSameasFirst(const BranchID, VariableID, ScenarioID: integer; var ErrMess: string): integer;

var
  Yr, r: integer;
  FRResult, RResult: double;

begin
  result := -1; // OK
  if gl.NumCalcScenarios = 1 then
    Exit
  else if not FastIsBranchVisible(BranchID, FirstRegionID) then
    Exit
  else
    begin
      if IsCA(ScenarioID) then
        Yr := gl.BaseYear
      else
        Yr := gl.FirstScenarioYear;
      FRResult := GetResult(BranchID, VariableID, FirstRegionID, ScenarioID, Yr);
      for r := 0 to High(RegionArray) do
        if RegionArray[r].IncludeInResults and (RegionArray[r].ID <> FirstRegionID) then
          begin
            if FastIsBranchVisible(BranchID, RegionArray[r].ID) then
              begin
                RResult := GetResult(BranchID, VariableID, FirstRegionID, ScenarioID, Yr);
                if RResult <> FRResult then
                  begin
                    result := RegionArray[r].ID;
                    ErrMess := Format(_('Variable "%s" must have the same value across all calculated regions.'), [GetVariableName(VariableID)]);
                    Exit;
                  end;
              end;
          end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Passes the call to CheckModelSolver in CalcOptimizationNEMO, where the code now lives.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.CheckModelSolver(const ModuleID, ScenarioID: integer; var Model, Solver: integer): boolean;
begin
  // PR-5.8b: body moved to CalcOptimizationNEMO.pas.
  result := CalcOptimizationNEMO.CheckModelSolver(ModuleID, ScenarioID, Model, Solver);
end;

// -------------------------------------------------------------------------------------------------
//  Passes the call to CalcOptimization in CalcOptimizationNEMO, where the code now lives.
// -------------------------------------------------------------------------------------------------
Procedure Tdatamodule1.CalcOptimization(const ModuleID, ScenarioID, LPLoop: integer); // ModuleID = -1 if energy system opt
begin
  // PR-5.8b: body moved to CalcOptimizationNEMO.pas.
  CalcOptimizationNEMO.CalcOptimization(ModuleID, ScenarioID, LPLoop);
end;

// -------------------------------------------------------------------------------------------------
//  Passes the call to CheckTransmission in CalcOptimizationNEMO, where the code now lives.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.CheckTransmission(const ScenarioID: integer);
begin
  // PR-5.8b: body moved to CalcOptimizationNEMO.pas.
  CalcOptimizationNEMO.CheckTransmission(ScenarioID);
end;

// -------------------------------------------------------------------------------------------------
//  Returns the position of an item in a set of items, from its ID (-1 if it is not there).
// -------------------------------------------------------------------------------------------------
function GetOrdFromSetItems(const ID: integer; const SetRec: TSetRecord): integer;

var
  i: integer;

begin
  for i := 0 to High(SetRec.Items) do
    if (ID = SetRec.Items[i].ID) then
      begin
        result := i;
        Exit;
      end;
  result := -1;
end;


// -------------------------------------------------------------------------------------------------
//  Returns one item of a set, and its position, from the IDs of the set and the item.
// -------------------------------------------------------------------------------------------------
function GetSetItemByID(const SetID, ItemID: integer; var ItemIndex: integer): TSetItemRecord;

var
  i: integer;

begin
  Assert(Between(SetID, 1, 22), Format('SetID Out of Range (%d) in GetSetItemByID', [SetID]));
  for i := 0 to High(SetArray[SetID].Items) do
    if SetArray[SetID].Items[i].ID = ItemID then
      begin
        ItemIndex := i;
        result := SetArray[SetID].Items[i];
        Exit;
      end;
  ItemIndex := -1;
  result.ID := -1;
  result.Name := '';
end;

// -------------------------------------------------------------------------------------------------
//  Passes the call to ReadNEMOResults in CalcOptimizationNEMO, where the code now lives.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.ReadNEMOResults(const Solver, ModuleID, ScenarioID, LPLoop: integer; var ErrMess: string);
begin
  // PR-5.8b: body moved to CalcOptimizationNEMO.pas.
  CalcOptimizationNEMO.ReadNEMOResults(Solver, ModuleID, ScenarioID, LPLoop, ErrMess);
end;

// WriteResult(TranModuleID, RegionRecord.ID, ScenarioID, LastYear, TransmissionAnnualEnergyFlowID, LEAPFuelID, -1, AnnValkWHr * EnergyConvFactor);
// -------------------------------------------------------------------------------------------------
//  Takes apart the name of a technology in NEMO's results to find the LEAP branch it stands for and
//  what kind of technology it is.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.TechFromName(TechName: string): TechRecordType;

var
  SPPos: integer;
  PlainName: string;

begin
  result.ID := -1;
  result.TechType := -1;
  // Must be initialised. A record function result is a hidden var parameter, so `result` IS the
  // caller's variable - and every caller reuses one variable across a whole read-back loop. This is
  // only assigned below when the name carries a 'D' or 'I' suffix, so a technology without one used
  // to inherit the previous row's classification. With vproductionbytechnologyannual ordered by
  // r, f, t, y that leaked across fuels and years: wind, solar, hydro and nuclear were reported as
  // IMPORTS in some years, electricity and hydrogen in all of them. Domestic production is the safe
  // default - the callers test for OptStImports and treat everything else as produced here.
  // CGH 2026-08-27
  result.IsImportVal := OptStDomesticProdn;
  TechName := trim(UpperCase(TechName));
  result.Name := TechName;
  if Sametext(TechName, 'UNSERVED') then
    result.TechType := ttUnserved
  else
    begin
      SPPos := Pos(' ', TechName);
      if SPPos <> 0 then
        PlainName := trim(Copy(TechName, 2, SPPos - 1))
      else
        PlainName := trim(Copy(TechName, 2, MaxExpressionLength));
      if Copy(PlainName, Length(PlainName), 1) = 'D' then
        begin
          result.IsImportVal := OptStDomesticProdn;
          PlainName := trim(Copy(PlainName, 1, Length(PlainName) - 1));
        end
      else if Copy(PlainName, Length(PlainName), 1) = 'I' then
        begin
          result.IsImportVal := OptStImports;
          PlainName := trim(Copy(PlainName, 1, Length(PlainName) - 1));
        end;
      result.ID := SafeStrToInt(PlainName);
      if Copy(TechName, 1, 1) = 'P' then
        begin
          if GetBranch(result.ID).IsStorageProcess then
            result.TechType := ttStorage
          else
            result.TechType := ttProc;
        end
      else if (Copy(TechName, 1, 1) = 'D') then
        result.TechType := ttDemand
      else if (Copy(TechName, 1, 1) = 'S') or (Copy(TechName, 1, 1) = 'F') then
        result.TechType := ttFuel
      else if (Copy(TechName, 1, 1) = 'L') then
        result.TechType := ttTimeSlice
      else if (Copy(TechName, 1, 1) = 'T') then
        result.TechType := ttTransmissionLine
      else if (Copy(TechName, 1, 1) = 'N') then
        result.TechType := ttTransmissionNode
      else if Copy(TechName, 1, 1) = 'R' then
        result.TechType := ttRegion;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Lists the demand branches whose devices are optimized in a scenario.
// -------------------------------------------------------------------------------------------------
Function Tdatamodule1.GetOptimizedDemandBranches(const OptOneModule: boolean; const ScenarioID: integer; const GetUsefulBranches: boolean): TIntegerArray;

var
  Query: TnxQuery;
  CatID, BID: integer;
  DMDOptimized: boolean;
  BranchRec: TBranchData;

begin
  SetLength(result, 0);
  if (not OptOneModule) and GetAllTransformationOptimized(ScenarioID) then
    begin
      Query := TnxQuery.create(nil);
      try
        with Query do
          begin
            database := datamodule1.nxDatabase;
            SQL.Clear;
            SQL.Add(Format('SELECT BranchID from MasterStructure WHERE (BranchType=%d)', [BTypeDemandCategory])); // get all the demand cat branches
            Open;
            while not eof do
              begin
                CatID := FieldByName('BranchID').AsInteger;
                if BranchExists(CatID) then // just in case something in the database was orphaned
                  begin
                    BranchRec := GetBranch(CatID);
                    // Only the categories whose Optimize Devices says Yes in this scenario: the list used to be
                    // every category flagged "can be optimized", leaving the per-category test to NEMO's callers.
                    DMDOptimized := GetIsDemandBranchOptimized(CatID, ScenarioID, FirstRegionID);
                    if DMDOptimized then
                      begin
                        IF GetUsefulBranches then
                          AddToIntegerArray(result, CatID, 0, false)
                        else
                          begin
                            for BID in BranchRec.ChildID do
                              AddToIntegerArray(result, BID, 0, false);
                          end;
                      end;
                  end;
                Next;
              end;
            Close;
          end;
      finally
        Query.free;
      end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  For a scenario that optimizes the whole energy system, warns where a module or process is
//  visible in some regions and hidden in others, which can cause the optimization to fail.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.CheckTransformationHides(const ScenarioID: integer);

// Only for  ESO method (make sure modules visibility same if simple modules)

var
  r, m, p, RegionID, ProcessID, ModuleID, ErrBranchID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID: integer;
  FirstOne, IsVis, FirstIsVis, IsSimple, HasCapacity: boolean;
  ModuleIDArray, PArray: TIntegerArray;

begin
  ModuleIDArray := GetChildIDArray(TransformationBranchID);
  for m := 0 to High(ModuleIDArray) do
    begin
      ModuleID := ModuleIDArray[m];
      if BranchExists(ModuleID) then
        begin
          GetProcessOutputCategoryID(ModuleID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID);
          HasCapacity := GetBranch(ModuleID).CapacityData;
          IsSimple := GetBranch(ModuleID).LSimple;
          FirstOne := true;
          for r := 0 to High(RegionArray) do
            if RegionArray[r].IncludeInResults then
              begin
                RegionID := RegionArray[r].ID;
                IsVis := FastIsBranchVisible(ModuleID, RegionID);
                if FirstOne then
                  begin
                    FirstIsVis := IsVis;
                    FirstOne := false;
                  end
                else
                  begin
                    if IsVis <> FirstIsVis then
                      begin
                        ErrBranchID := iif(IsVis, ModuleID, TransformationBranchID);
                        if IsSimple or (not HasCapacity) then
                          RaiseLPError(ErrBranchID, RegionID, ScenarioID, gl.FirstScenarioYear, 0, 0, Format(_('The visibility of module "%s" differs across regions.'), [GetBranchName(ModuleID)]),
                            _('For full energy system optimization-based scenarios, modules with no capacity data must have the same visibility across all regions.'), false, false)
                        else
                          AddDiagnosticMessage(ErrBranchID, -1, RegionID, ScenarioID, gl.FirstScenarioYear, mtWarning, Format(_('The visibility of module "%s" differs across regions.'), [GetBranchName(ModuleID)]) + crlf +
                            _('This may cause problems in full energy system optimization calculations.'));
                        break; // just show error for one region
                      end;
                  end;
              end;
          // for now only check processes in simple modules
          if IsSimple or (not HasCapacity) then
            begin
              SetLength(PArray, 0);
              PArray := GetChildIDArray(ProcessCategoryID);
              for p := 0 to High(PArray) do
                begin
                  ProcessID := PArray[p];
                  FirstOne := true;
                  for r := 0 to High(RegionArray) do
                    if RegionArray[r].IncludeInResults then
                      begin
                        RegionID := RegionArray[r].ID;
                        IsVis := FastIsBranchVisible(ProcessID, RegionID) and FastIsBranchVisible(ModuleID, RegionID);
                        if FirstOne then
                          begin
                            FirstIsVis := IsVis;
                            FirstOne := false;
                          end
                        else
                          begin
                            if IsVis <> FirstIsVis then
                              begin
                                ErrBranchID := iif(IsVis, ProcessID, ModuleID);
                                AddDiagnosticMessage(ErrBranchID, -1, RegionID, ScenarioID, gl.FirstScenarioYear, mtWarning, Format(_('The visibility of process "%s" in module "%s" differs across regions.'), [GetBranchName(ProcessID), GetBranchName(ModuleID)]) + crlf +
                                  _('This may cause problems in full energy system optimization calculations.'));
                                break;
                              end;
                          end;
                      end;
                end;
            end;
        end;
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Passes the call to WriteOptimizationData in CalcOptimizationNEMO, where the code now lives.
// -------------------------------------------------------------------------------------------------
Procedure Tdatamodule1.WriteOptimizationData(const Model, Solver, ScenarioID: integer; const OneModule: boolean; const TargetModuleID: integer);
begin
  // PR-5.8b: body moved to CalcOptimizationNEMO.pas.
  CalcOptimizationNEMO.WriteOptimizationData(Model, Solver, ScenarioID, OneModule, TargetModuleID);
end;


// -------------------------------------------------------------------------------------------------
//  After a user variable is saved, marks the results as out of date unless only its name or notes
//  changed.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.UserVarDataAfterPost(DataSet: TDataSet);
begin
  // #110: renaming a user variable or editing its notes (the Description field) is cosmetic - no recalc.
  // Substantive user-variable fields (default CA/scenario expressions, scale, min/max, etc.) are not in
  // the cosmetic set, so they still recalc. Covers both the UI editor and the automation API, which both
  // post through this datamodule1.UserVarData cursor.
  if not gl.CosmeticEditOnly then
    MarkAllChanged('UserVarDataPost');
  gl.CosmeticEditOnly := false;
  datamodule1.AddNametoSet2(DataSet, 'VariableID', 'Name');
end;

// -------------------------------------------------------------------------------------------------
//  Fills the display fields of a user variable's row, such as the name of the branch it applies
//  below and its category.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.UserVarDataCalcFields(DataSet: TDataSet);

var
  TabColorIndex, AvailBranchID, CatID: integer;
  VarCat: TVarCatRecord;

begin
  with DataSet do
    begin
      if BranchesCached and gl.AvailUVBranchIDActive then
        begin
          if FieldByName('AvailOnorBelowBranchID').IsNull then
            FieldByName('AvailBranch').AsString := ''
          else
            begin
              AvailBranchID := FieldByName('AvailOnorBelowBranchID').AsInteger;
              if BranchExists(AvailBranchID) then
                FieldByName('AvailBranch').AsString := GetTruncBranchName(AvailBranchID)
              else
                FieldByName('AvailBranch').AsString := Format(_('Err: Missing Branch (ID=%d)'), [AvailBranchID])
            end;
        end;
      CatID := FieldByName('CategoryID').AsInteger;
      VarCat := GetVarCat(CatID);
      TabColorIndex := VarCat.TabColorIndex;
      FieldByName('CatColor').AsInteger := TabColorIndex;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Refuses a blank default expression for a user variable.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.UserVarDataDefaultExpressionValidate(Sender: TField);

var
  E: MinorException;

begin
  try
    with UserVarData do
      begin
        if State in [dsedit, dsInsert] then
          begin
            if (trim(FieldByName('DefaultExpression').AsString) = '') then
              begin
                E := MinorException.create(_('Default expression cannot be blank.'));
                raise E;
              end;
          end;
      end;
  Except
    On E: MinorException do
      begin
        MessageDlg(E.Message, mtError, [mbok], 0, mbok, 'Data Validation Error');
        SysUtils.Abort;
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Finds the Resources branch that is for a given fuel.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.GetRscBranchIDFromFuelID(const SearchFuelID: integer): integer;

var
  CatID, r, b, BranchID, FuelID: integer;

begin
  if not BranchesCached then
    InitBranches;
  result := 0;
  for r := 0 to High(GetBranch(ResourceBranchID).ChildID) do
    begin
      CatID := GetBranch(ResourceBranchID).ChildID[r];
      for b := 0 to High(GetBranch(CatID).ChildID) do
        begin
          BranchID := GetBranch(CatID).ChildID[b];
          FuelID := StaticGetExpressionI(BranchID, ResourceDataFuelID);
          if FuelID = SearchFuelID then
            begin
              result := BranchID;
              Exit;
            end;
        end;
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Lets every table of the data module update the screen again, after DisableAll.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.EnableAll;

var
  i: integer;
begin
  for i := 0 to ComponentCount - 1 do
    if (Components[i] is TnxTable) then
      TnxTable(Components[i]).EnableControls;
end;

// -------------------------------------------------------------------------------------------------
//  Fills the display fields of a diagnostic message's row: the names of its branch, region and
//  scenario.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.DiagnosticTableCalcFields(DataSet: TDataSet);

var
  MType, BType, BranchID, RID, SID: integer;

begin
  with DataSet do
    begin
      if BranchesCached then
        begin
          InitBranches;
          BranchID := FieldByName('BranchID').AsInteger;
          if BranchExists(BranchID) then
            begin
              RID := GetRegion(FieldByName('RegionID').AsInteger).ID;
              SID := GetScenario(FieldByName('ScenarioID').AsInteger).ID;
              BType := GetBranch(BranchID).BranchType;
              if (BType = BTypeModule) or IsTopLevelBranch(BranchID) then
                FieldByName('BranchName').AsString := GetBranchName(BranchID)
              else
                FieldByName('BranchName').AsString := GetFullBranchName(BranchID, true);
              FieldByName('ScenarioName').AsString := GetScenario(SID).Name;
              if RID = -1 then
                FieldByName('RegionName').AsString := _('All')
              else
                FieldByName('RegionName').AsString := GetRegion(RID).Name;
              MType := FieldByName('MessageType').AsInteger;
              Case MType of
                0:
                  FieldByName('MessageTypeTxt').AsString := _('Warning');
                1:
                  FieldByName('MessageTypeTxt').AsString := _('Error');
                2:
                  FieldByName('MessageTypeTxt').AsString := _('Information');
              end;
            end;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Stops every table of the data module from updating the screen, to speed up long operations.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.DisableAll;

var
  i: integer;
begin
  for i := 0 to ComponentCount - 1 do
    if (Components[i] is TnxTable) then
      TnxTable(Components[i]).DisableControls;
end;

// -------------------------------------------------------------------------------------------------
//  Returns the scale and units of a Transformation variable at a branch, the title for its chart
//  axis, and whether its values can be stacked in a chart.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.TRNGetUnitsandStacking(BranchID, VariableID: integer; var AxName: string; var stackable: boolean; var ScaleID, UnitID, DenomUnitID: integer);

var
  UnitRecord: TUnitRecord;
  ExtraWord: string;
  ModuleID, ParentID, ShapeID, ProfileType, ShapeType: integer;
  LAArray: TIntegerArray;

begin
  with datamodule1 do
    begin
      ModuleID := 0;
      DenomUnitID := 0;
      ParentID := GetParentID(BranchID);
      UnitID := 0;
      ScaleID := 0;
      case GetBranch(BranchID).BranchType of
        BTypeModule:
          ModuleID := BranchID;
        BTypeOutputCategory, BTypeProcessCategory:
          ModuleID := ParentID;
        BTypeOutput, BTypeProcess, BTypeTransmissionLine:
          ModuleID := GetBranch(BranchID).GrandParentID;
      end;
      case VariableID of
        FeedstockShareID, OutputShareID, ProcessShareID, LandAreaShareID, RegionalImportFractionID, ProcessMinChargeID, ProcessStartingChargeID:
          begin
            UnitID := ShareUnit;
            ScaleID := -2;
            AxName := '%';
            stackable := true;
          end;
        ProcessDispatchRuleID, OutputShortfallRuleID, OutputSurplusRuleID, OutputUsageRuleID, OutputIsPriorityID, OutputHasRegionalImportsID:
          begin
            UnitID := NoUnit;
            ScaleID := 0;
            AxName := '';
            stackable := false;
          end;
        LShpSystemYearlyShapeID:
          begin
            UnitID := PercentUnit;
            ScaleID := 0;
            ShapeID := GetShapeFromExpression(BranchID, VariableID, FirstRegionID, CurrentAccountsID, ShapeType);
            if (ShapeID = YearlyShapeFlat) or (ShapeID = YearlyShapeEqualEnergy) or (ShapeID = YearlyShapeNone) or (ShapeID = YearlyShapeFromDemand) then
              ProfileType := ptEnergyLoadShape
            else if (ShapeID = YearlyShapeDefault) then
              begin
                if Length(YearlyShapeArray) > 0 then
                  ProfileType := YearlyShapeArray[0].ProfileType
                else
                  ProfileType := ptEnergyLoadShape;
              end
            else
              ProfileType := GetYearlyShape(ShapeID).ProfileType;
            AxName := GetProfileTypeTxt(ProfileType);
            stackable := false;
          end;
        RscAccessFractionID, LShpPeakLoadRatioID, LShpRenewableTargetID, ProcessRPSQualifiedID, ProcessLossesID, ProcessEfficiencyID, ProcessCoProductEfficiencyID, ProcessCapacityCreditID, ProcessCapForExID, ProcessVarOMForExID, ProcessFixOMForExID, ModuleCostForExID,
          ProcessInterestRateID, ProcessMaxAvailabilityID, ProcessMinUtilizationID, LShpPlanningReserveMarginID, LCClearStocksID, RscLTPercentHarvestedID, TransmissionLineInterestRateID, TransmissionMaxAvailabilityID:
          begin
            UnitID := PercentUnit;
            ScaleID := 0;
            AxName := '%';
            stackable := false;
          end;
        EnergySystemOptimizationID, RegionalTradeAllowedID, ModuleOptimizationID, RscLTManagementPracticeID, LandAreaByRegionMethodID, ModuleUseAdditionSizeMIPID, GeographyID, FuelSourceID:
          begin
            UnitID := NoUnit;
            ScaleID := 0;
            AxName := _('');
            stackable := false;
          end;
        ProcessFirstSimYearID, TransmissionLineConstrucYearID:
          begin
            UnitID := YearsUnit;
            ScaleID := 0;
            AxName := _('Year');
            stackable := false;
          end;
        ProcessLifetimeID, TransmissionLineLifetimeID:
          begin
            UnitID := YearsUnit;
            ScaleID := 0;
            AxName := _('Years');
            stackable := false;
          end;
        ProcessMeritOrderID, RscLTCuttingOrderID:
          begin
            UnitID := OrderUnit;
            ScaleID := 0;
            AxName := _('Order');
            stackable := false;
          end;
        ProcessFullLoadHoursID:
          begin
            UnitID := HoursUnit;
            ScaleID := 0;
            AxName := _('Hours');
            stackable := false;
          end;
        ProcessAnnualStorageCarryoverID, ProcessSeasonalStorageCarryOverID, ProcessHourlyStorageCarryoverID, ProcessIsDispatchableID:
          begin
            UnitID := YesNoUnit;
            ScaleID := 0;
            AxName := _('Yes/No');
            stackable := false;
          end;
        TransmissionCapitalCostPerCapacityID, TransmissionCapitalCostID, TransmissionCapitalCostPerDistanceID: // capital costs
          begin
            stackable := false;
            ScaleID := StaticGetExpressionI(ModuleID, TransmissionCapCostScale);
            UnitID := StaticGetExpressionI(ModuleID, TransmissionCostUnitID);
            UnitRecord := GetUnit(UnitID);
            AxName := DataScaleName(ScaleID, false);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            if VariableID = TransmissionCapitalCostPerDistanceID then // $/km
              DenomUnitID := StaticGetExpressionI(ModuleID, TransmissionDistanceUnitID)
            else if VariableID = TransmissionCapitalCostPerCapacityID then // $/mw
              DenomUnitID := StaticGetExpressionI(ModuleID, TransmissionPowerUnitID)
            else
              DenomUnitID := -1;
            if DenomUnitID <> -1 then
              begin
                UnitRecord := GetUnit(DenomUnitID);
                AxName := trim(AxName + '/' + UnitRecord.Abbrev);
              end
            else
              stackable := true;
          end;
        TransmissionFixedOMCostID, TransmissionFixedOMCostPerDistanceID, TransmissionFixedOMCostPerCapacityID: // foxed OM costs
          begin
            stackable := false;
            ScaleID := GetBranch(ModuleID).FixOMCostScale; // StaticGetExpressionI(ModuleID, TransmissionFixedOMCostScale);
            UnitID := GetBranch(ModuleID).FixOMCostUnit; // StaticGetExpressionI(ModuleID, TransmissionCostUnitID);
            UnitRecord := GetUnit(UnitID);
            AxName := DataScaleName(ScaleID, false);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            if VariableID = TransmissionFixedOMCostPerDistanceID then // $/km
              DenomUnitID := StaticGetExpressionI(ModuleID, TransmissionDistanceUnitID)
            else if VariableID = TransmissionFixedOMCostPerCapacityID then // $/mw
              DenomUnitID := StaticGetExpressionI(ModuleID, TransmissionPowerUnitID)
            else
              DenomUnitID := -1;
            if DenomUnitID <> -1 then
              begin
                UnitRecord := GetUnit(DenomUnitID);
                AxName := trim(AxName + '/' + UnitRecord.Abbrev);
              end
            else
              stackable := true;
          end;
        TransmissionVariableOMCostID, TransmissionVariableOMCostPerDistanceID, TransmissionVariableOMCostPerCapacityID: // foxed OM costs
          begin
            stackable := false;
            ScaleID := StaticGetExpressionI(ModuleID, TransmissionVarOMCostScale);
            UnitID := StaticGetExpressionI(ModuleID, TransmissionCostUnitID);
            UnitRecord := GetUnit(UnitID);
            AxName := DataScaleName(ScaleID, false);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            if VariableID = TransmissionVariableOMCostPerDistanceID then // $/km
              DenomUnitID := StaticGetExpressionI(ModuleID, TransmissionDistanceUnitID)
            else if VariableID = TransmissionVariableOMCostPerCapacityID then // $/mw
              DenomUnitID := StaticGetExpressionI(ModuleID, TransmissionPowerUnitID)
            else
              DenomUnitID := -1;
            if DenomUnitID <> -1 then
              begin
                UnitRecord := GetUnit(DenomUnitID);
                AxName := trim(AxName + '/' + UnitRecord.Abbrev);
              end
            else
              stackable := true;
          end;
        ProcessMinimumProductionShareID, ProcessMaximumProductionShareID:
          begin
            stackable := false;
            UnitID := PercentUnit;
            ScaleID := 0;
            AxName := '%';
          end;
        TransmissionLossesID, TransmissionLossesPerDistanceID, TransmissionEfficiencyID: // losses or efficiency
          begin
            stackable := false;
            UnitID := PercentUnit;
            ScaleID := 0;
            AxName := '%';
            if VariableID = TransmissionLossesPerDistanceID then // $/km
              DenomUnitID := StaticGetExpressionI(ModuleID, TransmissionDistanceUnitID)
            else
              DenomUnitID := -1;
            if DenomUnitID <> -1 then
              begin
                UnitRecord := GetUnit(DenomUnitID);
                AxName := trim(AxName + '/' + UnitRecord.Abbrev);
              end;
          end;
        TransmissionCapacityID, TransmissionMinCapAddedID, TransmissionMaxCapAddedID:
          begin
            ScaleID := StaticGetExpressionI(ModuleID, TransmissionCapScale);
            UnitID := StaticGetExpressionI(ModuleID, TransmissionPowerUnitID);
            UnitRecord := GetUnit(UnitID);
            AxName := DataScaleName(ScaleID, false);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
          end;

        ProcessMaxAdditionID, ProcessAdditionSizeID, ProcessMinAdditionID, ProcessExogCapacityID, ProcessMaxBuildSizeID, ProcessEndogCapacityID, ProcessMaxCapacityID, ProcessMinCapacityID, ProcessOptimizedNewCapacityID: // mDataPeakDemandID,
          begin
            ScaleID := GetBranch(ModuleID).CapacityScale; // StaticGetExpressionI(ModuleID, mDataCapacityScale);
            UnitID := GetBranch(ModuleID).CapacityUnit; // StaticGetExpressionI(ModuleID, mDataCapacityUnit);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            stackable := true;
          end;
        RscLTYieldID:
          begin
            ScaleID := StaticGetExpressionI(ParentID, UnitYieldScaleID);
            UnitID := StaticGetExpressionI(ParentID, UnitYieldUnitID);
            UnitRecord := GetUnit(UnitID);
            AxName := DataScaleName(ScaleID, false);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            DenomUnitID := StaticGetExpressionI(ParentID, RscLTAreaID);
            UnitRecord := GetUnit(DenomUnitID);
            AxName := trim(AxName + '/' + UnitRecord.Abbrev);
            stackable := false;
          end;

        RscLTAnnualIncrementID, RscLTAccesibleStockID, RscLTInaccesibleStockID, RscLTMaxStockID, RscLTMinStockID, RscLTBaseYearWoodlotStockID:
          begin
            ScaleID := StaticGetExpressionI(ParentID, RscLTStockScaleID);
            UnitID := StaticGetExpressionI(ParentID, RscLTStockUnitID);
            UnitRecord := GetUnit(UnitID);
            AxName := DataScaleName(ScaleID, false);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            DenomUnitID := StaticGetExpressionI(ParentID, RscLTAreaID);
            UnitRecord := GetUnit(DenomUnitID);
            AxName := trim(AxName + '/' + UnitRecord.Abbrev);
            stackable := false;
          end;
        RegionLandAreaID, LandTypeLandAreaID:
          begin
            LAArray := GetChildIDArray(LandAreasBranchID);
            Assert(Length(LAArray) = 2, Format('Incorrect number of branches (%d) below land areas branch in TRNGetUnitsandStacking', [Length(LAArray)]));
            ScaleID := StaticGetExpressionI(LAArray[0], LandAreaScaleID);
            UnitID := StaticGetExpressionI(LAArray[0], LandAreaUnitID);
            UnitRecord := GetUnit(UnitID);
            AxName := DataScaleName(ScaleID, false);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            stackable := true;
          end;
        LCConvertedAreaID:
          begin
            LAArray := GetChildIDArray(LandAreasBranchID);
            Assert(Length(LAArray) = 2, Format('Incorrect number of branches (%d) below land areas branch in TRNGetUnitsandStacking', [Length(LAArray)]));
            ScaleID := StaticGetExpressionI(LAArray[1], LandAreaScaleID);
            UnitID := StaticGetExpressionI(LAArray[1], LandAreaUnitID);
            UnitRecord := GetUnit(UnitID);
            AxName := DataScaleName(ScaleID, false);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            stackable := true;
          end;
        AuxFuelUseID:
          begin
            ScaleID := GetBranch(BranchID).ScaleID; // StaticGetExpressionI(BranchID, AuxFuelScaleID);
            UnitID := GetBranch(BranchID).UnitID; // StaticGetExpressionI(BranchID, AuxFuelNumUnitID);
            UnitRecord := GetUnit(UnitID);
            AxName := UnitRecord.Abbrev;
            ExtraWord := ifthen(StaticGetExpressionI(BranchID, AuxFuelPerProduced) = 0, _('consumed'), _('produced'));
            DenomUnitID := GetBranch(BranchID).DenomUnitID; // StaticGetExpressionI(BranchID, AuxFuelDenomUnitID);
            UnitRecord := GetUnit(DenomUnitID);
            AxName := trim(AxName + '/' + UnitRecord.Abbrev + _(' of energy ') + ExtraWord);
            stackable := false;
          end;
        ProcessStrandedCostID:
          begin
            ScaleID := StaticGetExpressionI(ModuleID, ProcessStrandedCostScaleID);
            UnitID := StaticGetExpressionI(ModuleID, mDataCapCostUnit);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            stackable := true;
          end;
        ProcessCapitalCostID, ProcessSalvageValueID:
          begin
            ScaleID := GetBranch(ModuleID).CapCostScale; // StaticGetExpressionI(ModuleID, mDataCapCostScale);
            UnitID := GetBranch(ModuleID).CapCostUnit; // StaticGetExpressionI(ModuleID, mDataCapCostUnit);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            DenomUnitID := GetBranch(ModuleID).CapacityUnit; // StaticGetExpressionI(ModuleID, mDataCapacityUnit);
            UnitRecord := GetUnit(DenomUnitID);
            AxName := trim(AxName + '/' + UnitRecord.Abbrev);
            stackable := false;
          end;
        ProcessFixedOMCostID:
          begin
            ScaleID := GetBranch(ModuleID).FixOMCostScale; // StaticGetExpressionI(ModuleID, mDataFixOMCostScale);
            UnitID := GetBranch(ModuleID).FixOMCostUnit; // StaticGetExpressionI(ModuleID, mDataFixOMCostUnit);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            DenomUnitID := GetBranch(ModuleID).CapacityUnit; // StaticGetExpressionI(ModuleID, mDataCapacityUnit);
            UnitRecord := GetUnit(DenomUnitID);
            AxName := trim(AxName + '/' + UnitRecord.Abbrev);
            stackable := false;
          end;
        ModuleCostID:
          begin
            ScaleID := StaticGetExpressionI(ModuleID, mDataModCostScale);
            UnitID := StaticGetExpressionI(ModuleID, mDataModCostUnitID);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            stackable := true;
          end;
        ProcessVariableOMCostID:
          begin
            ScaleID := GetBranch(ModuleID).VarOMCostScale; // StaticGetExpressionI(ModuleID, mDataVarOMCostScale);
            UnitID := GetBranch(ModuleID).VarOMCostUnit; // StaticGetExpressionI(ModuleID, mDataVarOMCostUnit);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            DenomUnitID := GetBranch(ModuleID).VarOMCostDenomUnit; // StaticGetExpressionI(ModuleID, mDataVarOMCostDenomUnit);
            UnitRecord := GetUnit(DenomUnitID);
            AxName := trim(AxName + '/' + UnitRecord.Abbrev);
            stackable := false;
          end;
        ProcessHistoricalProductionID:
          begin
            ScaleID := GetBranch(ModuleID).BYOutputScale; // StaticGetExpressionI(ModuleID, ProcessHistoricalProductionScale);
            UnitID := GetBranch(ModuleID).BYOutputUnit; // StaticGetExpressionI(ModuleID, ProcessHistoricalProductionUnitID);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            stackable := true;
          end;
        ProcessMaximumProductionID:
          begin
            ScaleID := StaticGetExpressionI(ModuleID, ProcessMaxProductionScale);
            UnitID := StaticGetExpressionI(ModuleID, ProcessMaxProductionUnitID);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            stackable := true;
          end;
        ProcessMinimumProductionID:
          begin
            ScaleID := StaticGetExpressionI(ModuleID, ProcessMinProductionScale);
            UnitID := StaticGetExpressionI(ModuleID, ProcessMinProductionUnitID);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            stackable := true;
          end;
        OutputImportsID:
          begin
            ScaleID := StaticGetExpressionI(ModuleID, mDataImportsScale);
            UnitID := StaticGetExpressionI(ModuleID, mDataImportsUnit);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            stackable := true;
          end;
        OutputExportsID:
          begin
            ScaleID := StaticGetExpressionI(ModuleID, mDataExportsScale);
            UnitID := StaticGetExpressionI(ModuleID, mDataExportsUnit);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            stackable := true;
          end;
        OutputPriceID:
          begin
            ScaleID := StaticGetExpressionI(ModuleID, OutputPriceScaleID);
            UnitID := StaticGetExpressionI(ModuleID, OutputPriceUnitID);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            DenomUnitID := StaticGetExpressionI(ModuleID, OutputPriceDenomUnitID);
            UnitRecord := GetUnit(DenomUnitID);
            AxName := trim(AxName + '/' + UnitRecord.Abbrev);
            stackable := false;
          end;
        ProcessHeatRateID:
          begin
            ScaleID := StaticGetExpressionI(ModuleID, mDataHeatRateNumScale);
            UnitID := StaticGetExpressionI(ModuleID, mDataHeatRateNumUnit);
            AxName := DataScaleName(ScaleID, false);
            UnitRecord := GetUnit(UnitID);
            AxName := trim(AxName + ' ' + UnitRecord.Abbrev);
            DenomUnitID := StaticGetExpressionI(ModuleID, mDataHeatRateDenomUnit);
            UnitRecord := GetUnit(DenomUnitID);
            AxName := trim(AxName + '/' + UnitRecord.Abbrev);
            stackable := false;
          end;
        NodalDistributonShareID:
          begin
            stackable := true;
            UnitID := PercentUnit;
            ScaleID := 0;
            AxName := '%';
          end;
      else
        begin
          AxName := 'unitless';
          stackable := false;
        end;
      end;
      { case }
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Returns the scale and the numerator and denominator units of the activity level at a demand
//  branch, walking up the tree to find the denominator.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.GetAcUnitIDs(BranchID: integer; var ScaleID, numunitid, DenomUnitID: integer);

var
  ParentID: integer;

begin
  with datamodule1 do
    begin
      ScaleID := GetBranch(BranchID).ScaleID;
      numunitid := GetBranch(BranchID).UnitID;
      if numunitid = NoDataUnit then
        begin
          DenomUnitID := NoDataUnit;
          ScaleID := 0;
          ParentID := GetParentID(BranchID);
          DenomUnitID := GetBranch(ParentID).UnitID;
          while (DenomUnitID = NoDataUnit) or IsPercentUnit(DenomUnitID) or (DenomUnitID = UnitlessUnit) do
            begin
              if (ParentID = DemandBranchID) or (ParentID = AreaBranchID) then
                break;
              ParentID := GetParentID(ParentID);
              if (ParentID = DemandBranchID) or (ParentID = AreaBranchID) then
                DenomUnitID := NoDataUnit
              else
                DenomUnitID := GetBranch(ParentID).UnitID;
            end;
        end
      else
        begin
          // walk up the tree to get denom unit
          ParentID := GetParentID(BranchID);
          DenomUnitID := GetBranch(ParentID).UnitID;
          while (DenomUnitID = NoDataUnit) or IsPercentUnit(DenomUnitID) or (DenomUnitID = UnitlessUnit) do
            begin
              if (ParentID = DemandBranchID) or (ParentID = AreaBranchID) then
                break;
              ParentID := GetParentID(ParentID);
              if (ParentID = DemandBranchID) or (ParentID = AreaBranchID) then
                DenomUnitID := NoDataUnit
              else
                DenomUnitID := GetBranch(ParentID).UnitID;
            end;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Returns the words that describe the activity units at a demand branch, for use in labels such as
//  "per household".
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.GetAcUnitWords(fromvarid, BranchID: integer; var perword, numstring, denomstring, fullstring, perdenomstring: string);

var
  ScaleID, numunitid, DMDMethod, DenomUnitID, DeviceUnitID, ParID: integer;
  TestScaleID, TestNumUnitID, TestDenomUnitID: integer;
  UnitRecord: TUnitRecord;

begin
  with datamodule1 do
    begin
      perword := 'per';
      GetAcUnitIDs(BranchID, ScaleID, numunitid, DenomUnitID);
      DMDMethod := GetBranch(BranchID).DMDMethod;
      if (DMDMethod in [dmStock, dmTransport]) and (fromvarid <> DMDTotalActivityID) and (fromvarid <> DMDActivityLevelID) then
        begin
          UnitRecord := GetUnit(numunitid);
          numstring := UnitRecord.Name;
          DeviceUnitID := StaticGetExpressionI(BranchID, dActivityDataStockUnitID);
          UnitRecord := GetUnit(DeviceUnitID);
          if not(numunitid in [ShareUnit, SaturationUnit, FuelShareUnit, EfficiencyUnit]) then
            numstring := MakePlural(numstring);
          denomstring := UnitRecord.Name;
          fullstring := trim(numstring + ' ' + perword + ' ' + denomstring);
          perdenomstring := perword + ' ' + denomstring;
        end
      else
        begin
          if numunitid = NoDataUnit then
            begin
              numstring := '';
              denomstring := '';
              fullstring := '';
              perdenomstring := '';
              perword := '';
              if DenomUnitID <> 0 then
                begin
                  perword := 'per';
                  UnitRecord := GetUnit(DenomUnitID);
                  if perword = 'of' then
                    denomstring := MakePlural(UnitRecord.Name)
                  else
                    denomstring := MakeSingular(UnitRecord.Name);
                end;
            end
          else
            begin
              if IsPercentUnit(numunitid) then
                perword := 'of';
              UnitRecord := GetUnit(numunitid);
              numstring := UnitRecord.Name;
              if not(numunitid in [ShareUnit, SaturationUnit, FuelShareUnit, EfficiencyUnit]) then
                numstring := MakePlural(numstring);
              if (DenomUnitID = NoDataUnit) or (GetParentID(BranchID) = DemandBranchID) then
                begin
                  perword := '';
                  perdenomstring := '';
                  denomstring := '';
                  fullstring := numstring;
                end
              else
                begin
                  UnitRecord := GetUnit(DenomUnitID);
                  denomstring := MakeSingular(UnitRecord.Name);
                  fullstring := trim(numstring + ' ' + perword + ' ' + denomstring);
                  perdenomstring := '';
                  if denomstring <> '' then
                    perdenomstring := perword + ' ' + denomstring;
                  // some special cases...
                  if Sametext(denomstring, 'vehicles/passenger') or Sametext(denomstring, 'vehicles/tonne') then
                    begin
                      ParID := GetBranch(BranchID).GrandParentID;
                      GetAcUnitIDs(ParID, TestScaleID, TestNumUnitID, TestDenomUnitID);
                      While (ParID > 0) and (TestNumUnitID in [SaturationUnit, NoDataUnit, ShareUnit, UnitlessUnit, FuelShareUnit, EfficiencyUnit]) do
                        begin
                          ParID := GetParentID(ParID);
                          GetAcUnitIDs(ParID, TestScaleID, TestNumUnitID, TestDenomUnitID);
                        end;
                      if (ParID > 0) and (TestNumUnitID = 61) and Sametext(denomstring, 'vehicles/passenger') then
                        begin
                          fullstring := 'vehicle-km';
                          perdenomstring := 'vehicle-km';
                        end
                      else if (ParID > 0) and (TestNumUnitID = 62) and Sametext(denomstring, 'vehicles/passenger') then
                        begin
                          fullstring := 'vehicle-mile';
                          perdenomstring := 'vehicle-mile';
                        end
                      else if (ParID > 0) and (TestNumUnitID = 63) and Sametext(denomstring, 'vehicles/tonne') then
                        begin
                          fullstring := 'vehicle-km';
                          perdenomstring := 'vehicle-km';
                        end
                      else if (ParID > 0) and (TestNumUnitID = 60) and Sametext(denomstring, 'vehicles/tonne') then
                        begin
                          fullstring := 'vehicle-mile';
                          perdenomstring := 'vehicle-mile';
                        end;
                    end;
                end;
            end;
        end;
      if trim(perdenomstring) = 'per' then
        perdenomstring := '';
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Returns the scale and units of any data variable at a branch, as IDs and as text. This is the
//  one place that knows which unit each variable is measured in.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.GetDataUnit(BranchID, ParentID, VariableID: integer; var ScaleID, UnitID, DenomUnitID: integer; var UnitString: string): string;

var
  LTCatID, FirstDescID, BranchType, FromRegionID, FromScenarioID, ResourceFuelID, EffectID, VOffset, OfType: integer;
  numstring, denomstring, perword, LandUnitString, fullstring, perdenomstring, OfText: string;
  LAArray: TIntegerArray;
  DescHasVar, UseLandAreas, dummyBool: boolean;
  UnitRecord, DenomUnitRecord: TUnitRecord;
  UserVar: TUserVarRecord;
  FuelRec: TFuelRecord;
  EffectRec: TEffectRecord;

begin
  If (BranchID = 0) and (ParentID <> 0) then
    BranchType := BTypeDemandTechnology
  else
    BranchType := GetBranch(BranchID).BranchType;
  UnitID := 0;
  DenomUnitID := 0;
  ScaleID := 0;
  If IsUserVar(VariableID) then
    begin
      UserVar := GetUserVar(VariableID);
      ScaleID := UserVar.ScaleID;
      UnitString := UserVar.UnitStr;
      UnitID := 0;
      DenomUnitID := 0;
      result := UnitString;
    end
  else If VariableID = GeographyID then
    begin
      UnitID := NoUnit;
      ScaleID := 0;
      UnitID := NoUnit;
      DenomUnitID := 0;
      UnitString := '';
      result := '';
    end
  else
    begin
      case BranchType of
        BTypeReqDistribution:
          begin
            result := _('percent');
            UnitID := BlankUnit;
            ScaleID := -2;
            UnitString := '';
          end;
        BTypeTransmissionLine:
          // Resolve per-variable units (MW, cost, years, %, ...) instead of hard-coding
          // percent, so the All-Variables grid and other unit consumers show correct
          // scale/units for each transmission-line variable.
          begin
            TRNGetUnitsandStacking(BranchID, VariableID, numstring, dummyBool, ScaleID, UnitID, DenomUnitID);
            result := numstring;
            UnitRecord := GetUnit(UnitID);
            UnitString := UnitRecord.Name;
          end;
        BTypeEmissionConstraint:
          begin
            if VariableID = EmissionConstraintID then
              begin
                ScaleID := StaticGetExpressionI(BranchID, EmissionConstraintScaleID);
                UnitID := StaticGetExpressionI(BranchID, EmissionConstraintUnitID);
                UnitRecord := GetUnit(UnitID);
                result := '';
                UnitString := UnitRecord.Name;
                result := UnitRecord.Abbrev;
              end
            else if (VariableID = EmissionExternalityCostID) then
              begin
                EffectID := GetEffectIDFromBranchID(BranchID);
                EffectRec := GetEffect(EffectID);
                ScaleID := StaticGetExpressionI(BranchID, ExternalityCostScaleID);
                UnitID := StaticGetExpressionI(BranchID, ExternalityCostUnitID);
                UnitRecord := GetUnit(UnitID);
                UnitString := UnitRecord.Name;
                DenomUnitRecord := GetUnit(EffectRec.UnitID);
                DenomUnitID := DenomUnitRecord.ID;
                result := UnitRecord.Abbrev + '/' + DenomUnitRecord.Abbrev;
              end;
          end;
        BTypeDMDPollution, BTypeTRNPollution:
          begin
            ScaleID := 0;
            UnitID := StaticGetExpressionI(BranchID, EffectDataNumUnitID);
            UnitRecord := GetUnit(UnitID);
            result := UnitRecord.Abbrev;
            UnitString := UnitRecord.Name;
            DenomUnitID := StaticGetExpressionI(BranchID, EffectDataDenomUnitID);
            UnitRecord := GetUnit(DenomUnitID);
            result := result + '/' + UnitRecord.Abbrev;
          end;
        BTypeModule, BTypeProcessCategory, BTypeProcess, BTypeOutputCategory, BTypeOutput:
          begin
            TRNGetUnitsandStacking(BranchID, VariableID, numstring, dummyBool, ScaleID, UnitID, DenomUnitID);
            result := numstring;
            UnitRecord := GetUnit(UnitID);
            UnitString := UnitRecord.Name;
          end;
        BTypeIndicatorCategory:
          begin
            DescHasVar := DescendantHasVar(BranchID, VariableID, CurrentAccountsID, FirstDescID);
            if DescHasVar then
              begin
                ScaleID := StaticGetExpressionI(FirstDescID, IndicatorScaleID);
                UnitString := GetExpression(FirstDescID, IndicatorUnitID, FirstRegionID, CurrentAccountsID, FromScenarioID, FromRegionID);
                UnitID := GetUnitFromName(UnitString).ID;
                if UnitID = -1 then
                  UnitID := 0;
                result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitString;
              end
            else
              begin
                ScaleID := 0;
                UnitID := 0;
                UnitString := _('Error');
                result := UnitString;
              end;
          end;
        BTypeIndicator:
          begin
            ScaleID := GetBranch(BranchID).ScaleID; // StaticGetExpressionI(BranchID, IndicatorScaleID);
            UnitString := GetExpression(BranchID, IndicatorUnitID, FirstRegionID, CurrentAccountsID, FromScenarioID, FromRegionID);
            UnitID := GetUnitFromName(UnitString).ID;
            if UnitID = -1 then
              UnitID := 0;
            result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitString;
          end;
        BTypeKeyAssumption:
          begin
            ScaleID := GetBranch(BranchID).ScaleID;
            UnitString := GetBranch(BranchID).KeyUnitStr;
            UnitID := 0;
            result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitString;
          end;
        BTypeNonEnergyCategory, BTypeNonEnergy:
          begin
            if VariableID = NonEnergyCostID then
              begin
                ScaleID := StaticGetExpressionI(BranchID, NonEnergyCostScaleID);
                UnitID := StaticGetExpressionI(BranchID, NonEnergyCostUnitID);
              end
            else
              begin
                ScaleID := GetBranch(BranchID).ScaleID;
                UnitID := GetBranch(BranchID).UnitID;
              end;
            UnitRecord := GetUnit(UnitID);
            UnitString := UnitRecord.Name;
            result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
          end;
        BTypeAux, BTypeFeedstock:
          // Feedstock Fuel Share is a percent share, as TRNGetUnitsandStacking has it. It fell into
          // the branch below and came back with the unit of Fuel Cost. CGH 2026-12-14
          if VariableID = FeedstockShareID then
            begin
              UnitID := ShareUnit;
              ScaleID := -2;
              DenomUnitID := 0;
              UnitString := GetUnit(UnitID).Name;
              result := '%';
            end
          else
          begin
            if VariableID = AuxFuelUseID then
              begin
                UnitID := GetBranch(BranchID).UnitID; // StaticGetExpressionI(BranchID, AuxFuelNumUnitID);
                ScaleID := GetBranch(BranchID).ScaleID; // StaticGetExpressionI(BranchID, AuxFuelScaleID);
                DenomUnitID := GetBranch(BranchID).DenomUnitID; // StaticGetExpressionI(BranchID, AuxFuelDenomUnitID);
              end
            else
              begin
                UnitID := StaticGetExpressionI(BranchID, MDataFuelCostUnit);
                ScaleID := StaticGetExpressionI(BranchID, MDataFuelCostScale);
                DenomUnitID := StaticGetExpressionI(BranchID, MDataFuelCostDenomUnit);
              end;
            UnitRecord := GetUnit(UnitID);
            UnitString := UnitRecord.Name;
            result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
            UnitRecord := GetUnit(DenomUnitID);
            result := result + '/' + UnitRecord.Abbrev;
          end;
        BTypeResource, BTypeLandType:
          begin
            ResourceFuelID := GetFuelIDFromBranchID(BranchID);
            UseLandAreas := false;
            LandUnitString := '';
            if ResourceFuelID >= 0 then
              FuelRec := GetFuel(ResourceFuelID);
            Case VariableID of
              RegionLandAreaID, LandTypeLandAreaID:
                begin
                  LAArray := GetChildIDArray(LandAreasBranchID);
                  Assert(Length(LAArray) = 2, Format('Incorrect number of branches (%d) below land areas branch', [Length(LAArray)]));
                  LTCatID := LAArray[0];
                  UnitID := StaticGetExpressionI(LTCatID, LandAreaUnitID);
                  ScaleID := StaticGetExpressionI(LTCatID, LandAreaScaleID);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              RscExternalImportsID, RscExternalExportsID, RscInAreaImportFractionID, RscInAreaExportFractionID:
                begin
                  result := _('percent');
                  UnitID := BlankUnit;
                  ScaleID := -2;
                  UnitString := '';
                end;
              RscUnmetRequirementsID:
                begin
                  result := _('N/A');
                  UnitID := BlankUnit;
                  ScaleID := 0;
                  UnitString := '';
                end;
              RscImportsID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, ResourceDataImportUnitID);
                  ScaleID := StaticGetExpressionI(BranchID, ResourceDataImportScaleID);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              RSCMinimumImportsID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, RSCMinimumImportsUnitID);
                  ScaleID := StaticGetExpressionI(BranchID, RSCMinimumImportsScale);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              RSCMaximumImportsID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, RSCMaximumImportsUnitID);
                  ScaleID := StaticGetExpressionI(BranchID, RSCMaximumImportsScale);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              RscExportsID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, ResourceDataExportUnitID);
                  ScaleID := StaticGetExpressionI(BranchID, ResourceDataExportScaleID);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              RSCMaxProductionID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, RSCMaxProductionUnitID);
                  ScaleID := StaticGetExpressionI(BranchID, RSCMaxProductionScale);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              RSCMinProductionID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, RSCMinProductionUnitID);
                  ScaleID := StaticGetExpressionI(BranchID, RSCMinProductionScale);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              RscStockID, RscAdditionsID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, ResourceDataRSCUnitID);
                  ScaleID := StaticGetExpressionI(BranchID, ResourceDataRSCScale);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                  if (VariableID = RscStockID) and UseLandAreas then
                    result := Format(_('%s per %s'), [result, LandUnitString]);
                end;
              RscImportCostID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, ResourceDataImportCostUnitID);
                  ScaleID := StaticGetExpressionI(BranchID, ResourceDataImportCostScale);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                  DenomUnitID := StaticGetExpressionI(BranchID, ResourceDataImportCostDenomUnitID);
                  UnitRecord := GetUnit(DenomUnitID);
                  result := result + '/' + UnitRecord.Abbrev;
                end;
              RscExportCostID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, ResourceDataExportCostUnitID);
                  ScaleID := StaticGetExpressionI(BranchID, ResourceDataExportCostScale);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                  DenomUnitID := StaticGetExpressionI(BranchID, ResourceDataExportCostDenomUnitID);
                  UnitRecord := GetUnit(DenomUnitID);
                  result := result + '/' + UnitRecord.Abbrev;
                end;
              RscIndigCostID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, ResourceDataIndigCostUnitID);
                  ScaleID := StaticGetExpressionI(BranchID, ResourceDataIndigCostScale);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                  DenomUnitID := StaticGetExpressionI(BranchID, ResourceDataCostDenomUnitID);
                  UnitRecord := GetUnit(DenomUnitID);
                  result := result + '/' + UnitRecord.Abbrev;
                end;
              RscUnmetCostID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, ResourceDataUnmetCostUnitID);
                  ScaleID := StaticGetExpressionI(BranchID, ResourceDataUnmetCostScale);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                  DenomUnitID := StaticGetExpressionI(BranchID, ResourceDataUnmetCostDenomUnitID);
                  UnitRecord := GetUnit(DenomUnitID);
                  result := result + '/' + UnitRecord.Abbrev;
                end;
              RscSecProdCostID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, ResourceDataSecCostUnitID);
                  ScaleID := StaticGetExpressionI(BranchID, ResourceDataSecCostScale);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                  DenomUnitID := StaticGetExpressionI(BranchID, ResourceDataSecCostDenomUnitID);
                  UnitRecord := GetUnit(DenomUnitID);
                  result := result + '/' + UnitRecord.Abbrev;
                end;
              RScExportLoadShapeID:
                // #381: the export load shape lives at a resource branch and holds percentages, like the
                // other two load-shape variables. It was declared only in the demand branch arm below,
                // where it is never valid, so here it fell through to scale 0.
                begin
                  result := '';
                  ScaleID := -2;
                  UnitID := BlankUnit;
                  UnitString := '';
                end;
            End; // case
          end;
        BTypeStatDiffRoot, BTypeStatDiffPrimaryCategory, BTypeStatDiffSecondaryCategory, BTypeStatDiff:
          begin
            ScaleID := StaticGetExpressionI(BranchID, StatDiffScaleID);
            UnitID := StaticGetExpressionI(BranchID, StatDiffUnitID);
            UnitRecord := GetUnit(UnitID);
            UnitString := UnitRecord.Name;
            result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
          end;
        BTypeStockChangeRoot, BTypeStockChangePrimaryCategory, BTypeStockChangeSecondaryCategory, BTypeStockChange:
          begin
            ScaleID := StaticGetExpressionI(BranchID, StockChangeScaleID);
            UnitID := StaticGetExpressionI(BranchID, StockChangeUnitID);
            UnitRecord := GetUnit(UnitID);
            UnitString := UnitRecord.Name;
            result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
          end;
        BTypeLoadShape:
          // #381: the system yearly shape had no arm at all, so it fell through to scale 0. It holds
          // percentages like the other two load-shape variables - the shape functions that only these
          // three may use (FlatLoadShape, EqualEnergyLoadShape) all return percentages, and the engine
          // divides by 100 and checks the values sum to 100.
          begin
            case VariableID of
              LShpSystemYearlyShapeID:
                begin
                  result := '';
                  ScaleID := -2;
                  UnitID := BlankUnit;
                  UnitString := '';
                end;
            end;
            // case
          end;
        BTypeDemandFuel:
          begin
            case VariableID of
              DMDUsageFactorID, DMDFuelEconomyCorrectionID:
                begin
                  result := '';
                  ScaleID := 0;
                  UnitID := 0;
                  UnitString := '';
                end;
              DMDVehicleFuelShareID:
                begin
                  result := _('percent');
                  ScaleID := -2;
                  UnitID := ShareUnit;
                  UnitString := '';
                end;
              DMDMarginalIntensityID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, dDeviceDataEnergyUnit);
                  ScaleID := StaticGetExpressionI(BranchID, dDeviceDataNumScale);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              DMDAvgFuelEconomyID, DMDMargFuelEconomyID:
                begin
                  UnitID := StaticGetExpressionI(BranchID, dDeviceDataFuelEconomyUnit);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := UnitRecord.Name;
                end;
              DMDAvgMileageID, DMDMargMileageID, DMDFinalMileageID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, dDeviceDataMileageScale);
                  UnitID := StaticGetExpressionI(BranchID, dDeviceDataMileageUnit);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Name;
                end;
              DMDLoadShapeID:
                // #381: Load Shape is valid at a demand FUEL branch too (stock-turnover and transport
                // methods), and holds percentages there just as it does at a category or technology
                // branch. Without this it fell through to scale 0, so the same variable was declared
                // percent at one branch type and unscaled at another - which is what made a reference
                // come back as "Load Shape" or "Load Shape[%]" depending only on where it pointed.
                begin
                  result := '';
                  ScaleID := -2;
                  UnitID := BlankUnit;
                  UnitString := '';
                end;
            end;
            // case
          end;
        BTypeDemandCategory, BTypeDemandTechnology:
          begin
            case VariableID of
              DMDFirstSalesYearID:
                begin
                  UnitID := YearsUnit;
                  ScaleID := 0;
                  result := _('Year');
                  UnitString := '';
                end;
              DMDLifetimeID:
                begin
                  UnitID := YearsUnit;
                  ScaleID := 0;
                  result := _('Years');
                  UnitString := '';
                end;
              DMDDevicesPerActivityID:
                begin
                  UnitID := BlankUnit;
                  ScaleID := 0;
                  result := _('Devices/Activity');
                  UnitString := '';
                end;
              DMDLoadShapeID, DMDMaxScrappageFractionID, DMDPercentScrappedReplacedID, RScExportLoadShapeID, DMDCostForExID, DMDCapForExID, DMDFixOMForExID, DMDVarOMForEXID, DMDInterestRateID:
                begin
                  result := '';
                  ScaleID := -2;
                  UnitID := BlankUnit;
                  UnitString := '';
                end;
              DMDEfficiencyID, DMDCoProductEfficiencyID:
                begin
                  result := '';
                  ScaleID := -2;
                  UnitID := EfficiencyUnit;
                  UnitString := '';
                end;
              DMDFuelShareID, DMDSalesShareID, DMDStockShareID, DMDMaxShareID, DMDMinShareID, DMDMaxChangeSharedID:
                begin
                  result := '';
                  ScaleID := -2;
                  UnitID := ShareUnit;
                  UnitString := '';
                end;
              DMDFuelPriceBaseID .. DMDFuelPriceBaseID + MaxAffordabilityCount - 1:
                begin
                  VOffset := VariableID - DMDFuelPriceBaseID;
                  // ScaleID := 0; //StaticGetExpressionI(BranchID, DMDFuelPriceScaleBaseID + VOffset);
                  UnitID := StaticGetExpressionI(BranchID, DMDFuelPriceUnitBaseID + VOffset);
                  DenomUnitID := StaticGetExpressionI(BranchID, DMDFuelPriceDenomUnitBaseID + VOffset);
                end;
              AffordabilityIncomeID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, IncomeScaleID);
                  UnitID := StaticGetExpressionI(BranchID, IncomeUnitID);
                  UnitRecord := GetUnit(UnitID);
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              CustomerCostsID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, CustomerCostsScaleID);
                  UnitID := StaticGetExpressionI(BranchID, CustomerCostsUnitID);
                  UnitRecord := GetUnit(UnitID);
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              DMDVarOMCostID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, DMDVarOMCostScale);
                  UnitID := StaticGetExpressionI(BranchID, DMDVarOMCostUnitID);
                  UnitRecord := GetUnit(UnitID);
                  DenomUnitID := StaticGetExpressionI(BranchID, DMDVarOMCostDenomUnitID);
                  DenomUnitRecord := GetUnit(DenomUnitID);
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev + '/' + DenomUnitRecord.Abbrev;
                end;
              DMDCapitalCostID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, DMDCapitalCostScale);
                  UnitID := StaticGetExpressionI(BranchID, DMDCapitalCostUnitID);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev + _('/Device');
                end;
              DMDFixedOMCostID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, DMDFixedOMCostScale);
                  UnitID := StaticGetExpressionI(BranchID, DMDFixedOMCostUnitID);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev + _('/Device-Yr');
                end;
              DMDUnitCapacityID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, DMDUnitCapacityScale);
                  UnitID := StaticGetExpressionI(BranchID, DMDUnitCapacityUnitID);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  OfType := StaticGetExpressionI(BranchID, DMDUnitCapacityOfTypeID);
                  OfText := iif(OfType = 0, _('Output'), _('Input'));
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev + ' ' + _('of') + ' ' + OfText;
                end;
              DMDCostID:
                begin
                  if BranchID = 0 then
                    begin
                      ScaleID := 0;
                      UnitID := gl.DefaultMonetaryUnit;
                    end
                  else
                    begin
                      ScaleID := StaticGetExpressionI(BranchID, dActivityDataCostScaleID);
                      UnitID := StaticGetExpressionI(BranchID, dActivityDataCostUnitsID);
                    end;
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  denomstring := GetCostUnitString(BranchID);
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev + ' ' + denomstring;
                end;
              DMDAvgMileageID, DMDMargMileageID, DMDFinalMileageID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, dDeviceDataMileageScale);
                  UnitID := StaticGetExpressionI(BranchID, dDeviceDataMileageUnit);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Name;
                end;
              DMDScrappageID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, DMDScrappageScaleID);
                  if GetBranch(BranchID).DMDMethod = dmTransport then
                    UnitID := VehicleUnit
                  else
                    UnitID := DeviceUnit;
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              DMDExogDevicesID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, DMDExogDevicesScaleID);
                  UnitID := DeviceUnit;
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              DMDMinDeviceAdditionsID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, DMDMinDeviceAdditionsScaleID);
                  UnitID := DeviceUnit;
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              DMDMaxDeviceAdditionsID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, DMDMaxDeviceAdditionsScaleID);
                  UnitID := DeviceUnit;
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              DMDMinDevicesID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, DMDMinDevicesScaleID);
                  UnitID := DeviceUnit;
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              DMDMaxDevicesID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, DMDMaxDevicesScaleID);
                  UnitID := DeviceUnit;
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              DMDStockID, DMDStockCalcID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, dActivityDataStockScaleID);
                  UnitID := StaticGetExpressionI(BranchID, dActivityDataStockUnitID);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              DMDSalesID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, dActivityDataSalesScaleID);
                  UnitID := StaticGetExpressionI(BranchID, dActivityDataStockUnitID);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              DMDRetirementsID:
                begin
                  ScaleID := StaticGetExpressionI(BranchID, dActivityDataRetireScaleID);
                  UnitID := StaticGetExpressionI(BranchID, dActivityDataStockUnitID);
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                end;
              DMDPowerIntensityTimeSlicedID, DMDTotalPowerTimeSlicedID, DMDEnergyIntensityID, DMDUsefulEnergyIntensityID, DMDEnergyIntensityTimeSlicedID, DMDTotalEnergyID, DMDTotalEnergyTimeSlicedID:
                begin
                  if BranchID = 0 then
                    begin
                      ScaleID := 0;
                      UnitID := GigajoulesUnit;
                    end
                  else
                    begin
                      if (VariableID = DMDPowerIntensityTimeSlicedID) or (VariableID = DMDTotalPowerTimeSlicedID) then
                        UnitID := StaticGetExpressionI(BranchID, dDeviceDataPowerUnit)
                      else
                        UnitID := StaticGetExpressionI(BranchID, dDeviceDataEnergyUnit);
                      ScaleID := StaticGetExpressionI(BranchID, dDeviceDataNumScale);
                    end;
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := TrimLeft(DataScaleName(ScaleID, false) + ' ') + UnitRecord.Abbrev;
                  GetAcUnitWords(VariableID, BranchID, perword, numstring, denomstring, fullstring, perdenomstring);
                  if denomstring <> '' then
                    denomstring := Format(_('per %s'), [trim(MakeSingular(denomstring))]);
                  result := trim(result + ' ' + denomstring);
                  if Sametext(result, 'per share') or Sametext(result, 'per saturation') then
                    result := '';
                end;
              DMDTotalActivityID, DMDActivityLevelID:
                begin
                  GetAcUnitWords(VariableID, BranchID, perword, numstring, denomstring, fullstring, perdenomstring);
                  GetAcUnitIDs(BranchID, ScaleID, UnitID, DenomUnitID);
                  if VariableID = DMDTotalActivityID then
                    ScaleID := 0;
                  UnitRecord := GetUnit(UnitID);
                  UnitString := UnitRecord.Name;
                  result := fullstring;
                  if (VariableID = DMDTotalActivityID) then
                    if (UnitID in [SaturationUnit, NoDataUnit, ShareUnit, UnitlessUnit]) then
                      begin
                        UnitID := DenomUnitID;
                        result := denomstring;
                        UnitString := denomstring;
                      end;
                end;
            else
              result := '';
            end;
          end;
      end;
      // case
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Deals with a calculation error that has been raised: the LEAP program shows it on screen, and
//  LEAPCalc writes it to its log.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.HandleLPException(E: ELEAPError; IsBuilder: boolean = false);
// The LEAP program shows the error on screen (DMGUI sets LPErrorScreen). LEAPCalc has no screen and logs it.
begin
  if Assigned(LPErrorScreen) then
    begin
      LPErrorScreen(E, IsBuilder);
      exit;
    end;
  // Headless worker: no dialog / no UI navigation. Log to stderr and reset
  // the error-handler flag (matches the IDE control flow, whose final Abort
  // is caught locally so the routine returns normally either way).
  gl.InErrorHandler := true;
  try
    try
      // Headline only when the message is just a copy of it -- see RaiseLPError.
      if Sametext(trim(E.Message), trim(E.Headline)) then
        WriteLn(ErrOutput, '[LEAPCalc] LP error: ' + trim(E.Headline))
      else
        WriteLn(ErrOutput, '[LEAPCalc] LP error: ' + trim(E.Headline) + ' | ' + trim(E.Message));
      Flush(ErrOutput);
    except
    end;
  finally
    gl.InErrorHandler := false;
  end;
end;


// -------------------------------------------------------------------------------------------------
//  Stops the calculation with an error that records the branch, region, scenario, year and variable
//  where the problem was found.
// -------------------------------------------------------------------------------------------------
Procedure Tdatamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, YearID, VariableID, ErrorCode: integer; Headline, Messagestring: string; ReportExpression: boolean = true; ReportYearScenario: boolean = true; ShowDebugTxt: boolean = false; GotoSupportingScreen: integer = spScnNone;
  ErrorPage: integer = 0; ExtraFN: string = ''; IsCirc: boolean = false; HandleSilently: boolean = false; ForceReportVariable: boolean = false);

var
  E: ELEAPError;

begin
  // The exception's own message is all a crash report has to go on, and most
  // callers put their text in Headline and leave Messagestring empty -- so an
  // unhandled one used to arrive as "Unknown." with nothing to identify it.
  // Bug #403's summary had to say "Unknown" for exactly that reason. Fall back
  // to the headline; HandleLPException below skips the body copy when it
  // matches the title, so the dialog does not say it twice. CGH 2026-09-01
  if trim(Messagestring) = '' then
    E := ELEAPError.create(trim(Headline))
  else
    E := ELEAPError.create(Messagestring);
  E.Headline := trim(Headline);
  E.ErrorCode := ErrorCode;
  E.BranchID := BranchID;
  E.ScenarioID := ScenarioID;
  E.YearID := YearID;
  E.VariableID := VariableID;
  E.RegionID := RegionID;
  E.ReportExpression := ReportExpression;
  E.ReportYearScenario := ReportYearScenario;
  E.ShowDebugTxt := ShowDebugTxt;
  E.ForceReportVariable := ForceReportVariable;
  E.ExtraFileName := trim(ExtraFN);
  E.GotoSupportingScreen := GotoSupportingScreen;
  E.ErrorPage := ErrorPage;
  E.IsCircular := IsCirc;
  E.HandleSilently := HandleSilently;
  gl.LastErrorMessage := Messagestring;
  gl.LastError.IsError := true;
  gl.LastError.Messagestring := Messagestring;
  gl.LastError.BranchID := BranchID;
  gl.LastError.VariableID := VariableID;
  gl.LastError.ScenarioID := ScenarioID;
  gl.LastError.RegionID := RegionID;
  gl.LastError.YearID := YearID;
  // No free after this: raise hands the object over, and the line below it was
  // never reached.
  raise E;
end;


// -------------------------------------------------------------------------------------------------
//  Says whether any technology below a demand branch uses the stock or transport method.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.HasStockMethodbelow(const BranchID: integer): boolean;

var
  q: TnxQuery;
  BranchField: TField;
  testID: integer;

begin
  result := false;
  q := TnxQuery.create(nil);
  try
    q.database := datamodule1.nxDatabase;
    q.SQL.Add(Format('SELECT BranchID from STATICDATA WHERE (VariableID = %d) AND (Expression in (%d,%d))', [dActivityDataDMDMethod, dmStock, dmTransport]));
    q.Open;
    BranchField := q.FieldByName('BranchID');
    while not q.eof do
      begin
        testID := BranchField.AsInteger;
        if BranchExists(testID) and IsAncestorBranch(testID, BranchID, true) then
          begin
            result := true;
            q.Close;
            Exit;
          end;
        q.Next;
      end;
    q.Close;
  finally
    q.free;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Raises an error about a technology in the Technology and Environmental Database.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.RaiseTEDError(TechID: integer; Messagestring: string);

var
  E: ETEDError;

begin
  E := ETEDError.create(Messagestring);
  E.TechID := TechID;
  raise E;
end;


// -------------------------------------------------------------------------------------------------
//  Converts a fuel economy from one unit to another, allowing for units that are the inverse of
//  each other, such as miles per gallon and liters per 100 km.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.ConvertFuelEconomy(FEVal: double; FromUnit, ToUnit: integer): double;

var
  FromUnitRec, ToUnitRec: TUnitRecord;

  // if neither inverse (val * to/from)
  // if both inverse then (val * to/from)
  // if to inverse then (to/from)/val
  // if from inverse then (from/to) / val
  // MPGUS is NOT inverse

begin
  result := 0;
  if FEVal = 0 then
    Exit;
  // Assert(FEVal <> 0, 'Zero value passed to ConvertFuelEconomy');
  FromUnitRec := GetUnit(FromUnit);
  ToUnitRec := GetUnit(ToUnit);
  Assert((FromUnitRec.UClassID = ucFuelEconomy) and (ToUnitRec.UClassID = ucFuelEconomy), 'Invalid unit class in ConvertFuelEconomy');
  // first convert from FromUnit to MPGUS
  if FromUnit <> MPGUSUnit then
    begin
      if FromUnitRec.Inverse then
        FEVal := FromUnitRec.Conv / FEVal
      else
        FEVal := FEVal / FromUnitRec.Conv;
    end;
  // Now convert to ToUnit from MPGUS
  if ToUnit <> MPGUSUnit then
    begin
      if ToUnitRec.Inverse then
        FEVal := ToUnitRec.Conv / FEVal
      else
        FEVal := FEVal * ToUnitRec.Conv;
    end;
  result := FEVal;
end;

// -------------------------------------------------------------------------------------------------
//  Returns the factor that converts from one unit to another of the same class, such as one energy
//  unit to another.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.SameClassConvUnits(ConvFromUnit, ConvToUnit: integer;
  SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): double;

begin
  ConvertUnits(ConvFromUnit, ConvToUnit, 0, 0, 0, 0, 0, 0, false, result, 0, SrcBranchID, SrcVariableID, SrcRegionID, SrcScenarioID, SrcYearID);
end;

// -------------------------------------------------------------------------------------------------
//  Returns the factor that converts a quantity of a fuel from one unit to another, using the fuel's
//  energy content and density where the units are of different classes.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.FuelConvUnits(ConvFromUnit, ConvToUnit: integer; FuelID: integer;
 SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): double;

var
  FuelRec: TFuelRecord;

begin
  result := 0;
  FuelRec := GetFuel(FuelID);
  if (FuelRec.ID <> -1) then
    ConvertUnits(ConvFromUnit, ConvToUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.numunitid, FuelRec.UnitID, 0, true, result, FuelRec.ID, SrcBranchID, SrcVariableID, SrcRegionID, SrcScenarioID, SrcYearID)
  else
    result := SameClassConvUnits(ConvFromUnit, ConvToUnit);
end;

// -------------------------------------------------------------------------------------------------
//  Returns the factor that converts from one unit to another, including between energy, mass and
//  volume for a fuel with a given energy content and density. Stops the calculation if the
//  conversion is not possible.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.ConvertUnits(ConvFromUnit, ConvToUnit: integer; EnergyContent, Density, TransportFuelUse: double; EnergyContentNumUnit, EnergyContentDenomUnit, TransportFuelUseNumUnit: integer; IsEnergy: boolean; var theresult: double; FuelID: integer = 0;
  SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): boolean;

var
  Unitdata: array [1 .. 2] of TUnitRecord;
  TransportFuelUseNumUnitsData, EnergyUnit: TUnitRecord;
  ShowYearScenario: boolean;
  tranfactor: double;
  HeadlineTxt, ErrTxt, FuelName: string;

begin
  result := true;
  if SrcBranchID = 0 then
    SrcBranchID := AreaBranchID;
  if SrcVariableID = 0 then
    SrcVariableID := DMDActivityLevelID;
  if SrcScenarioID = 0 then
    SrcScenarioID := CurrentAccountsID;
  if SrcRegionID = 0 then
    SrcRegionID := FirstRegionID;
  if SrcYearID = 0 then
    SrcYearID := gl.BaseYear;
  ShowYearScenario := not ((SrcBranchID = AreaBranchID) and (SrcVariableID = DMDActivityLevelID));
  if (ConvFromUnit = ConvToUnit) then
    begin
      theresult := 1;
      result := true;
      Exit;
    end;
  if (ConvFromUnit <= 0) or (ConvToUnit <= 0) then
    begin
      theresult := 1;
      result := false;
      Exit;
    end;

  // Assert(ConvFromUnit > 0, Format('Undefined "from" unit in a unit conversion (%d).', [ConvFromUnit]));
  Unitdata[1] := GetUnit(ConvFromUnit);
  // Assert(ConvToUnit > 0, Format('Undefined "to" unit in a unit conversion (%d).', [ConvToUnit]));
  Unitdata[2] := GetUnit(ConvToUnit);
  if IsEnergy then
    begin // back to GJ/Kg or GJ/liter or GJ/GJ
      Assert(EnergyContentNumUnit > 0, Format('Energy content numerator unit (%d) not defined.', [EnergyContentNumUnit]));

      EnergyUnit := GetUnit(EnergyContentNumUnit);
      Assert(EnergyUnit.UClassID = ucEnergy, 'Fuel energy content numerator is not an energy unit');
      EnergyContent := EnergyContent * EnergyUnit.Conv;
      Assert(EnergyContentDenomUnit > 0, Format('Energy content denominator (%d) unit not defined.', [EnergyContentDenomUnit]));
      EnergyUnit := GetUnit(EnergyContentDenomUnit);
      Assert(EnergyUnit.Conv <> 0, 'Zero energy content.');
      EnergyContent := EnergyContent / EnergyUnit.Conv
    end;
  FuelName := GetFuelName(FuelID);
  if Unitdata[1].UClassID = Unitdata[2].UClassID then
    theresult := Unitdata[1].Conv / Unitdata[2].Conv
  else if (Unitdata[1].UClassID = ucMass) and (Unitdata[2].UClassID = ucEnergy) and IsEnergy then
    begin
      HeadlineTxt := _('Cannot convert from %s to %s units.');
      ErrTxt := _('Fuel "%s" has zero %s.');
      if EnergyContent = 0 then
        RaiseLPError(SrcBranchID, SrcRegionID, SrcScenarioID, SrcYearID, SrcVariableID, 0, Format(HeadlineTxt, ['mass', 'energy']), Format(ErrTxt, [FuelName, 'energy content']), false, ShowYearScenario, false, spScnFuels, FuelID);
      if EnergyUnit.UClassID = ucMass then
        theresult := Unitdata[1].Conv / (Unitdata[2].Conv / EnergyContent)
      else
        begin
          if Density = 0 then
            RaiseLPError(SrcBranchID, SrcRegionID, SrcScenarioID, SrcYearID, SrcVariableID, 0, Format(HeadlineTxt, ['mass', 'energy']), Format(ErrTxt, [FuelName, 'density']), false, ShowYearScenario, false, spScnFuels, FuelID);
          theresult := Unitdata[1].Conv / (Unitdata[2].Conv / (EnergyContent / Density))
        end;
    end
  else if (Unitdata[1].UClassID = ucEnergy) and (Unitdata[2].UClassID = ucMass) and IsEnergy then
    begin
      if EnergyContent = 0 then
        RaiseLPError(SrcBranchID, SrcRegionID, SrcScenarioID, SrcYearID, SrcVariableID, 0, Format(HeadlineTxt, ['energy', 'mass']), Format(ErrTxt, [FuelName, 'energy content']), false, ShowYearScenario, false, spScnFuels, FuelID);
      if EnergyUnit.UClassID = ucMass then
        theresult := Unitdata[1].Conv / (EnergyContent * Unitdata[2].Conv)
      else
        begin
          if Density = 0 then
            RaiseLPError(SrcBranchID, SrcRegionID, SrcScenarioID, SrcYearID, SrcVariableID, 0, Format(HeadlineTxt, ['energy', 'mass']), Format(ErrTxt, [FuelName, 'density']), false, ShowYearScenario, false, spScnFuels, FuelID);
          theresult := Unitdata[1].Conv / ((EnergyContent / Density) / Unitdata[2].Conv)
        end;
    end
  else if (Unitdata[1].UClassID = ucMass) and (Unitdata[2].UClassID = ucVolume) then
    begin
      if Density = 0 then
        RaiseLPError(SrcBranchID, SrcRegionID, SrcScenarioID, SrcYearID, SrcVariableID, 0, Format(HeadlineTxt, ['mass', 'volume']), Format(ErrTxt, [FuelName, 'density']), false, ShowYearScenario, false, spScnFuels, FuelID);
      theresult := Unitdata[1].Conv / (Unitdata[2].Conv * Density)
    end
  else if (Unitdata[1].UClassID = ucVolume) and (Unitdata[2].UClassID = ucMass) then
    begin
      if Density = 0 then
        RaiseLPError(SrcBranchID, SrcRegionID, SrcScenarioID, SrcYearID, SrcVariableID, 0, Format(HeadlineTxt, ['volume', 'mass']), Format(ErrTxt, [FuelName, 'density']), false, ShowYearScenario, false, spScnFuels, FuelID);
      theresult := Unitdata[1].Conv / (Unitdata[2].Conv / Density)
    end
  else if (Unitdata[1].UClassID = ucVolume) and (Unitdata[2].UClassID = ucEnergy) and IsEnergy then
    begin
      if EnergyContent = 0 then
        RaiseLPError(SrcBranchID, SrcRegionID, SrcScenarioID, SrcYearID, SrcVariableID, 0, Format(HeadlineTxt, ['volume', 'energy']), Format(ErrTxt, [FuelName, 'energy content']), false, ShowYearScenario, false, spScnFuels, FuelID);
      if EnergyUnit.UClassID = ucMass then
        begin
          if Density = 0 then
            RaiseLPError(SrcBranchID, SrcRegionID, SrcScenarioID, SrcYearID, SrcVariableID, 0, Format(HeadlineTxt, ['volume', 'energy']), Format(ErrTxt, [FuelName, 'density']), false, ShowYearScenario, false, spScnFuels, FuelID);
          theresult := (Unitdata[1].Conv / Unitdata[2].Conv) * (EnergyContent * Density);
        end
      else
        theresult := (Unitdata[1].Conv / Unitdata[2].Conv) * EnergyContent;
    end
  else if (Unitdata[1].UClassID = ucEnergy) and (Unitdata[2].UClassID = ucVolume) and IsEnergy then
    begin
      if EnergyContent = 0 then
        RaiseLPError(SrcBranchID, SrcRegionID, SrcScenarioID, SrcYearID, SrcVariableID, 0, Format(HeadlineTxt, ['energy', 'volume']), Format(ErrTxt, [FuelName, 'energy content']), false, ShowYearScenario, false, spScnFuels, FuelID);
      if EnergyUnit.UClassID = ucMass then
        begin
          if Density = 0 then
            RaiseLPError(SrcBranchID, SrcRegionID, SrcScenarioID, SrcYearID, SrcVariableID, 0, Format(HeadlineTxt, ['energy', 'volume']), Format(ErrTxt, [FuelName, 'density']), false, ShowYearScenario, false, spScnFuels, FuelID);
          theresult := (Unitdata[1].Conv / Unitdata[2].Conv) / (EnergyContent * Density);
        end
      else
        theresult := (Unitdata[1].Conv / Unitdata[2].Conv) / EnergyContent;
    end
  else if (Unitdata[1].UClassID = ucTransport) and (Unitdata[2].UClassID = ucEnergy) and (TransportFuelUse <> 0) then
    begin
      // first find out about transport units (gj/vehicle)
      // this needs to be multiplied by energy contents used below
      TransportFuelUseNumUnitsData := GetUnit(TransportFuelUseNumUnit);
      if TransportFuelUseNumUnitsData.ID <> -1 then
        begin
          if TransportFuelUseNumUnitsData.UClassID = ucEnergy then // (e/veh-km)
            tranfactor := TransportFuelUseNumUnitsData.Conv
            // just convert back to standard units (gj)
          else if TransportFuelUseNumUnitsData.UClassID = ucMass then // (m/veh-km)
            tranfactor := TransportFuelUseNumUnitsData.Conv / EnergyContent // e / e/m
          else if TransportFuelUseNumUnitsData.UClassID = ucVolume then // (l/veh-km)
            tranfactor := (TransportFuelUseNumUnitsData.Conv * Density) / EnergyContent
          else
            begin
              result := false;
              Exit;
            end;
          theresult := TransportFuelUse * tranfactor * (Unitdata[1].Conv / Unitdata[2].Conv);
        end
      else
        begin
          result := false;
          Exit;
        end;
    end
  else if (Unitdata[2].UClassID = ucTransport) and (Unitdata[1].UClassID = ucEnergy) and (TransportFuelUse <> 0) then
    begin
      // first find out about transport units (gj/vehicle)
      // this needs to be multiplied by energy contents used below
      TransportFuelUseNumUnitsData := GetUnit(TransportFuelUseNumUnit);
      if TransportFuelUseNumUnitsData.ID <> -1 then
        begin
          if TransportFuelUseNumUnitsData.UClassID = ucEnergy then // (e/veh-km)
            tranfactor := TransportFuelUseNumUnitsData.Conv
            // just convert back to standard units (gj)
          else if TransportFuelUseNumUnitsData.UClassID = ucMass then // (m/veh-km)
            tranfactor := TransportFuelUseNumUnitsData.Conv / EnergyContent // e / e/m
          else if TransportFuelUseNumUnitsData.UClassID = ucVolume then // (l/veh-km)
            tranfactor := (TransportFuelUseNumUnitsData.Conv * Density) / EnergyContent
          else
            begin
              result := false;
              Exit;
            end;
          theresult := (Unitdata[1].Conv / Unitdata[2].Conv) / (TransportFuelUse * tranfactor);
        end
      else
        begin
          result := false;
          Assert(true, 'No result from ConvertUnits');
          Exit;
        end;
    end
  else
    begin
      result := false;
      Exit;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Builds the name by which each scenario is shown: its abbreviation and name, with a note of the
//  other scenarios it inherits from.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.GetScenarioDisplayNames;

var
  i, j: integer;
  inherittext: string;
  Abbrev: string;

begin
  for i := 0 to High(ScenarioArray) do
    begin
      inherittext := '';
      ScenarioArray[i].MultiInheritance := false;
      if IsCA(ScenarioArray[i].ID) then
        ScenarioArray[i].DisplayName := ScenarioArray[i].Name
      else
        begin
          Abbrev := ScenarioArray[i].Abbrev;
          if Abbrev = '' then
            Abbrev := Copy(ScenarioArray[i].Name, 1, 8);
          Abbrev := trim(UpperCase(Abbrev));
          ScenarioArray[i].DisplayName := Format('%s: %s', [Abbrev, ScenarioArray[i].Name]);
          for j := 0 to High(ScenarioInheritanceArray) do
            if ScenarioInheritanceArray[j].ScenarioID = ScenarioArray[i].ID then
              begin
                Abbrev := GetScenario(ScenarioInheritanceArray[j].ParentScenarioID).Abbrev;
                if Abbrev = '' then
                  Abbrev := Copy(ScenarioArray[i].Name, 1, 8);
                Abbrev := trim(UpperCase(Abbrev));
                AddComma(inherittext, Abbrev, ', ');
                ScenarioArray[i].MultiInheritance := true;
              end;
          if inherittext <> '' then
            inherittext := Format(' (%s)', [inherittext]);
          ScenarioArray[i].DisplayName := ScenarioArray[i].DisplayName + inherittext;
        end;
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Says whether a useful energy demand can have a time-sliced demand in an optimization: every fuel
//  used by the technologies below it must have a load shape.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.UsefulDemandIsTimeSliced(const UsefulBranchID: integer): boolean;
// A useful energy demand becomes a fuel of its own in NEMO, met by whatever technologies sit
// below it. It can only carry a time-sliced demand profile if every one of those fuels has a
// load shape, so the answer comes from the fuels database and is the same in every scenario and
// every region. Used both to set the NEMO fuel's timesliced flag and to decide whether the Load
// Shape variable is worth showing at the branch. Bug #347. CGH 2026-08-21

var
  BID, FuelID: integer;
  BranchRec: TBranchData;

begin
  result := true;
  BranchRec := GetBranch(UsefulBranchID);
  for BID in BranchRec.ChildID do
    if BranchExists(BID) then
      begin
        FuelID := GetFuelIDFromBranchID(BID);
        if FuelID <> -1 then
          begin
            if not GetFuel(FuelID).HasLoadShape then
              begin
                result := false;
                Exit;
              end;
          end;
      end;
end;

// -------------------------------------------------------------------------------------------------
//  Says whether the Load Shape variable at a useful energy demand branch is used in a scenario: at
//  least one fuel below it must take its system load shape from demand.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.UsefulDemandTakesShapeFromDemand(const UsefulBranchID, ScenarioID: integer): boolean;
// Does the Load Shape variable at a useful energy category branch matter in this scenario?
// The calculation (AddtoEndogLoadShape) reads the category's Load Shape for every fuel below
// it whose System Load Shape is ShapeFromDemand, so the variable is worth showing as soon as
// one such fuel exists - the other fuels below need no load shape of their own. The stricter
// UsefulDemandIsTimeSliced test (all fuels have load shapes) belongs to NEMO and hid the
// variable in ordinary models. Bug #434. CGH 2026-09-12

var
  BID, FuelID: integer;
  BranchRec: TBranchData;

begin
  result := false;
  BranchRec := GetBranch(UsefulBranchID);
  for BID in BranchRec.ChildID do
    if BranchExists(BID) then
      begin
        FuelID := GetFuelIDFromBranchID(BID);
        if (FuelID > 0) and (GetLoadShapeMethodFromFuelID(FuelID, ScenarioID) = YearlyShapeFromDemand) then
          begin
            result := true;
            Exit;
          end;
      end;
end;

// -------------------------------------------------------------------------------------------------
//  Returns the fuel of a branch: the fuel of a demand technology, a fuel branch, an output or a
//  resource.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.GetFuelIDFromBranchID(const BranchID: integer; GetNEMOID: boolean = false): integer;

var
  BranchType, ParentID: integer;

begin
  with datamodule1 do
    begin
      if BranchesCached and (not GetNEMOID) then
        result := GetBranch(BranchID).FuelID
      else
        begin
          result := -1;
          BranchType := NullDefault(datamodule1.MasterStructure.Lookup(BranchIDString, BranchID, BranchTypeString), BTypeDemandCategory);
          case BranchType of
            BTypeDemandTechnology, BTypeDemandFuel, BTypeReqDistribution, BTypeTransmissionLine, BTypeProcessDistribution:
              result := StaticGetExpressionI(BranchID, dDeviceDataFuelID);
            BTypeStatDiff:
              result := StaticGetExpressionI(BranchID, StatDiffFuelID);
            BTypeLoadShape:
              result := StaticGetExpressionI(BranchID, LoadShapeFuelID);
            BTypeStockChange:
              result := StaticGetExpressionI(BranchID, StockChangeFuelID);
            BTypeAux:
              result := StaticGetExpressionI(BranchID, iif(GetNEMOID, NEMOAuxFuelID, AuxFuelID));
            BTypeFeedstock:
              result := StaticGetExpressionI(BranchID, iif(GetNEMOID, NEMOFeedstockFuelID, FeedstockFuelID));
            BTypeOutput:
              result := StaticGetExpressionI(BranchID, iif(GetNEMOID, NEMOOutputsFuelID, OutputsFuelID));
            BTypeResource:
              result := StaticGetExpressionI(BranchID, ResourceDataFuelID);
            BTypeLandType:
              begin
                ParentID := NullDefault(datamodule1.MasterStructure.Lookup(BranchIDString, BranchID, ParentBranchIDString), 0);
                ParentID := NullDefault(datamodule1.MasterStructure.Lookup(BranchIDString, ParentID, ParentBranchIDString), 0);
                result := StaticGetExpressionI(ParentID, ResourceDataFuelID);
              end;
            BTypeDMDPollution, BTypeTRNPollution:
              begin
                ParentID := NullDefault(datamodule1.MasterStructure.Lookup(BranchIDString, BranchID, ParentBranchIDString), 0);
                BranchType := NullDefault(datamodule1.MasterStructure.Lookup(BranchIDString, ParentID, BranchTypeString), BTypeDemandCategory);
                case BranchType of
                  BTypeDemandFuel, BTypeDemandTechnology:
                    result := StaticGetExpressionI(ParentID, dDeviceDataFuelID);
                  BTypeAux:
                    result := StaticGetExpressionI(ParentID, iif(GetNEMOID, NEMOAuxFuelID, AuxFuelID));
                  BTypeFeedstock:
                    result := StaticGetExpressionI(ParentID, iif(GetNEMOID, NEMOFeedstockFuelID, FeedstockFuelID));
                end;
              end;
          else
            result := -1;
          end;
        end;
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Says whether a user variable applies at a branch in a scenario, by the rules set for the
//  variable: branch type, position in the tree, tags and scenario.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.TestUV(BranchID, ParentID, VariableID, ScenarioID: integer): boolean;

Var
  BranchType, BT, DMDMethod: integer;
  LEndUseIntensity, IsTop: boolean;
  UserVar: TUserVarRecord;
  BranchTags, VarTags: TIntegerArray;

  // -----------------------------------------------------------------------------------------------
  //  Says whether the branch has the tags that the user variable asks for.
  // -----------------------------------------------------------------------------------------------
  function _IsBranchVisWithTags: boolean;

  var
    i, j: integer;

  begin
    result := false;
    if (Length(VarTags) = 0) then
      result := true
    else
      begin
        for i := 0 to High(VarTags) do
          for j := 0 to High(BranchTags) do
            if VarTags[i] = BranchTags[j] then
              begin
                result := true;
                Exit;
              end;
      end;
  end;

begin
  UserVar := GetUserVar(VariableID);
  result := false;
  if gl.UserVarsToShow = suvNone then
    Exit
  else if (gl.UserVarsToShow = suvNoIntermediateVars) and (UserVar.IsIntermediate) then
    Exit
  else
    begin
      GetExtraBranchInfo(BranchID, ParentID, BranchType, DMDMethod, LEndUseIntensity, IsTop);
      BT := BranchType;
      if BT in [BTypeDemandRoot, BTypeDemandCategory, BTypeDemandTechnology, BTypeDemandFuel] then
        BT := BTypeDemandCategory
      else if BT in [BTypeModule, BTypeProcess, BTypeOutput, BTypeAux, BTypeFeedstock] then
        BT := BTypeModule
      else if BT in [BTypeDMDPollution, BTypeTRNPollution] then
        BT := BTypeDMDPollution
      else if BT in [BTypeKeyAssumption] then
        BT := BTypeKeyAssumption
      else if BT in [BTypeNonEnergy] then
        BT := BTypeNonEnergy
      else if BT in [BTypeNonEnergyCategory] then
        BT := BTypeNonEnergyCategory
      else if BT in [BTypeIndicator] then
        BT := BTypeIndicator
      else if BT in [BTypeResource, BTypeLandType] then
        BT := BTypeResource;
      if (IsCA(ScenarioID) and UserVar.VisibleCurrentAccounts) or ((not IsCA(ScenarioID)) and UserVar.VisibleScenario) then
        begin
          if ((UserVar.BranchType = AllBranchesType) or (UserVar.BranchType = BT)) and TestOnBelowBranchID(BranchID, ParentID, UserVar.AvailOnorBelowBranchID, UserVar.OnBranch, UserVar.LevelsBelow) then
            result := true
          else if (((UserVar.BranchType = uvcDemandTechnologies) and (BranchType = BTypeDemandTechnology)) or ((UserVar.BranchType = uvcDemandCategories) and (BranchType in [BTypeDemandRoot, BTypeDemandCategory])) or
            ((UserVar.BranchType = uvcTransformationModules) and (BranchType = BTypeModule)) or ((UserVar.BranchType = uvcTransformationProcesses) and (BranchType = BTypeProcess)) or ((UserVar.BranchType = uvcTransformationOutputs) and (BranchType = BTypeOutput)) or
            ((UserVar.BranchType = uvcDemandAggregateIntensity) and (BranchType = BTypeDemandCategory) and (DMDMethod = dmActivity) and LEndUseIntensity)) then
            begin
              result := TestOnBelowBranchID(BranchID, ParentID, UserVar.AvailOnorBelowBranchID, UserVar.OnBranch, UserVar.LevelsBelow);
            end;
          if result then
            begin
              VarTags := GetUserVarTags(VariableID, tgtUserVar, true);
              BranchTags := GetBranchTags(BranchID, true);
              result := _IsBranchVisWithTags;
            end;
        end;
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Returns the text of the unit in which the demand cost at a branch is entered.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.GetCostUnitString(BranchID: integer): string;

var
  perword, numstring, denomstring, fullstring, perdenomstring: string;
  UnitID, BranchType: integer;
  ScWord, FuelWord: string;
  UnitRecord: TUnitRecord;
  ScenRecord: TScenarioRecord;

begin
  result := '';
  case StaticGetExpressionI(BranchID, dActivityDataCostMethod) of
    0:
      begin // per act
        GetAcUnitWords(DMDCostID, BranchID, perword, numstring, denomstring, fullstring, perdenomstring);
        perword := 'per';
        denomstring := trim(MakeSingular(denomstring));
        if denomstring = '' then
          denomstring := trim(MakeSingular(numstring));
        if denomstring <> '' then
          begin
            result := perword + ' ' + denomstring;
            if Sametext(result, 'per share') or Sametext(result, 'per saturation') then
              result := '';
          end
        else
          result := '';
      end;
    1:
      begin
        // per stock
        UnitID := StaticGetExpressionI(BranchID, dActivityDataStockUnitID);
        UnitRecord := GetUnit(UnitID);
        result := 'per' + ' ' + UnitRecord.Name;
      end;
    2:
      begin // CSE
        BranchType := GetBranch(BranchID).BranchType;
        UnitRecord := GetUnit(StaticGetExpressionI(BranchID, dActivityDataCSEEnergyUnitID));
        if (BranchType <> BTypeDemandCategory) then
          FuelWord := GetFuelName(StaticGetExpressionI(BranchID, dDeviceDataFuelID))
        else
          FuelWord := _('energy');
        ScenRecord := GetScenario(StaticGetExpressionI(BranchID, dActivityDataCSEScenarioID));

        if IsCA(StaticGetExpressionI(BranchID, dActivityDataCSEScenarioID)) then
          ScWord := _('base year')
        else
          ScWord := ScenRecord.Abbrev;
        result := Format('per %s %s saved vs. %s', [UnitRecord.Abbrev, FuelWord, ScWord]);
      end;
    3:
      result := '';
  end;
  // case
end;


// -------------------------------------------------------------------------------------------------
//  Lists the result variables that exist for a branch in a scenario.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.GetValidResultVariablesforBranch(BranchID, ScenarioID: integer; var validResult: TLEAPResultList): boolean;

var
  FuelID, NumValid, BranchType, DMDMethod, ModuleID, ChildID: integer;
  ByLandType, IsWood, LoadCurveData, CapacityData, CostData, LSimple: boolean;
  FuelRec: TFuelRecord;

  // -----------------------------------------------------------------------------------------------
  //  Adds a result variable to the list, unless it is already there.
  // -----------------------------------------------------------------------------------------------
  procedure _AddResVar(const ResVarID: integer);

  var
    AlreadyInList: boolean;

  begin
    AlreadyInList := InIntegerArray(ResVarID, validResult);
    if not AlreadyInList then
      begin
        Inc(NumValid);
        SetLength(validResult, NumValid);
        validResult[NumValid - 1] := ResVarID;
      end;
  end;

begin
  BranchType := GetBranch(BranchID).BranchType;
  result := true;
  NumValid := 0;
  // Start from an empty list. A caller that asks in a loop passes the previous
  // branch's list back in, and _AddResVar's "already in the list" test then ran
  // against it: variables found there were skipped without being counted, and
  // the first one that was not found cut the list down to itself -- so the
  // skipped ones were lost. Which variables a branch lost depended on the branch
  // asked about before it. The regression save, which asks once per stored
  // result, left out a process's inputs that way. CGH 2026-11-13
  SetLength(validResult, 0);
  if gl.ShowTransformation and (BranchType in [BTypeModule, BTypeProcessCategory, BTypeProcess]) and (BranchID <> TransformationBranchID) then
    begin
      If BranchType = BTypeProcess then
        ModuleID := GetBranch(BranchID).GrandParentID
      else If BranchType = BTypeProcessCategory then
        ModuleID := GetParentID(BranchID)
      else If BranchType = BTypeTransmissionLine then
        ModuleID := GetBranch(BranchID).GrandParentID
      else If BranchType = BTypeTransmissionLineCategory then
        ModuleID := GetParentID(BranchID)
      else If BranchType = BTypeModule then
        ModuleID := BranchID
      else
        begin
          Assert(false, Format('Invalid branch type (%d) in GetValidResultVariablesforBranch', [BranchType]));
          Exit;
        end;
      LoadCurveData := ModuleHasLoadCurve(ModuleID);
      LSimple := StaticGetExpressionB(ModuleID, mDataLSimple);
      CapacityData := (not LSimple) and StaticGetExpressionB(ModuleID, ModuleLCapacityID);
      CostData := StaticGetExpressionB(ModuleID, ModuleLCostID);
      if (BranchType in [BTypeModule, BTypeProcessCategory, BTypeProcess]) then
        begin
          _AddResVar(TRNOutputResultID);
          _AddResVar(TRNOutputResultByInputID);
          _AddResVar(TRNInputResultID);
          // #356 (3): only where the module dispatches by time slice. Nothing is written for a
          // module without a load curve, so there would be nothing behind the result. See
          // WriteTimeSlicedInputs in TranCalc.
          if LoadCurveData and (not LSimple) and gl.ShowLoadShapes then
            _AddResVar(TRNInputResultTimeSlicedID);
          _AddResVar(TRNCapacityID);
          _AddResVar(TRNCapacityAddedID);
          _AddResVar(TRNCapacityRetiredID);
          if gl.showcosts then // and CostData then
            begin
              _AddResVar(CostOfProdnID);
              _AddResVar(InvestmentCostID);
              _AddResVar(SalesRevenueID);
            end;
          _AddResVar(TRNAvgEfficiencyID);
          _AddResVar(TRNAvgMaxCapFacID);
          _AddResVar(TRNActualCapFacID);
          _AddResVar(TRNEnergyGenerationID);
          _AddResVar(TRNPowerGenerationID);
          _AddResVar(CurtailedEnergyGenerationID);
          _AddResVar(CurtailedPowerGenerationID);
          _AddResVar(TRNModuleCostbalanceID);
          _AddResVar(GrossEnergyConsumptionID);
        end;
      if (BranchType in [BTypeModule]) then
        begin
          _AddResVar(TRNModuleRequirementsID);
          _AddResVar(TRNModulebalanceID);
          _AddResVar(TRNUnmetRequirementsID);
          _AddResVar(TRNModuleImportsID);
          _AddResVar(TRNModuleExportsID);
          _AddResVar(TRNReserveMarginID);
          _AddResVar(TRNRequiredReserveMarginID);
          _AddResVar(TRNLoadFactorID);
          _AddResVar(TRNPeakPowerRequirementsID);
          _AddResVar(TRNPowerRequirementsID);
          _AddResVar(TRNEnergyGenerationID);
          _AddResVar(TRNPowerGenerationID);
          _AddResVar(CurtailedEnergyGenerationID);
          _AddResVar(CurtailedPowerGenerationID);
        end;
    end
  else if gl.ShowTransformation and gl.NetworkFlows and (BranchType in [BTypeTransmissionLineCategory, BTypeTransmissionLine]) then
    begin
      _AddResVar(TransmissionLineCapacityID);
      _AddResVar(TransmissionCapacityAddedID);
      _AddResVar(TransmissionAnnualEnergyFlowID);
      _AddResVar(TransmissionPowerFlowID);
      _AddResVar(TransmissionEnergyFlowID);
    end
  else if BranchType in [BTypeDemandRoot, BTypeDemandCategory, BTypeDemandTechnology] then
    begin
      DMDMethod := GetBranch(BranchID).DMDMethod;
      if (BranchID = DemandBranchID) then
        begin
          // Demand has no method of its own. Its sectors can differ (say households by activity, transport
          // by stock turnover), so ask whether any of them is not by activity, not just the first.
          DMDMethod := dmActivity;
          for ChildID in GetBranch(BranchID).ChildID do
            if GetBranch(ChildID).DMDMethod <> dmActivity then
              begin
                DMDMethod := GetBranch(ChildID).DMDMethod;
                Break;
              end;
        end;
      _AddResVar(DMDFinalEnergyDemandID);
      if GetIsWritten(DMDUsefulEnergyDemandID, 0) then
        _AddResVar(DMDUsefulEnergyDemandID);
      if GetIsWritten(DMDCoProductionID, 0) then
        _AddResVar(DMDCoProductionID);
      if GetIsWritten(DMDPrimaryEnergyDemandID, 0) then
        _AddResVar(DMDPrimaryEnergyDemandID);
      if gl.ShowAffordability and GetBranch(BranchID).LAffordabilityBranch then
        begin
          _AddResVar(DMDAffordabilityEnergyCostID);
          _AddResVar(DMDAffordabilityIncomeID);
          _AddResVar(DMDAffordabilityAdditionalCustomerCostID);
          _AddResVar(DMDAffordabilityDeviceCostsID);
          _AddResVar(DMDAffordabilityUsageID);
        end;
      _AddResVar(DMDDevicesResultID);
      if (BranchID <> AreaBranchID) and (DMDMethod <> dmActivity) then
        begin
          _AddResVar(DMDStockResultID);
          _AddResVar(DMDSalesResultID);
          _AddResVar(DMDRetirementsResultID);
          _AddResVar(DMDScrappageResultID);
          _AddResVar(DMDDistanceDrivenResultID);
          _AddResVar(DMDAvgMileageResultID);
          _AddResVar(DMDMargMileageResultID);
          _AddResVar(DMDAvgFuelEconomyResultID);
          _AddResVar(DMDMargFuelEconomyResultID);
        end;
      if gl.showcosts then
        _AddResVar(InvestmentCostID);
      if gl.ShowLoadShapes then
        begin
          _AddResVar(DMDLoadShapePowerID);
          _AddResVar(DMDLoadShapeEnergyID);
        end;
      if gl.ShowEnvironment then
        begin
          _AddResVar(EnvDirectPlusIndirectGWP100ID);
          _AddResVar(EnvIndirectGWP100ID);
        end;
      _AddResVar(GrossEnergyConsumptionID);
    end
  else if gl.ShowStatDiffs and (BranchType in [BTypeStatDiff]) then
    _AddResVar(StatDiffResultID)
  else if gl.ShowStatDiffs and (BranchType in [BTypeStockChange]) then
    _AddResVar(StockChangeResultID)
  else if gl.ShowTransformation and ((BranchType in [BTypeResourceRoot, BTypeResource, BTypeLandType, BTypePrimaryCategory, BTypeSecondaryCategory, BTypeRSCLandType]) or (BranchID = ResourceBranchID)) then
    begin
      if BranchType <> BTypeRSCLandType then
        begin
          _AddResVar(RSCIndigProductionID);
          _AddResVar(RSCImportResultID);
          _AddResVar(RSCExportResultID);
          _AddResVar(RSCIndigRequirementsResultID);
          _AddResVar(RSCPrimarySupplyID);
          _AddResVar(RSCResourceStockResultID);
          _AddResVar(RSCSelfSufficiencyID);
          _AddResVar(RSCUnmetDemandID);
          if GetRegionalTradeAllowed(ScenarioID) and (gl.NumRegions > 1) then
            _AddResVar(RSCTradeFlowID); // #21: time-sliced NEMO inter-region fuel trade
        end;
      if gl.EnableExtractionAccounts and gl.ShowEnvironment then
        begin
          _AddResVar(EnvExtractionGWP100CO2ID);
          _AddResVar(EnvExtractionGWP20CO2ID);
          _AddResVar(EnvExtractionGWP500CO2ID);
        end;
      if gl.LandUseModeling and (BranchType in [BTypeResource, BTypeRSCLandType]) then
        begin
          if BranchType in [BTypeRSCLandType] then
            FuelID := StaticGetExpressionI(GetParentID(BranchID), ResourceDataFuelID)
          else
            FuelID := StaticGetExpressionI(BranchID, ResourceDataFuelID);
          FuelRec := GetFuel(FuelID);
          ByLandType := FuelRec.ByLandType;
          IsWood := (FuelRec.FuelTypeID = WoodFuelType);
          if ByLandType then
            begin
              If IsWood then
                begin
                  _AddResVar(LARRStocksID);
                  _AddResVar(LARRUnitIncrementID);
                  _AddResVar(LARRAnnualIncrementID);
                  _AddResVar(LARRUnitStocksID);
                  _AddResVar(LARRBiomassLandClearingID);
                  _AddResVar(LARRBiomassSuppliesID);
                  _AddResVar(LARRRequirementsID);
                  _AddResVar(LARRWoodlotStocksByVintageID);
                  _AddResVar(LARRHarvestByVintage);
                  _AddResVar(LARRLandByVintage);
                  _AddResVar(LARRIncrementByVintage);
                end
              else
                _AddResVar(LARRYieldID);
            end;
        end;
    end
  else if (BranchType in [BTypeLandRoot]) then
    begin
      _AddResVar(LARRLandAreaID);
      _AddResVar(LARRLandAreaConvertedID);
    end;
  if (BranchType in EffectResultBranchTypes) and (gl.ShowEnvironment or gl.IncNonEnergy) then
    begin
      _AddResVar(EnvGWP100CO2ID);
      _AddResVar(EnvGWP20CO2ID);
      _AddResVar(EnvGWP500CO2ID);
      _AddResVar(EnvEmissionID);
    end;
  if (BranchType in CostResultBranchTypes) and gl.showcosts and GetIsWritten(SocialCostID, 0) then
    _AddResVar(SocialCostID);
  if (BranchType in [BTypeAreaRoot, BTypeDemandRoot, BTypeTransformationRoot]) then
    begin
      _AddResVar(GrossEnergyConsumptionID);
      // #356: no longer optimization-only. The resource pass now produces this for every fuel,
      // year and scenario, so it is offered wherever time slices exist at all.
      if gl.ShowTransformation and gl.ShowLoadShapes then
        _AddResVar(RSCPrimarySupplyTimeSlicedID);
    end;
  if (BranchID = TransformationBranchID) then
    begin
      _AddResVar(TRNOutputResultID);
      _AddResVar(TRNOutputResultByInputID);
      _AddResVar(TRNInputResultID);
      if gl.ShowLoadShapes then
        _AddResVar(TRNInputResultTimeSlicedID); // #356 (3)
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Returns the highest dispatch period number given to any time slice.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.GetMaxDispatchPeriod: integer;

var
  q: TnxQuery;

begin
  q := TnxQuery.create(nil);
  try
    q.RequestLive := true;
    q.Close;
    q.database := datamodule1.nxDatabase;
    q.SQL.Clear;
    q.SQL.Add('SELECT Max(DispatchPeriod) as MAXPeriod FROM TimeSlices');
    q.Open;
    result := q.FieldByName('MAXPeriod').AsInteger;
    q.Close;
  finally
    q.free;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Returns the list of variables that exist at a branch in a scenario, from memory where it has
//  been worked out before.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.GetValidVariablesForBranch(BranchID, ScenarioID: integer; var validVariable: TVariableList): boolean;
// Every reference in every expression comes through here, nearly always for a list already
// remembered. Kept apart from BuildValidVariablesForBranch and free of string, array and record
// locals, whose setup and clean-up took more time than the look-up. CGH 2026-11-04

var
  ScenID, IX, sc: integer;

begin
  ScenID := ScenarioID;
  if ScenID < 0 then
    ScenID := GetFirstCalcScenarioID;
  if (BranchIXDictionary <> nil) and BranchIXDictionary.TryGetValue(BranchID, IX) then
    begin
      if IsCA(ScenID) then
        begin
          if BranchArray[IX].CAVarInit then
            begin
              validVariable := BranchArray[IX].CAVariable;
              result := true;
              Exit;
            end;
        end
      else
        for sc := 0 to High(BranchArray[IX].SCVarScenIDs) do
          if BranchArray[IX].SCVarScenIDs[sc] = ScenID then
            begin
              validVariable := BranchArray[IX].SCVarLists[sc];
              result := true;
              Exit;
            end;
    end;
  result := BuildValidVariablesForBranch(BranchID, ScenarioID, validVariable);
end;

// -------------------------------------------------------------------------------------------------
//  Works out the list of variables that exist at a branch in a scenario, from the branch's type,
//  its settings (such as its demand method or its module's options) and the scenario's settings,
//  and remembers it.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.BuildValidVariablesForBranch(BranchID, ScenarioID: integer; var validVariable: TVariableList): boolean;

var
  ScenID, ParentID, BranchIndex, uv, BType, NumAffordabilityFuels, FCount, SimMethod, VarID, BranchType, SY, FuelID, CostMethod, LossesMethod, LTBranchID, FirstSimYear, ModuleID, i, sc, BuildOrder, DispatchRuleID, dummy, DMDMethod, ResourceFuelID, RSCBranchID, ActivityUnit: integer;
  ProcIDs, TechBranches: TIntegerArray;
  FuelRec: TFuelRecord;
  LoadCurveData, LEndUseIntensity, LUsefulMethod, AnyUseShare, AnyUseHist, CostData, AllTransformationOptimized, IsOptimized, ModuleIsOptimized, IsTop, HasFinalBY, ShowOutputShares, HourlyOK, SeasonalOK, ShowAdditionSize, AreaAtRegion, IsWood, IsWoodlot, IsStorage, DMDOptimized,
    IsConnectionPoint, AnyHaveLoadShape: boolean;
  BranchRec, ParentRec, ModRec: TBranchData;

  // -----------------------------------------------------------------------------------------------
  //  Adds a variable to the list being built.
  // -----------------------------------------------------------------------------------------------
  procedure _AddVar(const VariableID: integer; const doit: boolean = true; IsVisTab: boolean = true; ResultsOnly: boolean = false);

  var
    NewItem: TVarInfo;

  begin
    if doit then
      begin
        NewItem.ID := VariableID;
        NewItem.IsVisible := IsVisTab;
        NewItem.ResultsOnly := ResultsOnly;
        if IsUserVar(VariableID) then
          NewItem.CatID := UserVarsVariableID
        else
          NewItem.CatID := GetVariable(VariableID).CategoryID;
        AddToVarList(validVariable, NewItem, -1, false);
      end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Says whether two lists of variables are the same.
  // -----------------------------------------------------------------------------------------------
  function _SameVarList(const A, B: TVariableList): boolean;

  var
    k: integer;

  begin
    result := Length(A) = Length(B);
    if result then
      for k := 0 to High(A) do
        if (A[k].ID <> B[k].ID) or (A[k].CatID <> B[k].CatID) or (A[k].IsVisible <> B[k].IsVisible) or (A[k].ResultsOnly <> B[k].ResultsOnly) then
          begin
            result := false;
            Exit;
          end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Remembers the list of variables for a branch and scenario, sharing one copy among the
  //  scenarios that give the same list.
  // -----------------------------------------------------------------------------------------------
  procedure _CacheScenarioVarList(const BranchIndex, ScenID: integer; const List: TVariableList);
  // Bug #430: remember the list under this scenario's ID. Most scenarios produce the same list as
  // some earlier one, so share that array instead of keeping a copy per scenario.

  var
    n, k: integer;

  begin
    n := Length(BranchArray[BranchIndex].SCVarScenIDs);
    SetLength(BranchArray[BranchIndex].SCVarScenIDs, n + 1);
    SetLength(BranchArray[BranchIndex].SCVarLists, n + 1);
    BranchArray[BranchIndex].SCVarScenIDs[n] := ScenID;
    BranchArray[BranchIndex].SCVarLists[n] := List;
    for k := 0 to n - 1 do
      if _SameVarList(BranchArray[BranchIndex].SCVarLists[k], List) then
        begin
          BranchArray[BranchIndex].SCVarLists[n] := BranchArray[BranchIndex].SCVarLists[k];
          break;
        end;
  end;

begin
  ScenID := ScenarioID;
  result := false;
  if ScenID < 0 then
    ScenID := GetFirstCalcScenarioID;
  SetLength(validVariable, 0);
  Assert((ScenID >= 0) or (ScenID = CheckedScenariosID), Format('Bad ScenarioID (%d) in GetValidVariablesForBranch', [ScenID]));
  BranchRec := GetBranch(BranchID);
  AllTransformationOptimized := GetAllTransformationOptimized(ScenID);
  if (BranchRec.BranchID = NoneBranchID) then
    begin
      // BetterMessageDlg(Mainfrm, Format(_('The referenced branch (ID=%d) was not found.'),[BranchID]), 'BranchNotFoundGetValidVa4rs', mtWarning, [mbOK], mbok, 0, '', _('Branch not found.'));
      Exit;
    end
  else
    begin
      BranchIndex := GetBranch(BranchID).index;
      BType := BranchRec.BranchType;
      If IsCA(ScenID) and BranchRec.CAVarInit then
        begin
          validVariable := BranchRec.CAVariable;
          result := true;
          Exit;
        end
      else if not IsCA(ScenID) then
        begin
          // Bug #430: the list depends on the scenario (module optimization, Use Addition Size, build order,
          // load shape method, regional trade...), so look it up by scenario ID rather than by optimization type
          for sc := 0 to High(BranchRec.SCVarScenIDs) do
            if BranchRec.SCVarScenIDs[sc] = ScenID then
              begin
                validVariable := BranchRec.SCVarLists[sc];
                result := true;
                Exit;
              end;
        end;
      result := true;
      ParentID := GetParentID(BranchID);
      GetExtraBranchInfo(BranchID, ParentID, BranchType, DMDMethod, LEndUseIntensity, IsTop);
      if BranchID = AnyBranchID then
        SetLength(validVariable, 0)
      else
        begin

          case BranchType of
            BTypeAreaRoot:
              begin
                _AddVar(IPCCGWPsID);
                _AddVar(EnergySystemOptimizationID, gl.ShowTransformation and gl.FastNEMOInstalled and (not IsCA(ScenID)));
                _AddVar(RegionalTradeAllowedID, gl.ShowTransformation and (gl.NumRegions > 1)); // #21
                _AddVar(RandomSeedID, (GetVariable(RandomSeedID).ID <> -1) and (not IsCA(ScenID))); // stochastic: the seed of this scenario's runs
              end;
            BTypeProcessDistribution, BTypeReqDistribution:
              begin
                _AddVar(NodalDistributonShareID, gl.ShowTransformation and gl.NetworkFlows and AllTransformationOptimized);
              end;
            BTypeTransmissionLineCategory:
              begin
                _AddVar(TransmissionSimTypeID, gl.ShowTransformation and gl.NetworkFlows and AllTransformationOptimized);
              end;
            BTypeTransmissionLine:
              begin
                if gl.ShowTransformation and gl.NetworkFlows and AllTransformationOptimized then
                  begin
                    ModuleID := GetBranch(BranchID).GrandParentID;
                    IsConnectionPoint := StaticGetExpressionB(ModuleID, TransmissionConnectionPointID);
                    if IsConnectionPoint then
                      begin
                        SimMethod := Trunc(GetResult(GetParentID(BranchID), TransmissionSimTypeID, FirstRegionID, ScenID, gl.FirstScenarioYear));
                        CostMethod := StaticGetExpressionI(ModuleID, TransmissionNetworkCostsMethID); // 0=total, 1=per unit distance, 2 per MW
                        LossesMethod := StaticGetExpressionI(ModuleID, TransmissionNetworkLossesMethID); // 0=efficiencies , 1=losses, 2=losses/unit distance

                        _AddVar(TransmissionLineReactanceID, (SimMethod = tnstDCOPF)); // Line reactance in Ohms (assuming a 1 MVA power base)

                        if SimMethod = tnstPipeline then
                          begin
                            _AddVar(TransmissionLossesID, (LossesMethod = tnltLosses)); // Transmission line losses (%)
                            _AddVar(TransmissionLossesPerDistanceID, (LossesMethod = tnltLossesPerDistance)); // Transmission line losses per unit distance (eg %/km)
                            _AddVar(TransmissionEfficiencyID, (LossesMethod = tnltEfficiency)); // Transmission line efficiency (%)
                          end;

                        _AddVar(TransmissionCapitalCostID, (CostMethod = tnctCostsTotal));
                        _AddVar(TransmissionCapitalCostPerCapacityID, (CostMethod = tnctCostsPerCapacity));
                        _AddVar(TransmissionCapitalCostPerDistanceID, (CostMethod = tnctCostsPerDistance));

                        _AddVar(TransmissionFixedOMCostID, (CostMethod = tnctCostsTotal));
                        _AddVar(TransmissionFixedOMCostPerCapacityID, (CostMethod = tnctCostsPerCapacity));
                        _AddVar(TransmissionFixedOMCostPerDistanceID, (CostMethod = tnctCostsPerDistance));

                        _AddVar(TransmissionVariableOMCostID, (CostMethod = tnctCostsTotal));
                        _AddVar(TransmissionVariableOMCostPerCapacityID, (CostMethod = tnctCostsPerCapacity));
                        _AddVar(TransmissionVariableOMCostPerDistanceID, (CostMethod = tnctCostsPerDistance));

                        _AddVar(TransmissionLineConstrucYearID); // Construction year of line (set to zero to endogenously determine whether to build line)
                        _AddVar(TransmissionLineLifetimeID); // Transmission line operational lifetime: used to retire both exogenously and endogenously
                        _AddVar(TransmissionLineInterestRateID); // Real interest rate used to amortize capital costs of transmission Lines built endogenously
                        _AddVar(TransmissionCapacityID); // The maximum power flow supported by the transmission line
                        _AddVar(TransmissionMaxAvailabilityID); // Trans line availability
                        _AddVar(TransmissionMinCapAddedID); // The min additions of trasmission capacity
                        _AddVar(TransmissionMaxCapAddedID); // The max additions of trasmission capacity
                      end;
                  end;
              end;
            BTypeResourceRoot, BTypeOutputCategory, BTypeFeedstockCategory, BTypeAuxCategory, BTypeProcessCategory, BTypeKeyAssumptionCategory, BTypeIndicatorCategory, BTypeStockChangeRoot, BTypeStatDiffRoot, BTypePrimaryCategory, BTypeSecondaryCategory, BTypeStatDiffPrimaryCategory,
              BTypeStatDiffSecondaryCategory, BTypeStockChangePrimaryCategory, BTypeStockChangeSecondaryCategory:
              begin
                result := false;
              end;
            BTypeEmissionConstraint:
              begin
                _AddVar(EmissionConstraintID, gl.IncludeEmissionConstraints);
                _AddVar(EmissionExternalityCostID, gl.showcosts and gl.ExternalityCosts);
              end;
            BTypeStatDiff:
              _AddVar(StatDiffID, gl.ShowTransformation and gl.ShowStatDiffs);
            BTypeStockChange:
              _AddVar(StockChangeID, gl.ShowTransformation and gl.ShowStatDiffs);
            BTypeAux:
              begin
                if gl.ShowTransformation then
                  begin
                    ModuleID := GetParentID(BranchID, 4);
                    CostData := StaticGetExpressionB(ModuleID, ModuleLCostID);
                    _AddVar(AuxFuelUseID);
                    _AddVar(FuelCostID, gl.showcosts and CostData);
                    _AddVar(FuelSourceID, AllTransformationOptimized);
                  end;
              end;
            BTypeFeedstock:
              begin
                if gl.ShowTransformation then
                  begin
                    ModuleID := GetParentID(BranchID, 4);
                    CostData := StaticGetExpressionB(ModuleID, ModuleLCostID);
                    _AddVar(FeedstockShareID);
                    _AddVar(FuelCostID, gl.showcosts and CostData);
                    _AddVar(FuelSourceID, AllTransformationOptimized);
                  end;
              end;
            BTypeIndicator:
              _AddVar(IndicatorID);
            BTypeKeyAssumption:
              _AddVar(DMDActivityLevelID);
            BTypeNonEnergy:
              if gl.IncNonEnergy then
                begin
                  _AddVar(NonEnergyPollutionID);
                  _AddVar(NonEnergyCostID, gl.showcosts);
                  _AddVar(GeographyID, gl.MapEmissions);
                end;
            BTypeDemandFuel:
              begin
                FuelID := GetFuelIDFromBranchID(BranchID);
                FuelRec := GetFuel(FuelID);
                _AddVar(DMDVehicleFuelShareID);
                if gl.ShowLoadShapes and (GetLoadShapeMethodFromFuelID(FuelID, ScenID) = YearlyShapeFromDemand) then
                  _AddVar(DMDLoadShapeID);
                if DMDMethod = dmTransport then
                  begin
                    _AddVar(DMDMargFuelEconomyID);
                    _AddVar(DMDFuelEconomyCorrectionID);
                    _AddVar(DMDAvgOnRoadFuelEconomyID, true, false);
                    _AddVar(DMDMileageCorrectionID);
                    _AddVar(DMDMargMileageID);
                    _AddVar(DMDAvgMileageID, true, false);
                    _AddVar(DMDFinalMileageID, true, false);
                  end
                else
                  begin
                    _AddVar(DMDMarginalIntensityID);
                    _AddVar(DMDUsageFactorID);
                  end;
                _AddVar(GeographyID, gl.MapEmissions);
              end;
            BTypeDMDPollution:
              begin
                BranchType := GetBranch(GetParentID(BranchID)).BranchType;
                if gl.ShowEnvironment then
                  begin
                    if (DMDMethod in [dmStock, dmTransport]) then
                      begin
                        _AddVar(AvgPollutionID, true, false);
                        _AddVar(MargPollutionID);
                      end
                    else
                      _AddVar(AvgPollutionID);
                  end;
              end;
            BTypeTRNPollution:
              _AddVar(AvgPollutionID, gl.ShowTransformation and gl.ShowEnvironment);
            BTypeDemandCategory:
              begin
                BranchRec := GetBranch(BranchID);
                LUsefulMethod := BranchRec.LEndUseIntensity and BranchRec.LUsefulMethod;
                ActivityUnit := GetBranch(BranchID).UnitID;
                HasFinalBY := GetBranch(BranchID).LFinalBaseYear;
                DMDOptimized := BranchRec.LUsefulMethod and BranchRec.LEndUseIntensity and AllTransformationOptimized;
                If DMDOptimized then
                  _AddVar(DMDOptimizeDevicesID);
                if gl.ShowAffordability and GetBranch(BranchID).LAffordabilityBranch then
                  begin
                    FCount := 0;
                    for i := 0 to High(gl.AffordabilityFuels) do
                      begin
                        VarID := DMDFuelPriceBaseID + i;
                        FuelID := VariableArray[GetVariable(VarID).index].AffordabilityFuelID;
                        NumAffordabilityFuels := CountDemandBranchesBelowBranch(BranchID, FuelID, -1, TechBranches, false);
                        _AddVar(DMDFuelPriceBaseID + i, NumAffordabilityFuels > 0);
                        Inc(FCount);
                      end;
                    _AddVar(AffordabilityIncomeID);
                    _AddVar(CustomerCostsID);
                  end;
                if gl.showcosts then
                  begin
                    _AddVar(DMDCostID, not DMDOptimized);
                    _AddVar(DMDCostForExID, gl.ShowForEx and (not DMDOptimized));
                    _AddVar(DMDTotalFinalEnergyID, true, false);
                  end;
                if gl.TopDownSalesData and (BranchID <> DemandBranchID) and (BranchID <> AreaBranchID) and HasStockMethodbelow(BranchID) then
                  begin
                    if (GetParentID(BranchID) <> DemandBranchID) then
                      begin
                        _AddVar(DMDSalesShareID);
                        _AddVar(DMDStockShareID, IsCA(ScenID));
                      end;
                    _AddVar(DMDSalesID, true);
                    _AddVar(DMDStockID, IsCA(ScenID) and (GetParentID(BranchID) = DemandBranchID));
                    _AddVar(DMDStockCalcID, true, false);
                    _AddVar(DMDRetirementsID, true, false);
                  end;
                if DMDMethod = dmActivity then
                  begin
                    _AddVar(DMDTotalActivityID, true, false);
                    if (not LEndUseIntensity) then
                      _AddVar(DMDActivityLevelID)
                    else if LEndUseIntensity and (not LUsefulMethod) then
                      begin
                        _AddVar(DMDActivityLevelID);
                        _AddVar(DMDEnergyIntensityID);
                      end
                    else if LUsefulMethod then
                      begin
                        _AddVar(DMDActivityLevelID);
                        if IsCA(ScenID) then
                          begin
                            if HasFinalBY then
                              begin
                                _AddVar(DMDEnergyIntensityID);
                                _AddVar(DMDUsefulEnergyIntensityID, true, false);
                              end
                            else
                              begin
                                _AddVar(DMDUsefulEnergyIntensityID);
                                _AddVar(DMDEnergyIntensityID, true, false);
                              end;
                          end
                        else
                          _AddVar(DMDUsefulEnergyIntensityID);
                        // Shown when a fuel below takes its shape from demand: the calculation then
                        // reads this branch's Load Shape for that fuel. Bug #347 tested instead that
                        // every fuel below had a load shape, which hid the variable whenever one
                        // sibling fuel (say wood) had none. Bug #434. CGH 2026-09-12
                        // Also shown when the branch's devices are optimized in this scenario and its
                        // useful demand is time-sliced in NEMO (every fuel below has a load shape):
                        // NEMO then takes this branch's Load Shape as the demand profile of the useful
                        // demand fuel, whatever the fuels' System Load Shapes say. Bug 535. CGH 2026-11-03
                        if gl.ShowLoadShapes and (UsefulDemandTakesShapeFromDemand(BranchID, ScenID) or
                          (DMDOptimized and GetIsDemandBranchOptimized(BranchID, ScenID, FirstRegionID) and UsefulDemandIsTimeSliced(BranchID))) then
                          _AddVar(DMDLoadShapeID);
                      end;
                  end;
              end;
            BTypeDemandTechnology:
              begin
                DMDMethod := GetBranch(BranchID).DMDMethod;
                ParentID := GetParentID(BranchID);
                ParentRec := GetBranch(ParentID);
                LEndUseIntensity := GetEUI(ParentID);
                LUsefulMethod := LEndUseIntensity and GetBranch(ParentID).LUsefulMethod;
                HasFinalBY := GetBranch(ParentID).LFinalBaseYear;
                FuelID := GetFuelIDFromBranchID(BranchID);
                FuelRec := GetFuel(FuelID);
                // The device's optimizer variables depend on the parent's Optimize Devices in THIS scenario
                // (the list is cached per scenario, so different scenarios can show different tabs).
                DMDOptimized := ParentRec.LUsefulMethod and ParentRec.LEndUseIntensity and AllTransformationOptimized and GetIsDemandBranchOptimized(ParentID, ScenID, FirstRegionID);
                if gl.ShowLoadShapes and (not(DMDMethod in [dmActivitySliced, dmActivityPowerSliced, dmTotalSliced, dmTotalPowerSliced])) and (GetLoadShapeMethodFromFuelID(FuelID, ScenID) = YearlyShapeFromDemand) and (not LUsefulMethod) then
                  _AddVar(DMDLoadShapeID);
                if DMDOptimized then
                  begin
                    _AddVar(DMDMinShareID);
                    _AddVar(DMDMaxShareID);
                    _AddVar(DMDLifetimeID);
                    _AddVar(DMDInterestRateID, gl.showcosts);
                    _AddVar(DMDExogDevicesID);
                    _AddVar(DMDMinDeviceAdditionsID);
                    _AddVar(ProcessMinUtilizationID);
                    _AddVar(ProcessMaxAvailabilityID);
                    _AddVar(DMDMaxDeviceAdditionsID);
                    _AddVar(DMDMinDevicesID);
                    _AddVar(DMDMaxDevicesID);
                    _AddVar(DMDUnitCapacityID);
                    _AddVar(DMDCapitalCostID, gl.showcosts);
                    _AddVar(DMDCapForExID, gl.showcosts and gl.ShowForEx);
                    _AddVar(DMDVarOMCostID, gl.showcosts);
                    _AddVar(DMDFixOMForExID, gl.showcosts and gl.ShowForEx);
                    _AddVar(DMDFixedOMCostID, gl.showcosts);
                    _AddVar(DMDVarOMForEXID, gl.showcosts and gl.ShowForEx);
                  end
                else
                  begin
                    _AddVar(DMDCostID, gl.showcosts);
                    _AddVar(DMDCostForExID, gl.showcosts and gl.ShowForEx);
                  end;
                _AddVar(DMDTotalFinalEnergyID, not (DMDMethod in [dmTransport, dmStock]), false);
                if DMDMethod in [dmActivity] then
                  begin
                    _AddVar(DMDTotalActivityID, true, false);
                    if LEndUseIntensity and (not LUsefulMethod) then
                      begin
                        _AddVar(DMDFuelShareID);
                        _AddVar(DMDEnergyIntensityID, true, false);
                        _AddVar(DMDEfficiencyID, gl.SystemWideUseful);
                      end
                    else if LUsefulMethod then
                      begin
                        _AddVar(DMDEfficiencyID);
                        if IsCA(ScenID) then
                          begin
                            _AddVar(DMDActivityLevelID, not HasFinalBY);
                            _AddVar(DMDFuelShareID, HasFinalBY);
                            _AddVar(DMDCoProductEfficiencyID, StaticGetExpressionI(BranchID, dDeviceDataCoProductFuelID) >= 0);
                            _AddVar(DMDEnergyIntensityID, true, false);
                          end
                        else
                          begin
                            _AddVar(DMDActivityLevelID);
                            _AddVar(DMDCoProductEfficiencyID, StaticGetExpressionI(BranchID, dDeviceDataCoProductFuelID) >= 0);
                          end;
                      end
                    else
                      begin
                        _AddVar(DMDActivityLevelID);
                        _AddVar(DMDEnergyIntensityID);
                        _AddVar(DMDEfficiencyID, gl.SystemWideUseful);
                      end;
                    _AddVar(GeographyID, gl.MapEmissions);
                  end
                else if DMDMethod in [dmTotal] then
                  begin
                    _AddVar(DMDTotalEnergyID);
                    _AddVar(GeographyID, gl.MapEmissions);
                    _AddVar(DMDEfficiencyID, gl.SystemWideUseful);
                  end
                else if DMDMethod in [dmTotalSliced] then
                  begin
                    _AddVar(DMDTotalEnergyTimeSlicedID);
                    _AddVar(GeographyID, gl.MapEmissions);
                    _AddVar(DMDEfficiencyID, gl.SystemWideUseful);
                  end
                else if DMDMethod in [dmTotalPowerSliced] then
                  begin
                    _AddVar(DMDTotalPowerTimeSlicedID);
                    _AddVar(GeographyID, gl.MapEmissions);
                    _AddVar(DMDEfficiencyID, gl.SystemWideUseful);
                  end
                else if DMDMethod in [dmActivitySliced] then
                  begin
                    _AddVar(DMDTotalActivityID, true, false);
                    _AddVar(DMDActivityLevelID);
                    _AddVar(DMDEnergyIntensityTimeSlicedID);
                    _AddVar(GeographyID, gl.MapEmissions);
                    _AddVar(DMDEfficiencyID, gl.SystemWideUseful);
                  end
                else if DMDMethod in [dmActivityPowerSliced] then
                  begin
                    _AddVar(DMDTotalActivityID, true, false);
                    _AddVar(DMDActivityLevelID);
                    _AddVar(DMDPowerIntensityTimeSlicedID);
                    _AddVar(GeographyID, gl.MapEmissions);
                    _AddVar(DMDEfficiencyID, gl.SystemWideUseful);
                  end
                else if DMDMethod in [dmTransport, dmStock] then
                  begin
                    if gl.TopDownSalesData then
                      begin
                        _AddVar(DMDSalesShareID);
                        _AddVar(DMDStockShareID, IsCA(ScenID));
                        _AddVar(DMDFirstSalesYearID, IsCA(ScenID));
                        _AddVar(DMDScrappageID);
                        _AddVar(DMDMaxScrappageFractionID);
                        _AddVar(DMDPercentScrappedReplacedID);
                        _AddVar(DMDStockID, true, false);
                        _AddVar(DMDSalesID, true, false);
                        _AddVar(DMDRetirementsID, true, false);
                      end
                    else
                      begin
                        _AddVar(DMDStockID, IsCA(ScenID));
                        _AddVar(DMDFirstSalesYearID, IsCA(ScenID));
                        _AddVar(DMDSalesID);
                        _AddVar(DMDScrappageID);
                        _AddVar(DMDMaxScrappageFractionID);
                        _AddVar(DMDPercentScrappedReplacedID);
                        _AddVar(DMDRetirementsID, true, false);
                      end;
                    _AddVar(DMDEfficiencyID, gl.SystemWideUseful);
                  end;
              end;
            BTypeModule:
              begin
                if gl.ShowTransformation then
                  begin
                    ModRec := GetBranch(BranchID);
                    LoadCurveData := ModuleHasLoadCurve(BranchID);
                    SY := iif(IsCA(ScenID), gl.BaseYear, gl.FirstScenarioYear);
                    ModuleIsOptimized := GetModuleIsOptimized(BranchID, ScenID, false);
                    IsOptimized := AllTransformationOptimized or ModuleIsOptimized;
                    if ModRec.CapacityData then
                      begin
                        AnyHaveLoadShape := AnyOutputsHaveLoadShape(ModRec.BranchID);
                        if (IsOptimized and AnyHaveLoadShape) or (not ModRec.EndogReserveMargin) then
                          _AddVar(LShpPlanningReserveMarginID);
                        _AddVar(LShpPeakLoadRatioID, AnyHaveLoadShape);
                        _AddVar(LShpRenewableTargetID, IsOptimized);
                      end;
                    if gl.showcosts and ModRec.CostData then
                      begin
                        _AddVar(ModuleCostID);
                        _AddVar(ModuleCostForExID, gl.ShowForEx);
                      end;
                    if (not IsCA(ScenID)) and (not ModRec.LSimple) then
                      begin
                        _AddVar(ModuleOptimizationID, not AllTransformationOptimized);
                        _AddVar(ModuleUseAdditionSizeMIPID, IsOptimized);
                      end;
                  end;
              end;
            BTypeProcess:
              begin
                if gl.ShowTransformation then
                  begin
                    if BranchID = 0 then
                      ModuleID := GetParentID(ParentID)
                    else
                      ModuleID := GetBranch(BranchID).GrandParentID;
                    ModRec := GetBranch(ModuleID);
                    LoadCurveData := ModuleHasLoadCurve(ModuleID);
                    SY := iif(IsCA(ScenID), gl.BaseYear, gl.FirstScenarioYear);
                    ModuleIsOptimized := ModRec.CapacityData and GetModuleIsOptimized(ModuleID, ScenID, false);
                    IsOptimized := (not IsCA(ScenID)) and (AllTransformationOptimized or ModuleIsOptimized);
                    ShowAdditionSize := ModRec.CapacityData and IsOptimized and (Trunc(GetResult(ModuleID, ModuleUseAdditionSizeMIPID, FirstRegionID, ScenID, gl.FirstScenarioYear)) <> 0);
                    _AddVar(ProcessCoProductEfficiencyID, ModRec.LCoProductData);
                    _AddVar(ProcessDispatchRuleID, (Not ModRec.LSimple) and (not IsOptimized));
                    _AddVar(GeographyID, gl.MapEmissions);
                    AnyUseShare := false;
                    AnyUseHist := false;
                    ProcIDs := GetChildIDArray(GetParentID(BranchID));
                    _AddVar(ProcessOptimizedNewCapacityID, IsOptimized);
                    _AddVar(ProcessRPSQualifiedID, IsOptimized and ModRec.CapacityData);
                    _AddVar(ProcessLifetimeID, IsOptimized or ModRec.CapacityData);
                    _AddVar(ProcessMaximumProductionID, IsOptimized);
                    _AddVar(ProcessMinimumProductionID, IsOptimized);
                    _AddVar(ProcessMinimumProductionShareID, IsOptimized);
                    _AddVar(ProcessMaximumProductionShareID, IsOptimized);
                    if not ModRec.CapacityData then
                      AnyUseShare := true
                    else
                      begin
                        _AddVar(ProcessInterestRateID);
                        _AddVar(ProcessMinCapacityID, IsOptimized);
                        _AddVar(ProcessMaxCapacityID, IsOptimized);
                        _AddVar(ProcessMaxAdditionID, IsOptimized);
                        _AddVar(ProcessMinAdditionID, IsOptimized);
                        _AddVar(ProcessExogCapacityID);
                        _AddVar(ProcessMaxAvailabilityID);
                        _AddVar(ProcessMinUtilizationID);
                        _AddVar(ProcessCapacityCreditID);
                        _AddVar(ProcessAdditionSizeID, ShowAdditionSize);
                        _AddVar(ProcessIsDispatchableID, IsCA(ScenID));
                        if not IsOptimized then
                          begin
                            _AddVar(ProcessEndogCapacityID);
                            _AddVar(ProcessMeritOrderID, LoadCurveData);
                            _AddVar(ProcessFirstSimYearID);
                            for i := 0 to High(ProcIDs) do
                              begin
                                BuildOrder := SafeStrToInt(GetExpression(ProcIDs[i], ProcessBuildOrderID, FirstRegionID, ScenID, dummy, dummy));
                                _AddVar(ProcessMaxBuildSizeID, BuildOrder > 0);
                              end;
                          end;
                        for i := 0 to High(ProcIDs) do
                          begin
                            try
                              DispatchRuleID := Trunc(GetResult(ProcIDs[i], ProcessDispatchRuleID, FirstRegionID, ScenID, iif(IsCA(ScenID), gl.BaseYear, gl.FirstScenarioYear)));
                              FirstSimYear := Trunc(GetResult(ProcIDs[i], ProcessFirstSimYearID, FirstRegionID, CurrentAccountsID, gl.BaseYear));
                            Except
                              on E: Exception do
                                begin
                                  DispatchRuleID := NDRMeritOrder;
                                  FirstSimYear := gl.BaseYear;
                                end;
                            end;
                            IsStorage := GetBranch(ProcIDs[i]).IsStorageProcess;
                            if IsStorage then
                              begin
                                _AddVar(ProcessMinChargeID);
                                _AddVar(ProcessStartingChargeID, IsCA(ScenID));
                                _AddVar(ProcessFullLoadHoursID);
                                if IsCA(ScenID) then
                                  begin
                                    HourlyOK := (gl.TSConfigArray[0] <> tsc8760Hours) and (not((gl.TSConfigArray[2] = tscNoHourly)));
                                    SeasonalOK := (gl.TSConfigArray[0] <> tsc8760Hours) and (not((gl.TSConfigArray[0] = tscYear) and (gl.TSConfigArray[1] = tscNoHourly)));
                                    _AddVar(ProcessAnnualStorageCarryoverID);
                                    _AddVar(ProcessSeasonalStorageCarryOverID, SeasonalOK);
                                    _AddVar(ProcessHourlyStorageCarryoverID, HourlyOK);
                                  end;
                              end
                            else
                              begin
                                if (DispatchRuleID in [NDRPercentShare]) then
                                  AnyUseShare := true;
                                if (FirstSimYear > gl.BaseYear) then
                                  AnyUseHist := true;
                              end;
                          end;
                      end;

                    _AddVar(ProcessShareID, (not ModRec.LSimple) and (not IsOptimized) and AnyUseShare);
                    _AddVar(ProcessHistoricalProductionID, ModRec.CapacityData and (not IsOptimized) and (AnyUseHist or (High(ProcIDs) = 0)) or (BranchID = 0));
                    if ModRec.EfficiencyMethod = efmEfficiency then
                      _AddVar(ProcessEfficiencyID);
                    if ModRec.EfficiencyMethod = efmLosses then
                      _AddVar(ProcessLossesID);
                    if ModRec.EfficiencyMethod = efmHeatRate then
                      _AddVar(ProcessHeatRateID);
                    if ModRec.CostData and gl.showcosts then
                      begin
                        _AddVar(ProcessVariableOMCostID);
                        _AddVar(ProcessVarOMForExID, gl.ShowForEx);
                        if ModRec.CapacityData then
                          begin
                            _AddVar(ProcessCapitalCostID);
                            _AddVar(ProcessStrandedCostID);
                            _AddVar(ProcessSalvageValueID);
                            _AddVar(ProcessCapForExID, gl.ShowForEx);
                            _AddVar(ProcessFixedOMCostID);
                            _AddVar(ProcessFixOMForExID, gl.ShowForEx);
                          end;
                      end;
                  end;
              end;
            BTypeExtractionEnvLoading:
              begin
                _AddVar(ExtractionLoadingID, gl.EnableExtractionAccounts);
              end;
            BTypeLandCategory:
              begin
                if gl.ShowTransformation and gl.LandUseModeling and IsCA(ScenID) then
                  begin
                    AreaAtRegion := (GetResult(BranchID, LandAreaByRegionMethodID, FirstRegionID, CurrentAccountsID, gl.BaseYear) <> 0);
                    _AddVar(LandAreaByRegionMethodID);
                    _AddVar(RegionLandAreaID, AreaAtRegion);
                  end;
              end;
            BTypeLandConv:
              begin
                if gl.ShowTransformation and gl.LandUseModeling then
                  begin
                    _AddVar(LCConvertedAreaID); // EXP area converted
                    _AddVar(LCClearStocksID); // EXP Percent of stock cleared on conversion
                  end;
              end;
            BTypeLoadShape:
              begin
                if gl.IncludeDemand and gl.ShowLoadShapes then
                  _AddVar(LShpSystemYearlyShapeID);
              end;
            BTypeLandType:
              begin
                if gl.ShowTransformation and gl.LandUseModeling and IsCA(ScenID) then
                  begin
                    LTBranchID := GetParentID(BranchID, 1); // go one up to get parent "land types" branch
                    AreaAtRegion := (GetResult(LTBranchID, LandAreaByRegionMethodID, FirstRegionID, CurrentAccountsID, gl.BaseYear) <> 0);
                    _AddVar(LandTypeLandAreaID, not AreaAtRegion and IsCA(ScenID));
                    _AddVar(LandAreaShareID, AreaAtRegion and IsCA(ScenID));
                  end;
              end;
            BTypeRegionalImport:
              begin
                // The regional-import-fraction method is the SIMULATION-side way of specifying inter-region
                // trade of a Transformation output fuel. In energy-system optimization scenarios trade is
                // decided by NEMO (see RSCTradingAllowed on resources), so hide the fraction there. Mirrors
                // the RscInAreaImport/ExportFraction guard in the BTypeResource case below.
                if gl.ShowTransformation and (gl.NumRegions > 1) and GetRegionalTradeAllowed(ScenID) and (not AllTransformationOptimized) then
                  _AddVar(RegionalImportFractionID);
              end;

            BTypeRSCLandType:
              begin
                if gl.ShowTransformation and gl.LandUseModeling then
                  begin
                    RSCBranchID := GetParentID(BranchID, 1); // go one up to get resource (fuel)
                    ResourceFuelID := GetFuelIDFromBranchID(RSCBranchID);
                    FuelRec := GetFuel(ResourceFuelID);
                    if (FuelRec.ByLandType) and (not(FuelRec.FuelTypeID in SecondaryFuelTypes)) then
                      begin
                        IsWood := (FuelRec.FuelTypeID in [WoodFuelType]);
                        _AddVar(RscLTManagementPracticeID, IsWood and IsCA(ScenID));
                        IsWoodlot := IsWood and (GetResult(BranchID, RscLTManagementPracticeID, FirstRegionID, CurrentAccountsID, gl.BaseYear) <> wmpOtherForestry);
                        if (not IsWoodlot) then
                          begin
                            _AddVar(RscAccessFractionID, IsWood and IsCA(ScenID));
                            // Accessibility fraction for a given landtype/fuel (constant)
                            _AddVar(RscLTAccesibleStockID, IsWood and IsCA(ScenID)); // base year standing wood stock (forest method)
                            _AddVar(RscLTInaccesibleStockID, IsWood and IsCA(ScenID)); // base year standing wood stock (forest method)
                          end;
                        _AddVar(RscLTAnnualIncrementID, IsWood); // EXP annual increment of wood stocks (typically (tonnes/ha or m3/ha) FOREST or WOODLOT method
                        if IsWoodlot and IsCA(ScenID) then
                          begin
                            _AddVar(RscLTPercentHarvestedID, IsWood); // EXP Fraction Harvested (for woodlot method )exp
                            _AddVar(RscLTBaseYearWoodlotStockID, IsWood); // base year strarting stock
                          end;
                        if (not IsWoodlot) then
                          begin
                            _AddVar(RscLTMaxStockID, IsWood); // EXP Max value of  stock (t/ha)
                            _AddVar(RscLTMinStockID, IsWood); // EXP Min value of  stock (t/ha)
                            _AddVar(RscLTCuttingOrderID, IsWood); // Cutting Order (group)
                          end;
                        _AddVar(RscLTYieldID, not IsWood); // Yield [GJ/ha for non-wood renewables inc biomass and solar/wind]
                      end;
                  end;
              end;
            BTypeResource:
              begin
                if gl.ShowTransformation then
                  begin
                    RSCBranchID := BranchID;
                    ResourceFuelID := GetFuelIDFromBranchID(RSCBranchID);
                    FuelRec := GetFuel(ResourceFuelID);
                    if FuelRec.ID <> -1 then
                      begin
                        _AddVar(RscImportsID, not AllTransformationOptimized);
                        _AddVar(RscExportsID);
                        _AddVar(RscUnmetRequirementsID);
                        _AddVar(RscAdditionsID, (FuelRec.FuelTypeID in FossilResourceTypes) and not FuelRec.ByLandType);
                        // In-area import/export fractions are the SIMULATION-side trade accounting; in energy-system
                        // optimization the trade is decided by NEMO (see Trading Allowed below), so hide them there.
                        _AddVar(RscInAreaExportFractionID, (gl.NumRegions > 1) and GetRegionalTradeAllowed(ScenID) and FuelRec.TradedInArea and (not AllTransformationOptimized));
                        _AddVar(RscInAreaImportFractionID, (gl.NumRegions > 1) and GetRegionalTradeAllowed(ScenID) and FuelRec.TradedInArea and (not AllTransformationOptimized));
                        _AddVar(RSCTradingAllowedID, (gl.NumRegions > 1) and GetRegionalTradeAllowed(ScenID) and AllTransformationOptimized);
                        if (FuelRec.FuelTypeID in FossilResourceTypes) and IsCA(ScenID) and (not FuelRec.ByLandType) then
                          _AddVar(RscStockID);
                        _AddVar(RSCMaxProductionID, (not (FuelRec.FuelTypeID in SecondaryFuelTypes)) and (not FuelRec.ByLandType));
                        _AddVar(RSCMinProductionID, (not (FuelRec.FuelTypeID in SecondaryFuelTypes)) and (not FuelRec.ByLandType));
                        // end;
                        _AddVar(RSCMinimumImportsID, AllTransformationOptimized);
                        _AddVar(RSCMaximumImportsID, AllTransformationOptimized);
                        if gl.ShowLoadShapes and (GetLoadShapeBranchFromFuelID(FuelRec.ID).BranchID <> NoneBranchID) then
                          _AddVar(RScExportLoadShapeID);
                        if gl.showcosts then
                          begin
                            _AddVar(RscIndigCostID, (not FuelRec.ByLandType));
                            _AddVar(RscSecProdCostID, gl.CostBenBoundaryModule <> EntireSystemCB);
                            _AddVar(RscExportCostID);
                            _AddVar(RscImportCostID);
                            // Shown in every scenario, including energy system optimization. The unmet quantity
                            // is zero there, so the cost always comes out as zero, but the engine reads this
                            // variable on every path regardless - only the display was hidden. Showing the
                            // Unmet Requirements rule while hiding its price made the variable look lost.
                            // CGH 2026-09-01
                            _AddVar(RscUnmetCostID);
                          end;
                      end;
                  end;
              end;
            BTypeOutput:
              begin
                if gl.ShowTransformation then
                  begin
                    ModuleID := GetBranch(BranchID).GrandParentID;
                    ModRec := GetBranch(ModuleID);
                    ModuleIsOptimized := ModRec.CapacityData and GetModuleIsOptimized(ModuleID, ScenID, false);
                    IsOptimized := (not IsCA(ScenID)) and (AllTransformationOptimized or ModuleIsOptimized);
                    ShowOutputShares := (not StaticGetExpressionB(ModuleID, mDataEndogOutputShares)) or IsOptimized;
                    if (not IsOptimized) then
                      begin
                        _AddVar(OutputShortfallRuleID, IsOptimized or ModRec.CapacityData);
                        _AddVar(OutputSurplusRuleID, IsOptimized or ModRec.CapacityData);
                      end;
                    if ((not ModRec.LSimple) and ModRec.CapacityData) and (not IsOptimized) then
                      begin
                        // these can now vary by scenario
                        _AddVar(OutputSurplusRuleID, IsOptimized);
                        _AddVar(OutputUsageRuleID);
                        _AddVar(OutputIsPriorityID, ShowOutputShares);
                      end;
                    _AddVar(OutputShareID, ShowOutputShares);
                    if (not IsOptimized) then
                      begin
                        _AddVar(OutputImportsID);
                        _AddVar(OutputExportsID);
                        if GetRegionalTradeAllowed(ScenID) and (gl.NumRegions > 1) then
                          _AddVar(OutputHasRegionalImportsID, IsCA(ScenID));
                      end;
                    if ModRec.CostData and gl.showcosts then
                      _AddVar(OutputPriceID);
                  end;
              end;
          end;
          for uv := 0 to High(UserVars) do
            if TestUV(BranchID, ParentID, UserVars[uv].ID, ScenID) then
              _AddVar(UserVars[uv].ID);
        end;

      If IsCA(ScenID) then
        begin
          BranchArray[BranchIndex].CAVariable := validVariable;
          BranchArray[BranchIndex].CAVarInit := true;
        end
      else
        _CacheScenarioVarList(BranchIndex, ScenID, validVariable);
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Says whether a variable exists at a branch in a scenario.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.IsValidLEAPVar(BranchID, ScenarioID, TheVarID: integer): boolean;

var
  v: integer;
  validVariable: TVariableList;

begin
  result := false;
  GetValidVariablesForBranch(BranchID, ScenarioID, validVariable);
  for v := 0 to High(validVariable) do
    begin
      if validVariable[v].ID = TheVarID then
        begin
          result := true;
          Exit;
        end;
    end;
end;


procedure Tdatamodule1.TEDTreeTableAfterDelete(DataSet: TDataSet);
begin
  MarkAllChanged('TEDTreeTableDelete');
end;

procedure Tdatamodule1.TEDTreeTableAfterPost(DataSet: TDataSet);
begin
  MarkAllChanged('TEDTreeTablePost');
end;

// -------------------------------------------------------------------------------------------------
//  Gives a new technology in the Technology and Environmental Database the next free ID.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.TEDTreeTableNewRecord(DataSet: TDataSet);
begin
  DataSet.FieldByName(TechIDString).AsInteger := 1 + GetMaxID(TechIDString, 'TEDTechdata');
  MarkAllChanged('TEDTreeTableNewRecord');
end;

// -------------------------------------------------------------------------------------------------
//  After a constant is deleted, marks the results as out of date and reloads the list of constants.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.ConstantsTableAfterDelete(DataSet: TDataSet);
begin
  MarkAllChanged('ConstantsTableDelete');
  BranchesCached := false; // else InitBranches keeps the old constant list
  InitBranches;
  RefreshExpressionConstants;
end;

// -------------------------------------------------------------------------------------------------
//  After a constant is saved, marks the results as out of date unless only its name or notes
//  changed, and keeps the look-up of names up to date.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.ConstantsTableAfterPost(DataSet: TDataSet);
begin
  // #110 r3: renaming a constant or editing its description (Notes), and defining a new constant, do
  // not affect results (nothing references it yet / the name is just a label). Editing the Value field
  // (not in the cosmetic set) still recalcs. InitBranches/AddNametoSet2 keep name lookups current.
  if not gl.CosmeticEditOnly then
    MarkAllChanged('ConstantsTablePost');
  gl.CosmeticEditOnly := false;
  datamodule1.AddNametoSet2(DataSet, 'ID', 'Name');
  // Expressions hold a constant compiled as its ID (@Cnnnn) and show it through ExpConstantArray,
  // so the list must be rebuilt from the table: InitBranches reloads ConstArray only when the
  // cache is cleared. Before this the API's rename showed the old name until the area was
  // reopened (the Constants screen rebuilt the list only when it closed). CGH 2026-10-18
  BranchesCached := false;
  InitBranches;
  RefreshExpressionConstants;
end;


// -------------------------------------------------------------------------------------------------
//  Gives a new constant the next free ID.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.ConstantsTableNewRecord(DataSet: TDataSet);
begin
  DataSet.FieldByName('ID').AsInteger := 1 + GetMaxID('ID', 'Constants');
  // #110 r3: a brand-new constant is inert until referenced - no recalc on insert.
end;


procedure Tdatamodule1.TEDEnvDataAfterPost(DataSet: TDataSet);
begin
  MarkAllChanged('TEDEnvDataPost');
end;

// -------------------------------------------------------------------------------------------------
//  After a reference is deleted, marks the area as changed. References are documentation, so
//  results stay valid.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.RefsTableAfterDelete(DataSet: TDataSet);
begin
  MasterStructure.Edit;
  MasterStructure.Post;
  gl.ResultsChanged := true; // #110: references are documentation - mark dirty for save, but no recalc
end;

// -------------------------------------------------------------------------------------------------
//  After a reference is saved, marks the area as changed. References are documentation, so results
//  stay valid.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.RefsTableAfterPost(DataSet: TDataSet);
begin
  MasterStructure.Edit;
  MasterStructure.Post;
  gl.ResultsChanged := true; // #110: references are documentation - mark dirty for save, but no recalc
end;

// -------------------------------------------------------------------------------------------------
//  Refuses to link a reference to a branch that it is already linked to.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.BranchRefsBeforePost(DataSet: TDataSet);
// #282: BranchRefs' primary key is (BranchID, RefID). Retargeting a reference link via the notes-view
// lookup combo edits RefID; if the new RefID is already linked to the same branch the post duplicates the
// key and NexusDB raised an EnxDatabaseError key violation (surfacing as a crash on shutdown when the edit
// posted). Refuse the duplicate here with a friendly message instead. Covers every path that posts a
// BranchRef (combo edit, Add, New).
var
  Probe: TnxTable;
  BID, RID: integer;
  dup: boolean;
begin
  BID := DataSet.FieldByName(BranchIDString).AsInteger;
  RID := DataSet.FieldByName('RefID').AsInteger;
  // On an edit that leaves the key unchanged there is nothing to collide with - skip the check.
  if (DataSet.State = dsedit) and (Inttostr(BID) = VarToStr(DataSet.FieldByName(BranchIDString).OldValue)) and (Inttostr(RID) = VarToStr(DataSet.FieldByName('RefID').OldValue)) then
    Exit;
  dup := false;
  Probe := TnxTable.create(nil);
  try
    Probe.database := nxDatabase;
    Probe.TableName := 'BranchRefs';
    Probe.DisableControls;
    Probe.Open;
    // The record being posted still holds its OLD key in the table here, so a hit is always a different row.
    dup := Probe.Locate(BranchIDString + ';RefID', VarArrayOf([BID, RID]), []);
    Probe.Close;
  finally
    Probe.free;
  end;
  if dup then
    begin
      MessageDlg(_('That reference is already linked to this branch.'), mtInformation, [mbok], 0);
      SysUtils.Abort; // cancel the post; leaves the existing links unchanged
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Refuses a reference whose author or year is blank.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.RefsTableAuthorShortValidate(Sender: TField);

var
  E: MinorException;
  authorshort, refyear: string;

begin
  try
    with RefsTable do
      begin
        if State in [dsedit, dsInsert] then
          begin
            authorshort := trim(FieldByName('AuthorShort').AsString);
            refyear := trim(FieldByName('RefYear').AsString);
            if (authorshort = '') or (refyear = '') then
              begin
                E := MinorException.create(_('Author names and years cannot be blank.'));
                raise E;
              end;
          end;
      end;
  Except
    On E: MinorException do
      begin
        MessageDlg(E.Message, mtError, [mbok], 0, mbok, 'Data Validation Error');
        SysUtils.Abort;
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Fills the summary text of a reference from its author and year.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.RefsTableCalcFields(DataSet: TDataSet);

var
  IName, sum: string;

begin
  if BranchesCached then
    begin
      IName := Lowercase(RefsTable.IndexName);
      if IName = 'authoridx' then
        sum := trim(DataSet.FieldByName('AuthorShort').AsString) + ' (' + trim(DataSet.FieldByName('RefYear').AsString) + ')'
      else if IName = 'publisheridx' then
        sum := trim(DataSet.FieldByName('Publisher').AsString) + ' (' + trim(DataSet.FieldByName('RefYear').AsString) + ')'
      else if IName = 'refyearidx' then
        sum := trim(DataSet.FieldByName('RefYear').AsString) + ', ' + trim(DataSet.FieldByName('Title').AsString) + ', ' + trim(DataSet.FieldByName('AuthorShort').AsString)
      else if IName = 'titleidx' then
        sum := trim(DataSet.FieldByName('Title').AsString) + ' (' + trim(DataSet.FieldByName('RefYear').AsString) + ')';
      DataSet.FieldByName('Summary').AsString := sum;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Gives a new fuel the next free ID.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.FuelTableNewRecord(DataSet: TDataSet);
begin
  DataSet.FieldByName(FuelIDString).AsInteger := 1 + GetMaxID(FuelIDString, 'Fuels');
  // #110 r3: adding a new fuel does not affect results until data/expressions reference it - no recalc.
end;

procedure Tdatamodule1.RefsTableNewRecord(DataSet: TDataSet);
begin
  DataSet.FieldByName('RefID').AsInteger := 1 + GetMaxID('RefID', 'Refs');
end;

// -------------------------------------------------------------------------------------------------
//  Gives a new effect the next free ID.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.TEDEffectsNewRecord(DataSet: TDataSet);
begin
  DataSet.FieldByName(EffectIDString).AsInteger := 1 + GetMaxID(EffectIDString, 'TEDEffects');
  MarkAllChanged('TEDEffectsNewRecord');
end;


procedure Tdatamodule1.LifeCycleDataAfterDelete(DataSet: TDataSet);
begin
  MarkAllChanged('LifeCycleDataDelete');
end;

// -------------------------------------------------------------------------------------------------
//  After a lifecycle profile is saved, marks the results as out of date unless only its name
//  changed, and keeps the look-up of names up to date.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.LifeCycleDataAfterPost(DataSet: TDataSet);
begin
  // #110: renaming a lifecycle profile (header only) must not recalc; editing its values goes through
  // LifeCycleTimeData, which still recalcs. Deleting / usage-based edits are deferred to round 2.
  if not gl.CosmeticEditOnly then
    MarkAllChanged('LifeCycleDataPost');
  gl.CosmeticEditOnly := false;
  datamodule1.AddNametoSet2(DataSet, 'LifeCycleID', 'Name');
end;

// -------------------------------------------------------------------------------------------------
//  Refuses a lifecycle profile name that is not valid or is already in use.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.LifeCycleDataNameValidate(Sender: TField);

var
  E: MinorException;
  q: TnxQuery;
  TableName, ErrMess, Fieldname, NewName: string;
  ID: integer;

const
  IDString = 'LifeCycleID';

begin
  TableName := TnxTable(Sender.DataSet).TableName;
  if Sender.DataSet.State in [dsedit, dsInsert] then
    begin
      NewName := Lowercase(trim(Sender.AsString));
      ID := Sender.DataSet.FieldByName(IDString).AsInteger;
      if not CheckLegalBranchName(NewName, true, ErrMess) then
        Abort;
      q := TnxQuery.create(nil);
      q.database := datamodule1.nxDatabase;
      try
        with q do
          begin
            Close;
            SQL.Clear;
            SQL.Add(Format('SELECT %s, %s FROM %s', [IDString, Sender.Fieldname, TableName]));
            Open;
            First;
            while not eof do
              begin
                if q.FieldByName(IDString).AsInteger <> ID then
                  begin
                    Fieldname := trim(q.FieldByName(Sender.Fieldname).AsString);
                    if (Lowercase(Fieldname) = NewName) then
                      begin
                        E := MinorException.create(Format(_('"%s" already exists.'), [Fieldname]));
                        raise E;
                        Abort;
                      end;
                  end;
                Next;
              end;
          end;
      finally
        q.Close;
        q.free;
      end;
    end;
end;

procedure Tdatamodule1.LifeCycleTimeDataAfterDelete(DataSet: TDataSet);
begin
  MarkAllChanged('LifeCycleTimeDataDelete');
end;

procedure Tdatamodule1.LifeCycleTimeDataAfterPost(DataSet: TDataSet);
begin
  MarkAllChanged('LifeCycleTimeDataPost');
end;


procedure Tdatamodule1.TEDEffectsAfterDelete(DataSet: TDataSet);
begin
  MarkAllChanged('TEDEffectsDelete');
end;

procedure Tdatamodule1.TEDEffectsAfterPost(DataSet: TDataSet);
begin
  MarkAllChanged('TEDEffectsPost');
end;

// -------------------------------------------------------------------------------------------------
//  Fills the display fields of an effect's row.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.TEDEffectsCalcFields(DataSet: TDataSet);
begin
  if (EffectIXDictionary <> nil) then
    with DataSet do
      begin
        FieldByName('CostDenomName').AsString := FieldByName('UnitName').AsString;
        FieldByName('DisplayName').AsString := GetEffectName(FieldByName('EffectID').AsInteger);
      end;
end;

// -------------------------------------------------------------------------------------------------
//  Fills the display fields of a unit's row, such as the name of its class.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.UnitsEditTableCalcFields(DataSet: TDataSet);

var
  UnitRecord: TUnitRecord;
  UnitID, DefaultUnit: integer;

begin
  if (UnitIXDictionary <> nil) then
    with UnitsEditTable do
      begin
        UnitID := FieldByName(UnitIDString).AsInteger;
        UnitRecord := GetUnit(UnitID);
        DefaultUnit := GetUnitClass(UnitRecord.UClassID).DefaultUnitID;
        UnitRecord := GetUnit(DefaultUnit);
        FieldByName('ConvToName').AsString := UnitRecord.Abbrev + ' = ' + '1 ' + FieldByName('Abbreviation').AsString;
        FieldByName('DisplayName').AsString := GetUnit(UnitID).Name;
      end;
end;


// -------------------------------------------------------------------------------------------------
//  Refuses a unit name that is not valid or is already in use.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.UnitsEditTableNameValidate(Sender: TField);
var
  Name, ErrMess: string;
  E: MinorException;
  q: TnxQuery;
  UnitID: integer;

begin
  try
    if UnitsEditTable.Active and (UnitsEditTable.State in [dsedit, dsInsert]) then
      begin
        UnitID := UnitsEditTable.FieldByName(UnitIDString).AsInteger;
        Name := Lowercase(trim(Sender.AsString));
        if not CheckLegalBranchName(Name, false, ErrMess) then
          begin
            E := MinorException.create(ErrMess);
            raise E;
          end;
        q := TnxQuery.create(nil);
        q.database := datamodule1.nxDatabase;
        try
          with q do
            begin
              Close;
              SQL.Clear;
              SQL.Add(Format('SELECT UnitID, %s FROM Units', [Sender.Fieldname]));
              Open;
              First;
              while not eof do
                begin
                  if q.FieldByName(UnitIDString).AsInteger <> UnitID then
                    begin
                      if (Lowercase(trim(q.FieldByName(Sender.FullName).AsString)) = Name) then
                        begin
                          E := MinorException.create(_('A unit with that name already exists.'));
                          raise E;
                        end;
                    end;
                  Next;
                end;
            end;
        finally
          q.Close;
          q.free;
        end;
      end;
  Except
    On E: MinorException do
      begin
        MessageDlg(E.Message, mtError, [mbok], 0, mbok, 'Data Validation Error');
        SysUtils.Abort;
      end;
  end;
end;

procedure Tdatamodule1.UnitsTable2AfterDelete(DataSet: TDataSet);
begin
  MarkAllChanged('UnitsTable2Delete');
end;

// -------------------------------------------------------------------------------------------------
//  After a unit is saved, marks the results as out of date unless only its name or abbreviation
//  changed.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.UnitsTable2AfterPost(DataSet: TDataSet);
begin
  if not gl.CosmeticEditOnly then // #110: unit rename/abbreviation is cosmetic; conversion-factor changes still recalc
    MarkAllChanged('UnitsTable2Post');
  gl.CosmeticEditOnly := false;
end;

procedure Tdatamodule1.UnitsTableAfterDelete(DataSet: TDataSet);
begin
  MarkAllChanged('UnitsTableDelete');
end;

// -------------------------------------------------------------------------------------------------
//  After a unit is saved, marks the results as out of date unless only its name or abbreviation
//  changed.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.UnitsTableAfterPost(DataSet: TDataSet);
begin
  if not gl.CosmeticEditOnly then // #110: unit rename/abbreviation is cosmetic; conversion-factor changes still recalc
    MarkAllChanged('UnitsTablePost');
  gl.CosmeticEditOnly := false;
end;

// -------------------------------------------------------------------------------------------------
//  Fills the display name of a unit's row.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.UnitsTableCalcFields(DataSet: TDataSet);
begin
  if (UnitIXDictionary <> nil) then
    DataSet.FieldByName('DisplayName').AsString := GetUnit(DataSet.FieldByName(UnitIDString).AsInteger).Name;
end;

// -------------------------------------------------------------------------------------------------
//  Adds a message to the list of calculation diagnostics for a branch, variable, region, scenario
//  and year, unless a similar one has already been given.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.AddDiagnosticMessage(const BranchID, VariableID, RegionID, ScenarioID, YearID: integer; const MsgType: TMsgDlgType; const TheMessage: string; AddSimilar: boolean = false);

var
  MType: integer;

begin
  if not gl.CalculatingLEAP then
    Exit;
  DiagnosticTable.Active := true;
  DiagnosticTable.filtered := false;
  case MsgType of
    mtInformation:
      MType := 2;
    mtError:
      MType := 1;
  else // mtWarning:
    MType := 0;
  end;
  if TheMessage <> '' then
    with DiagnosticTable do
      if (not AddSimilar) and Locate('BranchID;VariableID;ScenarioID;RegionID;MessageType', VarArrayOf([BranchID, VariableID, ScenarioID, RegionID, MType]), []) and ((YearID mod 10) <> 0) then
        begin
          // already warned about something similar
        end
      else
        begin
          Append;
          FieldByName('Order').AsInteger := gl.DiagOrder;
          FieldByName(BranchIDString).AsInteger := BranchID;
          FieldByName(VariableIDString).AsInteger := VariableID;
          FieldByName(ScenarioIDString).AsInteger := ScenarioID;
          FieldByName(RegionIDString).AsInteger := RegionID;
          FieldByName(YearIDString).AsInteger := YearID;
          FieldByName('MessageType').AsInteger := MType;
          FieldByName('Message').AsString := TheMessage;
          Inc(gl.DiagOrder);
          Post;
        end;
end;


// -------------------------------------------------------------------------------------------------
//  Refuses a unit abbreviation that is blank, not valid or already in use.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.UnitsEditTableAbbreviationValidate(Sender: TField);

var
  Name, ErrMess: string;
  E: MinorException;
  q: TnxQuery;
  UnitID: integer;

begin
  try
    if UnitsEditTable.State in [dsedit, dsInsert] then
      begin
        UnitID := UnitsEditTable.FieldByName(UnitIDString).AsInteger;
        Name := Lowercase(trim(UnitsEditTable.FieldByName('abbreviation').AsString));
        if Name = '' then
          begin
            E := MinorException.create(_('Unit abbreviations cannot be blank.'));
            raise E;
          end;
        if not CheckLegalBranchName(Name, false, ErrMess) then
          begin
            E := MinorException.create(ErrMess);
            raise E;
          end;
        q := TnxQuery.create(nil);
        q.database := datamodule1.nxDatabase;
        try
          with q do
            begin
              Close;
              SQL.Clear;
              SQL.Add('SELECT UnitID, Abbreviation FROM Units');
              Open;
              First;
              while not eof do
                begin
                  if q.FieldByName(UnitIDString).AsInteger <> UnitID then
                    begin
                      if (Lowercase(trim(q.FieldByName('abbreviation').AsString)) <> '') and (Lowercase(trim(q.FieldByName('abbreviation').AsString)) = Name) then
                        begin
                          E := MinorException.create(_('A unit with that abbreviation already exists.'));
                          raise E;
                        end;
                    end;
                  Next;
                end;
            end;
        finally
          q.Close;
          q.free;
        end;
      end;
  Except
    On E: MinorException do
      begin
        MessageDlg(E.Message, mtError, [mbok], 0, mbok, 'Data Validation Error');
        SysUtils.Abort;
      end;
  end;
end;

procedure Tdatamodule1.UnitsEditTableAfterDelete(DataSet: TDataSet);
begin
  MarkAllChanged('UnitsEditTableDelete');
end;

// -------------------------------------------------------------------------------------------------
//  After a unit is saved, marks the results as out of date unless only its name or abbreviation
//  changed.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.UnitsEditTableAfterPost(DataSet: TDataSet);
begin
  if not gl.CosmeticEditOnly then // #110: unit rename/abbreviation is cosmetic; conversion-factor changes still recalc
    MarkAllChanged('UnitsEditTablePost');
  gl.CosmeticEditOnly := false;
end;


// -------------------------------------------------------------------------------------------------
//  Sets up the data module when it is created: attaches the handlers that tell a change of name or
//  notes from a change that affects results, and, in the LEAP program, the handlers for the
//  screens.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.DataModuleCreate(Sender: TObject);

var
  i, G: integer;

begin
  if Assigned(DataModuleCreateScreen) then // the LEAP program's own set-up: see DMGUI
    DataModuleCreateScreen(self);
  // #110: detect cosmetic-only posts (renames / notes) so their AfterPost can skip forcing a full
  // recalculation. Attached to the dictionary tables whose AfterPost calls MarkAllChanged; the
  // dictionary forms attach the same handler to their own copies of these tables.
  MasterStructure.BeforePost := CosmeticEditBeforePost;
  FuelTable.BeforePost := CosmeticOrNewItemBeforePost; // #110 r3: fuel rename/notes AND adding a new fuel are cosmetic
  FuelTable.BeforeDelete := FuelTableBeforeDelete; // #110 r3: deleting an unused fuel must not recalc
  // Scenario name / abbreviation / tree order (ScOrder) are edited via ScenarioManager posting to this
  // cursor (ReplaceForKey / PromoteInOrder) - those are cosmetic. Substantive scenario fields
  // (MainParentScenarioID, IncludeInMACC, OverridesCurrentAccounts, CalcResults) are NOT in the cosmetic
  // set, so they still recalc. (#110)
  // #81: adding a new scenario is ALSO cosmetic (a new leaf child inherits from an existing scenario and
  // cannot affect any existing scenario's results). The insert is flagged for calc on the new scenario
  // only, via the callers' targeted SaveChangedCalculated(NewID, ...), so it must not recalc the others.
  Scenarios.BeforePost := CosmeticOrNewItemBeforePost;
  LifeCycleData.BeforePost := CosmeticEditBeforePost;
  TSProfiles.BeforePost := CosmeticEditBeforePost;
  BalCatTable.BeforePost := CosmeticOrNewItemBeforePost; // fuel groups - rename cosmetic, adding a new group cosmetic (#110 r3)
  RegionCatTable.BeforePost := CosmeticEditBeforePost; // region groups - rename is cosmetic (#110)
  UnitsTable.BeforePost := CosmeticOrNewItemBeforePost; // units - name/abbrev cosmetic, adding a unit cosmetic; conversion factor still recalcs (#110 r3)
  UnitsTable2.BeforePost := CosmeticOrNewItemBeforePost;
  UnitsEditTable.BeforePost := CosmeticOrNewItemBeforePost;
  UserVarData.BeforePost := CosmeticOrNewItemBeforePost; // user variables - name/notes(Description) cosmetic, adding a user variable cosmetic; default expressions etc. still recalc (#110 r3) - covers UI and API
  ConstantsTable.BeforePost := CosmeticOrNewItemBeforePost; // constants - name/description cosmetic, new constant cosmetic; Value edit still recalcs (#110 r3)
  BranchRefs.BeforePost := BranchRefsBeforePost; // #282: reject duplicate (BranchID, RefID) links instead of crashing on a NexusDB key violation
  nxDatabase.Close;
  nxDatabase.AliasPath := '';
  AreaList := TStringList.create;
  PaletteList := TStringList.create;
  PaletteList.QuoteChar := '"';
  PaletteList.Delimiter := comma;

  AreaList.QuoteChar := '"';
  AreaList.Delimiter := comma;
  FuelList := TStringList.create;
  FuelList.QuoteChar := '"';
  FuelList.Delimiter := comma;

  LandTypeList := TStringList.create;
  LandTypeList.QuoteChar := '"';
  LandTypeList.Delimiter := comma;

  CostDimList := TStringList.create;
  CostDimList.QuoteChar := '"';
  CostDimList.Delimiter := comma;

  ModCostBalList := TStringList.create;
  ModCostBalList.QuoteChar := '"';
  ModCostBalList.Delimiter := comma;

  AccessibilityList := TStringList.create;
  AccessibilityList.QuoteChar := '"';
  AccessibilityList.Delimiter := comma;

  PrimarySupplyList := TStringList.create;
  PrimarySupplyList.QuoteChar := '"';
  PrimarySupplyList.Delimiter := comma;

  ModBalList := TStringList.create;
  ModBalList.QuoteChar := '"';
  ModBalList.Delimiter := comma;

  OutputCategoriesList := TStringList.create;
  OutputCategoriesList.QuoteChar := '"';
  OutputCategoriesList.Delimiter := comma;

  CapacityCategoriesList := TStringList.create;
  CapacityCategoriesList.QuoteChar := '"';
  CapacityCategoriesList.Delimiter := comma;

  InputCategoriesList := TStringList.create;
  InputCategoriesList.QuoteChar := '"';
  InputCategoriesList.Delimiter := comma;

  ImportCategoriesList := TStringList.create;
  ImportCategoriesList.QuoteChar := '"';
  ImportCategoriesList.Delimiter := comma;

  ExportCategoriesList := TStringList.create;
  ExportCategoriesList.QuoteChar := '"';
  ExportCategoriesList.Delimiter := comma;

  ForExCategoriesList := TStringList.create;
  ForExCategoriesList.QuoteChar := '"';
  ForExCategoriesList.Delimiter := comma;

  DiseaseList := TStringList.create;
  DiseaseList.QuoteChar := '"';
  DiseaseList.Delimiter := comma;

  DiseaseStatList := TStringList.create;
  DiseaseStatList.QuoteChar := '"';
  DiseaseStatList.Delimiter := comma;

  PollutionStatList := TStringList.create;
  PollutionStatList.QuoteChar := '"';
  PollutionStatList.Delimiter := comma;

  BiomassList := TStringList.create;
  BiomassList.QuoteChar := '"';
  BiomassList.Delimiter := comma;
  TagList := TStringList.create;

  for i := 0 to High(TagGroupList) do // not used so far
    begin
      TagGroupList[i] := TStringList.create;
      TagGroupList[i].QuoteChar := '"';
      TagGroupList[i].Delimiter := comma;
    end;

  ciParamsList := TStringList.create;
  TimeSliceList := TStringList.create;
  YearlyShapeList := TStringList.create;
  UsedFuelList := TStringList.create;
  UsedEffectList := TStringList.create;
  UnitList := TStringList.create;
  YearsList := TStringList.create;
  CAYearsList := TStringList.create;
  SolversList := TStringList.create;
  EnergyUnitList := TStringList.create;
  MVEUnitList := TStringList.create;
  RegionList := TStringList.create;
  RegionFunctionList := TStringList.create;
  YearModeList := TStringList.create;
  RegionModeList := TStringList.create;
  UsedRegionList := TStringList.create;
  EmissionMappingList := TStringList.create;
  ModuleList := TStringList.create;
  BillingList := TStringList.create;
  BooleanList := TStringList.create;
  HourList := TStringList.create;
  DayList := TStringList.create;
  SeasonList := TStringList.create;

  EffectList := TStringList.create;
  EffectList.QuoteChar := '"';
  EffectList.Delimiter := comma;

  EffectAbbrevList := TStringList.create;
  EffectAbbrevList.QuoteChar := '"';
  EffectAbbrevList.Delimiter := comma;

  EffectNameAbbrevList := TStringList.create;
  EffectNameAbbrevList.QuoteChar := '"';
  EffectNameAbbrevList.Delimiter := comma;
  for G := 0 to NumFuelGroupings - 1 do
    BalCatList[G] := TStringList.create;
  ScenarioList := TStringList.create;
  CSEScenarioList := TStringList.create;
  ScenarioListNoCA := TStringList.create;
  UsedScenarioList := TStringList.create;
  TranslationMessages := TStringList.create;
  ScenarioExprCache_Init;
end;

// -------------------------------------------------------------------------------------------------
//  Frees what the data module owns when it is destroyed.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.DataModuleDestroy(Sender: TObject);

var
  i: integer;

begin
  AreaList.free;
  FuelList.free;
  LandTypeList.free;
  CostDimList.free;
  ModCostBalList.free;

  AccessibilityList.free;
  PrimarySupplyList.free;
  ModBalList.free;
  OutputCategoriesList.free;
  CapacityCategoriesList.free;
  InputCategoriesList.free;
  ImportCategoriesList.free;
  ExportCategoriesList.free;
  ForExCategoriesList.free;
  DiseaseList.free;
  DiseaseStatList.free;
  PollutionStatList.free;

  BiomassList.free;
  UsedFuelList.free;
  YearsList.free;
  CAYearsList.free;
  SolversList.free;
  UsedEffectList.free;
  UnitList.free;
  EnergyUnitList.free;
  MVEUnitList.free;
  RegionList.free;
  RegionFunctionList.free;
  UsedRegionList.free;
  EffectList.free;
  EffectAbbrevList.free;
  UsedScenarioList.free;
  ScenarioList.free;
  CSEScenarioList.free;
  ScenarioListNoCA.free;
  YearlyShapeList.free;
  TimeSliceList.free;
  TagList.free;
  for i := 0 to High(TagGroupList) do
    TagGroupList[i].free;
  ciParamsList.free;
  PaletteList.free;
  ModuleList.free;
  BillingList.free;
  HourList.free;
  DayList.free;
  SeasonList.free;
  BooleanList.free;
  EmissionMappingList.free;
  TranslationMessages.free;
  ScenarioExprCache_Free;
end;


// -------------------------------------------------------------------------------------------------
//  Before a fuel is deleted, notes whether the area uses it.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.FuelTableBeforeDelete(DataSet: TDataSet);
begin
  // #110 r3: remember whether the fuel being deleted was used in the area so AfterDelete can decide
  // whether a recalc is warranted (the record's fields are gone by AfterDelete time). The fuels UI only
  // allows deleting unused fuels, but this keeps any programmatic delete of a used fuel correct.
  gFuelDeleteWasUsed := DataSet.FieldByName('UsedInArea').AsBoolean;
end;

// -------------------------------------------------------------------------------------------------
//  After a fuel is deleted, marks the results as out of date only if the area used the fuel.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.FuelTableAfterDelete(DataSet: TDataSet);
begin
  // #110 r3: deleting a fuel that is NOT used in the area cannot change any result - only recalc when
  // the deleted fuel was actually used.
  if gFuelDeleteWasUsed then
    MarkAllChanged('FuelTableDeleteDelete');
end;

procedure Tdatamodule1.FuelTableAfterInsert(DataSet: TDataSet);
begin
  // #110 r3: adding a new fuel is inert until data/expressions reference it - no recalc on insert.
end;

// -------------------------------------------------------------------------------------------------
//  After a fuel is saved, marks the results as out of date unless only its name, abbreviation or
//  notes changed, and keeps the look-up of names up to date.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.FuelTableAfterPost(DataSet: TDataSet);
begin
  if not gl.CosmeticEditOnly then // #110: skip recalc for fuel rename / abbreviation / notes edits
    MarkAllChanged('FuelTableAfterPost');
  gl.CosmeticEditOnly := false;
  AddNametoSet2(DataSet, 'FuelID', 'Name');
end;

// -------------------------------------------------------------------------------------------------
//  Fills the display field of a fuel's row that names its physical state.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.FuelTableCalcFields(DataSet: TDataSet);
begin
  if (FuelIXDictionary <> nil) and (not gl.CalculatingLEAP) then
    DataSet.FieldByName('StateName').AsString := GetStateNameFromID(DataSet.FieldByName('StateID').AsInteger);
end;


procedure Tdatamodule1.ScenariosAfterDelete(DataSet: TDataSet);
begin
  MarkAllChanged('ScenariosDelete');
end;

// -------------------------------------------------------------------------------------------------
//  After a scenario is added, leaves the results of the existing scenarios valid: a new scenario
//  cannot affect them.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.ScenariosAfterInsert(DataSet: TDataSet);
begin
  // #81: a brand-new scenario is a leaf child that inherits from an existing scenario; it cannot
  // affect any existing scenario's results (inheritance resolves upward, and the add path writes
  // only the new scenario's own fields), so it must NOT invalidate them. The two Scenarios.Append
  // callers (ScenarioManager.AddScenario, OverviewFrame) each stamp just the new scenario via
  // SaveChangedCalculated(NewID, ...) and call InitBinaryResults. Needs-save is preserved by the
  // TSEInxTable .Changed flag set on insert.
end;

// -------------------------------------------------------------------------------------------------
//  After a scenario is saved, marks the results as out of date unless only its name, abbreviation
//  or display order changed.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.ScenariosAfterPost(DataSet: TDataSet);
begin
  // #110: scenario rename / abbreviation / tree-display-order (ScOrder) posts are cosmetic - no recalc.
  // Substantive fields (MainParentScenarioID, IncludeInMACC, OverridesCurrentAccounts, CalcResults, ...)
  // are not in the cosmetic set, so a change to any of them still recalculates. Note: the MACC /
  // Sensitivity checkboxes actually edit ScenarioManager.LocalScData, a separate cursor, not this one.
  if not gl.CosmeticEditOnly then
    MarkAllChanged('ScenariosPost');
  gl.CosmeticEditOnly := false;
  datamodule1.AddNametoSet2(DataSet, 'ScenarioID', 'Name');
  datamodule1.AddNametoSet2(DataSet, 'ScenarioID', 'Abbreviation', false);
end;

procedure Tdatamodule1.BalCatTableAfterDelete(DataSet: TDataSet);
begin
  MarkAllChanged('BalcatDelete');
end;

procedure Tdatamodule1.BalCatTableAfterInsert(DataSet: TDataSet);
begin
  // #110 r3: a brand-new fuel group is empty - it has no members and cannot affect results yet - no recalc.
end;

// -------------------------------------------------------------------------------------------------
//  After a fuel group is saved, marks the results as out of date unless only its name changed, and
//  keeps the look-up of names up to date.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.BalCatTableAfterPost(DataSet: TDataSet);
begin
  if not gl.CosmeticEditOnly then // #110: renaming a fuel group must not recalc
    MarkAllChanged('BalcatPost');
  gl.CosmeticEditOnly := false;
  datamodule1.AddNametoSet2(DataSet, 'BalCatID', 'Name');
end;

// -------------------------------------------------------------------------------------------------
//  Refuses a fuel group name that is not valid or is already in use.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.BalCatTableNameValidate(Sender: TField);

var
  E: MinorException;
  q: TnxQuery;
  catname, ErrMess: string;
  CurrentID: integer;

begin
  try
    if BalCatTable.Active and (BalCatTable.State in [dsedit, dsInsert]) then
      begin
        catname := Lowercase(trim(BalCatTable.FieldByName(NameString).AsString));
        CurrentID := BalCatTable.FieldByName('BalCatID').AsInteger;
        if not CheckLegalBranchName(catname, false, ErrMess) then
          begin
            E := MinorException.create(ErrMess);
            raise E;
          end;
        q := TnxQuery.create(nil);
        q.database := datamodule1.nxDatabase;
        try
          with q do
            begin
              Close;
              SQL.Clear;
              SQL.Add(Format('SELECT * FROM %s', [GetFuelGroupingTable(gl.CurrentFuelGrouping)]));
              Open;
              First;
              while not eof do
                begin
                  if q.FieldByName('BalCatID').AsInteger <> CurrentID then
                    begin
                      if (Lowercase(trim(q.FieldByName(NameString).AsString)) = catname) then
                        begin
                          E := MinorException.create(Format(_('A fuel group named "%s" already exists.'), [catname]));
                          raise E;
                        end;
                    end;
                  Next;
                end;
            end;
        finally
          q.Close;
          q.free;
        end;
      end;
  Except
    On E: MinorException do
      begin
        MessageDlg(E.Message, mtError, [mbok], 0, mbok, 'Data Validation Error');
        SysUtils.Abort;
      end;
  end;
end;


// -------------------------------------------------------------------------------------------------
//  After a branch is deleted, marks the results as out of date.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.MasterStructureAfterDelete(DataSet: TDataSet);
begin
  if not SEInxTable.IgnoreChanges then
    MarkAllChanged('MasterStructureDelete');
end;

// -------------------------------------------------------------------------------------------------
//  Before a row is saved, notes whether the change touches only fields that cannot affect results
//  (name, abbreviation, notes), so that the handler that runs after the save can leave the results
//  valid.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.CosmeticEditBeforePost(DataSet: TDataSet);
// #110: record whether this post changes only cosmetic fields (name / abbreviation / notes) so the
// matching AfterPost can skip forcing a full recalculation. Attached (in DataModuleCreate and in the
// dictionary forms) to the tables whose AfterPost calls MarkAllChanged. One universal cosmetic-field
// set is used because these field names are cosmetic across every LEAP table.
//
// BranchOrder (a branch's position among its immediate siblings) does not affect results for any branch
// type EXCEPT transformation modules, whose processing sequence is significant. So on a MasterStructure
// post for a NON-module branch, BranchOrder is treated as cosmetic too: reordering such branches (via
// MoveBranch) - and the one-time normalization of stale BranchOrder values - must not force a recalc.
// A module keeps BranchOrder non-cosmetic, so moving a transformation module still recalculates.
begin
  if (DataSet is TnxTable) and Sametext(TnxTable(DataSet).TableName, 'MasterStructure') and (DataSet.FieldByName(BranchTypeString).AsInteger <> BTypeModule) then
    gl.CosmeticEditOnly := PostChangesOnlyCosmeticFields(DataSet, ['Name', 'ShortName', 'Abbreviation', 'Notes', 'NotesHTML', 'Description', 'URL', 'ScOrder', 'DisplayName', BranchOrderString])
  else
    gl.CosmeticEditOnly := PostChangesOnlyCosmeticFields(DataSet, ['Name', 'ShortName', 'Abbreviation', 'Notes', 'NotesHTML', 'Description', 'URL', 'ScOrder', 'DisplayName']);
end;

// -------------------------------------------------------------------------------------------------
//  As CosmeticEditBeforePost, but also treats a new row as unable to affect results: a new item
//  changes nothing until data refer to it.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.CosmeticOrNewItemBeforePost(DataSet: TDataSet);
// #110 round 3: like CosmeticEditBeforePost, but a brand-new record (dsInsert) is also treated as
// cosmetic. Adding an item (fuel, tag, unit, user variable, transmission node/line, constant, land
// type) cannot affect any calculated result until data or expressions referencing it are added later
// - and those edits trigger their own recalc. Used for the tables whose new items are inert; tables
// whose inserts ARE structural (MasterStructure) keep the plain CosmeticEditBeforePost. Scenarios use
// this helper too (#81): a new scenario is a leaf child that cannot affect existing scenarios' results.
begin
  gl.CosmeticEditOnly := (DataSet.State = dsInsert) or PostChangesOnlyCosmeticFields(DataSet, ['Name', 'ShortName', 'Abbreviation', 'Notes', 'NotesHTML', 'Description', 'URL', 'ScOrder', 'DisplayName']);
end;

// -------------------------------------------------------------------------------------------------
//  After a branch is saved, marks the results as out of date unless only its name or notes changed,
//  and keeps the look-up of names up to date.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.MasterStructureAfterPost(DataSet: TDataSet);
begin
  // #110: a rename or notes-only edit must not invalidate results (they still mark the model dirty
  // for saving via the table's Changed flag). AddNametoSet2 still runs so name->ID lookups stay current.
  // NormalizingTreeOrder covers WriteTree/TraverseTree persisting the existing branch order (a one-time
  // fixup of stale BranchOrder values) and its fuel/effect name syncs - all results-neutral, so they
  // must not force a recalc either. A genuine reorder goes through MoveBranch, which posts its own
  // BranchOrder swap outside this flag and still recalcs.
  if (not SEInxTable.IgnoreChanges) and (not gl.CosmeticEditOnly) and (not gl.NormalizingTreeOrder) then
    MarkAllChanged('MasterStructurePost');
  gl.CosmeticEditOnly := false;
  AddNametoSet2(DataSet, 'BranchID', 'Name');
end;

// -------------------------------------------------------------------------------------------------
//  Gives a new branch the next free ID and marks the results as out of date.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.MasterStructureNewRecord(DataSet: TDataSet);
begin
  if not SEInxTable.IgnoreChanges then
    begin
      DataSet.FieldByName(BranchIDString).AsInteger := 1 + GetMaxID(BranchIDString, 'Masterstructure');
      MarkAllChanged('MasterStructureNewRecord');
    end;
end;

procedure Tdatamodule1.NotesTableAfterPost(DataSet: TDataSet);
begin
  gl.TagsChanged := true;
end;


procedure Tdatamodule1.TSProfilesAfterDelete(DataSet: TDataSet);
begin
  MarkAllChanged('TSProfilesDelete');
end;

// -------------------------------------------------------------------------------------------------
//  After a yearly shape is saved, marks the results as out of date unless only its name changed.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.TSProfilesAfterPost(DataSet: TDataSet);
begin
  // #110: renaming a yearly shape (header only) must not recalc; editing its values goes through the
  // LoadShape data path, which still recalcs. Deleting / usage-based edits are deferred to round 2.
  if not gl.CosmeticEditOnly then
    MarkAllChanged('TSProfilesPost');
  gl.CosmeticEditOnly := false;
end;


procedure Tdatamodule1.RegionCatTableAfterDelete(DataSet: TDataSet);
begin
  MarkAllChanged('RegionCatDelete');
end;

procedure Tdatamodule1.RegionCatTableAfterInsert(DataSet: TDataSet);
begin
  MarkAllChanged('RegionCatInsert');
end;

// -------------------------------------------------------------------------------------------------
//  After a region group is saved, marks the results as out of date unless only its name changed,
//  and keeps the look-up of names up to date.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.RegionCatTableAfterPost(DataSet: TDataSet);
begin
  if not gl.CosmeticEditOnly then // #110: renaming a region group must not recalc
    MarkAllChanged('RegionCatPost');
  gl.CosmeticEditOnly := false;
  datamodule1.AddNametoSet2(DataSet, 'RegionCatID', 'Name');
end;

// -------------------------------------------------------------------------------------------------
//  Refuses a region group name that is not valid or is already in use.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.RegionCatTableNameValidate(Sender: TField);

var
  E: MinorException;
  q: TnxQuery;
  rName, OldName, ErrMess: string;
  CurrentID: integer;

begin
  try
    if RegionCatTable.Active and (RegionCatTable.State in [dsedit, dsInsert]) then
      begin
        rName := Lowercase(trim(RegionCatTable.FieldByName(NameString).AsString));
        CurrentID := RegionCatTable.FieldByName('RegionCatID').AsInteger;
        if not CheckLegalBranchName(rName, false, ErrMess) then
          begin
            E := MinorException.create(ErrMess);
            raise E;
          end;
        q := TnxQuery.create(nil);
        q.database := datamodule1.nxDatabase;
        try
          with q do
            begin
              Close;
              SQL.Clear;
              SQL.Add('SELECT * FROM regioncategories');
              Open;
              First;
              while not eof do
                begin
                  if q.FieldByName('RegionCatID').AsInteger <> CurrentID then
                    begin
                      OldName := Lowercase(trim(q.FieldByName(NameString).AsString));
                      if OldName = rName then
                        begin
                          E := MinorException.create(Format(_('A region grouping named "%s" already exists.'), [rName]));
                          raise E;
                        end;
                    end;
                  Next;
                end;
            end;
        finally
          q.Close;
          q.free;
        end;
      end;
  Except
    On E: MinorException do
      begin
        MessageDlg(E.Message, mtError, [mbok], 0, mbok, 'Data Validation Error');
        SysUtils.Abort;
      end;
  end;
end;


// -------------------------------------------------------------------------------------------------
//  Fills the field of a region's row that gives its order.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.RegionTableCalcFields(DataSet: TDataSet);
begin
  if (RegionIXDictionary <> nil) then
    DataSet.FieldByName('rOrder').AsInteger := DataSet.RecNo;
end;


// -------------------------------------------------------------------------------------------------
//  Before a calculation, loads the mapping grids used to spread emissions and energy use over a map
//  (such as population or roads) for each region, and checks their sizes.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.LoadInputMapGrids(const GridExtension: string): boolean;

// Sets up Input map grids
// Call this before whole calculation

var
  NumDV, r, m, NumMaps, MapID, RegID, row, col, NumCols, NumRows: integer;
  NDV: single;
  IsFirstGrid: Array of boolean;
  Grid: TmwGrid;
  InputFileName, InputFileNameSHT, MemLimitTxt: string;
  OneRow: TDoubleArray;

begin
  result := false;
  gl.GlobalMapMaxCols := 0;
  gl.GlobalMapMaxRows := 0;
  MemLimitTxt := '';
  if gl.FastBits = 32 then
    MemLimitTxt := crlf + Format(_('Note: 64-bit LEAP can accomodate larger grids (max %d rows x %d cols).'), [300, 300]);
  if gl.MapEmissions then
    begin
      NumMaps := 0;
      for m := 0 to High(EmissionMappingArray) do
        if EmissionMappingArray[m].Referenced > 0 then
          Inc(NumMaps);

      Grid := TmwGrid.create(nil);
      if NumMaps > 0 then
        try
          SetLength(InputMapGrid, 0);
          SetLength(InputMapGrid, Length(RegionArray), Length(EmissionMappingArray));
          SetLength(IsFirstGrid, 0);
          SetLength(IsFirstGrid, Length(RegionArray));
          for r := 0 to High(RegionArray) do
            IsFirstGrid[r] := true;
          // these get reinitialized after each year
          SetLength(OutputMapGrid, 0);
          SetLength(OutputMapGrid, Length(RegionArray));
          for r := 0 to High(RegionArray) do
            if RegionArray[r].IncludeInResults then
              begin
                RegID := RegionArray[r].ID;
                OutputMapGrid[r].RegionID := RegID;
                for m := 0 to High(EmissionMappingArray) do
                  if (EmissionMappingArray[m].Referenced > 0) then
                    begin
                      // The inputs are the various grids (pop/roads etc)
                      MapID := EmissionMappingArray[m].ID;
                      InputMapGrid[r, m].RegionID := RegID;
                      InputMapGrid[r, m].MapID := MapID;
                      InputFileNameSHT := Format('InputGrid_%d_%d.%s', [MapID, RegID, GridExtension]);
                      InputFileName := gl.AreaPath + InputFileNameSHT;
                      if not fileExists(InputFileName) then
                        RaiseLPError(AreaBranchID, RegID, CurrentAccountsID, gl.BaseYear, DMDActivityLevelID, 0, Format(_('Cannot find input grid file "%s".'), [InputFileNameSHT]), '', false, false)
                      else
                        begin
                          if not Grid.Open(InputFileName, UnknownDataType, true, MapGridFileTypeID, nil) then
                            RaiseLPError(AreaBranchID, RegID, CurrentAccountsID, gl.BaseYear, DMDActivityLevelID, 0, Format(_('Invalid input grid file "%s".'), [InputFileNameSHT]), '', false, false)
                          else
                            begin
                              NumCols := Grid.Header.NumberCols;
                              NumRows := Grid.Header.NumberRows;
                              NDV := Grid.Header.NodataValue;
                              Assert(NumRows > 0, Format('Zero rows in input grid file: "%s" in LoadMapGrids.', [InputFileNameSHT]));
                              Assert(Grid.Header.NumberCols > 0, Format('Zero cols in input grid file: "%s" in LoadMapGrids.', [InputFileNameSHT]));
                              if NumRows > MaxMapRows then
                                RaiseLPError(AreaBranchID, RegID, CurrentAccountsID, gl.BaseYear, DMDActivityLevelID, 0, Format(_('Too many rows (%d) in grid file "%s": Limit is %d.'), [NumRows, InputFileNameSHT, MaxMapRows]) + MemLimitTxt, '', false, false);
                              if NumCols > MaxMapCols then
                                RaiseLPError(AreaBranchID, RegID, CurrentAccountsID, gl.BaseYear, DMDActivityLevelID, 0, Format(_('Too many columns (%d) in grid file "%s": Limit is %d.'), [NumCols, InputFileNameSHT, MaxMapCols]) + MemLimitTxt, '', false, false);
                              if NumCols > gl.GlobalMapMaxCols then
                                gl.GlobalMapMaxCols := NumCols;
                              if NumRows > gl.GlobalMapMaxRows then
                                gl.GlobalMapMaxRows := NumRows;

                              SetLength(InputMapGrid[r, m].Values, 0);
                              SetLength(InputMapGrid[r, m].Values, NumRows, NumCols);
                              SetLength(InputMapGrid[r, m].IsDV, 0);
                              SetLength(InputMapGrid[r, m].IsDV, NumRows, NumCols);
                              if IsFirstGrid[r] then
                                begin
                                  SetLength(OutputMapGrid[r].Values, 0);
                                  // these are set up below in InitOutputMapGrid
                                  SetLength(OutputMapGrid[r].IsDV, 0);
                                  SetLength(OutputMapGrid[r].IsDV, NumRows, NumCols);
                                  OutputMapGrid[r].XLLCorner := Grid.Header.XllCenter;
                                  OutputMapGrid[r].YLLCorner := Grid.Header.YllCenter;
                                  OutputMapGrid[r].NumberRows := NumRows;
                                  OutputMapGrid[r].NumberCols := NumCols;
                                  OutputMapGrid[r].NumberCells := NumRows * NumCols;
                                end;
                              SetLength(OneRow, 0);
                              SetLength(OneRow, NumCols);
                              NumDV := 0;
                              for row := 0 to NumRows - 1 do
                                begin
                                  Grid.GetRow2(row, OneRow[0]);
                                  for col := 0 to NumCols - 1 do
                                    begin
                                      if not SameValue(OneRow[col], NDV, SameValueEpsilon) then
                                        begin
                                          InputMapGrid[r, m].Values[row, col] := OneRow[col];
                                          InputMapGrid[r, m].IsDV[row, col] := true;
                                          Inc(NumDV);
                                        end
                                      else
                                        begin
                                          InputMapGrid[r, m].Values[row, col] := 0;
                                          InputMapGrid[r, m].IsDV[row, col] := false;
                                        end;
                                    end;
                                end;
                              InputMapGrid[r, m].NumberDVCells := NumDV;
                              if IsFirstGrid[r] then // just do once for each region
                                begin
                                  OutputMapGrid[r].NumberDVCells := NumDV;
                                  for row := 0 to NumRows - 1 do
                                    for col := 0 to NumCols - 1 do
                                      OutputMapGrid[r].IsDV[row, col] := InputMapGrid[r, m].IsDV[row, col];
                                  IsFirstGrid[r] := false;
                                end;
                            end;
                        end;
                    end;
              end;
          result := true;
        finally
          Grid.free;
        end;
    end
  else
    result := true;
end;


// SQL.Text := Format('DELETE FROM %s', [TableName]);
// ExecSQL;


// HandleError (the TRzLauncher OnError handler) was deleted along with the
// sigcheck.exe shell-out -- CheckSignature was its only user, which the
// compiler confirmed (H2219 once the rewrite landed).

// -------------------------------------------------------------------------------------------------
//  Checks that a file carries a valid digital signature from the expected publisher, and returns
//  the publisher found and the reason for any failure.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.CheckSignature(const filename: string; WantedPublisher: string; var FoundPublisher: string; var ErrorCode: integer; var ErrorMsg: string): boolean;

// Verifies the Authenticode signature of a script natively (WinVerifyTrust via
// LEAPSignature.VerifyAuthenticodeSignature). Replaces the sigcheck.exe shell-out:
// SEI cannot redistribute a Sysinternals tool inside a signed product, the
// child process had no timeout, and every concurrent leapcore.exe worker raced
// on the shared %TEMP%\_LEAPTemp\sigcheck.txt.
//
// Result = true means "this file carries a valid signature", INDEPENDENT of
// who signed it. The publisher verdict travels in ErrorCode alone -- a file
// signed by someone else still returns true with ErrorCode 1. Callers test
// (not Result) or (ErrorCode <> 0).
//
// Error Codes
// 0 All good - signed by wanted publisher
// 1 signed but by another publisher (Result is still true)
// 2 not signed at all
// 3 error occurred during signature check (includes untrusted/expired chains)
// 4 (retired) VirusTotal verdict -- was dead code: ScriptHasPermission never enabled it
// 5 (retired) bad response from sigcheck -- no child process any more
// 6 (retired) shell execution error -- likewise
// 7 Bad or tampered signature
// 8 blank or missing filename
// 4/5/6 stay reserved so historical logs keep meaning.
//
// The wanted publisher matches against WantedPublisher OR ScriptPublisherSEIAlt:
// SEI re-signed under a new certificate CN in 2026 and both are live in the
// field (see LEAP2000.INC).

var
  SignerName: string;
  TrustStatus: HRESULT;
  Status: TAuthenticodeStatus;

begin
  result := false;
  ErrorCode := 3; // fail closed: any path that forgets to set this blocks
  ErrorMsg := '';
  FoundPublisher := '';

  if (trim(filename) = '') or (not fileExists(filename)) then
    begin
      ErrorCode := 8;
      ErrorMsg := _('No signature file.');
      exit;
    end;

  Status := VerifyAuthenticodeSignature(filename, SignerName, TrustStatus);
  FoundPublisher := SignerName;

  case Status of
    asValid:
      begin
        result := true; // signed and intact -- publisher verdict is separate
        if SignerName = '' then
          begin
            // A valid signature with no readable subject should not happen;
            // treat it as an unusable publisher rather than a pass.
            FoundPublisher := _('(unknown)');
            ErrorCode := 1;
            ErrorMsg := Format(_('The publisher of "%s" could not be determined.'), [ExtractFileName(filename)]);
          end
        else if Sametext(WantedPublisher, SignerName) or Sametext(ScriptPublisherSEIAlt, SignerName) then
          ErrorCode := 0
        else
          begin
            ErrorCode := 1;
            ErrorMsg := Format(_('"%s" not signed by SEI. Publisher is: "%s".'), [ExtractFileName(filename), FoundPublisher]);
          end;
      end;
    asNoSignature:
      begin
        ErrorCode := 2;
        if gl.NewScriptSecurityMode = ScriptModeSEIOnly then
          ErrorMsg := Format(_('"%s" not signed by SEI.'), [ExtractFileName(filename)])
        else
          ErrorMsg := Format(_('"%s" is not signed or has been edited since it was last signed.'), [ExtractFileName(filename)]);
      end;
    asBadSignature:
      begin
        ErrorCode := 7;
        ErrorMsg := Format(_('Bad or corrupted signature of "%s".'), [ExtractFileName(filename)]);
      end;
    asUntrusted:
      begin
        ErrorCode := 3;
        ErrorMsg := Format(_('The certificate used to sign "%s" could not be validated (error %.8x).'), [ExtractFileName(filename), TrustStatus]);
      end;
  else // asError
    begin
      ErrorCode := 3;
      ErrorMsg := Format(_('Error during signature check of "%s" (error %.8x).'), [ExtractFileName(filename), TrustStatus]);
    end;
  end;
end;


// -------------------------------------------------------------------------------------------------
//  In the LEAP program, passes the timer's tick to the code that translates the area's names.
//  LEAPCalc has no such timer.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.TranslateTimerTimer(Sender: TObject);
// The LEAP program does the work (DMGUI sets TranslateTimerScreen). LEAPCalc has no timer and nothing to do.
begin
  if Assigned(TranslateTimerScreen) then
    begin
      TranslateTimerScreen(Sender);
      exit;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Records a changed name or abbreviation in the area's current set of names (the set used for
//  translations of the area's names).
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.AddNametoSet(const TheTableName: string; VarID: integer; TheVal: string; IsName: boolean = true);

// VarID would be BranchID or equivalent

var
  TableTab, DataNamesTab: TnxTable;
  IDField, TableNameField, TableIDField, NameSetField: TField;
  SetID, TabID: integer;
  TabName: string;

begin
  // A changed name belongs to the set now in use. Finding the set by language code went wrong when two sets
  // shared a code: a set called "Turkish" saved with code EN took every English edit, and the default set
  // went stale, so switching back to it could not restore the names. CGH 2026-09-26
  SetID := gl.LastDataNameSetID;
  if (SetID <> -2) and (GetNameSetFromID(SetID).ID = -9) then
    SetID := -2;
  TableTab := TnxTable.create(nil);
  DataNamesTab := TnxTable.create(nil);
  try
    TableTab.database := Dictionary.DicDatabase;
    TableTab.TableName := 'Tables';
    TableTab.Open;
    DataNamesTab.database := datamodule1.nxDatabase;
    DataNamesTab.TableName := 'DataNames';
    DataNamesTab.Open;

    IDField := TableTab.FieldByName('IDField');
    TableNameField := TableTab.FieldByName('TableName');
    TableIDField := TableTab.FieldByName('TableID');
    NameSetField := TableTab.FieldByName('IsNameSet');
    if TableTab.Locate('Tablename', TheTableName, [loCaseInsensitive]) and NameSetField.AsBoolean then
      begin
        TabID := TableIDField.AsInteger;
        TabName := TableNameField.AsString;
        if DataNamesTab.Locate('TableID;FieldID;SetID', VarArrayOf([TabID, VarID, SetID]), []) then
          DataNamesTab.Edit
        else
          DataNamesTab.Append;
        DataNamesTab.FieldByName('TableID').AsInteger := TabID;
        DataNamesTab.FieldByName('TableName').AsString := TabName;
        DataNamesTab.FieldByName('FieldID').AsInteger := VarID;
        DataNamesTab.FieldByName('SetID').AsInteger := SetID;
        if IsName then
          DataNamesTab.FieldByName('Name').AsString := TheVal
        else
          DataNamesTab.FieldByName('Abbreviation').AsString := TheVal;
        DataNamesTab.FieldByName('DateChanged').AsDateTime := Now();
        DataNamesTab.Post;
      end;
    TableTab.Close;
    DataNamesTab.Close;
  finally
    TableTab.free;
    DataNamesTab.free;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  As AddNametoSet, taking the table, ID and value from the row being saved.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.AddNametoSet2(TheDataSet: TDataSet; const IDField, ValField: string; const IsName: boolean = true);

begin
  AddNametoSet(TnxTable(TheDataSet).TableName, TheDataSet.FieldByName(IDField).AsInteger, TheDataSet.FieldByName(ValField).AsString, IsName);
end;


// -------------------------------------------------------------------------------------------------
//  Loads the area's bookmarks into memory.
// -------------------------------------------------------------------------------------------------
procedure Tdatamodule1.InitLEAPBookmarks;

var
  b, BM, BX, BranchID, VID, SID, RID: integer;

begin
  with BookmarksTable do
    begin
      SetLength(gl.BookmarkList, 0);
      SetLength(gl.BookmarkList, MaxLEAPBookmarks + 1);
      for b := 1 to MaxLEAPBookmarks do
        gl.BookmarkList[b] := NoneBranchID;
      for b := 0 to High(BranchArray) do
        BranchArray[b].Bookmark := 0;
      Open;
      First;
      while not eof do
        begin
          BM := FieldByName('BMID').AsInteger;
          if Between(BM, 1, MaxLEAPBookmarks) then
            begin
              if GetLEAPBookmark(BM, BranchID, VID, SID, RID) then
                begin
                  gl.BookmarkList[BM] := BranchID;
                  BX := GetBranch(BranchID).index;
                  if (BX >= 0) then
                    BranchArray[BX].Bookmark := BM;
                end;
            end;
          Next;
        end;
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Returns the branch, variable, scenario and region that a numbered bookmark points to.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.GetLEAPBookmark(const BMNumber: integer; var BranchID, VariableID, ScenarioID, RegionID: integer): boolean;

begin
  with BookmarksTable do
    begin
      Open;
      if Locate('BMID', BMNumber, []) then
        begin
          BranchID := FieldByName('BranchID').AsInteger;
          VariableID := FieldByName('VariableID').AsInteger;
          RegionID := FieldByName('RegionID').AsInteger;
          ScenarioID := FieldByName('ScenarioID').AsInteger;
          result := true;
        end
      else
        begin
          BranchID := NoneBranchID;
          result := false;
        end;
    end;
end;


// -------------------------------------------------------------------------------------------------
//  Returns the number of the bookmark at a branch.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.GetLEAPBookmarkByBranchID(BranchID: integer): integer;

begin
  result := GetBranch(BranchID).Bookmark;
end;


// -------------------------------------------------------------------------------------------------
//  Passes the call to CheckFromToRegionsforTransmission in CalcOptimizationNEMO, where the code now
//  lives.
// -------------------------------------------------------------------------------------------------
function Tdatamodule1.CheckFromToRegionsforTransmission(var SourceBranchID, SourceLineID, ErrBranchID, ErrLineID: integer): boolean;
begin
  // PR-5.8b: body moved to CalcOptimizationNEMO.pas. Wrapper kept so the
  // class-method call shape remains identical for existing callers.
  result := CalcOptimizationNEMO.CheckFromToRegionsforTransmission(SourceBranchID, SourceLineID, ErrBranchID, ErrLineID);
end;

end.
