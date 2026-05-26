# AMix-1 Agent Instructions

面向 AI 编码助手的项目指南。人类用户文档见 [README.md](README.md)。

## Project Overview

AMix-1 是基于 Bayesian Flow Networks 的蛋白质基础模型（1.7B），支持：

- **单次推理**：`inference.sh` → `src/inference.py`
- **Test-Time Scaling (EvoAMix-1)**：`run_tts.sh` → `src/tts_EvoAMix-1.py`（生成 → 评估 → 筛选 → 迭代）

本仓库无训练代码，核心为推理与 TTS 进化流水线。

## Repository Layout

| 路径 | 职责 |
|------|------|
| `src/model.py` | `ProfileBFN` / `EsmForBFN` 模型与 BFN 采样 |
| `src/inference.py` | 单次序列生成 CLI |
| `src/rollout.py` | TTS 批量生成（读 JSON round 数据） |
| `src/tts_EvoAMix-1.py` | 进化主循环、日志、筛选与可视化 |
| `src/random_mutation.py` | 随机突变步骤 |
| `src/evaluation/metrics.py` | 可插拔评估指标与 `verifier()` 调度 |
| `src/evaluation/fold_eval_tts.py` | ESM-Fold 结构预测评估 |
| `src/evaluation/fold_eval_af3.py` | AlphaFold3 结构预测评估（集群 bash / bjmurun） |
| `src/evaluation/af3_msa_patch.py` | AF3 MSA 母版 query patch |
| `src/evaluation/esm_fitness_eval.py` | ESM2 delta PLL fitness |
| `src/utils.py` | FASTA/JSON 工具（`parse_fasta`、`write_fasta`、`create_initial_json`） |
| `src/.hydra/config.yaml` | Hydra 模型配置（需从 HuggingFace 下载） |
| `src/ckpt/` | 模型权重目录（不在 git 中） |
| `inference.sh` | 推理入口（内部 `cd ./src`） |
| `run_tts.sh` | TTS 入口（内部 `cd ./src`） |

## Environment Setup

- Python **3.10**，推荐 conda 环境 `amix`
- 安装依赖：

```bash
conda create -n amix python=3.10 -y && conda activate amix
pip install -r requirements.txt
```

- 关键依赖：PyTorch 2.5 + CUDA 12.4、`flash_attn`、`fair-esm`、`pyrosetta`、`hydra-core`、`lightning`

### HuggingFace 镜像（全局约定，AI 助手必须遵守）

集群节点通常**无法直连** `huggingface.co`。本仓库**所有**需从 HuggingFace 拉取模型的操作，统一使用镜像站 **`https://hf-mirror.com`**：

```bash
export HF_ENDPOINT=https://hf-mirror.com
export HUGGINGFACE_HUB_ENDPOINT=https://hf-mirror.com
export HF_HOME=/appsnew/home/liutao/liutao_syy/lustre1/.cache/huggingface
export HF_HUB_CACHE="${HF_HOME}/hub"
export TRANSFORMERS_CACHE="${HF_HOME}"
```

适用场景：`huggingface-cli download`、`transformers` / `EsmTokenizer.from_pretrained`、`AutoTokenizer.from_pretrained` 等。  
`experiments/sepcyss_v9/env.sh` 与 `run_tts.sh` 已默认注入上述变量；**新增脚本或子进程也须继承或显式 export**。

公开模型一般**无需** `huggingface-cli login`；勿改用 Meta CDN（`dl.fbaipublicfiles.com`）下载 ESM 权重。

### ESM2 3B fitness（AMix 环境内）

`esm_fitness` 使用 **fair-esm** 本地 checkpoint（非 HuggingFace transformers 格式）：

| 变量 | 默认 |
|------|------|
| `ESM_FITNESS_MODEL` | `esm2_t36_3B_UR50D` |
| `ESM_FITNESS_CHECKPOINT` | `${PROJECT_ROOT}/src/checkpoints/esm2_t36_3B_UR50D.pt` |

与 ESM-Fold 共用 `src/checkpoints/`（`esm2_t36_3B_UR50D.pt` + contact-regression）。HF Hub 上的 `facebook/esm2_t36_3B_UR50D` 缓存位于 `$HF_HOME`（供 tokenizer 等 transformers 组件使用）。

- 下载 AMix 权重（在 `src/` 下执行，**先 export 镜像变量**）：

```bash
export HF_ENDPOINT=https://hf-mirror.com
export HUGGINGFACE_HUB_ENDPOINT=https://hf-mirror.com
cd src
huggingface-cli download GenSI/AMix-1-1.7B --local-dir ./AMix-1-1.7B --local-dir-use-symlinks False
mv AMix-1-1.7B/.hydra AMix-1-1.7B/ckpt ./
cd ..
```

期望目录结构见 [README.md](README.md#download)。

## Build, Test & Validation Commands

**路径约定**：`inference.sh` 与 `run_tts.sh` 均在开头 `cd ./src`，因此脚本内 checkpoint 路径相对于 `src/`（如 `./ckpt/AMix-1-1.7b.ckpt`）。`INIT_DATA`、`EXP_BASE_DIR` 建议使用绝对路径。

### 推理 smoke test

```bash
bash inference.sh \
  --input_seq "AAASASA" \
  --output_dir "./output" \
  --num_seq 10 \
  --time 0.8 \
  --ckpt_path "./ckpt/AMix-1-1.7b.ckpt" \
  --seed 42
```

### TTS smoke test

先在 `run_tts.sh` 中配置 `CKPT_FILE`、`INIT_DATA`、`EXP_BASE_DIR`，再运行：

```bash
./run_tts.sh --rounds 1 --num-seqs 5 --top-k 3 --eval-task-weights "pLDDT:1.0"
```

### 直接调用 Python（调试）

```bash
cd src && python inference.py --input_seq "AAASASA" --output_dir "./output" --num_seq 10 --time 0.8 --ckpt_path "./ckpt/AMix-1-1.7b.ckpt" --seed 42

cd src && python tts_EvoAMix-1.py \
  --exp-dir "/path/to/experiments/run1" \
  --filter-window 1 \
  --init-data "/path/to/your/data/CASP14_orphan" \
  --rounds 1 --top-k 3 \
  --eval-task-weights "pLDDT:1.0" \
  --ckpt-file "./ckpt/AMix-1-1.7b.ckpt" \
  --infer-step 10 --beta1 1.6 --beta-time-order 1.0 \
  --init-t 99 --mbcltbf 1 --num-seqs 5 \
  --batch-size 600 --infer-type profile --esm-fold-gpus 1
```

### 评估指标改动验证

```bash
cd src && python -c "
from evaluation.metrics import verifier
import argparse
args = argparse.Namespace(init_data='/path/to/your/data')
verifier('/path/to/test.fasta', ['pLDDT'], esm_fold_gpus=1, args=args)
"
```

仓库无单元测试；改动后以上 smoke test 为准。AF3 / MSA patch 离线单测：`python -m unittest tests/test_af3_eval.py`。

## Cluster AF3 Usage（集群 AlphaFold3 使用说明）

**login 节点仅做小批量**；TTS Round0 生产（≥50 条/轮）应投计算节点。

| 场景 | 序列/job 数 | 推荐方式 |
|------|-------------|----------|
| Smoke test | 1–几条 | 直接 `bash` |
| 小批量 | **< 50** | 直接 `bash` |
| TTS 生产 | **≥ 50** | `bjmurun-*` + 整目录脚本 |

### 环境变量

在 `experiments/sepcyss_v9/env.sh` 或 `config/af3.env.example` 中配置：

```bash
export AF3_WORK_DIR=/path/to/dir/containing/AF3.01RUN.sh
export AF3_JOB_DIR=/absolute/path/to/af3_jobs      # slurm 整目录脚本要求绝对路径
export AF3_MSA_DATA_TEMPLATE=${PROJECT_ROOT}/AF3_example/afsepcyss_v9dimer_phsh/afsepcyss_v9dimer_phsh_data.json
export AF3_LAUNCH_MODE=auto    # auto | local | slurm
export AF3_BATCH_THRESHOLD=50
export AF3_SLURM_QUEUE=l48     # l40 | l48
export STRUCTURE_BACKEND=af3
```

`fold_eval_af3.py` 在 `auto` 模式下：`n_jobs < 50` 用 local bash，`n_jobs >= 50` 用 slurm + `AF3.01RUN.input_dir_noembeddings_v2.sh`。

### 方式 A：直接 bash（smoke / <50）

```bash
cd ${AF3_WORK_DIR}
bash AF3.01RUN.sh ${AF3_JOB_DIR}/*_data.json
```

TTS smoke：`./run_tts.sh --rounds 1 --num-seqs 3 --structure-backend af3`

### 方式 B：bjmurun + 逐文件

```bash
cd ${AF3_WORK_DIR}
bjmurun-l40 1 1 AF3.01RUN.sh ${AF3_JOB_DIR}/*_data.json
bjmurun-l48 1 1 AF3.01RUN.sh ${AF3_JOB_DIR}/*_data.json
```

### 方式 C：整目录批量（TTS 生产，≥50，推荐）

```bash
bjmurun-l40 1 1 AF3.01RUN.input_dir_noembeddings_v2.sh /absolute/path/to/${AF3_JOB_DIR}
bjmurun-l48 1 1 AF3.01RUN.input_dir_noembeddings_v2.sh /absolute/path/to/${AF3_JOB_DIR}
```

**`/path/to/input_dir` 必须为绝对路径**（目录内为 TTS 生成的 `*_data.json`）。

### TTS 集成

- 结构 backend：`run_tts.sh --structure-backend af3`（默认）
- 默认权重：`pLDDT:0.6,esm_fitness:0.4`；filter：`pLDDT>=75,esm_fitness>=0`
- 仅生成 AF3 job、不提交：`--af3-dry-run`
- Fallback ESMFold：`--structure-backend esmfold`

## Architecture & Data Flow

```
inference.sh → inference.py → model.py (ProfileBFN 采样)

run_tts.sh → tts_EvoAMix-1.py
  ├── create_initial_json (utils) ← INIT_DATA/*.a3m|*.fasta
  ├── random_mutation.mutation
  ├── rollout.run_generation → model.py
  ├── evaluation.metrics.verifier → 各 evaluate_* 函数
  └── filter / plot → exp_dir/round_*/、plots/
```

TTS JSON 结构：`sample_meta` + `rounds`（每轮含 `seq` 与评估 `annotations`）。评估结果写回 FASTA header 的 `key=value` 注释。

`pLDDT`/`pTM` 由结构 backend（`evaluate_structure` → ESMFold 或 AF3）提供；`esm_fitness` 由 `evaluate_esm_fitness` 提供。`verifier()` 会合并结构评估调用以避免重复计算。

## Code Conventions

- 新文件保留 Apache-2.0 版权声明（与现有文件一致）
- 注释以英文为主；`utils.py`、`random_mutation.py` 含部分中文注释，新增代码跟随周边风格
- Tokenizer 标准：`EsmTokenizer.from_pretrained('facebook/esm2_t30_150M_UR50D')`
- FASTA 读写统一用 `utils.parse_fasta` / `utils.write_fasta`；分数存入 `seq['annotations']`
- 新增评估指标：在 `src/evaluation/metrics.py` 实现 `evaluate_*`，注册到 `METRICS`，遵循 README 中的 verifier 模板
- 复杂 verifier 依赖可用 `subprocess` + 独立 conda 环境，避免污染主环境
- TTS 参数优先通过 `run_tts.sh` 或 CLI 传入，避免硬编码

## Common Development Tasks

**添加评估指标**

1. 在 `src/evaluation/metrics.py` 添加 `evaluate_your_metric(eval_file, args=None)`
2. 将分数写入 `seq_record['annotations']` 并 `write_fasta` 回写
3. 注册到 `METRICS` 字典
4. 在 `run_tts.sh` 的 `--eval-task-weights` 中使用新指标名

**修改 TTS 筛选逻辑**

- 主逻辑在 `tts_EvoAMix-1.py` 的 `filter_top_k_samples_json`
- 权重格式：`"pLDDT:1.0,rosetta_energy:-1.0"`（正权重越高越好，负权重越低越好）
- 过滤器格式：`"pLDDT>80,progen_nll<10"`

**修改生成采样**

- 单次推理：`src/inference.py` 的 `generation()`
- TTS 批量：`src/rollout.py` 的 `run_generation()`

## Boundaries & Safety

**应做**

- 保持 diff 小且聚焦；复用 `utils`、`verifier`、`run_generation`
- 新增公开指标时同步更新 README 指标列表
- 评估函数需 `args.init_data` 时明确报错，不依赖私有默认路径
- **任何 HuggingFace 下载/加载**：使用 `HF_ENDPOINT=https://hf-mirror.com`（见 Environment Setup）

**不应做**

- 不要提交 checkpoint、实验输出、HuggingFace token 或私有集群路径
- 不要未经请求创建额外文档（changelog、summary 等）
- 不要重构 `inference.py` 与 `rollout.py` 间重复的 sampler 代码
- 不要假设 GPU / ESM-Fold / PyRosetta 在 CI 中可用

## References

- [README.md](README.md) — 安装、参数说明、自定义 verifier 模板
- [HuggingFace 模型](https://huggingface.co/GenSI/AMix-1-1.7B)
- [论文 arXiv:2507.08920](https://arxiv.org/abs/2507.08920)
- 更细粒度 Cursor 规则可放在 `.cursor/rules/*.mdc`（如仅作用于 `src/evaluation/**`）
