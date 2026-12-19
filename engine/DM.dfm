object datamodule1: Tdatamodule1
  OnCreate = DataModuleCreate
  OnDestroy = DataModuleDestroy
  Height = 986
  Width = 1513
  PixelsPerInch = 120
  object MasterStructure: TSEInxTable
    Database = nxDatabase
    AfterPost = MasterStructureAfterPost
    AfterDelete = MasterStructureAfterDelete
    OnNewRecord = MasterStructureNewRecord
    AutoCalcFields = False
    TableName = 'MasterStructure'
    FlushChanges = False
    Left = 658
    Top = 110
  end
  object Scenarios: TSEInxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    AfterInsert = ScenariosAfterInsert
    AfterPost = ScenariosAfterPost
    AfterDelete = ScenariosAfterDelete
    AutoCalcFields = False
    TableName = 'Scenarios'
    FlushChanges = False
    Left = 34
    Top = 109
    object ScenariosScenarioID: TSmallintField
      FieldName = 'ScenarioID'
    end
    object ScenariosDescription: TBlobField
      FieldName = 'Description'
    end
    object ScenariosMainParentScenarioID: TSmallintField
      FieldName = 'MainParentScenarioID'
    end
    object ScenariosName: TWideStringField
      FieldName = 'Name'
      Size = 50
    end
    object ScenariosAbbreviation: TWideStringField
      FieldName = 'Abbreviation'
    end
    object ScenariosShowResults: TBooleanField
      FieldName = 'ShowResults'
    end
    object ScenariosIsCalculated: TBooleanField
      FieldName = 'IsCalculated'
    end
    object ScenariosCalcResults: TBooleanField
      FieldName = 'CalcResults'
    end
    object ScenariosLastChanged: TDateTimeField
      FieldName = 'LastChanged'
    end
    object ScenariosLastCalculated: TDateTimeField
      FieldName = 'LastCalculated'
    end
    object ScenariosShowWizardB4Calc: TBooleanField
      FieldName = 'ShowWizardB4Calc'
    end
    object ScenariosTag: TSmallintField
      FieldName = 'Tag'
    end
    object ScenariosUser1: TFloatField
      FieldName = 'User1'
    end
    object ScenariosUser2: TFloatField
      FieldName = 'User2'
    end
    object ScenariosUser3: TFloatField
      FieldName = 'User3'
    end
    object ScenariosDisplayName: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'DisplayName'
      Size = 40
      Calculated = True
    end
    object ScenariosScOrder: TSmallintField
      FieldName = 'ScOrder'
    end
    object ScenariosOverviewHidden: TBooleanField
      FieldName = 'OverviewHidden'
    end
    object ScenariosIncludeinMACC: TBooleanField
      FieldName = 'IncludeinMACC'
    end
    object ScenariosOverridesCurrentAccounts: TBooleanField
      FieldName = 'OverridesCurrentAccounts'
    end
    object ScenariosPluginGUID: TnxStringField
      FieldName = 'PluginGUID'
      Size = 50
    end
    object ScenariosNotesHTML: TnxWideMemoField
      FieldName = 'NotesHTML'
      BlobType = ftWideMemo
    end
  end
  object UnitsTable: TSEInxTable
    Database = nxDatabase
    AfterPost = UnitsTableAfterPost
    AfterDelete = UnitsTableAfterDelete
    OnCalcFields = UnitsTableCalcFields
    AutoCalcFields = False
    TableName = 'Units'
    FlushChanges = False
    Left = 1078
    Top = 21
    object UnitsTableUnitID: TSmallintField
      FieldName = 'UnitID'
    end
    object UnitsTableName: TWideStringField
      FieldName = 'Name'
      Size = 30
    end
    object UnitsTableConversion: TFloatField
      FieldName = 'Conversion'
    end
    object UnitsTableAbbreviation: TWideStringField
      FieldName = 'Abbreviation'
      Size = 10
    end
    object UnitsTableUnitClassID: TSmallintField
      FieldName = 'UnitClassID'
    end
    object UnitsTableUnitOrder: TSmallintField
      FieldName = 'UnitOrder'
    end
    object UnitsTableLReadOnly: TBooleanField
      FieldName = 'LReadOnly'
    end
    object UnitsTableInverse: TBooleanField
      FieldName = 'Inverse'
    end
    object UnitsTableDisplayName: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'DisplayName'
      Size = 75
      Calculated = True
    end
    object UnitsTableSymbol: TWideStringField
      FieldName = 'Symbol'
      Size = 5
    end
    object UnitsTablePluginGUID: TnxStringField
      FieldName = 'PluginGUID'
      Size = 50
    end
    object UnitsTableNotesHTML: TnxWideMemoField
      FieldName = 'NotesHTML'
      BlobType = ftWideMemo
    end
  end
  object FuelTable: TSEInxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    AfterInsert = FuelTableAfterInsert
    AfterPost = FuelTableAfterPost
    AfterDelete = FuelTableAfterDelete
    OnCalcFields = FuelTableCalcFields
    OnNewRecord = FuelTableNewRecord
    AutoCalcFields = False
    TableName = 'FUELS'
    FlushChanges = False
    Left = 513
    Top = 23
    object FuelTableFuelID: TSmallintField
      FieldName = 'FuelID'
    end
    object FuelTableName: TWideStringField
      FieldName = 'Name'
      Size = 50
    end
    object FuelTableEnergyContent: TFloatField
      FieldName = 'EnergyContent'
    end
    object FuelTableLHVHHVRatio: TFloatField
      FieldName = 'LHVHHVRatio'
    end
    object FuelTableBalanceCatID: TSmallintField
      FieldName = 'BalanceCatID'
    end
    object FuelTableStateID: TSmallintField
      FieldName = 'StateID'
    end
    object FuelTableNumUnitID: TSmallintField
      FieldName = 'NumUnitID'
    end
    object FuelTableUnitID: TSmallintField
      FieldName = 'UnitID'
    end
    object FuelTableDensity: TFloatField
      FieldName = 'Density'
    end
    object FuelTablePercentCarbon: TFloatField
      FieldName = 'PercentCarbon'
    end
    object FuelTablePercentSulfur: TFloatField
      FieldName = 'PercentSulfur'
    end
    object FuelTablePercentNitrogen: TFloatField
      FieldName = 'PercentNitrogen'
    end
    object FuelTablePercentAsh: TFloatField
      FieldName = 'PercentAsh'
    end
    object FuelTablePercentLead: TFloatField
      FieldName = 'PercentLead'
    end
    object FuelTablePercentMoisture: TFloatField
      FieldName = 'PercentMoisture'
    end
    object FuelTablePercentOxidized: TFloatField
      FieldName = 'PercentOxidized'
    end
    object FuelTableFuelTypeID: TSmallintField
      FieldName = 'FuelTypeID'
    end
    object FuelTableNotes: TBlobField
      FieldName = 'Notes'
    end
    object FuelTableSulfurRetention: TFloatField
      FieldName = 'SulfurRetention'
    end
    object FuelTableBiomassYield: TFloatField
      FieldName = 'BiomassYield'
    end
    object FuelTablePercentMethane: TFloatField
      FieldName = 'PercentMethane'
    end
    object FuelTableShowResults: TBooleanField
      FieldName = 'ShowResults'
    end
    object FuelTableUsedInArea: TBooleanField
      FieldName = 'UsedInArea'
    end
    object FuelTableDemandFuel: TBooleanField
      FieldName = 'DemandFuel'
    end
    object FuelTablePrimaryEfficiency: TFloatField
      FieldName = 'PrimaryEfficiency'
    end
    object FuelTableUpstreamCO2: TFloatField
      FieldName = 'UpstreamCO2'
    end
    object FuelTableNonEnergyCarbonStored: TFloatField
      FieldName = 'NonEnergyCarbonStored'
    end
    object FuelTableTag: TSmallintField
      FieldName = 'Tag'
    end
    object FuelTableUser1: TFloatField
      FieldName = 'User1'
    end
    object FuelTableUser2: TFloatField
      FieldName = 'User2'
    end
    object FuelTableUser3: TFloatField
      FieldName = 'User3'
    end
    object FuelTableBalCatName: TWideStringField
      FieldKind = fkLookup
      FieldName = 'BalCatName'
      LookupDataSet = BalCatTable
      LookupKeyFields = 'BalCatID'
      LookupResultField = 'Name'
      KeyFields = 'BalanceCatID'
      LookupCache = True
      Size = 30
      Lookup = True
    end
    object FuelTableStateName: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'StateName'
      Calculated = True
    end
    object FuelTableNumUnitName: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'NumUnitName'
      LookupDataSet = UnitsTable
      LookupKeyFields = 'UnitID'
      LookupResultField = 'Name'
      LookupCache = True
      Size = 30
      Calculated = True
    end
    object FuelTableDenomUnitName: TWideStringField
      FieldKind = fkLookup
      FieldName = 'DenomUnitName'
      LookupDataSet = UnitsTable
      LookupKeyFields = 'UnitID'
      LookupResultField = 'Name'
      KeyFields = 'UnitID'
      Size = 30
      Lookup = True
    end
    object FuelTableFuelOrder: TSmallintField
      FieldName = 'FuelOrder'
    end
    object FuelTableBalanceCatID2: TSmallintField
      FieldName = 'BalanceCatID2'
    end
    object FuelTableBalanceCatID3: TSmallintField
      FieldName = 'BalanceCatID3'
    end
    object FuelTableBalanceCatID4: TSmallintField
      FieldName = 'BalanceCatID4'
    end
    object FuelTableURL: TWideStringField
      FieldName = 'URL'
      Size = 250
    end
    object FuelTableByLandType: TBooleanField
      FieldName = 'ByLandType'
    end
    object FuelTableTradedInArea: TBooleanField
      FieldName = 'TradedInArea'
    end
    object FuelTableIsMapped: TBooleanField
      FieldName = 'IsMapped'
    end
    object FuelTableAffordability: TBooleanField
      FieldName = 'Affordability'
    end
    object FuelTableImageIndex: TSmallintField
      FieldName = 'ImageIndex'
    end
    object FuelTablePluginGUID: TnxStringField
      FieldName = 'PluginGUID'
      Size = 50
    end
    object FuelTableNotesHTML: TnxWideMemoField
      FieldName = 'NotesHTML'
      BlobType = ftWideMemo
    end
    object FuelTableAbbreviation: TWideStringField
      FieldName = 'Abbreviation'
      Size = 30
    end
    object FuelTableHasLoadShape: TBooleanField
      FieldName = 'HasLoadShape'
    end
  end
  object ScenarioInheritance: TSEInxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    AutoCalcFields = False
    TableName = 'ScenarioInheritance'
    IndexName = 'InheritIDX'
    FlushChanges = False
    Left = 186
    Top = 118
    object ScenarioInheritanceScenarioID: TSmallintField
      FieldName = 'ScenarioID'
    end
    object ScenarioInheritanceParentScenarioID: TSmallintField
      FieldName = 'ParentScenarioID'
    end
    object ScenarioInheritanceInheritOrder: TSmallintField
      FieldName = 'InheritOrder'
    end
    object ScenarioInheritanceParentScenarioName: TWideStringField
      FieldKind = fkLookup
      FieldName = 'ParentScenarioName'
      LookupDataSet = Scenarios
      LookupKeyFields = 'ScenarioID'
      LookupResultField = 'Name'
      KeyFields = 'ParentScenarioID'
      Size = 50
      Lookup = True
    end
    object ScenarioInheritanceParentScenarioAbbrev: TWideStringField
      FieldKind = fkLookup
      FieldName = 'ParentScenarioAbbrev'
      LookupDataSet = Scenarios
      LookupKeyFields = 'ScenarioID'
      LookupResultField = 'Abbreviation'
      KeyFields = 'ParentScenarioID'
      Size = 10
      Lookup = True
    end
  end
  object BalCatTable: TSEInxTable
    Database = nxDatabase
    AfterInsert = BalCatTableAfterInsert
    AfterPost = BalCatTableAfterPost
    AfterDelete = BalCatTableAfterDelete
    AutoCalcFields = False
    TableName = 'BALCAT'
    FlushChanges = False
    Left = 976
    Top = 283
    object BalCatTableBalCatID: TSmallintField
      FieldName = 'BalCatID'
    end
    object BalCatTableName: TWideStringField
      FieldName = 'Name'
      OnValidate = BalCatTableNameValidate
      Size = 40
    end
    object BalCatTableShowResults: TBooleanField
      FieldName = 'ShowResults'
    end
    object BalCatTableBalCatOrder: TSmallintField
      FieldName = 'BalCatOrder'
    end
    object BalCatTableTag: TSmallintField
      FieldName = 'Tag'
    end
    object BalCatTableUser1: TFloatField
      FieldName = 'User1'
    end
    object BalCatTableUser2: TFloatField
      FieldName = 'User2'
    end
    object BalCatTableUser3: TFloatField
      FieldName = 'User3'
    end
    object BalCatTableColor: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'Color'
      Size = 10
      Calculated = True
    end
  end
  object RefsTable: TSEInxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    AfterPost = RefsTableAfterPost
    AfterDelete = RefsTableAfterDelete
    OnCalcFields = RefsTableCalcFields
    OnNewRecord = RefsTableNewRecord
    AutoCalcFields = False
    TableName = 'Refs'
    IndexName = 'authoridx'
    FlushChanges = False
    Left = 35
    Top = 243
    object RefsTableSummary: TWideStringField
      DisplayWidth = 35
      FieldKind = fkCalculated
      FieldName = 'Summary'
      Size = 400
      Calculated = True
    end
    object RefsTableRefID: TSmallintField
      DisplayWidth = 10
      FieldName = 'RefID'
      Visible = False
    end
    object RefsTableAuthor: TWideStringField
      DisplayWidth = 250
      FieldName = 'Author'
      Visible = False
      Size = 250
    end
    object RefsTableAuthorShort: TWideStringField
      DisplayWidth = 50
      FieldName = 'AuthorShort'
      Visible = False
      OnValidate = RefsTableAuthorShortValidate
      Size = 50
    end
    object RefsTableRefYear: TWideStringField
      DisplayWidth = 20
      FieldName = 'RefYear'
      Visible = False
    end
    object RefsTableTitle: TWideStringField
      DisplayWidth = 250
      FieldName = 'Title'
      Visible = False
      Size = 250
    end
    object RefsTablePublisher: TWideStringField
      DisplayWidth = 250
      FieldName = 'Publisher'
      Visible = False
      Size = 250
    end
    object RefsTableURL: TWideStringField
      DisplayWidth = 400
      FieldName = 'URL'
      Visible = False
      Size = 250
    end
    object RefsTableNotes: TBlobField
      DisplayWidth = 10
      FieldName = 'Notes'
      Visible = False
    end
    object RefsTableISBN: TWideStringField
      DisplayWidth = 15
      FieldName = 'ISBN'
      Visible = False
      Size = 15
    end
    object RefsTablePubType: TWideStringField
      FieldName = 'PubType'
      Size = 6
    end
    object RefsTableKeywords: TWideStringField
      FieldName = 'Keywords'
      Size = 250
    end
    object RefsTableJournal: TWideStringField
      FieldName = 'Journal'
      Size = 250
    end
    object RefsTableVolume: TSmallintField
      FieldName = 'Volume'
    end
    object RefsTableStartPage: TSmallintField
      FieldName = 'StartPage'
    end
    object RefsTableEndPage: TSmallintField
      FieldName = 'EndPage'
    end
    object RefsTablePluginGUID: TnxStringField
      FieldName = 'PluginGUID'
      Size = 50
    end
    object RefsTableNotesHTML: TnxWideMemoField
      FieldName = 'NotesHTML'
      BlobType = ftWideMemo
    end
  end
  object TEDTechRefsTable: TSEInxTable
    Database = nxDatabase
    AutoCalcFields = False
    TableName = 'TEDTechRefs'
    FlushChanges = False
    Left = 266
    Top = 266
    object TEDTechRefsTableTechID: TSmallintField
      FieldName = 'TechID'
    end
    object TEDTechRefsTableRefID: TSmallintField
      FieldName = 'RefID'
    end
    object TEDTechRefsTableSummary: TWideStringField
      FieldKind = fkLookup
      FieldName = 'Summary'
      LookupDataSet = RefsTable
      LookupKeyFields = 'RefID'
      LookupResultField = 'Summary'
      KeyFields = 'RefID'
      Size = 50
      Lookup = True
    end
  end
  object TEDEnvData: TSEInxTable
    Database = nxDatabase
    AfterPost = TEDEnvDataAfterPost
    AutoCalcFields = False
    TableName = 'TEDEnvdata'
    FlushChanges = False
    Left = 771
    Top = 16
  end
  object TEDEffects: TSEInxTable
    Database = nxDatabase
    AfterPost = TEDEffectsAfterPost
    AfterDelete = TEDEffectsAfterDelete
    OnCalcFields = TEDEffectsCalcFields
    OnNewRecord = TEDEffectsNewRecord
    AutoCalcFields = False
    TableName = 'TEDEffects'
    FlushChanges = False
    Left = 486
    Top = 438
    object TEDEffectsEffectID: TSmallintField
      FieldName = 'EffectID'
    end
    object TEDEffectsCategory: TSmallintField
      FieldName = 'Category'
    end
    object TEDEffectsUnitID: TSmallintField
      FieldName = 'UnitID'
    end
    object TEDEffectsNotes: TBlobField
      FieldName = 'Notes'
    end
    object TEDEffectsShowResults: TBooleanField
      FieldName = 'ShowResults'
    end
    object TEDEffectsGWP500: TFloatField
      FieldName = 'GWP500'
      DisplayFormat = '#,##0.0'
    end
    object TEDEffectsCost: TFloatField
      FieldName = 'Cost'
      DisplayFormat = '#,##0.000'
    end
    object TEDEffectsCostEscalationRate: TFloatField
      FieldName = 'CostEscalationRate'
      DisplayFormat = '#,##0.0'
    end
    object TEDEffectsCostUnitID: TSmallintField
      FieldName = 'CostUnitID'
    end
    object TEDEffectsCostScaleID: TSmallintField
      FieldName = 'CostScaleID'
    end
    object TEDEffectsTag: TIntegerField
      FieldName = 'Tag'
    end
    object TEDEffectsUser1: TFloatField
      FieldName = 'User1'
    end
    object TEDEffectsUser2: TFloatField
      FieldName = 'User2'
    end
    object TEDEffectsUser3: TFloatField
      FieldName = 'User3'
    end
    object TEDEffectsUnitName2: TWideStringField
      FieldKind = fkLookup
      FieldName = 'UnitName'
      LookupDataSet = UnitsTable
      LookupKeyFields = 'UnitID'
      LookupResultField = 'Name'
      KeyFields = 'UnitID'
      LookupCache = True
      Size = 40
      Lookup = True
    end
    object TEDEffectsCostDenomName: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'CostDenomName'
      Size = 40
      Calculated = True
    end
    object TEDEffectsCostUnitName2: TWideStringField
      DisplayWidth = 20
      FieldKind = fkLookup
      FieldName = 'CostUnitName'
      LookupDataSet = UnitsTable
      LookupKeyFields = 'UnitID'
      LookupResultField = 'Name'
      KeyFields = 'CostUnitID'
      LookupCache = True
      Size = 40
      Lookup = True
    end
    object TEDEffectsUsedInArea: TBooleanField
      FieldName = 'UsedInArea'
    end
    object TEDEffectsGWP20: TFloatField
      FieldName = 'GWP20'
      DisplayFormat = '#,##0.0'
    end
    object TEDEffectsEffOrder: TIntegerField
      FieldName = 'EffOrder'
    end
    object TEDEffectsURL: TWideStringField
      FieldName = 'URL'
      Size = 250
    end
    object TEDEffectsDisplayName: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'DisplayName'
      Size = 150
      Calculated = True
    end
    object TEDEffectsColor: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'Color'
      Size = 4
      Calculated = True
    end
    object TEDEffectsGWP: TFloatField
      FieldName = 'GWP'
    end
    object TEDEffectsGTP20: TFloatField
      FieldName = 'GTP20'
    end
    object TEDEffectsGTP50: TFloatField
      FieldName = 'GTP50'
    end
    object TEDEffectsGTP100: TFloatField
      FieldName = 'GTP100'
    end
    object TEDEffectsAGTP20: TFloatField
      FieldName = 'AGTP20'
    end
    object TEDEffectsAGTP50: TFloatField
      FieldName = 'AGTP50'
    end
    object TEDEffectsAGTP100: TFloatField
      FieldName = 'AGTP100'
    end
    object TEDEffectsAGWP20: TFloatField
      FieldName = 'AGWP20'
    end
    object TEDEffectsAGWP100: TFloatField
      FieldName = 'AGWP100'
    end
    object TEDEffectsRadiativeEfficiency: TFloatField
      FieldName = 'RadiativeEfficiency'
    end
    object TEDEffectsLifetime: TFloatField
      FieldName = 'Lifetime'
    end
    object TEDEffectsLifetimeUnit: TIntegerField
      FieldName = 'LifetimeUnit'
    end
    object TEDEffectsName: TWideStringField
      FieldName = 'Name'
      Size = 150
    end
    object TEDEffectsAbbreviation: TWideStringField
      FieldName = 'Abbreviation'
      Size = 150
    end
    object TEDEffectsIsMapped: TBooleanField
      FieldName = 'IsMapped'
    end
    object TEDEffectsNotesHTML: TnxWideMemoField
      FieldName = 'NotesHTML'
      BlobType = ftWideMemo
    end
    object TEDEffectsAGWP500: TFloatField
      FieldName = 'AGWP500'
    end
    object TEDEffectsCGTP50: TFloatField
      FieldName = 'CGTP50'
    end
    object TEDEffectsCGTP100: TFloatField
      FieldName = 'CGTP100'
    end
  end
  object BranchRefs: TSEInxTable
    Database = nxDatabase
    AutoCalcFields = False
    TableName = 'BranchRefs'
    FlushChanges = False
    Left = 147
    Top = 420
    object BranchRefsBranchID: TIntegerField
      FieldName = 'BranchID'
    end
    object BranchRefsRefID: TSmallintField
      FieldName = 'RefID'
    end
    object BranchRefsSummary2: TWideStringField
      FieldKind = fkLookup
      FieldName = 'Summary'
      LookupDataSet = RefsTable
      LookupKeyFields = 'RefID'
      LookupResultField = 'Summary'
      KeyFields = 'RefID'
      LookupCache = True
      Size = 50
      Lookup = True
    end
  end
  object UnitsEditTable: TSEInxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    AfterPost = UnitsEditTableAfterPost
    AfterDelete = UnitsEditTableAfterDelete
    OnCalcFields = UnitsEditTableCalcFields
    AutoCalcFields = False
    TableName = 'Units'
    IndexName = 'UnitClassIDX'
    FlushChanges = False
    Left = 1093
    Top = 124
    object UnitsEditTableUnitID: TSmallintField
      FieldName = 'UnitID'
    end
    object UnitsEditTableName: TWideStringField
      FieldName = 'Name'
      OnValidate = UnitsEditTableNameValidate
      Size = 30
    end
    object UnitsEditTableConversion: TFloatField
      FieldName = 'Conversion'
    end
    object UnitsEditTableAbbreviation: TWideStringField
      FieldName = 'Abbreviation'
      OnValidate = UnitsEditTableAbbreviationValidate
      Size = 10
    end
    object UnitsEditTableUnitClassID: TSmallintField
      FieldName = 'UnitClassID'
    end
    object UnitsEditTableUnitOrder: TSmallintField
      FieldName = 'UnitOrder'
    end
    object UnitsEditTableLReadOnly: TBooleanField
      FieldName = 'LReadOnly'
    end
    object UnitsEditTableInverse: TBooleanField
      FieldName = 'Inverse'
    end
    object UnitsEditTableClassName2: TWideStringField
      FieldKind = fkLookup
      FieldName = 'ClassName'
      LookupKeyFields = 'UnitClassID'
      LookupResultField = 'UnitClassName'
      KeyFields = 'UnitClassID'
      LookupCache = True
      Size = 30
      Lookup = True
    end
    object UnitsEditTableConvToName: TWideStringField
      DisplayWidth = 14
      FieldKind = fkCalculated
      FieldName = 'ConvToName'
      Calculated = True
    end
    object UnitsEditTableDisplayName: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'DisplayName'
      Size = 75
      Calculated = True
    end
    object UnitsEditTableSymbol: TWideStringField
      FieldName = 'Symbol'
      Size = 5
    end
    object UnitsEditTablePluginGUID: TnxStringField
      FieldName = 'PluginGUID'
      Size = 50
    end
    object UnitsEditTableNotesHTML: TnxWideMemoField
      FieldName = 'NotesHTML'
      BlobType = ftWideMemo
    end
  end
  object LifeCycleTimeData: TSEInxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    AfterPost = LifeCycleTimeDataAfterPost
    AfterDelete = LifeCycleTimeDataAfterDelete
    AutoCalcFields = False
    TableName = 'LifeCycleTimeData'
    FlushChanges = False
    Left = 908
    Top = 25
    object LifeCycleTimeDataLifeCycleID: TSmallintField
      FieldName = 'LifeCycleID'
    end
    object LifeCycleTimeDataTimeID: TSmallintField
      FieldName = 'TimeID'
    end
    object LifeCycleTimeDataLFValue: TFloatField
      FieldName = 'LFValue'
    end
  end
  object LifeCycleData: TSEInxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    AfterPost = LifeCycleDataAfterPost
    AfterDelete = LifeCycleDataAfterDelete
    AutoCalcFields = False
    TableName = 'LifeCycleData'
    IndexName = 'nameidx'
    FlushChanges = False
    Left = 665
    Top = 35
    object LifeCycleDataLifeCycleID: TSmallintField
      FieldName = 'LifeCycleID'
    end
    object LifeCycleDataName: TWideStringField
      FieldName = 'Name'
      OnValidate = LifeCycleDataNameValidate
      Size = 40
    end
    object LifeCycleDataAsData: TSmallintField
      FieldName = 'AsData'
    end
    object LifeCycleDataConstant: TFloatField
      FieldName = 'Constant'
    end
    object LifeCycleDataMaxTimeID: TSmallintField
      FieldName = 'MaxTimeID'
    end
    object LifeCycleDataNotes: TBlobField
      FieldName = 'Notes'
    end
    object LifeCycleDataTheOrder: TSmallintField
      FieldName = 'TheOrder'
    end
    object LifeCycleDataPluginGUID: TnxStringField
      FieldName = 'PluginGUID'
      Size = 50
    end
    object LifeCycleDataNotesHTML: TnxWideMemoField
      FieldName = 'NotesHTML'
      BlobType = ftWideMemo
    end
  end
  object ConstantsTable: TSEInxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    AfterPost = ConstantsTableAfterPost
    AfterDelete = ConstantsTableAfterDelete
    OnNewRecord = ConstantsTableNewRecord
    AutoCalcFields = False
    TableName = 'Constants'
    FlushChanges = False
    Left = 830
    Top = 99
  end
  object UserVarData: TSEInxTable
    Database = nxDatabase
    AfterPost = UserVarDataAfterPost
    OnCalcFields = UserVarDataCalcFields
    AutoCalcFields = False
    TableName = 'UserVarData'
    FlushChanges = False
    Left = 638
    Top = 423
    object UserVarDataDescription: TWideStringField
      FieldName = 'Description'
      Size = 120
    end
    object UserVarDataEnabled: TBooleanField
      FieldName = 'Enabled'
    end
    object UserVarDataBranchType: TSmallintField
      FieldName = 'BranchType'
    end
    object UserVarDataUnitString: TWideStringField
      FieldName = 'UnitString'
      Size = 30
    end
    object UserVarDataScaleID: TSmallintField
      FieldName = 'ScaleID'
    end
    object UserVarDataMinValue: TFloatField
      FieldName = 'MinValue'
    end
    object UserVarDataMaxValue: TFloatField
      FieldName = 'MaxValue'
    end
    object UserVarDataDefaultValue: TFloatField
      FieldName = 'DefaultValue'
    end
    object UserVarDataVariableID: TSmallintField
      FieldName = 'VariableID'
    end
    object UserVarDataTag: TSmallintField
      FieldName = 'Tag'
    end
    object UserVarDataUser1: TFloatField
      FieldName = 'User1'
    end
    object UserVarDataUser2: TFloatField
      FieldName = 'User2'
    end
    object UserVarDataUser3: TFloatField
      FieldName = 'User3'
    end
    object UserVarDataIsTimeSliced: TBooleanField
      FieldName = 'IsTimeSliced'
    end
    object UserVarDataAvailOnorBelowBranchID: TIntegerField
      FieldName = 'AvailOnorBelowBranchID'
    end
    object UserVarDataDefaultExpression: TWideStringField
      FieldName = 'DefaultExpression'
      OnValidate = UserVarDataDefaultExpressionValidate
      Size = 200
    end
    object UserVarDataDefaultScenarioExpression: TWideStringField
      FieldName = 'DefaultScenarioExpression'
      Size = 200
    end
    object UserVarDataReadOnly: TBooleanField
      FieldName = 'ReadOnly'
    end
    object UserVarDataAvailBranch: TWideStringField
      DisplayWidth = 150
      FieldKind = fkCalculated
      FieldName = 'AvailBranch'
      Size = 100
      Calculated = True
    end
    object UserVarDataTabColor: TIntegerField
      FieldName = 'TabColor'
    end
    object UserVarDataVisibleCurrentAccounts: TBooleanField
      FieldName = 'VisibleCurrentAccounts'
    end
    object UserVarDataVisibleScenario: TBooleanField
      FieldName = 'VisibleScenario'
    end
    object UserVarDataOnBranch: TBooleanField
      FieldName = 'OnBranch'
    end
    object UserVarDataBelowBranch: TBooleanField
      FieldName = 'BelowBranch'
    end
    object UserVarDataLevelsBelow: TSmallintField
      FieldName = 'LevelsBelow'
    end
    object UserVarDataName: TWideStringField
      DisplayWidth = 30
      FieldName = 'Name'
      Size = 50
    end
    object UserVarDataCategoryID: TIntegerField
      FieldName = 'CategoryID'
    end
    object UserVarDataReadOnlyCurrentAccounts: TBooleanField
      FieldName = 'ReadOnlyCurrentAccounts'
    end
    object UserVarDataReadOnlyScenario: TBooleanField
      FieldName = 'ReadOnlyScenario'
    end
    object UserVarDataCategoryName: TWideStringField
      DisplayWidth = 50
      FieldKind = fkLookup
      FieldName = 'CategoryName'
      LookupDataSet = VarCats
      LookupKeyFields = 'CategoryID'
      LookupResultField = 'Name'
      KeyFields = 'CategoryID'
      LookupCache = True
      Size = 50
      Lookup = True
    end
    object UserVarDataUVOrder: TSmallintField
      FieldName = 'UVOrder'
    end
    object UserVarDataCatColor: TIntegerField
      FieldKind = fkCalculated
      FieldName = 'CatColor'
      Calculated = True
    end
    object UserVarDataTabOrder: TSmallintField
      FieldName = 'TabOrder'
    end
    object UserVarDataCategory: TWideStringField
      FieldName = 'Category'
      Size = 40
    end
    object UserVarDataOrder: TSmallintField
      FieldName = 'Order'
    end
    object UserVarDataIntermediate: TBooleanField
      FieldName = 'Intermediate'
    end
    object UserVarDataSummable: TBooleanField
      FieldName = 'Summable'
    end
    object UserVarDataAvailOnorBelowBranchStr: TWideStringField
      FieldName = 'AvailOnorBelowBranchStr'
      Size = 800
    end
    object UserVarDataEnglishName: TWideStringField
      FieldName = 'EnglishName'
      Size = 50
    end
    object UserVarDataPluginGUID: TnxStringField
      FieldName = 'PluginGUID'
      Size = 50
    end
    object UserVarDataNotesHTML: TnxWideMemoField
      FieldName = 'NotesHTML'
      BlobType = ftWideMemo
    end
  end
  object RegionTable: TSEInxTable
    Database = nxDatabase
    OnCalcFields = RegionTableCalcFields
    AutoCalcFields = False
    TableName = 'regions'
    FlushChanges = False
    Left = 134
    Top = 235
    object RegionTablerOrder: TSmallintField
      DisplayWidth = 10
      FieldKind = fkCalculated
      FieldName = 'rOrder'
      Calculated = True
    end
    object RegionTableRegionID: TSmallintField
      DisplayWidth = 10
      FieldName = 'RegionID'
    end
    object RegionTableName: TWideStringField
      DisplayWidth = 40
      FieldName = 'Name'
      Size = 40
    end
    object RegionTableShowResults: TBooleanField
      DisplayWidth = 5
      FieldName = 'ShowResults'
    end
    object RegionTableRegionOrder: TSmallintField
      DisplayWidth = 10
      FieldName = 'RegionOrder'
    end
    object RegionTableInheritRegionID: TSmallintField
      DisplayWidth = 10
      FieldName = 'InheritRegionID'
    end
    object RegionTableRegionCatID: TSmallintField
      DisplayWidth = 10
      FieldName = 'RegionCatID'
    end
    object RegionTableIsCalc: TBooleanField
      DisplayWidth = 5
      FieldName = 'IsCalc'
    end
    object RegionTableUser1: TFloatField
      DisplayWidth = 10
      FieldName = 'User1'
    end
    object RegionTableUser2: TFloatField
      DisplayWidth = 10
      FieldName = 'User2'
    end
    object RegionTableUser3: TFloatField
      DisplayWidth = 10
      FieldName = 'User3'
    end
    object RegionTableTag: TSmallintField
      DisplayWidth = 10
      FieldName = 'Tag'
    end
    object RegionTableInheritRegionName: TWideStringField
      DisplayWidth = 20
      FieldKind = fkLookup
      FieldName = 'InheritRegionName'
      LookupKeyFields = 'RegionID'
      LookupResultField = 'Name'
      KeyFields = 'InheritRegionID'
      LookupCache = True
      Size = 50
      Lookup = True
    end
    object RegionTableRegionCatName: TWideStringField
      DisplayWidth = 20
      FieldKind = fkLookup
      FieldName = 'RegionCatName'
      LookupDataSet = RegionCatTable
      LookupKeyFields = 'RegionCatID'
      LookupResultField = 'Name'
      KeyFields = 'RegionCatID'
      Size = 40
      Lookup = True
    end
    object RegionTableGISDBFKeyID: TIntegerField
      DisplayWidth = 10
      FieldName = 'GISDBFKeyID'
    end
    object RegionTableLastChanged: TDateTimeField
      DisplayWidth = 18
      FieldName = 'LastChanged'
    end
    object RegionTableLastCalculated: TDateTimeField
      DisplayWidth = 18
      FieldName = 'LastCalculated'
    end
    object RegionTableNotes: TBlobField
      DisplayWidth = 10
      FieldName = 'Notes'
    end
    object RegionTableRegionCatID2: TSmallintField
      DisplayWidth = 10
      FieldName = 'RegionCatID2'
    end
    object RegionTableRegionCatID3: TSmallintField
      DisplayWidth = 10
      FieldName = 'RegionCatID3'
    end
    object RegionTableRegionCatID4: TSmallintField
      DisplayWidth = 10
      FieldName = 'RegionCatID4'
    end
    object RegionTableAbbreviation: TWideStringField
      DisplayWidth = 10
      FieldName = 'Abbreviation'
      Size = 10
    end
  end
  object RegionCatTable: TSEInxTable
    Database = nxDatabase
    AfterInsert = RegionCatTableAfterInsert
    AfterPost = RegionCatTableAfterPost
    AfterDelete = RegionCatTableAfterDelete
    AutoCalcFields = False
    TableName = 'RegionCategories'
    FlushChanges = False
    Left = 926
    Top = 198
    object RegionCatTableRegionCatID: TSmallintField
      FieldName = 'RegionCatID'
    end
    object RegionCatTableName: TWideStringField
      FieldName = 'Name'
      OnValidate = RegionCatTableNameValidate
      Size = 40
    end
    object RegionCatTableRegionCatOrder: TSmallintField
      FieldName = 'RegionCatOrder'
    end
    object RegionCatTableTag: TSmallintField
      FieldName = 'Tag'
    end
    object RegionCatTableUser1: TFloatField
      FieldName = 'User1'
    end
    object RegionCatTableUser2: TFloatField
      FieldName = 'User2'
    end
    object RegionCatTableUser3: TFloatField
      FieldName = 'User3'
    end
    object RegionCatTableColor: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'Color'
      Size = 10
      Calculated = True
    end
  end
  object ScenarioData: TSEInxTable
    Database = nxDatabase
    AutoCalcFields = False
    TableName = 'ScenarioData'
    IndexName = 'NX$PRIMARY'
    FlushChanges = False
    Left = 638
    Top = 321
    object ScenarioDataBranchID: TIntegerField
      FieldName = 'BranchID'
    end
    object ScenarioDataVariableID: TSmallintField
      FieldName = 'VariableID'
    end
    object ScenarioDataRegionID: TSmallintField
      FieldName = 'RegionID'
    end
    object ScenarioDataScenarioID: TSmallintField
      FieldName = 'ScenarioID'
    end
    object ScenarioDataExpression: TWideMemoField
      FieldName = 'Expression'
      BlobType = ftWideMemo
    end
  end
  object UnitsTable2: TSEInxTable
    Database = nxDatabase
    AfterPost = UnitsTable2AfterPost
    AfterDelete = UnitsTable2AfterDelete
    OnCalcFields = UnitsTableCalcFields
    AutoCalcFields = False
    TableName = 'Units'
    FlushChanges = False
    Left = 1211
    Top = 21
    object UnitsTable2UnitID: TSmallintField
      FieldName = 'UnitID'
    end
    object UnitsTable2Name: TWideStringField
      FieldName = 'Name'
      Size = 30
    end
    object UnitsTable2Conversion: TFloatField
      FieldName = 'Conversion'
    end
    object UnitsTable2Abbreviation: TWideStringField
      FieldName = 'Abbreviation'
      Size = 10
    end
    object UnitsTable2UnitClassID: TSmallintField
      FieldName = 'UnitClassID'
    end
    object UnitsTable2UnitOrder: TSmallintField
      FieldName = 'UnitOrder'
    end
    object UnitsTable2LReadOnly: TBooleanField
      FieldName = 'LReadOnly'
    end
    object UnitsTable2Inverse: TBooleanField
      FieldName = 'Inverse'
    end
    object UnitsTable2DisplayName: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'DisplayName'
      Size = 75
      Calculated = True
    end
    object UnitsTable2Symbol: TWideStringField
      FieldName = 'Symbol'
      Size = 5
    end
    object UnitsTable2PluginGUID: TnxStringField
      FieldName = 'PluginGUID'
      Size = 50
    end
    object UnitsTable2NotesHTML: TnxWideMemoField
      FieldName = 'NotesHTML'
      BlobType = ftWideMemo
    end
  end
  object StaticData: TSEInxTable
    Database = nxDatabase
    AutoCalcFields = False
    TableName = 'staticdata'
    IndexName = 'NX$PRIMARY'
    FlushChanges = False
    Left = 543
    Top = 304
    object StaticDataBranchID: TIntegerField
      FieldName = 'BranchID'
    end
    object StaticDataVariableID: TSmallintField
      FieldName = 'VariableID'
    end
    object StaticDataExpression: TFloatField
      FieldName = 'Expression'
    end
  end
  object TSProfiles: TSEInxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    AfterPost = TSProfilesAfterPost
    AfterDelete = TSProfilesAfterDelete
    AutoCalcFields = False
    TableName = 'TSProfiles'
    FlushChanges = False
    Left = 244
    Top = 28
    object TSProfilesTSProfileID: TSmallintField
      FieldName = 'TSProfileID'
    end
    object TSProfilesProfileOrder: TSmallintField
      FieldName = 'ProfileOrder'
    end
    object TSProfilesName: TWideStringField
      FieldName = 'Name'
      Size = 100
    end
    object TSProfilesAbbreviation: TWideStringField
      FieldName = 'Abbreviation'
    end
    object TSProfilesNotes: TWideMemoField
      FieldName = 'Notes'
      BlobType = ftWideMemo
    end
    object TSProfilesProfileType: TSmallintField
      FieldName = 'ProfileType'
    end
    object TSProfilesTag: TSmallintField
      FieldName = 'Tag'
    end
    object TSProfilesUser1: TFloatField
      FieldName = 'User1'
    end
    object TSProfilesUser2: TFloatField
      FieldName = 'User2'
    end
    object TSProfilesUser3: TFloatField
      FieldName = 'User3'
    end
    object TSProfilesMinimum: TFloatField
      FieldName = 'Minimum'
    end
    object TSProfilesMaximum: TFloatField
      FieldName = 'Maximum'
    end
    object TSProfilesImported: TBooleanField
      FieldName = 'Imported'
    end
    object TSProfilesNumValues: TIntegerField
      FieldName = 'NumValues'
    end
    object TSProfilesRawData: TnxMemoField
      FieldName = 'RawData'
      BlobType = ftMemo
    end
    object TSProfilesDataOffset: TIntegerField
      FieldName = 'DataOffset'
    end
    object TSProfilesEdited: TBooleanField
      FieldName = 'Edited'
    end
    object TSProfilesPeakRatio: TFloatField
      FieldName = 'PeakRatio'
    end
    object TSProfilesHasPeakRatio: TBooleanField
      FieldName = 'HasPeakRatio'
    end
    object TSProfilesLoadFactor: TFloatField
      FieldName = 'LoadFactor'
    end
    object TSProfilesHasLoadFactor: TBooleanField
      FieldName = 'HasLoadFactor'
    end
    object TSProfilesPluginGUID: TnxStringField
      FieldName = 'PluginGUID'
      Size = 50
    end
    object TSProfilesNotesHTML: TnxWideMemoField
      FieldName = 'NotesHTML'
      BlobType = ftWideMemo
    end
  end
  object HiddenBranches: TSEInxTable
    Database = nxDatabase
    AutoCalcFields = False
    TableName = 'HiddenBranches'
    FlushChanges = False
    Left = 874
    Top = 355
  end
  object nxDatabase: TnxDatabase
    Session = Dictionary.nxSession
    AliasPath = 'C:\Dropbox\Source\LEAP2026\_defaultNX'
    Left = 110
    Top = 786
  end
  object DiagnosticTable: TnxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    OnCalcFields = DiagnosticTableCalcFields
    TableName = 'Diagnostics'
    IndexName = 'OrderIDX'
    Left = 445
    Top = 200
    object DiagnosticTableOrder: TIntegerField
      FieldName = 'Order'
    end
    object DiagnosticTableBranchID: TIntegerField
      FieldName = 'BranchID'
    end
    object DiagnosticTableScenarioID: TSmallintField
      FieldName = 'ScenarioID'
    end
    object DiagnosticTableRegionID: TSmallintField
      FieldName = 'RegionID'
    end
    object DiagnosticTableYearID: TSmallintField
      FieldName = 'YearID'
    end
    object DiagnosticTableMessage: TWideMemoField
      FieldName = 'Message'
      BlobType = ftWideMemo
    end
    object DiagnosticTableMessageType: TSmallintField
      FieldName = 'MessageType'
    end
    object DiagnosticTableBranchName: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'BranchName'
      Size = 80
      Calculated = True
    end
    object DiagnosticTableRegionName: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'RegionName'
      Size = 50
      Calculated = True
    end
    object DiagnosticTableScenarioName: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'ScenarioName'
      Size = 50
      Calculated = True
    end
    object DiagnosticTableMessageTypeTxt: TWideStringField
      FieldKind = fkCalculated
      FieldName = 'MessageTypeTxt'
      Size = 30
      Calculated = True
    end
    object DiagnosticTableVariableID: TSmallintField
      FieldName = 'VariableID'
    end
  end
  object NotesTable: TSEInxTable
    Database = nxDatabase
    AfterPost = NotesTableAfterPost
    AfterDelete = NotesTableAfterPost
    OnNewRecord = NotesTableAfterPost
    AutoCalcFields = False
    TableName = 'MasterStructure'
    IgnoreIfChanged = True
    FlushChanges = False
    Left = 1228
    Top = 340
    object NotesTableBranchID: TIntegerField
      FieldName = 'BranchID'
    end
    object NotesTableNotesHTML: TnxWideMemoField
      FieldName = 'NotesHTML'
      BlobType = ftWideMemo
    end
  end
  object TEDTreeTable: TSEInxTable
    AfterPost = TEDTreeTableAfterPost
    AfterDelete = TEDTreeTableAfterDelete
    OnNewRecord = TEDTreeTableNewRecord
    AutoCalcFields = False
    TableName = 'TEDTechdata'
    FlushChanges = False
    Left = 329
    Top = 448
    object TEDTreeTableTechID: TSmallintField
      FieldName = 'TechID'
    end
    object TEDTreeTableParentID: TSmallintField
      FieldName = 'ParentID'
    end
    object TEDTreeTableName: TWideStringField
      FieldName = 'Name'
      Size = 60
    end
    object TEDTreeTableDisplayOrder: TSmallintField
      FieldName = 'DisplayOrder'
    end
    object TEDTreeTableContainsData: TSmallintField
      FieldName = 'ContainsData'
    end
    object TEDTreeTableInfoPageURL: TWideMemoField
      FieldName = 'InfoPageURL'
      BlobType = ftWideMemo
    end
    object TEDTreeTableTechType: TSmallintField
      FieldName = 'TechType'
    end
    object TEDTreeTableControlTechnology: TSmallintField
      FieldName = 'ControlTechnology'
    end
    object TEDTreeTableControlTechnology2: TSmallintField
      FieldName = 'ControlTechnology2'
    end
    object TEDTreeTableControlTechnology3: TSmallintField
      FieldName = 'ControlTechnology3'
    end
    object TEDTreeTableDateEdited: TDateField
      FieldName = 'DateEdited'
    end
    object TEDTreeTableGeneration: TSmallintField
      FieldName = 'Generation'
    end
    object TEDTreeTableLocation: TWideStringField
      FieldName = 'Location'
      Size = 15
    end
    object TEDTreeTableAvailableYear: TSmallintField
      FieldName = 'AvailableYear'
    end
    object TEDTreeTableLifetime: TFloatField
      FieldName = 'Lifetime'
    end
    object TEDTreeTableAvgAvailabilityFactor: TFloatField
      FieldName = 'AvgAvailabilityFactor'
    end
    object TEDTreeTableCapacity: TFloatField
      FieldName = 'Capacity'
      DisplayFormat = '#,##0.0'
    end
    object TEDTreeTableEfficiency: TFloatField
      FieldName = 'Efficiency'
      DisplayFormat = '##0.0'
    end
    object TEDTreeTableEffisHHV: TSmallintField
      FieldName = 'EffisHHV'
    end
    object TEDTreeTableCapacityUnitID: TSmallintField
      FieldName = 'CapacityUnitID'
    end
    object TEDTreeTableCapSizeInorOut: TSmallintField
      FieldName = 'CapSizeInorOut'
    end
    object TEDTreeTableLosses: TFloatField
      FieldName = 'Losses'
      DisplayFormat = '##0.0'
    end
    object TEDTreeTableLossType: TSmallintField
      FieldName = 'LossType'
    end
    object TEDTreeTableCurrencyID: TSmallintField
      FieldName = 'CurrencyID'
    end
    object TEDTreeTableCurrencyYear: TSmallintField
      FieldName = 'CurrencyYear'
    end
    object TEDTreeTableBaseCapitalCost: TFloatField
      FieldName = 'BaseCapitalCost'
      DisplayFormat = '#,##0.0'
    end
    object TEDTreeTableTotalCapitalCost: TFloatField
      FieldName = 'TotalCapitalCost'
      DisplayFormat = '#,##0.0'
    end
    object TEDTreeTableFixedOM: TFloatField
      FieldName = 'FixedOM'
      DisplayFormat = '#,##0.0'
    end
    object TEDTreeTableFeedstockUnit: TSmallintField
      FieldName = 'FeedstockUnit'
    end
    object TEDTreeTableVarOMCost: TFloatField
      FieldName = 'VarOMCost'
      DisplayFormat = '#,##0.0'
    end
    object TEDTreeTableVarOMCostInorOut: TSmallintField
      FieldName = 'VarOMCostInorOut'
    end
    object TEDTreeTableNotes: TBlobField
      FieldName = 'Notes'
    end
    object TEDTreeTableDemandUsage: TFloatField
      FieldName = 'DemandUsage'
      DisplayFormat = '#,##0.0'
    end
    object TEDTreeTableDemandUseUnit: TSmallintField
      FieldName = 'DemandUseUnit'
    end
    object TEDTreeTableDemandUseDenomUnit: TSmallintField
      FieldName = 'DemandUseDenomUnit'
    end
    object TEDTreeTableConstructionTime: TFloatField
      FieldName = 'ConstructionTime'
    end
    object TEDTreeTableDutyCycle: TSmallintField
      FieldName = 'DutyCycle'
    end
    object TEDTreeTableVarOMCostUnit: TSmallintField
      FieldName = 'VarOMCostUnit'
    end
    object TEDTreeTableFixOMCostUnit: TSmallintField
      FieldName = 'FixOMCostUnit'
    end
    object TEDTreeTableIncludeCapacityData: TBooleanField
      FieldName = 'IncludeCapacityData'
    end
    object TEDTreeTableIncludeEfficiencydata: TBooleanField
      FieldName = 'IncludeEfficiencydata'
    end
    object TEDTreeTableIncludeCostdata: TBooleanField
      FieldName = 'IncludeCostdata'
    end
    object TEDTreeTableIncludeEmissionsData: TBooleanField
      FieldName = 'IncludeEmissionsData'
    end
    object TEDTreeTableCheckBox: TBooleanField
      FieldName = 'CheckBox'
    end
    object TEDTreeTableCapCostDenomUnitID: TSmallintField
      FieldName = 'CapCostDenomUnitID'
    end
    object TEDTreeTableEffDenomUnitType: TSmallintField
      FieldName = 'EffDenomUnitType'
    end
    object TEDTreeTableInputFuelID: TSmallintField
      FieldName = 'InputFuelID'
    end
    object TEDTreeTableOutputFuelID: TSmallintField
      FieldName = 'OutputFuelID'
    end
  end
  object MasterFuelTable: TSEInxTable
    Database = nxDatabase
    AutoCalcFields = False
    TableName = 'FUELS'
    FlushChanges = False
    Left = 395
    Top = 35
  end
  object NEMOConnection: TFDConnection
    Params.Strings = (
      'DriverID=SQLite'
      'JournalMode=WAL'
      'CacheSize=1000000'
      'LockingMode=Normal')
    TxOptions.AutoStart = False
    TxOptions.AutoStop = False
    ConnectedStoredUsage = []
    LoginPrompt = False
    Left = 885
    Top = 455
  end
  object TimeSlices: TSEInxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    AutoCalcFields = False
    TableName = 'TimeSlices'
    IndexName = 'OrderIDX'
    FlushChanges = False
    Left = 59
    Top = 18
  end
  object VarCats: TSEInxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    AfterPost = ConstantsTableAfterPost
    AfterDelete = ConstantsTableAfterDelete
    OnNewRecord = ConstantsTableNewRecord
    AutoCalcFields = False
    TableName = 'VariableCategories'
    FlushChanges = False
    Left = 753
    Top = 394
    object VarCatsCategoryID: TIntegerField
      FieldName = 'CategoryID'
    end
    object VarCatsVCOrder: TIntegerField
      FieldName = 'VCOrder'
    end
    object VarCatsName: TWideStringField
      FieldName = 'Name'
      Size = 50
    end
    object VarCatsDescription: TWideStringField
      FieldName = 'Description'
      Size = 200
    end
    object VarCatsTabColor: TIntegerField
      FieldName = 'TabColor'
    end
    object VarCatsTag: TIntegerField
      FieldName = 'Tag'
    end
  end
  object nxQuery1: TnxQuery
    Left = 360
    Top = 580
  end
  object TranslateTimer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = TranslateTimerTimer
    Left = 610
    Top = 573
  end
  object BookmarksTable: TSEInxTable
    Database = nxDatabase
    Options = [dsoRecNoSupport]
    AutoCalcFields = False
    TableName = 'Bookmarks'
    FlushChanges = False
    Left = 840
    Top = 604
  end
  object FDQuery1: TFDQuery
    Connection = NEMOConnection
    Left = 1048
    Top = 778
  end
  object NotesSource: TDataSource
    DataSet = NotesTable
    Left = 1230
    Top = 253
  end
end
