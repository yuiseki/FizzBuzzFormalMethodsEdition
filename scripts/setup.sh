#!/usr/bin/env bash
# Install the pinned toolchains (scripts/toolchain.env) into .tools/.
# Requirements on the host: curl or gh, unzip, tar, Java >= 17, rustup, elan.
# Idempotent: tools already present are not downloaded again.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/toolchain.env"
T="$ROOT/.tools"; DL="$T/dl"; mkdir -p "$DL" "$T/bin"
export RUSTUP_HOME="${RUSTUP_HOME:-$(rustup show home)}"

fetch() { # repo tag asset
  local repo="$1" tag="$2" asset="$3"
  [ -s "$DL/$asset" ] && return 0
  echo "downloading $repo $tag $asset"
  curl -fsSL --retry 3 -o "$DL/$asset" "https://github.com/$repo/releases/download/$tag/$asset"
}

need() { command -v "$1" >/dev/null || { echo "setup: '$1' is required"; exit 1; }; }
need curl; need unzip; need tar; need java; need rustup; need elan

# Rust toolchains: reference implementation, Charon, Verus, Kani.
for tc in "$RUST_STABLE" "$VERUS_RUST"; do rustup toolchain install "$tc" --profile minimal; done
rustup component add rustfmt clippy --toolchain "$RUST_STABLE"
rustup toolchain install "$CHARON_RUST" --profile minimal -c rustc-dev,llvm-tools,rust-src,miri
rustup toolchain install "$KANI_RUST" --profile minimal -c rustc-dev,llvm-tools,rust-src

# Aeneas (bundles Charon).
if [ ! -x "$T/aeneas/aeneas" ]; then
  fetch AeneasVerif/aeneas "$AENEAS_TAG" aeneas-linux-x86_64.tar.gz
  mkdir -p "$T/aeneas"; tar xzf "$DL/aeneas-linux-x86_64.tar.gz" -C "$T/aeneas"
fi

# Verus.
if [ ! -x "$T/verus/verus-x86-linux/verus" ]; then
  fetch verus-lang/verus "$VERUS_TAG" "verus-$VERUS_VERSION-x86-linux.zip"
  mkdir -p "$T/verus"; unzip -q -o "$DL/verus-$VERUS_VERSION-x86-linux.zip" -d "$T/verus"
fi

# Kani: cargo-kani from crates.io, plus the matching release bundle.
if [ ! -x "$T/kani-cli/bin/cargo-kani" ]; then
  cargo +"$RUST_STABLE" install --locked kani-verifier --version "$KANI_VERSION" --root "$T/kani-cli"
fi
if [ ! -d "$T/kani-home/kani-$KANI_VERSION" ]; then
  fetch model-checking/kani "kani-$KANI_VERSION" "kani-$KANI_VERSION-x86_64-unknown-linux-gnu.tar.gz"
  KANI_HOME="$T/kani-home" "$T/kani-cli/bin/cargo-kani" setup \
    --use-local-bundle "$DL/kani-$KANI_VERSION-x86_64-unknown-linux-gnu.tar.gz"
fi

# Quint, Apalache, TLC.
if [ ! -x "$T/bin/quint" ]; then
  fetch informalsystems/quint "$QUINT_VERSION" quint-linux-amd64
  install -m 755 "$DL/quint-linux-amd64" "$T/bin/quint"
fi
if [ ! -d "$T/apalache/apalache-${APALACHE_VERSION#v}" ]; then
  fetch apalache-mc/apalache "$APALACHE_VERSION" "apalache-${APALACHE_VERSION#v}.tgz"
  mkdir -p "$T/apalache"; tar xzf "$DL/apalache-${APALACHE_VERSION#v}.tgz" -C "$T/apalache"
fi
if [ ! -s "$T/bin/tla2tools.jar" ]; then
  fetch tlaplus/tlaplus "$TLA_TOOLS_VERSION" tla2tools.jar
  cp "$DL/tla2tools.jar" "$T/bin/tla2tools.jar"
fi

# Quint fetches its Rust evaluator and Apalache from the GitHub API on first
# use; an unauthenticated CI runner is rate limited (HTTP 403) and the check
# then fails for reasons unrelated to the model. Pre-place both, pinned, in
# Quint's cache directory so that no verification step needs the network.
QC="$HOME/.quint"
if [ ! -x "$QC/rust-evaluator-$QUINT_EVALUATOR_VERSION/quint_evaluator" ]; then
  fetch informalsystems/quint "evaluator/$QUINT_EVALUATOR_VERSION" quint_evaluator-x86_64-unknown-linux-gnu.tar.gz
  mkdir -p "$QC/rust-evaluator-$QUINT_EVALUATOR_VERSION"
  tar xzf "$DL/quint_evaluator-x86_64-unknown-linux-gnu.tar.gz" -C "$QC/rust-evaluator-$QUINT_EVALUATOR_VERSION"
fi
if [ ! -d "$QC/apalache-dist-${APALACHE_VERSION#v}/apalache" ]; then
  mkdir -p "$QC/apalache-dist-${APALACHE_VERSION#v}"
  cp -r "$T/apalache/apalache-${APALACHE_VERSION#v}" "$QC/apalache-dist-${APALACHE_VERSION#v}/apalache"
fi

# cargo-mutants.
if [ ! -x "$T/bin/cargo-mutants" ]; then
  fetch sourcefrog/cargo-mutants "$CARGO_MUTANTS_VERSION" cargo-mutants-x86_64-unknown-linux-gnu.tar.gz
  tar xzf "$DL/cargo-mutants-x86_64-unknown-linux-gnu.tar.gz" -C "$T/bin"
fi

# Lean: toolchain from lean-toolchain, dependencies from lake-manifest.json,
# prebuilt Mathlib and Aeneas artifacts.
cd "$ROOT"
lake exe cache get
echo "setup: done"
