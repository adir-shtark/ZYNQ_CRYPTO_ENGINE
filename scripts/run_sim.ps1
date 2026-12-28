$ErrorActionPreference = "Stop"
$env:PATH = "C:\Xilinx\Vivado\2023.1\bin;" + $env:PATH
$root = Split-Path -Parent $PSScriptRoot

function Invoke-Sim($dir, $top, $files) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Push-Location $dir
    try {
        & xvlog --sv @files
        if ($LASTEXITCODE -ne 0) { throw "xvlog failed" }
        & xelab $top -s "${top}_sim" -O0
        if ($LASTEXITCODE -ne 0) { throw "xelab failed" }
        & xsim "${top}_sim" -runall
        if ($LASTEXITCODE -ne 0) { throw "xsim failed" }
    } finally {
        Pop-Location
    }
}

$rtl = @(
    "$root\rtl\crypto_pkg.sv",
    "$root\rtl\aes_pkg.sv",
    "$root\rtl\aes_core.sv",
    "$root\rtl\sha256_core.sv",
    "$root\rtl\ghash_core.sv",
    "$root\rtl\pka_core.sv"
)

Invoke-Sim "$root\sim_cores" "tb_cores" ($rtl + @("$root\tb\tb_cores.sv"))
Invoke-Sim "$root\sim_engine" "tb_crypto_engine" ($rtl + @(
    "$root\rtl\async_ram_1kx32.sv",
    "$root\rtl\key_store.sv",
    "$root\rtl\trng.sv",
    "$root\rtl\axi_dma_master.sv",
    "$root\rtl\crypto_engine.sv",
    "$root\tb\tb_crypto_engine.sv"
))
