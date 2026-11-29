# 基准测试与内存测量（2026-11-29，4-D3 / 4-D4）

> 机型：Redmi Note 9 4G（骁龙 662，4×A73@2.0G + 4×A53@1.8G，4GB RAM）
> 模型：Qwen2.5-0.5B-Instruct Q4_K_M（469MB）
> 原始数据：`bench-q4_k_m.csv` / `mem-q4_k_m.csv`

## 性能（llama-bench，t=4，r=2）

| 测试 | tokens/s |
|---|---|
| pp32（prefill 32） | 32.80 |
| pp128 | 32.95 |
| pp512 | 32.40 |
| tg64（生成 64） | 17.33 |
| tg256（生成 256） | 16.84 |

**结论**：prefill 吞吐 ~32-33 t/s 基本不随长度变化（0.5B 权重驻内存，非带宽瓶颈）；decode 17 t/s 左右，长度从 64→256 略降（KV cache 增长 + cache 效应）。

## TTFT 推算（prefill 时间 + 首生成 token）

| prompt 长度 | TTFT |
|---|---|
| 32 | ~1.0 s |
| 128 | ~3.9 s |
| 512 | ~15.9 s |

**结论**：长 prompt 场景下首字延迟由 prefill 主导，0.5B 在此 SoC 上跑 512 token 的 prompt 要 16s —— 端侧交互必须控制输入长度。

## 内存与 CPU（llama-bench pp128/tg256×3 轮负载）

| 指标 | 值 |
|---|---|
| 峰值 RSS（VmHWM） | **522.5 MB** |
| 稳态 RSS | ~513 MB |
| CPU 占用 | 均值 397%（= 4 核打满，t=4） |
| 设备总内存 | 3.7 GB (MemTotal 3805716 kB) |

**结论**：Q4_K_M 0.5B 常驻内存 ~520MB（权重 463MiB + KV/上下文/运行时 ~60MB），4GB 设备可跑但后台余量有限。

## 踩坑记录

- PowerShell 5.1 调 adb 时内嵌双引号会被吞 → 设备端命令避免双引号
- `ps | grep <name>` 会匹配到轮询 shell 自己的命令行 → 改用设备端写 PID 文件（`echo $! > run.pid`）
- Linux comm 名截断 15 字符：`llama-completion` → `llama-completio`，`ps -o NAME` 匹配不到全名
- `dumpsys meminfo <pid>` 的 PSS 解析未成功（MIUI 输出格式差异），用 /proc/pid/status 的 VmRSS/VmHWM 替代（更准确）
- llama-completion 提前 EOS 导致负载太短采不到样 → 负载改用 llama-bench（固定跑满 n tokens）
