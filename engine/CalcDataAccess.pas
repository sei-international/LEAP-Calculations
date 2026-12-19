// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcDataAccess
//  Purpose:    The data-access interface through which the calculations read an area's data.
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

unit CalcDataAccess;

// ---------------------------------------------------------------------------
// Calc-engine data access abstraction.
//
// ICalcDataAccess decouples the three calculation units (ExpressionUnit,
// TranCalc, DemandCalc) from TDataModule1. Both the IDE (LEAP.dpr) and
// the headless worker (LEAPCalc.dpr) inject TCalcDataAccessDM, which
// wraps dm1 against the host's NexusDB session.
//
// CalcData is an intentionally public var (not a function) for zero-overhead
// access from inner calculation loops that may execute millions of times per
// model run.
//
// Invariant: CalcData must be assigned before any calc code runs.
// The host calls InitCalcDataAccess once at startup.
// ---------------------------------------------------------------------------

interface

uses
  SysUtils, DB, nxDB, SEInxTable, LEAPUtil;

type
  /// Primary data gateway for the calculation engine.
  /// All database, unit-conversion, and optimization operations that the
  /// calc engine needs from the host are surfaced through this interface.
  ICalcDataAccess = interface
    ['{F8A3B2C1-D4E5-4F6A-8B9C-0D1E2F3A4B5C}']

    // --- Unit conversion ---------------------------------------------------
    // LEAP's internal energy unit system. All calc results are computed in
    // base units (GJ for energy) and converted on output.

    /// Convert between units of the same dimension (e.g., GJ -> MJ).
    function SameClassConvUnits(ConvFromUnit, ConvToUnit: integer;
      SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): double;

    /// Convert between units when fuel-specific energy content matters
    /// (e.g., tonnes of coal -> GJ requires the coal's energy content).
    function FuelConvUnits(ConvFromUnit, ConvToUnit: integer; FuelID: integer;
     SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): double;

    /// General cross-dimension conversion. Returns false if the conversion
    /// is not possible (incompatible unit classes).
    function ConvertUnits(ConvFromUnit, ConvToUnit: integer; EnergyContent, Density, TransportFuelUse: double;
      EnergyContentNumUnit, EnergyContentDenomUnit, TransportFuelUseNumUnit: integer;
      IsEnergy: boolean; var theresult: double; FuelID: integer = 0;
      SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): boolean;

    /// Convert fuel economy values (e.g., km/L -> L/100km).
    function ConvertFuelEconomy(FEVal: double; FromUnit, ToUnit: integer): double;

    // --- Data lookup -------------------------------------------------------
    // Branch-tree queries used during expression evaluation and demand calc.

    /// Map a demand/transformation branch to its associated fuel ID.
    /// GetNEMOID = true returns the NEMO fuel ID instead of the LEAP ID.
    function GetFuelIDFromBranchID(const BranchID: integer; GetNEMOID: boolean = false): integer;

    /// Retrieve the display unit and scale for a branch/variable combination.
    function GetDataUnit(BranchID, ParentID, VariableID: integer;
      var ScaleID, UnitID, DenomUnitID: integer; var UnitString: string): string;

    /// List variables that have data entered for a given branch + scenario.
    function GetValidVariablesForBranch(BranchID, ScenarioID: integer;
      var validVariable: TVariableList): boolean;

    /// List result variables available for a given branch + scenario.
    function GetValidResultVariablesforBranch(BranchID, ScenarioID: integer;
      var validResult: TLEAPResultList): boolean;

    /// Get activity-level unit IDs for a branch (scale, numerator, denominator).
    procedure GetAcUnitIDs(BranchID: integer;
      var ScaleID, numunitid, DenomUnitID: integer);

    // --- Optimization ------------------------------------------------------
    // LP solver integration for LEAP-NEMO optimization runs.

    /// Run the LP optimization for a single module/scenario/loop.
    procedure CalcOptimization(const ModuleID, ScenarioID, LPLoop: integer);

    /// Verify that a valid model/solver combination is configured.
    /// Returns false (with Model/Solver = -1) if not configured.
    function CheckModelSolver(const ModuleID, ScenarioID: integer;
      var Model, Solver: integer): boolean;

    /// Get the list of demand branches that feed into the optimized module.
    function GetOptimizedDemandBranches(const OptOneModule: boolean;
      const ScenarioID: integer; const GetUsefulBranches: boolean): TIntegerArray;

    // --- Transaction control -----------------------------------------------
    // Calc units call these instead of CalcData.nxDatabase.StartTransaction
    // directly, so each process (IDE or worker) can use its own
    // TnxTransContext with Snapshot Isolation without changing any calc code.

    /// Begin a short-lived write transaction (DeviceParents, ResultsStructure).
    procedure StartTransaction;
    /// Commit the current write transaction.
    procedure Commit;

    // --- Error handling ----------------------------------------------------

    /// Show error UI in the IDE and navigate to the offending branch/variable.
    procedure HandleLPException(E: ELEAPError; IsBuilder: boolean = false);

    /// Raise a TED-specific error (technology/environmental database).
    procedure RaiseTEDError(TechID: integer; Messagestring: string);

    // --- Database / table access -------------------------------------------
    // Direct NexusDB table references for inner-loop data reads.
    // These are in-process tables (no network round-trip), used heavily
    // by ExpressionUnit's expression evaluator.

    function GetNxDatabase: TnxDatabase;
    function GetStaticData: TSEInxTable;
    function GetScenarioData: TSEInxTable;
    function GetMasterStructure: TSEInxTable;
    function GetTEDEnvData: TSEInxTable;
    function GetTEDEffects: TSEInxTable;
    function GetUserVarData: TSEInxTable;
    function GetLifeCycleData: TSEInxTable;
    function GetStaticDataExpression: TFloatField;
    function GetScenarioDataExpression: TWideMemoField;
    function GetDicDatabase: TnxDatabase;
    function GetTEDVariables: TSEInxTable;

    property nxDatabase: TnxDatabase read GetNxDatabase;
    property StaticData: TSEInxTable read GetStaticData;
    property ScenarioData: TSEInxTable read GetScenarioData;
    property MasterStructure: TSEInxTable read GetMasterStructure;
    property TEDEnvData: TSEInxTable read GetTEDEnvData;
    property TEDEffects: TSEInxTable read GetTEDEffects;
    property UserVarData: TSEInxTable read GetUserVarData;
    property LifeCycleData: TSEInxTable read GetLifeCycleData;
    property StaticDataExpression: TFloatField read GetStaticDataExpression;
    property ScenarioDataExpression: TWideMemoField read GetScenarioDataExpression;
    /// Dictionary database — used by InitFnList to load custom function defs.
    property DicDatabase: TnxDatabase read GetDicDatabase;
    /// TED variable definitions table — used by GetVariableID for name lookup.
    property TEDVariables: TSEInxTable read GetTEDVariables;
  end;

/// Inject the data-access implementation. Called once at startup (LEAP.dpr).
procedure InitCalcDataAccess(ACalcData: ICalcDataAccess);

var
  /// Global data gateway — used directly by calc-engine inner loops.
  /// Intentionally a var (not a function) to avoid per-call overhead.
  CalcData: ICalcDataAccess;

implementation

procedure InitCalcDataAccess(ACalcData: ICalcDataAccess);
begin
  CalcData := ACalcData;
end;

end.
