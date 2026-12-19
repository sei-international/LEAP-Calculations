// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       FunctionParser
//  Purpose:    Finds function calls and their parameters in the stored form of an expression.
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

unit FunctionParser;

interface

uses
  System.SysUtils, System.RegularExpressions, System.Generics.Collections;

type
  TFFunc = record
    Code: Integer;          // the XXX part in @FXXX(...)
    Params: TArray<Int64>;  // parsed integer parameters
  end;

/// <summary>
///   Parse all occurrences of @FXXX(param1, param2, ...) in Text and return them.
///   Matches tolerate whitespace; XXX must be exactly 3 digits; params are integers (± allowed).
///   Returns an array (possibly empty) of TFFunc records.
/// </summary>
///
function ParseFFuncs(const Text: string): TArray<TFFunc>;

implementation

function ParseFFuncs(const Text: string): TArray<TFFunc>;

const
  // @F123(1,  -2 , +3)  ; params may be empty: @F123()
  // Captures:
  //   (1) = XXX (3 digits)
  //   (2) = full params string (possibly empty)
  //
  // Notes:
  //  - The inner param group allows zero or more integers separated by commas, with optional spaces.
  //  - If you want to require at least one param, change the inner *? to + and remove the outer ?.
  //
  // Explanation:
  //  @F           literal
  //  (\d{3})      group 1: 3 digits for the function code
  //  \(           opening parenthesis
  //  \s*          optional space
  //  (            group 2 start: the whole params blob
  //    (?:[+\-]?\d+\s*(?:,\s*[+\-]?\d+\s*)*)?   zero or more comma-separated integers
  //  )
  //  \)           closing parenthesis
  //
  PATTERN = '@F(\d{3})\(\s*((?:[+\-]?\d+\s*(?:,\s*[+\-]?\d+\s*)*)?)\)';
var
  Rx: TRegEx;
  Matches: TMatchCollection;
  M: TMatch;
  Results: TList<TFFunc>;
  ParamsStr: string;
  Pieces: TArray<string>;
  P: string;
  Parsed: Int64;
  FuncItem: TFFunc;
begin
  Rx := TRegEx.Create(PATTERN, [roIgnoreCase]); // case-insensitive just in case
  Matches := Rx.Matches(Text);
  Results := TList<TFFunc>.Create;
  try
    for M in Matches do
    begin
      FuncItem.Code := StrToInt(M.Groups[1].Value); // XXX

      ParamsStr := M.Groups[2].Value.Trim;
      if ParamsStr = '' then
      begin
        // No parameters
        FuncItem.Params := nil;
      end
      else
      begin
        // Split on commas with optional surrounding whitespace
        Pieces := TRegEx.Split(ParamsStr, '\s*,\s*');
        SetLength(FuncItem.Params, Length(Pieces));
        for var i := 0 to High(Pieces) do
        begin
          P := Pieces[i].Trim;
          // TryStrToInt64 keeps it safe; the regex should guarantee numeric, but this avoids surprises
          if not TryStrToInt64(P, Parsed) then
            raise EConvertError.CreateFmt('Invalid integer parameter "%s" in "%s".', [P, M.Value]);
          FuncItem.Params[i] := Parsed;
        end;
      end;

      Results.Add(FuncItem);
    end;

    Result := Results.ToArray;
  finally
    Results.Free;
  end;
end;

end.

