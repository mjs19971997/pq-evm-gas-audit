# Check out every measured verifier at the exact commit used in the reports.
$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force -Path vendor | Out-Null
Push-Location vendor

$targets = @(
  @{ name = "ethfalcon";          url = "https://github.com/ZKNoxHQ/ETHFALCON.git";                 commit = "70ba38a006fd" },
  @{ name = "ethdilithium";       url = "https://github.com/ZKNoxHQ/ETHDILITHIUM.git";              commit = "f04d3ed5d927" },
  @{ name = "fireblocks-mldsa";   url = "https://github.com/fireblocks-labs/evm-ml-dsa-verifier.git"; commit = "cca262b537a5" },
  @{ name = "lean-sphincs";       url = "https://github.com/ethereum/lean-sphincs";                 commit = "a6d1db60a255" },
  @{ name = "pq-multisig-slhdsa"; url = "https://github.com/dallonby/pq-multisig-slhdsa";           commit = "2fe14b18cb4c" },
  @{ name = "sphincs-minus";      url = "https://github.com/nconsigny/SPHINCS-";                    commit = "041097ee0e1b" }
)

foreach ($t in $targets) {
  if (Test-Path (Join-Path $t.name ".git")) {
    Write-Host "== $($t.name): already present"
  } else {
    Write-Host "== $($t.name): cloning"
    git clone --quiet $t.url $t.name
  }
  git -C $t.name fetch --quiet --all
  git -C $t.name checkout --quiet $t.commit
  $sha = git -C $t.name rev-parse --short HEAD
  Write-Host "   $($t.name) -> $sha"
}

Pop-Location
Write-Host ""
Write-Host "All verifiers checked out at pinned commits in vendor/."
