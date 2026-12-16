# Lessons, with what actually happened

Every entry below comes from a real incident in one startup's first two allocations on MareNostrum 5
(June to October 2026, about 500 submissions, 21,000 tasks, 7,000 GPU-hours). Nothing here is copied
from a manual. "Rule" is what to do; "Seen" is the evidence; "Fix" is what the team changed.
Items marked *documented, not seen* are site guidance the team followed without ever triggering it.

Entries dated **15 Dec 2026** come from a second source: one day on a BSC AI Factory training account
(project `nct_406`, workshop reservation `WAPAIF`, password login, GPU partition, about 10 jobs), driven by hand
over SSH rather than through this toolkit's scripts. Each is marked *seen once* where it was observed a single
time and its cause is not established; treat those as warnings, not rules.

## Connect

1. **Rule:** Key-based SSH only. Password prompts make unattended steps fail silently.
   **Seen:** a background push "exited 0" after every ssh attempt died at the password prompt; nothing arrived.
   **Fix:** `ssh -o BatchMode=yes <user>@<host> hostname` must print the hostname before any script runs.
2. **Rule:** The portal key upload replaces the whole `authorized_keys`. Include every key you still want.
   **Seen:** BSC moved to portal-managed keys in October 2026 and announced the end of password login by end of 2026.
3. **Rule:** Ship command sequences and long lists as files, never as terminal pastes.
   **Seen:** a 1,094-character line lost chunks when pasted into the login node; a multi-block paste garbled; one
   submission ran on a truncated list and was cancelled while pending.
   **Fix:** lists rsync'd as files with a `wc -l` guard; sequences as scripts.
4. **Rule:** When a human pastes for you: one fenced block, commands only, `cd` first. Explanation above the block.
   **Seen:** a final submit placed after a prose line was never pasted; the final never ran; everything was cancelled.

4b. **Rule:** `BatchMode=yes` refuses a host key it has never seen; a fresh laptop knows none. Use
    `StrictHostKeyChecking=accept-new` (accept unknown, still refuse changed).
    **Seen (27 Oct 2026):** two never-contacted hosts answered "Host key verification failed", which reads like a key
    problem and is not.
4c. **Rule:** Login nodes go down one at a time. Try the next number of the same family before blaming the network.
    **Seen (27 Oct 2026):** glogin1 "Connection refused", glogin3 timed out, glogin2 and all alogin/transfer nodes fine.
4d. **Rule:** The remote login shell prints module banners on stderr for every non-interactive command. Capture stdout
    only, strip ANSI colours and terminal hyperlinks before parsing BSC command output.
    **Seen (27 Oct 2026):** the project code sat inside a colour escape sequence; a word-boundary regex missed it.
4e. **Rule:** Training and workshop accounts can be password-only (no key in the portal yet). Do not script against
    the password: let the human log in ONCE in a terminal with SSH connection sharing (`ControlMaster auto`,
    `ControlPath`, `ControlPersist 4h`), then every scripted `ssh`/`rsync`/`ssh -O forward` reuses that socket with
    no prompt. Each host family needs its own login (the shared connection to `alogin1` does not cover `transfer1`).
    **Seen (15 Dec 2026):** a whole day of scripted submits, checks and an rsync ran over one human login to `alogin1`;
    the first rsync to `transfer1` asked for the password again. *Not tested:* `preflight.sh` (which uses
    `BatchMode=yes`) over such a shared socket; it should reuse it, since an existing master needs no authentication.
4f. **Rule:** Keep the key-generation prompt and the login prompt in separate, labelled terminals.
    **Seen (15 Dec 2026):** an `ssh-keygen` passphrase prompt in one pane was taken for the login prompt of an rsync in
    the pane below it; the human cancelled the rsync, which was still at the host-key question.

## Transfer

5. **Rule:** Know which rsync you have. macOS ships openrsync (or rsync 2.6.9 on older systems).
   **Seen:** `--chown` and `--info=progress2` do not exist there. **Fix:** Homebrew rsync when present; `-P` otherwise.
6. **Rule:** Verify a large image's sha on the remote side before anything uses it.
   **Seen:** a 13.2 GB image arrived as a 172 MB stub; every job died at mount with a bad superblock.
7. **Rule:** A dataset push mirrors its source (`--delete`), or the remote becomes the union of every version pushed.
   **Seen:** files dropped locally survived remotely; three result sets reported three different counts.
8. **Rule:** A mutable remote data path carries an identity stamp (a VERSION file) that is read back before submit.
   **Seen:** a re-push silently repointed later runs; two result sets were compared as one experiment.
9. **Rule:** Never pull large re-derivable artifacts into timestamped pull directories.
   **Seen:** 25 copies of a 50 GB merged model = 872 GB on the laptop; a backup watcher then mirrored 951 GB to cloud storage.
10. **Rule:** rsync exit 23 for a missing optional source or a refused attribute is normal. Handle it narrowly; remove
    empty staging dirs; pull with `-rlt`, not `-a`.
    **Seen:** under `set -e` a missing optional directory aborted the pull after results had already transferred, and
    the empty staging directory then "won" as the newest pull. Again on 27 Oct 2026: the toolkit's own first live pull
    exited 23 on a `chmod` of the destination folder after both files had arrived.
11. **Rule:** Logs written to the submit directory (relative `-o`) are not in your logs folder. Pull them explicitly.
    **Seen:** four failed tasks could only be diagnosed from state codes because the logs sat unreachable on the cluster.
12. **Rule:** Pull study and state databases with results; they size the next round's wall time.
13. **Rule:** Results are many small files. Batch the pulls.
    **Seen:** one pull was 13 GB in 59,735 files; 102 pulls totalled about 570 GB. The 200 GB transfer request was too low.
13b. **Rule:** A push that stops printing is not necessarily slow upload. Check the TCP socket before waiting longer
    (`ss -tni dst <transfer node IP>`: empty send queue and `bytes_acked` equal to `bytes_sent` minus retransmits
    means the laptop has nothing left to send), then time a plain `ls` of the stuck directory from the transfer node
    and from a login node. If only the transfer node hangs, stop the push, re-send the remainder through the login node
    (same GPFS) and verify every file by checksum from the login node.
    **Seen once (15 Dec 2026):** a 20-file, 46 MB rsync to `transfer1` stalled after the large file had fully arrived;
    the socket was idle with everything acknowledged; `ls` of the target directory hung past a 15 s timeout on
    `transfer1` while the same directory listed in 0.38 s from `alogin1` and another directory listed in 0.40 s from
    `transfer1`. The remaining two files went through `alogin1`; `md5sum -c` then passed for 20 of 20. Cause not
    established (one GPFS directory on one transfer node).

## Storage

14. **Rule:** Run `bsc_quota` before the first push. A new allocation's project quota can be tiny.
    **Seen:** "Disk quota exceeded" at 287 MB of an image: 512 MB project quota, 1.95 TB scratch.
    **Fix:** working tree on scratch; quota raise requested from support.
15. **Rule:** Scratch is not backed up and is purged. Stage results to projects inside the job; pull logs promptly.
    **Seen:** a job that errored before its staging step left everything stranded on scratch. (The purge itself was
    never observed; the team's ruling was "weeks, not days".)
16. **Rule:** `flock` does not serialise across nodes on GPFS. Build shared things once, gate on a `.ready` marker.
    **Seen:** three array tasks entered a one-time venv build at once: two pips, one venv, OSError.
17. **Rule:** Every task and job writes to its own path. Shared stores race.
    **Seen:** two trainings sharing one datasets cache: one died while the other loaded identical data fine.
18. **Rule:** Two jobs that render the same config filename clobber each other.
    **Seen:** one job's edits landed in the other's config mid-flight ("no gradient_accumulation_steps key").
    **Fix:** job-unique filenames.
19. **Rule:** Keep caches off `$HOME` and set each cache variable explicitly.
    **Seen:** inside the container the hub cache resolved elsewhere, a pre-staged kernel was never found, the job died.
19b. **Rule:** `/gpfs/home` can be slow enough to dominate a short job. Keep job inputs, outputs and tool state
    (Jupyter runtime and data dirs, IPython, caches) off it, as lesson 69 says, and judge a slow first run against
    the same job run from projects or scratch before blaming the code.
    **Seen once (15 Dec 2026):** a dataset-split job run from `/gpfs/home/nct/<user>/HPC` took 2 min 31 s; the trainer's
    run of the same script and data took 3 s. In the same session, JupyterLab paused 2 min 44 s just before writing its
    cookie secret under `~/.local/share/jupyter/runtime`, and its file-listing API took 47 s for a 12-entry
    directory in home. Cause not established: shared workshop load and home-directory GPFS are both candidates; the
    team did not rerun from scratch to separate them.
    **Same day, later:** `templates/jupyter.sbatch`, with every Jupyter state directory on scratch and the notebook
    directory in projects, started in 1.3 s (versus a 2 min 44 s pause in home) and its file listing answered in
    0.07 s (versus 47 s). Different node and hour, one run each: consistent with home GPFS as the cause, not proof.

## Environment and software

20. **Rule:** No outbound internet on compute or login nodes. Stage dependencies, weights, kernels; force hub clients offline.
    **Seen:** the first smoke found system Python 3.9 with no numpy, pandas or scikit-learn importable.
21. **Rule:** `#!/bin/bash -l` on every batch script.
    **Seen:** a plain `#!/bin/bash` does not source the module system; `module load` failed and `set -e` killed the job.
    Three submissions lost to module-chain mistakes.
22. **Rule:** Hierarchical Python modules need their toolchain first (`module load intel mkl python/3.12.1`), then
    `unset PYTHONHOME PYTHONPATH`, or the module shadows your venv.
22b. **Rule:** Never put `module load` inside a pipeline (`module load x | tail`). Each side of a pipe is a subshell;
    the environment change dies with it and the next command still runs the system Python.
    **Seen (15 Dec 2026):** after `module load python/3.14.7-gcc 2>&1 | tail -2`, `which python3` still said
    `/usr/bin/python3` (3.9.21). Loaded on its own line, the module's `python3` is 3.14.7 with pip 26.2.1.
    Redirect instead: `module load x >/dev/null 2>&1`.
23. **Rule:** The container runtime is a module (`module load singularity/<ver>`), not on the default PATH.
    **Seen:** instant failure "execve(): singularity: No such file or directory".
24. **Rule:** The site's module Python can have broken stdlib extensions.
    **Seen:** `import sqlite3` fails under the Intel-built Python 3.12.1 (old libsqlite3); optuna imports it eagerly.
    **Fix:** `pysqlite3-binary` in the bundle plus a `sitecustomize.py` swap.
25. **Rule:** pip evaluates dependency environment markers against the laptop, not the target.
    **Seen:** bundling on an ARM Mac silently dropped greenlet (marker names x86_64/aarch64, not arm64); install failed on
    the cluster with "No matching distribution". A GPU library's CUDA dependency was likewise absent.
    **Fix:** name such packages explicitly; install the GPU library with `--no-deps` in the CPU venv.
25b. **Rule:** A dependency published only as a source distribution cannot enter a `--only-binary=:all:` bundle.
    Build it into a wheel on the laptop (`pip wheel -w <bundle> <pkg>`), add it to the bundle, and re-run the
    download with `--find-links <bundle>` so the resolver sees it.
    **Seen (15 Dec 2026):** bundling a package with a `templates` extra stopped at `pybars3>=0.9.7` ("from versions:
    none"); `pybars3` and its dependency `PyMeta3` exist on PyPI as sdists only. Built locally as pure-Python wheels,
    the 71-wheel bundle (115 MB, cp314 manylinux_2_28) then installed offline with `--no-index`.
25c. **Rule:** Compiled `manylinux_2_28_x86_64` wheels run on MN5 (RHEL 9.6, glibc 2.34) once the matching module
    Python is loaded. Check the tag before building a container for a compiled wheel: `python -m pip debug --verbose`
    on the login node lists the tags that Python accepts.
    **Seen (15 Dec 2026):** a cp314 wheel with 796 compiled extension modules and another with 164 installed offline
    into a `python/3.14.7-gcc` venv and every extension imported inside a job on an ACC node. The import failures that
    did occur (15 of 164) were missing optional pure-Python dependencies, one of them undeclared in the package
    metadata, not binary incompatibility.
26. **Rule:** Key a cached venv on the wheel's content hash, not its filename.
    **Seen:** a package pinned at 0.1.0 kept its filename across rebuilds; the reinstall was skipped forever; a 702-task
    sweep died at config load leaving 702 zero-byte files.
27. **Rule:** One OpenMP runtime per process; set `OMP_NUM_THREADS` explicitly.
    **Seen:** a duplicate OpenMP runtime in the CPU stack segfaulted.
28. **Rule:** JIT compilers inside an NGC container may not find the driver library on the cluster.
    **Seen:** `torch.compile` failed with "libcuda.so cannot found!" (driver under `/usr/local/cuda/compat/lib`).
    **Fix:** compile off by default.

28b. **Rule:** On macOS, let Docker build the image and let apptainer only convert it from the Docker daemon
    (`docker-daemon://`). No `%post` runs inside apptainer, so no privileged nesting and no shell under emulation.
    **Seen (27 Oct 2026):** the nested builder (apptainer inside a privileged container, the recipe that built every
    image on macOS 26) fails on macOS 27 / current colima at "Failed to spawn stage 1", for amd64, for `--arch amd64`
    on a native builder, and even for a native arm64 alpine def. The conversion route built the same 13 GB image.

## Containers

29. **Rule:** Build for the cluster's architecture, x86_64, whatever the laptop is.
    **Seen:** July 2026: an ARM image, the default on an Apple-Silicon Docker VM, would not run on the cluster.
    **Fix:** `--platform linux/amd64` forced on the builder; Rosetta enabled in the VM. Verify with `sif list` (shows
    "squashfs amd64") and the image smoke on a GPU node.
30. **Rule:** Import checks inside an emulated amd64 build can fail falsely. Only the cluster proves an image.
    **Seen:** x86 numeric libraries crashed at import (SIGILL) under emulation; the image ran fine on the cluster.
31. **Rule:** No image builds on the cluster: no fakeroot, no sudo, no internet. Build elsewhere, copy the `.sif` in.
32. **Rule:** The cluster runs containers as your uid. Interpreters under root-only paths are not executable.
    **Seen:** "exec: .../python: Permission denied", exit 126 in 13 s, caught by the image smoke.
    **Fix:** `chmod -R a+rX` on the app and venv paths in `%post`.
33. **Rule:** Never pip-install a second framework over a vendor-matched base; pin numpy to the base's version.
    **Seen:** reinstalling numpy over the base gave "RuntimeError: Numpy is not available" at `torch.from_numpy`.
34. **Rule:** Check the base image's Python against your package's requirement before building.
    **Seen:** one NGC tag shipped Python 3.10; the install aborted with "requires a different Python".
35. **Rule:** A base image can bake in a dead package-index host.
    **Seen:** `pypi.ngc.nvidia.com` was NXDOMAIN; two builds died in timeouts. **Fix:** repoint the extra index.
36. **Rule:** A killed build leaves a `.sif` that looks complete. Check the header; confirm the build wrote where the push reads.
    **Seen:** a 5.98 GB "invalid magic" corpse after a mid-write kill; separately, a build wrote into a different checkout and
    the pushed image was a week old.
37. **Rule:** On macOS the Docker VM shares only `$HOME`; long builds must be detached and kept awake.
    **Seen:** a workdir outside `$HOME` mounted empty ("no such file" at def open); one build was killed by a memory
    watchdog at "Creating SIF file"; another died because the VM was not running after a reboot.
    **Fix:** build under `$HOME`, `nohup caffeinate -i ...`.
38. **Rule:** The build tool refuses to overwrite an existing image, and says so on the LAST line.
    **Seen:** a wrapper reported exit 0 over "FATAL: build target already exists"; the stale image was pushed.
39. **Rule:** Code in an image is stale until rebuilt. A fresh sbatch on a stale image gives no error.
    **Seen:** a stale-schema image killed every GPU job at config load in about 11 s; a freshness check that only looked at
    the wheel said "no blockers" while the container was 40 minutes stale.
40. **Rule:** Images run on compute nodes only.
    **Seen:** `singularity exec` on the login node failed for want of `/scratch/tmp`.

40b. **Rule:** In WSL2, `apptainer build --fakeroot` fails ("failed to mount binfmt_misc filesystem: invalid argument")
    because Windows interop already mounts binfmt_misc. Build with `sudo`.
    **Seen (27 Oct 2026):** Windows Server 2022, WSL2 Ubuntu 24.04, apptainer 1.5.5, normal user with subuid.

40c. **Rule:** A host OS upgrade can break an image-build recipe that has not changed. Date the last good build
    against the upgrade before touching the recipe.
    **Seen (27 Oct 2026):** apptainer-in-docker on macOS: same colima profile, same builder image digest, same def; last
    good build 22 Sep on macOS 26.6.2; macOS 27.0.1 installed 3 Oct; now even a 3-line alpine `%post` fails at
    "Failed to spawn stage 1". The team's own script comments also claimed the recipe used Rosetta; the profile that
    worked had Rosetta off. Official-looking text, including your own, is not evidence.

## Submit

41. **Rule:** Pass `--cpus-per-task` on every `srun` and export `SRUN_CPUS_PER_TASK`.
    **Seen:** a rank silently received one core; the dataloader starved. Measured: inheritance from `#SBATCH` is
    unreliable even with the export.
42. **Rule:** `sbatch --export` splits on commas. Never pass a list through it.
    **Seen:** a 60-item value truncated at the first comma; the job ran one item.
43. **Rule:** With `--export=ALL`, variables left in the shell leak into the next submission.
    **Seen:** a results path exported by an earlier command sent a new sweep's output into the old folder.
44. **Rule:** Never let an empty command substitution fall through to a script default.
    **Seen:** a `$(...)` that depended on a laptop-only tool returned empty on the login node; the sbatch ran its
    hardcoded default list. Twice. **Fix:** scripts refuse to run without an explicit input.
45. **Rule:** `#SBATCH` lines cannot expand variables, and SLURM does not create log directories.
    **Fix:** absolute paths rendered into the file; `mkdir -p` the logs directory before `sbatch`.
46. **Rule:** Do not change sbatch files, images, bundles or datasets that pending or running jobs read.
    **Seen:** a code push during a running array killed 20 tasks with no log at all.
47. **Rule:** `afterok` on an array needs every task to succeed; one TIMEOUT leaves the dependent job pending forever.
    **Seen:** two tuning workers hit the wall; the chained finals died "DependencyNeverSatisfied".
    **Fix:** resubmit, resume, re-chain by hand.

47b. **Rule:** Never pipe into `head`/`grep` in a batch script that runs under `set -o pipefail`. The reader closes the
    pipe, the writer dies with SIGPIPE, and `set -e` ends the job: exit code 13, no error text, no `srun` step.
    **Seen (27 Oct 2026):** `nvidia-smi | head -4` killed the image smoke in 17 s; `sacct` showed `ExitCode 13:0`.
    Ask the tool for what you want (`nvidia-smi --query-gpu=... --format=csv`) instead.
47c. **Rule:** When a site offers several versions of a module, pick the newest explicitly. `module avail` lists
    3.11.5 before 4.1.5.
    **Seen (27 Oct 2026):** the first rendered job loaded `singularity/3.11.5`; the version every production job used was 4.1.5.

## Queue and QoS

48. **Rule:** Confirm which queues the allocation has before writing scripts. GPU-only allocations reject CPU QoS names;
    CPU-only tasks can still run on GPU nodes without requesting a GPU.
    **Seen:** `bsc_queues` showed only `acc_debug / acc_ehpc / acc_interactive`; `gp_ehpc` gave "Invalid qos specification".
49. **Rule:** The per-user submission cap counts every array task, pending or running. Size each send against the
    whole queue; send in drained batches.
    **Seen:** two 360-task arrays sent together: the second rejected with `QOSMaxSubmitJobPerUserLimit`, the dependent GPU
    chain aborted behind it. Two live patches made it worse; the fix was cancel everything, redesign once, resend.
50. **Rule:** A whole-node GPU request can wait over a day; partial-node requests start in minutes.
    **Seen:** 4-GPU requests pending more than a day while two co-located GPUs were free. **Fix:** effective batch made
    invariant to GPU count; inference on 2 GPUs.
51. **Rule:** Know the QoS maximum wall (3 days on the production GPU QoS, 2 hours on debug). Shorter walls on a resume
    get better priority.

51b. **Rule:** The debug QoS has its own tiny submission cap: one job per user. Smoke with one task there, one at a
    time; arrays and anything parallel go to the production QoS.
    **Seen (27 Oct 2026):** a 2-task array on `acc_debug` was rejected with `QOSMaxSubmitJobPerUserLimit`;
    `sacctmgr` shows `MaxSubmitPU 1, MaxJobsPU 1` for it and 366 for `acc_ehpc`.
    **Seen again (15 Dec 2026):** a training job chained with `--dependency=afterok:<split job>` on `acc_debug` was
    rejected at submit (`QOSMaxSubmitJobPerUserLimit`) because the split job held the one slot. A pending dependent job
    counts against the cap: on `acc_debug`, submit the next step only after the previous one ends.
51c. **Rule:** A reservation is bound to one partition and a list of accounts. Read it before using it:
    `scontrol show reservation <name>` (fields `PartitionName`, `Accounts`, `StartTime`, `EndTime`, `Nodes`). Pair it
    only with a QoS of that partition.
    **Seen (15 Dec 2026):** the workshop reservation `WAPAIF` (15 ACC nodes, 09:00 to 19:00, account `nct_406`) had
    `PartitionName=acc`. Jobs with `-q acc_training --reservation=WAPAIF` started within seconds (a 1-GPU test, and a
    Jupyter job); the course email's example paired it with `gp_training` (CPU partition); participants reported the
    reservation "failing for everybody". The `gp_training` pairing itself was not submitted by the team.
51d. **Rule:** `acc_interactive` runs in its own partition (`accinteractive`), outside course reservations. If a job
    there pends with `ReqNodeNotAvail`, check whether it is alone in the partition (`squeue -p accinteractive -h`);
    if so it is not waiting behind anyone: cancel it and resubmit the same script with a production or training QoS
    (and the reservation, if one exists).
    **Seen once (15 Dec 2026):** a Jupyter job on `acc_interactive` pended with `ReqNodeNotAvail, May be reserved for
    other job` as the only job in `accinteractive`; resubmitted with `-q acc_training --reservation=WAPAIF`, it ran on
    a reserved node at once. `sinfo` is refused on training accounts (`slurm_load_node: Access/permission denied`),
    so the node state itself could not be read.
51e. **Rule:** A QoS can carry a group cap shared by everyone on it (`GrpTRES`, e.g. `node=16`), separate from
    the per-user caps. Read it with `sacctmgr -n -P show qos <qos> format=Name,GrpTRES,MaxTRESPU,MaxJobsPU,MaxSubmitPU`
    before promising a start time. A job held by it shows `QOSGrpNodeLimit` and `start=N/A`, and a training account
    cannot see the other users' jobs that fill the cap.
    **Seen (15-16 Dec 2026):** a 1-node, 4-GPU job on `acc_training` (`GrpTRES node=16`) waited 5 h 40 min
    (submitted 20:56, started 02:37) for 7 minutes of work; `sbatch --test-only` had estimated a 25-minute wait. In the
    same hour a 1-GPU job on `acc_debug` started in 1 s.

## Budget

52. **Rule:** Find out whether the allocation bills GPU-hours or core-hours before any arithmetic. It swings the usable
    budget fourfold. Here: 5,000 GPU-h = 100,000 CPU-h at 20 cores per GPU. `sacct` core-hours double-count SMT threads.
53. **Rule:** The spend is long multi-worker GPU searches, and a restart doubles it. Elapsed time bills, not wall.
    **Seen:** a 16-worker x 48 h chain ran twice; about 7,000 core-hours lost; a cancelled stale round burned about
    410 GPU-h. A 40-trial study ran 43 trials.
53b. **Rule:** Many short trainings go in a few full jobs, not one job each. Per job, environment setup (venv install
    from local wheels plus model copy to `$TMPDIR`) costs 60 to 80 s, and the queue can cost hours (51e). Run one
    process per GPU that trains its items one after another with the model loaded once, all 4 GPUs of the node busy.
    Running several trainings on the same GPU adds little once one already keeps it busy.
    **Seen (15-16 Dec 2026), LoRA r16 on a 4B model, 8 examples, 3 epochs, one H100 64 GB:**
    - 1 alone: 50.8 s, of which the trainer reported 40.4 s; peak 15.0 GB; GPU utilisation 81 %.
    - 3 on one GPU: 136 s for all 3 (45.4 s each, about 11 % better); peak 44.9 GB; utilisation 98 %. A fourth would
      not fit.
    - 4 at once, one per GPU: 53.5 s; the trainer reported 37.0-37.3 s each, so the GPUs of a node did not slow each
      other down.
    - 12 at once, 3 per GPU: 141.9 s, i.e. 11.8 s of node time per adapter (about 300 per hour per node).
    All 19 runs exited 0. The job's accounting showed `billing=160` for 4 GPUs and 80 CPUs.

## Failure and recovery

54. **Rule:** Keep search state durable at a path that does not depend on the job id, so a resubmit resumes it.
    **Seen:** two 12 h tuning arms hit the wall with in-memory state and lost every trial, about 24 GPU-hours.
55. **Rule:** TIMEOUT means resubmit the same command with a wall sized from the progress. Count completed work first.
    **Seen:** a leader timed out at 2 days; a bespoke database-rebuild tool was built; the plain resume took minutes.
56. **Rule:** Size walls from measured step counts with margin. Reusing a smaller job's wall for a bigger one times out.
    **Seen:** a 12 h wall reused for 2.5x the data; a final undersized at 12 h resubmitted at 36.
57. **Rule:** Unbuffered stdout and periodic checkpoints, or a timeout leaves no log and nothing on disk.
    **Seen:** a trainer with buffered stdout timed out at 8 h with no progress log; a model with no checkpoint lost all of it.
58. **Rule:** Long fine-tunes run with `--requeue` and resume from a checkpoint whose path comes from the live config.
    **Seen:** a stale hardcoded run name made the resume load another run's checkpoints: "size mismatch lora_B".
59. **Rule:** On 64 GB GPUs a frozen bf16 base is replicated per GPU under ZeRO-2 and ZeRO-3. Quantise the base; size
    inference batches to a measured token ceiling.
    **Seen:** OOM at 54 GB per GPU on a 27B model; `device_map` OOM past batch 16.
60. **Rule:** When a submission goes wrong, cancel what is yours and redesign once.
    **Seen:** two patches on a live queue made it worse; the clean restart took one command.
61. **Rule:** A run that died at the wall printed verdicts before it died. Read the log, not the exit code.
    **Seen:** exit 124 at a 90-minute wall already showed two failures at 52%; the two-hour rerun found the same two.

## Monitoring

62. **Rule:** Assert GPU visibility and log the driver banner at job start.
    **Seen:** without `--gres`, `nvidia-smi -L` says "No devices found" and the job trains on the CPU.
63. **Rule:** A cheap smoke on the debug queue before every fleet or new image.
    **Seen:** the image smoke caught exit 126 in 13 s; a flag forwarded to torchrun failed instantly; a limit-5 run caught a
    bad bundle before 700 tasks.
64. **Rule:** A result can claim a setting that was never applied. Byte-compare a variant against the baseline.
    **Seen:** 720 of 720 outputs byte-identical to the baseline at six times the cost; a GPU variant identical to baseline
    cost about 20 GPU-hours.

## Laptop side

65. **Rule:** A laptop that slept looks like a hung process. Check the sleep log; keep the machine awake.
    **Seen:** a process "hung 17 h at 99% CPU" finished two minutes after the lid opened; a signed request expired mid-call;
    `caffeinate -i` does not stop lid-close sleep. **Fix:** `pmset -g log | grep -E "Sleep|Wake"` first; `caffeinate -dims`.
66. **Rule:** zsh does not word-split unquoted variables; bash does.
    **Seen:** a command "completed" in 0 s with exit 0 because its arguments went in as one word. Six times.
67. **Rule:** Anything under `/private/tmp` on macOS disappears on restart.
    **Seen:** a restart cleared a scratch clone with about 15 commits.
68. **Rule:** Laptop and cluster numerics differ slightly. The decision number comes from the cluster.
    **Seen:** the same fit scored 0.2936 on ARM and 0.2853 on the cluster.

## Interactive notebooks (Jupyter on a GPU node)

68b. **Rule:** Read the URL Jupyter itself prints (`http://127.0.0.1:<port>/lab?token=...`) and build the tunnel from
    that port and the job's node. A tunnel line echoed by the job script before Jupyter starts is a guess.
    **Seen (15 Dec 2026):** the course's Jupyter script printed `ssh -L 8888:<node>:8888 <user>@alogin4.bsc.es` before
    launching; `alogin4` is a BSC-staff-only login (per the same course's slides; not tested), and the port is only known once Jupyter has bound it (Jupyter
    moves to the next free port when the requested one is taken).
    **Seen (15 Dec 2026, `templates/jupyter.sbatch`, job 50169873):** on `as01r4b08` Jupyter logged "The port 8890
    is already in use, trying another port" and served on 8891; a tunnel built from the requested port would have
    reached someone else's server or nothing.
68c. **Rule:** With a shared SSH connection already open (lesson 4e), add the tunnel to it instead of opening a new
    login: `ssh -O forward -L <bind>:<port>:<node>:<port> <host>`; remove it with `ssh -O cancel` and the same
    `-L`. Test it before handing it to the human: `/api/status` without the token answers 403 and the `/lab?token=`
    URL answers 200 when the tunnel reaches Jupyter.
    **Seen (15 Dec 2026):** forwards added this way needed no password; 403 and 200 as above.
68d. **Rule:** `127.0.0.1` in the URL means the device running the browser. If the human browses from another device
    (a tablet, a second machine), either forward the port in that device's own SSH client to the laptop's
    `127.0.0.1:<port>`, or bind the laptop's forward to its LAN address, which exposes the token-protected notebook to
    that network: say so before doing it. Find the human's real device before choosing an address (`SSH_CLIENT` of
    their terminal session); a VPN peer can be a relay, not the device.
    **Seen (15 Dec 2026):** a forward bound to the laptop's WireGuard address never received the tablet's request: that
    peer answered pings at about 150 ms, a remote relay, not the tablet. A local forward in the tablet's SSH client to
    the laptop's `127.0.0.1:8888` worked.
68e. **Rule:** A JupyterLab file panel that stays empty is a slow listing, not a missing directory. Query
    `GET /api/contents?content=1` with the token and time it before suspecting the notebook directory; open a notebook
    directly at `/lab/tree/<path>.ipynb` meanwhile.
    **Seen once (15 Dec 2026):** the panel showed nothing; the API returned all 12 entries after 47 s (see 19b).

## Etiquette

69. **Rule:** Never submit or run work from `/gpfs/home`. *Documented, not seen:* login nodes kill processes over 5 min of CPU.
70. **Rule:** Throttle arrays (`%K`); the throttle limits running tasks, not queued ones.
71. **Rule:** Shared large inputs live read-only in one path; separate workstreams by scratch namespace, image and job name.

## Not verified by the team (do not state as fact)

- Whether the transfer nodes have outbound internet.
- Whether `apptainer build` or `pull` works anywhere on the cluster (never attempted; stated impossible by site guidance).
- Whether the BSC VPN is needed from inside the EU (site docs say outside the EU only; the team worked from Barcelona
  without it).
- Whether a code push is safe while an array is pending (sources disagree; treat as unsafe).
