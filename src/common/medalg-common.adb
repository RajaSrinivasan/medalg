with Ada.Containers.Vectors;
with Ada.Numerics.Long_Elementary_Functions;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Ada.Unchecked_Deallocation;

package body Medalg.Common is

   function Value (Series : Sample_Array; Offset : Natural) return Long_Float is
   begin
      return Series (Series'First + Offset);
   end Value;

   function Numpy_Round (X : Long_Float) return Long_Integer is
      Floor_X : constant Long_Float := Long_Float'Floor (X);
      Fraction : constant Long_Float := X - Floor_X;
      Base : constant Long_Integer := Long_Integer (Floor_X);
   begin
      --  NumPy round-half-to-even. Lengths passed here are non-negative.
      if Fraction > 0.5 then
         return Base + 1;
      elsif Fraction < 0.5 then
         return Base;
      elsif Base mod 2 = 0 then
         return Base;
      else
         return Base + 1;
      end if;
   end Numpy_Round;

   function Format_Hz (FS : Long_Float) return String is
      use Ada.Strings.Fixed;
      Truncated : constant Long_Float := Long_Float'Floor (FS);
   begin
      if FS = Truncated then
         return Trim (Long_Integer'Image (Long_Integer (Truncated)), Ada.Strings.Both);
      else
         return Trim (Long_Float'Image (FS), Ada.Strings.Both);
      end if;
   end Format_Hz;

   function Action_Image (Action : Gate_Action) return String is
   begin
      case Action is
         when Refuse =>
            return "refused";
         when Degrade =>
            return "degraded";
         when Enable =>
            return "enabled";
         when Not_Available =>
            return "not_available";
      end case;
   end Action_Image;

   function Confidence_Image (Level : Confidence_Level) return String is
   begin
      case Level is
         when None =>
            return "none";
         when Low =>
            return "low";
         when High =>
            return "high";
      end case;
   end Confidence_Image;

   function Sampling_Gate
     (FS          : Hertz;
      Minimum     : Hertz;
      Recommended : Hertz) return Quality
   is
   begin
      if Minimum < 0.0 or else Recommended < Minimum then
         raise Invalid_Argument with
           "sampling-rate gate limits are inconsistent";
      end if;
      if FS <= 0.0 then
         return (Refuse, None, Non_Positive_Rate);
      elsif FS < Minimum then
         return (Refuse, None, Below_Minimum);
      elsif FS < Recommended then
         return (Degrade, Low, Below_Recommended);
      else
         return (Enable, High, Rate_Accepted);
      end if;
   end Sampling_Gate;

   function Notch_Gate
     (FS              : Hertz;
      JSQI_Acceptable : Boolean) return Quality
   is
   begin
      if FS <= 0.0 then
         return (Refuse, None, Non_Positive_Rate);
      end if;
      --  CHARIS-rate signals cannot resolve the incisura. The rate
      --  decision wins over jSQI so a bad beat at 50 Hz is still the
      --  rate failure, not a quality failure.
      if FS < Notch_Not_Available_Below then
         return (Not_Available, None, Feature_Unresolvable);
      end if;
      if not JSQI_Acceptable then
         return (Not_Available, None, Quality_Insufficient);
      end if;
      if FS < Notch_Enable_At then
         return (Degrade, Low, Feature_Low_Confidence);
      end if;
      return (Enable, High, Rate_Accepted);
   end Notch_Gate;

   function Json_Escape (Text : String) return String is
      use Ada.Strings.Unbounded;
      Escaped : Unbounded_String;
   begin
      for C of Text loop
         if C = '"' or else C = '\' then
            Append (Escaped, '\');
         end if;
         Append (Escaped, C);
      end loop;
      return To_String (Escaped);
   end Json_Escape;

   function Notch_Note (Decision : Quality; FS : Hertz) return String is
      Hz : constant String := Format_Hz (Long_Float (FS));
   begin
      case Decision.Reason is
         when Non_Positive_Rate =>
            return "dicrotic notch refused: sampling rate is not positive";
         when Feature_Unresolvable =>
            return "dicrotic notch not available: fs=" & Hz
              & " Hz is below 100 Hz";
         when Quality_Insufficient =>
            return "dicrotic notch not available: jSQI is not acceptable";
         when Feature_Low_Confidence =>
            return "dicrotic notch degraded: fs=" & Hz
              & " Hz is below 250 Hz; low confidence";
         when Rate_Accepted =>
            return "dicrotic notch gate enabled";
         when Below_Minimum | Below_Recommended =>
            return "dicrotic notch gate: " & Gate_Reason'Image (Decision.Reason);
      end case;
   end Notch_Note;

   procedure Write_Notch_Marker_JSON
     (Output          : out String;
      Last            : out Natural;
      FS              : Hertz;
      JSQI_Acceptable : Boolean;
      Source          : String := "Medalg.Common")
   is
      use Ada.Strings.Unbounded;
      Decision : constant Quality := Notch_Gate (FS, JSQI_Acceptable);
      Doc : Unbounded_String;
      Text : Unbounded_String;
   begin
      Append (Doc, "{" & ASCII.LF);
      Append (Doc, "  ""source"": """ & Json_Escape (Source) & """," & ASCII.LF);
      Append (Doc, "  ""sampling_rate_hz"": " & Format_Hz (Long_Float (FS)));
      if FS = Long_Float'Floor (FS) then
         Append (Doc, ".0");
      end if;
      Append (Doc, "," & ASCII.LF);
      Append (Doc, "  ""quality"": """ & Action_Image (Decision.Action) & """," & ASCII.LF);
      Append (Doc, "  ""notes"": [""" & Json_Escape (Notch_Note (Decision, FS)) & """]," & ASCII.LF);
      Append (Doc, "  ""markers"": []" & ASCII.LF);
      Append (Doc, "}" & ASCII.LF);
      Text := Doc;
      declare
         Image : constant String := To_String (Text);
      begin
         if Image'Length > Output'Length then
            Last := Output'First - 1;
            raise Capacity_Exceeded with "marker JSON buffer is too short";
         end if;
         Output (Output'First .. Output'First + Image'Length - 1) := Image;
         Last := Output'First + Image'Length - 1;
      end;
   end Write_Notch_Marker_JSON;

   function Resampled_Length
     (Source_Length : Natural;
      FS            : Hertz;
      Target_FS     : Hertz) return Natural
   is
      Ratio : Long_Float;
      Rounded : Long_Integer;
   begin
      if FS <= 0.0 or else Target_FS <= 0.0 then
         raise Invalid_Argument with "sampling rates must be positive";
      end if;
      if Source_Length = 0 then
         return 0;
      end if;
      Ratio := Long_Float (Source_Length) * Long_Float (Target_FS) / Long_Float (FS);
      Rounded := Numpy_Round (Ratio);
      if Rounded < 0 or else Rounded > Long_Integer (Natural'Last) then
         raise Invalid_Argument with "resampled length is out of range";
      end if;
      return Natural (Rounded);
   end Resampled_Length;

   procedure Linear_Samples
     (Series : Sample_Array;
      Output : out Sample_Array)
   is
      N : constant Natural := Series'Length;
      M : constant Natural := Output'Length;
      Step_N : constant Long_Float := 1.0 / Long_Float (N);
      Step_M : constant Long_Float := 1.0 / Long_Float (M);
   begin
      for J in 0 .. M - 1 loop
         declare
            Xq : constant Long_Float := Long_Float (J) * Step_M;
            Pos : constant Long_Float := Xq / Step_N;
            Slot : Long_Float;
         begin
            if Pos >= Long_Float (N - 1) then
               Slot := Value (Series, N - 1);
            else
               declare
                  Index : constant Natural := Natural (Long_Float'Floor (Pos));
                  T : constant Long_Float := Pos - Long_Float (Index);
               begin
                  Slot := Value (Series, Index) * (1.0 - T)
                    + Value (Series, Index + 1) * T;
               end;
            end if;
            Output (Output'First + J) := Slot;
         end;
      end loop;
   end Linear_Samples;

   procedure Cubic_Samples
     (Series : Sample_Array;
      Output : out Sample_Array)
   is
      N : constant Natural := Series'Length;
      M : constant Natural := Output'Length;
      H : constant Long_Float := 1.0 / Long_Float (N);
      Step_M : constant Long_Float := 1.0 / Long_Float (M);
      Y : array (0 .. N - 1) of Long_Float;
      S : array (0 .. N - 1) of Long_Float := (others => 0.0);
      Slope : array (0 .. N - 2) of Long_Float;

      procedure Evaluate (Xq : Long_Float; Slot : out Long_Float) is
         Pos : constant Long_Float := Xq / H;
         Index : Natural;
         T, H00, H10, H01, H11 : Long_Float;
      begin
         if Pos >= Long_Float (N - 1) then
            Slot := Y (N - 1);
            return;
         end if;
         Index := Natural (Long_Float'Floor (Pos));
         T := Pos - Long_Float (Index);
         H00 := (2.0 * T - 3.0) * T * T + 1.0;
         H10 := ((T - 2.0) * T + 1.0) * T;
         H01 := (-2.0 * T + 3.0) * T * T;
         H11 := (T - 1.0) * T * T;
         Slot := H00 * Y (Index) + H10 * H * S (Index)
           + H01 * Y (Index + 1) + H11 * H * S (Index + 1);
      end Evaluate;

      procedure Slopes_Parabola is
         Dx0 : constant Long_Float := H;
         Dx1 : constant Long_Float := H;
         B0 : constant Long_Float := 2.0 * Slope (0);
         B1 : constant Long_Float :=
           3.0 * (Dx0 * Slope (1) + Dx1 * Slope (0));
         B2 : constant Long_Float := 2.0 * Slope (1);
         --  Eliminate the 3x3 not-a-knot system (SciPy, n = 3).
         A11 : constant Long_Float := 2.0 * Dx0 + Dx1;
         Rhs1 : constant Long_Float := B1 - Dx1 * B0;
         A12 : constant Long_Float := Dx0;
         Tail : constant Long_Float := 1.0 - A12 / A11;
         Rhs2 : constant Long_Float := B2 - Rhs1 / A11;
      begin
         S (2) := Rhs2 / Tail;
         S (1) := (Rhs1 - A12 * S (2)) / A11;
         S (0) := B0 - S (1);
      end Slopes_Parabola;

      procedure Slopes_Not_A_Knot is
         Lower : array (0 .. N - 1) of Long_Float := (others => 0.0);
         Diag : array (0 .. N - 1) of Long_Float := (others => 0.0);
         Upper : array (0 .. N - 1) of Long_Float := (others => 0.0);
         Rhs : array (0 .. N - 1) of Long_Float := (others => 0.0);
         Cp : array (0 .. N - 1) of Long_Float := (others => 0.0);
         Dp : array (0 .. N - 1) of Long_Float := (others => 0.0);
         Dlt : Long_Float;
         W : Long_Float;
      begin
         for I in 1 .. N - 2 loop
            Lower (I) := H;
            Diag (I) := 4.0 * H;
            Upper (I) := H;
            Rhs (I) := 3.0 * H * (Slope (I - 1) + Slope (I));
         end loop;

         Dlt := 2.0 * H;
         Diag (0) := H;
         Upper (0) := Dlt;
         Rhs (0) := ((H + 2.0 * Dlt) * H * Slope (0) + H * H * Slope (1)) / Dlt;

         Dlt := 2.0 * H;
         Lower (N - 1) := Dlt;
         Diag (N - 1) := H;
         Rhs (N - 1) :=
           (H * H * Slope (N - 3) + (2.0 * Dlt + H) * H * Slope (N - 2)) / Dlt;

         Cp (0) := Upper (0) / Diag (0);
         Dp (0) := Rhs (0) / Diag (0);
         for I in 1 .. N - 1 loop
            W := Diag (I) - Lower (I) * Cp (I - 1);
            if I < N - 1 then
               Cp (I) := Upper (I) / W;
            end if;
            Dp (I) := (Rhs (I) - Lower (I) * Dp (I - 1)) / W;
         end loop;
         S (N - 1) := Dp (N - 1);
         for I in reverse 0 .. N - 2 loop
            S (I) := Dp (I) - Cp (I) * S (I + 1);
         end loop;
      end Slopes_Not_A_Knot;

   begin
      for I in 0 .. N - 1 loop
         Y (I) := Value (Series, I);
      end loop;
      for I in 0 .. N - 2 loop
         Slope (I) := (Y (I + 1) - Y (I)) / H;
      end loop;

      if N = 2 then
         S (0) := Slope (0);
         S (1) := Slope (0);
      elsif N = 3 then
         Slopes_Parabola;
      else
         Slopes_Not_A_Knot;
      end if;

      for J in 0 .. M - 1 loop
         declare
            Slot : Long_Float;
         begin
            Evaluate (Long_Float (J) * Step_M, Slot);
            Output (Output'First + J) := Slot;
         end;
      end loop;
   end Cubic_Samples;

   procedure Resample
     (Series       : Sample_Array;
      FS           : Hertz;
      Target_FS    : Hertz;
      Method       : Interpolation;
      Output       : out Sample_Array;
      Interpolated : out Boolean)
   is
      N : constant Natural := Series'Length;
      M : constant Natural := Resampled_Length (N, FS, Target_FS);
   begin
      Interpolated := False;
      if Output'Length /= M then
         raise Invalid_Argument with "resample output has the wrong length";
      end if;
      if N = 0 then
         return;
      end if;
      if M = 0 then
         raise Invalid_Argument with "resampled length rounded to zero";
      end if;
      if M = N then
         for I in 0 .. N - 1 loop
            Output (Output'First + I) := Value (Series, I);
         end loop;
         return;
      end if;
      Interpolated := True;
      if N = 1 then
         Output := (others => Value (Series, 0));
         return;
      end if;
      case Method is
         when Linear =>
            Linear_Samples (Series, Output);
         when Cubic =>
            Cubic_Samples (Series, Output);
      end case;
   end Resample;

   function Frame_Count
     (Series_Length : Natural;
      Frame_Length  : Positive;
      Hop           : Positive) return Natural
   is
   begin
      if Series_Length < Frame_Length then
         return 0;
      end if;
      return 1 + (Series_Length - Frame_Length) / Hop;
   end Frame_Count;

   procedure Windows
     (Series_Length : Natural;
      Frame_Length  : Positive;
      Hop           : Positive;
      Frames        : out Window_Array;
      Count         : out Natural)
   is
      N : constant Natural := Frame_Count (Series_Length, Frame_Length, Hop);
   begin
      if N > Frames'Length then
         raise Capacity_Exceeded with "window buffer is too small";
      end if;
      Frames := (others => (Offset => 0, Length => Frame_Length));
      if N = 0 then
         Count := 0;
         return;
      end if;
      for I in 0 .. N - 1 loop
         declare
            Off : constant Long_Integer :=
              Long_Integer (I) * Long_Integer (Hop);
         begin
            if Off > Long_Integer (Natural'Last) then
               raise Invalid_Argument with "window offset overflows";
            end if;
            Frames (Frames'First + I) :=
              (Offset => Natural (Off), Length => Frame_Length);
         end;
      end loop;
      Count := N;
   end Windows;

   procedure Copy_Frame
     (Series : Sample_Array;
      Frame  : Window;
      Output : out Sample_Array)
   is
   begin
      if Output'Length /= Frame.Length then
         raise Invalid_Argument with "frame output has the wrong length";
      end if;
      if Frame.Offset > Series'Length
        or else Frame.Length > Series'Length - Frame.Offset
      then
         raise Invalid_Argument with "frame is outside the series";
      end if;
      for I in 0 .. Frame.Length - 1 loop
         Output (Output'First + I) :=
           Series (Series'First + Frame.Offset + I);
      end loop;
   end Copy_Frame;

   package Index_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Natural);

   type Work_Peak is record
      Index      : Natural := 0;
      Prominence : Long_Float := 0.0;
      Width      : Long_Float := 0.0;
   end record;

   package Work_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Work_Peak);

   procedure Collect_Maxima
     (Series  : Sample_Array;
      Invert  : Boolean;
      Indices : in out Index_Vectors.Vector)
   is
      function At_Offset (Offset : Natural) return Long_Float is
         V : constant Long_Float := Value (Series, Offset);
      begin
         if Invert then
            return -V;
         else
            return V;
         end if;
      end At_Offset;

      N : constant Natural := Series'Length;
      I : Natural;
      I_Max : Natural;
      I_Ahead : Natural;
   begin
      Indices.Clear;
      if N < 3 then
         return;
      end if;
      I := 1;
      I_Max := N - 1;
      while I < I_Max loop
         if At_Offset (I - 1) < At_Offset (I) then
            I_Ahead := I + 1;
            while I_Ahead < I_Max and then At_Offset (I_Ahead) = At_Offset (I) loop
               I_Ahead := I_Ahead + 1;
            end loop;
            if At_Offset (I_Ahead) < At_Offset (I) then
               declare
                  Left_Edge : constant Natural := I;
                  Right_Edge : constant Natural := I_Ahead - 1;
               begin
                  Indices.Append
                    (Natural
                       ((Long_Integer (Left_Edge) + Long_Integer (Right_Edge)) / 2));
               end;
            end if;
            I := I_Ahead;
         else
            I := I + 1;
         end if;
      end loop;
   end Collect_Maxima;

   procedure Measure_Peak
     (Series     : Sample_Array;
      Peak       : Natural;
      Prominence : out Long_Float;
      Width      : out Long_Float)
   is
      N : constant Natural := Series'Length;
      Peak_Val : constant Long_Float := Value (Series, Peak);
      I : Natural;
      Left_Base : Natural;
      Right_Base : Natural;
      Left_Min : Long_Float;
      Right_Min : Long_Float;
      Height : Long_Float;
      Left_Ip : Long_Float;
      Right_Ip : Long_Float;
   begin
      I := Peak;
      Left_Base := Peak;
      Left_Min := Peak_Val;
      loop
         if Value (Series, I) < Left_Min then
            Left_Min := Value (Series, I);
            Left_Base := I;
         end if;
         exit when I = 0;
         exit when Value (Series, I - 1) > Peak_Val;
         I := I - 1;
      end loop;

      I := Peak;
      Right_Base := Peak;
      Right_Min := Peak_Val;
      loop
         if Value (Series, I) < Right_Min then
            Right_Min := Value (Series, I);
            Right_Base := I;
         end if;
         exit when I = N - 1;
         exit when Value (Series, I + 1) > Peak_Val;
         I := I + 1;
      end loop;

      Prominence := Peak_Val - Long_Float'Max (Left_Min, Right_Min);
      Height := Peak_Val - Prominence * 0.5;

      I := Peak;
      while I > Left_Base and then Height < Value (Series, I) loop
         I := I - 1;
      end loop;
      Left_Ip := Long_Float (I);
      if Value (Series, I) < Height then
         declare
            Cur : constant Long_Float := Value (Series, I);
            Next : constant Long_Float := Value (Series, I + 1);
         begin
            if Next /= Cur then
               Left_Ip := Left_Ip + (Height - Cur) / (Next - Cur);
            end if;
         end;
      end if;

      I := Peak;
      while I < Right_Base and then Height < Value (Series, I) loop
         I := I + 1;
      end loop;
      Right_Ip := Long_Float (I);
      if Value (Series, I) < Height then
         declare
            Cur : constant Long_Float := Value (Series, I);
            Prev : constant Long_Float := Value (Series, I - 1);
         begin
            if Prev /= Cur then
               Right_Ip := Right_Ip - (Height - Cur) / (Prev - Cur);
            end if;
         end;
      end if;
      Width := Right_Ip - Left_Ip;
   end Measure_Peak;

   procedure Find_Peaks
     (Series : Sample_Array;
      Peaks  : out Peak_Array;
      Count  : out Natural;
      Limits : Height_Limits := (others => <>))
   is
      Maxima : Index_Vectors.Vector;
      Troughs : Index_Vectors.Vector;
      Raw : Work_Vectors.Vector;
      Kept : Work_Vectors.Vector;

      procedure Keep_Absolute is
      begin
         for Item of Raw loop
            if (Limits.Use_Min
                  and then Item.Prominence < Limits.Min_Prominence)
              or else (Limits.Use_Max
                  and then Item.Prominence > Limits.Max_Prominence)
            then
               null;
            else
               Kept.Append (Item);
            end if;
         end loop;
      end Keep_Absolute;

      procedure Keep_Relative is
         N : constant Long_Float := Long_Float (Kept.Length);
         Mean : Long_Float := 0.0;
         Acc : Long_Float := 0.0;
         Std : Long_Float;
         Filtered : Work_Vectors.Vector;
      begin
         if (not Limits.Use_Rel_Min and then not Limits.Use_Rel_Max)
           or else Natural (Kept.Length) < 2
         then
            return;
         end if;
         for Item of Kept loop
            Mean := Mean + Item.Prominence;
         end loop;
         Mean := Mean / N;
         for Item of Kept loop
            declare
               Delta_P : constant Long_Float := Item.Prominence - Mean;
            begin
               Acc := Acc + Delta_P * Delta_P;
            end;
         end loop;
         Std := Ada.Numerics.Long_Elementary_Functions.Sqrt (Acc / (N - 1.0));
         --  A zero deviation makes the z-score NaN in NeuroKit, and a
         --  NaN comparison keeps the peak. Keep every peak in that case.
         if Std = 0.0 then
            return;
         end if;
         for Item of Kept loop
            declare
               Z : constant Long_Float := (Item.Prominence - Mean) / Std;
               Drop : Boolean := False;
            begin
               if Limits.Use_Rel_Min and then Z < Limits.Rel_Min then
                  Drop := True;
               end if;
               if Limits.Use_Rel_Max and then Z > Limits.Rel_Max then
                  Drop := True;
               end if;
               if not Drop then
                  Filtered.Append (Item);
               end if;
            end;
         end loop;
         Kept := Filtered;
      end Keep_Relative;

      function Closest_Trough
        (Peak_Index : Natural;
         Before     : Boolean) return Integer
      is
         Found : Integer := -1;
      begin
         if Before then
            for Trough of Troughs loop
               if Trough < Peak_Index then
                  Found := Integer (Trough);
               end if;
            end loop;
         else
            for Trough of Troughs loop
               if Trough > Peak_Index then
                  return Integer (Trough);
               end if;
            end loop;
         end if;
         return Found;
      end Closest_Trough;

   begin
      Peaks := (others => (others => <>));
      Count := 0;
      Collect_Maxima (Series, Invert => False, Indices => Maxima);
      for Peak_Index of Maxima loop
         declare
            Item : Work_Peak;
         begin
            Item.Index := Peak_Index;
            Measure_Peak (Series, Peak_Index, Item.Prominence, Item.Width);
            Raw.Append (Item);
         end;
      end loop;
      Keep_Absolute;
      Keep_Relative;

      if Natural (Kept.Length) > Peaks'Length then
         raise Capacity_Exceeded with "peak buffer is too small";
      end if;

      Collect_Maxima (Series, Invert => True, Indices => Troughs);
      Count := Natural (Kept.Length);
      if Count = 0 then
         return;
      end if;
      for I in 0 .. Count - 1 loop
         declare
            Item : constant Work_Peak := Kept (I + 1);
            Slot : Peak;
         begin
            Slot.Index := Item.Index;
            Slot.Prominence := Item.Prominence;
            Slot.Width := Item.Width;
            Slot.Onset := Closest_Trough (Item.Index, Before => True);
            Slot.Right_Trough := Closest_Trough (Item.Index, Before => False);
            Slot.Has_Distance := False;
            Slot.Distance := 0.0;
            if Count > 2 then
               declare
                  Best : Long_Float := 0.0;
                  Any : Boolean := False;
                  Gap : Long_Float;
               begin
                  if I > 0 then
                     Best := Long_Float (Item.Index - Kept (I).Index);
                     Any := True;
                  end if;
                  if I + 1 < Count then
                     Gap := Long_Float (Kept (I + 2).Index - Item.Index);
                     if not Any or else Gap < Best then
                        Best := Gap;
                     end if;
                     Any := True;
                  end if;
                  Slot.Has_Distance := Any;
                  Slot.Distance := Best;
               end;
            end if;
            Peaks (Peaks'First + I) := Slot;
         end;
      end loop;
   end Find_Peaks;

   procedure Zero_Crossings
     (Series       : Sample_Array;
      Crossings    : out Crossing_Array;
      Count        : out Natural;
      Want_Rising  : Boolean := True;
      Want_Falling : Boolean := True)
   is
      N : constant Natural := Series'Length;
      Written : Natural := 0;
   begin
      Crossings := (others => (others => <>));
      Count := 0;
      if N < 2 then
         return;
      end if;
      for I in 1 .. N - 1 loop
         declare
            Left_V : constant Long_Float := Value (Series, I - 1);
            Right_V : constant Long_Float := Value (Series, I);
            Direction : Crossing_Direction;
            Emit : Boolean := False;
         begin
            if Want_Rising and then Left_V < 0.0 and then Right_V >= 0.0 then
               Direction := Rising;
               Emit := True;
            elsif Want_Falling and then Left_V > 0.0 and then Right_V <= 0.0 then
               Direction := Falling;
               Emit := True;
            end if;
            if Emit then
               if Written >= Crossings'Length then
                  raise Capacity_Exceeded with "crossing buffer is too small";
               end if;
               declare
                  Fraction : Long_Float;
               begin
                  if Right_V = Left_V then
                     Fraction := 0.0;
                  else
                     Fraction := (0.0 - Left_V) / (Right_V - Left_V);
                  end if;
                  Crossings (Crossings'First + Written) :=
                    (Direction => Direction,
                     Left => I - 1,
                     Fraction => Fraction);
               end;
               Written := Written + 1;
            end if;
         end;
      end loop;
      Count := Written;
   end Zero_Crossings;

   procedure Moving_Average
     (Series : Sample_Array;
      Window : Positive;
      Output : out Sample_Array)
   is
      type Buffer is access Sample_Array;
      procedure Free is new Ada.Unchecked_Deallocation (Sample_Array, Buffer);

      N : constant Natural := Series'Length;
      Edge_Wide : constant Long_Integer := 3 * Long_Integer (Window);
      Ext : Buffer := null;
      Fwd : Buffer := null;
      Rev : Buffer := null;

      procedure Boxcar (Input : Sample_Array; Target : out Sample_Array) is
         Length : constant Natural := Input'Length;
      begin
         for I in 0 .. Length - 1 loop
            declare
               Acc : Long_Float := 0.0;
               First_K : Integer;
            begin
               if I + 1 >= Window then
                  First_K := I + 1 - Window;
               else
                  First_K := 0;
               end if;
               for K in First_K .. I loop
                  Acc := Acc + Input (Input'First + Natural (K));
               end loop;
               Target (Target'First + I) := Acc / Long_Float (Window);
            end;
         end loop;
      end Boxcar;

   begin
      if Output'Length /= N then
         raise Invalid_Argument with "moving-average output has the wrong length";
      end if;
      if Long_Integer (N) <= Edge_Wide then
         raise Invalid_Argument with
           "series must be longer than 3 * the moving-average window";
      end if;

      declare
         Edge : constant Natural := Natural (Edge_Wide);
         Ext_Len : constant Natural := N + 2 * Edge;
      begin
         Ext := new Sample_Array (0 .. Ext_Len - 1);
         Fwd := new Sample_Array (0 .. Ext_Len - 1);
         Rev := new Sample_Array (0 .. Ext_Len - 1);

         for K in 0 .. Edge - 1 loop
            Ext (K) := 2.0 * Value (Series, 0)
              - Value (Series, Edge - K);
            Ext (Edge + N + K) := 2.0 * Value (Series, N - 1)
              - Value (Series, N - 2 - K);
         end loop;
         for I in 0 .. N - 1 loop
            Ext (Edge + I) := Value (Series, I);
         end loop;

         Boxcar (Ext.all, Fwd.all);
         for I in 0 .. Ext_Len - 1 loop
            Rev (I) := Fwd (Ext_Len - 1 - I);
         end loop;
         Boxcar (Rev.all, Fwd.all);
         for I in 0 .. N - 1 loop
            Output (Output'First + I) := Fwd (Ext_Len - 1 - (Edge + I));
         end loop;

         Free (Ext);
         Free (Fwd);
         Free (Rev);
      exception
         when others =>
            Free (Ext);
            Free (Fwd);
            Free (Rev);
            raise;
      end;
   end Moving_Average;

   function Boxcar_Length (FS, Cutoff : Long_Float) return Positive is
      W : constant Long_Float := Long_Float'Floor (FS / Cutoff);
   begin
      if W < 1.0 or else W > Long_Float (Positive'Last) then
         raise Invalid_Argument with "moving-average window is out of range";
      end if;
      return Positive (W);
   end Boxcar_Length;

   procedure Band_Filter
     (Series  : Sample_Array;
      FS      : Hertz;
      Low_Hz  : Hertz;
      High_Hz : Hertz;
      Output  : out Sample_Array;
      Gate    : out Quality)
   is
      Cutoff : Hertz;
   begin
      if Output'Length /= Series'Length then
         raise Invalid_Argument with "filter output has the wrong length";
      end if;
      if Low_Hz < 0.0 or else High_Hz < 0.0 then
         raise Invalid_Argument with "cutoffs must be non-negative";
      end if;
      if Low_Hz = 0.0 and then High_Hz = 0.0 then
         raise Invalid_Argument with "a low-cut or a high-cut is required";
      end if;
      if Low_Hz > 0.0 and then High_Hz > 0.0 and then Low_Hz >= High_Hz then
         raise Invalid_Argument with "band low-cut must be below high-cut";
      end if;

      if High_Hz > 0.0 then
         Cutoff := High_Hz;
      else
         Cutoff := Low_Hz;
      end if;

      Output := (others => 0.0);
      if FS <= 0.0 then
         Gate := (Refuse, None, Non_Positive_Rate);
         return;
      end if;
      if FS <= 2.0 * Cutoff then
         Gate := (Refuse, None, Below_Minimum);
         return;
      end if;
      if FS < 4.0 * Cutoff then
         Gate := (Degrade, Low, Below_Recommended);
      else
         Gate := (Enable, High, Rate_Accepted);
      end if;

      if Low_Hz > 0.0 and then High_Hz > 0.0 then
         declare
            Wh : constant Positive := Boxcar_Length (FS, High_Hz);
            Wl : constant Positive := Boxcar_Length (FS, Low_Hz);
            Smoothed : Sample_Array (Series'Range);
            Slow : Sample_Array (Series'Range);
         begin
            Moving_Average (Series, Wh, Smoothed);
            Moving_Average (Smoothed, Wl, Slow);
            for I in Series'Range loop
               Output (I) := Smoothed (I) - Slow (I);
            end loop;
         end;
      elsif High_Hz > 0.0 then
         Moving_Average (Series, Boxcar_Length (FS, High_Hz), Output);
      else
         declare
            Slow : Sample_Array (Series'Range);
         begin
            Moving_Average (Series, Boxcar_Length (FS, Low_Hz), Slow);
            for I in Series'Range loop
               Output (I) := Series (I) - Slow (I);
            end loop;
         end;
      end if;
   end Band_Filter;

end Medalg.Common;
