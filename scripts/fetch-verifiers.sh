#!/bin/sh
# Check out every measured verifier at the exact commit used in the reports.
set -e
mkdir -p vendor
cd vendor

fetch() {
  name="$1"; url="$2"; commit="$3"
  if [ -d "$name/.git" ]; then
    echo "== $name: already present"
  else
    echo "== $name: cloning"
    git clone --quiet "$url" "$name"
  fi
  git -C "$name" fetch --quiet --all
  git -C "$name" checkout --quiet "$commit"
  echo "   $name -> $(git -C "$name" rev-parse --short HEAD)"
}

fetch ethfalcon          https://github.com/ZKNoxHQ/ETHFALCON.git              70ba38a006fd
fetch ethdilithium       https://github.com/ZKNoxHQ/ETHDILITHIUM.git           f04d3ed5d927
fetch fireblocks-mldsa   https://github.com/fireblocks-labs/evm-ml-dsa-verifier.git cca262b537a5
fetch lean-sphincs       https://github.com/ethereum/lean-sphincs              a6d1db60a255
fetch pq-multisig-slhdsa https://github.com/dallonby/pq-multisig-slhdsa        2fe14b18cb4c
fetch sphincs-minus      https://github.com/nconsigny/SPHINCS-                 041097ee0e1b

echo
echo "All verifiers checked out at pinned commits in vendor/."
