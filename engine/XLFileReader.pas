// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       XLFileReader
//  Purpose:    Reads linked Excel workbook data without starting Excel.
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

unit XLFileReader;

// Reads Excel workbooks straight from the file, without starting Excel.
//
// Used for READING ONLY: it is LEAP's built-in reader, used unless the setting ImportUsingExcel
// (Settings: Calculations) asks for Excel. Every export still goes through Excel.
//
// The answers are shaped like Excel's own over OLE -- CellValue like Range.Value, CellText like
// Range.Text, NameAddress like Names.Item(n).RefersTo -- so each caller keeps one set of checks
// and messages for both routes and only the reading itself differs.
//
// Workbooks are kept open in memory between reads (GetXLFileReader): an area with forty links to
// one workbook loads it once, not forty times. A workbook saved since it was loaded is loaded
// again. ReleaseXLFileReaders frees them all. CGH 2026-10-18
//
// This unit only DESCRIBES a reader and keeps the open ones. The reading itself is done with
// TMS FlexCel in XLFileReaderFlexCel.pas, which the LEAP program lists and which hands this unit
// a way to make readers (XLFileReaderFactory). LEAPCalc, the calculation program, does not list
// it and so does not need FlexCel: it never opens a workbook, because LEAP reads every linked
// range into the area's cache before a calculation starts. CGH 2026-11-26

interface

uses
  System.SysUtils, System.Variants, System.Generics.Collections;

type
  TXLFileReader = class
  protected
    FFileName: string;
    FFileAge: TDateTime;
  public
    constructor Create(const FileName: string);
    // The sheet that was active when the workbook was saved, as Excel's ActiveSheet on opening.
    function DefaultSheetName: string; virtual; abstract;
    // 1-based, or -1 when the workbook has no sheet of that name (case does not matter).
    function SheetIndex(const SheetName: string): integer; virtual; abstract;
    function SheetCount: integer; virtual; abstract;
    function SheetNameAt(const Sheet: integer): string; virtual; abstract;
    // As Excel's Range.Value: Unassigned for an empty cell, a Double, a string, a Boolean, or a
    // varError variant for an error value. A formula gives its result.
    function CellValue(const Sheet, Row, Col: integer): Variant; virtual; abstract;
    // As Excel's Range.Text: the value as displayed, with the cell's number format.
    function CellText(const Sheet, Row, Col: integer): string; virtual; abstract;
    // As Names.Item(RangeName).RefersTo, e.g. "=Values!$A$3:$B$4". A name stored for the whole
    // workbook is preferred to one stored on a sheet. False when there is no such name.
    function NameAddress(const RangeName: string; out Address: string): boolean; virtual; abstract;
    // The workbook's own names, without Excel's built-in ones such as Print_Area.
    function NameCount: integer; virtual; abstract;
    function NameAt(const Index: integer; out RangeName, Address: string): boolean; virtual; abstract;
    property FileName: string read FFileName;
  end;

  TXLFileReaderFactory = function(const FileName: string): TXLFileReader;

var
  // Makes a reader for a workbook, raising an exception when it cannot be opened. Set by
  // XLFileReaderFlexCel when the LEAP program starts; nil in LEAPCalc.
  XLFileReaderFactory: TXLFileReaderFactory = nil;

// A new reader that the caller owns and frees. Raises an exception when the workbook cannot be
// opened, or when this program has no reader.
function CreateXLFileReader(const FileName: string): TXLFileReader;
// The reader for FileName, from memory when the file has not changed since it was loaded.
// FileName must be a full path. On failure ErrMess holds the reason as the reader gave it.
function GetXLFileReader(const FileName: string; out Reader: TXLFileReader; out ErrMess: string): boolean;
procedure ReleaseXLFileReaders;

implementation

var
  Readers: TObjectDictionary<string, TXLFileReader> = nil;

function _FileAge(const FileName: string): TDateTime;
begin
  if not FileAge(FileName, result) then
    result := 0;
end;

constructor TXLFileReader.Create(const FileName: string);
begin
  inherited Create;
  FFileName := FileName;
  FFileAge := _FileAge(FileName);
end;

function CreateXLFileReader(const FileName: string): TXLFileReader;
begin
  if not Assigned(XLFileReaderFactory) then
    raise Exception.Create('This program cannot read Excel workbooks itself.');
  result := XLFileReaderFactory(FileName);
end;

function GetXLFileReader(const FileName: string; out Reader: TXLFileReader; out ErrMess: string): boolean;
var
  Key: string;
begin
  result := false;
  Reader := nil;
  ErrMess := '';
  if Readers = nil then
    Readers := TObjectDictionary<string, TXLFileReader>.Create([doOwnsValues]);
  Key := LowerCase(Trim(FileName));
  if Readers.TryGetValue(Key, Reader) then
    begin
      if Reader.FFileAge = _FileAge(FileName) then
        exit(true);
      Readers.Remove(Key); // saved since it was loaded: load it again
      Reader := nil;
    end;
  try
    Reader := CreateXLFileReader(FileName);
    Readers.Add(Key, Reader);
    result := true;
  except
    on E: Exception do
      begin
        Reader := nil;
        ErrMess := Trim(E.Message);
      end;
  end;
end;

procedure ReleaseXLFileReaders;
begin
  if Readers <> nil then
    Readers.Clear;
end;

initialization

finalization
  FreeAndNil(Readers);

end.
