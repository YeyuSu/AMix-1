# SepCysS V9 定向进化：完整实验流程与时间核查

> **用途**：从序列输入起梳理全部步骤（不含结果数值），时间均从本次运行 log 核对。  
> **输入序列**：`AfSepCysS-V9.fasta`（360 aa）  
> **设计文档**：`SepCysS_FITNESS_DEFINITION.md` / `SepCysS_ACTIVITY_MATRIX.md` / `SepCysS_LEARNING_OBJECTIVE.md`  
> **Log 根目录**：`experiments/sepcyss_v9/logs/`  
> **分支**：`sepcyss/af3-esm-fitness`（结构评估：AF3 + `esm_fitness`；集群说明见 [AGENTS.md](../../AGENTS.md)）

---

## 1.1 Round0 评估配置（AF3 分支）

| 指标 | 来源 | 默认权重 / 过滤 |
|------|------|-----------------|
| `pLDDT` | AF3 链 A `mean(atom_plddts)` | 权重 0.6；`pLDDT>=75` |
| `esm_fitness` | ESM2 delta PLL vs V9 WT | 权重 0.4；`esm_fitness>=0` |
| 结构 backend | `STRUCTURE_BACKEND=af3`（fallback：`esmfold`） | `run_tts.sh --structure-backend af3` |

**AF3 集群提交**（login 小批量 vs 计算节点）：见 **[AGENTS.md — Cluster AF3 Usage](../../AGENTS.md#cluster-af3-usage集群-alphafold3-使用说明)**。

---

## 1. 流程总览（序列输入之后）

```mermaid
flowchart TD
    subgraph prep [Step0 准备]
        S0[校验 FASTA + TTS 配置]
    end
    subgraph baseline [Step1 基线 F_struct]
        S1[ESM-Fold 预测 V9 结构]
        S1b[写入 baseline_plddt.txt]
    end
    subgraph round0 [Step2 Round0 TTS  max F_struct]
        S2a[AMix-1 生成 50 条/轮]
        S2b[ESM-Fold 批量 pLDDT]
        S2c[filter pLDDT>=75 + Top-K=10]
        S2d[重复 10 轮]
        S2e[绘图 + 终轮 3 条再评估]
    end
    subgraph export [Step3 导出候选]
        S3[export_candidates.py]
    end
    subgraph wetlab [Step4 湿实验 未执行]
        S4[活性矩阵 CSV]
    end
    subgraph select [Step5 Round2 选择 未执行]
        S5[select_vopt.py max-min]
    end
    S0 --> S1 --> S1b --> S2a --> S2b --> S2c --> S2d
    S2d --> S2e --> S3 --> S4 --> S5
```

| 阶段 | Fitness 目标 | 主要工具 | 脚本入口 | 本次状态 |
|------|-------------|----------|----------|----------|
| Step 0 | — | 文件校验 | `scripts/step00_prep.sh` | 已完成 |
| Step 1 | F_struct 基线 | ESM-Fold | `scripts/run_baseline_plddt.sh` | 已完成 |
| Step 2 | max F_struct (pLDDT) | AMix-1 EvoAMix-1 + ESM-Fold | `scripts/step02_round0_tts.sh` → `run_tts.sh` | 已完成 |
| Step 3 | — | 导出 Top-N FASTA/CSV | `scripts/step03_export_candidates.sh` | **失败**（JSON 格式） |
| Step 4 | F_inc 向量 | 湿实验 | `wetlab/activity_matrix_*.csv` | 未执行 |
| Step 5 | max-min F_platform | 聚合选择 | `round2_selection/select_vopt.py` | 未执行 |

---

## 2. 环境与共用依赖（每步可能触发）

| 项目 | 说明 | 相关文件 |
|------|------|----------|
| Conda | `/home/liutao/liutao_syy/lustre1/envs/AMix` | `env.sh` |
| AMix 权重 | `src/ckpt/AMix-1-1.7b.ckpt` | `run_tts.sh` |
| ESM-Fold 权重 | `src/checkpoints/`（自动下载） | `fold_eval_tts.py` |
| openfold | commit `4b410596…` + CPU stub | `env.sh`, `scripts/apply_openfold_compat.sh` |
| 分步日志 | 时间戳 + 耗时 | `run_step.sh` |

---

## 3. 各 Step 详细流程与时间（来自 log）

> 时间格式：`YYYY-MM-DD HH:MM:SS`。耗时由相邻 log 行相减，四舍五入到秒。

### Step 0 — 准备（校验输入与 TTS 配置）

| 子步骤 | 操作 | 脚本/文件 |
|--------|------|-----------|
| 0.1 | 确认 `AfSepCysS-V9.fasta` 存在，长度 360 | `init_data/AfSepCysS-V9.fasta` |
| 0.2 | 确认 `run_tts.sh` 中 `INIT_DATA`、`EXP_BASE_DIR`、`ROUNDS=10`、`NUM_SEQS=50`、`TOP_K=10`、`EVAL_FILTER=pLDDT>=75` | `run_tts.sh` |

**时间（log：`logs/step00_prep.log`）**

| 事件 | 时间 | 耗时 |
|------|------|------|
| STEP 开始 | 2026-05-25 19:56:05 | — |
| STEP 结束 | 2026-05-25 19:56:05 | **< 1 s** |

---

### Step 1 — V9 基线 F_struct（ESM-Fold）

| 子步骤 | 操作 | 脚本/文件 |
|--------|------|-----------|
| 1.1 | `source env.sh`（openfold stub + compat patch） | `env.sh` |
| 1.2 | 对 V9 单条序列跑 ESM-Fold | `src/evaluation/fold_eval_tts.py` |
| 1.3 | 从注释 FASTA 提取 pLDDT/pTM，写 `baseline_plddt.txt` | `scripts/run_baseline_plddt.sh` |

**说明**：Step 1 共尝试 9 次（openfold / stub / flash_attn 等环境问题），**以下时间为第 10 次成功运行**。

**时间（log：`logs/step01_baseline_plddt.log`，成功 run）**

| 子步骤 | 开始 | 结束 | 耗时 |
|--------|------|------|------|
| run_step 整步 | 2026-05-25 20:46:38 | 2026-05-25 20:47:18 | **40 s** |
| ESM-Fold 读 FASTA + 加载模型 | 20:46:41 | 20:47:06 | **25 s** |
| ESM-Fold 预测 1×360 aa | 20:47:06 | 20:47:18 | **12 s**（log 报 12.1 s） |

**ESM-Fold 替换关注点（Step 1）**：`scripts/run_baseline_plddt.sh` 直接调用 `fold_eval_tts.py`；换 AF3 时需同步改此脚本或抽象为统一 `structure_eval` 接口。

---

### Step 2 — Round0 TTS（max F_struct / pLDDT）

**TTS 配置（`round0_runs/50_50_10_pLDDT/config.json`）**

| 参数 | 值 |
|------|-----|
| rounds | 10 |
| num_seqs / round | 50 |
| top_k | 10 |
| eval_task_weights | `pLDDT:1.0` |
| eval_filter | `pLDDT>=75` |
| infer_step | 50 |
| init_t | 80 |
| esm_fold_gpus | 1 |
| ckpt | AMix-1-1.7b |

**每轮内部子流程（Round 0 … 9，共 10 轮）**

| 序号 | 子步骤 | 程序 | 输出 |
|------|--------|------|------|
| 2.1 | 从上一轮 Top-K 序列出发，AMix-1 生成 50 条新序列 | `tts_EvoAMix-1.py` → `rollout.py` | `round_N/tmp_round_N_all_samples.fasta` |
| 2.2 | 批量 ESM-Fold，计算 pLDDT（+ pTM） | `metrics.py` → `fold_eval_tts.py` | FASTA 注释 + PDB（gitignore） |
| 2.3 | 加权打分、按 `pLDDT>=75` 过滤、Top-K=10 筛选 | `tts_EvoAMix-1.py` filter | `round_{N+1}/filtered_sequences_round_{N+1}.json` |
| 2.4 | 更新 `data.json` | 同上 | `data.json` |

**TTS 结束后附加步骤**

| 序号 | 子步骤 | 时间（log：`tts.log`） | 耗时 |
|------|--------|------------------------|------|
| 2.5 | 绘制各轮 eval 曲线 | 03:07:26 → 03:07:28 | **~2 s** |
| 2.6 | 对终轮 filter 后 **3 条**序列再跑 ESM-Fold 更新 pLDDT | 03:07:28 → 03:08:21 | **~53 s** |

**Step 2 总时间（log：`round0_runs/50_50_10_pLDDT/tts.log`）**

| 事件 | 时间 | 耗时 |
|------|------|------|
| TTS 启动（解析配置） | 2026-05-26 00:35:32 | — |
| 10 轮迭代 + 终处理结束 | 2026-05-26 03:08:21 | **2 h 32 min 49 s** |

**各轮 AMix 生成 vs ESM-Fold 评估（从 `tts.log` 逐行核对）**

| Round | 生成开始 | 评估开始 | ESM-Fold 完成 | 生成耗时 | ESM-Fold 耗时 | 本轮合计 |
|-------|----------|----------|---------------|----------|---------------|----------|
| 0 | 00:35:32 | 00:39:02 | 00:48:54 | 3 min 30 s | 9 min 52 s | **13 min 22 s** |
| 1 | 00:48:54 | 00:54:08 | 01:04:21 | 5 min 14 s | 10 min 13 s | **15 min 27 s** |
| 2 | 01:04:21 | 01:09:24 | 01:19:39 | 5 min 3 s | 10 min 15 s | **15 min 18 s** |
| 3 | 01:19:39 | 01:24:29 | 01:35:07 | 4 min 50 s | 10 min 38 s | **15 min 28 s** |
| 4 | 01:35:07 | 01:40:04 | 01:50:31 | 4 min 57 s | 10 min 28 s | **15 min 25 s** |
| 5 | 01:50:31 | 01:55:25 | 02:05:38 | 4 min 54 s | 10 min 13 s | **15 min 7 s** |
| 6 | 02:05:38 | 02:10:43 | 02:20:35 | 5 min 5 s | 9 min 52 s | **14 min 57 s** |
| 7 | 02:20:35 | 02:25:60 | 02:35:59 | 5 min 24 s | 9 min 59 s | **15 min 23 s** |
| 8 | 02:35:59 | 02:41:03 | 02:52:01 | 5 min 4 s | 10 min 58 s | **16 min 2 s** |
| 9 | 02:52:01 | 02:56:47 | 03:07:26 | 4 min 46 s | 10 min 39 s | **15 min 25 s** |
| **合计** | | | | **~48 min** | **~102 min** | **~2 h 33 min** |

**典型占比（单轮）**

- AMix-1 生成 50×360 aa：约 **5 min**（~6 s/seq，逐轮略增）
- ESM-Fold 50×360 aa（1 GPU，`max-tokens-per-batch=2000`）：约 **10 min**（~12 s/seq）
- **ESM-Fold 占 Step 2 墙钟时间约 67%**

**Step 2 失败重试（环境/脚本，非算法）**

| 尝试 | 时间 | 原因（log 摘要） |
|------|------|------------------|
| 1 | 2026-05-25 20:50 | `run_tts.sh` 无执行权限 |
| 2 | 2026-05-25 20:51 | `setup_logger` 返回 None |
| 3 | 2026-05-25 20:51 | ESM-Fold 子进程 flash_attn / openfold |
| 4 | 2026-05-26 00:34 | `run_tts.sh` 中 `EXP_DIR` 未绑定（`set -u`） |
| **5（成功）** | **2026-05-26 00:35 → 03:08** | 修复后完整跑完 |

**ESM-Fold 替换关注点（Step 2）**

| 层级 | 文件 | 作用 |
|------|------|------|
| TTS 评估入口 | `src/evaluation/metrics.py` → `evaluate_esmfold()` | 子进程调用 fold 脚本 |
| Fold 实现 | `src/evaluation/fold_eval_tts.py` | 读 FASTA、写 pLDDT 注释 |
| TTS 主循环 | `src/tts_EvoAMix-1.py` | `run_batch_evaluation` / `evaluate_final_round_samples` |
| 任务权重 | `run_tts.sh` → `--eval-task-weights` | 可扩展 `pLDDT` 以外指标 |
| 终轮复评估 | `tts_EvoAMix-1.py` L847–850 | 对 filter 后序列再 fold |

**若改为 AlphaFold3 + ESM2 的建议插入点**

1. 新建 `fold_eval_af3.py`（或 wrapper），输出与 `fold_eval_tts.py` **相同 FASTA 注释格式**（`pLDDT` / `pTM` 字段名可映射 AF3 ipTM/pTM）。
2. 在 `metrics.py` 用环境变量或配置切换 backend（`STRUCTURE_BACKEND=esmfold|af3`）。
3. Step 1 基线脚本与 TTS 共用同一 backend，避免 V9 基线与候选序列标尺不一致。
4. ESM2 若仅作 MSA/embedding，放在 AF3 前端；**不要**与 AMix 生成步骤混在同一脚本里。
5. 预计 Step 2 墙钟时间：若 AF3 慢于 ESM-Fold，瓶颈会从当前 ~10 min/轮（50 seq）进一步放大；可评估「每轮少 fold、只对 Top-K fold」以省时间。

---

### Step 3 — 导出 Top-N 候选（计划步骤，本次未成功）

| 子步骤 | 操作 | 脚本 |
|--------|------|------|
| 3.1 | 读取 `round_10/filtered_sequences_round_10.json` | `export_candidates.py` |
| 3.2 | 导出 Top-20 FASTA + summary CSV | `--out-fasta` / `--out-csv` |

**时间（log：`logs/step03_export_candidates.log`）**

| 事件 | 时间 | 耗时 |
|------|------|------|
| STEP 开始 | 2026-05-26 03:12:00 | — |
| 失败（`KeyError: 'sample_meta'`） | 2026-05-26 03:12:00 | **< 1 s** |

**说明**：TTS 实际 JSON  schema 为 `{sample_id, sequences[]}`，与脚本假设的 `{sample_meta, rounds}` 不一致；**修复脚本即可，无需重跑 TTS**。

---

### Step 4 — 湿实验 F_inc（计划步骤，未执行）

| 子步骤 | 操作 | 文件 |
|--------|------|------|
| 4.1 | 合成/克隆 Step 3 候选（10–20 条） | 实验室 |
| 4.2 | 按硫醇 panel 测通读/荧光，填原始矩阵 | `wetlab/activity_matrix_raw.csv` |
| 4.3 | 计算相对 V9 的 fold-change | `wetlab/activity_matrix_fold_vs_V9.csv` |

**设计参考**：13 种硫醇列（PhC, PhSe, GluC, … BiotinC），见 `SepCysS_ACTIVITY_MATRIX.md`。

**时间**：本次无 log。

---

### Step 5 — Round2 max-min 选 V_opt（计划步骤，未执行）

| 子步骤 | 操作 | 脚本 |
|--------|------|------|
| 5.1 | 读 fold-change 矩阵 | `activity_matrix_fold_vs_V9.csv` |
| 5.2 | 算 \(F_{\mathrm{platform}}(i) = \min_j f_{ij}\)，筛选 ≥ 1.2 | `round2_selection/select_vopt.py` |
| 5.3 | 并列时用加权 tie-break | 同上 |

**时间**：本次无 log。

---

## 4. 端到端时间线（序列输入 → 当前进度）

| 顺序 | Step | 开始 | 结束 | 墙钟耗时 | Log 来源 |
|------|------|------|------|----------|----------|
| 1 | Step 0 准备 | 05-25 19:56:05 | 05-25 19:56:05 | < 1 s | `step00_prep.log` |
| 2 | Step 1 基线 ESM-Fold | 05-25 20:46:38 | 05-25 20:47:18 | 40 s | `step01_baseline_plddt.log` |
| 3 | Step 2 TTS（10 轮） | 05-26 00:35:32 | 05-26 03:08:21 | **2 h 33 min** | `tts.log` |
| 4 | Step 3 导出 | 05-26 03:12:00 | 05-26 03:12:00 | < 1 s（失败） | `step03_export_candidates.log` |
| — | Step 4 湿实验 | — | — | — | — |
| — | Step 5 选 V_opt | — | — | — | — |

**从 Step 1 成功到 Step 2 结束的有效计算时间**：约 **2 h 34 min**（不含 Step 1 前环境调试、Step 2 前四次失败）。

**Watcher 等待（非计算）**：2026-05-26 00:56:59 → 03:12:00，**2 h 15 min**（`pipeline_watcher.log`）。

---

## 5. 关键路径与可修改模块对照

```
AfSepCysS-V9.fasta
    │
    ├─[Step1 结构基线]── fold_eval_tts.py  ◄── 可换 AF3+ESM2
    │
    └─[Step2 TTS 循环 ×10]
           ├─ AMix-1 生成（不变）
           ├─ fold_eval_tts.py 批量评估  ◄── 可换 AF3+ESM2（主要耗时）
           ├─ pLDDT>=75 filter + Top-K
           └─ 终轮 3 条再 fold  ◄── 可换 AF3+ESM2
    │
    ├─[Step3] export_candidates.py  ◄── 仅需修 JSON 解析
    ├─[Step4] wetlab CSV
    └─[Step5] select_vopt.py
```

---

## 6. 相关 Log / 脚本索引

| 类型 | 路径 |
|------|------|
| 总 pipeline log | `logs/sepcyss_v9_pipeline.log` |
| 分步 log | `logs/step00_prep.log`, `step01_baseline_plddt.log`, `step02_round0_tts.log`, `step03_export_candidates.log` |
| TTS 详细 log | `round0_runs/50_50_10_pLDDT/tts.log` |
| TTS 摘要 | `logs/round0_tts_summary.txt` |
| Watcher | `logs/pipeline_watcher.log` |
| 分步执行器 | `run_step.sh` |
| 环境 | `env.sh` |

---

## 7. Git 记录（便于回溯代码版本）

| Commit | 内容 | 时间（推断） |
|--------|------|--------------|
| `a6fc609` | Step 0：init FASTA + TTS 配置 | 05-25 |
| `f382033` | Step 1：baseline pLDDT | 05-25 |
| `656cb6d` | scaffold：export / select / wetlab 模板 | 05-25 |
| `f80b772` | fix：setup_logger | 05-25 |
| `6fa8651` | fix：openfold compat + 时间戳 log | 05-26 03:12 前 |
| `e617783` | Step 2 完成摘要 | 05-26 03:12 |

---

*文档生成依据：2026-05-26 仓库内 log 快照；若重跑 Step 2 且更换结构预测 backend，请更新第 3 节各轮耗时表。*
