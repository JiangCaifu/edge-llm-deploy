# ============================================================
#  交叉编译 llama.cpp -> Android arm64-v8a
#  用法:  .\scripts\build-android.ps1
#  注意:  8GB 内存机器 -j4，首次 configure 约 6 分钟属正常
# ============================================================
param(
    [string]$Root = "C:\Users\zhaoxi\Projects\edge-llm-deploy",
    [int]$Jobs    = 4,
    [string]$Abi  = "arm64-v8a",
    [string]$Api  = "android-28"
)

$ErrorActionPreference = "Stop"
$src  = Join-Path $Root "llama.cpp"
$ndk  = "D:\Android\ndk\android-ndk-r27c"
$cmake = "D:\Android\cmake\bin\cmake.exe"

if (-not (Test-Path (Join-Path $src "CMakeLists.txt"))) {
    throw "找不到 llama.cpp 源码，请先运行 scripts\fetch-llama.ps1"
}

$build = Join-Path $src "build-android"
$toolchain = Join-Path $ndk "build\cmake\android.toolchain.cmake"

Write-Host "== configure ==" -ForegroundColor Cyan
& $cmake -S $src -B $build -G Ninja `
    -DCMAKE_TOOLCHAIN_FILE="$toolchain" `
    -DANDROID_ABI=$Abi `
    -DANDROID_PLATFORM=$Api `
    -DCMAKE_BUILD_TYPE=Release `
    -DGGML_OPENMP=OFF `
    -DLLAMA_BUILD_TESTS=OFF `
    -DLLAMA_BUILD_EXAMPLES=OFF `
    -DLLAMA_BUILD_SERVER=OFF `
    -DLLAMA_CURL=OFF
if ($LASTEXITCODE -ne 0) { throw "configure 失败" }

Write-Host "== build (-j$Jobs) ==" -ForegroundColor Cyan
& $cmake --build $build -j $Jobs
if ($LASTEXITCODE -ne 0) { throw "build 失败" }

Write-Host "== 产物 ==" -ForegroundColor Green
Get-ChildItem (Join-Path $build "bin") -File |
    Select-Object Name, @{n='MB';e={[math]::Round($_.Length/1MB,2)}} |
    Format-Table -AutoSize
