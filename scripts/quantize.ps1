# ============================================================
#  4-D5 真机量化：用设备上的 llama-quantize 从 FP16 生成 Q4_0 / Q4_K_M / Q8_0
#  用法:  .\scripts\quantize.ps1                # 0.5B 三档
#         .\scripts\quantize.ps1 -Model fp16     # 指定源
#  产出:  设备 /data/local/tmp/llama/qwen2.5-0.5b-instruct-q4_0.gguf 等
# ============================================================
param(
    [ValidateSet("fp16")]
    [string]$Model = "fp16",
    [string[]]$Types = @("Q4_0","Q4_K_M","Q8_0"),
    [string]$Prefix = "qwen2.5-0.5b-instruct"
)

$adb    = "D:\Android\platform-tools\adb.exe"
$devDir = "/data/local/tmp/llama"
$src    = "$Prefix-fp16.gguf"
$local  = "C:\Users\zhaoxi\Projects\edge-llm-deploy\models\$src"

# 1. 源模型上设备（跳过已存在）
$have = (& $adb shell "ls $devDir/$src 2>/dev/null") -join ''
if ($have -notmatch 'fp16') {
    Write-Host "推送 $src (~$([math]::Round((Get-Item $local).Length/1MB)) MB) ..." -ForegroundColor Yellow
    & $adb push $local "$devDir/$src"
}

# 2. 逐档量化（真机执行，输出和耗时全部记录）
foreach ($t in $Types) {
    $out = "$Prefix-$($t.ToLower()).gguf"
    $sizeBefore = [math]::Round((Get-Item $local).Length/1MB,1)
    Write-Host ""
    Write-Host "== 量化 $t (源 $sizeBefore MB) ==" -ForegroundColor Cyan
    $sw = [Diagnostics.Stopwatch]::StartNew()
    & $adb shell "cd $devDir && LD_LIBRARY_PATH=$devDir ./llama-quantize $src $out $t 2>&1 | tail -n 6"
    $sw.Stop()
    $mb = [math]::Round((((& $adb shell "stat -c %s $devDir/$out") -join '').Trim())/1MB,1)
    Write-Host ("  耗时 {0:N0}s → {1} MB（压缩到 {2:P0}）" -f $sw.Elapsed.TotalSeconds, $mb, ($mb/$sizeBefore))
}
Write-Host ""
Write-Host "== 设备上的量化产物 ==" -ForegroundColor Green
& $adb shell "ls -lh $devDir/$Prefix*.gguf"
