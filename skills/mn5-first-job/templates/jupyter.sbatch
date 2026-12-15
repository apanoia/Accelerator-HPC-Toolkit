#!/bin/bash -l
# -l = login shell: without it `module load` is undefined and the job dies at the first module line.
# jupyter.sbatch: JupyterLab on a GPU node, reached from the laptop through an SSH tunnel via the login node.
# The laptop side (finding the URL, the tunnel, other devices) is in SKILL.md "Interactive notebook" and
# references/lessons.md 68b-68e. A notebook holds its GPU for the whole wall, idle or not: keep WALLTIME short.
#SBATCH --job-name=__JOB_NAME__
#SBATCH --account=__PROJECT__
#SBATCH --qos=__QOS__
__RESERVATION_LINE__
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --gres=gpu:__GPUS__
#SBATCH --cpus-per-task=__CPUS__          # = CORES_PER_GPU x GPUS; the budget is billed on this
#SBATCH --time=__WALLTIME__               # HH:MM:SS; the notebook dies at the wall, save your work before it
#SBATCH --output=__SCRATCH_DIR__/logs/%x-%j.out
#SBATCH --error=__SCRATCH_DIR__/logs/%x-%j.err
set -euo pipefail
export OMP_NUM_THREADS="${SLURM_CPUS_PER_TASK}"
# Own line, output redirected: inside a pipe (`module load x | tail`) the load is lost in a subshell (lesson 22b).
module load __JUPYTER_MODULE__ >/dev/null 2>&1
# Jupyter writes runtime files, cookie secret, IPython history and caches under $HOME by default. Home GPFS was seen
# stalling minutes on exactly those writes (lesson 19b), so every one of them goes to a per-job scratch directory.
STATE="__SCRATCH_DIR__/jupyter/${SLURM_JOB_NAME}-${SLURM_JOB_ID}"
export JUPYTER_RUNTIME_DIR="${STATE}/runtime" JUPYTER_DATA_DIR="${STATE}/data" IPYTHONDIR="${STATE}/ipython"
export XDG_CACHE_HOME="${STATE}/cache" MPLCONFIGDIR="${STATE}/matplotlib"
export HF_HOME="${XDG_CACHE_HOME}/hf" HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1   # no internet on the node
mkdir -p "${JUPYTER_RUNTIME_DIR}" "${JUPYTER_DATA_DIR}" "${IPYTHONDIR}" "${XDG_CACHE_HOME}" "${MPLCONFIGDIR}"
echo "node=$(hostname) start=$(date -u +%FT%TZ) cpus=${SLURM_CPUS_PER_TASK} gpus=${CUDA_VISIBLE_DEVICES:-none}"
echo "python=$(command -v python) $(python --version 2>&1)"
nvidia-smi --query-gpu=name,memory.total --format=csv   # ask for the fields; never pipe into head (lesson 47b)
echo "TUNNEL: build it from the 'http://127.0.0.1:<port>/lab?token=' line Jupyter prints in the .err log and node $(hostname)."
echo "        The port requested is __PORT__; Jupyter moves to the next free one if it is taken."
# --ip=0.0.0.0: the tunnel reaches this node from the login node, not from localhost. Anyone inside the cluster can
# reach the port; the token is the only lock. Never pass --NotebookApp.token='' or a fixed token.
exec jupyter lab --no-browser --ip=0.0.0.0 --port=__PORT__ --notebook-dir="__NOTEBOOK_DIR__"
