"""Mock the shell-command generator (requires Python 3, Node, and Bash).

This exercises the actual command-building fragment, not the Fiji interpreter
or real CMTK image operations. Run from a checkout on Linux/WSL.
"""
import os, subprocess, tempfile, pathlib
macro=(pathlib.Path(__file__).resolve().parents[1] / "Population_Template_CMTK.ijm").read_text()
fragment=macro[macro.index('script = "exec 2>&1'):macro.index('File.saveString(manifest')]
q=macro[macro.index("function q(path)"):macro.index("function normalize_folder")]
wait=macro[macro.index("function wait_batch()"):macro.index('if (isOpen("Log"))')]
with tempfile.TemporaryDirectory(prefix="cmtk test '") as tmp:
    base=pathlib.Path(tmp)
    bin=base/"bin"; bin.mkdir()
    mock=bin/"cmtk"
    mock.write_text("""#!/bin/bash
set -eu
tool=$1; shift
printf '%s\t' "$tool" >> "$TRACE"
printf '%q ' "$@" >> "$TRACE"
printf '\n' >> "$TRACE"
case "$tool" in
 make_initial_affine) printf init > "${@: -1}";;
 registration|warp|reformatx|average_images|avg_adm)
  out=''
  while [ $# -gt 0 ]; do
    case "$1" in
       -o|--outfile-name|--output-warp) out=$2; shift 2;;
       *) shift;;
    esac
  done
  test -n "$out"
  if [ "$tool" = warp ] && [[ "$out" == */sample_2/* ]] && [ "${FAIL:-}" = warp ]; then exit 7; fi
  if [ "$tool" = reformatx ] && [[ "$out" == *template_02.pending.nrrd ]] && [ "${FAIL:-}" = inverse ]; then exit 7; fi
  if [ "$tool" = avg_adm ] && [ "${FAIL:-}" = adm ]; then echo "WARNING: differing numbers of parameters; skipping this sample."; fi
  if [ "$tool" = avg_adm ] && [ "${FAIL:-}" = adm_warning ]; then echo "WARNING: informational diagnostic"; fi
  if [ "$tool" = reformatx ] && [[ "$out" == *template_02.pending.nrrd ]] && [ "${FAIL:-}" = empty ]; then : > "$out"; exit 0; fi
  printf mock > "$out";;
 similarity)
  if [ "${FAIL:-}" = ncc_error ]; then echo "similarity failed"; exit 2; fi
  if [ "${FAIL:-}" = ncc ]; then printf 'SIM\tNCC\nSIMval\tnan\n'; else
    if [[ "${@: -1}" == *template_01.pending.nrrd ]]; then
      ncc=0.995
      if [ "${FAIL:-}" = stability ] && [[ "${@: -1}" == */iteration_1/* ]]; then ncc=0.8; fi
    elif [ "${FAIL:-}" = cap ]; then ncc=0.85
    elif [ "${FAIL:-}" = stability ]; then ncc=0.96
    elif [[ "${@: -1}" == */iteration_1/* ]]; then ncc=0.90
    else ncc=0.96
    fi
    printf 'SIM\tNDIFF\tDMAX\trDMAX\tMSD\tMAD\tNCC\tHXY\tMI\tNMI\nSIMval\t0\t0\t0\t0\t0\t%s\t0\t0\t0\n' "$ncc"
  fi;;
 *) exit 99;;
esac
""")
    mock.chmod(0o755)
    for failure in ("", "cap", "stability", "adm_warning", "ncc", "ncc_error", "warp", "adm", "inverse", "empty"):
        root=base/("success" if not failure else failure); root.mkdir()
        js=("""
function replace(s,a,b) { return s.split(a).join(b); }
function cmtk_tool(s) { return 'cmtk '+s; }
function cmtk_path(s) { return s; }
function normalize_folder(s) { return s+'/'; }
function newArray() { return []; }
Array.concat=(a,b)=>a.concat(b);
"""+q+wait+"""
const root=process.argv[2]; const run_native=root;
const initial_seed=q(root+"/seed brain.nrrd");
const summary_path=q(root+"/iterations.tsv"), verdict_path=q(root+"/convergence.txt"), latest_path=q(root+"/latest_iteration.txt");
const max_iterations=3, target_ncc=.95, require_stability=true, stability_ncc=.99;
const sample_count=3, channels=['01','02'], para=2;
const sample_sources=Array.from({length:6},(_,i)=>root+"/source "+i+"'s.nrrd");
let manifest='', warp_args='', qc_files='',average_args=['',''], threads=' --threads 4';
const init_mode='--centers-of-mass',aff_metric='--nmi',warp_metric='--nmi',dof1=6,dof2=9,affine_X=8,affine_accuracy=.8,finalres='',speed='--fast',X=26,G=80,R=4,C=8,warp_accuracy=.8;
"""+fragment+"\nprocess.stdout.write(script);")
        gen=root/"generate.cjs";gen.write_text(js)
        script=root/"command.sh";script.write_bytes(subprocess.check_output(["node",str(gen),str(root)]))
        subprocess.run(["bash","-n",str(script)],check=True)
        trace=root/"trace"; env=dict(os.environ,PATH=str(bin)+":"+os.environ["PATH"],TRACE=str(trace),FAIL=failure)
        run=subprocess.run(["bash",str(script)],env=env,capture_output=True,text=True,check=False)
        status=(root/"pipeline_status.txt").read_text().strip()
        success = failure in ("","cap","stability","adm_warning","ncc","ncc_error")
        capped = failure in ("cap","ncc","ncc_error")
        assert (status=="0")==success, (failure,status,run.stdout)
        assert run.returncode == int(status)
        outputs=list(root.glob("iteration_*/template_0?.nrrd"))
        if success:
            rounds=3 if capped else 2
            assert len(outputs)==rounds*2,(failure,outputs)
            assert (root/"latest_iteration.txt").read_text().strip()==f"iteration_{rounds}"
            assert (root/"convergence.txt").read_text().strip()==("MAX_ITERATIONS_REACHED" if capped else "CONVERGED")
            assert len((root/"iterations.tsv").read_text().splitlines())==rounds+1
            assert (root/"iteration_1"/"ncc.tsv").read_text().splitlines()[0]=="sample_id\tNCC"
            assert ("sample_3\t0.96" in (root/"iteration_2"/"ncc.tsv").read_text()) == (not capped)
            if failure in ("ncc","ncc_error"):
                assert "sample_3\tNA" in (root/"iteration_2"/"ncc.tsv").read_text()
                assert all(row.split("\t")[2:5] == ["NA","NA","NA"] for row in (root/"iterations.tsv").read_text().splitlines()[1:])
            assert "iteration_1/template_01.nrrd" in (root/"command.sh").read_text()
            assert "iteration_2/template_01.nrrd" in (root/"command.sh").read_text()
            for line in script.read_text().splitlines():
                if "average_images" in line:
                    ch="01" if "mean_intensity_01" in line else "02"
                    assert line.count("registered_"+ch+".nrrd")==3 and "registered_"+("02" if ch=="01" else "01")+".nrrd" not in line
                    assert "--inverse" not in line
            assert script.read_text().count("--inverse")==6
        else:
            assert not outputs,(failure,outputs)
        if failure == "warp":
            assert "avg_adm" not in trace.read_text()
        print("PASS",failure or "3 samples/2 channels, two iterations and convergence (spaces + apostrophe, batches 2+1, NCC TSV)")

    # Optional integration check. Run the entire IJM with SciJava inputs
    # supplied as globals, including recursive discovery and result paths.
    if os.environ.get("IJ_CLASSPATH"):
        images = base / "PIC inputs"
        images.mkdir()
        (images / "nested").mkdir()
        for folder in (images, images / "nested"):
            for channel in ("01", "02"):
                (folder / f"fly_{channel}.PIC").touch()
        params = f"""
var preset="VNC",image_dir="{images}",reg_dir="{images}",refbrain="{base}/seed.nrrd";
var res_skip=0,T=4,para=2,rx2=1,rx3=0,rx4=0,max_iterations=2,target_ncc=0.95;
var require_stability=1,stability_ncc=0.99,show=0,dry_run=0;
"""
        fixture = base / "test.ijm"
        fixture.write_text(params + "\n".join(line for line in macro.splitlines() if not line.startswith("#@")))
        for count in (1, 2):
            run = subprocess.run(["java", "-Djava.awt.headless=true", "-cp", os.environ["IJ_CLASSPATH"],
                                  "ij.ImageJ", "-batch", str(fixture)], env=dict(env, FAIL=""),
                                 capture_output=True, text=True, timeout=30, check=True)
            assert "Convergence: CONVERGED" in run.stdout, (run.stdout, run.stderr)
            runs = list(images.glob("Template_*"))
            assert len(runs) == count
            for folder in runs:
                assert len((folder / "population.tsv").read_text().splitlines()) == 5
                assert (folder / "iteration_2/template_02.nrrd").stat().st_size
        print("PASS ImageJ interpreter, nested PIC discovery, repeat run, reporting")
