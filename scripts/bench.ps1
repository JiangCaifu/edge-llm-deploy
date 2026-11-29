# ============================================================
#  4-D3 批量基准测试：不同 prompt 长度下的 tokens/s 与首 token 延迟
#  用法:  .\scripts\bench.ps1                # 默认 q4_k_m
#         .\scripts\bench.ps1 -Model q8_0 -Threads 6
#  产出:  data/bench-<model>.csv + 控制台表格
# ============================================================
param(
    [ValidateSet("q4_0","q4_k_m","q8_0","fp16","1.5b-q4_k_m","1.5b-q8_0")]
    [string]$Model   = "q4_k_m",
    [int]$Threads    = 4,
    [int]$Ctx        = 2048,
    # llama-bench 的 pp 长度列表（受 ctx 上限约束）
    [int[]]$PromptLens = @(32,128,512,2048),
    [int]$GenLen     = 64,
    [int]$Reps       = 2
)

$ErrorActionPreference = "Stop"
$adb     = "D:\Android\platform-tools\adb.exe"
$devDir  = "/data/local/tmp/llama"
$map = @{
    "q4_0"        = "qwen2.5-0.5b-instruct-q4_0.gguf"
    "q4_k_m"      = "qwen2.5-0.5b-instruct-q4_k_m.gguf"
    "q8_0"        = "qwen2.5-0.5b-instruct-q8_0.gguf"
    "fp16"        = "qwen2.5-0.5b-instruct-fp16.gguf"
    "1.5b-q4_k_m" = "qwen2.5-1.5b-instruct-q4_k_m.gguf"
    "1.5b-q8_0"   = "qwen2.5-1.5b-instruct-q8_0.gguf"
}
$mf  = $map[$Model]
$out = "C:\Users\zhaoxi\Projects\edge-llm-deploy\data\bench-$Model.csv"

# 过滤超过 ctx 的长度
$pLens = $PromptLens | Where-Object { $_ -lt $Ctx }

Write-Host "== llama-bench | $mf | t=$Threads ctx=$Ctx | pp: $($pLens -join ',') | n=$GenLen r=$Reps ==" -ForegroundColor Cyan

$ppArg = ($pLens | ForEach-Object { "$_" }) -join ","
$cmd = "cd $devDir && LD_LIBRARY_PATH=$devDir ./llama-bench -m $mf -p $ppArg -n $GenLen -t $Threads -r $Reps 2>&1"
Write-Host $cmd
Write-Host ""

$raw = & $adb shell $cmd

# 输出原表（含表头）
$raw | Select-Object -Last 60 | ForEach-Object { Write-Host $_ }

# ---- 解析成 CSV ----
# llama-bench 输出行: | model | size | params | backend | threads | test | t/s |
$rows = @()
foreach ($line in $raw) {
    if ($line -notmatch '^\|\s*qwen') { continue }
    $f = ($line -split '\|' | ForEach-Object { $_.Trim() })
    # $f[0] 空, $f[1]=model, $f[2]=size, $f[3]=params, $f[4]=backend, $f[5]=threads, $f[6]=test, $f[7]=t/s
    $test = $f[6]
    if ($test -notmatch '^(pp|tg)\d+$') { continue }
    $tps = [double]($f[7] -replace '\s*±.*$','')
    $rows += [pscustomobject]@{
        model  = $Model
        threads= $Threads
        test   = $test
        tps    = $tps
    }
}
if ($rows.Count -eq 0) { throw "llama-bench 输出解析失败，请检查上面原表" }

$csv = $rows | Select-Object model,threads,test,tps
$csv | Export-Csv -Path $out -NoTypeInformation -Encoding UTF8
Write-Host ""
Write-Host "已保存: $out ($($rows.Count) 行)" -ForegroundColor Green

# 控制台汇总表
Write-Host ""
Write-Host "== 汇总 ==" -ForegroundColor Cyan
$rows | Select-Object test,tps | Format-Table -AutoSize

# ---- 按各 pp 长度推算 TTFT（prompt 处理时间 + 单 token 生成时间） ----
$tgFirst = ($rows | Where-Object { $_.test -like "tg*" } | Select-Object -First 1).tps
if ($tgFirst) {
    Write-Host "== TTFT 推算（prompt 处理 + 首生成 token）==" -ForegroundColor Cyan
    foreach ($p in $pLens) {
        $r = $rows | Where-Object { $_.test -eq "pp$p" } | Select-Object -First 1
        if ($r -and $r.tps -gt 0) {
            $ttftMs = [math]::Round($p / $r.tps * 1000 + 1000 / $tgFirst, 0)
            Write-Host ("  pp{0,5} : TTFT ≈ {1,6} ms" -f $p, $ttftMs)
        }
    }
}
