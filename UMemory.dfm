object Form1: TForm1
  Left = 0
  Top = 0
  Caption = 'Jeu de memoire '
  ClientHeight = 424
  ClientWidth = 618
  Color = clBtnFace
  DoubleBuffered = True
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poDesktopCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnResize = FormResize
  TextHeight = 15
  object PaintBox1: TPaintBox
    Left = 0
    Top = 0
    Width = 618
    Height = 424
    Align = alClient
    OnMouseDown = PaintBox1MouseDown
    OnPaint = PaintBox1Paint
    ExplicitTop = -8
  end
  object TimerHide: TTimer
    OnTimer = TimerHideTimer
    Left = 40
    Top = 24
  end
end
