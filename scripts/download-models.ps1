# ============================================================
#  下载 Qwen2.5 GGUF 量化档位
#  来源: hf-mirror.com (HuggingFace 镜像，huggingface.co 被墙时可用)
#  用法:  .\scripts\download-models.ps1                      # 0.5b 全部三档
#         .\scripts\download-models.ps1 -Size 1.5b -Files q4_k_m,q8_0
#  ============================================================
param(
    [ValidateSet("0.5b","1.5b")]
    [string]$Size   = "0.5b",
    # 逗号分隔列表（-File 调用时数组参数不会被拆分，所以用字符串）
    [string]$Files = "fp16,q4_k_m,q8_0",
    [string]$Root  = "C:\Users\zhaoxi\Projects\edge-llm-deploy"
)

$ErrorActionPreference = "Stop"
$dir = Join-Path $Root "models"
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$fileKeys = $Files -split ',' | ForEach-Object { $_.Trim() }

$repo = @{
    "0.5b" = "Qwen/Qwen2.5-0.5B-Instruct-GGUF"
    "1.5b" = "Qwen/Qwen2.5-1.5B-Instruct-GGUF"
}
$prefix = @{
    "0.5b" = "qwen2.5-0.5b-instruct"
    "1.5b" = "qwen2.5-1.5b-instruct"
}
$Base = "https://hf-mirror.com/$($repo[$Size])/resolve/main"

foreach ($k in $fileKeys) {
    $f   = "$($prefix[$Size])-$k.gguf"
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
