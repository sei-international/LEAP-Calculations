// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcResultsQuery
//  Purpose:    The interface through which the calculations query and total results held in tables.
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

unit CalcResultsQuery;

// ---------------------------------------------------------------------------
// Calc-engine results query abstraction.
//
// ICalcResultsQuery decouples the calc engine from TResultsModule (the
// IDE-side TDataModule that owns NexusDB results tables, charts, and UI).
//
// The calc engine needs three categories of ResultsModule interaction:
//   1. Aggregation queries — GetOneYearAggResult reads from the binary
//      results files plus dimension filtering via SQL.
//   2. Data-as-results — SaveDataAsResults writes data variables into
//      the results table for display in the results viewer.
//   3. Table cleanup — ZapResults clears NexusDB results tables.
//   4. Non-binary result I/O — WriteResult and ReadResult have a table
//      fallback path for non-result-variable IDs (environment results,
//      indicator variables). These route through WriteNonBinaryResult /
//      ReadNonBinaryResult.
//
// Both the IDE and the headless worker (LEAPCalc.exe) inject
// TCalcResultsQueryImpl, which delegates to ResultsModule. When no
// implementation is wired, dispatchers return 0 or silently no-op.
//
// Lifecycle: Host calls InitCalcResultsQuery(impl) once at startup, before
// any calculation that writes non-binary results or calls GetOneYearAggResult.
// ---------------------------------------------------------------------------

interface

type
  ICalcResultsQuery = interface
    ['{B2C3D4E5-F6A7-4B8C-9D0E-1F2A3B4C5D6E}']

    /// Aggregate one year's results for a branch/variable with optional
    /// dimension filtering. Used by ExpressionUnit and DemandCalc to
    /// read back calculated results mid-calculation (e.g., affordability).
    function GetOneYearAggResult(const BranchID, ScenarioID, RegionID,
      VariableID, DimType1, DimType2, DimVal1, DimVal2, YearID: integer): double;

    /// Save data variables in a format that the results viewer can display.
    /// Called by TranCalc for indicator branches.
    procedure SaveDataAsResults(BranchID, VariableID, ScenarioID, RegionID,
      YearID: integer);

    /// Clear NexusDB results tables for a scenario (and optionally a region).
    /// Called by TranCalc at the start of a calculation run.
    procedure ZapResults(PathName: string; ScenarioID: integer;
      RegionID: integer = -1);

    /// Write a non-binary (table-based) result. This is the fallback path
    /// in WriteResult for variables where IsResultVariableID returns false
    /// (e.g., environment results, indicator variables stored in NexusDB).
    procedure WriteNonBinaryResult(const BranchID, RegionID, ScenarioID,
      YearID, VariableID, ExtraID1, ExtraID2: integer; TheValue: double);

    /// Read a non-binary (table-based) result. This is the fallback path
    /// in ReadResult for variables where IsResultVariableID returns false.
    function ReadNonBinaryResult(const BranchID, RegionID, ScenarioID,
      YearID, VariableID, ExtraID1: integer;
      ExtraID2: integer = -1): double;
  end;

/// Inject the results query implementation. Called once at startup.
procedure InitCalcResultsQuery(AImpl: ICalcResultsQuery);

// ---------------------------------------------------------------------------
// Module-level dispatchers.
// Nil-safe: return 0 or no-op when no implementation is wired (headless).
// ---------------------------------------------------------------------------

function CalcGetOneYearAggResult(const BranchID, ScenarioID, RegionID,
  VariableID, DimType1, DimType2, DimVal1, DimVal2, YearID: integer): double;

procedure CalcSaveDataAsResults(BranchID, VariableID, ScenarioID, RegionID,
  YearID: integer);

procedure CalcZapResults(PathName: string; ScenarioID: integer;
  RegionID: integer = -1);

procedure CalcWriteNonBinaryResult(const BranchID, RegionID, ScenarioID,
  YearID, VariableID, ExtraID1, ExtraID2: integer; TheValue: double);

function CalcReadNonBinaryResult(const BranchID, RegionID, ScenarioID,
  YearID, VariableID, ExtraID1: integer;
  ExtraID2: integer = -1): double;

implementation

var
  FResultsQuery: ICalcResultsQuery;

procedure InitCalcResultsQuery(AImpl: ICalcResultsQuery);
begin
  FResultsQuery := AImpl;
end;

function CalcGetOneYearAggResult(const BranchID, ScenarioID, RegionID,
  VariableID, DimType1, DimType2, DimVal1, DimVal2, YearID: integer): double;
begin
  if Assigned(FResultsQuery) then
    result := FResultsQuery.GetOneYearAggResult(BranchID, ScenarioID, RegionID,
      VariableID, DimType1, DimType2, DimVal1, DimVal2, YearID)
  else
    result := 0;
end;

procedure CalcSaveDataAsResults(BranchID, VariableID, ScenarioID, RegionID,
  YearID: integer);
begin
  if Assigned(FResultsQuery) then
    FResultsQuery.SaveDataAsResults(BranchID, VariableID, ScenarioID, RegionID,
      YearID);
end;

procedure CalcZapResults(PathName: string; ScenarioID: integer;
  RegionID: integer = -1);
begin
  if Assigned(FResultsQuery) then
    FResultsQuery.ZapResults(PathName, ScenarioID, RegionID);
end;

procedure CalcWriteNonBinaryResult(const BranchID, RegionID, ScenarioID,
  YearID, VariableID, ExtraID1, ExtraID2: integer; TheValue: double);
begin
  if Assigned(FResultsQuery) then
    FResultsQuery.WriteNonBinaryResult(BranchID, RegionID, ScenarioID,
      YearID, VariableID, ExtraID1, ExtraID2, TheValue);
end;

function CalcReadNonBinaryResult(const BranchID, RegionID, ScenarioID,
  YearID, VariableID, ExtraID1: integer;
  ExtraID2: integer = -1): double;
begin
  if Assigned(FResultsQuery) then
    result := FResultsQuery.ReadNonBinaryResult(BranchID, RegionID, ScenarioID,
      YearID, VariableID, ExtraID1, ExtraID2)
  else
    result := 0;
end;

end.
