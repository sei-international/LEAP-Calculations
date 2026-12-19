(* ***** BEGIN LICENSE BLOCK *****
 * Version: MPL 1.1
 *
 * The contents of this file are subject to the Mozilla Public License Version
 * 1.1 (the "License"); you may not use this file except in compliance with
 * the License. You may obtain a copy of the License at
 * http://www.mozilla.org/MPL/
 *
 * Software distributed under the License is distributed on an "AS IS" basis,
 * WITHOUT WARRANTY OF ANY KIND, either express or implied. See the License
 * for the specific language governing rights and limitations under the
 * License.
 *
 * The Original Code is TurboPower SysTools
 *
 * The Initial Developer of the Original Code is
 * TurboPower Software
 *
 * Portions created by the Initial Developer are Copyright (C) 1996-2002
 * the Initial Developer. All Rights Reserved.
 *
 * Contributor(s):
 *   Stockholm Environment Institute (Charles Heaps): the expression evaluator
 *   as changed and extended for LEAP.
 *
 * ***** END LICENSE BLOCK ***** *)

{ ********************************************************* }
{ *  From SysTools: StExpr.pas (expression evaluator)      * }
{ ********************************************************* }
{$I STDEFINE.INC}
{$IFNDEF WIN32}
{$C MOVEABLE,DEMANDLOAD,DISCARDABLE}
{$ENDIF}
{ !!.01 }{ TStExpressionLEAP component added }

unit StExprLEAP;
{ -Expression evaluator component }

interface

uses
{$IFDEF WIN32} Windows, {$ELSE} WinTypes, WinProcs, {$ENDIF}
  Classes, Messages, SysUtils,
  Math, StConst, StBase, gnugettext, Generics.Collections;

type
  { TStFloat = Double; }{ TStFloat is defined in StBase }{ !!.02 }
  { .Z+ }
  PStFloat = ^TStFloat;
  PString = ^string;
  { .Z- }

const
  LogicalFalse = 0;
  LogicalTrue = 1;
{$I ExpQuoteDef.inc}

type
  { LEAP user-defined functions with up to 3 parameters }
  TStLEAPFunction0Param = function(BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction1Param = function(Value1: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction2Param = function(Value1, Value2: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction3Param = function(Value1, Value2, Value3: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction4Param = function(Value1, Value2, Value3, Value4: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction5Param = function(Value1, Value2, Value3, Value4, Value5: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction6param = function(Value1, Value2, Value3, Value4, Value5, Value6: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction7param = function(Value1, Value2, Value3, Value4, Value5, Value6, Value7: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction8param = function(Value1, Value2, Value3, Value4, Value5, Value6, Value7, Value8: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction9param = function(Value1, Value2, Value3, Value4, Value5, Value6, Value7, Value8, Value9: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction10param = function(Value1, Value2, Value3, Value4, Value5, Value6, Value7, Value8, Value9, Value10: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction11param = function(Value1, Value2, Value3, Value4, Value5, Value6, Value7, Value8, Value9, Value10, Value11: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction12param = function(Value1, Value2, Value3, Value4, Value5, Value6, Value7, Value8, Value9, Value10, Value11, Value12: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction13param = function(Value1, Value2, Value3, Value4, Value5, Value6, Value7, Value8, Value9, Value10, Value11, Value12, Value13: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;

  TStLEAPFunction1StrParam = function(Value1: string; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction2StrParam = function(Value1, Value2: string; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;
  TStLEAPFunction3StrParam = function(Value1, Value2, Value3: string; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat;

  { user-defined functions with up to 3 parameters }
  TStFunction0Param = function: TStFloat;
  TStFunction1Param = function(const Value1: TStFloat): TStFloat;
  TStFunction2Param = function(const Value1, Value2: TStFloat): TStFloat;
  TStFunction3Param = function(const Value1, Value2, Value3: TStFloat): TStFloat;
  TStFunction4Param = function(const Value1, Value2, Value3, Value4: TStFloat): TStFloat;
  TStFunction5Param = function(const Value1, Value2, Value3, Value4, Value5: TStFloat): TStFloat;
  TStFunction6param = function(const Value1, Value2, Value3, Value4, Value5, Value6: TStFloat): TStFloat;

  { user-defined methods with up to 3 parameters }
  TStLEAPMethod0Param = function(BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat of object;
  TStLEAPMethod1Param = function(Value1: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat of object;
  TStLEAPMethod2Param = function(Value1, Value2: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat of object;
  TStLEAPMethod3Param = function(Value1, Value2, Value3: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat of object;
  TStLEAPMethod4Param = function(Value1, Value2, Value3, Value4: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat of object;
  TStLEAPMethod5Param = function(Value1, Value2, Value3, Value4, Value5: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat of object;
  TStLEAPMethod6param = function(Value1, Value2, Value3, Value4, Value5, Value6: TStFloat; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat of object;

  TStLEAPMethod1StrParam = function(Value1: string; BranchID, VarID, RegionID, ScenarioID, YearID: Integer): TStFloat of object;

  { user-defined methods with up to 3 parameters }
  TStMethod0Param = function: TStFloat of object;
  TStMethod1Param = function(Value1: TStFloat): TStFloat of object;
  TStMethod2Param = function(Value1, Value2: TStFloat): TStFloat of object;
  TStMethod3Param = function(Value1, Value2, Value3: TStFloat): TStFloat of object;

  { !!.04 }
  TStGetIdentValueEvent = procedure(Sender: TObject; const Identifier: string; var Value: TStFloat) of object;

  { .Z+ }
  { tokens }
  TStToken = (ssStart, ssInIdent, ssInQuote, ssInNum, ssInSign, ssInExp, ssEol, ssNum, ssIdent, ssLPar, ssRPar, ssComma, ssPlus, ssMinus, ssTimes, ssDiv, ssEqual, ssLessThan, ssGreaterThan, ssQuote, ssPower, ssLessThanorEqual, ssGreaterThanorEqual, ssNotEqual, ssAnd, ssOr, ssNot, ssXor);
  { .Z- }

type
  PStIdentRec = ^TStIdentRec;
  TValidIdentsDictionary = Generics.Collections.TDictionary<string, PStIdentRec>; // key is where clause, value is list of valid vars (both built-in and user-defined)

  { a double-variant record - wow - confusing maybe, but it saves space }
  TStIdentRec = record
    Name: string;
    Kind: (ikConstant, ikVariable, ikFunction, ikMethod, ikLEAPFunction, ikLEAPMethod, ikLEAPStrMethod, ikLEAPStrFunction);
    case Byte of
      0:
        (Value: TStFloat);
      1:
        (VarAddr: PStFloat);
      2:
        (PCount: Integer;
          case Byte of
            0: (Func0Addr: TStFunction0Param);
            1: (Func1Addr: TStFunction1Param);
            2: (Func2Addr: TStFunction2Param);
            3: (Func3Addr: TStFunction3Param);
            4: (Func4Addr: TStFunction4Param);
            5: (Func5Addr: TStFunction5Param);
            6: (Meth0Addr: TStMethod0Param);
            7: (Meth1Addr: TStMethod1Param);
            8: (Meth2Addr: TStMethod2Param);
            9: (Meth3Addr: TStMethod3Param);
            10: (LEAPFunc0Addr: TStLEAPFunction0Param);
            11: (LEAPFunc1Addr: TStLEAPFunction1Param);
            12: (LEAPFunc2Addr: TStLEAPFunction2Param);
            13: (LEAPFunc3Addr: TStLEAPFunction3Param);
            14: (LEAPFunc4Addr: TStLEAPFunction4Param);
            15: (LEAPFunc5Addr: TStLEAPFunction5Param);
            16: (LEAPFunc6Addr: TStLEAPFunction6param);
            17: (LEAPFunc7Addr: TStLEAPFunction7param);
            18: (LEAPFunc8Addr: TStLEAPFunction8param);
            19: (LEAPFunc9Addr: TStLEAPFunction9param);
            20: (LEAPFunc10Addr: TStLEAPFunction10param);
            21: (LEAPFunc11Addr: TStLEAPFunction11param);
            22: (LEAPFunc12Addr: TStLEAPFunction12param);
            23: (LEAPFunc13Addr: TStLEAPFunction13param);
            24: (LEAPMeth0Addr: TStLEAPMethod0Param);
            25: (LEAPMeth1Addr: TStLEAPMethod1Param);
            26: (LEAPMeth2Addr: TStLEAPMethod2Param);
            27: (LEAPMeth3Addr: TStLEAPMethod3Param);
            28: (LEAPMeth4Addr: TStLEAPMethod4Param);
            29: (LEAPMeth5Addr: TStLEAPMethod5Param);
            30: (LEAPMeth6Addr: TStLEAPMethod6param);
            31: (LEAPMeth1StrAddr: TStLEAPMethod1StrParam);
            32: (LEAPFunc1StrAddr: TStLEAPFunction1StrParam);
            33: (LEAPFunc2StrAddr: TStLEAPFunction2StrParam);
            34: (Func6Addr: TStFunction6param);
            35: (LEAPFunc3StrAddr: TStLEAPFunction3StrParam);)
  end;

type
  // One token of an expression as GetTokenScan left it, plus the state that follows it. Scanning
  // depends only on the expression text and the position, so the same text always gives the same
  // tokens. CGH 2026-11-04
  TStCachedToken = record
    Token: TStToken;
    Str: string;
    ErrorPos, NextPos: Integer;
    NextChar: Char;
    HasNum: Boolean;
    NumVal: TStFloat;
  end;

  TStTokenList = class
    Tokens: array of TStCachedToken;
    Count: Integer;
  end;

  TStExpressionLEAP = class(TStComponent)

  private
    { .Z+ }
  protected { private }
    eIdentList: TValidIdentsDictionary;
    { property variables }
    FAllowEqual: Boolean;
    FLastError: Integer;
    FErrorPos: Integer;
    FExpression: string;

    // The following added by JGS 12/13/1999
    FBranchID: Integer;
    FVarID: Integer;
    FRegionID: Integer;
    FScenarioID: Integer;
    FcalcYear: Integer;
    // End of addition

    { event variables }
    FOnAddIdentifier: TNotifyEvent;
    FOnGetIdentValue: TStGetIdentValueEvent; { !!.04 }

    { internal variables }
    eBusyFlag: Boolean;
    eCurChar: Char;
    eExprPos: Integer;
    eStack: TList;
    eToken: TStToken;
    eTokenStr: string;
    FTokExpr: string;        // the expression FTokList belongs to; held so the pointer test is sound
    FTokList: TStTokenList;  // nil: scan as usual
    FTokGeneration: Integer;
    FTokIx: Integer;         // next token to replay
    lhs, rhs: TStFloat;

    { property methods }
    function GetAsInteger: Integer;
    function GetAsString: string;

    { ident list routines }
    function FindIdent(const iName: string; var iData: PStIdentRec): Boolean;

    { stack routines }
    procedure StackClear;
    function StackCount: Integer;
    procedure StackPush(const Value: TStFloat);
    function StackPeek: TStFloat;
    function StackPop: TStFloat;
    function StackEmpty: Boolean;
    function StackStrPop: string;
    procedure StackStrPush(const Value: string);

    procedure DoOnAddIdentifier;
    procedure GetBase;
    { -base: unsigned_num | (expression) | sign factor | func_call }
    procedure GetLogical;

    procedure GetExpression;
    { -expression: term | expression+term | expression-term implemented as loop }
    procedure GetFactor;
    { -factor: base | base^factor }
    procedure GetFunction;
    { -func_call: identifier | identifier(params) }
    procedure GetParams(N: Integer);
    { -params: expression | params,expression }
    procedure GetStrParams(N: Integer);
    procedure GetTerm;
    { -term: factor | term*factor | term/factor implemented as loop }
    procedure GetToken;
    { -return the next token string in eTokenStr and type in eToken }
    procedure GetTokenScan;
    { -read the next token from the expression text }
    procedure UseTokenList;
    function PopOperand: TStFloat;
    { -remove top operand value from stack }
    function PopStrOperand: string;
    procedure RaiseExprError(const Code, Column: Integer; const ExtraText: string = '');
    { -generate an expression exception }

  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { .Z- }

    function AnalyzeExpression: TStFloat;
    procedure AddIdent(const IR: PStIdentRec);
    procedure AddConstant(const iName: string; const Value: TStFloat);
    procedure ChangeConstant(const iName: string; const Value: TStFloat);

    procedure AddLEAPFunction0Param(const Name: string; FunctionAddr: TStLEAPFunction0Param);
    procedure AddLEAPFunction1Param(const Name: string; FunctionAddr: TStLEAPFunction1Param);
    procedure AddLEAPFunction2Param(const Name: string; FunctionAddr: TStLEAPFunction2Param);
    procedure AddLEAPFunction3Param(const Name: string; FunctionAddr: TStLEAPFunction3Param);
    procedure AddLEAPFunction4Param(const Name: string; FunctionAddr: TStLEAPFunction4Param);
    procedure AddLEAPFunction5Param(const Name: string; FunctionAddr: TStLEAPFunction5Param);
    procedure AddLEAPFunction6param(const Name: string; FunctionAddr: TStLEAPFunction6param);
    procedure AddLEAPFunction7param(const Name: string; FunctionAddr: TStLEAPFunction7param);
    procedure AddLEAPFunction8param(const Name: string; FunctionAddr: TStLEAPFunction8param);
    procedure AddLEAPFunction9param(const Name: string; FunctionAddr: TStLEAPFunction9param);
    procedure AddLEAPFunction10param(const Name: string; FunctionAddr: TStLEAPFunction10param);
    procedure AddLEAPFunction11param(const Name: string; FunctionAddr: TStLEAPFunction11param);
    procedure AddLEAPFunction12param(const Name: string; FunctionAddr: TStLEAPFunction12param);
    procedure AddLEAPFunction13param(const Name: string; FunctionAddr: TStLEAPFunction13param);

    procedure AddFunction0Param(const Name: string; FunctionAddr: TStFunction0Param);
    procedure AddFunction1Param(const Name: string; FunctionAddr: TStFunction1Param);
    procedure AddFunction2Param(const Name: string; FunctionAddr: TStFunction2Param);
    procedure AddFunction3Param(const Name: string; FunctionAddr: TStFunction3Param);
    procedure AddFunction4Param(const Name: string; FunctionAddr: TStFunction4Param);
    procedure AddFunction5Param(const Name: string; FunctionAddr: TStFunction5Param);
    procedure AddFunction6Param(const Name: string; FunctionAddr: TStFunction6param);

    procedure AddLEAPFunction1StrParam(const Name: string; FunctionAddr: TStLEAPFunction1StrParam);
    procedure AddLEAPFunction2StrParam(const Name: string; FunctionAddr: TStLEAPFunction2StrParam);
    procedure AddLEAPFunction3StrParam(const Name: string; FunctionAddr: TStLEAPFunction3StrParam);

    procedure AddLEAPInternalFunctions;
    procedure AddLEAPMethod0Param(const Name: string; MethodAddr: TStLEAPMethod0Param);
    procedure AddLEAPMethod1Param(const Name: string; MethodAddr: TStLEAPMethod1Param);
    procedure AddLEAPMethod2Param(const Name: string; MethodAddr: TStLEAPMethod2Param);
    procedure AddLEAPMethod3Param(const Name: string; MethodAddr: TStLEAPMethod3Param);
    procedure AddLEAPMethod4Param(const Name: string; MethodAddr: TStLEAPMethod4Param);
    procedure AddLEAPMethod5Param(const Name: string; MethodAddr: TStLEAPMethod5Param);
    procedure AddLEAPMethod6param(const Name: string; MethodAddr: TStLEAPMethod6param);

    procedure AddLEAPMethod1StrParam(const Name: string; MethodAddr: TStLEAPMethod1StrParam);
    procedure AddMethod0Param(const Name: string; MethodAddr: TStMethod0Param);
    procedure AddMethod1Param(const Name: string; MethodAddr: TStMethod1Param);
    procedure AddMethod2Param(const Name: string; MethodAddr: TStMethod2Param);
    procedure AddMethod3Param(const Name: string; MethodAddr: TStMethod3Param);
    procedure AddVariable(const Name: string; VariableAddr: PStFloat);
    procedure ClearIdentifiers;
    // procedure GetIdentList(S: TStrings);
    procedure RemoveIdentifier(const Name: string);

    { public properties }
    property AsInteger: Integer read GetAsInteger;
    property AsFloat: TStFloat read AnalyzeExpression;
    property AsString: string read GetAsString;
    property ErrorPosition: Integer read FErrorPos;
    property Expression: string read FExpression write FExpression;
    property LastError: Integer read FLastError;

    // The following added by JGS 12/13/1999
    property BranchID: Integer read FBranchID write FBranchID;
    property VarID: Integer read FVarID write FVarID;
    property RegionID: Integer read FRegionID write FRegionID;
    property ScenarioID: Integer read FScenarioID write FScenarioID;
    property YearID: Integer read FcalcYear write FcalcYear;
    // End of addition

  published
    property AllowEqual: Boolean read FAllowEqual write FAllowEqual default True;

    property OnAddIdentifier: TNotifyEvent read FOnAddIdentifier write FOnAddIdentifier;
    property OnGetIdentValue: TStGetIdentValueEvent { !!.04 }
      read FOnGetIdentValue write FOnGetIdentValue;
  end;

type
  TStExprErrorEvent = procedure(Sender: TObject; ErrorNumber: LongInt; const ErrorStr: string) of object;

// CGH 2026-11-26: TStExpressionLEAPEdit (an edit box that evaluates what is typed) removed. LEAP never used
// CGH: it, and it was the only thing here that needed the screen library.

function AnalyzeExpr(const Expr: string): Double;
{ -Compute the arithmetic expression Expr and return the result }

implementation

// CGH 2026-08-09: Phase 0 parse instrumentation. A separate uses clause because
// the one below is inside {$IFDEF TRIALRUN} and is not compiled.
uses
  CalcProfile,
  Stochastic; // CurrentStrFnExpression / CurrentStrFnPosition: the call site Vary keys its draw on. CGH 2026-10-25

{$IFDEF TRIALRUN}

uses
{$IFDEF Win32} Registry, {$ELSE} Ver, {$ENDIF}
  
  IniFiles,
  ShellAPI,
  StTrial;
{$I TRIAL00.INC} { FIX }
{$I TRIAL01.INC} { CAB }
{$I TRIAL02.INC} { CC }
{$I TRIAL03.INC} { VC }
{$I TRIAL04.INC} { TCC }
{$I TRIAL05.INC} { TVC }
{$I TRIAL06.INC} { TCCVC }
{$ENDIF}

const
  Alpha = ['A' .. 'Z', 'a' .. 'z', '_'];
  Numeric = ['0' .. '9', '.'];
  AlphaNumeric = Alpha + ['0' .. '9'];

  Operators: array [ssLPar .. ssPower] of Char = '(),+-*/=<>''^';

  { routine for backward compatibility }

function AnalyzeExpr(const Expr: string): Double;
begin
  with TStExpressionLEAP.Create(nil) do
    try
      Expression := Expr;
      Result := AnalyzeExpression;
    finally
      Free;
    end;
end;

{ *** function definitions *** }

function TokenToString(eToken: TStToken): string;

begin
  case eToken of
    ssStart:
      Result := '';
    ssLPar:
      Result := '(';
    ssRPar:
      Result := ')';
    ssComma:
      Result := ',';
    ssPlus:
      Result := '+';
    ssMinus:
      Result := '-';
    ssTimes:
      Result := '*';
    ssDiv:
      Result := '/';
    ssEqual:
      Result := '=';
    ssLessThan:
      Result := '<';
    ssGreaterThan:
      Result := '>';
    ssGreaterThanorEqual:
      Result := '>=';
    ssLessThanorEqual:
      Result := '<=';
    ssNotEqual:
      Result := '<>';
    ssPower:
      Result := '^';
    ssAnd:
      Result := 'and';
    ssXor:
      Result := 'xor';
    ssOr:
      Result := 'or';
    ssNot:
      Result := 'not';
  else
    Result := '';
  end;
end;

function _Abs(const Value: TStFloat): TStFloat;
begin
  Result := Abs(Value);
end;

function _Exp(const Value: TStFloat): TStFloat;
begin
  Result := Exp(Value);
end;

function _Frac(const Value: TStFloat): TStFloat;
begin
  Result := Frac(Value);
end;

function _Power(const Base, Exponent: TStFloat): TStFloat;
begin
  if (Base < 0) and ((Exponent < 1) or (Exponent > MaxInt)) then
    Result := 0
  else
    Result := Power(Base, Exponent);
end;

function _Int(const Value: TStFloat): TStFloat;
begin
  Result := Int(Value);
end;

function _Trunc(const Value: TStFloat): TStFloat;
begin
  Result := Trunc(Value);
end;

function _Pi: TStFloat;
begin
  Result := Pi;
end;

function _Round(const Value: TStFloat): TStFloat;
begin
  Result := Round(Value);
end;

function _Sign(const Value: TStFloat): TStFloat;
begin
  Result := Math.Sign(Value);
end;

function _PresentValue(const Rate, NPeriods, Payment, FutureValue, PaymentTime: TStFloat): TStFloat;

var
  PTime: TPaymentTime;

begin
  if Trunc(PaymentTime) = 0 then
    PTime := ptStartOfPeriod
  else
    PTime := ptEndOfPeriod;
  Result := PresentValue(Rate, Trunc(NPeriods), Payment, FutureValue, PTime);
end;

function _InterestRate(const NPeriods, Payment, PresentValue, FutureValue, PaymentTime: TStFloat): TStFloat;

var
  PTime: TPaymentTime;

begin
  if Trunc(PaymentTime) = 0 then
    PTime := ptStartOfPeriod
  else
    PTime := ptEndOfPeriod;
  Result := InterestRate(Trunc(NPeriods), Payment, PresentValue, FutureValue, PTime);
end;

function _Payment(const Rate, NPeriods, PresentValue, FutureValue, PaymentTime: TStFloat): TStFloat;

var
  PTime: TPaymentTime;

begin
  if Trunc(PaymentTime) = 0 then
    PTime := ptStartOfPeriod
  else
    PTime := ptEndOfPeriod;
  Result := Payment(Rate, Trunc(NPeriods), PresentValue, FutureValue, PTime);
end;

function _PeriodPayment(const Rate, Period, NPeriods, PresentValue, FutureValue, PaymentTime: TStFloat): TStFloat;

var
  PTime: TPaymentTime;

begin
  if Trunc(PaymentTime) = 0 then
    PTime := ptStartOfPeriod
  else
    PTime := ptEndOfPeriod;
  Result := PeriodPayment(Rate, Trunc(Period), Trunc(NPeriods), PresentValue, FutureValue, PTime);
end;

function _FutureValue(const Rate, NPeriods, Payment, PresentValue, PaymentTime: TStFloat): TStFloat;

var
  PTime: TPaymentTime;

begin
  if Trunc(PaymentTime) = 0 then
    PTime := ptStartOfPeriod
  else
    PTime := ptEndOfPeriod;
  Result := FutureValue(Rate, Trunc(NPeriods), Payment, PresentValue, PTime);
end;

function _InterestPayment(const Rate, Period, NPeriods, PresentValue, FutureValue, PaymentTime: TStFloat): TStFloat;

var
  PTime: TPaymentTime;

begin
  if Trunc(PaymentTime) = 0 then
    PTime := ptStartOfPeriod
  else
    PTime := ptEndOfPeriod;
  Result := InterestPayment(Rate, Trunc(Period), Trunc(NPeriods), PresentValue, FutureValue, PTime);
end;

function _NumberOfPeriods(const Rate, Payment, PresentValue, FutureValue, PaymentTime: TStFloat): TStFloat;

var
  PTime: TPaymentTime;

begin
  if Trunc(PaymentTime) = 0 then
    PTime := ptStartOfPeriod
  else
    PTime := ptEndOfPeriod;
  Result := NumberOfPeriods(Rate, Payment, PresentValue, FutureValue, PTime);
end;

function _DoubleDecliningBalance(const Cost, Salvage, Life, Period: TStFloat): TStFloat;

begin
  Result := DoubleDecliningBalance(Cost, Salvage, Trunc(Life), Trunc(Period));
end;

function _SYDDepreciation(const Cost, Salvage, Life, Period: TStFloat): TStFloat;

begin
  Result := SYDDepreciation(Cost, Salvage, Trunc(Life), Trunc(Period));
end;

function _SLNDepreciation(const Cost, Salvage, Life: TStFloat): TStFloat;

begin
  Result := SLNDepreciation(Cost, Salvage, Trunc(Life));
end;

function _Sqr(const Value: TStFloat): TStFloat;
begin
  Result := Sqr(Value);
end;

function _Sqrt(const Value: TStFloat): TStFloat;
begin
  Result := Sqrt(Value);
end;

function _ArcTan2(const Value1, Value2: TStFloat): TStFloat;
begin
  Result := ArcTan2(Value1, Value2);
end;

function _Cotan(const Value: TStFloat): TStFloat;
begin
  Result := CoTan(Value);
end;

function _Hypot(const Value1, Value2: TStFloat): TStFloat;
begin
  Result := Hypot(Value1, Value2);
end;

function _Cosh(const Value: TStFloat): TStFloat;
begin
  Result := Cosh(Value);
end;

function _Sinh(const Value: TStFloat): TStFloat;
begin
  Result := Sinh(Value);
end;

function _Tanh(const Value: TStFloat): TStFloat;
begin
  Result := Tanh(Value);
end;

function _ArcCosh(const Value: TStFloat): TStFloat;
begin
  Result := ArcCosh(Value);
end;

function _ArcSinh(const Value: TStFloat): TStFloat;
begin
  Result := ArcSinh(Value);
end;

function _ArcTanh(const Value: TStFloat): TStFloat;
begin
  Result := ArcTanh(Value);
end;

function _Lnxp1(const Value: TStFloat): TStFloat;
begin
  Result := Lnxp1(Value);
end;

function _Mantissa(const Value: TStFloat): TStFloat;

var
  Mantissa: extended;
  S, logdec: Double;

begin
  S := Sign(Value);
  logdec := Log10(Abs(Value));
  Mantissa := S * Power(10.00, logdec - Int(logdec));
  Result := Mantissa;
end;

function _Exponent(const Value: TStFloat): TStFloat;

var
  Exponent: extended;
  logdec: Double;

begin
  logdec := Log10(Abs(Value));
  Exponent := Int(logdec);
  Result := Exponent;
end;

function _Ceil(const Value: TStFloat): TStFloat;
begin
  Result := Ceil(Value);
end;

function _Floor(const Value: TStFloat): TStFloat;
begin
  Result := Floor(Value);
end;

{ *** TStExpressionLEAP *** }

procedure TStExpressionLEAP.AddIdent(const IR: PStIdentRec);

begin
  Assert(IR^.Name = lowercase(IR^.Name), Format('"%s"  not lowercase in AddIdent.', [IR^.Name]));
  eIdentList.Add(IR^.Name, IR);
  DoOnAddIdentifier;
end;

procedure TStExpressionLEAP.AddConstant(const iName: string; const Value: TStFloat);

var
  IR: PStIdentRec;

begin
  New(IR);
  IR^.Name := iName;
  IR^.Kind := ikConstant;
  IR^.Value := Value;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.ChangeConstant(const iName: string; const Value: TStFloat);

var
  Ident: PStIdentRec;

begin
  Assert(iName = lowercase(iName), iName + ' is not lowercase in ChangeConstant');
  if FindIdent(iName, Ident) then
    begin
      Assert(Ident^.Kind = ikConstant, Name + ' is not a constant in ChangeConstant');
      Ident^.Value := Value;
    end;
end;

procedure TStExpressionLEAP.AddLEAPFunction0Param(const Name: string; FunctionAddr: TStLEAPFunction0Param);

var
  IR: PStIdentRec;

begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 0;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc0Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction1Param(const Name: string; FunctionAddr: TStLEAPFunction1Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 1;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc1Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction2Param(const Name: string; FunctionAddr: TStLEAPFunction2Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 2;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc2Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction3Param(const Name: string; FunctionAddr: TStLEAPFunction3Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 3;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc3Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction4Param(const Name: string; FunctionAddr: TStLEAPFunction4Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 4;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc4Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction5Param(const Name: string; FunctionAddr: TStLEAPFunction5Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 5;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc5Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction6param(const Name: string; FunctionAddr: TStLEAPFunction6param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 6;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc6Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction7param(const Name: string; FunctionAddr: TStLEAPFunction7param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 7;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc7Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction8param(const Name: string; FunctionAddr: TStLEAPFunction8param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 8;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc8Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction9param(const Name: string; FunctionAddr: TStLEAPFunction9param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 9;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc9Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction10param(const Name: string; FunctionAddr: TStLEAPFunction10param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 10;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc10Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction11param(const Name: string; FunctionAddr: TStLEAPFunction11param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 11;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc11Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction12param(const Name: string; FunctionAddr: TStLEAPFunction12param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 12;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc12Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction13param(const Name: string; FunctionAddr: TStLEAPFunction13param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 13;
  IR^.Kind := ikLEAPFunction;
  IR^.LEAPFunc13Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddFunction0Param(const Name: string; FunctionAddr: TStFunction0Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 0;
  IR^.Kind := ikFunction;
  IR^.Func0Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddFunction1Param(const Name: string; FunctionAddr: TStFunction1Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 1;
  IR^.Kind := ikFunction;
  IR^.Func1Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction1StrParam(const Name: string; FunctionAddr: TStLEAPFunction1StrParam);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 1;
  IR^.Kind := ikLEAPStrFunction;
  IR^.LEAPFunc1StrAddr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction2StrParam(const Name: string; FunctionAddr: TStLEAPFunction2StrParam);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 2; // xxx
  IR^.Kind := ikLEAPStrFunction;
  IR^.LEAPFunc2StrAddr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPFunction3StrParam(const Name: string; FunctionAddr: TStLEAPFunction3StrParam);
var
  IR: PStIdentRec;

begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 3;
  IR^.Kind := ikLEAPStrFunction;
  IR^.LEAPFunc3StrAddr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddFunction2Param(const Name: string; FunctionAddr: TStFunction2Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 2;
  IR^.Kind := ikFunction;
  IR^.Func2Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddFunction3Param(const Name: string; FunctionAddr: TStFunction3Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 3;
  IR^.Kind := ikFunction;
  IR^.Func3Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddFunction4Param(const Name: string; FunctionAddr: TStFunction4Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 4;
  IR^.Kind := ikFunction;
  IR^.Func4Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddFunction5Param(const Name: string; FunctionAddr: TStFunction5Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 5;
  IR^.Kind := ikFunction;
  IR^.Func5Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddFunction6Param(const Name: string; FunctionAddr: TStFunction6param);

var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 6;
  IR^.Kind := ikFunction;
  IR^.Func6Addr := FunctionAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPInternalFunctions;
// Subset of internal functions for LEAP
begin
  eBusyFlag := True;
  try
    { add function name and parameter count to list }
    AddFunction1Param('abs', _Abs);
    AddFunction1Param('exp', _Exp);
    AddFunction1Param('frac', _Frac);
    AddFunction1Param('int', _Int);
    AddFunction1Param('trunc', _Trunc);
    AddFunction0Param('pi', _Pi);
    AddFunction1Param('round', _Round);
    AddFunction1Param('sqr', _Sqr);
    AddFunction1Param('sqrt', _Sqrt);
    AddFunction1Param('ceil', _Ceil);
    AddFunction1Param('floor', _Floor);
    AddFunction1Param('_sign', _Sign);
    AddFunction5Param('_presentvalue', _PresentValue);
    AddFunction5Param('_interestrate', _InterestRate);
    AddFunction5Param('_payment', _Payment);
    AddFunction6Param('_periodpayment', _PeriodPayment);
    AddFunction5Param('_futurevalue', _FutureValue);
    AddFunction6Param('_interestpayment', _InterestPayment);
    AddFunction5Param('_numberofperiods', _NumberOfPeriods);
    AddFunction4Param('_doubledecliningbalance', _DoubleDecliningBalance);
    AddFunction3Param('_slndepreciation', _SLNDepreciation);
    AddFunction4Param('_syddepreciation', _SYDDepreciation);
    AddFunction1Param('_mantissa', _Mantissa);
    AddFunction1Param('_exponent', _Exponent);
    AddFunction2Param('_power', _Power);
  finally
    eBusyFlag := False;
  end;
end;

procedure TStExpressionLEAP.AddLEAPMethod0Param(const Name: string; MethodAddr: TStLEAPMethod0Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 0;
  IR^.Kind := ikLEAPMethod;
  IR^.LEAPMeth0Addr := MethodAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPMethod1Param(const Name: string; MethodAddr: TStLEAPMethod1Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 1;
  IR^.Kind := ikLEAPMethod;
  IR^.LEAPMeth1Addr := MethodAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPMethod1StrParam(const Name: string; MethodAddr: TStLEAPMethod1StrParam);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 1;
  IR^.Kind := ikLEAPStrMethod;
  IR^.LEAPMeth1StrAddr := MethodAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPMethod2Param(const Name: string; MethodAddr: TStLEAPMethod2Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 2;
  IR^.Kind := ikLEAPMethod;
  IR^.LEAPMeth2Addr := MethodAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPMethod3Param(const Name: string; MethodAddr: TStLEAPMethod3Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 3;
  IR^.Kind := ikLEAPMethod;
  IR^.LEAPMeth3Addr := MethodAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPMethod4Param(const Name: string; MethodAddr: TStLEAPMethod4Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 4;
  IR^.Kind := ikLEAPMethod;
  IR^.LEAPMeth4Addr := MethodAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPMethod5Param(const Name: string; MethodAddr: TStLEAPMethod5Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 5;
  IR^.Kind := ikLEAPMethod;
  IR^.LEAPMeth5Addr := MethodAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddLEAPMethod6param(const Name: string; MethodAddr: TStLEAPMethod6param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 6;
  IR^.Kind := ikLEAPMethod;
  IR^.LEAPMeth6Addr := MethodAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddMethod0Param(const Name: string; MethodAddr: TStMethod0Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 0;
  IR^.Kind := ikMethod;
  IR^.Meth0Addr := MethodAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddMethod1Param(const Name: string; MethodAddr: TStMethod1Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 1;
  IR^.Kind := ikMethod;
  IR^.Meth1Addr := MethodAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddMethod2Param(const Name: string; MethodAddr: TStMethod2Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 2;
  IR^.Kind := ikMethod;
  IR^.Meth2Addr := MethodAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddMethod3Param(const Name: string; MethodAddr: TStMethod3Param);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.PCount := 3;
  IR^.Kind := ikMethod;
  IR^.Meth3Addr := MethodAddr;
  AddIdent(IR);
end;

procedure TStExpressionLEAP.AddVariable(const Name: string; VariableAddr: PStFloat);
var
  IR: PStIdentRec;
begin
  New(IR);
  IR^.Name := Name;
  IR^.Kind := ikVariable;
  IR^.VarAddr := VariableAddr;
  AddIdent(IR);
end;

var
  // Tokens of the expressions read so far. An expression is read many times (per year, slice and
  // technology), and scanning its text took about 30% of the time in the slowest NEMO parameter on a
  // large model. Used only by the thread that calculates, like the rest of the expression engine.
  // CGH 2026-11-04
  GTokenCache: TObjectDictionary<string, TStTokenList> = nil;
  GTokenCount: Int64 = 0;
  GTokenGeneration: Integer = 0;
  GParseDepth: Integer = 0;

const
  MaxCachedTokens = 2000000; // about 150 MB at most; the cache starts over beyond this

procedure TStExpressionLEAP.UseTokenList;
begin
  if (GParseDepth = 0) and (GTokenCount > MaxCachedTokens) then
    begin
      // No expression is being read here, so nothing is walking a list that is about to go.
      GTokenCache.Clear;
      GTokenCount := 0;
      Inc(GTokenGeneration);
    end;
  if (FTokList = nil) or (FTokGeneration <> GTokenGeneration) or (Pointer(FTokExpr) <> Pointer(FExpression)) then
    begin
      if GTokenCache = nil then
        GTokenCache := TObjectDictionary<string, TStTokenList>.Create([doOwnsValues]);
      if not GTokenCache.TryGetValue(FExpression, FTokList) then
        begin
          FTokList := TStTokenList.Create;
          GTokenCache.Add(FExpression, FTokList);
        end;
      FTokExpr := FExpression;
      FTokGeneration := GTokenGeneration;
    end;
  FTokIx := 0;
end;

function TStExpressionLEAP.AnalyzeExpression: TStFloat;
// CGH 2026-08-09: Phase 0 instrumentation. This is the whole parse -- eExprPos
// is reset to 1 below and the string is walked from scratch on every call --
// so timing it here measures exactly what an AST would let us stop repeating.
var
  ProfT0: Int64;
begin
{$IFDEF TRIALRUN} TCCVC; {$ENDIF}
  ProfEnterParse(ProfT0);
  try
  FLastError := 0;

  // FExpression := trim(lowercase(FExpression));  //does it really need to be lowercase?
  FExpression := trim(FExpression); // does it really need to be lowercase?
  { error if nothing to do }
  if (FExpression = '') then
    RaiseExprError(stscExprEmpty, 0); // CGH Im not sure this should be an error

  { clear operand stack }
  StackClear;

  { get the first character from the string }
  eExprPos := 1;
  eCurChar := FExpression[1];

  UseTokenList;
  Inc(GParseDepth);
  try
    { get the first Token and start parsing }
    GetToken;
    GetLogical;

    { make sure expression is fully evaluated }
    if (eToken <> ssEol) or (StackCount <> 1) then
      RaiseExprError(stscExprBadExp2, FErrorPos, TokenToString(eToken));

    Result := StackPop;
  finally
    Dec(GParseDepth);
  end;
  finally
    ProfLeaveParse(ProfT0);   // CGH 2026-08-09: Phase 0 instrumentation
  end;
end;

procedure TStExpressionLEAP.ClearIdentifiers;

var
  Key: string;
  iData: PStIdentRec;

begin
  for Key in eIdentList.Keys do
    if eIdentList.TryGetValue(Key, iData) then
      Dispose(iData);
  eIdentList.Clear;
end;

constructor TStExpressionLEAP.Create(AOwner: TComponent);
begin
{$IFDEF TRIALRUN} TCCVC; {$ENDIF}
  inherited Create(AOwner);
  eStack := TList.Create;
  eIdentList := TValidIdentsDictionary.Create;
  FAllowEqual := True;
end;

destructor TStExpressionLEAP.Destroy;
begin
  StackClear;
  eStack.Free;
  eStack := nil;

  ClearIdentifiers;
  eIdentList.Free;
  eIdentList := nil;

  inherited Destroy;
end;

procedure TStExpressionLEAP.DoOnAddIdentifier;
begin
  if eBusyFlag then
    Exit;
  if Assigned(FOnAddIdentifier) then
    FOnAddIdentifier(Self);
end;

function TStExpressionLEAP.FindIdent(const iName: string; var iData: PStIdentRec): Boolean;

begin
  //Assert(iName = lowercase(iName), 'Name not lowercase: ' + iName);
  Result := eIdentList.TryGetValue(iName, iData);
end;

function TStExpressionLEAP.GetAsInteger: Integer;
begin
{$IFDEF TRIALRUN} TCCVC; {$ENDIF}
  Result := Round(AnalyzeExpression);
end;

function TStExpressionLEAP.GetAsString: string;
begin
  Result := FloatToStr(AnalyzeExpression);
end;

procedure TStExpressionLEAP.GetBase;
var
  SaveSign: TStToken;
  Code: Integer;
  NumVal: TStFloat;
begin
  case eToken of
    ssNum:
      begin
        if FTokList.Tokens[FTokIx - 1].HasNum then
          begin
            StackPush(FTokList.Tokens[FTokIx - 1].NumVal);
            GetToken;
            Exit;
          end;
        { evaluate real number string }
        if (eTokenStr[1] = '.') then
          { allow leading '.'. Delphi 1 may need this help }
          eTokenStr := '0' + eTokenStr;
        // Val is documented as exception-safe (a bad number comes back as a non-zero Code),
        // but an extreme exponent (e.g. '1e400') can overflow its internal float conversion
        // and raise a raw EOverflow instead - bypassing the Code <> 0 check below and
        // escaping uncaught, since RaiseExprError never runs. Route it through the same
        // controlled error the Code <> 0 case already uses. #407 (see also #406).
        try
          Val(eTokenStr, NumVal, Code);
        except
          Code := 1;
        end;
        // A value this large parses fine as a Double (max ~1.7e308) but no legitimate LEAP
        // model quantity is anywhere near this size even before a scale/unit conversion is
        // applied - and that later multiply is exactly what can push a value like 1e200 into
        // a genuine overflow further down the calculation, well past where this parser could
        // catch it. Reject it here instead. #407.
        if (Code = 0) and (Abs(NumVal) > 1E100) then
          Code := 1;
        if Code <> 0 then
          RaiseExprError(stscExprBadNum, FErrorPos, TokenToString(eToken));
        FTokList.Tokens[FTokIx - 1].NumVal := NumVal;
        FTokList.Tokens[FTokIx - 1].HasNum := True;
        { put on operand stack }
        StackPush(NumVal);
        GetToken;
      end;
    ssQuote:
      begin
        { put on operand stack }
        StackStrPush(eTokenStr);
        GetToken;
      end;
    ssIdent:
      { function call }
      GetFunction;
    ssLPar:
      begin
        { nested expression }
        GetToken;
        GetLogical;
        if (eToken <> ssRPar) then
          RaiseExprError(stscExprBadExp3, FErrorPos, TokenToString(eToken));
        GetToken;
      end;
    ssPlus, ssMinus:
      begin
        { unary sign }
        SaveSign := eToken;
        GetToken;
        GetFactor;
        if (SaveSign = ssMinus) then
          { update operand stack }
          StackPush(-PopOperand);
      end;
  else
    RaiseExprError(stscExprOpndExp, FErrorPos, TokenToString(eToken));
  end;
end;

procedure TStExpressionLEAP.GetLogical;

var
  SaveOp: TStToken;
begin
  GetExpression;
  while (True) do
    begin
      case eToken of
        ssEqual, ssLessThan, ssGreaterThan, ssLessThanorEqual, ssGreaterThanorEqual, ssNotEqual, ssAnd, ssOr, ssNot, ssXor:
          begin
            SaveOp := eToken;
            GetToken;
            GetExpression;
            rhs := PopOperand;
            lhs := PopOperand;
            try
              case SaveOp of
                ssEqual:
                  StackPush(ifthen(lhs = rhs, LogicalTrue, LogicalFalse));
                ssLessThan:
                  StackPush(ifthen(lhs - rhs < 0, LogicalTrue, LogicalFalse));
                ssGreaterThan:
                  StackPush(ifthen(lhs - rhs > 0, LogicalTrue, LogicalFalse));
                ssLessThanorEqual:
                  StackPush(ifthen(lhs - rhs <= 0, LogicalTrue, LogicalFalse));
                ssGreaterThanorEqual:
                  StackPush(ifthen(lhs - rhs >= 0, LogicalTrue, LogicalFalse));
                ssNotEqual:
                  StackPush(ifthen(lhs <> rhs, LogicalTrue, LogicalFalse));
                ssAnd:
                  StackPush(ifthen((lhs <> LogicalFalse) and (rhs <> LogicalFalse), LogicalTrue, LogicalFalse));
                ssOr:
                  StackPush(ifthen((lhs <> LogicalFalse) or (rhs <> LogicalFalse), LogicalTrue, LogicalFalse));
                ssNot, ssXor:
                  StackPush(ifthen(((lhs <> LogicalFalse) and (rhs = LogicalFalse)) or ((lhs = LogicalFalse) and (rhs <> LogicalFalse)), LogicalTrue, LogicalFalse));
              end;
            except
              on E: EStExprError do
                RaiseExprError(stscExprBadLogical, FErrorPos, TokenToString(eToken));
            end;
          end;
      else
        Break;
      end;
    end;
end;

procedure TStExpressionLEAP.GetExpression;
var
  SaveOp: TStToken;
begin
  GetTerm;
  while (True) do
    begin
      case eToken of
        ssPlus, ssMinus:
          begin
            SaveOp := eToken;
            GetToken;
            GetTerm;
            rhs := PopOperand;
            lhs := PopOperand;
            try
              case SaveOp of
                ssPlus:
                  StackPush(lhs + rhs);
                ssMinus:
                  StackPush(lhs - rhs);
              end;
            except
              { note operand stack overflow not possible here }
              // CGH change so that other exceptions do not get reported
              on E: EStExprError do
                RaiseExprError(stscExprNumeric, FErrorPos, TokenToString(eToken));
            end;
          end;
      else
        Break;
      end;
    end;
end;

procedure TStExpressionLEAP.GetFactor;
begin
  GetBase;
  if (eToken = ssPower) then
    begin
      GetToken;
      GetFactor;
      rhs := PopOperand;
      lhs := PopOperand;
      // try
      StackPush(Power(lhs, rhs))
      // except
      // {note operand stack overflow not possible here}
      // on E: EStExprError
      // do RaiseExprError(stscExprNumeric, FErrorPos, TokenToString(eToken));
      // end;
    end;
end;

procedure TStExpressionLEAP.GetFunction;
var
  P1, P2, P3, P4, P5, P6, P7, P8, P9, P10, P11, P12, P13: TStFloat;
  P1Str: string;
  Ident: PStIdentRec;
  St: string;
begin
  St := eTokenStr;
  GetToken;

  { is this a request to add a constant? (=) }
  if FAllowEqual and (eTokenStr = '=') then
    begin
      GetToken;
      GetLogical;
      { leave result on the stack to be returned as the expression result }
      AddConstant(St, StackPeek);
      Exit;
    end;

  if FindIdent(St, Ident) then
    begin
      case Ident^.Kind of
        ikConstant:
          StackPush(Ident^.Value);
        ikVariable:
          StackPush(PStFloat(Ident^.VarAddr)^);
        ikLEAPFunction:
          begin
            { place parameters on stack, if any }
            GetParams(Ident^.PCount);
            // try
            case Ident^.PCount of
              0:
                StackPush(TStLEAPFunction0Param(Ident^.LEAPFunc0Addr)(FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
              1:
                begin
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction1Param(Ident^.LEAPFunc1Addr)(P1, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
              2:
                begin
                  P2 := PopOperand;
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction2Param(Ident^.LEAPFunc2Addr)(P1, P2, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
              3:
                begin
                  P3 := PopOperand;
                  P2 := PopOperand;
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction3Param(Ident^.LEAPFunc3Addr)(P1, P2, P3, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
              4:
                begin
                  P4 := PopOperand;
                  P3 := PopOperand;
                  P2 := PopOperand;
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction4Param(Ident^.LEAPFunc4Addr)(P1, P2, P3, P4, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
              5:
                begin
                  P5 := PopOperand;
                  P4 := PopOperand;
                  P3 := PopOperand;
                  P2 := PopOperand;
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction5Param(Ident^.LEAPFunc5Addr)(P1, P2, P3, P4, P5, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
              6:
                begin
                  P6 := PopOperand;
                  P5 := PopOperand;
                  P4 := PopOperand;
                  P3 := PopOperand;
                  P2 := PopOperand;
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction6param(Ident^.LEAPFunc6Addr)(P1, P2, P3, P4, P5, P6, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
              7:
                begin
                  P7 := PopOperand;
                  P6 := PopOperand;
                  P5 := PopOperand;
                  P4 := PopOperand;
                  P3 := PopOperand;
                  P2 := PopOperand;
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction7param(Ident^.LEAPFunc7Addr)(P1, P2, P3, P4, P5, P6, P7, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
              8:
                begin
                  P8 := PopOperand;
                  P7 := PopOperand;
                  P6 := PopOperand;
                  P5 := PopOperand;
                  P4 := PopOperand;
                  P3 := PopOperand;
                  P2 := PopOperand;
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction8param(Ident^.LEAPFunc8Addr)(P1, P2, P3, P4, P5, P6, P7, P8, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
              9:
                begin
                  P9 := PopOperand;
                  P8 := PopOperand;
                  P7 := PopOperand;
                  P6 := PopOperand;
                  P5 := PopOperand;
                  P4 := PopOperand;
                  P3 := PopOperand;
                  P2 := PopOperand;
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction9param(Ident^.LEAPFunc9Addr)(P1, P2, P3, P4, P5, P6, P7, P8, P9, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
              10:
                begin
                  P10 := PopOperand;
                  P9 := PopOperand;
                  P8 := PopOperand;
                  P7 := PopOperand;
                  P6 := PopOperand;
                  P5 := PopOperand;
                  P4 := PopOperand;
                  P3 := PopOperand;
                  P2 := PopOperand;
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction10param(Ident^.LEAPFunc10Addr)(P1, P2, P3, P4, P5, P6, P7, P8, P9, P10, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
              11:
                begin
                  P11 := PopOperand;
                  P10 := PopOperand;
                  P9 := PopOperand;
                  P8 := PopOperand;
                  P7 := PopOperand;
                  P6 := PopOperand;
                  P5 := PopOperand;
                  P4 := PopOperand;
                  P3 := PopOperand;
                  P2 := PopOperand;
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction11param(Ident^.LEAPFunc11Addr)(P1, P2, P3, P4, P5, P6, P7, P8, P9, P10, P11, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
              12:
                begin
                  P12 := PopOperand;
                  P11 := PopOperand;
                  P10 := PopOperand;
                  P9 := PopOperand;
                  P8 := PopOperand;
                  P7 := PopOperand;
                  P6 := PopOperand;
                  P5 := PopOperand;
                  P4 := PopOperand;
                  P3 := PopOperand;
                  P2 := PopOperand;
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction12param(Ident^.LEAPFunc12Addr)(P1, P2, P3, P4, P5, P6, P7, P8, P9, P10, P11, P12, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
              13:
                begin
                  P13 := PopOperand;
                  P12 := PopOperand;
                  P11 := PopOperand;
                  P10 := PopOperand;
                  P9 := PopOperand;
                  P8 := PopOperand;
                  P7 := PopOperand;
                  P6 := PopOperand;
                  P5 := PopOperand;
                  P4 := PopOperand;
                  P3 := PopOperand;
                  P2 := PopOperand;
                  P1 := PopOperand;
                  StackPush(TStLEAPFunction13param(Ident^.LEAPFunc13Addr)(P1, P2, P3, P4, P5, P6, P7, P8, P9, P10, P11, P12, P13, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                end;
            else
              RaiseExprError(stscExprNumeric, FErrorPos);
            end;
            // except
            // {note operand stack overflow or underflow not possible here}
            // {translate RTL numeric errors into STEXPR error}
            // on E: EStExprError do
            // RaiseExprError(stscExprNumeric, FErrorPos);
            // end;
          end;
        ikLEAPStrFunction:
          begin
            { place parameters on stack, if any }
            GetParams(Ident^.PCount);
            try
              case Ident^.PCount of
                1:
                  begin
                    P1Str := PopStrOperand;
                    // Where this call sits: Vary keys its draw on the expression text and the
                    // position just past its parameters, both the same in every year and run.
                    CurrentStrFnExpression := FExpression;
                    CurrentStrFnPosition := eExprPos;
                    StackPush(TStLEAPFunction1StrParam(Ident^.LEAPFunc1StrAddr)(P1Str, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                  end;
              else
                RaiseExprError(stscExprNumeric, FErrorPos);
              end;
            except
              { note operand stack overflow or underflow not possible here }
              { translate RTL numeric errors into STEXPR error }
              on E: EStExprError do
                RaiseExprError(stscExprNumeric, FErrorPos); // cghxxx
            end;
          end;
        ikFunction:
          begin
            { place parameters on stack, if any }
            GetParams(Ident^.PCount);
            try
              case Ident^.PCount of
                0:
                  StackPush(TStFunction0Param(Ident^.Func0Addr));
                1:
                  begin
                    P1 := PopOperand;
                    StackPush(TStFunction1Param(Ident^.Func1Addr)(P1));
                  end;
                2:
                  begin
                    P2 := PopOperand;
                    P1 := PopOperand;
                    StackPush(TStFunction2Param(Ident^.Func2Addr)(P1, P2));
                  end;
                3:
                  begin
                    P3 := PopOperand;
                    P2 := PopOperand;
                    P1 := PopOperand;
                    StackPush(TStFunction3Param(Ident^.Func3Addr)(P1, P2, P3));
                  end;
                4:
                  begin
                    P4 := PopOperand;
                    P3 := PopOperand;
                    P2 := PopOperand;
                    P1 := PopOperand;
                    StackPush(TStFunction4Param(Ident^.Func4Addr)(P1, P2, P3, P4));
                  end;
                5:
                  begin
                    P5 := PopOperand;
                    P4 := PopOperand;
                    P3 := PopOperand;
                    P2 := PopOperand;
                    P1 := PopOperand;
                    StackPush(TStFunction5Param(Ident^.Func4Addr)(P1, P2, P3, P4, P5));
                  end;
                6:
                  begin
                    P6 := PopOperand;
                    P5 := PopOperand;
                    P4 := PopOperand;
                    P3 := PopOperand;
                    P2 := PopOperand;
                    P1 := PopOperand;
                    StackPush(TStFunction6param(Ident^.Func4Addr)(P1, P2, P3, P4, P5, P6));
                  end;

              else
                RaiseExprError(stscExprNumeric, FErrorPos);
              end;
            except
              { note operand stack overflow or underflow not possible here }
              { translate RTL numeric errors into STEXPR error }
              on E: EStExprError do
                RaiseExprError(stscExprNumeric, FErrorPos);
            end;
          end;
        ikMethod:
          begin
            { place parameters on stack, if any }
            GetParams(Ident^.PCount);
            try
              case Ident^.PCount of
                0:
                  StackPush(TStMethod0Param(Ident^.Meth0Addr));
                1:
                  begin
                    P1 := PopOperand;
                    StackPush(TStMethod1Param(Ident^.Meth1Addr)(P1));
                  end;
                2:
                  begin
                    P2 := PopOperand;
                    P1 := PopOperand;
                    StackPush(TStMethod2Param(Ident^.Meth2Addr)(P1, P2));
                  end;
                3:
                  begin
                    P3 := PopOperand;
                    P2 := PopOperand;
                    P1 := PopOperand;
                    StackPush(TStMethod3Param(Ident^.Meth3Addr)(P1, P2, P3));
                  end;
              else
                RaiseExprError(stscExprNumeric, FErrorPos);
              end;
            except
              { note operand stack overflow or underflow not possible here }
              { translate RTL numeric errors into STEXPR error }
              on E: EStExprError do
                RaiseExprError(stscExprNumeric, FErrorPos);
            end;
          end;
        ikLEAPMethod:
          begin
            { place parameters on stack, if any }
            GetParams(Ident^.PCount);
            try
              case Ident^.PCount of
                0:
                  StackPush(TStLEAPMethod0Param(Ident^.LEAPMeth0Addr)(FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                1:
                  begin
                    P1 := PopOperand;
                    StackPush(TStLEAPMethod1Param(Ident^.LEAPMeth1Addr)(P1, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                  end;
                2:
                  begin
                    P2 := PopOperand;
                    P1 := PopOperand;
                    StackPush(TStLEAPMethod2Param(Ident^.LEAPMeth2Addr)(P1, P2, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                  end;
                3:
                  begin
                    P3 := PopOperand;
                    P2 := PopOperand;
                    P1 := PopOperand;
                    StackPush(TStLEAPMethod3Param(Ident^.LEAPMeth3Addr)(P1, P2, P3, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                  end;
                4:
                  begin
                    P4 := PopOperand;
                    P3 := PopOperand;
                    P2 := PopOperand;
                    P1 := PopOperand;
                    StackPush(TStLEAPMethod4Param(Ident^.LEAPMeth4Addr)(P1, P2, P3, P4, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                  end;
                5:
                  begin
                    P5 := PopOperand;
                    P4 := PopOperand;
                    P3 := PopOperand;
                    P2 := PopOperand;
                    P1 := PopOperand;
                    StackPush(TStLEAPMethod5Param(Ident^.LEAPMeth5Addr)(P1, P2, P3, P4, P5, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                  end;
                6:
                  begin
                    P6 := PopOperand;
                    P5 := PopOperand;
                    P4 := PopOperand;
                    P3 := PopOperand;
                    P2 := PopOperand;
                    P1 := PopOperand;
                    StackPush(TStLEAPMethod6param(Ident^.LEAPMeth6Addr)(P1, P2, P3, P4, P5, P6, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                  end;
              else
                RaiseExprError(stscExprNumeric, FErrorPos);
              end;
            except
              { note operand stack overflow or underflow not possible here }
              { translate RTL numeric errors into STEXPR error }
              on E: EStExprError do
                RaiseExprError(stscExprNumeric, FErrorPos);
            end;
          end;
        ikLEAPStrMethod:
          begin
            { place parameters on stack, if any }
            GetParams(Ident^.PCount);
            try
              case Ident^.PCount of
                1:
                  begin
                    P1Str := PopStrOperand;
                    StackPush(TStLEAPMethod1StrParam(Ident^.LEAPMeth1StrAddr)(P1Str, FBranchID, FVarID, FRegionID, FScenarioID, FcalcYear));
                  end;
              else
                RaiseExprError(stscExprNumeric, FErrorPos);
              end;
            except
              { note operand stack overflow or underflow not possible here }
              { translate RTL numeric errors into STEXPR error }
              on E: EStExprError do
                RaiseExprError(stscExprNumeric, FErrorPos);
            end;
          end;
      end;
    end
  else
    begin
      { !!.04 }
      if Assigned(FOnGetIdentValue) then
        begin
          P1 := 0;
          FOnGetIdentValue(Self, St, P1);
          StackPush(P1);
        end
      else
        RaiseExprError(stscExprUnkFunc, FErrorPos, St);
    end;
end;

// procedure TStExpressionLEAP.GetIdentList(S: TStrings);
// var
// I: Integer;
// begin
// if Assigned(S) then
// begin
// S.Clear;
// for I := 0 to eIdentList.Count - 1 do
// S.Add(PStIdentRec(eIdentList[I])^.Name);
// end;
// end;

procedure TStExpressionLEAP.GetStrParams(N: Integer);
begin
  if (N > 0) then
    begin
      if (eToken <> ssLPar) then
        RaiseExprError(stscExprLParExp, FErrorPos, TokenToString(eToken));
      while (N > 0) do
        begin
          GetToken;
          if (eToken <> ssQuote) then
            RaiseExprError(stscExprBadStr, FErrorPos, TokenToString(eToken));
          GetExpression;
          Dec(N);
          if (N > 0) then
            if (eToken <> ssComma) then
              RaiseExprError(stscExprCommExp, FErrorPos, TokenToString(eToken));
        end;
      if (eToken <> ssRPar) then
        RaiseExprError(stscExprRParExp, FErrorPos, TokenToString(eToken));
      GetToken;
    end;
end;

procedure TStExpressionLEAP.GetParams(N: Integer);
begin
  if (N > 0) then
    begin
      if (eToken <> ssLPar) then
        RaiseExprError(stscExprLParExp, FErrorPos, TokenToString(eToken));
      while (N > 0) do
        begin
          GetToken;
          { evaluate parameter value and leave on stack }
          GetLogical;
          Dec(N);
          if (N > 0) then
            if (eToken <> ssComma) then
              RaiseExprError(stscExprCommExp, FErrorPos, TokenToString(eToken));
        end;
      if (eToken <> ssRPar) then
        RaiseExprError(stscExprRParExp, FErrorPos, TokenToString(eToken));
      GetToken;
    end;
end;

procedure TStExpressionLEAP.GetTerm;

var
  SaveOp: TStToken;

begin
  GetFactor;
  while (True) do
    begin
      case eToken of
        ssTimes, ssDiv:
          begin
            SaveOp := eToken;
            GetToken;
            GetFactor;
            rhs := PopOperand;
            lhs := PopOperand;
            try
              case SaveOp of
                ssTimes:
                  StackPush(lhs * rhs);
                ssDiv:
                  begin
                    if rhs = 0 then
                      StackPush(0) // should really be NAN
                    else
                      StackPush(lhs / rhs);
                  end;
              end;
            except
              { note operand stack overflow not possible here }
              on E: EStExprError do
                RaiseExprError(stscExprNumeric, FErrorPos);
            end;
          end;
      else
        Break;
      end;
    end;
end;

procedure TStExpressionLEAP.GetToken;
begin
  if FTokIx < FTokList.Count then
    with FTokList.Tokens[FTokIx] do
      begin
        eToken := Token;
        eTokenStr := Str;
        FErrorPos := ErrorPos;
        eExprPos := NextPos;
        eCurChar := NextChar;
      end
  else
    begin
      GetTokenScan; // a scanning error is raised here and nothing is remembered
      if FTokList.Count > High(FTokList.Tokens) then
        SetLength(FTokList.Tokens, FTokList.Count * 2 + 8);
      with FTokList.Tokens[FTokList.Count] do
        begin
          Token := eToken;
          Str := eTokenStr;
          ErrorPos := FErrorPos;
          NextPos := eExprPos;
          NextChar := eCurChar;
          HasNum := False;
        end;
      Inc(FTokList.Count);
      Inc(GTokenCount);
    end;
  Inc(FTokIx);
end;

procedure TStExpressionLEAP.GetTokenScan;
var
  Done: Boolean;
  TT: TStToken;
  lfex: Integer;
  e2Char, e3Char: Char; //e4Char, e5Char
  eQuoteMatchingCharsExpeced: String; // could have nested fn calls, each with string parms, so can't end an open quote until matching parens too, e.g., _If( ' And( 'a<1, b<2' ), 1, 2 ')

  function _LoCase(ch: Char): Char;
  begin
    case ch of
      'A' .. 'Z':
        Result := Char(Ord(ch) + Ord('a') - Ord('A'));
    else
      Result := ch;
    end;
  end;

begin
  eToken := ssStart;
  eTokenStr := '';
  Done := False;
  eQuoteMatchingCharsExpeced := '';
  lfex := Length(FExpression);
  while not Done do
    begin
      case eToken of
        ssStart:
          begin
            { save potential error column at start of eTokenStr }
            FErrorPos := eExprPos;
            if (eExprPos < lfex) then
              e2Char := _LoCase(FExpression[eExprPos + 1])
            else
              e2Char := ' ';

            if (eExprPos < lfex - 1) then
              e3Char := _LoCase(FExpression[eExprPos + 2])
            else
              e3Char := ' ';

//            if (eExprPos < lfex - 2) then
//              e4Char := _LoCase(FExpression[eExprPos + 3])
//            else
//              e4Char := ' ';
//
//            if (eExprPos < lfex - 3) then
//              e5Char := _LoCase(FExpression[eExprPos + 4])
//            else
//              e5Char := ' ';

            if CharInSet(eCurChar, Numeric) then
              begin
                { start of value }
                eTokenStr := eTokenStr + eCurChar;
                eToken := ssInNum;
              end
            else if (eCurChar = ' ') or (eCurChar = ^I) then
              { skip leading whitespace }
            else if (eCurChar = #0) then
              begin
                { end of string }
                eToken := ssEol;
                Done := True;
              end
            else if (_LoCase(eCurChar) = 'o') and (e2Char = 'r') then
              begin
                eToken := ssOr;
                Done := True;
                eExprPos := eExprPos + 2;
                if (eExprPos > lfex) then
                  eCurChar := #0
                else
                  eCurChar := FExpression[eExprPos];
              end
            else if (_LoCase(eCurChar) = 'a') and (e2Char = 'n') and (e3Char = 'd') then
              begin
                eToken := ssAnd;
                Done := True; // extra inc cos 2 char op
                eExprPos := eExprPos + 3;
                if (eExprPos > lfex) then
                  eCurChar := #0
                else
                  eCurChar := FExpression[eExprPos];
              end
            else if (_LoCase(eCurChar) = 'n') and (e2Char = 'o') and (e3Char = 't')  then
              begin
                eToken := ssNot;
                Done := True; // extra inc cos 2 char op
                eExprPos := eExprPos + 3;
                if (eExprPos > lfex) then
                  eCurChar := #0
                else
                  eCurChar := FExpression[eExprPos];
              end
            else if (_LoCase(eCurChar) = 'x') and (e2Char = 'o') and (e3Char = 'r')  then
              begin
                eToken := ssXor;
                Done := True; // extra inc cos 2 char op
                eExprPos := eExprPos + 3;
                if (eExprPos > lfex) then
                  eCurChar := #0
                else
                  eCurChar := FExpression[eExprPos];
              end
            else if (eCurChar = ExpQuote) then
              begin
                { quoted string--don't include the quote in eTokenStr }
                eToken := ssInQuote;
                eQuoteMatchingCharsExpeced := '';
              end
            else if CharInSet(eCurChar, Alpha) then
              begin
                { start of identifier }
                eTokenStr := eTokenStr + eCurChar;
                eToken := ssInIdent;
              end
            else
              begin
                eTokenStr := eTokenStr + eCurChar;
                if (eCurChar = '<') and (e2Char = '=') then
                  begin
                    eToken := ssLessThanorEqual;
                    Done := True;
                    Inc(eExprPos); // extra inc cos 2 char op
                  end
                else if (eCurChar = '>') and (e2Char = '=') then
                  begin
                    eToken := ssGreaterThanorEqual;
                    Done := True; // extra inc cos 2 char op
                    Inc(eExprPos);
                  end
                else if (eCurChar = '<') and (e2Char = '>') then
                  begin
                    eToken := ssNotEqual;
                    Done := True; // extra inc cos 2 char op
                    Inc(eExprPos);
                  end
                else
                  for TT := ssLPar to ssPower do
                    if (eCurChar = Operators[TT]) then
                      begin
                        Done := True;
                        eToken := TT;
                        Break;
                      end;
                if (not Done) then
                  RaiseExprError(stscExprBadChar, FErrorPos);
                Inc(eExprPos);
                if (eExprPos > lfex) then
                  eCurChar := #0
                else
                  eCurChar := FExpression[eExprPos];
              end;
          end;
        ssInQuote:
          if (eCurChar = ExpQuote) and (eQuoteMatchingCharsExpeced = '') then
            begin
              { closing quote }
              eToken := ssQuote;
              Done := True;
            end
          else if eCurChar = #0 then
            begin
              { error: started quote but didn't finish }
              RaiseExprError(stscExprBadStr, FErrorPos, TokenToString(eToken));
            end
          else
            begin
              eTokenStr := eTokenStr + eCurChar;
              if (eQuoteMatchingCharsExpeced <> '') and (eCurChar = Char(eQuoteMatchingCharsExpeced[1])) then
                eQuoteMatchingCharsExpeced := Copy(eQuoteMatchingCharsExpeced, 2, Length(eQuoteMatchingCharsExpeced) - 1) // remove first char
              else if (eCurChar = ExpQuote) then
                eQuoteMatchingCharsExpeced := ExpQuote + eQuoteMatchingCharsExpeced // push ' on the front
              else if (eCurChar = '(') then
                eQuoteMatchingCharsExpeced := ')' + eQuoteMatchingCharsExpeced; // push ) on the front
            end;
        ssInIdent:
          if CharInSet(eCurChar, AlphaNumeric) then
            { continuing in identifier }
            eTokenStr := eTokenStr + eCurChar
          else
            begin
              { end of identifier }
              eToken := ssIdent;
              Done := True;
            end;
        ssInNum:
          if CharInSet(eCurChar, Numeric) then
            { continuing in number }
            eTokenStr := eTokenStr + eCurChar
          else if (eCurChar = 'e') or (eCurChar = 'E') then
            begin
              { start of exponent }
              eTokenStr := eTokenStr + eCurChar;
              eToken := ssInSign;
            end
          else
            begin
              { end of number }
              eToken := ssNum;
              Done := True;
            end;
        ssInSign:
          if CharInSet(eCurChar, ['-', '+']) or CharInSet(eCurChar, Numeric) then
            begin
              { have exponent sign or start of number }
              eTokenStr := eTokenStr + eCurChar;
              eToken := ssInExp;
            end
          else
            begin
              { error: started exponent but didn't finish }
              RaiseExprError(stscExprBadNum, FErrorPos, TokenToString(eToken));
            end;
        ssInExp:
          if CharInSet(eCurChar, Numeric) then
            { continuing in number }
            eTokenStr := eTokenStr + eCurChar
          else
            begin
              { end of number }
              eToken := ssNum;
              Done := True;
            end;
      end;
      { get next character }
      if (not Done) or (eToken = ssQuote) then
        begin
          Inc(eExprPos);
          if (eExprPos > lfex) then
            eCurChar := #0
          else
            eCurChar := FExpression[eExprPos];
        end;
    end;
end;

function TStExpressionLEAP.PopStrOperand: string;
begin
  if StackEmpty then
    RaiseExprError(stscExprBadExp4, FErrorPos);
  Result := StackStrPop;
end;

function TStExpressionLEAP.PopOperand: TStFloat;
begin
  if StackEmpty then
    RaiseExprError(stscExprBadExp, FErrorPos);
  Result := StackPop;
end;

procedure TStExpressionLEAP.RaiseExprError(const Code, Column: Integer; const ExtraText: string = '');
var
  E: EStExprError;
begin
  { clear operand stack }
  StackClear;
  FLastError := Code;
  E := EStExprError.CreateResTPCol(Code, Column, 0);
  E.BranchID := FBranchID;
  E.VariableID := FVarID;
  E.ScenarioID := FScenarioID;
  E.RegionID := FRegionID;
  E.YearID := FcalcYear;
  E.ErrorCode := Code;
  // Keep the descriptive resource message CreateResTPCol built from Code when there
  // is no ExtraText; otherwise the message is blank. TokenToString returns '' for a
  // leftover number/identifier token (e.g. the bad year "20rrrrr35"), which used to
  // surface as an empty "Error:" with no explanation.
  if ExtraText <> '' then
    E.Message := ExtraText; // + ' (Pos='+Inttostr(Column)+')';
  raise E;
end;

procedure TStExpressionLEAP.RemoveIdentifier(const Name: string);
var
  iData: PStIdentRec;

begin
  if FindIdent(Name, iData) then
    begin
      Dispose(iData);
      eIdentList.Remove(Name);
    end;
end;

procedure TStExpressionLEAP.StackClear;
var
  I: Integer;
begin
  for I := 0 to eStack.Count - 1 do
    Dispose(PStFloat(eStack[I]));
  eStack.Clear;
end;

function TStExpressionLEAP.StackCount: Integer;
begin
  Result := eStack.Count;
end;

function TStExpressionLEAP.StackEmpty: Boolean;
begin
  Result := eStack.Count = 0;
end;

function TStExpressionLEAP.StackPeek: TStFloat;
begin
  Result := PStFloat(eStack[eStack.Count - 1])^;
end;

function TStExpressionLEAP.StackPop: TStFloat;
var
  PF: PStFloat;
begin
  PF := PStFloat(eStack[eStack.Count - 1]);
  Result := PF^;
  Dispose(PF);
  eStack.Delete(eStack.Count - 1);
end;

procedure TStExpressionLEAP.StackPush(const Value: TStFloat);
var
  PF: PStFloat;
begin
  New(PF);
  PF^ := Value;
  try
    eStack.Add(PF);
  except
    Dispose(PF);
    raise;
  end;
end;

/// //////////////////////////
// For strings

function TStExpressionLEAP.StackStrPop: string;
var
  PF: PString;
begin
  PF := PString(eStack[eStack.Count - 1]);
  Result := PF^;
  Dispose(PF);
  eStack.Delete(eStack.Count - 1);
end;

procedure TStExpressionLEAP.StackStrPush(const Value: string);
var
  PF: PString;
begin
  New(PF);
  PF^ := Value;
  try
    eStack.Add(PF);
  except
    Dispose(PF);
    raise;
  end;
end;

initialization

finalization
  FreeAndNil(GTokenCache);

end.
