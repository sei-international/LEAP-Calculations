// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       IBC
//  Purpose:    The link between LEAP and the Integrated Benefits Calculator (IBC) for air pollution and health impacts.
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

unit IBC;

// The link between LEAP and IBC (the Integrated Benefits Calculator), built into LEAP.
//
// This replaces the four VBScript files of the IBC link. Three used to run as calculation events:
//   IBCBeforeCalc.vbs     -> IBCBeforeCalc     (once, before the calculation)
//   IBCAfterScenario.vbs  -> IBCAfterScenario  (after each scenario)
//   IBCAfterCalc.vbs      -> IBCAfterCalc      (once, after every scenario)
// and the fourth is the Analysis View's "Check IBC" command:
//   IBCCheckUp.vbs        -> IBCCheckUp        (see "Checking an area's structure" below)
//
// Why: the scripts kept IBC areas out of parallel calculation, needed signing, depended on
// the Windows script engine being installed and working, and were slow -- every value went
// through the automation interface. Nothing here is read by any scenario's energy
// calculation: the per-scenario step writes IBC's input files from that scenario's own
// results and runs IBC.EXE, and only the final step writes back into the model (the IBC
// Indicator expressions), after every scenario has been calculated. So the order in which
// parallel workers finish cannot change what IBC produces.
//
// The behavior follows version 5.7 of the scripts (6/12/2026), with these differences:
// * Numbers go to IBC with "." as the decimal separator whatever the Windows setting. The
//   scripts read the separators from the registry and swapped characters; one header value
//   ([Degree of SLCP mitigation]) was never converted and went out with a decimal comma.
// * Expressions are written to LEAP with LEAP's own list separator (gl.ListSeparator),
//   which is what the expression parser expects.
// * IBC is not run for Current Accounts: nothing ever read its output. The Current Accounts
//   expressions come, as before, from the first calculated scenario's results.
// * An expression is written only when its value has changed, so a recalculation that
//   changes nothing no longer marks every IBC expression (and so the area) as edited. Its
//   note is now just "?From IBC": the date and time the scripts added changed the text on
//   every run.
// * Errors are reported directly instead of through Script.ERR.
//
// IBC 1.23 (the scripts of 10/18/2026) adds morbidity: cases of illness from PM2.5, beside the
// deaths. An area has it when it has a Disease Morbidity Rates branch, which holds the incidence
// rates and the coefficients of seven illnesses (Check IBC adds it to every area). The same
// version moved the existing branches: Key Assumptions\Disease Rates is now Disease Mortality
// Rates, and Indicators\Premature Deaths and Years of Life Lost now sit under Indicators\Health
// Impacts\Mortality, beside the new Health Impacts\Morbidity. CGH 2026-10-19
// Areas still laid out the earlier way are calculated as they are, without morbidity: see "Where
// IBC's branches are" below. Check IBC moves them to the new layout. CGH 2026-10-20
//
// IBC\IBCLog.Txt is still written, as before, for anyone diagnosing an IBC run.
//
// The old scripts (all four) can still be used, for comparison, by putting a file named IBCScripts.yes
// in the LEAP program folder (see IBCUseScripts in LEAPUtil). CGH 2026-10-03

interface

{$I LEAPDEFINES.INC}

uses
  SysUtils;

// Checks that the area has the branches IBC needs, and clears IBC's input and output folders.
procedure IBCBeforeCalc;

// Writes IBC's input files for one calculated scenario and runs IBC.EXE on them. OnlyRegionID
// limits the files to one region (a parallel worker's cell); -1 is every region IBC calculates.
procedure IBCAfterScenario(const ScenarioID: integer; const OnlyRegionID: integer = -1);

// Reads IBC's results for every calculated scenario back into the IBC Indicator expressions.
procedure IBCAfterCalc;

// Stops every IBC.EXE run still going: the calculation was cancelled.
procedure IBCStopRuns;

// A parallel worker's cell, a stochastic run: IBC.EXE for this scenario and region, waited for,
// and its results read back into the run scenario's Indicator expressions in the worker's own
// copy of the area. Nothing is written for Current Accounts, and nothing comes back to LEAP
// but the run's bin, which the worker's indicator pass fills. CGH 2026-10-31
procedure IBCRunForCell(const ScenarioID, RegionID: integer);
procedure IBCReadBackForCell(const ScenarioID, RegionID: integer);

// What the IDE shows while IBC works: the progress dialog's step line and its time line. Left
// nil in LEAPCalc, which has no dialog. Set by MainForm.
var
  IBCShowStep: procedure(const Text: string) = nil;
  IBCTimeTick: procedure = nil;
  IBCInStochasticLoop: function: boolean = nil;

{$IFDEF LEAPGUI}
// The Analysis View's "Check IBC" command: first says what it found and what it would do, and asks
// (ExtraPrompt, if given, goes at the top of that question). Then moves an older area's IBC branches
// to their IBC 1.23 places, adds every one the area lacks, and writes what it did to LogFile. False,
// with nothing changed, if the user says no, if there is nothing to do, or if the area's country
// cannot be used with IBC.
function IBCCheckUp(const LogFile, ExtraPrompt: string): boolean;
{$ENDIF}

implementation

uses
  Windows, Classes, Math, StrUtils, IOUtils, Generics.Collections, Variants, gnugettext,
  {$IFDEF LEAPGUI} Vcl.Dialogs, Vcl.Controls, Leap_TLB, MainForm, Auto_LEAPApplication, {$ENDIF} // IBCCheckUp only
  LEAPUtil{$IFDEF LEAPGUI}, LEAPUtilGUI, DictionaryModuleGUI, ResultsGUI{$ENDIF}, ExpressionUnit, DM, Results, ScenarioExprCache, DictionaryModule, SEInxTable, ExprDependency,
  CalcProfile; // sub-timers, marker-gated. CGH 2026-10-22

procedure ShowStep(const Text: string);
begin
  if Assigned(IBCShowStep) then
    IBCShowStep(Text);
end;

function InStochasticLoop: boolean;
begin
  result := Assigned(IBCInStochasticLoop) and IBCInStochasticLoop;
end;

const
  IBCVer = '1.23.1-dev'; // the version of IBC.EXE these files are written for, and read from
  IBCExeVer = '1.23.1'; // the same version as numbers, which is all IBC.EXE's version resource can hold
  IBCRunFileName = 'IBCInput_List_%d.txt'; // one per scenario, so runs can overlap
  IBCErrorsFileName = 'IBCErrors.log';
  IBCLogFileName = 'IBCLog.Txt';
  OutputFolderName = 'Output';
  InputFolderName = 'Input';

  // Branch names, exactly as the IBC template uses them
  InputAgeGroups: array [0 .. 11] of string = ('Less than 5 years', 'Age 30 to 34 years', 'Age 35 to 39 years', 'Age 40 to 44 years', 'Age 45 to 49 years', 'Age 50 to 54 years',
    'Age 55 to 59 years', 'Age 60 to 64 years', 'Age 65 to 69 years', 'Age 70 to 74 years', 'Age 75 to 79 years', 'More than 80 years');
  OutputAgeGroups: array [0 .. 3] of string = ('Less than 5 years', 'Age 30 to 50 years', 'Age 50 to 70 years', 'Over 70 years');
  Genders: array [0 .. 1] of string = ('Female', 'Male');
  PMPollutants: array [0 .. 5] of string = ('Black Carbon', 'NH3', 'NOx', 'Organic Carbon', 'Other', 'SO2'); // in IBC's result-file order
  CheckDiseases: array [0 .. 4] of string = ('ALRI', 'Ischaemic Heart Disease', 'COPD', 'Stroke', 'Lung Cancer');
  ResultDiseases: array [0 .. 4] of string = ('ALRI', 'COPD', 'Ischaemic Heart Disease', 'Lung Cancer', 'Stroke'); // in IBC's result-file order
  Crops: array [0 .. 3] of string = ('Maize', 'Rice', 'Soy', 'Wheat');
  EmittingRegions: array [0 .. 1] of string = ('From National Emissions', 'From Rest of World Emissions');
  NaturalBackground = 'From Natural Background';
  ResultSources: array [0 .. 2] of string = ('From National Emissions', NaturalBackground, 'From Rest of World Emissions'); // in IBC's result-file order
  ResultGenders: array [0 .. 1] of string = ('female', 'male');
  TChangePollutants: array [0 .. 16] of string = ('Black Carbon Aerosol', 'Organic Carbon Aerosol', 'SOx Aerosol', 'NOx Aerosol', 'NHx Aerosol', 'Ozone', 'CH4_CO', 'CH4_NMVOC', 'CH4_NOx',
    'CH4_direct', 'CO2', 'N2O', 'HFC125', 'HFC134A', 'HFC143A', 'HFC152A', 'HFC23'); // in IBC's result-file order

  // Input file: the five-year age groups IBC reads (one of which, 6 to 29, LEAP does not hold)
  InputFileAgeGroups: array [0 .. 12] of string = ('Less than 5 years', 'Age 6 to 29 years', 'Age 30 to 34 years', 'Age 35 to 39 years', 'Age 40 to 44 years', 'Age 45 to 49 years',
    'Age 50 to 54 years', 'Age 55 to 59 years', 'Age 60 to 64 years', 'Age 65 to 69 years', 'Age 70 to 74 years', 'Age 75 to 79 years', 'More than 80 years');
  InputDiseases: array [0 .. 6, 0 .. 1] of string = (('ALRI Disease', 'yo_alri'), ('Ischaemic Heart Disease', 'yo_ihd'), ('COPD', 'yo_copd'), ('Stroke', 'yo_stroke'), ('Lung Cancer', 'yo_lc'),
    ('Cardiopulmonary Disease', 'yo_cardiopulmonary'), ('Respiratory Disease', 'yo_respiratory'));
  // IBC's pollutant code, and the LEAP effect it is read from
  InputEmissions: array [0 .. 15, 0 .. 1] of string = (('co', 'CO'), ('ch4', 'CH4'), ('nmvoc', 'NMVOC'), ('nox', 'NOX'), ('so2', 'SO2'), ('nh3', 'NH3'), ('other_pm', ''), ('bc', 'BC'),
    ('oc', 'OC'), ('co2', 'CO2'), ('n2o', 'N2O'), ('hfc-125', 'HFC-125'), ('hfc-134a', 'HFC-134a'), ('hfc-143a', 'HFC-143a'), ('hfc-152a', 'HFC-152a'), ('hfc-23', 'HFC-23'));

  // Morbidity (IBC 1.22 and later): the illnesses, as branch names, in IBC's result-file order,
  // and IBC's code for each in the input file. Preterm Birth is the odd one out: it has a single
  // rate (per live birth) rather than one per gender and age, and its results are not split by
  // gender and age either.
  PretermBirth = 'Preterm Birth';
  // The morbidity indicators, below the IBC indicators (Indicators or Indicators\IBC). Each level
  // holds one kind of thing, as the mortality indicators do, so that Results view lines them up:
  // Cases\PM2p5\<Female, Male>\<age>\<illness>\Outdoor\<pollutant>\<origin>, and the births beside
  // the genders: Cases\PM2p5\Infants\Newborn\Preterm Births\Outdoor\... CGH 2026-10-23
  MorbidityIndRoot = 'Health Impacts\Morbidity\Cases\PM2p5';
  PretermBirthsInd = 'Infants\Newborn\Preterm Births'; // below MorbidityIndRoot
  MorbidityDiseases: array [0 .. 6, 0 .. 1] of string = (('Asthma', 'asthma'), ('Bronchitis', 'bronchitis'), ('Dementia', 'dementia'), ('Diabetes', 'diabetes'),
    ('Non fatal heart attacks', 'nonfatal_mi'), ('Non fatal strokes', 'nonfatal_stroke'), (PretermBirth, 'preterm'));
  DiseaseMorbidityRates = 'Disease Morbidity Rates';
  OldDiseaseMorbidityRates = 'Disease Incidence Rates'; // its name before 2026-10-23

  // Result sections. Only 1, 6, 7 and 10 are written for urban IBC.
  secConcentration = 1;
  secOzoneConcentration = 2;
  secM7M12 = 3;
  secOzoneDeaths = 4;
  secOzoneYLL = 5;
  secPM25Deaths = 6;
  secPM25YLL = 7;
  secCropLoss = 8;
  secTemperature = 9;
  secPM25Morbidity = 10;

type
  TBranchVariable = record
    BranchID, VariableID: integer;
  end;

  // One IBC result file: its sections, each a list of its non-blank lines
  // One section of an IBC result file: its non-blank lines split into fields once, and the row of
  // each label (the first field: "country-bc-alri-f", "natural", "deaths_f"...). CGH 2026-10-20
  TIBCSection = class
    Rows: TList<TArray<string>>;
    Labels: TDictionary<string, integer>; // lower case, without quotes
    constructor Create;
    destructor Destroy; override;
  end;

  TIBCResultFile = TObjectDictionary<string, TIBCSection>;

var
  BVCache: TDictionary<string, TBranchVariable>;
  IBCRanFor: TList<integer>; // the scenarios IBC.EXE was run for in this calculation (cleared before it)

  /// /////////////////////////////////////////////////////////
  // Shared helpers

function Invariant: TFormatSettings; inline;
begin
  result := TFormatSettings.Invariant;
end;

function NumToIBC(const Value: double): string;
// A number as IBC reads it: "." for decimals, whatever the Windows setting.
begin
  result := FloatToStr(Value, Invariant);
end;

function Quoted(const Txt: string): string;
begin
  result := '"' + trim(Txt) + '"';
end;

function IBCFolder: string;
begin
  result := IncludeTrailingPathDelimiter(IncludeTrailingPathDelimiter(gl.LEAPAreasFolder + gl.CurrentArea) + 'IBC');
end;

procedure IBCLog(const Txt: string; const Reset: boolean = false);
// IBC\IBCLog.Txt, as the scripts kept it. Never allowed to stop a calculation.
begin
  try
    if Reset then
      TFile.WriteAllText(IBCFolder + IBCLogFileName, Txt + sLineBreak, TEncoding.ANSI)
    else
      TFile.AppendAllText(IBCFolder + IBCLogFileName, Txt + sLineBreak, TEncoding.ANSI);
  except
    on E: Exception do
      LogMsg('IBC log could not be written: ' + E.Message);
  end;
end;

procedure IBCError(const ScenarioID: integer; const Msg: string; const SupportingScreen: integer = spScnBasicParams; const Page: integer = 9);
// Stops the calculation with an IBC error, reported the way a script error was.
// The box offers the IBC settings, or (spScnInstallIBC) to install IBC again.
var
  YearID: integer;
begin
  IBCLog('Error: ' + Msg);
  YearID := IIF(IsCA(ScenarioID), gl.BaseYear, gl.FirstScenarioYear);
  datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, YearID, DMDActivityLevelID, 0, _('IBC Error'), Msg, false, true, false, SupportingScreen, Page);
end;

function ShowIBCOzone: boolean;
begin
  result := gl.ShowTransformation and gl.ShowEnvironment and gl.IncNonEnergy and gl.IncIndicators and gl.UseIBC and gl.IBCOzone;
end;

function ShowUrbanIBC: boolean;
begin
  result := gl.ShowTransformation and gl.ShowEnvironment and gl.IncNonEnergy and gl.IncIndicators and gl.UseIBC and gl.IsUrbanIBCArea;
end;

function BranchExists(const Path: string): boolean;
var
  VariableID: integer;
begin
  result := GetBranchIDFromFullName(trim(Path), VariableID) <> 0;
end;

/// /////////////////////////////////////////////////////////
// Where IBC's branches are
//
// Two layouts are read, and each group of branches is found in whichever the area has:
// * IBC 1.23 (what Check IBC makes): under Key Assumptions\IBC and Indicators\IBC, with Disease
//   Mortality Rates, and the deaths and years of life lost under Health Impacts\Mortality.
// * Earlier versions: directly under Key Assumptions and Indicators, or under their IBC branches,
//   with Disease Rates, and Premature Deaths and Years of Life Lost directly under the root.
// An area of the earlier kind has no Disease Morbidity Rates, so morbidity is simply not
// calculated for it. A group missing from both is given its IBC 1.23 place, so that the message
// about it names where it belongs. The answers are kept until the next step starts (ClearIBCPlaces):
// nothing moves while a calculation runs. CGH 2026-10-20

var
  IBCPlaces: TDictionary<string, string>;
  // The results IBCAfterCalc last wrote this session, so that an unchanged one is not compiled
  // again (see _WriteExpression), and the area they belong to
  WrittenResults: TDictionary<string, string>;
  WrittenResultsArea: string;

procedure ClearIBCPlaces;
begin
  IBCPlaces.Clear;
end;

function IBCPlace(const Kind, Group: string; const Candidates: array of string): string;
// The first of Candidates in the area (all full branch names), remembered under Kind and Group.
// None there: the first candidate, or the second when the root's IBC branch does not exist.
var
  i, p: integer;
begin
  if IBCPlaces.TryGetValue(Kind + LowerCase(Group), result) then
    exit;
  result := '';
  for i := 0 to High(Candidates) do
    if BranchExists(Candidates[i]) then
      begin
        result := Candidates[i];
        break;
      end;
  if result = '' then
    begin
      p := Pos('\IBC\', Candidates[0]); // "Key Assumptions\IBC" of "Key Assumptions\IBC\Demographics"
      if (p = 0) or (Length(Candidates) < 2) or BranchExists(Copy(Candidates[0], 1, p + 3)) then
        result := Candidates[0]
      else
        result := Candidates[1];
    end;
  IBCPlaces.Add(Kind + LowerCase(Group), result);
end;

function SplitFirst(const Path: string; out Rest: string): string;
// The first part of Path ("Demographics" of "Demographics\Population:Activity Level"), and the rest
// after it, starting at its separator ("\Population:Activity Level").
var
  i: integer;
begin
  i := 1;
  while (i <= Length(Path)) and not CharInSet(Path[i], ['\', ':']) do
    inc(i);
  result := Copy(Path, 1, i - 1);
  Rest := Copy(Path, i, MaxInt);
end;

function KAPath(const Sub: string): string;
// One of IBC's key assumptions, given its path below the IBC key assumptions in IBC 1.23 terms
// ("Disease Mortality Rates\Male", with or without ":Variable" after it), as a full branch name.
var
  Group, Rest: string;
begin
  Group := SplitFirst(Sub, Rest);
  if SameText(Group, 'Disease Mortality Rates') then
    result := IBCPlace('KA:', Group, ['Key Assumptions\IBC\' + Group, 'Key Assumptions\' + Group, 'Key Assumptions\IBC\Disease Rates', 'Key Assumptions\Disease Rates'])
  else if SameText(Group, DiseaseMorbidityRates) then
    result := IBCPlace('KA:', Group, ['Key Assumptions\IBC\' + Group, 'Key Assumptions\' + Group, 'Key Assumptions\IBC\' + OldDiseaseMorbidityRates,
      'Key Assumptions\' + OldDiseaseMorbidityRates])
  else
    result := IBCPlace('KA:', Group, ['Key Assumptions\IBC\' + Group, 'Key Assumptions\' + Group]);
  result := result + Rest;
end;

function IndPath(const Sub: string): string;
// One of IBC's indicators, likewise ("Health Impacts\Mortality\Premature Deaths\PM2p5").
const
  Mortality = 'Health Impacts\Mortality\';
var
  Group, Rest, Old: string;
begin
  if StartsText(Mortality, Sub) then
    begin
      // Premature Deaths and Years of Life Lost: earlier versions had them directly under the root
      Old := SplitFirst(Copy(Sub, Length(Mortality) + 1, MaxInt), Rest);
      Group := Mortality + Old;
      result := IBCPlace('IND:', Group, ['Indicators\IBC\' + Group, 'Indicators\' + Group, 'Indicators\IBC\' + Old, 'Indicators\' + Old]);
    end
  else
    begin
      Group := SplitFirst(Sub, Rest);
      result := IBCPlace('IND:', Group, ['Indicators\IBC\' + Group, 'Indicators\' + Group]);
    end;
  result := result + Rest;
end;

function HasMorbidity: boolean;
// Whether IBC is to calculate morbidity: the area has every illness's two coefficients. IBC
// needs the complete set of morbidity rows once any one of them is given, so it is all or none.
// An area made before IBC 1.23 has none of them, and is calculated without morbidity.
var
  i: integer;
  DRoot: string;
begin
  result := false;
  if not BranchExists(KAPath(DiseaseMorbidityRates)) then
    exit;
  for i := 0 to High(MorbidityDiseases) do
    begin
      DRoot := KAPath(DiseaseMorbidityRates + '\' + MorbidityDiseases[i, 0]);
      if not(BranchExists(DRoot + '\Beta') and BranchExists(DRoot + '\Minimum PM2p5 risk level')) then
        exit;
    end;
  result := true;
end;

/// /////////////////////////////////////////////////////////
// The IBC tree
//
// Every branch IBC uses, described once: Check IBC builds the tree from this list, and the check
// before a calculation tests the area against it, so the two cannot disagree. (Reading IBC's
// results back still walks the branches in its own order, which is the order of IBC's result
// files.) Paths are below the IBC key assumptions or indicators, in IBC 1.23 terms; KAPath and
// IndPath turn them into an area's own full names. Parents come before their children.
//
// Needed marks what the calculation steps read or write; the rest (categories, the Indoor death
// branches, Economic Damages and so on) are built for the user's sake and not checked. AP Scaling
// is the one branch needed but not built: it comes with the IBC template. CGH 2026-10-20

type
  TIBCNodeKind = (inKACategory, inKA, inIndCategory, inIndicator);

  TIBCNode = record
    Kind: TIBCNodeKind;
    Path, Scale, UnitName, Default, Notes: string;
    Needed, Built: boolean;
  end;

  TIBCOptions = record
    OzoneHealth, OzoneVegetation, Indoor, Urban, Morbidity: boolean;
  end;

const
  // Diseases in the mortality rates and death indicators, in tree order. Of these, the deaths are
  // calculated for the first five (ALRI for the under-fives only, the next four for other ages).
  TreeMortalityDiseases: array [0 .. 6] of string = ('ALRI', 'Ischaemic Heart Disease', 'COPD', 'Stroke', 'Lung Cancer', 'Cardiopulmonary Disease', 'Respiratory Disease');
  TreePollutants: array [0 .. 5] of string = ('Black Carbon', 'Organic Carbon', 'NOx', 'SO2', 'NH3', 'Other');
  TreeTChangePollutants: array [0 .. 16] of string = ('CO2', 'CH4_direct', 'Black Carbon Aerosol', 'Organic Carbon Aerosol', 'SOx Aerosol', 'NOx Aerosol', 'NHx Aerosol', 'Ozone', 'CH4_CO',
    'CH4_NMVOC', 'CH4_NOx', 'N2O', 'HFC125', 'HFC134A', 'HFC143A', 'HFC152A', 'HFC23');
  // Life expectancy (years) for each of InputFileAgeGroups
  DefaultLifeExpectancy: array [0 .. 12] of string = ('63.7', '55', '39.3', '35.2', '31', '26.8', '22.8', '19', '15.5', '12.3', '9.5', '7.2', '5.3');

function IBCOptions(const Morbidity: boolean): TIBCOptions;
// What the area calculates, as the calculation steps decide it
var
  Country: TCountryRecord;
  CheckOzone: boolean;
begin
  CheckOzone := ShowIBCOzone;
  Country := GetCountryFromName(gl.AreaCountryName);
  result.OzoneHealth := CheckOzone and (Country.CountryID <> -1) and Country.IBC_O3Health;
  result.OzoneVegetation := CheckOzone and (Country.CountryID <> -1) and Country.IBC_O3Veg;
  result.Indoor := gl.ShowTransformation and gl.ShowEnvironment and gl.IncNonEnergy and gl.IncIndicators and gl.UseIBC and gl.UseIndoorPollution; // LEAP.ShowIndoorAirPollution
  result.Urban := ShowUrbanIBC;
  result.Morbidity := Morbidity;
end;

function IBCTree(const Opt: TIBCOptions): TArray<TIBCNode>;
var
  Nodes: TList<TIBCNode>;
  Gender, Disease, Cat, Age, Crop, Region, Pollutant, ImpactType, Root, AgeRoot: string;
  i, k: integer;
  OzoneHealth, OzoneVegetation: boolean;

  procedure _Add(const Kind: TIBCNodeKind; const Path, Scale, UnitName, Default, Notes: string; const Needed: boolean; const Built: boolean = true);
  var
    N: TIBCNode;
  begin
    N.Kind := Kind;
    N.Path := Path;
    N.Scale := Scale;
    N.UnitName := UnitName;
    N.Default := Default;
    N.Notes := Notes;
    N.Needed := Needed;
    N.Built := Built;
    Nodes.Add(N);
  end;

  procedure _KACat(const Path, Notes: string);
  begin
    _Add(inKACategory, Path, '', '', '', Notes, false);
  end;

  procedure _KA(const Path, Scale, UnitName, Default, Notes: string; const Needed: boolean);
  begin
    _Add(inKA, Path, Scale, UnitName, Default, Notes, Needed);
  end;

  procedure _IndCat(const Path, Notes: string);
  begin
    _Add(inIndCategory, Path, '', '', '', Notes, false);
  end;

  procedure _Ind(const Path, Scale, UnitName, Default, Notes: string; const Needed: boolean);
  begin
    _Add(inIndicator, Path, Scale, UnitName, Default, Notes, Needed);
  end;

  procedure _AgeGroups(const Path, UnitName, Default, CatNotes, Notes: string; const IsLifeExpectancy: boolean);
  // A category of one key assumption per input age group. IBC reads all but 6 to 29.
  var
    a: integer;
  begin
    _KACat(Path, CatNotes);
    for a := 0 to High(InputFileAgeGroups) do
      if IsLifeExpectancy then
        _KA(Path + '\' + InputFileAgeGroups[a], '', UnitName, DefaultLifeExpectancy[a], Notes, InputFileAgeGroups[a] <> 'Age 6 to 29 years')
      else
        _KA(Path + '\' + InputFileAgeGroups[a], '', UnitName, Default, Notes, InputFileAgeGroups[a] <> 'Age 6 to 29 years');
  end;

  procedure _OutdoorSources(const Path, UnitName: string; const Needed: boolean);
  // Path\Outdoor, with From Natural Background and each pollutant from each emitting region
  var
    P, R: string;
  begin
    _IndCat(Path + '\Outdoor', '');
    _Ind(Path + '\Outdoor\' + NaturalBackground, '', UnitName, '', '', Needed);
    for P in TreePollutants do
      begin
        _IndCat(Path + '\Outdoor\' + P, '');
        for R in EmittingRegions do
          _Ind(Path + '\Outdoor\' + P + '\' + R, '', UnitName, '', '', Needed);
      end;
  end;

begin
  // Ozone, crop loss and temperature are not read back for urban IBC
  OzoneHealth := Opt.OzoneHealth and not Opt.Urban;
  OzoneVegetation := Opt.OzoneVegetation and not Opt.Urban;
  Nodes := TList<TIBCNode>.Create;
  try
    // Key assumptions
    _KA('Rest of World Mitigation Effort', '', 'Fraction', '0 ? enter a fraction from 0 (none) to 1 (max) for rest of world mitigation effort',
      'Rest of World Mitigation Effort (Fraction): Controls level of effort in rest of world to mitigate SLCPs. Parameter interpolates between baseline and maximal effort background emissions scenarios (based on results of IIASA Eclipse scenarios).',
      true);

    // Demographics
    _KACat('Demographics', 'Demographics: Various parameters related to population, population growth, population distribution by age and gender and life expectancy.');
    _KA('Demographics\Population', 'Million', 'People', '', 'Total national population.', true);
    _KA('Demographics\Births', 'Thousand', 'People', '', 'Total annual number of live births. Used by IBC to calculate preterm birth morbidity.', Opt.Morbidity);
    _AgeGroups('Demographics\Population Fraction', 'Fraction', '', 'Distribution of total national population within age groups. Fractions should sum to 1 across all ager groups.', '', false);
    _AgeGroups('Demographics\Female Fraction', 'Fraction', '0.5', 'Fraction of each age group that is female.', 'Fraction of age group that is female.', false);
    _KACat('Demographics\Life Expectancy', 'Female and male lfe expectancy');
    _AgeGroups('Demographics\Life Expectancy\Female', 'Years', '', 'Female life expectancy for each age group', 'Female life expectancy for age group (years).', true);
    _AgeGroups('Demographics\Life Expectancy\Male', 'Years', '', 'Male life expectancy for each age group', 'Male life expectancy for age group (years).', true);

    // Disease mortality rates
    _KACat('Disease Mortality Rates', 'Various parameters related to disease rates for males and females.');
    _KA('Disease Mortality Rates\Respiratory Disease Ozone Relative Risk', '', 'Rate', '1.04', 'Rate', true);
    for Gender in Genders do
      begin
        _KACat('Disease Mortality Rates\' + Gender, Gender + ' disease rates');
        for Disease in TreeMortalityDiseases do
          begin
            if Disease = 'ALRI' then
              Cat := 'ALRI Disease Rate'
            else
              Cat := Disease + ' Rate';
            _KACat('Disease Mortality Rates\' + Gender + '\' + Cat, '');
            for Age in InputFileAgeGroups do // 6 to 29 built, as the script did, though IBC does not read it
              if (Disease = 'ALRI') = (Age = 'Less than 5 years') then
                _KA('Disease Mortality Rates\' + Gender + '\' + Cat + '\' + Age, '', 'Rate', '', Cat + ': Baseline fraction of population in the age group suffering from the disease in any year',
                  Age <> 'Age 6 to 29 years');
          end;
      end;

    // Disease incidence rates, for morbidity
    if Opt.Morbidity then
      for i := 0 to High(MorbidityDiseases) do
        begin
          Disease := MorbidityDiseases[i, 0];
          Root := DiseaseMorbidityRates + '\' + Disease;
          if i = 0 then
            _KACat(DiseaseMorbidityRates, 'Various parameters related to disease incidence rates for males and females.');
          _KACat(Root, Disease + ' incidence rates and morbidity coefficients');
          if Disease = PretermBirth then
            _KA(Root + '\Rate', '', 'Fraction', '', Disease + ': Preterm births per live birth (fraction).', true)
          else
            for Gender in Genders do
              begin
                _KACat(Root + '\' + Gender, Gender + ' ' + LowerCase(Disease) + ' incidence rates');
                for Age in InputAgeGroups do
                  _KA(Root + '\' + Gender + '\' + Age, '', 'Rate', '', Disease + ': Baseline fraction of population in the age group suffering from the disease in any year', true);
              end;
          _KA(Root + '\Beta', '', 'Rate', '1.0', Disease + ': Relative risk per 1 ug/m3 of PM2.5. A value of 1.025 means a 2.5% higher risk for each additional 1 ug/m3. Must be 1 or greater.', true);
          _KA(Root + '\Minimum PM2p5 risk level', '', 'ug/m3', '0', Disease + ': Counterfactual PM2.5 concentration in ug/m3, below which no cases are attributed.', true);
        end;

    // Crop production
    _KACat('Crop Production', 'Annual baseline production of 4 major crops (maize, rice, wheat, soy).');
    for Crop in Crops do
      _KA('Crop Production\' + Crop + '_Production', 'Thousand', 'Tonnes', '', 'Annual baseline tonnes of production of crop.', true);

    // The scaling of outdoor deaths, which every death expression refers to: not built here
    _Add(inKA, 'AP Scaling\Outdoor', '', '', '', '', true, false);

    // Indicators: the top-level categories
    _IndCat('Outdoor Pollutant Concentrations', '');
    _IndCat('Health Impacts', '');
    if Opt.OzoneVegetation then
      _IndCat('Crop Loss', '');
    _IndCat('Climate Impacts', '');
    _IndCat('Economic Damages', '');
    _IndCat('Summary PM2p5 Premature Deaths', '');

    // Outdoor pollutant concentrations
    Root := 'Outdoor Pollutant Concentrations';
    _IndCat(Root + '\PM2p5', '');
    if Opt.OzoneVegetation then
      _IndCat(Root + '\Ozone Vegetation', '');
    if Opt.OzoneHealth then
      _IndCat(Root + '\Ozone Health', '');
    _Ind(Root + '\PM2p5\' + NaturalBackground, '', 'microgram/m3', '', '', true);
    for Pollutant in TreePollutants do
      begin
        _IndCat(Root + '\PM2p5\' + Pollutant, '');
        for Region in EmittingRegions do
          _Ind(Root + '\PM2p5\' + Pollutant + '\' + Region, '', 'microgram/m3', '', '', true);
      end;
    if Opt.OzoneVegetation then
      for Crop in Crops do
        begin
          _IndCat(Root + '\Ozone Vegetation\' + Crop, '');
          for Region in EmittingRegions do
            _Ind(Root + '\Ozone Vegetation\' + Crop + '\' + Region, '', 'ppb', '', '', OzoneVegetation);
        end;
    if Opt.OzoneHealth then
      for Region in EmittingRegions do
        _Ind(Root + '\Ozone Health\' + Region, '', 'ppb', '', '', OzoneHealth);

    // Premature deaths and years of life lost
    _IndCat('Health Impacts\Mortality', 'Mortality');
    for i := 0 to 1 do
      begin
        if i = 0 then
          ImpactType := 'Premature Deaths'
        else
          ImpactType := 'Years of Life Lost';
        Root := 'Health Impacts\Mortality\' + ImpactType;
        _IndCat(Root, ImpactType);
        _IndCat(Root + '\PM2p5', ImpactType + ' due to PM2.5');
        if Opt.OzoneHealth then
          _IndCat(Root + '\Ozone', ImpactType + ' due to Ozone');
        for Gender in Genders do
          begin
            _IndCat(Root + '\PM2p5\' + Gender, Gender + ' ' + LowerCase(ImpactType) + ' due to PM 2.5');
            for Age in OutputAgeGroups do
              begin
                AgeRoot := Root + '\PM2p5\' + Gender + '\' + Age;
                _IndCat(AgeRoot, '');
                for k := 0 to 4 do // ALRI for the under-fives; the next four diseases for every other age
                  if (Age = 'Less than 5 years') = (k = 0) then
                    begin
                      Disease := TreeMortalityDiseases[k];
                      _IndCat(AgeRoot + '\' + Disease, '');
                      if i = 0 then
                        if Opt.Indoor then
                          _Ind(AgeRoot + '\' + Disease + '\Indoor', '', 'People', 'IndoorDeaths()', '', false) // built in since 2026-10-29; was Call(IndoorDeaths) of Functions.vbs
                        else
                          _Ind(AgeRoot + '\' + Disease + '\Indoor', '', 'People', '0', '', false);
                      _OutdoorSources(AgeRoot + '\' + Disease, 'People', true);
                    end;
              end;
            if Opt.OzoneHealth then
              begin
                AgeRoot := Root + '\Ozone\' + Gender;
                _IndCat(AgeRoot, Gender + ' ' + LowerCase(ImpactType) + ' due to Ozone');
                _IndCat(AgeRoot + '\Age over 30', '');
                _IndCat(AgeRoot + '\Age over 30\Respiratory Disease', '');
                _IndCat(AgeRoot + '\Age over 30\Respiratory Disease\Outdoor', '');
                _IndCat(AgeRoot + '\Age over 30\Respiratory Disease\Outdoor\Ozone Precursors', '');
                for Region in EmittingRegions do
                  _Ind(AgeRoot + '\Age over 30\Respiratory Disease\Outdoor\Ozone Precursors\' + Region, '', 'People', '', '', OzoneHealth);
              end;
          end;
      end;

    // Morbidity
    if Opt.Morbidity then
      begin
        Root := MorbidityIndRoot;
        _IndCat('Health Impacts\Morbidity', 'Morbidity');
        _IndCat('Health Impacts\Morbidity\Cases', 'Cases of illness');
        _IndCat(Root, 'Incidence due to PM2.5');
        for Gender in Genders do
          begin
            _IndCat(Root + '\' + Gender, Gender + ' incidence due to PM 2.5');
            // Every illness under every age group: IBC gives all four age columns for all of them,
            // and ages an illness does not apply to come back as zero.
            for Age in OutputAgeGroups do
              begin
                AgeRoot := Root + '\' + Gender + '\' + Age;
                _IndCat(AgeRoot, '');
                for k := 0 to High(MorbidityDiseases) do
                  if MorbidityDiseases[k, 0] <> PretermBirth then
                    begin
                      _IndCat(AgeRoot + '\' + MorbidityDiseases[k, 0], '');
                      _OutdoorSources(AgeRoot + '\' + MorbidityDiseases[k, 0], 'Cases', true);
                    end;
              end;
          end;
        _IndCat(Root + '\Infants', '');
        _IndCat(Root + '\Infants\Newborn', '');
        _IndCat(Root + '\' + PretermBirthsInd, 'Preterm births due to PM 2.5');
        _OutdoorSources(Root + '\' + PretermBirthsInd, 'Cases', true);
      end;

    // Crop loss
    if Opt.OzoneVegetation then
      for Crop in Crops do
        begin
          _IndCat('Crop Loss\' + Crop, '');
          for Region in EmittingRegions do
            _Ind('Crop Loss\' + Crop + '\' + Region, 'Thousand', 'Tonnes', '', '', OzoneVegetation);
        end;

    // Climate impacts
    Root := 'Climate Impacts\Global Temperature Change due to Country Emissions';
    _IndCat(Root, '');
    for Pollutant in TreeTChangePollutants do
      _Ind(Root + '\' + Pollutant, 'Thousandth', 'Degree C', '', '', not Opt.Urban);

    // Economic damages (their formulas are written by Check IBC)
    Root := 'Economic Damages';
    _IndCat(Root + '\Mortality', 'Calculates economic damages from premature mortality due to air pollution.');
    _Ind(Root + '\Mortality\Total_Deaths', '', 'People', '', 'The total number of premture deaths from air pollution (calculated in IBC).', false);
    _Ind(Root + '\Mortality\Value_of a Statistical Human Life', 'Million', '$/Person', '', 'The average economic value of a statistical human life.', false);
    _Ind(Root + '\Mortality\Economic Cost', 'Billion', '$', '', 'Total economic costs of premature deaths from air pollution', false);
    if Opt.OzoneVegetation then
      begin
        _IndCat(Root + '\Crops', 'Calculates economic damages from crop losses due to air pollution.');
        for Crop in Crops do
          begin
            _IndCat(Root + '\Crops\' + Crop, '');
            _Ind(Root + '\Crops\' + Crop + '\Crop_Losses', 'Thousand', 'Tonnes', '', 'The physical loss of crop.', false);
            _Ind(Root + '\Crops\' + Crop + '\Price', '', '$/Tonne', '', 'The price of the crop.', false);
            _Ind(Root + '\Crops\' + Crop + '\Economic Cost', '', '$', '', 'The economic cost of the lost crop (price x tonnes).', false);
          end;
      end;
    _Ind(Root + '\Mortality Costs', 'Billion', '$', '', '', false);
    if Opt.OzoneVegetation then
      _Ind(Root + '\Crop Costs', 'Billion', '$', '', '', false);
    _Ind('Summary PM2p5 Premature Deaths\Indoor', '', 'People', '', '', false);
    _Ind('Summary PM2p5 Premature Deaths\Outdoor', '', 'People', '', '', false);

    result := Nodes.ToArray;
  finally
    Nodes.Free;
  end;
end;

function IBCNodePath(const Node: TIBCNode): string;
// A node's full name in this area (whichever layout it has)
begin
  if Node.Kind in [inKACategory, inKA] then
    result := KAPath(Node.Path)
  else
    result := IndPath(Node.Path);
end;

function ResultYears: TArray<integer>;
// The base year and every year that is a multiple of "results every", as the scripts used.
var
  Y: integer;
begin
  result := nil;
  for Y := gl.BaseYear to gl.EndYear do
    if (gl.WriteResultsEvery <= 1) or ((Y mod gl.WriteResultsEvery) = 0) or (Y = gl.BaseYear) then
      result := result + [Y];
end;

function RegionIsCalculated(const Region: TRegionRecord): boolean;
// Region.CalculateIBC, as the API defines it, or a single-region area.
begin
  if Length(RegionArray) = 1 then
    exit(true);
  result := gl.UseIBC and (gl.AreaScale in [ascMultinational, ascGlobal]) and Region.IncludeInResults and Region.IBC_PM25 and Region.IBC;
end;

function ResolveBV(const BVName: string): TBranchVariable;
// "Branch path:Variable" to IDs, the way LEAP.BranchVariable(...) reads it. Raises if not found.
var
  leftPart, varName, parmList, rightPart: string;
  nParm, ScenarioID, varBranchID, varVariableID: integer;
  aParm: TParmType;
begin
  if BVCache.TryGetValue(LowerCase(BVName), result) then
    exit;
  ScenarioID := CurrentAccountsID;
  if (not GetIdentifierWithParms(BVName, leftPart, varName, parmList, rightPart, nParm, aParm, AreaBranchID, ScenarioID)) or (trim(leftPart) <> '') or (trim(rightPart) <> '') or (nParm > 0)
    or (not IsValidVarref(false, varName, AreaBranchID, 0, FirstRegionID, ScenarioID, varBranchID, varVariableID)) then
    raise Exception.CreateFmt(_('IBC needs "%s", which is not in this area.'), [BVName]);
  result.BranchID := ReltoAbsBranchID(varBranchID, AreaBranchID);
  result.VariableID := varVariableID;
  BVCache.Add(LowerCase(BVName), result);
end;

/// /////////////////////////////////////////////////////////
// Before the calculation

procedure WaitForIBCRuns(const CheckErrors: boolean); forward;

procedure IBCBeforeCalc;
// Clears IBC's input and output folders, and checks that the area has every branch the calculation
// steps read or write (see "The IBC tree"). Every missing branch is reported at once, each by the
// highest branch missing above it: a missing category stands for everything below it. Only what the
// calculation uses is checked, so an area that calculated before still does, whether or not it has
// the branches Check IBC adds for the user's sake (Economic Damages and so on). The scripts stopped
// at the first missing branch, and did not check several that the later steps read (Female Fraction,
// Life Expectancy, Crop Production, AP Scaling), which then stopped the calculation only after every
// scenario had been calculated. CGH 2026-10-20
const
  MaxListed = 15;
var
  Node: TIBCNode;
  Missing: TStringList;
  Path, Parent, Msg, ExeVersion: string;
  NeedsTemplate: boolean;
  i: integer;
  DecimalVersion: double;

  procedure _DeleteIBCFiles(const Folder: string);
  var
    F: string;
  begin
    if not TDirectory.Exists(Folder) then
      exit;
    for F in TDirectory.GetFiles(Folder, 'IBC*.txt') do
      try
        TFile.Delete(F);
      except
        // as the script: a file that cannot be deleted is left
      end;
  end;

  function _ParentPath(const P: string): string;
  var
    k: integer;
  begin
    k := LastDelimiter('\', P);
    if k = 0 then
      result := ''
    else
      result := Copy(P, 1, k - 1);
  end;

begin
  BVCache.Clear;
  ClearIBCPlaces;
  IBCLog('Running: IBC before calculation (built into LEAP)', true);
  IBCRanFor.Clear;
  IBCLog('Date/Time: ' + DateTimeToStr(Now));
  IBCLog('IBC Version: ' + IBCVer);
  IBCLog('LEAP Version: ' + gl.SoftwareVersion);
  IBCLog('=============');
  // A calculation stopped part way can leave runs going: let them finish before their
  // files are cleared. Their errors no longer matter.
  WaitForIBCRuns(false);
  _DeleteIBCFiles(IBCFolder + InputFolderName);
  _DeleteIBCFiles(IBCFolder + OutputFolderName);
  try
    if TDirectory.Exists(IBCFolder + 'Run') then
      TDirectory.Delete(IBCFolder + 'Run', true);
  except
    // left for next time
  end;

  // IBC.EXE must be the version the input files are written for. Otherwise every result file is
  // refused, but only at the end, after every scenario has been calculated. CGH 2026-10-20
  ExeVersion := FileVersion(gl.ProgramPath + 'IBC.EXE', DecimalVersion, true); // "v1.23.1.0"
  // The setup's IBC component installs the version that goes with LEAP's: the box offers to
  // install IBC again (spScnInstallIBC, page 1 = a reinstall; 2026-10-22).
  // A version starts with "v"; FileVersion returns Windows' error text for a program without
  // one, which the box showed as the version ("IBC.EXE is version GetFileVersionInfo failed").
  if not StartsText('v' + IBCExeVer + '.', ExeVersion) then
    if not StartsText('v', ExeVersion) then
      IBCError(CurrentAccountsID, Format(_('IBC.EXE has no version number. LEAP needs version %s.'), [IBCExeVer]), spScnInstallIBC, 1)
    else
      IBCError(CurrentAccountsID, Format(_('IBC.EXE is version %s. LEAP needs version %s.'), [Copy(ExeVersion, 2, MaxInt), IBCExeVer]), spScnInstallIBC, 1);

  Missing := TStringList.Create;
  try
    NeedsTemplate := false;
    // Morbidity is checked for once the area has the incidence rates branch at all, so that a set
    // left part-built is reported rather than quietly not calculated.
    for Node in IBCTree(IBCOptions(BranchExists(KAPath(DiseaseMorbidityRates)))) do
      if Node.Needed then
        begin
          Path := IBCNodePath(Node);
          if BranchExists(Path) then
            continue;
          Parent := _ParentPath(Path);
          while (Parent <> '') and not BranchExists(Parent) do
            begin
              Path := Parent;
              Parent := _ParentPath(Path);
            end;
          if Missing.IndexOf(Path) = -1 then
            Missing.Add(Path);
          if not Node.Built then
            NeedsTemplate := true;
        end;
    if Missing.Count > 0 then
      begin
        for Path in Missing do
          IBCLog('Missing branch: ' + Path);
        Msg := '';
        for i := 0 to Min(Missing.Count, MaxListed) - 1 do
          Msg := Msg + sLineBreak + '    ' + Missing[i];
        if Missing.Count > MaxListed then
          Msg := Msg + sLineBreak + '    ' + Format(_('and %d more'), [Missing.Count - MaxListed]);
        Msg := _('IBC needs these branches:') + Msg + sLineBreak + sLineBreak;
        if NeedsTemplate then
          Msg := Msg + _('To add them, use Area: Check Area for IBC Compatibility. AP Scaling comes from the IBC template area.')
        else
          Msg := Msg + _('To add them, use Area: Check Area for IBC Compatibility.');
        IBCError(CurrentAccountsID, Msg);
      end;
  finally
    Missing.Free;
  end;
  IBCLog('Finished IBC before calculation');
end;

/// /////////////////////////////////////////////////////////
// After each scenario

function BVValue(const BVName: string; const RegionID, ScenarioID, Year: integer; const UnitName: string = ''; const Effect: string = ''): double;
// One value, as LEAP.BranchVariable(BVName).ValueRS(RegionID, ScenarioID, Year, UnitName,
// "Effect=" + Effect) returns it: a data variable in its own scale, a result in UnitName.
var
  BV: TBranchVariable;
  ScaleID, UnitID, DenomUnitID, FromUnitID, ToUnitID, DimType, DimVal: integer;
begin
  BV := ResolveBV(BVName);
  if not FastIsBranchVisible(BV.BranchID, RegionID) then
    raise Exception.CreateFmt(_('Branch "%s" is not used in region "%s".'), [BVName, GetRegion(RegionID).Name]);
  if not IsResultVariableID(BV.VariableID) then
    begin
      result := GetResult(BV.BranchID, BV.VariableID, RegionID, ScenarioID, Year);
      GetScaleUnitIDs(BV.BranchID, BV.VariableID, ScaleID, UnitID, DenomUnitID);
      result := result * DataScaleFactor(ScaleID);
    end
  else
    begin
      FromUnitID := GetUnitClass(GetResultDim(BV.VariableID).UnitClass).DefaultUnitID;
      if UnitName = '' then
        ToUnitID := FromUnitID
      else
        ToUnitID := GetUnitFromName(UnitName).ID;
      DimType := 0;
      DimVal := 0;
      if Effect <> '' then
        ParseDimText(BV.BranchID, BV.VariableID, BV.BranchID, BV.VariableID, RegionID, ScenarioID, 'Effect=' + Effect, DimType, DimVal, emRaiseError);
      result := ResultsModule.GetOneYearAggResult2(BV.BranchID, ScenarioID, RegionID, BV.VariableID, 0, DimType, 0, DimVal, Year, FromUnitID, ToUnitID);
    end;
end;

procedure WriteInputFile(const FileName: string; const RegionID, ScenarioID: integer; const RegAbbrev: string; const Year: integer; const Morbidity: boolean);
var
  Lines: TStringList;
  BVStr, Txt, GTxt, LGTxt, CountryCode: string;
  BC, OC, PM25: double;
  i, G: integer;

  procedure _Header(const Header, Data: string);
  begin
    Lines.Add('');
    Lines.Add(Header);
    Lines.Add(Data);
  end;

  procedure _Data(const Code, UnitName, Values: string);
  begin
    Lines.Add(Quoted(Code) + ', ' + Quoted(UnitName) + ', ' + Values);
  end;

  function _Val(const BV: string): double;
  begin
    result := BVValue(BV, RegionID, ScenarioID, Year);
  end;

  function _Emission(const Effect: string): double;
  // in metric tonnes
  begin
    result := BVValue(BVStr, RegionID, ScenarioID, Year, 'Metric Tonne', Effect);
  end;

  function _AgeValues(const Root: string; const IncludeUnderFive: boolean): string;
  // One value per input age group. Without IncludeUnderFive the under-five slot is a zero.
  var
    Age: string;
  begin
    if IncludeUnderFive then
      result := ''
    else
      result := '0.00,';
    for Age in InputFileAgeGroups do
      if (Age <> 'Age 6 to 29 years') and (IncludeUnderFive or (Age <> 'Less than 5 years')) then
        begin
          result := result + NumToIBC(_Val(Root + '\' + Age + ':Activity Level'));
          if Age <> 'More than 80 years' then
            result := result + ', ';
        end;
  end;

begin
  Lines := TStringList.Create;
  try
    Lines.Add('? Generated ' + DateTimeToStr(Now));
    _Header('[IBC Version]', IBCVer);
    _Header('[Input Format]', '1'); // 1 for simple, 2 for gridded
    _Header('[LEAP Area]', gl.CurrentArea);
    _Header('[LEAP Version]', gl.SoftwareVersion);
    _Header('[LEAP Dictionary Version]', IntToStr(DictionaryVersion));
    if gl.AreaScale = ascNational then
      CountryCode := UpperCase(trim(gl.AreaCode2))
    else
      CountryCode := UpperCase(RegAbbrev);
    _Header('[RID]', IntToStr(RegionID));
    _Header('[SID]', IntToStr(ScenarioID));
    _Header('[Scenario]', GetScenario(ScenarioID).Name);
    _Header('[Region]', RegAbbrev);
    _Header('[Country Code]', CountryCode);
    _Header('[PM Scaling]', IntToStr(GetScenarioIBCPMScaling(ScenarioID)));
    // IBC 1.23 numbers the satellite products from 0 (0 = Van Donkelaar, 1 = Shaddick), unlike the
    // PM scaling setting above (1 = Van Donkelaar). Only Van Donkelaar is supported, and its PM2.5
    // figures are for 2010, the base year PM scaling requires. As IBC's own example files give them.
    _Header('[Satellite Product]', '0');
    _Header('[Satellite Product Year]', '2010');
    _Header('[Relative Risk Function]', IntToStr(GetScenarioRelativeRiskVersion(ScenarioID)));
    _Header('[ECLIPSE Version]', 'V' + IntToStr(GetScenarioECLIPSEVersion(ScenarioID)));
    _Header('[Year]', IntToStr(Year));
    if ShowUrbanIBC then
      begin
        if RegionID = gl.IBCCityRegionID then
          begin
            _Header('[Type]', 'City');
            _Header('[City Code]', UpperCase(RegAbbrev));
          end
        else
          _Header('[Type]', 'ROC');
      end
    else
      _Header('[Type]', 'Country');
    _Header('[Degree of SLCP mitigation]', NumToIBC(_Val(KAPath('Rest of World Mitigation Effort:Activity Level'))));
    Lines.Add('');
    Lines.Add('[Data]');

    // Emissions, in kilotonnes, from the area's total pollutant loadings
    BVStr := GetBranch(AreaBranchID).Name + ':Pollutant Loadings';
    BC := _Emission('BC');
    OC := _Emission('OC');
    for i := 0 to High(InputEmissions) do
      if InputEmissions[i, 0] = 'other_pm' then
        begin
          PM25 := _Emission('PM2.5');
          _Data('other_pm', 'KILOTONNES', NumToIBC((PM25 - (OC * 1.4 + BC)) / 1000));
        end
      else if InputEmissions[i, 0] = 'bc' then
        _Data('bc', 'KILOTONNES', NumToIBC(BC / 1000))
      else if InputEmissions[i, 0] = 'oc' then
        _Data('oc', 'KILOTONNES', NumToIBC(OC / 1000))
      else
        _Data(InputEmissions[i, 0], 'KILOTONNES', NumToIBC(_Emission(InputEmissions[i, 1]) / 1000));
    Lines.Add('');

    // Demographics
    _Data('total_population', 'PEOPLE', NumToIBC(_Val(KAPath('Demographics\Population:Activity Level'))));
    _Data('proportion_of_age_distribution', 'Fraction', _AgeValues(KAPath('Demographics\Population Fraction'), true));
    _Data('female_fraction', 'Fraction', _AgeValues(KAPath('Demographics\Female Fraction'), true));
    // "Years", as IBC 1.23's example input files have it (the scripts wrote "Fraction")
    _Data('life_expectancy_m', 'Years', _AgeValues(KAPath('Demographics\Life Expectancy\Male'), true));
    _Data('life_expectancy_f', 'Years', _AgeValues(KAPath('Demographics\Life Expectancy\Female'), true));

    // Disease mortality rates
    for G := 0 to 1 do
      begin
        if G = 0 then
          begin
            GTxt := '_m';
            LGTxt := 'Male';
          end
        else
          begin
            GTxt := '_f';
            LGTxt := 'Female';
          end;
        for i := 0 to High(InputDiseases) do
          begin
            if InputDiseases[i, 0] = 'ALRI Disease' then
              // ALRI is for the under-fives only
              Txt := NumToIBC(_Val(KAPath('Disease Mortality Rates\' + LGTxt + '\ALRI Disease Rate\Less than 5 years:Activity Level'))) + ',0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.00'
            else
              Txt := _AgeValues(KAPath('Disease Mortality Rates\' + LGTxt + '\' + InputDiseases[i, 0] + ' Rate'), false);
            _Data(InputDiseases[i, 1] + GTxt, 'RATE', Txt);
          end;
      end;

    // Disease incidence rates and morbidity coefficients, when the area has morbidity
    if Morbidity then
      begin
        for G := 0 to 1 do
          begin
            if G = 0 then
              begin
                GTxt := '_m';
                LGTxt := 'Male';
              end
            else
              begin
                GTxt := '_f';
                LGTxt := 'Female';
              end;
            for i := 0 to High(MorbidityDiseases) do
              if MorbidityDiseases[i, 0] <> PretermBirth then
                _Data('yi_' + MorbidityDiseases[i, 1] + GTxt, 'RATE', _AgeValues(KAPath(DiseaseMorbidityRates + '\' + MorbidityDiseases[i, 0] + '\' + LGTxt), true));
          end;
        _Data('yi_preterm', 'RATE', NumToIBC(_Val(KAPath(DiseaseMorbidityRates + '\' + PretermBirth + '\Rate:Activity Level'))));
        _Data('number_of_births', 'BIRTHS', NumToIBC(_Val(KAPath('Demographics\Births:Activity Level'))));
        for i := 0 to High(MorbidityDiseases) do
          begin
            _Data('beta_' + MorbidityDiseases[i, 1], 'RR', NumToIBC(_Val(KAPath(DiseaseMorbidityRates + '\' + MorbidityDiseases[i, 0] + '\Beta:Activity Level'))));
            _Data('pm_min_' + MorbidityDiseases[i, 1], 'CONC', // in ug/m3, labeled CONC as in IBC 1.23's example files
NumToIBC(_Val(KAPath(DiseaseMorbidityRates + '\' + MorbidityDiseases[i, 0] + '\Minimum PM2p5 risk level:Activity Level'))));
          end;
      end;

    _Data('rr_respiratory_disease', 'RATE', NumToIBC(_Val(KAPath('Disease Mortality Rates\Respiratory Disease Ozone Relative Risk:Activity Level'))));

    // Crop production
    _Data('rice_production', 'KILOTONNES', NumToIBC(_Val(KAPath('Crop Production\Rice_Production:Activity Level'))));
    _Data('wheat_production', 'KILOTONNES', NumToIBC(_Val(KAPath('Crop Production\Wheat_Production:Activity Level'))));
    _Data('maize_production', 'KILOTONNES', NumToIBC(_Val(KAPath('Crop Production\Maize_Production:Activity Level'))));
    _Data('soy_production', 'KILOTONNES', NumToIBC(_Val(KAPath('Crop Production\Soy_Production:Activity Level'))));

    Lines.SaveToFile(IBCFolder + InputFolderName + PathDelim + FileName, TEncoding.ANSI);
  finally
    Lines.Free;
  end;
end;

/// /////////////////////////////////////////////////////////
// IBC.EXE runs
//
// IBC.EXE is started for each scenario as soon as that scenario's input files are written,
// and LEAP carries on without waiting: in serial with the next scenario's calculation, in
// parallel with the next scenario's input files. Every run is waited for, and its errors
// checked, at the start of IBCAfterCalc, the first thing that needs the results.
//
// Runs can overlap because each has its own run list (Input\IBCInput_List_<scenario>.txt,
// given with -p; IBC.EXE reads the input files from the list's folder) and its own working
// folder (Run\<scenario>), which is where IBC.EXE writes IBCErrors.log. The output files
// carry the scenario in their names, so all runs write to the one Output folder (-o).
// Measured on Asiana: two scenarios' runs took 4.4 s together against 7.7 s one after the
// other, with identical output files. CGH 2026-10-04

type
  TIBCRun = record
    ScenarioID: integer;
    Process: THandle; // 0 once finished and closed
    RunFolder: string;
  end;

var
  IBCRuns: TList<TIBCRun>;

function RunFolder(const ScenarioID: integer): string;
begin
  result := IBCFolder + 'Run' + PathDelim + IntToStr(ScenarioID) + PathDelim;
end;

function MaxIBCRuns: integer;
// One run per processor, and no more than WaitForMultipleObjects can watch.
begin
  result := Min(Max(1, TThread.ProcessorCount), 32);
end;

function ActiveIBCRuns: integer;
var
  Run: TIBCRun;
begin
  result := 0;
  for Run in IBCRuns do
    if Run.Process <> 0 then
      inc(result);
end;

procedure CloseFinishedIBCRuns;
// Closes the handle of every run that has finished. The runs stay listed, for their errors.
var
  i: integer;
  Run: TIBCRun;
begin
  for i := 0 to IBCRuns.Count - 1 do
    begin
      Run := IBCRuns[i];
      if (Run.Process <> 0) and (WaitForSingleObject(Run.Process, 0) = WAIT_OBJECT_0) then
        begin
          CloseHandle(Run.Process);
          Run.Process := 0;
          IBCRuns[i] := Run;
        end;
    end;
end;

procedure WaitForFreeIBCSlot;
// Waits until fewer runs than MaxIBCRuns are still going.
var
  Handles: array of THandle;
  Run: TIBCRun;
begin
  CloseFinishedIBCRuns;
  while ActiveIBCRuns >= MaxIBCRuns do
    begin
      Handles := nil;
      for Run in IBCRuns do
        if Run.Process <> 0 then
          Handles := Handles + [Run.Process];
      WaitForMultipleObjects(Length(Handles), @Handles[0], false, 500);
      if Assigned(IBCTimeTick) then
        IBCTimeTick;
      CloseFinishedIBCRuns;
    end;
end;

procedure StartIBCRun(const ScenarioID: integer; const ListFile: string);
// Starts IBC.EXE for one scenario, with no window, and returns without waiting.
var
  CmdLine, DataFile, Folder: string;
  SI: TStartupInfo;
  PI: TProcessInformation;
  Run: TIBCRun;
begin
  WaitForFreeIBCSlot;
  if ShowUrbanIBC then
    DataFile := 'urban_core.data'
  else
    DataFile := 'core.data';
  Folder := RunFolder(ScenarioID);
  ForceDirectories(Folder);
  if FileExists(Folder + IBCErrorsFileName) then
    SysUtils.DeleteFile(Folder + IBCErrorsFileName);
  // No path may end in a backslash: before a closing quote it would escape it.
  CmdLine := Quoted(gl.ProgramPath + 'IBC.EXE') + ' -d ' + Quoted(gl.DictionaryPath + DataFile) + ' -p ' + Quoted(ListFile) + ' -o ' +
    Quoted(ExcludeTrailingPathDelimiter(IBCFolder + OutputFolderName));
  IBCLog('Running IBC Using Command: ' + CmdLine);
  FillChar(SI, SizeOf(SI), 0);
  SI.cb := SizeOf(SI);
  SI.dwFlags := STARTF_USESHOWWINDOW;
  SI.wShowWindow := SW_HIDE;
  UniqueString(CmdLine); // CreateProcessW may write to the command line
  if not CreateProcess(nil, PChar(CmdLine), nil, nil, false, CREATE_NO_WINDOW, nil, PChar(ExcludeTrailingPathDelimiter(Folder)), SI, PI) then
    IBCError(ScenarioID, Format(_('IBC could not be started: %s'), [SysErrorMessage(GetLastError)]) + sLineBreak + CmdLine);
  CloseHandle(PI.hThread);
  Run.ScenarioID := ScenarioID;
  Run.Process := PI.hProcess;
  Run.RunFolder := Folder;
  IBCRuns.Add(Run);
end;

procedure IBCStopRuns;
var
  Run: TIBCRun;
begin
  if IBCRuns = nil then
    exit;
  for Run in IBCRuns do
    if Run.Process <> 0 then
      begin
        TerminateProcess(Run.Process, 1);
        CloseHandle(Run.Process);
      end;
  IBCRuns.Clear;
end;

procedure WaitForIBCRuns(const CheckErrors: boolean);
// Waits for every IBC.EXE run started, then, if CheckErrors, stops with the first error any
// of them reported.
var
  Runs: TArray<TIBCRun>;
  Run: TIBCRun;
  ErrTxt: string;
  T0: UInt64;
  i: integer;
begin
  if IBCRuns.Count = 0 then
    exit;
  T0 := GetTickCount64;
  Runs := IBCRuns.ToArray;
  IBCRuns.Clear; // before anything can raise: no run is waited for twice
  try
    for i := 0 to High(Runs) do
      if Runs[i].Process <> 0 then
        begin
          // waited in half-second steps so the progress dialog's time line keeps moving
          while WaitForSingleObject(Runs[i].Process, 500) = WAIT_TIMEOUT do
            if Assigned(IBCTimeTick) then
              IBCTimeTick;
          CloseHandle(Runs[i].Process);
          Runs[i].Process := 0;
        end;
  except // Cancel, from the tick: the runs still going are not wanted
    for i := 0 to High(Runs) do
      if Runs[i].Process <> 0 then
        begin
          TerminateProcess(Runs[i].Process, 1);
          CloseHandle(Runs[i].Process);
        end;
    raise;
  end;
  LogMsgDetail(Format('IBC timing: waited %d ms for %d IBC.EXE runs to finish', [GetTickCount64 - T0, Length(Runs)]));
  if CheckErrors then
    for Run in Runs do
      if FileExists(Run.RunFolder + IBCErrorsFileName) then
        begin
          ErrTxt := trim(ReadTextFile(Run.RunFolder + IBCErrorsFileName));
          if ErrTxt <> '' then
            IBCError(Run.ScenarioID, Format(_('Error running IBC for scenario "%s"'), [GetScenario(Run.ScenarioID).Name]) + ': ' + ErrTxt);
        end;
end;

procedure IBCAfterScenario(const ScenarioID: integer; const OnlyRegionID: integer = -1);
var
  R, Y, NumCalcRegions, RegID: integer;
  Years: TArray<integer>;
  FileList, FileName, RegAbbrev, ListFile: string;
  Morbidity: boolean;
  T0: UInt64;
begin
  // Nothing reads IBC's output for Current Accounts: its expressions come from the first
  // scenario's results (see IBCAfterCalc).
  if IsCA(ScenarioID) then
    exit;
  IBCLog('=============');
  IBCLog('Running: IBC after scenario for Scenario: ' + GetScenario(ScenarioID).Name);
  ClearIBCPlaces;
  Morbidity := HasMorbidity;
  Years := ResultYears;
  NumCalcRegions := 0;
  for R := 0 to High(RegionArray) do
    if RegionIsCalculated(RegionArray[R]) and ((OnlyRegionID < 0) or (RegionArray[R].ID = OnlyRegionID)) then
      inc(NumCalcRegions);
  if NumCalcRegions = 0 then
    exit;

  T0 := GetTickCount64;
  FileList := '';
  // Each emission total is an aggregate over every branch that emits. Finding those branches
  // is a database query whose answer depends only on the effect, not on the region or year, so
  // it is run once per effect for this scenario and kept, rather than once per value -- most of
  // the time these files took. Only for this scenario: in serial the next scenario's
  // calculation can add branches. CGH 2026-10-03
  BeginNEMOAggCache;
  ProfSubEnter('IBC: write input files');
  try
    for R := 0 to High(RegionArray) do
      if RegionIsCalculated(RegionArray[R]) and ((OnlyRegionID < 0) or (RegionArray[R].ID = OnlyRegionID)) then
        begin
          RegID := RegionArray[R].ID;
          if Length(RegionArray) > 1 then
            RegAbbrev := trim(RegionArray[R].Code2)
          else
            RegAbbrev := trim(gl.AreaCode2);
          for Y in Years do
            begin
              FileName := Format('IBCInputs_%d_%d_%d.txt', [RegID, ScenarioID, Y]);
              try
                WriteInputFile(FileName, RegID, ScenarioID, RegAbbrev, Y, Morbidity);
              except
                on E: Exception do
                  IBCError(ScenarioID, Format(_('IBC input file "%s" could not be written: %s'), [FileName, E.Message]));
              end;
              AddComma(FileList, Quoted(FileName), ', ');
            end;
        end;
  finally
    EndNEMOAggCache;
    ProfSubLeave;
  end;
  ListFile := IBCFolder + InputFolderName + PathDelim + Format(IBCRunFileName, [ScenarioID]);
  TFile.WriteAllText(ListFile, FileList + ' ?Generated ' + DateTimeToStr(Now) + sLineBreak, TEncoding.ANSI);
  LogMsgDetail(Format('IBC timing: scenario %d: input files %d ms', [ScenarioID, GetTickCount64 - T0]));

  ProfSubEnter('IBC: start run (may wait for a free slot)');
  StartIBCRun(ScenarioID, ListFile);
  ProfSubLeave;
  IBCRanFor.Add(ScenarioID);
  IBCLog('Started IBC for Scenario: ' + GetScenario(ScenarioID).Name);
end;

/// /////////////////////////////////////////////////////////
// After the calculation

constructor TIBCSection.Create;
begin
  inherited;
  Rows := TList<TArray<string>>.Create;
  Labels := TDictionary<string, integer>.Create;
end;

destructor TIBCSection.Destroy;
begin
  Rows.Free;
  Labels.Free;
  inherited;
end;

function LoadResultFile(const FileName: string): TIBCResultFile;
// Every section of one IBC result file, keyed by its lower-case "[heading]". Each non-blank line is
// a row (a "?" comment line too, so row numbers count as IBC writes them), split into trimmed
// fields; a row whose first field is a quoted label is also found by that label.
var
  Lines: TStringList;
  Line, Key, Lbl: string;
  Section: TIBCSection;
  Fields: TArray<string>;
  i: integer;
begin
  result := TIBCResultFile.Create([doOwnsValues]);
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(FileName);
    Section := nil;
    for Line in Lines do
      if StartsText('[', trim(Line)) then
        begin
          Key := LowerCase(trim(Line));
          if result.ContainsKey(Key) then
            Section := nil // only the first section of a name counts
          else
            begin
              Section := TIBCSection.Create;
              result.Add(Key, Section);
            end;
        end
      else if (Section <> nil) and (trim(Line) <> '') then
        begin
          Fields := trim(Line).Split([',']);
          for i := 0 to High(Fields) do
            Fields[i] := trim(Fields[i]);
          if (Length(Fields) > 0) and StartsStr('"', Fields[0]) then
            begin
              Lbl := LowerCase(StringReplace(Fields[0], '"', '', [rfReplaceAll]));
              if not Section.Labels.ContainsKey(Lbl) then
                Section.Labels.Add(Lbl, Section.Rows.Count);
            end;
          Section.Rows.Add(Fields);
        end;
  finally
    Lines.Free;
  end;
end;

// The labels IBC gives its result rows
function IBCSourceLabel(const Source: string): string;
begin
  if Source = NaturalBackground then
    result := 'natural'
  else if Source = 'From Rest of World Emissions' then
    result := 'row'
  else
    result := 'country';
end;

function IBCPollutantLabel(const Pollutant: string): string;
const
  Names: array [0 .. 5] of string = ('Black Carbon', 'NH3', 'NOx', 'Organic Carbon', 'Other', 'SO2');
  Codes: array [0 .. 5] of string = ('bc', 'nh3', 'nox', 'oc', 'other_pm', 'so2');
var
  i: integer;
begin
  for i := 0 to High(Names) do
    if SameText(Names[i], Pollutant) then
      exit(Codes[i]);
  result := LowerCase(Pollutant);
end;

function IBCDiseaseLabel(const Disease: string): string;
const
  Names: array [0 .. 4] of string = ('ALRI', 'COPD', 'Ischaemic Heart Disease', 'Lung Cancer', 'Stroke');
  Codes: array [0 .. 4] of string = ('alri', 'copd', 'ihd', 'lc', 'stroke');
var
  i: integer;
begin
  for i := 0 to High(Names) do
    if SameText(Names[i], Disease) then
      exit(Codes[i]);
  result := LowerCase(Disease);
end;

function IBCTemperatureLabel(const Pollutant: string): string;
// TChangePollutants, as the temperature file labels them
const
  Codes: array [0 .. 16] of string = ('bc', 'oc', 'so2', 'nox', 'nh3', 'ozone', 'ch4_co', 'ch4_nmvoc', 'ch4_nox', 'ch4_direct', 'co2', 'n2o', 'hfc-125', 'hfc-134a', 'hfc-143a',
    'hfc-152a', 'hfc-23');
var
  i: integer;
begin
  for i := 0 to High(TChangePollutants) do
    if SameText(TChangePollutants[i], Pollutant) then
      exit(Codes[i]);
  result := LowerCase(Pollutant);
end;

function IBCSourcePrefix(const Source, Pollutant: string): string;
// "country-bc-", or "natural-" for the natural background, which has no pollutants
begin
  result := IBCSourceLabel(Source) + '-';
  if Pollutant <> '' then
    result := result + IBCPollutantLabel(Pollutant) + '-';
end;

function IBCGenderLabel(const Gender: string): string;
begin
  result := LowerCase(Copy(Gender, 1, 1)); // f, m
end;

procedure IBCReadBack(const OnlyScenarioID, OnlyRegionID: integer); forward;

procedure IBCAfterCalc;
begin
  IBCReadBack(-1, -1);
end;

procedure IBCRunForCell(const ScenarioID, RegionID: integer);
var
  T0: UInt64;
begin
  T0 := GetTickCount64;
  // the area's country codes are looked up when the IDE opens an area, not by the worker's
  // open path, and the input file's [Country Code] key is empty without them
  if (trim(gl.AreaCode2) = '') and (trim(gl.AreaCountryName) <> '') then
    GetAreaCountryCodes(gl.AreaCountryName, gl.AreaCode2, gl.AreaCode3);
  ForceDirectories(IBCFolder + InputFolderName);
  ForceDirectories(IBCFolder + OutputFolderName);
  IBCAfterScenario(ScenarioID, RegionID);
  WaitForIBCRuns(true);
  LogMsgDetail(Format('IBC timing: cell scenario %d region %d: input files and IBC.EXE %d ms', [ScenarioID, RegionID, GetTickCount64 - T0]));
end;

procedure IBCReadBackForCell(const ScenarioID, RegionID: integer);
begin
  IBCReadBack(ScenarioID, RegionID);
end;

procedure IBCReadBack(const OnlyScenarioID, OnlyRegionID: integer);
// Every calculated scenario and region (-1, -1: the end of a calculation), or one scenario in one
// region (a parallel worker's cell, a stochastic run, which writes no Current Accounts expression:
// those come from the first base scenario, in the IDE). CGH 2026-10-31
// Results are found by the label IBC gives each row ("country-bc-alri-f"), not by its place: a
// change in IBC's row order would otherwise put numbers into the wrong branches without a word.
// A label that is missing stops the calculation, naming it -- except for urban IBC, whose files
// LEAP has no example of yet: there a missing label falls back to the row's place, as before, and
// the log says so. CGH 2026-10-20
var
  PollConc, Branch, Gen, Pollutant, Crop: string;
  CheckOzone, OzoneHealth, OzoneVegetation, Urban, Morbidity, FirstScenario, DoRegion: boolean;
  NumToRead, NumRead: integer;
  Years: TArray<integer>;
  ResultFiles: TObjectDictionary<string, TIBCResultFile>;
  VersionChecked: TDictionary<string, boolean>;
  S, R, RegID, ScenarioID, Row, NumWritten, NumUnchanged: integer;
  Country: TCountryRecord;
  OldDisableControls: boolean;
  T0: UInt64;

  function _Section(const FileName, SectionName: string): TIBCSection;
  // A section of a result file already loaded. The file's IBC version is checked the first time.
  var
    Res: TIBCResultFile;
    Ver: TIBCSection;
  begin
    Res := ResultFiles[FileName];
    if not VersionChecked.ContainsKey(FileName) then
      begin
        if (not Res.TryGetValue('[bencalc version]', Ver)) or (Ver.Rows.Count = 0) or (Length(Ver.Rows[0]) = 0) then
          IBCError(ScenarioID, Format(_('No version number in IBC result file "%s".'), [FileName]));
        if Ver.Rows[0][0] <> IBCVer then
          IBCError(ScenarioID, Format(_('IBC result file "%s" has version %s but LEAP requires version %s.'), [FileName, Ver.Rows[0][0], IBCVer]));
        VersionChecked.Add(FileName, true);
      end;
    if (not Res.TryGetValue(LowerCase(SectionName), result)) or (result.Rows.Count = 0) then
      IBCError(ScenarioID, Format(_('No results found for section "%s" in IBC result file "%s".'), [SectionName, FileName]));
  end;

  function _Cell(const Section: TIBCSection; const SectionName, Lbl: string; const Row, Col: integer; const FileName: string): double;
  // The value in column Col of the row labeled Lbl (Row: its place, used only for urban IBC when
  // the label is not there)
  var
    ix: integer;
  begin
    result := 0;
    if not Section.Labels.TryGetValue(LowerCase(Lbl), ix) then
      begin
        if not Urban then
          IBCError(ScenarioID, Format(_('No row "%s" in section "%s" of IBC result file "%s".'), [Lbl, SectionName, FileName]));
        ix := Row;
        IBCLog(Format('No row "%s" in section "%s" of "%s": row %d used.', [Lbl, SectionName, FileName, Row]));
      end;
    if (ix < Section.Rows.Count) and (Col < Length(Section.Rows[ix])) and TryStrToFloat(Section.Rows[ix][Col], result, Invariant) and (result <> -999) then
      exit;
    IBCError(ScenarioID, Format(_('Bad result in IBC result file "%s" (row "%s", column %d).'), [FileName, Lbl, Col]));
  end;

  procedure _LoadRegionFiles(const RegionID, ScenarioID: integer);
  // The scenario's result files for one region: one per year, and the temperature file.
  var
    Y: integer;

    procedure _Load(const FileName: string);
    var
      ErrTxt: string;
    begin
      if not FileExists(IBCFolder + OutputFolderName + PathDelim + FileName) then
        begin
          ErrTxt := Format(_('IBC result file "%s" not found.'), [FileName]);
          if FileExists(RunFolder(ScenarioID) + IBCErrorsFileName) then
            ErrTxt := ErrTxt + sLineBreak + sLineBreak + _('Details of IBC Error:') + sLineBreak + trim(ReadTextFile(RunFolder(ScenarioID) + IBCErrorsFileName));
          IBCError(ScenarioID, ErrTxt);
        end;
      ResultFiles.AddOrSetValue(FileName, LoadResultFile(IBCFolder + OutputFolderName + PathDelim + FileName));
    end;

  begin
    ResultFiles.Clear;
    VersionChecked.Clear;
    for Y in Years do
      _Load(Format('IBCOutputs_%d_%d_%d.txt', [RegionID, ScenarioID, Y]));
    if not Urban then
      _Load(Format('IBCTemperature_%d_%d.txt', [RegionID, ScenarioID]));
  end;

  function _DoWriteSection(const SectionID: integer): boolean;
  begin
    if Urban then
      result := SectionID in [secConcentration, secPM25Deaths, secPM25YLL, secPM25Morbidity] // concentrations, deaths, YLLs and morbidity only
    else
      result := true;
  end;

  function _InterpExpression(const IsCAExpr: boolean; const Values: TArray<double>; const AddScaling: boolean): string;
  // Current Accounts: Interp over the years before the first scenario year (or the one value).
  // Scenarios: InterpFSY over every year.
  var
    i, NumYears: integer;
    Terms, ScaleTxt: string;
    AfterFSY: boolean;
  begin
    Terms := '';
    NumYears := 0;
    AfterFSY := false;
    for i := 0 to High(Years) do
      begin
        if Years[i] >= gl.FirstScenarioYear then
          AfterFSY := true;
        if (not IsCAExpr) or (not AfterFSY) then
          begin
            inc(NumYears);
            AddComma(Terms, IntToStr(Years[i]), gl.ListSeparator + ' ');
            AddComma(Terms, FloatToStr(Values[i]), gl.ListSeparator + ' ');
          end;
      end;
    if AddScaling then
      ScaleTxt := ' * ' + KAPath('AP Scaling\Outdoor')
    else
      ScaleTxt := '';
    if IsCAExpr and (NumYears = 1) then
      result := FloatToStr(Values[0]) + ScaleTxt
    else if IsCAExpr then
      result := 'Interp(' + Terms + ')' + ScaleTxt
    else
      result := 'InterpFSY(' + Terms + ')' + ScaleTxt;
  end;

  procedure _WriteExpression(const BranchPath: string; const RegionID, ScenarioID: integer; const Expression, Note: string);
  // Writes Expression (with Note as its comment) unless the variable already holds it.
  var
    BV: TBranchVariable;
    Compiled, Stored, Key, Last: string;
    FromScenarioID, FromRegionID, p: integer;
  begin
    try
      BV := ResolveBV(BranchPath + ':Indicator');
      if not FastIsBranchVisible(BV.BranchID, RegionID) then
        raise Exception.CreateFmt(_('Branch "%s" is not used in region "%s".'), [BranchPath, GetRegion(RegionID).Name]);
      Stored := GetExpression(BV.BranchID, BV.VariableID, RegionID, ScenarioID, FromScenarioID, FromRegionID);
      // Unchanged since this session last wrote it? Then the expression need not be compiled again
      // just to find that out: most of the time this step took on a recalculation. Kept as
      // "<expression as written>#1<as stored>", and trusted only while the stored text is the same.
      Key := Format('%d:%d:%d:%d', [BV.BranchID, BV.VariableID, RegionID, ScenarioID]);
      if WrittenResults.TryGetValue(Key, Last) then
        begin
          p := Pos(#1, Last);
          if (Copy(Last, 1, p - 1) = Expression + ' ?' + Note) and (FromScenarioID = ScenarioID) and (FromRegionID = RegionID) and (trim(Stored) = Copy(Last, p + 1, MaxInt)) then
            begin
              inc(NumUnchanged);
              exit;
            end;
        end;
      Compiled := BigCompileExp(Expression + ' ?' + Note, BV.BranchID, ScenarioID, RegionID, BV.VariableID);
      WrittenResults.AddOrSetValue(Key, Expression + ' ?' + Note + #1 + trim(Compiled));
      // Unchanged? Compared as LEAP stores them, note included: with no date in the note, an
      // unchanged result is identical text, and an expression still carrying the scripts' dated
      // note is rewritten once. Compared as written, the death expressions never matched: LEAP
      // shows their scaling term in its own form (Key\AP Scaling\Outdoor:Activity Level[Ratio]).
      if (FromScenarioID = ScenarioID) and (FromRegionID = RegionID) and (trim(Stored) = trim(Compiled)) then
        begin
          inc(NumUnchanged);
          exit;
        end;
      // Compiled and stored directly rather than through EvaluateExpression, which stamps the
      // scenario as changed. Indicators are calculated after this, in the same calculation, so
      // that stamp only left every scenario "needing calculation" again as soon as it had
      // finished -- and, by counting as a model change, made the next calculation throw away
      // its parallel workers and start new ones. PutExpression itself makes no such stamp for
      // an Indicator, for exactly this reason. CGH 2026-10-04
      ProfSubEnter('IBC: PutExpression');
      PutExpression(BV.BranchID, BV.VariableID, RegionID, ScenarioID, Compiled);
      ProfSubLeave;
      inc(NumWritten);
    except
      on E: ELEAPError do
        raise;
      on E: Exception do
        IBCError(ScenarioID, Format(_('IBC result could not be written to "%s": %s'), [BranchPath, E.Message]));
    end;
  end;

  procedure _WriteZero(const Branch: string; const RegionID: integer);
  // A region IBC is not calculated for: zero, in the scenario and in Current Accounts.
  var
    Note: string;
  begin
    Note := 'Not Calculated in IBC';
    _WriteExpression(Branch, RegionID, ScenarioID, '0', Note);
    if OnlyScenarioID < 0 then
      _WriteExpression(Branch, RegionID, CurrentAccountsID, '0', Note);
  end;

  procedure _Read(const SectionID: integer; const SectionName, Branch, Lbl: string; const Row, Col: integer; const AddScaling: boolean = false);
  // One IBC result, across the years, into Branch -- or zero, for a region IBC skips. Lbl is the
  // row's label, Row its place (see _Cell) and Col the column.
  var
    i: integer;
    FileName, Note: string;
    Values: TArray<double>;
  begin
    if not DoRegion then
      begin
        _WriteZero(Branch, RegionArray[R].ID);
        exit;
      end;
    if not _DoWriteSection(SectionID) then
      exit;
    SetLength(Values, Length(Years));
    for i := 0 to High(Years) do
      begin
        FileName := Format('IBCOutputs_%d_%d_%d.txt', [RegID, ScenarioID, Years[i]]);
        Values[i] := _Cell(_Section(FileName, SectionName), SectionName, Lbl, Row, Col, FileName);
      end;
    Note := 'From IBC';
    if FirstScenario then
      _WriteExpression(Branch, RegID, CurrentAccountsID, _InterpExpression(true, Values, AddScaling), Note);
    _WriteExpression(Branch, RegID, ScenarioID, _InterpExpression(false, Values, AddScaling), Note);
  end;

  procedure _ReadTemperature(const Branch, Pollutant: string; const Row: integer);
  // Temperature change: one file per scenario, one column per year.
  const
    SectionName = '[Transient temperature change - Global]';
  var
    i: integer;
    FileName, Note: string;
    Values: TArray<double>;
    Section: TIBCSection;
  begin
    if not DoRegion then
      begin
        _WriteZero(Branch, RegionArray[R].ID);
        exit;
      end;
    FileName := Format('IBCTemperature_%d_%d.txt', [RegID, ScenarioID]);
    Section := _Section(FileName, SectionName);
    SetLength(Values, Length(Years));
    for i := 0 to High(Years) do
      Values[i] := _Cell(Section, SectionName, IBCTemperatureLabel(Pollutant), Row, i + 2, FileName);
    Note := 'From IBC';
    if FirstScenario then
      begin
        if _DoWriteSection(secTemperature) then
          _WriteExpression(Branch, RegID, CurrentAccountsID, _InterpExpression(true, Values, false), Note)
        else
          _WriteExpression(Branch, RegID, CurrentAccountsID, '0', Note);
      end;
    if _DoWriteSection(secTemperature) then
      _WriteExpression(Branch, RegID, ScenarioID, _InterpExpression(false, Values, false), Note);
  end;

  procedure _ReadHealth(const SectionID: integer; const SectionName, Root: string; const AddScaling: boolean);
  // Deaths or years of life lost from PM2.5: one row per (source, gender, [pollutant,] disease),
  // labeled "country-bc-alri-f", with a column per output age group.
  var
    Row, Col: integer;
    GloRegion, Gen, Pollutant, Disease, Age, Base, Lbl: string;
    Pollutants: TArray<string>;
  begin
    Row := 1;
    for GloRegion in ResultSources do
      for Gen in ResultGenders do
        begin
          if GloRegion = NaturalBackground then
            Pollutants := [''] // no secondary pollutants for the natural background
          else
            Pollutants := TArray<string>.Create('Black Carbon', 'NH3', 'NOx', 'Organic Carbon', 'Other', 'SO2'); // PMPollutants
          for Pollutant in Pollutants do
            for Disease in ResultDiseases do
              begin
                if Pollutant = '' then
                  Base := '\' + GloRegion
                else
                  Base := '\' + Pollutant + '\' + GloRegion;
                Lbl := IBCSourcePrefix(GloRegion, Pollutant) + IBCDiseaseLabel(Disease) + '-' + IBCGenderLabel(Gen);
                if Disease = 'ALRI' then
                  _Read(SectionID, SectionName, Root + Gen + '\Less than 5 years\ALRI\Outdoor' + Base, Lbl, Row, 1, AddScaling)
                else
                  begin
                    Col := 2;
                    for Age in OutputAgeGroups do
                      if Age <> 'Less than 5 years' then
                        begin
                          _Read(SectionID, SectionName, Root + Gen + '\' + Age + '\' + Disease + '\Outdoor' + Base, Lbl, Row, Col, AddScaling);
                          inc(Col);
                        end;
                  end;
                inc(Row);
              end;
        end;
  end;

  procedure _ReadMorbidity(const Root: string);
  // Cases of illness from PM2.5. For each source: a row per (gender, [pollutant,] illness), labeled
  // "country-bc-asthma-f", with a column per output age group, and then Preterm Birth's rows, a row
  // per [pollutant], labeled "country-bc-preterm", read into Infants\Newborn\Preterm Births.
  const
    SectionName = '[Health - PM2.5 Morbidity]';
  var
    Row, Col, i: integer;
    GloRegion, Gen, Pollutant, Age, Base, Lbl: string;
    Pollutants: TArray<string>;
  begin
    Row := 1;
    for GloRegion in ResultSources do
      begin
        if GloRegion = NaturalBackground then
          Pollutants := [''] // no secondary pollutants for the natural background
        else
          Pollutants := TArray<string>.Create('Black Carbon', 'NH3', 'NOx', 'Organic Carbon', 'Other', 'SO2'); // PMPollutants
        for Gen in ResultGenders do
          for Pollutant in Pollutants do
            for i := 0 to High(MorbidityDiseases) do
              if MorbidityDiseases[i, 0] <> PretermBirth then
                begin
                  if Pollutant = '' then
                    Base := '\' + GloRegion
                  else
                    Base := '\' + Pollutant + '\' + GloRegion;
                  Lbl := IBCSourcePrefix(GloRegion, Pollutant) + MorbidityDiseases[i, 1] + '-' + IBCGenderLabel(Gen);
                  Col := 1;
                  for Age in OutputAgeGroups do
                    begin
                      _Read(secPM25Morbidity, SectionName, Root + Gen + '\' + Age + '\' + MorbidityDiseases[i, 0] + '\Outdoor' + Base, Lbl, Row, Col, true);
                      inc(Col);
                    end;
                  inc(Row);
                end;
        for Pollutant in Pollutants do
          begin
            if Pollutant = '' then
              Base := '\' + GloRegion
            else
              Base := '\' + Pollutant + '\' + GloRegion;
            _Read(secPM25Morbidity, SectionName, Root + PretermBirthsInd + '\Outdoor' + Base, IBCSourcePrefix(GloRegion, Pollutant) + 'preterm', Row, 1, true);
            inc(Row);
          end;
      end;
  end;

begin
  ShowStep(_('Waiting for IBC to finish'));
  ProfSubEnter('IBC: wait for IBC runs to finish');
  WaitForIBCRuns(true);
  ProfSubLeave;
  T0 := GetTickCount64;
  BVCache.Clear;
  IBCLog('=============');
  if OnlyScenarioID < 0 then
    IBCLog('Running: IBC after calculation (built into LEAP)')
  else
    IBCLog(Format('Running: IBC read-back for scenario %d, region %d (parallel worker)', [OnlyScenarioID, OnlyRegionID]));
  ClearIBCPlaces;
  CheckOzone := ShowIBCOzone;
  Urban := ShowUrbanIBC;
  Morbidity := HasMorbidity;
  OzoneHealth := false;
  OzoneVegetation := false;
  if CheckOzone then
    begin
      Country := GetCountryFromName(gl.AreaCountryName);
      if Country.CountryID <> -1 then
        begin
          OzoneHealth := Country.IBC_O3Health;
          OzoneVegetation := Country.IBC_O3Veg;
        end;
    end;
  Years := ResultYears;
  NumWritten := 0;
  NumUnchanged := 0;
  ScenarioID := CurrentAccountsID;
  PollConc := IndPath('Outdoor Pollutant Concentrations');
  ResultFiles := TObjectDictionary<string, TIBCResultFile>.Create([doOwnsValues]);
  VersionChecked := TDictionary<string, boolean>.Create;
  if WrittenResultsArea <> gl.CurrentArea then
    begin
      WrittenResults.Clear; // another area: IDs mean other branches
      WrittenResultsArea := gl.CurrentArea;
    end;
  OldDisableControls := gl.DisableControls;
  datamodule1.DisableAll;
  gl.DisableControls := true; // no dialogs or screen updates from the expression writes
  ExprCacheBeginInvalidateBatch; // one cache invalidation for all the writes, not one per write
  BeginBulkExpressionWrites; // and one reset of the parallel-blocker answers, not one per write
  NumToRead := 0;
  for S := 0 to High(ScenarioArray) do
    if ScenarioArray[S].IncludeInResults and (not IsCA(ScenarioArray[S].ID)) and ((OnlyScenarioID < 0) or (ScenarioArray[S].ID = OnlyScenarioID)) then
      Inc(NumToRead);
  NumRead := 0;
  try
    FirstScenario := OnlyScenarioID < 0; // a worker's cell writes nothing for Current Accounts
    for S := 0 to High(ScenarioArray) do
      if ScenarioArray[S].IncludeInResults and (not IsCA(ScenarioArray[S].ID)) and ((OnlyScenarioID < 0) or (ScenarioArray[S].ID = OnlyScenarioID)) then
        begin
          ScenarioID := ScenarioArray[S].ID;
          Inc(NumRead);
          ShowStep(Format(_('Reading IBC results: %s (%d of %d)'), [ScenarioArray[S].Name, NumRead, NumToRead]));
          // A batch of a stochastic calculation recalculates its runs only, and IBC ran for those
          // alone (MainForm.ScenarioNeededThisPass): a scenario it did not run for has no output
          // files now, and keeps the results written when it was calculated; so does Current
          // Accounts, written from the first scenario of the calculation that did. The runs a
          // parallel batch calculated did their own IBC in the workers and are not in IBCRanFor
          // either. CGH 2026-10-29
          if (OnlyScenarioID < 0) and InStochasticLoop and (not IBCRanFor.Contains(ScenarioID)) then
            begin
              IBCLog('Scenario: ' + ScenarioArray[S].Name + ' (not recalculated in this batch, or calculated in a worker: its IBC results are kept)');
              FirstScenario := false;
              continue;
            end;
          IBCLog('Scenario: ' + ScenarioArray[S].Name);
          for R := 0 to High(RegionArray) do
            begin
              if (OnlyRegionID >= 0) and (RegionArray[R].ID <> OnlyRegionID) then
                continue;
              IBCLog('Region: ' + RegionArray[R].Name);
              DoRegion := RegionIsCalculated(RegionArray[R]);
              if Length(RegionArray) > 1 then
                RegID := RegionArray[R].ID
              else
                RegID := RegionArray[0].ID;
              if DoRegion then
                begin
                  ProfSubEnter('IBC: load result files');
                  _LoadRegionFiles(RegID, ScenarioID);
                  ProfSubLeave;
                end;

              // PM2.5 concentrations: "natural", then each pollutant ("bc"), from the country and
              // from the rest of the world
              _Read(secConcentration, '[Health - PM2.5 concentration]', PollConc + '\PM2p5\' + NaturalBackground, 'natural', 1, 2);
              Row := 2;
              for Pollutant in PMPollutants do
                begin
                  _Read(secConcentration, '[Health - PM2.5 concentration]', PollConc + '\PM2p5\' + Pollutant + '\From National Emissions', IBCPollutantLabel(Pollutant), Row, 2);
                  _Read(secConcentration, '[Health - PM2.5 concentration]', PollConc + '\PM2p5\' + Pollutant + '\From Rest of World Emissions', IBCPollutantLabel(Pollutant), Row, 3);
                  inc(Row);
                end;

              if not Urban then
                begin
                  // Ozone concentrations, for health and for vegetation
                  if OzoneHealth then
                    begin
                      _Read(secOzoneConcentration, '[Health - Ozone concentration]', PollConc + '\Ozone health\From National Emissions', 'ppb', 1, 1);
                      _Read(secOzoneConcentration, '[Health - Ozone concentration]', PollConc + '\Ozone health\From Rest of World Emissions', 'ppb', 1, 2);
                    end;
                  if OzoneVegetation then
                    begin
                      Row := 1;
                      for Crop in Crops do
                        begin
                          _Read(secM7M12, '[M7/M12 values]', PollConc + '\Ozone vegetation\' + Crop + '\From National Emissions', Crop, Row, 2);
                          _Read(secM7M12, '[M7/M12 values]', PollConc + '\Ozone vegetation\' + Crop + '\From Rest of World Emissions', Crop, Row, 3);
                          inc(Row);
                        end;
                    end;
                  // Deaths and years of life lost from ozone: "deaths_f", "years_m"...
                  if OzoneHealth then
                    begin
                      Row := 1;
                      for Gen in ResultGenders do
                        begin
                          Branch := IndPath('Health Impacts\Mortality\Premature Deaths\Ozone\') + Gen + '\Age over 30\Respiratory Disease\Outdoor\Ozone Precursors\';
                          _Read(secOzoneDeaths, '[Health - Ozone]', Branch + 'From National Emissions', 'deaths_' + IBCGenderLabel(Gen), Row, 1);
                          _Read(secOzoneDeaths, '[Health - Ozone]', Branch + 'From Rest of World Emissions', 'deaths_' + IBCGenderLabel(Gen), Row, 2);
                          inc(Row);
                        end;
                      Row := 1;
                      for Gen in ResultGenders do
                        begin
                          Branch := IndPath('Health Impacts\Mortality\Years Of Life Lost\Ozone\') + Gen + '\Age over 30\Respiratory Disease\Outdoor\Ozone Precursors\';
                          _Read(secOzoneYLL, '[Health - Ozone Years Of Life Lost]', Branch + 'From National Emissions', 'years_' + IBCGenderLabel(Gen), Row, 1);
                          _Read(secOzoneYLL, '[Health - Ozone Years Of Life Lost]', Branch + 'From Rest of World Emissions', 'years_' + IBCGenderLabel(Gen), Row, 2);
                          inc(Row);
                        end;
                    end;
                end;

              // Deaths and years of life lost from PM2.5
              _ReadHealth(secPM25Deaths, '[Health - PM2.5 IER]', IndPath('Health Impacts\Mortality\Premature Deaths\PM2p5\'), true);
              _ReadHealth(secPM25YLL, '[Health - PM2.5 Years Of Life Lost]', IndPath('Health Impacts\Mortality\Years Of Life Lost\PM2p5\'), false);

              // Cases of illness from PM2.5
              if Morbidity then
                _ReadMorbidity(IndPath(MorbidityIndRoot + '\'));

              if not Urban then
                begin
                  // Crop loss: "Kilotonnes"
                  if OzoneVegetation then
                    for Crop in Crops do
                      begin
                        _Read(secCropLoss, '[Crop production loss - ' + Crop + ']', IndPath('Crop Loss\') + Crop + '\From National Emissions', 'Kilotonnes', 1, 1);
                        _Read(secCropLoss, '[Crop production loss - ' + Crop + ']', IndPath('Crop Loss\') + Crop + '\From Rest of World Emissions', 'Kilotonnes', 1, 2);
                      end;
                  // Global temperature change
                  Row := 0;
                  for Pollutant in TChangePollutants do
                    begin
                      _ReadTemperature(IndPath('Climate Impacts\Global Temperature Change due to country emissions\') + Pollutant, Pollutant, Row);
                      inc(Row);
                    end;
                end;
            end;
          FirstScenario := false;
        end;
  finally
    EndBulkExpressionWrites;
    ExprCacheEndInvalidateBatch;
    gl.DisableControls := OldDisableControls;
    datamodule1.EnableAll;
    ResultFiles.Free;
    VersionChecked.Free;
  end;
  IBCLog(Format('Finished IBC after calculation: %d expressions written, %d unchanged', [NumWritten, NumUnchanged]));
  LogMsgDetail(Format('IBC timing: after calculation %d ms (%d expressions written, %d unchanged)', [GetTickCount64 - T0, NumWritten, NumUnchanged]));
end;

/// /////////////////////////////////////////////////////////
// Checking an area's structure
//
// This replaces IBCCheckUp.vbs (version 5.6, updated for IBC 1.23). Like the script, it adds what
// is missing and deletes nothing. It also does two things the script did to branches already
// there: an effect branch whose name has brackets is given its effect's name, and the formulas of
// the Economic Damages and Summary PM2p5 Premature Deaths branches are written again. The branches
// to add come from "The IBC tree" above, the same list the check before a calculation uses, and
// are written in one go (see _BuildTree), with the scales, units, default values and notes the
// script gave them.
//
// Where IBC's branches go is the user's choice: under Key Assumptions\IBC and Indicators\IBC
// (recommended), or directly under Key Assumptions and Indicators. It is asked every time, so a
// later run can move the branches into the IBC folders or back out of them (an IBC folder left
// empty is then removed). Either way the branches are moved to their IBC 1.23 places below the
// chosen roots:
//   <IBC key assumption>           -> <root>\<IBC key assumption>
//   ...\Disease Rates              -> <root>\Disease Mortality Rates
//   ...\Disease Incidence Rates    -> <root>\Disease Morbidity Rates
//   <IBC indicator>                -> <root>\<IBC indicator>
//   ...\Premature Deaths           -> <root>\Health Impacts\Mortality\Premature Deaths
//   ...\Years of Life Lost         -> <root>\Health Impacts\Mortality\Years of Life Lost
//   ...\Morbidity\PM2p5            -> <root>\Health Impacts\Morbidity\Cases\PM2p5
//   ...\PM2p5\Preterm Birth        -> <root>\...\Cases\PM2p5\Infants\Newborn\Preterm Births
// A move only changes the branch's parent, as dragging it in the tree does: the branch keeps its
// ID, so its data come with it and every expression that refers to it still does. A branch whose
// new place is already taken is left where it is, and the log says so.
//
// The morbidity branches are added unless the user says no (asked only when some are missing).
// Morbidity is calculated once their data are entered.
// The IBC categories are made to sum their children (IBC's results below each of them add up),
// without a word to the user.
//
// Other differences from the script:
// * The Crop Loss category is added only when ozone vegetation is calculated. The script's test
//   was the wrong way round: it added the category when ozone was off and skipped it when on
//   (where it was then added further down, with the crops).
// * Default values are written for the first region rather than for region 1, which need not
//   exist. CGH 2026-10-19, 2026-10-20

{$IFDEF LEAPGUI}
function IBCCheckUp(const LogFile, ExtraPrompt: string): boolean;
const
  KATop = 'Key Assumptions';
  IndTop = 'Indicators';
  // The Key Assumptions branches that are IBC's, and the Indicators branches. AP Scaling and
  // Indoor Pollution are not added here, but IBC's death expressions and the indoor air pollution
  // functions (Functions.vbs) look for them beside the others.
  IBCKeyAssumptions: array [0 .. 8] of string = ('Rest of World Mitigation Effort', 'Demographics', 'Disease Mortality Rates', 'Disease Rates', DiseaseMorbidityRates, OldDiseaseMorbidityRates, 'Crop Production',
    'AP Scaling', 'Indoor Pollution');
  IBCIndicators: array [0 .. 7] of string = ('Outdoor Pollutant Concentrations', 'Health Impacts', 'Premature Deaths', 'Years of Life Lost', 'Crop Loss', 'Climate Impacts', 'Economic Damages',
    'Summary PM2p5 Premature Deaths');
var
  App: ILEAPApplication;
  Log: TStringList;
  Country: TCountryRecord;
  Opt: TIBCOptions;
  KARoot, IndRoot, Root, Base, Crop: string;
  UseFolders, MorbidityPresent, MorbidityHasData: boolean;
  OldVerbose: integer;
  // Survey: what Check IBC would do, found before anything is changed (see _Survey)
  DryRun: boolean;
  PlanMoves, PlanNames, PlanBlocked, PlanDests: TStringList;
  PlanRenames: integer;

  procedure _Log(const Txt: string);
  begin
    if not DryRun then
      Log.Add(Txt);
  end;

  function _ID(const Path: string): integer;
  var
    VariableID: integer;
  begin
    result := GetBranchIDFromFullName(trim(Path), VariableID);
    if result = 0 then
      raise Exception.CreateFmt(_('Branch "%s" was not found.'), [Path]);
  end;

  procedure _AppendBranch(const ID: integer; const BranchName: string; const ParentID, Order, BranchType: integer);
  // One new row in the branch table. Not written inside "with MasterStructure do": there, Name
  // means the table component's own name, and the first version of this code gave every branch it
  // added the name "MasterStructure". CGH 2026-10-20
  var
    T: TSEInxTable;
  begin
    T := datamodule1.MasterStructure;
    T.Append;
    T.FieldByName(BranchIDString).AsInteger := ID;
    T.FieldByName(NameString).AsString := BranchName;
    T.FieldByName(ParentBranchIDString).AsInteger := ParentID;
    T.FieldByName(BranchOrderString).AsInteger := Order;
    T.FieldByName(BranchTypeString).AsInteger := BranchType;
    T.Post;
  end;

  procedure _Category(const Parent, Name: string; const BranchType: integer; const Notes: string);
  // One category that the moves below need before the tree is built: the two IBC branches, and
  // Health Impacts and Mortality. Written straight into the branch table, as _BuildTree does.
  // LEAP.AddBranch looks for the parent in the tree on screen, which is not refreshed while Check
  // IBC runs, so it could not find a category it had just added ("Cannot find branch with parent
  // ID", adding Mortality below a new Health Impacts). CGH 2026-10-20
  var
    ParentID, NewID: integer;
  begin
    if DryRun or BranchExists(Parent + '\' + Name) then
      exit;
    ParentID := _ID(Parent);
    NewID := GetNextUnusedBranchID;
    _AppendBranch(NewID, Name, ParentID, Length(GetChildIDArray(ParentID)), BranchType);
    datamodule1.MasterStructure.Changed := true; // enables Save
    StaticPutExpression(NewID, SumChildrenID, true, true, false);
    BranchesCached := false; // as _ReloadBranches, below
    InitBranches;
    gl.APITreeCached := false;
    if Notes <> '' then
      App.Branch['ID=' + IntToStr(NewID)].Notes := Notes;
    _Log('  Added category: ' + Parent + '\' + Name);
  end;

  procedure _SetExpression(const Branch, Expression: string);
  // One of the formulas Check IBC keeps up to date, in Current Accounts in the first region:
  // written only when it differs from what is there, so that a run that changes nothing leaves
  // the area unchanged. CGH 2026-10-20
  var
    BV: TBranchVariable;
    Compiled, Stored, Display: string;
    FromScenarioID, FromRegionID: integer;
  begin
    BV := ResolveBV(Branch + ':Indicator');
    Compiled := BigCompileExp(Expression, BV.BranchID, CurrentAccountsID, FirstRegionID, BV.VariableID);
    Stored := GetExpression(BV.BranchID, BV.VariableID, FirstRegionID, CurrentAccountsID, FromScenarioID, FromRegionID);
    if (FromScenarioID = CurrentAccountsID) and (FromRegionID = FirstRegionID) and (trim(Stored) = trim(Compiled)) then
      exit;
    EvaluateExpression(BV.BranchID, CurrentAccountsID, FirstRegionID, BV.VariableID, Expression, Compiled, Display, FromScenarioID, FromRegionID);
  end;

  procedure _Progress(const Percent: integer; const Caption: string);
  begin
    App.SetProgressBar(Percent, Caption);
  end;

  procedure _RenameEffectBranches;
  // Effect branches with brackets in their names take the effect's own name.
  var
    k: integer;
    IDs: TArray<integer>;
    OldName, NewName: string;
  begin
    IDs := nil;
    for k := 0 to High(BranchArray) do
      if (BranchArray[k].BranchType in [BTypeDMDPollution, BTypeTRNPollution]) and (BranchArray[k].EffectID <> -1) and (Pos('(', BranchArray[k].Name) <> 0) and
        (GetEffect(BranchArray[k].EffectID).Name <> BranchArray[k].Name) then
        IDs := IDs + [BranchArray[k].BranchID];
    if DryRun then
      begin
        PlanRenames := Length(IDs);
        exit;
      end;
    for k := 0 to High(IDs) do
      begin
        OldName := GetFullBranchName(IDs[k], false);
        NewName := GetEffect(GetBranch(IDs[k]).EffectID).Name;
        App.Branch['ID=' + IntToStr(IDs[k])].Name := NewName;
        _Log('  Adjusted effect branch ' + Quoted(OldName) + ' name to: ' + Quoted(NewName));
      end;
  end;

  procedure _ReloadBranches;
  begin
    BranchesCached := false;
    InitBranches;
    gl.APITreeCached := false;
  end;

  procedure _Move(const FromPath, ToParent, NewName: string);
  // The branch at FromPath, if there is one, to below ToParent, renamed NewName if that is given.
  // Left where it is if a different branch already has its new place.
  var
    ID, ParentID: integer;
    Name, Dest: string;
    SameParent: boolean;
  begin
    if not BranchExists(FromPath) then
      exit;
    ID := _ID(FromPath);
    if NewName <> '' then
      Name := NewName
    else
      Name := GetBranch(ID).Name;
    Dest := ToParent + '\' + Name;
    if BranchExists(Dest) then
      begin
        if _ID(Dest) <> ID then
          if DryRun then
            begin
              if PlanBlocked.IndexOf(FromPath) = -1 then
                PlanBlocked.Add(FromPath);
            end
          else
            _Log('  Not moved: ' + Quoted(FromPath) + ', because ' + Quoted(Dest) + ' is already there.');
        exit;
      end;
    // Only renamed, if it stays below the same branch
    SameParent := SameText(Copy(FromPath, 1, LastDelimiter('\', FromPath) - 1), ToParent) or (BranchExists(ToParent) and (_ID(ToParent) = GetParentID(ID)));
    if DryRun then
      begin
        if SameParent then
          begin
            if PlanNames.IndexOf(FromPath + '  ->  ' + Name) = -1 then
              PlanNames.Add(FromPath + '  ->  ' + Name);
          end
        else if PlanMoves.IndexOf(FromPath + '  ->  ' + Dest) = -1 then
          PlanMoves.Add(FromPath + '  ->  ' + Dest);
        PlanDests.Add(LowerCase(Dest)); // what is below it will be there after the change
        exit;
      end;
    ParentID := _ID(ToParent);
    if ParentID <> GetParentID(ID) then
      begin
        // As a drag in the tree does it: the new parent, and the last place among its branches
        if not(APIPutField('MasterStructure', BranchIDString, ID, BranchOrderString, Length(GetChildIDArray(ParentID)), datamodule1.MasterStructure) and
          APIPutField('MasterStructure', BranchIDString, ID, ParentBranchIDString, ParentID, datamodule1.MasterStructure)) then
          raise Exception.CreateFmt(_('Branch "%s" could not be moved.'), [FromPath]);
        _ReloadBranches;
      end;
    if GetBranch(ID).Name <> Name then
      begin
        App.Branch['ID=' + IntToStr(ID)].Name := Name;
        _ReloadBranches;
      end;
    if SameParent then
      _Log('  Renamed ' + Quoted(FromPath) + ' to ' + Quoted(Name))
    else
      _Log('  Moved ' + Quoted(FromPath) + ' to ' + Quoted(Dest));
  end;

  procedure _RemoveEmptyFolders;
  // The IBC folders, once moving the branches out of them has left them empty. LEAP added them,
  // and an empty one would only mislead.
  var
    Folder: string;
    ID: integer;
  begin
    for Folder in [KATop + '\IBC', IndTop + '\IBC'] do
      if BranchExists(Folder) then
        begin
          ID := _ID(Folder);
          if Length(GetChildIDArray(ID)) = 0 then
            begin
              Dictionary.DeleteTreeBranches(ID); // as the tree's Delete does (DeleteTreeBranch)
              MarkAllChanged('Check IBC');
              _ReloadBranches;
              _Log('  Removed the empty category: ' + Folder);
            end;
        end;
  end;

  procedure _MoveExistingBranches;
  // The area's IBC branches to their IBC 1.23 places below the chosen roots (see above), from
  // either layout: into the IBC folders, or back out of them. Branches already in place stay, so
  // without the IBC folders an older area moves only its renamed and regrouped branches.
  var
    Name, KAFrom, IndFrom, MorbRoot: string;
  begin
    if UseFolders then
      begin
        _Category(KATop, 'IBC', BTypeKeyAssumptionCategory, 'Key assumptions used by IBC (the Integrated Benefits Calculator).');
        _Category(IndTop, 'IBC', BTypeIndicatorCategory, 'Results of IBC (the Integrated Benefits Calculator).');
      end;
    for KAFrom in [KATop, KATop + '\IBC'] do
      if not SameText(KAFrom, KARoot) then
        for Name in IBCKeyAssumptions do
          if Name = 'Disease Rates' then
            _Move(KAFrom + '\' + Name, KARoot, 'Disease Mortality Rates') // its IBC 1.23 name
          else if Name = OldDiseaseMorbidityRates then
            _Move(KAFrom + '\' + Name, KARoot, DiseaseMorbidityRates)
          else
            _Move(KAFrom + '\' + Name, KARoot, '');
    // In place already, but with an old name
    _Move(KARoot + '\Disease Rates', KARoot, 'Disease Mortality Rates');
    _Move(KARoot + '\' + OldDiseaseMorbidityRates, KARoot, DiseaseMorbidityRates);
    for IndFrom in [IndTop, IndTop + '\IBC'] do
      if not SameText(IndFrom, IndRoot) then
        for Name in IBCIndicators do
          if (Name <> 'Premature Deaths') and (Name <> 'Years of Life Lost') then
            _Move(IndFrom + '\' + Name, IndRoot, '');
    // Premature Deaths and Years of Life Lost from where earlier versions had them, directly below
    // either root, to Health Impacts\Mortality
    for Name in ['Premature Deaths', 'Years of Life Lost'] do
      for IndFrom in [IndTop, IndTop + '\IBC'] do
        if BranchExists(IndFrom + '\' + Name) then
          begin
            _Category(IndRoot, 'Health Impacts', BTypeIndicatorCategory, '');
            _Category(IndRoot + '\Health Impacts', 'Mortality', BTypeIndicatorCategory, 'Mortality');
            _Move(IndFrom + '\' + Name, IndRoot + '\Health Impacts\Mortality', '');
          end;
    // The morbidity indicators as first laid out (Morbidity\PM2p5, with Preterm Birth beside the
    // genders) into Morbidity\Cases\PM2p5, with Preterm Births under Infants\Newborn. Before the
    // moves above have happened (the survey), Health Impacts may still be below either root.
    MorbRoot := IndRoot + '\Health Impacts\Morbidity';
    for IndFrom in [IndRoot, IndTop, IndTop + '\IBC'] do
      if BranchExists(IndFrom + '\Health Impacts\Morbidity\PM2p5') then
        begin
          _Category(MorbRoot, 'Cases', BTypeIndicatorCategory, 'Cases of illness');
          _Move(IndFrom + '\Health Impacts\Morbidity\PM2p5', MorbRoot + '\Cases', '');
        end;
    for IndFrom in [IndRoot, IndTop, IndTop + '\IBC'] do
      // beside the genders, or already under Infants\Newborn but with its old name (renamed in place)
      for Name in [IndFrom + '\Health Impacts\Morbidity\PM2p5\' + PretermBirth, IndFrom + '\Health Impacts\Morbidity\Cases\PM2p5\' + PretermBirth,
        IndFrom + '\Health Impacts\Morbidity\Cases\PM2p5\Infants\Newborn\' + PretermBirth] do
        if BranchExists(Name) then
          begin
            _Category(MorbRoot + '\Cases\PM2p5', 'Infants', BTypeIndicatorCategory, '');
            _Category(MorbRoot + '\Cases\PM2p5\Infants', 'Newborn', BTypeIndicatorCategory, '');
            _Move(Name, MorbRoot + '\Cases\PM2p5\Infants\Newborn', 'Preterm Births');
          end;
    if not DryRun then
      begin
        if not UseFolders then
          _RemoveEmptyFolders;
        ScenarioExprCache_Clear; // as after a drag in the tree
      end;
  end;

  function _CategoriesNotSumming(const AfterMoves: boolean): TArray<integer>;
  // The IBC categories that do not sum their children. IBC's results below a category all add up,
  // so every one of them should; categories LEAP added before 2026-10-20 did not. Before the moves
  // each is found where the area has it; after them, in its IBC 1.23 place. The top Key
  // Assumptions and Indicators branches are left alone: they hold more than IBC's branches.
  var
    Node: TIBCNode;
    Path: string;
    ID: integer;
  begin
    result := nil;
    if UseFolders then
      for Path in [KARoot, IndRoot] do
        if BranchExists(Path) and not GetBranch(_ID(Path)).SumChildren then
          result := result + [_ID(Path)];
    for Node in IBCTree(Opt) do
      if Node.Kind in [inKACategory, inIndCategory] then
        begin
          if not AfterMoves then
            Path := IBCNodePath(Node)
          else if Node.Kind = inKACategory then
            Path := KARoot + '\' + Node.Path
          else
            Path := IndRoot + '\' + Node.Path;
          if BranchExists(Path) then
            begin
              ID := _ID(Path);
              if not GetBranch(ID).SumChildren then
                result := result + [ID];
            end;
        end;
  end;

  procedure _AllowSumming(const AfterMoves: boolean);
  var
    ID: integer;
    Any: boolean;
  begin
    Any := false;
    for ID in _CategoriesNotSumming(AfterMoves) do
      begin
        StaticPutExpression(ID, SumChildrenID, true, true, false);
        Any := true;
      end;
    if Any then
      _ReloadBranches; // SumChildren is held in the branch list
  end;

  function _MorbidityHasData: boolean;
  // Whether the morbidity branches hold anything beyond what Check IBC puts there: a stored
  // expression (any scenario or region) that is not blank, not zero and not the branch's default.
  var
    Full: TIBCOptions;
    Node: TIBCNode;
    Defaults: TDictionary<integer, string>;
    IDs: TList<integer>;
    Path, Exp, Cmt, Def: string;
    k, c, s, R, ID, VarID, FromScenarioID, FromRegionID: integer;
    V, D: double;
  begin
    result := false;
    Full := Opt;
    Full.Morbidity := true;
    Defaults := TDictionary<integer, string>.Create;
    IDs := TList<integer>.Create;
    try
      for Node in IBCTree(Full) do
        if Node.Kind in [inKA, inIndicator] then
          begin
            Path := IBCNodePath(Node);
            if BranchExists(Path) then
              Defaults.AddOrSetValue(_ID(Path), Node.Default);
          end;
      for Path in [KAPath(DiseaseMorbidityRates), IndPath('Health Impacts\Morbidity')] do
        if BranchExists(Path) then
          IDs.Add(_ID(Path));
      k := 0;
      while k < IDs.Count do // and every branch below them
        begin
          for c in GetChildIDArray(IDs[k]) do
            IDs.Add(c);
          inc(k);
        end;
      for ID in IDs do
        begin
          case GetBranch(ID).BranchType of
            BTypeKeyAssumption:
              VarID := DMDActivityLevelID;
            BTypeIndicator:
              VarID := IndicatorID;
          else
            continue;
          end;
          if not Defaults.TryGetValue(ID, Def) then
            Def := '';
          for s := 0 to High(ScenarioArray) do
            for R := 0 to High(RegionArray) do
              begin
                Exp := GetExpression(ID, VarID, RegionArray[R].ID, ScenarioArray[s].ID, FromScenarioID, FromRegionID);
                if (FromScenarioID <> ScenarioArray[s].ID) or (FromRegionID <> RegionArray[R].ID) then
                  continue; // inherited, not stored here
                Exp := trim(RemoveComment(Exp, Cmt));
                if Exp = '' then
                  continue;
                if TryStrToFloat(Exp, V, Invariant) then
                  begin
                    if V = 0 then
                      continue;
                    if TryStrToFloat(Def, D, Invariant) and SameValue(V, D) then
                      continue;
                  end;
                exit(true);
              end;
        end;
    finally
      Defaults.Free;
      IDs.Free;
    end;
  end;

  procedure _AskMorbidity;
  // Whether to include the morbidity branches (the Disease Morbidity Rates key assumptions and the
  // Health Impacts\Morbidity indicators). Yes adds any that are missing. No removes them if the area
  // has them (Births is kept: it is ordinary demographic data); the user is warned only when they
  // hold data of their own (_MorbidityHasData). Asked every time, in either layout. CGH 2026-10-20
  var
    Msg: string;
  begin
    ClearIBCPlaces;
    MorbidityPresent := BranchExists(KAPath(DiseaseMorbidityRates)) or BranchExists(IndPath('Health Impacts\Morbidity'));
    MorbidityHasData := MorbidityPresent and _MorbidityHasData;
    Msg := _('Illnesses caused by PM2.5.');
    if MorbidityHasData then
      Msg := Msg + sLineBreak + sLineBreak + _('Warning: No deletes the data already entered in these branches.');
    Opt.Morbidity := MessageDlg(Msg, mtConfirmation, [mbYes, mbNo], 0, mbYes, _('Include the morbidity branches?')) = mrYes;
  end;

  procedure _RemoveMorbidity;
  // The morbidity branches and everything below them, as the tree's Delete removes a branch
  var
    Path: string;
  begin
    ClearIBCPlaces;
    for Path in [KAPath(DiseaseMorbidityRates), IndPath('Health Impacts\Morbidity')] do
      if BranchExists(Path) then
        begin
          Dictionary.DeleteTreeBranches(_ID(Path));
          MarkAllChanged('Check IBC');
          _ReloadBranches;
          _Log('  Removed: ' + Path);
        end;
    ClearIBCPlaces;
  end;

  function _AskWhere: boolean;
  // Under the IBC branches, or directly under Key Assumptions and Indicators? Asked every time, so
  // that a later run can move the branches into the folders or back out of them. False if the
  // user cancels.
  begin
    result := true;
    UseFolders := true;
    case MessageDlg(KATop + '\IBC' + sLineBreak + IndTop + '\IBC' + sLineBreak + sLineBreak + _('Recommended.'), mtConfirmation, [mbYes, mbNo, mbCancel], 0, mbYes,
      _('Put the IBC branches in these folders?')) of
      mrYes:
        UseFolders := true;
      mrNo:
        UseFolders := false;
    else
      result := false;
    end;
    if UseFolders then
      begin
        KARoot := KATop + '\IBC';
        IndRoot := IndTop + '\IBC';
      end
    else
      begin
        KARoot := KATop;
        IndRoot := IndTop;
      end;
  end;

  function _Count(const N: integer; const One, Many: string): string;
  // "1 branch" or "3 branches"
  begin
    if N = 1 then
      result := One
    else
      result := Format(Many, [N]);
  end;

  function _ArrivesByMove(const Path: string): boolean;
  // Whether Path will be there once the planned moves and renames are made: it is the place a
  // branch goes to, or below it. Such a branch is not missing, and is not counted as added.
  var
    D, P: string;
  begin
    P := LowerCase(Path);
    for D in PlanDests do
      if (P = D) or StartsStr(D + '\', P) then // below it: D plus a separator, not any path that merely begins with D's text (bug 566). CGH 2026-11-03
        exit(true);
    result := false;
  end;

  function _Survey: boolean;
  // What Check IBC would do, found without changing anything, and the question put to the user
  // about it. False when the user says no, or when there is nothing to do (and they are told so).
  const
    MaxListed = 40;
  var
    Node: TIBCNode;
    Missing: TStringList;
    Path, Parent, Heading, Msg, Details: string;
    Toadd, Existing, i, p: integer;
  begin
    result := false;
    PlanRenames := 0;
    Existing := 0;
    Toadd := 0;
    DryRun := true;
    try
      _RenameEffectBranches;
      _MoveExistingBranches;
    finally
      DryRun := false;
    end;
    ClearIBCPlaces;
    Missing := TStringList.Create;
    try
      for Node in IBCTree(Opt) do
        if Node.Built then
          begin
            Path := IBCNodePath(Node);
            if BranchExists(Path) or _ArrivesByMove(Path) then
              inc(Existing)
            else
              begin
                inc(Toadd);
                // the highest missing branch above it
                repeat
                  p := LastDelimiter('\', Path);
                  Parent := Copy(Path, 1, p - 1);
                  if (p = 0) or BranchExists(Parent) then
                    break;
                  Path := Parent;
                until false;
                if Missing.IndexOf(Path) = -1 then
                  Missing.Add(Path);
              end;
          end;
      if UseFolders and not BranchExists(KARoot) then
        inc(Toadd);
      if UseFolders and not BranchExists(IndRoot) then
        inc(Toadd);

      // The details, shown on request
      Details := '';
      if PlanMoves.Count > 0 then
        Details := _('Move:') + sLineBreak + PlanMoves.Text;
      if PlanNames.Count > 0 then
        Details := Details + sLineBreak + _('Rename:') + sLineBreak + PlanNames.Text;
      if PlanBlocked.Count > 0 then
        Details := Details + sLineBreak + _('Cannot move (the new place is taken):') + sLineBreak + PlanBlocked.Text;
      if Missing.Count > 0 then
        begin
          Details := Details + sLineBreak + _('Add:') + sLineBreak;
          for i := 0 to Min(Missing.Count, MaxListed) - 1 do
            Details := Details + Missing[i] + sLineBreak;
          if Missing.Count > MaxListed then
            Details := Details + Format(_('and %d more'), [Missing.Count - MaxListed]) + sLineBreak;
        end;

      if (PlanMoves.Count = 0) and (PlanNames.Count = 0) and (Toadd = 0) and (PlanRenames = 0) and gl.IncIndicators and not(MorbidityPresent and not Opt.Morbidity) then
        begin
          _AllowSumming(false);
          if not UseFolders then
            _RemoveEmptyFolders;
          Msg := _('No changes needed.');
          if PlanBlocked.Count > 0 then
            Msg := Msg + sLineBreak + sLineBreak + _Count(PlanBlocked.Count, _('1 branch could not be moved.'), _('%d branches could not be moved.'));
          MessageDlg(Msg, mtInformation, [mbOK], 0, mbOK, Format(_('"%s" is ready for IBC.'), [gl.CurrentArea]), trim(Details));
          exit;
        end;

      // What was found, and what will be done
      if Existing = 0 then
        Heading := _('No IBC branches were found.')
      else if Toadd > 0 then
        Heading := _('Some IBC branches are missing.')
      else
        Heading := _('Some IBC branches need updating.');
      Msg := '';
      if ExtraPrompt <> '' then
        Msg := ExtraPrompt + sLineBreak + sLineBreak;
      Msg := Msg + _('This will:');
      if PlanMoves.Count > 0 then
        Msg := Msg + sLineBreak + _Count(PlanMoves.Count, _('- move 1 branch'), _('- move %d branches'));
      if PlanNames.Count > 0 then
        Msg := Msg + sLineBreak + _Count(PlanNames.Count, _('- rename 1 branch'), _('- rename %d branches'));
      if Toadd > 0 then
        Msg := Msg + sLineBreak + _Count(Toadd, _('- add 1 branch'), _('- add %d branches'));
      if PlanRenames > 0 then
        Msg := Msg + sLineBreak + _Count(PlanRenames, _('- rename 1 effect branch'), _('- rename %d effect branches'));
      if not gl.IncIndicators then
        Msg := Msg + sLineBreak + _('- turn on Indicators');
      if MorbidityPresent and not Opt.Morbidity then
        if MorbidityHasData then
          Msg := Msg + sLineBreak + _('- remove the morbidity branches and their data')
        else
          Msg := Msg + sLineBreak + _('- remove the morbidity branches');
      if PlanBlocked.Count > 0 then
        Msg := Msg + sLineBreak + sLineBreak + _Count(PlanBlocked.Count, _('1 branch cannot be moved.'), _('%d branches cannot be moved.'));
      if MorbidityHasData and not Opt.Morbidity then
        Msg := Msg + sLineBreak + sLineBreak + _('Continue?')
      else
        Msg := Msg + sLineBreak + sLineBreak + _('No data will be deleted. Continue?');
      result := MessageDlg(Msg, mtConfirmation, [mbYes, mbNo], 0, mbYes, Heading, trim(Details)) = mrYes;
    finally
      Missing.Free;
    end;
  end;

  procedure _BuildTree(const Nodes: TArray<TIBCNode>);
  // Adds every branch of the IBC tree the area lacks. The rows are written straight into the branch
  // table and LEAP's branch list is reloaded once, after all of them. Through the API (LEAP.AddBranch)
  // the whole branch list and tree were reloaded after every branch, and a new area needs about
  // 2,500. Then each new branch gets what LEAP.AddBranch gave it: its scale and unit, and its default
  // value and notes. CGH 2026-10-20
  const
    BranchTypes: array [TIBCNodeKind] of integer = (BTypeKeyAssumptionCategory, BTypeKeyAssumption, BTypeIndicatorCategory, BTypeIndicator);
    KindNames: array [TIBCNodeKind] of string = ('key assumption category', 'key assumption branch', 'indicator category', 'output branch');
  var
    IDs: TDictionary<string, integer>; // full name (lower case) -> ID, of the branches added
    Orders: TDictionary<integer, integer>; // parent ID -> the next branch's place below it
    AddedIDs, AddedNodes: TList<integer>;
    Node: TIBCNode;
    Full, ParentFull, Name, Compiled, Display: string;
    NextID, ParentID, Order, k, p, VarID, KAVarID, IndVarID, FromScenarioID, FromRegionID: integer;
  begin
    IDs := TDictionary<string, integer>.Create;
    Orders := TDictionary<integer, integer>.Create;
    AddedIDs := TList<integer>.Create;
    AddedNodes := TList<integer>.Create;
    try
      NextID := GetNextUnusedBranchID;
      for k := 0 to High(Nodes) do
        begin
          Node := Nodes[k];
          if not Node.Built then
            continue;
          if Node.Kind in [inKACategory, inKA] then
            Full := KARoot + '\' + Node.Path
          else
            Full := IndRoot + '\' + Node.Path;
          if IDs.ContainsKey(LowerCase(Full)) or BranchExists(Full) then
            continue;
          p := LastDelimiter('\', Full);
          ParentFull := Copy(Full, 1, p - 1);
          Name := Copy(Full, p + 1, MaxInt);
          if not IDs.TryGetValue(LowerCase(ParentFull), ParentID) then
            ParentID := _ID(ParentFull);
          if not Orders.TryGetValue(ParentID, Order) then
            Order := Length(GetChildIDArray(ParentID)); // as AddNewBranch numbers them
          _AppendBranch(NextID, Name, ParentID, Order, BranchTypes[Node.Kind]);
          Orders.AddOrSetValue(ParentID, Order + 1);
          IDs.Add(LowerCase(Full), NextID);
          AddedIDs.Add(NextID);
          AddedNodes.Add(k);
          _Log('  Added ' + KindNames[Node.Kind] + ': ' + Full);
          inc(NextID);
        end;
      if AddedIDs.Count = 0 then
        exit;
      datamodule1.MasterStructure.Changed := true; // enables Save
      _ReloadBranches;

      KAVarID := 0;
      IndVarID := 0;
      for k := 0 to AddedIDs.Count - 1 do
        begin
          Node := Nodes[AddedNodes[k]];
          VarID := 0;
          case Node.Kind of
            inKA:
              begin
                StaticPutExpression(AddedIDs[k], dActivityDataNumScale, GetScaleFromName(Node.Scale), true, false);
                PutExpression(AddedIDs[k], dActivityDataMacroScaleUnits, FirstRegionID, CurrentAccountsID, IfThen(Node.UnitName = '', 'Unspecified', Node.UnitName));
                if KAVarID = 0 then
                  KAVarID := ResolveBV(GetFullBranchName(AddedIDs[k], false) + ':Activity Level').VariableID;
                VarID := KAVarID;
              end;
            inIndicator:
              begin
                StaticPutExpression(AddedIDs[k], IndicatorScaleID, GetScaleFromName(Node.Scale), true, false);
                PutExpression(AddedIDs[k], IndicatorUnitID, FirstRegionID, CurrentAccountsID, IfThen(Node.UnitName = '', 'Unspecified', Node.UnitName));
                if IndVarID = 0 then
                  IndVarID := ResolveBV(GetFullBranchName(AddedIDs[k], false) + ':Indicator').VariableID;
                VarID := IndVarID;
              end;
          end;
          if (Node.Default <> '') and (VarID <> 0) then
            EvaluateExpression(AddedIDs[k], CurrentAccountsID, FirstRegionID, VarID, Node.Default, Compiled, Display, FromScenarioID, FromRegionID);
          if Node.Notes <> '' then
            App.Branch['ID=' + IntToStr(AddedIDs[k])].Notes := Node.Notes;
        end;
      _ReloadBranches; // the scales, as LEAP.AddBranch reloaded after writing them
    finally
      IDs.Free;
      Orders.Free;
      AddedIDs.Free;
      AddedNodes.Free;
    end;
  end;

  function _Enabled(const Status: boolean): string;
  begin
    if Status then
      result := 'enabled'
    else
      result := 'not enabled';
  end;

begin
  result := false;
  // The country must be one IBC has data for
  Country := GetCountryFromName(gl.AreaCountryName);
  if (Country.CountryID = -1) or (Country.CountryID = -2) or (not Country.IBC_PM25) then // -2: a fictitious country
    begin
      MessageDlg(Format(_('LEAP Area "%s" is not properly set up to use IBC.'), [gl.CurrentArea]) + sLineBreak + sLineBreak +
        _('Choose a valid supported country on the Basic Parameters: Scope & Scale screen.'), mtWarning, [mbOK], 0);
      exit;
    end;
  // Read before Indicators are switched on below, as the script read them. Morbidity is set up unless
  // the user says no (_AskMorbidity).
  Opt := IBCOptions(true);

  App := Mainfrm.LEAPAutoIntf as ILEAPApplication;
  BVCache.Clear;
  DryRun := false;
  if not _AskWhere then
    exit;
  _AskMorbidity;
  // Then what would be done, and the user's go-ahead: nothing is changed before it
  PlanMoves := TStringList.Create;
  PlanNames := TStringList.Create;
  PlanBlocked := TStringList.Create;
  PlanDests := TStringList.Create;
  try
    if not _Survey then
      exit;
  finally
    PlanMoves.Free;
    PlanNames.Free;
    PlanBlocked.Free;
    PlanDests.Free;
  end;

  Log := TStringList.Create;
  OldVerbose := gl.Verbose;
  try
    if FileExists(LogFile) then
      SysUtils.DeleteFile(LogFile);
    gl.Verbose := VerboseStopOnErrors; // the API's refusals become exceptions, not dialogs
    App.DisableControls;
    App.ShowProgressBar(Format(_('Checking "%s" for IBC'), [gl.CurrentArea]), _('Starting'));
    try
      _Log('LEAP area: ' + Quoted(gl.CurrentArea) + ' is configured to use IBC data from country: ' + Quoted(gl.AreaCountryName));
      _Log('');
      _Log('IBC PM2.5 calculations ' + _Enabled(true) + '.');
      _Log('IBC Ozone health calculations ' + _Enabled(Opt.OzoneHealth) + '.');
      _Log('IBC Ozone vegetation calculations ' + _Enabled(Opt.OzoneVegetation) + '.');
      _Log('IBC Indoor Air Pollution Calculations ' + _Enabled(Opt.Indoor) + '.');
      _Log('IBC Urban Calculations ' + _Enabled(Opt.Urban) + '.');
      _Log('');
      _Progress(5, 'Checking Emission Branch Names');
      _RenameEffectBranches;

      // Indicators on, before any branch below them is looked for (the ozone settings above were
      // read with them as they were, as the script read them)
      if not gl.IncIndicators then
        begin
          App.AreaSetting['ShowIndicators'] := true;
          _ReloadBranches;
        end;

      _Progress(10, 'Moving IBC Branches');
      _Log('Checking Where IBC Branches Are');
      _MoveExistingBranches;

      _Progress(20, 'Adding Missing IBC Branches');
      _Log('Checking Key Assumptions and Indicators');
      App.ActiveScenario := GetScenario(CurrentAccountsID).Name;
      if MorbidityPresent and not Opt.Morbidity then
        _RemoveMorbidity;
      _BuildTree(IBCTree(Opt));
      _AllowSumming(true);
      if not BranchExists(KARoot + '\AP Scaling\Outdoor') and not BranchExists(KATop + '\AP Scaling\Outdoor') then
        _Log('Note: ' + KARoot + '\AP Scaling\Outdoor is missing. It is not added here: it comes with IBC''s template area.');

      // The formulas of Economic Damages and Summary PM2p5 Premature Deaths, written when they differ.
      // The branches were looked up by name before the moves, so look them up again.
      BVCache.Clear;
      _Progress(90, 'Economic Impacts');
      _Log('Checking Economic Impact Branches');
      Root := IndRoot + '\Economic Damages';
      _SetExpression(Root + '\Mortality\Total_Deaths', IndRoot + '\Health Impacts\Mortality\Premature Deaths:Indicator');
      _SetExpression(Root + '\Mortality\Value_of a Statistical Human Life', '0');
      _SetExpression(Root + '\Mortality\Economic Cost', 'Total_Deaths:Indicator[People]*Value_of a Statistical Human Life:Indicator[Million $/Person]/1000');
      if Opt.OzoneVegetation then
        for Crop in Crops do
          begin
            Base := Root + '\Crops\' + Crop;
            _SetExpression(Base + '\Crop_Losses', IndRoot + '\Crop Loss\' + Crop + ':Indicator');
            _SetExpression(Base + '\Economic Cost', 'Crop_Losses:Indicator[Tonnes]*' + Base + '\Price:Indicator[$/Tonne]');
          end;
      Base := IndRoot + '\Summary PM2p5 Premature Deaths';
      _SetExpression(Base + '\Indoor', IndRoot + '\Health Impacts\Mortality\Premature Deaths\PM2p5:Indicator[People, Tag=Indoor]');
      _SetExpression(Base + '\Outdoor', IndRoot + '\Health Impacts\Mortality\Premature Deaths\PM2p5:Indicator[People, Tag=Outdoor]');
      _SetExpression(Root + '\Mortality Costs', Root + '\Mortality\Economic Cost:Indicator[Billion $]');
      if Opt.OzoneVegetation then
        begin
          Base := '';
          for Crop in Crops do
            AddComma(Base, Root + '\Crops\' + Crop + '\Economic Cost:Indicator[Billion $]', '+');
          _SetExpression(Root + '\Crop Costs', Base);
        end;

      _Log('Finalizing...');
      _Progress(95, 'Finalizing..');
      App.RefreshResources;
      _Log('Done');
      _Progress(100, 'Done!');
      App.Refresh;
      result := true;
    finally
      App.EnableControls;
      App.CloseProgressBar;
    end;
  finally
    gl.Verbose := OldVerbose;
    try
      Log.SaveToFile(LogFile, TEncoding.UTF8); // what was done before any error, for the record
    except
      on E: Exception do
        LogMsg('IBC check log could not be written: ' + E.Message);
    end;
    Log.Free;
  end;
end;
{$ENDIF}

initialization

BVCache := TDictionary<string, TBranchVariable>.Create;
IBCPlaces := TDictionary<string, string>.Create;
WrittenResults := TDictionary<string, string>.Create;
IBCRuns := TList<TIBCRun>.Create;
IBCRanFor := TList<integer>.Create;

finalization

IBCRanFor.Free;

BVCache.Free;
IBCPlaces.Free;
WrittenResults.Free;
// Runs still going when LEAP closes are left to finish on their own.
for var Run in IBCRuns do
  if Run.Process <> 0 then
    CloseHandle(Run.Process);
IBCRuns.Free;

end.
