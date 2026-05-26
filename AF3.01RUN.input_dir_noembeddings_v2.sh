#!/bin/bash

# ============================================================================
# AlphaFold 3 批量推理脚本 (input_dir模式)
# 功能：使用 --input_dir 参数批量处理一个目录下的所有JSON文件
# 用法：bash AF3.01RUN.input_dir.sh <input_dir> [output_dir]
# ============================================================================

nvidia-smi --format=csv --query-gpu=name | grep -qi 'v100'
if [ $? -eq 0 ]; then
    echo "AF3 exploded ;can not run in V100 ;you can run h100/l40/a800 ----------------"
    exit 1
fi

echo `hostname` $CUDA_VISIBLE_DEVICES  

# 参数处理
INPUT_DIR="${1}"
if [ -z "$INPUT_DIR" ]; then
    echo "错误: 请指定输入目录"
    echo "用法: $0 <input_dir> [output_dir]"
    exit 1
fi

# 验证输入目录
if [ ! -d "$INPUT_DIR" ]; then
    echo "错误: 输入目录不存在: $INPUT_DIR"
    exit 1
fi

# 统计JSON文件数量（包括软链接）
json_count=$(find "$INPUT_DIR" -maxdepth 1 \( -type f -o -type l \) -name "*.json" 2>/dev/null | wc -l)
if [ $json_count -eq 0 ]; then
    echo "错误: 在 $INPUT_DIR 中未找到JSON文件"
    echo "提示: 请检查目录是否存在且包含JSON文件（包括软链接）"
    exit 1
fi

echo "输入目录: $INPUT_DIR"
echo "JSON文件数量: $json_count"

# ===== 检查并修复JSON文件中的name字段 =====
# 如果name字段为空或无效，从文件名自动生成
echo "检查JSON文件中的name字段..."

# 使用Python脚本批量修复JSON文件
python3 << PYTHON_SCRIPT
import json
import os
import re
import sys

input_dir = "$INPUT_DIR"
fixed_count = 0

def sanitize_name(name):
    """清理名称，只保留允许的字符"""
    if not name:
        return None
    # 转换为小写，替换空格为下划线
    name = name.lower().replace(' ', '_')
    # 只保留允许的字符：字母、数字、下划线、点、破折号
    allowed_chars = re.compile(r'[^a-z0-9_.-]')
    sanitized = allowed_chars.sub('', name)
    return sanitized if sanitized else None

def generate_name_from_filename(filename):
    """从文件名生成有效的name"""
    # 去除路径和.json扩展名
    base_name = os.path.splitext(os.path.basename(filename))[0]
    # 清理文件名
    safe_name = sanitize_name(base_name)
    if safe_name:
        return safe_name
    # 如果清理后为空，尝试提取数字
    numbers = re.sub(r'[^0-9]', '', base_name)
    if numbers:
        return f"input_{numbers}"
    return "input_file"

# 遍历输入目录中的所有JSON文件
for filename in os.listdir(input_dir):
    if not filename.endswith('.json'):
        continue
    
    filepath = os.path.join(input_dir, filename)
    # 跳过目录
    if not os.path.isfile(filepath) and not os.path.islink(filepath):
        continue
    
    try:
        # 读取JSON文件
        with open(filepath, 'r', encoding='utf-8') as f:
            data = json.load(f)
        
        # 检查name字段
        current_name = data.get('name', '')
        sanitized_current = sanitize_name(current_name)
        
        # 如果name无效，从文件名生成
        if not sanitized_current:
            new_name = generate_name_from_filename(filename)
            data['name'] = new_name
            # 写回文件
            with open(filepath, 'w', encoding='utf-8') as f:
                json.dump(data, f, ensure_ascii=False, indent=2)
            print(f"  ✓ 已修复: {filename} -> name=\"{new_name}\"")
            fixed_count += 1
    except json.JSONDecodeError as e:
        print(f"  ✗ JSON解析错误: {filename} - {e}", file=sys.stderr)
    except Exception as e:
        print(f"  ✗ 处理失败: {filename} - {e}", file=sys.stderr)

print(f"已修复 {fixed_count} 个JSON文件的name字段" if fixed_count > 0 else "所有JSON文件的name字段均有效")
PYTHON_SCRIPT

if [ $? -ne 0 ]; then
    echo "警告: JSON文件检查过程中出现错误，但将继续运行"
fi
# ===== JSON文件检查结束 =====

# 设置输出目录（如果未指定，使用输入目录的父目录）
if [ -z "$2" ]; then
    OUTPUT_DIR="$(dirname "$INPUT_DIR")/af3_output_$(basename "$INPUT_DIR")"
else
    OUTPUT_DIR="$2"
fi

echo "输出目录: $OUTPUT_DIR"

# ===== 断点续算：过滤已完成的结构 =====
RESUME_DIR="$(dirname "$INPUT_DIR")/_resume_$(basename "$INPUT_DIR")"

resume_result=$(python3 << PYTHON_SCRIPT
import json, os, re, sys

input_dir  = "$INPUT_DIR"
output_dir = "$OUTPUT_DIR"
resume_dir = "$RESUME_DIR"

def sanitize_name(name):
    if not name:
        return None
    name = name.lower().replace(' ', '_')
    sanitized = re.sub(r'[^a-z0-9_.-]', '', name)
    return sanitized if sanitized else None

def generate_name_from_filename(filename):
    base_name = os.path.splitext(os.path.basename(filename))[0]
    safe_name = sanitize_name(base_name)
    if safe_name:
        return safe_name
    numbers = re.sub(r'[^0-9]', '', base_name)
    return f"input_{numbers}" if numbers else "input_file"

done, todo = [], []

for filename in sorted(os.listdir(input_dir)):
    if not filename.endswith('.json'):
        continue
    filepath = os.path.join(input_dir, filename)
    if not os.path.isfile(filepath) and not os.path.islink(filepath):
        continue
    try:
        with open(filepath, 'r', encoding='utf-8') as f:
            data = json.load(f)
        name = sanitize_name(data.get('name', '')) or generate_name_from_filename(filename)
        out_subdir = os.path.join(output_dir, name)
        # 判断完成：输出子目录存在且含有 .cif 文件
        if os.path.isdir(out_subdir) and any(fn.endswith('.cif') for fn in os.listdir(out_subdir)):
            done.append(filename)
        else:
            todo.append((filename, filepath))
    except Exception:
        todo.append((filename, filepath))

print(f"DONE:{len(done)}", flush=True)
print(f"TODO:{len(todo)}", flush=True)

if not todo:
    sys.exit(0)

if len(done) == 0:
    # 无已完成项，无需建临时目录
    print("SKIP_RESUME", flush=True)
    sys.exit(0)

# 有部分已完成：建临时目录，软链接未完成的 JSON
os.makedirs(resume_dir, exist_ok=True)
# 清理旧内容（上次残留）
for f in os.listdir(resume_dir):
    fp = os.path.join(resume_dir, f)
    if os.path.islink(fp) or os.path.isfile(fp):
        os.remove(fp)

for filename, filepath in todo:
    abs_src = os.path.realpath(filepath)
    os.symlink(abs_src, os.path.join(resume_dir, filename))

print("USE_RESUME", flush=True)
PYTHON_SCRIPT
)

python_exit=$?
done_count=$(echo "$resume_result" | grep '^DONE:' | cut -d: -f2)
todo_count=$(echo "$resume_result" | grep '^TODO:' | cut -d: -f2)

echo "断点续算检查: 已完成 ${done_count:-0} 个，待预测 ${todo_count:-0} 个"

if [ $python_exit -ne 0 ] && [ "$todo_count" = "0" ]; then
    echo "所有结构均已完成预测，无需重新运行。"
    exit 0
fi

if echo "$resume_result" | grep -q "USE_RESUME"; then
    echo "已将 ${todo_count} 个未完成的JSON软链接到续算目录: $RESUME_DIR"
    INPUT_DIR="$RESUME_DIR"
    json_count="$todo_count"
elif echo "$resume_result" | grep -q "SKIP_RESUME"; then
    echo "无已完成结构，使用原始输入目录。"
fi
# ===== 断点续算结束 =====#

source /appsnew/source/cuda-12.6.2.sh
source /appsnew/source/Anaconda3-2024.06-1-local.sh
conda activate AF3.01

export XLA_FLAGS="--xla_gpu_enable_triton_gemm=false"
export XLA_PYTHON_CLIENT_PREALLOCATE=true

# ===== JAX 编译缓存配置 =====
# 每个 batch 使用独立的缓存目录（与输出目录绑定），避免并发任务互相覆盖
JAX_CACHE_DIR="${OUTPUT_DIR}/.jax_cache"
mkdir -p "$JAX_CACHE_DIR" 2>/dev/null || true
echo "JAX缓存目录: $JAX_CACHE_DIR"
# ===== 缓存配置结束 =====

### rsync /lustre1/share/alphafold3.01cp
# 获取脚本所在目录作为工作目录
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
pathr="$SCRIPT_DIR"

# 检查工作目录是否在lustre或gpfs上
echo $pathr | grep -q 'lustre\|gpfs'
if [ $? -eq 0 ]; then 
    cd "$pathr"
    if [ -f run_alphafold.py ] && [ -f pyproject.toml ] && [ -d hmmer ]; then 
        echo "alphafold3 already exists in $pathr"
    else 
        if [ -f alphafold3/run_alphafold.py ] && [ -f alphafold3/pyproject.toml ] && [ -d alphafold3/hmmer ]; then
            echo "alphafold3 dir already ok in $pathr"
        else
            echo "正在从共享目录复制alphafold3到 $pathr..."
            rsync -arvP /lustre1/share/alphafold3.01cp/* "$pathr/alphafold3/"
            echo "cp alphafold3 to $pathr"
        fi
    fi
else 
    echo "错误: 工作目录必须在lustre或gpfs上: $pathr"
    exit 1 
fi

af3_home="${pathr}/alphafold3"
if [ ! -d "$af3_home" ]; then
    echo "错误: alphafold3目录不存在: $af3_home"
    exit 1
fi

cd ${af3_home}/
MODEL_WEIGHTS_DIR=${af3_home}
export PATH="${af3_home}/hmmer/bin:$PATH"

# ===== 检测是否需要保存embeddings =====
# 检查输入目录中是否有任何JSON文件名包含"embeddings"
# SAVE_EMBEDDINGS_FLAG=""
# if find "$INPUT_DIR" -maxdepth 1 \( -type f -o -type l \) -name "*.json" 2>/dev/null | grep -qi "embeddings"; then
#     SAVE_EMBEDDINGS_FLAG="--save_embeddings=true"
#     echo "检测到文件名包含'embeddings'，将启用 --save_embeddings=true"
# else
#     echo "未检测到文件名包含'embeddings'，不保存embeddings"
# fi
# ===== embeddings检测结束 =====

# 检测GPU类型并设置相应参数
nvidia-smi --format=csv --query-gpu=name | grep -qi 'l40'
if [ $? -ne 0 ]; then 
    # 非L40显卡（使用Triton）
    export XLA_CLIENT_MEM_FRACTION=0.95
    echo "=========================================="
    echo "运行配置:"
    echo "  GPU类型: 非L40 (使用Triton)"
    echo "  输入目录: $INPUT_DIR"
    echo "  输出目录: $OUTPUT_DIR"
    echo "  JSON文件数: $json_count"
    echo "  JAX缓存: $JAX_CACHE_DIR"
    if [ -n "$SAVE_EMBEDDINGS_FLAG" ]; then
        echo "  保存embeddings: 是"
    else
        echo "  保存embeddings: 否"
    fi
    echo "=========================================="
    
    time python run_alphafold.py \
        --input_dir="$INPUT_DIR" \
        --output_dir="$OUTPUT_DIR" \
        --model_dir="$MODEL_WEIGHTS_DIR" \
        --run_data_pipeline=false \
        --jax_compilation_cache_dir="$JAX_CACHE_DIR" \
        # $SAVE_EMBEDDINGS_FLAG
    
    # 检查执行结果
    if [ $? -ne 0 ]; then
        echo ""
        echo "错误: run_alphafold.py 执行失败！"
        echo "请检查错误信息"
        exit 1
    fi
else
    # L40显卡（使用XLA）
    export XLA_CLIENT_MEM_FRACTION=3.2
    echo "=========================================="
    echo "运行配置:"
    echo "  GPU类型: L40 (使用XLA)"
    echo "  输入目录: $INPUT_DIR"
    echo "  输出目录: $OUTPUT_DIR"
    echo "  JSON文件数: $json_count"
    echo "  JAX缓存: $JAX_CACHE_DIR"
    if [ -n "$SAVE_EMBEDDINGS_FLAG" ]; then
        echo "  保存embeddings: 是"
    else
        echo "  保存embeddings: 否"
    fi
    echo "=========================================="
    
    time python run_alphafold.py \
        --input_dir="$INPUT_DIR" \
        --output_dir="$OUTPUT_DIR" \
        --model_dir="$MODEL_WEIGHTS_DIR" \
        --run_data_pipeline=false \
        --flash_attention_implementation=xla \
        --jax_compilation_cache_dir="$JAX_CACHE_DIR" \
        # $SAVE_EMBEDDINGS_FLAG
fi

cd ../

# ===== 清理续算临时目录 =====
if [ -d "$RESUME_DIR" ]; then
    rm -rf "$RESUME_DIR"
    echo "已清理续算临时目录: $RESUME_DIR"
fi
# ===== 清理结束 =====

echo ""
echo "=========================================="
echo "批量推理完成！"
echo "输出目录: $OUTPUT_DIR"
echo "=========================================="

