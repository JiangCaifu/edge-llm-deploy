# ============================================================
#  项目四：端侧 LLM 部署  -  环境变量脚本
#  用法:  . .\env.ps1      (注意前面的点和空格)
# ============================================================

$env:ANDROID_HOME     = "D:\Android"
$env:ANDROID_NDK_HOME = "D:\Android\ndk\android-ndk-r27c"

$adb   = "D:\Android\platform-tools\adb.exe"
$cmake = "D:\Android\cmake\bin\cmake.exe"
$ninja = "D:\Android\cmake\bin\ninja.exe"

# 把工具目录追加到 PATH（去重）
foreach ($p in @("D:\Android\platform-tools", "D:\Android\cmake\bin")) {
    if ($env:PATH -notlike "*$p*") { $env:PATH = "$env:PATH;$p" }
}

# ---- 项目路径 ----
$env:EDGE_ROOT    = "C:\Users\zhaoxi\Projects\edge-llm-deploy"
$env:EDGE_BIN     = "$env:EDGE_ROOT\llama.cpp\build-android\bin"
$env:EDGE_MODELS  = "$env:EDGE_ROOT\models"
$env:EDGE_DEVICE  = "/data/local/tmp/llama"

Write-Host "环境已加载:" -ForegroundColor Green
Write-Host "  ANDROID_HOME     = $env:ANDROID_HOME"
Write-Host "  ANDROID_NDK_HOME = $env:ANDROID_NDK_HOME"
Write-Host "  EDGE_ROOT        = $env:EDGE_ROOT"
Write-Host "  设备工作目录      = $env:EDGE_DEVICE"
Write-Host ""
Write-Host "adb 设备:" -ForegroundColor Cyan
& $adb devices -l
