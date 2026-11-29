# ============================================================
#  把 llama.cpp Android 产物 + 模型推送到手机
#  用法:  .\scripts\push.ps1            # 只推二进制
#         .\scripts\push.ps1 -Model q4_k_m   # 连模型一起推
# ============================================================
param(
    [ValidateSet("none","q4_k_m","q8_0","fp16","1.5b-q4_k_m","1.5b-q8_0")]
    [string]$Model = "none"
)

$ErrorActionPreference = "Stop"
$adb       = "D:\Android\platform-tools\adb.exe"
$devDir    = "/data/local/tmp/llama"
$binDir    = "C:\Users\zhaoxi\Projects\edge-llm-deploy\llama.cpp\build-android\bin"
$modelDir  = "C:\Users\zhaoxi\Projects\edge-llm-deploy\models"

$libcxxSrc = "D:\Android\ndk\android-ndk-r27c\toolchains\llvm\prebuilt\windows-x86_64\sysroot\usr\lib\aarch64-linux-android\libc++_shared.so"

# 1. 设备检查
$devs = & $adb devices | Select-String "device$"
if (-not $devs) { throw "没有可用设备。请确认 USB 调试已开启并授权。" }
Write-Host "设备:" (& $adb shell getprop ro.product.model) / (& $adb shell getprop ro.product.cpu.abi) -ForegroundColor Green

# 2. 建目录
& $adb shell "mkdir -p $devDir"

# 3. 推二进制
$exes = @("llama-completion","llama-bench","llama-quantize","llama-perplexity")
foreach ($e in $exes) {
    Write-Host "push $e ..."
    & $adb push "$binDir\$e" "$devDir/$e"
}

# 4. 推 .so
$sos = Get-ChildItem "$binDir\*.so" | ForEach-Object { $_.Name }
foreach ($s in $sos) {
    Write-Host "push $s ..."
    & $adb push "$binDir\$s" "$devDir/$s"
}
Write-Host "push libc++_shared.so ..."
& $adb push $libcxxSrc "$devDir/libc++_shared.so"

# 5. 可执行权限
$chmodList = ($exes | ForEach-Object { "$devDir/$_" }) -join " "
& $adb shell "chmod +x $chmodList"

# 6. 模型
if ($Model -ne "none") {
    $map = @{
        "q4_k_m"        = "qwen2.5-0.5b-instruct-q4_k_m.gguf"
        "q8_0"          = "qwen2.5-0.5b-instruct-q8_0.gguf"
        "fp16"          = "qwen2.5-0.5b-instruct-fp16.gguf"
        "1.5b-q4_k_m"   = "qwen2.5-1.5b-instruct-q4_k_m.gguf"
        "1.5b-q8_0"     = "qwen2.5-1.5b-instruct-q8_0.gguf"
    }
    $f = $map[$Model]
    Write-Host "push model $f (~$( [math]::Round((Get-Item "$modelDir\$f").Length/1MB,0) ) MB) ..." -ForegroundColor Yellow
    & $adb push "$modelDir\$f" "$devDir/$f"
}

Write-Host ""
Write-Host "完成。设备目录内容:" -ForegroundColor Green
& $adb shell "ls -lh $devDir"
