# ============================================================
#  4-W8 混合精度验证：把定位出的“误差最大层”单独抬到 Q8_0，看 PPL 是否回升
#  用法:
#    .\scripts\mixed-precision.ps1 -Layers 11            # Q4_0 + 第 11 层全 Q8_0
#    .\scripts\mixed-precision.ps1 -Layers 11,15,16      # 多层
#    .\scripts\mixed-precision.ps1 -Layers 11 -Ppl       # 量化完顺手跑 PPL
#  产出: 设备 /data/local/tmp/llama/qwen2.5-0.5b-instruct-q4_0-mixL11.gguf
# ============================================================
param(
    [ValidateSet("q4_0", "q4_k_m", "q8_0")]
    [string]$Base = "q4_0",
    [int[]]$Layers = @(11),
    [switch]$Ppl
)

$adb    = "D:\Android\platform-tools\adb.exe"
$devDir = "/data/local/tmp/llama"
$src    = "qwen2.5-0.5b-instruct-fp16.gguf"
$tag    = ($Layers | ForEach-Object { "L$_" }) -join ""
$out    = "qwen2.5-0.5b-instruct-$Base-mix$tag.gguf"

# 1. 生成 --tensor-type-file（每行一条正则，避免命令行转义问题）
$lines = $Layers | ForEach-Object { "blk\.$_\..*=q8_0" }
$tmp = Join-Path $env:TEMP "mix-$tag.txt"
[IO.File]::WriteAllLines($tmp, $lines)
& $adb push $tmp "$devDir/mix-override.txt" | Out-Null

# 2. 在真机上量化（叠加 --tensor-type-file 覆盖）
Write-Host "== 量化 $Base + $tag -> Q8_0 ($($lines -join '; ')) ==" -ForegroundColor Cyan
$sw = [Diagnostics.Stopwatch]::StartNew()
& $adb shell "cd $devDir && LD_LIBRARY_PATH=$devDir ./llama-quantize --tensor-type-file mix-override.txt $src $out $Base 2>&1 | tail -n 4"
$sw.Stop()
$mb = [math]::Round((((& $adb shell "stat -c %s $devDir/$out") -join '').Trim()) / 1MB, 1)
Write-Host ("  耗时 {0:N0}s → {1} MB" -f $sw.Elapsed.TotalSeconds, $mb)

# 3. 可选：跑 wikitext-2 PPL（与第 3 周同参数：10 chunks × 512，t=4）
if ($Ppl) {
    Write-Host "== perplexity ($out) ==" -ForegroundColor Cyan
    $sw = [Diagnostics.Stopwatch]::StartNew()
    & $adb shell "cd $devDir && LD_LIBRARY_PATH=$devDir ./llama-perplexity -m $out -f wiki.test.raw -c 512 --chunks 10 -t 4 2>&1 | grep -E 'Final estimate|perplexity:'"
    $sw.Stop()
    Write-Host ("  耗时 {0:N0}s" -f $sw.Elapsed.TotalSeconds)
}
