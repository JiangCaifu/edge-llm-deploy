#!/system/bin/sh
# 4-W6 质量评测：逐题用 Qwen chat 模板 + 贪心解码跑 llama-completion
# 用法: sh eval.sh <model.gguf> <out.log> [questions.txt]
M="$1"
OUT="$2"
QF="${3:-/data/local/tmp/llama/questions.txt}"
cd /data/local/tmp/llama || exit 1
: > "$OUT"
while IFS= read -r q; do
    echo "==== Q: $q ====" >> "$OUT"
    P="<|im_start|>system
You are a helpful assistant.<|im_end|>
<|im_start|>user
$q<|im_end|>
<|im_start|>assistant
"
    LD_LIBRARY_PATH=/data/local/tmp/llama ./llama-completion -m "$M" -p "$P" -n 96 -t 4 -c 1024 \
        --temp 0 --no-display-prompt -no-cnv -r '<|im_end|>' 2>/dev/null >> "$OUT"
    echo "" >> "$OUT"
done < "$QF"
echo "DONE" >> "$OUT"
