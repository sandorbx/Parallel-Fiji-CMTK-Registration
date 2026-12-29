#@ String (label= "Registration Parameter Preset", choices={"None", "Full Flybrain(Cachero-Ostrovksy_2010)", "VNC"}, value="None", style="listBox", description="If active will use default affine and warp parameters instead of user settings under affine and warp parameters") preset

#@ String (visibility=MESSAGE, value=" Input&Output options                                       ", required=false) io

#@ File (label = "Output directory", style = "directory") reg_dir
#@ File (label = "Initial template / seed (file)") refbrain
#@ File (label = "images to register (directory)", description="every image file must be named like 'yourimagename_01', 'yourimagename_02', etc. The batch mode processes every scan in the folder/subfolder tree", style = "directory") image_dir

#@ String (visibility=MESSAGE, value=" Compute options                                       ", required=false) compute_options

#@ boolean (label = "Skip final resolution step for speed", description="Skips the final resolution step in multi-level optimization, speeding up high-res images without notable quality loss") res_skip
#@ Integer (label="Compute threads per sample job", style="slider", min=1, max=160, stepSize=1, value=16) T
#@ Integer (label="Number of parallel running jobs", style="slider", min=1, max=20, stepSize=1, value=1, description="When several scans are present, processing is scheduled in parallel groups (mind your available memory)") para

#@ boolean (label = "Also create channel 02 template") rx2
#@ boolean (label = "Also create channel 03 template") rx3
#@ boolean (label = "Also create channel 04 template") rx4

#@ String (visibility=MESSAGE, value=" Affine Parameters                                       ", required=false) section2

#@ String (label= "Initial affine method", choices={"--centers-of-mass", "--principal-axes", "center-template"}, style="listBox") init_mode
#@ String (label= "Affine registration metric", choices={"Normalized Mutual Information", "Standard Mutual Information", "Correlation Ratio", "Mean Squared Difference", "Normalized Cross Correlation"}, style="listBox") affine_reg_metric_string
#@ Float (label="Exploration [Initial optimizer step size]", value=8) affine_X
#@ Float (label="Accuracy [Final optimizer step size]", value=0.8) affine_accuracy
#@ Integer (label="Degrees of freedom first pass", style="slider", min=1, max=9, stepSize=1, value=6) dof1
#@ Integer (label="Degrees of freedom second pass", style="slider", min=1, max=12, stepSize=1, value=9) dof2

#@ String (visibility=MESSAGE, value=" Warp Parameters                                       ", required=false) section3
#@ String (label= "Warp registration metric", choices={"Normalized Mutual Information", "Standard Mutual Information", "Correlation Ratio", "Mean Squared Difference", "Normalized Cross Correlation"}, style="listBox") warp_reg_metric_string
#@ Integer (label="initial exploration step size", value=26) X
#@ Float (label="Accuracy [Final exploration step size]", value=0.8) warp_accuracy
#@ Integer (label="coarsest resampling", value=8) C
#@ Integer (label="Refine grid", value=4) R
#@ Integer (label="grid size(aim for three grid points along the shortest axis)", value=80) G
#@ String (label= "Compute mode", choices={"--fast", "--accurate"}, style="listBox", description="Use --accurate for slightly better results (but longer compute time)") speed


#@ String (visibility=MESSAGE, value=" Iterative template construction                                       ", required=false) iteration_note
#@ Integer (label="Maximum template iterations", min=1, max=20, value=5) max_iterations
#@ Float (label="Target mean specimen-to-reference NCC", min=0, max=1, value=0.95) target_ncc
#@ boolean (label="Also require template-to-template stability", value=true) require_stability
#@ Float (label="Target successive-template NCC", min=0, max=1, value=0.99) stability_ncc
#@ boolean (label="Show output files") show
#@ boolean (label="Generate commands only (dry run)") dry_run
#@ String (visibility=MESSAGE, value="Channel 01 always defines the template. Other selected channels are averaged separately.", required=false) channels_note

var platform = "";
var os_name = "";
var cmtk_runtime = "";

// Presets
if (preset=="Full Flybrain(Cachero-Ostrovksy_2010)") {
    init_mode ="--centers-of-mass";
    affine_reg_metric_string ="Normalized Mutual Information";
    affine_X =16;
    affine_accuracy =0.8;
    dof1 =6;
    dof2 =9;
    warp_reg_metric_string="Normalized Mutual Information";
    X =26;
    warp_accuracy =0.4;
    C =8;
    R =4;
    G =80;
    speed ="--fast";
}

if (preset=="VNC") {
    init_mode ="--centers-of-mass";
    affine_reg_metric_string ="Normalized Mutual Information";
    affine_X =16;
    affine_accuracy =0.8;
    dof1 =6;
    dof2 =9;
    warp_reg_metric_string="Normalized Mutual Information";
    X =30;
    warp_accuracy =0.4;
    C =8;
    R =4;
    G =95;
    speed ="--fast";
}

// ---------- Platform and CMTK runtime ----------

function detect_platform(os_name) {
    os_lower = toLowerCase(os_name);
    if (startsWith(os_lower, "windows"))
        return "windows";
    if (startsWith(os_lower, "mac"))
        return "mac";
    if (startsWith(os_lower, "linux"))
        return "linux";
    exit("Unsupported operating system: " + os_name + "\n\nSupported platforms are Windows (CMTK in WSL), macOS, and Linux.");
}

function q(path) {
    return "'" + replace(path, "'", "'\"'\"'") + "'";
}

function normalize_folder(path) {
    if (path == "")
        return "";
    if (!endsWith(path, File.separator))
        path = path + File.separator;
    return path;
}

function direct_cmtk_runtime(bin_folder) {
    bin_folder = normalize_folder(bin_folder);
    required_tools = newArray("make_initial_affine", "registration", "warp", "reformatx", "similarity", "average_images", "avg_adm");
    for (t = 0; t < required_tools.length; t++) {
        if (!File.isFile(bin_folder + required_tools[t]))
            return "";
    }
    return "direct|" + bin_folder;
}

function cmtk_runtime_from_folder(folder) {
    folder = normalize_folder(folder);
    if (folder == "")
        return "";

    if (File.isFile(folder + "cmtk"))
        return "launcher|" + folder + "cmtk";

    runtime = direct_cmtk_runtime(folder);
    if (runtime != "")
        return runtime;

    if (File.isFile(folder + "bin" + File.separator + "cmtk"))
        return "launcher|" + folder + "bin" + File.separator + "cmtk";

    runtime = direct_cmtk_runtime(folder + "bin");
    if (runtime != "")
        return runtime;

    runtime = direct_cmtk_runtime(folder + "lib" + File.separator + "cmtk" + File.separator + "bin");
    if (runtime != "")
        return runtime;

    local_prefix = folder + "usr" + File.separator + "local" + File.separator;
    if (File.isFile(local_prefix + "bin" + File.separator + "cmtk"))
        return "launcher|" + local_prefix + "bin" + File.separator + "cmtk";

    runtime = direct_cmtk_runtime(local_prefix + "lib" + File.separator + "cmtk" + File.separator + "bin");
    if (runtime != "")
        return runtime;

    runtime = direct_cmtk_runtime(local_prefix + "bin");
    if (runtime != "")
        return runtime;

    usr_prefix = folder + "usr" + File.separator;
    if (File.isFile(usr_prefix + "bin" + File.separator + "cmtk"))
        return "launcher|" + usr_prefix + "bin" + File.separator + "cmtk";

    runtime = direct_cmtk_runtime(usr_prefix + "lib" + File.separator + "cmtk" + File.separator + "bin");
    if (runtime != "")
        return runtime;

    return "" + direct_cmtk_runtime(usr_prefix + "bin");
}

function cmtk_tool_from_runtime(runtime, tool) {
    separator = indexOf(runtime, "|");
    mode = substring(runtime, 0, separator);
    path = substring(runtime, separator + 1);
    if (mode == "launcher")
        return "" + q(path) + " " + tool;
    return "" + q("" + normalize_folder(path) + tool);
}

function cmtk_tool(tool) {
    if (platform == "windows")
        return "cmtk " + tool;
    return "" + cmtk_tool_from_runtime(cmtk_runtime, tool);
}

function runtime_probe(runtime) {
    required_tools = newArray("make_initial_affine", "registration", "warp", "reformatx", "similarity", "average_images", "avg_adm");
    for (t = 0; t < required_tools.length; t++) {
        tool_command = cmtk_tool_from_runtime(runtime, required_tools[t]);
        probe_status = trim(exec("sh", "-c", tool_command + " --version >/dev/null 2>&1; echo $?"));
        if (probe_status != "0")
            return 0;
    }
    return 1;
}

function validate_posix_cmtk(runtime) {
    required_tools = newArray("make_initial_affine", "registration", "warp", "reformatx", "similarity", "average_images", "avg_adm");
    system_arch = trim(exec("uname", "-m"));
    if (system_arch == "")
        system_arch = "unknown";

    for (t = 0; t < required_tools.length; t++) {
        tool_command = cmtk_tool_from_runtime(runtime, required_tools[t]);
        probe_status = trim(exec("sh", "-c", tool_command + " --version >/dev/null 2>&1; echo $?"));
        if (probe_status != "0") {
            probe_output = trim(exec("sh", "-c", tool_command + " --version 2>&1"));
            if (probe_output == "")
                probe_output = "No diagnostic output was returned.";
            exit("CMTK validation failed for '" + required_tools[t] + "'.\n\nOperating system: " + os_name + "\nArchitecture: " + system_arch + "\nCMTK location: " + substring(runtime, indexOf(runtime, "|") + 1) + "\n\nCMTK output:\n" + probe_output + "\n\nCheck that this is a complete CMTK installation built for this system and that the executables are allowed to run.");
        }
    }

    print("CMTK validated: " + substring(runtime, indexOf(runtime, "|") + 1));
    print("System architecture: " + system_arch);
}

function first_valid_launcher(candidates) {
    for (c = 0; c < candidates.length; c++) {
        if (File.isFile(candidates[c])) {
            runtime = "launcher|" + candidates[c];
            if (runtime_probe(runtime))
                return runtime;
            print("Skipping unusable CMTK candidate: " + candidates[c]);
        }
    }
    return "";
}

function first_valid_direct_bin(candidates) {
    for (c = 0; c < candidates.length; c++) {
        runtime = direct_cmtk_runtime(candidates[c]);
        if (runtime != "") {
            if (runtime_probe(runtime))
                return runtime;
            print("Skipping unusable CMTK candidate: " + candidates[c]);
        }
    }
    return "";
}

function resolve_posix_cmtk() {
    runtime = "";

    launcher = trim(exec("sh", "-c", "command -v cmtk 2>/dev/null || true"));
    if (launcher != "" && File.isFile(launcher)) {
        candidate = "launcher|" + launcher;
        if (runtime_probe(candidate))
            runtime = candidate;
        else
            print("Skipping unusable CMTK candidate from PATH: " + launcher);
    }

    if (runtime == "") {
        reformatx_path = trim(exec("sh", "-c", "command -v reformatx 2>/dev/null || true"));
        if (reformatx_path != "" && File.isFile(reformatx_path)) {
            candidate = direct_cmtk_runtime(File.getDirectory(reformatx_path));
            if (candidate != "" && runtime_probe(candidate))
                runtime = candidate;
            else if (candidate != "")
                print("Skipping unusable direct CMTK tools from PATH: " + File.getDirectory(reformatx_path));
        }
    }

    if (runtime == "" && platform == "mac") {
        launcher_candidates = newArray("/usr/local/bin/cmtk", "/opt/homebrew/bin/cmtk", "/opt/local/bin/cmtk");
        runtime = first_valid_launcher(launcher_candidates);
    }

    if (runtime == "" && platform == "mac") {
        bin_candidates = newArray("/usr/local/lib/cmtk/bin", "/usr/local/bin", "/opt/homebrew/lib/cmtk/bin", "/opt/homebrew/bin", "/opt/local/lib/cmtk/bin", "/opt/local/bin", "/Applications/IGSRegistrationTools/bin");
        runtime = first_valid_direct_bin(bin_candidates);
    }

    if (runtime == "" && platform == "linux") {
        launcher_candidates = newArray("/usr/bin/cmtk", "/usr/local/bin/cmtk");
        runtime = first_valid_launcher(launcher_candidates);
    }

    if (runtime == "" && platform == "linux") {
        bin_candidates = newArray("/usr/lib/cmtk/bin", "/usr/local/lib/cmtk/bin", "/usr/bin", "/usr/local/bin");
        runtime = first_valid_direct_bin(bin_candidates);
    }

    if (runtime == "") {
        cmtk_folder = getDirectory("Choose the CMTK installation or binary folder");
        runtime = cmtk_runtime_from_folder(cmtk_folder);
        if (runtime == "")
            exit("CMTK was not found in the selected folder.\n\nChoose the CMTK installation root, the folder containing the 'cmtk' launcher, or the folder containing make_initial_affine, registration, warp, reformatx, similarity, average_images and avg_adm.");
    }

    validate_posix_cmtk(runtime);
    return runtime;
}

function validate_wsl_cmtk() {
    required_tools = newArray("make_initial_affine", "registration", "warp", "reformatx", "similarity", "average_images", "avg_adm");
    for (t = 0; t < required_tools.length; t++) {
        tool = required_tools[t];
        probe_status = trim(exec("wsl", "sh", "-lc", "cmtk " + tool + " --version >/dev/null 2>&1; echo $?"));
        if (probe_status != "0") {
            probe_output = trim(exec("wsl", "sh", "-lc", "cmtk " + tool + " --version 2>&1"));
            if (probe_output == "")
                probe_output = "No diagnostic output was returned.";
            exit("WSL/CMTK validation failed for '" + tool + "'.\n\nCMTK must be installed in the default WSL distribution.\nFor Ubuntu: sudo apt install cmtk\n\nCMTK output:\n" + probe_output);
        }
    }
    print("WSL/CMTK validated");
}

function path_translate_windows(winpath) {
    if (lengthOf(winpath) < 3 || substring(winpath, 1, 2) != ":")
        exit("Windows WSL mode requires a drive-letter path such as C:/data/image.nrrd. Unsupported path: " + winpath);
    drive = toLowerCase(substring(winpath, 0, 1));
    path = substring(winpath, 2);
    linuxpath = replace(path, File.separator, "/");
    return "/mnt/" + drive + linuxpath;
}

function cmtk_path(native_path) {
    if (platform == "windows")
        return "" + path_translate_windows(native_path);
    return native_path;
}

function run_shell_script(script_text, log_dir, datestamp) {
    command_file = log_dir + File.separator + datestamp + "_command.sh";
    File.saveString(script_text, command_file);

    if (platform == "windows") {
        command_path = cmtk_path(command_file);
        shell_output = exec("wsl", "bash", command_path);
    } else {
        shell_output = exec("sh", command_file);
    }
    return shell_output;
}


// ---------- Template-specific engine ----------
// Each selected channel must be present exactly once in every sample.
// The seed defines the output lattice but is not an extra population member.
function slash_path(path) {
    return replace(path, "\\", "/");
}
function comparable_path(path) {
    path = slash_path(path);
    while (lengthOf(path) > 1 && endsWith(path, "/"))
        path = substring(path, 0, lengthOf(path)-1);
    if (platform == "windows") path = toLowerCase(path);
    return path;
}
function checked_path(path) {
    if (indexOf(path, "\n") >= 0 || indexOf(path, "\r") >= 0 || indexOf(path, "\t") >= 0)
        exit("Tabs and newlines in file paths are not supported: " + path);
    return path;
}
function scan_folders(dir) {
    dir = normalize_folder(dir);
    result = newArray(dir);
    entries = getFileList(dir);
    Array.sort(entries);
    for (d = 0; d < entries.length; d++) {
        if (endsWith(entries[d], "/")) {
            child = scan_folders(dir + entries[d]);
            result = Array.concat(result, child);
        }
    }
    return result;
}
function image_files(dir) {
    entries = getFileList(dir);
    Array.sort(entries);
    result = newArray();
    for (f = 0; f < entries.length; f++) {
        lower = toLowerCase(entries[f]);
        if (endsWith(lower, ".nrrd") || endsWith(lower, ".pic") || endsWith(lower, ".nii"))
            result = Array.concat(result, entries[f]);
    }
    return result;
}
function sample_channel(dir, entries, base, channel) {
    match = "";
    for (f = 0; f < entries.length; f++) {
        if (File.getNameWithoutExtension(entries[f]) == base + "_" + channel) {
            if (match != "") exit("Ambiguous channel " + channel + " for " + dir + base);
            match = dir + entries[f];
        }
    }
    if (match == "") exit("Missing channel " + channel + " for " + dir + base);
    return checked_path(match);
}
function metric_option(metric) {
    if (metric == "Normalized Mutual Information") return "--nmi";
    if (metric == "Standard Mutual Information") return "--mi";
    if (metric == "Correlation Ratio") return "--cr";
    if (metric == "Mean Squared Difference") return "--msd";
    return "--ncc";
}
function wait_batch() {
    // Wait for EVERY PID: bare wait does not reliably propagate worker failure.
    return "failed=0\nfor pid in $pids; do\n  wait \"$pid\" || failed=1\ndone\n" +
           "if [ \"$failed\" -ne 0 ]; then echo 'Registration/reformat/QC failed; see sample logs.'; exit 1; fi\npids=''\n";
}

if (isOpen("Log")) {
    selectWindow("Log");
    run("Close");
}
os_name = getInfo("os.name");
platform = detect_platform(os_name);
print("Template construction: " + os_name + " (" + platform + ")");
if (platform == "windows")
    validate_wsl_cmtk();
else
    cmtk_runtime = resolve_posix_cmtk();

seed_native = checked_path("" + refbrain);
input_native = checked_path("" + image_dir);
output_native = checked_path("" + reg_dir);
initial_seed = q(cmtk_path(seed_native));
input_cmp = comparable_path(input_native);
output_cmp = comparable_path(output_native);
if (output_cmp == input_cmp || startsWith(output_cmp, input_cmp + "/"))
    exit("Choose an output directory outside the input image tree. This prevents prior reformats from becoming specimens.");
if (!File.exists(seed_native)) exit("Seed not found: " + seed_native);

channels = newArray("01");
if (rx2) channels = Array.concat(channels, "02");
if (rx3) channels = Array.concat(channels, "03");
if (rx4) channels = Array.concat(channels, "04");

// Discover and freeze the cohort before creating ANY output.
folders = scan_folders(input_native);
sample_sources = newArray();
sample_count = 0;
for (d = 0; d < folders.length; d++) {
    entries = image_files(folders[d]);
    for (f = 0; f < entries.length; f++) {
        filename_base = File.getNameWithoutExtension(entries[f]);
        if (endsWith(filename_base, "_01")) {
            base = substring(filename_base, 0, lengthOf(filename_base)-3);
            for (ch = 0; ch < channels.length; ch++)
                sample_sources = Array.concat(sample_sources, sample_channel(folders[d], entries, base, channels[ch]));
            sample_count++;
        }
    }
}
if (sample_count < 2) exit("Template construction requires at least two samples with channel 01.");
if (T < 1 || para < 1) exit("Thread and parallel job counts must be positive.");
if (max_iterations < 1 || target_ncc < 0 || target_ncc > 1 || stability_ncc < 0 || stability_ncc > 1)
    exit("Invalid convergence settings.");

getDateAndTime(year, month, dayOfWeek, dayOfMonth, hour, minute, second, msec);
stamp = "" + year + "-" + (month+1) + "-" + dayOfMonth + "_" + hour + "-" + minute + "-" + second + "-" + msec;
run_native = normalize_folder(output_native) + "Template_" + stamp;
if (File.exists(run_native)) exit("Run directory already exists: " + run_native);
File.makeDirectory(run_native);
if (!File.isDirectory(run_native)) exit("Cannot create run directory: " + run_native);
root = cmtk_path(run_native);
manifest = "sample_id\tchannel\tsource_path\n";
for (s = 0; s < sample_count; s++)
    for (ch = 0; ch < channels.length; ch++)
        manifest += "sample_" + (s+1) + "\t" + channels[ch] + "\t" + sample_sources[s*channels.length+ch] + "\n";

finalres = "";
if (res_skip) finalres = " --omit-original-data";
aff_metric = metric_option(affine_reg_metric_string);
warp_metric = metric_option(warp_reg_metric_string);
threads = " --threads " + T;
summary_path = q(root + "/iterations.tsv");
verdict_path = q(root + "/convergence.txt");
latest_path = q(root + "/latest_iteration.txt");

// Each iteration uses the ORIGINAL specimen paths and the prior corrected
// channel-01 template. No accumulated image resampling between iterations.
script = "exec 2>&1\n(\nset -eu\nstart_time=$(date +%s)\nconverged=0\n";
script += "printf 'iteration\\tn_samples\\tmean_NCC\\tmin_NCC\\tmax_NCC\\tsuccessive_template_NCC\\n' > " + summary_path + "\n";

for (iteration = 1; iteration <= max_iterations; iteration++) {
    round_name = "iteration_" + iteration;
    round_root = root + "/" + round_name;
    if (iteration == 1) seed = initial_seed;
    else seed = q(root + "/iteration_" + (iteration-1) + "/template_01.nrrd");
    warp_args = "";
    qc_files = "";
    average_args = newArray(channels.length);
    for (ch = 0; ch < channels.length; ch++) average_args[ch] = "";
    script += "if [ \"$converged\" -eq 0 ]; then\n";
    script += "mkdir -p " + q(round_root + "/samples") + "\npids=''\n";
    script += "echo 'Iteration " + iteration + ": registration, reformatting and NCC'\n";

    for (s = 0; s < sample_count; s++) {
        id = "sample_" + (s+1);
        sample_root = round_root + "/samples/" + id;
        init = q(sample_root + "/initial.list");
        aff = q(sample_root + "/affine.xform");
        w = q(sample_root + "/warp.xform");
        source = q(cmtk_path(sample_sources[s*channels.length]));
        warp_args += " " + w;
        script += "mkdir -p " + q(sample_root) + "\n(\nset -e\n";
        if (init_mode == "center-template") {
            init_option = " --initxlate";
        } else {
            script += cmtk_tool("make_initial_affine") + threads + " " + init_mode + " " + seed + " " + source + " " + init + "\n";
            script += "test -e " + init + "\n";
            init_option = " --initial " + init;
        }
        script += cmtk_tool("registration") + threads + init_option + " " + aff_metric +
            " --dofs " + dof1 + " --dofs " + dof2 + " --exploration " + affine_X +
            " --accuracy " + affine_accuracy + finalres + " -o " + aff + " " + seed + " " + source + "\n";
        script += "test -e " + aff + "\n";
        // A nonzero Jacobian penalty is retained from the original template macro.
        script += cmtk_tool("warp") + threads + " " + warp_metric + " --jacobian-weight 1e-5 " + speed +
            " -e " + X + " --grid-spacing " + G + " --energy-weight 1e-1 --refine " + R +
            " --coarsest " + C + " --ic-weight 0 --accuracy " + warp_accuracy + finalres + " -o " + w + " " + aff + "\n";
        script += "test -e " + w + "\n";

        for (ch = 0; ch < channels.length; ch++) {
            channel = channels[ch];
            source_native = sample_sources[s*channels.length+ch];
            floating = q(cmtk_path(source_native));
            registered = q(sample_root + "/registered_" + channel + ".nrrd");
            average_args[ch] += " " + registered;
            script += cmtk_tool("reformatx") + threads + " --linear --float --pad-out 0 -o " + registered +
                " --floating " + floating + " " + seed + " " + w + "\n";
            script += "test -s " + registered + "\n";
        }

        qc_raw = q(sample_root + "/similarity.txt");
        qc_row = q(sample_root + "/ncc.tsv");
        qc_files += " " + qc_row;
        script += cmtk_tool("similarity") + threads + " --grey " + seed + " " + q(sample_root + "/registered_01.nrrd") + " > " + qc_raw + "\n";
        // Interpret the named NCC field, not a positional guess. Fail on missing/nonfinite values.
        awk_program = "$1==\"SIM\" { for(i=1;i<=NF;i++) if($i==\"NCC\") col=i } $1==\"SIMval\" && col && $col ~ /^[-+]?([0-9]+([.][0-9]*)?|[.][0-9]+)([eE][-+]?[0-9]+)?$/ { if($col>=-1 && $col<=1) { print id \"\\t\" $col; good++ } } END { if(good!=1) exit 1 }";
        script += "awk -v id=" + q(id) + " " + q(awk_program) + " " + qc_raw + " > " + qc_row + "\n";
        script += ") > " + q(sample_root + "/sample.log") + " 2>&1 &\npids=\"$pids $!\"\n";
        if ((s+1)%para == 0 || s+1 == sample_count) script += wait_batch();
    }
    script += "printf 'sample_id\\tNCC\\n' > " + q(round_root + "/ncc.tsv") + "\n";
    script += "cat" + qc_files + " >> " + q(round_root + "/ncc.tsv") + "\n";
    script += "echo 'Registration finished for all " + sample_count + " specimens.'\n";

    // ADM expects spline-study lists sharing the same reference. Exclude the seed's
    // identity deformation so model and intensity average use the same cohort.
    meanwarp = q(round_root + "/mean_deformation.xform");
    adm_log = q(round_root + "/avg_adm.log");
    script += "echo 'Computing mean normalized deformation'\n";
    script += cmtk_tool("avg_adm") + threads + " --no-ref-model --no-ref-data --output-warp " + meanwarp + warp_args + " > " + adm_log + " 2>&1\n";
    script += "cat " + adm_log + "\n";
    script += "test -s " + meanwarp + "\n";
    // CMTK can skip incompatible control-point grids with a warning and exit zero.
    script += "if grep -Ei 'warning:|error:' " + adm_log + "; then echo 'ADM diagnostics require review; refusing to publish a potentially inconsistent template.'; exit 1; fi\n";

    for (ch = 0; ch < channels.length; ch++) {
        channel = channels[ch];
        mean = q(round_root + "/mean_intensity_" + channel + ".nrrd");
        pending = q(round_root + "/template_" + channel + ".pending.nrrd");
        script += "echo 'Averaging channel " + channel + "'\n";
        script += cmtk_tool("average_images") + threads + " --avg --float --outfile-name " + mean + average_args[ch] + "\n";
        script += "test -s " + mean + "\n";
        script += cmtk_tool("reformatx") + threads + " --linear --float --pad-out 0 -o " + pending +
            " --floating " + mean + " -- " + seed + " --inverse " + meanwarp + "\n";
        script += "test -s " + pending + "\n";
    }
    // Successive template NCC is measured in the common lattice, distinct
    // from the population metric. It is not a displacement or Jacobian test.
    stability_raw = q(round_root + "/successive_template_similarity.txt");
    stability_row = q(round_root + "/successive_template_ncc.tsv");
    script += cmtk_tool("similarity") + threads + " --grey " + seed + " " + q(round_root + "/template_01.pending.nrrd") + " > " + stability_raw + "\n";
    script += "awk -v id=template " + q(awk_program) + " " + stability_raw + " > " + stability_row + "\n";
    script += "stability=$(awk '{print $2}' " + stability_row + ")\n";
    summary_awk = "NR>1 {v=$2; sum+=v; if(n==0||v<lo)lo=v; if(n==0||v>hi)hi=v; n++} END {if(n!=expected)exit 1; printf \"%s\\t%d\\t%.8g\\t%.8g\\t%.8g\\t%s\\n\",round,n,sum/n,lo,hi,stability}";
    script += "stats=$(awk -v round=" + iteration + " -v expected=" + sample_count + " -v stability=\"$stability\" " + q(summary_awk) + " " + q(round_root + "/ncc.tsv") + ")\n";
    script += "printf '%s\\n' \"$stats\" >> " + summary_path + "\necho \"Iteration statistics: $stats\"\n";
    // Only publish final names once every channel has been built.
    for (ch = 0; ch < channels.length; ch++) {
        channel = channels[ch];
        script += "mv " + q(round_root + "/template_" + channel + ".pending.nrrd") + " " + q(round_root + "/template_" + channel + ".nrrd") + "\n";
    }
    script += "printf '%s\\n' " + q(round_name) + " > " + latest_path + "\n";
    script += "mean=$(printf '%s\\n' \"$stats\" | awk '{print $3}')\n";
    condition = "BEGIN{exit !(mean>=target";
    if (require_stability) condition += " && stability>=stable_target";
    condition += ")}";
    script += "if awk -v mean=\"$mean\" -v target=" + target_ncc + " -v stability=\"$stability\" -v stable_target=" + stability_ncc + " " + q(condition) + "; then converged=1; fi\n";
    script += "fi\n";
}
script += "if [ \"$converged\" -eq 1 ]; then printf 'CONVERGED\\n'; else printf 'MAX_ITERATIONS_REACHED\\n'; fi > " + verdict_path + "\n";
script += "echo \"Template construction completed in $(($(date +%s)-start_time)) seconds\"\n";
script += ")\nstatus=$?\nprintf '%s\\n' \"$status\" > " + q(root + "/pipeline_status.txt") + "\nexit 0\n";

File.saveString(manifest, normalize_folder(run_native) + "population.tsv");
print("Population: " + sample_count + " samples. Channels: " + channels.length);
print("Seed: " + seed_native);
print("Maximum iterations: " + max_iterations + "; target mean specimen NCC: " + target_ncc);
if (require_stability) print("Also require successive-template NCC >= " + stability_ncc);
print("Output: " + run_native);
print("Registration threads per job: " + T + "; parallel jobs: " + para);
print("The seed is excluded from averaging unless it is explicitly present in the input population.");
print("NCC evaluates registered channel 01 against the seed; it is not a guaranteed anatomical accuracy score.");
if (dry_run) {
    File.saveString(script, normalize_folder(run_native) + "template_command.sh");
    print("Dry run: commands and population manifest saved; no registration performed.");
} else {
    print("Running CMTK; per-sample details are written under samples/.");
    run_output = run_shell_script(script, run_native, "template");
    print(run_output);
    status_path = normalize_folder(run_native) + "pipeline_status.txt";
    status = "missing";
    if (File.exists(status_path)) status = trim(File.openAsString(status_path));
    if (status != "0") {
        print("Template construction FAILED (status " + status + "). Inspect the sample and ADM logs.");
        File.saveString(getInfo("log"), normalize_folder(run_native) + "template_command_log.txt");
        exit("No successful template run: " + run_native);
    }
    iteration_name = trim(File.openAsString(normalize_folder(run_native) + "latest_iteration.txt"));
    verdict = trim(File.openAsString(normalize_folder(run_native) + "convergence.txt"));
    outputs = newArray();
    iteration_native = normalize_folder(run_native) + iteration_name;
    for (ch = 0; ch < channels.length; ch++)
        outputs = Array.concat(outputs, normalize_folder(iteration_native) + "template_" + channels[ch] + ".nrrd");
    for (ch = 0; ch < outputs.length; ch++) {
        if (!File.exists(outputs[ch])) {
            print("Expected output missing: " + outputs[ch]);
            File.saveString(getInfo("log"), normalize_folder(run_native) + "template_command_log.txt");
            exit("Template result incomplete.");
        }
    }
    print("Iteration statistics:");
    print(File.openAsString(normalize_folder(run_native) + "iterations.tsv"));
    print("NCC by specimen in last iteration:");
    print(File.openAsString(normalize_folder(iteration_native) + "ncc.tsv"));
    print("Convergence: " + verdict);
    if (verdict == "MAX_ITERATIONS_REACHED") print("Target not met. The last iteration is a candidate, not a converged template.");
    print("Review anatomy and boundaries before using the latest template as a reference.");
    for (ch = 0; ch < outputs.length; ch++) print(outputs[ch]);
    if (show) Array.show(outputs);
}
File.saveString(getInfo("log"), normalize_folder(run_native) + "template_command_log.txt");

#@ String (visibility=MESSAGE, value="Written by Sandor Kovacs; using CMTK by Torsten Rohlfing", required=false) credit

