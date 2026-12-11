--  Medalg
--
--  Root of the medalg algorithm tree. Phase A lives in Medalg.Common.
--  Other child packages are still specifications; see PLAN.md.
--  Julia overlay of detections is described in plots/README.md.

package Medalg is

   --  Crate identity; not an algorithm.
   function Tree_Version return String;

end Medalg;
