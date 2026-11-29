# 真机首跑冒烟测试（2026-11-29）

> 对应计划 4-W2 里程碑：第一个 tokens/s

## 环境

- 手机：Redmi Note 9 4G（M2010J19SC，骁龙 662：4×A73@2.0GHz + 4×A53@1.8GHz）
- 引擎：llama.cpp master 快照（1.0.0-dev，gitee 镜像 2026-11-22 下载），交叉编译 arm64-v8a
- 模型：Qwen2.5-0.5B-Instruct Q4_K_M（469MB）
- 命令：`llama-completion -m q4_k_m.gguf -p "你好，请用一句话介绍你自己" -n 64 -c 512 -t 4 --no-warmup`

## 结果

| 指标 | 数值 |
|---|---|
| 生成速度（decode） | **17.74 tokens/s**（56.38 ms/token，13 tokens） |
| Prefill 速度 | 27.45 tokens/s（36.43 ms/token，14 tokens） |
| 模型加载 | 511.20 ms |
| 采样 | 11.95 ms |
| 总耗时 | 1257.79 ms / 27 tokens |
| CPU 特性 | NEON=1, ARM_FMA=1, LLAMAFILE=1, REPACK=1 |
| 线程 | 4（共 8 逻辑核：A73×4+A53×4） |

输出（全离线）："我叫李华，来自中国，现在在学习中。"

## 备注

- 首次连接踩坑：`powershell -File` 读取无 BOM UTF-8 脚本时按 GBK 误读中文导致解析错误 → 所有 `.ps1` 已补 UTF-8 BOM。
- adb server 在 Trae shell 每次调用间被回收（下次调用自动重启），不影响功能，仅每次多约 1s。
- 17.74 tok/s 与社区在骁龙 6xx 级 SoC 跑 0.5B Q4_K_M 的公开数据一致，符合预期。
