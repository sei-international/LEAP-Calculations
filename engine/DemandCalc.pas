// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       DemandCalc
//  Purpose:    Demand calculations: activity levels, energy intensities, stock turnover, transport, costs and load shapes.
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

unit DemandCalc;

// ---------------------------------------------------------------------------
// Dependencies:
// CalcResults       — binary results I/O (WriteResult, NewWriteResult, etc.)
// CalcResultsQuery  — aggregation queries (CalcGetOneYearAggResult dispatcher)
// No dependency on Results.pas, ResultsModule, MainForm, or DM.
// ---------------------------------------------------------------------------

interface

uses SysUtils, gnugettext, LEAPUtil, ExpressionUnit,
  Math, DB, variants,
  // Calc-engine result abstractions (no IDE dependency)
  CalcResults, CalcResultsQuery,
  SEInxTable, nxdb, System.Types;

Procedure MarkDemandFuels;
procedure CalcDemandBranchAndDescendents(const BranchID, RegionID, ScenarioID, y: Integer; const IsFirstScen, IsOpCalc: boolean; LPLoop: Integer);
procedure CalcAffordability(const RegionID, ScenarioID: Integer);
Procedure IBCChecks;
Procedure CheckFuelsEffectsRegionsScenarios;
procedure CalcDemandCosts(const BranchID, RegionID, ScenarioID, y: Integer; const IsFirstScen, IsOpCalc: boolean);
// The calculation's test that the shares under a demand branch add up to 100% in one year (also used by the AI assistants'
// set_expression tools, bug 494). False with the total when they do not. CGH 2026-10-18
function CheckShareSum(BranchID, RegionID, ScenarioID, y: Integer; var totalshare: double; var ErrVariableID: Integer): boolean;
// Forget which demand branches need a share-sum check. Called at the start of
// every calculation; see ShareCheckApplies.
procedure ResetShareCheckCache;

procedure FillDeviceParents; forward;
function CalcActivityValue(const BranchID, RegionID, ScenarioID, y: Integer; const CalcMode: boolean): double; forward;
function CalcEnergyValue(BranchID, RegionID, ScenarioID, y: Integer; const CalcMode: boolean): double; forward;
function AllocateToMap(const VariableID, BranchID, RegionID, ScenarioID, YearID, FuelID, EffectID: Integer; TotValue: double): boolean;

implementation

uses
  // Calc-engine abstractions (injected at startup, no IDE dependency)
  CalcProgress, CalcDiagnostics, CalcDataAccess,
  CalcProfile; // sub-timers, marker-gated. CGH 2026-10-22

// -------------------------------------------------------------------------------------------------
//  For each branch marked for affordability analysis, calculates per customer and per year the
//  income, the additional customer costs, and each fuel's energy use, energy bill and device costs,
//  and saves them as results. A fuel's bill uses a flat price or a block tariff with monthly,
//  quarterly or annual billing, and time-sliced demand where the fuel has a load shape.
// -------------------------------------------------------------------------------------------------
procedure CalcAffordability(const RegionID, ScenarioID: Integer);

var
  AffordabilityBranchID, y, f, i, ts, TSID, TSGID, TSGIX, FuelID, NumAfBranches, IncScaleID, IncUnitID, CustCostScaleID, CustCostUnitID, NumFuels, FirstYear, LastYear, DeviceBranchID, AfIX, bp: Integer;
  TimeSlicedMethod, ConfigOK: boolean;
  TechBranches, CatBranches, AllTechBranches: TIntegerArray;
  BillPeriodUsageGJ, AnnDeviceCosts: TDoubleArray;
  UsageGJ, SliceGJ, FixedCost, DeviceCost, BillPeriodFactor, UnitFuelPrice, AnnEnergyCost, IncomeFac, CustCostFac, FuelCostFac, FlatRateFac, EnergyFac, AnnCustomerCosts, AnnIncome, NumCust, TSMultiplier, AnnUsageGJ: double;
  AfArray: Array of AffordabilityRec;
  Q: TnxQuery;
  TSGroup: TimeSliceGroupRecord;

  // -----------------------------------------------------------------------------------------------
  //  Finds a fuel's position in the list of fuels of the affordability branch being calculated (-1
  //  if it is not there).
  // -----------------------------------------------------------------------------------------------
  function _GetAfFuelIndex(const SearchFuelID: Integer): Integer;

  var
    f: Integer;

  begin
    result := -1;
    for f := 0 to High(AfArray) do
      if AfArray[f].FuelID = SearchFuelID then
        begin
          result := f;
          exit;
        end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Returns one customer's bill for one billing period under the current block tariff: the fixed
  //  charge plus the cost of the energy used in each block of the rate structure.
  // -----------------------------------------------------------------------------------------------
  function _GetTotCostPerCustomerforBillPeriod(UsageGJ: double; TheFixedCost: double): double;

  var

    BlockGJ, PrevBlockGJ, BlockCost, UpperLimitGJ: double;
    DoExit: boolean;
    rr: Integer;

  begin
    result := TheFixedCost;
    PrevBlockGJ := 0;
    for rr := 0 to gl.tariff.NumRates - 1 do
      begin
        UpperLimitGJ := gl.tariff.Rates[rr].UpperLimitEnergyUse * EnergyFac;
        if (rr = gl.tariff.NumRates - 1) or (UsageGJ <= UpperLimitGJ) then
          begin
            BlockGJ := (UsageGJ - PrevBlockGJ);
            DoExit := true;
          end
        else
          begin
            BlockGJ := (UpperLimitGJ - PrevBlockGJ);
            DoExit := false;
          end;
        if (rr = 0) and gl.tariff.FirstRateFlat then
          BlockCost := gl.tariff.Rates[rr].Rate * FlatRateFac
        else
          BlockCost := (gl.tariff.Rates[rr].Rate * FuelCostFac) * BlockGJ;
        result := result + BlockCost;
        PrevBlockGJ := PrevBlockGJ + BlockGJ;
        if DoExit then
          Break;
      end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Returns how many time slices of the area's first time-slice level make up one billing period
  //  (month, quarter or year), and reports whether the time slices can be matched to that billing
  //  period at all.
  // -----------------------------------------------------------------------------------------------
  function _GetBPMultiplier(BillPeriod, VarID: Integer; var BPConfigOK: boolean): double;

  begin
    BPConfigOK := true;
    result := 1;
    if BillPeriod = BillMonthly then
      begin
        case gl.TSConfigArray[0] of
          tsc12Months:
            result := 1; // months per month
          tsc53Weeks:
            result := (365 / 7) / 12; // weeks per month 4.34
          tsc365Days:
            result := (365 / 7); // days per month
          tsc8760Hours:
            result := 8760 / 12; // hours per month
        else
          BPConfigOK := false;
        end; // case
      end
    else if BillPeriod = BillQuarterly then
      begin
        case gl.TSConfigArray[0] of
          tsc12Months:
            result := 4; // months per quarter
          tsc53Weeks:
            result := 4 * (365 / 7) / 12; // weeks per quarter
          tsc365Days:
            result := 4 * (365 / 7); // days per month
          tsc8760Hours:
            result := 4 * 8760 / 12; // hours per month
        else
          BPConfigOK := false;
        end; // case
      end
    else // annual - OK
      begin
        case gl.TSConfigArray[0] of
          tscYear:
            result := 1; // years per year
          tsc2Seasons:
            result := 2; // 2 seasons per year   //This one may not be accurate as seasons may not start at start of year - suppose could simply disallow this
          tsc4Seasons, tsc4Quarters:
            result := 4; // 4 seasons per year   //This one may not be accurate as seasons may not start at start of year
          tsc12Months:
            result := 12; // months per year
          tsc53Weeks:
            result := 365 / 7; // weeks per year
          tsc365Days:
            result := 365; // days per year
          tsc8760Hours:
            result := 8760; // hours per year
        else
          begin
            BPConfigOK := false;
            Assert(false, 'Bad Timeslice config in _GetBPMultiplier.');
          end;
        end; // case
      end;
  end;

  // -----------------------------------------------------------------------------------------------
  //  Returns the demand for one fuel in one time slice, added up over all the technologies below
  //  the affordability branch.
  // -----------------------------------------------------------------------------------------------
  function _GetSlicedDemandGJ(const RegionID, ScenarioID, YearID, FuelID, TSID: Integer): double;

  var
    b: Integer;

  begin
    result := 0;
    for b := 0 to High(AllTechBranches) do
      result := result + NewReadResult(AllTechBranches[b], RegionID, ScenarioID, YearID, DMDLoadShapeEnergyID, FuelID, TSID);
  end;


// If billing is monthly or quarterly then affordability calculation only possible if fuel demand is timesliced and differentiated by branch
// If its annual then this its OK if not timesliced - but this is almost never the case

begin
  FirstYear := gl.BaseYear;
  LastYear := gl.EndYear;
  if IsCA(ScenarioID) then
    LastYear := gl.FirstScenarioYear - 1;
  if (not gl.IncludeDemand) or (not gl.ShowAffordability) then
    exit;
  Q := TnxQuery.Create(nil);
  try
    with Q do
      begin
        database := CalcData.nxDatabase;
        SQL.Text := Format('SELECT * FROM StaticData SD WHERE (SD.VariableID = %d) and (SD.Expression <> 0)', [IsAffordabilityID]);
        Q.Open;
        while NOT Q.Eof do
          begin
            AffordabilityBranchID := Q.FieldByName('BranchID').AsInteger;
            if FastIsBranchVisible(AffordabilityBranchID, RegionID) and GetBranch(AffordabilityBranchID).LAffordabilityBranch then // a branchfor which we wish to calc affordability in this region/scenario
              begin
                IncScaleID := StaticGetExpressionI(AffordabilityBranchID, IncomeScaleID);
                IncUnitID := StaticGetExpressionI(AffordabilityBranchID, IncomeUnitID);
                IncomeFac := DataScaleFactor(IncScaleID) * CalcData.SameClassConvUnits(IncUnitID, DollarsUnit);
                CustCostScaleID := StaticGetExpressionI(AffordabilityBranchID, CustomerCostsScaleID);
                CustCostUnitID := StaticGetExpressionI(AffordabilityBranchID, CustomerCostsUnitID);
                CustCostFac := DataScaleFactor(CustCostScaleID) * CalcData.SameClassConvUnits(CustCostUnitID, DollarsUnit);

                // get array of income and costs at the affordability branch - later will add to the cust costs for each technology
                CountDemandBranchesBelowBranch(AffordabilityBranchID, -1, BTypeDemandCategory, CatBranches, false);

                // get list of fuels relevant to this branch
                SetLength(AfArray, 0);
                NumFuels := 0;
                for f := 0 to High(gl.AffordabilityFuels) do
                  begin
                    FuelID := gl.AffordabilityFuels[f];
                    NumAfBranches := CountDemandBranchesBelowBranch(AffordabilityBranchID, FuelID, BTypeDemandTechnology, TechBranches, false);
                    if NumAfBranches > 0 then
                      begin
                        Inc(NumFuels);
                        SetLength(AfArray, NumFuels);
                        AfArray[NumFuels - 1].FuelID := FuelID;
                        AfArray[NumFuels - 1].VarID := DMDFuelPriceBaseID + f;
                        AfArray[NumFuels - 1].CostNumUnitID := StaticGetExpressionI(AffordabilityBranchID, DMDFuelPriceUnitBaseID + f);
                        AfArray[NumFuels - 1].CostDenomUnitID := StaticGetExpressionI(AffordabilityBranchID, DMDFuelPriceDenomUnitBaseID + f);
                      end;
                  end;
                for y := FirstYear to LastYear do
                  if IsResultYear(y) then
                    begin
                      gl.CalcYear := y;
                      AnnIncome := GetResult(AffordabilityBranchID, AffordabilityIncomeID, RegionID, ScenarioID, y) * IncomeFac;
                      AnnCustomerCosts := GetResult(AffordabilityBranchID, CustomerCostsID, RegionID, ScenarioID, y) * CustCostFac; // first 0 index means across all fuels (eg insulation)
                      WriteResult(AffordabilityBranchID, RegionID, ScenarioID, y, DMDAffordabilityIncomeID, -1, -1, AnnIncome); // not - just saved by branch - not by fuel
                      WriteResult(AffordabilityBranchID, RegionID, ScenarioID, y, DMDAffordabilityAdditionalCustomerCostID, -1, -1, AnnCustomerCosts);
                    end;
                TSGroup := GetTSGroupFromID(gl.TSConfigArray[0]);

                // Now caculate fuel costs for each fuel at affordability branch
                for f := 0 to High(AfArray) do
                  begin // get energy demand for each fuel
                    FuelID := AfArray[f].FuelID;
                    CountDemandBranchesBelowBranch(AffordabilityBranchID, FuelID, BTypeDemandTechnology, AllTechBranches, true);
                    TimeSlicedMethod := gl.ShowLoadShapes and ValidDemandLoadShapeFuel(FuelID, RegionID, ScenarioID);
                    FuelCostFac := CalcData.SameClassConvUnits(AfArray[f].CostNumUnitID, DollarsUnit) / CalcData.SameClassConvUnits(AfArray[f].CostDenomUnitID, GigajoulesUnit);
                    FlatRateFac := CalcData.SameClassConvUnits(AfArray[f].CostNumUnitID, DollarsUnit);
                    EnergyFac := CalcData.SameClassConvUnits(AfArray[f].CostDenomUnitID, GigajoulesUnit);

                    if TimeSlicedMethod then // add code if calc by time slice
                      begin
                        // Loop through all technologies, get their demand by time slice - allocate the slices to the billing periods billing periods must be equal or longer than time slices see
                        // if there is tariff method there for y := FirstYear to LastYear do
                        for y := FirstYear to LastYear do
                          if IsResultYear(y) then
                            begin
                              gl.CalcYear := y;
                              gl.tariff.ID := -1;
                              UnitFuelPrice := GetResult(AffordabilityBranchID, AfArray[f].VarID, RegionID, ScenarioID, y, 0, 0, 0, 0, true); // Populate gl.Tariff forthe year
                              FixedCost := gl.tariff.FixedCost * FlatRateFac;
                              if gl.tariff.ID = -1 then // not using tariff - just a value from unitfuelprice - but that value could be time sliced
                                begin
                                  NumCust := GetResult(AffordabilityBranchID, DMDTotalActivityID, RegionID, ScenarioID, y);
                                  if NumCust = 0 then
                                    NumCust := 1;
                                  AnnEnergyCost := 0;
                                  AnnUsageGJ := 0;
                                  for ts := 0 to High(TimeSliceArray) do
                                    begin
                                      TSID := TimeSliceArray[ts].ID;
                                      gl.CurrentTimeSliceID := TSID;
                                      SliceGJ := _GetSlicedDemandGJ(RegionID, ScenarioID, y, FuelID, TSID);
                                      UsageGJ := SliceGJ / NumCust; // usage per cust in the time slice
                                      UnitFuelPrice := GetResult(AffordabilityBranchID, AfArray[f].VarID, RegionID, ScenarioID, y) * FuelCostFac;
                                      AnnEnergyCost := AnnEnergyCost + (UnitFuelPrice * UsageGJ);
                                      AnnUsageGJ := AnnUsageGJ + UsageGJ;
                                    end;
                                end
                              else // do use special tariff function
                                begin
                                  SetLength(BillPeriodUsageGJ, 0);
                                  TSMultiplier := _GetBPMultiplier(gl.tariff.BillingPeriod, AfArray[f].VarID, ConfigOK);
                                  if gl.tariff.BillingPeriod = BillMonthly then
                                    Init1DoubleArray(BillPeriodUsageGJ, 12)
                                  else if gl.tariff.BillingPeriod = BillQuarterly then
                                    Init1DoubleArray(BillPeriodUsageGJ, 4)
                                  else // annual - OK
                                    Init1DoubleArray(BillPeriodUsageGJ, 1);
                                  for ts := 0 to High(TimeSliceArray) do
                                    begin
                                      TSID := TimeSliceArray[ts].ID;
                                      TSGID := GetTimeSlice(TSID).TSGroupID[0];
                                      TSGIX := GetTimeSliceGroup(1, TSGID).Index;
                                      SliceGJ := _GetSlicedDemandGJ(RegionID, ScenarioID, y, FuelID, TSID);
                                      // Assert(TSGID <> -1, 'Bad TSGroup in CalcAffordability');
                                      // Assert(Between(TSGIX, 0, High(TSGroupArray[0])), Format('Bad TSGroup (%d) in CalcAffordability (Last is %d)',[TSGIX, High(TSGroupArray[0])]));
                                      // SliceGJ := CalcGetOneYearAggResult(AffordabilityBranchID, ScenarioID, RegionID, DMDLoadShapeEnergyID, FuelDimID, TimeSliceDimID, FuelID, TSID, y); // usage across all customers in the timeslice
                                      // TSGroupUsageGJ[TSGroup.Ord] := TSGroupUsageGJ[TSGroup.Ord] + SliceGJ;
                                      bp := Trunc(TSGIX / TSMultiplier);
                                      // Assert(Between(bp, 0, High(BillPeriodUsageGJ)), 'Bad mapping of time slices to billing periods in CalcAffordability');
                                      BillPeriodUsageGJ[bp] := BillPeriodUsageGJ[bp] + SliceGJ;
                                    end;
                                  AnnEnergyCost := 0;
                                  AnnUsageGJ := 0;
                                  for bp := 0 to High(BillPeriodUsageGJ) do
                                    begin
                                      // get the average usage per customer in the billing period
                                      if gl.tariff.Customers <= 0 then
                                        RaiseLPError(AffordabilityBranchID, RegionID, ScenarioID, y, AfArray[f].VarID, 0, _('Customers must be greater than zero in Tariff function.'), '')
                                      else
                                        UsageGJ := BillPeriodUsageGJ[bp] / gl.tariff.Customers; // usage per customer in bill period
                                      // price per customer based on rate structure
                                      AnnUsageGJ := AnnUsageGJ + UsageGJ;
                                      AnnEnergyCost := AnnEnergyCost + _GetTotCostPerCustomerforBillPeriod(UsageGJ, FixedCost); // cost per customer for bill period
                                    end;
                                end;
                              WriteResult(AffordabilityBranchID, RegionID, ScenarioID, y, DMDAffordabilityEnergyCostID, FuelID, -1, AnnEnergyCost);
                              WriteResult(AffordabilityBranchID, RegionID, ScenarioID, y, DMDAffordabilityUsageID, FuelID, -1, AnnUsageGJ);
                            end;
                      end
                    else // demand for this fuel does not have loadshapes so just get annual demand and allocate equally to monthly or quaterly billing periods
                      begin
                        for y := FirstYear to LastYear do
                          if IsResultYear(y) then
                            begin
                              gl.CalcYear := y;
                              gl.tariff.ID := -1;
                              UnitFuelPrice := GetResult(AffordabilityBranchID, AfArray[f].VarID, RegionID, ScenarioID, y, 0, 0, 0, 0, true) * FuelCostFac; // Populate gl.Tariff
                              AnnUsageGJ := CalcGetOneYearAggResult(AffordabilityBranchID, ScenarioID, RegionID, DMDFinalEnergyDemandID, FuelDimID, 0, FuelID, 0, y);
                              if gl.tariff.ID = -1 then // not using tariff
                                begin
                                  NumCust := GetResult(AffordabilityBranchID, DMDTotalActivityID, RegionID, ScenarioID, y);
                                  if NumCust = 0 then
                                    NumCust := 1;
                                  UsageGJ := AnnUsageGJ / NumCust;
                                  AnnEnergyCost := UnitFuelPrice * UsageGJ;
                                  WriteResult(AffordabilityBranchID, RegionID, ScenarioID, y, DMDAffordabilityUsageID, FuelID, -1, UsageGJ);
                                end
                              else // Using Tariff function to get fuel price
                                begin
                                  FixedCost := gl.tariff.FixedCost * FlatRateFac;
                                  if gl.tariff.BillingPeriod = BillMonthly then
                                    BillPeriodFactor := 12
                                  else if gl.tariff.BillingPeriod = BillQuarterly then
                                    BillPeriodFactor := 4
                                  else
                                    begin
                                      BillPeriodFactor := 1;
                                      Assert(gl.tariff.BillingPeriod = billAnnually, 'Bad Billing Period in CalcAffordability');
                                    end;
                                  UsageGJ := AnnUsageGJ / BillPeriodFactor;
                                  if gl.tariff.Customers <= 0 then
                                    RaiseLPError(AffordabilityBranchID, RegionID, ScenarioID, y, AfArray[f].VarID, 0, _('Customers must be greater than zero in Tariff function.'), '')
                                  else
                                    UsageGJ := UsageGJ / gl.tariff.Customers;
                                  WriteResult(AffordabilityBranchID, RegionID, ScenarioID, y, DMDAffordabilityUsageID, FuelID, -1, UsageGJ * BillPeriodFactor);
                                  AnnEnergyCost := BillPeriodFactor * _GetTotCostPerCustomerforBillPeriod(UsageGJ, FixedCost); // cost per customer for bill period
                                end;
                              // Ann Fuel Cost per Customer
                              WriteResult(AffordabilityBranchID, RegionID, ScenarioID, y, DMDAffordabilityEnergyCostID, FuelID, -1, AnnEnergyCost);
                            end;
                      end;
                    // Device costs for each fuel
                    SetLength(AnnDeviceCosts, 0);
                    Init1DoubleArray(AnnDeviceCosts, LastYear - FirstYear + 1);
                    for i := 0 to High(AllTechBranches) do
                      begin
                        DeviceBranchID := AllTechBranches[i];
                        AfIX := _GetAfFuelIndex(FuelID);
                        Assert(FuelID <> -1, 'Bad FuelID in CalcAffordability');
                        for y := FirstYear to LastYear do
                          if IsResultYear(y) then
                            begin
                              DeviceCost := CalcGetOneYearAggResult(DeviceBranchID, ScenarioID, RegionID, SocialCostID, 0, 0, 0, 0, y); // usage across all customers in the timeslice
                              AnnDeviceCosts[y - gl.BaseYear] := AnnDeviceCosts[y - gl.BaseYear] + DeviceCost;
                            end;
                      end;
                    for y := FirstYear to LastYear do
                      if IsResultYear(y) then
                        begin
                          NumCust := GetResult(AffordabilityBranchID, DMDTotalActivityID, RegionID, ScenarioID, y);
                          if NumCust = 0 then
                            NumCust := 1;
                          WriteResult(AffordabilityBranchID, RegionID, ScenarioID, y, DMDAffordabilityDeviceCostsID, FuelID, -1, AnnDeviceCosts[y - gl.BaseYear] / NumCust);
                        end;
                    SetLength(AnnDeviceCosts, 0);
                  end;
              end;
            Q.Next;
          end;
      end;
  finally
    Q.free;
  end;
end;

// -------------------------------------------------------------------------------------------------
//  Says whether a year is one in which the calculation makes its data checks: the base year, the
//  first scenario year, the end year, and the years for which results are saved (or every tenth
//  year when results are saved for every year).
// -------------------------------------------------------------------------------------------------
function IsCheckYear(const YearID: Integer): boolean;

var
  DoCheckYear: boolean;

begin
  DoCheckYear := true;
  if gl.CustomYears or (gl.WriteResultsEvery > 1) then
    DoCheckYear := IsResultYear(YearID)
  else if gl.WriteResultsEvery <= 1 then
    DoCheckYear := (YearID mod 10 = 0);
  result := (YearID = gl.BaseYear) or (YearID = gl.EndYear) or (YearID = gl.FirstScenarioYear) or DoCheckYear;
end;

var
  // Whether a share-sum check can apply to a demand branch, by BranchArray
  // index: -1 not decided yet, 0 no, 1 yes. CheckShareSum is called for every
  // demand category in every region and check year -- 59,730 times on a warm
  // Africa 3.0 calculation, 8.9 s -- and most of those categories have no
  // share units below them, so each call walked the children (and in the base
  // year their descendants), copying branch records, only to find nothing to
  // add up. Whether a check can apply depends only on the branch and its
  // children: the useful-energy and end-use-intensity methods, and a child
  // measured in shares. That is decided once per branch per calculation here,
  // and a branch where it cannot apply returns at once. The table is dropped at
  // the start of each calculation (ResetShareCheckCache) and is used only while
  // calculating, so an edit between calculations can never leave it stale.
  // CGH 2026-10-22
  ShareCheckNeeded: array of ShortInt;

// -------------------------------------------------------------------------------------------------
//  Forgets which demand branches need a share check. Called at the start of each calculation.
// -------------------------------------------------------------------------------------------------
procedure ResetShareCheckCache;
begin
  SetLength(ShareCheckNeeded, 0);
end;

// -------------------------------------------------------------------------------------------------
//  Says whether a share check can apply to a demand branch: it uses the useful-energy or end-use-
//  intensity method, or has a branch below it measured in shares. Worked out once per branch per
//  calculation and remembered.
// -------------------------------------------------------------------------------------------------
function ShareCheckApplies(const TheIndex: Integer): boolean;
var
  i, SubIndex: Integer;
begin
  if Length(ShareCheckNeeded) <> Length(BranchArray) then
    begin
      SetLength(ShareCheckNeeded, 0);
      SetLength(ShareCheckNeeded, Length(BranchArray));
      for i := 0 to High(ShareCheckNeeded) do
        ShareCheckNeeded[i] := -1;
    end;
  if ShareCheckNeeded[TheIndex] < 0 then
    begin
      result := BranchArray[TheIndex].LEndUseIntensity or BranchArray[TheIndex].LUsefulMethod;
      if not result then
        for i := 0 to High(BranchArray[TheIndex].ChildID) do
          begin
            SubIndex := GetBranch(BranchArray[TheIndex].ChildID[i]).Index;
            if (SubIndex >= 0) and (SubIndex <= High(BranchArray)) and (BranchArray[SubIndex].UnitID = ShareUnit) then
              begin
                result := true;
                Break;
              end;
          end;
      ShareCheckNeeded[TheIndex] := Ord(result);
    end;
  result := ShareCheckNeeded[TheIndex] = 1;
end;

// -------------------------------------------------------------------------------------------------
//  Adds up the activity shares, or the fuel shares, of the branches directly below a demand
//  category and reports whether they total 100%. In the base year it also stops the calculation if
//  share and saturation units are mixed among neighboring branches.
// -------------------------------------------------------------------------------------------------
function CheckShareSum(BranchID, RegionID, ScenarioID, y: Integer; var totalshare: double; var ErrVariableID: Integer): boolean;

var
  scalefactor: double;
  ParentIsEndUseIntensity, ParentIsUseful: boolean;
  SubBranchID, SubBranchIndex, TheIndex, i, b, TheUnit, DMDMethod: Integer;
  FinalBY, OnlyWarn, DoCheck, ShareFound, SaturationFound, DoCheck2: boolean;
  DescendArray: TIntegerArray;

begin
  result := true;
  TheIndex := GetBranch(BranchID).Index;
  if BranchArray[TheIndex].BranchType in [BTypeDemandCategory, BTypeDemandRoot] then
    begin
      totalshare := 0;
      // Nothing below this branch is measured in shares and it uses neither the
      // useful-energy nor the end-use-intensity method: there is nothing to add
      // up, and the loop below would only confirm it. Only while calculating,
      // where the table is known to be current. See ShareCheckApplies.
      if gl.CalculatingLEAP and (not ShareCheckApplies(TheIndex)) then
        Exit;
      ParentIsEndUseIntensity := BranchArray[TheIndex].LEndUseIntensity;
      ParentIsUseful := BranchArray[TheIndex].LUsefulMethod;
      FinalBY := BranchArray[TheIndex].LFinalBaseYear;
      DoCheck := false;
      ShareFound := false;
      SaturationFound := false;
      OnlyWarn := false;
      if ((ParentIsEndUseIntensity and FinalBY and (ScenarioID = CurrentAccountsID))) or (ParentIsEndUseIntensity and (not ParentIsUseful)) then
        begin
          ErrVariableID := DMDFuelShareID;
          if (GetResult(BranchID, DMDEnergyIntensityID, RegionID, ScenarioID, y) = 0) then
            OnlyWarn := true;
        end
      else
        ErrVariableID := DMDActivityLevelID;
      for i := 0 to High(BranchArray[TheIndex].ChildID) do
        begin
          SubBranchID := BranchArray[TheIndex].ChildID[i];
          if FastIsBranchVisible(SubBranchID, RegionID) then
            begin
              SubBranchIndex := GetBranch(SubBranchID).Index;
              DMDMethod := BranchArray[SubBranchIndex].DMDMethod;
              TheUnit := BranchArray[SubBranchIndex].UnitID;
              DoCheck := false;
              if (y = gl.BaseYear) then
                begin
                  ProfSubEnter('DMD: share check, base-year descendants');
                  GetBranchDescendents(SubBranchID, DescendArray, false);
                  DoCheck2 := true;
                  for b := 0 to High(DescendArray) do
                    if GetBranch(DescendArray[b]).DMDMethod in [dmStock, dmTransport] then
                      begin
                        DoCheck2 := false;
                        Break;
                      end;
                  ProfSubLeave;
                  if DoCheck2 then
                    begin
                      if TheUnit = ShareUnit then
                        ShareFound := true;
                      if TheUnit = SaturationUnit then
                        SaturationFound := true;
                      if (not(ParentIsUseful or ParentIsEndUseIntensity)) then
                        if (ShareFound and SaturationFound) then
                          RaiseLPError(SubBranchID, RegionID, ScenarioID, y, DMDActivityLevelID, 0, _('Share and saturation units cannot be used together in neighboring branches.'), '')
                    end;
                end;
              if ((TheUnit = ShareUnit) or (ParentIsUseful)) and (DMDMethod = dmActivity) or (ErrVariableID = DMDFuelShareID) then
                begin
                  if ParentIsUseful or ParentIsEndUseIntensity then
                    begin
                      DoCheck := true;
                      scalefactor := 1 / 100;
                    end
                  else
                    begin
                      scalefactor := DataScaleFactor(BranchArray[SubBranchIndex].ScaleID);
                      DoCheck := true;
                    end;
                  if ErrVariableID = DMDFuelShareID then
                    totalshare := totalshare + (GetResult(BranchArray[TheIndex].ChildID[i], DMDFuelShareID, RegionID, ScenarioID, y) / 100)
                  else
                    totalshare := totalshare + (GetResult(BranchArray[TheIndex].ChildID[i], DMDActivityLevelID, RegionID, ScenarioID, y) * scalefactor);
                end;
            end;
        end;
      if DoCheck and (not ShareSumOK(totalshare)) then
        begin
          if OnlyWarn then
            AddDiagNosticMessage(BranchID, ErrVariableID, RegionID, ScenarioID, y, cmtInformation, Format(_('Shares for "%s" variable sum to %s%%. Total device energy use also zero.'), [GetVariableName(ErrVariableID), FloattoStrF(totalshare * 100, ffNumber, 15, 1)]))
          else
            result := false;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Calculates one demand branch and every branch below it for one region, scenario and year: the
//  activity level of each branch, the energy use of each technology, and the check that shares add
//  up to 100%. With optimization, optimized branches are left to the optimization pass and the
//  others to the first pass.
// -------------------------------------------------------------------------------------------------
procedure CalcDemandBranchAndDescendents(const BranchID, RegionID, ScenarioID, y: Integer; const IsFirstScen, IsOpCalc: boolean; LPLoop: Integer);

var
  i, ErrVariableID: Integer;
  IsDMDOptimized, DoProceed: boolean;
  ErrMess, ExtraTxt: string;
  tshare: double;
  BranchRec: TBranchData;
  RegRec: TRegionRecord;

  // -----------------------------------------------------------------------------------------------
  //  Says whether a branch is directly below the Demand branch (a sector), the level at which the
  //  progress display is updated.
  // -----------------------------------------------------------------------------------------------
  function DLGBranch(const BranchID: Integer): boolean;

  begin
    result := (GetParentID(BranchID) = DemandBranchID);
  end;

begin
  if not FastIsBranchVisible(BranchID, RegionID) then
    exit
  else
    begin
      RegRec := GetRegion(RegionID);
      BranchRec := GetBranch(BranchID);
      if DLGBranch(BranchID) then
        begin
          RefreshCalcDialog('', BranchID, y, RegionID, ScenarioID, IsOpCalc, false);
        end;
      ProfSubEnter('DMD: CalcActivityValue');
      CalcActivityValue(BranchID, RegionID, ScenarioID, y, true);
      ProfSubLeave;
      if IsFirstScen and (RegionID = FirstRegionID) and (y = gl.BaseYear) and DuplicateBranchName(BranchID) then
        RaiseLPError(BranchID, RegionID, ScenarioID, y, -1, 0, Format(_('Duplicate neighboring branch name "%s"'), [GetBranchName(BranchID)]), '', false, true);
      if (BranchRec.BranchType = BTypeDemandTechnology) then
        begin
          ProfSubEnter('DMD: CalcEnergyValue');
          CalcEnergyValue(BranchID, RegionID, ScenarioID, y, true);
          ProfSubLeave;
        end
      else if (BranchRec.BranchType in [BTypeDemandCategory, BTypeDemandRoot]) then
        begin
          // #347: for a useful energy demand this is not worth a note - it is fatal. The useful
          // energy intensity is applied per technology, so with nothing below the branch it is
          // applied to nothing and the demand disappears without a word. Stop instead. The note
          // below still covers the general case, where an empty category is only untidy.
          // CGH 2026-08-22
          if (High(BranchRec.ChildID) < 0) and BranchRec.LEndUseIntensity and BranchRec.LUsefulMethod then
            RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDUsefulEnergyIntensityID, 0, Format(_('Useful energy demand "%s" has no technologies below it.'), [GetBranchName(BranchID)]), _('A useful energy demand must have at least one technology branch below it to meet the demand.'),
              false, true);
          if (LPLoop = 0) and IsFirstScen and (High(BranchRec.ChildID) < 0) and (y = gl.BaseYear) then
            AddDiagNosticMessage(BranchID, DMDUsefulEnergyIntensityID, RegionID, ScenarioID, gl.BaseYear, cmtInformation, Format(_('Lowest level demand branch "%s" is not a technology.'), [GetBranchName(BranchID)]));
          if (not IsOpCalc) then
            DoProceed := true
          else
            begin
              IsDMDOptimized := IsOpCalc and GetIsDemandBranchOptimized(BranchID, ScenarioID, RegionID);
              if (IsDMDOptimized) and (LPLoop = 0) then
                DoProceed := false
              else if (not IsDMDOptimized) and (LPLoop > 0) then
                DoProceed := false
              else
                DoProceed := true;
            end;
          if DoProceed then
            begin
              if (BranchRec.BranchType in [BTypeDemandCategory, BTypeDemandRoot]) and IsShareCheckYear(y) then
                begin
                ProfSubEnter('DMD: CheckShareSum');
                if (not CheckShareSum(BranchID, RegionID, ScenarioID, y, tshare, ErrVariableID)) then
                  begin
                    if ErrVariableID = DMDFuelShareID then
                      ErrMess := Format(_('Fuel shares under branch "%s" sum to %s%%'), [GetBranch(BranchID).Name, FloattoStrF(tshare * 100, ffNumber, 15, 1)])
                    else
                      ErrMess := Format(_('Activity shares under branch "%s" sum to %s%%'), [GetBranch(BranchID).Name, FloattoStrF(tshare * 100, ffNumber, 15, 1)]);
                    ExtraTxt := _('When using shares, the sum of all immediately neighboring branches must be 100%') + crlf + _('If neighboring branches need not sum to 100%, consider using percent saturations.');
                    ReportShareSum(GetFirstChildID(BranchID), ErrVariableID, RegionID, ScenarioID, y, ErrMess, ExtraTxt);
                  end;
                ProfSubLeave;
                end;
              for i := 0 to High(BranchRec.ChildID) do
                CalcDemandBranchAndDescendents(BranchRec.ChildID[i], RegionID, ScenarioID, y, IsFirstScen, IsOpCalc, LPLoop);
            end;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Calculates demand costs entered as a cost of saved energy, for a branch and every branch below
//  it: the unit cost times the energy saved compared with the reference scenario.
// -------------------------------------------------------------------------------------------------
procedure CalcDemandCosts(const BranchID, RegionID, ScenarioID, y: Integer; const IsFirstScen, IsOpCalc: boolean);

var
  BaseReadYear, CSEEnergyUnitID, FuelID, DMDMethod, CSEScenarioID, i, CostUnitID, TheIndex, BranchType: Integer;
  TotCost, EConvFactor, UnitCost, CostConvFactor, DomFrac, ForEXFrac, EBefore, EAfter, EDiff: double;
  UnitRecord: TUnitRecord;
  FuelRec: TFuelRecord;

  // -----------------------------------------------------------------------------------------------
  //  Says whether a branch is directly below the Demand branch (a sector).
  // -----------------------------------------------------------------------------------------------
  function DLGBranch(const BranchID: Integer): boolean;

  begin
    result := (GetParentID(BranchID) = DemandBranchID);
  end;

begin
  TheIndex := GetBranch(BranchID).Index;
  BranchType := BranchArray[TheIndex].BranchType;
  DMDMethod := BranchArray[TheIndex].DMDMethod;
  if BranchType in [BTypeDemandCategory, BTypeDemandRoot, BTypeDemandTechnology] then
    begin
      if not FastIsBranchVisible(BranchID, RegionID) then
        exit;
      for i := 0 to High(BranchArray[TheIndex].ChildID) do
        CalcDemandCosts(BranchArray[TheIndex].ChildID[i], RegionID, ScenarioID, y, IsFirstScen, IsOpCalc);
      if (BranchID <> DemandBranchID) then
        begin
          CostUnitID := BranchArray[TheIndex].CostUnit;
          if CostUnitID <= 0 then
            RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDCostID, 0, _('Demand cost unit not specified.'), '', false, true);
          UnitCost := GetResult(BranchID, DMDCostID, RegionID, ScenarioID, y);
          CostConvFactor := CalcData.SameClassConvUnits(CostUnitID, DollarsUnit) * DataScaleFactor(BranchArray[TheIndex].CostScale);
          UnitCost := UnitCost * CostConvFactor;
          if UnitCost <> 0 then
            begin
              case BranchArray[TheIndex].CostMethod of
                DMDCostMethodCSE:
                  begin
                    TotCost := 0;
                    DomFrac := 1;
                    CSEScenarioID := StaticGetExpressionI(BranchID, dActivityDataCSEScenarioID);
                    if gl.CSEScenarioID <> CSEScenarioID then
                      RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDCostID, 0, _('Only one scenario allowed as the reference for CSE costs.'), Format(_('Currently using both "%s" and "%s".'), [GetScenario(gl.CSEScenarioID).Name, GetScenario(CSEScenarioID).Name]),
                        false, true);
                    CSEEnergyUnitID := StaticGetExpressionI(BranchID, dActivityDataCSEEnergyUnitID);
                    UnitRecord := GetUnit(CSEEnergyUnitID);
                    if (BranchType in [BTypeDemandCategory, BTypeDemandRoot]) then
                      FuelID := -1
                    else
                      FuelID := CalcData.GetFuelIDFromBranchID(BranchID);
                    if gl.ShowForEx then
                      DomFrac := 1 - (GetResult(BranchID, DMDCostForExID, RegionID, ScenarioID, y) / 100);
                    ForEXFrac := 1 - DomFrac;
                    if FuelID >= 0 then
                      begin
                        FuelRec := GetFuel(FuelID);
                        CalcData.ConvertUnits(CSEEnergyUnitID, GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.NumUnitID, FuelRec.UnitID, 0, true, EConvFactor, FuelID, BranchID, dActivityDataCSEEnergyUnitID, RegionID, ScenarioID, y);
                      end
                    else
                      EConvFactor := CalcData.SameClassConvUnits(CSEEnergyUnitID, GigajoulesUnit);

                    if (y = gl.BaseYear) and OKtoSaveYearCosts(y) then
                      WriteResult(BranchID, RegionID, ScenarioID, y, SocialCostID, DMDCostCSEDimID, CostDomesticID, 0)
                    else
                      begin
                        if IsCA(CSEScenarioID) then
                          begin
                            BaseReadYear := gl.BaseYear;
                            CSEScenarioID := ScenarioID;
                            // results not actually saved for CA
                          end
                        else
                          BaseReadYear := y;
                        if CSEScenarioID = ScenarioID then
                          TotCost := 0
                        else
                          begin
                            if UnitCost <> 0 then
                              begin
                                if (BranchType in [BTypeDemandCategory, BTypeDemandRoot]) or ((BranchType = BTypeDemandTechnology) and (DMDMethod in [dmTransport, dmStock])) then
                                  begin
                                    EBefore := CalcGetOneYearAggResult(BranchID, CSEScenarioID, RegionID, DMDFinalEnergyDemandID, 0, 0, 0, 0, BaseReadYear);
                                    EAfter := CalcGetOneYearAggResult(BranchID, ScenarioID, RegionID, DMDFinalEnergyDemandID, 0, 0, 0, 0, y);
                                  end
                                else
                                  begin
                                    EBefore := ReadResult(BranchID, RegionID, CSEScenarioID, BaseReadYear, DMDFinalEnergyDemandID, FuelID);
                                    EAfter := ReadResult(BranchID, RegionID, ScenarioID, y, DMDFinalEnergyDemandID, FuelID);
                                  end;
                                EDiff := EBefore - EAfter;
                                if EDiff < 0 then
                                  EDiff := 0;
                                TotCost := UnitCost * EDiff / EConvFactor;
                              end;
                          end;
                        if OKtoSaveYearCosts(y) then
                          begin
                            WriteResult(BranchID, RegionID, ScenarioID, y, SocialCostID, DMDCostCSEDimID, CostDomesticID, TotCost * DomFrac);
                            if gl.ShowForEx then
                              WriteResult(BranchID, RegionID, ScenarioID, y, SocialCostID, DMDCostCSEDimID, CostForeignID, TotCost * ForEXFrac);
                          end;
                      end;
                  end;
              end;
            end; // case
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Adds one technology's energy use to the system load curve of its fuel, slice by slice, using the
//  technology's load shape, and saves the technology's power and energy in each time slice. Stops
//  the calculation if the load shape does not sum to 100%.
// -------------------------------------------------------------------------------------------------
procedure AddtoEndogLoadShape(const BranchID, RegionID, ScenarioID, y, FuelID: Integer; EnergyAmount: double; IsEndUseIntensity: boolean = false);

{ ************************************************************************ }
{ Builds up the system load curve as the sum of all the device load shapes }
{ all done in GJ }
{ ************************************************************************ }

var
  ScID, ts, BID: Integer;
  FuelRec: TFuelRecord;
  TotFrac, EnergyFrac, SliceGJ, SliceHrs, SlicekW: double;
  RegRec: TRegionRecord;
  // TsVals: TDoubleArray;

begin
  ScID := ScenarioID;
  RegRec := GetRegion(RegionID);
  // #378: a scenario overriding Current Accounts owns its base-year/historical values - don't redirect it.
  if IsCurrentAccountsYear(ScenarioID, y) then
    ScID := CurrentAccountsID;
  if gl.ShowLoadShapes and ValidDemandLoadShapeFuel(FuelID, RegionID, ScID) then
    begin
      FuelRec := GetFuel(FuelID);
      TotFrac := 0;
      if IsEndUseIntensity then
        BID := GetParentID(BranchID)
      else
        BID := BranchID;
      // Not a discarded experiment: added already commented out in 2024.5.0.9 (1e299bc),
      // beside the real hoists in that commit. It would save a store lookup per slice, not
      // the repeated CalcVar passes, and is not a straight swap -- the body below still
      // needs gl.CurrentTimeSliceID set for its other reads. CGH 2026-08-19
      // TSVals := GetAllTSResultX(BID, DMDLoadShapeID, RegionID, ScID, y);
      for ts := 0 to High(TimeSliceArray) do
        begin
          gl.CurrentTimeSliceID := TimeSliceArray[ts].ID;
          EnergyFrac := GetResult(BID, DMDLoadShapeID, RegionID, ScID, y);
          TotFrac := TotFrac + EnergyFrac;
          SliceGJ := EnergyAmount * EnergyFrac / 100;
          SliceHrs := TimeSliceArray[ts].Hours;
          if SliceHrs > 0 then
            begin
              EndogLoadShapeArray[RegRec.UsedIndex, FuelRec.UsedIndex, y - gl.BaseYear, ts] := EndogLoadShapeArray[RegRec.UsedIndex, FuelRec.UsedIndex, y - gl.BaseYear, ts] + SliceGJ;
              SlicekW := (SliceGJ / GJperkWhr) / SliceHrs;
              WriteResult(BranchID, RegionID, ScenarioID, y, DMDLoadShapePowerID, FuelID, TimeSliceArray[ts].ID, SlicekW);
              WriteResult(BranchID, RegionID, ScenarioID, y, DMDLoadShapeEnergyID, FuelID, TimeSliceArray[ts].ID, SliceGJ);
            end
          else
            RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDLoadShapeID, 0, _('Invalid time slices: hours cannot be zero.'), '', true, true, false, spScnTimeSlices);
        end;
      if (not ShareSumOK(TotFrac, 100)) and IsShareCheckYear(y) then
        ReportShareSum(BranchID, DMDLoadShapeID, RegionID, ScenarioID, y, Format(_('Load shape values sum to %s%%'), [FloattoStrF(TotFrac, ffNumber, 15, 1)]), _('Yearly Shapes must sum to 100% across all time slices.'), spScnYearlyShapes, DMDLoadShapeID);
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Returns the total activity of a demand branch: its own activity level multiplied by those of
//  every branch above it, and by its fuel share where end-use intensities are used. While
//  calculating it also saves the branch's demand cost, unless the optimization is costing that
//  branch.
// -------------------------------------------------------------------------------------------------
function CalcActivityValue(const BranchID, RegionID, ScenarioID, y: Integer; const CalcMode: boolean): double;

var
  CostUnitID, parentBranchID, ActivityUnit, fromRegionID, fromScenarioID: Integer;
  AcValue, parentValue: double;
  Index, PIndex, NumScale: Integer;
  scalefactor: double;
  ParentIsUseful, ParentIsEndUseIntensity: boolean;
  CostConvFactor, FuelShare, TotCost: double;
  DomFrac, ForEXFrac, UnitCost: double;
  ErrMess, TheExpression: string;
  BranchType, DMDMethod: Integer;
  CostedByOptimizer: boolean; // #356 (1)

begin
  parentBranchID := GetParentID(BranchID);
  index := GetBranch(BranchID).Index;
  DMDMethod := BranchArray[index].DMDMethod;
  ActivityUnit := BranchArray[index].UnitID;
  NumScale := BranchArray[index].ScaleID;
  if DMDMethod <> dmActivity then
    result := 1
  else
    begin
      PIndex := GetBranch(parentBranchID).Index;
      ParentIsEndUseIntensity := BranchArray[PIndex].LEndUseIntensity;
      ParentIsUseful := BranchArray[PIndex].LUsefulMethod;
      // Do one time check that BranchID is a technology branch
      if ParentIsEndUseIntensity and (y = gl.BaseYear) and (BranchArray[index].BranchType <> BTypeDemandTechnology) then
        RaiseLPError(BranchID, RegionID, CurrentAccountsID, y, DMDActivityLevelID, 0, _('Branches with end-use intensities must be parents of technology branches.'), '');
      if ParentIsUseful then
        scalefactor := 1 / 100
      else if ParentIsEndUseIntensity then
        scalefactor := 1
      else
        scalefactor := DataScaleFactor(NumScale);
      if (BranchID = DemandBranchID) then
        AcValue := 1
      else if ParentIsEndUseIntensity and (not ParentIsUseful) then
        AcValue := 1
      else if (ActivityUnit = NoDataUnit) then
        AcValue := 1
      else
        begin
          AcValue := GetResult(BranchID, DMDActivityLevelID, RegionID, ScenarioID, y) * scalefactor;
          if (ActivityUnit = ShareUnit) then
            begin
              if ((AcValue < -0.001) or (AcValue > 1.001)) then
                begin
                  ErrMess := _('Activity level share is %s%%. Must be in the range 0..100%%');
                  if gl.DontCheckShares then
                    AddDiagNosticMessage(BranchID, DMDActivityLevelID, RegionID, ScenarioID, y, cmtWarning, Format(ErrMess, [FloattoStr(AcValue * 100)]))
                  else
                    RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDActivityLevelID, 0, Format(ErrMess, [FloattoStr(AcValue * 100)]), '');
                end;
            end;
        end;
      if ParentIsEndUseIntensity and (not ParentIsUseful) then
        begin
          FuelShare := GetResult(BranchID, DMDFuelShareID, RegionID, ScenarioID, y) / 100;
          if ((FuelShare < -0.001) or (FuelShare > 1.001)) then
            begin
              ErrMess := _('Fuel share is %s%%. Must be in the range 0..100%%');
              if gl.DontCheckShares then
                AddDiagNosticMessage(BranchID, DMDFuelShareID, RegionID, ScenarioID, y, cmtWarning, Format(ErrMess, [FloattoStr(FuelShare * 100)]))
              else
                RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDFuelShareID, 0, Format(ErrMess, [FloattoStr(FuelShare * 100)]), '');
            end;
        end
      else
        begin
          FuelShare := 1;
        end;
      parentValue := 1;
      while (parentBranchID <> DemandBranchID) and (parentBranchID <> AreaBranchID) do
        begin
          if GetBranch(parentBranchID).UnitID <> NoDataUnit then
            parentValue := parentValue * GetResult(parentBranchID, DMDActivityLevelID, RegionID, ScenarioID, y) * DataScaleFactor(GetBranch(parentBranchID).ScaleID);
          parentBranchID := GetParentID(parentBranchID);
        end;
      result := AcValue * parentValue * FuelShare;
    end;
  if CalcMode then
    begin
      // #356 (1): Demand Cost is the SIMULATION way of costing a device. Where the optimization is
      // costing the same device - it writes capital, fixed O&M and variable O&M into Social Costs
      // itself, see CalcOptimizationNEMO's demand-device reads - counting this as well charges the
      // equipment twice. LEAP already treats the two as alternatives when it decides which variables
      // to offer (DM's technology arm gives an optimized device capital and O&M, a simulated one
      // Demand Cost, never both), but the calculation never checked, so an expression left behind by
      // a model that used to be simulated went on being charged while no longer being visible.
      //
      // The per-scenario test, not DM's structural DMDOptimized: since #356 (7) a branch with
      // Optimize Devices set to No really is simulated and must still carry its Demand Cost, even
      // though it is structurally optimizable and so has the variable hidden. CGH 2026-08-27
      // Not in a Current Accounts year: the optimization starts at the first scenario year and
      // costs nothing before it, so there the Demand Cost still applies, and every scenario gives
      // the same cost in those years, as it must. Bug 537. CGH 2026-11-03
      CostedByOptimizer := false;
      if not IsCurrentAccountsYear(ScenarioID, y) then
        case GetBranch(BranchID).BranchType of
          BTypeDemandTechnology:
            CostedByOptimizer := GetIsDemandBranchOptimized(GetParentID(BranchID), ScenarioID, RegionID);
          BTypeDemandCategory:
            CostedByOptimizer := GetIsDemandBranchOptimized(BranchID, ScenarioID, RegionID);
        end;
      if (BranchID <> DemandBranchID) and (BranchID <> TransformationBranchID) and OKtoSaveYearCosts(y) and (not CostedByOptimizer) then
        begin
          TheExpression := GetExpression(BranchID, DMDCostID, RegionID, ScenarioID, fromScenarioID, fromRegionID);
          if TheExpression <> '' then
            begin
              index := GetBranch(BranchID).Index;
              CostUnitID := BranchArray[Index].CostUnit;
              if CostUnitID <= 0 then
                RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDCostID, 0, _('Demand cost unit not specified.'), '', false, true);
              CostConvFactor := CalcData.SameClassConvUnits(CostUnitID, DollarsUnit) * DataScaleFactor(BranchArray[Index].CostScale);
              UnitCost := GetResult(BranchID, DMDCostID, RegionID, ScenarioID, y) * CostConvFactor;
              BranchType := GetBranch(BranchID).BranchType;
              if gl.ShowForEx then
                DomFrac := 1 - (GetResult(BranchID, DMDCostForExID, RegionID, ScenarioID, y) / 100)
              else
                DomFrac := 1;
              ForEXFrac := 1 - DomFrac;
              TotCost := UnitCost * result;
              case BranchArray[index].CostMethod of
                DMDCostMethodActivity:
                  begin
                    WriteResult(BranchID, RegionID, ScenarioID, y, SocialCostID, DMDCostActivityDimID, CostDomesticID, TotCost * DomFrac);
                    if gl.ShowForEx then
                      WriteResult(BranchID, RegionID, ScenarioID, y, SocialCostID, DMDCostActivityDimID, CostForeignID, TotCost * ForEXFrac);
                  end;
                DMDCostMethodCSE:
                  if not(BranchType in [BTypeDemandCategory, BTypeDemandRoot, BTypeDemandTechnology]) then
                    RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDCostID, 0, _('Cost of Saved Energy method cannot be used at this branch type.'), '', false, true);
                DMDCostMethodTotal:
                  begin
                    WriteResult(BranchID, RegionID, ScenarioID, y, SocialCostID, DMDCostTotalDimID, CostDomesticID, UnitCost * DomFrac);
                    if gl.ShowForEx then
                      WriteResult(BranchID, RegionID, ScenarioID, y, SocialCostID, DMDCostTotalDimID, CostForeignID, UnitCost * ForEXFrac);
                  end;
              end; // case
            end;
        end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Spreads an energy use or an emission over the cells of the region's map grid, by the method
//  chosen at the branch: evenly, evenly over the cells that have data, to the one cell of a point
//  source, or in proportion to one or more mapping grids interpolated over the years.
// -------------------------------------------------------------------------------------------------
function AllocateToMap(const VariableID, BranchID, RegionID, ScenarioID, YearID, FuelID, EffectID: Integer; TotValue: double): boolean;

var
  ParID, NumCells, AllocationMethod, AllocationBranchID, row, col, RegionIndex, MappingIndex1: Integer;
  GridVal, InterpFrac, AllocValue, Latitude, Longitude: double;
  TotAlloc, TotVal, XllCorner, YLLCorner: double;
  BranchType, ExtraVarID, PointRow, PointCol, MapPosition: Integer;
  MappingIndex2: Integer;
  EffectRec: TEffectRecord;

begin
  result := false;
  if gl.MapWinGISInstalledOK and gl.MapEmissions and OKYearForMap(YearID) then
    begin
      BranchType := GetBranch(BranchID).BranchType;
      if (VariableID = GeographicEnvironmentalLoadingsID) then
        begin
          ExtraVarID := EffectID;
          EffectRec := GetEffect(EffectID);
          if BranchType = BTypeNonEnergy then
            AllocationBranchID := BranchID
          else if BranchType = BTypeTRNPollution then
            AllocationBranchID := GetParentID(BranchID, 3)
            // this is the branch where the allocation is set - in this case the process
          else // if BranchType = BTypeDMDPollution then
            begin
              ParID := GetParentID(BranchID);
              if GetBranch(ParID).BranchType = BTypeDemandFuel then
                AllocationBranchID := GetParentID(BranchID, 2)
              else
                AllocationBranchID := ParID;
            end;
          // else
          // Assert(false, Format('Bad branch type (%d) in AllocateToMap (emissions)', [BranchType]));
        end
      else // if (VariableID = GeographicEnergyUseID) then
        begin
          ExtraVarID := FuelID;
          if BranchType in [BTypeDemandTechnology, BTypeProcess] then
            AllocationBranchID := BranchID
          else // if BranchType in [BTypeDemandFuel] then
            AllocationBranchID := GetParentID(BranchID);
          // else
          // Assert(false, Format('Bad branch type (%d) in AllocateToMap (energy)', [BranchType]));
        end;
      // else
      // Assert(false, Format('Bad variableID (%d) in AllocateToMap', [VariableID]));
      if (VariableID = GeographicEnergyUseID) or ((VariableID = GeographicEnvironmentalLoadingsID) and EffectRec.IsMapped) then
        begin
          TotVal := 0;
          RegionIndex := GetRegion(RegionID).Index;
          AllocationMethod := Trunc(GetResult(AllocationBranchID, GeographyID, RegionID, ScenarioID, YearID));
          if AllocationMethod = alemNoneID then
            begin
              // do nothing - dont add the to the map
            end
          else if AllocationMethod = alemEvenIfDVID then
            begin
              NumCells := OutputMapGrid[RegionIndex].NumberDVCells;
              AllocValue := TotValue / NumCells;
              TotAlloc := 0;
              for row := 0 to OutputMapGrid[RegionIndex].NumberRows - 1 do
                for col := 0 to OutputMapGrid[RegionIndex].NumberCols - 1 do
                  if OutputMapGrid[RegionIndex].IsDV[row, col] then
                    begin
                      TotAlloc := TotAlloc + (1 / NumCells);
                      TotVal := TotVal + AllocValue;
                      MapPosition := GetMapPosFromRowCol(OutputMapGrid[RegionIndex].NumberCols, row, col);
                      NewWriteResult(AllocationBranchID, RegionID, ScenarioID, YearID, VariableID, ExtraVarID, MapPosition, AllocValue);
                    end;
              Assert((TotAlloc > 0.999) and (TotAlloc < 1.001), 'Bad grid sums in AllocateToMap');
            end
          else if AllocationMethod = alemEvenID then
            begin
              NumCells := OutputMapGrid[RegionIndex].NumberCells;
              TotAlloc := 0;
              AllocValue := TotValue / NumCells;
              for row := 0 to OutputMapGrid[RegionIndex].NumberRows - 1 do
                for col := 0 to OutputMapGrid[RegionIndex].NumberCols - 1 do
                  begin
                    TotAlloc := TotAlloc + (1 / NumCells);
                    TotVal := TotVal + AllocValue;
                    MapPosition := GetMapPosFromRowCol(OutputMapGrid[RegionIndex].NumberCols, row, col);
                    NewWriteResult(AllocationBranchID, RegionID, ScenarioID, YearID, VariableID, ExtraVarID, MapPosition, AllocValue);
                  end;
              Assert((TotAlloc > 0.999) and (TotAlloc < 1.001), 'Bad grid sums in AllocateToMap');
            end
          else if AllocationMethod = alemPointSourceID then // a point source allocate to the square belonging to that point
            begin // Long = X = Col: Lat = Y = Row
              Latitude := gl.EmAllocationLat;
              Longitude := gl.EmAllocationLong;
              XllCorner := OutputMapGrid[RegionIndex].XllCorner - (gl.GlobalMapXSize / 2);
              YLLCorner := OutputMapGrid[RegionIndex].YLLCorner - (gl.GlobalMapYSize / 2);
              PointRow := (OutputMapGrid[RegionIndex].NumberRows - 1) - Trunc((Latitude - YLLCorner) / gl.GlobalMapYSize);
              PointCol := Trunc((Longitude - XllCorner) / gl.GlobalMapXSize);
              If (PointRow >= 0) and (PointRow < OutputMapGrid[RegionIndex].NumberRows) and (PointCol >= 0) and (PointCol < OutputMapGrid[RegionIndex].NumberCols) then
                begin
                  AllocValue := TotValue;
                  // TotVal := TotVal + AllocValue;
                  MapPosition := GetMapPosFromRowCol(OutputMapGrid[RegionIndex].NumberCols, PointRow, PointCol);
                  NewWriteResult(AllocationBranchID, RegionID, ScenarioID, YearID, VariableID, ExtraVarID, MapPosition, AllocValue);
                end;
            end
          else
            // AllocationMethod is the ID of the first grid to use
            begin
              MappingIndex1 := GetEmissionMappingFromID(AllocationMethod).Index;
              MappingIndex2 := -1;
              InterpFrac := 0;
              if (gl.EmAllocationID2 <> -1) then // has a 2nd grid
                begin
                  if (gl.EmAllocationID3 = -1) then // only 2 grids
                    begin
                      InterpFrac := (YearID - gl.BaseYear) / (gl.EndYear - gl.BaseYear);
                      MappingIndex2 := GetEmissionMappingFromID(gl.EmAllocationID2).Index;
                    end
                  else // 3 grids
                    begin
                      if (YearID < gl.FirstScenarioYear) then // only use first two
                        begin
                          InterpFrac := (YearID - gl.BaseYear) / ((gl.FirstScenarioYear - 1) - gl.BaseYear);
                          MappingIndex2 := GetEmissionMappingFromID(gl.EmAllocationID2).Index;
                        end
                      else // use 2nd and third
                        begin
                          InterpFrac := (YearID - gl.FirstScenarioYear) / (gl.EndYear - gl.FirstScenarioYear);
                          MappingIndex1 := GetEmissionMappingFromID(gl.EmAllocationID2).Index;
                          MappingIndex2 := GetEmissionMappingFromID(gl.EmAllocationID3).Index;
                        end
                    end;
                end;
              TotAlloc := 0;
              for row := 0 to OutputMapGrid[RegionIndex].NumberRows - 1 do
                for col := 0 to OutputMapGrid[RegionIndex].NumberCols - 1 do
                  begin
                    if MappingIndex2 = -1 then // just one grid for all values
                      GridVal := InputMapGrid[RegionIndex, MappingIndex1].Values[row, col]
                    else
                      begin
                        Assert(MappingIndex2 >= 0, 'Bad 2nd mapping index in AllocateToMap');
                        Assert((InterpFrac >= 0) and (InterpFrac <= 1), Format('Bad Interp Fraction in AllocateToMap (%s)', [FloattoStrF(InterpFrac, ffNumber, 15, 4)]));
                        GridVal := (InputMapGrid[RegionIndex, MappingIndex1].Values[row, col] * (1 - InterpFrac)) + (InputMapGrid[RegionIndex, MappingIndex2].Values[row, col] * InterpFrac);
                      end;
                    TotAlloc := TotAlloc + GridVal;
                    AllocValue := TotValue * GridVal;
                    TotVal := TotVal + AllocValue;
                    MapPosition := GetMapPosFromRowCol(OutputMapGrid[RegionIndex].NumberCols, row, col);
                    NewWriteResult(AllocationBranchID, RegionID, ScenarioID, YearID, VariableID, ExtraVarID, MapPosition, AllocValue);
                  end;
              Assert((TotAlloc > 0.999) and (TotAlloc < 1.001), 'Bad grid sums in AllocateToMap');
            end;
          // if abs(TotValue - TotVal) > 0.00001 then
          // MySendDebug(Format('In:%s  Out:%s Diff:%s', [FloattoStrF(TotValue, FFFixed, 15, 1), FloattoStrF(TotVal, FFFixed, 15, 1), FloattoStrF(TotValue - TotVal, FFFixed, 15, 5)]));
        end
      else
        result := true;
    end;
end;

/// ////////////////////////////////////////////////////////////////////////

// -------------------------------------------------------------------------------------------------
//  Calculates the energy use of one demand technology by its method: activity times energy
//  intensity, total energy, stock times intensity, or (for transport) stock times mileage times
//  fuel economy. While calculating it saves final and useful energy, co-products, stocks, sales and
//  retirements, load shapes, map values, emissions with their global warming potentials, and
//  externality costs. For a branch that is not a technology it returns the sum of the branches
//  below.
// -------------------------------------------------------------------------------------------------
function CalcEnergyValue(BranchID, RegionID, ScenarioID, y: Integer; const CalcMode: boolean): double;

var
  AcValue, EnergyValue, ConvFactor, scalefactor, StockScaleFactor, SalesScaleFactor, RetireScaleFactor, MileageValue, MargMileageValue, SalesValue, RetireValue, StockValue, CoProd, Eff, DeviceShare, FuelEconomyValue, MargFuelEconomyValue, MargEnergyResult, DSum, EmisionFactor,
    ExtraScrappageSales, TotCost, DomFrac, ForEXFrac, UsefulResult, EmisNumConvfactor, EmissionResult, EmisDenomConvfactor, AvgFuelEconomyAllFuels, MargFuelEconomyAllFuels, AvgMileageAllFuels, MargMileageAllFuels, UnitCost, CostConvFactor, Scrappage: double;

  LoadShapeMethod, TheEffectID, fuelindex, FuelID, EffectUnitID, DefaultEffectUnit, BranchType, BranchIndex, EffBranchIndex, CostUnitID, ParentIndex, i, TheIndex, ReportVariableID, DenomUnitID, EffBranchID, ParentID, UnitID, NumScale, StockScaleID, SalesScaleID, RetireScaleID, DMDMethod,
    f, FuelBranchIndex, FuelBranchID, FuelBranchCount: Integer;
  IsEndUseIntensity, ParentIsUseful, FinalBY: boolean;
  DenomUnitRecord, UnitRecord: TUnitRecord;
  FuelRec: TFuelRecord;
  RegionRecord: TRegionRecord;
  ts: Integer;
  SliceGJ, SliceMWhr, SliceHrs, SlicekW, CF2: double;

begin
  result := 0;
  if not FastIsBranchVisible(BranchID, RegionID) then
    exit;
  RegionRecord := GetRegion(RegionID);
  BranchIndex := GetBranch(BranchID).Index;
  BranchType := BranchArray[BranchIndex].BranchType;
  ParentID := GetParentID(BranchID);
  ParentIndex := GetBranch(ParentID).Index;
  DMDMethod := BranchArray[BranchIndex].DMDMethod;
  if BranchType <> BTypeDemandTechnology then
    begin // do recursive calc to sum up branches below
      Assert(not CalcMode, 'Doing recursive calc in calcmode in CalcEnergyValue');
      for i := 0 to High(BranchArray[BranchIndex].ChildID) do
        result := result + CalcEnergyValue(BranchArray[BranchIndex].ChildID[i], RegionID, ScenarioID, y, false)
    end
  else
    begin
      MileageValue := 0;
      ConvFactor := 0;
      case DMDMethod of
        dmActivity, dmActivitySliced, dmActivityPowerSliced, dmTotal, dmTotalSliced, dmTotalPowerSliced: //
          begin
            FuelID := BranchArray[BranchIndex].FuelID;
            FuelRec := GetFuel(FuelID);
            case DMDMethod of
              dmTotal:
                ReportVariableID := DMDTotalEnergyID;
              dmActivity:
                ReportVariableID := DMDEnergyIntensityID;
              dmActivitySliced:
                ReportVariableID := DMDEnergyIntensityTimeSlicedID;
              dmActivityPowerSliced:
                ReportVariableID := DMDPowerIntensityTimeSlicedID;
              dmTotalSliced:
                ReportVariableID := DMDTotalEnergyTimeSlicedID;
              dmTotalPowerSliced:
                ReportVariableID := DMDTotalPowerTimeSlicedID;
            end;
            if (FuelRec.ID < 0) then
              RaiseLPError(BranchID, RegionID, ScenarioID, y, ReportVariableID, 0, Format(_('Invalid fuel specified for device (%d).'), [FuelRec.ID]), '', false, true);
            if DMDMethod in [dmActivitySliced, dmActivityPowerSliced, dmTotalSliced, dmTotalPowerSliced] then
              begin
                if not BranchArray[BranchIndex].AlreadyWarnTimeSlice then
                  begin
                    LoadShapeMethod := GetLoadShapeMethodFromFuelID(FuelRec.ID, ScenarioID);
                    if LoadShapeMethod <> YearlyShapeFromDemand then
                      AddDiagNosticMessage(BranchID, ReportVariableID, RegionID, ScenarioID, y, cmtWarning, _('Time-sliced demands specified but load shape set system-wide. Device shapes will be ignored in favor of system-wide shape, and time-sliced demand and resource results may be incorrect.'));
                    BranchArray[BranchIndex].AlreadyWarnTimeSlice := true;
                  end;
                NumScale := BranchArray[BranchIndex].DeviceNumScale;
                scalefactor := DataScaleFactor(NumScale);
                if (DMDMethod in [dmActivityPowerSliced, dmTotalPowerSliced]) then
                  begin
                    UnitID := BranchArray[BranchIndex].PowerUnitID;
                    UnitRecord := GetUnit(UnitID);
                    if not(UnitRecord.UClassID = ucPower) then
                      RaiseLPError(ParentID, RegionID, CurrentAccountsID, gl.BaseYear, ReportVariableID, 0, Format(_('Device power unit "%s" is not power unit.'), [UnitRecord.Name]), '', false, true);
                    ConvFactor := CalcData.SameClassConvUnits(UnitID, MegawattsUnit);
                  end
                else
                  begin
                    UnitID := BranchArray[BranchIndex].EnergyUnitID;
                    if UnitID <= 0 then
                      RaiseLPError(BranchID, RegionID, ScenarioID, y, ReportVariableID, 0, _('Invalid device energy unit.'), '', false, true);
                    UnitRecord := GetUnit(UnitID);
                    if not(UnitRecord.UClassID in [ucEnergy, ucMass, ucVolume]) then
                      RaiseLPError(ParentID, RegionID, CurrentAccountsID, gl.BaseYear, ReportVariableID, 0, Format(_('Invalid device energy intensity unit: "%s".'), [UnitRecord.Name]), _('Mass, volume or energy unit expected.'), false, true);
                    if (FuelRec.StateID = EnergyState) and (UnitRecord.UClassID <> ucEnergy) then
                      RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, ReportVariableID, 0, Format(_('Invalid device energy intensity unit: "%s".'), [UnitRecord.Name]), _('Energy unit expected.'), false, true);
                    CalcData.ConvertUnits(UnitID, GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.NumUnitID, FuelRec.UnitID, 0, true, ConvFactor, FuelID, BranchID, ReportVariableID, RegionID, ScenarioID, y);
                  end;
                if (DMDMethod in [dmTotalSliced, dmTotalPowerSliced]) then
                  AcValue := 1
                else
                  AcValue := GetResult(BranchID, DMDTotalActivityID, RegionID, ScenarioID, y);
                EnergyValue := 0;
                fuelindex := FuelRec.UsedIndex;
                Assert(fuelindex >= 0, Format('Bad Fuel UsedIndex for ID:%d in CalcEnergyValue', [FuelRec.ID]));
                // Not a discarded experiment: added already commented out in 2024.5.0.9 (1e299bc),
                // beside the real hoists in that commit. It would save a store lookup per slice, not
                // the repeated CalcVar passes, and is not a straight swap -- the body below still
                // needs gl.CurrentTimeSliceID set for its other reads. CGH 2026-08-19
                // TSVals := GetAllTSResultX(BranchID, ReportVariableID, RegionID, ScenarioID, y);
                CF2 := scalefactor * ConvFactor * AcValue;
                for ts := 0 to High(TimeSliceArray) do
                  begin
                    gl.CurrentTimeSliceID := TimeSliceArray[ts].ID;
                    SliceHrs := TimeSliceArray[ts].Hours;
                    if (DMDMethod in [dmActivityPowerSliced, dmTotalPowerSliced]) then
                      begin
                        SliceMWhr := GetResult(BranchID, ReportVariableID, RegionID, ScenarioID, y) * CF2 * SliceHrs;
                        SliceGJ := SliceMWhr * CalcData.SameClassConvUnits(MegawattHoursUnit, GigajoulesUnit);
                      end
                    else
                      SliceGJ := GetResult(BranchID, ReportVariableID, RegionID, ScenarioID, y) * CF2;
                    if CalcMode then
                      begin
                        if SliceHrs > 0 then
                          begin
                            EndogLoadShapeArray[RegionRecord.UsedIndex, fuelindex, y - gl.BaseYear, ts] := EndogLoadShapeArray[RegionRecord.UsedIndex, fuelindex, y - gl.BaseYear, ts] + SliceGJ;
                            SlicekW := (SliceGJ / GJperkWhr) / SliceHrs;
                            WriteResult(BranchID, RegionID, ScenarioID, y, DMDLoadShapePowerID, FuelID, TimeSliceArray[ts].ID, SlicekW);
                            WriteResult(BranchID, RegionID, ScenarioID, y, DMDLoadShapeEnergyID, FuelID, TimeSliceArray[ts].ID, SliceGJ);
                          end
                        else
                          RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDLoadShapeID, 0, _('Invalid time slices: Time slice hours cannot be zero.'), '', true, true, false, spScnTimeSlices);
                      end;
                    EnergyValue := EnergyValue + SliceGJ;
                  end;
                result := EnergyValue;
              end
            else
              begin
                IsEndUseIntensity := BranchArray[ParentIndex].LEndUseIntensity;
                ParentIsUseful := BranchArray[ParentIndex].LUsefulMethod;
                FinalBY := BranchArray[ParentIndex].LFinalBaseYear;
                if IsEndUseIntensity and ParentIsUseful then
                  begin
                    UnitID := GigajoulesUnit;
                    NumScale := BranchArray[ParentIndex].DeviceNumScale;
                  end
                else if IsEndUseIntensity and (not ParentIsUseful) then
                  begin
                    UnitID := BranchArray[ParentIndex].EnergyUnitID;
                    NumScale := BranchArray[ParentIndex].DeviceNumScale;
                  end
                else
                  begin
                    UnitID := BranchArray[BranchIndex].EnergyUnitID;
                    NumScale := BranchArray[BranchIndex].DeviceNumScale;
                  end;
                if UnitID <= 0 then
                  RaiseLPError(BranchID, RegionID, ScenarioID, y, ReportVariableID, 0, _('Invalid energy unit in device energy intensity.'), '', false, true);
                UnitRecord := GetUnit(UnitID);
                if not(UnitRecord.UClassID in [ucEnergy, ucMass, ucVolume]) then
                  RaiseLPError(ParentID, RegionID, CurrentAccountsID, gl.BaseYear, ReportVariableID, 0, Format(_('Invalid energy intensity unit: "%s".'), [UnitRecord.Name]), _('Mass, volume, or energy unit expected.'), false, true);
                if (FuelRec.StateID = EnergyState) and (UnitRecord.UClassID <> ucEnergy) then
                  RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, ReportVariableID, 0, Format(_('Invalid energy intensity units: "%s".'), [UnitRecord.Name]), Format(_('A branch using fuel "%s" must have energy intensities specified in an energy unit.'), [FuelRec.Name]),
                    false, true);
                CalcData.ConvertUnits(UnitID, GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.NumUnitID, FuelRec.UnitID, 0, true, ConvFactor, FuelID, BranchID, ReportVariableID, RegionID, ScenarioID, y);
                if (not IsEndUseIntensity) and (not ParentIsUseful) then
                  scalefactor := DataScaleFactor(NumScale)
                else
                  scalefactor := 1;
                EnergyValue := GetResult(BranchID, ReportVariableID, RegionID, ScenarioID, y);
                if (DMDMethod = dmTotal) then
                  AcValue := 1
                else
                  AcValue := GetResult(BranchID, DMDTotalActivityID, RegionID, ScenarioID, y);
                result := AcValue * EnergyValue * ConvFactor * scalefactor;
                // if CalcMode then

                if IsEndUseIntensity and BranchArray[ParentIndex].LUsefulMethod then
                  begin
                    Eff := GetResult(BranchID, DMDEfficiencyID, RegionID, ScenarioID, y) / 100;
                    if (Eff < -smallnumber) then
                      RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEfficiencyID, 0, _('Efficiency is less than zero.'), '');
                    if (Eff > (gl.MaxEff + tinynum)) and (gl.DisallowEffOverMax) then
                      RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEfficiencyID, 0, Format(_('Efficiency is greater than %s%%'), [FloattoStr(100 * gl.MaxEff)]), _('Go to Settings: Calculations to allow this.'), true, true, false, spScnBasicParams, 3);
                    UsefulResult := result * Eff;
                    if CalcMode and (not gl.SystemWideUseful) then
                      WriteResult(BranchID, RegionID, ScenarioID, y, DMDUsefulEnergyDemandID, FuelID, -1, UsefulResult);
                    if BranchArray[BranchIndex].CoProductFuelID >= 0 then
                      begin
                        CoProd := (GetResult(BranchID, DMDCoProductEfficiencyID, RegionID, ScenarioID, y) / 100);
                        if (CoProd < -smallnumber) then
                          RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDCoProductEfficiencyID, 0, _('Co-product efficiency is less than zero.'), '');
                        if (CoProd + Eff > (gl.MaxEff + tinynum)) and (gl.DisallowEffOverMax) then
                          RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDCoProductEfficiencyID, 0, Format(_('Sum of efficiency + co-product efficiency is %s%%. It must be less than or equal to %s%%'), [FloattoStr(100 * (CoProd + Eff)), FloattoStr(100 * gl.MaxEff)]),
                            _('Go to Settings: Calculations to allow this.'), true, true, false, spScnBasicParams, 3);
                        CoProd := result * CoProd;
                        if CalcMode then
                          WriteResult(BranchID, RegionID, ScenarioID, y, DMDCoProductionID, BranchArray[BranchIndex].CoProductFuelID, -1, CoProd);
                        if BranchArray[BranchIndex].CoProductFuelID = BranchArray[BranchIndex].FuelID then
                          result := result - CoProd
                        else
                          begin
                            if CalcMode then
                              begin
                                WriteResult(BranchID, RegionID, ScenarioID, y, DMDFinalEnergyDemandID, BranchArray[BranchIndex].CoProductFuelID, -1, -CoProd);
                                WriteResult(BranchID, RegionID, ScenarioID, y, GrossEnergyConsumptionID, BranchArray[BranchIndex].CoProductFuelID, -1, -CoProd);
                                AllocateToMap(GeographicEnergyUseID, BranchID, RegionID, ScenarioID, y, BranchArray[BranchIndex].CoProductFuelID, -1, -CoProd);
                              end;
                            fuelindex := GetFuel(BranchArray[BranchIndex].CoProductFuelID).UsedIndex;
                            TotalDemandGJ[fuelindex, RegionRecord.UsedIndex, y - gl.BaseYear] := TotalDemandGJ[fuelindex, RegionRecord.UsedIndex, y - gl.BaseYear] - CoProd;
                            AnyDMDResults := true;
                          end;
                      end;
                  end;
              end;
            fuelindex := GetFuel(FuelID).UsedIndex;
            if CalcMode then
              begin
                WriteResult(BranchID, RegionID, ScenarioID, y, DMDFinalEnergyDemandID, FuelID, -1, result);
                if gl.SystemWideUseful then
                  begin
                    Eff := GetResult(BranchID, DMDEfficiencyID, RegionID, ScenarioID, y) / 100;
                    if (Eff < -smallnumber) then
                      RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEfficiencyID, 0, _('Efficiency is less than zero.'), '');
                    if (Eff > (gl.MaxEff + tinynum)) and gl.DisallowEffOverMax then
                      RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEfficiencyID, 0, Format(_('Efficiency is greater than %s%%'), [FloattoStr(100 * gl.MaxEff)]), _('Go to Settings: Calculations to allow this.'), true, true, false, spScnBasicParams, 3);
                    UsefulResult := result * Eff;
                    WriteResult(BranchID, RegionID, ScenarioID, y, DMDUsefulEnergyDemandID, FuelID, -1, UsefulResult);
                  end;
                WriteResult(BranchID, RegionID, ScenarioID, y, GrossEnergyConsumptionID, FuelID, -1, result);
                AllocateToMap(GeographicEnergyUseID, BranchID, RegionID, ScenarioID, y, FuelID, -1, result);
                EmissionResult := 0;
                TotalDemandGJ[fuelindex, RegionRecord.UsedIndex, y - gl.BaseYear] := TotalDemandGJ[fuelindex, RegionRecord.UsedIndex, y - gl.BaseYear] + result;
                // #356: read the load shape from the branch that actually offers it. The parent holds
                // it only under the USEFUL energy method, where the technology has no shape of its own.
                // Under plain end use intensity the shape belongs to the technology (or, with stock
                // turnover, to the fuel branch below it) - see the two arms in DM.GetValidVariablesForBranch,
                // where the technology's own arm is enabled precisely when the parent is NOT useful.
                // Passing LEndUseIntensity alone sent that case to the parent, which has nothing stored,
                // so it fell back to the variable's ShapeFlat default and the device's energy was spread
                // evenly over the year. Silent, because a flat shape still sums to 100%. CGH 2026-08-22
                AddtoEndogLoadShape(BranchID, RegionID, ScenarioID, y, FuelID, result, IsEndUseIntensity and ParentIsUseful);
                AnyDMDResults := true;
                if gl.ShowEnvironment then
                  begin
                    TheIndex := GetBranch(BranchID).Index;
                    for i := 0 to High(BranchArray[TheIndex].ChildID) do
                      begin
                        EffBranchID := BranchArray[TheIndex].ChildID[i];
                        EffBranchIndex := GetBranch(EffBranchID).Index;
                        TheEffectID := BranchArray[EffBranchIndex].EffectID;
                        if (TheEffectID <> 0) then
                          begin
                            EffectUnitID := BranchArray[EffBranchIndex].EffectNumUnitID;
                            if EffectUnitID <= 0 then
                              RaiseLPError(EffBranchID, RegionID, ScenarioID, y, AvgPollutionID, 0, _('Invalid numerator unit for emissions factor.'), '', true, true, false);
                            UnitRecord := GetUnit(EffectUnitID);
                            DefaultEffectUnit := GetUnitClass(UnitRecord.UClassID).DefaultUnitID;
                            EmisNumConvfactor := CalcData.SameClassConvUnits(EffectUnitID, DefaultEffectUnit);
                            EmisionFactor := GetResult(EffBranchID, AvgPollutionID, RegionID, ScenarioID, y);
                            if IsNan(EmisionFactor) or IsInfinite(EmisionFactor) then
                              RaiseLPError(EffBranchID, RegionID, ScenarioID, y, AvgPollutionID, 0, _('Emission factor is not a number.'), '', false, true);

                            DenomUnitID := BranchArray[EffBranchIndex].EffectDenomUnitID;
                            EmissionResult := 0;
                            if BranchArray[EffBranchIndex].EffectPerUnitType = perConsumed then
                              begin
                                if DenomUnitID <= 0 then
                                  RaiseLPError(EffBranchID, RegionID, ScenarioID, y, AvgPollutionID, 0, _('Invalid denominator unit for emissions factor.'), '', false, false, true);
                                DenomUnitRecord := GetUnit(DenomUnitID);
                                if not(DenomUnitRecord.UClassID in [ucEnergy, ucMass, ucVolume]) then
                                  RaiseLPError(EffBranchID, RegionID, ScenarioID, y, AvgPollutionID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), _('Energy, mass, or volume unit expected.'), false, false, true);
                                if (FuelRec.StateID = EnergyState) and (DenomUnitRecord.UClassID <> ucEnergy) then
                                  RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEnergyIntensityID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), _('Energy unit expected.'), false, false, true);
                                CalcData.ConvertUnits(DenomUnitID, GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.NumUnitID, FuelRec.UnitID, 0, true, EmisDenomConvfactor, FuelID, EffBranchID, AvgPollutionID, RegionID, ScenarioID, y);
                                if EmisDenomConvfactor = 0 then
                                  EmisDenomConvfactor := 1;
                                EmisionFactor := EmisNumConvfactor * EmisionFactor / EmisDenomConvfactor;
                                EmissionResult := result * EmisionFactor;
                              end
                            else if BranchArray[EffBranchIndex].EffectPerUnitType = perTotal then
                              EmissionResult := EmisNumConvfactor * EmisionFactor
                            else
                              RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDEnergyIntensityID, 0, _('Invalid type of emission factor.'), '', false, true);
                            if IsNan(EmissionResult) or IsInfinite(EmissionResult) then
                              RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDEnergyIntensityID, 0, _('Emission result is not a number.'), '', false, true);
                            DemandEmissions[fuelindex, GetEffect(TheEffectID).UsedIndex, RegionRecord.UsedIndex, y - gl.BaseYear] := DemandEmissions[fuelindex, GetEffect(TheEffectID).UsedIndex, RegionRecord.UsedIndex, y - gl.BaseYear] + EmissionResult;
                            AllocateToMap(GeographicEnvironmentalLoadingsID, EffBranchID, RegionID, ScenarioID, y, -1, TheEffectID, EmissionResult);
                            WriteResult(EffBranchID, RegionID, ScenarioID, y, EnvEmissionID, FuelID, TheEffectID, EmissionResult, ESecCAPs);
                            if GWPArray[1, TheEffectID] <> 0 then
                              WriteResult(EffBranchID, RegionID, ScenarioID, y, EnvGWP100CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[1, TheEffectID], ESecGWP100);
                            if GWPArray[0, TheEffectID] <> 0 then
                              WriteResult(EffBranchID, RegionID, ScenarioID, y, EnvGWP20CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[0, TheEffectID], ESecGWP20);
                            if GWPArray[2, TheEffectID] <> 0 then
                              WriteResult(EffBranchID, RegionID, ScenarioID, y, EnvGWP500CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[2, TheEffectID], ESecGWP500);
                            if gl.ExternalityCosts and OKtoSaveYearCosts(y) and NonZeroExternality(RegionRecord.ID, TheEffectID) then
                              WriteResult(EffBranchID, RegionID, ScenarioID, y, SocialCostID, EnvEffectCostDimID, CostDomesticID, GetExternalityCost(RegionRecord.ID, ScenarioID, TheEffectID, y) * EmissionResult);
                          end;
                      end;
                  end;
              end;
          end;
        dmStock: // stock * intensity
          begin
            if (not gl.TopDownSalesData) or (GetParentID(BranchID) = DemandBranchID) then
              begin
                StockScaleID := StaticGetExpressionI(BranchID, dActivityDataStockScaleID);
                StockScaleFactor := DataScaleFactor(StockScaleID);
                SalesScaleID := StaticGetExpressionI(BranchID, dActivityDataSalesScaleID);
                SalesScaleFactor := DataScaleFactor(SalesScaleID);
                RetireScaleID := StaticGetExpressionI(BranchID, dActivityDataRetireScaleID);
                RetireScaleFactor := DataScaleFactor(RetireScaleID);
              end
            else
              begin
                StockScaleFactor := 1;
                SalesScaleFactor := 1;
                RetireScaleFactor := 1;
              end;
            StockValue := GetResult(BranchID, DMDStockCalcID, RegionID, ScenarioID, y) * StockScaleFactor;
            CalcStock(BranchID, RegionID, ScenarioID, y, ExtraScrappageSales, Scrappage);
            SalesValue := (GetResult(BranchID, DMDSalesID, RegionID, ScenarioID, y) + ExtraScrappageSales) * SalesScaleFactor;
            RetireValue := GetResult(BranchID, DMDRetirementsID, RegionID, ScenarioID, y) * RetireScaleFactor;
            if gl.CalculatingLEAP then
              begin
                WriteResult(BranchID, RegionID, ScenarioID, y, DMDSalesResultID, -1, -1, SalesValue);
                WriteResult(BranchID, RegionID, ScenarioID, y, DMDRetirementsResultID, -1, -1, RetireValue);
                WriteResult(BranchID, RegionID, ScenarioID, y, DMDScrappageResultID, -1, -1, Scrappage);
                TheIndex := GetBranch(BranchID).Index;
                if BranchArray[TheIndex].CostMethod = DMDCostMethodDevice then
                  begin
                    if gl.ShowForEx then
                      DomFrac := 1 - (GetResult(BranchID, DMDCostForExID, RegionID, ScenarioID, y) / 100)
                    else
                      DomFrac := 1;
                    ForEXFrac := 1 - DomFrac;
                    CostUnitID := BranchArray[TheIndex].CostUnit;
                    if CostUnitID <= 0 then
                      RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDCostID, 0, _('Demand cost unit not specified.'), '', false, true);
                    CostConvFactor := CalcData.SameClassConvUnits(CostUnitID, DollarsUnit) * DataScaleFactor(BranchArray[TheIndex].CostScale);
                    UnitCost := GetResult(BranchID, DMDCostID, RegionID, ScenarioID, y) * CostConvFactor;
                    if OKtoSaveYearCosts(y) then
                      begin
                        WriteResult(BranchID, RegionID, ScenarioID, y, SocialCostID, DMDCostStockDimID, CostDomesticID, UnitCost * SalesValue * DomFrac);
                        if gl.ShowForEx then
                          WriteResult(BranchID, RegionID, ScenarioID, y, SocialCostID, DMDCostStockDimID, CostForeignID, UnitCost * SalesValue * ForEXFrac);
                      end;
                  end;
              end;

            FuelBranchCount := Length(BranchArray[BranchIndex].ChildID);
            DSum := 0;
            for f := 0 to FuelBranchCount - 1 do
              begin
                FuelBranchID := BranchArray[BranchIndex].ChildID[f];
                FuelBranchIndex := GetBranch(FuelBranchID).Index;
                FuelID := BranchArray[FuelBranchIndex].FuelID;
                FuelRec := GetFuel(FuelID);
                if (FuelRec.ID < 0) then
                  RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEnergyIntensityID, 0, _('Invalid fuel specified for device.'), '', false, true);
                if gl.WriteResultsEvery <> 1 then
                  RaiseLPError(FuelBranchID, RegionID, ScenarioID, y, DMDEnergyIntensityID, 0, _('Stock turnover modeling requires results to be reported every year.'), _('Go to the Settings: Years screen and set "Results Every" to 1.'), false, false, false, spScnBasicParams, 1);
                NumScale := BranchArray[FuelBranchIndex].DeviceNumScale;
                UnitID := BranchArray[FuelBranchIndex].EnergyUnitID;
                scalefactor := DataScaleFactor(NumScale);
                if UnitID <= 0 then
                  RaiseLPError(FuelBranchID, RegionID, ScenarioID, y, DMDEnergyIntensityID, 0, _('Invalid energy unit in device energy intensity.'), '', false, true);
                UnitRecord := GetUnit(UnitID);

                if not(UnitRecord.UClassID in [ucEnergy, ucMass, ucVolume]) then
                  RaiseLPError(FuelBranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDEnergyIntensityID, 0, Format(_('Invalid unit "%s" for energy intensity.'), [UnitRecord.Name]), _('Mass, volume, or energy unit expected.'), false, true);

                if (FuelRec.StateID = EnergyState) and (UnitRecord.UClassID <> ucEnergy) then
                  RaiseLPError(FuelBranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDEnergyIntensityID, 0, Format(_('Invalid unit "%s" for energy intensity data.'), [UnitRecord.Name]), _('Energy intensity must be specified in an energy unit.'), false, true);
                CalcData.ConvertUnits(UnitID, GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.NumUnitID, FuelRec.UnitID, 0, true, ConvFactor, FuelID, FuelBranchID, DMDEnergyIntensityID, RegionID);
                EnergyValue := GetResult(FuelBranchID, DMDEnergyIntensityID, RegionID, ScenarioID, y);
                DeviceShare := GetResult(FuelBranchID, DMDVehicleFuelShareID, RegionID, ScenarioID, y) / 100;
                DSum := DSum + DeviceShare;
                EnergyValue := EnergyValue * ConvFactor * scalefactor * DeviceShare;
                result := StockValue * EnergyValue;
                if CalcMode then
                  begin
                    fuelindex := GetFuel(FuelID).UsedIndex;
                    WriteResult(BranchID, RegionID, ScenarioID, y, DMDFinalEnergyDemandID, FuelID, -1, result);
                    if gl.SystemWideUseful then
                      begin
                        Eff := GetResult(BranchID, DMDEfficiencyID, RegionID, ScenarioID, y) / 100;
                        if (Eff < -smallnumber) then
                          RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEfficiencyID, 0, _('Efficiency is less than zero.'), '');
                        if (Eff > (gl.MaxEff + tinynum)) and gl.DisallowEffOverMax then
                          RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEfficiencyID, 0, Format(_('Efficiency (%s%%) is greater than maximum of %s%%'), [FloattoStr(100 * Eff), FloattoStr(100 * gl.MaxEff)]), _('Go to Settings: Calculations to allow this.'), true, true, false,
                            spScnBasicParams, 3);
                        WriteResult(BranchID, RegionID, ScenarioID, y, DMDUsefulEnergyDemandID, FuelID, -1, UsefulResult);
                      end;

                    WriteResult(BranchID, RegionID, ScenarioID, y, GrossEnergyConsumptionID, FuelID, -1, result);
                    AllocateToMap(GeographicEnergyUseID, BranchID, RegionID, ScenarioID, y, FuelID, -1, result);
                    TotalDemandGJ[fuelindex, RegionRecord.UsedIndex, y - gl.BaseYear] := TotalDemandGJ[fuelindex, RegionRecord.UsedIndex, y - gl.BaseYear] + result;
                    AnyDMDResults := true;
                    AddtoEndogLoadShape(FuelBranchID, RegionID, ScenarioID, y, FuelID, result);
                    if gl.ShowEnvironment then
                      begin
                        TheIndex := GetBranch(FuelBranchID).Index;
                        for i := 0 to High(BranchArray[TheIndex].ChildID) do
                          begin
                            EffBranchID := BranchArray[TheIndex].ChildID[i];
                            EffBranchIndex := GetBranch(EffBranchID).Index;
                            TheEffectID := BranchArray[EffBranchIndex].EffectID;
                            if (TheEffectID <> 0) then
                              begin
                                EffectUnitID := BranchArray[EffBranchIndex].EffectNumUnitID;
                                if EffectUnitID <= 0 then
                                  RaiseLPError(EffBranchID, RegionID, ScenarioID, y, MargPollutionID, 0, _('Invalid numerator unit for emissions factor.'), '', false, false, true);
                                UnitRecord := GetUnit(EffectUnitID);
                                DefaultEffectUnit := GetUnitClass(UnitRecord.UClassID).DefaultUnitID;
                                EmisNumConvfactor := CalcData.SameClassConvUnits(EffectUnitID, DefaultEffectUnit);
                                EmisionFactor := GetResult(EffBranchID, AvgPollutionID, RegionID, ScenarioID, y);
                                // Calc var gets this by doing stock turnover on MargPollutionID
                                if IsNan(EmisionFactor) or IsInfinite(EmisionFactor) then
                                  RaiseLPError(EffBranchID, RegionID, ScenarioID, y, MargPollutionID, 0, _('Emission factor is not a number.'), '', false, true);
                                DenomUnitID := BranchArray[EffBranchIndex].EffectDenomUnitID;
                                if BranchArray[EffBranchIndex].EffectPerUnitType = perConsumed then
                                  begin
                                    if DenomUnitID <= 0 then
                                      RaiseLPError(EffBranchID, RegionID, ScenarioID, y, MargPollutionID, 0, _('Invalid denominator unit for emissions factor.'), '', false, false, true);
                                    DenomUnitRecord := GetUnit(DenomUnitID);

                                    if not(DenomUnitRecord.UClassID in [ucEnergy, ucMass, ucVolume]) then
                                      RaiseLPError(EffBranchID, RegionID, ScenarioID, y, MargPollutionID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), _('Expected mass, volume or energy unit.'), false, false, true);
                                    if (FuelRec.StateID = EnergyState) and (DenomUnitRecord.UClassID <> ucEnergy) then
                                      RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEnergyIntensityID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), _('Expected an energy unit.'), false, false, true);
                                    CalcData.ConvertUnits(DenomUnitID, GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.NumUnitID, FuelRec.UnitID, 0, true, EmisDenomConvfactor, FuelID, BranchID, DMDEnergyIntensityID, RegionID, ScenarioID, y);
                                    if EmisDenomConvfactor = 0 then
                                      EmisDenomConvfactor := 1;
                                    EmisionFactor := EmisNumConvfactor * EmisionFactor / EmisDenomConvfactor;
                                  end
                                else if BranchArray[EffBranchIndex].EffectPerUnitType = perTotal then
                                  EmisionFactor := EmisNumConvfactor * EmisionFactor
                                else
                                  RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDEnergyIntensityID, 0, _('Invalid emission factor type.'), '', false, false, true);
                                EmissionResult := result * EmisionFactor;
                                if IsNan(EmissionResult) or IsInfinite(EmissionResult) then
                                  RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEnergyIntensityID, 0, _('Emission result is not a number.'), '', true, true, false);
                                DemandEmissions[fuelindex, GetEffect(TheEffectID).UsedIndex, RegionRecord.UsedIndex, y - gl.BaseYear] := DemandEmissions[fuelindex, GetEffect(TheEffectID).UsedIndex, RegionRecord.UsedIndex, y - gl.BaseYear] + EmissionResult;
                                AllocateToMap(GeographicEnvironmentalLoadingsID, EffBranchID, RegionID, ScenarioID, y, -1, TheEffectID, EmissionResult);
                                WriteResult(EffBranchID, RegionID, ScenarioID, y, EnvEmissionID, FuelID, TheEffectID, EmissionResult, ESecCAPs);
                                if GWPArray[1, TheEffectID] <> 0 then
                                  WriteResult(EffBranchID, RegionID, ScenarioID, y, EnvGWP100CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[1, TheEffectID], ESecGWP100);
                                if GWPArray[0, TheEffectID] <> 0 then
                                  WriteResult(EffBranchID, RegionID, ScenarioID, y, EnvGWP20CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[0, TheEffectID], ESecGWP20);
                                if GWPArray[2, TheEffectID] <> 0 then
                                  WriteResult(EffBranchID, RegionID, ScenarioID, y, EnvGWP500CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[2, TheEffectID], ESecGWP500);
                                if gl.ExternalityCosts and OKtoSaveYearCosts(y) and NonZeroExternality(RegionRecord.ID, TheEffectID) then
                                  WriteResult(EffBranchID, RegionID, ScenarioID, y, SocialCostID, EnvEffectCostDimID, CostDomesticID, GetExternalityCost(RegionRecord.ID, ScenarioID, TheEffectID, y) * EmissionResult);
                              end;
                          end;
                      end;
                  end;
              end;
            if CalcMode then
              begin
                // the message used to print the fraction as if it were the percentage ("sum to 1.05%")
                if (not ShareSumOK(DSum)) and IsShareCheckYear(y) then
                  ReportShareSum(FuelBranchID, DMDVehicleFuelShareID, RegionID, ScenarioID, y, Format(_('Device shares sum to %s%%. They must sum to 100%%.'), [FloattoStr(100 * DSum)]));
              end;
          end;
        dmTransport: // fuel economy * miles/veh * stock
          begin // l/km * km/veh * veh
            if (not gl.TopDownSalesData) or (GetParentID(BranchID) = DemandBranchID) then
              begin
                StockScaleID := StaticGetExpressionI(BranchID, dActivityDataStockScaleID);
                StockScaleFactor := DataScaleFactor(StockScaleID);
                SalesScaleID := StaticGetExpressionI(BranchID, dActivityDataSalesScaleID);
                SalesScaleFactor := DataScaleFactor(SalesScaleID);
                RetireScaleID := StaticGetExpressionI(BranchID, dActivityDataRetireScaleID);
                RetireScaleFactor := DataScaleFactor(RetireScaleID);
              end
            else
              begin
                StockScaleFactor := 1;
                SalesScaleFactor := 1;
                RetireScaleFactor := 1;
              end;
            StockValue := GetResult(BranchID, DMDStockCalcID, RegionID, ScenarioID, y);
            StockValue := StockValue * StockScaleFactor;
            CalcStock(BranchID, RegionID, ScenarioID, y, ExtraScrappageSales, Scrappage);
            SalesValue := (GetResult(BranchID, DMDSalesID, RegionID, ScenarioID, y) + ExtraScrappageSales);
            SalesValue := SalesValue * SalesScaleFactor;
            RetireValue := GetResult(BranchID, DMDRetirementsID, RegionID, ScenarioID, y) * RetireScaleFactor;
            FuelBranchCount := Length(BranchArray[BranchIndex].ChildID);
            DSum := 0;
            AvgFuelEconomyAllFuels := 0;
            MargFuelEconomyAllFuels := 0;
            AvgMileageAllFuels := 0;
            MargMileageAllFuels := 0;
            for f := 0 to FuelBranchCount - 1 do
              begin
                FuelBranchID := BranchArray[BranchIndex].ChildID[f];
                FuelBranchIndex := GetBranch(FuelBranchID).Index;
                FuelID := BranchArray[FuelBranchIndex].FuelID;
                FuelRec := GetFuel(FuelID);
                if (FuelRec.ID < 0) then
                  RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEnergyIntensityID, 0, Format(_('Invalid fuel specified for device (%d).'), [FuelRec.ID]), '', false, true);
                fuelindex := FuelRec.UsedIndex;
                NumScale := StaticGetExpressionI(FuelBranchID, dDeviceDataMileageScale);
                scalefactor := DataScaleFactor(NumScale);
                UnitID := StaticGetExpressionI(FuelBranchID, dDeviceDataMileageUnit);
                if UnitID <= 0 then
                  RaiseLPError(FuelBranchID, RegionID, ScenarioID, y, DMDMargMileageID, 0, _('Invalid unit for vehicle mileage.'), '', false, true);
                UnitRecord := GetUnit(UnitID);
                if UnitRecord.UClassID <> ucLength then
                  RaiseLPError(ParentID, RegionID, CurrentAccountsID, gl.BaseYear, DMDMargMileageID, 0, _('Invalid unit for vehicle mileage.'), '', false, true);
                // get km/veh
                MileageValue := GetResult(FuelBranchID, DMDFinalMileageID, RegionID, ScenarioID, y) * scalefactor * CalcData.SameClassConvUnits(UnitID, KilometerUnit);
                MargMileageValue := GetResult(FuelBranchID, DMDMargMileageID, RegionID, ScenarioID, y) * scalefactor * CalcData.SameClassConvUnits(UnitID, KilometerUnit);
                if (MargMileageValue <= 0) and ((y = gl.BaseYear) or (y = gl.EndYear)) then
                  AddDiagNosticMessage(FuelBranchID, DMDMargMileageID, RegionID, ScenarioID, y, cmtWarning, _('Mileage less than or equal to zero.'));

                UnitID := StaticGetExpressionI(FuelBranchID, dDeviceDataFuelEconomyUnit);
                if UnitID <= 0 then
                  RaiseLPError(FuelBranchID, RegionID, ScenarioID, y, DMDMargMileageID, 0, _('Invalid unit for fuel economy.'), '', false, true);
                UnitRecord := GetUnit(UnitID);
                if UnitRecord.UClassID <> ucFuelEconomy then
                  RaiseLPError(FuelBranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDMargMileageID, 0, _('Invalid unit for fuel economy.'), '', false, true);

                FuelEconomyValue := GetResult(FuelBranchID, DMDAvgOnRoadFuelEconomyID, RegionID, ScenarioID, y);
                DeviceShare := GetResult(FuelBranchID, DMDVehicleFuelShareID, RegionID, ScenarioID, y) / 100;
                DSum := DSum + DeviceShare;
                result := StockValue * (FuelEconomyValue / 100) * MileageValue * CalcData.SameClassConvUnits(MegajoulesUnit, GigajoulesUnit) * DeviceShare;
                AvgFuelEconomyAllFuels := AvgFuelEconomyAllFuels + (FuelEconomyValue * DeviceShare);

                AvgMileageAllFuels := AvgMileageAllFuels + (MileageValue * DeviceShare);
                MargMileageAllFuels := MargMileageAllFuels + (MargMileageValue * DeviceShare);

                if CalcMode then
                  begin
                    TotalDemandGJ[fuelindex, RegionRecord.UsedIndex, y - gl.BaseYear] := TotalDemandGJ[fuelindex, RegionRecord.UsedIndex, y - gl.BaseYear] + result;
                    AnyDMDResults := true;
                    WriteResult(BranchID, RegionID, ScenarioID, y, DMDFinalEnergyDemandID, FuelID, -1, result); // written at branchid but differentiates by fuel (so no dup fuels!)
                    if gl.SystemWideUseful then
                      begin
                        Eff := GetResult(BranchID, DMDEfficiencyID, RegionID, ScenarioID, y) / 100;
                        if (Eff < -smallnumber) then
                          RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEfficiencyID, 0, _('Efficiency is less than zero.'), '');
                        if (Eff > (gl.MaxEff + tinynum)) and gl.DisallowEffOverMax then
                          RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEfficiencyID, 0, Format(_('Efficiency (%s%%) is greater than maximum %s%%'), [FloattoStr(100 * Eff), FloattoStr(100 * gl.MaxEff)]), _('Go to Settings: Calculations to allow this.'), true, true, false,
                            spScnBasicParams, 3);
                        UsefulResult := result * Eff;
                        WriteResult(BranchID, RegionID, ScenarioID, y, DMDUsefulEnergyDemandID, FuelID, -1, UsefulResult);
                      end;

                    WriteResult(BranchID, RegionID, ScenarioID, y, GrossEnergyConsumptionID, FuelID, -1, result);
                    AllocateToMap(GeographicEnergyUseID, BranchID, RegionID, ScenarioID, y, FuelID, -1, result);
                    AddtoEndogLoadShape(FuelBranchID, RegionID, ScenarioID, y, FuelID, result);
                    // now do calcs for marginal (new car miles and energy)
                    MargFuelEconomyValue := GetResult(FuelBranchID, DMDMargFuelEconomyID, RegionID, ScenarioID, y);
                    if (MargFuelEconomyValue <= 0) and ((y = gl.BaseYear) or (y = gl.EndYear)) then
                      AddDiagNosticMessage(FuelBranchID, DMDMargFuelEconomyID, RegionID, ScenarioID, y, cmtWarning, _('Fuel economy less than or equal to zero.'));
                    MargFuelEconomyValue := CalcData.ConvertFuelEconomy(MargFuelEconomyValue, UnitID, MJPer100KMUnit);
                    MargFuelEconomyAllFuels := MargFuelEconomyAllFuels + (MargFuelEconomyValue * DeviceShare);
                    MargEnergyResult := SalesValue * DeviceShare * (MargFuelEconomyValue / 100) * MargMileageValue * CalcData.SameClassConvUnits(MegajoulesUnit, GigajoulesUnit);
                  end;

                if gl.ShowEnvironment then
                  begin
                    TheIndex := GetBranch(FuelBranchID).Index;
                    for i := 0 to High(BranchArray[TheIndex].ChildID) do
                      begin
                        EffBranchID := BranchArray[TheIndex].ChildID[i];
                        EffBranchIndex := GetBranch(EffBranchID).Index;
                        TheEffectID := BranchArray[EffBranchIndex].EffectID;
                        if (TheEffectID <> 0) then
                          begin
                            EffectUnitID := BranchArray[EffBranchIndex].EffectNumUnitID;
                            if EffectUnitID <= 0 then
                              RaiseLPError(EffBranchID, RegionID, ScenarioID, y, MargPollutionID, 0, _('Invalid numerator unit for emissions factor.'), '', false, false, true);
                            UnitRecord := GetUnit(EffectUnitID);
                            DefaultEffectUnit := GetUnitClass(UnitRecord.UClassID).DefaultUnitID;
                            EmisNumConvfactor := CalcData.SameClassConvUnits(EffectUnitID, DefaultEffectUnit);
                            DenomUnitID := BranchArray[EffBranchIndex].EffectDenomUnitID;
                            if DenomUnitID <= 0 then
                              RaiseLPError(EffBranchID, RegionID, ScenarioID, y, MargPollutionID, 0, _('Invalid denominator unit for emissions factor.'), '', false, false, true);
                            DenomUnitRecord := GetUnit(DenomUnitID);
                            EmisionFactor := GetResult(EffBranchID, AvgPollutionID, RegionID, ScenarioID, y); // Calc var gets this by doing stock turnover on MargPollutionID
                            if IsNan(EmisionFactor) or IsInfinite(EmisionFactor) then
                              RaiseLPError(EffBranchID, RegionID, ScenarioID, y, MargPollutionID, 0, _('Emission factor is not a number.'), '', false, true);
                            if (DMDMethod = dmTransport) and (BranchArray[EffBranchIndex].EffectPerUnitType = perTrav) then
                              begin
                                if not(DenomUnitID in [VehicleKMUnit, VehicleMileUnit]) then
                                  RaiseLPError(EffBranchID, RegionID, ScenarioID, y, MargPollutionID, 0, Format(_('Invalid denominator unit "%s", for emission factor.'), [DenomUnitRecord.Name]), _('Expected veh-km or veh-mile.'), false, false, true);
                                if DenomUnitID = VehicleMileUnit then
                                  EmisDenomConvfactor := CalcData.SameClassConvUnits(MilesUnit, KilometerUnit)
                                else
                                  EmisDenomConvfactor := 1; // veh-km
                                EmisionFactor := EmisNumConvfactor * EmisionFactor / EmisDenomConvfactor;
                                // #249: distance-based emissions must be scaled by the fuel's share of vehicle
                                // activity (DeviceShare). Without it, each fuel of a multi-fuel vehicle was charged
                                // as if it powered the entire distance, overcounting emissions (and even producing
                                // emissions for a fuel with zero share). Single-fuel devices (share = 1) are unchanged.
                                EmissionResult := MileageValue * StockValue * DeviceShare * EmisionFactor;
                              end
                            else
                              begin
                                if BranchArray[EffBranchIndex].EffectPerUnitType = perConsumed then
                                  begin
                                    if not(DenomUnitRecord.UClassID in [ucEnergy, ucMass, ucVolume]) then
                                      RaiseLPError(EffBranchID, RegionID, ScenarioID, y, MargPollutionID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), _('Mass, volume, or energy unit expected.'), false, false, true);
                                    if (FuelRec.StateID = EnergyState) and (DenomUnitRecord.UClassID <> ucEnergy) then
                                      RaiseLPError(EffBranchID, RegionID, ScenarioID, y, MargPollutionID, 0, Format(_('Invalid denominator unit "%s" for emission factor.'), [DenomUnitRecord.Name]), _('Energy unit expected.'), false, false, true);
                                    CalcData.ConvertUnits(DenomUnitID, GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.NumUnitID, FuelRec.UnitID, 0, true, EmisDenomConvfactor, FuelID, EffBranchID, MargPollutionID, RegionID, ScenarioID, y);
                                    if EmisDenomConvfactor = 0 then
                                      EmisDenomConvfactor := 1;
                                    EmisionFactor := EmisNumConvfactor * EmisionFactor / EmisDenomConvfactor;
                                  end
                                else if BranchArray[EffBranchIndex].EffectPerUnitType = perTotal then
                                  EmisionFactor := EmisNumConvfactor * EmisionFactor
                                else
                                  RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDEnergyIntensityID, 0, _('Invalid type of emission factor type.'), '', false, false, true);
                                EmissionResult := result * EmisionFactor;
                              end;
                            if IsNan(EmissionResult) or IsInfinite(EmissionResult) then
                              RaiseLPError(BranchID, RegionID, ScenarioID, y, DMDEnergyIntensityID, 0, _('Emission result is not a number.'), '', false, true);
                            DemandEmissions[fuelindex, GetEffect(TheEffectID).UsedIndex, RegionRecord.UsedIndex, y - gl.BaseYear] := DemandEmissions[fuelindex, GetEffect(TheEffectID).UsedIndex, RegionRecord.UsedIndex, y - gl.BaseYear] + EmissionResult;
                            AllocateToMap(GeographicEnvironmentalLoadingsID, EffBranchID, RegionID, ScenarioID, y, -1, TheEffectID, EmissionResult);
                            WriteResult(EffBranchID, RegionID, ScenarioID, y, EnvEmissionID, FuelID, TheEffectID, EmissionResult, ESecCAPs);
                            if GWPArray[1, TheEffectID] <> 0 then
                              WriteResult(EffBranchID, RegionID, ScenarioID, y, EnvGWP100CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[1, TheEffectID], ESecGWP100);
                            if GWPArray[0, TheEffectID] <> 0 then
                              WriteResult(EffBranchID, RegionID, ScenarioID, y, EnvGWP20CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[0, TheEffectID], ESecGWP20);
                            if GWPArray[2, TheEffectID] <> 0 then
                              WriteResult(EffBranchID, RegionID, ScenarioID, y, EnvGWP500CO2ID, FuelID, TheEffectID, EmissionResult * GWPArray[2, TheEffectID], ESecGWP500);
                            if gl.ExternalityCosts and OKtoSaveYearCosts(y) and NonZeroExternality(RegionRecord.ID, TheEffectID) then
                              WriteResult(EffBranchID, RegionID, ScenarioID, y, SocialCostID, EnvEffectCostDimID, CostDomesticID, GetExternalityCost(RegionRecord.ID, ScenarioID, TheEffectID, y) * EmissionResult);
                          end;
                      end;
                  end;
              end; // of fuel loop
            if CalcMode then
              begin
                if (not ShareSumOK(DSum)) and IsShareCheckYear(y) then
                  ReportShareSum(BranchID, DMDVehicleFuelShareID, RegionID, ScenarioID, y, Format(_('Device shares sum to %s%%. They must sum to 100%%.'), [FloattoStr(100 * DSum)]));

                WriteResult(BranchID, RegionID, ScenarioID, y, DMDAvgFuelEconomyResultID, -1, -1, AvgFuelEconomyAllFuels);
                WriteResult(BranchID, RegionID, ScenarioID, y, DMDMargFuelEconomyResultID, -1, -1, MargFuelEconomyAllFuels); // mj/km

                WriteResult(BranchID, RegionID, ScenarioID, y, DMDAvgMileageResultID, -1, -1, AvgMileageAllFuels);
                WriteResult(BranchID, RegionID, ScenarioID, y, DMDMargMileageResultID, -1, -1, MargMileageAllFuels); // mj/km
                WriteResult(BranchID, RegionID, ScenarioID, y, DMDDistanceDrivenResultID, -1, -1, AvgMileageAllFuels * StockValue); // in km

                WriteResult(BranchID, RegionID, ScenarioID, y, DMDSalesResultID, -1, -1, SalesValue);
                WriteResult(BranchID, RegionID, ScenarioID, y, DMDRetirementsResultID, -1, -1, RetireValue);
                WriteResult(BranchID, RegionID, ScenarioID, y, DMDScrappageResultID, -1, -1, Scrappage);
                TheIndex := GetBranch(BranchID).Index;
                if BranchArray[TheIndex].CostMethod = DMDCostMethodDevice then
                  begin
                    if gl.ShowForEx then
                      DomFrac := 1 - (GetResult(BranchID, DMDCostForExID, RegionID, ScenarioID, y) / 100)
                    else
                      DomFrac := 1;
                    ForEXFrac := 1 - DomFrac;
                    CostUnitID := BranchArray[TheIndex].CostUnit;
                    if CostUnitID <= 0 then
                      RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDCostID, 0, _('Demand cost unit not specified.'), '', false, true);
                    CostConvFactor := CalcData.SameClassConvUnits(CostUnitID, DollarsUnit) * DataScaleFactor(BranchArray[TheIndex].CostScale);
                    UnitCost := GetResult(BranchID, DMDCostID, RegionID, ScenarioID, y) * CostConvFactor;
                    TotCost := UnitCost * SalesValue;
                    if OKtoSaveYearCosts(y) then
                      begin
                        WriteResult(BranchID, RegionID, ScenarioID, y, SocialCostID, DMDCostVehicleDimID, CostDomesticID, TotCost * DomFrac);
                        if gl.ShowForEx then
                          WriteResult(BranchID, RegionID, ScenarioID, y, SocialCostID, DMDCostVehicleDimID, CostForeignID, TotCost * ForEXFrac);
                      end;
                  end;
              end;
          end;
      end; // DMDMethod casse
    end; // end of technlogy type
end;

// -------------------------------------------------------------------------------------------------
//  Before a calculation that uses IBC, checks that IBC is installed and that the area is one IBC
//  can handle (relative risk function, particulate scaling, base and end years, scale, country or
//  regions, and the rules for urban IBC), and creates the area's IBC folders.
// -------------------------------------------------------------------------------------------------
Procedure IBCChecks;

var
  CountryRec: TCountryRecord;
  RegRec, City: TRegionRecord;
  AnyPMScaling: boolean;
  ScenRec: TScenarioRecord;
  s, r, ID, RRVer, PMScaling, PartScaleScID: Integer;
  DPath: string;

  // -----------------------------------------------------------------------------------------------
  //  Stops the calculation with an error message, optionally offering to open the screen where the
  //  problem can be put right.
  // -----------------------------------------------------------------------------------------------
  procedure _ShowBasicError(const ErrMess: string; SpScnPage: Integer = spScnBasicParams; PageNum: Integer = 0);

  begin
    RaiseLPError(AreaBranchID, FirstRegionID, CurrentAccountsID, gl.BaseYear, DMDActivityLevelID, 0, ErrMess, '', false, false, false, SpScnPage, PageNum);
  end;

  // -----------------------------------------------------------------------------------------------
  //  Stops the calculation if a script file that IBC needs is missing from the program folder.
  // -----------------------------------------------------------------------------------------------
  procedure _TestScript(const fn: string);

  var
    ScriptFn: string;

  begin
    ScriptFn := IncludeTrailingPathDelimiter(gl.ProgramPath) + fn;
    if not FileExists(ScriptFn) then
      _ShowBasicError(Format(_('Script "%s" not found. It is needed to run the IBC extension.'), [ScriptFn]), spScnNone);
  end;

  // -----------------------------------------------------------------------------------------------
  //  Stops the calculation if a file that IBC needs is missing.
  // -----------------------------------------------------------------------------------------------
  procedure _TestFile(const fn: string);

  begin
    if not FileExists(fn) then
      _ShowBasicError(Format(_('File "%s" not found.  It is needed to run the IBC extension.'), [fn]), spScnNone);
  end;

  // -----------------------------------------------------------------------------------------------
  //  Creates a folder that IBC needs if it is not there, and stops the calculation if it cannot be
  //  created.
  // -----------------------------------------------------------------------------------------------
  procedure _TestCreateFolder(const fn: string);

  begin
    if not SysUtils.directoryexists(fn) then
      begin
        CreateDir(fn);
        if not SysUtils.directoryexists(fn) then
          _ShowBasicError(Format(_('Folder "%s" cannot be created. It is needed to run the IBC extension.'), [fn]), spScnNone);
      end;
  end;

begin
  if gl.UseIBC then
    begin
      // ibc.exe comes only with the setup's IBC component (leap.iss MoveIbcToApp).
      // Without it the error offers to install IBC (spScnInstallIBC, 2026-10-22).
      if not FileExists(gl.ProgramPath + 'ibc.exe') then
        _ShowBasicError(Format(_('File "%s" not found.  It is needed to run the IBC extension.'), [gl.ProgramPath + 'ibc.exe']), spScnInstallIBC);
      if not DirectoryExists(gl.ProgramPath + 'ibc_lib') then
        _ShowBasicError(Format(_('Folder "%s" not found.  It is needed to run the IBC extension.'), [gl.ProgramPath + 'ibc_lib']), spScnInstallIBC);
      // _TestFile(gl.DictionaryPath + 'core.data');
      AnyPMScaling := false;
      for s := 0 to High(ScenarioArray) do
        begin
          ScenRec := ScenarioArray[s];
          if ScenRec.IncludeInResults then
            begin
              RRVer := GetScenarioRelativeRiskVersion(ScenRec.ID);
              // "not X in [...]" applies the not to X itself, so these two checks never fired
              if not(RRVer in IBCrrFunctionsOffered) then
                begin
                  _ShowBasicError(Format(_('IBC Relative Risk Function (%d) not supported.'), [RRVer]), spScnBasicParams, 0);
                  Break;
                end;
              PMScaling := GetScenarioIBCPMScaling(ScenRec.ID);
              if not(PMScaling in [IBCpmScalingNone, IBCpmScalingVanDonkelaar]) then
                begin
                  _ShowBasicError(Format(_('IBC Base Year Particulate Scaling Methodology (%d) not supported.'), [PMScaling]), spScnBasicParams, 0);
                  Break;
                end;
              if PMScaling <> IBCpmScalingNone then
                begin
                  PartScaleScID := ScenRec.ID;
                  AnyPMScaling := true;
                end;
            end;
        end;
      if AnyPMScaling then
        begin
          if (gl.BaseYear <> 2010) then
            _ShowBasicError(Format(_('Base year is %d but must be to 2010, since particulate scaling is enabled for IBC in scenario "%s".'), [gl.BaseYear, GetScenario(PartScaleScID).Name]), spScnBasicParams, 1);
        end;
      if gl.IsUrbanIBCArea then
        begin
          if not SameText(gl.AreaCode2, 'GH') then
            _ShowBasicError(_('Urban IBC currently only works for Ghana.'), spScnBasicParams, 0);
          if (gl.AreaScale <> ascNational) then
            _ShowBasicError(_('Urban IBC requires that the area''s scale be set to "National".'), spScnBasicParams, 0);
          if (gl.NumCalcRegions <> 2) then
            _ShowBasicError(Format(_('Urban IBC requires two calculated regions, but this area has %d regions. Set one for the city and one for the rest of country.'), [gl.NumCalcRegions]), spScnBasicParams, 0);
          City := GetRegion(gl.IBCCityRegionID);
          if City.ID = -1 then
            _ShowBasicError(_('Invalid city region (%s) set for Urban IBC.'), spScnBasicParams, 0);
          if not SameText(City.Abbreviation, 'ACC') then
            _ShowBasicError(Format(_('Urban IBC currently only works for city code "ACC (Accra). Your city code is "%s"'), [City.Abbreviation]), spScnBasicParams, 0);
          if not City.IncludeInResults then
            _ShowBasicError(Format(_('Urban IBC city region (%s) for Urban IBC is not set to be calculated.'), [City.Name]), spScnBasicParams, 0);
          _TestFile(gl.DictionaryPath + 'urban_core.data');
        end;

      DPath := IncludeTrailingPathDelimiter(IncludeTrailingPathDelimiter(gl.LEAPAreasFolder + gl.CurrentArea) + 'IBC');
      _TestCreateFolder(DPath);
      _TestCreateFolder(DPath + 'Input');
      _TestCreateFolder(DPath + 'Output');
      _TestCreateFolder(DPath + 'TestOutput'); // Just for testing of Urban IBC
      if gl.EndYear < 2015 then
        _ShowBasicError(_('IBC requires the end year to be set to 2015 or later.'), spScnBasicParams, 1);
      case gl.AreaScale of
        ascSubnational:
          _ShowBasicError(_('IBC does not support subnational scale LEAP areas.'), spScnBasicParams, 0);
        ascUndefinedScale:
          _ShowBasicError(_('IBC does not support LEAP areas with undefined scales.'), spScnBasicParams, 0);
        ascMultinational, ascGlobal:
          begin
            for r := 0 to High(UsedRegionArray) do
              begin
                RegRec := GetRegion(UsedRegionArray[r]);
                If RegRec.IBC and (RegRec.ID <> -1) then
                  begin
                    CountryRec := GetCountryFromCode(RegRec.Abbreviation);
                    if not CountryRec.IBC_PM25 then
                      _ShowBasicError(Format(_('IBC does not currently support country code "%s", specified as a region.'), [RegRec.Abbreviation]), SpScnRegions, ID);
                  end;
              end;
          end;
        ascNational:
          begin
            CountryRec := GetCountryFromName(gl.AreaCountryName);
            GetAreaCountryCodes(gl.AreaCountryName, gl.AreaCode2, gl.AreaCode3);
            if not CountryRec.IBC_PM25 then
              _ShowBasicError(Format(_('IBC does not currently support country "%s" selected in the Settings screen.'), [gl.AreaCountryName]), spScnBasicParams, 0);
          end;
      end;
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Checks that every fuel, effect, region and scenario in use has a valid name, and an abbreviation
//  where one is needed, and stops the calculation at the first that does not.
// -------------------------------------------------------------------------------------------------
Procedure CheckFuelsEffectsRegionsScenarios;

  // -----------------------------------------------------------------------------------------------
  //  Stops the calculation with an error message, optionally offering to open the screen where the
  //  problem can be put right.
  // -----------------------------------------------------------------------------------------------
  procedure _ShowBasicError(const ErrMess: string; const SpScn: Integer = spScnNone; const SpID: Integer = 0);

  begin
    RaiseLPError(AreaBranchID, FirstRegionID, CurrentAccountsID, gl.BaseYear, DMDActivityLevelID, 0, ErrMess, '', false, false, false, SpScn, SpID);
  end;

var
  i: Integer;
  ErrMess: string;
  RegRec: TRegionRecord;
  FuelRec: TFuelRecord;
  EffectRec: TEffectRecord;
  ScenRec: TScenarioRecord;

begin
  for i := 0 to High(UsedFuelArray) do
    begin
      FuelRec := GetFuel(UsedFuelArray[i]);
      if FuelRec.ID = -1 then
        _ShowBasicError(_('Bad fuel data.') + crlf + crlf + _('Correct in the General: Fuels screen before proceeding.'), SpScnFuels)
      else if trim(FuelRec.Name) = '' then
        _ShowBasicError(_('Blank fuel names are not allowed.') + crlf + crlf + _('Correct in the General: Fuels screen before proceeding.'), SpScnFuels, FuelRec.ID)
      else if not CheckLegalBranchName(FuelRec.Name, false, ErrMess) then
        _ShowBasicError(Format(_('Invalid fuel name "%s".'), [FuelRec.Name]) + crlf + ErrMess + crlf + crlf + _('Correct in the General: Fuels screen before proceeding.'), SpScnFuels, FuelRec.ID);
    end;
  for i := 0 to High(UsedEffectArray) do
    begin
      EffectRec := GetEffect(UsedEffectArray[i]);
      if EffectRec.ID = -1 then
        _ShowBasicError(_('Bad effect data.') + crlf + crlf + _('Correct in the General: Effects screen before proceeding.'), SpScnEffects)
      else If trim(EffectRec.Name) = '' then
        _ShowBasicError(_('Blank effect names are not allowed.') + crlf + crlf + _('Correct in the General: Effects screen before proceeding.'), SpScnEffects, EffectRec.ID)
      else if not CheckLegalBranchName(EffectRec.Name, false, ErrMess, false, true, 150) then
        _ShowBasicError(Format(_('Invalid effect name "%s".'), [EffectRec.Name]) + crlf + ErrMess + crlf + crlf + _('Correct in the General: Effects screen before proceeding.'), SpScnEffects, EffectRec.ID);
    end;
  for i := 0 to High(UsedRegionArray) do
    begin
      RegRec := GetRegion(UsedRegionArray[i]);
      if RegRec.ID = -1 then
        _ShowBasicError(_('Bad region data.') + crlf + crlf + _('Correct in the General: Regions screen before proceeding.'), SpScnRegions)
      else if trim(RegRec.Name) = '' then
        _ShowBasicError(_('Blank region names are not allowed.') + crlf + crlf + _('Correct in the General: Regions screen before proceeding.'), SpScnRegions, RegRec.ID)
      else if trim(RegRec.Abbreviation) = '' then
        _ShowBasicError(_('Blank region abbreviations are not allowed.') + crlf + crlf + _('Correct in the General: Regions screen before proceeding.'), SpScnRegions, RegRec.ID)
      else if not CheckLegalBranchName(RegRec.Name, false, ErrMess, false) then
        _ShowBasicError(Format(_('Invalid region name "%s".'), [RegRec.Name]) + crlf + ErrMess + crlf + crlf + _('Correct in the General: Regions screen before proceeding.'), SpScnRegions, RegRec.ID);
    end;
  for i := 0 to High(ScenarioArray) do
    begin
      ScenRec := GetScenario(ScenarioArray[i].ID);
      if ScenRec.ID = -1 then
        _ShowBasicError(_('Bad scenario data.') + crlf + crlf + _('Correct in the General: Scenarios screen before proceeding.'), SpScnScenarios)
      else If trim(ScenRec.Name) = '' then
        _ShowBasicError(_('Blank scenario names are not allowed.') + crlf + crlf + _('Correct in the General: Scenarios screen before proceeding.'), SpScnScenarios, ScenRec.ID)
      else if trim(ScenRec.Abbrev) = '' then
        _ShowBasicError(_('Blank scenario abbreviations are not allowed.') + crlf + crlf + _('Correct in the General: Scenarios screen before proceeding.'), SpScnScenarios, ScenRec.ID);
    end;
end;

// -------------------------------------------------------------------------------------------------
//  Notes which fuels are used by at least one demand branch.
// -------------------------------------------------------------------------------------------------
Procedure MarkDemandFuels;

var
  Mtable: TnxTable;
  f, FuelID, fuelindex, BranchID, BranchType: Integer;
  BranchIDField: TField;

begin
  SetLength(IsDemandFuel, Length(UsedFuelArray));
  for f := 0 to High(IsDemandFuel) do
    IsDemandFuel[f] := false;
  Mtable := TnxTable.Create(nil);
  try
    Mtable.database := CalcData.nxDatabase;
    Mtable.TableName := 'MasterStructure';
    Mtable.Open;
    Mtable.first;
    BranchIDField := Mtable.FieldByName(BranchIDString);
    while not Mtable.Eof do
      begin
        BranchID := BranchIDField.AsInteger;
        BranchType := GetBranch(BranchID).BranchType;
        If BranchExists(BranchID) and (BranchType in [BTypeDemandTechnology, BTypeDemandCategory, BTypeDemandFuel]) then
          begin
            FuelID := CalcData.GetFuelIDFromBranchID(BranchID);
            if FuelID > -1 then
              begin
                fuelindex := GetFuel(FuelID).UsedIndex;
                Assert(fuelindex <> -1, Format('Bad FuelID:%d in MarkDemandFuels', [FuelID]));
                if fuelindex >= 0 then
                  IsDemandFuel[fuelindex] := true;
              end;
          end;
        Mtable.Next;
      end;
    Mtable.Close;
  finally
    Mtable.free;
  end;
end;

/// ////////////////////////////////////////////////////////////////////////

// -------------------------------------------------------------------------------------------------
//  Rebuilds the table that lists, for every branch, the branch itself and every branch above it.
//  Also removes any faulty row in the tree table that names itself as its own parent.
// -------------------------------------------------------------------------------------------------
procedure FillDeviceParents;

var
  BranchID, DeviceBranchID, ParentID, BranchType: Integer;
  Mtable, DevTable: TnxTable;
  BranchIDField, ParentIDField, DTDeviceBranchIDField, DTBranchIDField, BranchTypeField, DTBranchTypeField: TField;

begin
  EraseTable('DeviceParents');
  DevTable := TnxTable.Create(nil);
  Mtable := TnxTable.Create(nil);
  CalcData.StartTransaction;
  try
    DevTable.database := CalcData.nxDatabase;
    Mtable.database := CalcData.nxDatabase;
    DevTable.TableName := 'DeviceParents';
    Mtable.TableName := 'MasterStructure';
    DevTable.Open;
    Mtable.Open;
    Mtable.disablecontrols;
    BranchIDField := Mtable.FieldByName(BranchIDString);
    ParentIDField := Mtable.FieldByName(ParentBranchIDString);
    BranchTypeField := Mtable.FieldByName(BranchTypeString);
    DTDeviceBranchIDField := DevTable.FieldByName('DeviceBranchID');
    DTBranchIDField := DevTable.FieldByName(BranchIDString);
    DTBranchTypeField := DevTable.FieldByName(BranchTypeString);

    DevTable.disablecontrols;
    Mtable.first;
    while not Mtable.Eof do
      begin
        BranchID := BranchIDField.AsInteger;
        ParentID := ParentIDField.AsInteger;
        if BranchID = ParentID then
          Mtable.Delete
        else
          Mtable.Next;
      end;
    Mtable.first;
    while not Mtable.Eof do
      begin
        DeviceBranchID := BranchIDField.AsInteger;
        BranchID := DeviceBranchID;
        BranchType := BranchTypeField.AsInteger;
        while (BranchID <> 0) do
          begin
            DevTable.Append;
            DTDeviceBranchIDField.AsInteger := DeviceBranchID;
            DTBranchIDField.AsInteger := BranchID;
            DTBranchTypeField.AsInteger := BranchType;
            DevTable.post;
            BranchID := GetParentID(BranchID);
          end;
        Mtable.Next;
      end;
    DevTable.Close;
    Mtable.Close;
  finally
    CalcData.Commit;
    DevTable.free;
    Mtable.free;
  end;
end;


end.
