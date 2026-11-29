#!/system/bin/sh
# 顺序跑三档 30 题评测
cd /data/local/tmp/llama || exit 1
sh eval.sh qwen2.5-0.5b-instruct-q4_k_m.gguf eval-q4_k_m.log
sh eval.sh qwen2.5-0.5b-instruct-q8_0.gguf   eval-q8_0.log
sh eval.sh qwen2.5-0.5b-instruct-q4_0.gguf   eval-q4_0.log
touch eval-all.done
