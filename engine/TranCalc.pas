// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       TranCalc
//  Purpose:    Transformation (energy supply) calculations: modules, processes, dispatch, capacity expansion and their indicators.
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

unit TranCalc;

// ---------------------------------------------------------------------------
// Dependencies:
// CalcResults       — binary results I/O (WriteResult, ReadResult, etc.)
// CalcResultsQuery  — aggregation queries and table-based result operations
// (CalcSaveDataAsResults, CalcZapResults dispatchers)
// No dependency on Results.pas, ResultsModule, MainForm, or DM.
// ---------------------------------------------------------------------------

interface

uses SysUtils, DB, LEAPUtil, ExpressionUnit, nxDB,
  // Calc-engine result abstractions (no IDE dependency)
  CalcResults, CalcResultsQuery,
  SEInxTable, Math, Variants, gnugettext;

procedure SetUpStaticTransformationData;
function GetEndogAddition(const BranchID, RegionID, YearID: integer): double;
procedure PutEndogAddition(const BranchID, RegionID, YearID: integer; const TheValue: double);
procedure ZeroEndogAdditionRegionYear(const RegionID, YearID: integer);
procedure DimEndogAdditions;
procedure ZeroEndogAdditions;
procedure InitSystemLoadShapes; // called once
procedure MakeOneLoadShape(const TheBranchID, VariableID, RegionID, ScenarioID, YearID, TheFuelID: integer; const FuelName: string; var TheLoadShape: TFuelLoadShape);
procedure BuildSystemLoadShapes(const RegionID, ScenarioID, YearID: integer); // called for each year/region -gets reqritten for each scenario
procedure InitializeFuelResults;
procedure SetUpModOrders(RegionID, ScenarioID: integer; IsFirstScen: boolean);
procedure CalculateTotalEnergyRequirements(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer);
procedure PrepareOutputsData(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer);
procedure PrepareRegionalModuleData(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer);
procedure CalcSimpleModule(const ModuleID, RegionID, ScenarioID, YearID: integer; IsOpCalc: boolean);
procedure PreparePrevYearEndogCapacity(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer);
procedure GetUnitFeedStockAndAuxCosts(const ProcessID, RegionID, ScenarioID, YearID: integer; var UnitFeedCost, UnitAuxCost: double);
procedure PrepareProcessEfficiency(const ModuleID, ProcessID, RegionID, ScenarioID, YearID, effMethod: integer; var EffValue: double);
procedure PrepareProcessData(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer; LPLoop: integer; IsOpCalc: boolean);
procedure CalculateUnplannedCapacity(const ModuleID, OptModuleID, RegionID, ScenarioIndex, ScenarioID, YearID: integer);
procedure CalcInputEmissions(IsFeed: boolean; ModuleID, BranchID, RegionID, ScenarioID, YearID: integer; TypeString: string; FuelUse: double; FuelID: integer; Efficiency, CapAdded: double; var TotExtCost: double);
function GetAuxBranchID(AuxCategoryID, FuelID: integer): integer;
procedure CalculateInputResults(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration: integer; IsOpCalc: boolean);
procedure CalculateCoProductResults(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer);
procedure CalculateOutputResults(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration, LPLoop: integer);
function GetAnnualizationFactor(const AnnMethod: integer; CapCost, SalvageValue, IR: double; Life, TimePeriod: integer): double;
procedure CalculateProcessCostResults(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration: integer);
procedure WriteTimeSlicedInputs(const ModuleID, RegionID, ScenarioID, YearID: integer);
procedure WriteTimeSliceResults;
procedure PrepareLoadCurve(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, LPLoop: integer; IsOpCalc: boolean);
procedure CalculateLoadFactor(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID, LPLoop: integer);
procedure DispatchProcesses(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID, LPLoop: integer);
procedure CalcRequiredReserveMargin(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer);
procedure CalculateModule(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration, LPLoop: integer; IsOpCalc: boolean);
procedure PrepareModuleAdditions;
procedure WriteSecProdCosts(RegionID, ScenarioID, YearID: integer);
procedure PrepExports(RegionID, ScenarioID, YearID: integer);
procedure WriteResourceRequirements(const OptModuleID, LPLoop, RegionID, ScenarioID, YearID: integer);
procedure GetBaseYearStocks;
procedure CheckLoadShapesandOutputs(ScenarioID, OptModuleID: integer);
procedure CheckConnections(RegionID: integer);
procedure AddStatDiffs(RegionID, ScenarioID, YearID: integer; IsStatDiff: boolean; IsFinal: boolean = true);
procedure MakeIndicatorBranches;
procedure MakeNonEnergyBranches;
procedure CalcIndicators(const ScenarioID: integer);
procedure CalcNonEnergy(RegionID, ScenarioID, YearID: integer);
procedure ScanKeyAssumptions;
procedure FindUnmetRequirements(Iteration, RegionID, ScenarioID, YearID: integer; var TotalUnmet, TotalSurplus: double);
procedure CalcPrimaryDemands(RegionID, ScenarioID, YearID: integer);
procedure WriteCapCosts(const ScenarioID: integer);
procedure CheckOptmizationSettings(OptModuleID, ScenarioID: integer);
procedure MainCalculation(ScenarioID: integer; IsFirstScen, AllZap: boolean);

implementation

uses
  // Calc-engine abstractions (injected at startup, no IDE dependency)
  DemandCalc, CalcProgress, CalcDiagnostics, CalcDataAccess,
  System.Generics.Collections, // CheckConnections' per-module fuel lists
  CalcProfile; // block timing, marker-gated. CGH 2026-10-22

const
  OneMB = 1024 * 1024;
  OneKB = 1;
  BeyondLastModIndex = 9999;

Type
  NEBranchRec = record
    BranchID, SectorID: integer;
  end;

var
  OutputResultGJ: T2DimDoubleArray;
  TotCapCost, TotSalvageValue: T3DimDoubleArray;
  IndicBranches: TIntegerArray;
  NEBranches: Array of NEBranchRec;
  AbandonCalcMsg: string;
  StaticFuelData: array of TStaticFuelData;
  CalcTimeSliceArray: array of TimeSliceRecord;
  // #356: how to spread a fuel that has no system load shape of its own. FuelShapeProcs holds the
  // processes that burn it, whose own generation across the slices is the best answer available -
  // a wind or solar process is generating exactly when its fuel is arriving. FuelShapeFromFuel is
  // the coarser fallback: the fuel produced by the module those processes sit in. Both are indexed
  // by used fuel index; empty and -1 mean there is nothing to borrow. See _BuildFuelShapeFallbacks.
  FuelShapeProcs: array of TIntegerArray;
  FuelShapeFromFuel: TIntegerArray;
  // #356: true for a fuel that transformation PRODUCES. Its primary supply is only a residual -
  // imports and stock change - so it has no meaningful time-sliced primary supply, and the old
  // NEMO-side code excluded exactly these (not GetNemoFuel(..).TRNOutputFuel). Rebuilt here from the
  // module output categories because the NEMO fuel list does not exist in a simulated scenario.
  FuelIsTranOutput: array of boolean;

// -------------------------------------------------------------------------------------------------
//  Works out, for each fuel, which Transformation processes consume it, so that a fuel with no
//  system load shape of its own can be spread over the time slices in step with the output of the
//  processes that use it.
// -------------------------------------------------------------------------------------------------
procedure _BuildFuelShapeFallbacks;

// #356: a fuel with no system load shape still has to be spread across the time slices somehow.
// A fuel consumed ONLY as an input to transformation is drawn when the module that burns it is
// producing, so it follows the shape of that module's output. Fuels that demand also burns are
// left alone - their timing is not the module's to decide. Anything with no shape after this is
// spread evenly by the hours in each slice, which is decided at the point of use.
//
// Structural only: which fuels have shapes and which processes take which inputs do not vary by
// scenario, region or year, so this is built once per calculation.

var
  m, p, k, ModuleID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID,
    FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID, OutFuelID, InFuelID, UX, OutFID, OutFUX: integer;
  ModuleIDArray, PArray, BArray: TIntegerArray;

  // -----------------------------------------------------------------------------------------------
  //  Says whether a fuel has a system load shape, by looking at the Load Shapes branches
  //  themselves.
  // -----------------------------------------------------------------------------------------------
  function _HasSystemLoadShape(const TheFuelID: integer): boolean;

  // Asked of the Load Shapes branches themselves, which is what InitSystemLoadShapes builds
  // FuelLoadShape from. Not of FuelLoadShape: MainCalculation calls this BEFORE Simulation/
  // OptimizationCalc run InitSystemLoadShapes, so FuelLoadShape was still empty in the first
  // calculation of a process and still held the previous calculation's entries in every later one.
  // The first scenario calculated therefore borrowed no shape at all and spread every
  // transformation fuel flat by the hours, while the same scenario calculated second did not - in
  // the IDE the first scenario of every Calculate, in parallel the first cell each worker got.

  var
    i: integer;
    LSArray: TIntegerArray;

  begin
    result := false;
    LSArray := GetChildIDArray(LoadShapesBranchID);
    for i := 0 to High(LSArray) do
      if GetBranch(LSArray[i]).FuelID = TheFuelID then
        exit(true);
  end;

  // -----------------------------------------------------------------------------------------------
  //  Records that a process consumes the fuel of one of its feedstock or auxiliary fuel branches.
  // -----------------------------------------------------------------------------------------------
  procedure _NoteInput(const TheBranchID, TheProcessID, TheOutFuelID: integer);

  var
    FID, FUX: integer;

  begin
    FID := CalcData.GetFuelIDFromBranchID(TheBranchID);
    if FID <= 0 then
      exit;
    FUX := GetFuel(FID).UsedIndex;
    if (FUX < 0) or (FUX > High(FuelShapeFromFuel)) then
      exit;
    // EVERY fuel, and every process that burns it. Not only fuels without a shape, and not only
    // fuels demand never touches: this feeds the TRANSFORMATION side of the report, and gas burned
    // in a power station follows that station's dispatch whether or not households also burn gas
    // and whether or not gas has a system load shape of its own.
    if IsInArray(TheProcessID, FuelShapeProcs[FUX]) = -1 then
      AddToIntegerArray(FuelShapeProcs[FUX], TheProcessID, 0, false);
    // The coarser fallback borrows the shape of what the module produces, so it needs that output
    // to have a shape. First module to claim the fuel wins.
    if (TheOutFuelID > 0) and (FuelShapeFromFuel[FUX] = -1) and _HasSystemLoadShape(TheOutFuelID) then
      FuelShapeFromFuel[FUX] := TheOutFuelID;
  end;

begin
  SetLength(FuelShapeFromFuel, Length(UsedFuelArray));
  SetLength(FuelShapeProcs, 0);
  SetLength(FuelShapeProcs, Length(UsedFuelArray));
  SetLength(FuelIsTranOutput, 0);
  SetLength(FuelIsTranOutput, Length(UsedFuelArray));
  for k := 0 to High(FuelShapeFromFuel) do
    FuelShapeFromFuel[k] := -1;
  if not (gl.ShowTransformation and gl.ShowLoadShapes) then
    exit;
  ModuleIDArray := GetChildIDArray(TransformationBranchID);
  for m := 0 to High(ModuleIDArray) do
    begin
      ModuleID := ModuleIDArray[m];
      if not BranchExists(ModuleID) then
        continue;
      // Deliberately NOT skipped when the module's output has no load shape. Its processes still
      // dispatch, and that dispatch is what the fuels they burn should follow. Only the borrowed
      // output shape needs the output to have one, which _NoteInput tests for itself. Skipping the
      // module here meant a fuel burned by two modules was shaped by only one of them.
      OutFuelID := GetFirstOutputFuelID(ModuleID);
      GetProcessOutputCategoryID(ModuleID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID);
      // Every fuel this module produces, not just the first: those are the fuels whose supply is not
      // primary and which therefore stay out of the time-sliced primary supply report.
      if OutputCategoryID <> -1 then
        begin
          BArray := GetChildIDArray(OutputCategoryID);
          for k := 0 to High(BArray) do
            begin
              OutFID := CalcData.GetFuelIDFromBranchID(BArray[k]);
              if OutFID > 0 then
                begin
                  OutFUX := GetFuel(OutFID).UsedIndex;
                  if (OutFUX >= 0) and (OutFUX <= High(FuelIsTranOutput)) then
                    FuelIsTranOutput[OutFUX] := true;
                end;
            end;
        end;
      if ProcessCategoryID = -1 then
        continue;
      PArray := GetChildIDArray(ProcessCategoryID);
      for p := 0 to High(PArray) do
        begin
          GetFeedAuxCategoryID(PArray[p], FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID);
          if FeedCategoryID <> -1 then
            begin
              BArray := GetChildIDArray(FeedCategoryID);
              for k := 0 to High(BArray) do
                _NoteInput(BArray[k], PArray[p], OutFuelID);
            end;
          if AuxCategoryID <> -1 then
            begin
              BArray := GetChildIDArray(AuxCategoryID);
              for k := 0 to High(BArray) do
                _NoteInput(BArray[k], PArray[p], OutFuelID);
            end;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Before a calculation, reads the settings of every Transformation module that do not change over
//  time (its processes, outputs, units and options) into memory, and stops or warns where a module
//  is not set up properly.
// -------------------------------------------------------------------------------------------------
procedure SetUpStaticTransformationData;

var
  BIndex, f, FirstProcID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID, ModID, SX, M, mm, O, i, j, P: integer;
  PIDArray, OIDArray: TIntegerArray;
  ConvFac: double;

begin
  begin
    AbandonCalcMsg := _('Abandon calculation now (yes) or create a warning diagnostic message (no)?');
    if not gl.ShowTransformation then
      begin
        gl.NumModules := 0;
        SetLength(StaticModuleData, 0);
        SetLength(StaticFuelData, 0);
      end
    else
      begin
        SX := GetBranch(TransformationBranchID).Index;
        gl.NumModules := Length(BranchArray[SX].ChildID);
        SetLength(StaticFuelData, Length(UsedFuelArray));
        for f := 0 to High(StaticFuelData) do
          begin
            StaticFuelData[f].AlreadyWarnSurplusExported := false;
            StaticFuelData[f].AlreadyWarnSurplusWasted := false;
            StaticFuelData[f].AlreadyWarnSurplusPassedOn := false;
            StaticFuelData[f].AlreadyWarnUnmetExportReq := false;
          end;

        SetLength(StaticModuleData, 0);
        SetLength(StaticModuleData, gl.NumModules);
        mm := 0;
        for M := 0 to gl.NumModules - 1 do
          begin
            ModID := BranchArray[SX].ChildID[M];
            if ModuleVisibleInAnyRegion(ModID) then
              begin
                StaticModuleData[mm].AlreadyWarn100 := false;
                StaticModuleData[mm].AlreadyWarnZero := false;
                StaticModuleData[mm].AlreadyWarnProd := false;
                StaticModuleData[mm].AlreadyWarnExceededAvail := false;
                StaticModuleData[mm].AlreadyWarnMoreEnergy := false;
                StaticModuleData[mm].AlreadyWarnIgnoreLosses100 := false;
                StaticModuleData[mm].AlreadyWarnModuleOutOfOrder := false;
                StaticModuleData[mm].AlreadyWarnZeroLoadShape := false;

                StaticModuleData[mm].Index := mm;
                StaticModuleData[mm].Name := GetBranchName(ModID);
                if GetFuelFromName(StaticModuleData[mm].Name).ID <> -1 then
                  AddDiagNosticMessage(ModID, -1, FirstRegionID, CurrentAccountsID, gl.BaseYear, cmtWarning, Format(_('Module "%s" shares a name with a fuel.  This may cause problems including errors in the display of Sankey Diagrams.'), [StaticModuleData[mm].Name]));

                StaticModuleData[mm].ModuleID := ModID;
                BIndex := GetBranch(ModID).Index;
                BranchArray[BIndex].ModuleIndex := mm;
                StaticModuleData[mm].BranchIndex := BIndex;
                GetProcessOutputCategoryID(ModID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID);
                PIDArray := GetChildIDArray(ProcessCategoryID);
                StaticModuleData[mm].NumProcesses := Length(PIDArray);
                StaticModuleData[mm].IsSimple := StaticGetExpressionB(ModID, mDataLSimple);
                StaticModuleData[mm].EfficiencyMethod := StaticGetExpressionI(ModID, mDataEfficiencyMethod);
                if (StaticModuleData[mm].NumProcesses <= 0) then
                  RaiseLPError(ModID, FirstRegionID, CurrentAccountsID, gl.BaseYear, 0, 0, Format(_('No processes in module "%s".'), [StaticModuleData[mm].Name]), '', false, true);
                FirstProcID := 0;
                if StaticModuleData[mm].IsSimple then
                  begin
                    StaticModuleData[mm].NumOutputs := 0;
                    SetLength(StaticModuleData[mm].OutputData, 0);
                    StaticModuleData[mm].LCostData := BranchArray[BIndex].CostData;
                    StaticModuleData[mm].LCapacityData := false;
                    StaticModuleData[mm].LoadCurveData := false;
                    StaticModuleData[mm].LOutputCapacity := true;
                    StaticModuleData[mm].LEndogOutputShares := false;
                  end
                else
                  begin
                    FirstProcID := PIDArray[0];
                    StaticModuleData[mm].LEndogOutputShares := StaticGetExpressionB(ModID, mDataEndogOutputShares);
                    StaticModuleData[mm].LOutputCapacity := StaticGetExpressionB(ModID, mDataLOutputCapacity);
                    StaticModuleData[mm].LastBuildIndex := 0;
                    StaticModuleData[mm].RegionHiddenIndex := -1;
                    StaticModuleData[mm].RegionHiddenID := -1;
                    StaticModuleData[mm].ImportUnitID := StaticGetExpressionI(ModID, mDataImportsUnit);
                    StaticModuleData[mm].ImportScale := StaticGetExpressionI(ModID, mDataImportsScale);
                    StaticModuleData[mm].ExportUnitID := StaticGetExpressionI(ModID, mDataExportsUnit);
                    StaticModuleData[mm].ExportScale := StaticGetExpressionI(ModID, MDataExportsScale);
                    StaticModuleData[mm].ImportUnitFactor := CalcData.SameClassConvUnits(StaticModuleData[mm].ImportUnitID, GigajoulesUnit) * DataScaleFactor(StaticModuleData[mm].ImportScale);
                    StaticModuleData[mm].ExportUnitFactor := CalcData.SameClassConvUnits(StaticModuleData[mm].ExportUnitID, GigajoulesUnit) * DataScaleFactor(StaticModuleData[mm].ExportScale);
                    StaticModuleData[mm].DenomFac := CalcData.SameClassConvUnits(BranchArray[BIndex].PriceDenomUnit, GigajoulesUnit);
                    if StaticModuleData[mm].DenomFac <> 0 then
                      StaticModuleData[mm].PriceUnitFactor := CalcData.SameClassConvUnits(BranchArray[BIndex].PriceUnit, DollarsUnit) * DataScaleFactor(BranchArray[BIndex].PriceScale) / StaticModuleData[mm].DenomFac
                    else
                      StaticModuleData[mm].PriceUnitFactor := 0;
                    StaticModuleData[mm].LCoProductData := BranchArray[BIndex].LCoProductData;
                    StaticModuleData[mm].CoProductFuelID := BranchArray[BIndex].CoProductFuelID;
                    StaticModuleData[mm].CoProductFuelIndex := GetFuel(StaticModuleData[mm].CoProductFuelID).UsedIndex;
                    StaticModuleData[mm].LCostData := BranchArray[BIndex].CostData;
                    StaticModuleData[mm].LCapacityData := BranchArray[BIndex].CapacityData;
                    StaticModuleData[mm].LoadCurveData := ModuleHasLoadCurve(ModID);
                    OIDArray := GetChildIDArray(OutputCategoryID);
                    StaticModuleData[mm].NumOutputs := Length(OIDArray);
                    if (StaticModuleData[mm].NumOutputs <= 0) then
                      RaiseLPError(ModID, FirstRegionID, CurrentAccountsID, gl.BaseYear, 0, 0, Format(_('No outputs in module "%s".'), [StaticModuleData[mm].Name]), '', false, true);
                  end;
                if BranchArray[BIndex].CapacityUnit <= 0 then
                  RaiseLPError(FirstProcID, FirstRegionID, CurrentAccountsID, gl.BaseYear, ProcessExogCapacityID, 0, Format(_('Capacity unit not specified in module "%s".'), [StaticModuleData[mm].Name]), '', false, true);
                StaticModuleData[mm].CapacityConvFactor := CalcData.SameClassConvUnits(BranchArray[BIndex].CapacityUnit, KilowattsUnit) * DataScaleFactor(BranchArray[BIndex].CapacityScale);
                if BranchArray[BIndex].BYOutputUnit <= 0 then
                  RaiseLPError(FirstProcID, FirstRegionID, CurrentAccountsID, gl.BaseYear, ProcessHistoricalProductionID, 0, _('Historical production unit not specified.'), '', false, true);
                StaticModuleData[mm].BYOutputConvFactor := CalcData.SameClassConvUnits(BranchArray[BIndex].BYOutputUnit, GigajoulesUnit) * DataScaleFactor(BranchArray[BIndex].BYOutputScale);
                if (BranchArray[BIndex].HRDenomUnitID <= 0) or (BranchArray[BIndex].HRNumUnitID <= 0) then
                  RaiseLPError(FirstProcID, FirstRegionID, CurrentAccountsID, gl.BaseYear, ProcessHeatRateID, 0, _('Heat rate unit not specified.'), '', false, true);
                if CalcData.SameClassConvUnits(BranchArray[BIndex].HRDenomUnitID, GigajoulesUnit) <> 0 then
                  StaticModuleData[mm].HeatRateConvFactor := CalcData.SameClassConvUnits(BranchArray[BIndex].HRNumUnitID, GigajoulesUnit) * DataScaleFactor(BranchArray[BIndex].HRScale) / CalcData.SameClassConvUnits(BranchArray[BIndex].HRDenomUnitID, GigajoulesUnit)
                else
                  StaticModuleData[mm].HeatRateConvFactor := 0;

                if StaticModuleData[mm].LCostData and gl.ShowCosts then
                  begin
                    if BranchArray[BIndex].CostUnit <= 0 then
                      RaiseLPError(ModID, FirstRegionID, CurrentAccountsID, gl.BaseYear, ModuleCostID, 0, _('Module cost unit not specified.'), '', false, true);
                    StaticModuleData[mm].ModCostConvFactor := CalcData.SameClassConvUnits(BranchArray[BIndex].CostUnit, DollarsUnit) * DataScaleFactor(BranchArray[BIndex].CostScale);
                    if StaticModuleData[mm].LCapacityData then
                      begin
                        if BranchArray[BIndex].CapCostUnit <= 0 then
                          RaiseLPError(FirstProcID, FirstRegionID, CurrentAccountsID, gl.BaseYear, ProcessCapitalCostID, 0, _('Capital cost unit not specified.'), '', false, true);
                        if CalcData.SameClassConvUnits(StaticGetExpressionI(ModID, mDataCapacityUnit), KilowattsUnit) <> 0 then
                          StaticModuleData[mm].CapCostConvFactor := CalcData.SameClassConvUnits(BranchArray[BIndex].CapCostUnit, DollarsUnit) * DataScaleFactor(BranchArray[BIndex].CapCostScale) / CalcData.SameClassConvUnits(StaticGetExpressionI(ModID, mDataCapacityUnit), KilowattsUnit)
                        else
                          StaticModuleData[mm].CapCostConvFactor := 0;
                        if BranchArray[BIndex].FixOMCostUnit <= 0 then
                          RaiseLPError(FirstProcID, FirstRegionID, CurrentAccountsID, gl.BaseYear, ProcessFixedOMCostID, 0, _('Fixed O&M cost unit not specified.'), '', false, true);
                        StaticModuleData[mm].FixOMCostConvFactor := CalcData.SameClassConvUnits(BranchArray[BIndex].FixOMCostUnit, DollarsUnit) * DataScaleFactor(BranchArray[BIndex].FixOMCostScale) / CalcData.SameClassConvUnits(BranchArray[BIndex].CapacityUnit, KilowattsUnit);
                      end;
                    if BranchArray[BIndex].VarOMCostUnit <= 0 then
                      RaiseLPError(FirstProcID, FirstRegionID, CurrentAccountsID, gl.BaseYear, ProcessVariableOMCostID, 0, _('Variable O&M cost unit not specified.'), '', false, true);
                    if BranchArray[BIndex].VarOMCostDenomUnit <= 0 then
                      RaiseLPError(FirstProcID, FirstRegionID, CurrentAccountsID, gl.BaseYear, ProcessVariableOMCostID, 0, _('Variable O&M cost denominator unit not specified.'), '', false, true);
                    ConvFac := CalcData.SameClassConvUnits(BranchArray[BIndex].VarOMCostDenomUnit, GigajoulesUnit);
                    if ConvFac <> 0 then
                      StaticModuleData[mm].VarOMCostConvFactor := CalcData.SameClassConvUnits(BranchArray[BIndex].VarOMCostUnit, DollarsUnit) * DataScaleFactor(BranchArray[BIndex].VarOMCostScale) / ConvFac
                    else
                      StaticModuleData[mm].VarOMCostConvFactor := 0;
                  end;
                SetLength(StaticModuleData[mm].OutputData, StaticModuleData[mm].NumOutputs);
                for O := 0 to StaticModuleData[mm].NumOutputs - 1 do
                  begin
                    BIndex := GetBranch(OIDArray[O]).Index;
                    StaticModuleData[mm].OutputData[O].BranchID := OIDArray[O];
                    StaticModuleData[mm].OutputData[O].BranchIndex := BIndex;
                    StaticModuleData[mm].OutputData[O].FuelID := BranchArray[BIndex].FuelID;
                    StaticModuleData[mm].OutputData[O].UsedFuelIndex := GetFuel(StaticModuleData[mm].OutputData[O].FuelID).UsedIndex;
                    if BranchArray[BIndex].FuelID < 0 then
                      RaiseLPError(OIDArray[O], FirstRegionID, CurrentAccountsID, gl.BaseYear, OutputShareID, 0, Format(_('Fuel not specified for output branch: "%s".'), [GetBranchName(OIDArray[O])]), '', false, true);
                  end;
                for i := 0 to StaticModuleData[mm].NumOutputs - 1 do
                  for j := 0 to StaticModuleData[mm].NumOutputs - 1 do
                    if (i <> j) and (StaticModuleData[mm].OutputData[i].FuelID = StaticModuleData[mm].OutputData[j].FuelID) then
                      RaiseLPError(StaticModuleData[mm].OutputData[j].BranchID, FirstRegionID, CurrentAccountsID, gl.BaseYear, OutputExportsID, 0, Format(_('Duplicate output fuel "%s" in module "%s".'), [GetFuelName(StaticModuleData[mm].OutputData[i].FuelID), GetBranchName(ModID)]), '');
                SetLength(StaticModuleData[mm].ProcessData, StaticModuleData[mm].NumProcesses);
                for P := 0 to StaticModuleData[mm].NumProcesses - 1 do
                  begin
                    BIndex := GetBranch(PIDArray[P]).Index;
                    StaticModuleData[mm].ProcessData[P].BranchID := PIDArray[P];
                    StaticModuleData[mm].ProcessData[P].Name := GetBranchName(PIDArray[P]);
                    StaticModuleData[mm].ProcessData[P].BranchIndex := BIndex;
                    if StaticModuleData[mm].IsSimple then
                      begin
                        StaticModuleData[mm].ProcessData[P].SimpleOutputFuelID := StaticGetExpressionI(PIDArray[P], ProcessDataSimpleOutputFuelID);
                        StaticModuleData[mm].ProcessData[P].SimpleOutputUsedFuelIndex := GetFuel(StaticModuleData[mm].ProcessData[P].SimpleOutputFuelID).UsedIndex;
                      end;
                  end;
                Inc(mm);
              end;
          end;
        SetLength(StaticModuleData, mm);
        gl.NumModules := mm;
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Returns the capacity that the calculation itself added to a process in a region and year.
// -------------------------------------------------------------------------------------------------
function GetEndogAddition(const BranchID, RegionID, YearID: integer): double;

var
  b: integer;
  RegRec: TRegionRecord;

begin
  // Phase 2 (calculate-CA-once): a scenario that skips its CA years has those years pre-seeded into
  // EndogArray once by SeedEndogAdditionsFromCA (from S1's stored TRNCapacityAddedID / EndogCapacity),
  // so this stays a fast in-memory lookup even though this scenario never calculated the CA years.
  // CGH 2026-06-29
  b := GetBranch(BranchID).Index;
  Assert(b <= High(EndogArray), Format('Branch Index too large in GetEndogAddition for Branch ID: %d', [BranchID]));
  RegRec := GetRegion(RegionID);
  Assert(RegRec.UsedIndex <= High(EndogArray[b]), Format('Region Index too large in GetEndogAddition for Region ID: %d', [RegionID]));
  Assert(YearID - gl.BaseYear <= High(EndogArray[b, RegRec.UsedIndex]), Format('Year Index too large in GetEndogAddition for Year ID: %d', [YearID]));
  result := EndogArray[b, RegRec.UsedIndex, YearID - gl.BaseYear];
end;

// -------------------------------------------------------------------------------------------------
//  Stores the capacity that the calculation itself added to a process in a region and year.
// -------------------------------------------------------------------------------------------------
procedure PutEndogAddition(const BranchID, RegionID, YearID: integer; const TheValue: double);

var
  b: integer;
  RegRec: TRegionRecord;

begin
  // SendDebug(Format('B:%d, R:%d, T:%d', [BranchID, RegionID, YearID - gl.BaseYear]));
  b := GetBranch(BranchID).Index;
  Assert(b <= High(EndogArray), Format('Branch Index too large in PutEndogAddition for Branch ID: %d', [BranchID]));
  RegRec := GetRegion(RegionID);
  Assert(RegRec.UsedIndex <= High(EndogArray[b]), Format('Region Index too large in PutEndogAddition for Region ID: %d', [RegionID]));
  Assert(YearID - gl.BaseYear <= High(EndogArray[b, RegRec.UsedIndex]), Format('Year Index too large in PutEndogAddition for Year ID: %d', [YearID]));
  EndogArray[b, RegRec.UsedIndex, YearID - gl.BaseYear] := TheValue;
end;

// -------------------------------------------------------------------------------------------------
//  Sets to zero the calculated capacity additions of every process for one region and year.
// -------------------------------------------------------------------------------------------------
procedure ZeroEndogAdditionRegionYear(const RegionID, YearID: integer);

var
  b, y: integer;
  RegRec: TRegionRecord;

begin
  RegRec := GetRegion(RegionID);
  y := YearID - gl.BaseYear;
  for b := 0 to High(EndogArray) do
    EndogArray[b, RegRec.UsedIndex, y] := 0;
end;

// -------------------------------------------------------------------------------------------------
//  For a scenario that reuses the Current Accounts results for its historical years, loads the
//  capacity additions calculated in those years, so that later retirements of that capacity are
//  counted.
// -------------------------------------------------------------------------------------------------
procedure SeedEndogAdditionsFromCA(const ScenarioID: integer);
// Phase 2 (calculate-CA-once): a scenario that skips its CA years has an all-zero EndogArray for those
// years, but the simulation capacity-retirement loop sums each process's prior-year endogenous additions
// back across its lifetime, which reaches into the CA period. Pre-load S1's stored CA-year additions
// (TRNCapacityAddedID / EndogCapacity) into EndogArray ONCE here, so GetEndogAddition stays a fast
// in-memory lookup in that hot loop instead of issuing a per-call ReadResult against S1's bin.
// Only write years were ever populated during CA calc (CalculateUnplannedCapacity runs only at write
// years), so only those need seeding; non-write CA years stay zero, matching the in-memory convention.
// CGH 2026-06-29
var
  M, P, r, y, ProcessID: integer;
  v: double;

begin
  if not ScenarioSkipsCAYears(ScenarioID) then
    exit;
  for M := 0 to gl.NumModules - 1 do
    for P := 0 to StaticModuleData[M].NumProcesses - 1 do
      begin
        ProcessID := StaticModuleData[M].ProcessData[P].BranchID;
        for r := 0 to High(UsedRegionArray) do
          for y := gl.BaseYear to gl.FirstScenarioYear - 1 do
            if IsResultYear(y) then
              begin
                v := ReadResult(ProcessID, UsedRegionArray[r], CurrentAccountsID, y, TRNCapacityAddedID, EndogCapacity, -1);
                if v <> 0 then
                  PutEndogAddition(ProcessID, UsedRegionArray[r], y, v);
              end;
      end;
end;

// -------------------------------------------------------------------------------------------------
//  Sizes the table of calculated capacity additions for the area's processes, regions and years.
// -------------------------------------------------------------------------------------------------
procedure DimEndogAdditions;

var
  b, r, y: integer;

begin
  b := GetResDimMaxIndex(BranchDimID);
  y := GetResDimMaxIndex(YearDimID);
  SetLength(EndogArray, 0);
  SetLength(EndogArray, b + 1, Length(UsedRegionArray), y + 1);
  for b := 0 to High(EndogArray) do
    for r := 0 to High(EndogArray[b]) do
      for y := 0 to High(EndogArray[b, r]) do
        EndogArray[b, r, y] := 0;
end;

// -------------------------------------------------------------------------------------------------
//  Sets every calculated capacity addition to zero.
// -------------------------------------------------------------------------------------------------
procedure ZeroEndogAdditions;

var
  b, r, y: integer;

begin
  if Length(EndogArray) = 0 then
    DimEndogAdditions;
  for b := 0 to High(EndogArray) do
    for r := 0 to High(EndogArray[b]) do
      for y := 0 to High(EndogArray[b, r]) do
        EndogArray[b, r, y] := 0;
end;

// -------------------------------------------------------------------------------------------------
//  Once per calculation, sizes the tables of system load shapes for the fuels that have them, after
//  checking that the time slices are defined and that their hours are positive and sum to 8760.
// -------------------------------------------------------------------------------------------------
procedure InitSystemLoadShapes; // called once

var
  LoadShapeBranches: TIntegerArray;
  TotHrs, b, ts: integer;
  LoadShapeBranch: TBranchdata;

begin
  if gl.ShowLoadShapes then
    begin
      LoadShapeBranches := GetChildIDArray(LoadShapesBranchID);
      if Length(TimeSliceArray) = 0 then
        RaiseLPError(LoadShapesBranchID, FirstRegionID, CurrentAccountsID, gl.BaseYear, LShpSystemYearlyShapeID, 0, _('Time slices not defined.'), _('Go to General: Time Slices to fix this.'));
      TotHrs := 0;
      for ts := 0 to High(TimeSliceArray) do
        begin
          if (TimeSliceArray[ts].Hours <= 0) then
            RaiseLPError(LoadShapesBranchID, FirstRegionID, CurrentAccountsID, gl.BaseYear, LShpSystemYearlyShapeID, 0, _('Zero or negative value for hours in time slices.'), _('Go to General: Time Slices to fix this.'));
          TotHrs := TotHrs + TimeSliceArray[ts].Hours;
        end;
      if not Between(TotHrs, 8759, 8761) then
        RaiseLPError(LoadShapesBranchID, FirstRegionID, CurrentAccountsID, gl.BaseYear, LShpSystemYearlyShapeID, 0, _('Time slice hours do not sum to 8760.'), _('Go to General: Time Slices to fix this.'));
      SetLength(FuelLoadShape, Length(LoadShapeBranches));
      for b := 0 to High(FuelLoadShape) do
        begin
          FuelLoadShape[b].BranchID := LoadShapeBranches[b];
          LoadShapeBranch := GetBranch(LoadShapeBranches[b]);
          Assert(LoadShapeBranch.BranchType = BTypeLoadShape, 'Wrong branch type in BuildSystemLoadShape');
          FuelLoadShape[b].FuelID := LoadShapeBranch.FuelID;
          FuelLoadShape[b].UsedFuelIndex := GetFuel(FuelLoadShape[b].FuelID).UsedIndex;
          Init1DoubleArray(FuelLoadShape[b].OneLoadShape, Length(TimeSliceArray));
          Init3DoubleArray(FuelLoadShape[b].LoadShape, (gl.EndYear - gl.BaseYear) + 1, Length(UsedRegionArray), Length(TimeSliceArray));
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Builds the load shape of one fuel for a region, scenario and year from its load shape
//  expression: energy or power fractions in each time slice, taken directly or from a yearly shape.
//  Stops the calculation if the fractions do not sum to 100%.
// -------------------------------------------------------------------------------------------------
procedure MakeOneLoadShape(const TheBranchID, VariableID, RegionID, ScenarioID, YearID, TheFuelID: integer; const FuelName: string; var TheLoadShape: TFuelLoadShape);

var
  TotVal, TotEnergy, CheckFrac: double;
  ShapeType, ScenID, ts: integer;
  ErrMess: string;
  RegRec: TRegionRecord;

begin
  with TheLoadShape do
    begin
      ScenID := ScenarioID;
      RegRec := GetRegion(RegionID);
      // #378: a scenario overriding Current Accounts owns these years. This one reads the EXPRESSION
      // (GetShapeFromExpression), which has no year-based redirect of its own, so the test matters here.
      if IsCurrentAccountsYear(ScenarioID, YearID) then
        ScenID := CurrentAccountsID;
      BranchID := TheBranchID;

      LoadShapeMethod := GetShapeFromExpression(TheBranchID, VariableID, RegionID, ScenID, ShapeType);
      ProfileType := ptEnergyLoadShape;
      Init1DoubleArray(OneLoadShape, Length(TimeSliceArray));
      if (LoadShapeMethod = YearlyShapeFromDemand) then
        begin
          UsedFuelIndex := GetFuel(TheFuelID).UsedIndex;
          Assert(UsedFuelIndex <> -1, 'Bad UsedFuelIndex in MakeOneLoadShape');
          TotEnergy := 0;
          for ts := 0 to High(TimeSliceArray) do
            begin
              gl.CurrentTimeSliceID := TimeSliceArray[ts].ID;
              TotEnergy := TotEnergy + EndogLoadShapeArray[RegRec.UsedIndex, UsedFuelIndex, YearID - gl.BaseYear, ts]
            end;
          if TotEnergy <> 0 then // now normalize as frac
            begin
              for ts := 0 to High(TimeSliceArray) do
                OneLoadShape[ts] := EndogLoadShapeArray[RegRec.UsedIndex, UsedFuelIndex, YearID - gl.BaseYear, ts] / TotEnergy; // must be ptEnergyLoadShape
            end;
        end
      else if (LoadShapeMethod = YearlyShapeFlat) then // equal power in each time slice
        begin
          for ts := 0 to High(TimeSliceArray) do
            OneLoadShape[ts] := TimeSliceArray[ts].Hours / 8760; // must be ptEnergyLoadShape
        end
      else if (LoadShapeMethod = YearlyShapeEqualEnergy) then // equal energy in each time slice
        begin
          for ts := 0 to High(TimeSliceArray) do
            OneLoadShape[ts] := 1 / Length(TimeSliceArray);
        end
      else if (LoadShapeMethod = YearlyShapeNone) then // equal in each time slice
        begin
          for ts := 0 to High(TimeSliceArray) do
            OneLoadShape[ts] := 0;
        end
      else // all other
        begin
          if LoadShapeMethod >= 0 then // points to a shape library
            ProfileType := GetYearlyShape(LoadShapeMethod).ProfileType;
          TotVal := 0;
          for ts := 0 to High(TimeSliceArray) do
            begin
              gl.CurrentTimeSliceID := TimeSliceArray[ts].ID;
              OneLoadShape[ts] := GetResult(TheBranchID, VariableID, RegionID, ScenID, YearID);
              if (ProfileType in [ptPeakLoadShape, ptAvailabilityShape]) then
                TotVal := TotVal + (TimeSliceArray[ts].Hours * OneLoadShape[ts])
              else
                TotVal := TotVal + OneLoadShape[ts];
            end;
          if TotVal <> 0 then // normalize
            for ts := 0 to High(TimeSliceArray) do
              begin
                if (ProfileType in [ptPeakLoadShape, ptAvailabilityShape]) then // convert val from peak to energy
                  OneLoadShape[ts] := OneLoadShape[ts] * TimeSliceArray[ts].Hours / TotVal
                else
                  OneLoadShape[ts] := OneLoadShape[ts] / TotVal;
              end;
          ProfileType := ptEnergyLoadShape; // mark as energy shape so should never see a peak shape later on.
        end;
      if (LoadShapeMethod <> YearlyShapeNone) and (LoadShapeMethod <> YearlyShapeFromDemand) then
        begin
          CheckFrac := 0;
          for ts := 0 to High(TimeSliceArray) do
            CheckFrac := CheckFrac + OneLoadShape[ts];
          if not ShareSumOK(CheckFrac) then
            begin
              ErrMess := Format(_('System Yearly Shape load fractions sum to %s%% for fuel %s. They must sum to 100%%.'), [FloattoStrF(CheckFrac * 100, fffixed, 15, 4), FuelName]);
              ReportShareSum(TheBranchID, VariableID, RegionID, ScenID, YearID, ErrMess);
            end;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Builds the system load shapes of every fuel that has one, for one region, scenario and year.
// -------------------------------------------------------------------------------------------------
procedure BuildSystemLoadShapes(const RegionID, ScenarioID, YearID: integer); // called for each year/region -gets rewritten for each scenario

var
  b, ts: integer;
  FuelRec: TFuelRecord;
  RegRec: TRegionRecord;

begin
  if gl.ShowLoadShapes then
    begin
      RegRec := GetRegion(RegionID);
      for b := 0 to High(FuelLoadShape) do
        begin
          FuelRec := GetFuel(FuelLoadShape[b].FuelID);;
          MakeOneLoadShape(FuelLoadShape[b].BranchID, LShpSystemYearlyShapeID, RegionID, ScenarioID, YearID, FuelLoadShape[b].FuelID, GetFuel(FuelLoadShape[b].FuelID).Name, FuelLoadShape[b]);
          for ts := 0 to High(TimeSliceArray) do
            FuelLoadShape[b].LoadShape[YearID - gl.BaseYear, RegRec.UsedIndex, ts] := FuelLoadShape[b].OneLoadShape[ts];
          if (FuelRec.ID <> -1) and (FuelRec.UsedIndex <> -1) then
            begin
              // OptimizationLoadShape is sized only when Transformation & Resources is on and stays
              // empty otherwise, which the if below allows for; the Assert stopped a Debug build on
              // that scope (bug 485). CGH 2026-10-17
              Assert((not gl.ShowTransformation) or Between(FuelRec.UsedIndex, 0, High(OptimizationLoadShape)), Format('Bad fuel index (%d) for fuel ID:%d in BuildSystemLoadShapes.', [FuelRec.UsedIndex, FuelLoadShape[b].FuelID]));
              if (FuelRec.UsedIndex >= 0) and (FuelRec.UsedIndex <= High(OptimizationLoadShape)) then
                if (FuelLoadShape[b].LoadShapeMethod <> YearlyShapeNone) and gl.ShowTransformation then
                  begin
                    for ts := 0 to High(TimeSliceArray) do
                      OptimizationLoadShape[FuelRec.UsedIndex, RegRec.UsedIndex, ts, YearID - gl.BaseYear] := FuelLoadShape[b].LoadShape[YearID - gl.BaseYear, RegRec.UsedIndex, ts];
                  end;
            end;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Sizes and clears the tables that hold each fuel's requirements, production, imports and exports
//  during the calculation.
// -------------------------------------------------------------------------------------------------
procedure InitializeFuelResults;

var
  i: integer;

begin
  SetLength(FuelResults, 0);
  SetLength(FuelResults, Length(UsedFuelArray));
  for i := 0 to High(UsedFuelArray) do
    with FuelResults[i] do
      begin
        UnmetRequirementsGJ := 0;
        SurplusRequirementsGJ := 0;
        OrigFuelRequirementsGJ := 0;
        IndigProdGJ := 0;
        IndigReqGJ := 0;
        ImportReqGJ := 0;
        StockChangeGJ := 0;
        StatDiffGJ := 0;
        InAreaImportsGJ := 0;
        ExportReqGJ := 0;
        FuelRequirementsGJ := 0;
      end;
end;

// -------------------------------------------------------------------------------------------------
//  Lists the Transformation modules visible in a region in their order of calculation, and stops
//  the calculation if two neighboring modules share a name.
// -------------------------------------------------------------------------------------------------
procedure SetUpModOrders(RegionID, ScenarioID: integer; IsFirstScen: boolean);

var
  ModuleID, M, P, BranchID: integer;
  ErrMess: string;

begin
  begin
    ErrMess := _('Duplicate neighboring branch name "%s"');
    for M := 0 to gl.NumModules - 1 do
      begin
        ModuleID := StaticModuleData[M].ModuleID;
        if (RegionID = FirstRegionID) and IsFirstScen then
          begin
            if DuplicateBranchName(ModuleID) then
              RaiseLPError(ModuleID, RegionID, ScenarioID, gl.BaseYear, -1, 0, Format(ErrMess, [GetBranchName(ModuleID)]), '', false, true);
            for P := 0 to StaticModuleData[M].NumProcesses - 1 do
              begin
                BranchID := StaticModuleData[M].ProcessData[P].BranchID;
                if DuplicateBranchName(BranchID) then
                  RaiseLPError(BranchID, FirstRegionID, CurrentAccountsID, gl.BaseYear, -1, 0, Format(ErrMess, [GetBranchName(BranchID)]), '', false, true);
              end;
          end;
      end;
    LastCostedModuleIndex := gl.CostBenBoundaryModule;
    for M := 0 to gl.NumModules - 1 do
      begin
        ModuleID := StaticModuleData[M].ModuleID;
        StaticModuleData[M].LastBuildIndex := 0;
        if ModuleID = gl.CostBenBoundaryModule then
          LastCostedModuleIndex := M;
        if FastIsBranchVisible(ModuleID, RegionID) then
          begin
            StaticModuleData[M].RegionHiddenIndex := M;
            StaticModuleData[M].RegionHiddenID := ModuleID;
          end
        else
          begin
            StaticModuleData[M].RegionHiddenIndex := -1;
            StaticModuleData[M].RegionHiddenID := -1;
          end;
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Works out how much of each of its output fuels a module has to produce in a year: the
//  requirements for the fuel from demand and from the modules above it, plus exports, less imports,
//  and shared among the outputs by their output shares or by the priority output.
// -------------------------------------------------------------------------------------------------
procedure CalculateTotalEnergyRequirements(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer);

var
  r, rx, i, FuelIndex, ModuleIndex, FuelID, ProcessID, FirstOutBranchID: integer;
  OutputScalingFactor, TheRatio, RequirementSum: double;
  totalshare: double;
  PriorityFound: boolean;
  RegImpGJ: TDoubleArray;

begin
  RequirementSum := 0;
  ModuleIndex := GetBranch(ModuleID).ModuleIndex;
  rx := GetRegion(RegionID).UsedIndex;
  SetLength(RegImpGJ, Length(UsedRegionArray));

  if StaticModuleData[ModuleIndex].IsSimple then // should only et here when doing energy sys opt
    begin
      Assert(OptModuleID = -1, 'OptModuleID <> -1 in for simple module in CalculateTotalEnergyRequirements');
      for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
        begin
          ProcessID := StaticModuleData[ModuleIndex].ProcessData[i].BranchID;
          FuelID := StaticModuleData[ModuleIndex].ProcessData[i].SimpleOutputFuelID;
          if FastIsBranchVisible(ProcessID, RegionID) then
            begin
              FuelIndex := GetFuel(FuelID).UsedIndex;
              FuelResults[FuelIndex].DomesticFuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ;
              RequirementSum := RequirementSum + FuelResults[FuelIndex].FuelRequirementsGJ;
            end;
        end;
      DynamicModuleData.TotalEnergyRequirementGJ := RequirementSum;
    end
  else
    begin
      if StaticModuleData[ModuleIndex].LCoProductData and (StaticModuleData[ModuleIndex].CoProductFuelID >= 0) then
        begin
          FuelIndex := StaticModuleData[ModuleIndex].CoProductFuelIndex;
          FuelResults[FuelIndex].DomesticFuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ;
        end;
      for i := 0 to StaticModuleData[ModuleIndex].NumOutputs - 1 do
        begin
          FuelIndex := StaticModuleData[ModuleIndex].OutputData[i].UsedFuelIndex;
          if DynamicOutputData[i].IsPriority then // only these count toward requirements    CGH 11_18
            begin
              // first add in any extra demand for exports of the fuel
              FuelResults[FuelIndex].ExportRequirementsGJ := FuelResults[FuelIndex].ExportRequirementsGJ + DynamicOutputData[i].ExportTargetGJ;
              if FuelResults[FuelIndex].ExportRequirementsGJ < 0 then
                FuelResults[FuelIndex].ExportRequirementsGJ := 0;
              FuelResults[FuelIndex].DomesticFuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ;
              FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ + FuelResults[FuelIndex].ExportRequirementsGJ;

              // then further reduce by any imports from other internal regions
              if gl.NumRegions > 1 then
                begin
                  for r := 0 to High(UsedRegionArray) do
                    RegImpGJ[r] := DynamicOutputData[i].RegionalImportFraction[r] * FuelResults[FuelIndex].FuelRequirementsGJ;
                  for r := 0 to High(UsedRegionArray) do
                    begin
                      FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ - RegImpGJ[r];
                      DynamicOutputData[i].RegionalImportGJ := DynamicOutputData[i].RegionalImportGJ + RegImpGJ[r];
                      ExportResults[FuelIndex].TempExtraRegionalExportsGJ[r] := ExportResults[FuelIndex].TempExtraRegionalExportsGJ[r] + RegImpGJ[r];
                      ExportResults[FuelIndex].TempExtraRegionalImportsGJ[rx] := ExportResults[FuelIndex].TempExtraRegionalImportsGJ[rx] + RegImpGJ[r];
                    end;
                end;
              if DynamicOutputData[i].ImportTargetGJ > FuelResults[FuelIndex].FuelRequirementsGJ then
                begin
                  DynamicOutputData[i].ActualImportGJ := FuelResults[FuelIndex].FuelRequirementsGJ;
                  FuelResults[FuelIndex].FuelRequirementsGJ := 0;
                end
              else
                begin
                  DynamicOutputData[i].ActualImportGJ := DynamicOutputData[i].ImportTargetGJ;
                  FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ - DynamicOutputData[i].ImportTargetGJ;
                end;
              RequirementSum := RequirementSum + FuelResults[FuelIndex].FuelRequirementsGJ;
            end;

        end;

      if StaticModuleData[ModuleIndex].LEndogOutputShares then
        begin
          DynamicModuleData.TotalEnergyRequirementGJ := RequirementSum;
          for i := 0 to StaticModuleData[ModuleIndex].NumOutputs - 1 do
            begin
              FuelIndex := StaticModuleData[ModuleIndex].OutputData[i].UsedFuelIndex;
              if RequirementSum <> 0 then
                DynamicOutputData[i].OutputShare := FuelResults[FuelIndex].FuelRequirementsGJ / RequirementSum
              else if StaticModuleData[ModuleIndex].NumOutputs = 1 then
                DynamicOutputData[i].OutputShare := 1
              else
                DynamicOutputData[i].OutputShare := 0;
            end;
        end
      else
        begin
          totalshare := 0;
          FirstOutBranchID := GetFirstOutputBranchID(ModuleID);
          for i := 0 to StaticModuleData[ModuleIndex].NumOutputs - 1 do
            totalshare := totalshare + DynamicOutputData[i].OutputShare;
          if (not ShareSumOK(totalshare)) and IsShareCheckYear(YearID) then
            ReportShareSum(FirstOutBranchID, OutputShareID, RegionID, ScenarioID, YearID, Format(_('Output fuel shares for module %s sum to %s%%. They must sum to 100%%'), [GetBranch(ModuleID).Name, FloatToStr(totalshare * 100)]));
          if StaticModuleData[ModuleIndex].NumOutputs = 1 then
            DynamicOutputData[0].IsPriority := true;
          PriorityFound := false;
          for i := 0 to StaticModuleData[ModuleIndex].NumOutputs - 1 do
            if DynamicOutputData[i].IsPriority and (DynamicOutputData[i].OutputShare <> 0) then
              PriorityFound := true;
          if not PriorityFound then
            RaiseLPError(FirstOutBranchID, RegionID, ScenarioID, YearID, OutputShareID, 0, Format(_('At least one priority output for module %s must be defined with non-zero output share.'), [GetBranch(ModuleID).Name]), '');
          // which priority fuel is the one governing the requirements calculation
          OutputScalingFactor := 0;
          DynamicModuleData.TotalEnergyRequirementGJ := RequirementSum;
          if RequirementSum <> 0 then
            begin
              for i := 0 to StaticModuleData[ModuleIndex].NumOutputs - 1 do
                begin
                  FuelIndex := StaticModuleData[ModuleIndex].OutputData[i].UsedFuelIndex;
                  if (DynamicOutputData[i].OutputShare > 0) and DynamicOutputData[i].IsPriority then
                    begin
                      TheRatio := (FuelResults[FuelIndex].FuelRequirementsGJ / RequirementSum) / DynamicOutputData[i].OutputShare;
                      if TheRatio > OutputScalingFactor then
                        begin
                          OutputScalingFactor := TheRatio;
                          DynamicModuleData.TotalEnergyRequirementGJ := FuelResults[FuelIndex].FuelRequirementsGJ / DynamicOutputData[i].OutputShare;
                        end;
                    end;
                end;
            end;
        end;
    end;
  for i := 0 to High(FuelResults) do
    FuelResults[i].ModFuelRequirementsGJ := FuelResults[i].FuelRequirementsGJ;
  SetLength(RegImpGJ, 0);
end;

// -------------------------------------------------------------------------------------------------
//  Reads the data of a module's output fuels for a year, including the import and export targets
//  and the fractions imported from other regions, and checks them.
// -------------------------------------------------------------------------------------------------
procedure PrepareOutputsData(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer);

var
  ModuleIndex, OutputID, FuelID, i, r, BID, RID, rx: integer;
  totalshare: double;
  HasImports: boolean;
  ImpArray: TIntegerArray;

begin
  begin
    ModuleIndex := GetBranch(ModuleID).ModuleIndex;
    SetLength(DynamicOutputData, 0);
    SetLength(DynamicOutputData, StaticModuleData[ModuleIndex].NumOutputs);
    for i := 0 to High(DynamicOutputData) do
      begin
        SetLength(DynamicOutputData[i].RegionalImportFraction, 0);
        SetLength(DynamicOutputData[i].RegionalImportFraction, Length(UsedRegionArray));
        OutputID := StaticModuleData[ModuleIndex].OutputData[i].BranchID;
        FuelID := CalcData.GetFuelIDFromBranchID(OutputID);
        // The regional-import-fraction method is simulation-side only; in energy-system optimization
        // scenarios inter-region trade is handled by NEMO, so this method must not operate there.
        HasImports := (gl.NumRegions > 1) and (not GetAllTransformationOptimized(ScenarioID)) and (GetResult(OutputID, OutputHasRegionalImportsID, FirstRegionID, CurrentAccountsID, gl.BaseYear) <> 0);
        DynamicOutputData[i].OutputShare := GetResult(OutputID, OutputShareID, RegionID, ScenarioID, YearID) / 100;
        DynamicOutputData[i].ExportTargetGJ := GetResult(OutputID, OutputExportsID, RegionID, ScenarioID, YearID) * StaticModuleData[ModuleIndex].ExportUnitFactor;
        DynamicOutputData[i].ImportTargetGJ := GetResult(OutputID, OutputImportsID, RegionID, ScenarioID, YearID) * StaticModuleData[ModuleIndex].ImportUnitFactor;
        DynamicOutputData[i].Price := GetResult(OutputID, OutputPriceID, RegionID, ScenarioID, YearID) * StaticModuleData[ModuleIndex].PriceUnitFactor;
        DynamicOutputData[i].IsPriority := (GetResult(OutputID, OutputIsPriorityID, RegionID, ScenarioID, YearID) <> 0);
        if HasImports then
          begin
            ImpArray := GetChildIDArray(OutputID);
            totalshare := 0;
            for r := 0 to High(ImpArray) do
              begin
                BID := ImpArray[r];
                RID := GetBranch(BID).EffectID; // Effectid used to store import region
                rx := GetRegion(RID).UsedIndex;
                Assert((rx >= 0) and (rx <= High(UsedRegionArray)), 'Bad used region index in PrepareOutputsData');
                DynamicOutputData[i].RegionalImportFraction[rx] := GetResult(BID, RegionalImportFractionID, RegionID, ScenarioID, YearID) / 100;
                totalshare := totalshare + DynamicOutputData[i].RegionalImportFraction[rx];
              end;
            if (Length(ImpArray) > 0) and (totalshare < 0) or (totalshare > 1.0001) then
              begin
                BID := ImpArray[0];
                RaiseLPError(BID, RegionID, ScenarioID, YearID, RegionalImportFractionID, 0, Format(_('Regional import fractions for %s sum to %s%%. Must be between 0%% and 100%%'), [GetFuelName(FuelID), FloatToStr(totalshare * 100)]), '');
              end;
          end
        else
          for r := 0 to High(UsedRegionArray) do
            DynamicOutputData[i].RegionalImportFraction[r] := 0;
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Notes whether a module is optimized in this scenario and year. Nothing is optimized before the
//  first scenario year.
// -------------------------------------------------------------------------------------------------
procedure PrepareRegionalModuleData(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer);

begin
  begin
    DynamicModuleData.IsOptimized := GetModuleIsOptimized(ModuleID, ScenarioID, true) or (OptModuleID = -1);
    if DynamicModuleData.IsOptimized and (YearID < gl.FirstScenarioYear) then
      DynamicModuleData.IsOptimized := false;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Calculates a module that has no capacity data (a simple module): outputs are set to the
//  requirements and inputs follow from each process's efficiency.
// -------------------------------------------------------------------------------------------------
procedure CalcSimpleModule(const ModuleID, RegionID, ScenarioID, YearID: integer; IsOpCalc: boolean);

var
  oFuelID, ProcessID, i, FuelIndex, effMethod, ModuleIndex: integer;
  EffValue: double;

begin
  begin
    ModuleIndex := GetBranch(ModuleID).ModuleIndex;
    SetLength(DynamicProcessData, 0);
    SetLength(DynamicProcessData, StaticModuleData[ModuleIndex].NumProcesses);
    for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
      begin
        ProcessID := StaticModuleData[ModuleIndex].ProcessData[i].BranchID;
        oFuelID := StaticModuleData[ModuleIndex].ProcessData[i].SimpleOutputFuelID;
        if FastIsBranchVisible(ProcessID, RegionID) then
          begin
            effMethod := StaticModuleData[ModuleIndex].EfficiencyMethod;
            PrepareProcessEfficiency(ModuleID, ProcessID, RegionID, ScenarioID, YearID, effMethod, EffValue);
            FuelIndex := StaticModuleData[ModuleIndex].ProcessData[i].SimpleOutputUsedFuelIndex;
            DynamicProcessData[i].AvgEfficiency := EffValue;

            ModuleResult[ModuleIndex].ProcessResult[i].AvgEfficiency := EffValue;
            DynamicProcessData[i].AmountDispatchedGJ := FuelResults[FuelIndex].FuelRequirementsGJ;
            DynamicProcessData[i].IsStorageProcess := false;
            DynamicProcessData[i].IsDispatchable := true;
            WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNAvgEfficiencyID, -1, -1, DynamicProcessData[i].AvgEfficiency * 100);
            WriteResult(ModuleID, RegionID, ScenarioID, YearID, TRNModuleRequirementsID, oFuelID, -1, DynamicProcessData[i].AmountDispatchedGJ);
            WriteResult(ModuleID, RegionID, ScenarioID, YearID, TRNModulebalanceID, oFuelID, obRequirementsID, -DynamicProcessData[i].AmountDispatchedGJ);
            WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNOutputResultID, oFuelID, odNetProductionID, DynamicProcessData[i].AmountDispatchedGJ);
            WriteResult(ModuleID, RegionID, ScenarioID, YearID, TRNModulebalanceID, oFuelID, obOutputsID, DynamicProcessData[i].AmountDispatchedGJ);
            ModuleResult[ModuleIndex].ProcessResult[i].ProcessFuelResult[FuelIndex].OutputGJ := ModuleResult[ModuleIndex].ProcessResult[i].ProcessFuelResult[FuelIndex].OutputGJ + DynamicProcessData[i].AmountDispatchedGJ;
            DynamicProcessData[i].VariableOMCost := GetResult(ProcessID, ProcessVariableOMCostID, RegionID, ScenarioID, YearID) * StaticModuleData[ModuleIndex].VarOMCostConvFactor;
            FuelResults[FuelIndex].FuelRequirementsGJ := 0;
          end;
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Works out, for each process of a module, the capacity carried forward from earlier years that
//  the calculation itself had added, less the part that has reached the end of its lifetime.
// -------------------------------------------------------------------------------------------------
procedure PreparePrevYearEndogCapacity(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer);

var
  ModuleIndex, ScID, t, PrevYearID, fromRegionID, fromScenarioID, ProcessID, FirstOutputFuelID, i: integer;
  EndogAddedKW, PrevPlannedCapacityKW: double;
  AllowUP: boolean;
  ModelSolverCombination, Model, Solver: integer;

begin
  ModuleIndex := GetBranch(ModuleID).ModuleIndex;
  DynamicModuleData.TotalCapacityBeforeUnplannedkW := 0;
  DynamicModuleData.MinAdditionSize := 0;
  FirstOutputFuelID := GetFirstOutputFuelID(ModuleID);
  ScID := ScenarioID;
  // #378: a scenario overriding Current Accounts owns these years - and the GetExpression reads below
  // have no year-based redirect of their own, so this test has to be right here.
  if IsCurrentAccountsYear(ScenarioID, YearID) then
    ScID := CurrentAccountsID;
  ModelSolverCombination := 0;
  ProfSubEnter('PrevYearCap: module optimization read');
  try
    ModelSolverCombination := Trunc(GetResult(ModuleID, ModuleOptimizationID, FirstRegionID, ScID, gl.FirstScenarioYear));
  Except
    On E: Exception do;
  end;
  ProfSubLeave;
  if (ModelSolverCombination <> 0) then
    GetModelSolverFromCombination(ModelSolverCombination, Model, Solver)
  else
    begin
      Model := 0;
      Solver := 0;
    end;
  for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
    with DynamicProcessData[i] do
      begin
        ProcessID := StaticModuleData[ModuleIndex].ProcessData[i].BranchID;
        DynamicProcessData[i].AllowUnplanned := false;
        DynamicProcessData[i].UnplannedCapacityAddedPreviouslyKW := 0;
        DynamicProcessData[i].UnplannedCapacityRetiredThisYearKW := 0;
        if (StaticModuleData[ModuleIndex].LCapacityData or DynamicModuleData.IsOptimized) and FastIsBranchVisible(ProcessID, RegionID) then
          begin
            ProfSubEnter('PrevYearCap: exogenous capacity read');
            if StaticModuleData[ModuleIndex].LCapacityData then
              PlannedCapacityKW := GetResult(ProcessID, ProcessExogCapacityID, RegionID, ScID, YearID) * StaticModuleData[ModuleIndex].CapacityConvFactor
            else
              PlannedCapacityKW := 0;
            ProfSubLeave;
            ProfSubEnter('PrevYearCap: Allow Unplanned expression');
            AllowUP := SafeStrToBool(GetExpression(ProcessID, ProcessAllowUnplannedID, RegionID, ScID, fromScenarioID, fromRegionID));
            ProfSubLeave;
            DynamicProcessData[i].AllowUnplanned := (not DynamicModuleData.IsOptimized) and AllowUP;
            if DynamicProcessData[i].AllowUnplanned then
              MaxCapacityBuiltKW := GetResult(ProcessID, ProcessMaxBuildSizeID, RegionID, ScID, YearID) * StaticModuleData[ModuleIndex].CapacityConvFactor
            else
              MaxCapacityBuiltKW := 0;
            if MaxCapacityBuiltKW = 0 then
              MaxCapacityBuiltKW := HugeNum * 1000;

            PrevYearID := YearID - 1;
            if PrevYearID < gl.BaseYear then
              PrevYearID := gl.BaseYear;

            if StaticModuleData[ModuleIndex].LCapacityData then
              PrevPlannedCapacityKW := GetResult(ProcessID, ProcessExogCapacityID, RegionID, ScID, PrevYearID) * StaticModuleData[ModuleIndex].CapacityConvFactor
            else
              PrevPlannedCapacityKW := 0;
            // if necessary - convert planned capacity in terms of outoput fuels
            if not StaticModuleData[ModuleIndex].LOutputCapacity then
              begin
                PlannedCapacityKW := PlannedCapacityKW * AvgEfficiency;
                MaxCapacityBuiltKW := DynamicProcessData[i].MaxCapacityBuiltKW * AvgEfficiency;
                PrevPlannedCapacityKW := PrevPlannedCapacityKW * AvgEfficiency;
              end;
            if (PlannedCapacityKW > DynamicProcessData[i].MaxCapacityBuiltKW) and (DynamicProcessData[i].AllowUnplanned) then
              begin

              end
            else if PlannedCapacityKW > PrevPlannedCapacityKW then
              begin
                PlannedCapacityAddedThisYearKW := PlannedCapacityKW - PrevPlannedCapacityKW;
                PlannedCapacityRetiredThisYearKW := 0;
              end
            else
              begin
                PlannedCapacityAddedThisYearKW := 0;
                PlannedCapacityRetiredThisYearKW := PrevPlannedCapacityKW - PlannedCapacityKW;
              end;

            ProfSubEnter('PrevYearCap: lifetime loop');
            if DynamicProcessData[i].AllowUnplanned or DynamicModuleData.IsOptimized then
              for t := 1 to Trunc(DynamicProcessData[i].Lifetime - 1) do
                begin
                  PrevYearID := YearID - t;
                  if PrevYearID >= gl.BaseYear then
                    begin
                      if not DynamicModuleData.IsOptimized then
                        EndogAddedKW := GetEndogAddition(ProcessID, RegionID, PrevYearID)
                      else
                        EndogAddedKW := GetResult(ProcessID, ProcessOptimizedNewCapacityID, RegionID, ScID, PrevYearID) * StaticModuleData[ModuleIndex].CapacityConvFactor;
                      DynamicProcessData[i].UnplannedCapacityAddedPreviouslyKW := DynamicProcessData[i].UnplannedCapacityAddedPreviouslyKW + EndogAddedKW;
                    end
                  else
                    Break;
                end;
            // find if anything added lifetime ago
            PrevYearID := YearID - Trunc(DynamicProcessData[i].Lifetime - 1);
            if PrevYearID >= gl.BaseYear then
              begin
                if not DynamicModuleData.IsOptimized then
                  begin
                    EndogAddedKW := GetEndogAddition(ProcessID, RegionID, PrevYearID);
                    DynamicProcessData[i].UnplannedCapacityRetiredThisYearKW := EndogAddedKW;
                  end
                else
                  DynamicProcessData[i].UnplannedCapacityRetiredThisYearKW := GetResult(ProcessID, ProcessOptimizedNewCapacityID, RegionID, ScID, PrevYearID) * StaticModuleData[ModuleIndex].CapacityConvFactor;
              end;
            ProfSubLeave;
            ProfSubEnter('PrevYearCap: capacity credit and addition size');
            DynamicModuleData.TotalCapacityBeforeUnplannedkW := DynamicModuleData.TotalCapacityBeforeUnplannedkW + ((PlannedCapacityKW + UnplannedCapacityAddedPreviouslyKW) * GetResult(ProcessID, ProcessCapacityCreditID, RegionID, ScenarioID, YearID) / 100);
            if not DynamicModuleData.IsOptimized then
              begin
                if DynamicProcessData[i].AllowUnplanned then
                  UnplannedAdditionSize := GetResult(ProcessID, ProcessEndogCapacityID, RegionID, ScID, YearID) * StaticModuleData[ModuleIndex].CapacityConvFactor
                else
                  UnplannedAdditionSize := 0;
                if not StaticModuleData[ModuleIndex].LOutputCapacity then
                  UnplannedAdditionSize := UnplannedAdditionSize * AvgEfficiency;
                if UnplannedAdditionSize > DynamicModuleData.MinAdditionSize then
                  DynamicModuleData.MinAdditionSize := UnplannedAdditionSize;
              end;
            ProfSubLeave;
          end
        else
          begin
            DynamicProcessData[i].PlannedCapacityKW := 0;
            DynamicProcessData[i].UnplannedCapacityAddedPreviouslyKW := 0;
          end;
      end;
end;

// -------------------------------------------------------------------------------------------------
//  Returns the cost of the feedstock fuels and of the auxiliary fuels that a process uses, per unit
//  of energy it produces.
// -------------------------------------------------------------------------------------------------
procedure GetUnitFeedStockAndAuxCosts(const ProcessID, RegionID, ScenarioID, YearID: integer; var UnitFeedCost, UnitAuxCost: double);

var
  ModuleID, ModuleIndex, CatID, CatIndex, NumFF, NumAF, k, FSBranchID, TheFuelID, ProcessIndex, cats: integer;
  DenomFactor, InputShare, UnitFuelCost, InputAmount, NumFactor: double;
  FuelRec: TFuelRecord;

begin
  begin
    UnitFeedCost := 0;
    UnitAuxCost := 0;
    ModuleID := GetParentID(ProcessID, 2);
    ModuleIndex := GetBranch(ModuleID).ModuleIndex;
    ProcessIndex := GetBranch(ProcessID).Index;
    for cats := 0 to High(BranchArray[ProcessIndex].ChildID) do
      begin
        CatID := BranchArray[ProcessIndex].ChildID[cats];
        CatIndex := GetBranch(CatID).Index;
        if BranchArray[CatIndex].BranchType = BTypeFeedstockCategory then
          begin
            NumFF := Length(BranchArray[CatIndex].ChildID);
            if (NumFF = 0) then
              RaiseLPError(ProcessID, RegionID, ScenarioID, YearID, ProcessEfficiencyID, 0, _('Process has no feedstock fuels'), '', false, false)
            else
              begin
                for k := 0 to NumFF - 1 do
                  begin
                    FSBranchID := BranchArray[CatIndex].ChildID[k];
                    TheFuelID := CalcData.GetFuelIDFromBranchID(FSBranchID);
                    FuelRec := GetFuel(TheFuelID);
                    if FuelRec.ID < 0 then
                      RaiseLPError(FSBranchID, RegionID, ScenarioID, YearID, FeedstockShareID, 0, Format(_('Invalid feedstock fuel (ID=%d).'), [FuelRec.ID]), '', false, true);
                    InputShare := GetResult(FSBranchID, FeedstockShareID, RegionID, ScenarioID, YearID) / 100;
                    UnitFuelCost := GetResult(FSBranchID, FuelCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(FSBranchID, FuelCostID);
                    UnitFeedCost := UnitFeedCost + (UnitFuelCost * InputShare);
                  end;
              end;
          end
        else if BranchArray[CatIndex].BranchType = BTypeAuxCategory then
          begin
            NumAF := Length(BranchArray[CatIndex].ChildID);
            for k := 0 to NumAF - 1 do
              begin
                FSBranchID := BranchArray[CatIndex].ChildID[k];
                TheFuelID := CalcData.GetFuelIDFromBranchID(FSBranchID);
                FuelRec := GetFuel(TheFuelID);
                if FuelRec.ID < 0 then
                  RaiseLPError(FSBranchID, RegionID, ScenarioID, YearID, FeedstockShareID, 0, Format(_('Invalid auxiliary fuel (ID=%d).'), [FuelRec.ID]), '', false, true);
                NumFactor := CalcData.SameClassConvUnits(StaticGetExpressionI(FSBranchID, AuxFuelNumUnitID), GigajoulesUnit);
                CalcData.ConvertUnits(StaticGetExpressionI(FSBranchID, AuxFuelDenomUnitID), GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.NumUnitID, FuelRec.UnitID, 0, true, DenomFactor, TheFuelID, FSBranchID, FeedstockShareID, RegionID, ScenarioID, YearID);
                InputAmount := GetResult(FSBranchID, AuxFuelUseID, RegionID, ScenarioID, YearID) * DataScaleFactor(StaticGetExpressionI(FSBranchID, AuxFuelScaleID)) * NumFactor / DenomFactor;
                if StaticGetExpressionI(FSBranchID, AuxFuelPerProduced) = 0 then
                  InputAmount := InputAmount / 1;
                if BranchArray[ModuleIndex].CostData and gl.ShowCosts then
                  begin
                    UnitFuelCost := GetResult(FSBranchID, FuelCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(FSBranchID, FuelCostID);
                    UnitAuxCost := UnitAuxCost + (UnitFuelCost * InputAmount);
                  end;
              end;
          end; // dont do trans lines
      end; // cats
  end; // with
end;

// -------------------------------------------------------------------------------------------------
//  Returns a process's efficiency as a fraction, whether it was entered as an efficiency, as losses
//  or as a heat rate, and stops the calculation if it is out of range.
// -------------------------------------------------------------------------------------------------
procedure PrepareProcessEfficiency(const ModuleID, ProcessID, RegionID, ScenarioID, YearID, effMethod: integer; var EffValue: double);

var
  ModuleIndex, BX, VarIDToReport: integer;
  HeatRate, HRConv: double;

begin
  begin
    ModuleIndex := GetBranch(ModuleID).ModuleIndex;
    if effMethod = efmEfficiency then
      begin
        EffValue := GetResult(ProcessID, ProcessEfficiencyID, RegionID, ScenarioID, YearID) / 100;
        VarIDToReport := ProcessEfficiencyID;
      end
    else if effMethod = efmLosses then
      begin
        VarIDToReport := ProcessLossesID;
        EffValue := (100 - GetResult(ProcessID, ProcessLossesID, RegionID, ScenarioID, YearID)) / 100;
        if EffValue = 0 then
          begin
            EffValue := 1;
            if not StaticModuleData[ModuleIndex].AlreadyWarnIgnoreLosses100 then
              begin
                AddDiagNosticMessage(ProcessID, ProcessLossesID, RegionID, ScenarioID, YearID, cmtWarning, _('Ignoring specified losses of 100%: assuming 0% losses.'));
                StaticModuleData[ModuleIndex].AlreadyWarnIgnoreLosses100 := true;
              end;
          end;
      end
    else // 2 heat rate
      begin
        VarIDToReport := ProcessHeatRateID;
        BX := GetBranch(ModuleID).Index;
        if StaticGetExpressionB(ModuleID, mDataLSimple) then
          RaiseLPError(ProcessID, RegionID, ScenarioID, YearID, VarIDToReport, 0, _('Heat rates not supported in simple modules.'), '');
        HRConv := CalcData.SameClassConvUnits(BranchArray[BX].HRNumUnitID, GigajoulesUnit) * DataScaleFactor(BranchArray[BX].HRScale) / CalcData.SameClassConvUnits(BranchArray[BX].HRDenomUnitID, GigajoulesUnit);
        HeatRate := GetResult(ProcessID, ProcessHeatRateID, RegionID, ScenarioID, YearID) * HRConv;
        if HeatRate <> 0 then
          EffValue := 1 / HeatRate
        else
          EffValue := 0;
      end;
    if (EffValue <= 0) then
      RaiseLPError(ProcessID, RegionID, ScenarioID, YearID, VarIDToReport, 0, _('Process efficiency is less than or equal to zero.'), '');
    if (EffValue > (gl.MaxEff + tinynum)) and gl.DisallowEffOverMax then
      RaiseLPError(ProcessID, RegionID, ScenarioID, YearID, VarIDToReport, 0, Format(_('Process efficiency is greater than %s%%'), [FloatToStr(100 * gl.MaxEff)]), '', true, true, false, spScnBasicParams, 3);
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Reads the data of every process of a module for a year (capacity, availability, capacity credit,
//  efficiency, merit order, costs and the limits on capacity additions), converts them to standard
//  units and checks them.
// -------------------------------------------------------------------------------------------------
procedure PrepareProcessData(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer; LPLoop: integer; IsOpCalc: boolean);

var
  ModuleIndex, ScID, SY, i, eMethod, ProcessID, LSBranchID, FirstOutputFuelID, fromRegionID, fromScenarioID, NumYears: integer;
  AnyRenew: boolean;
  ExtraTxt, ErrMess: string;
  EffValue, UnitFeedCost, UnitAuxCost, RenewTarget: double;
  MinCap, MaxCap, MinCapAdd, MaxCapAdd, ExogCap: double;

begin
  ModuleIndex := GetBranch(ModuleID).ModuleIndex;
  with StaticModuleData[ModuleIndex] do
    begin
      ScID := ScenarioID;
      // #378: a scenario overriding Current Accounts owns these years - don't redirect it.
      if IsCurrentAccountsYear(ScenarioID, YearID) then
        ScID := CurrentAccountsID;
      SY := IIF(IsCA(ScenarioID), gl.BaseYear, gl.FirstScenarioYear);
      SetLength(DynamicProcessData, 0);
      SetLength(DynamicProcessData, StaticModuleData[ModuleIndex].NumProcesses);
      AnyRenew := false;
      for i := 0 to NumProcesses - 1 do
        with DynamicProcessData[i] do
          begin
            ProcessID := ProcessData[i].BranchID;
            AllowUnplanned := false;
            BuildOrder := 0;
            AdditionOrder := 0;
            TotalCapacityKW := 0;
            OutputShare := 0;
            AmountDispatchedGJ := 0;
            IsStorageProcess := false;
            IsDispatchable := true;
            IsVisible := FastIsBranchVisible(ProcessID, RegionID);
            IsStorageProcess := GetBranch(ProcessID).IsStorageProcess;
            if IsVisible then
              begin
                if LCapacityData then
                  begin
                    if not IsStorageProcess then
                      IsDispatchable := (GetResult(ProcessID, ProcessIsDispatchableID, RegionID, ScID, YearID) <> 0);
                    Lifetime := GetResult(ProcessID, ProcessLifetimeID, RegionID, ScID, YearID);
                    if Lifetime <= 0 then
                      Lifetime := 1;
                    DynamicProcessData[i].FirstSimYear := Trunc(GetResult(ProcessID, ProcessFirstSimYearID, RegionID, CurrentAccountsID, gl.BaseYear));
                    if FirstSimYear < minYear then
                      RaiseLPError(ProcessID, RegionID, ScID, SY, ProcessFirstSimYearID, 0, Format(_('First simulation (%d) must be after %d'), [FirstSimYear, minYear]), '');
                    if FirstSimYear > maxYear then
                      RaiseLPError(ProcessID, RegionID, ScID, SY, ProcessFirstSimYearID, 0, Format(_('First simulation year (%d) must be before %d'), [FirstSimYear, maxYear]), '');
                    AuxDeRating := 1;
                    AuxDerated := false;
                    AllowUnplanned := SafeStrToBool(GetExpression(ProcessID, ProcessAllowUnplannedID, RegionID, ScID, fromScenarioID, fromRegionID));
                    if AllowUnplanned then
                      begin
                        AdditionOrder := SafeStrtoInt(GetExpression(ProcessID, ProcessAdditionOrderID, RegionID, ScID, fromScenarioID, fromRegionID));
                        BuildOrder := SafeStrtoInt(GetExpression(ProcessID, ProcessBuildOrderID, RegionID, ScID, fromScenarioID, fromRegionID));
                      end;
                    CapacityValue := GetResult(ProcessID, ProcessCapacityCreditID, RegionID, ScID, YearID) / 100; // capacitycredit
                    DispRuleID := Trunc(GetResult(ProcessID, ProcessDispatchRuleID, RegionID, ScID, YearID));
                    if DynamicModuleData.IsOptimized then
                      begin
                        if ((YearID = gl.FirstScenarioYear) or ((YearID mod 10) = 0) or (YearID = gl.EndYear)) then // only test occasionally for speed
                          begin
                            NumYears := gl.EndYear - gl.FirstScenarioYear;
                            MinCapAdd := GetResult(ProcessID, ProcessMinAdditionID, RegionID, ScID, YearID) * CapacityConvFactor;
                            MaxCapAdd := GetResult(ProcessID, ProcessMaxAdditionID, RegionID, ScID, YearID) * CapacityConvFactor;
                            MinCap := GetResult(ProcessID, ProcessMinCapacityID, RegionID, ScID, YearID) * CapacityConvFactor;
                            MaxCap := GetResult(ProcessID, ProcessMaxCapacityID, RegionID, ScID, YearID) * CapacityConvFactor;
                            ExogCap := GetResult(ProcessID, ProcessExogCapacityID, RegionID, ScID, YearID) * CapacityConvFactor;
                            ExtraTxt := _('This will probably cause optimization to fail due to infeasibility.');
                            if GetResult(ProcessID, ProcessRPSQualifiedID, RegionID, ScID, YearID) > 0 then
                              AnyRenew := true;
                            if MaxCap < ExogCap then
                              RaiseLPError(ProcessID, RegionID, ScID, YearID, ProcessMaxCapacityID, 0, _('Maximum capacity constraint is less than exogenous capacity.'), '');
                            if ((MinCapAdd * NumYears) > MaxCap) then
                              begin
                                ErrMess := Format(_('Annual minimum capacity additions over the scenario period for "%s" are greater than the total maximum capacity.'), [ProcessData[i].Name]);
                                AddDiagNosticMessage(ProcessID, ProcessMinAdditionID, RegionID, ScID, YearID, cmtWarning, ErrMess);
                                if CalcConfirm(ErrMess + crlf + crlf + AbandonCalcMsg, 'WarnInfeasible1', false) then
                                  RaiseLPError(ProcessID, RegionID, ScID, YearID, ProcessMinAdditionID, 0, ErrMess, ExtraTxt, false, true, false, 0, 0, '', false, true);
                              end;
                            if ((MaxCapAdd * NumYears) < MinCap) then
                              begin
                                ErrMess := Format(_('Annual maximum capacity additions over the scenario period for "%s" are less than the total minimum capacity.'), [ProcessData[i].Name]);
                                AddDiagNosticMessage(ProcessID, ProcessMaxAdditionID, RegionID, ScID, YearID, cmtWarning, ErrMess);
                                if CalcConfirm(ErrMess + crlf + crlf + AbandonCalcMsg, 'WarnInfeasible1', false) then
                                  RaiseLPError(ProcessID, RegionID, ScID, YearID, ProcessMaxAdditionID, 0, ErrMess, ExtraTxt, false, true, false, 0, 0, '', false, true);
                              end;
                          end;
                      end;
                  end
                else
                  begin
                    if IsStorageProcess then
                      RaiseLPError(ProcessID, RegionID, CurrentAccountsID, gl.BaseYear, ProcessDispatchRuleID, 0, Format(_('"%s" is a storage process. Storage processes require capacity data.'), [ProcessData[i].Name]), '');
                    DynamicProcessData[i].DispRuleID := NDRPercentShare;
                    DynamicProcessData[i].FirstSimYear := gl.BaseYear;
                    // DynamicProcessData[i].Lifetime := 1;
                    DynamicProcessData[i].Lifetime := GetResult(ProcessID, ProcessLifetimeID, RegionID, ScID, YearID);
                    if DynamicProcessData[i].Lifetime <= 0 then
                      DynamicProcessData[i].Lifetime := 1;
                  end;

                // to account for diff methods of entering efficiency
                eMethod := StaticModuleData[ModuleIndex].EfficiencyMethod;
                PrepareProcessEfficiency(ModuleID, ProcessID, RegionID, ScID, YearID, eMethod, EffValue);
                DynamicProcessData[i].AvgEfficiency := EffValue;
                WriteResult(ProcessID, RegionID, ScID, YearID, TRNAvgEfficiencyID, -1, -1, DynamicProcessData[i].AvgEfficiency * 100);

                if StaticModuleData[ModuleIndex].LCoProductData then
                  begin
                    DynamicProcessData[i].CoProductEfficiency := GetResult(ProcessID, ProcessCoProductEfficiencyID, RegionID, ScID, YearID) / 100;
                    if (DynamicProcessData[i].CoProductEfficiency < 0) then
                      RaiseLPError(ProcessID, RegionID, ScID, YearID, ProcessCoProductEfficiencyID, 0, _('Co-product efficiency is less than zero.'), '');

                    if (DynamicProcessData[i].CoProductEfficiency > (gl.MaxEff + tinynum)) and gl.DisallowEffOverMax then
                      RaiseLPError(ProcessID, RegionID, ScID, YearID, ProcessCoProductEfficiencyID, 0, Format(_('Co-product efficiency (%s%%) is greater than maximum of %s%%'), [FloatToStr(100 * DynamicProcessData[i].CoProductEfficiency), FloatToStr(100 * gl.MaxEff)]),
                        _('Go to Settings: Calculations to allow this.'), true, true, false, spScnBasicParams, 3);
                  end
                else
                  DynamicProcessData[i].CoProductEfficiency := 0;
                if StaticModuleData[ModuleIndex].LCostData and gl.ShowCosts then
                  begin
                    DynamicProcessData[i].InterestRate := GetResult(ProcessID, ProcessInterestRateID, RegionID, ScID, YearID) / 100;
                    DynamicProcessData[i].CapitalCost := GetResult(ProcessID, ProcessCapitalCostID, RegionID, ScID, YearID) * StaticModuleData[ModuleIndex].CapCostConvFactor;
                    DynamicProcessData[i].SalvageValue := GetResult(ProcessID, ProcessSalvageValueID, RegionID, ScID, YearID) * StaticModuleData[ModuleIndex].CapCostConvFactor;
                    DynamicProcessData[i].FixedOMCost := GetResult(ProcessID, ProcessFixedOMCostID, RegionID, ScID, YearID) * StaticModuleData[ModuleIndex].FixOMCostConvFactor;
                    DynamicProcessData[i].VariableOMCost := GetResult(ProcessID, ProcessVariableOMCostID, RegionID, ScID, YearID) * StaticModuleData[ModuleIndex].VarOMCostConvFactor;

                    GetUnitFeedStockAndAuxCosts(ProcessID, RegionID, ScID, YearID, UnitFeedCost, UnitAuxCost);
                    DynamicProcessData[i].UnitFeedFuelCost := UnitFeedCost; // $/GJ for whole process
                    DynamicProcessData[i].UnitAuxFuelCost := UnitAuxCost; // $/GJ for whole process
                  end;
                DynamicProcessData[i].BYOutput := GetResult(ProcessID, ProcessHistoricalProductionID, RegionID, ScID, YearID) * StaticModuleData[ModuleIndex].BYOutputConvFactor;
                if DynamicProcessData[i].BYOutput < 0 then
                  RaiseLPError(ProcessID, RegionID, ScID, YearID, ProcessHistoricalProductionID, 0, Format(_('Historical Production (%s GJ) is less than zero.'), [FloatToStr(DynamicProcessData[i].BYOutput)]), '');
              end; // process
          end;

      if DynamicModuleData.IsOptimized and ((YearID = gl.FirstScenarioYear) or ((YearID mod 10) = 0) or (YearID = gl.EndYear)) then // only test occasionally for speed
        begin
          FirstOutputFuelID := GetFirstOutputFuelID(ModuleID);
          RenewTarget := GetResult(ModuleID, LShpRenewableTargetID, RegionID, ScID, YearID) / 100; // express as a fraction
          if (RenewTarget > 0) and (not AnyRenew) and (Length(ProcessData) > 0) then // this should perhaps only be diagnostic now as multiple modules may meet target
            AddDiagNosticMessage(ProcessData[0].BranchID, LShpRenewableTargetID, RegionID, ScID, YearID, cmtWarning, Format(_('Non-zero renewable target set for module "%s", but no processes marked as renewable-qualified.'), [GetBranch(ModuleID).Name]));
        end;
    end; // with
end;

// -------------------------------------------------------------------------------------------------
//  Calculates and saves a module's reserve margin: how far its capacity, weighted by capacity
//  credit, exceeds the peak load.
// -------------------------------------------------------------------------------------------------
procedure CalculateReserveMargin(const ModuleID, OptModuleID, RegionID, ScenarioIndex, ScenarioID, YearID: integer);

var
  CapSumKW, DeratedCapKW, FinalReserveMargin: double;
  FirstOutputFuelID, ModuleIndex, i: integer;
  FuelRec: TFuelRecord;

begin
  FirstOutputFuelID := GetFirstOutputFuelID(ModuleID);
  FuelRec := GetFuel(FirstOutputFuelID);
  if DynamicModuleData.IsOptimized and (not FuelRec.HasLoadShape) then
    exit
  else
    begin
      CapSumKW := 0;
      ModuleIndex := GetBranch(ModuleID).ModuleIndex;
      for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
        begin
          if DynamicModuleData.IsOptimized or StaticModuleData[ModuleIndex].LCapacityData then
            begin
              DynamicProcessData[i].TotalCapacityKW := DynamicProcessData[i].UnplannedCapacityAddedPreviouslyKW + DynamicProcessData[i].UnplannedCapacityAddedThisYearKW + DynamicProcessData[i].PlannedCapacityKW;
              DeratedCapKW := DynamicProcessData[i].TotalCapacityKW * DynamicProcessData[i].CapacityValue;
              CapSumKW := CapSumKW + DeratedCapKW;
            end;
        end;
      if abs(DynamicModuleData.PeakSystemPowerRequirementkW) > supertinynum then
        FinalReserveMargin := (CapSumKW - DynamicModuleData.PeakSystemPowerRequirementkW) / DynamicModuleData.PeakSystemPowerRequirementkW
      else
        FinalReserveMargin := 0;
      WriteResult(ModuleID, RegionID, ScenarioID, YearID, TRNReserveMarginID, -1, -1, FinalReserveMargin * 100);
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Adds capacity to a module when its reserve margin falls below the planning reserve margin,
//  taking the processes in the order and sizes entered for endogenous capacity, and saves the
//  capacity, additions, retirements and investment costs of each process.
// -------------------------------------------------------------------------------------------------
procedure CalculateUnplannedCapacity(const ModuleID, OptModuleID, RegionID, ScenarioIndex, ScenarioID, YearID: integer);

var
  AlreadyBuiltKW, AddAmountKW, StilltoBuildKW: double;
  ModuleIndex, i, LoopCount, ProcessID, ProcessIndex: integer;
  CumAddKW, DomFrac: double;
  RegRec: TRegionRecord;

const
  MaxLoopCount = 10000000;

  // -----------------------------------------------------------------------------------------------
  //  Finds a process's position in the module's list of processes.
  // -----------------------------------------------------------------------------------------------
  function _GetProcIndexFromID(const ID: integer): integer;

  var
    i: integer;

  begin
    result := -1;
    with StaticModuleData[ModuleIndex] do
      for i := 0 to NumProcesses - 1 do
        if ID = ProcessData[i].BranchID then
          begin
            result := i;
            exit;
          end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Moves to the next process in the list of capacity to be added, and says whether there is one.
  // -----------------------------------------------------------------------------------------------
  function _GetNextBuildProc: boolean;

  var
    ProcID, ProcIndex, i, CurAdd, CurBuild, NewAdd, NewBuild: integer;

  begin
    with ModuleAdditions[ModuleIndex, RegRec.UsedIndex, ScenarioIndex] do
      begin
        ProcID := AddList[NextAdd];
        ProcIndex := _GetProcIndexFromID(ProcID);
        CurAdd := DynamicProcessData[ProcIndex].AdditionOrder;
        CurBuild := DynamicProcessData[ProcIndex].BuildOrder;
        result := false;
        for i := 0 to High(AddList) do
          begin
            ProcID := AddList[i];
            ProcIndex := _GetProcIndexFromID(ProcID);
            NewAdd := DynamicProcessData[ProcIndex].AdditionOrder;
            NewBuild := DynamicProcessData[ProcIndex].BuildOrder;
            if (NewAdd = CurAdd) and (NewBuild = CurBuild + 1) and (DynamicProcessData[ProcIndex].UnplannedAdditionSize > 0) and (not GetBranch(ProcID).IsStorageProcess) then
              begin
                result := true;
                NextAdd := i;
                exit;
              end;
          end;
      end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Adds the next block of capacity from the list and recalculates the reserve margin.
  // -----------------------------------------------------------------------------------------------
  Procedure _GetNextAddition;

  var
    CurAdd, OrigAdd, ProcID, ProcIndex: integer;

  begin
    with ModuleAdditions[ModuleIndex, RegRec.UsedIndex, ScenarioIndex] do
      begin
        ProcID := AddList[NextAdd];
        ProcIndex := _GetProcIndexFromID(ProcID);
        OrigAdd := DynamicProcessData[ProcIndex].AdditionOrder;
        Repeat
          Inc(NextAdd);
          if NextAdd > High(AddList) then
            NextAdd := 0;
          ProcID := AddList[NextAdd];
          ProcIndex := _GetProcIndexFromID(ProcID);
          CurAdd := DynamicProcessData[ProcIndex].AdditionOrder;
        Until (CurAdd = OrigAdd + 1) or (NextAdd = 0);
      end;
  end;

begin
  begin
    ModuleIndex := GetBranch(ModuleID).ModuleIndex;
    RegRec := GetRegion(RegionID);
    for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
      DynamicProcessData[i].UnplannedCapacityAddedThisYearKW := 0;
    if (DynamicModuleData.IsOptimized) then
      begin
        for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
          begin
            ProcessID := StaticModuleData[ModuleIndex].ProcessData[i].BranchID;
            if FastIsBranchVisible(ProcessID, RegionID) then
              DynamicProcessData[i].UnplannedCapacityAddedThisYearKW := GetResult(ProcessID, ProcessOptimizedNewCapacityID, RegionID, ScenarioID, YearID) * StaticModuleData[ModuleIndex].CapacityConvFactor;
          end;
      end
    else if (not DynamicModuleData.IsOptimized) and StaticModuleData[ModuleIndex].LCapacityData and (DynamicModuleData.RequiredNewUnplannedCapacitykW > 0) and (DynamicModuleData.MinAdditionSize > 0) and (Length(ModuleAdditions[ModuleIndex, RegRec.UsedIndex, ScenarioIndex].AddList) > 0)
    then
      begin
        StilltoBuildKW := DynamicModuleData.RequiredNewUnplannedCapacitykW;
        LoopCount := 0;
        CumAddKW := 0;
        if (StilltoBuildKW > 0) then
          repeat
            with ModuleAdditions[ModuleIndex, RegRec.UsedIndex, ScenarioIndex] do
              ProcessID := AddList[NextAdd];
            ProcessIndex := _GetProcIndexFromID(ProcessID);
            AlreadyBuiltKW := DynamicProcessData[ProcessIndex].UnplannedCapacityAddedPreviouslyKW + DynamicProcessData[ProcessIndex].UnplannedCapacityAddedThisYearKW + DynamicProcessData[ProcessIndex].PlannedCapacityKW;
            if (ProcessIndex >= 0) and (AlreadyBuiltKW < DynamicProcessData[ProcessIndex].MaxCapacityBuiltKW) then
              begin
                AddAmountKW := DynamicProcessData[ProcessIndex].UnplannedAdditionSize;
                DynamicProcessData[ProcessIndex].UnplannedCapacityAddedThisYearKW := DynamicProcessData[ProcessIndex].UnplannedCapacityAddedThisYearKW + AddAmountKW;
                AddAmountKW := AddAmountKW * DynamicProcessData[ProcessIndex].CapacityValue; // These values adjust actual MW by the capacity credit so they count more or less toward planning reserve margin
                StilltoBuildKW := StilltoBuildKW - AddAmountKW;
                CumAddKW := CumAddKW + AddAmountKW;
                Inc(LoopCount);
                _GetNextAddition; // go to next add order
                if (CumAddKW = 0) and (LoopCount > 5) then
                  Break;
              end
            else
              begin
                Inc(LoopCount);
                if not _GetNextBuildProc then // go to next build order if there is one
                  _GetNextAddition; // otherwise go to next add order
                if (CumAddKW = 0) and (LoopCount > 5) then
                  Break;
              end;
          until (StilltoBuildKW <= 0) or (LoopCount > MaxLoopCount);
        if LoopCount > MaxLoopCount then
          RaiseLPError(StaticModuleData[ModuleIndex].ProcessData[0].BranchID, RegionID, ScenarioID, YearID, ProcessEndogCapacityID, 0, _('Problem with endogenous capacity addition calculations.'),
            _('This may indicate that demand is growing too rapidly, or that there is insufficient capacity.'), false);
      end;
    for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
      begin
        ProcessID := StaticModuleData[ModuleIndex].ProcessData[i].BranchID;
        PutEndogAddition(ProcessID, RegionID, YearID, DynamicProcessData[i].UnplannedCapacityAddedThisYearKW);
      end;
    // CapsumKW := 0;
    for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
      begin
        if DynamicModuleData.IsOptimized or StaticModuleData[ModuleIndex].LCapacityData then
          begin
            ProcessID := StaticModuleData[ModuleIndex].ProcessData[i].BranchID;
            DynamicProcessData[i].TotalCapacityKW := DynamicProcessData[i].UnplannedCapacityAddedPreviouslyKW + DynamicProcessData[i].UnplannedCapacityAddedThisYearKW + DynamicProcessData[i].PlannedCapacityKW;
            WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNCapacityID, EndogCapacity, -1, DynamicProcessData[i].UnplannedCapacityAddedPreviouslyKW + DynamicProcessData[i].UnplannedCapacityAddedThisYearKW);
            WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNCapacityID, ExogCapacity, -1, DynamicProcessData[i].PlannedCapacityKW);
            WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNCapacityAddedID, EndogCapacity, -1, DynamicProcessData[i].UnplannedCapacityAddedThisYearKW);
            WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNCapacityAddedID, ExogCapacity, -1, DynamicProcessData[i].PlannedCapacityAddedThisYearKW);
            WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNCapacityRetiredID, EndogCapacity, -1, DynamicProcessData[i].UnplannedCapacityRetiredThisYearKW);
            WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNCapacityRetiredID, ExogCapacity, -1, DynamicProcessData[i].PlannedCapacityRetiredThisYearKW);
            if gl.ShowForEx then
              DomFrac := 1 - (GetResult(ProcessID, ProcessCapForExID, RegionID, ScenarioID, YearID) / 100)
            else
              DomFrac := 1;
            WriteResult(ProcessID, RegionID, ScenarioID, YearID, InvestmentCostID, ExogCapacity, CostDomesticID, DynamicProcessData[i].PlannedCapacityAddedThisYearKW * DynamicProcessData[i].CapitalCost * DomFrac);
            if gl.ShowForEx then
              WriteResult(ProcessID, RegionID, ScenarioID, YearID, InvestmentCostID, ExogCapacity, CostForeignID, DynamicProcessData[i].PlannedCapacityAddedThisYearKW * DynamicProcessData[i].CapitalCost * (1 - DomFrac));

            WriteResult(ProcessID, RegionID, ScenarioID, YearID, InvestmentCostID, EndogCapacity, CostDomesticID, DynamicProcessData[i].UnplannedCapacityAddedThisYearKW * DynamicProcessData[i].CapitalCost * DomFrac);
            if gl.ShowForEx then
              WriteResult(ProcessID, RegionID, ScenarioID, YearID, InvestmentCostID, EndogCapacity, CostForeignID, DynamicProcessData[i].UnplannedCapacityAddedThisYearKW * DynamicProcessData[i].CapitalCost * (1 - DomFrac));
          end;
      end;
  end; // with
end;

// -------------------------------------------------------------------------------------------------
//  Calculates the emissions from one feedstock or auxiliary fuel used by a process, from its
//  emission factors, and saves the emissions, their global warming potentials, their map values and
//  their externality costs.
// -------------------------------------------------------------------------------------------------
procedure CalcInputEmissions(IsFeed: boolean; ModuleID, BranchID, RegionID, ScenarioID, YearID: integer; TypeString: string; FuelUse: double; FuelID: integer; Efficiency, CapAdded: double; var TotExtCost: double);
// branchid is the feedstock or aux branch

var
  ModuleIndex, UFIndex, PerUnitType, TheIndex, i, DenomUnitID, DefaultEffectUnit, EffectUnitID, EffectUnitClass, TheEffectID, EffBranchID, EffBranchIndex, EffUsedIx: integer;
  GWPCO2e, EmisDenomConvfactor, EmissionResult, EmisNumConvFactor, EmissionFactor, ExtCost: double;
  DenomUnitRecord: TUnitRecord;
  FuelRec: TFuelRecord;
  RegionRecord: TRegionRecord;

begin
  begin
    if (not IsFeed) and (FuelUse = 0) then
      exit;
    ModuleIndex := GetBranch(ModuleID).ModuleIndex;
    UFIndex := GetFuel(FuelID).UsedIndex;
    TotExtCost := 0;
    TheIndex := GetBranch(BranchID).Index;
    RegionRecord := GetRegion(RegionID);
    for i := 0 to High(BranchArray[TheIndex].ChildID) do
      begin
        EffBranchID := BranchArray[TheIndex].ChildID[i];
        EffBranchIndex := GetBranch(EffBranchID).Index;
        TheEffectID := BranchArray[EffBranchIndex].EffectID;
        if (TheEffectID <> 0) then
          begin
            // Guard against stale effect references. A branch can carry
            // an EffectID that isn't in EffectIXDictionary (orphan refs
            // from earlier catalog migrations -- see DictionaryModule.pas
            // FixOrphanEffectIDs for the data-side cleanup).
            // GetEffect returns a sentinel record with UsedIndex = -1
            // for unknown IDs (LEAPUtil.pas:18516-18523); without this
            // guard, the NonOptimizedEmissions / TransformationEmissions
            // accesses below would index by -1 -> ERangeError in the IDE
            // / AV in the worker. Skipping the iteration produces zero
            // emissions for the orphan branch, which is the correct
            // semantic since the referenced effect no longer exists.
            if GetEffect(TheEffectID).UsedIndex < 0 then
              Continue;
            PerUnitType := BranchArray[EffBranchIndex].EffectPerUnitType;
            EffectUnitID := BranchArray[EffBranchIndex].EffectNumUnitID;
            EffectUnitClass := GetUnit(EffectUnitID).UClassID;
            DefaultEffectUnit := GetUnitClass(EffectUnitClass).DefaultUnitID;
            EmisNumConvFactor := CalcData.SameClassConvUnits(EffectUnitID, DefaultEffectUnit);
            EmissionFactor := GetResult(EffBranchID, AvgPollutionID, RegionID, ScenarioID, YearID);
            EmissionFactor := EmissionFactor * EmisNumConvFactor;
            FuelRec := GetFuel(FuelID);
            if PerUnitType in [perConsumed, perProduced, perLost] then
              begin
                DenomUnitID := BranchArray[EffBranchIndex].EffectDenomUnitID;
                DenomUnitRecord := GetUnit(DenomUnitID);
                if not(DenomUnitRecord.UClassID in [ucEnergy, ucMass, ucVolume]) then
                  RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), _('Expected an energy, mass or volume unit.'), false, true);
                if (FuelRec.StateID = EnergyState) and (DenomUnitRecord.UClassID <> ucEnergy) then
                  RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), _('Expected an energy unit.'), false, true);
                CalcData.ConvertUnits(DenomUnitID, GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.NumUnitID, FuelRec.UnitID, 0, true, EmisDenomConvfactor, FuelID, EffBranchID, AvgPollutionID, RegionID);
                if EmisDenomConvfactor = 0 then
                  EmisDenomConvfactor := 1;
                EmissionFactor := EmissionFactor / EmisDenomConvfactor;
              end
            else if PerUnitType in [perCapacity] then
              begin
                DenomUnitID := BranchArray[EffBranchIndex].EffectDenomUnitID;
                DenomUnitRecord := GetUnit(DenomUnitID);
                if not(DenomUnitRecord.UClassID in [ucPower]) then
                  RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), _('Expected a power unit.'), false, true);
                EmisDenomConvfactor := CalcData.SameClassConvUnits(DenomUnitID, KilowattsUnit);
                EmissionFactor := EmissionFactor / EmisDenomConvfactor;
              end;
            EmissionResult := 0;
            if PerUnitType = perConsumed then
              EmissionResult := FuelUse * EmissionFactor
            else if (PerUnitType = perTotal) then
              EmissionResult := EmissionFactor
            else if (PerUnitType = perCapacity) then
              begin
                if not StaticModuleData[ModuleIndex].LCapacityData then
                  RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, _('Invalid type of emission factor.'), _('Emissions cannot be specified per unit capacity if module has no capacity data.'), false, true);
                EmissionResult := EmissionFactor * CapAdded;
              end
            else if (PerUnitType = perLost) then
              EmissionResult := FuelUse * EmissionFactor * (1 - Efficiency)
            else if (PerUnitType = perProduced) then
              EmissionResult := FuelUse * EmissionFactor * Efficiency
            else
              RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, _('Invalid type of emission factor.'), '', false, true);
            EffUsedIx := GetEffect(TheEffectID).UsedIndex;
            // Only accumulate into NonOptimizedEmissions when the effect and region are in the "used" set
            // (UsedIndex = -1 otherwise, which would range-error); the emission is still recorded via
            // WriteResult / AllocateToMap below regardless.
            if (not DynamicModuleData.IsOptimized) and (EffUsedIx >= 0) and (RegionRecord.UsedIndex >= 0) then
              NonOptimizedEmissions[EffUsedIx, RegionRecord.UsedIndex, YearID - gl.BaseYear] := NonOptimizedEmissions[EffUsedIx, RegionRecord.UsedIndex, YearID - gl.BaseYear] + EmissionResult;
            AllocateToMap(GeographicEnvironmentalLoadingsID, EffBranchID, RegionID, ScenarioID, YearID, -1, TheEffectID, EmissionResult);
            WriteResult(EffBranchID, RegionID, ScenarioID, YearID, EnvEmissionID, FuelID, TheEffectID, EmissionResult, ESecCAPs);
            if GWPArray[1, TheEffectID] <> 0 then // 100-year
              begin
                GWPCO2e := EmissionResult * GWPArray[1, TheEffectID];
                WriteResult(EffBranchID, RegionID, ScenarioID, YearID, EnvGWP100CO2ID, FuelID, TheEffectID, GWPCO2e, ESecGWP100);
                TransformationEmissions[ModuleIndex, GetEffect(TheEffectID).UsedIndex, UFIndex, RegionRecord.UsedIndex, YearID - gl.BaseYear] := TransformationEmissions[ModuleIndex, GetEffect(TheEffectID).UsedIndex, UFIndex, RegionRecord.UsedIndex, YearID - gl.BaseYear] + GWPCO2e;
              end;
            if GWPArray[0, TheEffectID] <> 0 then // 20-year
              WriteResult(EffBranchID, RegionID, ScenarioID, YearID, EnvGWP20CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[0, TheEffectID], ESecGWP20);
            if GWPArray[2, TheEffectID] <> 0 then // 500-year
              WriteResult(EffBranchID, RegionID, ScenarioID, YearID, EnvGWP500CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[2, TheEffectID], ESecGWP500);
            if gl.ExternalityCosts and OKToSaveYearCosts(YearID) and OKtoSaveCosts(ModuleIndex) and NonZeroExternality(RegionRecord.ID, TheEffectID) then
              begin
                ExtCost := GetExternalityCost(RegionRecord.ID, ScenarioID, TheEffectID, YearID) * EmissionResult;
                TotExtCost := TotExtCost + ExtCost;
                WriteResult(EffBranchID, RegionID, ScenarioID, YearID, SocialCostID, EnvEffectCostDimID, CostDomesticID, ExtCost);
              end;
          end;
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Finds the auxiliary fuel branch of a process that is for a given fuel.
// -------------------------------------------------------------------------------------------------
function GetAuxBranchID(AuxCategoryID, FuelID: integer): integer;

var
  i, AuxCatIndex, NumAF, AFID, AuxBranchID: integer;

begin
  result := 0;
  AuxCatIndex := GetBranch(AuxCategoryID).Index;
  NumAF := Length(BranchArray[AuxCatIndex].ChildID);
  for i := 0 to NumAF - 1 do
    begin
      AuxBranchID := BranchArray[AuxCatIndex].ChildID[i];
      AFID := StaticGetExpressionI(AuxBranchID, AuxFuelID);
      if AFID = FuelID then
        begin
          result := AuxBranchID;
          exit;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Calculates the feedstock and auxiliary fuels that each process of a module uses to produce its
//  output, with their costs and emissions, and adds them to the requirements for those fuels.
// -------------------------------------------------------------------------------------------------
procedure CalculateInputResults(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration: integer; IsOpCalc: boolean);

const
  MaxInputFuels = 10;

type
  TInputFuelResultsType = record
    AuxUsed, FeedUsed, FuelUsed: boolean;
    FeedResultsGJ, AuxResultsGJ: double;
  end;

var
  InputAmountGJ: double;
  ModuleIndex, FSBranchID, AuxBranchID, FeedCatIndex, AuxCatIndex, P, ot, f, k, outf, FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID: integer;
  EffTerm, ProcInGJ, FuelCost, TotExternCost, TotAuxInputsGJ, ExternCost, InputShare, TotOutGJ, PShareOut, tshare: double; //
  ProcessID, InFuelID, FuelID, FuelIndex, NumFF, NumAF: integer;
  NumFactor, DenomFactor: double;
  AuxIsAnOutput, AuxFromOutputs: boolean;
  InputResult: array of TInputFuelResultsType;
  FuelRec: TFuelRecord;
  OutputByFuelGJ: array of array of double;

begin
  begin
    ModuleIndex := GetBranch(ModuleID).ModuleIndex;
    AuxFromOutputs := StaticGetExpressionB(ModuleID, AuxFromOutputsID);
    TotOutGJ := 0;
    for P := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
      begin
        ProcessID := StaticModuleData[ModuleIndex].ProcessData[P].BranchID;
        if FastIsBranchVisible(ProcessID, RegionID) and (not GetBranch(ProcessID).IsStorageProcess) then
          TotOutGJ := TotOutGJ + (DynamicProcessData[P].AmountDispatchedGJ + DynamicProcessData[P].ProductionForAuxGJ);
      end;
    for P := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
      begin
        PShareOut := 0;
        ProcessID := StaticModuleData[ModuleIndex].ProcessData[P].BranchID;
        DynamicProcessData[P].FeedFuelCost := 0;
        DynamicProcessData[P].AuxFuelCost := 0;
        SetLength(InputResult, 0);
        SetLength(InputResult, Length(UsedFuelArray));
        SetLength(OutputByFuelGJ, 0);
        SetLength(OutputByFuelGJ, 2, Length(UsedFuelArray));
        for f := 0 to High(UsedFuelArray) do
          for ot := 0 to 1 do
            OutputByFuelGJ[ot, f] := 0;
        NumAF := 0;
        NumFF := 0;
        FeedCatIndex := 0;
        if FastIsBranchVisible(ProcessID, RegionID) and (not GetBranch(ProcessID).IsStorageProcess) then
          begin
            if TotOutGJ = 0 then
              PShareOut := 0
            else
              PShareOut := (DynamicProcessData[P].AmountDispatchedGJ + DynamicProcessData[P].ProductionForAuxGJ) / TotOutGJ;
            for f := 0 to High(UsedFuelArray) do
              ModuleResult[ModuleIndex].ProcessResult[P].ProcessFuelResult[f].InputGJ := 0;

            Assert(DynamicProcessData[P].AvgEfficiency <> 0, 'Error: Process Efficiency = 0');
            if DynamicProcessData[P].AvgEfficiency = 0 then // special case to stop overflow
              DynamicProcessData[P].AvgEfficiency := 1;
            DynamicProcessData[P].TotalProcessInputAmount := (DynamicProcessData[P].AmountDispatchedGJ + DynamicProcessData[P].ProductionForAuxGJ) / DynamicProcessData[P].AvgEfficiency;
            TotExternCost := 0;
            GetFeedAuxCategoryID(ProcessID, FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID);

            if AuxCategoryID <> -1 then
              begin
                AuxCatIndex := GetBranch(AuxCategoryID).Index;
                NumAF := Length(BranchArray[AuxCatIndex].ChildID);
              end;

            if FeedCategoryID <> -1 then
              begin
                FeedCatIndex := GetBranch(FeedCategoryID).Index;
                NumFF := Length(BranchArray[FeedCatIndex].ChildID);
              end;

            for k := 0 to NumAF - 1 do
              begin
                ExternCost := 0;
                AuxBranchID := BranchArray[AuxCatIndex].ChildID[k];
                FuelID := StaticGetExpressionI(AuxBranchID, AuxFuelID);
                FuelRec := GetFuel(FuelID);
                FuelIndex := FuelRec.UsedIndex;
                InputResult[FuelIndex].FuelUsed := true;
                InputResult[FuelIndex].AuxUsed := true;
                AuxIsAnOutput := false;
                if AuxFromOutputs then
                  for outf := 0 to StaticModuleData[ModuleIndex].NumOutputs - 1 do
                    if FuelID = StaticModuleData[ModuleIndex].OutputData[outf].FuelID then
                      begin
                        AuxIsAnOutput := true;
                        Break;
                      end;
                if AuxIsAnOutput and AuxFromOutputs then
                  begin
                    TotAuxInputsGJ := FuelResults[FuelIndex].RemainingAuxReqGJ + FuelResults[FuelIndex].MetAuxReqGJ; // * PShareOut
                    InputAmountGJ := FuelResults[FuelIndex].RemainingAuxReqGJ; // * PShareOut;
                    FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ + InputAmountGJ;
                    InputResult[FuelIndex].AuxResultsGJ := InputResult[FuelIndex].AuxResultsGJ + InputAmountGJ;
                  end
                else
                  begin
                    NumFactor := CalcData.SameClassConvUnits(StaticGetExpressionI(AuxBranchID, AuxFuelNumUnitID), GigajoulesUnit);
                    CalcData.ConvertUnits(StaticGetExpressionI(AuxBranchID, AuxFuelDenomUnitID), GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.NumUnitID, FuelRec.UnitID, 0, true, DenomFactor, FuelID, AuxBranchID, AuxFuelUseID, RegionID, ScenarioID, YearID);
                    if (StaticGetExpressionI(AuxBranchID, AuxFuelPerProduced) = 0) and (DynamicProcessData[P].AvgEfficiency <> 0) then
                      EffTerm := DynamicProcessData[P].AvgEfficiency
                    else
                      EffTerm := 1.0;
                    InputAmountGJ := DynamicProcessData[P].AmountDispatchedGJ * (1 / EffTerm) * GetResult(AuxBranchID, AuxFuelUseID, RegionID, ScenarioID, YearID) * DataScaleFactor(StaticGetExpressionI(AuxBranchID, AuxFuelScaleID)) * NumFactor / DenomFactor; // * PShareOut
                    TotAuxInputsGJ := FuelResults[FuelIndex].RemainingAuxReqGJ + InputAmountGJ;
                    FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ + InputAmountGJ;
                    InputResult[FuelIndex].AuxResultsGJ := InputResult[FuelIndex].AuxResultsGJ + InputAmountGJ;
                  end;
                if StaticModuleData[ModuleIndex].LCostData and gl.ShowCosts then
                  begin
                    FuelCost := GetResult(AuxBranchID, FuelCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(AuxBranchID, FuelCostID);
                    DynamicProcessData[P].AuxFuelCost := DynamicProcessData[P].AuxFuelCost + (FuelCost * InputAmountGJ);
                  end;
              end;

            if NumFF = 0 then
              RaiseLPError(ProcessID, RegionID, ScenarioID, YearID, ProcessEfficiencyID, 0, _('Process has no feedstock fuels'), '', false, false)
            else
              begin
                tshare := 0;
                for k := 0 to NumFF - 1 do
                  begin
                    FSBranchID := BranchArray[FeedCatIndex].ChildID[k];
                    FuelID := GetFuel(CalcData.GetFuelIDFromBranchID(FSBranchID)).ID;
                    if FuelID < 0 then
                      RaiseLPError(FSBranchID, RegionID, CurrentAccountsID, gl.BaseYear, FeedstockShareID, 0, Format(_('Invalid feedstock (ID=%d).'), [FuelID]), '', false, true);
                    FuelRec := GetFuel(FuelID);
                    FuelIndex := FuelRec.UsedIndex;
                    InputResult[FuelIndex].FuelUsed := true;
                    InputResult[FuelIndex].FeedUsed := true;
                    InputShare := GetResult(FSBranchID, FeedstockShareID, RegionID, ScenarioID, YearID) / 100;
                    tshare := tshare + InputShare;
                    InputAmountGJ := DynamicProcessData[P].TotalProcessInputAmount * InputShare;
                    FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ + InputAmountGJ;
                    // if FuelResults[FuelIndex].FuelRequirementsGJ < 0 then
                    // FuelResults[FuelIndex].FuelRequirementsGJ := 0;
                    InputResult[FuelIndex].FeedResultsGJ := InputResult[FuelIndex].FeedResultsGJ + InputAmountGJ;
                    OutputByFuelGJ[0, FuelIndex] := OutputByFuelGJ[0, FuelIndex] + (InputAmountGJ * DynamicProcessData[P].AvgEfficiency);
                    OutputByFuelGJ[1, FuelIndex] := OutputByFuelGJ[1, FuelIndex] + (InputAmountGJ * DynamicProcessData[P].CoProductEfficiency);
                    if gl.ShowEnvironment then // feedstocks
                      begin
                        CalcInputEmissions(true, ModuleID, FSBranchID, RegionID, ScenarioID, YearID, 'Feedstock fuel', InputAmountGJ, FuelID, DynamicProcessData[P].AvgEfficiency, DynamicProcessData[P].UnplannedCapacityAddedThisYearKW + DynamicProcessData[P].PlannedCapacityAddedThisYearKW,
                          ExternCost);
                        TotExternCost := TotExternCost + ExternCost;
                      end;
                    if StaticModuleData[ModuleIndex].LCostData and gl.ShowCosts then
                      begin
                        FuelCost := GetResult(FSBranchID, FuelCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(FSBranchID, FuelCostID);
                        DynamicProcessData[P].FeedFuelCost := DynamicProcessData[P].FeedFuelCost + (FuelCost * InputAmountGJ);
                      end;
                  end;
                if (not ShareSumOK(tshare)) and IsShareCheckYear(YearID) then
                  ReportShareSum(BranchArray[FeedCatIndex].ChildID[0], FeedstockShareID, RegionID, ScenarioID, YearID, Format(_('Feedstock fuel shares sum to %s%% in %d. Must sum to 100%%'), [FloatToStr(tshare * 100), YearID]));
              end;

            if gl.ExternalityCosts and OKToSaveYearCosts(YearID) then
              begin
                WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNModuleCostbalanceID, cbExternality, -1, -TotExternCost);
                WriteResult(ProcessID, RegionID, ScenarioID, YearID, CostOfProdnID, cbExternality, -1, TotExternCost);
              end;

            for f := 0 to StaticModuleData[ModuleIndex].NumOutputs - 1 do
              begin
                FuelIndex := StaticModuleData[ModuleIndex].OutputData[f].UsedFuelIndex;
                FuelID := GetFuelIDFromUsedIndex(FuelIndex);
                WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNOutputResultID, FuelID, odNetProductionID, OutputResultGJ[P, f]);
              end;

            for f := 0 to High(UsedFuelArray) do
              begin
                InFuelID := GetFuelIDFromUsedIndex(f);
                ProcInGJ := 0;
                if InputResult[f].FeedUsed then // feedstocks
                  begin
                    ProcInGJ := InputResult[f].FeedResultsGJ;
                    WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNInputResultID, InFuelID, FeedstockInputID, InputResult[f].FeedResultsGJ);
                    WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNOutputResultByInputID, InFuelID, odNetProductionID, OutputByFuelGJ[0, f]);
                    WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNOutputResultByInputID, InFuelID, odCoProductID, OutputByFuelGJ[1, f]);
                    ModuleResult[ModuleIndex].ProcessResult[P].ProcessFuelResult[f].InputGJ := ModuleResult[ModuleIndex].ProcessResult[P].ProcessFuelResult[f].InputGJ + InputResult[f].FeedResultsGJ;
                  end;
                if InputResult[f].AuxUsed then // aux fuels
                  begin
                    ProcInGJ := ProcInGJ + InputResult[f].AuxResultsGJ;
                    WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNInputResultID, InFuelID, AuxiliaryInputFromOtherModulesID, InputResult[f].AuxResultsGJ);
                    if gl.ShowEnvironment then // aux emissions
                      begin
                        AuxBranchID := GetAuxBranchID(AuxCategoryID, InFuelID);
                        if AuxBranchID <> 0 then
                          CalcInputEmissions(false, ModuleID, AuxBranchID, RegionID, ScenarioID, YearID, 'Auxiliary fuel', InputResult[f].AuxResultsGJ, InFuelID, 100, 0, ExternCost);
                        TotExternCost := TotExternCost + ExternCost;
                      end;
                    ModuleResult[ModuleIndex].ProcessResult[P].ProcessFuelResult[f].InputGJ := ModuleResult[ModuleIndex].ProcessResult[P].ProcessFuelResult[f].InputGJ + InputResult[f].AuxResultsGJ;
                  end;
                if InputResult[f].FeedUsed or InputResult[f].AuxUsed then
                  begin
                    WriteResult(ProcessID, RegionID, ScenarioID, YearID, GrossEnergyConsumptionID, InFuelID, -1, ProcInGJ);
                    AllocateToMap(GeographicEnergyUseID, ProcessID, RegionID, ScenarioID, YearID, InFuelID, -1, ProcInGJ);
                  end;
              end;
            SetLength(InputResult, 0);
            SetLength(OutputByFuelGJ, 0);
          end; // p
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Calculates the co-product (such as heat) that each process of a module produces alongside its
//  main output.
// -------------------------------------------------------------------------------------------------
procedure CalculateCoProductResults(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer);

var
  ModuleIndex, i, FuelIndex, ProcessID: integer;
  TotalCoProductOutput, totalefficiency, CoProductOutput: double;

begin
  ModuleIndex := GetBranch(ModuleID).ModuleIndex;
  if StaticModuleData[ModuleIndex].LCoProductData and (StaticModuleData[ModuleIndex].CoProductFuelID >= 0) then
    begin
      FuelIndex := GetFuel(StaticModuleData[ModuleIndex].CoProductFuelID).UsedIndex;
      TotalCoProductOutput := 0;
      for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
        begin
          ProcessID := StaticModuleData[ModuleIndex].ProcessData[i].BranchID;
          if FastIsBranchVisible(ProcessID, RegionID) then
            begin
              totalefficiency := DynamicProcessData[i].AvgEfficiency + DynamicProcessData[i].CoProductEfficiency;
              if (totalefficiency > 1) and gl.DisallowEffOverMax then
                RaiseLPError(ProcessID, RegionID, ScenarioID, YearID, ProcessCoProductEfficiencyID, 0, _('Sum of primary and coproduct efficiencies is greater than 100%'), _('Go to Settings: Calculations to allow this.'), true, true, false, spScnBasicParams, 3);
              CoProductOutput := DynamicProcessData[i].TotalProcessInputAmount * DynamicProcessData[i].CoProductEfficiency;
              TotalCoProductOutput := TotalCoProductOutput + CoProductOutput;
              WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNOutputResultID, StaticModuleData[ModuleIndex].CoProductFuelID, odCoProductID, CoProductOutput);
              ModuleResult[ModuleIndex].ProcessResult[i].ProcessFuelResult[FuelIndex].OutputGJ := ModuleResult[ModuleIndex].ProcessResult[i].ProcessFuelResult[FuelIndex].OutputGJ + CoProductOutput;
            end;
        end;
      WriteResult(ModuleID, RegionID, ScenarioID, YearID, TRNModulebalanceID, StaticModuleData[ModuleIndex].CoProductFuelID, obCoproducts, TotalCoProductOutput);
      FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ - TotalCoProductOutput;
      if FuelResults[FuelIndex].FuelRequirementsGJ < 0 then
        FuelResults[FuelIndex].FuelRequirementsGJ := 0;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Shares a module's production among its output fuels, sets it against the requirements for each,
//  and works out imports, exports, surpluses, shortfalls and the module's own use of its output,
//  saving the outputs and the energy balance of the module.
// -------------------------------------------------------------------------------------------------
procedure CalculateOutputResults(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration, LPLoop: integer);

var
  ModuleIndex, ts, TimeSliceID, i, j, effMethod, ProcessID, FuelID, FuelIndex, OutputID, SurplusRule, ShortFallRule, UsageRule: integer;
  Ratio, ProcessNetOutputAmountGJ, thesurplusGJ, TotNetOutGJ, DomOutGJ, DomNeedGJ, TotReqGJ, DomReqGJ, EffValue, DispGJ: double;
  NetOutputGJ: double;
  AllTransformationOptimized: boolean;
  TotMetAuxReqGJ, MetAuxReqGJ, SalesRev, ImportAmountGJ: double; // RemainingAuxReqGJ,
  TotSalesRev: array of double;
  RegRec: TRegionRecord;

const
  MaxAllowed = 2;

  // -----------------------------------------------------------------------------------------------
  //  Calculates and saves the emissions that are entered per unit of a module's output.
  // -----------------------------------------------------------------------------------------------
  procedure _CalcOutputEmissions(BranchID: integer; TypeString: string; FuelProd: double; FuelID: integer);

  var
    TheIndex, i, DenomUnitID, UsedFuelIndex, DefaultEffectUnit, EffectUnitID, EffectUnitClass, TheEffectID, EffBranchID, EffBranchType: integer;
    EmisDenomConvfactor, GWPCO2e, EmissionResult, EmisNumConvFactor, EmissionFactor: double;
    DenomUnitRecord: TUnitRecord;
    FuelRec: TFuelRecord;

  begin

    begin
      TheIndex := GetBranch(BranchID).Index;
      UsedFuelIndex := GetFuel(FuelID).UsedIndex;
      for i := 0 to High(BranchArray[TheIndex].ChildID) do
        begin
          EffBranchID := BranchArray[TheIndex].ChildID[i];
          EffBranchType := GetBranch(EffBranchID).BranchType;
          if EffBranchType in [BTypeDMDPollution, BTypeTRNPollution] then
            begin
              TheEffectID := GetBranch(EffBranchID).EffectID;
              if (TheEffectID <> 0) then
                begin
                  if (StaticGetExpressionI(EffBranchID, EffectDataPerUnitType) = perProduced) then
                    begin
                      EffectUnitID := StaticGetExpressionI(EffBranchID, EffectDataNumUnitID);
                      EffectUnitClass := GetUnit(EffectUnitID).UClassID;
                      DefaultEffectUnit := GetUnitClass(EffectUnitClass).DefaultUnitID;
                      EmisNumConvFactor := CalcData.SameClassConvUnits(EffectUnitID, DefaultEffectUnit);
                      EmissionFactor := GetResult(EffBranchID, AvgPollutionID, RegionID, ScenarioID, YearID);
                      DenomUnitID := StaticGetExpressionI(EffBranchID, EffectDataDenomUnitID);
                      DenomUnitRecord := GetUnit(DenomUnitID);
                      if (DenomUnitRecord.UClassID <> ucEnergy) then
                        RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), _('Expected an energy unit.'), false, true);
                      FuelRec := GetFuel(FuelID);
                      CalcData.ConvertUnits(DenomUnitID, GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.NumUnitID, FuelRec.UnitID, 0, true, EmisDenomConvfactor, FuelID, EffBranchID, AvgPollutionID, RegionID);
                      if EmisDenomConvfactor = 0 then
                        EmisDenomConvfactor := 1;
                      EmissionFactor := EmissionFactor * EmisNumConvFactor / EmisDenomConvfactor;
                      EmissionResult := FuelProd * EmissionFactor;
                      WriteResult(EffBranchID, RegionID, ScenarioID, YearID, EnvEmissionID, FuelID, TheEffectID, EmissionResult, ESecCAPs);
                      if GWPArray[1, TheEffectID] <> 0 then // 100-year
                        begin
                          GWPCO2e := EmissionResult * GWPArray[1, TheEffectID];
                          WriteResult(EffBranchID, RegionID, ScenarioID, YearID, EnvGWP100CO2ID, FuelID, TheEffectID, GWPCO2e, ESecGWP100);
                          TransformationEmissions[ModuleIndex, GetEffect(TheEffectID).UsedIndex, UsedFuelIndex, RegRec.UsedIndex, YearID - gl.BaseYear] := TransformationEmissions[ModuleIndex, GetEffect(TheEffectID).UsedIndex, UsedFuelIndex, RegRec.UsedIndex, YearID - gl.BaseYear]
                            + GWPCO2e;
                        end;
                      if GWPArray[0, TheEffectID] <> 0 then // 20-year
                        WriteResult(EffBranchID, RegionID, ScenarioID, YearID, EnvGWP20CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[0, TheEffectID], ESecGWP20);
                      if GWPArray[2, TheEffectID] <> 0 then // 500-year
                        WriteResult(EffBranchID, RegionID, ScenarioID, YearID, EnvGWP500CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[2, TheEffectID], ESecGWP500);
                      if gl.ExternalityCosts and OKToSaveYearCosts(YearID) and OKtoSaveCosts(ModuleIndex) and NonZeroExternality(RegRec.ID, TheEffectID) then
                        WriteResult(EffBranchID, RegionID, ScenarioID, YearID, SocialCostID, EnvEffectCostDimID, CostDomesticID, GetExternalityCost(RegRec.ID, ScenarioID, TheEffectID, YearID) * EmissionResult);
                    end
                  else
                    RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, _('Invalid type of denominator unit for emission factor.'), Format(_('%s emission factors must be specified per unit of energy consumed.'), [TypeString]), false, true);
                end;
            end;
        end;
    end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Reduces the output available from a module by the amount that its own processes use as an
  //  auxiliary fuel.
  // -----------------------------------------------------------------------------------------------
  procedure _AdjustForAuxFuelUse(AvailOutputGJ: double; const FuelID: integer; var TotMetOwnUseGJ, AuxReqRemainingGJ: double);

  var
    UseAuxBranchID, AFuelID, AuxBranchID, k, AuxCatIndex, NumAF, P, FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID: integer;
    ExternCost, NumFactor, DenomFactor, ReqAuxGJ, TotReqAuxGJ, PShareOut, TotPOutGJ, MetOwnUseGJ: double;
    FuelRec: TFuelRecord;
    AuxFromOutputs: boolean;

  begin
    begin
      TotReqAuxGJ := 0;
      TotMetOwnUseGJ := 0;
      AuxFromOutputs := StaticGetExpressionB(ModuleID, AuxFromOutputsID);
      TotPOutGJ := 0;
      for P := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
        begin
          ProcessID := StaticModuleData[ModuleIndex].ProcessData[P].BranchID;
          if FastIsBranchVisible(ProcessID, RegionID) and (not GetBranch(ProcessID).IsStorageProcess) and ((DynamicProcessData[P].TotalCapacityKW > 0) or (StaticModuleData[ModuleIndex].LCapacityData = false)) then
            TotPOutGJ := TotPOutGJ + DynamicProcessData[P].AmountDispatchedGJ;
        end;
      for P := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
        begin
          ProcessID := StaticModuleData[ModuleIndex].ProcessData[P].BranchID;
          if FastIsBranchVisible(ProcessID, RegionID) and (not GetBranch(ProcessID).IsStorageProcess) and ((DynamicProcessData[P].TotalCapacityKW > 0) or (StaticModuleData[ModuleIndex].LCapacityData = false)) then
            begin
              UseAuxBranchID := 0;
              TotReqAuxGJ := 0;
              MetOwnUseGJ := 0;
              AuxReqRemainingGJ := 0;
              if TotPOutGJ = 0 then
                PShareOut := 0
              else
                PShareOut := DynamicProcessData[P].AmountDispatchedGJ / TotPOutGJ;
              // if PShareOut <> 0 then
              begin
                GetFeedAuxCategoryID(ProcessID, FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID);
                if AuxCategoryID = -1 then
                  NumAF := 0
                else
                  begin
                    AuxCatIndex := GetBranch(AuxCategoryID).Index;
                    NumAF := Length(BranchArray[AuxCatIndex].ChildID);
                  end;
                for k := 0 to NumAF - 1 do
                  begin
                    AuxBranchID := BranchArray[AuxCatIndex].ChildID[k];
                    AFuelID := StaticGetExpressionI(AuxBranchID, AuxFuelID);
                    if FuelID = AFuelID then
                      begin
                        UseAuxBranchID := AuxBranchID;
                        FuelRec := GetFuel(FuelID);
                        NumFactor := CalcData.SameClassConvUnits(StaticGetExpressionI(AuxBranchID, AuxFuelNumUnitID), GigajoulesUnit);
                        CalcData.ConvertUnits(StaticGetExpressionI(AuxBranchID, AuxFuelDenomUnitID), GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.NumUnitID, FuelRec.UnitID, 0, true, DenomFactor, FuelID, AuxBranchID, AuxFuelUseID, RegionID, ScenarioID, YearID);
                        ReqAuxGJ := DynamicProcessData[P].AmountDispatchedGJ * GetResult(AuxBranchID, AuxFuelUseID, RegionID, ScenarioID, YearID) * DataScaleFactor(StaticGetExpressionI(AuxBranchID, AuxFuelScaleID)) * NumFactor / DenomFactor; // PShareOut *
                        if StaticGetExpressionI(AuxBranchID, AuxFuelPerProduced) = 0 then // per cons
                          ReqAuxGJ := ReqAuxGJ / DynamicProcessData[P].AvgEfficiency;
                        TotReqAuxGJ := TotReqAuxGJ + ReqAuxGJ;
                      end;
                  end;
                if (not AuxFromOutputs) or (NumAF = 0) then
                  AuxReqRemainingGJ := TotReqAuxGJ
                else
                  begin
                    if TotReqAuxGJ < AvailOutputGJ then
                      begin
                        MetOwnUseGJ := TotReqAuxGJ;
                        AuxReqRemainingGJ := 0;
                      end
                    else
                      begin
                        MetOwnUseGJ := AvailOutputGJ;
                        AuxReqRemainingGJ := TotReqAuxGJ - AvailOutputGJ;
                      end;
                    TotMetOwnUseGJ := TotMetOwnUseGJ + MetOwnUseGJ;
                    WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNOutputResultID, FuelID, odProductionToMeetAuxFuelNeedsID, MetOwnUseGJ);
                    WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNInputResultID, FuelID, AuxiliaryInputFromOutputsID, MetOwnUseGJ);
                    if gl.ShowEnvironment then // aux emissions
                      begin
                        AuxBranchID := GetAuxBranchID(AuxCategoryID, FuelID);
                        if AuxBranchID <> 0 then
                          CalcInputEmissions(false, ModuleID, AuxBranchID, RegionID, ScenarioID, YearID, 'Auxiliary fuel', MetOwnUseGJ, FuelID, 100, 0, ExternCost);
                      end;
                  end;
              end;
            end;
        end;
    end;
  end;

begin
  begin
    ModuleIndex := GetBranch(ModuleID).ModuleIndex;
    AllTransformationOptimized := GetAllTransformationOptimized(ScenarioID);
    RegRec := GetRegion(RegionID);
    Assert(RegRec.ID = RegionID, 'Bad Region ID in CalculateOutputResults');

    for i := 0 to High(FuelResults) do
      begin
        FuelResults[i].RemainingAuxReqGJ := 0;
        FuelResults[i].MetAuxReqGJ := 0;
      end;
    SetLength(TotSalesRev, StaticModuleData[ModuleIndex].NumProcesses);
    if DynamicModuleData.IsOptimized and StaticModuleData[ModuleIndex].IsSimple then
      begin
        for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
          begin
            ProcessID := StaticModuleData[ModuleIndex].ProcessData[i].BranchID;
            TotSalesRev[i] := 0;
            if FastIsBranchVisible(ProcessID, RegRec.ID) then
              begin
                FuelID := StaticModuleData[ModuleIndex].ProcessData[i].SimpleOutputFuelID;
                FuelIndex := GetFuel(FuelID).UsedIndex;
                DispGJ := 0;
                if LPLoop <> 0 then
                  begin
                    for ts := 0 to High(TimeSliceArray) do
                      begin
                        TimeSliceID := TimeSliceArray[ts].ID;
                        DispGJ := DispGJ + (ReadResult(ProcessID, RegRec.ID, ScenarioID, YearID, TRNOptimizedDispatchTimeGJID, FuelID, TimeSliceID) - ReadResult(ProcessID, RegRec.ID, ScenarioID, YearID, TRNOptimizedStorageTimeGJID, FuelID, TimeSliceID));
                      end;
                  end;
                effMethod := StaticModuleData[ModuleIndex].EfficiencyMethod;
                PrepareProcessEfficiency(ModuleID, ProcessID, RegRec.ID, ScenarioID, YearID, effMethod, EffValue);
                DynamicProcessData[i].AvgEfficiency := EffValue;
                ModuleResult[ModuleIndex].ProcessResult[i].AvgEfficiency := EffValue;
                WriteResult(ProcessID, RegRec.ID, ScenarioID, YearID, TRNAvgEfficiencyID, -1, -1, DynamicProcessData[i].AvgEfficiency * 100);
                WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNModuleRequirementsID, FuelID, -1, DispGJ);
                WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNModulebalanceID, FuelID, obRequirementsID, -DispGJ);
                WriteResult(ProcessID, RegRec.ID, ScenarioID, YearID, TRNOutputResultID, FuelID, odNetProductionID, DispGJ);
                WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNModulebalanceID, FuelID, obOutputsID, DispGJ);
                ModuleResult[ModuleIndex].ProcessResult[i].ProcessFuelResult[FuelIndex].OutputGJ := ModuleResult[ModuleIndex].ProcessResult[i].ProcessFuelResult[FuelIndex].OutputGJ + DispGJ;
                DynamicProcessData[i].VariableOMCost := GetResult(ProcessID, ProcessVariableOMCostID, RegRec.ID, ScenarioID, YearID) * StaticModuleData[ModuleIndex].VarOMCostConvFactor;

                FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ - DispGJ;
                if FuelResults[FuelIndex].FuelRequirementsGJ < 0 then
                  FuelResults[FuelIndex].FuelRequirementsGJ := 0;
              end;
          end;
      end
    else
      begin
        // Requirements for Coproduct
        if StaticModuleData[ModuleIndex].LCoProductData and (StaticModuleData[ModuleIndex].CoProductFuelID >= 0) then
          begin
            FuelIndex := StaticModuleData[ModuleIndex].CoProductFuelIndex;
            DomReqGJ := FuelResults[FuelIndex].DomesticFuelRequirementsGJ;
            WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNModulebalanceID, StaticModuleData[ModuleIndex].CoProductFuelID, obRequirementsID, -DomReqGJ);
          end;
        // Main products
        Init2DoubleArray(OutputResultGJ, StaticModuleData[ModuleIndex].NumProcesses, StaticModuleData[ModuleIndex].NumOutputs);
        TotMetAuxReqGJ := 0;

        NetOutputGJ := 0;
        for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
          NetOutputGJ := NetOutputGJ + DynamicProcessData[i].AmountDispatchedGJ;

        for i := 0 to StaticModuleData[ModuleIndex].NumOutputs - 1 do
          begin
            OutputID := StaticModuleData[ModuleIndex].OutputData[i].BranchID;
            FuelIndex := StaticModuleData[ModuleIndex].OutputData[i].UsedFuelIndex;
            FuelID := StaticModuleData[ModuleIndex].OutputData[i].FuelID;
            // if FuelResults[FuelIndex].FuelRequirementsGJ < 0 then
            // FuelResults[FuelIndex].FuelRequirementsGJ := 0;
            if FuelResults[FuelIndex].ExportRequirementsGJ < 0 then
              FuelResults[FuelIndex].ExportRequirementsGJ := 0;
            TotReqGJ := FuelResults[FuelIndex].FuelRequirementsGJ;
            // if TotReqGJ < 0 then  //maybe less than zero (eg if supply from stock)
            // TotReqGJ := 0;
            DomReqGJ := FuelResults[FuelIndex].DomesticFuelRequirementsGJ;
            // note TotReqGJ is not the same as domestic requirements
            // the module requirements already account for any exogenous import target
            // These are calculated in PrepareOutputsData and effect variable DynamicOutputData[i].ActualImportGJ
            // The TotReqGJ are the remaining requirements on the actual outputs of the module
            DynamicOutputData[i].NetOutputGJ := DynamicOutputData[i].OutputShare * NetOutputGJ;
            _AdjustForAuxFuelUse(DynamicOutputData[i].NetOutputGJ, FuelID, MetAuxReqGJ, FuelResults[FuelIndex].RemainingAuxReqGJ);
            FuelResults[FuelIndex].MetAuxReqGJ := MetAuxReqGJ;
            TotMetAuxReqGJ := TotMetAuxReqGJ + MetAuxReqGJ;
            // DynamicOutputData[i].NetOutputGJ := DynamicOutputData[i].NetOutputGJ - MetAuxReqGJ;  //no it has to meet the requirements I guess
            // This already includes any export requirements
            // calculated in PrepareOutputsData
            if DynamicOutputData[i].NetOutputGJ < TotReqGJ then
              begin // shortfall
                // Only force the optimization shortfall rule in scenario years - in Current Accounts
                // years there is no optimization, so use the user's shortfall rule (as simulation does)
                // otherwise optimized and simulated scenarios disagree in CA years. CGH 2026-06-27
                if (AllTransformationOptimized or DynamicModuleData.IsOptimized) and (YearID >= gl.FirstScenarioYear) then
                  ShortFallRule := sfrUnmet
                else
                  ShortFallRule := Trunc(GetResult(OutputID, OutputShortfallRuleID, RegRec.ID, ScenarioID, YearID));
                if ShortFallRule = sfrImport then
                  begin // shortfall - use  imports
                    DynamicOutputData[i].ActualExportGJ := FuelResults[FuelIndex].ExportRequirementsGJ;
                    ImportAmountGJ := TotReqGJ - DynamicOutputData[i].NetOutputGJ;
                    if ImportAmountGJ > 0 then
                      DynamicOutputData[i].ActualImportGJ := DynamicOutputData[i].ActualImportGJ + ImportAmountGJ
                    else
                      DynamicOutputData[i].ActualExportGJ := DynamicOutputData[i].ActualExportGJ - ImportAmountGJ;
                    FuelResults[FuelIndex].FuelRequirementsGJ := 0;
                    FuelResults[FuelIndex].ExportRequirementsGJ := 0;
                    FuelResults[FuelIndex].RemInAreaExportRequirementsGJ := 0;
                  end
                else // shortfall allocate unmet by priority
                  begin
                    Assert(ShortFallRule = sfrUnmet, 'Shortfall rule not sfrUnmet in CalculateOutputResults');
                    UsageRule := Trunc(GetResult(OutputID, OutputUsageRuleID, RegRec.ID, ScenarioID, YearID));
                    if UsageRule = puoDomestic then
                      begin
                        // The part of domestic requirements already met by imports (the import target and imports
                        // from other regions) needs no output from this module: without this, output passed
                        // through to exports was reported as net of imports, and the imports showed as surplus. CGH 2026-09-23
                        DomNeedGJ := DomReqGJ - DynamicOutputData[i].ActualImportGJ - DynamicOutputData[i].RegionalImportGJ;
                        if DomNeedGJ < 0 then
                          DomNeedGJ := 0;
                        if DynamicOutputData[i].NetOutputGJ > DomNeedGJ then
                          begin
                            DynamicOutputData[i].ActualExportGJ := DynamicOutputData[i].NetOutputGJ - DomNeedGJ;
                            DomOutGJ := DomNeedGJ;
                          end
                        else
                          begin
                            DynamicOutputData[i].ActualExportGJ := 0;
                            DomOutGJ := DynamicOutputData[i].NetOutputGJ;
                          end;
                        FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ - DomOutGJ - FuelResults[FuelIndex].ExportRequirementsGJ;
                        // always set export requirements to zero not passed on to later modules?
                        FuelResults[FuelIndex].ExportRequirementsGJ := FuelResults[FuelIndex].ExportRequirementsGJ - DynamicOutputData[i].ActualExportGJ;
                        if FuelResults[FuelIndex].ExportRequirementsGJ > tinynum then
                          begin
                            if not StaticFuelData[FuelIndex].AlreadyWarnUnmetExportReq then
                              begin
                                AddDiagNosticMessage(OutputID, -1, RegRec.ID, ScenarioID, YearID, cmtWarning, Format(_('Unmet export requirement of %.1f GJ for fuel %s.'), [FuelResults[FuelIndex].ExportRequirementsGJ, GetFuel(FuelID).Name]));
                                StaticFuelData[FuelIndex].AlreadyWarnUnmetExportReq := true;
                              end;
                          end;
                        FuelResults[FuelIndex].ExportRequirementsGJ := 0;
                      end
                    else if UsageRule = puoExport then
                      begin
                        if DynamicOutputData[i].NetOutputGJ > FuelResults[FuelIndex].ExportRequirementsGJ then
                          begin // shortfall export priority - all exports met
                            DynamicOutputData[i].ActualExportGJ := FuelResults[FuelIndex].ExportRequirementsGJ;
                            FuelResults[FuelIndex].ExportRequirementsGJ := 0;
                            FuelResults[FuelIndex].RemInAreaExportRequirementsGJ := 0;
                            DomOutGJ := DynamicOutputData[i].NetOutputGJ - FuelResults[FuelIndex].ExportRequirementsGJ;
                            if DomOutGJ < 0 then
                              DomOutGJ := 0;
                            FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ - DomOutGJ;
                          end
                        else
                          begin
                            // shortfall export priority - only some exports met
                            // all output goes to exports, none is left for domestic use (DomOutGJ was never set here) CGH 2026-09-23
                            DomOutGJ := 0;
                            FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ - DomOutGJ - FuelResults[FuelIndex].ExportRequirementsGJ;
                            DynamicOutputData[i].ActualExportGJ := DynamicOutputData[i].NetOutputGJ;
                            FuelResults[FuelIndex].ExportRequirementsGJ := FuelResults[FuelIndex].ExportRequirementsGJ - DynamicOutputData[i].NetOutputGJ;
                            if FuelResults[FuelIndex].ExportRequirementsGJ > tinynum then
                              begin
                                if not StaticFuelData[FuelIndex].AlreadyWarnUnmetExportReq then
                                  begin
                                    AddDiagNosticMessage(OutputID, -1, RegRec.ID, ScenarioID, YearID, cmtWarning, Format(_('Unmet export requirement of %.1f GJ for fuel %s.'), [FuelResults[FuelIndex].ExportRequirementsGJ, GetFuel(FuelID).Name]));
                                    StaticFuelData[FuelIndex].AlreadyWarnUnmetExportReq := true;
                                  end;
                              end;
                            FuelResults[FuelIndex].ExportRequirementsGJ := 0;
                          end;
                      end
                    else if UsageRule = puoEqual then
                      begin
                        DynamicOutputData[i].ActualExportGJ := DynamicOutputData[i].NetOutputGJ * (FuelResults[FuelIndex].ExportRequirementsGJ / TotReqGJ);
                        DomOutGJ := DynamicOutputData[i].NetOutputGJ - DynamicOutputData[i].ActualExportGJ;
                        FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ - DomOutGJ - FuelResults[FuelIndex].ExportRequirementsGJ;
                        FuelResults[FuelIndex].ExportRequirementsGJ := FuelResults[FuelIndex].ExportRequirementsGJ - DynamicOutputData[i].ActualExportGJ;
                        if FuelResults[FuelIndex].ExportRequirementsGJ > tinynum then
                          begin
                            if not StaticFuelData[FuelIndex].AlreadyWarnUnmetExportReq then
                              begin
                                AddDiagNosticMessage(OutputID, -1, RegRec.ID, ScenarioID, YearID, cmtWarning, Format(_('Unmet export requirement of %.1f GJ for fuel %s.'), [FuelResults[FuelIndex].ExportRequirementsGJ, GetFuel(FuelID).Name]));
                                StaticFuelData[FuelIndex].AlreadyWarnUnmetExportReq := true;
                              end;
                          end;
                        FuelResults[FuelIndex].ExportRequirementsGJ := 0;
                      end;
                  end;
              end
            else
              // produce in surplus
              begin
                thesurplusGJ := DynamicOutputData[i].NetOutputGJ - TotReqGJ;
                // The LP passes waste surplus only in scenario years - Current Accounts years are not
                // optimized, so use the user's surplus rule there (matching the simulation scenario). CGH 2026-06-27
                // #436: and only for a module the optimization actually decided. With partial optimization
                // (e.g. electricity only) the other modules are still simulated, and their surplus must
                // follow the user's rule; forcing Waste here dropped a refinery's surplus exports and
                // showed them as negative unmet requirements. CGH 2026-09-14
                if (LPLoop <> 0) and (YearID >= gl.FirstScenarioYear) and DynamicModuleData.IsOptimized then
                  SurplusRule := sprWaste
                else
                  SurplusRule := Trunc(GetResult(OutputID, OutputSurplusRuleID, RegRec.ID, ScenarioID, YearID));
                if SurplusRule = sprExport then
                  begin
                    FuelResults[FuelIndex].FuelRequirementsGJ := 0;
                    DynamicOutputData[i].ActualExportGJ := FuelResults[FuelIndex].ExportRequirementsGJ + thesurplusGJ;
                    if thesurplusGJ > 0.01 then
                      begin
                        if not StaticFuelData[FuelIndex].AlreadyWarnSurplusExported then
                          begin
                            if FuelResults[FuelIndex].ExportRequirementsGJ > tinynum then
                              AddDiagNosticMessage(OutputID, -1, RegRec.ID, ScenarioID, YearID, cmtInformation, Format(_('Surplus production of %.2f GJ (above export requirement of %.1f GJ) for fuel %s sent to exports.'),
                                [thesurplusGJ, FuelResults[FuelIndex].ExportRequirementsGJ, GetFuel(FuelID).Name]))
                            else
                              AddDiagNosticMessage(OutputID, -1, RegRec.ID, ScenarioID, YearID, cmtInformation, Format(_('Surplus production of %.2f GJ for fuel %s sent to exports.'), [thesurplusGJ, GetFuel(FuelID).Name]));
                            StaticFuelData[FuelIndex].AlreadyWarnSurplusExported := true;
                          end;
                      end;
                    FuelResults[FuelIndex].ExportRequirementsGJ := 0;
                    FuelResults[FuelIndex].RemInAreaExportRequirementsGJ := 0;
                  end
                else if SurplusRule = sprWaste then
                  begin
                    FuelResults[FuelIndex].FuelRequirementsGJ := 0;
                    // the export requirement is met; only the surplus above it is wasted
                    // (exports were being reset to zero here, dropping the export target from the balance) CGH 2026-09-23
                    DynamicOutputData[i].ActualExportGJ := FuelResults[FuelIndex].ExportRequirementsGJ;
                    FuelResults[FuelIndex].ExportRequirementsGJ := 0;
                    FuelResults[FuelIndex].RemInAreaExportRequirementsGJ := 0;
                    if thesurplusGJ > 0.01 then
                      begin
                        if not StaticFuelData[FuelIndex].AlreadyWarnSurplusWasted then
                          begin
                            AddDiagNosticMessage(OutputID, -1, RegRec.ID, ScenarioID, YearID, cmtInformation, Format(_('Surplus production of %.2f GJ for fuel %s wasted.'), [thesurplusGJ, GetFuel(FuelID).Name]));
                            StaticFuelData[FuelIndex].AlreadyWarnSurplusWasted := true;
                          end;
                      end;
                  end
                else
                  begin
                    Assert(SurplusRule = sprEarlierModule, 'Surplus rule not sprEarlierModule in CalculateOutputResults');
                    DynamicOutputData[i].ActualExportGJ := FuelResults[FuelIndex].ExportRequirementsGJ;
                    FuelResults[FuelIndex].FuelRequirementsGJ := 0;
                    FuelResults[FuelIndex].RemInAreaExportRequirementsGJ := 0;
                    FuelResults[FuelIndex].ExportRequirementsGJ := -thesurplusGJ;
                    if thesurplusGJ > 0.01 then
                      begin
                        if not StaticFuelData[FuelIndex].AlreadyWarnSurplusPassedOn then
                          begin
                            AddDiagNosticMessage(OutputID, -1, RegRec.ID, ScenarioID, YearID, cmtInformation, Format(_('Surplus production of %.2f GJ for fuel %s passed on to other modules.'), [thesurplusGJ, GetFuel(FuelID).Name]));
                            StaticFuelData[FuelIndex].AlreadyWarnSurplusPassedOn := true;
                          end;
                      end;
                  end;
              end;

            for j := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
              begin
                ProcessID := StaticModuleData[ModuleIndex].ProcessData[j].BranchID;
                if NetOutputGJ = 0 then
                  Ratio := 0
                else
                  Ratio := DynamicProcessData[j].AmountDispatchedGJ / NetOutputGJ;
                if FastIsBranchVisible(ProcessID, RegRec.ID) then
                  DynamicProcessData[j].ProductionForAuxGJ := TotMetAuxReqGJ * Ratio
                else
                  DynamicProcessData[j].ProductionForAuxGJ := 0;
              end;

            if DynamicOutputData[i].ActualImportGJ < 0 then
              DynamicOutputData[i].ActualImportGJ := 0;
            if DynamicOutputData[i].ActualExportGJ < 0 then
              DynamicOutputData[i].ActualExportGJ := 0;

            WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNUnmetRequirementsID, FuelID, -1, FuelResults[FuelIndex].FuelRequirementsGJ);
            WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNModulebalanceID, FuelID, obUnmetID, FuelResults[FuelIndex].FuelRequirementsGJ);

            FuelResults[FuelIndex].ImportReqGJ := FuelResults[FuelIndex].ImportReqGJ + DynamicOutputData[i].ActualImportGJ;
            FuelResults[FuelIndex].ExportReqGJ := FuelResults[FuelIndex].ExportReqGJ + DynamicOutputData[i].ActualExportGJ;

            WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNModuleImportsID, FuelID, -1, DynamicOutputData[i].ActualImportGJ);

            // imports from other regions also met part of the requirements, so show them too or the module balance doesn't close CGH 2026-09-23
            WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNModulebalanceID, FuelID, obImportsID, DynamicOutputData[i].ActualImportGJ + DynamicOutputData[i].RegionalImportGJ);
            WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNModuleExportsID, FuelID, -1, DynamicOutputData[i].ActualExportGJ);
            WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNModulebalanceID, FuelID, obExportsID, -DynamicOutputData[i].ActualExportGJ);

            ModuleResult[ModuleIndex].OutputResult[FuelIndex].ExportGJ := DynamicOutputData[i].ActualExportGJ;
            ModuleResult[ModuleIndex].OutputResult[FuelIndex].ImportGJ := DynamicOutputData[i].ActualImportGJ;
            ModuleResult[ModuleIndex].OutputResult[FuelIndex].RequirementsGJ := TotReqGJ;

            WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNModuleRequirementsID, FuelID, -1, TotReqGJ);
            WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNModulebalanceID, FuelID, obRequirementsID, -DomReqGJ);

            if gl.ShowEnvironment then // outputs
              _CalcOutputEmissions(OutputID, 'Output fuel', DynamicOutputData[i].NetOutputGJ, FuelID);

            TotNetOutGJ := 0;
            for j := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
              begin
                ProcessID := StaticModuleData[ModuleIndex].ProcessData[j].BranchID;
                if FastIsBranchVisible(ProcessID, RegRec.ID) then
                  begin
                    if NetOutputGJ = 0 then
                      Ratio := 0
                    else
                      Ratio := DynamicProcessData[j].AmountDispatchedGJ / NetOutputGJ;
                    ProcessNetOutputAmountGJ := DynamicOutputData[i].NetOutputGJ * Ratio;
                    OutputResultGJ[j, i] := ProcessNetOutputAmountGJ;
                    ModuleResult[ModuleIndex].ProcessResult[j].ProcessFuelResult[FuelIndex].OutputGJ := ModuleResult[ModuleIndex].ProcessResult[j].ProcessFuelResult[FuelIndex].OutputGJ + ProcessNetOutputAmountGJ;
                    TotNetOutGJ := TotNetOutGJ + ProcessNetOutputAmountGJ;
                    SalesRev := ProcessNetOutputAmountGJ * DynamicOutputData[i].Price;
                    WriteResult(ProcessID, RegRec.ID, ScenarioID, YearID, SalesRevenueID, FuelID, -1, SalesRev);
                    TotSalesRev[j] := TotSalesRev[j] + SalesRev;
                  end;
              end;
            WriteResult(ModuleID, RegRec.ID, ScenarioID, YearID, TRNModulebalanceID, FuelID, obOutputsID, TotNetOutGJ);
          end; // fuel
      end;
    if StaticModuleData[ModuleIndex].LCostData and OKToSaveYearCosts(YearID) then
      for j := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
        begin
          ProcessID := StaticModuleData[ModuleIndex].ProcessData[j].BranchID;
          if FastIsBranchVisible(ProcessID, RegionID) then
            WriteResult(ProcessID, RegRec.ID, ScenarioID, YearID, TRNModuleCostbalanceID, cbSalesRevenue, -1, TotSalesRev[j]);
        end;
    SetLength(TotSalesRev, 0);
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Returns the share of a capital cost to be charged in one year of an asset's life, by the area's
//  annualization method (capital recovery factor, straight line, declining balance and others),
//  allowing for salvage value.
// -------------------------------------------------------------------------------------------------
function GetAnnualizationFactor(const AnnMethod: integer; CapCost, SalvageValue, IR: double; Life, TimePeriod: integer): double;

// TimePeriod must be 1..Life (years)

var
  Dep, CumDep, CC, SV, Factor, DDBFactor: double;
  StopIt: boolean;
  t: integer;

begin
  Assert(Life >= 0, 'Lifetime <=0 in GetAnnualizationFactor');
  Assert(IR >= 0, 'IR <0 in GetAnnualizationFactor');
  Assert(TimePeriod > 0, 'TimePeriod <=0 in GetAnnualizationFactor');
  Assert(TimePeriod <= Life, 'TimePeriod > Life in GetAnnualizationFactor');
  if CapCost < 0 then
    CapCost := 0;
  if SalvageValue > CapCost then
    SalvageValue := 0;

  Assert(CapCost >= 0, 'CapCost < 0 in GetAnnualizationFactor');

  result := 1;
  if Life = 0 then
    result := 1
  else If TimePeriod > Life then
    result := 0
  else
    begin
      CC := 1; // Normalize the costs so cap cost is 1.0
      If CapCost = 0 then
        SV := 0
      else
        SV := SalvageValue / CapCost;
      case AnnMethod of
        AMStraightLine:
          result := ((CC - SV) / CC) / Life;
        AMSinkingFund:
          begin
            if IR = 0 then
              Factor := Life
            else
              Factor := (Power(1 + IR, Life) - 1) / IR;
            result := ((CC - SV) * Power(1 + IR, TimePeriod - 1)) / Factor;
          end;
        AMNoAnnualization:
          begin
            If TimePeriod = 1 then
              result := 1
            else if TimePeriod = Life then
              result := -SV
            else
              result := 0;
          end;
        AMCapitalRecoveryFactor:
          begin
            if IR = 0 then
              Factor := 1 / Life
            else
              Factor := (IR * Power(1 + IR, Life)) / (Power(1 + IR, Life) - 1);
            result := (CC - SV) * Factor;
          end;
        AMDecliningBalance:
          begin
            Factor := 1 - (Power(SV / CC, 1 / Life));
            CumDep := 0;
            Dep := 0;
            for t := 1 to TimePeriod do
              begin
                Dep := (1 - CumDep) * Factor;
                CumDep := CumDep + Dep;
              end;
            result := Dep;
          end;
        AMDoubleDecliningBalance:
          begin
            DDBFactor := 2 / Life;
            CumDep := 0;
            result := 0;
            StopIt := false;
            for t := 1 to TimePeriod do
              begin
                Dep := (1 - CumDep) * DDBFactor;
                if StopIt then
                  result := 0
                else if Dep >= (1 - SV - CumDep) then
                  begin
                    Dep := (1 - SV - CumDep);
                    result := Dep;
                    StopIt := true;
                  end
                else
                  result := Dep;
                CumDep := CumDep + Dep;
              end;
          end;
      end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Calculates and saves the costs of each process of a module for a year: fixed and variable
//  operating costs, fuel costs and the module's cost balance. Capital costs are annualized and
//  saved later, in WriteCapCosts.
// -------------------------------------------------------------------------------------------------
procedure CalculateProcessCostResults(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration: integer);

// This does all the process cost calculations
// except for annualizing and saving the capital costs
// these get annualized and saved in WriteCapCosts

var
  ModuleIndex, i, ProcessID, ProcessIndex, VarOMBasis: integer;
  Cap, FixOMCost, VarOMCost, DomFrac, CC, SV: double;
  RegRec: TRegionRecord;

begin
  begin
    ModuleIndex := GetBranch(ModuleID).ModuleIndex;
    RegRec := GetRegion(RegionID);
    if OKToSaveYearCosts(YearID) and StaticModuleData[ModuleIndex].LCostData then
      begin
        for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
          begin
            ProcessID := StaticModuleData[ModuleIndex].ProcessData[i].BranchID;
            ProcessIndex := StaticModuleData[ModuleIndex].ProcessData[i].BranchIndex;

            if FastIsBranchVisible(ProcessID, RegionID) then
              begin
                FixOMCost := 0;
                if StaticModuleData[ModuleIndex].LCapacityData then
                  begin
                    if (YearID <> gl.BaseYear) then
                      begin
                        Cap := DynamicProcessData[i].UnplannedCapacityAddedThisYearKW + DynamicProcessData[i].PlannedCapacityAddedThisYearKW;
                        CC := Cap * DynamicProcessData[i].CapitalCost;
                        SV := Cap * DynamicProcessData[i].SalvageValue;
                        TotCapCost[ProcessIndex, RegRec.UsedIndex, YearID - gl.BaseYear] := CC;
                        if (SV < 0) and (gl.AnnualizationMethod in [AMDecliningBalance, AMDoubleDecliningBalance]) then
                          RaiseLPError(ProcessID, RegionID, ScenarioID, YearID, ProcessSalvageValueID, 0, _('Negative salvage values disallowed with declining balance annualization methods.'), _('Choose another annualization method on the Settings:Costing screen.'), true, true, false,
                            spScnBasicParams, 3);
                        TotSalvageValue[ProcessIndex, RegRec.UsedIndex, YearID - gl.BaseYear] := SV;
                      end;
                    FixOMCost := DynamicProcessData[i].TotalCapacityKW * DynamicProcessData[i].FixedOMCost;
                    if gl.ShowForEx then
                      DomFrac := 1 - (GetResult(ProcessID, ProcessFixOMForExID, RegionID, ScenarioID, YearID) / 100)
                    else
                      DomFrac := 1;
                    if OKtoSaveCosts(ModuleIndex) then
                      begin
                        WriteResult(ProcessID, RegionID, ScenarioID, YearID, SocialCostID, FixOMCostDimID, CostDomesticID, FixOMCost * DomFrac);
                        if gl.ShowForEx then
                          WriteResult(ProcessID, RegionID, ScenarioID, YearID, SocialCostID, FixOMCostDimID, CostForeignID, FixOMCost * (1 - DomFrac));
                      end;
                  end;

                VarOMBasis := StaticGetExpressionI(ModuleID, mDataLVarOMCostPerOutput);
                Case VarOMBasis of
                  vomPerEnergyOutput:
                    VarOMCost := DynamicProcessData[i].AmountDispatchedGJ * DynamicProcessData[i].VariableOMCost;
                  vomPerEnergyInput:
                    VarOMCost := DynamicProcessData[i].TotalProcessInputAmount * DynamicProcessData[i].VariableOMCost;
                else // vomPerEnergyLost
                  VarOMCost := (DynamicProcessData[i].TotalProcessInputAmount - DynamicProcessData[i].AmountDispatchedGJ) * DynamicProcessData[i].VariableOMCost;
                end;
                WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNModuleCostbalanceID, cbFixedOM, -1, -FixOMCost); // negative  in cost bal
                WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNModuleCostbalanceID, cbVariableOM, -1, -VarOMCost); // negative  in cost bal
                WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNModuleCostbalanceID, cbFeedFuel, -1, -DynamicProcessData[i].FeedFuelCost); // negative  in cost bal
                WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNModuleCostbalanceID, cbAuxFuel, -1, -DynamicProcessData[i].AuxFuelCost); // negative  in cost bal

                WriteResult(ProcessID, RegionID, ScenarioID, YearID, CostOfProdnID, cbFixedOM, -1, FixOMCost);
                WriteResult(ProcessID, RegionID, ScenarioID, YearID, CostOfProdnID, cbVariableOM, -1, VarOMCost);
                WriteResult(ProcessID, RegionID, ScenarioID, YearID, CostOfProdnID, cbFeedFuel, -1, DynamicProcessData[i].FeedFuelCost);
                WriteResult(ProcessID, RegionID, ScenarioID, YearID, CostOfProdnID, cbAuxFuel, -1, DynamicProcessData[i].AuxFuelCost);
                if OKtoSaveCosts(ModuleIndex) then
                  begin
                    if gl.ShowForEx then
                      DomFrac := 1 - (GetResult(ProcessID, ProcessVarOMForExID, RegionID, ScenarioID, YearID) / 100)
                    else
                      DomFrac := 1;
                    WriteResult(ProcessID, RegionID, ScenarioID, YearID, SocialCostID, VarOMCostDimID, CostDomesticID, VarOMCost * DomFrac);
                    if gl.ShowForEx then
                      WriteResult(ProcessID, RegionID, ScenarioID, YearID, SocialCostID, VarOMCostDimID, CostForeignID, VarOMCost * (1 - DomFrac));
                  end;
              end;
          end;
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Saves the fuels that each process of a module uses in each time slice, by spreading its annual
//  inputs in proportion to its output in each slice.
// -------------------------------------------------------------------------------------------------
procedure WriteTimeSlicedInputs(const ModuleID, RegionID, ScenarioID, YearID: integer);

// #356 (3): "Inputs Time Sliced" - the fuels a process draws, spread over the time slices. The
// annual Inputs result already reports the same energy, but spends its last dimension on the
// feedstock / auxiliary split. This one adds those together and uses that dimension for the slices
// instead, which is what makes it comparable with the generation and load shape results.
//
// Within a single year a process turns input into output at one efficiency, so the fuel it draws in
// a slice is just its generation in that slice as a share of its generation over the whole year.
// That holds however the generation was arrived at - ordinary dispatch, a partially optimized
// module, or a full energy system optimization - so one derivation covers all three, and in the
// optimized cases it comes to the same numbers NEMO reports as use by technology.
//
// Nothing at all is written for a module that does not dispatch by time slice. A refinery or a
// charcoal kiln has no profile of its own to report, and inventing one would be worse than leaving
// the result empty; the module is left out of the result rather than shown flat.
//
// The input fuels are found from the branch tree rather than from whatever happens to be non-zero,
// so that a fuel which falls to nothing is written as nothing. The resource pass runs twice around
// the optimization read-back, and a value written on the first pass and merely skipped on the
// second would survive and be reported - the trap that made time-sliced primary supply report
// billions of GJ against an annual figure of zero.
//
// The annual figure is read back rather than accumulated as it is worked out, because Inputs is
// written in three pieces and the last of them - auxiliary fuel met from the module's own output -
// comes from CalculateOutputResults, a separate pass over the module. CGH 2026-08-27

var
  ModuleIndex, P, k, ts, ProcessID, InFuelID, FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID: integer;
  GenTot, AnnualGJ: double;
  GenBySlice: TDoubleArray;
  InFuels, BArray: TIntegerArray;

  // -----------------------------------------------------------------------------------------------
  //  Spreads the annual use of one feedstock or auxiliary fuel over the time slices and adds it to
  //  the totals.
  // -----------------------------------------------------------------------------------------------
  procedure _NoteFuel(const TheBranchID: integer);

  var
    FID: integer;

  begin
    FID := CalcData.GetFuelIDFromBranchID(TheBranchID);
    if (FID > 0) and (IsInArray(FID, InFuels) = -1) then
      AddToIntegerArray(InFuels, FID, 0, false);
  end;

begin
  if not(gl.ShowTransformation and gl.ShowLoadShapes) then
    exit;
  if Length(TimeSliceArray) < 2 then
    exit; // one slice is the whole year, so there is nothing to spread
  if not ModuleHasLoadCurve(ModuleID) then
    exit;
  ModuleIndex := GetBranch(ModuleID).ModuleIndex;
  if (ModuleIndex < 0) or (ModuleIndex > High(StaticModuleData)) then
    exit;
  SetLength(GenBySlice, Length(TimeSliceArray));
  for P := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
    begin
      ProcessID := StaticModuleData[ModuleIndex].ProcessData[P].BranchID;
      if not FastIsBranchVisible(ProcessID, RegionID) then
        continue;
      GenTot := 0;
      for ts := 0 to High(TimeSliceArray) do
        begin
          GenBySlice[ts] := ReadResult(ProcessID, RegionID, ScenarioID, YearID, TRNEnergyGenerationID, TimeSliceArray[ts].ID, -1);
          GenTot := GenTot + GenBySlice[ts];
        end;
      SetLength(InFuels, 0);
      GetFeedAuxCategoryID(ProcessID, FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID);
      if FeedCategoryID <> -1 then
        begin
          BArray := GetChildIDArray(FeedCategoryID);
          for k := 0 to High(BArray) do
            _NoteFuel(BArray[k]);
        end;
      if AuxCategoryID <> -1 then
        begin
          BArray := GetChildIDArray(AuxCategoryID);
          for k := 0 to High(BArray) do
            _NoteFuel(BArray[k]);
        end;
      for k := 0 to High(InFuels) do
        begin
          InFuelID := InFuels[k];
          AnnualGJ := ReadResult(ProcessID, RegionID, ScenarioID, YearID, TRNInputResultID, InFuelID, FeedstockInputID) + ReadResult(ProcessID, RegionID, ScenarioID, YearID, TRNInputResultID, InFuelID, AuxiliaryInputFromOtherModulesID) +
            ReadResult(ProcessID, RegionID, ScenarioID, YearID, TRNInputResultID, InFuelID, AuxiliaryInputFromOutputsID);
          for ts := 0 to High(TimeSliceArray) do
            if GenTot > 0 then
              WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNInputResultTimeSlicedID, InFuelID, TimeSliceArray[ts].ID, AnnualGJ * GenBySlice[ts] / GenTot)
            else
              WriteResult(ProcessID, RegionID, ScenarioID, YearID, TRNInputResultTimeSlicedID, InFuelID, TimeSliceArray[ts].ID, 0);
        end;
    end;
  SetLength(InFuels, 0);
  SetLength(GenBySlice, 0);
end;

// -------------------------------------------------------------------------------------------------
//  Saves the list of the area's time slices with their hours, for use by the Results view.
// -------------------------------------------------------------------------------------------------
procedure WriteTimeSliceResults;

var
  TimeSliceResults: TnxTable;
  ts: integer;
  TSRIDField, TSRShowResultsField, TSRNameField, TSRValueField: TField;

begin
  if gl.TSRecordsAlreadyWritten then
    exit;
  if gl.ShowTransformation then
    begin
      TimeSliceResults := TnxTable.Create(nil);
      try
        with TimeSliceResults do
          begin
            dataBase := CalcData.nxDatabase;
            TableName := 'TimeSliceResults';
            Open;
            first;
            TSRIDField := FieldByname('TimeSliceID');
            TSRShowResultsField := FieldByname('ShowResults');
            TSRNameField := FieldByname(NameString);
            TSRValueField := FieldByname('Value');
            TimeSliceResults.DeleteRecords;
            first;
            if Length(CalcTimeSliceArray) = 0 then
              begin
                SetLength(CalcTimeSliceArray, Length(TimeSliceArray));
                for ts := 0 to High(TimeSliceArray) do
                  begin
                    CalcTimeSliceArray[ts].ID := TimeSliceArray[ts].ID;
                    CalcTimeSliceArray[ts].Name := TimeSliceArray[ts].Name;
                    CalcTimeSliceArray[ts].Hours := TimeSliceArray[ts].Hours;
                  end;
              end;

            for ts := 0 to High(CalcTimeSliceArray) do
              begin
                Append;
                TSRIDField.AsInteger := CalcTimeSliceArray[ts].ID;
                TSRShowResultsField.AsBoolean := true;
                TSRNameField.asString := CalcTimeSliceArray[ts].Name;
                TSRValueField.AsFloat := CalcTimeSliceArray[ts].Hours;
                post;
              end;
            Close;
            gl.TSRecordsAlreadyWritten := true;
          end;
      finally
        TimeSliceResults.free;
      end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Builds the load curve that a module has to meet in a year: the power required in each time slice
//  from the energy required and the system load shape of its main output fuel, and the peak power
//  required.
// -------------------------------------------------------------------------------------------------
procedure PrepareLoadCurve(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, LPLoop: integer; IsOpCalc: boolean);

var
  DoWriteTS, HasLoadCurve: boolean;
  ModuleIndex, FirstOutputFuelID, ts, P, ProcessID: integer;
  TotVal, SliceKW, ProcKW, LoadFac, peakkW, TotHrs, PeakLoadRatio: double;
  LoadShape: TFuelLoadShape;
  RegRec: TRegionRecord;
  FuelRec: TFuelRecord;

begin
  ModuleIndex := GetBranch(ModuleID).ModuleIndex;
  FirstOutputFuelID := GetFirstOutputFuelID(ModuleID);
  FuelRec := GetFuel(FirstOutputFuelID);
  if DynamicModuleData.IsOptimized and (not FuelRec.HasLoadShape) then
    exit
  else
    begin
      DoWriteTS := true;
      HasLoadCurve := ModuleHasLoadCurve(ModuleID);
      DynamicModuleData.ReserveMarginBeforeUnplannedBuild := 0;
      RegRec := GetRegion(RegionID);
      with DynamicModuleData do
        begin
          if (HasLoadCurve) then // and StaticModuleData[ModuleIndex].LCapacityData) then
            begin
              LoadShape := GetFuelLoadShapeFromFuelID(FirstOutputFuelID);
              SetLength(CalcTimeSliceArray, Length(TimeSliceArray));
              SetLength(LoadShapeFraction, 0);
              SetLength(LoadShapeFraction, Length(CalcTimeSliceArray));
              TotHrs := 0;
              peakkW := 0;
              LoadFac := 0;
              TotVal := 0;
              PeakLoadRatio := GetResult(ModuleID, LShpPeakLoadRatioID, RegionID, ScenarioID, YearID) / 100;
              if not Between(PeakLoadRatio, 0.01, 1) then
                RaiseLPError(ModuleID, RegionID, ScenarioID, YearID, LShpPeakLoadRatioID, 0, Format(_('Peak Load Ratio (%s%%) must be above 0% and less than or equal to 100%.'), [FloattoStrF(PeakLoadRatio * 100, fffixed, 15, 2)]), '');
              If LoadShape.FuelID = -1 then
                RaiseLPError(ModuleID, RegionID, ScenarioID, YearID, LShpPeakLoadRatioID, 0,
                Format(_('No load shape found for main module output fuel: "%s".'), [GetFuelName(FirstOutputFuelID)]), '', true, true);
              Assert(LoadShape.ProfileType = ptEnergyLoadShape, Format('Bad load shape in PrepareLoadCurve for module:%s and fuel:%s', [GetBranchName(ModuleID), GetFuelName(FirstOutputFuelID)]));
              for ts := 0 to High(TimeSliceArray) do
                begin
                  CalcTimeSliceArray[ts].ID := TimeSliceArray[ts].ID;
                  CalcTimeSliceArray[ts].Name := TimeSliceArray[ts].Name;
                  CalcTimeSliceArray[ts].Hours := TimeSliceArray[ts].Hours;
                  TotHrs := TotHrs + CalcTimeSliceArray[ts].Hours;
                  LoadShapeFraction[ts] := LoadShape.LoadShape[YearID - gl.BaseYear, RegRec.UsedIndex, ts];
                  LoadFac := LoadFac + LoadShapeFraction[ts];
                  if CalcTimeSliceArray[ts].Hours = 0 then
                    SliceKW := 0
                  else if IsOpCalc and (YearID >= gl.FirstScenarioYear) and ((OptModuleID = -1) or (OptModuleID = ModuleID)) and (LPLoop <> 0) then // optimization so read from the peak gen
                    begin
                      SliceKW := 0;
                      for P := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
                        begin
                          ProcessID := StaticModuleData[ModuleIndex].ProcessData[P].BranchID;
                          if FastIsBranchVisible(ProcessID, RegionID) then
                            begin
                              ProcKW := ((ReadResult(ProcessID, RegionID, ScenarioID, YearID, TRNOptimizedDispatchTimeGJID, FirstOutputFuelID, CalcTimeSliceArray[ts].ID) - ReadResult(ProcessID, RegionID, ScenarioID, YearID, TRNOptimizedStorageTimeGJID, FirstOutputFuelID,
                                CalcTimeSliceArray[ts].ID)) / GJperkWhr) / CalcTimeSliceArray[ts].Hours;
                              SliceKW := SliceKW + ProcKW;
                            end;
                        end;
                    end
                  else
                    SliceKW := ((LoadShapeFraction[ts] * DynamicModuleData.TotalEnergyRequirementGJ / GJperkWhr) / CalcTimeSliceArray[ts].Hours) / PeakLoadRatio;
                  WriteResult(ModuleID, RegionID, ScenarioID, YearID, TRNPowerRequirementsID, CalcTimeSliceArray[ts].ID, -1, SliceKW);
                  if SliceKW > peakkW then
                    peakkW := SliceKW;
                end;
              if (TotHrs <> 8760) then
                RaiseLPError(ModuleID, RegionID, ScenarioID, YearID, LShpPeakLoadRatioID, 0, Format(_('Bad number of hours in time slices (%d hrs) in Transformation Module. 8760 hour required.'), [Trunc(TotHrs)]), '', true, true);
              if peakkW = 0 then
                LoadFac := 1;
              if (not Between(LoadFac, 0.0001, 1.0001)) and (DynamicModuleData.TotalEnergyRequirementGJ <> 0) then
                RaiseLPError(ModuleID, RegionID, ScenarioID, YearID, LShpPeakLoadRatioID, 0, Format(_('Module load factor (%s%%) must be between 0%% and 100%%.'), [FloattoStrF(LoadFac * 100, fffixed, 15, 2)]), '', true, true);
              if (YearID = gl.BaseYear) and DoWriteTS then
                WriteTimeSliceResults; // only write if multiple slices
              WriteResult(ModuleID, RegionID, ScenarioID, YearID, TRNPeakPowerRequirementsID, -1, -1, peakkW);
              DynamicModuleData.PeakSystemPowerRequirementkW := peakkW;
              if abs(DynamicModuleData.PeakSystemPowerRequirementkW) > supertinynum then
                DynamicModuleData.ReserveMarginBeforeUnplannedBuild := (DynamicModuleData.TotalCapacityBeforeUnplannedkW - DynamicModuleData.PeakSystemPowerRequirementkW) / DynamicModuleData.PeakSystemPowerRequirementkW
            end
          else
            begin
              DynamicModuleData.PeakSystemPowerRequirementkW := DynamicModuleData.TotalEnergyRequirementGJ * CalcData.SameClassConvUnits(GigajoulesUnit, KilowattHoursUnit) / 8760;
              if abs(DynamicModuleData.PeakSystemPowerRequirementkW) > supertinynum then
                DynamicModuleData.ReserveMarginBeforeUnplannedBuild := (DynamicModuleData.TotalCapacityBeforeUnplannedkW - DynamicModuleData.PeakSystemPowerRequirementkW) / DynamicModuleData.PeakSystemPowerRequirementkW;
              DoWriteTS := false;
              SetLength(CalcTimeSliceArray, 1);
              SetLength(LoadShapeFraction, 0);
              SetLength(LoadShapeFraction, Length(CalcTimeSliceArray));
              CalcTimeSliceArray[0].ID := 1;
              CalcTimeSliceArray[0].Name := '0000 - ' + FormatFloat('0000', HoursInYear) + ' ' + _('hrs');;
              CalcTimeSliceArray[0].Hours := HoursInYear;
              LoadShapeFraction[0] := 1;
              LoadFac := 1;
            end;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Calculates and saves a module's load factor: its average load as a share of its peak load.
// -------------------------------------------------------------------------------------------------
procedure CalculateLoadFactor(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID, LPLoop: integer);

var
  TotalCapKW, TotGJ, LoadFac: double;
  ModuleIndex, ProcessID, i: integer;
  WarnStr: string;

begin
  ModuleIndex := GetBranch(ModuleID).ModuleIndex;
  with StaticModuleData[ModuleIndex] do
    begin
      if (not LCapacityData) or (not LoadCurveData) then
        exit;
      TotalCapKW := 0;
      TotGJ := 0;
      LoadFac := 0;
      for i := 0 to NumProcesses - 1 do
        begin
          ProcessID := ProcessData[i].BranchID;
          if FastIsBranchVisible(ProcessID, RegionID) then
            begin
              TotalCapKW := TotalCapKW + DynamicProcessData[i].TotalCapacityKW;
              TotGJ := TotGJ + DynamicProcessData[i].AmountDispatchedGJ;
            end;
        end;
      if (TotGJ <> 0) and (TotalCapKW <> 0) then
        begin
          LoadFac := (TotGJ / GJperkWhr) / (TotalCapKW * 8760);
          if (not Between(LoadFac, -supertinynum, 1 + supertinynum)) then
            begin
              WarnStr := Format(_('Load factor (%s%%) not between 0%% and 100%%.'), [FloattoStrF(LoadFac * 100, fffixed, 15, 1)]);
              AddDiagNosticMessage(ModuleID, -1, RegionID, ScenarioID, YearID, cmtWarning, WarnStr);
            end;
        end;
      WriteResult(ModuleID, RegionID, ScenarioID, YearID, TRNLoadFactorID, -1, -1, LoadFac * 100);
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Returns the scenario under which a message about a given year should be filed: Current Accounts
//  for the years that belong to it, otherwise the scenario itself.
// -------------------------------------------------------------------------------------------------
function ReportScID(const ScenarioID, YearID: integer): integer;
// Which scenario a diagnostic message about (ScenarioID, YearID) should be filed under and named after.
// #378: a scenario overriding Current Accounts owns its early years, so name the scenario itself.

begin
  if IsCurrentAccountsYear(ScenarioID, YearID) then
    result := CurrentAccountsID
  else
    result := ScenarioID;
end;

// -------------------------------------------------------------------------------------------------
//  Decides how much each process of a module generates in each time slice of a year, by the
//  dispatch rule of each process (merit order, running cost, in proportion to available capacity,
//  or historical production), within its maximum availability and minimum utilization, and saves
//  power, energy, curtailment and capacity factors.
// -------------------------------------------------------------------------------------------------
procedure DispatchProcesses(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID, LPLoop: integer);

Type
  TDispatchRec = record
    IsVisible, IsStorage, AnyVis: boolean;
    MaxAvailability, MinUtilization: array of double;
    MeritOrder: array of integer;
    DispSoFarGJ, SliceDispGJ, TrackAvailCapGJ: double;
  end;

Var
  ModuleIndex, i, f, SY, ProcID: integer;
  capGJ, capkW, mcfGJ, mcfkW, CurtailedkW, CurtailedGJ, ConstMaxAvail, ConstMerit, ConstMinUtil, pshare: double;
  NumberofDispatchGroups, ProcessID, FuelID, TimeSliceID, grp, ts: integer;
  ScaleFac, SliceKW, peakkW, FractionDispatched, SliceReqGJ, availcapkW, availCapGJ, wantdispatchGJ, totalavailcapGJ, RemainSliceReqGJ, RemainSliceReqkW, scfac, LastValue, dispkW, TotShare: double;
  DoCheck, DoIt, AllPctDispatch, AnyVis, IsConstMaxAvail, IsConstMerit, IsConstMinUtil, AnyOutputShaped: boolean;
  FuelRec: TFuelRecord;
  ErrMsg: string;
  SortArray: array of SortArrayType;
  DispatchData: array of TDispatchRec;
  DispatchGroupCapacityGJ: TDoubleArray;

  // -----------------------------------------------------------------------------------------------
  //  Returns a process's maximum availability in a time slice.
  // -----------------------------------------------------------------------------------------------
  function _GetMaxAvailability(ProcessIndex, ts: integer; IsConst: boolean; ConstVal: double): double;

  begin
    if not StaticModuleData[ModuleIndex].LCapacityData then
      result := 1
    else if IsConst then
      result := ConstVal
    else
      begin
        Assert(ts >= 0, 'Time Slice less than zero in _GetMaxAvailability');
        Assert(ts <= High(TimeSliceArray), 'Time slice greater than number of time slices in _GetMaxAvailability');
        gl.CurrentTimeSliceID := TimeSliceArray[ts].ID;
        result := GetResult(StaticModuleData[ModuleIndex].ProcessData[ProcessIndex].BranchID, ProcessMaxAvailabilityID, RegionID, ScenarioID, YearID) / 100;
      end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Returns a process's minimum utilization in a time slice.
  // -----------------------------------------------------------------------------------------------
  function _GetMinUtilization(ProcessIndex, ts: integer; IsConst: boolean; ConstVal: double): double;

  begin
    if not StaticModuleData[ModuleIndex].LCapacityData then
      result := 0
    else if IsConst then
      result := ConstVal
    else
      begin
        Assert(ts >= 0, 'Time Slice less than zero in _GetMinUtilization');
        Assert(ts <= High(TimeSliceArray), 'Time slice greater than number of time slices in _GetMinUtilization');
        gl.CurrentTimeSliceID := TimeSliceArray[ts].ID;
        result := GetResult(StaticModuleData[ModuleIndex].ProcessData[ProcessIndex].BranchID, ProcessMinUtilizationID, RegionID, ScenarioID, YearID) / 100;
      end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Returns a process's merit order in a time slice.
  // -----------------------------------------------------------------------------------------------
  function _GetMeritOrder(ProcessIndex, ts: integer; IsConst: boolean; ConstVal: double): integer;

  begin
    if not StaticModuleData[ModuleIndex].LCapacityData then
      result := 1
    else if IsConst then
      result := Trunc(ConstVal)
    else
      begin
        Assert(ts >= 0, 'Time Slice less than zero in _GetMeritOrder');
        Assert(ts <= High(TimeSliceArray), 'Time slice greater than number of time slices in _GetMeritOrder');
        gl.CurrentTimeSliceID := TimeSliceArray[ts].ID;
        result := Trunc(GetResult(StaticModuleData[ModuleIndex].ProcessData[ProcessIndex].BranchID, ProcessMeritOrderID, RegionID, ScenarioID, YearID));
      end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Dispatches the processes whose production is given by historical data.
  // -----------------------------------------------------------------------------------------------
  function _HistoricalDispatch(ScalingFactor: double): double;

  var
    i: integer;
    TotDispSoFarGJ, HDSlicekW, TotCapGJ: double;
    UsedMethod, AnyVis2: boolean;
    ErrMess: string;

  begin
    with StaticModuleData[ModuleIndex] do
      begin
        TotDispSoFarGJ := 0;
        RemainSliceReqGJ := SliceReqGJ;
        RemainSliceReqkW := (RemainSliceReqGJ / GJperkWhr) / CalcTimeSliceArray[ts].Hours;
        UsedMethod := false;
        for i := 0 to NumProcesses - 1 do
          DispatchData[i].SliceDispGJ := 0;
        TotCapGJ := 0;
        AnyVis2 := false;
        for i := 0 to NumProcesses - 1 do
          begin
            ProcessID := ProcessData[i].BranchID;
            if FastIsBranchVisible(ProcessID, RegionID) then
              begin
                if (DynamicModuleData.IsOptimized and (YearID < gl.FirstScenarioYear)) or ((not DynamicModuleData.IsOptimized) and (YearID < DynamicProcessData[i].FirstSimYear)) and (not DispatchData[i].IsStorage) then
                  begin
                    AnyVis2 := true;
                    UsedMethod := true;
                    wantdispatchGJ := DynamicProcessData[i].BYOutput * LoadShapeFraction[ts] * ScalingFactor;
                    availcapkW := DynamicProcessData[i].TotalCapacityKW * DispatchData[i].MaxAvailability[ts];
                    // total kW all slices
                    availCapGJ := (availcapkW * CalcTimeSliceArray[ts].Hours) * GJperkWhr; // total for cur slice
                    TotCapGJ := TotCapGJ + availCapGJ;
                    totalavailcapGJ := availcapkW * GJperkWhr * HoursInYear; // total for all slices
                    DispatchData[i].TrackAvailCapGJ := DispatchData[i].TrackAvailCapGJ + availCapGJ;

                    DispatchData[i].SliceDispGJ := wantdispatchGJ;
                    if Length(TimeSliceArray) = 1 then
                      begin
                        if totalavailcapGJ - DispatchData[i].DispSoFarGJ < DispatchData[i].SliceDispGJ then
                          DispatchData[i].SliceDispGJ := totalavailcapGJ - DispatchData[i].DispSoFarGJ;
                        // if what you want > what's left
                        if DispatchData[i].SliceDispGJ < 0 then
                          DispatchData[i].SliceDispGJ := 0;
                      end;
                    DispatchData[i].DispSoFarGJ := DispatchData[i].DispSoFarGJ + DispatchData[i].SliceDispGJ;
                    TotDispSoFarGJ := TotDispSoFarGJ + DispatchData[i].SliceDispGJ;
                    HDSlicekW := ((DispatchData[i].SliceDispGJ / GJperkWhr) / CalcTimeSliceArray[ts].Hours);
                    dispkW := dispkW + HDSlicekW;
                    // _TestMinUtilization(i, ProcessID, ts, HDSlicekW);
                    RemainSliceReqGJ := RemainSliceReqGJ - DispatchData[i].SliceDispGJ;
                    if (DispatchData[i].SliceDispGJ > supertinynum) and SameValue(DynamicProcessData[i].TotalCapacityKW, 0) then
                      RaiseLPError(ProcessID, RegionID, ScenarioID, YearID, ProcessHistoricalProductionID, 0, Format(_('Output in timeslice %d is non-zero (%s GJ) but zero capacity is available.'), [ts, FloattoStrF(DispatchData[i].SliceDispGJ, ffGeneral, 15, 3)]), '');
                    if RemainSliceReqGJ < -tinynum then
                      RemainSliceReqGJ := 0;
                  end;
              end;
          end;
        if SliceReqGJ <> 0 then
          result := TotDispSoFarGJ / SliceReqGJ
        else
          result := 1;
        if AnyVis2 and UsedMethod and (TotDispSoFarGJ = 0) and (TotCapGJ > 0) and (not AlreadyWarnProd) then
          begin
            if gl.NumRegions > 1 then
              ErrMess := Format(_('Module "%s" uses historical dispatch in region "%s", scenario "%s", and year %d, but no values are set for "Historical Production".'), [GetBranchName(ModuleID), GetRegion(RegionID).Name, GetScenario(ReportScID(ScenarioID, YearID)).Name, YearID])
            else
              ErrMess := Format(_('Module "%s" uses historical dispatch in scenario "%s" and year %d, but no values are set for "Historical Production".'), [GetBranchName(ModuleID), GetScenario(ReportScID(ScenarioID, YearID)).Name, YearID]);
            AddDiagNosticMessage(ProcessData[0].BranchID, -1, RegionID, ReportScID(ScenarioID, YearID), YearID, cmtWarning, ErrMess);
            AlreadyWarnProd := true;
            if CalcConfirm(ErrMess + crlf + crlf + AbandonCalcMsg, 'WarnZeroHistoricalDispatch', false) then
              RaiseLPError(ProcessData[0].BranchID, RegionID, ReportScID(ScenarioID, YearID), YearID, ProcessHistoricalProductionID, 0, ErrMess, '', true, true, false, 0, 0, '', false);
          end;
      end;
  end;

begin
  ModuleIndex := GetBranch(ModuleID).ModuleIndex;
  with StaticModuleData[ModuleIndex] do
    begin
      for i := 0 to NumProcesses - 1 do
        begin
          DynamicProcessData[i].OutputShare := 0;
          DynamicProcessData[i].AmountDispatchedGJ := 0;
        end;
      SetLength(DispatchData, 0);
      SetLength(SortArray, 0);
      SetLength(DispatchData, NumProcesses);
      SetLength(SortArray, NumProcesses);
      for i := 0 to NumProcesses - 1 do
        with DispatchData[i] do
          if FastIsBranchVisible(ProcessData[i].BranchID, RegionID) then
            begin
              DispatchData[i].IsVisible := true;
              SetLength(MaxAvailability, Length(TimeSliceArray));
              SetLength(MinUtilization, Length(TimeSliceArray));
              SetLength(MeritOrder, Length(TimeSliceArray));
              if StaticModuleData[ModuleIndex].LCapacityData then
                begin
                  ConstMaxAvail := GetConstValfromExpression(ProcessData[i].BranchID, ProcessMaxAvailabilityID, RegionID, ScenarioID, IsConstMaxAvail) / 100;
                  ConstMinUtil := GetConstValfromExpression(ProcessData[i].BranchID, ProcessMinUtilizationID, RegionID, ScenarioID, IsConstMinUtil) / 100;
                  ConstMerit := GetConstValfromExpression(ProcessData[i].BranchID, ProcessMeritOrderID, RegionID, ScenarioID, IsConstMerit);
                end;
              TrackAvailCapGJ := 0;
              DispSoFarGJ := 0;

              DispatchData[i].IsStorage := GetBranch(ProcessData[i].BranchID).IsStorageProcess;
              for ts := 0 to High(TimeSliceArray) do
                begin
                  MaxAvailability[ts] := _GetMaxAvailability(i, ts, IsConstMaxAvail, ConstMaxAvail);
                  MinUtilization[ts] := _GetMinUtilization(i, ts, IsConstMinUtil, ConstMinUtil);
                  MeritOrder[ts] := _GetMeritOrder(i, ts, IsConstMerit, ConstMerit);
                end;
            end
          else
            DispatchData[i].IsVisible := false;
      SY := IIF(IsCA(ScenarioID), gl.BaseYear, gl.FirstScenarioYear);
      peakkW := 0;
      // Decide this on ALL the module's output fuels, not just the first.
      //
      // Taking this arm writes NO time-sliced results for the module at all --
      // TRNPowerGenerationID, TRNEnergyGenerationID and both curtailment ones.
      // Deciding it on the first output fuel alone (the old comment here asked
      // "should that be all?") threw away every time-sliced result for a module
      // whose first output happens to be unshaped but whose second is shaped,
      // including for the fuel NEMO really did slice. NEMO slices exactly the
      // fuels that have a load shape -- NemoFuelArray[].TimeSliced :=
      // FuelArray[].HasLoadShape -- so the question to ask is whether ANY output
      // is shaped.
      //
      // Note also that GetFirstOutputFuelID answers -1 when the module has no
      // output branch, and GetFuel answers an unknown id with a record whose
      // HasLoadShape is NEVER ASSIGNED. So that case used to decide whether to
      // write time-sliced results on an uninitialised boolean. Ask about real
      // fuels only, and when there are none keep the time-sliced path: writing
      // results nobody reads is harmless, dropping them silently is not.
      // CGH 2026-08-30
      AnyOutputShaped := (NumOutputs = 0);
      for f := 0 to NumOutputs - 1 do
        begin
          FuelRec := GetFuel(OutputData[f].FuelID);
          if (FuelRec.ID <> -1) and FuelRec.HasLoadShape then
            begin
              AnyOutputShaped := true;
              Break;
            end;
        end;
      if DynamicModuleData.IsOptimized and (not AnyOutputShaped) then
        begin
          // No output of this module is time sliced, so NEMO did not slice any of
          // them either: read its annual dispatch back instead.
          if (LPLoop <> 0) then
            for i := 0 to High(DynamicProcessData) do
              begin
                ProcessID := ProcessData[i].BranchID;
                for f := 0 to NumOutputs - 1 do
                  begin
                    FuelID := OutputData[f].FuelID;
                    DynamicProcessData[i].AmountDispatchedGJ := DynamicProcessData[i].AmountDispatchedGJ + ReadResult(ProcessID, RegionID, ScenarioID, YearID, TRNOptimizedDispatchAnnualGJID, FuelID, -1);
                  end;
              end;
        end
      else
        begin
          for ts := 0 to High(CalcTimeSliceArray) do
            begin
              TimeSliceID := CalcTimeSliceArray[ts].ID;
              dispkW := 0;
              SliceReqGJ := DynamicModuleData.TotalEnergyRequirementGJ * LoadShapeFraction[ts]; // in GJ

              { Pass one: dispatch processes using historical production values }
              { Just dispatch the amount specified in the histrorical production tab }
              { unless this causes plant to exceed its mcf in any period in whch case }
              { dispatch up to its MCF }
              ScaleFac := _HistoricalDispatch(1);

              { Pass 2: dispatch processes that are a fixed % of requirements }
              { Just Dispatch the % amount unless this causes process to exceed is MCF in which case throttle back to its MCF }
              if not DynamicModuleData.IsOptimized then
                begin
                  TotShare := 0;
                  DoCheck := false;
                  AnyVis := false;
                  AllPctDispatch := true;
                  for i := 0 to High(DynamicProcessData) do
                    begin
                      ProcessID := ProcessData[i].BranchID;
                      if (DynamicProcessData[i].DispRuleID in [NDRPercentShare]) and (YearID >= DynamicProcessData[i].FirstSimYear) and DispatchData[i].IsVisible and (not GetBranch(ProcessID).IsStorageProcess) then
                        begin
                          AnyVis := true;
                          if DynamicProcessData[i].DispRuleID = NDRPercentShare then
                            DoCheck := true;
                          pshare := GetResult(ProcessData[i].BranchID, ProcessShareID, RegionID, ScenarioID, YearID) / 100;
                          TotShare := TotShare + pshare;
                          wantdispatchGJ := SliceReqGJ * pshare;
                          if LCapacityData then
                            begin
                              availcapkW := DynamicProcessData[i].TotalCapacityKW * DispatchData[i].MaxAvailability[ts];
                              availCapGJ := (availcapkW * CalcTimeSliceArray[ts].Hours) * GJperkWhr;
                            end
                          else
                            begin
                              availCapGJ := wantdispatchGJ;
                            end;
                          DispatchData[i].TrackAvailCapGJ := DispatchData[i].TrackAvailCapGJ + availCapGJ;
                          if wantdispatchGJ <= availCapGJ then
                            begin
                              DispatchData[i].SliceDispGJ := wantdispatchGJ;
                              RemainSliceReqGJ := RemainSliceReqGJ - wantdispatchGJ;
                              SliceKW := ((wantdispatchGJ / GJperkWhr) / CalcTimeSliceArray[ts].Hours);
                              dispkW := dispkW + SliceKW;
                            end
                          else
                            begin
                              DispatchData[i].SliceDispGJ := availCapGJ;
                              RemainSliceReqGJ := RemainSliceReqGJ - availCapGJ;
                              SliceKW := ((availCapGJ / GJperkWhr) / CalcTimeSliceArray[ts].Hours);
                              dispkW := dispkW + SliceKW;
                            end;
                          // _TestMinUtilization(i, ProcessID, ts, SliceKW);
                          if RemainSliceReqGJ < -0.1 then
                            RemainSliceReqGJ := 0;
                        end
                      else
                        AllPctDispatch := false;
                    end;
                  if AnyVis then
                    begin
                      if DoCheck and (TotShare = 0) and (SliceReqGJ <> 0) and (not AlreadyWarnZero) and (AllPctDispatch) then
                        begin
                          ErrMsg := Format(_('All processes in module "%s" use dispatch rule "%s" in %d, but no values are set in the "Process Share" variable.'), [GetBranchName(ModuleID), GetDispatchRuleStr(NDRPercentShare), YearID]);
                          AddDiagNosticMessage(ProcessData[0].BranchID, ProcessShareID, RegionID, ScenarioID, YearID, cmtWarning, ErrMsg);
                          if CalcConfirm(ErrMsg + crlf + crlf + AbandonCalcMsg, 'WarnZeroProcessShare', false) then
                            RaiseLPError(ProcessData[0].BranchID, RegionID, ScenarioID, YearID, ProcessShareID, 0, ErrMsg, '', false, true, false, 0, 0, '', false, true);
                          AlreadyWarnZero := true;
                        end;
                      // Reported as every other set of shares is: an error, or with "do not check that share
                      // values sum to 100%" ticked a warning. It used to ask whether to carry on, and with
                      // the box ticked it said nothing at all. CGH 2026-10-01
                      if DoCheck and AllPctDispatch and (not ShareSumOK(TotShare)) and (SliceReqGJ <> 0) and (not AlreadyWarn100) and IsShareCheckYear(YearID) then
                        begin
                          AlreadyWarn100 := true;
                          ErrMsg := Format(_('All processes in module "%s" use dispatch rule "%s" in %d but shares sum to %s%%.'), [GetBranchName(ModuleID), GetDispatchRuleStr(NDRPercentShare), YearID, FloattoStrF(100 * TotShare, fffixed, 15, 2)]);
                          ReportShareSum(ProcessData[0].BranchID, ProcessShareID, RegionID, ScenarioID, YearID, ErrMsg);
                        end;
                    end;

                  { Pass 3: dispatch plants running to full capacity - even if it means more than requirements }
                  for i := 0 to NumProcesses - 1 do
                    if (DynamicProcessData[i].DispRuleID = NDRFullCapacity) and DispatchData[i].IsVisible and (not DispatchData[i].IsStorage) and (YearID >= DynamicProcessData[i].FirstSimYear) then
                      begin
                        ProcessID := ProcessData[i].BranchID;
                        availcapkW := DynamicProcessData[i].TotalCapacityKW * DispatchData[i].MaxAvailability[ts];
                        availCapGJ := (availcapkW * CalcTimeSliceArray[ts].Hours) * GJperkWhr;
                        DispatchData[i].TrackAvailCapGJ := DispatchData[i].TrackAvailCapGJ + availCapGJ;
                        DispatchData[i].SliceDispGJ := availCapGJ;
                        SliceKW := ((availCapGJ / GJperkWhr) / CalcTimeSliceArray[ts].Hours);
                        // _TestMinUtilization(i, ProcessID, ts, SliceKW);
                        dispkW := dispkW + SliceKW;
                        RemainSliceReqGJ := RemainSliceReqGJ - availCapGJ;
                        if RemainSliceReqGJ < -0.1 then
                          begin
                            if not AlreadyWarnMoreEnergy then
                              begin
                                AddDiagNosticMessage(ProcessID, -1, RegionID, ScenarioID, YearID, cmtWarning, Format(_('Module produced more energy (%.1f GJ) than required (full capacity dispatch).'), [-RemainSliceReqGJ]));
                                AlreadyWarnMoreEnergy := true;
                              end;
                            RemainSliceReqGJ := 0;
                          end;
                      end;

                  { Pass 4: dispatch plants in proportion to available capacity }
                  if (RemainSliceReqGJ > 0) then
                    begin
                      totalavailcapGJ := 0;
                      for i := 0 to NumProcesses - 1 do
                        begin
                          if (DynamicProcessData[i].DispRuleID = NDRPropCapacity) and (YearID >= DynamicProcessData[i].FirstSimYear) and DispatchData[i].IsVisible and (not DispatchData[i].IsStorage) then
                            begin
                              availcapkW := DynamicProcessData[i].TotalCapacityKW * DispatchData[i].MaxAvailability[ts];
                              availCapGJ := (availcapkW * CalcTimeSliceArray[ts].Hours) * GJperkWhr;
                              DispatchData[i].TrackAvailCapGJ := DispatchData[i].TrackAvailCapGJ + availCapGJ;
                              totalavailcapGJ := totalavailcapGJ + availCapGJ;
                            end;
                        end;

                      if totalavailcapGJ > RemainSliceReqGJ then
                        scfac := RemainSliceReqGJ / totalavailcapGJ
                      else
                        scfac := 1;
                      for i := 0 to NumProcesses - 1 do
                        if (DynamicProcessData[i].DispRuleID = NDRPropCapacity) and (YearID >= DynamicProcessData[i].FirstSimYear) and DispatchData[i].IsVisible and (not DispatchData[i].IsStorage) then
                          begin
                            ProcessID := ProcessData[i].BranchID;
                            availcapkW := DynamicProcessData[i].TotalCapacityKW * DispatchData[i].MaxAvailability[ts];
                            availCapGJ := (availcapkW * CalcTimeSliceArray[ts].Hours) * GJperkWhr;
                            DispatchData[i].TrackAvailCapGJ := DispatchData[i].TrackAvailCapGJ + availCapGJ;
                            wantdispatchGJ := availCapGJ * scfac;
                            DispatchData[i].SliceDispGJ := wantdispatchGJ;
                            SliceKW := ((wantdispatchGJ / GJperkWhr) / CalcTimeSliceArray[ts].Hours);
                            // _TestMinUtilization(i, ProcessID, ts, SliceKW);
                            dispkW := dispkW + SliceKW;
                            RemainSliceReqGJ := RemainSliceReqGJ - wantdispatchGJ;
                            if RemainSliceReqGJ < -0.1 then
                              begin
                                if not AlreadyWarnMoreEnergy then
                                  begin
                                    AddDiagNosticMessage(ProcessData[i].BranchID, -1, RegionID, ScenarioID, YearID, cmtWarning, Format(_('Module "%s" produced more energy (%.1f GJ) than required (proportional dispatch).'), [StaticModuleData[ModuleIndex].Name, -RemainSliceReqGJ]));
                                    AlreadyWarnMoreEnergy := true;
                                  end;
                                RemainSliceReqGJ := 0;
                              end;
                          end;
                    end;
                end;
              if DynamicModuleData.IsOptimized then
                begin { Pass 5a: dispatch based on optimization results }
                  for i := 0 to NumProcesses - 1 do
                    if DispatchData[i].IsVisible then
                      begin
                        ProcessID := ProcessData[i].BranchID;
                        wantdispatchGJ := 0;
                        if LPLoop <> 0 then
                          begin
                            if Length(TimeSliceArray) = 1 then
                              begin
                                if StaticModuleData[ModuleIndex].IsSimple then
                                  begin
                                    FuelID := StaticModuleData[ModuleIndex].ProcessData[i].SimpleOutputFuelID;
                                    wantdispatchGJ := wantdispatchGJ + ReadResult(ProcessID, RegionID, ScenarioID, YearID, TRNOptimizedDispatchAnnualGJID, FuelID, -1);
                                  end
                                else
                                  begin
                                    for f := 0 to NumOutputs - 1 do
                                      begin
                                        FuelID := OutputData[f].FuelID;
                                        wantdispatchGJ := wantdispatchGJ + ReadResult(ProcessID, RegionID, ScenarioID, YearID, TRNOptimizedDispatchAnnualGJID, FuelID, -1);
                                      end;
                                  end;
                              end
                            else
                              begin
                                if StaticModuleData[ModuleIndex].IsSimple then
                                  begin
                                    FuelID := StaticModuleData[ModuleIndex].ProcessData[i].SimpleOutputFuelID;
                                    wantdispatchGJ := ReadResult(ProcessID, RegionID, ScenarioID, YearID, TRNOptimizedDispatchTimeGJID, FuelID, TimeSliceID);
                                  end
                                else
                                  begin
                                    for f := 0 to NumOutputs - 1 do
                                      begin
                                        FuelID := OutputData[f].FuelID;
                                        wantdispatchGJ := wantdispatchGJ + (ReadResult(ProcessID, RegionID, ScenarioID, YearID, TRNOptimizedDispatchTimeGJID, FuelID, TimeSliceID) - ReadResult(ProcessID, RegionID, ScenarioID, YearID, TRNOptimizedStorageTimeGJID, FuelID, TimeSliceID));
                                      end;
                                  end;
                              end;
                          end;
                        availCapGJ := wantdispatchGJ;
                        DispatchData[i].TrackAvailCapGJ := DispatchData[i].TrackAvailCapGJ + availCapGJ;
                        DispatchData[i].SliceDispGJ := wantdispatchGJ;
                        RemainSliceReqGJ := RemainSliceReqGJ - wantdispatchGJ;
                      end;
                end
              else if (RemainSliceReqGJ > 0) then
                begin { Pass 5b: dispatch plants by merit order or running cost }
                  { Get either merit order (for this dispatch period or running cost values }
                  DoIt := false;
                  for i := 0 to NumProcesses - 1 do
                    if (DynamicProcessData[i].DispRuleID in [NDRMeritOrder, NDRRunningCost]) and (YearID >= DynamicProcessData[i].FirstSimYear) and DispatchData[i].IsVisible and (not DispatchData[i].IsStorage) then
                      begin
                        if (DynamicProcessData[i].DispRuleID in [NDRRunningCost]) and ((not gl.ShowCosts) or (not StaticModuleData[ModuleIndex].LCostData)) then
                          RaiseLPError(ProcessData[i].BranchID, RegionID, ScenarioID, YearID, ProcessDispatchRuleID, 0, Format(_('%s function requires that module contains capacity, cost and load data.'), [NDRRunningCostStr]), _('Costs must also be enabled in the the Settings screen.'),
                            false, false, false, spScnBasicParams, 0);
                        DoIt := true;
                        // need to convert cost to per unit output basis
                        DynamicProcessData[i].RunningCost := DynamicProcessData[i].VariableOMCost + ((DynamicProcessData[i].UnitFeedFuelCost + DynamicProcessData[i].UnitAuxFuelCost) / DynamicProcessData[i].AvgEfficiency);
                        // in $/GJ out  XXX
                        SortArray[i].Index := i;
                        if (DynamicProcessData[i].DispRuleID = NDRMeritOrder) then
                          SortArray[i].Value := DispatchData[i].MeritOrder[ts]
                        else
                          SortArray[i].Value := DynamicProcessData[i].RunningCost;
                      end;
                  if DoIt then
                    begin
                      { Bubblesort to put processes in ascending dispatch order }
                      Bubblesort(SortArray, 0, StaticModuleData[ModuleIndex].NumProcesses - 1);
                      LastValue := SortArray[0].Value;
                      { find unique dispatch groups and assign processes to each group; }
                      NumberofDispatchGroups := 1;
                      DynamicProcessData[SortArray[0].Index].DispatchGroup := NumberofDispatchGroups - 1;
                      for i := 1 to High(SortArray) do
                        begin
                          if abs(SortArray[i].Value - LastValue) > smallnumber / 100 then
                            begin
                              Inc(NumberofDispatchGroups);
                              LastValue := SortArray[i].Value;
                            end;
                          DynamicProcessData[SortArray[i].Index].DispatchGroup := NumberofDispatchGroups - 1;
                        end;
                      SetLength(DispatchGroupCapacityGJ, NumberofDispatchGroups);
                      { get available capacity of each dispatch group }
                      for grp := 0 to NumberofDispatchGroups - 1 do
                        begin
                          DispatchGroupCapacityGJ[grp] := 0;
                          for i := 0 to NumProcesses - 1 do
                            if (DynamicProcessData[i].DispRuleID in [NDRMeritOrder, NDRRunningCost]) and (YearID >= DynamicProcessData[i].FirstSimYear) and (DynamicProcessData[i].DispatchGroup = grp) and DispatchData[i].IsVisible and (not DispatchData[i].IsStorage) then
                              begin
                                availcapkW := DynamicProcessData[i].TotalCapacityKW * DispatchData[i].MaxAvailability[ts];
                                availCapGJ := availcapkW * CalcTimeSliceArray[ts].Hours * GJperkWhr; // GJ
                                DispatchData[i].TrackAvailCapGJ := DispatchData[i].TrackAvailCapGJ + availCapGJ;
                                DispatchGroupCapacityGJ[grp] := DispatchGroupCapacityGJ[grp] + availCapGJ;
                              end;
                        end;
                      { find fraction of each group dispatched }
                      for grp := 0 to High(DispatchGroupCapacityGJ) do
                        begin
                          if DispatchGroupCapacityGJ[grp] <= RemainSliceReqGJ then
                            FractionDispatched := 1
                          else if DispatchGroupCapacityGJ[grp] <> 0 then
                            FractionDispatched := RemainSliceReqGJ / DispatchGroupCapacityGJ[grp]
                          else
                            FractionDispatched := 0;
                          { dispatch each process in the group (availCapGJ * fractiondispatched) }
                          if FractionDispatched > 0 then
                            for i := 0 to NumProcesses - 1 do
                              if (DynamicProcessData[i].DispRuleID in [NDRMeritOrder, NDRRunningCost]) and (YearID >= DynamicProcessData[i].FirstSimYear) and (DynamicProcessData[i].DispatchGroup = grp) and DispatchData[i].IsVisible and (not DispatchData[i].IsStorage) then
                                begin
                                  ProcessID := ProcessData[i].BranchID;
                                  availcapkW := DynamicProcessData[i].TotalCapacityKW * DispatchData[i].MaxAvailability[ts];
                                  availCapGJ := availcapkW * CalcTimeSliceArray[ts].Hours * GJperkWhr;
                                  wantdispatchGJ := availCapGJ * FractionDispatched;
                                  DispatchData[i].SliceDispGJ := wantdispatchGJ;
                                  SliceKW := ((wantdispatchGJ / GJperkWhr) / CalcTimeSliceArray[ts].Hours);
                                  // _TestMinUtilization(i, ProcessID, ts, SliceKW);
                                  dispkW := dispkW + SliceKW;
                                  RemainSliceReqGJ := RemainSliceReqGJ - wantdispatchGJ;
                                  if RemainSliceReqGJ < -0.1 then
                                    begin
                                      if not AlreadyWarnMoreEnergy then
                                        begin
                                          AddDiagNosticMessage(StaticModuleData[ModuleIndex].ProcessData[i].BranchID, -1, RegionID, ScenarioID, YearID, cmtWarning, Format(_('Module produced more energy (%.1f GJ) than required (merit dispatch).'), [-RemainSliceReqGJ]));
                                          AlreadyWarnMoreEnergy := true;
                                        end;
                                      RemainSliceReqGJ := 0;
                                    end;
                                end;
                        end;
                    end;
                end;
              { Save results showing the power dispatched }
              // see if the peak for this time slice is the biggest one
              // save the amounts dispatched
              SliceKW := 0;
              for i := 0 to NumProcesses - 1 do
                if DispatchData[i].IsVisible then
                  begin
                    ProcID := ProcessData[i].BranchID;
                    DynamicProcessData[i].AmountDispatchedGJ := DynamicProcessData[i].AmountDispatchedGJ + DispatchData[i].SliceDispGJ;
                    dispkW := DispatchData[i].SliceDispGJ / (CalcTimeSliceArray[ts].Hours * GJperkWhr);
                    CurtailedkW := 0;
                    CurtailedGJ := 0;
                    if (not DynamicProcessData[i].IsDispatchable) and (not DynamicProcessData[i].IsStorageProcess) then
                      begin
                        mcfkW := DynamicProcessData[i].TotalCapacityKW * DispatchData[i].MaxAvailability[ts];
                        if (mcfkW - dispkW) > tinynum then
                          begin
                            mcfGJ := mcfkW * CalcTimeSliceArray[ts].Hours * GJperkWhr;
                            CurtailedkW := mcfkW - dispkW;
                            CurtailedGJ := mcfGJ - DispatchData[i].SliceDispGJ;
                          end;
                      end;
                    SliceKW := SliceKW + dispkW;
                    if Length(TimeSliceArray) > 1 then
                      begin
                        WriteResult(ProcID, RegionID, ScenarioID, YearID, TRNPowerGenerationID, CalcTimeSliceArray[ts].ID, -1, dispkW);
                        WriteResult(ProcID, RegionID, ScenarioID, YearID, TRNEnergyGenerationID, CalcTimeSliceArray[ts].ID, -1, DispatchData[i].SliceDispGJ);
                        WriteResult(ProcID, RegionID, ScenarioID, YearID, CurtailedPowerGenerationID, CalcTimeSliceArray[ts].ID, -1, CurtailedkW);
                        WriteResult(ProcID, RegionID, ScenarioID, YearID, CurtailedEnergyGenerationID, CalcTimeSliceArray[ts].ID, -1, CurtailedGJ);
                      end;
                  end;
              if SliceKW > peakkW then
                peakkW := SliceKW;
            end; // timeslice loop
        end;
      { write results for peak power for this module }
      { check the amount dspatched did not violate the mcfs of each process }
      if not DynamicModuleData.IsOptimized then
        begin
          for i := 0 to NumProcesses - 1 do
            if (not AlreadyWarnExceededAvail) and DispatchData[i].IsVisible and (DynamicProcessData[i].AmountDispatchedGJ > (DispatchData[i].TrackAvailCapGJ) + smallnumber) then
              begin
                AddDiagNosticMessage(ProcessData[i].BranchID, -1, RegionID, ScenarioID, YearID, cmtWarning, Format(_('Dispatch (%.1f GJ) exceeded plants rated availability (%.1f GJ).'), [DynamicProcessData[i].AmountDispatchedGJ, DispatchData[i].TrackAvailCapGJ]));
                AlreadyWarnExceededAvail := false;
              end;
        end;
      { write results for acf }
      if LCapacityData or DynamicModuleData.IsOptimized then
        for i := 0 to NumProcesses - 1 do
          if DispatchData[i].IsVisible then
            begin
              capkW := DynamicProcessData[i].TotalCapacityKW;
              capGJ := (capkW * 8760) * GJperkWhr;
              // max it could produce in all hours
              if capGJ = 0 then
                DynamicProcessData[i].ActualCapacityFactor := 0
              else
                DynamicProcessData[i].ActualCapacityFactor := DynamicProcessData[i].AmountDispatchedGJ / capGJ;
              WriteResult(ProcessData[i].BranchID, RegionID, ScenarioID, YearID, TRNActualCapFacID, -1, -1, DynamicProcessData[i].ActualCapacityFactor * 100);
              // Maximum Availability was listed as a result but never written, so it read zero everywhere:
              // the year's average of the availability the plant was dispatched under, each time slice
              // weighted by its hours. CGH 2026-12-18
              if Length(DispatchData[i].MaxAvailability) > 0 then
                begin
                  mcfGJ := 0;
                  mcfkW := 0;
                  // the slices the dispatch ran over: fewer than the area's own when it is dispatched by year
                  for ts := 0 to Min(High(DispatchData[i].MaxAvailability), High(CalcTimeSliceArray)) do
                    begin
                      mcfGJ := mcfGJ + DispatchData[i].MaxAvailability[ts] * CalcTimeSliceArray[ts].Hours;
                      mcfkW := mcfkW + CalcTimeSliceArray[ts].Hours;
                    end;
                  if mcfkW > 0 then
                    WriteResult(ProcessData[i].BranchID, RegionID, ScenarioID, YearID, TRNAvgMaxCapFacID, -1, -1, 100 * mcfGJ / mcfkW);
                end;
            end;
      SetLength(DispatchData, 0);
      SetLength(SortArray, 0);
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Where a module is set to have its planning reserve margin calculated, works out and saves the
//  margin needed for its available capacity to meet the load in every time slice.
// -------------------------------------------------------------------------------------------------
procedure CalcRequiredReserveMargin(const ModuleID, OptModuleID, RegionID, ScenarioID, YearID: integer);

var
  ModuleIndex, i, ts, ProcessID, FirstOutputFuelID: integer;
  PlResvMargin, RequiredMarg, MaxRequiredMarg, MCF, rated, actual, Cap, totalrated, totalactual: double;

begin
  ModuleIndex := GetBranch(ModuleID).ModuleIndex;
  if StaticModuleData[ModuleIndex].LCapacityData then
    begin
      if (not DynamicModuleData.IsOptimized) and (StaticGetExpressionB(ModuleID, EndogReserveMarginID)) then
        begin
          MaxRequiredMarg := 0;
          for ts := 0 to High(TimeSliceArray) do
            begin
              totalrated := 0;
              totalactual := 0;
              for i := 0 to StaticModuleData[ModuleIndex].NumProcesses - 1 do
                begin
                  ProcessID := StaticModuleData[ModuleIndex].ProcessData[i].BranchID;
                  if FastIsBranchVisible(ProcessID, RegionID) then
                    begin
                      with DynamicProcessData[i] do
                        begin
                          Cap := DynamicProcessData[i].UnplannedCapacityAddedPreviouslyKW + DynamicProcessData[i].PlannedCapacityKW;
                          if not StaticModuleData[ModuleIndex].LCapacityData then
                            MCF := 1
                          else
                            begin
                              gl.CurrentTimeSliceID := TimeSliceArray[ts].ID;
                              MCF := GetResult(ProcessID, ProcessMaxAvailabilityID, RegionID, ScenarioID, YearID) / 100;
                            end;
                          rated := Cap;
                          actual := Cap * MCF;
                          totalrated := totalrated + rated;
                          totalactual := totalactual + actual;
                        end;
                    end;
                end;
              if totalactual <> 0 then
                RequiredMarg := (100 * (totalrated - totalactual) / totalactual) // round up
              else
                RequiredMarg := 30; // arbitrary - no capacity actually exists so not possible to guess how much needed.
              if RequiredMarg > MaxRequiredMarg then
                MaxRequiredMarg := RequiredMarg;
            end;
          PlResvMargin := MaxRequiredMarg / 100;
        end
      else
        begin
          FirstOutputFuelID := GetFirstOutputFuelID(ModuleID);
          PlResvMargin := GetResult(ModuleID, LShpPlanningReserveMarginID, RegionID, ScenarioID, YearID) / 100;
        end;
      WriteResult(ModuleID, RegionID, ScenarioID, YearID, TRNRequiredReserveMarginID, -1, -1, PlResvMargin * 100);
      if PlResvMargin <= DynamicModuleData.ReserveMarginBeforeUnplannedBuild then
        DynamicModuleData.RequiredNewUnplannedCapacitykW := 0
      else
        DynamicModuleData.RequiredNewUnplannedCapacitykW := (PlResvMargin - DynamicModuleData.ReserveMarginBeforeUnplannedBuild) * DynamicModuleData.PeakSystemPowerRequirementkW;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Calculates one Transformation module for a region, scenario and year, calling in turn the steps
//  that read its data, work out its requirements, add capacity, dispatch its processes and
//  calculate its outputs, inputs, emissions and costs.
// -------------------------------------------------------------------------------------------------
procedure CalculateModule(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration, LPLoop: integer; IsOpCalc: boolean);

var
  ModuleIndex, ScenarioIndex: integer;
  ModuleCost, DomFrac: double;
  ExtraText: string;

begin

  begin
    ModuleIndex := GetBranch(ModuleID).ModuleIndex;
    if gl.TRNIteration > 0 then
      ExtraText := Format(_('Iteration: %d'), [gl.TRNIteration])
    else
      ExtraText := '';
    if StaticModuleData[ModuleIndex].LCostData and OKToSaveYearCosts(YearID) then
      begin
        ModuleCost := GetResult(ModuleID, ModuleCostID, RegionID, ScenarioID, YearID) * StaticModuleData[ModuleIndex].ModCostConvFactor;
        WriteResult(ModuleID, RegionID, ScenarioID, YearID, TRNModuleCostbalanceID, cbModule, -1, -ModuleCost);
        WriteResult(ModuleID, RegionID, ScenarioID, YearID, CostOfProdnID, cbModule, -1, ModuleCost);
        if OKtoSaveCosts(ModuleIndex) then
          begin
            if gl.ShowForEx then
              DomFrac := 1 - (GetResult(ModuleID, ModuleCostForExID, RegionID, ScenarioID, YearID) / 100)
            else
              DomFrac := 1;
            WriteResult(ModuleID, RegionID, ScenarioID, YearID, SocialCostID, TRNModuleCostDimID, CostDomesticID, ModuleCost * DomFrac);
            if gl.ShowForEx then
              WriteResult(ModuleID, RegionID, ScenarioID, YearID, SocialCostID, TRNModuleCostDimID, CostForeignID, ModuleCost * (1 - DomFrac));
          end;
      end;

    if StaticModuleData[ModuleIndex].IsSimple then // and ((OptModuleID <> -1) or (YearID < gl.FirstScenarioYear)) then
      begin
        ProfSubEnter('TRN: CalcSimpleModule');
        CalcSimpleModule(ModuleID, RegionID, ScenarioID, YearID, IsOpCalc);
        ProfSubLeave;
        ProfSubEnter('TRN: CalculateInputResults');
        CalculateInputResults(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration, IsOpCalc);
        ProfSubLeave;
        ProfSubEnter('TRN: CalculateProcessCostResults');
        CalculateProcessCostResults(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration);
        ProfSubLeave;
      end
    else
      begin
        ScenarioIndex := GetScenario(ScenarioID).Index;
        ProfSubEnter('TRN: PrepareOutputsData');
        PrepareOutputsData(ModuleID, OptModuleID, RegionID, ScenarioID, YearID);
        ProfSubLeave;
        ProfSubEnter('TRN: PrepareProcessData');
        PrepareProcessData(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, LPLoop, IsOpCalc);
        ProfSubLeave;
        ProfSubEnter('TRN: PreparePrevYearEndogCapacity');
        PreparePrevYearEndogCapacity(ModuleID, OptModuleID, RegionID, ScenarioID, YearID);
        ProfSubLeave;
        ProfSubEnter('TRN: CalculateTotalEnergyRequirements');
        CalculateTotalEnergyRequirements(ModuleID, OptModuleID, RegionID, ScenarioID, YearID);
        ProfSubLeave;
        ProfSubEnter('TRN: PrepareLoadCurve');
        PrepareLoadCurve(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, LPLoop, IsOpCalc);
        ProfSubLeave;
        ProfSubEnter('TRN: CalcRequiredReserveMargin');
        CalcRequiredReserveMargin(ModuleID, OptModuleID, RegionID, ScenarioID, YearID);
        ProfSubLeave;
        ProfSubEnter('TRN: CalculateUnplannedCapacity');
        CalculateUnplannedCapacity(ModuleID, OptModuleID, RegionID, ScenarioIndex, ScenarioID, YearID);
        ProfSubLeave;
        ProfSubEnter('TRN: DispatchProcesses');
        DispatchProcesses(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, LPLoop);
        ProfSubLeave;
        if IsOpCalc then // do again to get peak kw
          PrepareLoadCurve(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, LPLoop, IsOpCalc);
        ProfSubEnter('TRN: CalculateLoadFactor');
        CalculateLoadFactor(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, LPLoop);
        ProfSubLeave;
        ProfSubEnter('TRN: CalculateReserveMargin');
        CalculateReserveMargin(ModuleID, OptModuleID, RegionID, ScenarioIndex, ScenarioID, YearID);
        ProfSubLeave;
        ProfSubEnter('TRN: CalculateOutputResults');
        CalculateOutputResults(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration, LPLoop);
        ProfSubLeave;
        ProfSubEnter('TRN: CalculateInputResults');
        CalculateInputResults(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration, IsOpCalc);
        ProfSubLeave;
        ProfSubEnter('TRN: CalculateCoProductResults');
        CalculateCoProductResults(ModuleID, OptModuleID, RegionID, ScenarioID, YearID);
        ProfSubLeave;
        ProfSubEnter('TRN: WriteTimeSlicedInputs');
        WriteTimeSlicedInputs(ModuleID, RegionID, ScenarioID, YearID); // #356 (3), after all three parts of Inputs are written
        ProfSubLeave;
        ProfSubEnter('TRN: CalculateProcessCostResults');
        CalculateProcessCostResults(ModuleID, OptModuleID, RegionID, ScenarioID, YearID, Iteration);
        ProfSubLeave;
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Reads, for every module and region, the list of processes and sizes in which capacity is to be
//  added when more is needed, in the order entered.
// -------------------------------------------------------------------------------------------------
procedure PrepareModuleAdditions;

var
  fromScenarioID, fromRegionID, AddOrder, M, r, s, NP, NumAdd, ModuleID, P, ProcessID, ScenarioID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID: integer;
  ProcArray: TIntegerArray;
  SortArray: array of SortArrayType;
  RegRec: TRegionRecord;

begin
  SetLength(ModuleAdditions, 0);
  SetLength(ModuleAdditions, gl.NumModules, Length(UsedRegionArray), Length(ScenarioArray));
  for M := 0 to gl.NumModules - 1 do
    begin
      ModuleID := StaticModuleData[M].ModuleID;
      if (ModuleID > 0) then
        begin
          GetProcessOutputCategoryID(ModuleID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID);
          ProcArray := GetChildIDArray(ProcessCategoryID);
          NP := Length(ProcArray);
          SetLength(SortArray, 0);
          SetLength(SortArray, NP);
          for s := 0 to High(ScenarioArray) do
            for r := 0 to High(UsedRegionArray) do
              begin
                RegRec := GetRegion(UsedRegionArray[r]);
                if ScenarioArray[s].IncludeInResults or IsCA(ScenarioArray[s].ID) then // CA is calculated too (calculate-CA-once). CGH 2026-06-27
                  begin
                    ScenarioID := ScenarioArray[s].ID;
                    for P := 0 to NP - 1 do
                      begin
                        ProcessID := ProcArray[P];
                        SortArray[P].Index := P;
                        SortArray[P].Tag := ProcessID;
                        SortArray[P].Value := 999;
                        if FastIsBranchVisible(ProcessID, RegRec.ID) and SafeStrToBool(GetExpression(ProcessID, ProcessAllowUnplannedID, RegRec.ID, ScenarioID, fromScenarioID, fromRegionID)) then
                          begin
                            AddOrder := SafeStrtoInt(GetExpression(ProcessID, ProcessAdditionOrderID, RegRec.ID, ScenarioID, fromScenarioID, fromRegionID));
                            SortArray[P].Value := AddOrder;
                          end;
                      end;
                    Bubblesort(SortArray, 0, NP - 1, true);
                    NumAdd := 0;
                    SetLength(ModuleAdditions[M, r, s].AddList, NumAdd);
                    for P := 0 to NP - 1 do
                      if SortArray[P].Value <> 999 then
                        begin
                          Inc(NumAdd);
                          SetLength(ModuleAdditions[M, r, s].AddList, NumAdd);
                          ModuleAdditions[M, r, s].AddList[NumAdd - 1] := SortArray[P].Tag;
                        end;
                    ModuleAdditions[M, r, s].NextAdd := 0;
                  end;
              end;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Saves the costs of importing and the revenues from exporting the fuels that Transformation
//  produces, for one region and year.
// -------------------------------------------------------------------------------------------------
procedure WriteSecProdCosts(RegionID, ScenarioID, YearID: integer);

var
  TheCost: double;
  TheExpression: string;
  UX, f, fromRegionID, fromScenarioID: integer;

begin
  if OKtoSaveCosts(BeyondLastModIndex) and OKToSaveYearCosts(YearID) then
    for f := 0 to High(ResourceFuels) do
      begin
        with ResourceFuels[f] do
          begin
            UX := ResourceFuels[f].UsedIndex;
            TheExpression := trim(GetExpression(BranchID, RscSecProdCostID, RegionID, ScenarioID, fromScenarioID, fromRegionID));
            if (TheExpression <> '') and (TheExpression <> '0') then
              begin
                TheCost := GetResult(BranchID, RscSecProdCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RscSecProdCostID);
                WriteResult(BranchID, RegionID, ScenarioID, YearID, SocialCostID, RSCSecProdCostDimID, CostDomesticID, FuelResults[UX].FuelRequirementsGJ * TheCost);
              end;
            TheExpression := trim(GetExpression(BranchID, RscImportCostID, RegionID, ScenarioID, fromScenarioID, fromRegionID));
            if (TheExpression <> '') and (TheExpression <> '0') then
              begin
                TheCost := GetResult(BranchID, RscImportCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RscImportCostID);
                WriteResult(BranchID, RegionID, ScenarioID, YearID, SocialCostID, RSCImportCostDimID, CostForeignID, FuelResults[UX].ImportReqGJ * TheCost);
              end;
            TheExpression := trim(GetExpression(BranchID, RscExportCostID, RegionID, ScenarioID, fromScenarioID, fromRegionID));
            if (TheExpression <> '') and (TheExpression <> '0') then
              begin
                TheCost := -GetResult(BranchID, RscExportCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RscExportCostID);
                // Export revenue is foreign exchange EARNED, matching the import cost written just above.
                // The domestic/foreign split says which currency a flow settles in, not whether it is a cost
                // or a benefit, so the two sides of the trade account have to carry the same designation -
                // otherwise the foreign exchange line shows what the region spends on imports with none of
                // what its exports bring in. This was the only place booking exports as domestic; the
                // resource block already had it as foreign. CGH 2026-09-01
                WriteResult(BranchID, RegionID, ScenarioID, YearID, SocialCostID, RSCExportCostDimID, CostForeignID, FuelResults[UX].ExportReqGJ * TheCost);
              end;
          end;
      end;
end;

// -------------------------------------------------------------------------------------------------
//  Adds to each region's requirements its share of the fuels that other regions of the area need to
//  import, using the in-area export fractions.
// -------------------------------------------------------------------------------------------------
procedure PrepExports(RegionID, ScenarioID, YearID: integer);

// This adds in a fraction of any exports requirements calculated in previous iteration to calculated demands
// allocates total exports requirements using the RscInAreaExportFractionID variable

var
  rx, i, b, FuelID, BranchID, UsedFuelIndex, rr: integer;
  MaxExportCapSum, MaxExportCap, ExportFrac: double;
  RSCIDArray: TIntegerArray;
  TestIm, TestEx: double;
  RscBranch: TBranchdata;
  FuelRec: TFuelRecord;

begin

  begin
    RscBranch := GetBranch(ResourceBranchID);
    rx := GetRegion(RegionID).UsedIndex;
    Assert(Length(RscBranch.ChildID) = 2, 'Resources branch does not have two sub categories');
    for i := 0 to 1 do
      begin
        RSCIDArray := GetChildIDArray(RscBranch.ChildID[i]);
        for b := 0 to High(RSCIDArray) do
          begin
            BranchID := RSCIDArray[b];
            FuelID := GetFuel(CalcData.GetFuelIDFromBranchID(BranchID)).ID;
            Assert(FuelID <> -1, Format('Bad Fuel ID (%d) in PrepExports', [FuelID]));
            if FuelID <> -1 then
              begin
                FuelRec := GetFuel(FuelID);
                UsedFuelIndex := GetFuel(FuelID).UsedIndex;
                Assert(UsedFuelIndex <> -1, Format('Bad fuel index (%d) in PrepExports', [UsedFuelIndex]));
                if (UsedFuelIndex <> -1) then
                  begin
                    MaxExportCapSum := 0;
                    ExportFrac := 0;
                    // #21: the in-area export-fraction accounting is simulation-only; in energy-system optimization
                    // NEMO decides the trade (TradeRoute), so skip it there.
                    if (gl.NumCalcRegions > 1) and GetRegionalTradeAllowed(ScenarioID) and FuelRec.TradedInArea and (not GetAllTransformationOptimized(ScenarioID)) then
                      begin
                        TestEx := GetResult(BranchID, RscInAreaExportFractionID, RegionID, ScenarioID, YearID) / 100;
                        TestIm := GetResult(BranchID, RscInAreaImportFractionID, RegionID, ScenarioID, YearID) / 100;
                        if (not gl.AllowNonZeroImportExportFraction) and (TestIm <> 0) and (TestEx <> 0) then
                          RaiseLPError(BranchID, RegionID, ScenarioID, YearID, RscInAreaImportFractionID, 0, _('In-area import and export fractions cannot both be non-zero.'),
                            _('If a region exports a fuel within the area but has insufficient production, then imports must come from outside the area.') + crlf + _('Go to the Settings: Calculations screen to disable this restriction.'), true, true, false, spScnBasicParams, 3);
                        for rr := 0 to High(UsedRegionArray) do
                          begin
                            MaxExportCap := GetResult(BranchID, RscInAreaExportFractionID, UsedRegionArray[rr], ScenarioID, YearID);
                            MaxExportCapSum := MaxExportCapSum + MaxExportCap;
                          end;
                        if (not ShareSumOK(MaxExportCapSum, 100)) and IsShareCheckYear(YearID) then
                          ReportShareSum(BranchID, RscInAreaExportFractionID, RegionID, ScenarioID, YearID, Format(_('In-area export fraction sums to %s%%. It must sum to 100%% across regions.'), [FloattoStrF(MaxExportCapSum, fffixed, 15, 1)]));
                        // each region's part of what the fractions do sum to, when the calculation carries on
                        if MaxExportCapSum <> 0 then
                          ExportFrac := GetResult(BranchID, RscInAreaExportFractionID, RegionID, ScenarioID, YearID) / MaxExportCapSum;
                      end;
                    FuelResults[UsedFuelIndex].ExportRequirementsGJ := (ExportResults[UsedFuelIndex].LastWholeAreaExtraExportsGJ * ExportFrac) + ExportResults[UsedFuelIndex].LastExtraRegionalExportsGJ[rx];
                    FuelResults[UsedFuelIndex].InAreaExportRequirementsGJ := FuelResults[UsedFuelIndex].ExportRequirementsGJ;
                    FuelResults[UsedFuelIndex].RemInAreaExportRequirementsGJ := FuelResults[UsedFuelIndex].ExportRequirementsGJ;

                    FuelResults[UsedFuelIndex].ImportReqGJ := FuelResults[UsedFuelIndex].ImportReqGJ + ExportResults[UsedFuelIndex].LastExtraRegionalImportsGJ[rx];
                    FuelResults[UsedFuelIndex].InAreaImportsGJ := FuelResults[UsedFuelIndex].InAreaImportsGJ + ExportResults[UsedFuelIndex].LastExtraRegionalImportsGJ[rx];
                  end;
              end;
          end;
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Calculates the supply of each primary and secondary fuel for one region and year: production
//  from the region's own resources within its reserves and yields, imports, exports, stock changes
//  and unmet requirements, with their costs, land areas and extraction emissions.
// -------------------------------------------------------------------------------------------------
procedure WriteResourceRequirements(const OptModuleID, LPLoop, RegionID, ScenarioID, YearID: integer);

Type
  LTRecordType = record
    BranchID, FuelID, LandTypeID, CuttingOrder: integer;
    Name: string; // just to help debug
    IsWoodlot: boolean;
    EnergyYieldGJ, AvailableYield, MaxAccesibleStock, MinAccesibleStock, MaxInaccesibleStock, MinInaccesibleStock, AccesibleStock, AccessFraction, InaccesibleStock, AccesibleAnnIncrement, InaccesibleAnnIncrement, AccesibleAreaHA, InaccesibleAreaHA, AreaAddedHA, ConvertedAccesibleKG,
      ConvertedInaccesibleKG, ReAllocatedKG: double;
  end;

Type
  LTBranchRecord = record
    BranchID, LandTypeID, NewLandTypeID: integer;
    AreaConvertedHA, AreaClearedHA, OrigAreaHA, AreaHA, AreaAddedHA: double;
    AreaConvertedToHA: TDoubleArray;
  end;

var
  UnitErrMess: string;
  NumStockYears, HarvestCycleYears, GrowthCycleYears, StockProfileID, IncrementProfileID, HarvestProfileID, y, v, vy, BX, UX, b, f, clt, bb, CutOrd, ScaleID, UnitID, UnmetReqRule, MaxCuttingOrder: integer;
  PrevResultYear, IntervalYrs, FirstDeplYear, nDeplYears, ty: integer;
  InAreaFrac, TheCost, TotPrimSupplyGJ, TotPrimRequirementsGJ, SumAvailGJ, CFac, FCFacGJtoKG, ExogImportsGJ, ExogExportsGJ, HarvKG, AddStock, IndigProdGJ, UnmetDemandGJ, UnitAnnIncrementKG, PrevStockKG, FractionHarvested, UtilizedRatio, WoodSumAvailKG, UnitMaxStock, UnitMinStock,
    UnitAccesibleStock, UnitInAccesibleStock, IndigReqKG, RemainReqKG, ClearedKG, ConvertedKG, SupplyKG, SupplyGJ, BYStockKG, StockVinFrac, StockCutRatio, FractionCleared, FractionConverted, NewAreaHA, PrevAccesibleStockKG, PrevInaccesibleStockKG, UnitStockAccesibleKG,
    UnitStockInaccesibleKG, UnitIncrementAccesibleKG, UnitIncrementInaccesibleKG, FirstGrowthVal, FirstHarvestVal, FirstStockValue, SumStockValue, WoodlotInc, NewStockKG, BeyondAreaImportsGJ, BeyondAreaExportsGJ, WithinAreaImportsGJ, PrevInAreaImportsGJ, RemainImportsGJ, ProdPrev, DepletionGJ,
    NemoImpGJ, NemoExpGJ, NemoBeyondImpGJ: double;
  // Self-sufficiency of the categories: each fuel's production and requirements, and its category. CGH 2026-12-18
  SSProdGJ, SSReqGJ: TDoubleArray;
  SSCatID: TIntegerArray;
  SSCatReqGJ, SSAllReqGJ, SSOwnPct, SSCatPct, SSAllPct: double;
  ff: integer;
  IsOK, IsWood: boolean;
  RegionRecord: TRegionRecord;
  LArray: TIntegerArray;
  LTBranchArray: Array of LTBranchRecord;
  LTArray: array of LTRecordType;
  RegRec: TRegionRecord;
  FuelRec: TFuelRecord;
  UnitRec: TUnitRecord;

  // -----------------------------------------------------------------------------------------------
  //  Saves the primary supply of a fuel in each time slice, spreading the annual total by the
  //  fuel's load shape.
  // -----------------------------------------------------------------------------------------------
  Procedure _WriteTimeSlicedPrimarySupply(const TheFuelID, TheUX: integer; const TotalGJ: double);

  // #356: the time-sliced view of primary supply, written here so that it comes from the same
  // numbers as the annual one, in the same pass, for every fuel, every year and every scenario -
  // including Current Accounts. It used to be produced only by the NEMO read-back, which meant it
  // existed solely for fuels in the optimization, only from the first scenario year on, and was
  // computed one LP pass before the annual figures that survive.
  //
  // The split is the same as before: what demand burns directly, and what transformation takes.
  // Transformation follows the shape NEMO actually dispatched to where there is one. Everything
  // else follows the ladders below. The two rows get their OWN shape: what demand burns follows a
  // demand shape, what transformation burns follows how the plants that burn it ran. Natural gas is
  // the case that matters - households and power stations draw the same fuel on quite different
  // profiles, and the report is only right if each half carries its own. Every profile is
  // normalized, so the two rows always add back up to the annual figure they were split from.

  var
    ts, RegUX, YX, pp: integer;
    DemandGJ, TranGJ, TranTot, OwnTot, BorrowTot, GenTot, PTot, Eff, TotHrs, DmdFrac, TranFrac: double;
    OwnShape, BorrowShape: TFuelLoadShape;
    GenBySlice, PGen: TDoubleArray;
    UseNemo, UseGen: boolean;

    // ---------------------------------------------------------------------------------------------
    //  Returns the total of a load shape's values over all time slices.
    // ---------------------------------------------------------------------------------------------
    function _ShapeTotal(const S: TFuelLoadShape): double;

    var
      i: integer;

    begin
      result := 0;
      if (S.FuelID = -1) or (Length(S.LoadShape) = 0) then
        exit;
      for i := 0 to High(TimeSliceArray) do
        result := result + S.LoadShape[YX, RegUX, i];
    end;

  begin
    if not gl.ShowLoadShapes then
      exit;
    RegUX := GetRegion(RegionID).UsedIndex;
    YX := YearID - gl.BaseYear;
    if (RegUX < 0) or (TheUX < 0) or (Length(TimeSliceArray) = 0) then
      exit;
    // A fuel transformation produces is NOT excluded. Its primary supply is only the residual -
    // imports and stock change - but the annual report shows that residual, so leaving it out here
    // would put the two reports back out of step. The clamp below is what keeps it sane.
    DemandGJ := TotalDemandGJ[TheUX, RegUX, YX];
    TranGJ := TotalGJ - DemandGJ;
    // Backstop. Produced fuels are excluded above, but a co-product or anything else that reaches
    // here with demand exceeding its primary supply would otherwise split into a large positive and
    // a large negative carrying different shapes - cancelling over the year but not slice by slice,
    // which is what showed up as negative time slices for imported electricity. CGH 2026-08-27
    if (TranGJ < 0) and (TotalGJ >= 0) then
      begin
        DemandGJ := TotalGJ;
        TranGJ := 0;
      end;
    // No early exit when both sides are zero, tempting as it is. The resource pass runs TWICE (see
    // the LP loop in MainCalculation), and a fuel whose supply is non-zero on the first pass and zero
    // on the second - electricity in a partially optimized scenario - would keep the first pass's
    // numbers: the annual result overwrites itself with zero, but skipping the write here leaves the
    // slices behind. That showed up as electricity reporting billions of GJ of time-sliced primary
    // supply against an annual figure of zero. Writing the zeros also matches the annual result,
    // which writes its production, import and export dimensions unconditionally. CGH 2026-08-27
    // One decision per fuel, region and year, not per slice: a NEMO profile with a genuine zero in
    // some slice must not fall back to the system shape for that slice alone.
    TranTot := 0;
    if Length(NemoTranProfile) > 0 then
      for ts := 0 to High(TimeSliceArray) do
        TranTot := TranTot + NemoTranProfile[TheUX, RegUX, ts, YX];
    UseNemo := TranTot > 0;
    // The fuel's own system load shape. A shape of "None" is all zeros and counts as having none.
    OwnShape := GetFuelLoadShapeFromFuelID(TheFuelID);
    OwnTot := _ShapeTotal(OwnShape);
    // What the plants that burn this fuel actually did, slice by slice. Each process contributes its
    // own generation divided by its efficiency - that is the fuel it implies, which is what we are
    // spreading. Without it a combined-cycle plant would outweigh a gas turbine burning the same gas
    // simply because it generates more from it, and generation in one module could not be added to
    // generation in another producing a different fuel. A process reporting nothing per slice - its
    // module does not dispatch - drops out; if none of them report, the ladder moves on.
    UseGen := false;
    GenTot := 0;
    if (TheUX <= High(FuelShapeProcs)) and (Length(FuelShapeProcs[TheUX]) > 0) then
      begin
        SetLength(GenBySlice, Length(TimeSliceArray));
        SetLength(PGen, Length(TimeSliceArray));
        for ts := 0 to High(TimeSliceArray) do
          GenBySlice[ts] := 0;
        for pp := 0 to High(FuelShapeProcs[TheUX]) do
          begin
            PTot := 0;
            for ts := 0 to High(TimeSliceArray) do
              begin
                PGen[ts] := ReadResult(FuelShapeProcs[TheUX][pp], RegionID, ScenarioID, YearID, TRNEnergyGenerationID, TimeSliceArray[ts].ID, -1);
                PTot := PTot + PGen[ts];
              end;
            if PTot <= 0 then
              continue;
            Eff := ReadResult(FuelShapeProcs[TheUX][pp], RegionID, ScenarioID, YearID, TRNAvgEfficiencyID, -1, -1) / 100;
            if Eff <= 0 then
              Eff := 1;
            for ts := 0 to High(TimeSliceArray) do
              GenBySlice[ts] := GenBySlice[ts] + (PGen[ts] / Eff);
          end;
        for ts := 0 to High(TimeSliceArray) do
          GenTot := GenTot + GenBySlice[ts];
        UseGen := GenTot > 0;
      end;
    // The shape borrowed from what the module produces, for a module that does not dispatch.
    BorrowTot := 0;
    if (TheUX <= High(FuelShapeFromFuel)) and (FuelShapeFromFuel[TheUX] > 0) then
      begin
        BorrowShape := GetFuelLoadShapeFromFuelID(FuelShapeFromFuel[TheUX]);
        BorrowTot := _ShapeTotal(BorrowShape);
      end;
    TotHrs := 0;
    for ts := 0 to High(TimeSliceArray) do
      TotHrs := TotHrs + TimeSliceArray[ts].Hours;
    if TotHrs <= 0 then
      exit; // no time slices worth the name
    for ts := 0 to High(TimeSliceArray) do
      begin
        // Demand: the fuel's own system load shape, which is the profile built from the demand
        // branches when the fuel takes its shape from demand. Failing that, flat by the hours.
        if OwnTot > 0 then
          DmdFrac := OwnShape.LoadShape[YX, RegUX, ts] / OwnTot
        else
          DmdFrac := TimeSliceArray[ts].Hours / TotHrs;
        // Transformation: what NEMO dispatched, else what the plants burning it did, else the shape
        // of what their module produces, else the fuel's own shape, else flat by the hours.
        if UseNemo then
          TranFrac := NemoTranProfile[TheUX, RegUX, ts, YX]
        else if UseGen then
          TranFrac := GenBySlice[ts] / GenTot
        else if BorrowTot > 0 then
          TranFrac := BorrowShape.LoadShape[YX, RegUX, ts] / BorrowTot
        else
          TranFrac := DmdFrac;
        WriteResult(DemandBranchID, RegionID, ScenarioID, YearID, RSCPrimarySupplyTimeSlicedID, TheFuelID, TimeSliceArray[ts].ID, DemandGJ * DmdFrac);
        WriteResult(TransformationBranchID, RegionID, ScenarioID, YearID, RSCPrimarySupplyTimeSlicedID, TheFuelID, TimeSliceArray[ts].ID, TranGJ * TranFrac);
      end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Finds a land type's position in the list of land type branches.
  // -----------------------------------------------------------------------------------------------
  Function _GetLTIndex(const LTID: integer): integer;

  var
    i: integer;

  begin
    result := -1;
    for i := 0 to High(LTBranchArray) do
      if LTBranchArray[i].LandTypeID = LTID then
        begin
          result := i;
          exit;
        end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Calculates the area of each land type in hectares, from the base year areas and the
  //  conversions of land from one type to another.
  // -----------------------------------------------------------------------------------------------
  procedure CalcLandAreas;

  // always in hectares
  // no conversions until year after base year?

  var
    LAArray, LTArray, LCArray: TIntegerArray;
    FracCleared, CFac, TotLandArea, LAShare, TotShare, AreaConvHA: double;
    ScaleID, UnitID, LAMethod, FromLTID, ToLTID, FromLTIx, ToLTIX: integer;
    ErrMess: string;
    b, ct, c, LTCatID, LCCatID: integer;

  begin

    begin
      RegRec := GetRegion(RegionID);
      LAArray := GetChildIDArray(LandAreasBranchID);
      Assert(Length(LAArray) = 2, Format('Incorrect number of branches (%d) below land areas branch', [Length(LAArray)]));
      LTCatID := LAArray[0];
      LCCatID := LAArray[1];
      LTArray := GetChildIDArray(LTCatID); // list of land types
      LCArray := GetChildIDArray(LCCatID); // list of conversions
      SetLength(LTBranchArray, Length(LTArray));
      for b := 0 to High(LTArray) do
        if FastIsBranchVisible(LTArray[b], RegionID) then
          begin
            SetLength(LTBranchArray[b].AreaConvertedToHA, Length(LTArray));
            LTBranchArray[b].BranchID := LTArray[b];
            LTBranchArray[b].LandTypeID := StaticGetExpressionI(LTArray[b], ResourceDataLandTypeID);
            LTBranchArray[b].AreaHA := 0;
            LTBranchArray[b].OrigAreaHA := 0; // before any conversion
            LTBranchArray[b].AreaClearedHA := 0;
            LTBranchArray[b].AreaConvertedHA := 0;
            LTBranchArray[b].AreaAddedHA := 0;
            for ct := 0 to High(LTArray) do
              LTBranchArray[b].AreaConvertedToHA[ct] := 0;
          end;
      try
        // get land areas
        if YearID = gl.BaseYear then
          begin
            // get Base Year Land AreaHA
            LAMethod := Trunc(GetResult(LTCatID, LandAreaByRegionMethodID, RegionID, CurrentAccountsID, gl.BaseYear)); // if <> 0 then land AreaHA entered by region
            ScaleID := StaticGetExpressionI(LTCatID, LandAreaScaleID);
            UnitID := StaticGetExpressionI(LTCatID, LandAreaUnitID);
            CFac := CalcData.SameClassConvUnits(UnitID, HectaresUnit) * DataScaleFactor(ScaleID);
            if LAMethod = 0 then
              // entered for each land type
              begin
                for b := 0 to High(LTBranchArray) do
                  begin
                    LTBranchArray[b].AreaHA := GetResult(LTBranchArray[b].BranchID, LandTypeLandAreaID, RegionID, CurrentAccountsID, gl.BaseYear) * CFac;
                    LTBranchArray[b].OrigAreaHA := LTBranchArray[b].AreaHA;
                  end;
              end
            else // entered as tot and share for each land type
              begin
                TotLandArea := GetResult(LTCatID, RegionLandAreaID, RegionID, CurrentAccountsID, gl.BaseYear) * CFac;
                TotShare := 0;
                for b := 0 to High(LTBranchArray) do
                  begin
                    LAShare := GetResult(LTArray[b], LandAreaShareID, RegionID, CurrentAccountsID, gl.BaseYear) / 100;
                    LTBranchArray[b].AreaHA := TotLandArea * LAShare;
                    LTBranchArray[b].OrigAreaHA := LTBranchArray[b].AreaHA;
                    TotShare := TotShare + LAShare;
                  end;
                // This tested "below 0% or above 100%", so shares that summed to half of the land passed. CGH 2026-10-01
                if not ShareSumOK(TotShare) then
                  begin
                    ErrMess := Format(_('Base year land area shares sum to %s%%'), [FloattoStrF(TotShare * 100, ffNumber, 15, 1)]) + crlf + _('Shares must sum to 100%');
                    ReportShareSum(GetFirstChildID(LTCatID), LandAreaShareID, RegionID, ScenarioID, YearID, ErrMess);
                  end;
              end;
          end
        else if YearID > gl.BaseYear then
          begin
            // past AreaHA in Ha
            for b := 0 to High(LTBranchArray) do
              begin
                LTBranchArray[b].AreaHA := ReadResult(LandAreasBranchID, RegionID, ScenarioID, YearID - 1, LARRLandAreaID, LTBranchArray[b].LandTypeID, -1);
                LTBranchArray[b].OrigAreaHA := LTBranchArray[b].AreaHA;
              end;
          end;
        // get Land Conversions in all years
        ScaleID := StaticGetExpressionI(LCCatID, LandAreaScaleID);
        UnitID := StaticGetExpressionI(LCCatID, LandAreaUnitID);
        CFac := CalcData.SameClassConvUnits(UnitID, HectaresUnit) * DataScaleFactor(ScaleID);
        for c := 0 to High(LCArray) do
          begin
            FromLTID := StaticGetExpressionI(LCArray[c], LCConvFromID);
            ToLTID := StaticGetExpressionI(LCArray[c], LCConvToID);
            if GetLandType(FromLTID).ID = -1 then
              RaiseLPError(LCArray[c], RegionID, ScenarioID, YearID, LCConvertedAreaID, 0, _('Invalid source land type in land conversion data.'), '', false, true);
            if GetLandType(ToLTID).ID = -1 then
              RaiseLPError(LCArray[c], RegionID, ScenarioID, YearID, LCConvertedAreaID, 0, _('Invalid destination land type in land conversion data.'), '', false, true);
            FromLTIx := _GetLTIndex(FromLTID);
            if FromLTIx = -1 then
              RaiseLPError(LCArray[c], RegionID, ScenarioID, YearID, LCConvertedAreaID, 0, _('Source land type not found in list of all land areas.'), '', false, true);
            ToLTIX := _GetLTIndex(ToLTID);
            if ToLTIX = -1 then
              RaiseLPError(LCArray[c], RegionID, ScenarioID, YearID, LCConvertedAreaID, 0, _('Destination land type not found in list of all land areas.'), '', false, true);
            AreaConvHA := GetResult(LCArray[c], LCConvertedAreaID, RegionID, ScenarioID, YearID) * CFac;
            FracCleared := GetResult(LCArray[c], LCClearStocksID, RegionID, ScenarioID, YearID) / 100;
            if LTBranchArray[FromLTIx].AreaHA < AreaConvHA then
              begin
                AreaConvHA := 0;
                if gl.CheckLandConversions then
                  RaiseLPError(LCArray[c], RegionID, ScenarioID, YearID, LCConvertedAreaID, 0, Format(_('Source land type "%s" exhausted in %d. Land conversion cannot continue.'), [GetLandType(FromLTID).Name, YearID]),
                    _('Go to Settings: Calculations to report this as a warning instead of an error.'), true, true, false, spScnBasicParams, 3)
                else
                  AddDiagNosticMessage(LCArray[c], LCConvertedAreaID, RegionID, ScenarioID, YearID, cmtWarning, Format(_('Source land type "%s" exhausted in %d. Land conversion cannot continue.'), [GetLandType(FromLTID).Name, YearID]));
              end;
            LTBranchArray[FromLTIx].AreaHA := LTBranchArray[FromLTIx].AreaHA - AreaConvHA;
            LTBranchArray[ToLTIX].AreaHA := LTBranchArray[ToLTIX].AreaHA + AreaConvHA;
            LTBranchArray[FromLTIx].AreaConvertedHA := LTBranchArray[FromLTIx].AreaConvertedHA + AreaConvHA;
            LTBranchArray[ToLTIX].AreaAddedHA := LTBranchArray[ToLTIX].AreaAddedHA + AreaConvHA;
            LTBranchArray[FromLTIx].AreaConvertedToHA[ToLTIX] := LTBranchArray[FromLTIx].AreaConvertedToHA[ToLTIX] + AreaConvHA;
            LTBranchArray[FromLTIx].AreaClearedHA := LTBranchArray[FromLTIx].AreaClearedHA + (AreaConvHA * FracCleared);
          end;
        // save the results
        for b := 0 to High(LTBranchArray) do
          if FastIsBranchVisible(LTArray[b], RegionID) then
            begin
              WriteResult(LandAreasBranchID, RegionID, ScenarioID, YearID, LARRLandAreaID, LTBranchArray[b].LandTypeID, -1, LTBranchArray[b].AreaHA);
              for ct := 0 to High(LTBranchArray) do
                WriteResult(LandAreasBranchID, RegionID, ScenarioID, YearID, LARRLandAreaConvertedID, LTBranchArray[b].LandTypeID, LTBranchArray[ct].LandTypeID, LTBranchArray[b].AreaConvertedToHA[ct]);
            end;
      finally
        SetLength(LTArray, 0);
        SetLength(LCArray, 0);
        SetLength(LAArray, 0);
      end;
    end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Calculates and saves the emissions from extracting a primary resource.
  // -----------------------------------------------------------------------------------------------
  Procedure _CalcExtractionEmissions(const RBranchID: integer; const TheFuel: TFuelRecord; const EnergyExtractedGJ: double);

  var
    EffectUnitID, DenomUnitID, TheEffectID, EffBranchIndex, DefaultEffectUnit, EffBranchID, RBIndex, i: integer;
    EmissionResult, EmisNumConvFactor, EmisDenomConvfactor, EmisionFactor: double;
    DenomUnitRecord, UnitRecord: TUnitRecord;

  begin

    begin
      RBIndex := GetBranch(RBranchID).Index;
      for i := 0 to High(BranchArray[RBIndex].ChildID) do
        begin
          EffBranchID := BranchArray[RBIndex].ChildID[i];
          EffBranchIndex := GetBranch(EffBranchID).Index;
          TheEffectID := BranchArray[EffBranchIndex].EffectID;
          if (TheEffectID <> 0) then
            begin
              EffectUnitID := BranchArray[EffBranchIndex].EffectNumUnitID;
              if EffectUnitID <= 0 then
                RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, ExtractionLoadingID, 0, _('Invalid numerator unit for extraction emission factor.'), '', false, false, true);
              UnitRecord := GetUnit(EffectUnitID);
              DefaultEffectUnit := GetUnitClass(UnitRecord.UClassID).DefaultUnitID;
              EmisNumConvFactor := CalcData.SameClassConvUnits(EffectUnitID, DefaultEffectUnit);
              EmisionFactor := GetResult(EffBranchID, ExtractionLoadingID, RegionID, ScenarioID, YearID);
              DenomUnitID := BranchArray[EffBranchIndex].EffectDenomUnitID;
              DenomUnitRecord := GetUnit(DenomUnitID);
              if DenomUnitID <= 0 then
                RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, ExtractionLoadingID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), '', false, false, true);
              if not(DenomUnitRecord.UClassID in [ucEnergy, ucMass, ucVolume]) then
                RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, ExtractionLoadingID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), _('Expected an energy, mass or volume unit.'), false, false, true);
              if (TheFuel.StateID = EnergyState) and (DenomUnitRecord.UClassID <> ucEnergy) then
                RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, ExtractionLoadingID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), _('Expected an energy unit.'), false, false, true);
              CalcData.ConvertUnits(DenomUnitID, GigajoulesUnit, TheFuel.EnergyContent, TheFuel.Density, 0, TheFuel.NumUnitID, TheFuel.UnitID, 0, true, EmisDenomConvfactor, TheFuel.ID, EffBranchID, ExtractionLoadingID, RegionID);
              if EmisDenomConvfactor = 0 then
                EmisDenomConvfactor := 1;
              EmisionFactor := EmisionFactor * EmisNumConvFactor / EmisDenomConvfactor;
              EmissionResult := EnergyExtractedGJ * EmisionFactor; // physical
              if GWPArray[1, TheEffectID] <> 0 then
                WriteResult(RBranchID, RegionID, ScenarioID, YearID, EnvExtractionGWP100CO2ID, TheFuel.ID, TheEffectID, EmissionResult * GWPArray[1, TheEffectID], EExtractGWP100);
              if GWPArray[0, TheEffectID] <> 0 then
                WriteResult(RBranchID, RegionID, ScenarioID, YearID, EnvExtractionGWP20CO2ID, TheFuel.ID, TheEffectID, EmissionResult * GWPArray[0, TheEffectID], EExtractGWP20);
              if GWPArray[2, TheEffectID] <> 0 then
                WriteResult(RBranchID, RegionID, ScenarioID, YearID, EnvExtractionGWP500CO2ID, TheFuel.ID, TheEffectID, EmissionResult * GWPArray[2, TheEffectID], EExtractGWP500);
            end;
        end;
    end;
  end;

begin

  begin
    MaxCuttingOrder := -1;
    RegionRecord := GetRegion(RegionID);
    if gl.LandUseModeling then
      CalcLandAreas;
    SetLength(SSProdGJ, 0);
    SetLength(SSReqGJ, 0);
    SetLength(SSCatID, 0);
    SetLength(SSProdGJ, Length(ResourceFuels));
    SetLength(SSReqGJ, Length(ResourceFuels));
    SetLength(SSCatID, Length(ResourceFuels));
    for f := 0 to High(ResourceFuels) do
      SSCatID[f] := -1; // not calculated
    for f := 0 to High(ResourceFuels) do
      with ResourceFuels[f] do
        begin
          if BranchExists(ResourceFuels[f].BranchID) and FastIsBranchVisible(ResourceFuels[f].BranchID, RegionID) then
            begin
              UX := ResourceFuels[f].UsedIndex;
              if Between(UX, 0, High(FuelResults)) then
                begin
                  FuelRec := GetFuel(ResourceFuels[f].FuelID);
                  if (OptModuleID = -1) and (LPLoop <> 0) and (YearID >= gl.FirstScenarioYear) then // optimization
                    begin
                      UnmetDemandGJ := 0;
                      FuelResults[UX].ExportReqGJ := GetResult(ResourceFuels[f].BranchID, RscExportsID, RegionID, ScenarioID, YearID) * GetPutConvFactor(ResourceFuels[f].BranchID, RscExportsID);;
                      FuelResults[UX].IndigProdGJ := ReadResult(ResourceFuels[f].BranchID, RegionID, ScenarioID, YearID, TRNOptimizedIndigenousProductionGJID, -1, -1);
                      // The shared tail below - extraction emissions and the indigenous production cost - works
                      // from the local IndigProdGJ, which only the simulation arm used to set. In an optimized
                      // scenario this arm runs for every year from the first scenario year on, and the tail was
                      // costing a leftover value instead of what NEMO actually produced: production costs
                      // appeared in the base year and vanished thereafter. CGH 2026-09-01
                      IndigProdGJ := FuelResults[UX].IndigProdGJ;
                      // Beyond-area imports come from NEMO's actual optimized import supply techs
                      // (TRNOptimizedImportsGJID), NOT from a "requirement - indigenous production" derivation. That
                      // derivation is a NET figure, so a region that is a net producer of a (transmission-modelled)
                      // fuel but still imports some from beyond the area in a given year - e.g. electricity in the
                      // base year, where fixed solar capacity plus transmission losses leave a small gap NEMO covers
                      // with an electricity import - derives ~0 and the real import surfaced as a spurious unmet
                      // requirement. NemoImpGJ/NemoExpGJ below stay the within-area (inter-region transmission/trade)
                      // flows; the region's total import = beyond (NEMO) + within (transmission).
                      NemoBeyondImpGJ := ReadResult(ResourceFuels[f].BranchID, RegionID, ScenarioID, YearID, TRNOptimizedImportsGJID, -1, -1);

                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCIndigProductionID, FuelID, -1, FuelResults[UX].IndigProdGJ);
                      // #233 Part 2: within-area imports/exports for transmitted fuels (electricity, gas via
                      // pipeline, etc.) come from the NEMO transmission flows (net, receiving end). Non-transmitted
                      // fuels have no within-area flow. This is the energy-system-optimization branch.
                      if GetNemoWithinAreaFlow(ScenarioID, RegionID, FuelID, YearID, NemoImpGJ, NemoExpGJ) then
                        begin
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCImportResultID, FuelID, BeyondAreaID, NemoBeyondImpGJ);
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCExportResultID, FuelID, BeyondAreaID, Max(0, FuelResults[UX].ExportReqGJ - NemoExpGJ));
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCImportResultID, FuelID, WithinAreaID, NemoImpGJ);
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCExportResultID, FuelID, WithinAreaID, NemoExpGJ);
                          FuelResults[UX].ImportReqGJ := NemoBeyondImpGJ + NemoImpGJ; // total import = beyond + within
                        end
                      else
                        begin
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCImportResultID, FuelID, BeyondAreaID, NemoBeyondImpGJ);
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCExportResultID, FuelID, BeyondAreaID, FuelResults[UX].ExportReqGJ);
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCImportResultID, FuelID, WithinAreaID, 0);
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCExportResultID, FuelID, WithinAreaID, 0);
                          FuelResults[UX].ImportReqGJ := NemoBeyondImpGJ;
                        end;

                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCPrimarySupplyID, FuelID, RPSProduction, FuelResults[UX].IndigProdGJ);
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCPrimarySupplyID, FuelID, RPSImports, FuelResults[UX].ImportReqGJ);
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCPrimarySupplyID, FuelID, RPSExports, -FuelResults[UX].ExportReqGJ);
                      // #356: the SAME components the annual result above reports, so the two agree.
                      // Not TotPrimSupply, which also carries the stock change: this arm never writes a
                      // stock-change dimension, and including it made the time-sliced total exceed the
                      // annual one for any fuel whose balance closes through stock.
                      _WriteTimeSlicedPrimarySupply(FuelID, UX, FuelResults[UX].IndigProdGJ + FuelResults[UX].ImportReqGJ - FuelResults[UX].ExportReqGJ);
                      // Primary Requirements and Self-sufficiency were never written in this arm. CGH 2026-12-18
                      TotPrimRequirementsGJ := FuelResults[UX].IndigProdGJ + FuelResults[UX].ImportReqGJ - FuelResults[UX].ExportReqGJ;
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCIndigRequirementsResultID, FuelID, -1, TotPrimRequirementsGJ);
                      if abs(TotPrimRequirementsGJ) > verytinynum then
                        WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCSelfSufficiencyID, FuelID, -1, 100 * IndigProdGJ / TotPrimRequirementsGJ);
                      SSProdGJ[f] := IndigProdGJ;
                      SSReqGJ[f] := TotPrimRequirementsGJ;
                      SSCatID[f] := GetParentID(BranchID);
                    end
                  else
                    begin
                      ExogImportsGJ := GetResult(ResourceFuels[f].BranchID, RscImportsID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RscImportsID);
                      FuelResults[UX].ImportReqGJ := FuelResults[UX].ImportReqGJ + ExogImportsGJ;

                      ExogExportsGJ := GetResult(BranchID, RscExportsID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RscExportsID);
                      FuelResults[UX].RemInAreaExportRequirementsGJ := FuelResults[UX].RemInAreaExportRequirementsGJ - ExogExportsGJ;
                      if FuelResults[UX].RemInAreaExportRequirementsGJ < 0 then
                        FuelResults[UX].RemInAreaExportRequirementsGJ := 0;
                      FuelResults[UX].ExportReqGJ := FuelResults[UX].ExportReqGJ + ExogExportsGJ + FuelResults[UX].RemInAreaExportRequirementsGJ;

                      FuelResults[UX].IndigReqGJ := FuelResults[UX].IndigReqGJ + FuelResults[UX].FuelRequirementsGJ + FuelResults[UX].RemInAreaExportRequirementsGJ - ExogImportsGJ;
                      UnmetReqRule := Trunc(GetResult(BranchID, RscUnmetRequirementsID, RegionID, ScenarioID, YearID));
                      WoodSumAvailKG := 0;
                      IsWood := (FuelRec.FuelTypeID = WoodFuelType);
                      if gl.LandUseModeling and ByLandType then
                        begin
                          LArray := GetChildIDArray(BranchID);
                          SetLength(LTArray, Length(LTBranchArray));
                          if not IsWood then
                            begin
                              ScaleID := StaticGetExpressionI(BranchID, UnitYieldScaleID);
                              UnitID := StaticGetExpressionI(BranchID, UnitYieldUnitID);
                              UnitRec := GetUnit(UnitID);
                              case FuelRec.StateID of
                                SolidState, LiquidState:
                                  begin
                                    IsOK := (UnitRec.UClassID in [ucEnergy, ucMass, ucVolume]);
                                    UnitErrMess := Format(_('Yield for "%s" must be specified in mass, volume or energy units.'), [FuelRec.Name]);
                                  end;
                                GasState:
                                  begin
                                    if FuelRec.Density > 0 then
                                      begin
                                        IsOK := (UnitRec.UClassID in [ucEnergy, ucMass, ucVolume]);
                                        UnitErrMess := Format(_('Yield for "%s" must be specified in mass, volume or energy units.'), [FuelRec.Name]);
                                      end
                                    else
                                      begin
                                        IsOK := (UnitRec.UClassID in [ucEnergy, ucVolume]);
                                        UnitErrMess := Format(_('Yield for "%s" must be specified in volume or energy units.'), [FuelRec.Name]);
                                      end;
                                  end;
                              else // energy
                                begin
                                  IsOK := (UnitRec.UClassID = ucEnergy);
                                  UnitErrMess := Format(_('Yield for "%s" must be specified in energy units.'), [FuelRec.Name]);
                                end;
                              end;
                              if not IsOK then
                                RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, RscLTYieldID, 0, UnitErrMess, '', false, true);
                              CFac := CalcData.FuelConvUnits(UnitID, GigajoulesUnit, FuelRec.ID) * DataScaleFactor(ScaleID);
                              for b := 0 to High(LTArray) do
                                begin
                                  LTArray[b].BranchID := LArray[b];
                                  LTArray[b].Name := GetBranchName(LArray[b]); // for debugging
                                  LTArray[b].LandTypeID := StaticGetExpressionI(LTArray[b].BranchID, ResourceDataLandTypeID);
                                  LTArray[b].AccessFraction := 1;
                                  BX := _GetLTIndex(LTArray[b].LandTypeID);
                                  Assert(BX <> -1, Format('Bad index to land area data in WriteResourceRequirements (ID=%d)', [LTArray[b].LandTypeID]));
                                  LTArray[b].AccesibleAreaHA := LTBranchArray[BX].AreaHA;
                                  LTArray[b].AreaAddedHA := LTBranchArray[BX].AreaAddedHA;
                                  LTArray[b].EnergyYieldGJ := LTBranchArray[BX].AreaHA * GetResult(LTArray[b].BranchID, RscLTYieldID, RegionID, ScenarioID, YearID) * CFac;
                                  WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRYieldID, FuelRec.ID, -1, LTArray[b].EnergyYieldGJ);
                                end;
                            end
                          else
                            begin
                              CFac := CalcData.FuelConvUnits(GigajoulesUnit, KilogrammesUnit, FuelRec.ID);
                              IndigReqKG := FuelResults[UX].IndigReqGJ * CFac; // demand for the fuel
                              RemainReqKG := IndigReqKG;
                              MaxCuttingOrder := 0;
                              ScaleID := StaticGetExpressionI(BranchID, RscLTStockScaleID);
                              UnitID := StaticGetExpressionI(BranchID, RscLTStockUnitID);
                              UnitRec := GetUnit(UnitID);
                              if not(UnitRec.UClassID in [ucMass, ucVolume]) then
                                RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, 0, 0, _('Biomass stock and increment variables must be specified in mass or volume units.'), '', false, true);
                              CFac := CalcData.FuelConvUnits(UnitID, KilogrammesUnit, FuelRec.ID) * DataScaleFactor(ScaleID);
                              for b := 0 to High(LTArray) do
                                begin
                                  LTArray[b].BranchID := LArray[b];
                                  LTArray[b].Name := GetBranchName(LArray[b]); // for debugging
                                  LTArray[b].LandTypeID := StaticGetExpressionI(LTArray[b].BranchID, ResourceDataLandTypeID);
                                  LTArray[b].IsWoodlot := (Trunc(GetResult(LTArray[b].BranchID, RscLTManagementPracticeID, RegionID, CurrentAccountsID, gl.BaseYear)) <> wmpOtherForestry);
                                  if LTArray[b].IsWoodlot then
                                    LTArray[b].CuttingOrder := 0
                                  else
                                    begin
                                      LTArray[b].CuttingOrder := Trunc(GetResult(LTArray[b].BranchID, RscLTCuttingOrderID, RegionID, ScenarioID, YearID));
                                      If (YearID = gl.BaseYear) and (LTArray[b].CuttingOrder < 1) then
                                        RaiseLPError(LTArray[b].BranchID, RegionID, ScenarioID, gl.BaseYear, RscLTCuttingOrderID, 0, _('Cutting order must be one or higher.'), '', false, true);
                                      if LTArray[b].CuttingOrder > MaxCuttingOrder then
                                        MaxCuttingOrder := LTArray[b].CuttingOrder;
                                    end;
                                end;
                              for b := 0 to High(LTArray) do
                                begin
                                  if LTArray[b].IsWoodlot then
                                    LTArray[b].AccessFraction := 1
                                  else
                                    LTArray[b].AccessFraction := GetResult(LTArray[b].BranchID, RscAccessFractionID, RegionID, CurrentAccountsID, gl.BaseYear) / 100; // constant
                                  BX := _GetLTIndex(LTArray[b].LandTypeID);
                                  Assert(BX <> -1, Format('Bad index to land area data in WriteResourceRequirements (ID=%d)', [LTArray[b].LandTypeID]));
                                  LTArray[b].AccesibleAreaHA := LTBranchArray[BX].AreaHA * LTArray[b].AccessFraction;
                                  LTArray[b].InaccesibleAreaHA := LTBranchArray[BX].AreaHA * (1 - LTArray[b].AccessFraction);

                                  if LTArray[b].IsWoodlot then
                                    begin
                                      if YearID = gl.BaseYear then
                                        NewAreaHA := LTBranchArray[BX].OrigAreaHA // LTArray[b].AccesibleAreaHA //LTBranchArray[bx].OrigAreaHA
                                      else
                                        NewAreaHA := LTArray[b].AccesibleAreaHA - ReadResult(LandAreasBranchID, RegionID, ScenarioID, YearID - 1, LARRLandAreaID, LTBranchArray[b].LandTypeID);
                                      NewAreaHA := 0;
                                      FOR bb := 0 TO High(LTArray) do
                                        NewAreaHA := NewAreaHA + ReadResult(LandAreasBranchID, RegionID, ScenarioID, YearID, LARRLandAreaConvertedID, LTBranchArray[bb].LandTypeID, LTBranchArray[b].LandTypeID);

                                      if NewAreaHA < 0 then
                                        RaiseLPError(LTArray[b].BranchID, RegionID, ScenarioID, YearID, 0, 0, _('Cannot convert land types used for woodlots to other land types.'), '', false, true);

                                      IncrementProfileID := GetLifeCycleID(LTArray[b].BranchID, RscLTAnnualIncrementID, RegionID);
                                      HarvestProfileID := GetLifeCycleID(LTArray[b].BranchID, RscLTPercentHarvestedID, RegionID);
                                      StockProfileID := GetLifeCycleID(LTArray[b].BranchID, RscLTBaseYearWoodlotStockID, RegionID);

                                      HarvestCycleYears := GetLifeCycleProfile(HarvestProfileID).Years;
                                      GrowthCycleYears := GetLifeCycleProfile(IncrementProfileID).Years;
                                      if GrowthCycleYears > HarvestCycleYears then
                                        GrowthCycleYears := HarvestCycleYears;

                                      if YearID = gl.BaseYear then // do some checking
                                        begin
                                          FirstGrowthVal := 0;
                                          if GrowthCycleYears > 0 then
                                            FirstGrowthVal := GetLifeCycleProfile(IncrementProfileID).FirstValue;

                                          FirstHarvestVal := 0;
                                          if HarvestCycleYears > 0 then
                                            FirstHarvestVal := GetLifeCycleProfile(HarvestProfileID).FirstValue;

                                          FirstStockValue := GetLifeCycleProfile(StockProfileID).FirstValue;
                                          SumStockValue := GetLifeCycleProfile(StockProfileID).Sum;
                                          NumStockYears := GetLifeCycleProfile(StockProfileID).Years;

                                          if HarvestCycleYears < GrowthCycleYears then
                                            RaiseLPError(LTArray[b].BranchID, RegionID, CurrentAccountsID, gl.BaseYear, RscLTPercentHarvestedID, 0, Format(_('Growth profile years (%d) must be greater than or equal to harvest cycle years (%d).'), [GrowthCycleYears, HarvestCycleYears]), '',
                                              false, false)
                                          else if HarvestCycleYears < 3 then
                                            RaiseLPError(LTArray[b].BranchID, RegionID, CurrentAccountsID, gl.BaseYear, RscLTPercentHarvestedID, 0, _('Woodlot growth and harvest profiles must contain three or more years of data.'), '', false, false)
                                          else if not SameValue(FirstHarvestVal, 0, SameValueEpsilon) then
                                            RaiseLPError(LTArray[b].BranchID, RegionID, CurrentAccountsID, gl.BaseYear, RscLTPercentHarvestedID, 0, Format(_('Harvesting profile value (%s) must be zero in first year (i.e. nothing harvested).'), [FloattoStrF(FirstHarvestVal, fffixed, 15, 2)]
                                              ), '', false, false)
                                          else if not SameValue(FirstGrowthVal, 100, SameValueEpsilon) then
                                            RaiseLPError(LTArray[b].BranchID, RegionID, CurrentAccountsID, gl.BaseYear, RscLTAnnualIncrementID, 0, Format(_('Growth profile value (%s%%) must be 100% in first year.'), [FloattoStrF(FirstGrowthVal, fffixed, 15, 2)]), '', false, false)
                                          else if not SameValue(FirstStockValue, 0, SameValueEpsilon) then
                                            RaiseLPError(LTArray[b].BranchID, RegionID, CurrentAccountsID, gl.BaseYear, RscLTBaseYearWoodlotStockID, 0, Format(_('Stock profile value (%s%%) must be 0% in first year.'), [FloattoStrF(FirstStockValue, fffixed, 15, 2)]), '', false, false)
                                          else if not SameValue(SumStockValue, 100, SameValueEpsilon) then
                                            RaiseLPError(LTArray[b].BranchID, RegionID, CurrentAccountsID, gl.BaseYear, RscLTBaseYearWoodlotStockID, 0, Format(_('Stock profile sums to %s%%. It must sum to 100% across all years of the profile.'), [FloattoStrF(SumStockValue, fffixed, 15, 2)]
                                              ), '', false, false)
                                          else if NumStockYears > gl.MaxLifeCycleYears then
                                            RaiseLPError(LTArray[b].BranchID, RegionID, CurrentAccountsID, gl.BaseYear, RscLTBaseYearWoodlotStockID, 0, Format(_('Stock profile contains %d years of data. It must contain %d or fewer years of data.'), [NumStockYears, gl.MaxLifeCycleYears]),
                                              '', false, true);
                                        end;

                                      for y := gl.BaseYear - NumStockYears to YearID do
                                        begin
                                          WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, y, LARRIncrementByVintage, FuelRec.ID, YearID, 0);
                                          WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, y, LARRWoodlotStocksByVintageID, FuelRec.ID, YearID, 0);
                                          WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, y, LARRHarvestByVintage, FuelRec.ID, YearID, 0);
                                        end;

                                      // Step 1 Get Base Year stock and allocate to past vintages
                                      if YearID = gl.BaseYear then // do some checking
                                        begin
                                          BYStockKG := GetResult(LTArray[b].BranchID, RscLTBaseYearWoodlotStockID, RegionID, ScenarioID, YearID) * CFac * LTBranchArray[BX].OrigAreaHA;
                                          for v := NumStockYears - 1 downto 1 do
                                            begin
                                              vy := YearID - v;
                                              StockVinFrac := GetLifeCycleValue(v, StockProfileID, false) / 100;
                                              Assert(StockVinFrac >= 0, Format('Stock fraction less than zero for Vintage %d', [v]));
                                              Assert(StockVinFrac <= 1, Format('Stock fraction > 1 for Vintage %d', [v]));
                                              WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRWoodlotStocksByVintageID, FuelRec.ID, vy, BYStockKG * StockVinFrac);
                                              for y := YearID + 1 to gl.EndYear do // proj
                                                begin
                                                  UnitAnnIncrementKG := GetResult(LTArray[b].BranchID, RscLTAnnualIncrementID, RegionID, ScenarioID, y) * CFac;
                                                  // AreaHA := LTBranchArray[bx].OrigAreaHA;
                                                  WoodlotInc := NewAreaHA * StockVinFrac * UnitAnnIncrementKG * (GetLifeCycleValue((y - YearID) + v, IncrementProfileID, true) / 100);
                                                  WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, y, LARRIncrementByVintage, FuelRec.ID, vy, WoodlotInc); // YearID vintage increment projected forward
                                                  PrevStockKG := ReadResult(LTArray[b].BranchID, RegionID, ScenarioID, y - 1, LARRWoodlotStocksByVintageID, FuelRec.ID, vy); // find the prev stock in Year Y-1 of stuff planted in YearID-1
                                                  FractionHarvested := GetLifeCycleValue((y - YearID) + v, HarvestProfileID, true) / 100;
                                                  HarvKG := (PrevStockKG + WoodlotInc) * FractionHarvested;
                                                  NewStockKG := (PrevStockKG + WoodlotInc) * (1 - FractionHarvested);
                                                  WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, y, LARRWoodlotStocksByVintageID, FuelRec.ID, vy, NewStockKG); // save stock in year Y for vintage YearID
                                                  WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, y, LARRHarvestByVintage, FuelRec.ID, vy, HarvKG); // save stock in year Y for vintage YearID
                                                end;

                                            end;
                                        end;

                                      // Step 2 Project forward additions in YearID
                                      for y := YearID to gl.EndYear do // proj
                                        begin
                                          UnitAnnIncrementKG := GetResult(LTArray[b].BranchID, RscLTAnnualIncrementID, RegionID, ScenarioID, y) * CFac;
                                          // AreaHA := LTArray[b].AreaAddedHA; // addition in YearID
                                          // AreaHA := ReadResult(LandAreasBranchID, RegionID, ScenarioID, y, LARRLandAreaID, LTArray[b].LandTypeID)- ReadResult(LandAreasBranchID, RegionID, ScenarioID, y-1, LARRLandAreaID, LTArray[b].LandTypeID);
                                          Assert(NewAreaHA >= 0, 'Area goes negative');
                                          WoodlotInc := NewAreaHA * UnitAnnIncrementKG * (GetLifeCycleValue(y - YearID, IncrementProfileID, true) / 100);
                                          // the area converted in yearID * the growth in yearID * degradation factor since yearID
                                          WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, y, LARRIncrementByVintage, FuelRec.ID, YearID, WoodlotInc); // YearID vintage increment projected forward

                                          // get the past years stock for vintage of year YearID
                                          if (y = gl.BaseYear) then
                                            PrevStockKG := 0
                                          else
                                            PrevStockKG := ReadResult(LTArray[b].BranchID, RegionID, ScenarioID, y - 1, LARRWoodlotStocksByVintageID, FuelRec.ID, YearID); // find the prev stock in Year Y-1 of stuff planted in YearID-1
                                          FractionHarvested := GetLifeCycleValue(y - YearID, HarvestProfileID, true) / 100;
                                          HarvKG := (PrevStockKG + WoodlotInc) * FractionHarvested;
                                          NewStockKG := (PrevStockKG + WoodlotInc) * (1 - FractionHarvested);
                                          // Save Stock by Vintage
                                          WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, y, LARRWoodlotStocksByVintageID, FuelRec.ID, YearID, NewStockKG); // save stock in year Y for vintage YearID
                                          // Save Harvest by Vintage
                                          WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, y, LARRHarvestByVintage, FuelRec.ID, YearID, HarvKG); // save stock in year Y for vintage YearID
                                        end;
                                      LTArray[b].AccesibleAnnIncrement := 0;
                                      LTArray[b].InaccesibleStock := 0;
                                      LTArray[b].InaccesibleAnnIncrement := 0;
                                      LTArray[b].AccesibleStock := 0;
                                      LTArray[b].AvailableYield := 0;
                                      LTArray[b].ConvertedAccesibleKG := 0;
                                      LTArray[b].ConvertedInaccesibleKG := 0;
                                      LTArray[b].ReAllocatedKG := 0;

                                      // Now get results: sum up for a given year (YearID) across all vintages (of yearid or less)
                                      for y := gl.BaseYear to YearID do
                                        begin
                                          LTArray[b].AccesibleAnnIncrement := LTArray[b].AccesibleAnnIncrement + ReadResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRIncrementByVintage, FuelRec.ID, y);
                                          LTArray[b].AccesibleStock := LTArray[b].AccesibleStock + ReadResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRWoodlotStocksByVintageID, FuelRec.ID, y);
                                          LTArray[b].AvailableYield := LTArray[b].AvailableYield + ReadResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRHarvestByVintage, FuelRec.ID, y);
                                        end;
                                    end
                                  else // other land-types (not woodlots)
                                    begin
                                      UnitAnnIncrementKG := GetResult(LTArray[b].BranchID, RscLTAnnualIncrementID, RegionID, ScenarioID, YearID) * CFac;
                                      UnitMaxStock := GetResult(LTArray[b].BranchID, RscLTMaxStockID, RegionID, ScenarioID, YearID) * CFac;
                                      UnitMinStock := GetResult(LTArray[b].BranchID, RscLTMinStockID, RegionID, ScenarioID, YearID) * CFac;
                                      if YearID = gl.BaseYear then
                                        begin
                                          UnitAccesibleStock := GetResult(LTArray[b].BranchID, RscLTAccesibleStockID, RegionID, ScenarioID, YearID) * CFac;
                                          if UnitAccesibleStock > UnitMaxStock then
                                            begin
                                              UnitAccesibleStock := UnitMaxStock;
                                              AddDiagNosticMessage(LTArray[b].BranchID, RscLTMaxStockID, RegionID, CurrentAccountsID, gl.BaseYear, cmtWarning, _('Starting unit accessible stock exceeded max stock: set equal to max stock.'));
                                            end;
                                          UnitInAccesibleStock := GetResult(LTArray[b].BranchID, RscLTInaccesibleStockID, RegionID, ScenarioID, YearID) * CFac;
                                          if UnitInAccesibleStock > UnitMaxStock then
                                            begin
                                              UnitInAccesibleStock := UnitMaxStock;
                                              AddDiagNosticMessage(LTArray[b].BranchID, RscLTMaxStockID, RegionID, CurrentAccountsID, gl.BaseYear, cmtWarning, _('Starting unit inaccessible stock exceeded max stock: set equal to max stock.'));
                                            end;
                                        end;

                                      if YearID = gl.BaseYear then
                                        begin
                                          PrevAccesibleStockKG := UnitAccesibleStock * LTArray[b].AccesibleAreaHA;
                                          PrevInaccesibleStockKG := UnitInAccesibleStock * LTArray[b].InaccesibleAreaHA;
                                        end
                                      else
                                        begin
                                          PrevAccesibleStockKG := ReadResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID - 1, LARRStocksID, FuelRec.ID, ACAccesible);
                                          PrevInaccesibleStockKG := ReadResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID - 1, LARRStocksID, FuelRec.ID, ACInaccesible);
                                        end;
                                      LTArray[b].AccesibleAnnIncrement := UnitAnnIncrementKG * LTArray[b].AccesibleAreaHA;
                                      LTArray[b].AccesibleStock := PrevAccesibleStockKG;
                                      LTArray[b].MaxAccesibleStock := UnitMaxStock * LTArray[b].AccesibleAreaHA;
                                      LTArray[b].MinAccesibleStock := UnitMinStock * LTArray[b].AccesibleAreaHA;
                                      LTArray[b].MaxInaccesibleStock := UnitMaxStock * LTArray[b].InaccesibleAreaHA;
                                      LTArray[b].MinInaccesibleStock := UnitMinStock * LTArray[b].InaccesibleAreaHA;
                                      LTArray[b].InaccesibleAnnIncrement := UnitAnnIncrementKG * LTArray[b].InaccesibleAreaHA;
                                      LTArray[b].InaccesibleStock := PrevInaccesibleStockKG + LTArray[b].InaccesibleAnnIncrement;
                                      LTArray[b].AvailableYield := LTArray[b].AccesibleAnnIncrement;
                                      LTArray[b].ConvertedAccesibleKG := 0;
                                      LTArray[b].ConvertedInaccesibleKG := 0;
                                      LTArray[b].ReAllocatedKG := 0;
                                    end;
                                end;

                              // save the requirements
                              WriteResult(BranchID, RegionID, ScenarioID, YearID, LARRRequirementsID, FuelRec.ID, -1, IndigReqKG);
                              // Now dispatch the supplies against the requirements

                              // Dispatch 1: Wood from land clearance
                              SupplyKG := 0;
                              for b := 0 to High(LTArray) do
                                begin
                                  BX := _GetLTIndex(LTArray[b].LandTypeID);
                                  FractionConverted := 0;
                                  FractionCleared := 0;
                                  if LTBranchArray[BX].OrigAreaHA <> 0 then
                                    begin
                                      FractionConverted := LTBranchArray[BX].AreaConvertedHA / LTBranchArray[BX].OrigAreaHA;
                                      if LTBranchArray[BX].AreaConvertedHA <> 0 then
                                        FractionCleared := LTBranchArray[BX].AreaClearedHA / LTBranchArray[BX].AreaConvertedHA
                                    end;
                                  ConvertedKG := (LTArray[b].AccesibleStock + LTArray[b].InaccesibleStock) * FractionConverted;
                                  LTArray[b].ConvertedAccesibleKG := LTArray[b].AccesibleStock * FractionConverted;
                                  LTArray[b].ConvertedInaccesibleKG := LTArray[b].InaccesibleStock * FractionConverted;
                                  ClearedKG := ConvertedKG * FractionCleared;
                                  LTArray[b].ReAllocatedKG := ConvertedKG - ClearedKG;
                                  SupplyKG := SupplyKG + ClearedKG;
                                end;

                              if SupplyKG > RemainReqKG then
                                SupplyKG := RemainReqKG;
                              RemainReqKG := RemainReqKG - SupplyKG; // reduce remaining requirements
                              WriteResult(BranchID, RegionID, ScenarioID, YearID, LARRBiomassSuppliesID, FuelRec.ID, bbFromLandClearance, SupplyKG); // supply from land clearance
                              WoodSumAvailKG := WoodSumAvailKG + SupplyKG;

                              // assign reallocated stocks to the new land type
                              for b := 0 to High(LTArray) do
                                if (LTArray[b].ReAllocatedKG > 0) then
                                  begin
                                    BX := _GetLTIndex(LTArray[b].LandTypeID);
                                    if LTBranchArray[BX].AreaConvertedHA <> 0 then
                                      for clt := 0 to High(LTArray) do
                                        if (not LTArray[clt].IsWoodlot) then
                                          begin
                                            LTArray[clt].AccesibleStock := LTArray[clt].AccesibleStock + (LTArray[clt].AccessFraction * LTArray[b].ReAllocatedKG * LTBranchArray[BX].AreaConvertedToHA[clt] / LTBranchArray[BX].AreaConvertedHA);
                                            LTArray[clt].InaccesibleStock := LTArray[clt].InaccesibleStock + ((1 - LTArray[clt].AccessFraction) * LTArray[b].ReAllocatedKG * LTBranchArray[BX].AreaConvertedToHA[clt] / LTBranchArray[BX].AreaConvertedHA);
                                          end;
                                  end;

                              // Decrease stocks by amount converted
                              for b := 0 to High(LTArray) do
                                begin
                                  LTArray[b].AccesibleStock := LTArray[b].AccesibleStock - LTArray[b].ConvertedAccesibleKG;
                                  LTArray[b].InaccesibleStock := LTArray[b].InaccesibleStock - LTArray[b].ConvertedInaccesibleKG;
                                end;

                              // Dispatch 2: Woodlot supplies
                              SupplyKG := 0;
                              for b := 0 to High(LTArray) do
                                if LTArray[b].IsWoodlot then
                                  SupplyKG := SupplyKG + LTArray[b].AvailableYield;
                              if SupplyKG > RemainReqKG then
                                SupplyKG := RemainReqKG;
                              RemainReqKG := RemainReqKG - SupplyKG;
                              // reduce remaining requirements
                              WriteResult(BranchID, RegionID, ScenarioID, YearID, LARRBiomassSuppliesID, FuelRec.ID, bbFromWoodlots, SupplyKG); // supply from woodlots (negative)
                              WoodSumAvailKG := WoodSumAvailKG + SupplyKG;

                              // Dispatch 3: Accesible sustainable yields
                              SupplyKG := 0;
                              for b := 0 to High(LTArray) do
                                if not LTArray[b].IsWoodlot then
                                  SupplyKG := SupplyKG + LTArray[b].AccesibleAnnIncrement;
                              if SupplyKG <= 0 then
                                begin
                                  UtilizedRatio := 0;
                                  SupplyKG := 0;
                                end
                              else if SupplyKG >= RemainReqKG then
                                begin
                                  UtilizedRatio := RemainReqKG / SupplyKG;
                                  SupplyKG := RemainReqKG;
                                  RemainReqKG := 0;
                                end
                              else
                                begin
                                  UtilizedRatio := 1;
                                  RemainReqKG := RemainReqKG - SupplyKG;
                                end;
                              // Increment the stocks based on any uncut sustainable yield
                              for b := 0 to High(LArray) do
                                if not LTArray[b].IsWoodlot then
                                  LTArray[b].AccesibleStock := LTArray[b].AccesibleStock + (LTArray[b].AccesibleAnnIncrement * (1 - UtilizedRatio));

                              WriteResult(BranchID, RegionID, ScenarioID, YearID, LARRBiomassSuppliesID, FuelRec.ID, bbFromYields, SupplyKG); // supply from sustainable yields
                              WoodSumAvailKG := WoodSumAvailKG + SupplyKG;
                            end;
                        end; // not biomass

                      // Dispatch 4:  Imports
                      if FuelTypeID in [WoodFuelType] then
                        SumAvailGJ := WoodSumAvailKG * CalcData.FuelConvUnits(KilogrammesUnit, GigajoulesUnit, FuelID)
                      else if not (FuelRec.FuelTypeID in SecondaryFuelTypes) then
                        SumAvailGJ := GetResult(BranchID, RSCMaxProductionID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RSCMaxProductionID)
                      else
                        SumAvailGJ := 0;

                      if (FuelTypeID in FossilResourceTypes) then
                        begin
                          // Find the previous result year so additions (here) and depletion (below) can be
                          // integrated across the gap when WriteResultsEvery > 1 - results are only calculated
                          // at write years, so the intervening years' flows would otherwise be lost. At
                          // single-year resolution PrevResultYear = YearID-1 and both reduce exactly to the
                          // original per-year behavior. CGH 2026-06-30
                          PrevResultYear := YearID - 1;
                          PrevResultYear := PriorResultYear(PrevResultYear);
                          if YearID > gl.BaseYear then
                            begin
                              // Additions data is defined for every year, so sum the actual per-year values
                              // across the gap (exact, not interpolated).
                              AddStock := 0;
                              for ty := PrevResultYear + 1 to YearID do
                                AddStock := AddStock + GetResult(BranchID, RscAdditionsID, RegionID, ScenarioID, ty);
                              AddStock := AddStock * GetPutConvFactor(BranchID, RscStockID);
                              RemainingStockGJ[RegionRecord.UsedIndex, UsedIndex] := RemainingStockGJ[RegionRecord.UsedIndex, UsedIndex] + AddStock;
                            end;
                          SumAvailGJ := Min(SumAvailGJ, RemainingStockGJ[RegionRecord.UsedIndex, UsedIndex]);
                        end;

                      IndigProdGJ := 0;
                      if FuelTypeID in ResourceFuelTypes then
                        begin
                          if SumAvailGJ = 0 then
                            IndigProdGJ := 0
                          else if SumAvailGJ < FuelResults[UX].IndigReqGJ then
                            IndigProdGJ := SumAvailGJ
                          else
                            IndigProdGJ := FuelResults[UX].IndigReqGJ;
                          if IndigProdGJ < 0 then
                            IndigProdGJ := 0;
                        end;

                      // this is where fossil stock gets decremented
                      if (FuelTypeID in FossilResourceTypes) then
                        begin
                          if (YearID >= gl.FirstDepletionYear) then
                            begin
                              // Trapezoidal integration of indigenous production across the gap since the previous
                              // result year, so reserves deplete correctly even when WriteResultsEvery > 1 (the
                              // stock conceptually still decrements every year, just summed across the gap here).
                              // ProdPrev is the stored production at the previous result year; production isn't
                              // computed at intervening years, so it is linearly interpolated between the two
                              // result years. At single-year resolution (IntervalYrs = 1) this reduces exactly to
                              // subtracting this year's production. CGH 2026-06-30
                              if (YearID <= gl.BaseYear) or (PrevResultYear + 1 < gl.FirstDepletionYear) then
                                begin
                                  // Base year, or depletion begins strictly inside this gap (more than one year past
                                  // PrevResultYear): no single earlier rate spans the whole set of depleting years, so
                                  // deplete the qualifying years at this year's production rate. CGH 2026-06-30
                                  FirstDeplYear := PrevResultYear + 1;
                                  if FirstDeplYear < gl.FirstDepletionYear then
                                    FirstDeplYear := gl.FirstDepletionYear;
                                  if YearID <= gl.BaseYear then
                                    nDeplYears := 1
                                  else
                                    nDeplYears := YearID - FirstDeplYear + 1;
                                  if nDeplYears < 1 then
                                    nDeplYears := 0;
                                  DepletionGJ := IndigProdGJ * nDeplYears;
                                end
                              else
                                begin
                                  IntervalYrs := YearID - PrevResultYear;
                                  // ProdPrev = indigenous production at the previous result year. For a skipped
                                  // scenario's first projection interval the previous result year is a Current
                                  // Accounts year; reading it back from S1 mid-calc returns 0 on small models, so use
                                  // the boundary-production snapshot S1 captured instead. CGH 2026-06-30
                                  if ScenarioSkipsCAYears(ScenarioID) and (PrevResultYear < gl.FirstScenarioYear) and (RegionRecord.UsedIndex <= High(CABoundaryProdGJ)) and (UsedIndex <= High(CABoundaryProdGJ[RegionRecord.UsedIndex])) then
                                    ProdPrev := CABoundaryProdGJ[RegionRecord.UsedIndex, UsedIndex]
                                  else
                                    ProdPrev := ReadResult(BranchID, RegionID, ScenarioID, PrevResultYear, RSCIndigProductionID, FuelID, -1);
                                  // sum of the linearly-interpolated annual production for the IntervalYrs years
                                  // after PrevResultYear up to and including YearID (a trapezoid of the annual series)
                                  DepletionGJ := (IntervalYrs * ProdPrev) + ((IndigProdGJ - ProdPrev) * (IntervalYrs + 1) / 2);
                                end;
                              RemainingStockGJ[RegionRecord.UsedIndex, UsedIndex] := RemainingStockGJ[RegionRecord.UsedIndex, UsedIndex] - DepletionGJ;
                            end;
                          // While calculating Current Accounts, capture this fuel's production so a skipped scenario
                          // can use it as the boundary ProdPrev above. The last CA write year overwrites, leaving the
                          // boundary-year value. CGH 2026-06-30
                          if IsCA(ScenarioID) and (RegionRecord.UsedIndex <= High(CABoundaryProdGJ)) and (UsedIndex <= High(CABoundaryProdGJ[RegionRecord.UsedIndex])) then
                            CABoundaryProdGJ[RegionRecord.UsedIndex, UsedIndex] := IndigProdGJ;
                          if RemainingStockGJ[RegionRecord.UsedIndex, UsedIndex] < 0 then
                            RemainingStockGJ[RegionRecord.UsedIndex, UsedIndex] := 0;
                          // Reserves are now tracked correctly across every result year (depletion is integrated
                          // over the WriteResultsEvery gap above), so store the result for all scenarios at every
                          // result year rather than only at single-year resolution / Current Accounts. CGH 2026-06-30
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCResourceStockResultID, FuelID, -1, RemainingStockGJ[RegionRecord.UsedIndex, UsedIndex]);
                        end;

                      if (IndigProdGJ + smallnumber) < FuelResults[UX].IndigReqGJ then
                        begin
                          FuelResults[UX].ImportReqGJ := FuelResults[UX].ImportReqGJ + (FuelResults[UX].IndigReqGJ - IndigProdGJ);
                          FuelResults[UX].IndigReqGJ := IndigProdGJ;
                        end;
                      if (gl.NumCalcRegions > 1) and GetRegionalTradeAllowed(ScenarioID) and FuelRec.TradedInArea and (not GetAllTransformationOptimized(ScenarioID)) then
                        begin
                          InAreaFrac := GetResult(BranchID, RscInAreaImportFractionID, RegionID, ScenarioID, YearID) / 100;
                          ExportResults[UX].OneRegionExtraExportRequirementsGJ := (FuelResults[UX].ImportReqGJ * InAreaFrac); // extra exports caused by import requirements in this region only
                        end
                      else
                        InAreaFrac := 0;
                      PrevInAreaImportsGJ := FuelResults[UX].InAreaImportsGJ;
                      RemainImportsGJ := FuelResults[UX].ImportReqGJ - PrevInAreaImportsGJ;
                      WithinAreaImportsGJ := PrevInAreaImportsGJ + (RemainImportsGJ * InAreaFrac);
                      // #233 Part 2: NEMO transmission is only built for full energy-system-optimization scenarios,
                      // which take the optimization branch above; this resource in-area-trade accounting handles the
                      // non-optimized / partial-optimization case only, so no transmission override is applied here.
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCImportResultID, FuelID, WithinAreaID, WithinAreaImportsGJ);
                      if UnmetReqRule = RQMImports then
                        begin
                          UnmetDemandGJ := 0;
                          BeyondAreaImportsGJ := RemainImportsGJ * (1 - InAreaFrac);
                        end
                      else
                        begin
                          BeyondAreaImportsGJ := 0;
                          UnmetDemandGJ := RemainImportsGJ * (1 - InAreaFrac);
                          // Only the beyond-area shortfall goes unmet under this rule. The within-area imports
                          // written just above were still supplied, so the region still pays for them and they
                          // still count towards its primary supply; zeroing the lot dropped them from both while
                          // still reporting them as received. CGH 2026-09-01
                          FuelResults[UX].ImportReqGJ := WithinAreaImportsGJ;
                        end;
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCImportResultID, FuelID, BeyondAreaID, BeyondAreaImportsGJ);
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCExportResultID, FuelID, WithinAreaID, FuelResults[UX].InAreaExportRequirementsGJ);

                      // Only the beyond-area share is REPORTED as an export beyond the area, but ExportReqGJ
                      // itself now keeps the total. A region earns its export benefit on everything it ships,
                      // whether the buyer is the next region or the wider world - the same basis on which it is
                      // already charged for everything it buys - and its primary supply has to lose the whole
                      // amount, because all of it physically left. Netting the within-area share out of
                      // ExportReqGJ credited the seller nothing while still charging the buyer, and left the
                      // area total counting the traded fuel on both sides. The optimization arm above already
                      // keeps the total; this brings simulation into line with it. CGH 2026-09-01
                      BeyondAreaExportsGJ := FuelResults[UX].ExportReqGJ - FuelResults[UX].InAreaExportRequirementsGJ;
                      if BeyondAreaExportsGJ < 0 then
                        BeyondAreaExportsGJ := 0;
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCExportResultID, FuelID, BeyondAreaID, BeyondAreaExportsGJ);

                      // Dispatch 5: IF is wood then do final stock cutting and add to indig prod here
                      if gl.LandUseModeling and ByLandType and IsWood then
                        begin
                          FCFacGJtoKG := CalcData.FuelConvUnits(GigajoulesUnit, KilogrammesUnit, FuelID);
                          RemainReqKG := UnmetDemandGJ * FCFacGJtoKG;
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, LARRBiomassSuppliesID, FuelRec.ID, bbImportedWithinArea, WithinAreaImportsGJ * FCFacGJtoKG);
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, LARRBiomassSuppliesID, FuelRec.ID, bbImportedBeyondArea, BeyondAreaImportsGJ * FCFacGJtoKG);
                          SupplyKG := 0;
                          if RemainReqKG > 0 then
                            begin
                              for CutOrd := 1 to MaxCuttingOrder do
                                begin
                                  for b := 0 to High(LTArray) do
                                    if (not LTArray[b].IsWoodlot) and (LTArray[b].CuttingOrder = CutOrd) then
                                      SupplyKG := SupplyKG + (LTArray[b].AccesibleStock - LTArray[b].MinAccesibleStock); // dont cut beyond the minimum
                                  if SupplyKG <= 0 then
                                    begin
                                      StockCutRatio := 0;
                                      SupplyKG := 0;
                                    end
                                  else if SupplyKG >= RemainReqKG then
                                    begin
                                      StockCutRatio := RemainReqKG / SupplyKG;
                                      SupplyKG := RemainReqKG;
                                      RemainReqKG := 0;
                                    end
                                  else
                                    // not enough to meet req but use all stock
                                    begin
                                      StockCutRatio := 1; // cut all of it
                                      RemainReqKG := RemainReqKG - SupplyKG;
                                    end;
                                  // Remove that amount of stocks from each land type
                                  for b := 0 to High(LArray) do
                                    if (not LTArray[b].IsWoodlot) and (LTArray[b].CuttingOrder = CutOrd) then
                                      LTArray[b].AccesibleStock := LTArray[b].AccesibleStock * (1 - StockCutRatio);
                                  if RemainReqKG <= 0 then
                                    // break out if all req met - no need to use next order
                                    Break;
                                end;
                              // Dont let stocks grow above max stocks - throw away anything extra
                              for b := 0 to High(LArray) do
                                if not LTArray[b].IsWoodlot then
                                  begin
                                    if LTArray[b].AccesibleStock > LTArray[b].MaxAccesibleStock then
                                      LTArray[b].AccesibleStock := LTArray[b].MaxAccesibleStock;
                                    if LTArray[b].InaccesibleStock > LTArray[b].MaxInaccesibleStock then
                                      LTArray[b].InaccesibleStock := LTArray[b].MaxInaccesibleStock;
                                  end;
                            end;
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, LARRBiomassSuppliesID, FuelRec.ID, bbFromStocks, SupplyKG); // supply from stocks

                          for b := 0 to High(LArray) do
                            begin
                              WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRStocksID, FuelRec.ID, ACAccesible, LTArray[b].AccesibleStock);
                              WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRStocksID, FuelRec.ID, ACInaccesible, LTArray[b].InaccesibleStock);
                              WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRAnnualIncrementID, FuelRec.ID, ACAccesible, LTArray[b].AccesibleAnnIncrement);
                              WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRAnnualIncrementID, FuelRec.ID, ACInaccesible, LTArray[b].InaccesibleAnnIncrement);

                              if LTArray[b].AccesibleAreaHA = 0 then
                                UnitStockAccesibleKG := 0
                              else
                                UnitStockAccesibleKG := LTArray[b].AccesibleStock / LTArray[b].AccesibleAreaHA; // T/Ha

                              if LTArray[b].InaccesibleAreaHA = 0 then
                                UnitStockInaccesibleKG := 0
                              else
                                UnitStockInaccesibleKG := LTArray[b].InaccesibleStock / LTArray[b].InaccesibleAreaHA;

                              WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRUnitStocksID, FuelRec.ID, ACAccesible, UnitStockAccesibleKG);
                              WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRUnitStocksID, FuelRec.ID, ACInaccesible, UnitStockInaccesibleKG);
                              if LTArray[b].AccesibleAreaHA = 0 then
                                UnitIncrementAccesibleKG := 0
                              else
                                UnitIncrementAccesibleKG := LTArray[b].AccesibleAnnIncrement / LTArray[b].AccesibleAreaHA; // T/Ha
                              if LTArray[b].InaccesibleAreaHA = 0 then
                                UnitIncrementInaccesibleKG := 0
                              else
                                UnitIncrementInaccesibleKG := LTArray[b].InaccesibleAnnIncrement / LTArray[b].InaccesibleAreaHA;

                              WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRUnitIncrementID, FuelRec.ID, ACAccesible, UnitIncrementAccesibleKG);
                              WriteResult(LTArray[b].BranchID, RegionID, ScenarioID, YearID, LARRUnitIncrementID, FuelRec.ID, ACInaccesible, UnitIncrementInaccesibleKG);
                            end;
                          // Add wood stock cut to IndigProd
                          SupplyGJ := SupplyKG / FCFacGJtoKG;
                          IndigProdGJ := IndigProdGJ + SupplyGJ;
                          UnmetDemandGJ := UnmetDemandGJ - SupplyGJ;
                          if UnmetDemandGJ < 0 then
                            UnmetDemandGJ := 0;
                          WriteResult(BranchID, RegionID, ScenarioID, YearID, LARRBiomassSuppliesID, FuelRec.ID, bbUnmet, UnmetDemandGJ * FCFacGJtoKG);
                        end; // end of special wood stock cutting calcs
                      FuelResults[UX].IndigProdGJ := IndigProdGJ;
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCIndigProductionID, FuelRec.ID, -1, FuelResults[UX].IndigProdGJ);
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCUnmetDemandID, FuelID, -1, UnmetDemandGJ);
                      TotPrimSupplyGJ := FuelResults[UX].IndigProdGJ + FuelResults[UX].ImportReqGJ - FuelResults[UX].ExportReqGJ + FuelResults[UX].StockChangeGJ;
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCPrimarySupplyID, FuelID, RPSProduction, FuelResults[UX].IndigProdGJ);
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCPrimarySupplyID, FuelID, RPSImports, FuelResults[UX].ImportReqGJ);
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCPrimarySupplyID, FuelID, RPSExports, -FuelResults[UX].ExportReqGJ);
                      if (gl.ShowStatDiffs) then
                        WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCPrimarySupplyID, FuelID, RPSStockChange, FuelResults[UX].StockChangeGJ);
                      // #356: the same components reported above - stock change included only when it
                      // is written, otherwise the time-sliced total exceeds the annual one.
                      if gl.ShowStatDiffs then
                        _WriteTimeSlicedPrimarySupply(FuelID, UX, FuelResults[UX].IndigProdGJ + FuelResults[UX].ImportReqGJ - FuelResults[UX].ExportReqGJ + FuelResults[UX].StockChangeGJ)
                      else
                        _WriteTimeSlicedPrimarySupply(FuelID, UX, FuelResults[UX].IndigProdGJ + FuelResults[UX].ImportReqGJ - FuelResults[UX].ExportReqGJ);
                      TotPrimRequirementsGJ := TotPrimSupplyGJ + UnmetDemandGJ;
                      // Primary Requirements was listed as a result but never written, so it read zero everywhere:
                      // what the area needs of the fuel, the primary supply plus what stays unmet. CGH 2026-12-18
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCIndigRequirementsResultID, FuelID, -1, TotPrimRequirementsGJ);
                      if abs(TotPrimRequirementsGJ) > verytinynum then
                        WriteResult(BranchID, RegionID, ScenarioID, YearID, RSCSelfSufficiencyID, FuelID, -1, 100 * IndigProdGJ / TotPrimRequirementsGJ);
                      SSProdGJ[f] := IndigProdGJ;
                      SSReqGJ[f] := TotPrimRequirementsGJ;
                      SSCatID[f] := GetParentID(BranchID);
                    end; // simulation

                  if gl.EnableExtractionAccounts then
                    _CalcExtractionEmissions(BranchID, FuelRec, IndigProdGJ);

                  // do resource cost calculations
                  if OKtoSaveCosts(BeyondLastModIndex) and OKToSaveYearCosts(YearID) then
                    begin
                      TheCost := GetResult(BranchID, RscIndigCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RscIndigCostID);
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, SocialCostID, RSCIndigCostDimID, CostDomesticID, IndigProdGJ * TheCost);
                      TheCost := UnmetDemandGJ * GetResult(BranchID, RscUnmetCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RscUnmetCostID);
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, SocialCostID, RscUnmetDemandCostDimID, CostDomesticID, TheCost);
                      TheCost := GetResult(BranchID, RscImportCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RscImportCostID);
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, SocialCostID, RSCImportCostDimID, CostForeignID, FuelResults[UX].ImportReqGJ * TheCost);
                      TheCost := -GetResult(BranchID, RscExportCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RscExportCostID);
                      WriteResult(BranchID, RegionID, ScenarioID, YearID, SocialCostID, RSCExportCostDimID, CostForeignID, FuelResults[UX].ExportReqGJ * TheCost);
                    end;
                end;
            end;
        end;
    // Self-sufficiency at Primary, Secondary and Resources. A result at a category is the sum of the
    // results at the branches below it, which for a percentage gave the fuels' percentages added
    // together (300% at Resources in Freedonia). Each category therefore gets, per fuel, the difference
    // between the fuel's share of the category's ratio and what is already counted below it, so that the
    // sum comes out as production divided by requirements for the category as a whole, and a chart by
    // fuel shows what each fuel contributes. The fuels' own results are unchanged. CGH 2026-12-18
    SSAllReqGJ := 0;
    for f := 0 to High(ResourceFuels) do
      if SSCatID[f] <> -1 then
        SSAllReqGJ := SSAllReqGJ + SSReqGJ[f];
    for f := 0 to High(ResourceFuels) do
      if SSCatID[f] <> -1 then
        begin
          if abs(SSReqGJ[f]) > verytinynum then
            SSOwnPct := 100 * SSProdGJ[f] / SSReqGJ[f]
          else
            SSOwnPct := 0;
          SSCatPct := SSOwnPct;
          if SSCatID[f] <> ResourceBranchID then
            begin
              SSCatReqGJ := 0;
              for ff := 0 to High(ResourceFuels) do
                if SSCatID[ff] = SSCatID[f] then
                  SSCatReqGJ := SSCatReqGJ + SSReqGJ[ff];
              if abs(SSCatReqGJ) > verytinynum then
                SSCatPct := 100 * SSProdGJ[f] / SSCatReqGJ
              else
                SSCatPct := 0;
              WriteResult(SSCatID[f], RegionID, ScenarioID, YearID, RSCSelfSufficiencyID, ResourceFuels[f].FuelID, -1, SSCatPct - SSOwnPct);
            end;
          if abs(SSAllReqGJ) > verytinynum then
            SSAllPct := 100 * SSProdGJ[f] / SSAllReqGJ
          else
            SSAllPct := 0;
          WriteResult(ResourceBranchID, RegionID, ScenarioID, YearID, RSCSelfSufficiencyID, ResourceFuels[f].FuelID, -1, SSAllPct - SSCatPct);
        end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Sets the remaining stock of each non-renewable resource at the start of the calculation, from
//  the base year reserves or, for a scenario that reuses Current Accounts results, from what was
//  left at the end of the Current Accounts years.
// -------------------------------------------------------------------------------------------------
procedure GetBaseYearStocks;

var
  RArray: array [0 .. 1] of TIntegerArray;
  CFac: double;
  TheIndex, r, res, i, BranchID, FuelID, FuelIndex, FuelTypeID, BoundaryYear: integer;
  SkipCA: boolean;

begin
  if not gl.ShowTransformation then
    exit
  else
    begin
      // Phase 2 (calculate-CA-once): a scenario that skips the CA years cannot march the stock down from
      // the base year, so seed RemainingStockGJ from the depleted stock S1 stored at the last Current
      // Accounts write year (largest write year < gl.FirstScenarioYear). CGH 2026-06-27
      SkipCA := ScenarioSkipsCAYears(gl.CalcScenarioID);
      BoundaryYear := gl.FirstScenarioYear - 1;
      while (BoundaryYear > gl.BaseYear) and (not IsResultYear(BoundaryYear)) do
        Dec(BoundaryYear);
      // When Current Accounts itself is calculating, (re)allocate the boundary-production snapshot so it can
      // be filled in as S1 computes each CA write year (last write year = the boundary). Non-CA scenarios
      // leave it intact so they can read it. CGH 2026-06-30
      if IsCA(gl.CalcScenarioID) then
        begin
          SetLength(CABoundaryProdGJ, 0);
          SetLength(CABoundaryProdGJ, Length(UsedRegionArray), Length(UsedFuelArray));
        end;
      TheIndex := GetBranch(ResourceBranchID).Index;
      Assert(Length(BranchArray[TheIndex].ChildID) = 2, 'Resources branch does not have two sub categories');
      SetLength(RemainingStockGJ, 0);
      SetLength(RemainingStockGJ, Length(UsedRegionArray), Length(UsedFuelArray));
      for r := 0 to High(UsedRegionArray) do
        for i := 0 to High(UsedFuelArray) do
          RemainingStockGJ[r, i] := 0;
      RArray[0] := GetChildIDArray(BranchArray[TheIndex].ChildID[0]);
      RArray[1] := GetChildIDArray(BranchArray[TheIndex].ChildID[1]);
      for res := 0 to 1 do
        for i := 0 to High(RArray[res]) do
          begin
            BranchID := RArray[res, i];
            FuelID := StaticGetExpressionI(BranchID, ResourceDataFuelID);
            FuelTypeID := GetFuel(FuelID).FuelTypeID;
            if FuelTypeID in FossilResourceTypes then
              begin
                FuelIndex := GetFuel(FuelID).UsedIndex;
                CFac := GetPutConvFactor(BranchID, RscStockID);
                for r := 0 to High(UsedRegionArray) do
                  if SkipCA then
                    begin
                      // Seed from S1's boundary fossil stock, snapshotted in memory right after the CA calc
                      // (SnapshotCABoundaryStock). This is robust mid-calc, unlike a cross-scenario bin read.
                      // Fall back to S1's stored result if the snapshot isn't available (e.g. CA was not
                      // recalculated this session).
                      if (r <= High(CABoundaryStockGJ)) and (FuelIndex <= High(CABoundaryStockGJ[r])) then
                        RemainingStockGJ[r, FuelIndex] := CABoundaryStockGJ[r, FuelIndex]
                      else
                        RemainingStockGJ[r, FuelIndex] := ReadResult(BranchID, UsedRegionArray[r], CurrentAccountsID, BoundaryYear, RSCResourceStockResultID, FuelID, -1);
                    end
                  else
                    RemainingStockGJ[r, FuelIndex] := GetResult(BranchID, RscStockID, UsedRegionArray[r], CurrentAccountsID, gl.BaseYear) * CFac;
              end;
          end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  After Current Accounts is calculated, keeps the remaining stock of each resource at its last
//  year, for the scenarios that start from there.
// -------------------------------------------------------------------------------------------------
procedure SnapshotCABoundaryStock;
// Phase 2 (calculate-CA-once): called right after the Current Accounts (S1) calc to capture its remaining
// fossil stock [region,fuel] at the last CA year. Scenarios that skip the CA years seed RemainingStockGJ
// from this snapshot (see GetBaseYearStocks). Kept in memory because a cross-scenario bin read is
// unreliable mid-calc for small all-in-memory models, where S1's results aren't on disk yet. CGH 2026-06-30
var
  r, i: integer;

begin
  SetLength(CABoundaryStockGJ, 0);
  SetLength(CABoundaryStockGJ, Length(RemainingStockGJ));
  for r := 0 to High(RemainingStockGJ) do
    begin
      SetLength(CABoundaryStockGJ[r], Length(RemainingStockGJ[r]));
      for i := 0 to High(RemainingStockGJ[r]) do
        CABoundaryStockGJ[r, i] := RemainingStockGJ[r, i];
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Before a calculation, checks that load shapes and module outputs are set up consistently, for
//  example that the fuels of a module with a load curve all have load shapes, and that an optimized
//  useful energy demand has technologies below it.
// -------------------------------------------------------------------------------------------------
procedure CheckLoadShapesandOutputs(ScenarioID, OptModuleID: integer);

var
  CatBranch, Branch: TBranchdata;
  ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID,
  ErrYear, ModuleID, m, i, o, s, r, OutputID, FuelID, ShapeType1, ShapeType2: integer;
  OutArray, ModuleIDArray, OptDMDCatArray: TIntegerArray;
  HasLoadShape, FirstFuel, FirstHasShape: boolean;
  FuelRec: TFuelRecord;

begin
  if gl.ShowLoadShapes then
    begin
      ErrYear := iiF(IsCA(ScenarioID), gl.BaseYear, gl.FirstScenarioYear);
      ModuleIDArray := GetChildIDArray(TransformationBranchID);
      for m := 0 to High(ModuleIDArray) do
        begin
          ModuleID := ModuleIDArray[m];
          if BranchExists(ModuleID) and (not GetBranch(ModuleID).LSimple) then
            begin
              GetProcessOutputCategoryID(ModuleID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID);
              OutArray := GetChildIDArray(OutputCategoryID);
              FirstFuel := true;
              for o := 0 to High(OutArray) do
                begin
                   OutputID := OutArray[o];
                   if BranchExists(OutputID) then
                     begin
                       FuelID := CalcData.GetFuelIDFromBranchID(OutputID);
                       FuelRec := GetFuel(FuelID);
                       if FirstFuel then
                         begin
                           FirstHasShape := FuelRec.HasLoadShape;
                           FirstFuel := false;
                         end
                       else
                         begin
                            //This may be overly conservative but best to be safe..
                            if FuelRec.HasLoadShape <> FirstHasShape then
                              begin
                                if OptModuleID  = 0 then
                                  AddDiagNosticMessage(ModuleID, -1, FirstRegionID, ScenarioID, ErrYear, cmtWarning, _('Load shapes applied to only some of the module''s output fuels. This is OK in simulation scenarios, but is not allowed in optimization scenarios.'))
                                else
                                  RaiseLPError(ModuleID, FirstRegionID, ScenarioID, ErrYear, -1, 0,
                                  _('Load shapes applied to only some of the module''s output fuels. This is OK in simulation scenarios, but is not allowed in optimization scenarios.'), _('You can specify which fuels have load shapes in the General:Fuels Screen.'), false, false);
                              end;
                         end;

                     end;
                end;
            end;
        end;

      // An optimized useful energy demand becomes a fuel of its own in NEMO, met by the
      // technologies below it. With no technologies there is nothing to meet it and nothing to
      // decide whether it can be time sliced, and the run would fail obscurely much later while
      // writing or solving. Stop here instead. Bug #347. CGH 2026-08-21
      OptDMDCatArray := CalcData.GetOptimizedDemandBranches(OptModuleID <> -1, ScenarioID, true);
      for i := 0 to High(OptDMDCatArray) do
        begin
          Branch := GetBranch(OptDMDCatArray[i]);
          if Length(Branch.ChildID) = 0 then
            RaiseLPError(Branch.BranchID, FirstRegionID, ScenarioID, ErrYear, DMDUsefulEnergyIntensityID, 0,
              Format(_('Useful energy demand "%s" has no technologies below it.'), [Branch.Name]),
              _('An optimized useful energy demand must have at least one technology branch below it to meet the demand.'),
              true, false);
          // Catches models that already carry ShapeNone here - it is no longer offered and is
          // refused on entry, but neither of those reaches an expression stored earlier or
          // written by a script. It silently zeroes the demand, so stop rather than mislead.
          // Bug #347. CGH 2026-08-21
          if GetShapeFromExpression(Branch.BranchID, DMDLoadShapeID, FirstRegionID, ScenarioID, ShapeType1) = YearlyShapeNone then
            RaiseLPError(Branch.BranchID, FirstRegionID, ScenarioID, ErrYear, DMDLoadShapeID, 0,
              Format(_('Load shape "ShapeNone" is no longer allowed at "%s".'), [Branch.Name]),
              _('Whether a useful energy demand is time sliced is decided by the fuels below it - it is time sliced only when every one of those fuels has a load shape. To stop this demand being time sliced, clear "Has Load Shape" for a fuel below this branch. Otherwise give a load shape here.'),
              true, false);
        end;

      CatBranch := GetBranch(LoadShapesBranchID);
      for i := 0 to High(CatBranch.ChildID) do
        begin
          Branch := GetBranch(CatBranch.ChildID[i]);
          FuelID := CalcData.GetFuelIDFromBranchID(CatBranch.ChildID[i]);
          FuelRec := GetFuel(FuelID);
          for s := 0 to High(ScenarioArray) do
            if ScenarioArray[s].IncludeInResults or (IsCA(ScenarioArray[s].ID)) then
              begin
                GetShapeFromExpression(Branch.BranchID, LShpSystemYearlyShapeID, FirstRegionID, ScenarioArray[s].ID, ShapeType1);
                for r := 0 to High(UsedRegionArray) do
                  if (not (UsedRegionArray[r] = FirstRegionID)) and FastIsBranchVisible(Branch.BranchID, UsedRegionArray[r]) then
                    begin
                      GetShapeFromExpression(Branch.BranchID, LShpSystemYearlyShapeID, UsedRegionArray[r], ScenarioArray[s].ID, ShapeType2);
                      if ((ShapeType1 = YearlyShapeFromDemand) or (ShapeType2 = YearlyShapeFromDemand)) and (ShapeType1 <> ShapeType2) then
                        RaiseLPError(Branch.BranchID, UsedRegionArray[r], ScenarioArray[s].ID, gl.BaseYear, LShpSystemYearlyShapeID, 0,
                        Format(_('Invalid System Load Shape for Fuel "%s"'),[FuelRec.Name]),
                        _('When using the "ShapeFromDemand" method, you must apply it across all of the calculated regions in a scenario.'),
                        true, false)
                    end;
              end;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Checks, for one region, how the Transformation modules connect: that every process has an output
//  fuel, that output fuels are not duplicated where that is not allowed, and that no module
//  consumes a fuel that is only produced by a module calculated before it.
// -------------------------------------------------------------------------------------------------
procedure CheckConnections(RegionID: integer);

var
  MaxIndex, rc, OutputID, BranchID, ProcessID, FuelType, oFuelID, FuelID, ipos, i, f, ifi, ofi, M, ModuleID: integer;
  FirstProdMod, InputFuels, OutputFuels, DMDFuelArray: TIntegerArray;
  AlreadyProduced: array of boolean;
  ModuleName: string;
  Q2: TnxQuery;
  // The auxiliary and feedstock fuel IDs of each module, read from the query ONCE
  // per call. Before 2026-10-22 the module loop below walked the whole query
  // again for every module, calling GetParentID four levels up on every row:
  // regions x modules x rows, 8.1 s of Africa 3.0's calculation for a check that
  // only ever produces a warning. The rows do not depend on the module or the
  // region, so one pass groups them and the loop reads its module's list.
  FuelsByModule: TDictionary<integer, TIntegerArray>;
  ModuleFuels: TIntegerArray;

begin

  begin
    Q2 := TnxQuery.Create(nil);
    FuelsByModule := TDictionary<integer, TIntegerArray>.Create;
    try
      rc := 0;
      for i := 0 to High(FuelArray) do
        if FuelArray[i].DemandFuel then
          Inc(rc);
      SetLength(DMDFuelArray, rc);
      SetLength(AlreadyProduced, rc);
      SetLength(FirstProdMod, rc);
      f := 0;
      for i := 0 to High(FuelArray) do
        if FuelArray[i].DemandFuel then
          begin
            DMDFuelArray[f] := FuelArray[i].ID;
            AlreadyProduced[f] := false;
            FirstProdMod[f] := 0;
            Inc(f);
          end;
      with Q2 do
        begin
          dataBase := CalcData.nxDatabase;
          SQL.Add('SELECT BranchID, Expression FROM StaticData');
          SQL.Add(Format('WHERE VariableID IN (%d, %d)', [AuxFuelID, FeedstockFuelID]));
          RequestLive := true;
          Open;
          first;
          while not eof do
            begin // look up 4 levels at moduleID
              BranchID := FieldByname(BranchIDString).AsInteger;
              if BranchExists(BranchID) then
                begin
                  ModuleID := GetParentID(BranchID, 4);
                  FuelID := SafeStrtoInt(FieldByname(ExpressionString).asString);
                  if (ModuleID > 0) and (FuelID >= 0) then
                    begin
                      if not FuelsByModule.TryGetValue(ModuleID, ModuleFuels) then
                        SetLength(ModuleFuels, 0);
                      AddToIntegerArray(ModuleFuels, FuelID);
                      FuelsByModule.AddOrSetValue(ModuleID, ModuleFuels);
                    end;
                end;
              next;
            end;
          Close;
        end;
      for M := 0 to gl.NumModules - 1 do
        begin
          ModuleID := StaticModuleData[M].ModuleID;
          if (ModuleID > 0) and FastIsBranchVisible(ModuleID, RegionID) then
            begin
              ModuleName := GetBranchName(ModuleID);
              ifi := 0;
              ofi := 0;
              SetLength(InputFuels, ifi);
              SetLength(OutputFuels, ofi);
              if StaticModuleData[M].IsSimple then
                begin
                  for i := 0 to StaticModuleData[M].NumProcesses - 1 do
                    begin
                      ProcessID := StaticModuleData[M].ProcessData[i].BranchID;
                      if FastIsBranchVisible(ProcessID, RegionID) then
                        begin
                          oFuelID := StaticModuleData[M].ProcessData[i].SimpleOutputFuelID;
                          if (oFuelID < 0) then
                            RaiseLPError(ProcessID, RegionID, CurrentAccountsID, gl.BaseYear, OutputShareID, 0, _('Output fuel not defined.'), '', false, false)
                          else if InIntegerArray(oFuelID, OutputFuels) then
                            RaiseLPError(ProcessID, RegionID, CurrentAccountsID, gl.BaseYear, OutputShareID, 0, Format(_('Two or more processes have output fuel "%s"'), [GetFuel(oFuelID).Name]), _('Duplicate output fuels not allowed in simple modules.'), false, false)
                          else
                            AddToIntegerArray(OutputFuels, oFuelID);
                        end;
                    end;
                end
              else // not simple
                begin
                  for i := 0 to StaticModuleData[M].NumOutputs - 1 do
                    begin
                      OutputID := StaticModuleData[M].OutputData[i].BranchID;
                      if FastIsBranchVisible(OutputID, RegionID) then
                        begin
                          oFuelID := StaticModuleData[M].OutputData[i].FuelID;
                          if (oFuelID < 0) then
                            RaiseLPError(OutputID, RegionID, CurrentAccountsID, gl.BaseYear, OutputShareID, 0, _('Output fuel not defined.'), '', false, false)
                          else
                            AddToIntegerArray(OutputFuels, oFuelID);
                        end;
                    end;
                end;
              // now add aux and feedstock fuels to list, in the query's row order as before
              if FuelsByModule.TryGetValue(ModuleID, ModuleFuels) then
                for f := 0 to High(ModuleFuels) do
                  begin
                    FuelID := ModuleFuels[f];
                    ipos := IsInArray(FuelID, DMDFuelArray);
                    if (ipos >= 0) and (ipos <= High(AlreadyProduced)) then
                      begin
                        FuelType := GetFuel(FuelID).FuelTypeID;
                        if (FuelType in SecondaryFuelTypes) then
                          if AlreadyProduced[ipos] then
                            if not StaticModuleData[M].AlreadyWarnModuleOutOfOrder then
                              begin
                                AddDiagNosticMessage(ModuleID, -1, RegionID, CurrentAccountsID, gl.BaseYear, cmtWarning, Format(_('Modules may be out of order. Fuel "%s" is consumed in module "%s" but produced by higher-up module "%s".'),
                                  [GetFuelName(FuelID), ModuleName, GetBranchName(FirstProdMod[ipos])]));
                                StaticModuleData[M].AlreadyWarnModuleOutOfOrder := true;
                              end;
                      end
                    else
                      begin
                        SetLength(DMDFuelArray, Length(DMDFuelArray) + 1);
                        DMDFuelArray[High(DMDFuelArray)] := FuelID;
                      end;
                    if not InIntegerArray(FuelID, InputFuels) then // IsInArray(FuelID, InputFuels) = -1 then
                      AddToIntegerArray(InputFuels, FuelID);
                  end;
              if not((ifi = 1) and (ofi = 1) and (InputFuels[0] = OutputFuels[0])) then
                begin
                  MaxIndex := High(OutputFuels);
                  if High(OutputFuels) > High(InputFuels) then
                    MaxIndex := High(InputFuels);
                  for i := 0 to MaxIndex do
                    if not(StaticModuleData[M].IsSimple and (InputFuels[i] = OutputFuels[i])) then
                      begin
                        ipos := IsInArray(OutputFuels[i], DMDFuelArray);
                        if (ipos >= 0) and (ipos <= High(AlreadyProduced)) then
                          begin
                            AlreadyProduced[ipos] := true;
                            FirstProdMod[ipos] := ModuleID;
                          end;
                      end;
                end;
            end;
        end;
    finally
      FuelsByModule.Free;
      Q2.free;
    end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Adds the statistical differences or the stock changes entered for each fuel to the fuel's
//  requirements for a region and year.
// -------------------------------------------------------------------------------------------------
procedure AddStatDiffs(RegionID, ScenarioID, YearID: integer; IsStatDiff: boolean; IsFinal: boolean = true);

var
  i, j, FuelIndex, BranchIndex, UnitID, FuelID: integer;
  StatDiffCatIDArray, StatDiffIDArray: TIntegerArray;
  theresult: double;
  DoIt, IsOK: boolean;
  RootID, VariableID, ResultID: integer;
  UnitRecord: TUnitRecord;
  FuelRecord: TFuelRecord;

begin
  SetLength(StatDiffIDArray, 0);
  SetLength(StatDiffCatIDArray, 0);

  begin
    if IsStatDiff then
      begin
        RootID := StatDiffBranchID;
        VariableID := StatDiffID;
        ResultID := StatDiffResultID;
      end
    else
      begin
        RootID := StockChangeBranchID;
        VariableID := StockChangeID;
        ResultID := StockChangeResultID;
      end;
    StatDiffCatIDArray := GetChildIDArray(RootID);
    for i := 0 to High(StatDiffCatIDArray) do
      begin
        StatDiffIDArray := GetChildIDArray(StatDiffCatIDArray[i]);
        for j := 0 to High(StatDiffIDArray) do
          begin
            if IsStatDiff then
              FuelID := StaticGetExpressionI(StatDiffIDArray[j], StatDiffFuelID)
            else
              FuelID := StaticGetExpressionI(StatDiffIDArray[j], StockChangeFuelID);
            BranchIndex := GetBranch(StatDiffIDArray[j]).Index;
            UnitID := BranchArray[BranchIndex].UnitID;
            UnitRecord := GetUnit(UnitID);
            FuelRecord := GetFuel(FuelID);
            theresult := GetResult(StatDiffIDArray[j], VariableID, RegionID, ScenarioID, YearID);
            if theresult <> 0 then
              begin
                case FuelRecord.StateID of
                  SolidState, LiquidState:
                    IsOK := (UnitRecord.UClassID in [ucEnergy, ucMass, ucVolume]);
                  GasState:
                    begin
                      if FuelRecord.Density > 0 then
                        IsOK := (UnitRecord.UClassID in [ucEnergy, ucMass, ucVolume])
                      else
                        IsOK := (UnitRecord.UClassID in [ucEnergy, ucVolume]);
                    end;
                else
                  IsOK := (UnitRecord.UClassID = ucEnergy);
                end;
                if not IsOK then
                  RaiseLPError(StatDiffIDArray[j], RegionID, ScenarioID, YearID, 0, 0, Format(_('Invalid unit "%s" for fuel %s.'), [UnitRecord.Name, FuelRecord.Name]), '', false, true);
                theresult := theresult * GetPutConvFactor(StatDiffIDArray[j], VariableID);
              end;
            WriteResult(RootID, RegionID, ScenarioID, YearID, ResultID, FuelID, -1, theresult);
            FuelIndex := GetFuel(FuelID).UsedIndex;
            if FuelIndex >= 0 then
              begin
                if IsStatDiff then
                  begin
                    FuelResults[FuelIndex].StatDiffGJ := FuelResults[FuelIndex].StatDiffGJ + theresult;
                    FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ + theresult
                  end
                else
                  begin
                    FuelResults[FuelIndex].StockChangeGJ := FuelResults[FuelIndex].StockChangeGJ + theresult;
                    FuelResults[FuelIndex].FuelRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ - theresult;
                  end;
              end
          end;
      end;
  end;
  SetLength(StatDiffIDArray, 0);
  SetLength(StatDiffCatIDArray, 0);
end;

// -------------------------------------------------------------------------------------------------
//  Makes the list of indicator branches to be calculated.
// -------------------------------------------------------------------------------------------------
procedure MakeIndicatorBranches;

var
  LN, BranchID, BranchType: integer;

begin
  with CalcData.MasterStructure do
    begin
      LN := 0;
      SetLength(IndicBranches, LN);
      first;
      while not eof do
        begin
          BranchID := FieldByname(BranchIDString).AsInteger;
          BranchType := GetBranch(BranchID).BranchType;
          if BranchType = BTypeIndicator then
            begin
              Inc(LN);
              SetLength(IndicBranches, LN);
              IndicBranches[LN - 1] := BranchID;
            end;
          next;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Makes the list of branches for non-energy sector effects, and stops the calculation if two
//  neighboring branches share a name.
// -------------------------------------------------------------------------------------------------
procedure MakeNonEnergyBranches;

var
  SecID, LN, BranchID, BranchType: integer;

begin
  with CalcData.MasterStructure do
    begin
      LN := 0;
      SetLength(NEBranches, 500);
      DisableControls;
      try
        first;
        while not eof do
          begin
            BranchID := FieldByname(BranchIDString).AsInteger;
            if BranchExists(BranchID) then
              begin
                BranchType := GetBranch(BranchID).BranchType;
                if (BranchType = BTypeNonEnergyCategory) then
                  begin
                    if DuplicateBranchName(BranchID) then
                      RaiseLPError(BranchID, FirstRegionID, CurrentAccountsID, gl.BaseYear, -1, 0, Format(_('Duplicate neighboring branch name: "%s".'), [GetBranchName(BranchID)]), '', false, true);
                  end
                else if BranchType = BTypeNonEnergy then
                  begin
                    Inc(LN);
                    if LN > Length(NEBranches) then
                      SetLength(NEBranches, LN + 100);
                    SetLength(NEBranches, LN);
                    NEBranches[LN - 1].BranchID := BranchID;
                    SecID := BranchID;
                    while (SecID <> 0) and (GetParentID(SecID, 2) <> NonEnergyBranchID) do
                      SecID := GetParentID(SecID);
                    NEBranches[LN - 1].SectorID := SecID;
                  end;
              end;
            next;
          end;
        SetLength(NEBranches, LN);
      finally
        EnableControls;
      end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Calculates the indicator branches of a scenario for every region and year and saves their values
//  as results.
// -------------------------------------------------------------------------------------------------
procedure CalcIndicators(const ScenarioID: integer);

var
  r, i, t, FirstYear, LastYear: integer;
  RegRec: TRegionRecord;
  ScenRec: TScenarioRecord;

begin
  ScenRec := GetScenario(ScenarioID);
  FirstYear := gl.BaseYear;
  LastYear := gl.EndYear;
  if IsCA(ScenarioID) then
    LastYear := gl.FirstScenarioYear - 1;
  for r := 0 to High(UsedRegionArray) do
    begin
      RegRec := GetRegion(UsedRegionArray[r]);
      if (not ScenRec.RegIsCalculated[r]) then
        begin
          gl.CalcRegionID := RegRec.ID;
          for i := 0 to High(IndicBranches) do
            if FastIsBranchVisible(IndicBranches[i], RegRec.ID) then
              begin
                for t := FirstYear to LastYear do
                  if IsResultYear(t) then
                    begin
                      gl.CalcYear := t;
                      CalcSaveDataAsResults(IndicBranches[i], -IndicatorID, ScenarioID, RegRec.ID, t);
                    end;
              end;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Calculates the emissions entered directly at the non-energy sector branches for one region and
//  year, and saves them with their global warming potentials, map values and externality costs.
// -------------------------------------------------------------------------------------------------
procedure CalcNonEnergy(RegionID, ScenarioID, YearID: integer);

var
  i, LastSector, CostUnitID, CostScale, LoadingUnitID, EffectUnitClass, DefaultEffectUnit: integer;
  TheCost, TheLoading, ExtCost: double;
  EffectRec: TEffectRecord;
  RegRec: TRegionRecord;
  BranchRec: TBranchdata;

begin
  with CalcData.MasterStructure do
    begin
      LastSector := -999;
      RegRec := GetRegion(RegionID);
      for i := 0 to High(NEBranches) do
        begin
          BranchRec := GetBranch(NEBranches[i].BranchID);
          if FastIsBranchVisible(BranchRec.BranchID, RegionID) then
            begin
              if (NEBranches[i].SectorID <> LastSector) and (GetParentID(NEBranches[i].SectorID, 2) = NonEnergyBranchID) then
                begin
                  LastSector := NEBranches[i].SectorID;
                  RefreshCalcDialog('', NEBranches[i].SectorID, YearID, RegionID, ScenarioID, false, false);
                end;
              if BranchRec.BranchType = BTypeNonEnergy then
                begin
                  TheLoading := GetResult(BranchRec.BranchID, NonEnergyPollutionID, RegionID, ScenarioID, YearID);
                  EffectRec := GetEffect(BranchRec.EffectID);
                  if (YearID = gl.BaseYear) and (EffectRec.ID <= 0) then
                    RaiseLPError(BranchRec.BranchID, RegionID, ScenarioID, YearID, NonEnergyPollutionID, 0, Format(_('Invalid effect (ID=%d) specified at non-energy branch.'), [EffectRec.ID]), '', false, true);
                  LoadingUnitID := EffectRec.UnitID;
                  EffectUnitClass := GetUnit(LoadingUnitID).UClassID;
                  DefaultEffectUnit := GetUnitClass(EffectUnitClass).DefaultUnitID;
                  if (YearID = gl.BaseYear) and (GetUnit(BranchRec.UnitID).UClassID <> EffectUnitClass) then
                    RaiseLPError(BranchRec.BranchID, RegionID, ScenarioID, YearID, NonEnergyPollutionID, 0, _('Invalid unit for non-energy branch.'), '', false, true);
                  TheLoading := TheLoading * CalcData.SameClassConvUnits(BranchRec.UnitID, DefaultEffectUnit) * DataScaleFactor(BranchRec.ScaleID);
                  NonOptimizedEmissions[EffectRec.UsedIndex, RegRec.UsedIndex, YearID - gl.BaseYear] := NonOptimizedEmissions[EffectRec.UsedIndex, RegRec.UsedIndex, YearID - gl.BaseYear] + TheLoading;
                  AllocateToMap(GeographicEnvironmentalLoadingsID, BranchRec.BranchID, RegionID, ScenarioID, YearID, -1, EffectRec.ID, TheLoading);
                  WriteResult(BranchRec.BranchID, RegionID, ScenarioID, YearID, EnvEmissionID, NonEnergyFuelID, EffectRec.ID, TheLoading, ESecCAPs);
                  if GWPArray[1, EffectRec.ID] <> 0 then
                    WriteResult(BranchRec.BranchID, RegionID, ScenarioID, YearID, EnvGWP100CO2ID, NonEnergyFuelID, EffectRec.ID, TheLoading * GWPArray[1, EffectRec.ID], ESecGWP100);
                  if GWPArray[0, EffectRec.ID] <> 0 then
                    WriteResult(BranchRec.BranchID, RegionID, ScenarioID, YearID, EnvGWP20CO2ID, NonEnergyFuelID, EffectRec.ID, TheLoading * GWPArray[0, EffectRec.ID], ESecGWP20);
                  if GWPArray[2, EffectRec.ID] <> 0 then
                    WriteResult(BranchRec.BranchID, RegionID, ScenarioID, YearID, EnvGWP500CO2ID, NonEnergyFuelID, EffectRec.ID, TheLoading * GWPArray[2, EffectRec.ID], ESecGWP500);
                  // Costs
                  if OKtoSaveCosts(BeyondLastModIndex) and OKToSaveYearCosts(YearID) then
                    begin
                      CostUnitID := StaticGetExpressionI(BranchRec.BranchID, NonEnergyCostUnitID);
                      CostScale := StaticGetExpressionI(BranchRec.BranchID, NonEnergyCostScaleID);
                      TheCost := DataScaleFactor(CostScale) * CalcData.SameClassConvUnits(CostUnitID, DollarsUnit) * GetResult(BranchRec.BranchID, NonEnergyCostID, RegionID, ScenarioID, YearID);
                      WriteResult(BranchRec.BranchID, RegionID, ScenarioID, YearID, SocialCostID, NonEnergySectorCostDimID, CostDomesticID, TheCost);
                      if gl.ExternalityCosts and NonZeroExternality(RegionID, EffectRec.ID) then
                        begin
                          ExtCost := GetExternalityCost(RegionID, ScenarioID, EffectRec.ID, YearID) * TheLoading;
                          WriteResult(BranchRec.BranchID, RegionID, ScenarioID, YearID, SocialCostID, EnvEffectCostDimID, CostDomesticID, ExtCost);
                        end;
                    end;
                end;
            end;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Stops the calculation if two neighboring Key Assumption branches share a name.
// -------------------------------------------------------------------------------------------------
procedure ScanKeyAssumptions;

var
  BranchID, BranchType: integer;

begin
  with CalcData.MasterStructure do
    begin
      first;
      while not eof do
        begin
          BranchType := FieldByname(BranchTypeString).AsInteger;
          BranchID := FieldByname(BranchIDString).AsInteger;
          if (BranchType = BTypeKeyAssumptionCategory) or (BranchType = BTypeKeyAssumption) then
            begin
              if DuplicateBranchName(BranchID) then
                RaiseLPError(BranchID, FirstRegionID, CurrentAccountsID, gl.BaseYear, -1, 0, Format(_('Duplicate neighboring branch name: %s'), [GetBranchName(BranchID)]), '', false, true);
            end;
          next;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Adds up, for one region and year, the requirements for fuels that were left unmet and the
//  production left over, and reports them as diagnostic messages.
// -------------------------------------------------------------------------------------------------
procedure FindUnmetRequirements(Iteration, RegionID, ScenarioID, YearID: integer; var TotalUnmet, TotalSurplus: double);

var
  i, BranchID, FuelIndex, FuelID, FuelType, ScaleIndex, UnmetReqRule: integer;
  ScaleFactor: double;
  themessage: string;

begin

  begin
    TotalUnmet := 0;
    TotalSurplus := 0;
    for i := 0 to High(ResourceFuels) do
      begin
        FuelID := ResourceFuels[i].FuelID;
        BranchID := ResourceFuels[i].BranchID;
        if BranchExists(BranchID) and FastIsBranchVisible(BranchID, RegionID) then
          begin
            UnmetReqRule := Trunc(GetResult(BranchID, RscUnmetRequirementsID, RegionID, ScenarioID, YearID));
            FuelType := ResourceFuels[i].FuelTypeID;
            FuelIndex := GetFuel(FuelID).UsedIndex;
            if FuelIndex >= 0 then
              begin
                FuelResults[FuelIndex].UnmetRequirementsGJ := 0;
                FuelResults[FuelIndex].SurplusRequirementsGJ := 0;
                if FuelResults[FuelIndex].FuelRequirementsGJ > smallnumber then
                  begin
                    if (FuelType in SecondaryFuelTypes) and (UnmetReqRule = RQMUpstream) and gl.CheckUnmet then
                      begin
                        FuelResults[FuelIndex].UnmetRequirementsGJ := FuelResults[FuelIndex].FuelRequirementsGJ;
                        TotalUnmet := TotalUnmet + FuelResults[FuelIndex].UnmetRequirementsGJ;
                        ScaleFactor := ReportScalefromfactor(FuelResults[FuelIndex].UnmetRequirementsGJ, ScaleIndex);
                        themessage := Format(_('%s %s GJ residual unmet requirements for %s (Iteration %d)'), [FloattoStrF((FuelResults[FuelIndex].UnmetRequirementsGJ) / ScaleFactor, fffixed, 15, 1), ReportScaleName(ScaleIndex, false), GetFuelName(FuelID), Iteration]);
                        AddDiagNosticMessage(BranchID, -1, RegionID, ScenarioID, YearID, cmtInformation, themessage);
                      end;
                  end
                else if (FuelResults[FuelIndex].FuelRequirementsGJ < -smallnumber) and gl.CheckSurplus then
                  begin
                    FuelResults[FuelIndex].SurplusRequirementsGJ := -FuelResults[FuelIndex].FuelRequirementsGJ;
                    TotalSurplus := TotalSurplus + FuelResults[FuelIndex].SurplusRequirementsGJ;
                    ScaleFactor := ReportScalefromfactor(FuelResults[FuelIndex].SurplusRequirementsGJ, ScaleIndex);
                    themessage := Format(_('%s %s GJ residual surplus production for %s (Iteration %d)'), [FloattoStrF((FuelResults[FuelIndex].SurplusRequirementsGJ) / ScaleFactor, fffixed, 15, 1), ReportScaleName(ScaleIndex, false), GetFuelName(FuelID), Iteration]);
                    AddDiagNosticMessage(BranchID, -1, RegionID, ScenarioID, YearID, cmtInformation, themessage);
                  end;
              end;
          end;
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Traces each demand branch's final energy use back through Transformation to the primary energy
//  needed to supply it, and to the emissions that this causes upstream, and saves both for one
//  region and year.
// -------------------------------------------------------------------------------------------------
procedure CalcPrimaryDemands(RegionID, ScenarioID, YearID: integer);

// This calculates primary energy allocated back to each demand branch
var
  PrimaryResultGJ: T2DimDoubleArray;
  PrimaryGHG: T4DimDoubleArray;
  DoDirectIndirectGHGs, DoIndirectGHGs: boolean;
  RegRec: TRegionRecord;
  // Looked up once per call rather than inside the loops: the effect indexes were three
  // record copies per inner iteration, the process flags a branch-record copy per process
  // per demand fuel, and the fuel-dependency list a linear search per fuel. 17.7 ms per
  // region-year on Africa 3.0 before (9.5 s of a 46 s warm calculation). The arithmetic
  // and its order are untouched. CGH 2026-10-22
  CO2UX, CH4UX, N2OUX, RUX, YX: integer;
  Depend: array of boolean;                 // by used fuel index: the fuel chain being followed
  ProcVis, ProcOK: array of array of boolean; // [module, process]: visible here; visible and not storage
  GWFac: double;

  // -----------------------------------------------------------------------------------------------
  //  Works out, for each fuel used in demand, the primary energy and the upstream emissions per
  //  unit of the fuel delivered.
  // -----------------------------------------------------------------------------------------------
  Procedure _GetPrimaryFactors; // does this for a particular region, scenario, year

  // Gets factors that maps a GJ of each demand fuel to primary fuels PrimaryResultGJ[df, pf]
  // Also maps a GJ of each demand fuel to GHGs PrimaryGHGs[Gas, df, pf]

  var
    M, P, ModuleID, ProcessID, FF, O, OFX, PrimaryFuelID, df: integer;
    InGJ, OutGJ, TotOutAllFuelsGJ, TotOutOfReqdFuelsGJ, TotReqAllFuelsGJ, TotReqDependFuelsGJ, TotOutGJ: double;
    OutScale, ProcScale: double;
    OutFuelID, InFuelID: integer;
    TotOutbyFuelGJ: array of double;

  begin
    SetLength(PrimaryResultGJ, 0); // df, pf
    Init2DoubleArray(PrimaryResultGJ, Length(UsedFuelArray), Length(UsedFuelArray));

    SetLength(PrimaryGHG, 0);
    Init4DoubleArray(PrimaryGHG, 4, Length(UsedFuelArray), Length(UsedFuelArray), 2); // last dim is direct/indirect
    SetLength(Depend, Length(UsedFuelArray));
    SetLength(ProcVis, gl.NumModules);
    SetLength(ProcOK, gl.NumModules);
    for M := 0 to gl.NumModules - 1 do
      begin
        SetLength(ProcVis[M], StaticModuleData[M].NumProcesses);
        SetLength(ProcOK[M], StaticModuleData[M].NumProcesses);
        for P := 0 to StaticModuleData[M].NumProcesses - 1 do
          begin
            ProcessID := StaticModuleData[M].ProcessData[P].BranchID;
            ProcVis[M, P] := FastIsBranchVisible(ProcessID, RegionID);
            ProcOK[M, P] := ProcVis[M, P] and (not GetBranch(ProcessID).IsStorageProcess);
          end;
      end;
    for df := 0 to High(UsedFuelArray) do
      if IsDemandFuel[df] then
        begin
          for FF := 0 to High(Depend) do
            Depend[FF] := false;
          Depend[df] := true;
          PrimaryResultGJ[df, df] := TotalDemandGJ[df, RUX, YX];
          if DoDirectIndirectGHGs and (Length(UsedEffectArray) > 0) then
            begin
              if CO2UX <> -1 then
                PrimaryGHG[primCO2ID, df, df, 0] := DemandEmissions[df, CO2UX, RUX, YX] * GWPArray[1, CO2ID];
              if CH4UX <> -1 then
                PrimaryGHG[primCH4ID, df, df, 0] := DemandEmissions[df, CH4UX, RUX, YX] * GWPArray[1, CH4ID];
              if N2OUX <> -1 then
                PrimaryGHG[primN2OID, df, df, 0] := DemandEmissions[df, N2OUX, RUX, YX] * GWPArray[1, N2OID];
            end;

          for M := 0 to gl.NumModules - 1 do
            begin
              ModuleID := StaticModuleData[M].ModuleID;
              SetLength(TotOutbyFuelGJ, 0);
              SetLength(TotOutbyFuelGJ, StaticModuleData[M].NumOutputs + 1); // add one for coproduct
              if FastIsBranchVisible(ModuleID, RegionID) then
                begin
                  if StaticModuleData[M].IsSimple then
                    begin
                      for P := 0 to StaticModuleData[M].NumProcesses - 1 do
                        begin
                          ProcessID := StaticModuleData[M].ProcessData[P].BranchID;
                          if ProcVis[M, P] then
                            begin
                              OutFuelID := StaticModuleData[M].ProcessData[P].SimpleOutputFuelID;
                              OFX := GetFuel(OutFuelID).UsedIndex;
                              if (OFX >= 0) and Depend[OFX] then
                                begin
                                  OutGJ := ModuleResult[M].ProcessResult[P].ProcessFuelResult[OFX].OutputGJ;
                                  if OutGJ > 0 then // scale back outputs as only some of this prodn may be used for this particular fule chain
                                    begin
                                      OutScale := PrimaryResultGJ[df, OFX] / OutGJ;
                                      if OutScale > 1 then
                                        OutScale := 1;
                                    end
                                  else
                                    OutScale := 0;
                                  PrimaryResultGJ[df, OFX] := PrimaryResultGJ[df, OFX] - (OutGJ * OutScale);
                                  if PrimaryResultGJ[df, OFX] < 0 then
                                    PrimaryResultGJ[df, OFX] := 0;
                                  for FF := 0 to High(UsedFuelArray) do
                                    begin
                                      InFuelID := GetFuelIDFromUsedIndex(FF);
                                      InGJ := ModuleResult[M].ProcessResult[P].ProcessFuelResult[FF].InputGJ * OutScale;
                                      if InGJ > 0 then
                                        begin
                                          Depend[FF] := true;
                                          PrimaryResultGJ[df, FF] := PrimaryResultGJ[df, FF] + InGJ;
                                          if DoDirectIndirectGHGs and (Length(UsedEffectArray) > 0) then
                                            begin
                                              if CO2UX <> -1 then
                                                PrimaryGHG[primCO2ID, df, FF, 1] := PrimaryGHG[primCO2ID, df, FF, 1] + (TransformationEmissions[M, CO2UX, FF, RUX, YX] * OutScale);
                                              if CH4UX <> -1 then
                                                PrimaryGHG[primCH4ID, df, FF, 1] := PrimaryGHG[primCH4ID, df, FF, 1] + (TransformationEmissions[M, CH4UX, FF, RUX, YX] * OutScale);
                                              if N2OUX <> -1 then
                                                PrimaryGHG[primN2OID, df, FF, 1] := PrimaryGHG[primN2OID, df, FF, 1] + (TransformationEmissions[M, N2OUX, FF, RUX, YX] * OutScale);
                                            end;
                                        end;
                                    end;
                                end;
                            end;
                        end;
                    end
                  else
                    begin // detailed module
                      TotOutAllFuelsGJ := 0; // total outputs produced in this module (whether or not requd in this chain - eg if module produces many fuels)
                      TotOutOfReqdFuelsGJ := 0; // total outputs for reqd fuels in chain
                      TotReqAllFuelsGJ := 0; // total requirements for the fuels in this chain
                      TotReqDependFuelsGJ := 0;
                      // coproducts
                      if StaticModuleData[M].LCoProductData then
                        begin
                          OFX := GetFuel(StaticModuleData[M].CoProductFuelID).UsedIndex;
                          OutFuelID := GetFuelIDFromUsedIndex(OFX);
                          // TotReqAllFuelsGJ := TotReqAllFuelsGJ + PrimaryResultGJ[df, OFX];
                          if (OFX >= 0) and Depend[OFX] then
                            TotReqDependFuelsGJ := TotReqDependFuelsGJ + PrimaryResultGJ[df, OFX];
                        end;
                      // main products
                      for FF := 0 to StaticModuleData[M].NumOutputs - 1 do
                        begin
                          OFX := StaticModuleData[M].OutputData[FF].UsedFuelIndex;
                          OutFuelID := GetFuelIDFromUsedIndex(OFX);
                          // TotReqAllFuelsGJ := TotReqAllFuelsGJ + PrimaryResultGJ[df, OFX];
                          if (OFX >= 0) and Depend[OFX] then
                            TotReqDependFuelsGJ := TotReqDependFuelsGJ + PrimaryResultGJ[df, OFX];
                        end;
                      for FF := 0 to High(TotOutbyFuelGJ) do
                        TotOutbyFuelGJ[FF] := 0;
                      for P := 0 to StaticModuleData[M].NumProcesses - 1 do
                        begin
                          ProcessID := StaticModuleData[M].ProcessData[P].BranchID;
                          if ProcOK[M, P] then
                            begin
                              if StaticModuleData[M].LCoProductData and (StaticModuleData[M].CoProductFuelID >= 0) then
                                begin
                                  OFX := StaticModuleData[M].CoProductFuelIndex;
                                  OutFuelID := StaticModuleData[M].CoProductFuelID;
                                  OutGJ := ModuleResult[M].ProcessResult[P].ProcessFuelResult[OFX].OutputGJ;
                                  if OutGJ > 0 then
                                    begin
                                      TotOutbyFuelGJ[StaticModuleData[M].NumOutputs] := TotOutbyFuelGJ[StaticModuleData[M].NumOutputs] + OutGJ; // last index for coprod
                                      TotOutAllFuelsGJ := TotOutAllFuelsGJ + OutGJ;
                                      if (OFX >= 0) and Depend[OFX] then
                                        TotOutOfReqdFuelsGJ := TotOutOfReqdFuelsGJ + OutGJ;
                                    end;
                                end;
                              for FF := 0 to StaticModuleData[M].NumOutputs - 1 do
                                begin
                                  OFX := StaticModuleData[M].OutputData[FF].UsedFuelIndex;
                                  OutFuelID := GetFuelIDFromUsedIndex(OFX);
                                  OutGJ := ModuleResult[M].ProcessResult[P].ProcessFuelResult[OFX].OutputGJ;
                                  if OutGJ > 0 then
                                    begin
                                      TotOutAllFuelsGJ := TotOutAllFuelsGJ + OutGJ;
                                      TotOutbyFuelGJ[FF] := TotOutbyFuelGJ[FF] + OutGJ;
                                      if (OFX >= 0) and Depend[OFX] then
                                        TotOutOfReqdFuelsGJ := TotOutOfReqdFuelsGJ + OutGJ;
                                    end;
                                end;
                            end;
                        end;

                      // only consider those outputs that are required in this chain
                      if TotReqDependFuelsGJ > 0 then
                        begin
                          if (TotOutOfReqdFuelsGJ > TotReqDependFuelsGJ) then
                            OutScale := TotReqDependFuelsGJ / TotOutOfReqdFuelsGJ
                          else
                            OutScale := 1
                        end
                      else
                        OutScale := 0;
                      // scale back everything based on fraction of reqd vs all outputs
                      if TotOutAllFuelsGJ > 0 then // just the fraction that goes to the dependent fuels
                        ProcScale := TotOutOfReqdFuelsGJ / TotOutAllFuelsGJ
                      else
                        ProcScale := 0;

                      // decrement primary array by outputs
                      if (TotOutOfReqdFuelsGJ * OutScale > 0) then
                        begin
                          for P := 0 to StaticModuleData[M].NumProcesses - 1 do
                            begin
                              ProcessID := StaticModuleData[M].ProcessData[P].BranchID;
                              if ProcOK[M, P] then
                                begin
                                  TotOutGJ := 0;
                                  if StaticModuleData[M].LCoProductData and (StaticModuleData[M].CoProductFuelID >= 0) then
                                    begin
                                      OFX := StaticModuleData[M].CoProductFuelIndex;
                                      OutFuelID := GetFuelIDFromUsedIndex(OFX);
                                      if (OFX >= 0) and Depend[OFX] then
                                        begin
                                          OutGJ := ModuleResult[M].ProcessResult[P].ProcessFuelResult[OFX].OutputGJ * OutScale;
                                          TotOutGJ := TotOutGJ + OutGJ;
                                          PrimaryResultGJ[df, OFX] := PrimaryResultGJ[df, OFX] - OutGJ;
                                          if PrimaryResultGJ[df, OFX] < 0 then
                                            PrimaryResultGJ[df, OFX] := 0;
                                        end;
                                    end;
                                  for O := 0 to StaticModuleData[M].NumOutputs - 1 do
                                    begin
                                      OFX := StaticModuleData[M].OutputData[O].UsedFuelIndex;
                                      OutFuelID := GetFuelIDFromUsedIndex(OFX);
                                      if (OFX >= 0) and Depend[OFX] then
                                        begin
                                          OutGJ := ModuleResult[M].ProcessResult[P].ProcessFuelResult[OFX].OutputGJ * OutScale;
                                          TotOutGJ := TotOutGJ + OutGJ;
                                          PrimaryResultGJ[df, OFX] := PrimaryResultGJ[df, OFX] - OutGJ;
                                          if PrimaryResultGJ[df, OFX] < 0 then
                                            PrimaryResultGJ[df, OFX] := 0;
                                        end;
                                    end;
                                end;
                            end;
                          // do emissions here for each output fuel - whole module
                          if DoDirectIndirectGHGs and (Length(UsedEffectArray) > 0) then
                            begin
                              for FF := 0 to High(UsedFuelArray) do
                                begin
                                  PrimaryFuelID := GetFuelIDFromUsedIndex(FF);
                                  if StaticModuleData[M].LCoProductData and (StaticModuleData[M].CoProductFuelID >= 0) then
                                    begin
                                      OFX := StaticModuleData[M].CoProductFuelIndex;
                                      OutFuelID := GetFuelIDFromUsedIndex(OFX);
                                      if (OFX >= 0) and Depend[OFX] then
                                        begin
                                          if CO2UX <> -1 then
                                            PrimaryGHG[primCO2ID, df, FF, 1] := PrimaryGHG[primCO2ID, df, FF, 1] + (TransformationEmissions[M, CO2UX, FF, RUX, YX] * OutScale * ProcScale);
                                          if CH4UX <> -1 then
                                            PrimaryGHG[primCH4ID, df, FF, 1] := PrimaryGHG[primCH4ID, df, FF, 1] + (TransformationEmissions[M, CH4UX, FF, RUX, YX] * OutScale * ProcScale);
                                          // Typo fix per Agent F audit 2026-04-28:
                                          // condition was GetEffect(CH4ID) but body uses N2OID;
                                          // would AV reading TransformationEmissions[..., -1, ...]
                                          // on areas where N2O is disabled but CH4 is enabled.
                                          if N2OUX <> -1 then
                                            PrimaryGHG[primN2OID, df, FF, 1] := PrimaryGHG[primN2OID, df, FF, 1] + (TransformationEmissions[M, N2OUX, FF, RUX, YX] * OutScale * ProcScale);
                                        end;
                                    end;
                                  for O := 0 to StaticModuleData[M].NumOutputs - 1 do
                                    begin
                                      OFX := StaticModuleData[M].OutputData[O].UsedFuelIndex;
                                      OutFuelID := GetFuelIDFromUsedIndex(OFX);
                                      if (OFX >= 0) and Depend[OFX] then
                                        begin
                                          if CO2UX <> -1 then
                                            PrimaryGHG[primCO2ID, df, FF, 1] := PrimaryGHG[primCO2ID, df, FF, 1] + (TransformationEmissions[M, CO2UX, FF, RUX, YX] * OutScale * ProcScale);
                                          if CH4UX <> -1 then
                                            PrimaryGHG[primCH4ID, df, FF, 1] := PrimaryGHG[primCH4ID, df, FF, 1] + (TransformationEmissions[M, CH4UX, FF, RUX, YX] * OutScale * ProcScale);
                                          if N2OUX <> -1 then
                                            PrimaryGHG[primN2OID, df, FF, 1] := PrimaryGHG[primN2OID, df, FF, 1] + (TransformationEmissions[M, N2OUX, FF, RUX, YX] * OutScale * ProcScale);
                                        end;
                                    end;
                                end;
                            end;
                          // increment primary array by inputs
                          for P := 0 to StaticModuleData[M].NumProcesses - 1 do
                            begin
                              ProcessID := StaticModuleData[M].ProcessData[P].BranchID;
                              if ProcOK[M, P] then
                                begin
                                  for FF := 0 to High(UsedFuelArray) do
                                    begin
                                      InFuelID := GetFuelIDFromUsedIndex(FF);
                                      InGJ := ModuleResult[M].ProcessResult[P].ProcessFuelResult[FF].InputGJ * OutScale * ProcScale;
                                      if InGJ > 0 then
                                        begin
                                          PrimaryResultGJ[df, FF] := PrimaryResultGJ[df, FF] + InGJ;
                                          Depend[FF] := true;
                                        end;
                                    end;
                                end;
                            end;

                        end;
                    end;
                end;
            end;
        end;
    SetLength(TotOutbyFuelGJ, 0);
  end;

  // -----------------------------------------------------------------------------------------------
  //  Calculates the primary energy and upstream emissions for one demand branch, and for every
  //  branch below it.
  // -----------------------------------------------------------------------------------------------
  procedure _DoOneBranchPrimaryDemandCalc(const BranchID, RegionID, ScenarioID, YearID: integer);

  var
    BranchIndex, c, f, BranchType, DMDMethod: integer;
    FuelBranchIDArray, ChildIDArray: TIntegerArray;

    // ---------------------------------------------------------------------------------------------
    //  Applies those factors to one fuel used at one demand branch and saves the primary energy and
    //  the direct and indirect emissions.
    // ---------------------------------------------------------------------------------------------
    procedure _DoPrimCalcOneFuel(const MainBranchID, FBranchID: integer);

    var
      DFID, df, pf, PFID: integer;
      DMDScaling, BranchDMDGJ, PrimGJ, PrimGHGDirect, PrimGHGInDirect, TotDMDGJ: double;

    begin
      DFID := CalcData.GetFuelIDFromBranchID(FBranchID);
      if DFID >= 0 then
        begin
          df := GetFuel(DFID).UsedIndex;
          TotDMDGJ := TotalDemandGJ[df, RegRec.UsedIndex, YearID - gl.BaseYear];
          if TotDMDGJ <> 0 then
            DMDScaling := 1 / TotalDemandGJ[df, RegRec.UsedIndex, YearID - gl.BaseYear] // ie 1 GJ
          else
            DMDScaling := 0;
          BranchDMDGJ := ReadResult(MainBranchID, RegionID, ScenarioID, YearID, DMDFinalEnergyDemandID, DFID); // read the demand in GJ
          for pf := 0 to High(UsedFuelArray) do
            begin
              PFID := GetFuelIDFromUsedIndex(pf);
              PrimGJ := BranchDMDGJ * PrimaryResultGJ[df, pf] * DMDScaling;
              WriteResult(MainBranchID, RegionID, ScenarioID, YearID, DMDPrimaryEnergyDemandID, PFID, -1, PrimGJ);
              if DoDirectIndirectGHGs then
                begin
                  PrimGHGDirect := BranchDMDGJ * PrimaryGHG[primCO2ID, df, pf, 0] * DMDScaling;
                  PrimGHGInDirect := BranchDMDGJ * PrimaryGHG[primCO2ID, df, pf, 1] * DMDScaling;
                  WriteResult(MainBranchID, RegionID, ScenarioID, YearID, EnvDirectPlusIndirectGWP100ID, PFID, CO2ID, PrimGHGDirect + PrimGHGInDirect, ESecDirectIndirectGWP100);
                  if DoIndirectGHGs then // and (PrimGHGInDirect <> 0) then
                    WriteResult(MainBranchID, RegionID, ScenarioID, YearID, EnvIndirectGWP100ID, PFID, CO2ID, PrimGHGInDirect, ESecIndirectGWP100);

                  PrimGHGDirect := BranchDMDGJ * PrimaryGHG[primCH4ID, df, pf, 0] * DMDScaling;
                  PrimGHGInDirect := BranchDMDGJ * PrimaryGHG[primCH4ID, df, pf, 1] * DMDScaling;
                  WriteResult(MainBranchID, RegionID, ScenarioID, YearID, EnvDirectPlusIndirectGWP100ID, PFID, CH4ID, PrimGHGDirect + PrimGHGInDirect, ESecDirectIndirectGWP100);
                  if DoIndirectGHGs then // and (PrimGHGInDirect <> 0) then
                    WriteResult(MainBranchID, RegionID, ScenarioID, YearID, EnvIndirectGWP100ID, PFID, CH4ID, PrimGHGInDirect, ESecIndirectGWP100);

                  PrimGHGDirect := BranchDMDGJ * PrimaryGHG[primN2OID, df, pf, 0] * DMDScaling;
                  PrimGHGInDirect := BranchDMDGJ * PrimaryGHG[primN2OID, df, pf, 1] * DMDScaling;
                  WriteResult(MainBranchID, RegionID, ScenarioID, YearID, EnvDirectPlusIndirectGWP100ID, PFID, N2OID, PrimGHGDirect + PrimGHGInDirect, ESecDirectIndirectGWP100);
                  if DoIndirectGHGs then // and (PrimGHGInDirect <> 0) then
                    WriteResult(MainBranchID, RegionID, ScenarioID, YearID, EnvIndirectGWP100ID, PFID, N2OID, PrimGHGInDirect, ESecIndirectGWP100);
                end;
            end;
        end;
    end;

  begin
    if FastIsBranchVisible(BranchID, RegionID) then
      begin
        BranchType := GetBranch(BranchID).BranchType;
        BranchIndex := GetBranch(BranchID).Index;
        DMDMethod := BranchArray[BranchIndex].DMDMethod;
        if (BranchType = BTypeDemandTechnology) and (DMDMethod in [dmStock, dmTransport]) then
          begin
            FuelBranchIDArray := GetChildIDArray(BranchID);
            for f := 0 to High(FuelBranchIDArray) do
              _DoPrimCalcOneFuel(BranchID, FuelBranchIDArray[f]);
          end
        else if (BranchType = BTypeDemandTechnology) then
          _DoPrimCalcOneFuel(BranchID, BranchID)
        else
          begin
            ChildIDArray := GetChildIDArray(BranchID);
            for c := 0 to High(ChildIDArray) do
              _DoOneBranchPrimaryDemandCalc(ChildIDArray[c], RegionID, ScenarioID, YearID);
          end;
      end;
  end;

begin
  RegRec := GetRegion(RegionID);
  RUX := RegRec.UsedIndex;
  YX := YearID - gl.BaseYear;
  CO2UX := GetEffect(CO2ID).UsedIndex;
  CH4UX := GetEffect(CH4ID).UsedIndex;
  N2OUX := GetEffect(N2OID).UsedIndex;
  SetLength(PrimaryResultGJ, 0);
  SetLength(PrimaryGHG, 0);
  DoDirectIndirectGHGs := gl.ShowEnvironment and (GetIsWritten(0, ESecDirectIndirectGWP100) or GetIsWritten(0, ESecIndirectGWP100));
  DoIndirectGHGs := gl.ShowEnvironment and GetIsWritten(0, ESecIndirectGWP100);

  ProfSubEnter('PrimaryDemands: factors');
  _GetPrimaryFactors; // Gets factors that maps a GJ of each demand fuel to primary fuels PrimaryResultGJ[df, pf]
  ProfSubLeave;
  ProfSubEnter('PrimaryDemands: write per branch');
  _DoOneBranchPrimaryDemandCalc(DemandBranchID, RegionID, ScenarioID, YearID); // recursive call for each branch
  ProfSubLeave;
  SetLength(PrimaryResultGJ, 0);
  SetLength(PrimaryGHG, 0);
end;

// -------------------------------------------------------------------------------------------------
//  Spreads the capital cost of each addition of capacity over the lifetime of the process, by the
//  area's annualization method, and saves the annual costs for a scenario.
// -------------------------------------------------------------------------------------------------
procedure WriteCapCosts(const ScenarioID: integer);

const
  MaxLife = 150;

var
  ModuleID, ModuleIndex, LastYear, BranchID, BranchType, YearID, Life, i, r, t, v, vyear, vYearIndex, TheFirstYear, TheLastYear: integer;
  CapCostFactor, AnnCapCost, AnnFac, NonAnnCapCost, SalvageValue, DomFrac, IR, StrandedScale, StrandedCosts, TCC: double;
  DomCapCosts, ForCapCosts: TDoubleArray;
  ScenRec: TScenarioRecord;
  RegRec: TRegionRecord;
  ModRec: TBranchdata;

begin
  if not gl.ShowCosts then

    exit;
  ScenRec := GetScenario(ScenarioID);
  TheFirstYear := gl.BaseYear;
  TheLastYear := gl.EndYear;
  if IsCA(ScenarioID) then
    TheLastYear := gl.FirstScenarioYear - 1;

  begin
    for i := 0 to High(BranchArray) do
      begin
        BranchID := BranchArray[i].BranchID;

        BranchType := BranchArray[i].BranchType;
        if (BranchID <> -1) and (BranchType = BTypeProcess) then
          begin
            ModuleID := GetParentID(BranchID, 2);
            ModRec := GetBranch(ModuleID);
            ModuleIndex := ModRec.ModuleIndex;
            StrandedScale := DataScaleFactor(StaticGetExpressionI(ModuleID, ProcessStrandedCostScaleID));
            CapCostFactor := CalcData.SameClassConvUnits(ModRec.CapCostUnit, DollarsUnit);
            if ModRec.CapacityData and ModRec.CostData then
              begin
                for r := 0 to High(UsedRegionArray) do
                  begin
                    RegRec := GetRegion(UsedRegionArray[r]);
                    if (not ScenRec.RegIsCalculated[r]) and FastIsBranchVisible(BranchID, RegRec.ID) then
                      begin
                        gl.CalcRegionID := RegRec.ID;
                        Init1DoubleArray(DomCapCosts, gl.NumYears);
                        Init1DoubleArray(ForCapCosts, gl.NumYears);
                        for t := 0 to gl.NumYears - 1 do
                          begin
                            YearID := t + gl.BaseYear;
                            Life := Trunc(GetResult(BranchID, ProcessLifetimeID, RegRec.ID, ScenarioID, YearID));
                            if Life > MaxLife then
                              RaiseLPError(BranchID, RegRec.ID, ScenarioID, YearID, ProcessLifetimeID, 0, Format(_('Process lifetime must be less than %d years.'), [MaxLife]), '');
                            if Life <= 0 then
                              Life := 1;
                            IR := GetResult(BranchID, ProcessInterestRateID, RegRec.ID, ScenarioID, YearID) / 100;
                            if IR < 0 then
                              IR := 0;
                            LastYear := IIF(IsCA(ScenarioID), gl.FirstScenarioYear - 1, gl.EndYear);
                            NonAnnCapCost := TotCapCost[i, r, t];
                            SalvageValue := TotSalvageValue[i, r, t];
                            if gl.ShowForEx then // The dom frac is set the year the capacity is added now based on value in future years  as cap cost is spread out
                              DomFrac := 1 - (GetResult(BranchID, ProcessCapForExID, RegRec.ID, ScenarioID, YearID) / 100)
                            else
                              DomFrac := 1;
                            for v := 0 to Life - 1 do // spread total cost forward
                              begin
                                vyear := YearID + v;
                                vYearIndex := vyear - gl.BaseYear;
                                if OKToSaveYearCosts(vyear) and (vyear <= LastYear) then
                                  begin
                                    AnnFac := GetAnnualizationFactor(gl.AnnualizationMethod, NonAnnCapCost, SalvageValue, IR, Life, v + 1);
                                    AnnCapCost := NonAnnCapCost * AnnFac;
                                    DomCapCosts[vYearIndex] := DomCapCosts[vYearIndex] + (AnnCapCost * DomFrac);
                                    if gl.ShowForEx then
                                      ForCapCosts[vYearIndex] := ForCapCosts[vYearIndex] + (AnnCapCost * (1 - DomFrac));
                                  end;
                              end;
                          end;
                        // now save the annualized results
                        for t := 0 to gl.NumYears - 1 do
                          begin
                            YearID := t + gl.BaseYear;
                            StrandedCosts := GetResult(BranchID, ProcessStrandedCostID, RegRec.ID, ScenarioID, YearID) * CapCostFactor * StrandedScale;

                            if OKtoSaveCosts(ModuleIndex) and OKToSaveYearCosts(YearID) then
                              WriteResult(BranchID, RegRec.ID, ScenarioID, YearID, SocialCostID, CapCostDimID, CostDomesticID, DomCapCosts[t]);
                            TCC := DomCapCosts[t];
                            if gl.ShowForEx then
                              begin
                                if OKtoSaveCosts(ModuleIndex) and OKToSaveYearCosts(YearID) then
                                  WriteResult(BranchID, RegRec.ID, ScenarioID, YearID, SocialCostID, CapCostDimID, CostForeignID, ForCapCosts[t]);
                                TCC := TCC + ForCapCosts[t];
                              end;
                            WriteResult(BranchID, RegRec.ID, ScenarioID, YearID, TRNModuleCostbalanceID, cbCapital, -1, -TCC); // negative in balance
                            WriteResult(BranchID, RegRec.ID, ScenarioID, YearID, TRNModuleCostbalanceID, cbStranded, -1, -StrandedCosts); // negative in balance
                            WriteResult(BranchID, RegRec.ID, ScenarioID, YearID, CostOfProdnID, cbCapital, -1, TCC); // negative in balance
                            WriteResult(BranchID, RegRec.ID, ScenarioID, YearID, CostOfProdnID, cbStranded, -1, StrandedCosts); // negative in balance
                          end;
                        SetLength(DomCapCosts, 0);
                        SetLength(ForCapCosts, 0);
                      end;
                  end;
              end;
          end;
      end;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Before an optimization of the whole energy system, lists the processes, transmission lines and
//  resources whose costs are all zero, because the optimizer then has no reason to prefer one
//  answer over another and results can vary.
// -------------------------------------------------------------------------------------------------
procedure CheckForZeroCostSupply(ScenarioID: integer);
// Informational diagnostic for a common energy-system-optimization pitfall. When a fuel's entire supply
// chain has zero variable cost, the optimizer has no basis to choose among equally-optimal solutions, so
// results can be non-unique or vary slightly between calculations (costless surplus production dumped, or
// imports/transmission flows that differ each run). Zero variable cost is perfectly legitimate (e.g. for
// renewables), so this is a SINGLE, non-blocking heads-up, not an error. Only in full energy-system-
// optimization scenarios, only in the key years (first scenario year + end year), only for
// visible/active elements. Checked: transformation-process variable O&M (ProcessVariableOMCostID) together
// with its feedstock/aux fuel cost, resource indigenous production cost (RscIndigCostID), and transmission-
// line variable O&M (TransmissionVariableOMCostID).
const
  cZeroTol = 1E-9;
  cMaxListed = 12;
var
  Years: array [0 .. 1] of integer;
  ResourceFuelID, m, p, tl, f, ModuleID, ProcID, ProcCatID, OutCatID, ReqCatID, TransCatID, LineID, RscBranchID, ItemCount: integer;
  ModuleIDArray, PArray, LineArray: TIntegerArray;
  ItemList: string;
  FuelRec: TFuelRecord;


  // -----------------------------------------------------------------------------------------------
  //  Says whether a cost is zero in both the first and last scenario years in some region where the
  //  branch is visible.
  // -----------------------------------------------------------------------------------------------
  function _IsFreeSomewhere(const BranchID, CostVarID: integer; const AlsoFeedstock: boolean): boolean;
  // True if, in some included region where the branch is visible, the cost is zero in BOTH key years (and,
  // for a process, its feedstock/aux fuel cost is also zero). Costs may be region-specific, and the culprit
  // may be hidden in the first region, so every region where the branch is visible is checked.
  var
    r, ky, RegID: integer;
    RegFree: boolean;
    Feed, Aux: double;
  begin
    result := false;
    for r := 0 to High(RegionArray) do
      if RegionArray[r].IncludeInResults then
        begin
          RegID := RegionArray[r].ID;
          if not FastIsBranchVisible(BranchID, RegID) then
            Continue;
          RegFree := true;
          for ky := 0 to 1 do
            begin
              if abs(GetResult(BranchID, CostVarID, RegID, ScenarioID, Years[ky])) > cZeroTol then
                RegFree := false;
              if RegFree and AlsoFeedstock then
                begin
                  GetUnitFeedStockAndAuxCosts(BranchID, RegID, ScenarioID, Years[ky], Feed, Aux);
                  if (abs(Feed) > cZeroTol) or (abs(Aux) > cZeroTol) then
                    RegFree := false;
                end;
              if not RegFree then
                Break;
            end;
          if RegFree then
            begin
              result := true;
              Exit;
            end;
        end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Adds one item to the list of zero-cost supplies to be reported.
  // -----------------------------------------------------------------------------------------------
  procedure _Add(const Prefix: string; const BranchID: integer);
  begin
    Inc(ItemCount);
    if ItemCount <= cMaxListed then
      ItemList := ItemList + crlf + '  - ' + Prefix + ' ' + GetBranchName(BranchID);
  end;

begin
  if not(gl.ShowTransformation and GetAllTransformationOptimized(ScenarioID)) then
    Exit;
  Years[0] := gl.FirstScenarioYear;
  Years[1] := gl.EndYear;
  ItemCount := 0;
  ItemList := '';
  ModuleIDArray := GetChildIDArray(TransformationBranchID);
  for m := 0 to High(ModuleIDArray) do
    begin
      ModuleID := ModuleIDArray[m];
      if (not BranchExists(ModuleID)) or (not ModuleVisibleInAnyRegion(ModuleID)) then
        Continue;
      GetProcessOutputCategoryID(ModuleID, ProcCatID, OutCatID, ReqCatID, TransCatID);
      PArray := GetChildIDArray(ProcCatID);
      for p := 0 to High(PArray) do
        begin
          ProcID := PArray[p];
          if BranchExists(ProcID) and ModuleVisibleInAnyRegion(ProcID) and _IsFreeSomewhere(ProcID, ProcessVariableOMCostID, true) then
            _Add(_('Transformation process:'), ProcID);
        end;
      if TransCatID <> -1 then
        begin
          LineArray := GetChildIDArray(TransCatID);
          for tl := 0 to High(LineArray) do
            begin
              LineID := LineArray[tl];
              if BranchExists(LineID) and ModuleVisibleInAnyRegion(LineID) and _IsFreeSomewhere(LineID, TransmissionVariableOMCostID, false) then
                _Add(_('Transmission line:'), LineID);
            end;
        end;
    end;
  for f := 0 to High(ResourceFuels) do
    begin
      RscBranchID := ResourceFuels[f].BranchID;
      ResourceFuelID := CalcData.GetFuelIDFromBranchID(RSCBranchID);
      FuelRec := GetFuel(ResourceFuelID);
      if BranchExists(RscBranchID) then
        begin
          if (not (FuelRec.FuelTypeID in SecondaryFuelTypes)) and (not FuelRec.ByLandType) and _IsFreeSomewhere(RscBranchID, RscIndigCostID, false) then
            _Add(_('Production Cost:'), RscBranchID)
          else if _IsFreeSomewhere(RscBranchID, RscImportCostID, false) then
            _Add(_('Import Cost:'), RscBranchID)
        end;
    end;
  if ItemCount > 0 then
    begin
      if ItemCount > cMaxListed then
        ItemList := ItemList + crlf + Format(_('  ...and %d more.'), [ItemCount - cMaxListed]);
      AddDiagNosticMessage(TransformationBranchID, -1, -1, ScenarioID, gl.FirstScenarioYear, cmtWarning,
        _('The following have zero variable/fuel costs in this scenario:') + ' ' + ItemList + '.' + crlf + crlf+ _('Zero variable costs are valid (e.g. for renewables), but often yield non-unique (degenerate) results in optimization calculations. To prevent this, add a small variable cost (e.g. 1 $/MWh).'), false);
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Before an optimization, checks the settings that it depends on: the annualization method and a
//  positive discount rate.
// -------------------------------------------------------------------------------------------------
procedure CheckOptmizationSettings(OptModuleID, ScenarioID: integer);

var
  VarID, BrID: integer;
  m, p, ModuleID, ProcessID, ProcessCategoryID, OutputCategoryID, ReqDistCatID, TransLinesCatID: integer;
  ModuleIDArray, PArray: TIntegerArray;

begin

  begin
    if OptModuleID = -1 then
      begin
        VarID := EnergySystemOptimizationID;
        BrID := AreaBranchID;
      end
    else
      begin
        VarID := ModuleOptimizationID;
        BrID := OptModuleID;
      end;
    if (gl.AnnualizationMethod <> AMCapitalRecoveryFactor) and (gl.AnnualizationMethod <> AMStraightLine) then
      RaiseLPError(BrID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, VarID, 0, _('Cost annualization method must "Capital Recovery Factor" or "Straight Line Depreciation" for optimization calculations.'), _('Go to Settings: Costing to change this setting.'), false, false, false,
        spScnBasicParams, 2);
    if gl.Discountrate < 0 then
      RaiseLPError(BrID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, VarID, 0, _('Discount rate must be positive for optimization calculations.'), _('Go to Settings: Costing to change this setting.'), false, false, false, spScnBasicParams, 2);

    // A module or process hidden in the FIRST region but visible in another one used to break the
    // optimization, because NEMO's sets were built from the first region alone and the branch lost its
    // resource input fuel - its primary energy was then silently reported as a beyond-area import rather
    // than production.  The check that stopped the calculation has been removed: DM.SetupVariables now
    // builds those sets from the UNION of the included regions, and a branch hidden in a given region
    // stays inert there because its InputActivityRatio and OutputActivityRatio are zero and its capacity
    // is bounded at zero.  CGH 2026-07-22

    // Informational heads-up when zero-cost supply chains could make the optimization degenerate (self-gates
    // to full energy-system-optimization scenarios).
    CheckForZeroCostSupply(ScenarioID);
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Calculates one scenario from start to finish: demand, Transformation, resources, non-energy
//  effects, indicators and costs for every region and year, either by simulation or with
//  optimization, repeating the Transformation calculations until feedback between modules and trade
//  between regions have settled.
// -------------------------------------------------------------------------------------------------
procedure MainCalculation(ScenarioID: integer; IsFirstScen, AllZap: boolean);

var
  Converged, AllTransformationOptimized: boolean;
  ExtraText: string;
  b, FirstYear, LastYear, ModuleID, OptModuleID, Model, Solver, rr: integer;
  UnmetPercent, SurplusPercent, ExportDeltaPercent, TotalSurplusGJ, TotalUnmetGJ, LastTotalUnmetGJ, lasttotalsurplus, unmetdelta, LastUnmetDelta, ExtraExportGJ, LastExtraExportGJ, ExtraExportDeltaGJ, SurplusDeltaGJ, LastSurplusDeltaGJ: double;
  ErrMess, themessage: string;
  MainScenRec: TScenarioRecord;

  // -----------------------------------------------------------------------------------------------
  //  Saves the record of which results exist to the database.
  // -----------------------------------------------------------------------------------------------
  Procedure _SaveStruc(ForceSave: boolean = false);
  // Transaction scope tightened — was wrapped by the outer per-scenario year-loop
  // transactions in SimulationCalc/OptimizationCalc (minutes). Now self-transacted so
  // callers don't need an outer wrap. NexusDB prefers short txns.
  begin
    if ((not gl.StrucSaved) or ForceSave) and AllZap then
      begin
        ProfBlockEnter(pbSaveStruc);
        CalcData.StartTransaction;
        try
          SaveResultDictionary;
          gl.StrucSaved := true;
        finally
          CalcData.Commit;
          ProfBlockLeave;
        end;
      end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  After the Transformation calculations for a region and year have finished, reports a failure
  //  to converge and calculates the resource requirements and primary demands.
  // -----------------------------------------------------------------------------------------------
  Procedure HandleConvergence(const OptModuleID, LPLoop: integer; const Converged: boolean; RegionID, t: integer); // part of opt calc

  begin

    begin
      if not Converged then
        begin
          themessage := _('Too many iterations of Transformation calculations.');
          AddDiagNosticMessage(TransformationBranchID, -1, RegionID, ScenarioID, t, cmterror, themessage);
          RaiseLPError(TransformationBranchID, RegionID, ScenarioID, t, 0, 0, themessage, '', false);
        end
      else
        begin
          ProfSubEnter('Convergence: WriteResourceRequirements');
          WriteResourceRequirements(OptModuleID, LPLoop, RegionID, ScenarioID, t);
          ProfSubLeave;
          if gl.DoPrimaryCalc then
            begin
              _SaveStruc(false); // opt
              ProfSubEnter('Convergence: CalcPrimaryDemands');
              CalcPrimaryDemands(RegionID, ScenarioID, t);
              ProfSubLeave;
            end;
        end;
    end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Calculates every Transformation module of a region for one year, repeating the calculation
  //  while fuels consumed by one module and produced by another have not settled, and says whether
  //  it converged.
  // -----------------------------------------------------------------------------------------------
  Function OneYearCalculateTransformation(RegionID, t, LPLoop: integer; IsOpCalc: boolean): boolean; // true if converged

  var
    P, f, M, i, ts, mc: integer;
    RegRec: TRegionRecord;

  begin

    begin
      result := false;
      RegRec := GetRegion(RegionID);
      for i := 0 to High(FuelResults) do
        begin
          FuelResults[i].IndigReqGJ := 0;
          FuelResults[i].IndigProdGJ := 0;
          FuelResults[i].ImportReqGJ := 0;
          FuelResults[i].ExportReqGJ := 0;
          FuelResults[i].FuelRequirementsGJ := FuelResults[i].OrigFuelRequirementsGJ + FuelResults[i].UnmetRequirementsGJ - FuelResults[i].SurplusRequirementsGJ;
        end;
      ProfSubEnter('TRN year: PrepExports');
      PrepExports(RegionID, ScenarioID, t); // allocates wholearea extra exports to initial exportRequirements for this region
      ProfSubLeave;
      ProfSubEnter('TRN year: ZeroEndogAdditionRegionYear');
      ZeroEndogAdditionRegionYear(RegionID, t);
      ProfSubLeave;
      if gl.TRNIteration > 0 then
        ExtraText := Format(_('Iteration: %d'), [gl.TRNIteration])
      else
        ExtraText := '';
      SetLength(ModuleResult, 0);
      SetLength(ModuleResult, gl.NumModules);
      for M := 0 to High(ModuleResult) do
        begin
          ModuleID := StaticModuleData[M].ModuleID;
          SetLength(ModuleResult[M].OutputResult, 0);
          SetLength(ModuleResult[M].OutputResult, Length(UsedFuelArray));
          for f := 0 to High(UsedFuelArray) do
            begin
              ModuleResult[M].OutputResult[f].RequirementsGJ := 0;
              ModuleResult[M].OutputResult[f].OutputGJ := 0;
              ModuleResult[M].OutputResult[f].ImportGJ := 0;
              ModuleResult[M].OutputResult[f].ExportGJ := 0;
            end;
          SetLength(ModuleResult[M].ProcessResult, 0);
          SetLength(ModuleResult[M].ProcessResult, StaticModuleData[M].NumProcesses);
          for P := 0 to StaticModuleData[M].NumProcesses - 1 do
            begin
              SetLength(ModuleResult[M].ProcessResult[P].ProcessFuelResult, 0);
              SetLength(ModuleResult[M].ProcessResult[P].ProcessFuelResult, Length(UsedFuelArray));
              for f := 0 to High(UsedFuelArray) do
                begin
                  ModuleResult[M].ProcessResult[P].ProcessFuelResult[f].InputGJ := 0;
                  ModuleResult[M].ProcessResult[P].ProcessFuelResult[f].OutputGJ := 0;
                end;
            end;
        end;
      mc := 0;
      for M := 0 to High(ModuleResult) do
        begin
          ModuleID := StaticModuleData[M].ModuleID;
          if FastIsBranchVisible(ModuleID, RegionID) then
            begin
              Inc(mc);
              ProfSubEnter('TRN year: PrepareRegionalModuleData');
              PrepareRegionalModuleData(ModuleID, OptModuleID, RegionID, ScenarioID, t);
              ProfSubLeave;
              ProfSubEnter('TRN year: CalculateModule');
              CalculateModule(ModuleID, OptModuleID, RegionID, ScenarioID, t, gl.TRNIteration, LPLoop, IsOpCalc);
              ProfSubLeave;
              if OKToSaveYearCosts(t) and (gl.CostBenBoundaryModule = ModuleID) then
                WriteSecProdCosts(RegionID, ScenarioID, t);
            end;
        end;
      // if (gl.ShowStatDiffs) then
      // AddStatDiffs(RegionID, ScenarioID, t, false, false); // stock changes (primary)
      ProfSubEnter('TRN year: FindUnmetRequirements');
      FindUnmetRequirements(gl.TRNIteration, RegionID, ScenarioID, t, TotalUnmetGJ, TotalSurplusGJ);
      ProfSubLeave;
      unmetdelta := abs(TotalUnmetGJ - LastTotalUnmetGJ);
      SurplusDeltaGJ := abs(TotalSurplusGJ - lasttotalsurplus);
      UnmetPercent := abs(100 * unmetdelta / TotalUnmetGJ);
      SurplusPercent := abs(100 * SurplusDeltaGJ / TotalUnmetGJ);
      if (gl.TRNIteration > 0) then
        begin
          if ((unmetdelta > LastUnmetDelta) and gl.CheckUnmet) or ((SurplusDeltaGJ > LastSurplusDeltaGJ) and gl.CheckSurplus) then
            begin
              themessage := _('Transformation calculations failing to converge.');
              AddDiagNosticMessage(TransformationBranchID, -1, RegionID, ScenarioID, t, cmterror, themessage);
              RaiseLPError(TransformationBranchID, RegionID, ScenarioID, t, 0, 0, themessage, '', false);
            end;
        end;
      if gl.ShowLoadShapes and (mc = 0) and (t = gl.BaseYear) then
        begin
          SetLength(CalcTimeSliceArray, Length(TimeSliceArray));
          for ts := 0 to High(TimeSliceArray) do
            begin
              CalcTimeSliceArray[ts].ID := TimeSliceArray[ts].ID;
              CalcTimeSliceArray[ts].Name := TimeSliceArray[ts].Name;
              CalcTimeSliceArray[ts].Hours := TimeSliceArray[ts].Hours;
            end;
          WriteTimeSliceResults;
        end;
      LastUnmetDelta := unmetdelta;
      LastTotalUnmetGJ := TotalUnmetGJ;
      LastSurplusDeltaGJ := SurplusDeltaGJ;
      lasttotalsurplus := TotalSurplusGJ;

      if ((TotalUnmetGJ = 0) or (abs(unmetdelta) <= gl.AbsCriteria) or (UnmetPercent < gl.ConvCriteria) or (not gl.CheckUnmet)) and ((TotalSurplusGJ = 0) or (abs(SurplusDeltaGJ) <= gl.AbsCriteria) or (SurplusPercent < gl.ConvCriteria) or (not gl.CheckSurplus)) then
        begin
          result := true; // converged
          if gl.TRNIteration > 0 then
            AddDiagNosticMessage(TransformationBranchID, -1, RegionID, ScenarioID, t, cmtInformation, Format(_('Transformation feedback calculations converged OK on iteration %d.'), [gl.TRNIteration]));
        end;
      Inc(gl.TRNIteration);
    end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Clears the record of trade between regions before the regions are calculated.
  // -----------------------------------------------------------------------------------------------
  Procedure ZapExportResults; // happens before all regions calc

  var
    j, r: integer;

  begin
    ExtraExportGJ := 0;
    LastExtraExportGJ := 0;
    ExtraExportDeltaGJ := 0;
    gl.RegionIteration := 0;
    SetLength(ExportResults, 0);
    SetLength(ExportResults, Length(UsedFuelArray));
    for j := 0 to High(ExportResults) do
      begin
        ExportResults[j].LastWholeAreaExtraExportsGJ := 0;
        ExportResults[j].WholeAreaExtraExportsGJ := 0;
        ExportResults[j].OneRegionExtraExportRequirementsGJ := 0;
        SetLength(ExportResults[j].ExtraRegionalExportsGJ, Length(UsedRegionArray));
        for r := 0 to High(UsedRegionArray) do
          ExportResults[j].ExtraRegionalExportsGJ[r] := 0;
        SetLength(ExportResults[j].LastExtraRegionalExportsGJ, Length(UsedRegionArray));
        for r := 0 to High(UsedRegionArray) do
          ExportResults[j].LastExtraRegionalExportsGJ[r] := 0;
        SetLength(ExportResults[j].TempExtraRegionalExportsGJ, Length(UsedRegionArray));
        for r := 0 to High(UsedRegionArray) do
          ExportResults[j].TempExtraRegionalExportsGJ[r] := 0;

        SetLength(ExportResults[j].ExtraRegionalImportsGJ, Length(UsedRegionArray));
        for r := 0 to High(UsedRegionArray) do
          ExportResults[j].ExtraRegionalImportsGJ[r] := 0;
        SetLength(ExportResults[j].LastExtraRegionalImportsGJ, Length(UsedRegionArray));
        for r := 0 to High(UsedRegionArray) do
          ExportResults[j].LastExtraRegionalImportsGJ[r] := 0;
        SetLength(ExportResults[j].TempExtraRegionalImportsGJ, Length(UsedRegionArray));
        for r := 0 to High(UsedRegionArray) do
          ExportResults[j].TempExtraRegionalImportsGJ[r] := 0;
      end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Clears the working totals of extra exports and imports between regions.
  // -----------------------------------------------------------------------------------------------
  Procedure ZapTempExtraExports; // happens before all regions calc

  var
    j, r: integer;

  begin
    for j := 0 to High(ExportResults) do
      for r := 0 to High(UsedRegionArray) do
        begin
          ExportResults[j].TempExtraRegionalExportsGJ[r] := 0;
          ExportResults[j].TempExtraRegionalImportsGJ[r] := 0;
        end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Clears the area-wide totals of extra exports between regions.
  // -----------------------------------------------------------------------------------------------
  Procedure ZapWholeAreaExtraExports; // happens for each region

  var
    j, r: integer;

  begin
    for j := 0 to High(ExportResults) do
      begin
        ExportResults[j].WholeAreaExtraExportsGJ := 0;
        for r := 0 to High(UsedRegionArray) do
          begin
            ExportResults[j].ExtraRegionalExportsGJ[r] := 0;
            ExportResults[j].ExtraRegionalImportsGJ[r] := 0;
          end;
      end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Adds the extra exports found for the region just calculated to the area-wide totals.
  // -----------------------------------------------------------------------------------------------
  procedure AssignWholeAreaExtraExports;

  // this is called for each region that just calculated
  var
    r, j: integer;

  begin
    for j := 0 to High(UsedFuelArray) do
      begin
        ExportResults[j].WholeAreaExtraExportsGJ := ExportResults[j].WholeAreaExtraExportsGJ + ExportResults[j].OneRegionExtraExportRequirementsGJ;
        for r := 0 to High(UsedRegionArray) do
          begin
            ExportResults[j].ExtraRegionalExportsGJ[r] := ExportResults[j].ExtraRegionalExportsGJ[r] + ExportResults[j].TempExtraRegionalExportsGJ[r];
            ExportResults[j].ExtraRegionalImportsGJ[r] := ExportResults[j].ExtraRegionalImportsGJ[r] + ExportResults[j].TempExtraRegionalImportsGJ[r];
          end;
      end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Says whether trade between regions has settled for a year: whether the fuels still unaccounted
  //  for changed by less than the convergence limit since the last pass.
  // -----------------------------------------------------------------------------------------------
  function ConvergedExtraExports(const TheYear: integer): boolean;

  var
    r, j: integer;
    Converged: boolean;
    ErrMess: string;
    WholeAreaExportGJ, RegionalExtraExportGJ: double;

  begin

    begin
      result := false;
      // MySendDebug(Format('Year/Iteration: %d/%d', [TheYear, gl.RegionIteration]));
      LastExtraExportGJ := ExtraExportGJ;
      ExtraExportGJ := 0;
      WholeAreaExportGJ := 0;
      RegionalExtraExportGJ := 0;
      for j := 0 to High(ExportResults) do
        begin
          WholeAreaExportGJ := WholeAreaExportGJ + ExportResults[j].WholeAreaExtraExportsGJ;
          for r := 0 to High(UsedRegionArray) do
            RegionalExtraExportGJ := RegionalExtraExportGJ + ExportResults[j].ExtraRegionalExportsGJ[r];
        end;
      ExtraExportGJ := WholeAreaExportGJ + RegionalExtraExportGJ;
      // MySendDebug(Format('Whole Area Extra Exports: %s GJ', [FloattoStrF(WholeAreaExportGJ, fffixed, 8, 2)]));
      // MySendDebug(Format('Regional Extra Exports: %s GJ', [FloattoStrF(RegionalExtraExportGJ, fffixed, 8, 2)]));
      // MySendDebug(Format('Total Extra Exports: %s GJ', [FloattoStrF(ExtraExportGJ, fffixed, 8, 2)]));
      ExtraExportDeltaGJ := abs(ExtraExportGJ - LastExtraExportGJ);
      // MySendDebug(Format('Extra Exports Delta (vs. last iteration): %s GJ', [FloattoStrF(ExtraExportDeltaGJ, fffixed, 8, 2)]));
      if ExtraExportGJ <> 0 then
        ExportDeltaPercent := abs(100 * ExtraExportDeltaGJ / ExtraExportGJ)
      else
        ExportDeltaPercent := 0;
      if (ExtraExportGJ <> 0) or (ExportDeltaPercent <> 0) or (ExtraExportDeltaGJ <> 0) and (gl.NumCalcRegions > 1) then
        AddDiagNosticMessage(TransformationBranchID, -1, -1, ScenarioID, TheYear, cmtInformation, Format(_('Regional Trade: Iteration: %d%s Residual: %s GJ%s Delta: %s%%'), [gl.RegionIteration, gl.ListSeparator, FloattoStrF(abs(ExtraExportDeltaGJ), fffixed, 8, 2), gl.ListSeparator,
          FloattoStrF(abs(ExportDeltaPercent), fffixed, 8, 2)]), true);

      Converged := (ExtraExportGJ = 0) or (abs(ExtraExportDeltaGJ) < gl.AbsCriteria) or (abs(ExportDeltaPercent) < gl.ConvCriteria);
      if (not Converged) and (gl.RegionIteration >= gl.MaxIterations) then
        begin
          ErrMess := Format(_('Regional Trade: Not solved after %d iterations.'), [gl.RegionIteration]);
          AddDiagNosticMessage(TransformationBranchID, -1, -1, ScenarioID, TheYear, cmtWarning, ErrMess, true);
          RaiseLPError(TransformationBranchID, FirstRegionID, ScenarioID, TheYear, 0, 0, ErrMess, '', false, true);
        end;
      if Converged and (gl.NumCalcRegions > 1) and GetRegionalTradeAllowed(ScenarioID) and (gl.RegionIteration > 1) then
        AddDiagNosticMessage(TransformationBranchID, -1, -1, ScenarioID, TheYear, cmtInformation, Format(_('Regional Trade: Solved on iteration %d. Residuals changed by %s%%'), [gl.RegionIteration, FloattoStrF(ExportDeltaPercent, fffixed, 8, 2)]), true);
      result := Converged or (gl.RegionIteration >= gl.MaxIterations);
      for j := 0 to High(ExportResults) do
        begin
          ExportResults[j].LastWholeAreaExtraExportsGJ := ExportResults[j].WholeAreaExtraExportsGJ;
          for r := 0 to High(UsedRegionArray) do
            begin
              ExportResults[j].LastExtraRegionalExportsGJ[r] := ExportResults[j].ExtraRegionalExportsGJ[r];
              ExportResults[j].LastExtraRegionalImportsGJ[r] := ExportResults[j].ExtraRegionalImportsGJ[r];
            end;
        end;
    end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Sets the requirements for each fuel in a region and year from its demand and exports, and
  //  warns if the convergence limit is large compared with them.
  // -----------------------------------------------------------------------------------------------
  procedure AssignFuelRequirements(const OptModuleID, YearID, RegionID: integer); // This creates FuelRequirementsGJ from exports and demands

  var
    TotReqGJ, DemandGJ, ExportsGJ: double;
    FuelID, j: integer;
    RscData: ResourceFuelDataType;
    RegRec: TRegionRecord;

  begin
    TotReqGJ := 0;
    RegRec := GetRegion(RegionID);
    for j := 0 to High(UsedFuelArray) do
      begin
        FuelID := UsedFuelArray[j];
        RscData := GetResourcebyFuelID(FuelID);
        // Guard against a resource branch that is no longer in the active BranchArray (GetBranch
        // returns Index = -1 -> BranchArray[-1] range error in NeedEval). Also reset ExportsGJ each
        // iteration so a fuel with no valid resource branch doesn't inherit the previous fuel's exports.
        ExportsGJ := 0;
        if (RscData.BranchID <> -1) and (GetBranch(RscData.BranchID).Index >= 0) then
          ExportsGJ := GetResult(RscData.BranchID, RscExportsID, RegionID, ScenarioID, YearID) * GetPutConvFactor(RscData.BranchID, RscExportsID);
        DemandGJ := TotalDemandGJ[j, RegRec.UsedIndex, YearID - gl.BaseYear];
        FuelResults[j].FuelRequirementsGJ := DemandGJ + ExportsGJ;
        TotReqGJ := TotReqGJ + FuelResults[j].FuelRequirementsGJ;
      end;
    if (gl.AbsCriteria > abs(TotReqGJ)) and (abs(TotReqGJ) > smallnumber) then
      RaiseLPError(DemandBranchID, RegionID, ScenarioID, YearID, 0, 0, Format(_('Absolute convergence criteria (%s GJ) larger than total requirements (%s GJ).'), [FloatToStr(gl.AbsCriteria), FloatToStr(EliminateArbitraryPrecision(TotReqGJ, 4))]),
        _('We recommend making criteria no more than 1% of total requirements.') + crlf + _('Go to the Settings: Calculations screen to set the criteria.'), false, true, false, spScnBasicParams, 3)
    else if (gl.AbsCriteria > (abs(TotReqGJ) / 10)) and ((YearID = gl.BaseYear) or (YearID = gl.EndYear)) and (abs(TotReqGJ) > smallnumber) then
      AddDiagNosticMessage(DemandBranchID, -1, RegionID, ScenarioID, YearID, cmtWarning, Format(_('Absolute convergence criteria (%s GJ) larger than 10%% of total requirements (%s GJ).'), [FloatToStr(gl.AbsCriteria), FloatToStr(EliminateArbitraryPrecision(TotReqGJ, 4))]));
  end;

  // -----------------------------------------------------------------------------------------------
  //  Calculates the non-energy sector effects for every region and year of the scenario.
  // -----------------------------------------------------------------------------------------------
  procedure _TopLevelCalcNonEnergy;

  var
    t, r: integer;
    RegRec: TRegionRecord;

  begin

    begin
      if gl.IncNonEnergy then // put outside of/entirely after tran calc so can be independent
        begin
          // This per-full-calc transaction protects non-binary result writes made via
          // WriteResult → CalcWriteNonBinaryResult → Results/EnvResults Append/Post.
          // It is long (minutes) but necessary for IDE write atomicity. In headless
          // workers, CalcResultsQuery is a no-op, so the transaction is a cheap no-op pair.
          CalcData.StartTransaction;
          try
            for t := FirstYear to LastYear do
              if IsResultYear(t) then
                begin
                  gl.CalcYear := t;
                  for r := 0 to High(UsedRegionArray) do
                    begin
                      RegRec := GetRegion(UsedRegionArray[r]);
                      if (not MainScenRec.RegIsCalculated[r]) then
                        begin
                          gl.CalcRegionID := RegRec.ID;
                          RefreshCalcDialog('', NonEnergyBranchID, t, RegRec.ID, ScenarioID, true, true);
                          ProfBlockEnter(pbNonEnergy);
                          try
                            CalcNonEnergy(RegRec.ID, ScenarioID, t);
                          finally
                            ProfBlockLeave;
                          end;
                        end;
                    end;
                end;
          finally
            CalcData.Commit; // endtransaction
          end;
        end;
    end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Calculates the scenario with optimization: demand that is not optimized first, then the
  //  optimization itself through NEMO, then the demand that was optimized, and the Transformation
  //  and resource results that follow from the optimizer's answer.
  // -----------------------------------------------------------------------------------------------
  Procedure OptimizationCalc; // for a particular scenario

  var
    AnyRegNeedCalc: boolean;
    LPLoop, MaxLPLoop, r, y, i, f, E: integer;
    RegRec: TRegionRecord;

    // ---------------------------------------------------------------------------------------------
    //  Calculates demand for every region and year of the scenario: on the first pass every branch
    //  except those that are optimized, on the second only the optimized ones.
    // ---------------------------------------------------------------------------------------------
    Procedure _DoDemandCalc(const TheLPLoop: integer); // LPLoop=0: do all except optimized,LPLoop=1: only do optimized

    var
      b, r, y: integer;
      OptDMDCatArray: TIntegerArray;
      RegRec: TRegionRecord;

    begin

      begin
        // This per-LPLoop transaction protects non-binary result writes made via
        // WriteResult → CalcWriteNonBinaryResult → Results/EnvResults Append/Post
        // inside CalcDemandBranchAndDescendents and CalcDemandCosts. Long but
        // necessary for IDE write atomicity. In headless workers, CalcResultsQuery
        // is a no-op so this pair is free.
        CalcData.StartTransaction;
        ProfBlockEnter(pbDemand);
        try
          if OptModuleID = -1 then
            OptDMDCatArray := CalcData.GetOptimizedDemandBranches(OptModuleID <> -1, ScenarioID, true) // gets list of all optimized useful demand categories
          else
            SetLength(OptDMDCatArray, 0);
          for r := 0 to High(UsedRegionArray) do // Demand calculations for all regions
            begin
              RegRec := GetRegion(UsedRegionArray[r]);
              if (not MainScenRec.RegIsCalculated[r]) then
                begin
                  gl.CalcRegionID := RegRec.ID;
                  for y := FirstYear to LastYear do
                    if IsResultYear(y) then
                      begin
                        gl.CalcYear := y;
                        if (TheLPLoop = 1) and (OptModuleID = -1) then
                          begin
                            RefreshCalcDialog(_('Saving Optimized Demands'), DemandBranchID, y, RegRec.ID, ScenarioID, true, true);
                            for b := 0 to High(OptDMDCatArray) do
                              DemandCalc.CalcDemandBranchAndDescendents(OptDMDCatArray[b], RegRec.ID, ScenarioID, y, IsFirstScen, true, TheLPLoop);
                          end
                        else if (TheLPLoop = 0) then
                          begin
                            gl.CalcYear := y;
                            RefreshCalcDialog('', DemandBranchID, y, RegRec.ID, ScenarioID, true, true);
                            DemandCalc.CalcDemandBranchAndDescendents(DemandBranchID, RegRec.ID, ScenarioID, y, IsFirstScen, true, TheLPLoop);
                          end;
                        if LPLoop > 0 then
                          begin
                            if OKToSaveYearCosts(y) then
                              DemandCalc.CalcDemandCosts(DemandBranchID, RegRec.ID, ScenarioID, y, IsFirstScen, true);
                          end;
                        BuildSystemLoadShapes(RegRec.ID, ScenarioID, y); // for a particular region, scenario and year
                      end;
                end;
            end;
        finally
          ProfBlockLeave;
          SetLength(OptDMDCatArray, 0);
          CalcData.Commit;
        end;
      end;
    end;

  // This is OptimizationCalc within MainCalculation

  begin

    begin
      ProfBlockEnter(pbLoadResults);
      try
        LoadResults(ScenarioID);
      finally
        ProfBlockLeave;
      end;
      gl.CalcScenarioID := ScenarioID;
      // gl.ScenarioID := ScenarioID;
      FirstYear := gl.BaseYear;
      LastYear := gl.EndYear;
      if IsCA(ScenarioID) then
        LastYear := gl.FirstScenarioYear - 1
      else if ScenarioSkipsCAYears(ScenarioID) then
        FirstYear := gl.FirstScenarioYear; // Phase 2: reuse S1's CA-year results; start at first scenario year. CGH 2026-06-27
      PrepExternalityCosts(ScenarioID);
      Init3DoubleArray(NonOptimizedEmissions, Length(UsedEffectArray), Length(UsedRegionArray), gl.NumYears, 0);
      InitSystemLoadShapes;
      Init4DoubleArray(EndogLoadShapeArray, gl.NumRegions, Length(UsedFuelArray), 1 + (gl.EndYear - gl.BaseYear), Length(TimeSliceArray));
      Init1DoubleArray(LoadShapeFraction, 0);
      Init3DoubleArray(TotalDemandGJ, Length(UsedFuelArray), gl.NumRegions, gl.NumYears);
      if gl.ShowEnvironment then
        Init4DoubleArray(DemandEmissions, Length(UsedFuelArray), Length(UsedEffectArray), Length(UsedRegionArray), gl.NumYears, 0);
      if gl.ShowTransformation and gl.ShowEnvironment then
        Init5DoubleArray(TransformationEmissions, gl.NumModules, Length(UsedEffectArray), Length(UsedFuelArray), Length(UsedRegionArray), gl.NumYears);

      AnyRegNeedCalc := false;
      for r := 0 to High(UsedRegionArray) do
        begin
          if (not MainScenRec.RegIsCalculated[r]) then
            begin
              AnyRegNeedCalc := true;
              Break;
            end;
        end;
      if AnyRegNeedCalc then
        begin
          LPLoop := 0;
          // #21: the two-pass loop exists to iterate the SIMULATION regional-trade in-area allocation. In
          // energy-system optimization NEMO decides trade in a single solve (TradeRoute in, vtrade out), so the
          // second pass is unnecessary there - and it double-counts optimized-demand-through-T&D electricity
          // (a SpecifiedAnnualDemand for the delivered fuel plus the optimized devices' own consumption).
          if (gl.NumCalcRegions > 1) and GetRegionalTradeAllowed(ScenarioID) and (not GetAllTransformationOptimized(ScenarioID)) then
            MaxLPLoop := 2
          else
            MaxLPLoop := 1;

          Repeat // Do two or three times - first doing LP - then redoing using results of LP
            If LPLoop <> 0 then
              begin
                ZapTempResults('TranCalc LP loop'); // needed to force to reread optimized capacity
                for r := 0 to High(UsedRegionArray) do // Demand calculations for each region
                  begin
                    if (not MainScenRec.RegIsCalculated[r]) then
                      ZapWasReadResults(UsedRegionArray[r]);
                  end;
                CalcZapResults(gl.CurrentAreaPath, ScenarioID);
              end;
            _DoDemandCalc(LPLoop); // only do a second time in optimization - only once in simulation
            CalcRunScript('Before Transformation', gl.BeforeTransformationCalc, ScenarioID);

            // Transaction wraps only the year×region calc loop (which issues non-binary
            // result writes via WriteResult → ICalcResultsQuery). CalcOptimization is
            // explicitly OUTSIDE because the LP solver (NEMO DLL) is a long-running
            // external process and holding a DB transaction across it blocks other DB
            // work unnecessarily. _SaveStruc is self-transacting, so
            // HandleConvergence's inner call is covered regardless of this outer scope.
            CalcData.StartTransaction;
            try
              Init3DoubleArray(NonOptimizedEmissions, Length(EffectArray), Length(UsedRegionArray), gl.NumYears, 0);
              if gl.ShowEnvironment then
                for f := 0 to High(UsedFuelArray) do
                  for E := 0 to High(UsedEffectArray) do
                    for r := 0 to High(UsedRegionArray) do
                      for y := 0 to gl.NumYears - 1 do
                        NonOptimizedEmissions[E, r, y] := NonOptimizedEmissions[E, r, y] + DemandEmissions[f, E, r, y];
              Init3DoubleArray(OsEMOSYSLoadShape, gl.NumRegions, Length(TimeSliceArray), gl.NumYears);
              for r := 0 to High(UsedRegionArray) do
                if (not MainScenRec.RegIsCalculated[r]) then
                  begin
                    SetUpModOrders(UsedRegionArray[r], ScenarioID, IsFirstScen);
                    if IsFirstScen then
                      CheckConnections(UsedRegionArray[r]);
                  end;
              if IsFirstScen then
                DimEndogAdditions
              else
                ZeroEndogAdditions;

              PrepareModuleAdditions; // gets the module addition orders across all regions and all scenarios
              GetBaseYearStocks; // initializes stocks for all regions for this scenario
              SeedEndogAdditionsFromCA(ScenarioID); // Phase 2: pre-load S1's CA-year endog additions for skipped scenarios. CGH 2026-06-29
              for y := FirstYear to LastYear do
                if IsResultYear(y) then
                  begin
                    gl.CalcYear := y;
                    ZapExportResults; // opt
                    Repeat // Loop for multi-region calculations
                      Inc(gl.RegionIteration); // first loop=1
                      ZapWholeAreaExtraExports;
                      for r := 0 to High(UsedRegionArray) do
                        begin
                          RegRec := GetRegion(UsedRegionArray[r]);
                          if (not MainScenRec.RegIsCalculated[r]) then
                            begin
                              if gl.RegionIteration > 1 then
                                ZapWasReadResults(RegRec.ID);
                              gl.CalcRegionID := RegRec.ID;
                              InitializeFuelResults; // this zaps fuel requirements and origfuelrequirements
                              AssignFuelRequirements(OptModuleID, y, RegRec.ID);
                              if (gl.ShowStatDiffs) then
                                begin
                                  AddStatDiffs(RegRec.ID, ScenarioID, y, true); // staf diffs
                                  AddStatDiffs(RegRec.ID, ScenarioID, y, false); // stock changes (final)
                                end;

                              if OKToSaveYearCosts(y) and (gl.CostBenBoundaryModule = DemandCB) then
                                WriteSecProdCosts(RegRec.ID, ScenarioID, y);
                              gl.TRNIteration := 0;
                              for i := 0 to High(UsedFuelArray) do
                                FuelResults[i].OrigFuelRequirementsGJ := FuelResults[i].FuelRequirementsGJ;
                              LastTotalUnmetGJ := 0;
                              lasttotalsurplus := 0;
                              LastUnmetDelta := 0;
                              LastSurplusDeltaGJ := 0;
                              while (gl.TRNIteration <= gl.MaxIterations) do
                                begin
                                  ZapTempExtraExports;
                                  RefreshCalcDialog(ExtraText, TransformationBranchID, y, RegRec.ID, ScenarioID, true, true);
                                  Converged := OneYearCalculateTransformation(RegRec.ID, y, LPLoop, true);
                                  if Converged then
                                    Break;
                                end;
                              HandleConvergence(OptModuleID, LPLoop, Converged, RegRec.ID, y);
                              AssignWholeAreaExtraExports;
                            end;
                        end;
                    until ConvergedExtraExports(y);
                  end; // end of year loop - at this point has done all years
            finally
              CalcData.Commit; // end non-binary-write transaction before LP solver
            end;

            // Capacity expansion and dispatch of optimized module for this scenario (all regions and all years)
            // Deliberately OUTSIDE the transaction above: NEMO is an external process
            // and any DB writes it issues (PutExpression / ReadNEMOResults) auto-commit.
            if (LPLoop < MaxLPLoop) then
              begin
                CheckOptmizationSettings(OptModuleID, ScenarioID);
                if OptModuleID = -1 then
                  ExtraText := _('Optimizing Energy System')
                else
                  ExtraText := Format(_('Optimizing "%s"'), [GetBranchName(OptModuleID)]);
                CalcData.CalcOptimization(OptModuleID, ScenarioID, LPLoop);
              end;
            Inc(LPLoop);

          Until (LPLoop > MaxLPLoop); // end of optimization double pass: with/without LP
        end; // any needs calc
    end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Calculates the scenario by simulation: for each year and region, demand, load shapes,
  //  Transformation and resources in turn, then capital costs and the saving of results.
  // -----------------------------------------------------------------------------------------------
  Procedure SimulationCalc; // within Maincalculation

  var
    SY, r, rr, t, i: integer;
    ScenRec: TScenarioRecord;
    RegRec: TRegionRecord;

  begin

    begin
      ScenRec := GetScenario(ScenarioID);
      ProfBlockEnter(pbLoadResults);
      try
        LoadResults(ScenarioID);
      finally
        ProfBlockLeave;
      end;
      SY := IIF(IsCA(ScenarioID), gl.BaseYear, gl.FirstScenarioYear);
      gl.CalcScenarioID := ScenarioID;
      // gl.ScenarioID := ScenarioID;
      FirstYear := gl.BaseYear;
      LastYear := gl.EndYear;
      if IsCA(ScenarioID) then
        LastYear := gl.FirstScenarioYear - 1
      else if ScenarioSkipsCAYears(ScenarioID) then
        FirstYear := gl.FirstScenarioYear; // Phase 2: reuse S1's CA-year results; start at first scenario year. CGH 2026-06-27
      ProfSubEnter('Setup: PrepExternalityCosts');
      PrepExternalityCosts(ScenarioID);
      ProfSubLeave;
      Init3DoubleArray(NonOptimizedEmissions, Length(EffectArray), Length(UsedRegionArray), gl.NumYears, 0);
      ProfSubEnter('Setup: InitSystemLoadShapes');
      InitSystemLoadShapes;
      ProfSubLeave;
      if gl.IncludeDemand then
        begin
          // Transaction wraps only _SaveStruc writes, not the full year loop. The year
          // body writes to in-memory BinaryResult arrays; only SaveResultDictionary
          // touches the DB. NexusDB prefers short txns.
          ProfSubEnter('Setup: array allocation');
          Init4DoubleArray(EndogLoadShapeArray, gl.NumRegions, Length(UsedFuelArray), 1 + (gl.EndYear - gl.BaseYear), Length(TimeSliceArray));
          Init1DoubleArray(LoadShapeFraction, 0);
          Init3DoubleArray(TotalDemandGJ, Length(UsedFuelArray), gl.NumRegions, gl.NumYears);
          if gl.ShowEnvironment then
            Init4DoubleArray(DemandEmissions, Length(UsedFuelArray), Length(UsedEffectArray), Length(UsedRegionArray), gl.NumYears);
          if gl.ShowTransformation and gl.ShowEnvironment then
            Init5DoubleArray(TransformationEmissions, gl.NumModules, Length(UsedEffectArray), Length(UsedFuelArray), Length(UsedRegionArray), gl.NumYears);
          if not gl.EndogInitialized then
            begin
              DimEndogAdditions;
              gl.EndogInitialized := true;
            end
          else
            ZeroEndogAdditions;
          ProfSubLeave;

          ProfSubEnter('Setup: PrepareModuleAdditions');
          PrepareModuleAdditions; // gets the module addition orders across all regions and all scenarios
          ProfSubLeave;
          ProfSubEnter('Setup: GetBaseYearStocks');
          GetBaseYearStocks; // initializes stocks for all regions for this scenario
          ProfSubLeave;
          ProfSubEnter('Setup: SeedEndogAdditionsFromCA');
          SeedEndogAdditionsFromCA(ScenarioID); // Phase 2: pre-load S1's CA-year endog additions for skipped scenarios. CGH 2026-06-29
          ProfSubLeave;
          SetLength(TotCapCost, 0);
          Init3DoubleArray(TotCapCost, Length(BranchArray), Length(UsedRegionArray), gl.NumYears);
          SetLength(TotSalvageValue, 0);
          Init3DoubleArray(TotSalvageValue, Length(BranchArray), Length(UsedRegionArray), gl.NumYears);

          ProfSubEnter('Setup: CheckConnections');
          for rr := 0 to High(UsedRegionArray) do
            if (not ScenRec.RegIsCalculated[rr]) then
              if IsFirstScen then
                CheckConnections(UsedRegionArray[rr]);
          ProfSubLeave;

          for t := FirstYear to LastYear do
            if IsResultYear(t) then
              begin
                gl.CalcYear := t;
                ZapExportResults;
                Repeat // Loop for multi-region calculations    // simulation
                  Inc(gl.RegionIteration); // first loop=1
                  ZapWholeAreaExtraExports;
                  for r := 0 to High(UsedRegionArray) do // Demand calculations for each region
                    begin
                      RegRec := GetRegion(UsedRegionArray[r]);
                      if (not ScenRec.RegIsCalculated[r]) then
                        begin
                          gl.CalcRegionID := RegRec.ID;
                          RefreshCalcDialog('', DemandBranchID, t, RegRec.ID, ScenarioID, false, true);
                          ZapWasReadResults(RegRec.ID);
                          ProfSubEnter('Year loop: SetUpModOrders');
                          SetUpModOrders(RegRec.ID, ScenarioID, IsFirstScen);
                          ProfSubLeave;
                          // ************ Demand Calculations *********************************
                          if gl.RegionIteration = 1 then // only do once otherwise adds to TotalDemandGJ and DemandEmissions for each iteration
                            begin
                              // AnyDMDResults := false;
                              ProfBlockEnter(pbDemand);
                              try
                                DemandCalc.CalcDemandBranchAndDescendents(DemandBranchID, RegRec.ID, ScenarioID, t, IsFirstScen, false, 0);
                                if OKToSaveYearCosts(t) then
                                  begin
                                    ProfSubEnter('DMD: CalcDemandCosts');
                                    DemandCalc.CalcDemandCosts(DemandBranchID, RegRec.ID, ScenarioID, t, IsFirstScen, false);
                                    ProfSubLeave;
                                  end;
                                ProfSubEnter('DMD: BuildSystemLoadShapes');
                                BuildSystemLoadShapes(RegRec.ID, ScenarioID, t); // replaces old BuildSystemLoadShape
                                ProfSubLeave;
                              finally
                                ProfBlockLeave;
                              end;
                            end;
                          if gl.ShowTransformation then
                          try
                            ProfBlockEnter(pbSupply);
                            begin
                              CalcRunScript('Before Transformation', gl.BeforeTransformationCalc, ScenarioID);
                              InitializeFuelResults;
                              ProfSubEnter('TRN region: AssignFuelRequirements');
                              AssignFuelRequirements(0, t, RegRec.ID);
                              ProfSubLeave;
                              if (gl.ShowStatDiffs) then
                                begin
                                  ProfSubEnter('TRN region: AddStatDiffs');
                                  AddStatDiffs(RegRec.ID, ScenarioID, t, true); // staf diffs
                                  ProfSubLeave;
                                  ProfSubEnter('TRN region: AddStatDiffs');
                                  AddStatDiffs(RegRec.ID, ScenarioID, t, false); // stock changes (final)
                                  ProfSubLeave;
                                end;
                              if OKToSaveYearCosts(t) and (gl.CostBenBoundaryModule = DemandCB) then
                                WriteSecProdCosts(RegRec.ID, ScenarioID, t);
                              gl.TRNIteration := 0;
                              for i := 0 to High(UsedFuelArray) do
                                FuelResults[i].OrigFuelRequirementsGJ := FuelResults[i].FuelRequirementsGJ;
                              LastTotalUnmetGJ := 0;
                              lasttotalsurplus := 0;
                              LastUnmetDelta := 0;
                              LastSurplusDeltaGJ := 0;
                              while (gl.TRNIteration <= gl.MaxIterations) do
                                begin
                                  ZapTempExtraExports;
                                  RefreshCalcDialog(ExtraText, TransformationBranchID, t, RegRec.ID, ScenarioID, false, true);
                                  Converged := OneYearCalculateTransformation(RegRec.ID, t, 0, false);
                                  if Converged then
                                    Break
                                  else
                                    ZapWasReadResults(RegRec.ID);
                                end;
                              ProfSubEnter('TRN region: HandleConvergence');
                              HandleConvergence(0, 0, Converged, RegRec.ID, t);
                              ProfSubLeave;
                              AssignWholeAreaExtraExports;
                            end; // of Transfor Calc
                          finally
                            ProfBlockLeave;
                          end;
                        end; // of a single region loop
                    end;
                until ConvergedExtraExports(t);
                _SaveStruc(false);
              end; // end of year loop
        end; // demand
    end;
  end;

// Procedure MainCalculation

begin

  begin
    ClearReachesResultMemo; // expressions may have changed since the last scenario. CGH 2026-11-04
    MainScenRec := GetScenario(ScenarioID);
    // Current Accounts is calculated as the canonical CA-year store even though it is not
    // IncludeInResults (calculate-CA-once). CGH 2026-06-27
    if MainScenRec.IncludeInResults or IsCA(ScenarioID) then
      begin
        try
          //reset branch warnings
          for b := 0 to High(BranchArray) do
           BranchArray[b].AlreadyWarnTimeSlice := false;

          CalcUpdateMainStatus(Format(_('Calculating: %s, %s'), [gl.CurrentArea, GetScenario(ScenarioID).Name]));
          AllTransformationOptimized := GetAllTransformationOptimized(ScenarioID);
          if not AllTransformationOptimized then
            OptModuleID := MainScenRec.OptModuleID
          else
            OptModuleID := -1;
          if not CalcData.CheckModelSolver(OptModuleID, ScenarioID, Model, Solver) then
            RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, 0, 0, 'Incorrect model or solver setup', '', false, false, false, 0, 0, '', false, true); // Silent

          SetLength(TotCapCost, 0);
          Init3DoubleArray(TotCapCost, Length(BranchArray), Length(UsedRegionArray), gl.NumYears);
          SetLength(OptimizationLoadShape, 0);
          SetLength(NemoTranProfile, 0);
          if gl.ShowTransformation then
            begin
              Init4DoubleArray(OptimizationLoadShape, Length(UsedFuelArray), Length(UsedRegionArray), Length(TimeSliceArray), gl.NumYears);
              Init4DoubleArray(NemoTranProfile, Length(UsedFuelArray), Length(UsedRegionArray), Length(TimeSliceArray), gl.NumYears); // #356
            end;
          ProfBlockScenario(ScenarioID, MainScenRec.Name);
          ProfSubEnter('Setup: _BuildFuelShapeFallbacks');
          _BuildFuelShapeFallbacks; // #356
          ProfSubLeave;
          SetLength(TotSalvageValue, 0);
          Init3DoubleArray(TotSalvageValue, Length(BranchArray), Length(UsedRegionArray), gl.NumYears);
          if gl.ShowTransformation and (OptModuleID <> 0) then
            begin
              // The whole optimization path counts as Supply; its demand passes
              // are nested blocks and take their own time out of it.
              ProfBlockEnter(pbSupply);
              try
                OptimizationCalc;
              finally
                ProfBlockLeave;
              end;
            end
          else
            SimulationCalc;
          if IsCA(ScenarioID) then
            SnapshotCABoundaryStock; // Phase 2: keep CA's boundary fossil stock in memory for skipped scenarios. CGH 2026-06-30
          ProfSubEnter('After years: WriteTimeSliceResults');
          WriteTimeSliceResults;
          ProfSubLeave;
          ProfSubEnter('After years: WriteCapCosts');
          WriteCapCosts(ScenarioID);
          ProfSubLeave;
          _TopLevelCalcNonEnergy;
          if (gl.IncludeDemand) and (gl.ShowAffordability) then
            begin
              ProfSubEnter('After years: CalcAffordability');
              for rr := 0 to High(UsedRegionArray) do
                if (not MainScenRec.RegIsCalculated[rr]) then
                  begin
                    RefreshCalcDialog(_('Calculating Affordability'), DemandBranchID, gl.BaseYear, UsedRegionArray[rr], ScenarioID, true, true);
                    CalcAffordability(UsedRegionArray[rr], ScenarioID);
                  end;
              ProfSubLeave;
            end;
        finally
          SetLength(TotalDemandGJ, 0);
          SetLength(DemandEmissions, 0);
          SetLength(TransformationEmissions, 0);
          SetLength(NonOptimizedEmissions, 0);
          SetLength(OptimizationLoadShape, 0);
          SetLength(NemoTranProfile, 0); // #356
          SetLength(OsEMOSYSLoadShape, 0);
          SetLength(ModuleResult, 0);
          SetLength(TotCapCost, 0);
          SetLength(TotSalvageValue, 0);
          SetLength(EndogLoadShapeArray, 0);
          SetLength(LoadShapeFraction, 0);
        end;
        ProfBlockEnter(pbSaveResults);
        try
          SaveResults(ScenarioID);
          _SaveStruc(true);
        finally
          ProfBlockLeave;
        end;
      end;
  end;
end;

end.
