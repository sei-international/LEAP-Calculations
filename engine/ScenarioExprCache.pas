// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       ScenarioExprCache
//  Purpose:    Remembers where each scenario's expressions are found, to speed up looking them up.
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

unit ScenarioExprCache;


interface

uses
  System.SysUtils, System.Generics.Collections, System.UITypes, vcl.graphics,
  Data.DB, nxdb;

type
  TScenarioTable = TnxTable;

  // What we cache when we find a non-empty expression row
  TScenarioExprHit = record
    Expr: string;
    FromScenarioID: Integer;
    FromRegionID: Integer;
  end;

  // Call once at app start (or lazily; the probe does this too)
procedure ScenarioExprCache_Init;
// Clear all cached hits/misses (e.g. after bulk data changes)
procedure ScenarioExprCache_Clear;
// Free dictionaries (e.g. at app shutdown)
procedure ScenarioExprCache_Free;

// Cached probe: looks up (B,V,R,S) using the current composite index
// Index must be (BranchID, VariableID, RegionID, ScenarioID) in that order.
function ScenarioExprCache_Probe(ScenarioData: TScenarioTable; ExprField: TField; BranchID, VariableID, RegionID, ScenarioID: Integer; out Expr: string; out FromScenarioID, FromRegionID: Integer): Boolean;
function ScenarioExprCache_GetHits: integer;
function ScenarioExprCache_GetMisses: integer;


// Optional: update a single key when you know it changed
procedure ScenarioExprCache_UpdateKey(BranchID, VariableID, RegionID, ScenarioID: Integer; const NewExpr: string);

// Optional: mark a single key as deleted/missing
procedure ScenarioExprCache_MarkDeleted(BranchID, VariableID, RegionID, ScenarioID: Integer);

implementation

uses
  leaputil;

var
  GHits: TDictionary<string, TScenarioExprHit>;
  GMisses: TDictionary<string, Boolean>;
//  MaxHitMiss: integer;



function MakeKey(B, V, R, S: Integer): string; inline;
begin
  Result := IntToStr(B) + '|' + IntToStr(V) + '|' + IntToStr(R) + '|' + IntToStr(S);
end;

function ScenarioExprCache_GetHits: integer;

begin
  result := GHits.Count;
end;

function ScenarioExprCache_GetMisses: integer;

begin
  result := GMisses.Count;
end;


procedure ScenarioExprCache_Init;


begin
  if GHits = nil then
    GHits := TDictionary<string, TScenarioExprHit>.Create;
  if GMisses = nil then
    GMisses := TDictionary<string, Boolean>.Create;
end;


procedure ScenarioExprCache_ClearMisses;


begin
  if (GMisses <> nil) then
    begin
      GMisses.Clear;
      Assert(GMisses.Count = 0);
    end;
end;

procedure ScenarioExprCache_ClearHits;

begin
  if (GHits <> nil) then
    begin
      GHits.Clear;
      Assert(GHits.Count = 0);
    end;
end;

procedure ScenarioExprCache_Clear;


begin
  ScenarioExprCache_ClearHits;
  ScenarioExprCache_ClearMisses;
end;

procedure ScenarioExprCache_Free;
begin
  FreeAndNil(GHits);
  FreeAndNil(GMisses);
end;

procedure ScenarioExprCache_UpdateKey(BranchID, VariableID, RegionID, ScenarioID: Integer; const NewExpr: string);
var
  Key: string;
  Hit: TScenarioExprHit;
begin
  Key := MakeKey(BranchID, VariableID, RegionID, ScenarioID);

  if GMisses <> nil then
    GMisses.Remove(Key);

  if NewExpr = '' then
    begin
      if GHits <> nil then
        GHits.Remove(Key);
      if GMisses <> nil then
        GMisses.AddOrSetValue(Key, True);
      Exit;
    end;
  Hit.Expr := NewExpr;
  Hit.FromScenarioID := ScenarioID;
  Hit.FromRegionID := RegionID;
  if GHits <> nil then
     GHits.AddOrSetValue(Key, Hit);
end;

procedure ScenarioExprCache_MarkDeleted(BranchID, VariableID, RegionID, ScenarioID: Integer);

var
  Key: string;

begin
  Key := MakeKey(BranchID, VariableID, RegionID, ScenarioID);
  if GHits <> nil then
    GHits.Remove(Key);
  if GMisses <> nil then
    GMisses.AddOrSetValue(Key, True);
end;

function ScenarioExprCache_Probe(ScenarioData: TScenarioTable; ExprField: TField; BranchID, VariableID, RegionID, ScenarioID: Integer; out Expr: string; out FromScenarioID, FromRegionID: Integer): Boolean;

var
  Key: string;
  Hit: TScenarioExprHit;

begin
  Key := MakeKey(BranchID, VariableID, RegionID, ScenarioID);

  // 1) Cached hit?
  if (GHits <> nil) and GHits.TryGetValue(Key, Hit) then
    begin
      Expr := Hit.Expr;
      FromScenarioID := Hit.FromScenarioID;
      FromRegionID := Hit.FromRegionID;
      Exit(True);
    end;

  // 2) Cached miss?
  if (GMisses <> nil) and GMisses.ContainsKey(Key) then
    Exit(False);

  // 3) Table probe – now we're on a concrete table type, so SetKey & IndexFields exist
  if ScenarioData.FindKey([BranchID, VariableID, RegionID, ScenarioID]) and (not ExprField.IsNull) then
    begin
      Expr := ExprField.AsString;
      if Expr <> '' then
        begin
          Hit.Expr := Expr;
          Hit.FromScenarioID := ScenarioID;
          Hit.FromRegionID := RegionID;
          if GHits <> nil then
            GHits.AddOrSetValue(Key, Hit);
          FromScenarioID := Hit.FromScenarioID;
          FromRegionID := Hit.FromRegionID;
          Exit(True);
        end;
    end;

  // 4) Record miss
  if GMisses <> nil then
      GMisses.AddOrSetValue(Key, True);
  Result := False;
end;

end.
