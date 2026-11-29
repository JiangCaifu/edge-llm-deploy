# ============================================================
#  下载 Qwen2.5-0.5B-Instruct GGUF 三个量化档位
#  来源: hf-mirror.com (HuggingFace 镜像，huggingface.co 被墙时可用)
#  用法:  .\scripts\download-models.ps1
#         .\scripts\download-models.ps1 -Files fp16,q4_k_m
# ============================================================
param(
    [string]$Root  = "C:\Users\zhaoxi\Projects\edge-llm-deploy",
    [string[]]$Files = @("fp16","q4_k_m","q8_0"),
    [string]$Base  = "https://hf-mirror.com/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main"
)

$ErrorActionPreference = "Stop"
$dir = Join-Path $Root "models"
New-Item -ItemType Directory -Force -Path $dir | Out-Null

$map = @{
    "fp16"   = "qwen2.5-0.5b-instruct-fp16.gguf"
    "q4_k_m" = "qwen2.5-0.5b-instruct-q4_k_m.gguf"
    "q8_0"   = "qwen2.5-0.5b-instruct-q8_0.gguf"
}

foreach ($k in $Files) {
    $f   = $map[$k]
    $dst = Join-Path $dir $f
    if (Test-Path $dst) { Write-Host "已存在，跳过: $f" -ForegroundColor Yellow; continue }
    Write-Host "下载 $f ..." -ForegroundColor Cyan
    # curl.exe 流式下载，比 Invoke-WebRequest 快数倍且不占内存
    & curl.exe -L --retry 3 --retry-delay 2 -o $dst "$Base/$f"
    if ($LASTEXITCODE -ne 0) { throw "下载失败: $f" }
}

Write-Host "`n== models 目录 ==" -ForegroundColor Green
Get-ChildItem $dir -Filter *.gguf |
    Select-Object Name, @{n='MB';e={[math]::Round($_.Length/1MB,1)}} |
    Format-Table -AutoSize
