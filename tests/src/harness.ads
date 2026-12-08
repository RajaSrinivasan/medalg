with Medalg.Common;

package Harness is

   type Series_Access is access Medalg.Common.Sample_Array;

   type Ref_Peak is record
      Index        : Integer;
      Prominence   : Long_Float;
      Width        : Long_Float;
      Has_Distance : Boolean;
      Distance     : Long_Float;
      Onset        : Integer;
      Right_Trough : Integer;
   end record;

   type Ref_Peak_Array is array (Natural range <>) of Ref_Peak;
   type Peaks_Access is access Ref_Peak_Array;

   procedure Begin_Run (Artifact_Dir : String);
   procedure Finish_Run;
   function Failure_Count return Natural;

   procedure Check (Cond : Boolean; Name : String);
   procedure Note (Text : String);

   procedure Check_Close
     (Got, Expected, Tol : Long_Float;
      Name               : String;
      Max_Error          : in out Long_Float);

   function Load_Series (Path : String) return Series_Access;
   function Load_Peaks (Path : String) return Peaks_Access;

   procedure Write_Text (Path, Text : String);

   procedure Plot_Overlay
     (Path, Title      : String;
      Ada_Samples      : Medalg.Common.Sample_Array;
      Reference        : Medalg.Common.Sample_Array);

   procedure Plot_Peaks
     (Path, Title : String;
      Signal      : Medalg.Common.Sample_Array;
      Peaks       : Medalg.Common.Peak_Array;
      Count       : Natural);

end Harness;
