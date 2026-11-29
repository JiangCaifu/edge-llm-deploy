# ============================================================
#  拉取 llama.cpp 源码（仓库默认不含，体积约 668MB）
#  用法:  .\scripts\fetch-llama.ps1
#         .\scripts\fetch-llama.ps1 -Url <其它镜像地址>
# ============================================================
param(
    [string]$Url  = "https://gitee.com/mirrors/llama.cpp/repository/archive/master.zip",
    [string]$Root = "C:\Users\zhaoxi\Projects\edge-llm-deploy"
)

$ErrorActionPreference = "Stop"
$zip = Join-Path $env:TEMP "llama.cpp-master.zip"
$out = Join-Path $Root "llama.cpp"

# 可用镜像（github.com 被墙时）
$alternatives = @(
    "https://gitee.com/mirrors/llama.cpp/repository/archive/master.zip",
    "https://codeload.github.com/ggml-org/llama.cpp/zip/refs/heads/master",
    "https://ghproxy.net/https://github.com/ggml-org/llama.cpp/archive/refs/heads/master.zip"
)

if (Test-Path (Join-Path $out "CMakeLists.txt")) {
    Write-Host "llama.cpp 已存在，跳过。要重下请先删除 $out" -ForegroundColor Yellow
    exit 0
}

Write-Host "下载: $Url" -ForegroundColor Cyan
# 用 curl.exe（流式、多线程、比 Invoke-WebRequest 快且省内存）
& curl.exe -L --retry 3 --retry-delay 2 -o $zip $Url
if ($LASTEXITCODE -ne 0) {
    Write-Host "下载失败。可尝试以下镜像：" -ForegroundColor Red
    $alternatives | ForEach-Object { Write-Host "  $_" }
    throw "curl 退出码 $LASTEXITCODE"
}

Write-Host "解压..." -ForegroundColor Cyan
$tmp = Join-Path $env:TEMP ("llama-extract-" + [guid]::NewGuid().ToString("N"))
Expand-Archive -Path $zip -DestinationPath $tmp -Force

# zip 内通常有一层目录，如 llama.cpp-master/
$inner = Get-ChildItem $tmp -Directory | Select-Object -First 1
if ($inner) { Move-Item $inner.FullName $out } else { Move-Item $tmp $out }

Remove-Item $zip -Force -ErrorAction SilentlyContinue
Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "完成 -> $out" -ForegroundColor Green
Write-Host "提示：这是 master 快照（版本 1.0.0-dev），未钉 commit。如需复现请记录 commit/下载日期。" -ForegroundColor Yellow
