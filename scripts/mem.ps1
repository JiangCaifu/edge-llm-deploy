# ============================================================
#  4-D4 内存峰值 + CPU 占用测量
#  原理: 后台跑 llama-completion
#        - VmHWM  (/proc/pid/status) = 内核记录的峰值 RSS
#        - PSS    (dumpsys meminfo)  = Android 视角的实占内存
#        - CPU%   (/proc/pid/stat 的 utime+stime 差分)
#  用法:  .\scripts\mem.ps1                # 默认 q4_k_m, ctx 512
#         .\scripts\mem.ps1 -Model q8_0 -Ctx 2048 -Gen 128
#  产出:  data/mem-<model>.csv + 控制台汇总
# ============================================================
param(
    [ValidateSet("q4_0","q4_k_m","q8_0","fp16","1.5b-q4_k_m","1.5b-q8_0")]
    [string]$Model = "q4_k_m",
    [int]$Gen      = 256,
    [int]$Threads  = 4
)

# adb 会向 stderr 输出正常信息，不能用 Stop
$ErrorActionPreference = "Continue"
$adb    = "D:\Android\platform-tools\adb.exe"
$devDir = "/data/local/tmp/llama"
$map = @{
    "q4_0"        = "qwen2.5-0.5b-instruct-q4_0.gguf"
    "q4_k_m"      = "qwen2.5-0.5b-instruct-q4_k_m.gguf"
    "q8_0"        = "qwen2.5-0.5b-instruct-q8_0.gguf"
    "fp16"        = "qwen2.5-0.5b-instruct-fp16.gguf"
    "1.5b-q4_k_m" = "qwen2.5-1.5b-instruct-q4_k_m.gguf"
    "1.5b-q8_0"   = "qwen2.5-1.5b-instruct-q8_0.gguf"
}
$mf  = $map[$Model]
$out = "C:\Users\zhaoxi\Projects\edge-llm-deploy\data\mem-$Model.csv"

function Dev([string]$c) { (& $adb shell $c) -join "`n" }

# 1. 清场 + 启动（设备端写 PID 文件）
#    负载用 llama-bench：固定跑满 n tokens 不提前 EOS，-r 多轮让进程活得更久
Dev "pkill -f llama-bench" | Out-Null
Start-Sleep -Seconds 1
$cmd = "cd $devDir; LD_LIBRARY_PATH=$devDir nohup ./llama-bench -m $mf -p 128 -n $Gen -t $Threads -r 3 > $devDir/mem-run.log 2>&1 & echo `$! > $devDir/run.pid"
Write-Host "== 启动 llama-bench（pp128, n=$Gen, t=$Threads, r=3）==" -ForegroundColor Cyan
& $adb shell $cmd | Out-Null

# 2. 拿 PID + CLK_TCK
Start-Sleep -Seconds 3
$procId  = (Dev "cat $devDir/run.pid").Trim()
$clkTck  = [int](Dev "getconf CLK_TCK").Trim()
Write-Host "  PID = $procId, CLK_TCK = $clkTck"
if ($procId -notmatch '^\d+$') { throw "读不到 PID，进程可能没起来" }

# 3. PSS（dumpsys，在循环里取第一次成功的值）
$pss = $null

# 4. 轮询 /proc：VmRSS / VmHWM / CPU%
$samples = @()
$prevTicks = $null
$prevT = $null
$sw = [Diagnostics.Stopwatch]::StartNew()
while ($sw.Elapsed.TotalSeconds -lt 300) {
    Start-Sleep -Seconds 3
    # 进程还活着吗
    $alive = (Dev "kill -0 $procId; echo `$?").Trim()
    # /proc 数据
    $status = Dev "cat /proc/$procId/status"
    $vmrss = $null; $vmhwm = $null
    foreach ($l in ($status -split "`n")) {
        if ($l -match '^VmRSS:') { $vmrss = [double]([regex]::Match($l,'(\d+)').Value) }
        if ($l -match '^VmHWM:') { $vmhwm = [double]([regex]::Match($l,'(\d+)').Value) }
    }
    $stat = (Dev "cat /proc/$procId/stat").Trim()
    $f = $stat -split ' '
    $ticks = [double]$f[13] + [double]$f[14]          # utime + stime
    $t = [math]::Round($sw.Elapsed.TotalSeconds, 1)
    $cpu = $null
    if ($prevTicks -ne $null -and $prevT -ne $null -and ($t - $prevT) -gt 0) {
        $cpu = [math]::Round(100 * ($ticks - $prevTicks) / $clkTck / ($t - $prevT), 0)
    }
    if ($vmrss) {
        $samples += [pscustomobject]@{ t=$t; rssKB=$vmrss; hwmKB=$vmhwm; cpu=$cpu }
        Write-Host ("  t={0,5}s  RSS={1,7:N1} MB  HWM={2,7:N1} MB  CPU={3}%" -f $t, ($vmrss/1024), ($vmhwm/1024), $cpu)
        if (-not $pss) {
            $memOut = Dev "dumpsys meminfo $procId"
            $mm = [regex]::Match(($memOut -join ' '), 'TOTAL PSS[:\s]+(\d+)')
            if ($mm.Success) { $pss = [double]$mm.Groups[1].Value }
        }
    }
    $prevTicks = $ticks; $prevT = $t
    if ($alive -eq '1' -and $samples.Count -gt 0) { break }   # 进程结束
    if (-not $vmrss -and $sw.Elapsed.TotalSeconds -gt 30) { break }
}

# 5. 汇总
$memTotal = (Dev "grep MemTotal /proc/meminfo").Trim()
$finalHwm = $null
if ($samples.Count -gt 0) { $finalHwm = ($samples | Select-Object -Last 1).hwmKB }
# 结束后再读一次 HWM（进程已退出，用轮询里最后一个值）
Write-Host ""
Write-Host "== 结果 ==" -ForegroundColor Cyan
Write-Host "  设备总内存: $memTotal"
if ($pss)    { Write-Host ("  PSS (dumpsys):  {0:N1} MB" -f ($pss/1024)) }
if ($finalHwm) { Write-Host ("  峰值 RSS (VmHWM): {0:N1} MB" -f ($finalHwm/1024)) }
$cpus = $samples | Where-Object { $_.cpu -and $_.cpu -ge 0 -and $_.cpu -le 800 } | ForEach-Object { $_.cpu }
if ($cpus) { Write-Host ("  CPU 占用: 均值 {0:N0}%（{1} 个采样点）" -f (($cpus | Measure-Object -Average).Average), $cpus.Count) }

# 6. 导出 + 日志
if ($samples.Count -gt 0) {
    $samples | Export-Csv -Path $out -NoTypeInformation -Encoding UTF8
    Write-Host "  已保存: $out" -ForegroundColor Green
}
Write-Host ""
Write-Host "== 推理日志尾部 ==" -ForegroundColor Cyan
Dev "tail -n 10 $devDir/mem-run.log"
Dev "pkill -f llama-bench" | Out-Null
