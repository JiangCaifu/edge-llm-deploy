"""4-W7 逐层相似度曲线：把 align.py 的 per-layer.csv 画成趋势图。

只用权重张量（attn_q/k/v/output、ffn_gate/up/down），按参数量加权，
这样曲线反映的是“这一层整体被量化破坏了多少”。

用法：python scripts/plot_align.py
产出：data/align/per-layer.png
"""
import csv
import math
import os
from collections import defaultdict

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CSV = os.path.join(ROOT, "data", "align", "per-layer.csv")
OUT = os.path.join(ROOT, "data", "align", "per-layer.png")

WEIGHT_KINDS = {"attn_q", "attn_k", "attn_v", "attn_output", "ffn_gate", "ffn_up", "ffn_down"}
STYLE = {"q8_0": ("#2e7d32", "Q8_0"), "q4_k_m": ("#1565c0", "Q4_K_M"), "q4_0": ("#c62828", "Q4_0")}


def main():
    rows = list(csv.DictReader(open(CSV, encoding="utf-8")))
    acc = defaultdict(lambda: [0.0, 0.0, 0])
    for r in rows:
        layer = int(r["layer"])
        if layer < 0 or r["kind"] not in WEIGHT_KINDS:
            continue
        n = int(r["numel"])
        a = acc[(r["model"], layer)]
        a[0] += float(r["cos"]) * n      # 参数加权平均 cos
        a[1] += float(r["rel_rmse"]) ** 2 * n
        a[2] += n

    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(11, 4.2))
    for model, (color, label) in STYLE.items():
        layers, cos, rmse = [], [], []
        for layer in range(24):
            a = acc.get((model, layer))
            if not a:
                continue
            layers.append(layer)
            cos.append(a[0] / a[2])
            rmse.append(math.sqrt(a[1] / a[2]) * 100)
        ax1.plot(layers, cos, "o-", color=color, ms=3, lw=1.6, label=label)
        ax2.plot(layers, rmse, "o-", color=color, ms=3, lw=1.6, label=label)
        worst = min(range(len(cos)), key=lambda i: cos[i])
        ax1.annotate(label, (layers[worst], cos[worst]), textcoords="offset points",
                     xytext=(0, -12), ha="center", fontsize=7, color=color)

    ax1.set_title("Layer-wise cosine similarity (FP16 reference)")
    ax1.set_xlabel("layer index")
    ax1.set_ylabel("cosine")
    ax1.grid(alpha=0.3)
    ax1.legend(fontsize=8)
    ax2.set_title("Layer-wise relative RMSE")
    ax2.set_xlabel("layer index")
    ax2.set_ylabel("rel. RMSE (%)")
    ax2.grid(alpha=0.3)
    fig.tight_layout()
    fig.savefig(OUT, dpi=150)
    print("saved", os.path.relpath(OUT, ROOT))

    for model, (_, label) in STYLE.items():
        vals = [(layer, acc[(model, layer)][0] / acc[(model, layer)][2]) for layer in range(24)
                if (model, layer) in acc]
        vals.sort(key=lambda x: x[1])
        print("%-7s worst layers: %s" % (label, ", ".join("L%d=%.5f" % v for v in vals[:3])))


if __name__ == "__main__":
    main()
