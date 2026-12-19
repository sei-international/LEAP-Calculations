// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcDataAccessDM
//  Purpose:    Implementation of the calculations' data-access interface on top of the area's data module (DM).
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

unit CalcDataAccessDM;

// ---------------------------------------------------------------------------
// Shared implementation of ICalcDataAccess used by both the IDE and the
// headless worker (LEAPCalc.exe).
//
// Delegates all data operations to TDataModule1 (DM.pas), the central
// data-access component instantiated by both processes. DictionaryModule
// is also accessed for DicDatabase and TEDVariables — these are
// dictionary-specific NexusDB resources that live in a separate
// datamodule.
//
// Wiring: LEAP.dpr (IDE) and LEAPCalc.dpr (worker) both call
// InitCalcDataAccess(TCalcDataAccessDM.Create(dm1)) at startup, before
// any calculation code runs.
// ---------------------------------------------------------------------------

interface

uses
  DB, nxDB, SEInxTable, LEAPUtil, CalcDataAccess, DM, DictionaryModule;

type
  TCalcDataAccessDM = class(TInterfacedObject, ICalcDataAccess)
  private
    FDM: Tdatamodule1;
  public
    constructor Create(ADM: Tdatamodule1);

    // Unit conversion
    function SameClassConvUnits(ConvFromUnit, ConvToUnit: integer;
      SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): double;
    function FuelConvUnits(ConvFromUnit, ConvToUnit: integer; FuelID: integer;
     SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): double;
    function ConvertUnits(ConvFromUnit, ConvToUnit: integer; EnergyContent, Density, TransportFuelUse: double;
      EnergyContentNumUnit, EnergyContentDenomUnit, TransportFuelUseNumUnit: integer;
      IsEnergy: boolean; var theresult: double; FuelID: integer = 0;
      SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): boolean;
    function ConvertFuelEconomy(FEVal: double; FromUnit, ToUnit: integer): double;

    // Data lookup
    function GetFuelIDFromBranchID(const BranchID: integer; GetNEMOID: boolean = false): integer;
    function GetDataUnit(BranchID, ParentID, VariableID: integer;
      var ScaleID, UnitID, DenomUnitID: integer; var UnitString: string): string;
    function GetValidVariablesForBranch(BranchID, ScenarioID: integer;
      var validVariable: TVariableList): boolean;
    function GetValidResultVariablesforBranch(BranchID, ScenarioID: integer;
      var validResult: TLEAPResultList): boolean;
    procedure GetAcUnitIDs(BranchID: integer;
      var ScaleID, numunitid, DenomUnitID: integer);

    // Optimization
    procedure CalcOptimization(const ModuleID, ScenarioID, LPLoop: integer);
    function CheckModelSolver(const ModuleID, ScenarioID: integer;
      var Model, Solver: integer): boolean;
    function GetOptimizedDemandBranches(const OptOneModule: boolean;
      const ScenarioID: integer; const GetUsefulBranches: boolean): TIntegerArray;

    // Transaction control
    procedure StartTransaction;
    procedure Commit;

    // Error handling
    procedure HandleLPException(E: ELEAPError; IsBuilder: boolean = false);
    procedure RaiseTEDError(TechID: integer; Messagestring: string);

    // Database / table access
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
  end;

implementation

constructor TCalcDataAccessDM.Create(ADM: Tdatamodule1);
begin
  inherited Create;
  FDM := ADM;
end;

{ Unit conversion }

function TCalcDataAccessDM.SameClassConvUnits(ConvFromUnit, ConvToUnit: integer;
  SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): double;
begin
  result := FDM.SameClassConvUnits(ConvFromUnit, ConvToUnit, SrcBranchID, SrcVariableID, SrcRegionID, SrcScenarioID, SrcYearID);
end;

function TCalcDataAccessDM.FuelConvUnits(ConvFromUnit, ConvToUnit: integer; FuelID: integer;
 SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): double;
begin
  result := FDM.FuelConvUnits(ConvFromUnit, ConvToUnit, FuelID, SrcBranchID, SrcVariableID, SrcRegionID, SrcScenarioID, SrcYearID);
end;

function TCalcDataAccessDM.ConvertUnits(ConvFromUnit, ConvToUnit: integer;
  EnergyContent, Density, TransportFuelUse: double;
  EnergyContentNumUnit, EnergyContentDenomUnit, TransportFuelUseNumUnit: integer;
  IsEnergy: boolean; var theresult: double; FuelID: integer = 0;
  SrcBranchID: integer=0; SrcVariableID: integer=0; SrcRegionID: integer=0; SrcScenarioID: integer=0; SrcYearID: integer=0): boolean;
begin
  result := FDM.ConvertUnits(ConvFromUnit, ConvToUnit, EnergyContent, Density, TransportFuelUse,
    EnergyContentNumUnit, EnergyContentDenomUnit, TransportFuelUseNumUnit,
    IsEnergy, theresult, FuelID, SrcBranchID, SrcVariableID, SrcRegionID, SrcScenarioID, SrcYearID);
end;

function TCalcDataAccessDM.ConvertFuelEconomy(FEVal: double; FromUnit, ToUnit: integer): double;
begin
  result := FDM.ConvertFuelEconomy(FEVal, FromUnit, ToUnit);
end;

{ Data lookup }

function TCalcDataAccessDM.GetFuelIDFromBranchID(const BranchID: integer; GetNEMOID: boolean = false): integer;
begin
  result := FDM.GetFuelIDFromBranchID(BranchID, GetNEMOID);
end;

function TCalcDataAccessDM.GetDataUnit(BranchID, ParentID, VariableID: integer;
  var ScaleID, UnitID, DenomUnitID: integer; var UnitString: string): string;
begin
  result := FDM.GetDataUnit(BranchID, ParentID, VariableID, ScaleID, UnitID, DenomUnitID, UnitString);
end;

function TCalcDataAccessDM.GetValidVariablesForBranch(BranchID, ScenarioID: integer;
  var validVariable: TVariableList): boolean;
begin
  result := FDM.GetValidVariablesForBranch(BranchID, ScenarioID, validVariable);
end;

function TCalcDataAccessDM.GetValidResultVariablesforBranch(BranchID, ScenarioID: integer;
  var validResult: TLEAPResultList): boolean;
begin
  result := FDM.GetValidResultVariablesforBranch(BranchID, ScenarioID, validResult);
end;

procedure TCalcDataAccessDM.GetAcUnitIDs(BranchID: integer;
  var ScaleID, numunitid, DenomUnitID: integer);
begin
  FDM.GetAcUnitIDs(BranchID, ScaleID, numunitid, DenomUnitID);
end;

{ Optimization }

procedure TCalcDataAccessDM.CalcOptimization(const ModuleID, ScenarioID, LPLoop: integer);
begin
  FDM.CalcOptimization(ModuleID, ScenarioID, LPLoop);
end;

function TCalcDataAccessDM.CheckModelSolver(const ModuleID, ScenarioID: integer;
  var Model, Solver: integer): boolean;
begin
  result := FDM.CheckModelSolver(ModuleID, ScenarioID, Model, Solver);
end;

function TCalcDataAccessDM.GetOptimizedDemandBranches(const OptOneModule: boolean;
  const ScenarioID: integer; const GetUsefulBranches: boolean): TIntegerArray;
begin
  result := FDM.GetOptimizedDemandBranches(OptOneModule, ScenarioID, GetUsefulBranches);
end;

{ Transaction control }

procedure TCalcDataAccessDM.StartTransaction;
begin
  FDM.nxDatabase.StartTransaction;
end;

procedure TCalcDataAccessDM.Commit;
begin
  FDM.nxDatabase.Commit;
end;

{ Error handling }

procedure TCalcDataAccessDM.HandleLPException(E: ELEAPError; IsBuilder: boolean = false);
begin
  FDM.HandleLPException(E, IsBuilder);
end;

procedure TCalcDataAccessDM.RaiseTEDError(TechID: integer; Messagestring: string);
begin
  FDM.RaiseTEDError(TechID, Messagestring);
end;

{ Database / table access }

function TCalcDataAccessDM.GetNxDatabase: TnxDatabase;
begin
  result := FDM.nxDatabase;
end;

function TCalcDataAccessDM.GetStaticData: TSEInxTable;
begin
  result := FDM.StaticData;
end;

function TCalcDataAccessDM.GetScenarioData: TSEInxTable;
begin
  result := FDM.ScenarioData;
end;

function TCalcDataAccessDM.GetMasterStructure: TSEInxTable;
begin
  result := FDM.MasterStructure;
end;

function TCalcDataAccessDM.GetTEDEnvData: TSEInxTable;
begin
  result := FDM.TEDEnvData;
end;

function TCalcDataAccessDM.GetTEDEffects: TSEInxTable;
begin
  result := FDM.TEDEffects;
end;

function TCalcDataAccessDM.GetUserVarData: TSEInxTable;
begin
  result := FDM.UserVarData;
end;

function TCalcDataAccessDM.GetLifeCycleData: TSEInxTable;
begin
  result := FDM.LifeCycleData;
end;

function TCalcDataAccessDM.GetStaticDataExpression: TFloatField;
begin
  result := FDM.StaticDataExpression;
end;

function TCalcDataAccessDM.GetScenarioDataExpression: TWideMemoField;
begin
  result := FDM.ScenarioDataExpression;
end;

// Dictionary database — separate NexusDB instance from the main area DB.
// Used by ExpressionUnit.InitFnList to load custom function definitions.
function TCalcDataAccessDM.GetDicDatabase: TnxDatabase;
begin
  result := Dictionary.DicDatabase;
end;

// TED variable definitions table from the dictionary DB.
// Used by ExpressionUnit.GetVariableID for name-to-ID lookup.
function TCalcDataAccessDM.GetTEDVariables: TSEInxTable;
begin
  result := Dictionary.TEDVariables;
end;

end.
