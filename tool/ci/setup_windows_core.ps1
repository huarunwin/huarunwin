$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# Only Concord needs a short build directory for BoringSSL's nested CMake projects.
# Other Flutter hooks locate their outputs in their own Cargo workspaces.
$settings = 'third_party/FlClash/.dart_tool/embedded/.cargo'
New-Item -Path $settings -ItemType Directory -Force | Out-Null
$target = Join-Path $env:RUNNER_TEMP 'core'
@('[build]', "target-dir = '$target'") | Set-Content "$settings/config.toml" -Encoding utf8NoBOM

$llvm = Join-Path $env:ProgramFiles 'LLVM/bin'
"LIBCLANG_PATH=$llvm" >> $env:GITHUB_ENV
switch ($env:RUNNER_ARCH) {
  'X64' {
    choco install nasm --no-progress -y
    if ($LASTEXITCODE -ne 0) { throw 'Failed to install NASM for BoringSSL' }
    (Join-Path $env:ProgramFiles 'NASM') >> $env:GITHUB_PATH
    Get-Command gcc -CommandType Application -ErrorAction Stop | Out-Null
  }
  'ARM64' {
    # Concord uses the GNU-targeting clang for cgo and MSVC's clang-cl for CMake.
    $version = '20261104'
    $archive = "llvm-mingw-$version-ucrt-aarch64"
    $zip = Join-Path $env:RUNNER_TEMP "$archive.zip"
    $url = "https://github.com/mstorsjo/llvm-mingw/releases/download/$version/$archive.zip"
    Invoke-WebRequest -Uri $url -OutFile $zip -MaximumRetryCount 3
    $digest = '7d7f8387a8706639b0b47a629d6e23f8b3ef9acce67e9832b8cd4c5bb2816eab'
    if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne $digest) { throw 'Unexpected LLVM-MinGW archive' }
    tar.exe -xf $zip -C $env:RUNNER_TEMP
    if ($LASTEXITCODE -ne 0) { throw 'Could not extract LLVM-MinGW' }
    (Join-Path $env:RUNNER_TEMP "$archive/bin") >> $env:GITHUB_PATH
    $llvm >> $env:GITHUB_PATH
  }
  default { throw "Unsupported Windows runner architecture: $env:RUNNER_ARCH" }
}
