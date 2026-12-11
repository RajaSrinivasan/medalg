--  Medalg.Common
--
--  Phase A primitives shared by later modalities: the sampling-rate gate,
--  linear and cubic resampling, overlapping windows, peak and zero-crossing
--  helpers, and a moving-average filter.
--
--  Every routine takes sample arrays plus a sampling rate where a rate is
--  meaningful. Nothing here reads a file format or depends on meddb.
--
--  Indices are offsets from the first sample of the array that was passed
--  in (the first sample is offset 0). That matches NeuroKit2, which uses
--  0-based positions, whether or not the Ada array itself is 0-based.
--
--  NeuroKit2 0.2.12 correspondences (see tests/reference and
--  scripts/generate_nk_references.py):
--    * Resample, linear  — signal_resample(..., method="numpy")
--    * Resample, cubic   — signal_interpolate(..., method="cubic")
--      (not-a-knot spline; fewer than 4 samples use the SciPy CubicSpline
--      special cases, because interp1d cubic needs at least 4 points)
--    * Find_Peaks        — signal_findpeaks (loose clinical use; the helper
--      itself follows SciPy local maxima, prominence, and half-prominence
--      width)
--    * Moving_Average    — signal_filter(..., method="powerline") when the
--      boxcar length is int(fs / powerline)
--
--  Butterworth filtering is not in this phase. The plan leaves it until a
--  later part of the A–D filter row.

package Medalg.Common is

   subtype Sample is Long_Float;
   subtype Hertz is Long_Float;

   type Sample_Array is array (Natural range <>) of Sample;

   Invalid_Argument : exception;
   --  A rate, cutoff, or window is not usable, or an output buffer has the
   --  wrong length. Programming errors and empty rates raise this.
   --  A rate the gate knows how to reject (non-positive, or below a
   --  documented minimum) is reported as a Quality value instead.

   Capacity_Exceeded : exception;
   --  An output buffer is shorter than the result.

   type Gate_Action is (Refuse, Degrade, Enable, Not_Available);

   type Confidence_Level is (None, Low, High);

   type Gate_Reason is
     (Rate_Accepted,
      Non_Positive_Rate,
      Below_Minimum,
      Below_Recommended,
      Feature_Unresolvable,
      Feature_Low_Confidence,
      Quality_Insufficient);

   type Quality is record
      Action     : Gate_Action := Refuse;
      Confidence : Confidence_Level := None;
      Reason     : Gate_Reason := Non_Positive_Rate;
   end record;

   --  Generic rate policy. Refuse when FS < Minimum, degrade when
   --  Minimum <= FS < Recommended, enable at or above Recommended.
   --  FS <= 0 yields Refuse / Non_Positive_Rate. Inconsistent limits
   --  (Minimum < 0 or Recommended < Minimum) raise Invalid_Argument.
   function Sampling_Gate
     (FS          : Hertz;
      Minimum     : Hertz;
      Recommended : Hertz) return Quality;

   --  Dicrotic-notch policy from PLAN.md. The notch itself is Phase C;
   --  this gate is what every later delineator must consult.
   --  FS < 100 Hz (CHARIS 50 Hz included) is Not_Available even when
   --  JSQI_Acceptable is true. On [100, 250) Hz the result is Degrade
   --  only when JSQI_Acceptable; otherwise Not_Available. At or above
   --  250 Hz the result is Enable only when JSQI_Acceptable.
   Notch_Not_Available_Below : constant Hertz := 100.0;
   Notch_Enable_At           : constant Hertz := 250.0;

   function Notch_Gate
     (FS              : Hertz;
      JSQI_Acceptable : Boolean) return Quality;

   --  Marker document for the notch gate (plots/README.md). markers is
   --  always empty: this phase does not place a notch, and a gate that
   --  refuses or withholds the feature never invents one. The decision
   --  is recorded in quality and notes.
   procedure Write_Notch_Marker_JSON
     (Output          : out String;
      Last            : out Natural;
      FS              : Hertz;
      JSQI_Acceptable : Boolean;
      Source          : String := "Medalg.Common");

   function Action_Image (Action : Gate_Action) return String;
   function Confidence_Image (Level : Confidence_Level) return String;

   type Interpolation is (Linear, Cubic);

   --  int(numpy.round(Source_Length * Target_FS / FS)), half to even.
   --  Returns 0 when Source_Length is 0. Raises Invalid_Argument when a
   --  rate is not positive.
   function Resampled_Length
     (Source_Length : Natural;
      FS            : Hertz;
      Target_FS     : Hertz) return Natural;

   --  Output'Length must equal Resampled_Length. Interpolated is True
   --  only when the rounded length differs from the source length, which
   --  is when NeuroKit actually resamples (equal lengths return the
   --  input unchanged).
   --  Linear positions are j * (1/m) and i * (1/n), endpoint excluded,
   --  with constant fill past the last source knot (np.interp).
   --  Cubic is the not-a-knot spline on those source knots, with the
   --  same constant fill outside the last knot.
   procedure Resample
     (Series       : Sample_Array;
      FS           : Hertz;
      Target_FS    : Hertz;
      Method       : Interpolation;
      Output       : out Sample_Array;
      Interpolated : out Boolean);

   type Window is record
      Offset : Natural;
      Length : Positive;
   end record;

   type Window_Array is array (Natural range <>) of Window;

   --  Full frames only. The first frame starts at offset 0. The next
   --  starts Hop samples later. A trailing partial frame is omitted.
   function Frame_Count
     (Series_Length : Natural;
      Frame_Length  : Positive;
      Hop           : Positive) return Natural;

   procedure Windows
     (Series_Length : Natural;
      Frame_Length  : Positive;
      Hop           : Positive;
      Frames        : out Window_Array;
      Count         : out Natural);

   procedure Copy_Frame
     (Series : Sample_Array;
      Frame  : Window;
      Output : out Sample_Array);

   --  NeuroKit signal_findpeaks fields. Right_Trough is NeuroKit's
   --  "Offsets" (closest local minimum strictly after the peak). Onset
   --  is the closest local minimum strictly before the peak. Both are
   --  -1 when that side has no minimum. Distance is the smaller gap to
   --  a neighbouring detected peak, in samples, and is defined only
   --  when at least three peaks remain (NeuroKit uses NaN otherwise).
   --  Prominence and Width follow SciPy peak_prominences and
   --  peak_widths at rel_height 0.5. Height limits compare prominences,
   --  which is what signal_findpeaks calls "Height".
   type Peak is record
      Index         : Natural := 0;
      Prominence    : Sample := 0.0;
      Width         : Long_Float := 0.0;
      Distance      : Long_Float := 0.0;
      Has_Distance  : Boolean := False;
      Onset         : Integer := -1;
      Right_Trough  : Integer := -1;
   end record;

   type Peak_Array is array (Natural range <>) of Peak;

   --  Relative limits are z-scores of the prominences that survived the
   --  absolute limits, using the sample standard deviation (ddof=1),
   --  matching NeuroKit standardize. A peak is kept when its score is
   --  >= Rel_Min and <= Rel_Max. Equal-to-threshold is kept.
   type Height_Limits is record
      Use_Min        : Boolean := False;
      Min_Prominence : Sample := 0.0;
      Use_Max        : Boolean := False;
      Max_Prominence : Sample := 0.0;
      Use_Rel_Min    : Boolean := False;
      Rel_Min        : Long_Float := 0.0;
      Use_Rel_Max    : Boolean := False;
      Rel_Max        : Long_Float := 0.0;
   end record;

   procedure Find_Peaks
     (Series : Sample_Array;
      Peaks  : out Peak_Array;
      Count  : out Natural;
      Limits : Height_Limits := (others => <>));

   type Crossing_Direction is (Rising, Falling);

   --  Fraction is the zero's position from Left toward the next sample:
   --  0 at Left, 1 at Left + 1. A rising crossing has the left sample
   --  strictly negative and the next sample non-negative.
   type Crossing is record
      Direction : Crossing_Direction := Rising;
      Left      : Natural := 0;
      Fraction  : Long_Float := 0.0;
   end record;

   type Crossing_Array is array (Natural range <>) of Crossing;

   procedure Zero_Crossings
     (Series   : Sample_Array;
      Crossings : out Crossing_Array;
      Count     : out Natural;
      Want_Rising  : Boolean := True;
      Want_Falling : Boolean := True);

   --  Zero-phase boxcar of length Window. Matches scipy.signal.filtfilt
   --  of b = ones(Window), a = [Window], odd padding of 3 * Window
   --  samples, initial rest. Series'Length must be greater than
   --  3 * Window. Output'Length must equal Series'Length.
   procedure Moving_Average
     (Series : Sample_Array;
      Window : Positive;
      Output : out Sample_Array);

   --  Moving-average band filter. Low_Hz = 0 skips the high-pass.
   --  High_Hz = 0 skips the low-pass. At least one cutoff must be
   --  positive, and a band requires Low_Hz < High_Hz.
   --  The boxcar length for a cutoff C is floor(FS / C), the same
   --  kernel as NeuroKit's powerline smoother when powerline = C.
   --  Refuse when FS <= 2 * the highest active cutoff (Nyquist).
   --  Degrade when that cutoff's recommended rate 4 * C is not met;
   --  the samples are still filtered at the caller's FS. Resampling up
   --  to the recommended rate is explicit, via Resample, so the array
   --  the caller passed is the array that is filtered.
   --  On Refuse, Output is zeros and must not be used as a signal.
   procedure Band_Filter
     (Series  : Sample_Array;
      FS      : Hertz;
      Low_Hz  : Hertz;
      High_Hz : Hertz;
      Output  : out Sample_Array;
      Gate    : out Quality);

end Medalg.Common;
