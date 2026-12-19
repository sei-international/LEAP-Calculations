// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       LEAPViewTypes
//  Purpose:    Stand-ins in LEAPCalc for the chart, grid and map types of the LEAP program.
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

unit LEAPViewTypes;

// ---------------------------------------------------------------------------
// Headless VCL-free stand-ins for visual types that appear only in the
// signatures / fields of worker-core units (DM, DictionaryModule, Results,
// LEAPUtil). The LEAPCalc worker never renders charts, grids, trees, or
// progress dialogs; all such BODY code is {$IFDEF LEAPGUI}-guarded. These
// opaque no-op stubs let the remaining type-checking of guarded-out
// declarations compile without linking the VCL component frameworks.
//
// In the IDE build (LEAPGUI defined) this unit is NOT used by anyone
// (callers reference it only under {$IFNDEF LEAPGUI}), so it adds nothing
// to LEAP.exe. Single source of truth -> no ambiguous-type clashes across
// units that use more than one core unit.
// ---------------------------------------------------------------------------

interface

{$I LEAPDEFINES.INC}

uses
  System.UITypes, System.Classes;

{$IFNDEF LEAPGUI}
type
  // --- ProgDlg.TL2KProgressDialog stand-in ---
  TL2KProgressShimPanel = class
  public
    Caption: string;
  end;

  TL2KProgressShimBar = class
  public
    Percent: integer;
  end;

  TL2KProgressDialog = class
  public
    Caption: string;
    Visible: boolean;
    subpanel: TL2KProgressShimPanel;
    ProgBar: TL2KProgressShimBar;
    constructor Create(AOwner: TObject);
    destructor Destroy; override;
    procedure Show;
    procedure Update;
    procedure Repaint;
    procedure Close;
  end;

  // --- VCLTee (TeeChart) stand-ins. Signatures/fields only; every chart BODY
  //     that touches Tee members is {$IFDEF LEAPGUI}-guarded, so these opaque
  //     classes just satisfy type-checking of guarded-out declarations. ---
  TChartSeries = class(TObject) end;
  TChartSeriesClass = class of TChartSeries;
  TChart = class(TObject) end;
  TChartAxis = class(TObject) end;
  TChartLegend = class(TObject) end;
  TSeriesMarks = class(TObject) end;
  TAnnotationTool = class(TObject) end;
  TColorArray = array of TColor;
  TAxisLabelStyle = (talValue, talText, talMark, talNone);
  TSeriesMarksStyle = (smsValue, smsLabel, smsLabelPercent, smsPercent);

  // --- TMS stand-ins. TAdvStringGrid (AdvGrid) appears in the signatures of
  //     ~8 worker grid-helper fns; TspTBXPopupMenu (SpTBXItem) is a GUI-only
  //     object-pointer field in the calc-relevant TDimRecord + a couple of
  //     popup-helper signatures. Bodies that touch members are {$IFDEF LEAPGUI}-
  //     guarded; these opaque classes just satisfy signature/field typing. ---
  TAdvStringGrid = class(TObject) end;
  TspTBXPopupMenu = class(TObject) end;

  // --- TaskDialog (TAdvTaskDialog) stand-in. The vendored TaskDialog.pas pulls
  //     the whole TMS Adv graphics/HTML stack (PictureContainer -> AdvGDIP/
  //     AdvGraphics*/AdvHTML/...). The worker only ever creates a TAdvTaskDialog
  //     inside `if Gl.Verbose >= VerboseMessages` dialog blocks, which are
  //     {$IFDEF LEAPGUI}-guarded (Verbose is low in the worker anyway), so this
  //     opaque class just satisfies the var-decl + SetupTaskImages signature. ---
  TAdvTaskDialog = class(TObject) end;

  // --- TMS FNC cloud-translation stand-ins. The worker never cloud-translates
  //     area data (pure admin/GUI feature); these satisfy the TTranslateBatch
  //     record field + 2 method signatures in DM whose BODIES are guarded. ---
  TTMSFNCCloudTranslation = class(TObject) end;
  TTMSFNCCloudTranslationRequest = class(TObject) end;
  TTMSFNCCloudBaseRequestResult = class(TObject) end;

  // --- InfoPower (ww*) stand-ins. Data-aware grid/combo/lookup/rich-edit
  //     widgets used only in display helpers + gettext TP_GlobalIgnore
  //     registrations; every BODY touching their members is guarded, so these
  //     opaque classes just satisfy signatures + the ignore-class calls. ---
  TwwDBComboBox = class(TObject) end;
  TwwDBLookupCombo = class(TObject) end;
  TwwDBComboDLG = class(TObject) end;
  TwwImageCombo = class(TObject) end;
  TwwDBGrid = class(TObject) end;
  TwwDBRichEdit = class(TObject) end;
  TwwDBLookupList = class(TObject) end;
  TwwDBSpinEdit = class(TObject) end;
  TwwDBEdit = class(TObject) end;

  // --- Raize (Rz*) stand-ins. Visual widgets (tree/tab/panel/splitter/menu-
  //     button/rich-edit/checkbox/combo) used in display helpers + GUI-only
  //     object-pointer fields in calc records (TRzMenuButton in TDimRecord).
  //     Bodies touching members are {$IFDEF LEAPGUI}-guarded; TRzLauncher is
  //     NOT here -- its launch sites swap to _HeadlessSpawnAndWait. ---
  // --- Map objects kept in the region records (TRegionRecord). LEAPCalc draws no maps, so the fields stay nil. ---
  TmwShape = class(TObject) end;
  TmwImage = class(TObject) end;
  TmwGrid = class(TObject) end;

  TRzTreeView = class(TObject) end;
  TRzTabSheet = class(TObject) end;
  TRzSplitter = class(TObject) end;
  TRzPanel = class(TObject) end;
  TRzMenuButton = class(TObject) end;
  TRzRichEdit = class(TObject) end;
  TRzDBCheckbox = class(TObject) end;
  TRzCheckTree = class(TObject) end;
  TRzImageComboBox = class(TObject) end;
  TRzGroup = class(TObject) end;
  TRzDBEdit = class(TObject) end;
  TRzBitBtn = class(TObject) end;

  // --- Palette manager stand-in. The real ColorPalettes object lives in the
  //     TeeChart palette unit and only ever recolors charts (pure
  //     visualization, never touches calc). This no-op keeps the palette
  //     bookkeeping functions (TxtToPal, InitPalettes, AddCustomPalettes,
  //     GetPaletteIndexFromName/Name) compiling and runnable in the worker. ---
  TL2KColorPaletteShim = class
  private
    FNames: TStringList;
    function GetItem(Index: integer): string;
    function GetCount: integer;
  public
    constructor Create;
    destructor Destroy; override;
    property Items[Index: integer]: string read GetItem; default;
    property Count: integer read GetCount;
    procedure Clear;
    function RegisterPalette(const AName: string; const AColors: array of TColor): integer;
    procedure ApplyPalette(AChart: TChart; AIndex: integer);
  end;

var
  ColorPalettes: TL2KColorPaletteShim;
{$ENDIF}

implementation

{$IFNDEF LEAPGUI}
constructor TL2KProgressDialog.Create(AOwner: TObject);
begin
  inherited Create;
  subpanel := TL2KProgressShimPanel.Create;
  ProgBar := TL2KProgressShimBar.Create;
end;

destructor TL2KProgressDialog.Destroy;
begin
  subpanel.Free;
  ProgBar.Free;
  inherited;
end;

procedure TL2KProgressDialog.Show;
begin
end;

procedure TL2KProgressDialog.Update;
begin
end;

procedure TL2KProgressDialog.Repaint;
begin
end;

procedure TL2KProgressDialog.Close;
begin
end;

constructor TL2KColorPaletteShim.Create;
begin
  inherited Create;
  FNames := TStringList.Create;
end;

destructor TL2KColorPaletteShim.Destroy;
begin
  FNames.Free;
  inherited;
end;

function TL2KColorPaletteShim.GetItem(Index: integer): string;
begin
  if (Index >= 0) and (Index < FNames.Count) then
    result := FNames[Index]
  else
    result := '';
end;

function TL2KColorPaletteShim.GetCount: integer;
begin
  result := FNames.Count;
end;

procedure TL2KColorPaletteShim.Clear;
begin
  FNames.Clear;
end;

function TL2KColorPaletteShim.RegisterPalette(const AName: string; const AColors: array of TColor): integer;
begin
  result := FNames.Add(AName);
end;

procedure TL2KColorPaletteShim.ApplyPalette(AChart: TChart; AIndex: integer);
begin
  // worker never renders charts
end;
{$ENDIF}

{$IFNDEF LEAPGUI}
initialization
  ColorPalettes := TL2KColorPaletteShim.Create;

finalization
  ColorPalettes.Free;
{$ENDIF}

end.
