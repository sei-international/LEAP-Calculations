object Dictionary: TDictionary
  OnCreate = DataModuleCreate
  OnDestroy = DataModuleDestroy
  Height = 1409
  Width = 1615
  PixelsPerInch = 120
  object DicTables: TSEInxTable
    Database = DicDatabase
    Options = [dsoRecNoSupport]
    AutoCalcFields = False
    TableName = 'Tables'
    ReadOnly = True
    FlushChanges = False
    Left = 263
    Top = 20
  end
  object DicIndexes: TSEInxTable
    Database = DicDatabase
    Options = [dsoRecNoSupport]
    AutoCalcFields = False
    TableName = 'Indexes'
    ReadOnly = True
    FlushChanges = False
    Left = 123
    Top = 20
  end
  object Dimensions: TSEInxTable
    Database = DicDatabase
    Options = [dsoRecNoSupport]
    AutoCalcFields = False
    TableName = 'Dimensions'
    ReadOnly = True
    FlushChanges = False
    Left = 458
    Top = 20
  end
  object DicFields: TSEInxTable
    Database = DicDatabase
    Options = [dsoRecNoSupport]
    AutoCalcFields = False
    TableName = 'Fields'
    ReadOnly = True
    IndexName = 'TableIDX'
    FlushChanges = False
    Left = 194
    Top = 20
  end
  object Variables: TSEInxTable
    Database = DicDatabase
    Options = [dsoRecNoSupport]
    AutoCalcFields = False
    TableName = 'Variables'
    FlushChanges = False
    Left = 554
    Top = 20
  end
  object TEDVariables: TSEInxTable
    Options = [dsoRecNoSupport]
    AutoCalcFields = False
    TableName = 'TEDVariables'
    ReadOnly = True
    FlushChanges = False
    Left = 654
    Top = 20
  end
  object DicDatabase: TnxDatabase
    Session = nxSession
    AliasPath = 'C:\Dropbox\Source\LEAP2026\_dictionaryNX'
    Left = 198
    Top = 485
  end
  object DicAreas: TSEInxTable
    Database = DicDatabase
    AutoCalcFields = False
    TableName = 'Areas'
    FlushChanges = False
    Left = 23
    Top = 20
    object DicAreasAreaname: TWideStringField
      DisplayWidth = 200
      FieldName = 'Areaname'
      Size = 200
    end
    object DicAreasLZipped: TBooleanField
      DisplayWidth = 5
      FieldName = 'LZipped'
    end
    object DicAreasNotesCache: TBlobField
      DisplayWidth = 10
      FieldName = 'NotesCache'
    end
    object DicAreasLastBackedUp: TDateField
      DisplayWidth = 10
      FieldName = 'LastBackedUp'
    end
    object DicAreasVersion: TIntegerField
      DisplayWidth = 10
      FieldName = 'Version'
    end
    object DicAreasIsBDE: TBooleanField
      DisplayWidth = 5
      FieldName = 'IsBDE'
    end
    object DicAreasLastOpened: TDateTimeField
      DisplayWidth = 18
      FieldName = 'LastOpened'
    end
  end
  object nxServerEngine: TnxServerEngine
    SqlEngine = nxSqlEngine
    ServerName = 'LEAP2020'
    Options = [seoCloseInactiveFolders, seoCloseInactiveTables]
    TableExtension = 'nx1'
    Left = 188
    Top = 348
  end
  object nxseAllEngines: TnxseAllEngines
    Left = 185
    Top = 188
  end
  object nxSession: TnxSession
    BeepOnLoginError = False
    Timeout = 500000
    ServerEngine = nxServerEngine
    Left = 188
    Top = 410
  end
  object nxSqlEngine: TnxSqlEngine
    ActiveDesigntime = True
    StmtLogging = False
    StmtLogTableName = 'QueryLog'
    UseFieldCache = False
    Left = 185
    Top = 270
  end
  object FastRelativeRiskTable: TnxTable
    Database = DicDatabase
    TableName = 'FastRelativeRisk'
    Left = 773
    Top = 38
    object FastRelativeRiskTableDiseaseID: TSmallintField
      FieldName = 'DiseaseID'
    end
    object FastRelativeRiskTableAgeID: TSmallintField
      FieldName = 'AgeID'
    end
    object FastRelativeRiskTablePM0: TFloatField
      FieldName = 'PM0'
    end
    object FastRelativeRiskTablePM5: TFloatField
      FieldName = 'PM5'
    end
    object FastRelativeRiskTablePM10: TFloatField
      FieldName = 'PM10'
    end
    object FastRelativeRiskTablePM25: TFloatField
      FieldName = 'PM25'
    end
    object FastRelativeRiskTablePM50: TFloatField
      FieldName = 'PM50'
    end
    object FastRelativeRiskTablePM100: TFloatField
      FieldName = 'PM100'
    end
    object FastRelativeRiskTablePM300: TFloatField
      FieldName = 'PM300'
    end
    object FastRelativeRiskTablePM500: TFloatField
      FieldName = 'PM500'
    end
    object FastRelativeRiskTablePM1000: TFloatField
      FieldName = 'PM1000'
    end
    object FastRelativeRiskTablePM5000: TFloatField
      FieldName = 'PM5000'
    end
    object FastRelativeRiskTablePM10000: TFloatField
      FieldName = 'PM10000'
    end
    object FastRelativeRiskTablePM55000: TFloatField
      FieldName = 'PM55000'
    end
    object FastRelativeRiskTablePM100000: TFloatField
      FieldName = 'PM100000'
    end
    object FastRelativeRiskTablever: TIntegerField
      FieldName = 'ver'
    end
  end
end
