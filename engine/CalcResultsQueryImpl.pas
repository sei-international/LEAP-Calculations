// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcResultsQueryImpl
//  Purpose:    Implementation of the calculations' results-query interface on top of the results module.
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

unit CalcResultsQueryImpl;

// ---------------------------------------------------------------------------
// IDE-side (VCL) implementation of ICalcResultsQuery.
//
// This unit is the bridge between the calc engine's result query needs and
// TResultsModule (a TDataModule owning NexusDB results tables). All
// ResultsModule imports are confined here — the calc engine never sees
// them.
//
// Wiring: LEAP.dpr (IDE) and LEAPCalc.dpr (worker) both call
// InitCalcResultsQuery(CreateCalcResultsQuery) after ResultsModule is
// created.
// ---------------------------------------------------------------------------

interface

uses
  CalcResultsQuery;

/// Factory function — keeps TCalcResultsQueryImpl private to this unit.
function CreateCalcResultsQuery: ICalcResultsQuery;

implementation

uses
  SysUtils, DB, LEAPUtil, Results;

type
  TCalcResultsQueryImpl = class(TInterfacedObject, ICalcResultsQuery)
    function GetOneYearAggResult(const BranchID, ScenarioID, RegionID,
      VariableID, DimType1, DimType2, DimVal1, DimVal2, YearID: integer): double;
    procedure SaveDataAsResults(BranchID, VariableID, ScenarioID, RegionID,
      YearID: integer);
    procedure ZapResults(PathName: string; ScenarioID: integer;
      RegionID: integer = -1);
    procedure WriteNonBinaryResult(const BranchID, RegionID, ScenarioID,
      YearID, VariableID, ExtraID1, ExtraID2: integer; TheValue: double);
    function ReadNonBinaryResult(const BranchID, RegionID, ScenarioID,
      YearID, VariableID, ExtraID1: integer;
      ExtraID2: integer = -1): double;
  end;

function CreateCalcResultsQuery: ICalcResultsQuery;
begin
  result := TCalcResultsQueryImpl.Create;
end;

// ---------------------------------------------------------------------------
// Aggregation query — delegates to TResultsModule.GetOneYearAggResult.
//
// This method performs SQL-based aggregation over binary results with
// dimension filtering. Used by the calc engine to read back previously
// calculated results (e.g., affordability calculations in DemandCalc,
// expression evaluation in ExpressionUnit).
// ---------------------------------------------------------------------------

function TCalcResultsQueryImpl.GetOneYearAggResult(const BranchID, ScenarioID,
  RegionID, VariableID, DimType1, DimType2, DimVal1, DimVal2,
  YearID: integer): double;
begin
  result := ResultsModule.GetOneYearAggResult(BranchID, ScenarioID, RegionID,
    VariableID, DimType1, DimType2, DimVal1, DimVal2, YearID);
end;

// ---------------------------------------------------------------------------
// Save data variables as results — delegates to TResultsModule.
// ---------------------------------------------------------------------------

procedure TCalcResultsQueryImpl.SaveDataAsResults(BranchID, VariableID,
  ScenarioID, RegionID, YearID: integer);
begin
  ResultsModule.SaveDataAsResults(BranchID, VariableID, ScenarioID, RegionID,
    YearID);
end;

// ---------------------------------------------------------------------------
// Clear results tables — delegates to TResultsModule.ZapResults.
// ---------------------------------------------------------------------------

procedure TCalcResultsQueryImpl.ZapResults(PathName: string;
  ScenarioID: integer; RegionID: integer = -1);
begin
  ResultsModule.ZapResults(PathName, ScenarioID, RegionID);
end;

// ---------------------------------------------------------------------------
// Non-binary result write — the table fallback path from WriteResult.
//
// When WriteResult encounters a non-result variable (IsResultVariableID
// returns false), it delegates to this method which writes directly to
// ResultsModule's NexusDB tables (Results or EnvResults).
// ---------------------------------------------------------------------------
// PR-3: Removed incorrect Assert(not IsDetailedResult(VariableID)) that
// was here before the if-branch.  WriteResult routes all non-binary
// variables here regardless of whether they are "detailed", so both
// paths (EnvResults and Results) are legitimate.
// ---------------------------------------------------------------------------

procedure TCalcResultsQueryImpl.WriteNonBinaryResult(const BranchID, RegionID,
  ScenarioID, YearID, VariableID, ExtraID1, ExtraID2: integer;
  TheValue: double);
var
  VarID: integer;
begin
  with ResultsModule do
    begin
      if IsDetailedResult(VariableID) then
        begin
          with EnvResults do
            begin
              if not active then
                Open;
              if (not FindKey([VariableID, RegionID, ScenarioID, ExtraID1, ExtraID2, YearID, BranchID])) then
                begin
                  Append;
                  EnvResultsVariableID.AsInteger := VariableID;
                  EnvResultsBranchID.AsInteger := BranchID;
                  EnvResultsScenarioID.AsInteger := ScenarioID;
                  EnvResultsRegionID.AsInteger := RegionID;
                  EnvResultsYearID.AsInteger := YearID;
                  EnvResultsExtraDimID1.AsInteger := ExtraID1;
                  EnvResultsExtraDimID2.AsInteger := ExtraID2;
                  EnvResultsResultValue.AsFloat := TheValue;
                  Post;
                end
              else if (EnvResultsResultValue.AsFloat <> TheValue) then
                begin
                  Edit;
                  EnvResultsResultValue.AsFloat := TheValue;
                  Post;
                end;
            end;
        end
      else
        begin
          with Results do
            begin
              if not active then
                Open;
              VarID := VariableID;
              if VarID < 0 then
                VarID := -VarID;
              Assert(ExtraID2 = -1, 'extraid2 <> -1 passed to results write in WriteNonBinaryResult');
              if (not FindKey([VarID, RegionID, ScenarioID, ExtraID1, YearID, BranchID])) then
                begin
                  Append;
                  ResultsVariableID.AsInteger := VarID;
                  ResultsBranchID.AsInteger := BranchID;
                  ResultsScenarioID.AsInteger := ScenarioID;
                  ResultsRegionID.AsInteger := RegionID;
                  ResultsYearID.AsInteger := YearID;
                  ResultsExtraDimID1.AsInteger := ExtraID1;
                  ResultsResultValue.AsFloat := TheValue;
                  Post;
                end
              else if (ResultsResultValue.AsFloat <> TheValue) then
                begin
                  Edit;
                  ResultsResultValue.AsFloat := TheValue;
                  Post;
                end;
            end;
        end;
    end;
end;

// ---------------------------------------------------------------------------
// Non-binary result read — the table fallback path from ReadResult.
// ---------------------------------------------------------------------------
// REVIEW SUGGESTION: This function calls FindKey without ensuring the
// tables are open/active. WriteNonBinaryResult already guards with
// "if not active then Open" before FindKey; the read path should do
// the same to avoid runtime exceptions when the tables haven't been
// opened yet. To apply, add before each FindKey call:
//
//            if not active then
//              Open;
// ---------------------------------------------------------------------------

function TCalcResultsQueryImpl.ReadNonBinaryResult(const BranchID, RegionID,
  ScenarioID, YearID, VariableID, ExtraID1: integer;
  ExtraID2: integer = -1): double;
var
  VarID: integer;
begin
  result := 0;
  with ResultsModule do
    begin
      if IsDetailedResult(VariableID) then
        with EnvResults do
          begin
            if not active then // a read before any write (a worker reading its indicators back) found the table closed
              Open;
            if EnvResults.FindKey([VariableID, RegionID, ScenarioID, ExtraID1, ExtraID2, YearID, BranchID]) then
              begin
                if not EnvResultsResultValue.IsNull then
                  result := EnvResultsResultValue.AsFloat;
              end;
          end
      else
        with Results do
          begin
            if not active then
              Open;
            VarID := VariableID;
            if VarID < 0 then
              VarID := -VarID;
            if Results.FindKey([VarID, RegionID, ScenarioID, ExtraID1, YearID, BranchID]) then
              begin
                if not ResultsResultValue.IsNull then
                  result := ResultsResultValue.AsFloat;
              end;
          end;
    end;
end;

end.
