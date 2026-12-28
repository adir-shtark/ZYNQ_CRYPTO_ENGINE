$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$env:PATH = "C:\Xilinx\Vitis\2023.2\bin;C:\Xilinx\Vitis\2023.2\gnuwin\bin;C:\Xilinx\Vitis\2023.2\gnu\aarch32\nt\gcc-arm-none-eabi\bin;" + $env:PATH
$env:RDI_PLATFORM = "win64"

$xsa = Join-Path $root "vivado_proj\zynq_crypto_engine.xsa"
if (-not (Test-Path $xsa)) {
    throw "Missing $xsa. Run vivado -mode batch -source vivado\build_hw.tcl first."
}

& xsct (Join-Path $PSScriptRoot "build_standalone.tcl")
if ($LASTEXITCODE -ne 0) { throw "BSP generation failed" }

$bsp = Join-Path $root "vitis_ws\standalone_bsp"
Push-Location $bsp
try {
    & make -j 1 SHELL=cmd.exe
    if ($LASTEXITCODE -ne 0) { throw "BSP make failed" }
} finally {
    Pop-Location
}

$inc = Get-ChildItem -Path $bsp -Recurse -Filter xparameters.h | Select-Object -First 1
if (-not $inc) { throw "BSP include directory not found" }
$incDir = $inc.Directory.FullName
$libDir = Join-Path (Split-Path $incDir -Parent) "lib"
if (-not (Test-Path (Join-Path $libDir "libxil.a"))) {
    throw "libxil.a not found"
}

$lscript = Join-Path $PSScriptRoot "lscript.ld"
if (-not (Test-Path $lscript)) { throw "lscript.ld not found" }

$outDir = Join-Path $root "vitis_ws\crypto_demo"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$elf = Join-Path $outDir "crypto_demo.elf"

& arm-none-eabi-gcc -mcpu=cortex-a9 -mfpu=vfpv3 -mfloat-abi=hard `
    -O2 -g -Wall -nostartfiles `
    -I $incDir -I $PSScriptRoot `
    (Join-Path $PSScriptRoot "main.c") `
    (Join-Path $PSScriptRoot "crypto_engine.c") `
    "-Wl,-T,$lscript" `
    -L $libDir "-Wl,--start-group" -lxil -lgcc -lc -lm "-Wl,--end-group" `
    -o $elf
if ($LASTEXITCODE -ne 0) { throw "ELF build failed" }

Write-Host "Built $elf"
