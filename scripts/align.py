"""4-D8 逐层精度对齐：把量化 GGUF 的每个张量反量化，与 FP16 参考权重逐张量比较。

指标：
  cos      —— 全张量余弦相似度（1.0 表示方向完全一致，对整体缩放不敏感）
  rel_mse  —— 相对均方误差 mean((q-ref)^2) / mean(ref^2)
  rel_rmse —— sqrt(rel_mse)，即相对误差的“幅度”

用法：
  python scripts/align.py                      # 默认对比 q8_0 / q4_k_m / q4_0
  python scripts/align.py --models q4_k_m      # 只跑一档
产出：
  data/align/<model>.csv    逐张量明细
  data/align/per-layer.csv  逐层加权汇总（供画图）
"""
import argparse
import csv
import os
import re

import numpy as np
import gguf
from gguf.quants import dequantize

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODEL_DIR = os.path.join(ROOT, "models")
OUT_DIR = os.path.join(ROOT, "data", "align")
REF = os.path.join(MODEL_DIR, "qwen2.5-0.5b-instruct-fp16.gguf")

Q4 = gguf.GGMLQuantizationType
KIND_ORDER = [
    "attn_norm", "attn_q", "attn_k", "attn_v", "attn_output",
    "ffn_norm", "ffn_gate", "ffn_up", "ffn_down",
    "token_embd", "output_norm", "output", "other",
]


def dequant_tensor(t):
    """把 GGUF 张量还原成 float32 的二维/一维数组（行=输出维）。"""
    if t.tensor_type == Q4.F32:
        arr = np.array(t.data, dtype=np.float32)
    elif t.tensor_type == Q4.F16:
        arr = np.array(t.data, dtype=np.float16).astype(np.float32)
    else:
        arr = dequantize(np.array(t.data), t.tensor_type).astype(np.float32)
    if len(t.shape) == 2:
        return arr.reshape(tuple(t.shape)[::-1])
    return arr.reshape(tuple(t.shape))


def accum(acc, ref, q, chunk_rows=64):
    """分块把 dot / |a|² / |b|² / Σ(a-b)² / 元素数 累加进 acc（float64）。

    大张量（embedding 有 1.36 亿参数）不能整体转 float64，否则内存翻倍。
    """
    if ref.ndim == 1:
        ref, q = ref.reshape(1, -1), q.reshape(1, -1)
    for i in range(0, ref.shape[0], chunk_rows):
        a = ref[i:i + chunk_rows].astype(np.float64)
        b = q[i:i + chunk_rows].astype(np.float64)
        acc[0] += float((a * b).sum())
        acc[1] += float((a * a).sum())
        acc[2] += float((b * b).sum())
        acc[3] += float(((a - b) ** 2).sum())
        acc[4] += a.size
    return acc


def finalize(acc):
    cos = acc[0] / (np.sqrt(acc[1] * acc[2]) + 1e-30)
    rmse = np.sqrt(acc[3] / (acc[1] + 1e-30))
    return cos, rmse * rmse, rmse


def classify(name):
    m = re.match(r"blk\.(\d+)\.(.+)", name)
    if m:
        layer, tail = int(m.group(1)), m.group(2)
        kind = {
            "attn_norm.weight": "attn_norm",
            "attn_q.weight": "attn_q", "attn_q.bias": "attn_q",
            "attn_k.weight": "attn_k", "attn_k.bias": "attn_k",
            "attn_v.weight": "attn_v", "attn_v.bias": "attn_v",
            "attn_output.weight": "attn_output",
            "ffn_norm.weight": "ffn_norm",
            "ffn_gate.weight": "ffn_gate",
            "ffn_up.weight": "ffn_up",
            "ffn_down.weight": "ffn_down",
        }.get(tail, "other")
        return layer, kind
    if name == "token_embd.weight":
        return -1, "token_embd"
    if name == "output_norm.weight":
        return -1, "output_norm"
    if name == "output.weight":
        return -1, "output"
    return -1, "other"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--models", nargs="+", default=["q8_0", "q4_k_m", "q4_0"])
    ap.add_argument("--ref", default=REF)
    args = ap.parse_args()

    os.makedirs(OUT_DIR, exist_ok=True)
    ref_tensors = {t.name: t for t in gguf.GGUFReader(args.ref).tensors}
    print("参考：%s（%d 个张量）" % (os.path.basename(args.ref), len(ref_tensors)))

    per_layer = {}  # (model, layer, kind) -> [dot, na, nb, se, n]
    rows = []

    for model in args.models:
        path = os.path.join(MODEL_DIR, "qwen2.5-0.5b-instruct-%s.gguf" % model)
        if not os.path.exists(path):
            print("跳过（文件不存在）：%s" % path)
            continue
        tensors = {t.name: t for t in gguf.GGUFReader(path).tensors}
        print("\n== %s ==" % model)

        for name, rt in ref_tensors.items():
            if name not in tensors:
                continue
            qt = tensors[name]
            a = dequant_tensor(rt)
            b = dequant_tensor(qt)
            if a.shape != b.shape:
                print("  形状不一致，跳过 %s: %s vs %s" % (name, a.shape, b.shape))
                continue
            cos, rel_mse, rel_rmse = finalize(accum([0.0] * 5, a, b))
            layer, kind = classify(name)
            qtype = qt.tensor_type.name
            rows.append({
                "tensor": name, "layer": layer, "kind": kind,
                "qtype": qtype, "numel": a.size,
                "cos": "%.6f" % cos, "rel_mse": "%.6e" % rel_mse,
                "rel_rmse": "%.6f" % rel_rmse,
            })
            key = (model, layer, kind)
            acc = per_layer.setdefault(key, [0.0, 0.0, 0.0, 0.0, 0])
            accum(acc, a, b)
            del a, b

        out_csv = os.path.join(OUT_DIR, "%s.csv" % model)
        with open(out_csv, "w", newline="", encoding="utf-8") as f:
            w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
            w.writeheader()
            w.writerows(rows)
        print("  逐张量明细 -> %s" % os.path.relpath(out_csv, ROOT))

        # 终端里打一张精简的逐层表（只列权重类张量）
        print("  layer  " + "  ".join("%-8s" % k for k in ("attn_q", "attn_k", "attn_v", "attn_o", "ffn_gate", "ffn_up", "ffn_dn")))
        for layer in range(24):
            cells = []
            for kind in ("attn_q", "attn_k", "attn_v", "attn_output", "ffn_gate", "ffn_up", "ffn_down"):
                acc = per_layer.get((model, layer, kind))
                if acc:
                    c = acc[0] / (np.sqrt(acc[1]) * np.sqrt(acc[2]) + 1e-30)
                    cells.append("%.5f" % c)
                else:
                    cells.append("-")
            print("  %-6d " % layer + "  ".join("%-8s" % c for c in cells))
        rows = []

    # 逐层汇总（不同量化档各自加权 cos / rel_rmse）
    agg_csv = os.path.join(OUT_DIR, "per-layer.csv")
    models_done = sorted({k[0] for k in per_layer})
    layers = list(range(24)) + [-1]
    with open(agg_csv, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["model", "layer", "kind", "numel", "cos", "rel_rmse"])
        for model in models_done:
            for layer in layers:
                for kind in KIND_ORDER:
                    acc = per_layer.get((model, layer, kind))
                    if not acc:
                        continue
                    cos = acc[0] / (np.sqrt(acc[1]) * np.sqrt(acc[2]) + 1e-30)
                    rmse = np.sqrt(acc[3] / (acc[1] + 1e-30))
                    w.writerow([model, layer, kind, acc[4], "%.6f" % cos, "%.6f" % rmse])
    print("\n逐层汇总 -> %s" % os.path.relpath(agg_csv, ROOT))


if __name__ == "__main__":
    main()
