# BSC MareNostrum 5: site facts

Each fact is labelled. **measured** = observed on the machine by the team. **documented** = BSC user guide
(https://www.bsc.es/supportkc/docs/MareNostrum5/intro, read it in a browser; it blocks automated fetches) or BSC
support mail. **unverified** = plausible, not confirmed. When a fact here disagrees with what `preflight.sh`
discovers, the machine wins.

## Hosts

| Role | Hostnames | Label |
|---|---|---|
| CPU partition (GPP) login | `glogin1.bsc.es` .. `glogin4` | documented, measured |
| GPU partition (ACC) login | `alogin1.bsc.es` .. `alogin4` | documented, measured |
| Data transfer | `transfer1.bsc.es` .. `transfer4` (equivalent) | documented, measured |
| Accounts portal (SSH keys) | https://hpcaccounts.bsc.es/ | documented (support mail, Oct 2026) |

- Submit GPU jobs from an ACC login node. A GPU-only allocation has only `acc_*` queues. **measured**
- All transfers start on the laptop and target a transfer node. The cluster cannot push to you. **documented**
- VPN: site docs say needed from outside the EU. The team never needed it from Spain. **unverified beyond that**
- Password login is being phased out by end of 2026; keys go through the portal and each upload replaces
  `authorized_keys`. **documented (support mail 14 Oct 2026)** The BSC AI Factory course of 15 Dec 2026 gave the date
  as **13 January 2027** ("SSH keys only, no passwords"). **documented (course slides)** Training accounts created for
  that course still logged in with a password on 15 Dec 2026. **measured**
- `alogin4` and `glogin4` are internal logins with outbound internet, for BSC staff only. **documented (course
  slides, 15 Dec 2026); not tested**
- Training accounts (`nct*`): `sinfo` is refused (`slurm_load_node: Access/permission denied`); `squeue`, `sacct`,
  `sacctmgr show assoc/qos`, `scontrol show reservation` and `bsc_quota` work. **measured (15 Dec 2026)**

## Storage (GPFS, same paths on every node)

| Path | Purpose | Notes |
|---|---|---|
| `/gpfs/home/<project>/<user>` | dotfiles | 80 GB; never run from here (documented) |
| `/gpfs/projects/<project>/<user>` | durable: code, images, venvs, results | quota varies: 1 TB on one allocation, 512 MB on another (measured) |
| `/gpfs/scratch/<project>/<user>` | job I/O, logs | not backed up, purged; 1 to 2 TB (measured) |
| `/gpfs/tapes/hpc/<group>` | long-term archive | reachable only from the transfer nodes; about 400 PB in total (documented: BSC course slides, 15 Dec 2026) |

Training project seen on 15 Dec 2026 (`nct_406`): home `/gpfs/home/nct/<user>` (80 GB), projects and scratch
250 GB each, group quotas. **measured**

Job-local disk: `$TMPDIR` is `/scratch/tmp/<jobid>` on the node's NVMe, about 410 GB free on an ACC node, created per
job and deleted at its end. **measured (15 Dec 2026)** The course slides give 480 GB of local NVMe per GPU node.
**documented (BSC course slides, 15 Dec 2026)**

Commands: `bsc_project list`, `bsc_queues`, `bsc_quota`, `bsc_acct`, plus standard `squeue`, `sacct`,
`sacctmgr show qos <name> format=Name,MaxWall,MaxSubmitPU`. **measured**

`bsc_py_packages -n <package> --no-color` lists which modules already ship a Python package, with versions; without
`-n` it prints only a header. Seen for `torch`: `anaconda/2023.07` 2.2.2, `python/3.14.7`/GCC 2.13.0+cu132,
`python/3.12.1`/GCC 2.6.0.dev+cu126 (449 matches in all). **measured (15 Dec 2026)**

`srun --jobid <id> --overlap nvidia-smi` (or `--overlap --pty bash`) runs a command inside a running job without
stopping it. **documented (BSC course slides, 15 Dec 2026)** On a pending job it fails with "Unable to confirm
allocation ... Job is pending execution". **measured (15 Dec 2026)** On a running job it worked: from `alogin1`,
`srun --jobid <id> --overlap nvidia-smi --query-gpu=name,memory.used,utilization.gpu --format=csv` showed the job's
H100 (rc 0). **measured (15 Dec 2026)**

## Nodes

- ACC node: 4 x NVIDIA H100 with **64 GB** each (measured; not the 80 GB of other H100 systems), 80 CPU cores.
  Billing: 20 cores per GPU, so 5,000 GPU-h = 100,000 CPU-h. **measured**
- Driver seen on ACC nodes: 595.71.05 (September 2026), 595.91.07 / CUDA 13.2 (27 October 2026), so CUDA 12.x and 13.x
  runtimes run under `--nv`. **measured**
- Compute and login nodes: no outbound internet, no fakeroot, no sudo. **measured**
- Architecture x86_64 (`uname -m`). Images and wheels must be built for `linux/amd64`. **measured**
- Container runtime: `module load singularity/4.1.5` (version at the time; `module avail singularity`). **measured**
- Module Python: `python/3.12.1`, hierarchical under `intel` + `mkl`; its sqlite3 is broken. **measured**
- System Python on nodes without modules: 3.9, no scientific packages. **measured (July 2026)** Still 3.9.21 on
  `alogin1`, and `python` (not only `python3`) resolves to it, so a script that forgets `module load` runs on 3.9
  without an obvious error. **measured (15 Dec 2026)**
- OS on `alogin1` and ACC compute nodes: RHEL 9.6, glibc 2.34; `manylinux_2_28_x86_64` wheels install and run.
  **measured (15 Dec 2026)**
- Modules on `alogin1` (15 Dec 2026, **measured**; versions change, re-check with `module -t avail`):
  `python/3.8.1`, `3.11.5-gcc`, `3.12.1`, `3.12.1-gcc`, `3.13.0-gcc`, `3.14.7-gcc` (the last sets `PYTHONHOME` and
  `PYTHONPATH` and ships numpy and torch tools in its own site-packages); `anaconda/2023.07` (Python 3.11.3, torch
  2.2.2+cu121, torchvision, JupyterLab) and `anaconda/2024.02`; `pytorch/2.4.0`; `tensorflow/2.16.1`; `cuda/11.8` to
  `cuda/13.3`; `cudnn` 8.x and 9.x; `nccl/2.19.4` to `2.24.3-1`; `singularity/3.11.5`, `4.1.5`.

## Queues (QoS)

| QoS | Use | Limits (measured, Sep 2026) |
|---|---|---|
| `acc_debug` | smoke, image checks | max wall 2 h; **MaxSubmitPU 1, MaxJobsPU 1** (one job per user at a time, so a 2-task array is rejected there) |
| `acc_ehpc` | production on EuroHPC GPU allocations | max wall 3 days; `MaxSubmitPU` 366, counting every array task |
| `acc_interactive` | interactive sessions | max wall 2 h; `MaxSubmitPU` 366, **MaxJobsPU 1**; runs in its own partition `accinteractive`, outside course reservations (measured 15 Dec 2026) |
| `acc_training` | course and training accounts | max wall 2 days; `MaxSubmitPU` 366, no `MaxJobsPU`; up to 4 nodes (documented) (measured 15 Dec 2026) |
| `gp_debug`, `gp_ehpc` | the CPU-partition equivalents | rejected on a GPU-only allocation |
| `gp_training`, `gp_interactive` | CPU-partition equivalents on a training account | not submitted by the team |

Every `sbatch` needs `--account` (`-A`) and `--qos` (`-q`).

## Reservations

Courses and planned runs get a reservation: nodes held for named accounts in a time window. `scontrol show reservation`
lists them (works on training accounts). A reservation belongs to ONE partition: pair it with a QoS of that partition
(`--reservation=<name> -q acc_*` for `PartitionName=acc`). Seen 15 Dec 2026: `WAPAIF`, 15 ACC nodes, 09:00 to 19:00,
account `nct_406`; jobs with `acc_training` started within seconds. **measured** Queue time for a whole 4-GPU node: over a day at times;
two GPUs: minutes. **measured**

## Programmes that give startups access

- BSC AI Factory accelerator (https://bsc-aifactory.eu/accelerator/): 5,000 GPU-hours on MN5 per startup. **documented**
- EuroHPC AI Factories Playground Access: allocations of 5,000 GPU-h for 3 months, with a final report due within 3
  months of the end. **documented**
