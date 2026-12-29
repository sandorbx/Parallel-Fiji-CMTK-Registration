# Iterative population template construction

Use **Population_Template_CMTK.ijm** in Fiji's Script Editor. This is a separate
workflow; the ordinary registration macro remains unchanged.

## Setup

On Windows 10/11, it uses the default WSL distribution and the same CMTK
discovery and Windows drive-letter path translation as the registration macro.
Install CMTK in WSL as described in README.md; UNC paths are unsupported.
On macOS/Linux, it locates the CMTK launcher or binary directory. There are
no per-tool version probes; CMTK reports execution errors in the run logs.
The installation must include `avg_adm` and `average_images`.

Choose a seed and an output directory. Output can be inside the input tree.
The scan skips generated Template_* subfolders containing population.tsv.
One specimen is allowed for testing. Use multiple specimens for a population mean. Input images are discovered recursively using the existing
`sample_01.nrrd`, `sample_02.nrrd`, etc. convention (also .nii and .pic).
Channel 01 is mandatory; optional channels 02–04 must be present for **every**
specimen if selected and must already occupy their own specimen's registration
channel's physical coordinate system. Never pool channels together.
The seed is a coordinate reference, not an extra population member; to count it
once as a specimen, include the original scan in the input population.
Duplicate specimen names in separate folders have distinct numeric IDs.

The interface retains existing affine/warp presets. Template construction always
performs affine + nonrigid spline registration since `avg_adm` requires spline
warps. The template-specific defaults are 16 threads for each warp and for averaging,
one concurrent job, at most five iterations, population mean NCC >= 0.95, and
optional successive-template NCC >= 0.99 (enabled by default). These thresholds
are configurable operational criteria, not published universal limits.

## Algorithm

In iteration k, with current reference T_k:

1. Register each original specimen's channel 01 to T_k using affine + warp.
2. Reformat each selected intensity channel directly from the original specimen
   onto T_k's grid using the same sample warp (linear, float, zero outside).
3. Measure CMTK similarity's named NCC field for each registered channel 01
   against T_k. Do not silently drop low-scoring or failed specimens.
   An unavailable NCC is recorded as NA rather than aborting template creation.
   Missing population NCC (or required stability NCC) cannot signal convergence.
4. Calculate each channel's separate pixelwise mean using the frozen cohort.
   Calculate a mean normalized spline deformation with `avg_adm --no-ref-model
   --no-ref-data --output-warp`, using exactly the same samples. This excludes
   the seed's identity deformation.
5. Apply the **inverse** of the mean deformation to each mean intensity image
   using `reformatx --floating mean -- reference --inverse mean_deformation`.
   The new template retains the reference's voxel lattice; it is not an
   automatically expanded bounding box.
6. Measure successive-template NCC (T_k vs T_{k+1}) and record population
   mean/min/max NCC. Publish the channel templates only after successful
   computation. Stop when the configured population threshold is met, and,
   if enabled, the template-to-template threshold is also met.
7. Otherwise repeat with T_{k+1} as reference and **the same original source
   files**. Previously resampled specimens are never used as new inputs.

CMTK's ADM normalizes affine pose and models residual anatomical shape,
including scale by default; it is not an arithmetic mean of full affine
matrices. The output is a shape-centered estimate in a fixed coordinate
frame, not proof of an exactly unbiased atlas. In particular, NCC alone does
not verify anatomy, inverse validity, local Jacobians, or boundary clipping.
NCC uses the whole image grid and can be affected by common background;
review low-scoring specimens, deformation plausibility and template structure
before scientific use. Raw intensities are averaged without normalization.
The 0.95 target measures alignment to the reference used in that iteration,
not a new registration to the just-published corrected template.

## Output

Each run has a new Template_* directory containing:

- population.tsv: frozen original specimen and channel paths.
- template_command.sh and template_command_log.txt: generated commands and log.
- iterations.tsv: iteration number, cohort size, mean/min/max specimen NCC,
  and successive-template NCC.
- latest_iteration.txt and convergence.txt: latest completed iteration and
  CONVERGED or MAX_ITERATIONS_REACHED. Hitting the limit is not convergence.
- pipeline_status.txt: execution status (zero means the pipeline completed,
  not necessarily that the scientific target was reached).
- iteration_N/samples/sample_N/: original registration transforms,
  reformatted volumes, similarity output, per-sample NCC and logs.
- iteration_N/ncc.tsv: NCC for each specimen in that round.
- iteration_N/mean_deformation.xform and mean_intensity_CC.nrrd:
  deformation model and channel-specific intensity mean before correction.
- iteration_N/template_CC.nrrd: shape-corrected template (CC=01, 02, etc.).

All intermediates are retained for auditability; disk usage scales with
specimens × selected channels × iterations × reference voxel count (float32).
Start with a small subset and generous memory/disk headroom. Dry run creates
a command file and manifest but does not execute registrations.

## Validation

The shell-building fragment is exercised by
`python3 tests/test_template_shell.py` (requires Node and Bash). Mock CMTK
tests cover two-round convergence, maximum-round termination, stability
gate, two channels, quoting paths including spaces/apostrophes, parallel
batches, non-blocking ADM warnings and unavailable NCC, and actual failures
of registration, cohort-inconsistent ADM and inverse reformat (including
empty final output).

To run the full macro through the ImageJ interpreter with mock commands on
Linux, set IJ_CLASSPATH to the path of ij.jar before running the test above.
This checks repeated runs with nested PIC filenames and output inside the input tree.

Real Fiji/CMTK execution is still required: run the dry-run then two or three
small real scans in WSL, including spaces in Windows paths; verify NCC tables,
all reference grid metadata, nonempty templates and expected deformation
direction with a controlled asymmetric deformation phantom. Verify existing
ordinary registration is unaffected. No real-data numerical validation has
been performed.

## Literature

- Guimond, Meunier & Thirion (2000), *Average Brain Models: A Convergence
  Study*, DOI 10.1006/cviu.1999.0815.
- Bogovic et al. (2020), *An unbiased template of the Drosophila brain and
  ventral nerve cord*, DOI 10.1371/journal.pone.0236495, Section 2.4.
- CMTK User Guide, Section 3, Atlas Construction;
  CMTK source: https://github.com/jefferis/cmtk/blob/master/core/scripts/iterative_shape_averaging.in
