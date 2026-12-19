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

const
  DictionaryVersion = 541;
  MinUpdatableVersion = 309; // corresponds to 2011.45 - if older need to upgrade in stages
  HelpVersion = '2027.0';
  IBCCoreVersion = 9;
  MinPluginDictionaryVersion = 510;
  PlugInFileFormat = 1;
  MinMapWinGISVersion = '5.0.2.0';
  MinMapWinGISVersionDecimal = 5.020;
  RequiredNEMODBVersion = 12;
  MinPagesToShowTabs = 6;
  MinTSC64Version = 1.255; // 1.2.5.5: earlier builds (<= 1.2.5.2) silently swallowed script-engine
  // errors; 1.2.5.4's EXCEPINFO fix restored proper error reporting to hosts.

  CompositeDimSize = 150000;
  BinNoResValue = -88776600;
  NoDuplicates = -99;
  PackedOKFn = 'PackedOK.txt';
  PackOwnerFn = 'PackOwner.txt'; // stamp left in the pack scratch folder while a pack is in progress (bug 431)
  SkipConnectionCheckFlagFN = 'SkipConnectionCheck.txt';

  cWasWritten = 54321;
  BackupEffectsFile = 'BackupEffects.nx1';
  LastViewFN = 'LastViewINI.txt';
  MaxMapDivs = 50;
  MinMapGridSize = 0.001;

  SecondsPerDay = 60 * 60 * 24;
  OneSecond = 1 / SecondsPerDay; // fraction of a 24-hour day that a second represents.  Used by LastClickedTime
  OneHour = 1 / 24;
  MaxKPTrackSteps = 50;
  HoursInYear = 8760;
  GoogleURL = 'google.com';
  LEAPWebSiteURL = 'leap.sei.org';
  HTTPSLEAPWebSiteURL = 'https://' + LEAPWebSiteURL;
  // Files LEAP downloads -- updates, components, maps, IBC data, areas,
  // spelling dictionaries, help -- come from SEI's content delivery network,
  // which serves the web server's folders under the same paths, many times
  // faster; never from the web server directly (rule since 2026-10-05). Pages,
  // sign-in and the data server stay on HTTPSLEAPWebSiteURL.
  LEAPDownloadSiteURL = 'https://cdn.' + LEAPWebSiteURL;

  // ---- In-app updater: the publish root contract ----------------------------
  // ONE layout serves first installs and updates, from any host (SEI cloud,
  // LAN share, USB, local folder):
  //   <root>\leap-update.json               manifest: facts only
  //   <root>\LEAP-<ver>-x64-setup.exe       the one installer artifact
  //   <root>\_components\...                component payloads + sidecars
  // Every consumer derives paths RELATIVE to the root. The engine's root
  // resolution order: 'update.url' beside Leap.exe (IT pin, admin-guarded
  // under Program Files) -> the HKCU value UpdateSource (a folder, share or
  // URL; 'off' turns checking off; read fresh at every check; no Settings page
  // binds it yet) -> LEAPPublishRootURL below.
  //
  // LEAPPublishRootURL must keep in step with leap.iss's PublishRoot define
  // and ship\settings.psd1 (Hosts.ComponentsBaseUrl, Publish.Ftp.RootDir); the
  // ship checkup compares all three. /FTP/LEAP is the folder the website's
  // setup64.exe has always been served from (decided 2026-09-28), so the
  // download link and the update root are one place -- the website's link
  // goes to the CDN too. Every LEAP that ships reads it, so it does not move
  // lightly.
  LEAPPublishRootURL = LEAPDownloadSiteURL + '/FTP/LEAP';
  LEAPUpdateManifestFN = 'leap-update.json';
  UpdateRootOverrideFN = 'update.url';       // IT pin beside the exe; file CONTENT = the root (dir or base URL)
  // The USER's update source is a normal LEAP setting (HKCU 'UpdateSource',
  // read/written with the other registry settings, ready for the Settings
  // UI): empty = the SEI default; a directory/UNC/URL = that publish root
  // (training rooms, LAN); UpdateSourceDisabled = no checks at all. The
  // exe-side update.url pin outranks it (IT owns Program Files).
  UpdateSourceDisabled = 'off';
  // The beta channel (2026-10-02). Pre-releases have a feed of their own,
  // beside the release folder, and only installs on the beta channel read it:
  // those set up from a pre-release setup (setup_64.exe), which marks the
  // install (BetaInstallValue = 1, written by setup beside the install: HKLM
  // for everyone, HKCU for one user, and read only there), and whose user has
  // not switched betas off in Settings (UpdateChannelValue, HKCU; the switch
  // alone marks nothing). A beta install is offered the newer of the release and the beta,
  // so it never falls behind a release. A pinned root (update.url,
  // UpdateSource) keeps one feed and no beta, unless the HKCU value
  // UpdateSourceBetaValue names the beta feed (tests, IT). LEAPBetaRootURL
  // must keep in step with leap.iss's BetaPublishRoot and ship\settings.psd1
  // Publish.StagingDir; the ship checkup compares them. The beta folder sits
  // beside the release folder, so it is derived from it and moves with it
  // (to SEI's CDN, 2026-10-05).
  LEAPBetaRootURL = LEAPPublishRootURL + '-test';
  UpdateChannelValue = 'UpdateChannel';       // HKCU: 'beta' or 'stable', the user's switch
  AssistantSkillsValue = 'AssistantSkills';   // HKCU: 0 = the skills for AI assistants are switched off in the user's assistant folders (Settings: Scripts & AI); absent or 1 = kept there (LEAPSkills)
  AutoUpdateDownloadValue = 'AutoUpdateDownload'; // HKCU: 0 = no automatic update checks and downloads (Settings: Folders); absent or 1 = allowed
  NetworkMapTileServerValue = 'NetworkMapTileServer'; // HKCU: the tile server of the Transmission Nodes and Lines maps (LEAPUtil GetNetworkMapTileServer)
  BetaInstallValue = 'BetaInstall';           // 1, written by a pre-release setup beside the install (HKCU or HKLM)
  UpdateSourceBetaValue = 'UpdateSourceBeta'; // HKCU: the beta feed's root, instead of LEAPBetaRootURL
  UpdateChannelBeta = 'beta';
  UpdateChannelStable = 'stable';
  // What a setup IS, by its name: P publishes setup_64.exe and U the same
  // bytes as setup64.exe (ship lib Get-SetupBaseName). The setup tells its
  // channel by it (leap.iss PreReleaseSetupPrefix) -- wherever the setup was
  // published: until the first public release the release folder holds
  // pre-releases too. The ship checkup compares all three.
  PreReleaseSetupPrefix = 'setup_64';
  UpdatesDir = 'Updates';                    // staging subfolder under RoamingSettingsPath
  UpdateLogFN = 'Update.log';                // successor of the retired WebUpdate.log
  UpdateManifestSidecarExt = '.manifest.json';
  // Setup's answer to "what would you actually install", written beside the
  // staged setup when it is staged so the update dialog opens without waiting
  // on it. Swept with the stage, like the sidecar.
  UpdateComponentsCacheExt = '.components.txt';
  // The component payload rail: <root>\_components\ under any publish root or
  // local media folder, with one sha256sum-format sidecar naming every
  // payload's hash. leap.iss keeps its own spelling of the folder; the
  // sidecar's name is THIS line (the installer and the ship scripts read it
  // from here). A .txt name because every web server serves .txt as
  // installed, while IIS answers 404 for an extension it has no MIME type for
  // -- as .sha256 would be -- so the release folder needs no configuration.
  UpdateComponentsDirFN = '_components';
  ComponentsSidecarFN = 'components.sha256.txt';
  // NEMO's scope, on the wizard's NEMO row while NEMO is selected for a
  // per-user install. THIS line is the one origin -- the installer receives it
  // via the generated include (ship\steps\60-manifest.ps1 Read-IncStringConstant).
  // LEAP's update window showed it too until 2026-10-20; LEAP now asks NEMO's
  // question in the setup's own words. No dialog since 2026-08-14 (the rule:
  // inform, don't alarm). It does not promise the prompt in words: the Install
  // button carries the UAC shield, Windows' own mark for exactly this (since
  // 2026-08-18). What is left is the part the shield cannot say -- that NEMO
  // installs machine-wide whoever asked for it. Two words since 2026-10-02:
  // "for everyone on this computer" did not fit the installer's NEMO row
  // (ship.ps1 -Step 70 -FitCheck: 571 of 512 px).
  NemoAdminNoteEN = 'for everyone';
  // Release notes: SEI maintains this page per release, so LEAP links to it
  // rather than carrying notes of its own (2026-08-09 -- one truth).
  LEAPWhatsNewURL = 'https://leap.sei.org/default.asp?action=new';
  // Prefix on the failure reason when the root simply publishes no manifest --
  // an http 404, or a path root with no leap-update.json. That is not a fault
  // the user can act on, and until SEI publishes at LEAPPublishRootURL it is
  // the NORMAL answer for a machine with no update source configured, so the
  // UI says it plainly instead of showing an Indy exception class. Update.log
  // still records the raw reason behind this prefix.
  UpdateNoInfoTag = 'no update information at ';

  // Inno Setup AppId of the LEAP installer. MUST mirror leap.iss byte for byte
  // (leap.iss writes it with a doubled leading brace, Inno escaping). The
  // uninstall key Uninstall\<AppId>_is1 under HKCU (per-user) vs HKLM
  // (per-machine) is how the in-app updater detects the existing install's
  // mode -- and a missing key (dev build from C:\Bin) disarms the updater.
  LEAPInstallerAppId = '{8F3A6C21-5D74-4E92-9B18-2A7C4E0D6F31}';
  LEAPUninstallKey = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\' + LEAPInstallerAppId + '_is1';
  // ---------------------------------------------------------------------------
  LEAPBaseUDS = HTTPSLEAPWebSiteURL + '/default.asp?action=';
  SEIURLHTTP = 'https://www.sei.org';
  MapsZipFn = 'Maps.zip';
  CoreZipFn = 'Core.zip';
  SpellDCTManifestFilename = 'DCTManifest.txt';
  LEAPSupportEmail = 'leap@sei.org';
  LEAPFromEmail = 'leap@sei-us.org';
  APIPrint = 'APIPrint.txt';
  ConnectionsFileName = 'Connections.txt';
  FnNameSeparatorCharacter = '!';
  FunctionsVBS = 'functions.vbs';
  TransparencyPercent = 4; // 18
  // CipherPassPhrase moved to unit LEAPSecrets (build-time injected). See LEAPSecrets.pas.
  MRUNum = 5;
  MaxProc = 200;
  verytinynum = 1E-8;
  supertinynum = 1E-9;
  smallnumber = 1E-5;
  tinynum = 1E-6;
  LargeNum = 1E6; // changed from 1e8 for latest version of osemosys aug 2010
  HugeNum = 1E10;
  MassiveNum = 1E15; // was 1E40 but this blew up CPLEX
  MaxAffordabilityCount = 10;
  ScriptCallFnCode = 105;
  TrueRandomFnID = 135; // TrueRandom(): a new value at every evaluation; never served from the expression value cache. CGH 2026-10-31
  RandomFnIDFirst = 151; // Random ... RandomIntegerLowerUpper (151-156), TrueRandomUpper (157), TrueRandomLowerUpper (158)
  RandomFnIDLast = 158;
  VaryFnID = 407; // Vary(...): a stochastic draw, or its deterministic value in a standard calculation. CGH 2026-10-25
  VaryGroupFnID = 408; // VaryGroup("Name", ...): every Vary inside shares one draw per run
  IndoorDeathsFnID = 409; // IndoorDeaths(): IBC's deaths from indoor air pollution at an Indoor indicator branch, built in (was Call(IndoorDeaths) in Functions.vbs). CGH 2026-10-29
  bidUnserved = -777;
  MaxTimeValuePoints = 400; // max number of year/value pairs
  SameValueEpsilon = 1 / 10000;
  MaxTagGroups = 50;
  MaxLEAPBookmarks = 9;

  UnlimStr = 'UNL';

  GBM = 1073741824;

  // energy balance columns
  wcFuel = 1;
  wcYear = 2;
  wcRegion = 3;
  wcScenario = 4; // balances only, like wcYear: one column for each scenario shown in results, no Total column. CGH 2026-09-20
  wcFuelCat = 30;
  wcRegionCat = 20;

  // API Error codes
  APIErrorNone = 0;
  APIErrorBadVarRef = 1;
  APIErrorScenarioNotLinked = 2;
  APIErrorTimeNotLinked = 3;
  APIErrorNotActiveLink = 4;

  APIErrorInvalidQuery1 = 100;
  APIErrorInvalidQuery2 = 101;
  APIErrorInvalidQuery3 = 102;

  NumRegionGroupings = 4;
  NumFuelGroupings = 4;
  MaxStandardUnitID = 315;

  NoViewID = 20;
  AnalysisViewID = 0;
  ResultsViewID = 1;
  EBalViewID = 2;
  SankeyViewID = 3;
  SummaryViewID = 4;
  AffordabilityViewID = 5;
  MACCViewID = 6;
  DecompositionViewID = 7;
  OverviewsViewID = 8;
  TEDViewID = 9;
  NotesViewID = 10;

  AllSummaryViews = [SummaryViewID, MACCViewID, DecompositionViewID, AffordabilityViewID];
  AllBalanceViews = [EBalViewID, SankeyViewID];
  FontSizingViews = [AnalysisViewID, ResultsViewID, NotesViewID, TEDViewID] + AllSummaryViews + AllBalanceViews;
  RegTestViews = [AnalysisViewID, ResultsViewID, EBalViewID, SankeyViewID, SummaryViewID, MACCViewID, DecompositionViewID];
  AllViewsWithTree = [AnalysisViewID, ResultsViewID, NotesViewID];
  AllViews = [AnalysisViewID, ResultsViewID, OverviewsViewID, TEDViewID, NotesViewID] + AllSummaryViews + AllBalanceViews;

  DelBranchID = '-9999';
  IDNotFound = -999;
  clbluepurp = $00FF0080;
  clorange = $004080FF;
  clpink = $008080FF;
  clLtGreen = $0080FF80;
  clLtAqua = $00FFFFE1;
  clLightGray = TColor($E0E0E0);
  xlThemeColorAccent1 = 5;
  xlThemeColorAccent2 = 6;
  xlThemeColorAccent3 = 7;
  xlThemeColorAccent4 = 8;
  xlThemeColorAccent5 = 9;
  xlThemeColorAccent6 = 10;
  xlThemeColorDark1 = 1;
  xlThemeColorDark2 = 3;
  xlThemeColorFollowedHyperlink = 12;

  bbNone = 0;
  bbLight = 2;
  bbGray = 1;
  bbDark = 3;
  bbBlack = 4;
  bbWhite = 5;
  bbColors: array [0 .. 5] of TColor = (clWhite, clMedGray, clSilver, clGray, ClBlack, clWhite);
  ValidIPCCARs = [0, 1, 2, 3, 4, 51, 52, 6];

  MyMaxDefaultColors = 19;
  MyColorPalette: array [0 .. MyMaxDefaultColors] of TColor = (clRed, clGreen, clNavy, clYellow, clBlue, clGray, clFuchsia, clTeal, clMaroon, clLime, clOlive, clpink, clPurple, clSilver, clAqua, clbluepurp, clorange, clLtGreen, clLtAqua, clLtGray);

  LEAPName = 'LEAP';
  // True in LEAPCalc.exe, the calculation program, and false in LEAP itself. Where the calculation program
  // must behave differently (it never starts Excel, never asks a question, keeps its own log) the code
  // tests this in the ordinary way, so both behaviors can be read side by side.
  IsCalcWorker = {$IFDEF LEAPHEADLESS}True{$ELSE}False{$ENDIF};
  // Some Common String Constants
  LogFileName = 'LEAP.log';
  WebLogFileName = 'LEAPWebserver.log';
  WebServerDefaultDoc = 'index.htm';
  // WebserverPassword moved to unit LEAPSecrets (build-time injected). See LEAPSecrets.pas.
  LEAPCloudDataServerURL = HTTPSLEAPWebSiteURL + '/dataserver/dataserver.dll';
  LCDSShortURL = HTTPSLEAPWebSiteURL + '/data';
  BVString = 'branchid;variableid';
  BSRString = 'branchid;scenarioid;regionid';
  BSRVString = 'branchid;scenarioid;regionid;variableid';
  BSRVYTTVVString = 'branchID;scenarioID;regionID;variableID;dimType1;dimType2;dimVal1;dimVal2;yearID';
  FuelIDString = 'fuelid';
  UnitIDString = 'unitid';
  NameString = 'Name';
  YearIDString = 'yearid';
  TechIDString = 'techid';
  EffectIDString = 'effectid';
  BranchIDString = 'branchid';
  ScaleIDString = 'scaleid';
  ParentBranchIDString = 'parentbranchid';
  BranchImageString = 'branchimage';
  BranchOrderString = 'branchorder';
  ScenarioIDString = 'scenarioid';
  RegionIDString = 'regionid';
  VariableIDString = 'variableid';
  BranchTypeString = 'branchtype';
  ExpressionString = 'Expression';
  lcExpressionString = 'expression';
  BranchLevelString = 'branchlevel';
  NumUnitIDString = 'numunitid';
  NumScaleIDString = 'NumScaleID';
  lcNumScaleIDString = 'numscaleid';

  LEAPBranchCopy = 'LEAP Branch Copied';
  ErrorBranchStr = '!ERROR!';
  ErrValStr = '!ERR!';
  XLCacheName = 'LEAPCache.txt';
  XLCacheFormat = 3; // 2 = cell text stored as typed; 3 = one JSON object per line, with workbook size and saved time (see SaveExcelCache) (2026-10-18)

  MinCombowidth = 40;
  nDropDownWidth = 27; // used in SetOptimalComboWidth
  comma = ',';
  NumUserVarIDs = 400;
  decimalpoint = '.';
  semicolon = ';';
  colon = ':';
  pipe = '|';
  NoMappingID = -1;
  AddMappingID = -2;
  DesignPPI = 96;
  SystemFontName = 'Segoe UI';
  SystemFontSize = 9;
  DemandTech = 1;
  SupplyTech = 2;
  MinIEVersion = 10;
  cr = #10;
  lf = #13;
  CrLf = #10#13;
  LfCR = #13#10;
  BranchOffset = 12;
  Backdir = '_Backup';
  PPTWMFFile = 'PPT.WMF';
  ScriptsDir = '_Scripts';
  ZipsDir = '_Zips';

  HTMLDir = '_HTML';
  LocaleDir = 'Locale';
  FreedoniaDir = 'Freedonia';
  OldTempDir = '_Temp';
  OldWorkDir = '_Work';
  WorkDir = '_LEAPWork';
  TempDir = '_LEAPTemp';
  RoamingSettingsDir = 'Stockholm Environment Institute\LEAP';

  PicturesDir = '_Pictures';
  MapsDir = '_Maps';
  SpellingDir = '_Spelling';
  DictionaryZip = '_dictionaryNX.zip';
  DefaultZip = '_defaultNX.zip';
  DictionaryDir = '_DictionaryNX';
  SettingsDir = '_Settings';
  WebCacheDir = '_WebCache';
  DefaultDir = '_DefaultNX';
  PlugInsDir = '_Plugins';
  TempPluginDir = '_TempPlugin';
  WebServerDir = 'WebServer';
  OldLEAPSettingsDir = '_LEAP Settings';
  LEAPAreasPathRegEntry = 'LEAPAreasPathNX';
  TransportExerciseStr = 'Transport Exercise';
  OptimizationExerciseStr = 'Optimization Exercise';
  AsianaStr = 'Asiana';

  ScreenCapFileName = 'screen.jpg';
  CarbonDioxide = 44.01;
  Carbon = 12.0107;
  GlobalFileAccess = 'paradox_data';
  VerFile = 'version.txt';
  MasterFile = 'masterstructure.nx1';
  OldMasterFile = 'masterstructure.db';
  allenergytech = 5;
  TandDTech = 3;
  controltech = 4;
  energytechID = -2;
  PollutioncontroltechID = 9;
  separator = '\';
  KeyAssumptionString = 'Key Assumption';
  TRNString = 'Transformation';
  DMDString = 'Demand';
  StockChangeString = 'Stock Changes';
  StatDiffString = 'Statistical Differences';
  ResourcesString = 'Resources';
  EmissionConstraintString = 'Effects';

  DotLEAPExt = '.leap';
  DotZIPExt = '.zip';
  DotTXTExt = '.txt';
  PlugInExt = 'LEAPplugin';
  DotPlugInExt = '.' + PlugInExt;
  LEAPEXEName = 'LEAP.EXE';

  maxcols = 200;
  MaxExpressionComplexity = 200;
  MaxExpressionLength = 30000;
  numstandardeffects = 12;
  NotCloseOKFileName = 'notclosedok.tmp'; // the single marker of builds before 2026-10-16; now one per copy, see NotCloseOKFile in LEAPUtil
  NotCloseOKFileMask = 'notclosedok*.tmp'; // matches the per-copy markers and the old single one
  JuliaPackagesFN = 'JuliaPackages.txt';

  DialogsKey = '\Dialogs';
  WarningColor = $008080FF;
  GJperKWhr = 0.0036;
  NullMemResValue = -12345678; // 2008.088 cgh

  OptimizationDebugFn = 'OPDebug.txt';
  // Automation constants
  VerboseSilent = 0; // nothing
  VerboseErrors = 1; // only show errors
  VerboseQuestions = 2; // only show errors and questions
  VerboseWarnings = 3; // only show errors, questions and warnings
  VerboseMessages = 4; // show everything
  VerboseStopOnErrors = 5; // like VerboseMessages, but raises errors back to the calling script engine instead of only showing a dialog

  // Settings: Optimization -> "Show optimization" (CalcVisCombo), stored per
  // area as OSeMOSYSDisplayModeID and held in Gl.OptimizationWindow.
  //
  // These now select how the NEMO MONITOR behaves; the solver's own console is
  // always hidden, because the monitor panes replace it and show the same
  // output for every concurrent solve rather than just the one.
  //
  // Values 0 / 2 / 3 keep their original meaning so existing areas need no
  // migration. 1 ("Minimized") is retired -- it described a console that no
  // longer appears -- and is read as omInWindow.
  omHidden = 0; // no monitor window at all
  omLegacyMinimized = 1; // RETIRED, treated as omInWindow on load
  omInWindow = 2; // monitor shown, closes when the calculation ends
  omInWindowRetained = 3; // monitor shown, left open after the calculation

  // Settings: Calculation -> Integrated Debugging. What a calculation does when
  // a scenario raises an error.
  //
  // idStopOnError is what LEAP has always done and stays the default: stop, show
  // the error, take the user to it. idContinueOnError calculates the remaining
  // scenarios anyway, records each failure as a diagnostic, and reports once at
  // the end -- for finding ALL the problems in a model in one pass rather than
  // one recalculation per error.
  //
  // Current Accounts is exempt in both modes: every scenario reads from it, so a
  // failure there is fatal whatever this says.
  // ELEAPError.ErrorCode for "the solver was stopped for running too long".
  // Lets the IDE recognise a timeout in a failure it did not raise -- in
  // parallel the raise happens in a worker and only the structured record
  // crosses back -- without matching on message text, which translation breaks.
  errSolverTimeout = 9101;

  idStopOnError = 0;
  idContinueOnError = 1;

  kUseDefaultScaleID = -99; // when used as a parameter to VarRef, this means to use the scale from the referred varref
  PercentScaleID = -2; // GetDataUnit describes a percent variable as this scale with a blank unit. CGH 2026-08-21
  kUseDefaultUnitID = -99; // when used as a parameter to VarRef, this means to use the unit from the referred varref

  // Variable Classes
  VarDemand = 0;
  VarProcess = 1;
  VarModule = 2;
  VarOutput = 3;
  VarEnvironment = 4;
  VarResource = 5;
  VarStatDiff = 6;
  VarStockChange = 7;
  VarFeedstock = 8;
  VarAux = 9;
  VarNone = -1;

  // DMDMethods
  dmActivity = 0;
  dmStock = 1;
  dmTransport = 2;
  dmTotal = 3;
  dmActivitySliced = 4;
  dmTotalSliced = 5;
  dmActivityPowerSliced = 6;
  dmTotalPowerSliced = 7;

  // Groups of DMDMethods: technologies of different groups may not be neighbors (see DemandMethodGroup)
  dmgActivity = 0; // the activity and total energy methods, sliced or not
  dmgStock = 1;
  dmgTransport = 2;

  // Demand Branch Types
  dbtCat = 0;
  dbtCatIntensity = 1;
  dbtTechIntensity = 2;
  dbtTechTotal = 3;
  dbtTransport = 4;
  dbtStock = 5;

  // DiffFromScemario
  NoScenarioDiff = -2; // test!
  PrevYearDiff = -1;
  RegDiffOffset = 10000;

  // PerUnitType Constants
  perConsumed = 0;
  perProduced = 1;
  perLost = 2;
  perTrav = 3;
  perCapacity = 4;
  perTotal = 5;

  // string constants for perunittypes
  HiddenWedgeName = '==Hidden';
  BtmOfWedgeName = '==BtmOfWedge';
  HiddenTotalName = '==Total';

  ExprCommentChar = '?';

  // CO.NumericFormat values
  RegularValues = 0;
  CumulativeValues = 1;
  Growthrates = 2;
  IndexedValues = 3;
  PercentValues = 4;

  // Cost formats
  cfReal = 0;
  cfDiscounted = 1;

  // Unit Class IDs
  uccPercent = -1;
  ucMass = 1;
  ucEnergy = 2;
  ucVolume = 3;
  ucLength = 4;
  ucArea = 5;
  ucPower = 11;
  uccShare = 24;
  uccSaturation = 20;
  uccNoData = 21;
  ucFuelShare = 22;
  ucCurrency = 12;
  ucLosses = 16;
  ucOther = 17;
  ucTransport = 14;
  ucUnitless = 19;
  ucEfficiency = 23;
  ucEnvironmental = 18;
  ucFuelEconomy = 25;
  ucMassVolEnergy = -2;
  ucAny = -3;

  VersionDateFormat = 'yyyy_mm_dd_hh_nn';

  // miscelaneous constants
  AreaIniMainSection = 'General';

  minYear = 1800; // boundaries of permissible years (e.g., in Interp)
  maxYear = 2500;
  TightMinYear = 1900; // boundaries of permissible years (e.g., in Interp)
  TightMaxYear = 2200;

  MaxAreaNameLength = 50;
  MaxBranchNameLength = 100;
  MinBranchNameLength = 1;
  NumResourceDispatchGroups = 5;

  // special load shapes (hard wired)
  LSSystem = 0;
  LSFlat = 1;

  // Old rules (no longer used except when updating data sets
  ProcessSharesDispatchRule = 0;
  BYOutputsDispatchRule = 1;
  PropToCapacityDispatchRule = 2;
  ExplicitMeritOrderDispatchRule = 3;
  RunToFullCapacityDispatchRule = 4;
  RunningCostDispatchRule = 5;
  AlwaysMeritOrderDispatchRule = 6;

  // New Dispatch Rules
  NDRPercentShare = 0;
  NDRPropCapacity = 1;
  NDRFullCapacity = 2;
  NDRMeritOrder = 3;
  NDRRunningCost = 4;

  // New Dispatch Rule Names
  NDRPercentShareStr = 'PercentShare';
  NDRPropCapacityStr = 'ProportionalToCapacity';
  NDRFullCapacityStr = 'FullCapacity';
  NDRMeritOrderStr = 'MeritOrderDispatch';
  NDRRunningCostStr = 'RunningCost';

  ICAValueNone = -1;
  ICAValueBaseYear = 0;
  ICAValueLHYear = 1;

  AvoidedVsStr = 'Avoided vs.';

  // Mapping Fields
  MaxMapValueFields = 15;
  LEAPMapRegionField = 'LEAP_REG';
  LEAPMapKeyField = 'LEAP_KEY';
  LEAPMapVisField = 'LEAP_VIS';
  LEAPMapResultField = 'LEAP_V';

  NDRNames: array [0 .. 4] of string = ('by process shares', 'in proportion to available capacity', 'run to full capacity', 'in ascending merit order', 'in ascending order of running cost');
  BlockedExtensions: array [0 .. 116] of string = ('.ade', '.adp', '.app', '.asp', '.aspx', '.asx', '.bas', '.bat', '.cer', '.chm', '.cmd', '.cnt', '.com', '.cpl', '.crt', '.csh', '.der', '.diagcab', '.exe', '.fxp', '.gadget', '.grp', '.hlp', '.hpj', '.hta', '.htc', '.inf', '.ins', '.isp',
    '.its', '.jar', '.jnlp', '.js', '.jse', '.ksh', '.lnk', '.mad', '.maf', '.mag', '.mam', '.maq', '.mar', '.mas', '.mat', '.mau', '.mav', '.maw', '.mcf', '.mda', '.mdb', '.mde', '.mdt', '.mdw', '.mdz', '.msc', '.msh', '.msh1', '.msh2', '.mshxml', '.msh1xml', '.msh2xml', '.msi', '.msp',
    '.mst', '.msu', '.ops', '.osd', '.pcd', '.pif', '.pl', '.plg', '.prf', '.prg', '.printerexport', '.ps1', '.ps1xml', '.ps2', '.ps2xml', '.psc1', '.psc2', '.psd1', '.psdm1', '.pst', '.py', '.pyc', '.pyo', '.pyw', '.pyz', '.pyzw', '.reg', '.scf', '.scr', '.sct', '.shb', '.shs', '.theme',
    '.tmp', '.url', '.vb', '.vbe', '.vbp', '.vbs', '.vhd', '.vhdx', '.vsmacros', '.vsw', '.webpnp', '.website', '.ws', '.wsc', '.wsf', '.wsh', '.xbap', '.xll', '.xnk', '.zip', '.rar');
  // dotLEAPPassword moved to unit LEAPSecrets (build-time injected). See LEAPSecrets.pas.

  MultiLineSplitChar = '~';
  branchSeparator = '\';
  variableSeparator = ':';
  ValidDigits = ['0' .. '9'];
  ValidAlphabetChars = ['A' .. 'Z', 'a' .. 'z'];
  validOperators = ['*', '+', '-', '/', '^'];

  ValidSeparators = [',', ';', '.'];
  ValidThousandSeparators = [',', '.', ' ', Chr(160)];
  ValidDecimalSeparators = [',', '.'];

  SingleQuote = Char(39);
  DoubleQuote = '"';
{$I ExpQuoteDef.inc}
  InvalidNameStartChars = ['0' .. '9', '_', '.', '$', '#', '?', '[', ']', '{', '}', ' ', MultiLineSplitChar, SingleQuote]; // cannot start with these chars
  InvalidNameChars = ['[', ']', '(', ')', ',', '+', '-', '*', '/', '^', '%', ';', '<', '>', '=', '"', ExpQuote, branchSeparator, MultiLineSplitChar, variableSeparator, #13, #10]; // need #13, #10 so that embedded line breaks are ignored
  UnitlessFuncs = [37, 41, 45, 116, 117, 120, 121, 118, 119, 114, 115, 106, 107, 109]; // also 291, 292, 293
  FromCADefaultExpression = -99;
  FromScDefaultExpression = -98;

  AllScenariosID = 0;
  CheckedScenariosID = -1;
  DefaultDataID = 0; // not a scenario just used to refer to the default expressions of variables
  CurrentAccountsID = 1; // Current Accounts "Scenario" ID
  AllRegionsID = 0;
  CheckedRegionsID = -5;
  AllBranchesID = -99;
  // FirstRegionID = 1;
  NoScenarioID = 0;

  // Marks held in Scenarios.ScenarioStatus (dictionary 538). Each is a power of two, so that one
  // scenario can carry several: test with (Status and scstatAIAdded) <> 0, never with =.
  // The next free values are 8, 16, 32... CGH 2026-09-29
  scstatStandard = 0; // no marks
  scstatAIAdded = 1; // AI assistants may edit the scenario: set when one adds it, or by the user in Manage Scenarios
  scstatStochastic = 2; // temporary scenario that holds sampled values (not used yet)
  scstatAICreated = 4; // an AI assistant added the scenario: one may delete it at "their own scenarios". Set once, never by the user
  scstatAllMarks = $7FFF; // every mark at once, to clear them all

  // What AI assistants may do (gl.MCPAccess; Settings: Scripts). Every level may read and calculate.
  mcpReadOnly = 0; // the default
  mcpOwnScenarios = 1; // add scenarios, and edit the scenarios marked scstatAIAdded
  mcpAnything = 2; // add and edit anything

  cvLoadExpression = '#LD#'; // flag to CalcVar that it needs to load the expression

  // BasicVarsVariableID = 0;
  AllVarsVariableID = -2;
  UserVarsVariableID = -10;
  // TradeVarsVariableID = -4;
  // StockTurnoverVariableID = -5;
  // CostVarsVariableID = -6;
  // DispVarsVariableID = -7;
  // CapVarsVariableID = -8;
  // TransportVarsVariableID = -9;

  // EnvVarsVariableID = -11;
  // StorageVarsVariableID = -12;

  // VariableID's (from Dictionary)
  DMDActivityLevelID = 2027;
  DMDEfficiencyID = 2039;
  DMDEnergyIntensityID = 2040;
  DMDEnergyIntensityTimeSlicedID = 2041;
  DMDTotalEnergyID = 2042;
  DMDTotalEnergyTimeSlicedID = 2043;
  DMDPowerIntensityTimeSlicedID = 2044;
  DMDTotalPowerTimeSlicedID = 2045;
  DMDCostID = 776;
  DMDFuelShareID = 308;
  DMDVehicleFuelShareID = 2165;
  DMDUsefulEnergyIntensityID = 318;
  DMDUsageFactorID = 2184;
  DMDStockID = 940;
  DMDMinDeviceAdditionsID = 488;
  DMDMaxDeviceAdditionsID = 489;
  DMDMinDevicesID = 501;
  DMDMaxDevicesID = 503;
  DMDExogDevicesID = 505; // Exogenous demand devices for optimization
  DMDStockCalcID = 2158;
  DMDLifetimeID = 941;
  DMDSalesID = 958;
  DMDRetirementsID = 959;
  DMDMarginalIntensityID = 960;
  DMDFuelPriceBaseID = 2440;
  DMDFuelPriceScaleBaseID = 2470;
  DMDFuelPriceUnitBaseID = 2500;
  DMDFuelPriceDenomUnitBaseID = 2530;
  DMDAvgMileageID = 1184;
  DMDMargMileageID = 1185;
  DMDMargFuelEconomyID = 1061;
  DMDAvgFuelEconomyID = 1062;
  DMDSalesShareID = 1424;
  DMDStockShareID = 1428;
  DMDCoProductEfficiencyID = 1533;
  DMDTotalActivityID = 1604;
  DMDCostForExID = 1710;
  DMDTotalFinalEnergyID = 1669;
  DMDFuelEconomyCorrectionID = 1661;
  DMDAvgOnRoadFuelEconomyID = 1662;
  DMDMileageCorrectionID = 1667;
  DMDFinalMileageID = 1668;
  DMDLoadShapeID = 2223;
  DMDOptimizeDevicesID = 2557;
  DMDMaxShareID = 2558;
  DMDMinShareID = 2559;
  DMDMaxChangeSharedID = 2560;
  DMDCapitalCostID = 2561; // $/device
  DMDCapitalCostScale = 2562;
  DMDCapitalCostUnitID = 2563;
  DMDFixedOMCostID = 2564; // $/device/yr
  DMDFixedOMCostScale = 2565;
  DMDFixedOMCostUnitID = 2566;
  DMDVarOMCostID = 2567; // $/energy
  DMDVarOMCostScale = 2568;
  DMDVarOMCostUnitID = 2569;
  DMDVarOMCostDenomUnitID = 2570;
  DMDDevicesPerActivityID = 2571; // (number)  no units or scale
  DMDInterestRateID = 2573;
  DMDCapForExID = 2574;
  DMDFixOMForExID = 2575;
  DMDVarOMForEXID = 2576;
  DMDUnitCapacityID = 2577; // output capacity in terms of kW or similar per device (hh) - if specified, leap calculates devices/ac
  DMDUnitCapacityScale = 2578;
  DMDUnitCapacityUnitID = 2579;
  DMDUnitCapacityOfTypeID = 2580; // mark as either input or output
  DMDExogDevicesScaleID = 2635;
  DMDMinDevicesScaleID = 2636;
  DMDMaxDevicesScaleID = 2637;
  DMDMinDeviceAdditionsScaleID = 2638;
  DMDMaxDeviceAdditionsScaleID = 2639;

  NetworkFlowsID = 2581; // global var indicating if network flows on
  BranchAffordabilityID = 2582; // indicates if branch has price data for affordability

  TransmissionLineReactanceID = 2583; // Line reactance in Ohms (assuming a 1 MVA power base)
  TransmissionLossesPerDistanceID = 2584; // Transmission line losses per unit distance (eg %/km)
  TransmissionCapitalCostPerCapacityID = 2585; // Transmission line capital costs per unit cap
  TransmissionFixedOMCostPerCapacityID = 2586; // Transmission line fixed O&M costs per unit cap
  TransmissionSimTypeID = 2587; // Simulation Type (0 None, 2 DCOPF, 3 Pipeline Flow, )
  TransmissionConnectionPointID = 2588; // static indicates if module is a Transmission network connection point
  TransmissionCapScale = 2589; // Scale for Tran Capacity
  TransmissionNetworkCostsMethID = 2590; // 0=total, 1=per unit distance, 2 per MW
  TransmissionNetworkLossesMethID = 2591; // 0=efficiencies , 1=losses, 2=losses/unit distance
  TransmissionMaxAvailabilityID = 2630;

  ReqDistributionNodeID = 2592; // Node ID of ReqDistribution Branch
  TransmissionLineLineID = 2593; // Line ID of TransmissionLine Branch
  ProcessDistributionNodeID = 2594; // Node ID of ProcessDistribution Branch

  NodalDistributonShareID = 2595; // shares by node for either overall requirements or for each process
  TransmissionLineConstrucYearID = 2596; // Construction year of line (set to zero to endogenously determine whether to build line)
  TransmissionLineLifetimeID = 2597; // Transmission line operational lifetime: used to retire both exogenously and endogenously
  TransmissionLineInterestRateID = 2598; // Real interest rate used to amortize capital costs of transmission Lines built endogenously
  TransmissionLossesID = 2599; // Transmission line losses (%)
  TransmissionEfficiencyID = 2600; // Transmission line efficiency (%)

  TransmissionCostUnitID = 2601; // static stored at module
  TransmissionPowerUnitID = 2602; // static stored at module
  TransmissionEnergyUnitID = 2603; // static stored at module

  TransmissionCapitalCostID = 2604; // Transmission Line capital cost per MW ($)
  TransmissionFixedOMCostID = 2605; // Transmission line fixed O&&M cost
  TransmissionVariableOMCostID = 2606; // Transmission line variable O&&M cost
  TransmissionCapacityID = 2607; // The maximum power flow supported by the transmission line
  TransmissionVariableOMCostPerCapacityID = 2608; // Transmission line variable O&&M costs per unit capacity
  TransmissionCapCostScale = 2609;
  TransmissionFixedOMCostScale = 2610;
  TransmissionVarOMCostScale = 2611;
  TransmissionVariableOMCostPerDistanceID = 2612; // Transmission line dos95variable O&&M costs per unit distance
  TransmissionDistanceUnitID = 2613;
  TransmissionFixedOMCostPerDistanceID = 2614; // Transmission line fixed O&&M costs per unit distance
  TransmissionCapitalCostPerDistanceID = 2615; // Transmission line capital costs per unit distance
  ProcessNodesDistribDifferID = 2616; // If Nodal distribution for processes different from requirements (saved at module?).

  TransmissionMinCapAddedID = 2642;
  TransmissionMaxCapAddedID = 2643;

  LoadCurvePoint2VariableID = 2108;
  LoadCurvePoint3VariableID = 2109;
  LoadCurvePoint4VariableID = 2110;
  LoadCurvePoint5VariableID = 2111;
  LoadCurvePoint6VariableID = 2112;
  LoadCurvePoint7VariableID = 2113;
  LoadCurvePoint8VariableID = 2114;
  LoadCurvePoint9VariableID = 2115;
  LoadCurvePoint10VariableID = 2116;

  LoadShapeMethodObsoleteID = 2166;
  BaseYearLoadShapeID = 2167; // onl used for upgrades now

  OutputsFuelID = 2126; // 126

  NEMOOutputsFuelID = 2117;
  NEMOFeedstockFuelID = 2118;
  NEMOAuxFuelID = 2119;

  ProcessDataTEDID = 2134; // 134;
  ProcessDataUnitSize = 401;
  OldProcessDataMeritOrder = 534;
  ProcessDataSimpleOutputFuelID = 1535;
  ProcessDataOnlyDisagIfIndigFeedstock = 819;
  ProcessExogCapacityID = 2145;
  ProcessEfficiencyID = 2146;
  ProcessLossesID = 539;
  ProcessHeatRateID = 540;
  ProcessShareID = 2147; // 147
  ProcessHistoricalProductionID = 2148; // 148
  ProcessCapitalCostID = 2153; // 153
  ProcessFixedOMCostID = 2156; // 156
  ProcessVariableOMCostID = 2157; // 2157
  ProcessOptimizedNewCapacityID = 2295; // Only used when doing optimization
  ProcessRPSQualifiedID = 2279;
  ProcessMaxAdditionID = 2280;
  ProcessMinAdditionID = 2281;
  ProcessAdditionSizeID = 2282; // CapacityOfOneTechnologyUnit{y in YEAR, t in TECHNOLOGY, r in REGION}; Unit: GW');
  ProcessCoProductEfficiencyID = 374;
  ProcessEndogCapacityID = 506;
  ProcessAdditionOrderID = 512;
  ProcessAllowUnplannedID = 513;
  ProcessBuildOrderID = 1310;
  ProcessCapacityCreditID = 910; // Capacity Credit
  ProcessCapForExID = 1066;
  ProcessVarOMForExID = 1067;
  ProcessFixOMForExID = 1068;
  ProcessMaxBuildSizeID = 1311;
  ProcessDispatchRuleID = 1671; // not static now
  ProcessFirstSimYearID = 1672;
  ProcessInterestRateID = 394;
  ProcessLifetimeID = 393;
  ProcessMeritOrderID = 1679;
  ProcessMaxAvailabilityID = 2150; // 150
  ProcessMinUtilizationID = 2434;
  ProcessMaximumProductionID = 2544; // max output from a process (optimization)
  ProcessMaxProductionScale = 2551;
  ProcessMaxProductionUnitID = 2552;
  ProcessMinimumProductionID = 2550; // min output from a process (optimization)
  ProcessMinProductionScale = 2553;
  ProcessMinProductionUnitID = 2554;
  ProcessMinimumProductionShareID = 2617;
  ProcessMaximumProductionShareID = 2641;

  ProcessMaxCapacityID = 2239;
  ProcessMinCapacityID = 2240;
  ProcessSalvageValueID = 2250;
  ProcessStrandedCostID = 2302;
  ProcessMinChargeID = 2411; // Minimum charge allowed for the storage process (% of full charge).
  ProcessStartingChargeID = 2412; // The charge at the beginning of the model period (% of full charge).
  ProcessFullLoadHoursID = 2420; // hours that plant can run at the rated capacity (hours)
  ProcessIsDispatchableID = 2413; // Whether a process is dispatchable - if not calculates curtailment
  ProcessAnnualStorageCarryoverID = 2423;
  ProcessSeasonalStorageCarryOverID = 2424;
  ProcessHourlyStorageCarryoverID = 2425;

  SelfDischargeRateID = 2419; // not currently implemented in NEMO (% of full charge/month)

  LPSolverMethodID = 2296; // 0 = GLPK, 1 = CPLEX, 2 = Gurobi
  ShowCalcProgressID = 2297;
  ConsistentChartColorsID = 2298;
  ColorPaletteID = 2299;

  LShpRenewableTargetID = 2278;

  OutputShareID = 418;
  // output efficiency
  OutputImportsID = 420;
  OutputExportsID = 421;
  FuelCostID = 474;

  MDataEndogOutputShares = 377;
  MDataLImportData = 383;
  MDataLExportData = 384;
  MDataLCoProductData = 385;
  MDataCoProductFuelID = 386;

  MDataCapacityScale = 389;
  MDataCapacityUnit = 379;
  MDataLOutputCapacity = 484;

  MDataCapCostScale = 395;
  MDataCapCostUnit = 396;

  MDataFixOMCostScale = 397;
  MDataFixOMCostUnit = 398;

  MDataVarOMCostScale = 399;
  MDataVarOMCostUnit = 400;
  MDataVarOMCostDenomUnit = 475;

  ProcessHistoricalProductionScale = 440;
  ProcessHistoricalProductionUnitID = 441;

  MDataFuelCostScale = 476;
  MDataFuelCostUnit = 477;
  MDataFuelCostDenomUnit = 478;

  MDataImportsScale = 479;
  MDataImportsUnit = 480;

  MDataExportsScale = 481;
  MDataExportsUnit = 482;

  MDataLLoadCurveData = 485;
  MDataLUnplannedData = 502;
  MDataUnplannedBuildCriteria = 504; // this should be renamed as planning res margin

  MDataLoadCurvePt2Hrs = 507;
  MDataLoadCurvePt3Hrs = 508;
  MDataLoadCurvePt4Hrs = 509;
  MDataLoadCurvePt5Hrs = 510;
  MDataLoadCurvePt6Hrs = 511;
  MDataLoadCurvePt7Hrs = 514;
  MDataLoadCurvePt8Hrs = 515;
  MDataLoadCurvePt9Hrs = 516;
  MDataEfficiencyMethod = 579;

  MDataHeatRateNumScale = 580;
  MDataHeatRateNumUnit = 581;
  MDataHeatRateDenomUnit = 582;

  // old disp rule
  MDataDispatchRule = 606;
  MDataLBYOutputData = 639;
  MDataLPeakLoadData = 640;
  MDataLVarOMCostPerOutput = 874;

  MDataModCostScale = 877;
  MDataModCostUnitID = 876;

  MDataAvgData = 967;
  MDataLSimple = 1536;

  dActivityDataActivityUnit = 2023; // 23;
  dActivityDataLEndUseIntensity = 296;
  dActivityDataLUsefulMethod = 307;
  dActivityDataCanBeOpt = 309;
  dActivityDataNumScale = 349;
  dActivityDataDenomScale = 350;
  dActivityDataMacroScaleUnits = 611;
  dActivityDataCostScaleID = 774;
  dActivityDataCostUnitsID = 775;
  dActivityDataRetireScaleID = 935;
  dActivityDataSalesScaleID = 936;
  dActivityDataStockScaleID = 937;
  dActivityDataStockUnitID = 938;
  dActivityDataCostMethod = 942;
  dActivityDataCSEScenarioID = 988;
  dActivityDataCSEEnergyUnitID = 989;
  dActivityDataLFinalBaseYear = 994;
  dActivityDataDMDMethod = 1301;
  dActivityDataBYStocks = 1308;

  dDeviceDataTEDID = 2030; // 30
  dDeviceDataFuelID = 2031; // 31;
  dDeviceDataEnergyUnit = 2032; // 32
  dDeviceDataPowerUnit = 2033;
  dDeviceDataNumScale = 351;
  dDeviceDataDenomScale = 352;

  ResourceDataFuelID = 561;
  ResourceDataLLandTypeData = 562;
  ResourceDataLandTypeID = 564;

  ResourceDataImportScaleID = 2178;
  ResourceDataImportUnitID = 2179;
  ResourceDataExportScaleID = 2180;
  ResourceDataExportUnitID = 2181;

  // These are the variables under the Land Areas/Land Types branches
  LandUseModelingID = 486; // STATIC is any land use modeling enabled (default false)

  LandAreaScaleID = 570; // static
  LandAreaUnitID = 571; // static

  RegionLandAreaID = 576; // EXP Base Year land area for whole region
  LandTypeLandAreaID = 575; // EXP Base Year land area for each land type in each region

  LandAreaShareID = 577; // EXP percent of region's area in each land type (if using bylandtype method)
  LandAreaByRegionMethodID = 569; // EXP Area at Region - Method of entering land area data (CA only default = true) entered at

  // These are the variables for the Resources/Primary/[Fuel Name]/[Land Type] branches
  RscAccessFractionID = 586; // EXP Accessibility fraction for a given landtype/fuel (entered below diag fuel branches
  RscLTAccesibleStockID = 602; // EXP base year standing accesible wood stock (forest method)
  RscLTInAccesibleStockID = 603; // EXP base year standing inaccesible wood stock (forest method)

  RscLTBaseYearWoodlotStockID = 614; // EXP base year woodlot stock (also has a profile)

  RscLTStockUnitID = 588; // STATIC typically tonnes (/ha)
  RscLTStockScaleID = 589; // STATIC thou mill
  RscLTAreaID = 609; // Area denominator unit for stcoks/yields
  RscLTAnnualIncrementID = 590; // EXP annual increment of wood stocks (typically (tonnes/ha or m3/ha) FOREST or WOODLOT method
  RscLTPercentHarvestedID = 597; // EXP Fraction Harvested (for woodlot method )exp
  RscLTMaxStockID = 598; // EXP Max value of  stock (t/ha)
  RscLTMinStockID = 599; // EXP Min value of  stock (t/ha)
  RscLTYieldID = 600; // Yield [GJ/ha for non-wood renewables inc biomass and solar/wind]

  RscLTManagementPracticeID = 601; // EXP Boolean variable indicating if woodlot or "other forestry" method (Only in CA - default "No" set for each land type but only when of type wood)
  UnitYieldScaleID = 612;
  UnitYieldUnitID = 613;

  // These are the variables under the Land Areas/Land Conversion branches
  LCConvertedAreaID = 591; // EXP area converted
  LCClearStocksID = 594; // EXP % of stock cleared on conversion
  LCConvFromID = 595; // STATIC Conv From Land Type ID
  LCConvToID = 596; // STATIC  Conv To Land Type ID

  // LoadFactorVariableID = 605; //obsolete
  ResourceDataCostDenomUnitID = 608;
  RscStockID = 800;
  RscImportCostID = 802;
  RscExportCostID = 803;
  RscIndigCostID = 804;
  RscInAreaImportFractionID = 2164;
  RscInAreaExportFractionID = 2163;
  RSCTradingAllowedID = 2644; // Yes/No: allow NEMO-optimized inter-region trade of this fuel (#21). Full-ESO only.
  RscExternalExportsID = 1665;
  RscExternalImportsID = 1666;
  RscUnmetCostID = 2183;

  RSCMaxProductionID = 801;
  RSCMaxProductionScale = 2555;
  RSCMaxProductionUnitID = 2556;

  RSCMinProductionID = 2618;
  RSCMinProductionScale = 2619;
  RSCMinProductionUnitID = 2620;

  IsAffordabilityID = 2621; // static
  AffordabilityIncomeID = 2622; // Annual Income: Annual Household income or sectoral revenue - used only in affordability analyses for comparison against fuel costs.
  IncomeScaleID = 2623;
  IncomeUnitID = 2624;
  ShowAffordabilityID = 2625; // Is affordability analysis included (global var at areabranchid)
  CustomerCostsID = 2626; // can just poin this to standard demand costs instead
  CustomerCostsScaleID = 2627;
  CustomerCostsUnitID = 2628;
  TreeColorGroupID = 2629;

  SystemWideUsefulID = 2631;
  ShowUsefulBalanceSankeyID = 2632;
  SumChildrenID = 2633;
  MaxEfficiencyID = 2634;

  OutputHasRegionalImportsID = 2429;
  RegionalImportFractionID = 2430;
  IncludeDemandID = 2431;
  IncludeLoadShapesID = 641;
  RamprateID = 2432; // not used yet
  LShpPeakLoadRatioID = 2433;

  EnergySystemOptimizationID = 2020;
  RegionalTradeAllowedID = 2645; // #21: root-Area Yes/No scenario variable. Supersedes the old area-wide
  // gl.AssumeRegionalTrade / AssumeNoRegionalTradeID global. Simple Yes/No,
  // no year variation - modelled on EnergySystemOptimizationID.

  AreaUsesCallFunctionID = 2646;
  AreaUsesCrossScenarioFunctionID = 2647;

  // Whether THIS area calculates in parallel. Static Yes/No at the root Area
  // branch, so it travels with the area rather than the machine: parallel is a
  // win on a big multi-region area and a loss on a small one, where the staging
  // and IPC cost is never repaid. It replaces the per-user registry setting,
  // which forced one answer on every area the user opened.
  // Default NO -- a missing row (or a dictionary that predates this variable)
  // reads as false through StaticGetExpressionB's DefaultCAExpression fallback,
  // so the safe answer is the one you get for free. CGH 2026-08-10
  ParallelCalcsEnabledID = 2648;
  ParallelProcsSettingID = 2649;
  CustomYearsID = 2650;
  CustomYearsListID = 2651;
  // Sankey: color the flows by fuel (Yes) or the bars (No). A root-Area Yes/No, saved with the
  // area. UI only, so it is excluded from the recalc trigger in PutExpression. Default YES:
  // read through SankeyColorLinksSetting, which treats a missing dictionary row as Yes, and the
  // dictionary row's own default must be Yes too. CGH 2026-09-12
  SankeyColorLinksID = 2652;
  // Energy balance and Sankey detail level (0 None/fuels only .. 4 level-4 demands, default 1 =
  // sectors) and whether the Sankey draws fuel bars between supply and demand (default No). Both
  // root-Area settings saved with the area, UI only, excluded from the recalc trigger. CGH 2026-09-13
  BalanceDetailID = 2653;
  SankeyShowFuelsID = 2654;
  ShowPrimaryFirstinEnergyBalanceID=2655;
  // Settings: Calculations. Yes (the default, also when the dictionary has no such row yet) refuses a
  // percent scaling factor on a variable whose unit is a real one (people, gigajoules, dollars...): an
  // error while editing, through the API and during calculation. No turns it into a warning in the
  // diagnostics. Percent stays allowed where the unit is itself a fraction (share, saturation, fuel
  // share, efficiency, losses, percent), where there is no unit, and for key assumptions, indicators
  // and user variables, whose units are free text. See PercentScaleViolation. CGH 2026-09-19
  DisallowPercentWithOtherUnitsID = 2656;
  // Energy balance and Sankey Transformation detail (0 none, balances only; 1 modules, the default,
  // which the dictionary row's own default must also be; 2 processes), and the
  // Sankey's threshold for lumping small processes: a process handling less than this percent of
  // its module's energy is drawn in one "Other" bar (default 5, 0 = never lump). Both root-Area
  // settings saved with the area, UI only, excluded from the recalc trigger. Until the dictionary
  // has the rows they last for the session only. CGH 2026-09-20
  TransformationDetailID = 2657;
  SankeyGroupProcessesBelowID = 2658;
  // What the energy balance's columns are (a wc* constant, default wcFuelCat = 30). Root-Area, saved
  // with the area, UI only, excluded from the recalc trigger. Until the dictionary has the row the
  // choice is kept in the area's ini file, as it always was. CGH 2026-09-20
  BalanceColumnsID = 2659;
  // Stochastic calculation (CGH 2026-10-25). StochasticMode: Yes = each scenario is calculated as several
  // runs with different Vary() draws (see Stochastic.pas); default No. StochasticRuns: how many runs
  // (default 100). Both static root-Area settings saved with the area; a change triggers a recalculation.
  // RandomSeed is a scenario-dependent root-Area variable, like RegionalTradeAllowed: the seed every
  // draw in that scenario's runs starts from, so runs can be repeated exactly or deliberately changed.
  StochasticModeID = 2660;
  StochasticRunsID = 2661;
  RandomSeedID = 2662;
  // StochasticKeepRuns: Yes (the default) keeps every run's result bins after the calculation, under the
  // base scenario's name, so a view can make exact statistics of totals; No keeps only the statistic
  // bins (exact for the mean of a sum). Static root-Area setting.
  StochasticKeepRunsID = 2663;
  // Stage 3: the forecasts (a text, see StochasticForecasts.pas), the stopping rule (srFixedRuns: the
  // number of runs above; srConverge: batches until every forecast's mean is within StochasticPrecision
  // percent at StochasticConfidence percent confidence, after at least StochasticMinRuns runs and at
  // most StochasticRuns). All static root-Area settings.
  StochasticForecastsID = 2664;
  StochasticStopRuleID = 2665;
  StochasticConfidenceID = 2666;
  StochasticPrecisionID = 2667;
  StochasticMinRunsID = 2668;
  srFixedRuns = 0;
  srConverge = 1;
  // Stage 5: how the runs sample each distribution (ssMonteCarlo: every run draws on its own;
  // ssLatinHypercube: the runs together cover each distribution evenly, under the fixed-runs
  // rule only). Static root-Area setting.
  StochasticSamplingID = 2669;
  ssMonteCarlo = 0;
  ssLatinHypercube = 1;
  // Stage 7: with the runs kept, a Results view showing a statistic rebuilds its table once per
  // run so that a percentile of a total is exact; that is slow on a big model, so it is a choice
  // (off: the statistic bins are read, exact for leaves and for the mean of a total). Static
  // root-Area setting, boolean. CGH 2026-10-27
  StochasticExactTotalsID = 2670;
  // Static root-Area settings that were LEAP's own, per computer, until 2026-11-04: the longest an
  // optimization may run depends on the model, and the abbreviations are the model's naming. None
  // of them changes a result, so none marks the area out of date (StaticPutExpression, PutExpression).
  CalcTimeoutMinsID = 2671;
  OptMonitorMaxColsID = 2672;
  OptMonitorMaxRowsID = 2673;
  MnemonicLengthID = 2674;
  MnemonicAllCapsID = 2675;
  // What an optimization does when it cannot build enough capacity (InsufCap* below). Static root-Area
  // setting since 2026-11-04: unlike the five above it changes the outcome, so a change does mark the
  // area out of date. Workers get it from --insuf-cap as well.
  InsufCapHandlingID = 2676;
  // Result statistics of a stochastic calculation (StochasticStats.pas): rsDeterministic is the
  // ordinary bin of a scenario, the others are made from its runs' bins. ResultStatisticID says
  // which one the views read.
  rsDeterministic = 0;
  rsMean = 1;
  rsStdDev = 2;
  rsMin = 3;
  rsMax = 4;
  rsP5 = 5;
  rsP10 = 6;
  rsP25 = 7;
  rsMedian = 8;
  rsP75 = 9;
  rsP90 = 10;
  rsP95 = 11;
  rsRunBase = 100; // rsRunBase + k: the results of run k itself (a kept run bin), for statistics made at view time

  LShpSystemYearlyShapeID = 2021;
  SystemYearlyShapeSelectedFuelsListID = 2022;

  ResourceDataImportCostScale = 805;
  ResourceDataImportCostUnitID = 806;
  ResourceDataExportCostScale = 807;
  ResourceDataExportCostUnitID = 808;
  ResourceDataIndigCostScale = 809;
  ResourceDataIndigCostUnitID = 810;

  ResourceDataUnmetCostScale = 811;
  ResourceDataUnmetCostUnitID = 812;
  ResourceDataUnmetCostDenomUnitID = 813;

  ResourceDataRSCScale = 815;
  ResourceDataRSCUnitID = 816;
  ResourceDataDispatchOrder = 820;
  ResourceDataImportCostDenomUnitID = 868;
  ResourceDataExportCostDenomUnitID = 869;
  ResourceDataSecCostUnitID = 870;
  ResourceDataSecCostScale = 871;
  ResourceDataSecCostDenomUnitID = 872;
  RscSecProdCostID = 873;
  ModuleCostID = 875;
  StatDiffFuelID = 895;
  StatDiffUnitID = 896;
  StatDiffScaleID = 897;
  LoadShapeFuelID = 898;
  StatDiffID = 900;
  StockChangeFuelID = 902;
  StockChangeUnitID = 903;
  StockChangeScaleID = 904;
  StockChangeID = 907;
  LShpPlanningReserveMarginID = 909;
  IntermediateProcessID = 2294;
  IndicatorRefRegionID = 2159;

  NonEnergyPollutionID = 991;
  EffectDataNumUnitID = 1004;
  EffectDataDenomUnitID = 1005;
  EffectDataMethod = 1006;
  AuxFuelID = 1020;
  AuxFuelNumUnitID = 1021;
  AuxFuelDenomUnitID = 1022;
  AuxFuelScaleID = 1023;
  AuxFuelEffectID = 1024;
  AuxFuelPerProduced = 1025; // 0 = consumed 1 = produced
  AuxFuelUseID = 1028;
  FeedstockFuelID = 1033;
  FeedstockShareID = 1036;
  FeedstockEffectID = 1037;
  AvgPollutionID = 1076;
  MargPollutionID = 1077;
  EffectDataPerUnitType = 1128;
  EffectDataScaleID = 1129;
  EffectDataIsLinked = 1130;
  EffectDataTEDID = 1131;

  dDeviceDataMileageUnit = 1193;
  dDeviceDataMileageScale = 1194;

  dDeviceDataFuelEconomyUnit = 1303;
  dDeviceDataCoProductFuelID = 1532;

  UserVar1ID = 1538;
  UserVar2ID = 1539;
  UserVar3ID = 1540;
  UserVar4ID = 1541;
  UserVar5ID = 1542;
  UserVar6ID = 1597; //
  UserVar7ID = 1598; //
  UserVar8ID = 1599; //
  UserVar9ID = 1600; //
  UserVar10ID = 1601; //

  UserVar11ID = 1543;
  UserVar12ID = 1544;
  UserVar13ID = 1545;
  UserVar14ID = 1546;
  UserVar15ID = 1547;
  UserVar16ID = 1548;
  UserVar17ID = 1549;
  UserVar18ID = 1550;
  UserVar19ID = 1551;
  UserVar20ID = 1552;

  UserVar21ID = 1553;
  UserVar22ID = 1554;
  UserVar23ID = 1555;
  UserVar24ID = 1556;
  UserVar25ID = 1557;
  UserVar26ID = 1558;
  UserVar27ID = 1559;
  UserVar28ID = 1560;
  UserVar29ID = 1561;
  UserVar30ID = 1562;

  UserVar31ID = 1563;
  UserVar32ID = 1564;
  UserVar33ID = 1565;
  UserVar34ID = 1566;
  UserVar35ID = 1567;
  UserVar36ID = 1568;
  UserVar37ID = 1569;
  UserVar38ID = 1570;
  UserVar39ID = 1571;
  UserVar40ID = 1572;

  UserVar41ID = 1573;
  UserVar42ID = 1574;
  UserVar43ID = 1575;
  UserVar44ID = 1576;
  UserVar45ID = 1577;
  UserVar46ID = 1578;
  UserVar47ID = 1579;
  UserVar48ID = 1580;
  UserVar49ID = 1581;
  UserVar50ID = 1582;

  UserVar51ID = 1583;
  UserVar52ID = 1584;
  UserVar53ID = 1585;
  UserVar54ID = 1586;
  UserVar55ID = 1587;
  UserVar56ID = 1588;
  UserVar57ID = 1589;
  UserVar58ID = 1590;
  UserVar59ID = 1591;
  UserVar60ID = 1592;

  UserVar61ID = 1593;
  UserVar62ID = 1594;
  UserVar63ID = 1595;
  UserVar64ID = 1596;

  UserVar65ID = 1230;
  UserVar66ID = 1231;
  UserVar67ID = 1232;
  UserVar68ID = 1233;
  UserVar69ID = 1234;
  UserVar70ID = 1235;

  UserVar71ID = 1200;
  UserVar72ID = 1201;
  UserVar73ID = 1202;
  UserVar74ID = 1203;
  UserVar75ID = 1204;
  UserVar76ID = 1205;
  UserVar77ID = 1206;
  UserVar78ID = 1207;
  UserVar79ID = 1208;
  UserVar80ID = 1209;

  UserVar81ID = 1210;
  UserVar82ID = 1211;
  UserVar83ID = 1212;
  UserVar84ID = 1213;
  UserVar85ID = 1214;
  UserVar86ID = 1215;
  UserVar87ID = 1216;
  UserVar88ID = 1217;
  UserVar89ID = 1218;
  UserVar90ID = 1219;

  UserVar91ID = 1220;
  UserVar92ID = 1221;
  UserVar93ID = 1222;
  UserVar94ID = 1223;
  UserVar95ID = 1224;
  UserVar96ID = 1225;
  UserVar97ID = 1226;
  UserVar98ID = 1227;
  UserVar99ID = 1228;
  UserVar100ID = 1229;

  // 1720 - 2020 are also user vars

  // TotalFinalEnergyTimeSlicedID = 1605; not used
  NonEnergyFractionID = 1663;
  // dDeviceDataLoadShapeID = 1670;  //defunct
  RscImportsID = 1707;
  RscExportsID = 1708;

  RscAdditionsID = 1709;
  GlobalShowForExID = 1711;
  ModuleCostForExID = 1712;
  GlobalDoAnnCapCostsID = 1714;
  MaxLifeCycleYearsID = 1715;
  GlobalShowIndicatorsID = 1716;

  // dynamic
  // mDataPeakDemandID = 1674; obsolete

  HideBlankSeriesID = 2435;
  LastDataLangID = 2436;
  LastSoftwareLang = 2427;
  FuelSourceID = 2541; // module that produces the output fuel (only in energy sys optimization)

  RSCMinimumImportsID = 2542; // min level of imports of a resource (esys opt only)
  RSCMinimumImportsScale = 2545;
  RSCMinimumImportsUnitID = 2546;

  RSCMaximumImportsID = 2543; // max level of imports of a resource (esys opt only)
  RSCMaximumImportsScale = 2547;
  RSCMaximumImportsUnitID = 2548;
  RScExportLoadShapeID = 2549;

  // Indicators
  IndicatorID = 2174;
  IndicatorUnitID = 2175;
  IndicatorScaleID = 2176;

  ShowAreaBranchID = 2177;

  // APIEventIDS
  BeforeScenarioCalcID = 1695;
  BeforeTransformationCalcID = 1698;
  AfterOpenAreaID = 2170;
  AfterErrorID = 2374;
  AfterScenarioCalcID = 2171;
  AfterCalcID = 1700;
  // AfterPluginID = 2172;  //not needed  its not a permanently saved global var - it just gets used after a plugin event.
  BeforeCalcID = 1701;
  AllowEffGreaterOneHundredID = 1702;
  AllowGrowthPercentageID = 1703;
  DontCheckSharesID = 1704;
  EndogReserveMarginID = 1705;
  DisallowGrowthGreaterOneHundredID = 2185;
  MaxGrowthID = 2186;

  // Possible new API events
  // BeforeShowResults
  // BeforeShowEnergyBalance

  // TED Variable IDs - unique variable ids
  TEDAvgAvailabilityFactor = 698;
  TEDCapacity = 699;
  TEDEfficiency = 700;
  TEDLosses = 704;
  TEDBaseCapitalCost = 708;
  TEDTotalCapitalCost = 709;
  TEDFixedOMCost = 710;
  TEDVariableOMCost = 712;
  TEDDemandUsage = 715;
  TEDLifetime = 697;

  /// Social Cost dimensions
  DMDCostActivityDimID = 1;
  DMDCostCSEDimID = 2;
  DMDCostTotalDimID = 3;
  DMDCostVehicleDimID = 4;
  DMDCostStockDimID = 5;
  CapCostDimID = 11;
  FixOMCostDimID = 12;
  VarOMCostDimID = 13;
  TRNModuleCostDimID = 14;
  RSCIndigCostDimID = 20;
  RSCImportCostDimID = 21;
  RSCExportCostDimID = 22;
  RscSecProdCostDimID = 23;
  RscUnmetDemandCostDimID = 24;
  NonEnergySectorCostDimID = 25;
  EnvEffectCostDimID = 30;

  SocialCostTypes: array [0 .. 15] of Integer = (DMDCostActivityDimID, DMDCostCSEDimID, DMDCostTotalDimID, DMDCostVehicleDimID, DMDCostStockDimID, CapCostDimID, FixOMCostDimID, VarOMCostDimID, TRNModuleCostDimID, RSCIndigCostDimID, RSCImportCostDimID, RSCExportCostDimID,
    RscSecProdCostDimID, RscUnmetDemandCostDimID, NonEnergySectorCostDimID, EnvEffectCostDimID);

  TagGroupDimIDOffset = 55;
  TagGroupDimIDsRange = [TagGroupDimIDOffset .. TagGroupDimIDOffset + MaxTagGroups];

  // Cost benefit constants
  EntireSystemCB = -2;
  DemandCB = -1;

  // ResultVariableIDs - unique variable IDs for results table
  // must be between 1 and 250

  SocialCostID = 5;
  EnvEmissionID = 40;
  EnvGWP20CO2ID = 20;
  EnvGWP100CO2ID = 41;
  EnvGWP500CO2ID = 21;
  EnvDirectPlusIndirectGWP100ID = 104;
  EnvIndirectGWP100ID = 105;

  StatDiffResultID = 44;
  StockChangeResultID = 45;

  DMDFinalEnergyDemandID = 30;
  DMDUsefulEnergyDemandID = 31;
  DMDPrimaryEnergyDemandID = 35;
  DMDCoProductionID = 33;

  DMDStockResultID = 60;
  DMDSalesResultID = 61;
  DMDDevicesResultID = 63;
  DMDAvgFuelEconomyResultID = 64;
  DMDMargFuelEconomyResultID = 66;
  DMDDistanceDrivenResultID = 62;
  DMDAvgMileageResultID = 67;
  DMDMargMileageResultID = 68;
  DMDLoadShapePowerID = 78; // result var
  DMDLoadShapeEnergyID = 79;
  DMDRetirementsResultID = 85;
  DMDScrappageResultID = 81;

  DMDAffordabilityEnergyCostID = 131;
  DMDAffordabilityIncomeID = 132;
  DMDAffordabilityAdditionalCustomerCostID = 133;
  DMDAffordabilityDeviceCostsID = 134;
  DMDAffordabilityUsageID = 135;

  RSCExternalImportResultID = 71;
  RSCExternalExportResultID = 72;
  RSCResourceStockResultID = 73;
  RSCUnmetDemandID = 84;
  RSCImportResultID = 14;
  RSCIndigRequirementsResultID = 15;
  RSCExportResultID = 17;
  RSCIndigProductionID = 18;
  RSCSelfSufficiencyID = 19;
  RSCPrimarySupplyID = 36;
  RSCPrimarySupplyTimeSlicedID = 138;

  TRNOutputResultByInputID = 16;
  TRNPowerGenerationID = 77; // power generation
  TRNEnergyGenerationID = 89; // energy genreation
  TRNUnmetRequirementsID = 65;
  TRNRequiredReserveMarginID = 82;
  TRNModuleCostbalanceID = 86;
  InvestmentCostID = 103;
  TRNAvgEfficiencyID = 46;
  TRNModuleImportsID = 42;
  TRNModuleExportsID = 43;
  TRNInputResultID = 1;
  TRNInputResultTimeSlicedID = 140;
  TRNOutputResultID = 2;
  TRNCapacityID = 3;
  TRNCapacityAddedID = 4;
  TRNAvgMaxCapFacID = 6;
  TRNActualCapFacID = 7;
  TRNCapacityRetiredID = 8;
  TRNModulebalanceID = 9;
  TRNModuleRequirementsID = 10;
  TRNReserveMarginID = 11;
  TRNLoadFactorID = 12;
  TRNPeakPowerRequirementsID = 13; // peak power requirements (not time sliced)
  TRNPowerRequirementsID = 22; // power requirements (time sliced)
  TrnLCOEID = 136;
  /// levelized cost of energy production per GJ of energy produced.

  SalesRevenueID = 87;
  CostOfProdnID = 88;
  UnitCostofProdnID = 120;

  LARRLandAreaID = 106; // stored at land areas branch by land type
  LARRLandAreaConvertedID = 111; // stored at land areas branch by from/to landtypeid
  LARRStocksID = 107;
  LARRUnitIncrementID = 108;
  LARRAnnualIncrementID = 109;
  LARRUnitStocksID = 114; // 1;2;3;12;5;26  26 is accesibility
  LARRBiomassLandClearingID = 110;
  LARRBiomassSuppliesID = 113;
  LARRRequirementsID = 118;
  LARRYieldID = 119; // 1;2;3;12;5
  LARRWoodlotStocksByVintageID = 115; // 1;2;3;12;5;11
  LARRHarvestByVintage = 116;
  LARRLandByVintage = 117; // 1;2;3;12;5;11
  LARRIncrementByVintage = 112; // 1;2;3;12;5;11

  EnvExtractionGWP20CO2ID = 120;
  EnvExtractionGWP100CO2ID = 121;
  EnvExtractionGWP500CO2ID = 122;

  GeographicEnergyUseID = 123;
  GeographicEnvironmentalLoadingsID = 124;
  GrossEnergyConsumptionID = 125;
  CurtailedEnergyGenerationID = 126; // time sliced
  CurtailedPowerGenerationID = 127; // time sliced
  TransmissionCapacityAddedID = 128; // capacity added in a year (NEMO vtransmissionbuilt)
  TransmissionPowerFlowID = 129;
  TransmissionLineCapacityID = 130; // total installed capacity (NEMO vtransmissionexists)
  TransmissionEnergyFlowID = 137;
  TransmissionAnnualEnergyFlowID = 139; // net annual energy flow per line (annual sum of the time-sliced flow)
  RSCTradeFlowID = 141; // time-sliced NEMO inter-region fuel trade (#21, from vtrade); annual trade feeds within-area imports/exports

  // Hidden Results
  TRNOptimizedStorageTimeGJID = 100;
  TRNOptimizedDispatchTimeGJID = 102;
  TRNOptimizedDispatchAnnualGJID = 101;
  TRNOptimizedIndigenousProductionGJID = 95;
  TRNOptimizedImportsGJID = 96;
  TRNOptimizedExportsGJID = 97;

  // Sets of Results
  AllGWPIDs = [EnvGWP20CO2ID, EnvGWP100CO2ID, EnvGWP500CO2ID, EnvDirectPlusIndirectGWP100ID, EnvIndirectGWP100ID];
  AllEmissionIDs = [EnvEmissionID, EnvGWP20CO2ID, EnvGWP100CO2ID, EnvGWP500CO2ID, EnvDirectPlusIndirectGWP100ID, EnvIndirectGWP100ID];
  TimeSlicedResults = [TRNPowerRequirementsID, DMDLoadShapePowerID, DMDLoadShapeEnergyID, TRNPowerGenerationID, TRNEnergyGenerationID, CurtailedPowerGenerationID, CurtailedEnergyGenerationID, TRNInputResultTimeSlicedID];
  // The time sliced results reported as POWER. Adding these across the slices is meaningless - a
  // sum of kW is not a quantity - so "All Time Slices" is neither offered nor honored for them and
  // a single slice is shown instead. The rest are energy and add up perfectly well.
  PowerTimeSlicedResults = [TRNPowerRequirementsID, TRNPowerGenerationID, CurtailedPowerGenerationID, DMDLoadShapePowerID];

  kUseCurrentAccountsValue = false;

  // UnitConstants
  SaturationUnit = 93;
  NoDataUnit = 95;
  ShareUnit = 91;
  UnitlessUnit = 92;
  FuelShareUnit = 96;
  EfficiencyUnit = 97;
  HectaresUnit = 32;
  mmBTUUnit = 101;
  BTUUnit = 12;
  HouseholdUnit = 74;
  GigajoulesUnit = 7;
  PetajoulesUnit = 19;
  KiloJoulesUnit = 85;
  MegajoulesUnit = 86;
  JoulesUnit = 88;
  LiterUnit = 20;
  KilogrammesUnit = 1;
  TonnesUnit = 2;
  GrammesUnit = 3;
  TOEUnit = 8;
  BOEUnit = 15;
  TerajoulesUnit = 18;
  DeviceUnit = 78;
  VehicleUnit = 73;
  CubicFeetUnit = 24;
  CubicMeterUnit = 21;
  BarrelUnit = 25;
  SquareMeterUnit = 33;
  MeterUnit = 29;
  KilowattsUnit = 42;
  GigawattsUnit = 52;
  MegawattsUnit = 43;
  TOEperYearUnit = 44;
  MegawattHoursUnit = 14;
  TerawattHoursUnit = 38;
  KilowattHoursUnit = 10;
  VehicleKMUnit = 59;
  VehicleMileUnit = 60;
  PoundsUnit = 5;
  GigaWattHoursUnit = 11;
  BuildingUnit = 76;
  ConstantLifeCycleID = 0;
  KilometerUnit = 27;
  MilesUnit = 28;
  GallGasEqUnit = 109;
  LossUnit = 200;
  YearUnit = 201;
  YearsUnit = 202;
  DollarsUnit = 47;
  YenUnit = 49;
  EuroUnit = 51;
  GBPoundUnit = 100;
  YuanUnit = 84;
  USCentUnit = 83;
  RupeeUnit = 98;
  RandUnit = 99;

  DollarUnitSym = '$';
  YenUnitSym = '¥';
  EuroUnitSym = '€';
  GBPoundUnitSym = '£';
  YuanUnitSym = '¥';
  USCentSym = '¢';
  RupeeUnitSym = '₹';
  RandUnitSym = 'R';

  MPGUSUnit = 102;
  MPGUKUnit = 105;
  L100KMGasUnit = 106;
  kwhper100kmUnit = 107;
  MJPer100KMUnit = 108;
  kmPerM3gas = 130;
  kmPerM3LPG = 131;
  kmPerM3CNG = 132;
  kmlGasUnit = 204;
  lkmGasUnit = 205;
  MPGDieselUnit = 206;
  MPGUKDieselUnit = 207;
  L100KMDieselUnit = 208;
  LKMDieselUnit = 209;
  KMLDieselUnit = 210;
  MPGEthanolUnit = 211;
  MPGUKEthanolUnit = 212;
  L100KMEthanolUnit = 213;
  LKMEthanolUnit = 214;
  KMLEthanolUnit = 215;

  OrderUnit = -2;
  NoUnit = -3;
  PercentUnit = -4;
  HoursUnit = -5;
  YesNoUnit = -6;
  BlankUnit = 0;

  // State Constants
  SolidState = 0;
  LiquidState = 1;
  GasState = 2;
  EnergyState = 3;

  // Global settings
  GlobalSaveTimeslicesID = 1684;
  GlobalDoCallibrateID = 1685;
  GlobalUseBackupID = 1686;

  // MapSettings
  GlobalAreaShapeNameID = 1687;
  GlobalMapShapeFileID = 1688;
  GlobalMapLabelFieldID = 1689;
  GlobalMapImageLayerID = 1693;
  GlobalMapLastTouchedDateID = 2359;

  GlobalMapXSizeID = 2360;
  GlobalMapYSizeID = 2361;
  GlobalMapXLLCornerID = 2364;
  GlobalMapYLLCornerID = 2365;
  GlobalMapCheckStatusID = 2366;

  IsUrbanIBCAreaID = 2367; // is this an urban IBC data set 0 or 1
  CityRegionID = 2368; // pointer to RegionID used for the city in an urban IBC data set
  UseIndoorPollutionID = 2369;

  GlobalFirstScenarioYearID = 1692;
  GlobalFirstDepletionYearID = 2182;
  GlobalLastCostYearID = 2187;

  // Old static data
  ConvCriteriaID = 2188;
  AbsCriteriaID = 2189;
  CostBenBoundaryModuleID = 2190;
  ResultsEveryXYearsID = 2191;
  BaseYearID = 2192;
  EndYearID = 2193;
  EnergyUnitID = 2194;
  MonetaryUnitID = 2195;
  MonetaryUnitBaseYearID = 2196;
  DiscountRateID = 2197;
  InflationRateID = 2198;
  ShowStatDiffsID = 2199;
  IncTransformationID = 2200;
  IncEnvironmentID = 2201;
  TopDownSalesDataID = 2202;

  IncNonEnergyID = 2205;
  IncCostsID = 2206;
  StandardEffectUnitID = 2208;
  StandardTranUnitID = 2209;
  StandardEffNumUnitID = 2210;
  StandardTranEffNumUnitID = 2211;
  StandardDistanceUnitID = 2212;
  MaxIterationsID = 2213;
  ExternalityCostsID = 2214;
  AllowedChecksumDiffID = 2215;
  StandardFuelEconomyUnitID = 2351;

  // FirstInterpYearID = 2216;
  // SecondInterpYearID = 2217;
  // ThirdInterpYearID = 2218;
  // FourthInterpYearID = 2219;
  AllowDuplicateNeighborNamesID = 2220;
  AuxFromOutputsID = 2221;
  DerateEndogCapacityID = 2222;
  // EmToFinalID = 2230;
  GlobalEnableOptimizationID = 2231; // static
  ModuleOptimizationID = 2232; // not static
  EmissionConstraintID = 2233;
  EmissionConstraintsEnabledID = 2234;
  EmissionConstraintScaleID = 2235;
  EmissionConstraintUnitID = 2236;

  IncludeEmissionConstraintsID = 2238;
  EnableDispatchOptimizationID = 2241; // static
  TmeSliceSetupYearID = 2242;
  HasDayGroupID = 2243;
  HasWeekGroupID = 2244;
  HasSeasonGroupID = 2245;
  SystemPeakLoadShapeObsoleteID = 2246;
  SystemEnergyLoadShapeObsoleteID = 2247;

  // StorageCapacityID = 2329;
  SaveAllResultsID = 2332;
  CheckLandConversionsID = 2333;

  // Various Output rule variables
  OutputShortfallRuleID = 2334;
  OutputSurplusRuleID = 2335;
  OutputUsageRuleID = 2336;
  OutputIsPriorityID = 2337;
  RscUnmetRequirementsID = 2338;

  // Old ststic profiles
  OldFuelEconomyLifeCycleID = 1071;
  OldMileageLifeCycleID = 1186;
  OldEffectLifeCycleID = 1127;
  OldSurvivalLifeCycleID = 1297;
  OldIntensityLifeCycleID = 1302;
  OldStockVintageLifeCycleID = 1309;
  OldRscLTBaseYearWoodlotStockProfileID = 615; // STATIC
  OldRscLTHarvestProfileID = 520; // STATIC
  OldRscLTIncrementProfileID = 521; // STATIC

  // New profile IDs (vary by region but not scenario)
  DMDFuelEconomyLifeCycleID = 2339;
  DMDMileageLifeCycleID = 2340;
  EffectLifeCycleID = 2341;
  DMDSurvivalLifeCycleID = 2342;
  DMDIntensityLifeCycleID = 2343;
  DMDStockVintageLifeCycleID = 2344;
  RscLTBaseYearWoodlotStockProfileID = 2345;
  RscLTHarvestProfileID = 2346;
  RscLTIncrementProfileID = 2347;

  RscLTCuttingOrderID = 2348; // dispatch order for cutting land types
  UseIBCID = 2352;
  AllowRefsToHiddenBranchesID = 2353;
  // HideKeyAssumptionID = 2354; // Is the built-in key assumption or indicator variable hidden at this branch
  ExtractionLoadingID = 487; // extraction-based emission factor
  EnableExtractionAccountsID = 2356;
  MapEmissionsID = 2357;
  GeographyID = 2358; // the expression containing the allocation info for a branch

  DispatchGroupsEnabledID = 2287;
  // OseMOSYSTotalDiscountedCostID = 2248; //obsolete
  // OseMOSYSAnnualEmissionsID = 2249;  //obsolete
  AnnualizationMethodID = 2251; // static
  CountCostsToEndYearID = 2252; // static
  OSeMOSYSDisplayModeID = 2253;
  EmissionBudgetID = 2254; // overall emission budget (all years)
  EmissionBudgetScaleID = 2255;
  EmissionBudgetUnitID = 2256;
  ModuleLCapacityID = 2257;
  ModuleLCostID = 2258;
  ModuleLEnvironmentID = 2259;
  OutputPriceID = 2260;
  OutputPriceScaleID = 2261; // static
  OutputPriceUnitID = 2262; // static
  OutputPriceDenomUnitID = 2263; // static
  AllowTSRefsID = 2264;
  AssumeNoRegionalTradeID = 2265;

  EmissionExternalityCostID = 2267;
  ExternalityCostScaleID = 2268;
  ExternalityCostUnitID = 2269;

  SystemYearlyShapeWhichFuelsNewID = 2480;
  SystemYearlyShapeWhichFuelsOldID = 2275;

  UseAliasesID = 2271;
  AreaLangCodeID = 2272;
  IsTimeSlicedKV = 2274;

  GWPCalculationsID = 2276;

  RegionCatNameID1 = 297;
  RegionCatNameID2 = 298;
  RegionCatNameID3 = 299;
  RegionCatNameID4 = 300;

  FuelCatNameID1 = 301;
  FuelCatNameID2 = 302;
  FuelCatNameID3 = 303;
  FuelCatNameID4 = 304;

  // Ann methods
  AMCapitalRecoveryFactor = 0;
  AMNoAnnualization = 1;
  AMStraightLine = 2;
  AMSinkingFund = 3;
  AMDecliningBalance = 4;
  AMDoubleDecliningBalance = 5; // not used for now - not sure it works right

  // residuals settings
  CheckUnmetResidID = 1690;
  CheckSurplusResidID = 1691;

  // Hard Wired IDS of special root nodes
  AreaBranchID = -1;
  MacroBranchID = 3; // root key assumptions branch
  DemandBranchID = 1; // root demand branch
  TransformationBranchID = 26; // root supply branch
  ResourceBranchID = 4;
  StatDiffBranchID = -2;
  StockChangeBranchID = -3;
  NonEnergyBranchID = -4;
  IndicatorBranchID = -5;
  EmissionConstraintBranchID = -6;
  LandAreasBranchID = -7;
  LoadShapesBranchID = -8;

  // Variable Mapping Modes (when importing branches TmmMappingMode
  mmScenario = 0;
  mmFuel = 1;
  mmUserVariable = 2;
  mmRegion = 3;
  mmUnit = 4;
  mmEffect = 5;
  mmTag = 6;
  mmConstant = 7;
  mmReference = 8;
  mmLifecycleProfile = 9;
  mmYearlyShape = 10;
  mmGeoMapping = 11;
  mmLandType = 12;

  // Branch Import Settings
  // TissSettings
  issAdd = 0;
  issDontAdd = 1;
  issCustom = 2;


  // Used for Relative Branch References

  relBranchID0 = -10; // self
  relBranchID1 = -11; // parent
  relBranchID2 = -12; // grandparent
  relBranchID3 = -13; // greatgrandparent
  relBranchID4 = -14; // greatgreatgrandparent
  relBranchID5 = -15;
  relBranchID6 = -16;

  dbdFuels = 0;
  dbdSectors = 1;
  dbdSubSectors = 2;
  dbdEndUses = 3;
  dbdDevices = 4;

  // A series color closer than this to the chart's background (distance in RGB) counts as lost
  // against it and is stepped over: see GetBrushPen. 60 is about "the same at a glance"; a
  // little more because thin lines and see-through Sankey flows fade sooner. CGH 2026-09-20
  ColorLostOnBackgroundDist = 70;

  // Transformation detail in the energy balance and Sankey (Gl.BalTRNDetail)
  // Numbered like the demand detail (dbd* above): 0 is None. None applies to the balance table
  // and chart only; a Sankey needs its Transformation bars, so it draws modules instead.
  tbdNone = 0;
  tbdModules = 1;
  tbdProcesses = 2;

  // experimental
  relBranchID7 = -17; // first immediate neighbor
  relBranchID8 = -18; // last immediate neighbor
  relBranchID: array [0 .. 6] of Integer = (relBranchID0, relBranchID1, relBranchID2, relBranchID3, relBranchID4, relBranchID5, relBranchID6);
  NeighborRelID: array [0 .. 2] of Integer = (relBranchID0, relBranchID7, relBranchID8);

  AnyBranchID = -99;
  NoneBranchID = -88;
  AnyUserVariableID = -98;
  AnyVariableID = -99;

  // Special codes for relative branch references
  SameBranchID = -10;
  SummaryCommentID = -1000;
  EmptyParameterConst = -123456789;
  UnlinkedScenarioID = -1;
  UnlinkedTimestepID = -1;

  // Types of Results (in dictionary file ResultDimenisions.nx1
  DemandResult = 0;
  SupplyResult = 2;
  ResourceResult = 3;
  CostResult = 4;
  EnvironmentalResult = 5;
  StatDiffResult = 6;
  StockChangeResult = 7;
  LandTypeResourceResult = 8;
  TransmissionResult = 9;
  AffordabilityResult = 10;

  MacroBranchAbbreviation = 'Key';

  // YearlyShape ProfileTypes
  ptAnyLoadShape = -1;
  ptEnergyLoadShape = 0;
  ptPeakLoadShape = 1;
  ptAvailabilityShape = 2;
  ptMeritOrderShape = 3;
  ptEnergyorPeakLoadShape = 8;

  // SeasonTypes
  stWholeYear = 0;
  stTwoSeasonsNorth = 1;
  stTwoSeasonsSouth = 2;
  stFourSeasons = 3;
  stFourQuarters = 4;
  stTwelveMonths = 5;
  st52Weeks = 6;
  st365Days = 7;
  st8760Hours = 8;

  // DayGroups
  dgWholeWeek = 0;
  dgWeekday = 1;
  dgWeekend = 2;
  dgSaturday = 3;
  dgSunday = 4;

  // TimeGoups
  tgWholeDay = 0;
  tgDay = 1;
  tgNight = 2;

  GridIgnoreID = -99;

  // Tree BranchTypes
  BTypeAreaRoot = 0;
  BTypeDemandCategory = 1;

  BTypeModule = 2;
  BTypeProcess = 3;

  BTypeDemandTechnology = 4;

  BTypeProcessCategory = 5;
  BTypeOutputCategory = 6;
  BTypeOutput = 7;

  BTypeKeyAssumptionRoot = 8;
  BTypeKeyAssumptionCategory = 9;
  BTypeKeyAssumption = 10;
  BTypeResourceRoot = 11;
  BTypePrimaryCategory = 12;
  BTypeSecondaryCategory = 13;
  BTypeDemandRoot = 14;
  BTypeResource = 15;

  BTypeStatDiffRoot = 18;
  BTypeStockChangeRoot = 19;
  BTypeStatDiffPrimaryCategory = 20;
  BTypeStatDiffSecondaryCategory = 21;
  BTypeStockChangePrimaryCategory = 22;
  BTypeStockChangeSecondaryCategory = 23;
  BTypeStatDiff = 24;
  BTypeStockChange = 25;

  BTypeNonEnergyCategory = 26;
  BTypeNonEnergy = 27;
  BTypeNonEnergyRoot = 28;
  BTypeIndicatorRoot = 29;

  BTypeAuxCategory = 30;
  BTypeAux = 31;
  BTypeFeedstockCategory = 32;
  BTypeFeedstock = 33;
  BTypeDMDPollution = 34;
  BTypeTRNPollution = 35;
  BTypeDemandFuel = 36;
  BTypeIndicatorCategory = 37;
  BTypeIndicator = 38;
  BTypeEmissionConstraint = 39;
  BTypeLandCategory = 40; // under this are
  BTypeLandConvCategory = 41;
  BTypeLandConv = 42;
  BTypeLandRoot = 43;
  BTypeLandType = 44;
  BTypeRSCLandType = 45;
  BTypeExtractionEnvLoading = 46;
  BTypeRegionalImport = 47;
  BTypeLoadShapesCategory = 48;
  BTypeLoadShape = 49;

  BTypeTransformationRoot = 50;
  BTypeEmissionConstraintCategory = 51; // max
  BTypeReqDistributionCategory = 52; // Requirements Distribution
  BTypeReqDistribution = 53; // Nodes
  BTypeTransmissionLineCategory = 54; // Transmission Lines
  BTypeTransmissionLine = 55; // Transmission Lines
  BTypeProcessDistributionCategory = 56; // Process Distribution
  BTypeProcessDistribution = 57; // Nodes

  MaxBranchType = 57;

  AllBranchesType = -2;
  CostResultBranchTypes = [BTypeAreaRoot, BTypeDemandRoot, BTypeDemandCategory, BTypeDemandTechnology, BTypeTransformationRoot, BTypeModule, BTypeProcess, BTypeProcessCategory, BTypeResourceRoot, BTypePrimaryCategory, BTypeSecondaryCategory, BTypeResource, BTypeNonEnergyRoot,
    BTypeNonEnergyCategory, BTypeNonEnergy];
  EffectResultBranchTypes = [BTypeAreaRoot, BTypeDemandRoot, BTypeDemandCategory, BTypeDemandTechnology, BTypeTransformationRoot, BTypeModule, BTypeProcess, BTypeProcessCategory, BTypeNonEnergyRoot, BTypeNonEnergyCategory, BTypeNonEnergy];

  GeoEffectBranchTypes = [BTypeDemandTechnology, BTypeProcess, BTypeNonEnergy];
  GeoEnergyBranchTypes = [BTypeDemandTechnology, BTypeProcess];

  NonEnergyCatID = 0;
  VarRefPrefix = '@V';
  fnPrefix = '@F';
  ConstPrefix = '@C';
  ParamPrefix = '@P';
  FuelPrefix = '@U';
  EmMapPrefix = '@M';
  RegionPrefix = '@R';
  EffectPrefix = '@E';
  ScenarioPrefix = '@S';
  StringRefPrefix = '@G';

  fnXLS = 'XLS';
  fnExcelTimeSeries = 'XLRange'; // the name of the function
  Interpfn = 7;
  StepFn = 8;
  SmoothFn = 39;
  DataFn = 83;
  // for truth valued functions in expressions
  LogicalFalse = 0;
  LogicalTrue = 1;

  // RegionFunc Paramas
  rfMean = 0;
  rfMax = 1;
  rfMin = 2;
  rfCount = 3;
  rfStdDev = 4;
  rfMedian = 5;
  rfGeoMean = 6;
  rfVariance = 7;
  rfHarmMean = 8;
  rfRankHigh = 9;
  rfRankLow = 10;
  rfPercentile = 11;
  rfQuartile = 12;
  rfIndexBaseYear = 13;
  rfScore5 = 14;
  rfZScore = 15;
  rfReScale = 16;
  rfRatioToHigh = 17;
  rfRatioToLow = 18;
  rfRatioToReference = 19;
  rfRatioToMean = 20;
  rfRatioToMedian = 21;
  rfDifferenceFromHigh = 22;
  rfDifferenceFromLow = 23;
  rfDifferenceFromReference = 24;
  rfDifferenceFromMean = 25;
  rfDifferenceFromMedian = 26;
  rfAboveBelowMean = 27;
  rfAboveBelowMedian = 28;
  rfScore10 = 29;
  rfScoreLow5 = 30;
  rfScoreLow10 = 31;

  rfOneYear = 0;
  rfBaseYear = 1;
  rfAllYears = 2;

  rfAllRegions = 0;
  rfCalculatedRegions = 1;

  // Cost Bal dimensions used with TRNModuleCostbalanceID
  // Values for dim ModCostBalDimID
  cbCapital = 1;
  cbFixedOM = 2;
  cbVariableOM = 3;
  cbModule = 4;
  cbStranded = 5;
  cbFeedFuel = 6;
  cbAuxFuel = 7;
  cbExternality = 8;
  cbSalesRevenue = 9; // revenue -ve costs

  // Accesibility constants for biomass
  ACAccesible = 1;
  ACInaccesible = 2;

  // Constants for Primary Supply RSCPrimarySupplyID
  RPSProduction = 1;
  RPSImports = 2;
  RPSExports = 3;
  RPSStockChange = 4;

  // Generation Destination types
  GDDispatched = 1;
  GDCurtailed = 2;

  // Biomass supplies
  bbFromWoodlots = 1;
  bbFromLandClearance = 2;
  bbFromYields = 3;
  bbImportedWithinArea = 4;
  bbImportedBeyondArea = 5;
  bbFromStocks = 6;
  bbUnmet = 7;

  // For bar/column charts
  kcstNotStacked = 0;
  kcstStacked = 1;
  kcstPercentStacked = 2;
  kcstStackBehind = 3;
  kcstGrouped = 4;

  kcDefaultsSection = '_Defaults'; // section name for chart defaults for results charts
  kcDefaultDataSection = '_DataDefault'; // section name for chart defaults for data charts
  kcDefaultResultsSection = '_ResultsDefault'; // section name for chart defaults for results charts
  kcOverviewSection = '_Overviews'; // section name for overviews
  kcNamedOverviewFavePrefix = '_OVW:'; // section name for overview faves
  kcNamedOverviewSliderPrefix = '_OVWSL:'; // section name for overview slides
  kcEnergyBalanceSection = '_EnergyBalance';
  OverviewBlankChart = '_OverviewChart';

  kIllegalFileChars = '/\|":<>*?'; // illegal characters for files
  kIllegalFavoriteChars = kIllegalFileChars + '[]='; // illegal characters for favorites

  kcCOIniFileName = 'ReportINI.txt';
  kcAreaIniFileName = 'AreaSettingsINI.txt';
  kcAreaIniFileName2 = 'AreaSettings2INI.txt';

  kcNoGrid = 0;
  kcBothGrids = 1;
  kcVertGrid = 2;
  kcHorizGrid = 3;

  // values for results popups
  kDimAll = -1; // e.g., 'All fuels'
  MaxOverviewFavorites = 80; // the most favorites one Overview may hold: more would be slow to draw
  kDimSelected = -2; // e.g., 'Selected fuels'
  kDimEveryTwo = -3; // every 2 years
  kDimEveryFive = -4; // every 5 years
  kDimEveryTen = -5; // every 5 years
  kDimEveryTwenty = -6; // every 5 years
  kDimBaseEnd = -7; // every 5 years
  kDimBaseFSYEnd = -8;
  kDimBaseLHY = -9;
  kDimBase = -11;
  kDimCustomYears = -12;
  kDimOne = -10;
  kDimNamed = -13; // branches chosen by name (CO.BranchNames); stored as kDimSelected, used only by the branch menu

  kDimAllIndex = 0; // index so that combo is set to all items

  // ChartFileFormats
  COFmtPNG = 0;
  COFmtJPG = 1;
  COFmtSVG = 2;
  COFmtBMP = 3;
  COFmtWMF = 4; // no longer offered: keeps its number so the others stay the same
  COFmtPDF = 5;
  COFmtEMF = 6;
  COFmtGIF = 7;
  COFmtPPT = 8;
  COFmtXLS = 9;
  COFmtDOC = 10;
  COFmtCSV = 11;
  COFmtTXT = 12;
  COFmtHTML = 13;

  TranLangCode: array [0 .. 37] of string = ('bg', 'ca', 'zh-CHS', 'zh-CHT', 'cs', 'da', 'nl', 'en', 'et', 'fa', 'fi', 'fr', 'de', 'el', 'ht', 'he', 'hi', 'hu', 'id', 'it', 'ja', 'ko', 'lv', 'lt', 'mww', 'no', 'pl', 'pt', 'ro', 'ru', 'sk', 'sl', 'es', 'sv', 'th', 'tr', 'uk', 'vi');

  ScalePowers: array [1 .. 8] of Integer = (-2, 2, 3, 5, 6, 7, 9, 12);
  ScaleWords: array [1 .. 8, 1 .. 5] of string = (('percent', '%', '0.01', '10E-2', '10^-2'), ('hundred', '100', '10E2', '10^2', ''), ('thousand', '1000', '10E3', '10^3', 'k'), ('lakh', '100000', '10E5', '10^5', 'lkh'), ('million', '1000000', '10E6', '10^6', 'm'),
    ('crore', '10000000', '10E7', '10^7', 'cror'), ('billion', '1000000000', '10E9', '10^9', 'g'), ('trillion', '1000000000000', '10E12', '10^12', 'trn'));

  CoFmtGeneralBitmap = 0;
  CoFmtGeneralMetaFile = 1;
  CoFmtGeneralTable = 2;

  CoFmtPrintChart = 0;
  CoFmtPrintTable = 1;

  COPrintResLow = 0;
  COPrintResMed = 1;
  COPrintResHigh = 2;
  COPrintResVeryHigh = 3;
  COPrintResThumb = 4;
  COPrintResTinyThumb = 5;
  COPrintResVeryLow = 6;
  COPrintResRetina = 7;

  COExportDestClipBoard = 0;
  COExportDestPrint = 1;
  COExportDestPowerPoint = 2;
  COExportDestExcel = 3;
  COExportDestWord = 4;
  COExportDestFile = 5; // in which case seealso COFMTXXX above
  COExportDestEmail = 6;

  COLegendPosRight = 0;
  COLegendPosLeft = 1;
  COLegendPosTop = 2;
  COLegendPosBottom = 3;
  COLegendPosInsideLeft = 4;
  COLegendPosInsideRight = 5;
  COLegendPosDefault = 6;

  // dimensions in results
  ScenarioDimID = 1;
  YearDimID = 2;
  BranchDimID = 3;
  BalCatDimID = 4;
  FuelDimID = 5;
  CapacityDimID = 6;
  SocialCostDimID = 7;
  OutputsDimID = 8;
  EffectsDimID = 9;
  OldGWPDimID = 10;
  VintageDimID = 11;
  RegionDimID = 12;
  TimeSliceDimID = 13;
  InputFuelTypeDimID = 14;
  ModBalDimID = 15;
  ForExDimID = 16;
  ImportDimID = 17;
  ExportDimID = 18;
  ModCostBalDimID = 19;
  YearAndSliceDimID = 20;
  YearAndSliceGroupDimID = 21;

  TimeSliceGroupDimID = 22;
  TagDimID = 23;
  BiomassSupplyDimID = 24;
  LandTypeDimID = 25;
  AccessibilityDimID = 26;
  DestLandTypeDimID = 27;
  EmissionMappingsDimID = 28;
  MapPositionDimID = 29;
  GenerationDestinationDimID = 30;
  PrimarySupplyDimID = 31;
  StatisticDimID = 32; // stochastic: Deterministic, Mean, percentiles... (rs* above); a fixed list in ##Statistics. CGH 2026-10-25
  NoneDimID = 0;

  // 3 Special composite dimensions
  YearScenarioDimID = 40;
  YearBranchDimID = 41;
  YearRegionDimID = 42;
  YearFuelDimID = 43;
  YearEffectDimID = 44;
  YearTimeSliceDimID = 45;

  ScenarioBranchDimID = 46;
  ScenarioFuelDimID = 47;
  ScenarioRegionDimID = 48;
  ScenarioTimeSliceDimID = 49;
  ScenarioEffectDimID = 53;

  FuelBranchDimID = 50;
  FuelRegionDimID = 51;
  RegionTimeSliceDimID = 52;

  MaxDimID = 53;

  YearCompositeDimensions = [YearScenarioDimID, YearBranchDimID, YearRegionDimID, YearFuelDimID, YearEffectDimID, YearTimeSliceDimID];
  ScenarioCompositeDimensions = [ScenarioBranchDimID, ScenarioFuelDimID, ScenarioRegionDimID, ScenarioTimeSliceDimID, ScenarioEffectDimID];
  FuelCompositeDimensions = [FuelBranchDimID, FuelRegionDimID];
  RegionCompositeDimensions = [RegionTimeSliceDimID];
  AllCompositeDimensions = YearCompositeDimensions + ScenarioCompositeDimensions + FuelCompositeDimensions + RegionCompositeDimensions;
  AllYearDimensions = YearCompositeDimensions + [YearDimID, VintageDimID];

  FavSeparator = '#';
  // The kind of a favorite, kept in its section of the favorites file: a favorite without the key is a
  // Results chart. A Sankey favorite keeps its settings under keys that start with SankeyFavPrefix.
  // Neither is ever copied into the sections of the charts on screen (CopySection). CGH 2026-11-28
  FavKindKey = 'FavKind';
  fkResults = 0;
  fkSankey = 1;
  fkDecomposition = 2; // a Decomposition report with its settings (CGH 2026-11-28)
  fkMACC = 3; // a MACC report with its settings (CGH 2026-11-28)
  fkSummary = 4; // the Cost-Benefit summary (or another summary report) with its settings
  fkAffordability = 5; // the Affordability report with its settings
  fkBalanceChart = 6; // the Energy Balance Chart with its settings (CGH 2026-11-28)
  SankeyFavPrefix = 'SK_';
  DecompFavPrefix = 'DC_';
  MACCFavPrefix = 'MC_';
  SumFavPrefix = 'SM_';
  BalChartFavPrefix = 'BC_';
  FavPreviewFolder = 'FavoritePreviews';
  FavPreviewMarkExt = '.mark'; // beside each preview: what it was drawn from (ManageFavsForm)
  FavMapPreviewExt = '.map.png'; // the Favorites manager's preview of a favorite that is a map; a chart's is an .emf

  // values for ForExDimID
  CostDomesticID = 1;
  CostForeignID = 2;

  // CapacityDimID
  ExogCapacity = 1;
  EndogCapacity = 2;

  // ImportDimID, ExportDimID
  WithinAreaID = 1;
  BeyondAreaID = 2;

  // InputFuelTypeDimID
  FeedstockInputID = 1;
  AuxiliaryInputFromOutputsID = 2;
  AuxiliaryInputFromOtherModulesID = 3;

  // OutputsDimID
  odNetProductionID = 1;
  odCoProductID = 2;
  odProductionToMeetAuxFuelNeedsID = 3;

  MinExpErr = 1;
  MaxExpErr = 2;
  // CircularRefExpErr = 3;
  TSRefErr = 4;

  // Hard wired Fuel IDS
  ElectricityID = 1;
  NaturalGasID = 2;
  GasolineID = 3;
  NonEnergyFuelID = 0;
  HeatID = 34;
  NuclearID = 33;
  HydrogenID = 35;
  WindID = 29;
  SolarID = 30;
  HydroID = 31;
  CrudeID = 12;
  // AmbientEnergyID = 39;

  // Hard wird GHG Index
  CO2Index = 0;
  CO2BiogenicIndex = 1;
  MethaneIndex = 2;
  N2OIndex = 3;
  GHGCount = 4; // co2, ch4, n2o, so2

  // Hard wired Effect IDS
  CO2BiogenicID = 1;
  CO2ID = 2;
  N2OID = 8;
  MethaneCombustionID = 4;
  MethaneFugitiveProcessID = 251;
  CH4ID = 4;
  CarbonMonoxideID = 3;
  COID = 3;
  VOCID = 5;
  NOXID = 7;
  PM10ID = 9;
  SO2ID = 13;
  TSPID = 11;
  PM25ID = 16;
  BlackCarbonID = 18;
  OrganicCarbonID = 19;
  NH3ID = 15;
  SOXID = 14;

  SF6ID = 140; // Sulphur Hexafluoride
  CF4ID = 150; // PFC14 Perfluoromethane (CF4)
  C2F6ID = 151; // PFC116 Perfluoroethane  (C2F6)
  C3F8ID = 152; // PFC218 Perfluoropentane (C3F8)

  // Chlorofluorocarbons
  CFC11ID = 110; // CFC-11 CCL3F
  CFC12ID = 111; // CFC-12 CCL2F2
  CFC13ID = 112; // CFC-13 CCLF3

  // Hydrofluorocarbons
  HCFC21ID = 130; //
  HCFC22ID = 131; // HCFC-22 CHCLF2
  HFC23ID = 120;
  HFC32ID = 121;
  HFC41ID = 122;
  HFC134aID = 123; // CH2FCF3
  HFC152aID = 124; // CH3CHF2

  CFC113ID = 180; // CCL2FCCLF2
  CFC114ID = 181; // CCLF2CCLF2
  CFC115ID = 182; // CCLF2CF3

  Halon1301ID = 183;
  Halon1211ID = 184;
  Halon2402ID = 185;
  HFC125ID = 186;

  // Fluorinated Ethers
  HFE125ID = 187;
  HFE134ID = 188;
  HFE143aID = 189;
  HCFE235da2ID = 190;
  HFE245cb2ID = 191;
  HFE245fa2ID = 192;

  CCL4ID = 193; // Carbon Tetrachloride CCL4
  CH3BRID = 194; // Methyl Bromide CH3BR
  CH3CCL3ID = 195; // Methyl Cloroform CH3CCL3
  NF3ID = 196; // Nitrogen Trifluoride NF3

  HCFC123ID = 198; // HCFC-123  CHCL2CF3
  HCFC124ID = 199; // HCFC-124  CHCLFCF3
  HCFC141bID = 200; // HCFC-141b  CH3CCL2F
  HCFC142bID = 201; // HCFC-142b CH3CCLF2
  HCFC225caID = 202; // HCFC225-ca  CHCL2CF2CF3
  HCFC225cbID = 203; // HCFC-225cb CHCLFCF2CCLF2

  CF32CHOHID = 204; // (CF3)2CHOH
  Halon1201ID = 205; // Bromodifluoromethane Halon 1201 CHBRF2
  CF3CF2CH2OHID = 206;
  ChloroformID = 207;
  ChloromethaneID = 208; // (Methyl Chloride) CH3CL
  DibromomethaneID = 209; // CH2BR2
  Dichloromethane = 210; // (Methylene Chloride) CH2CL2
  DimethylEtherID = 211; // CH3OCH3
  HFC134ID = 212; // HFC134 C2H2F4
  HFC143ID = 213; // HFC-143 C2H3F3
  HFC152ID = 214; // HFC-152 CH2FCH2F
  HFC161ID = 215; // HFC-161 CH3CH2F
  HFC227eaID = 216; // HFC-227ea C3HF7
  HFC236eaID = 217; // HFC-236ea CHF2CHFCF3
  HFC236faID = 218; // HFC-236fa C3H2F6
  HFC245caID = 219; // HFC-245ca C3H3F5
  HFC245faID = 220; // HFC-245fa CH2F2CH2CF3
  // HFC32ID = 221; //HFC-32 CH2F2
  HFC365mfcID = 222; // HFC-365mfc CF3CH2CF2CH3
  // HFC41ID = 223; //HFC-41 CH3F
  HFC4310meeID = 225; // HFC-43-10mee CF3CHFCHFCF2CF3
  HFE347mcc3ID = 226; // HFE-347mcc3 CF3CF2CF2OCH3
  HFE356pcf3ID = 227; // HFE-356pcf3 CHF2CF2CH2OCHF2
  HFE374pc2ID = 228; // HFE-374pc2 CHF2CF2OCH2CH3
  HFE449slID = 229; // HFE-449sl (HFE-7100) C4F9OCH3
  HFE569sf2ID = 230; // HFE-569sf2 (HFE-7200) C4F9OC2H5
  HFE338pcc13ID = 231; // HFE-338pcc13 (HG-01) CHFOCFCFCHFOCFCFOCHF2
  HFE236ca12ID = 232; // HFE-236ca12 (HG-10) CHF2CHF2OCF2OCHF2
  HFE4310pccc124ID = 233; // HFE-43-10pccc124 H-Galden 1040x CHF2OCF2OC2F4OCHF2
  MethylPerfluoroisopropylEtherID = 234; // 0Methyl perfluoroisopropyl ether  (CF3)2CFOCH3
  PFC03110ID = 235; // PFC-3-1-10 Perfluorobutane C4F10
  PFC318ID = 236; // PFC-318 Perfluorocyclobutane c-C4F8
  PFC9118ID = 237; // PFC-9-1-18 Perfluorohexane C6F14
  PFC41012ID = 238; // PFC-4-1-12 Perfluoropentane C5F12
  TrifluoroethanolID = 239; // Trifluoroethanol  (CF3)CH2OH
  TrifluoroiodomethaneID = 240; // Trifluoroiodomethane CF3I
  TrifluoromethylSulphurPentafluorideID = 241; // trifluoromethyl sulphur pentafluoride SF5CF3
  HFE347pcf2ID = 242; // HFE-347pcf2 CHF2CF2OCH2CF3
  HFE356pcc3ID = 243; // HFE-356pcc3 CH3OCF2CF2CHF2
  PFPMIEID = 244; // PFPMIE CF3OCF(CF3)CF2OCF2OCF3
  PFC5114ID = 245; // PFC-5-1-14 Tetradecafluorohexane

  // indexes to array for primary GHG calculations
  primCO2ID = 0;
  primCH4ID = 1;
  primN2OID = 2;
  primOtherID = 3;

  // Hard Wired Table codes
  TEDTechDataTableID = 103;

  // Hard Wired TED Root TechIDs
  TEDALLRootID = -2;
  TEDDemandRootID = 1;
  TEDSupplyRootID = 7;
  TEDTandDRootID = 8;
  TEDPollutionControlRootID = 9;

  // ModBalDimID = 15;  Used for result var TRNModulebalanceID
  obCoproducts = 1;
  obImportsID = 2;
  obOutputsID = 3;
  obRequirementsID = 4;
  obExportsID = 5;
  obUnmetID = 6;
  vcUser = -10;

  // LoadShapeMethods
  lsSystemPeak = 0;
  lsSystemEnergy = 1;
  lsDeviceEnergy = 2;

  // Demand Cost  Methods
  DMDCostMethodActivity = 0;
  DMDCostMethodDevice = 1;
  DMDCostMethodCSE = 2;
  DMDCostMethodTotal = 3;

  // Demand Unit Capacity basis (DMDUnitCapacityOfType): the capacity is of the device's output or its input
  ucoOutput = 0;
  ucoInput = 1;

  // Auxiliary Fuel Use basis (AuxFuelPerProduced): per unit of energy consumed or produced
  auxPerConsumed = 0;
  auxPerProduced = 1;

  UseWin7Dialogs = true; // set to true to use modern UI

  fpCarbon = 1;
  fpSulfur = 2;
  fpNitrogen = 3;
  fpAsh = 4;
  fpMethane = 5;
  fpMoisture = 6;
  fpEnergy = 7;
  fpNetGrossRatio = 8;
  fpDensity = 9;
  fpFractionOxidized = 10;
  fpSulfurRetention = 11;
  fpCarbonStored = 12;

  // Function Parameter Types
  ptAny = 0;
  ptBranchVarRef = 1;
  ptTimeSeries = 2;
  ptString = 3;
  ptTimeSlice = 4;
  ptFuel = 5;
  ptYearlyShape = 6;
  ptYear = 7;
  ptEnergyUnit = 9;
  ptMVEUnit = 10;
  ptFileName = 11;
  ptRangeName = 12;
  ptEffect = 13;
  ptScenario = 14;
  ptRegion = 15;
  ptRegionFunction = 16;
  ptYearMode = 17;
  ptRegionMode = 18;
  ptTag = 19;
  ptChangeInParams = 20;
  ptDisease = 21;
  ptDiseaseStat = 22;
  ptEmissionMapping = 23;
  ptSolver = 24;
  ptModule = 25;
  ptBillingPeriod = 26;
  ptBoolean = 27;
  ptSeason = 28;
  ptDay = 29;
  ptHour = 30;

  // AVChartTypes
  AVTimeSlice = 0;
  AVYearAndTimeSlice = 1;
  AVYearlyMean = 2;
  AVYearlyMax = 3;
  AVYearlyMin = 4;
  AVTimeSliceGroupMean = 5;
  AVTimeSliceGroupMax = 6;
  AVTimeSliceGroupMin = 7;
  AVYearandTimeSliceGroupMean = 8;
  AVYearandTimeSliceGroupMax = 9;
  AVYearandTimeSliceGroupMin = 10;

  // BackupMode
  verBackupAll = 1;
  VerBackupNamed = 2;
  VerBackupNone = 3;

  ExcelCellOK = 0;
  ExcelCellEmpty = 1;
  ExcelCellError = 2;
  ExcelCellText = 3;

  cblue = clSkyBlue;
  cgreen = clMoneyGreen;
  cyellow = $00CCFFFF;
  corange = $004080FF;
  cpurple = $00FFCCFF;
  cgray = $00F0F0F0; // clSilver;
  cpink = $00D9D9FF;

  // UserVarBranchTypes
  uvcAllDemand = 1;
  uvcDemandCategories = 101;
  uvcDemandTechnologies = 104;
  uvcDemandAggregateIntensity = 108;
  uvcAllTransformation = 2;
  uvcTransformationModules = 102;
  uvcTransformationProcesses = 103;
  uvcTransformationOutputs = 107;
  uvcResources = 15;
  uvcEnvironment = 34;
  uvcStockChanges = 25;
  uvcStatDiffs = 24;
  uvcIndicators = 38;
  uvcNonEnergyEffects = 27;
  uvcNonEnergyCategories = 26;
  uvcKeyAssumptions = 10;
  uvcAll = -2;

  { Table Names for NexusDB
    # A context-local temporary table is defined by prefixing the table name with a single pound symbol.
    Context-local temporary tables are visible only in the execution block where they are created, and
    are automatically dropped when the execution block terminates. Context-local temporary tables cannot
    be restructured if they contain data.

    ## A session-local temporary table is defined by prefixing the table name with two pound symbols.
    Session-local temporary tables are visible to all processes that are executed in the context of
    the session and database object that created them, and are automatically dropped when the session
    terminates.

    ### A global temporary table is defined by prefixing the table name with three pound symbols.
    Global temporary tables are visible to all sessions accessing the server,
    and stay in memory on the server until explicitly dropped or the server shuts down.
  }

  BatchTableName = 'BatchTable';
  SumBatchTableName = '##SumBatchTable';
  BatchTableGName = '##BatchTableGraph';
  BatchTableG2Name = '##BatchTableGraph2';
  BatchTableAvoidedName = '##BatchTableAvoided';
  EbalBatchTableName = '##EBalBatchTable';
  MemGridTableName = '##GridTable';
  TempGraphTable = '##TempGraphTable';
  DPTable = 'DeviceBranchTable';

const
  // Special Pseudo VariableIDs for GWPs
  ESecGWP20 = -990;
  ESecGWP100 = -991;
  ESecGWP500 = -992;
  ESecCAPs = -993;
  ESecDirectIndirectGWP100 = -994;
  ESecIndirectGWP100 = -995;
  EExtractCaps = -996;
  EExtractGWP20 = -997;
  EExtractGWP100 = -998;
  EExtractGWP500 = -999;

  // Optimization Models
  optOSEMOSYS = 1; // no longer supported
  optNEMO = 2;

  // Optimization Solvers
  lpsGLPK = 4;
  lpsCPLEX = 5;
  lpsGurobi = 6;
  lpsCBC = 7;
  lpsMOSEK = 8;
  lpsXPress = 9;
  lpsHIGHS = 10;

  // Modelsolver combinations
  // yes/1 = nemo + fastest
  mosoNemoGLPK = 4;
  mosoNemoCPLEX = 5;
  mosoNemoGUROBI = 6;
  mosoNemoCBC = 7;
  mosoNemoMOSEK = 8;
  mosoNemoXpress = 9;
  mosoNemoHighs = 10;

  // Font stuff
  MinFontSize = 5; // stupidly small but would be OK for seeing overviews.
  MaxFontSize = 40;

  // DecimalsStuff
  MaxDecimals = 12;

  scpAuto = 0;
  scpAlways = 1;
  scpNever = 2;

  // Chart Drawing Methods
  cdmGDIPlus = 0;
  cdmStandard = 1;

  catNone = 3;
  catAvoided = 1;
  catWedge = 2;
  catDifference = 0;

  wmTSWizard = 0;
  wmGrowth = 1;
  wmFunction = 2;
  wmBranchVar = 3;
  wmEndYearValue = 4;
  wmVaryWizard = 5; // the Vary Wizard (VaryWizardForm), stage 6 of stochastic modeling

  // Favorite Views
  fvChart = 0;
  fvTable = 1;
  fvSplit = 2;

  SEILongStr = 'Stockholm Environment Institute';
  LEAPAreasDir = 'LEAP Areas';
  AreaManifestFN = 'Manifest.txt';

  TheRegKey2020 = '\Software\' + SEILongStr + '\LEAP2020';
  TheRegKey = '\Software\' + SEILongStr + '\LEAP2024';

  // SendEmailUsing Method

  seSMTP = 0;
  seMAPI = 1;

  // Excel Range Val Types
  vtDouble = 0;
  vtYear = 1;
  vtTimeSlice = 2;

  // CustDialogImages
  cdiInformation = 69;
  cdiWarning = 70;
  cdiError = 158;
  cdiQuestion = 63;
  cdiOK = 61;
  cdiHelp = 62;
  cdiRefresh = 66;

  // Expression Functions Param Types
  eptValue = 0; // Any value
  eptString = 1; // a string
  eptVariable = 2;
  eptResult = 3;
  eptTED = 4;
  eptScenario = 5;
  eptRegion = 6;
  eptRegionGroup = 7; // not used yet
  eptTimeSlice = 8;
  eptTimeSliceGroup1 = 9; // seasons
  eptYearlyShape = 10;
  eptTag = 11;
  eptYear = 12; // a value that has to be a year
  eptEmissionMapping = 13;
  eptTimeSliceGroup2 = 14; // daily groupings
  eptTimeSliceGroup3 = 15; // hourly groupings
  eptModule = 16;

  // GridNormVal = 1; //10000; // This is arbitrary but this make for nicer looking B&W TIF maps

  alemNoneID = -99; // causes none of the emissions to be allocated to grids
  alemEvenID = -88; // causes emissions to be allocated evenly among all grid squares
  alemPointSourceID = -77; // allocates emissions to a point source (Lat/Long/elevation)
  alemEvenIfDVID = -66; // allocate evenly but only if input grid had a data value

  RegResultDefinitiveName = 'Definitive';
  DiscrepanciesName = 'Discrepancies';
  RegResultTemplateName = 'RegressionResults';
  RegResultFileName = RegResultTemplateName + '.nx1';
  RegInfoFileName = 'RegressionInfo.txt';

  // The embedded web server (Sankey diagrams) listens here, and the browser is
  // pointed here. Explicitly the IPv4 loopback address, for two reasons.
  //
  // TIdHTTPServer with an empty Bindings collection binds INADDR_ANY -- every
  // interface, 0.0.0.0 -- which is what raises the Windows Firewall prompt on
  // first run. Binding loopback only removes the prompt and stops LEAP
  // listening on the network, which it never had any reason to do.
  //
  // And '127.0.0.1' rather than 'localhost' because Windows usually resolves
  // localhost to ::1 first. That was harmless while the server answered on
  // every interface; against an IPv4-only binding it would leave the browser
  // connecting to a port nothing is listening on. CGH 2026-08-13
  WebServerHost = '127.0.0.1';
  ScenarioEffectsFileName = 'ScenarioEffects.nx1';

  // WORK-FOLDER-ONLY TABLES. Both are scratch, and both used to be carried
  // between the area and the work folder by the blanket '*.nx1' copies at open
  // and save -- 5.7 MB of Freedonia's 14.8 MB of tables, moved twice a session
  // for nothing.
  //
  // RegressionResults is the regression harness's output. It is EmptyTable'd
  // before it is filled, and every reader takes either the freshly built
  // work-folder copy or the copies under <area>\_RegressionTests -- so the copy
  // in the area root was read by nobody. Seeded from _DefaultNX when needed.
  //
  // ScenarioEffects is TEDEffects with the GWP columns overwritten from the
  // dictionary for the area's IPCC assessment setting, rewritten row by row by
  // ApplyGWPs every time it is used, and not read at all when that setting is 0.
  // Rebuilt in the work folder from TEDEffects when needed.
  //
  // Both are now deleted from the area folder on save. Data sets are not meant
  // to open in older LEAP versions (the dictionary upgrades forward only), so
  // their absence there costs nothing. CGH 2026-08-13
  WorkOnlyTableFiles = RegResultFileName + ';' + ScenarioEffectsFileName;

  suvAll = 0;
  suvNoIntermediateVars = 1;
  suvNone = 2;
  UserVarsToShowID = 2300;
  AutoCalcOverviewsID = 2301;

  ProcessStrandedCostScaleID = 2303;
  TagPanelVisibleID = 2304;
  AreaScaleID = 2307; // 0:national, 1:subnational, 2: multinational, 3: global
  AreaCountryIDID = 2308;
  AreaCountryNameID = 2309;

  DMDFirstSalesYearID = 2310; // First year when sales data used in stock turnover calc
  DMDScrappageID = 2311; // Vehicles scrapped early in a certain year
  DMDScrappageHandlingID = 2312; // Vehicles scrapped early in a certain year
  DMDScrappageScaleID = 2313;
  DMDMaxScrappageFractionID = 2314;
  DMDPercentScrappedReplacedID = 2370;

  LastDiscrepSavedID = 2371;
  ModuleUseAdditionSizeMIPID = 2373;
  KeepIntermediateResultsID = 2315;
  NonEnergyCostID = 2316;
  NonEnergyCostScaleID = 2317;
  NonEnergyCostUnitID = 2318;
  SaveAfterEachScenarioID = 2319;
  AutoRefreshResultsID = 2320;
  AllowNonZeroImportExportFractionID = 2321;

  ShowAdditionalScenariosID = 2322;
  KPFilterGroupID = 2323;
  KPImportanceFilterID = 2324;

  DefaultIPCCAssessmentID = 2325;
  DefaultIPCCAssessmentEditedID = 2326;
  IPCCGWPsID = 2327;
  ShowComplexPollutantsID = 2328;

  // ScappageMethods
  scmOldestFirst = 1;
  scmProportional = 2;

  // Key Param Control Types
  kpctTrackBar = 0;
  kpctSpinner = 1;
  kpctCombo = 2;

  // Efficiency Method

  efmEfficiency = 0;
  efmLosses = 1;
  efmHeatRate = 2;

  // Transformation Variable O&M cost basis (MDataLVarOMCostPerOutput): per unit of energy output, input or lost
  vomPerEnergyOutput = 0;
  vomPerEnergyInput = 1;
  vomPerEnergyLost = 2;

  ascNational = 0;
  ascSubnational = 1;
  ascMultinational = 2;
  ascGlobal = 3;
  ascUndefinedScale = 4;

  // Lifecycle methods
  MethExpo = 0;
  MethData = 1;
  MethLinear = 2;
  MethGrowth = 3;

  // Branch Wizard Modes
  bwmProp = 0;
  bwmAddSibling = 2;
  bwmAddChild = 3;

  HistShapeName = 'histshape456321';
  ProjShapeName = 'projshape456321';
  DivideShapeName = 'divideshape456321';

  // gl.IndianScaling
  IndianOff = 0;
  IndianAlso = 1;
  IndianInstead = 2;

  // Key Parameter Grouping Constants
  kpgAll = -1;
  kpgNotGrouped = 0;

  EffUsedInArea = -3;
  EffAll = -2;
  EffGWP = -1;

  // Scripts
  slBasic = 0;
  slJScript = 1;
  slPython = 2;
  slOther = 5;

  scrlangVBS = 'VBScript';
  scrlangJS = 'JScript';
  scrlangPython = 'Python';

  scrLangInvalidID = -1;

  scrlangVBSID = slBasic;
  scrlangJSID = slJScript;
  scrlangPythonID = slPython;

  scrLang: array [0 .. 2] of string = (scrlangVBS, scrlangJS, scrlangPython);
  scrFileExt: array [0 .. 2] of string = ('.vbs;.vbe', '.js;.jse', '.py;.pys');
  scrEngineURL: array [0 .. 2] of string = ('', '', 'https://www.python.org');

  tpAdd = 1;
  tpAddAlways = 2;
  tpReplace = 3;
  tpReplaceAlways = 4;
  tpCancel = 5;

  IntFloatMask = '{{{#[#][#]{{;.###*[;.###]},*#}[;,*#]},;,#*#}[E[[+,-]#[#][#]]],({{#[#][#]{{;.###*[;.###]},*#}[;,*#]},;,#*#}[E[[+,-]#[#][#]]]),[-]{{#[#][#]{{;.###*[;.###]},*#}[;,*#]},;,#*#}[E[[+,-]#[#][#]]]}';
  EngFloatMask = '{{{#[#][#]{{;,###*[;,###]},*#}[.*#]},.#*#}[E[[+,-]#[#][#]]],({{#[#][#]{{;,###*[;,###]},*#}[.*#]},.#*#}[E[[+,-]#[#][#]]]),[-]{{#[#][#]{{;,###*[;,###]},*#}[.*#]},.#*#}[E[[+,-]#[#][#]]]}';

  // rep . with T (for thou)
  // rep , with D for dec
  UniversalFloatMask = '{{{#[#][#]{{;T###*[;T###]},*#}[;D*#]},;,#*#}[E[[+,-]#[#][#]]],({{#[#][#]{{;T###*[;T###]},*#}[;D*#]},;,#*#}[E[[+,-]#[#][#]]]),[-]{{#[#][#]{{;T###*[;T###]},*#}[;D*#]},;D#*#}[E[[+,-]#[#][#]]]}';

  OSWin = 1;
  OSMac = 2;
  OSLinux = 3;
  OSIOS = 4;
  OSConsole = 5;

  // Fuel Types
  FossilFuelType = 0; // coal oil gas
  RenewableFuelType = 1;
  BiomassFuelType = 2;
  SecondaryFuelType = 3;
  ElectricityFuelType = 4; // elec
  NonEnergyFuelType = 5;
  WoodFuelType = 6;
  CoalFuelType = 7;
  OilProductsFuelType = 8;
  NaturalGasFuelType = 9;
  NuclearFuelType = 10;
  HydroFuelType = 11;
  WindFuelType = 12;
  SolarFuelType = 13;
  H2BlueFuelType = 14;
  H2GreenFuelType = 15;
  CrudeOilFuelType = 16;
  WaveFuelType = 17;
  GeothermalFuelType = 18;

  FossilResourceTypes = [FossilFuelType, CoalFuelType, CrudeOilFuelType, NaturalGasFuelType, NuclearFuelType];
  RenewableResourceTypes = [RenewableFuelType, HydroFuelType, WindFuelType, SolarFuelType, WaveFuelType, GeothermalFuelType];
  BiomassResourceTypes = [BiomassFuelType, WoodFuelType];
  ResourceFuelTypes = FossilResourceTypes + RenewableResourceTypes + BiomassResourceTypes;
  SecondaryFuelTypes = [SecondaryFuelType, ElectricityFuelType, OilProductsFuelType, H2BlueFuelType, H2GreenFuelType];
  NonEnergyFuelTypes = [NonEnergyFuelType];

  // Unit Combo DispMode
  UCDMName = 0;
  UCDMAbbrev = 1;
  UCDMBoth = 2;

  // Lookup Interp Methods, e.g., Lookup(X, Linear, X1, Y1, X2, Y2, ..., Xn, Yn)
  lumLINEAR = 1; // linear interp between values of Xi
  lumSTEP = 2; // step fn
  lumERR = -1; // Error

  // Wood Management Practices
  wmpOtherForestry = 0;
  wmpWoodlot = 1;

  // Shortfall Rule
  sfrImport = 0; // Import to Meet Shortfall
  sfrUnmet = 1; // Requirements Remain Unmet

  // Surplus Rule
  sprExport = 0; // Surplus Exported
  sprWaste = 1; // Surplus Wasted
  sprEarlierModule = 2; // Make Surplus Aavailable to Earlier Modules

  // OutputUsageRuleID
  puoDomestic = 0; // Domestic Requirements
  puoExport = 1; // Exports
  puoEqual = 2; // Equal priority

  // Unmet Requirements
  RQMImports = 1;
  RQMUnmet = 0;
  RQMUpstream = 2;

  // LEAP Chart Types CO.ChartType
  lctBar = 0;
  lctArea = 1;
  lctPie = 2;
  lctLine = 3;
  lctHorizBar = 4;
  lctRadar = 5;
  lctPoint = 6;
  lctMapGradient = 7;
  lctMapBar = 8;
  lctMapPie = 9;
  lctNone = 10;
  lctMapGrid = 11;
  lctTreeMap = 12;
  // Stochastic charts (CGH 2026-10-26): Fan = percentile bands over the years around the median;
  // BoxPlot = a box from the 25th to the 75th percentile with whiskers at the 5th and 95th and the
  // median, per X value; Histogram and Cumulative = the distribution of a result over the kept runs.
  lctFan = 13;
  lctBoxPlot = 14;
  lctHistogram = 15;
  lctCumulative = 16;
  StochasticCharts = [lctFan, lctBoxPlot, lctHistogram, lctCumulative];

  MapSaveWidth = 3000;
  MapCharts = [lctMapGradient, lctMapPie, lctMapBar, lctMapGrid];
  NormalCharts = [lctBar, lctArea, lctPie, lctLine, lctHorizBar, lctRadar, lctPoint, lctTreeMap, lctFan, lctBoxPlot, lctHistogram, lctCumulative];

//  VBSIBCCheckUp = 'IBCCheckUp.vbs';
//  VBSIBCBeforeCalc = 'IBCBeforeCalc.vbs';
//  VBSIBCAfterCalc = 'IBCAfterCalc.vbs';
//  VBSIBCAfterScenario = 'IBCAfterScenario.vbs';

  spScnNone = 0;
  spScnBasicParams = 1;
  spScnRegions = 2;
  spScnFuels = 3;
  spScnScenarios = 4;
  spScnUnits = 5;
  spScnTags = 6;
  spScnLandTypes = 7;
  spScnTimeSlices = 8;
  spScnYearlyShapes = 9;
  spScnEffects = 10;
  spScnLifeCycles = 11;
  // Not a screen: LEAP asks to install IBC (ibc.exe missing, or not the version LEAP needs)
  // and installs it as an update installs (2026-10-22, HandleLPException, Mainfrm.OfferIBC).
  spScnInstallIBC = 12;
  // Likewise NEMO (not installed, or not usable): LEAP asks to install it (2026-10-24,
  // HandleLPException, Mainfrm.OfferNEMO).
  spScnInstallNEMO = 13;

  ciPCT = 0;
  ciAbs = 1;
  ciRatio = 2;
  ciGrowth = 3;
  ciAnnAvg = 4;

  // Diseases
  COPDID = 1;
  ALRIID = 2;
  STROKEID = 3;
  LCID = 4;
  IHDID = 5;
  CardiopulmonaryDiseaseID = 6;
  RespiratoryDiseaseID = 7;

  AllDiseasesID = -1;

  // Ages for Diseases
  ValidDiseaseAges = [25, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80];
  ValidAgeStr = '25, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75, and 80';
  DiseaseAge: array [0 .. 11] of Integer = (25, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80);
  PMPoints: array [0 .. 12] of Integer = (0, 5, 10, 25, 50, 100, 300, 500, 1000, 5000, 10000, 55000, 100000);

  EmMappingFns: Array [0 .. 3] of Integer = (316, 317, 318, 319);

  // DiseaseStats
  dsMean = -1;
  dsVariance = -3;
  dsMedian = -4;
  dsStandardDeviation = -2;
  dsMaximum = -5;
  dsMinimum = -6;
  dsObservations = -7;
  dsGeometricMean = -8;
  dsHarmonicMean = -9;

  // gender
  gFemaleID = 0;
  gMaleID = 1;

  cdFinalizeID = -666;
  cdInitMapsID = -677;
  cdInitializingID = -688;

  // Tile Server IDs
  tsNone = -1;
  tsImage = -2; // a static image
  tsCountries = -3; // country outlines drawn from a world shape file in the maps folder (results maps only)
  // Custom MapWinGIS tile providers, ProviderCustom + 1 on, registered on the map from LEAP's
  // own list (LEAPUtil InitTileServers; 2026-10-25): Esri's World Imagery (satellite),
  // OpenTopoMap, and CARTO's light, dark and Voyager street maps.
  tsEsriImagery = 1025;
  tsOpenTopoMap = 1026;
  tsCartoLight = 1027;
  tsCartoDark = 1028;
  tsCartoVoyager = 1029;
  tsOpenStreetMap = 0;
  tsGoogleMaps = 6;
  tsBingMaps = 3;
  tsBingHybrid = 5;

  // Grid Break Modes
  gbmLinear = 0;
  gbmLogarithmic = 1;
  gbmExponential = 2;
  gbmEqualCount = 3;

  // Map Max size
{$IFDEF WIN64}
  MaxMapRows = 400;
  MaxMapCols = 400;
{$ELSE}
  MaxMapRows = 50;
  MaxMapCols = 50;
{$ENDIF}
  // Extra MapExtents
  keEurope = -1; // Lat: 74.494 Long -27.094
  keAsia = -2;
  keSouthAsia = -3;
  keSouthEastAsia = -4;
  keAfrica = -5;
  keNorthAmerica = -6;
  keSouthAmerica = -7;
  keLatinAmerica = -8;
  keEastAsia = -9;
  keOceania = -10;
  keAsean = -11;
  keAPEC = -12;
  keMiddleEast = -13;
  keMENA = -14;
  keWestAfrica = -15;
  keSubSaharanAfrica = -16;
  keScandinavia = -17;
  keMERCOSUR = -18;
  keCentralEurope = -19;
  keCentralAsia = -20;
  keCaribbean = -21;

  mwCtrlKey = 2;
  mwShiftKey = 1;

  MapgridExtension = 'TIF';
  MapGridFileType = 'GTIFF';
  MapGridFileTypeID = $00000003;

  MyBlockReadSize = 1 * 1024 * 1024; // 1MB

  // 0 OK, -3 not found, -1 plugin not found, -2 plugin too old
  SolverStatusOK = 0;
  SolverMissing = -3;
  SolverPluginMissing = -1;
  SolverPluginTooOld = -2;
  SolverNOTSupported = -4;
  SolverWrongVersion = -5;
  SolverPluginTooNew = -6;
  // Minimum JuliaPackage Versions

  MinPackageVerNEMO = 2.00;
  MaxPackageVerNEMO = 2.99;
  MinNEMOVer = 2.00;
  LatestNEMOVer = 2.6;

  MinPackageVerSQLite = 1.03;
  MaxPackageVerSQLite = 99;

  MinPackageVerGurobi = 0.1;
  MaxPackageVerGurobi = 99;

  MinPackageVerCPLEX = 0.510;
  MaxPackageVerCPLEX = 99;

  MinPackageVerCBC = 0.630;
  MaxPackageVerCBC = 99;

  MinPackageVerJUMP = 0.186;
  MaxPackageVerJUMP = 99;

  MinPackageVerGLPK = 0.10;
  MaxPackageVerGLPK = 99;

  MinPackageVerMOSEK = 0.98;
  MaxPackageVerMOSEK = 99;

  MinPackageVerHIGHS = 1.14;
  MaxPackageVerHIGHS = 99;

  MinPackageVerXPress = 0.12;
  MaxPackageVerXpress = 99;

  GLPKVersion = '4.65';

  // Technology types for optimization
  ttProc = 0;
  ttFuel = 1;
  ttRegion = 2;
  ttUnserved = 3;
  ttTimeSlice = 4;
  ttStorage = 5;
  ttDemand = 6;
  ttTransmissionLine = 7;
  ttTransmissionNode = 8;

  // Event Types
  evtNone = 0;
  evtError = -1;
  evtFileName = 1;
  evtEmail = 2;
  evtSMS = 3;
  evtMessage = 4;
  evtWarning = 5;
  MaxActionsPerEvent = 4;

  // Special String Ref Constants
  strefBranch = -100;
  strefParent = -101;
  strefGrandParent = -102;
  strefArea = -103;
  strefScenario = -104;
  strefRegion = -105;
  strefScenarioAbbrev = -106;
  strefRegionAbbrev = -107;

  mlTabsSingleLine = 0;
  mlTabsMultiLine = 1;
  mlTabsNone = 2;
  mlTabsMultiLineFixed = 3; // multiline, but a click does not rearrange the rows. CGH 2026-08-21



  // TimeSliceSetupConstants

  // Level 1
  tscYear = 1;
  tsc2Seasons = 2;
  tsc4Seasons = 3;
  tsc4Quarters = 4;
  tsc12Months = 5;
  tsc53Weeks = 6;
  tsc365Days = 7;
  tsc8760Hours = 8;

  // Level 2 = weekly detail
  tscNoWeekly = 11; // ie nothing about weeks - just go with seaonal info
  tscWeekdayWeekend = 12;
  tscWeekdaySatSun = 13;
  tscSevenDays = 14;

  // Level 3 - daily detail
  tscNoHourly = 21; // nothing about days just go with prev level
  tsc2HourlyPeriods = 22;
  tsc24Hours = 23;
  tsc4HourlyPeriods = 24;
  tsc12TwoHourlyPeriods = 25;
  tsc8ThreeHourlyPeriods = 26;
  tsc6FourHourlyPeriods = 27;
  tsc4SixHourlyPeriods = 28;
  tsc2TwelveHourlyPeriods = 29;

  // WeekendDef
  wendSatSun = 0;
  wendFriSat = 1;
  wendSun = 2;
  wendSat = 3;

  TwoDayPeriodStartHour1ID = 2375;
  TwoDayPeriodStartHour2ID = 2376;
  TwoDayPeriod1NameID = 2405;
  TwoDayPeriod2NameID = 2406;
  WeekEndDefID = 2377;

  TwoSeasonsS1MonthID = 2378;
  TwoSeasonsS2MonthID = 2379;
  TwoSeasonsS1DayID = 2380;
  TwoSeasonsS2DayID = 2381;
  TwoSeasonsS1NameID = 2382;
  TwoSeasonsS2NameID = 2383;

  FourSeasonsS1MonthID = 2384;
  FourSeasonsS2MonthID = 2385;
  FourSeasonsS3MonthID = 2386;
  FourSeasonsS4MonthID = 2387;
  FourSeasonsS1DayID = 2388;
  FourSeasonsS2DayID = 2389;
  FourSeasonsS3DayID = 2390;
  FourSeasonsS4DayID = 2391;
  FourSeasonsS1NameID = 2392;
  FourSeasonsS2NameID = 2393;
  FourSeasonsS3NameID = 2394;
  FourSeasonsS4NameID = 2395;
  FirstTSDayID = 2396;

  FourDayPeriod1NameID = 2397;
  FourDayPeriod2NameID = 2398;
  FourDayPeriod3NameID = 2399;
  FourDayPeriod4NameID = 2400;

  FourDayPeriodStartHour1ID = 2401;
  FourDayPeriodStartHour2ID = 2402;
  FourDayPeriodStartHour3ID = 2403;
  FourDayPeriodStartHour4ID = 2404;

  TimeSeriesGroup0ID = 2407; // the type of seasonal grouping -> gl.TSConfigArray[0]
  TimeSeriesGroup1ID = 2408; // the type of daily grouping -> gl.TSConfigArray[1]
  TimeSeriesGroup2ID = 2409; // the type of hourly grouping -> gl.TSConfigArray[2]

  NEMOCompatibleTSConfigID = 2422;

  CustomIconID = 2417; // Index of a custom icon for a branch -1 is none.

  // storage variables (for processes) - also uses all the capacity and efficiency variables
  IsStorageProcessID = 2410; // static

  IBCDefaultRelativeRiskFunctionID = 2426;
  IBCDefaultPMScalingID = 2428;
  IBCOzoneID = 2427;
  IBCDefaultECLIPSEScenario = 2640;

  // Days of week
  dowMonday = 1;
  dowTuesday = 2;
  dowWednesday = 3;
  dowThursday = 4;
  dowFriday = 5;
  dowSaturday = 6;
  dowSunday = 7;

  // LoadShape SeriesConfig
  lsConfigWholeYear = 0;
  lsConfigSeason = 1;
  lsConfigWeek = 2;
  lsConfigDay = 3;

  // Modes of Operation
  Mode_Generation = 1;
  Mode_Storage = 2;

  // SummaryReportTypes
  srtGeneral = 0;
  srtDecomposition = 1;
  srtCostBen = 2;
  srtMACCCurve = 3;
  srtAffordability = 4;

  CostBenReportID = 0;
  AffordabilityReportID = -1;

  // DecompReportTypes
  dcmpWaterFall = 0;
  dcmpBarChart = 1;

  // ExportBranchSettings
  xbSelected = 0;
  xbSelectedAndBelow = 1;
  xbAll = 2;

  // Area Edit Modes
  emUndefined = 0;
  emReadWrite = 1;
  emReadOnly = 2;

  trnOpMult = 0;
  trnOpAdd = 1;
  trnOpSubtract = 2;
  trnOpDivide = 3;

  // UsePosition Constants for forms
  upNone = -1;
  upDesigned = 0;
  upRelative = 1;
  upCentered = 2;

  // ExportTypes
  exptypeExpressions = 0;
  exptypeDefault = 1;
  exptypeAll = 2;
  exptypeTwo = 3;
  exptypeFive = 4;
  exptypeTen = 5;

  // ExportInheritType
  expinhScenarioSpecific = 0;
  expinhAll = 1;
  expinhInherited = 2;

  // IBC RRVFunction
  IBCrrFunction2010 = 0;
  IBCrrFunction2015 = 1;
  IBCrrFunction2019 = 2;
  IBCrrFunction2021 = 3;
  // The functions LEAP offers. 2019 and 2021 wait for mean relative-risk curves, which the indoor
  // air pollution calculation needs: when they exist, add them here (and to the Settings list).
  IBCrrFunctionsOffered = [IBCrrFunction2010, IBCrrFunction2015];
  IBCrrFunctionLastOffered = IBCrrFunction2015;

  //IBCEclipse Scenarios
  IBCScenarioEclipse5 = 5;
  IBCScenarioEclipse6 = 6;


  // IBC PMScaling
  IBCpmScalingNone = 0;
  IBCpmScalingVanDonkelaar = 1;
  IBCpmScalingShaddick = 2;    //not yet/ever supported

  ScriptModeNever = 0;
  ScriptModeSEIOnly = 1;
  ScriptModeOnlySignedAndApproved = 2;
  ScriptModeOnlyApproved = 3;
  ScriptModeAll = 4;

  // SEI re-signed its scripts under a new certificate in 2026 and this constant
  // was never updated -- so on a default install (NewScriptSecurityMode = 1,
  // ScriptModeSEIOnly) every IBC hook failed the publisher match with
  // '"IBCBeforeCalc.vbs" not signed by SEI. Publisher is: "Stockholm
  // Environment Institute US".' Both certificates are live in the field
  // (Functions.vbs still carries the old CN, the IBC*.vbs hooks the new one),
  // so BOTH names must be accepted until every shipped script is re-signed.
  // Name-string matching is the trust model that already existed; pinning
  // thumbprints instead is a deliberate upgrade for another day.
  ScriptPublisherSEI = 'STOCKHOLM ENVIRONMENT INSTITUTE U.S., INC.';
  ScriptPublisherSEIAlt = 'Stockholm Environment Institute US';

  phOK = 0;
  phBadResponse = 1;
  phException = 3;
  phLicenseValid = 4;
  phLicenseInvalid = 5;
  phLicenseExpired = 6;

  cuUpToDate = 0;
  cuNeedsUpdate = 1;
  cuError = 2;

  // Results Region Grouping
  rgNone = 0;
  rgGroups = 1;
  rgRegionsinGroups = 2;

  // Results Fuel Grouping
  fgNone = 0;
  fgGroups = 1;
  fgFuelsinGroups = 2;

  InsufCapLEAPError = 0;
  InsufCapLEAPWarning = 1;
  InsufCapSolverError = 2; // dont write unserved - causes error to appear in solver.

  // Constants for copying data set names
  wmCopyToSet = 1;
  wmCopyFromSet = 2;

  tstatNotFinished = 0;
  tstatError = 1;
  tstatUnknown = 2;
  tstatOK = 3;
  tstatTimedOut = 4;
  TranslateBatchSize = 100;
  TranslateTimeOutMS = 50000;

  // GoogleMapsAPIKey and GoogleAPIKey moved to unit LEAPSecrets (build-time injected). See LEAPSecrets.pas.
  GoogleTranslateServiceEndPoint = 'https://translate.googleapis.com'; // not really needed

  ptyLocal = 0;
  ptyUNC = 1;
  ptyInternet = 2;

  billMonthly = 0;
  billQuarterly = 1;
  billAnnually = 2;

  YearlyShapeOther = -1; // other/manual data
  YearlyShapeFlat = -2;
  YearlyShapeDefault = -3;
  YearlyShapeFromDemand = -4;
  YearlyShapeNone = -5; // flat/energy type
  YearlyShapeEqualEnergy = -6; // flat/energy type

  // old constants used for system load shape variable..
  SystemYearlyShapeAllFuels = 0;
  SystemYearlyShapeElecOnly = 1;
  SystemYearlyShapeElecGasHeatOnly = 2;
  SystemYearlyShapeAllAffordabilityFuels = 3;
  // new constants for system load shape variable
  sLoadShapesAll = 0;
  sLoadShapesSelected = 1;

  // TimeSliceDisplayFormat
  tsdfNames = 0;
  tsdfHours = 1;

  // TagTypes (for use in UserVarTags table)
  tgtUserVar = 0;
  tgtYearlyShape = 1;
  tgtLifecyleProfile = 2;
  tgtFuel = 3;

  // Optimization Supply TechTypes
  OptStDomesticProdn = 1;
  OptStImports = 2;

  DSOptDevicesPerActivity = 2;
  DSOptCapacityPerDevice = 3;

  // BranchImageIndexes
  BIICategory = 0;
  BIIOpencategory = 1;
  BIIGreenCategory = 2;
  BIIOpenGreencategory = 3;
  BIIRedCategory = 4;
  BIIOpenRedcategory = 5;
  BIITechnology = 6;
  BIIRedTechnology = 7;
  BIIGreenTechnology = 8;
  BIITransport = 9;
  BIIOtherStock = 10;
  BIIKeyAssumption = 11;
  BIIIndicator = 12;
  BIIPollution = 13;
  BIIPollutionCO2 = 14;
  BIIBattery = 15;
  BIILandType = 16;
  BIIRegionalImport = 17;
  BIILoadShape = 18;
  BIINode = 19;
  BIILine = 20;
  BIIFuel = 21;

  BIIStartBookmarks = 38;

  // FuelImageIndexes
  FIIFuel = 0;
  FIIElectricity = 1;
  FIICoal = 2;
  FIIOil = 3;
  FIINatGas = 4;
  FIINuclear = 5;
  FIIHydro = 6;
  FIIWind = 7;
  FIISolar = 8;
  FIIBiomass = 9;
  FIIGreen = 10;
  FIINonEnergy = 11;
  FIIH2Blue = 12;
  FIIH2Green = 13;
  FIICrude = 14;
  FIIWave = 15;
  FIIGeothermal = 16;

  tbSmallSize = 20; // s
  tbMediumSize = 32; // m
  tbLargeSize = 40; // l
  tbExtraLargeSize = 48; // xl
  tb2XLSize = 64; // 2xl

  // Colors used in Table
  LSubColor1 = $00D6E9D6; // Green;
  LSubColor2 = $00FAEDE2; // blue
  LSubColor3 = $00D5FFFF; // yellow
  LSubColor4 = $00C4D7FF; // orange
  LSubColor5 = clSilver; // Silver;
  LSubColor6 = $00E0C1FF; // purple
  LSubColorAV = $00B9B9FF; // pink

  DSubColor1 = '4D9F7D'; // Green;
  DSubColor1l = '5ebc8d';

  DSubColor2 = '3D78B2'; // blue          //
  DSubColor2l = '51a3d6';

  DSubColor3 = 'E8B564'; // yellow        //
  DSubColor3l = 'f9be75';
  DSubColor4 = 'E57F54';
  DSubColor4l = 'fc7a5d';

  DSubColor5 = '777777'; // gray
  DSubColor6 = '8A529F'; // purple
  DSubColor6l = 'ac75d1';
  DSubColorAV = 'CA4A30'; // red
  MaxTabColors = 6;
  // User variable category tabs: the LEAP 2024 palette, in light and dark mode alike. The number
  // stored for a category is its place in this list, so new colors go on the end. 4 was purple,
  // which the palette does not have: areas that used it now show red. CGH 2026-11-04
  TabColorBlue = '3D77B1';
  TabColorGreen = '4C9E7C';
  TabColorOrange = 'E47F54';
  TabColorRed = 'CA4A30';
  TabColorYellow = 'E7B464';
  TabColorDarkGray = '777777';

  AVLevel = -3;

  // Map Pin URLs
  MapPinURL24 = HTTPSLEAPWebSiteURL + '/MapPins/Red@24px.png';
  MapPinURL32 = HTTPSLEAPWebSiteURL + '/MapPins/Red@32px.png';
  MapPinURL40 = HTTPSLEAPWebSiteURL + '/MapPins/Red@40px.png';
  MapPinURL48 = HTTPSLEAPWebSiteURL + '/MapPins/Red@48px.png';
  MapPinURL64 = HTTPSLEAPWebSiteURL + '/MapPins/Red@64px.png';
  MapPinURLSVG = HTTPSLEAPWebSiteURL + '/MapPins/redpin.svg';

  // Transmission Network Sim Types
  tnstNone = 0;
  tnstDCOPFClassical = 1; // NEMO prefers DCOPF=2
  tnstDCOPF = 2;
  tnstPipeline = 3;

  // Transmission Losses Methods
  tnltEfficiency = 0;
  tnltLosses = 1;
  tnltLossesPerDistance = 2;

  // Transmission Costs Method
  tnctCostsTotal = 0;
  tnctCostsPerDistance = 1;
  tnctCostsPerCapacity = 2;

  // Networkflows
  nfNone = 0;
  nfContinuous = 1;
  nfDiscrete = 2;
  AllowedThemes: array [0 .. 7] of Integer = (0, 1, 2, 3, 4, 5, 6, 7);

  LogFnAnd = 0;
  LogFnOr = 1;
  LogFnXOr = 2;

  // Types of Functions
  ftAll = -1;
  ftTimeSeries = -2;
  ftModeling = 0;
  ftMath = 1;
  ftLogical = 2;
  ftStatistical = 3;
  ftFuels = 4;
  ftFinancial = 5;
  ftConstants = 6;

  // InsertModes
  imAfter = 1; // Sibling
  imUnder = 0; // child
  imEither = 2;

  ArgRegisterExtension = '/register_extension';
  TSC64DLLFn = 'tsc64.dll';
  // tsc64.dll stands in for Microsoft's 64-bit Script Control: its class, type library and interface
  // (also in _installer\leap.iss, which registers them for a per-user or per-machine install)
  TSC64ClassID = '{0E59F1D5-1FBE-11D0-8FF2-00A0D10038BC}';
  TSC64TypeLibID = '{0E59F1D2-1FBE-11D0-8FF2-00A0D10038BC}';
  TSC64InterfaceID = '{0E59F1D3-1FBE-11D0-8FF2-00A0D10038BC}';

  PlugInstrucfn = 'Instructions.html';
  PlugDescripFn = 'Description.html';
  PluginTagCatID = -5;

  // gl.ShowHeatMap values
  hmmNone = 0;
  hmmThirds = 1;
  hmmQuartiles = 2;
  hmmQuintiles = 3;
  hmmDeciles = 4;
  hmmPercentiles = 5; // almost continuouss

  DefaultNotesHTML = '<html><body><p>&nbsp;</p></body></html>';

  oDimRegionSet = 1; // Region
  oDimTimeSliceSet = 2; // TimeSlice
  oDimYearSet = 3; // Year
  oDimTechnologySet = 4; // Technologies - processes and supply fuels (includign storage procs)
  oDimOutputFuelSet = 5; // Outputfuel
  oDimStorageSet = 6;
  oDimModeOperationSet = 7; // ModeOfOperation
  oDimEmissionSet = 8; // Emission
  oDimProcessSet = 9; // Processes only subset of technologies
  oDimSupplySet = 10; // Supply fuels only - subset of technologies
  oDimFuelSet = 11; // Fuel
  oDimProcessAndUnservedSet = 12; // Processes only (subset of technologies)
  oDimBoundaryInstances = 13; // not used
  oDimConstraintSet = 14; // subset of emissions
  oDimExternalitySet = 15; // subset of emissions
  oDimTimeSliceGroup1Set = 16;
  oDimTimeSliceGroup2Set = 17;
  oDimTradeRouteSet = 18;
  oDimStorageTechSet = 19;
  oDimDemandTechSet = 20;
  oDimNodeSet = 21;
  oDimLineSet = 22;

  // MACCMethods
  mccRetrospective = 0;
  mccPartial = 1;

  // Series/row types
  rrAncestor = -1001;
  rrNotUsed = -1002;
  rrAvoided = -1003;
  rrHiddenWedge = -1004;
  rrNetVal = -1005;
  rrSecondVar = -1006;
  rrBtmWedge = -1007;

  // IBC core files
  CoreVerFn = 'CoreVersion.txt';
  CoreFn = 'Core.Data';
  CoreReadMeFn = 'Core Read Me.txt';

  TSLegendYears = 0;
  TSLegendBranches = 1;

  cbFilAll = -1;
  cbFilCapital = 1;
  cbFilFuel = 2;
  cbFilOM = 3;
  cbFilExternality = 4;
  cbFilUnmet = 5;
  cbFilNonEnergy = 6;
  cbFilOther = 7;

  // Composite Dimension Labels
  cdlChartandAxis = 0; //
  cdlBothOnAxis = 1;
  cdlChartandBothOnAxis = 2;

  // options for formatting region and scnario names
  NamesLong = 0;
  NamesAbbrev = 1;
  NamesBoth = 2;

  // ErrorModes
  emSilent = 0;
  emRaiseError = 1;
  emAutoError = 2;

  // ParalleNumProcs
  pNumProcsHalf = -10;
  pNumProcsOneQuarter = -15;
  pNumProcsOneThird = -20;
  pNumProcsTwoThirds = -30;
  pNumProcsThreeQuarters = -40;
  pNumProcsAll = 0;
  pNumProcsAllButOne = -1;
  pNumProcsAllButTwo = -2;
  pNumProcsAllButThree = -3;
  pNumProcsAllButFour = -4;
  pNumProcsAllButFive = -5;

  // StaticDataTypes
  sdtFuel = 1;
  sdtScale = 2;
  sdtScenario = 3;
  sdtRegion = 4;
  sdtTag = 5;
  sdtEffect = 6;
  sdtUnit = 7;
  sdtYearlyShape = 8;
  sdtLifecycleProfile = 9;
  sdtFilename = 10;
  sdtLandType = 11;
  sdtEnum = 12; // one of a fixed list of values (API only: SettingEnumTable in Auto_LEAPApplication)

  // Constants that only the LEAP program uses (licensing, activation, password handling) are in a file of their own,
  // which LEAPCalc is not built from. CGH 2026-11-26
{$IFNDEF LEAPHEADLESS}
{$I LEAP2000GUI.INC}
{$ENDIF}
