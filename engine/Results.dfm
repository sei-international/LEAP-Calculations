object ResultsModule: TResultsModule
  OnCreate = DataModuleCreate
  OnDestroy = DataModuleDestroy
  Height = 1279
  Width = 1511
  PixelsPerInch = 120
  object Results: TnxTable
    Database = datamodule1.nxDatabase
    Options = [dsoRecNoSupport]
    BlockReadOptions = []
    AutoCalcFields = False
    TableName = 'Results'
    Left = 229
    Top = 54
    object ResultsBranchID: TIntegerField
      FieldName = 'BranchID'
    end
    object ResultsScenarioID: TSmallintField
      FieldName = 'ScenarioID'
    end
    object ResultsRegionID: TSmallintField
      FieldName = 'RegionID'
    end
    object ResultsYearID: TSmallintField
      FieldName = 'YearID'
    end
    object ResultsVariableID: TSmallintField
      FieldName = 'VariableID'
    end
    object ResultsExtraDimID1: TSmallintField
      FieldName = 'ExtraDimID1'
    end
    object ResultsResultValue: TFloatField
      FieldName = 'ResultValue'
    end
  end
  object EnvResults: TnxTable
    Database = datamodule1.nxDatabase
    BlockReadOptions = []
    AutoCalcFields = False
    TableName = 'envresults'
    Left = 346
    Top = 144
    object EnvResultsBranchID: TIntegerField
      FieldName = 'BranchID'
    end
    object EnvResultsScenarioID: TSmallintField
      FieldName = 'ScenarioID'
    end
    object EnvResultsRegionID: TSmallintField
      FieldName = 'RegionID'
    end
    object EnvResultsYearID: TSmallintField
      FieldName = 'YearID'
    end
    object EnvResultsVariableID: TSmallintField
      FieldName = 'VariableID'
    end
    object EnvResultsExtraDimID1: TSmallintField
      FieldName = 'ExtraDimID1'
    end
    object EnvResultsExtraDimID2: TSmallintField
      FieldName = 'ExtraDimID2'
    end
    object EnvResultsResultValue: TFloatField
      FieldName = 'ResultValue'
    end
  end
  object ZapQuery: TnxQuery
    Database = datamodule1.nxDatabase
    Left = 340
    Top = 50
  end
  object ResQuery: TnxQuery
    Database = datamodule1.nxDatabase
    AutoCalcFields = False
    Left = 225
    Top = 146
  end
  object BatchTable: TnxTable
    Database = datamodule1.nxDatabase
    AutoCalcFields = False
    TableName = 'BatchTable'
    Left = 290
    Top = 265
    object BatchTableBranchID: TIntegerField
      FieldName = 'BranchID'
    end
    object BatchTableScenarioID: TIntegerField
      FieldName = 'ScenarioID'
    end
    object BatchTableVariableID: TIntegerField
      FieldName = 'VariableID'
    end
    object BatchTableRegionID: TIntegerField
      FieldName = 'RegionID'
    end
    object BatchTableYearID: TIntegerField
      FieldName = 'YearID'
    end
    object BatchTableExtraID1: TIntegerField
      FieldName = 'ExtraID1'
    end
    object BatchTableXAxis: TIntegerField
      FieldName = 'XAxis'
    end
    object BatchTableLegend: TIntegerField
      FieldName = 'Legend'
    end
    object BatchTableExtraID2: TIntegerField
      FieldName = 'ExtraID2'
    end
    object BatchTableResultVal: TFloatField
      FieldName = 'ResultVal'
    end
    object BatchTableResultVal2: TFloatField
      FieldName = 'ResultVal2'
    end
    object BatchTablePYVal: TFloatField
      FieldName = 'PYVal'
    end
    object BatchTableScDiffVal: TFloatField
      FieldName = 'ScDiffVal'
    end
  end
end
