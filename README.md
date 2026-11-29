# edge-llm-deploy

端侧 LLM 部署实验：把 **llama.cpp** 交叉编译到 Android arm64，在真机上测量本地推理性能。

## 目标

- 交叉编译 llama.cpp → Android `arm64-v8a`
- 在真机跑通本地 LLM 推理（**全程离线**，飞行模式）
- 系统测量不同**量化档位**、不同**上下文长度**下的 tokens/s、首 token 延迟与内存峰值

## 实验环境

| 项 | 值 |
|---|---|
| 主机 | Windows 11 · i5-8250U (4C8T) · 7.9GB RAM |
| NDK | r27c（clang 18.0.3） |
| 构建 | CMake 3.31.6 + Ninja 1.12.1 |
| 目标 ABI | `arm64-v8a`，`android-28` |
| 测试机 | Redmi Note 9 4G（Snapdragon 662，4×A73 + 4×A53，ARMv8.0 无 dotprod） |

## 目录结构

```
edge-llm-deploy/
├── env.ps1                 # 环境变量（. .\env.ps1 加载）
├── scripts/
│   ├── fetch-llama.ps1     # 拉取 llama.cpp 源码
│   ├── build-android.ps1   # 交叉编译 arm64-v8a
│   ├── download-models.ps1 # 下载 GGUF 模型
│   ├── bench.ps1           # llama-bench 批量基准（pp/tg + TTFT 推算）
│   ├── mem.ps1             # 内存峰值/CPU 测量（/proc + dumpsys）
│   ├── push.ps1            # 推送二进制+模型到手机
│   ├── run.ps1             # 真机冒烟测试（拿 tokens/s）
│   ├── align.py            # 逐张量精度对齐（cosine / rel RMSE）
│   ├── plot_align.py       # 逐层相似度曲线
│   └── mixed-precision.ps1 # 指定层回 Q8_0 的重量化 + PPL 验证
├── models/                 # GGUF 权重（git 忽略）
├── data/                   # 实验结果
├── docs/                   # 笔记
└── llama.cpp/              # 第三方源码（git 忽略）
```

## 快速开始

```powershell
. .\env.ps1                        # 1. 加载环境
.\scripts\fetch-llama.ps1          # 2. 拉源码（约 40MB zip）
.\scripts\build-android.ps1        # 3. 交叉编译（约 20 分钟）
.\scripts\download-models.ps1      # 4. 下模型（约 2.3GB）
.\scripts\push.ps1 -Model q4_k_m   # 5. 推到手机
.\scripts\run.ps1                  # 6. 跑出第一个 tokens/s
```

## 关于本仓库的体积

本仓库**不含**第三方源码与模型权重（合计 2.3GB+），只保留自己写的脚本、笔记与实验结果。
换机器 / 换手机时，执行上面第 2、4 步即可完整复原。

被忽略的内容：

| 路径 | 体积 | 复原方式 |
|---|---|---|
| `llama.cpp/` | 668MB | `scripts/fetch-llama.ps1` |
| `models/*.gguf` | 1.7GB | `scripts/download-models.ps1` |
| `build-android/` | — | `scripts/build-android.ps1` |

## 进度

- [x] 轻量命令行工具链（不装 Android Studio）
- [x] NDK r27c + CMake + Ninja 就位
- [x] llama.cpp 交叉编译成功（aarch64 已校验）
- [x] 0.5B 三个量化档位模型下载完成
- [x] 真机首跑完成（2026-11-29）：Qwen2.5-0.5B Q4_K_M @ Redmi Note 9 4G → **17.74 tokens/s**（详见 `data/smoke-test.md`）
- [x] 4-D3/4-D4 完成（2026-11-29）：pp≈33 t/s，tg≈17 t/s，TTFT 推算，峰值 RSS 522.5MB，CPU 397%（详见 `data/bench-mem-q4_k_m.md`）
- [x] 4-W3 完成（2026-11-29）：0.5B vs 1.5B 对比（tg 17.3/6.8/4.9 t/s，峰值 RSS 522/1131/1870MB，decode=内存带宽瓶颈结论，详见 `data/compare-0.5b-vs-1.5b.md`）
- [x] 4-D5/4-D6 完成（2026-11-29）：真机量化三档（Q4_0 408.9MB / Q4_K_M 468.6MB / Q8_0 644.4MB，量化 8–11s），tg 19.3 / 17.3 / 15.0 t/s，峰值 RSS 462 / 523 / 698MB（详见 `data/quant-matrix-0.5b.md`）
- [x] 4-W5 完成（2026-11-29）：wikitext-2 PPL = FP16 **17.09** / Q8_0 17.19 / Q4_K_M 17.98 / Q4_0 19.07；速度首选 Q4_0，质量优先 Q4_K_M
- [x] 4-W6 完成（2026-11-29）：30 题贪心评测，得分 Q8_0 **44** / Q4_K_M 40 / Q4_0 36（满分 60），与 PPL 排序一致（详见 `data/eval/quality-30q.md`）
- [x] 第 3 周完成：五维量化表（体积 / prefill / decode / 内存 / 质量）已出，见 `data/quant-matrix-0.5b.md`
- [x] 4-D7/4-D8 完成（2026-11-29）：`scripts/align.py` 逐张量对齐 FP16 基线，三档 cosine / RMSE 落盘 `data/align/*.csv`（权重级实现，与方法说明见 `data/align-report.md`）
- [x] 4-W7 完成（2026-11-29）：逐层相似度曲线 `data/align/per-layer.png`，误差最大层三档一致指向 **L11**
- [x] 4-W8 完成（2026-11-29）：L11 回 Q8_0 → PPL 19.07→19.00；L11+L15+L16 → **18.74**（收回 16.5% 退化，30-chunk 复核 15.4%，体积 +5.2%；详见 `data/align-report.md`）
- [ ] 上下文长度扫描
- [ ] 换 8GB 旗舰机重测
