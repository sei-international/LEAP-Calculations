// LEAP: Low Emissions Analysis Platform. Calculation engine (LEAPCalc).
// https://leap.sei.org
// Author: Charles Heaps (leap@sei.org)
// Copyright (c) Stockholm Environment Institute
//
// Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in
// compliance with the License. You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software distributed under the License is
// distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and limitations under the License.

unit SEInxTable;

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, Dialogs,  db, nxdb, Variants;

type
  TSEInxTable = class(TnxTable)
  private
    { Private declarations }
    FChanged: boolean;
    FFlushChanges: boolean;
    FIgnoreIfChanged: boolean; // when checking if any data files have changed, ignore this table
    FTableID: integer;
    function FirstStringFromList(s: string): string;
    function NextStringsFromList(s: string): string;
  protected
    { Protected declarations }
  public
    { Public declarations }
    procedure SetActive(Value: Boolean); override;
    procedure Post; override;
    procedure Delete;
    function Replace(varName: string; varValue: variant): boolean; overload;
    function Replace(cFields: string; Values: array of variant): boolean; overload;
    procedure DeleteForKey(KeyFields: variant; Keyvalues: variant);
    procedure NullForKey(KeyFields: variant; Keyvalues: variant; varName: string);
    procedure ReplaceAll(varName: string; varValue: variant);
    property Changed: boolean read FChanged write FChanged default False;
    constructor Create(AOwner: TComponent); override;
    function ReplaceForKey(KeyFields: variant; Keyvalues: variant; varName: string; varValue: variant): boolean; overload;
    function ReplaceForKey(KeyFields: variant; Keyvalues: variant; cFields: string; Values: array of variant): boolean; overload;
    procedure InsertAndPopulate(cFields: string; Values: variant);
    function GetMaxValue(cFieldName: string): integer;
  published
    { Published declarations }
    property IgnoreIfChanged: boolean read FIgnoreIfChanged write FIgnoreIfChanged default False;
    property TableID: integer read FTableID write FTableID default 0;
    property FlushChanges: boolean read FFlushChanges write FFlushChanges default True;
  end;
  EInconsistentParametersException = class(Exception);

var
  IgnoreChanges: boolean;


procedure Register;

implementation


procedure Register;
begin
  RegisterComponents('SEInx', [TSEInxTable]);
end;

constructor TSEInxTable.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  AutoCalcFields := False;
  IgnoreChanges := false;
end;

procedure TSEInxTable.SetActive(Value: Boolean);

begin
  if active and (not value) then
    CheckBrowseMode;
  inherited SetActive(Value);
end;

procedure TSEInxTable.Delete;
begin
  inherited Delete;
  if not IgnoreChanges then
    FChanged := True;
end;


procedure TSEInxTable.Post;
begin
  inherited Post;
  if not IgnoreChanges then
    FChanged := True;
end;

procedure TSEInxTable.DeleteForKey(KeyFields: variant; Keyvalues: variant);
begin
  Assert(not filtered, Format('TSEInxTable.ReplaceForKey: Table %s is filtered: %s', [TableName, Filter]));
  while Locate(Keyfields, KeyValues, []) do
    Delete;
end;

procedure TSEInxTable.NullForKey(KeyFields: variant; Keyvalues: variant; varName: string);
begin
  Assert(not filtered, Format('TSEInxTable.ReplaceForKey: Table %s is filtered: %s', [TableName, Filter]));
  if Locate(Keyfields, KeyValues, []) then
    begin
      edit;
      FieldByName(VarName).Clear;
      checkbrowsemode;
    end;
end;


function TSEInxTable.ReplaceForKey(KeyFields: variant; Keyvalues: variant; varName: string; varValue: variant): boolean;
begin
  Assert(not filtered, Format('TSEInxTable.ReplaceForKey: Table %s is filtered: %s', [TableName, Filter]));
  //NB: will change record pointer so use with care
  if not Locate(Keyfields, KeyValues, []) then
    InsertAndPopulate(Keyfields, KeyValues);
  result := Replace(varName, varValue)
end;

function TSEInxTable.ReplaceForKey(KeyFields: variant; Keyvalues: variant; cFields: string; Values: array of variant): boolean;
begin
  Assert(not filtered, Format('TSEInxTable.ReplaceForKey: Table %s is filtered: %s', [TableName, Filter]));
  //NB: will change record pointer so use with care
  if not Locate(Keyfields, KeyValues, []) then
    InsertAndPopulate(Keyfields, KeyValues);
  result := Replace(cFields, Values)
end;


procedure TSEInxTable.InsertAndPopulate(cFields: string; Values: variant);
// Add a new record and populate the named fields with their values
// Assume the key fields are specified and will be unique
// e.g., MasterStructure.InsertAndPopulate('BranchID, Name, BranchLevel', [132, 'Industry', 1])
begin
  Insert;
  Replace(cFields, Values);
  Post;
end;

function TSEInxTable.Replace(cFields: string; Values: array of variant): boolean;

// Replace multiple fields
// e.g., MasterStructure.Replace('BranchID, Name, BranchLevel', [132, 'Industry', 1])
var
  i, n: integer;
  fieldName: string;
  initState: TDataSetState;

begin
  initState := State;
  Result := false; // only post if something changed

  case initState of
    dsBrowse: inherited Edit;
  end;

  i := 0;
  n := Length(Values);

  while (cFields <> '') do
    begin
      if i >= n then
        raise EInconsistentParametersException.Create('TSEInxTable.Replace: More fields names than values');
      fieldName := FirstStringFromList(cFields);
      Result := Replace(FieldName, Values[i]) or Result;
      cFields := NextStringsFromList(cFields);
      Inc(i);
    end;

  if (cFields = '') and (i < n) then
    raise EInconsistentParametersException.Create('TSEInxTable.Replace: More values than fields names');

  if Result then
    case initState of
      dsBrowse: Post;
    end
  else if initState = dsBrowse then
    Cancel;
end;

function TSEInxTable.Replace(varName: string; varValue: variant): boolean;
// Only change if varValue is different
// Leave table in same state as found it (edit vs. browse)
var
  initState: TDataSetState;
begin
  Result := false; // only post if something changed
  if (State = dsInsert) or (FieldByName(varName).isNull) or (FieldValues[varName] <> varValue) then
    begin
      initState := State;

      case initState of
        dsBrowse: inherited Edit;
      end;

      FieldValues[varName] := varValue;

      case initState of
        dsBrowse: Post;
      end;

      Result := true; // only post if something changed

//not needed--post will do it    FChanged := True;
    // also set global flag to indicate that at least one table has changed
    // or maybe this could be a property of the table?
    // dataChanged := true;

 { States:
 dsInactive	Dataset is closed, so its data is unavailable.
 dsBrowse	Data can be viewed, but not changed. This is the default state of an open dataset.
 dsEdit	Active record can be modified.
 dsInsert	The active record is a newly inserted buffer that has not been posted. This record can be modified and then either posted or discarded.
 dsSetKey	TTable and TClientDataSet only. Record searching is enabled, or a SetRange operation is under way. A restricted set of data can be viewed, and no data can be edited or inserted.

 dsCalcFields	An OnCalcFields event is in progress. Noncalculated fields cannot be edited, and new records cannot be inserted.
 dsFilter	An OnFilterRecord event is in progress. A restricted set of data can be viewed. No data can edited or inserted.
 dsNewValue	Temporary state used internally to indicate that a field component’s NewValue property is being accessed.
 dsOldValue	Temporary state used internally to indicate that a field component’s OldValue property is being accessed.

 dsCurValue	Temporary state used internally to indicate that a field component’s CurValue property is being accessed.
 dsBlockRead	Data-aware controls are not updated and events are not triggered when the cursor moves (Next is called).
 dsInternalCalc	Temporary state used internally to indicate that values need to be calculated for a field that has a FieldKind of fkInternalCalc.
 dsOpening	DataSet is in the process of opening but has not finished. This state occurs when the dataset is opened for asynchronous fetching.
 }
    end;
end;

procedure TSEInxTable.ReplaceAll(varName: string; varValue: variant);
// Only change if varValue is different
// Leave table in same state as found it (edit vs. browse)
var
  SavePlace: TBookmark;
begin
  SavePlace := GetBookmark;
  try
    First;
    while not Eof do
      begin
        if (FieldValues[varName] = Null) or (FieldValues[varName] <> varValue) then begin
            inherited Edit;
            FieldValues[varName] := varValue;
            Post;
          end;
        Next;
      end;
  finally
    GotoBookmark(SavePlace);
    FreeBookmark(SavePlace);
  end;
//not needed--post will do it  FChanged := True;
end;

function TSEInxTable.FirstStringFromList(s: string): string;
// return the 1st word from s, delimited by comma
// e.g,. FirstStringFromList('a,b,c') --> 'a'
const
  delimeter = ';';
var
  p: integer;
begin
  p := Pos(delimeter, s);

  if p = 0 then
    result := trim(s)
  else
    result := trim(Copy(s, 1, p - 1));
end;

function TSEInxTable.NextStringsFromList(s: string): string;
// return all but the 1st word from s, delimited by comma
// e.g,. NextStringsFromList('a,b,c') --> 'b,c'
const
  delimeter = ';';
var
  p: integer;
begin
  p := Pos(delimeter, s);

  if p = 0 then
    result := ''
  else
    result := trim(Copy(s, p + 1, Length(s)));
end;

function TSEInxTable.GetMaxValue(cFieldName: string): integer;
// find the maximum value of field--assume all positive integers
var
  SavePlace: TBookmark;
  nMax: integer;
begin
  SavePlace := GetBookmark;
  nMax := 0;
  try
    First;
    while not Eof do begin
        if (FieldByName(cFieldName).AsInteger > nMax) then
          nMax := FieldByName(cFieldName).AsInteger;
        Next;
      end;
  finally
    GotoBookmark(SavePlace);
    FreeBookmark(SavePlace);
  end;
  result := nMax;
end;

end.

