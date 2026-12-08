with Ada.Directories;
with Ada.Strings.Fixed;
with Ada.Text_IO;

package body Harness is

   use Ada.Text_IO;

   subtype Sample_Array is Medalg.Common.Sample_Array;

   Log      : File_Type;
   Logged   : Boolean := False;
   Failures : Natural := 0;
   Passes   : Natural := 0;

   function Trim (Text : String) return String is
   begin
      return Ada.Strings.Fixed.Trim (Text, Ada.Strings.Both);
   end Trim;

   procedure Put_Both (Text : String) is
   begin
      Put_Line (Text);
      if Logged then
         Put_Line (Log, Text);
      end if;
   end Put_Both;

   procedure Begin_Run (Artifact_Dir : String) is
   begin
      Ada.Directories.Create_Path (Artifact_Dir);
      Create (Log, Out_File, Artifact_Dir & "/test.log");
      Logged := True;
      Put_Both ("medalg Phase A tests");
   end Begin_Run;

   procedure Finish_Run is
   begin
      Put_Both
        ("passes=" & Trim (Natural'Image (Passes))
         & " failures=" & Trim (Natural'Image (Failures)));
      if Logged then
         Close (Log);
         Logged := False;
      end if;
   end Finish_Run;

   function Failure_Count return Natural is (Failures);

   procedure Check (Cond : Boolean; Name : String) is
   begin
      if Cond then
         Passes := Passes + 1;
         Put_Both ("ok " & Name);
      else
         Failures := Failures + 1;
         Put_Both ("FAIL " & Name);
      end if;
   end Check;

   procedure Note (Text : String) is
   begin
      Put_Both ("note " & Text);
   end Note;

   procedure Check_Close
     (Got, Expected, Tol : Long_Float;
      Name               : String;
      Max_Error          : in out Long_Float)
   is
      Diff : constant Long_Float := abs (Got - Expected);
   begin
      if Diff > Max_Error then
         Max_Error := Diff;
      end if;
      if Diff > Tol then
         Failures := Failures + 1;
         Put_Both
           ("FAIL " & Name
            & " got=" & Long_Float'Image (Got)
            & " expected=" & Long_Float'Image (Expected)
            & " abs=" & Long_Float'Image (Diff));
      end if;
   end Check_Close;

   function Is_Data (Line : String) return Boolean is
      Text : constant String := Trim (Line);
   begin
      return Text'Length > 0 and then Text (Text'First) /= '#';
   end Is_Data;

   function Load_Series (Path : String) return Series_Access is
      File : File_Type;
      Count : Natural := 0;

      procedure Scan (Store : Series_Access) is
         Slot : Natural := 0;
      begin
         Reset (File);
         while not End_Of_File (File) loop
            declare
               Line : String (1 .. 2048);
               Last : Natural;
               Text : String (1 .. 2048);
               Text_Last : Natural;
            begin
               Get_Line (File, Line, Last);
               Text_Last := 0;
               for C of Line (1 .. Last) loop
                  if C /= ASCII.CR then
                     Text_Last := Text_Last + 1;
                     Text (Text_Last) := C;
                  end if;
               end loop;
               if Is_Data (Text (1 .. Text_Last))
                 and then Ada.Strings.Fixed.Index (Text (1 .. Text_Last), ",") = 0
               then
                  if Store /= null then
                     Store (Slot) :=
                       Long_Float'Value (Trim (Text (1 .. Text_Last)));
                  end if;
                  Slot := Slot + 1;
               end if;
            end;
         end loop;
         if Store = null then
            Count := Slot;
         end if;
      end Scan;
   begin
      Open (File, In_File, Path);
      Scan (null);
      if Count = 0 then
         Close (File);
         raise Constraint_Error with "no samples in " & Path;
      end if;
      return Result : constant Series_Access := new Sample_Array (0 .. Count - 1) do
         Scan (Result);
         Close (File);
      end return;
   end Load_Series;

   function Load_Peaks (Path : String) return Peaks_Access is
      type Field_Array is array (1 .. 8) of String (1 .. 64);
      type Field_Last is array (1 .. 8) of Natural;

      File : File_Type;
      Count : Natural := 0;

      procedure Split
        (Text   : String;
         Fields : out Field_Array;
         Lasts  : out Field_Last;
         N      : out Natural)
      is
         Slot : Natural := 1;
         Pos : Natural := Fields (1)'First;
      begin
         Fields := (others => (others => ' '));
         Lasts := (others => 0);
         N := 0;
         for C of Text loop
            if C = ',' then
               Lasts (Slot) := Pos - 1;
               Slot := Slot + 1;
               Pos := Fields (Slot)'First;
            else
               Fields (Slot) (Pos) := C;
               Pos := Pos + 1;
            end if;
         end loop;
         Lasts (Slot) := Pos - 1;
         N := Slot;
      end Split;

      function Field_Text
        (Fields : Field_Array;
         Lasts  : Field_Last;
         Index  : Positive) return String
      is
      begin
         if Lasts (Index) < Fields (Index)'First then
            return "";
         end if;
         return Trim (Fields (Index) (Fields (Index)'First .. Lasts (Index)));
      end Field_Text;

      procedure Scan (Store : Peaks_Access) is
         Slot : Natural := 0;
      begin
         Reset (File);
         while not End_Of_File (File) loop
            declare
               Line : String (1 .. 2048);
               Last : Natural;
               Text : String (1 .. 2048);
               Text_Last : Natural := 0;
               Fields : Field_Array;
               Lasts : Field_Last;
               N : Natural;
            begin
               Get_Line (File, Line, Last);
               for C of Line (1 .. Last) loop
                  if C /= ASCII.CR then
                     Text_Last := Text_Last + 1;
                     Text (Text_Last) := C;
                  end if;
               end loop;
               if Is_Data (Text (1 .. Text_Last))
                 and then Text (1 .. Text_Last)'Length > 0
                 and then Text (1) /= 'i'
               then
                  Split (Trim (Text (1 .. Text_Last)), Fields, Lasts, N);
                  if Store /= null then
                     Store (Slot) :=
                       (Index => Integer'Value (Field_Text (Fields, Lasts, 1)),
                        Prominence => Long_Float'Value (Field_Text (Fields, Lasts, 2)),
                        Width => Long_Float'Value (Field_Text (Fields, Lasts, 3)),
                        Has_Distance => Field_Text (Fields, Lasts, 4) = "1",
                        Distance => Long_Float'Value (Field_Text (Fields, Lasts, 5)),
                        Onset => Integer'Value (Field_Text (Fields, Lasts, 6)),
                        Right_Trough => Integer'Value (Field_Text (Fields, Lasts, 7)));
                  end if;
                  Slot := Slot + 1;
               end if;
            end;
         end loop;
         if Store = null then
            Count := Slot;
         end if;
      end Scan;
   begin
      Open (File, In_File, Path);
      Scan (null);
      if Count = 0 then
         Close (File);
         raise Constraint_Error with "no peaks in " & Path;
      end if;
      return Result : constant Peaks_Access := new Ref_Peak_Array (0 .. Count - 1) do
         Scan (Result);
         Close (File);
      end return;
   end Load_Peaks;

   procedure Write_Text (Path, Text : String) is
      File : File_Type;
   begin
      Create (File, Out_File, Path);
      Put (File, Text);
      Close (File);
   end Write_Text;

   function Pixel (Value : Long_Float) return String is
      Image : constant String :=
        Integer'Image (Integer (Long_Float'Rounding (Value)));
   begin
      return Trim (Image);
   end Pixel;

   procedure Bounds
     (A, B : Medalg.Common.Sample_Array;
      Low, High : out Long_Float)
   is
   begin
      Low := A (A'First);
      High := Low;
      for V of A loop
         Low := Long_Float'Min (Low, V);
         High := Long_Float'Max (High, V);
      end loop;
      for V of B loop
         Low := Long_Float'Min (Low, V);
         High := Long_Float'Max (High, V);
      end loop;
      if High <= Low then
         High := Low + 1.0;
      end if;
   end Bounds;

   procedure Plot_Overlay
     (Path, Title      : String;
      Ada_Samples      : Medalg.Common.Sample_Array;
      Reference        : Medalg.Common.Sample_Array)
   is
      File : File_Type;
      Low, High : Long_Float;
      Width : constant Long_Float := 960.0;
      Height : constant Long_Float := 320.0;
      Margin : constant Long_Float := 36.0;

      function X_Of (Index, Last : Natural) return Long_Float is
      begin
         if Last = 0 then
            return Margin;
         end if;
         return Margin
           + Long_Float (Index) / Long_Float (Last)
             * (Width - 2.0 * Margin);
      end X_Of;

      function Y_Of (Value : Long_Float) return Long_Float is
      begin
         return Margin
           + (High - Value) / (High - Low) * (Height - 2.0 * Margin);
      end Y_Of;

      procedure Polyline
        (Samples : Sample_Array;
         Color : String)
      is
         Last_Index : constant Natural := Samples'Length - 1;
      begin
         Put (File, "<polyline fill=""none"" stroke=""" & Color
            & """ stroke-width=""1.2"" points=""");
         for I in 0 .. Last_Index loop
            Put (File, Pixel (X_Of (I, Last_Index)) & ","
               & Pixel (Y_Of (Samples (Samples'First + I))));
            if I /= Last_Index then
               Put (File, " ");
            end if;
         end loop;
         Put_Line (File, """/>");
      end Polyline;
   begin
      Bounds (Ada_Samples, Reference, Low, High);
      Create (File, Out_File, Path);
      Put_Line (File, "<svg xmlns=""http://www.w3.org/2000/svg"" width=""960"" height=""360"">");
      Put_Line (File, "<rect width=""960"" height=""360"" fill=""#f7f4ef""/>");
      Put_Line (File, "<text x=""36"" y=""24"" font-family=""sans-serif"" font-size=""14"">"
        & Title & "</text>");
      Polyline (Reference, "#9aa0a6");
      Polyline (Ada_Samples, "#0b6e4f");
      Put_Line (File, "</svg>");
      Close (File);
   end Plot_Overlay;

   procedure Plot_Peaks
     (Path, Title : String;
      Signal      : Sample_Array;
      Peaks       : Medalg.Common.Peak_Array;
      Count       : Natural)
   is
      File : File_Type;
      Low : Long_Float := Signal (Signal'First);
      High : Long_Float := Low;
      Width : constant Long_Float := 960.0;
      Height : constant Long_Float := 320.0;
      Margin : constant Long_Float := 36.0;
      Last_Index : constant Natural := Signal'Length - 1;

      function X_Of (Index : Natural) return Long_Float is
      begin
         return Margin
           + Long_Float (Index) / Long_Float (Last_Index)
             * (Width - 2.0 * Margin);
      end X_Of;

      function Y_Of (Value : Long_Float) return Long_Float is
      begin
         return Margin
           + (High - Value) / (High - Low) * (Height - 2.0 * Margin);
      end Y_Of;
   begin
      for V of Signal loop
         Low := Long_Float'Min (Low, V);
         High := Long_Float'Max (High, V);
      end loop;
      if High <= Low then
         High := Low + 1.0;
      end if;
      Create (File, Out_File, Path);
      Put_Line (File, "<svg xmlns=""http://www.w3.org/2000/svg"" width=""960"" height=""360"">");
      Put_Line (File, "<rect width=""960"" height=""360"" fill=""#f7f4ef""/>");
      Put_Line (File, "<text x=""36"" y=""24"" font-family=""sans-serif"" font-size=""14"">"
        & Title & "</text>");
      Put (File, "<polyline fill=""none"" stroke=""#1f4e79"" stroke-width=""1"" points=""");
      for I in 0 .. Last_Index loop
         Put (File, Pixel (X_Of (I)) & ","
            & Pixel (Y_Of (Signal (Signal'First + I))));
         if I /= Last_Index then
            Put (File, " ");
         end if;
      end loop;
      Put_Line (File, """/>");
      if Count > 0 then
         for I in 0 .. Count - 1 loop
            declare
               X : constant String :=
                 Pixel (X_Of (Peaks (Peaks'First + I).Index));
            begin
               Put_Line (File, "<line x1=""" & X & """ y1=""36"" x2=""" & X
                 & """ y2=""320"" stroke=""#c44900"" stroke-width=""0.6"" opacity=""0.7""/>");
            end;
         end loop;
      end if;
      Put_Line (File, "</svg>");
      Close (File);
   end Plot_Peaks;

end Harness;
