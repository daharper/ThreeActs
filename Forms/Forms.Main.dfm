object MainForm: TMainForm
  Left = 0
  Top = 0
  Margins.Right = 0
  BorderStyle = bsSingle
  Caption = 'Three Acts (Aptus 0.1)'
  ClientHeight = 499
  ClientWidth = 825
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poMainFormCenter
  OnShow = FormShow
  TextHeight = 15
  object pnlTop: TPanel
    Left = 0
    Top = 0
    Width = 825
    Height = 41
    Align = alTop
    BevelOuter = bvNone
    ShowCaption = False
    TabOrder = 0
    object btnPriority: TButton
      AlignWithMargins = True
      Left = 332
      Top = 6
      Width = 75
      Height = 29
      Margins.Left = 0
      Margins.Top = 6
      Margins.Right = 8
      Margins.Bottom = 6
      Align = alLeft
      Caption = 'Priority'
      TabOrder = 4
      OnClick = btnPriorityClick
    end
    object btnHighValue: TButton
      AlignWithMargins = True
      Left = 249
      Top = 6
      Width = 75
      Height = 29
      Margins.Left = 0
      Margins.Top = 6
      Margins.Right = 8
      Margins.Bottom = 6
      Align = alLeft
      Caption = 'High Value'
      TabOrder = 3
      OnClick = btnHighValueClick
    end
    object btnOverdue: TButton
      AlignWithMargins = True
      Left = 166
      Top = 6
      Width = 75
      Height = 29
      Margins.Left = 0
      Margins.Top = 6
      Margins.Right = 8
      Margins.Bottom = 6
      Align = alLeft
      Caption = 'Overdue'
      TabOrder = 2
      OnClick = btnOverdueClick
    end
    object btnOutstanding: TButton
      AlignWithMargins = True
      Left = 83
      Top = 6
      Width = 75
      Height = 29
      Margins.Left = 0
      Margins.Top = 6
      Margins.Right = 8
      Margins.Bottom = 6
      Align = alLeft
      Caption = 'Outstanding'
      TabOrder = 1
      OnClick = btnOutstandingClick
    end
    object btnAllOrders: TButton
      AlignWithMargins = True
      Left = 0
      Top = 6
      Width = 75
      Height = 29
      Margins.Left = 0
      Margins.Top = 6
      Margins.Right = 8
      Margins.Bottom = 6
      Align = alLeft
      Caption = 'All Orders'
      TabOrder = 0
      OnClick = btnAllOrdersClick
    end
  end
  object StatusBar: TStatusBar
    AlignWithMargins = True
    Left = 0
    Top = 474
    Width = 825
    Height = 19
    Margins.Left = 0
    Margins.Top = 6
    Margins.Right = 0
    Margins.Bottom = 6
    Panels = <>
    SimplePanel = True
    SimpleText = 'Ready'
  end
  object OrdersGrid: TStringGrid
    Left = 0
    Top = 41
    Width = 825
    Height = 427
    Align = alClient
    TabOrder = 2
  end
end
