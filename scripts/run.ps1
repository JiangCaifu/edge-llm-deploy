# ============================================================
#  第一次冒烟测试：在手机上跑 llama-completion，拿第一个 tokens/s
#  用法:  .\scripts\run.ps1 -Model q4_k_m -Prompt "你好，请用一句话介绍你自己" -N 64
# ============================================================
param(
    [string]$Model  = "q4_k_m",
    [string]$Prompt = "你好，请用一句话介绍你自己",
    [int]$N         = 64,
    [int]$Ctx       = 512,
    [int]$Threads   = 4
)

$adb    = "D:\Android\platform-tools\adb.exe"
$devDir = "/data/local/tmp/llama"
$map = @{
    "q4_k_m"      = "qwen2.5-0.5b-instruct-q4_k_m.gguf"
    "q8_0"        = "qwen2.5-0.5b-instruct-q8_0.gguf"
    "fp16"        = "qwen2.5-0.5b-instruct-fp16.gguf"
    "1.5b-q4_k_m" = "qwen2.5-1.5b-instruct-q4_k_m.gguf"
    "1.5b-q8_0"   = "qwen2.5-1.5b-instruct-q8_0.gguf"
}
$mf = $map[$Model]

$cmd = "cd $devDir && LD_LIBRARY_PATH=$devDir ./llama-completion -m $mf -p `"$Prompt`" -n $N -c $Ctx -t $Threads --no-warmup 2>&1"

Write-Host "== 运行命令 ==" -ForegroundColor Cyan
Write-Host $cmd
Write-Host ""

& $adb shell $cmd
