with Ada.Command_Line;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Strings.Fixed;
with Ada.Text_IO;

with Harness;
with Medalg.Common;

procedure Medalg_Tests is
   use Medalg.Common;
   use Harness;

   function Artifact_Dir return String is
      Env : constant String :=
        Ada.Environment_Variables.Value ("MEDALG_ARTIFACT_DIR", "");
   begin
      if Env'Length > 0 then
         return Env;
      end if;
      return "ci-output";
   end Artifact_Dir;

   function Contains (Haystack, Needle : String) return Boolean is
     (Ada.Strings.Fixed.Index (Haystack, Needle) > 0);

   procedure Compare_Series
     (Name : String;
      Got, Expected : Sample_Array;
      Tol : Long_Float)
   is
      Max_Error : Long_Float := 0.0;
      Mismatches : Natural := 0;
   begin
      Check (Got'Length = Expected'Length, Name & " length");
      if Got'Length /= Expected'Length then
         Note (Name & " ada=" & Natural'Image (Got'Length)
            & " reference=" & Natural'Image (Expected'Length));
         return;
      end if;
      for I in 0 .. Expected'Length - 1 loop
         declare
            Diff : constant Long_Float :=
              abs (Got (Got'First + I) - Expected (Expected'First + I));
         begin
            if Diff > Max_Error then
               Max_Error := Diff;
            end if;
            if Diff > Tol then
               Mismatches := Mismatches + 1;
               if Mismatches <= 3 then
                  Check_Close
                    (Got (Got'First + I), Expected (Expected'First + I), Tol,
                     Name & " sample" & Natural'Image (I), Max_Error);
               end if;
            end if;
         end;
      end loop;
      Check (Mismatches = 0, Name & " within tolerance");
      Note (Name & " max_abs=" & Long_Float'Image (Max_Error)
         & " tol=" & Long_Float'Image (Tol)
         & " mismatches=" & Natural'Image (Mismatches));
   end Compare_Series;

   procedure Compare_Peaks
     (Name : String;
      Series : Sample_Array;
      Limits : Height_Limits;
      Reference : Ref_Peak_Array)
   is
      Prom_Tol : constant Long_Float := 1.0e-6;
      Width_Tol : constant Long_Float := 1.0e-6;
      Dist_Tol : constant Long_Float := 1.0e-9;
      Found : Peak_Array (0 .. Series'Length);
      Count : Natural;
      Max_Prom : Long_Float := 0.0;
      Max_Width : Long_Float := 0.0;
      Mismatches : Natural := 0;

      procedure Bad (Detail : String) is
      begin
         Mismatches := Mismatches + 1;
         if Mismatches <= 5 then
            Check (False, Name & " " & Detail);
         end if;
      end Bad;
   begin
      Find_Peaks (Series, Found, Count, Limits);
      Check (Count = Reference'Length, Name & " count");
      if Count /= Reference'Length then
         Note (Name & " ada=" & Natural'Image (Count)
            & " reference=" & Natural'Image (Reference'Length));
         return;
      end if;
      for I in 0 .. Count - 1 loop
         declare
            Got : Peak renames Found (I);
            Exp : Ref_Peak renames Reference (Reference'First + I);
            Prom_Diff : constant Long_Float :=
              abs (Got.Prominence - Exp.Prominence);
            Width_Diff : constant Long_Float := abs (Got.Width - Exp.Width);
         begin
            if Prom_Diff > Max_Prom then
               Max_Prom := Prom_Diff;
            end if;
            if Width_Diff > Max_Width then
               Max_Width := Width_Diff;
            end if;
            if Got.Index /= Natural (Exp.Index) then
               Bad ("index" & Natural'Image (I)
                  & " ada=" & Natural'Image (Got.Index)
                  & " ref=" & Integer'Image (Exp.Index));
            end if;
            if Prom_Diff > Prom_Tol then
               Bad ("prominence" & Natural'Image (I));
            end if;
            if Width_Diff > Width_Tol then
               Bad ("width" & Natural'Image (I));
            end if;
            if Got.Has_Distance /= Exp.Has_Distance then
               Bad ("distance flag" & Natural'Image (I));
            elsif Exp.Has_Distance
              and then abs (Got.Distance - Exp.Distance) > Dist_Tol
            then
               Bad ("distance" & Natural'Image (I));
            end if;
            if Got.Onset /= Exp.Onset then
               Bad ("onset" & Natural'Image (I)
                  & " ada=" & Integer'Image (Got.Onset)
                  & " ref=" & Integer'Image (Exp.Onset));
            end if;
            if Got.Right_Trough /= Exp.Right_Trough then
               Bad ("right trough" & Natural'Image (I)
                  & " ada=" & Integer'Image (Got.Right_Trough)
                  & " ref=" & Integer'Image (Exp.Right_Trough));
            end if;
         end;
      end loop;
      Check (Mismatches = 0, Name & " fields");
      Note (Name & " peaks=" & Natural'Image (Count)
         & " max_prominence_abs=" & Long_Float'Image (Max_Prom)
         & " max_width_abs=" & Long_Float'Image (Max_Width)
         & " mismatches=" & Natural'Image (Mismatches));
   end Compare_Peaks;

   procedure Test_Gates is
      Q : Quality;
   begin
      Q := Sampling_Gate (50.0, 100.0, 250.0);
      Check (Q.Action = Refuse and then Q.Reason = Below_Minimum
         and then Q.Confidence = None, "gate 50 Hz below minimum refuses");
      Q := Sampling_Gate (100.0, 100.0, 250.0);
      Check (Q.Action = Degrade and then Q.Confidence = Low,
         "gate 100 Hz on the minimum degrades");
      Q := Sampling_Gate (125.0, 100.0, 250.0);
      Check (Q.Action = Degrade and then Q.Reason = Below_Recommended,
         "gate 125 Hz degrades");
      Q := Sampling_Gate (250.0, 100.0, 250.0);
      Check (Q.Action = Enable and then Q.Confidence = High,
         "gate 250 Hz enables");
      Q := Sampling_Gate (500.0, 100.0, 250.0);
      Check (Q.Action = Enable, "gate 500 Hz enables");
      Q := Sampling_Gate (0.0, 100.0, 250.0);
      Check (Q.Action = Refuse and then Q.Reason = Non_Positive_Rate,
         "gate non-positive rate refuses");
      begin
         Q := Sampling_Gate (100.0, 250.0, 100.0);
         Check (False, "gate inconsistent limits must raise");
      exception
         when Invalid_Argument =>
            Check (True, "gate inconsistent limits raise");
      end;

      Q := Notch_Gate (50.0, True);
      Check (Q.Action = Not_Available and then Q.Reason = Feature_Unresolvable
         and then Q.Confidence = None,
         "notch 50 Hz with acceptable jSQI is not available");
      Q := Notch_Gate (50.0, False);
      Check (Q.Action = Not_Available and then Q.Reason = Feature_Unresolvable,
         "notch 50 Hz with poor jSQI is still a rate failure");
      Q := Notch_Gate (100.0, True);
      Check (Q.Action = Degrade and then Q.Confidence = Low,
         "notch 100 Hz degrades when jSQI allows it");
      Q := Notch_Gate (125.0, True);
      Check (Q.Action = Degrade and then Q.Reason = Feature_Low_Confidence,
         "notch 125 Hz degrades and flags low confidence");
      Q := Notch_Gate (125.0, False);
      Check (Q.Action = Not_Available and then Q.Reason = Quality_Insufficient,
         "notch 125 Hz is not available when jSQI fails");
      Q := Notch_Gate (249.0, True);
      Check (Q.Action = Degrade, "notch 249 Hz still degrades");
      Q := Notch_Gate (250.0, True);
      Check (Q.Action = Enable and then Q.Confidence = High,
         "notch 250 Hz enables when jSQI allows it");
      Q := Notch_Gate (250.0, False);
      Check (Q.Action = Not_Available and then Q.Reason = Quality_Insufficient,
         "notch 250 Hz is not available when jSQI fails");
      Q := Notch_Gate (500.0, True);
      Check (Q.Action = Enable, "notch 500 Hz enables when jSQI allows it");
      Q := Notch_Gate (0.0, True);
      Check (Q.Action = Refuse and then Q.Reason = Non_Positive_Rate,
         "notch non-positive rate refuses");
   end Test_Gates;

   procedure Test_Notch_JSON (Art : String) is
      Buf : String (1 .. 2048);
      Last : Natural;

      procedure One
        (FS : Hertz;
         JSQI : Boolean;
         File_Name, Quality, Note : String)
      is
      begin
         Write_Notch_Marker_JSON (Buf, Last, FS, JSQI);
         declare
            Doc : constant String := Buf (1 .. Last);
         begin
            Write_Text (Art & "/" & File_Name, Doc);
            Check (Contains (Doc, """quality"": """ & Quality & """"),
               File_Name & " quality " & Quality);
            Check (Contains (Doc, """markers"": []"), File_Name & " markers empty");
            Check (not Contains (Doc, """kind"""), File_Name & " invents no marker kind");
            Check (Contains (Doc, Note), File_Name & " note");
         end;
      end One;
   begin
      One (50.0, True, "notch_50hz_jsqi_good.json", "not_available", "below 100 Hz");
      One (50.0, False, "notch_50hz_jsqi_poor.json", "not_available", "below 100 Hz");
      One (125.0, True, "notch_125hz_jsqi_good.json", "degraded", "low confidence");
      One (125.0, False, "notch_125hz_jsqi_poor.json", "not_available", "jSQI");
      One (250.0, True, "notch_250hz_jsqi_good.json", "enabled", "gate enabled");
      One (250.0, False, "notch_250hz_jsqi_poor.json", "not_available", "jSQI");
   end Test_Notch_JSON;

   procedure Test_Windows is
      Frames : Window_Array (0 .. 7);
      Count : Natural;
      Series : Sample_Array (0 .. 9);
      Frame : Sample_Array (0 .. 3);
   begin
      for I in Series'Range loop
         Series (I) := Sample (I);
      end loop;
      Check (Frame_Count (10, 4, 2) = 4, "four full frames of length 4 hop 2");
      Windows (10, 4, 2, Frames, Count);
      Check (Count = 4, "window count");
      Check (Frames (0).Offset = 0 and then Frames (1).Offset = 2
         and then Frames (2).Offset = 4 and then Frames (3).Offset = 6,
         "window offsets 0,2,4,6");
      Copy_Frame (Series, Frames (1), Frame);
      Check (Frame (0) = 2.0 and then Frame (1) = 3.0
         and then Frame (2) = 4.0 and then Frame (3) = 5.0,
         "copied frame is samples 2..5");
      Check (Frame_Count (10, 4, 3) = 3, "hop 3 drops the partial tail");
      Check (Frame_Count (3, 4, 1) = 0, "frame longer than the series is empty");
      begin
         Windows (10, 4, 2, Frames (0 .. 0), Count);
         Check (False, "short window buffer must raise");
      exception
         when Capacity_Exceeded =>
            Check (True, "short window buffer raises");
      end;
   end Test_Windows;

   procedure Test_Crossings is
      Series : constant Sample_Array (0 .. 5) :=
        (-1.0, -0.5, 0.5, 1.0, 0.5, -0.5);
      Found : Crossing_Array (0 .. 3);
      Count : Natural;
   begin
      Zero_Crossings (Series, Found, Count);
      Check (Count = 2, "two zero crossings");
      Check (Found (0).Direction = Rising and then Found (0).Left = 1
         and then abs (Found (0).Fraction - 0.5) < 1.0e-12,
         "rising zero halfway between samples 1 and 2");
      Check (Found (1).Direction = Falling and then Found (1).Left = 4
         and then abs (Found (1).Fraction - 0.5) < 1.0e-12,
         "falling zero halfway between samples 4 and 5");
      Zero_Crossings (Series, Found, Count, Want_Rising => False);
      Check (Count = 1 and then Found (0).Direction = Falling,
         "falling-only crossings");
   end Test_Crossings;

   procedure Test_Resample_Rules is
      Series : constant Sample_Array (0 .. 3) := (1.0, 2.0, 3.0, 4.0);
      Same : Sample_Array (0 .. 3);
      One : constant Sample_Array (0 .. 0) := (0 => 4.0);
      Empty : Sample_Array (1 .. 0);
      Interpolated : Boolean;
   begin
      Check (Resampled_Length (3, 2.0, 1.0) = 2,
         "half-to-even rounds 1.5 up to 2");
      Check (Resampled_Length (5, 2.0, 1.0) = 2,
         "half-to-even rounds 2.5 down to 2");
      Check (Resampled_Length (3600, 360.0, 125.0) = 1250,
         "mitdb 10 s at 360 Hz is 1250 samples at 125 Hz");
      Resample (Series, 100.0, 100.0, Linear, Same, Interpolated);
      Check (not Interpolated, "equal length does not interpolate");
      Check (Same (0) = 1.0 and then Same (3) = 4.0, "equal length copies samples");
      begin
         Resample (One, 2.0, 1.0, Linear, Empty, Interpolated);
         Check (False, "length rounded to zero must raise");
      exception
         when Invalid_Argument =>
            Check (True, "length rounded to zero raises");
      end;
      begin
         declare
            Unused : constant Natural := Resampled_Length (8, 0.0, 10.0);
         begin
            Check (Unused /= 0, "non-positive rate must raise");
         end;
      exception
         when Invalid_Argument =>
            Check (True, "non-positive resample rate raises");
      end;
   end Test_Resample_Rules;

   procedure Test_Series_File
     (Name, Input, Reference : String;
      FS, Target : Hertz;
      Method : Interpolation;
      Tol : Long_Float;
      Plot : String)
   is
      Source : constant Series_Access := Load_Series (Input);
      Expect : constant Series_Access := Load_Series (Reference);
      Length : constant Natural :=
        Resampled_Length (Source.all'Length, FS, Target);
      Output : Sample_Array (0 .. Length - 1);
      Interpolated : Boolean;
   begin
      Resample (Source.all, FS, Target, Method, Output, Interpolated);
      Check (Interpolated, Name & " sets the interpolated flag");
      Compare_Series (Name, Output, Expect.all, Tol);
      if Plot'Length > 0 and then Output'Length = Expect.all'Length then
         Plot_Overlay (Plot, Name, Output, Expect.all);
      end if;
   end Test_Series_File;

   procedure Test_Filter (Art : String) is
      Constant_S : constant Sample_Array (0 .. 399) := (others => 3.0);
      Output : Sample_Array (0 .. 399);
      Gate : Quality;
      Max_Abs : Long_Float;
      Noisy : Series_Access;
      Expect : Series_Access;
   begin
      Band_Filter (Constant_S, 250.0, 0.0, 25.0, Output, Gate);
      Check (Gate.Action = Enable and then Gate.Confidence = High,
         "low-pass at 4x cutoff enables");
      Max_Abs := 0.0;
      for V of Output loop
         Max_Abs := Long_Float'Max (Max_Abs, abs (V - 3.0));
      end loop;
      Check (Max_Abs < 1.0e-12, "moving average of a constant is the constant");

      Band_Filter (Constant_S, 250.0, 5.0, 0.0, Output, Gate);
      Check (Gate.Action = Enable, "high-pass at a high rate enables");
      Max_Abs := 0.0;
      for V of Output loop
         Max_Abs := Long_Float'Max (Max_Abs, abs (V));
      end loop;
      Check (Max_Abs < 1.0e-12, "high-pass of a constant is zero");

      Band_Filter (Constant_S, 80.0, 0.0, 50.0, Output, Gate);
      Check (Gate.Action = Refuse and then Gate.Reason = Below_Minimum,
         "filter refuses at or below twice the cutoff");
      Max_Abs := 0.0;
      for V of Output loop
         Max_Abs := Long_Float'Max (Max_Abs, abs (V));
      end loop;
      Check (Max_Abs = 0.0, "refused filter writes zeros");

      Band_Filter (Constant_S, 150.0, 0.0, 50.0, Output, Gate);
      Check (Gate.Action = Degrade and then Gate.Confidence = Low
         and then Gate.Reason = Below_Recommended,
         "filter degrades between 2x and 4x the cutoff");

      Noisy := Load_Series ("tests/fixtures/filter_signal.csv");
      declare
         Filtered : Sample_Array (Noisy.all'Range);
      begin
         Band_Filter (Noisy.all, 250.0, 0.0, 50.0, Filtered, Gate);
         Check (Gate.Action = Enable, "powerline-equivalent 250 Hz filter enables");
         Expect := Load_Series ("tests/reference/filter_powerline_250.csv");
         Compare_Series
           ("filter powerline fs=250 high=50 vs signal_filter",
            Filtered, Expect.all, 1.0e-8);
         Plot_Overlay
           (Art & "/filter_powerline_250.svg",
            "Moving average vs NeuroKit powerline, fs=250 Hz",
            Filtered, Expect.all);

         Band_Filter (Noisy.all, 150.0, 0.0, 50.0, Filtered, Gate);
         Check (Gate.Action = Degrade,
            "powerline-equivalent 150 Hz filter degrades");
         Expect := Load_Series ("tests/reference/filter_powerline_150.csv");
         Compare_Series
           ("filter powerline fs=150 high=50 vs signal_filter",
            Filtered, Expect.all, 1.0e-8);

         Band_Filter (Noisy.all, 250.0, 5.0, 40.0, Filtered, Gate);
         Check (Gate.Action = Enable, "band filter at 250 Hz enables");
         Max_Abs := 0.0;
         for V of Filtered loop
            Max_Abs := Long_Float'Max (Max_Abs, abs (V));
         end loop;
         Check (Max_Abs > 1.0e-3, "band filter of the noisy sinusoid is not zero");
      end;
   end Test_Filter;

   procedure Test_Peaks (Art : String) is
      Signal : Series_Access;
      Reference : Peaks_Access;
      Limits : Height_Limits;
   begin
      Signal := Load_Series ("tests/fixtures/peak_signal.csv");
      Reference := Load_Peaks ("tests/reference/peaks_synthetic.csv");
      Compare_Peaks
        ("signal_findpeaks synthetic", Signal.all, (others => <>), Reference.all);

      Limits := (others => <>);
      Limits.Use_Min := True;
      Limits.Min_Prominence := 2.5;
      Reference := Load_Peaks ("tests/reference/peaks_absolute.csv");
      Compare_Peaks
        ("signal_findpeaks height_min=2.5", Signal.all, Limits, Reference.all);

      Limits := (others => <>);
      Limits.Use_Rel_Min := True;
      Limits.Rel_Min := 0.0;
      Reference := Load_Peaks ("tests/reference/peaks_relative.csv");
      Compare_Peaks
        ("signal_findpeaks relative_height_min=0", Signal.all, Limits, Reference.all);

      Signal := Load_Series ("tests/fixtures/mitdb100_mlii_10s.csv");
      Reference := Load_Peaks ("tests/reference/peaks_mitdb100.csv");
      Compare_Peaks
        ("signal_findpeaks mitdb 100 MLII 10 s",
         Signal.all, (others => <>), Reference.all);
      declare
         Found : Peak_Array (0 .. Signal.all'Length);
         Count : Natural;
      begin
         Find_Peaks (Signal.all, Found, Count);
         Plot_Peaks
           (Art & "/peaks_mitdb100.svg",
            "signal_findpeaks on MIT-BIH record 100 MLII, first 10 s",
            Signal.all, Found, Count);
      end;
   end Test_Peaks;

   Art : constant String := Artifact_Dir;
begin
   if not Ada.Directories.Exists ("tests/fixtures/sinusoid.csv") then
      Ada.Text_IO.Put_Line
        ("Run medalg_tests from the repository root (tests/fixtures is missing).");
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      return;
   end if;

   Begin_Run (Art);
   Note ("NeuroKit2 reference pin: 0.2.12");
   Note ("linear resample tolerance_abs=1.0e-8");
   Note ("cubic resample tolerance_abs=1.0e-6");
   Note ("moving-average tolerance_abs=1.0e-8");
   Note ("peak prominence and width tolerance_abs=1.0e-6; indices exact");

   Test_Gates;
   Test_Notch_JSON (Art);
   Test_Windows;
   Test_Crossings;
   Test_Resample_Rules;
   Test_Series_File
     ("resample linear sinusoid 250 to 80",
      "tests/fixtures/sinusoid.csv",
      "tests/reference/resample_linear_sinusoid.csv",
      250.0, 80.0, Linear, 1.0e-8,
      Art & "/resample_linear_sinusoid.svg");
   Test_Series_File
     ("resample cubic sinusoid 250 to 80",
      "tests/fixtures/sinusoid.csv",
      "tests/reference/resample_cubic_sinusoid.csv",
      250.0, 80.0, Cubic, 1.0e-6,
      Art & "/resample_cubic_sinusoid.svg");
   Test_Series_File
     ("resample linear mitdb 360 to 125",
      "tests/fixtures/mitdb100_mlii_10s.csv",
      "tests/reference/resample_linear_mitdb.csv",
      360.0, 125.0, Linear, 1.0e-8,
      Art & "/resample_linear_mitdb.svg");
   Test_Series_File
     ("resample cubic mitdb 360 to 125",
      "tests/fixtures/mitdb100_mlii_10s.csv",
      "tests/reference/resample_cubic_mitdb.csv",
      360.0, 125.0, Cubic, 1.0e-6,
      Art & "/resample_cubic_mitdb.svg");
   Test_Series_File
     ("resample cubic n=3 to 8",
      "tests/fixtures/cubic_n3.csv",
      "tests/reference/resample_cubic_n3.csv",
      3.0, 8.0, Cubic, 1.0e-6,
      "");
   Test_Filter (Art);
   Test_Peaks (Art);

   Finish_Run;
   if Failure_Count > 0 then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Medalg_Tests;
