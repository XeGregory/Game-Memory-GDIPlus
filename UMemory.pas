unit UMemory;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants,
  System.Classes, Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs,
  Vcl.ExtCtrls, System.Math, Winapi.GDIPAPI, Winapi.GDIPOBJ;

type
  TCellState = (csHidden, csRevealed, csMatched);

  TCell = record
    Number: Integer;
    State: TCellState;
  end;

  TForm1 = class(TForm)
    PaintBox1: TPaintBox;
    TimerHide: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure PaintBox1Paint(Sender: TObject);
    procedure PaintBox1MouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure TimerHideTimer(Sender: TObject);
    procedure FormResize(Sender: TObject);

  private
    FGdiPlusToken: ULONG_PTR;
    GridCols, GridRows: Integer;
    Cells: array of TCell;
    CellWidth, CellHeight: Integer;
    OffsetX, OffsetY: Integer;
    FirstIndex, SecondIndex: Integer;
    procedure InitGame(Cols, Rows: Integer);
    procedure ShuffleCells;
    procedure RevealCell(Index: Integer);
    procedure HideUnmatched;
    procedure CheckMatch;
    function IndexFromPoint(X, Y: Integer): Integer;
    procedure InvalidateCell(Index: Integer);
  end;

var
  Form1: TForm1;

implementation

{$R *.dfm}
{ ---------- GDI+ startup / shutdown ---------- }

procedure TForm1.FormCreate(Sender: TObject);
var
  StartupInput: TGdiplusStartupInput;
  Status: TStatus;
begin
  StartupInput.GdiplusVersion := 1;
  StartupInput.DebugEventCallback := nil;
  StartupInput.SuppressBackgroundThread := False;
  StartupInput.SuppressExternalCodecs := False;
  FGdiPlusToken := 0;
  Status := GdiplusStartup(FGdiPlusToken, @StartupInput, nil);
  if Status <> Ok then
    raise Exception.CreateFmt('GDI+ initialization failed (code %d)',
      [Integer(Status)]);

  GridCols := 4;
  GridRows := 4;
  FirstIndex := -1;
  SecondIndex := -1;

  PaintBox1.Align := alClient;
  PaintBox1.OnPaint := PaintBox1Paint;
  PaintBox1.OnMouseDown := PaintBox1MouseDown;

  Randomize;
  InitGame(GridCols, GridRows);
end;

procedure TForm1.FormDestroy(Sender: TObject);
begin
  if FGdiPlusToken <> 0 then
    GdiplusShutdown(FGdiPlusToken);
end;

{ ---------- Initialisation du jeu ---------- }

procedure TForm1.InitGame(Cols, Rows: Integer);
var
  Total, i: Integer;
begin
  GridCols := Cols;
  GridRows := Rows;
  Total := GridCols * GridRows;
  if (Total mod 2) <> 0 then
    raise Exception.Create('Le nombre total de cases doit être pair.');

  SetLength(Cells, Total);

  for i := 0 to Total - 1 do
  begin
    Cells[i].State := csHidden;
    Cells[i].Number := (i div 2) + 1; // 1,1,2,2,3,3,...
  end;

  ShuffleCells;

  FormResize(Self);
  PaintBox1.Invalidate;
end;

procedure TForm1.ShuffleCells;
var
  i, j: Integer;
  tmp: TCell;
begin
  for i := High(Cells) downto 1 do
  begin
    j := Random(i + 1);
    tmp := Cells[i];
    Cells[i] := Cells[j];
    Cells[j] := tmp;
  end;
end;

procedure TForm1.FormResize(Sender: TObject);
var
  maxCellW, maxCellH, marginX, marginY: Integer;
begin
  if (GridCols > 0) and (GridRows > 0) then
  begin
    marginX := Round(PaintBox1.Width * 0.08);
    marginY := Round(PaintBox1.Height * 0.08);

    maxCellW := (PaintBox1.Width - 2 * marginX) div GridCols;
    maxCellH := (PaintBox1.Height - 2 * marginY) div GridRows;

    CellWidth := Max(30, Min(maxCellW, maxCellH));
    CellHeight := CellWidth;

    OffsetX := Max(0, (PaintBox1.Width - (CellWidth * GridCols)) div 2);
    OffsetY := Max(0, (PaintBox1.Height - (CellHeight * GridRows)) div 2);

    PaintBox1.Invalidate;
  end;
end;

procedure TForm1.PaintBox1Paint(Sender: TObject);
var
  g: TGPGraphics;
  i, col, row, X, Y: Integer;
  r: TGPRect;
  brush, brushText, shadowBrush: TGPSolidBrush;
  pen: TGPPen;
  font: TGPFont;
  format: TGPStringFormat;
  layout: TGPRectF;
  s: WideString;
  ws: PWideChar;
  strLen: Integer;
  canvasHandle: HDC;
  fontSize: Single;
  FlatPalette: array [0 .. 7] of TGPColor;
  bgHidden, bgMatched: TGPColor;
  paletteCount: Integer;
  shadowRect: TGPRect;
begin
  // palette Flat UI
  FlatPalette[0] := MakeColor(255, 52, 152, 219); // bleu
  FlatPalette[1] := MakeColor(255, 46, 204, 113); // vert
  FlatPalette[2] := MakeColor(255, 231, 76, 60); // rouge
  FlatPalette[3] := MakeColor(255, 241, 196, 15); // jaune
  FlatPalette[4] := MakeColor(255, 155, 89, 182); // violet
  FlatPalette[5] := MakeColor(255, 26, 188, 156); // turquoise
  FlatPalette[6] := MakeColor(255, 52, 73, 94); // gris foncé
  FlatPalette[7] := MakeColor(255, 236, 240, 241); // gris clair
  paletteCount := Length(FlatPalette);

  bgHidden := MakeColor(255, 149, 165, 166);
  bgMatched := MakeColor(255, 189, 195, 199);

  canvasHandle := PaintBox1.Canvas.Handle;
  g := TGPGraphics.Create(canvasHandle);
  try
    g.SetSmoothingMode(SmoothingModeAntiAlias);
    g.Clear(MakeColor(255, 250, 250, 250));

    pen := TGPPen.Create(MakeColor(255, 200, 200, 200), 1);
    try
      format := TGPStringFormat.Create;
      format.SetAlignment(StringAlignmentCenter);
      format.SetLineAlignment(StringAlignmentCenter);

      for i := 0 to Length(Cells) - 1 do
      begin
        col := i mod GridCols;
        row := i div GridCols;
        X := OffsetX + col * CellWidth;
        Y := OffsetY + row * CellHeight;
        r := MakeRect(X, Y, CellWidth, CellHeight);

        shadowBrush := TGPSolidBrush.Create(MakeColor(60, 0, 0, 0));
        // alpha faible
        try
          shadowRect := MakeRect(X + 2, Y + 3, CellWidth, CellHeight);
          g.FillRectangle(shadowBrush, shadowRect);
        finally
          shadowBrush.Free;
        end;

        case Cells[i].State of
          csHidden:
            begin
              brush := TGPSolidBrush.Create(bgHidden);
              try
                g.FillRectangle(brush, r);
              finally
                brush.Free;
              end;
            end;

          csRevealed:
            begin
              brush := TGPSolidBrush.Create
                (FlatPalette[(Cells[i].Number - 1) mod paletteCount]);
              try
                g.FillRectangle(brush, r);
              finally
                brush.Free;
              end;
            end;

          csMatched:
            begin
              brush := TGPSolidBrush.Create(bgMatched);
              try
                g.FillRectangle(brush, r);
              finally
                brush.Free;
              end;
            end;
        end;

        pen.SetColor(MakeColor(255, 189, 195, 199));
        g.DrawRectangle(pen, r);

        if Cells[i].State in [csRevealed, csMatched] then
        begin
          s := WideString(IntToStr(Cells[i].Number));

          fontSize := Max(10, Min(CellWidth, CellHeight) * 0.45);
          font := TGPFont.Create('Segoe UI', fontSize, FontStyleBold,
            UnitPixel);
          try
            layout.X := X;
            layout.Y := Y;
            layout.Width := CellWidth;
            layout.Height := CellHeight;

            if Cells[i].State = csRevealed then
              brushText := TGPSolidBrush.Create(MakeColor(255, 255, 255, 255))
            else
              brushText := TGPSolidBrush.Create(MakeColor(255, 44, 62, 80));
            try
              ws := PWideChar(s);
              strLen := Length(s);
              g.DrawString(ws, strLen, font, layout, format, brushText);
            finally
              brushText.Free;
            end;
          finally
            font.Free;
          end;
        end;
      end;

      format.Free;
    finally
      pen.Free;
    end;
  finally
    g.Free;
  end;
end;

{ ---------- Interaction utilisateur ---------- }

function TForm1.IndexFromPoint(X, Y: Integer): Integer;
var
  c, r: Integer;
begin
  X := X - OffsetX;
  Y := Y - OffsetY;
  if (X < 0) or (Y < 0) then
    Exit(-1);
  c := X div CellWidth;
  r := Y div CellHeight;
  if (c < 0) or (c >= GridCols) or (r < 0) or (r >= GridRows) then
    Exit(-1);
  Result := r * GridCols + c;
end;

procedure TForm1.InvalidateCell(Index: Integer);
begin
  PaintBox1.Invalidate;
end;

procedure TForm1.RevealCell(Index: Integer);
begin
  if (Index < 0) or (Index >= Length(Cells)) then
    Exit;
  if Cells[Index].State <> csHidden then
    Exit;
  Cells[Index].State := csRevealed;
  InvalidateCell(Index);
end;

procedure TForm1.HideUnmatched;
var
  i: Integer;
begin
  for i := 0 to High(Cells) do
    if Cells[i].State = csRevealed then
      Cells[i].State := csHidden;
  FirstIndex := -1;
  SecondIndex := -1;
  TimerHide.Enabled := False;
  PaintBox1.Invalidate;
end;

procedure TForm1.CheckMatch;
var
  i: Integer;
  AllMatched: Boolean;
begin
  if (FirstIndex < 0) or (SecondIndex < 0) then
    Exit;

  if Cells[FirstIndex].Number = Cells[SecondIndex].Number then
  begin
    Cells[FirstIndex].State := csMatched;
    Cells[SecondIndex].State := csMatched;
    FirstIndex := -1;
    SecondIndex := -1;
    PaintBox1.Invalidate;

    AllMatched := True;
    for i := 0 to High(Cells) do
    begin
      if Cells[i].State <> csMatched then
      begin
        AllMatched := False;
        Break;
      end;
    end;

    if AllMatched then
    begin
      ShowMessage('Bravo ! Vous avez trouvé toutes les paires.');
      InitGame(GridCols, GridRows);
    end;
  end
  else
  begin
    TimerHide.Enabled := True;
  end;
end;

procedure TForm1.PaintBox1MouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  idx: Integer;
begin
  if Button <> mbLeft then
    Exit;
  if TimerHide.Enabled then
    Exit;

  idx := IndexFromPoint(X, Y);
  if idx < 0 then
    Exit;
  if Cells[idx].State <> csHidden then
    Exit;

  if FirstIndex = -1 then
  begin
    FirstIndex := idx;
    RevealCell(idx);
  end
  else if (FirstIndex <> -1) and (SecondIndex = -1) then
  begin
    SecondIndex := idx;
    RevealCell(idx);
    CheckMatch;
  end;
end;

procedure TForm1.TimerHideTimer(Sender: TObject);
begin
  HideUnmatched;
end;

end.
