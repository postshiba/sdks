#!/usr/bin/env bash
# Install the toolchains and dependencies for every PostShiba SDK on Ubuntu.
# Safe to rerun: finished steps are skipped until their inputs change.
#
#   .cursor/install.sh            # every package
#   .cursor/install.sh go ruby    # only these packages
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
home="${POSTSHIBA_SDKS_HOME:-$HOME/.local/share/postshiba-sdks}"
bin="$home/bin"
shim_dir=/usr/local/bin

# Pinned toolchains. Rust stays on the release packages/laravel-rust was
# linted with, so a new clippy cannot break `cargo clippy -- -D warnings`.
rust_version=1.100.1
ruby_version=3.4.13
dart_version=3.14.5
otp_version=28.5.0.11
elixir_version=1.19.7-otp-28
blood_version=0.0.19
node_version=24.24.0
go_version=1.27.5
ruff_version=0.17.8

case "$(uname -m)" in
  x86_64)
    arch=x64 go_arch=amd64 blood_arch=x86_64 otp_dir=ubuntu-24.04
    ruby_sha=8e750fa27c5a8c6522a29e77b09f51dbde1853871d6e79d7f9b92419f1c6924b
    dart_sha=a3adc63537fd9b84a3cc53bd3efff002f9360afb73ca9da6c43e1295e1b1051c
    otp_sha=711a63b88b2d8732613e3cba3a679de798eec8c77f3fee09258bb5a7119f9d37
    blood_sha=1ed9c1a22f26a5de04901a0cd2ac4e5dc86fc74dc1151231d30cc01f88a1b9c8
    node_sha=e18f625c59096773a08eabc889e41a9b44a265478ca3ad36441b66f8216dde17
    go_sha=174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91
    ;;
  aarch64 | arm64)
    arch=arm64 go_arch=arm64 blood_arch=arm64 otp_dir=arm64/ubuntu-24.04
    ruby_sha=fc033bb219333b504fb12d9f9e92bc51408efeb8e9e10acd7592dd3e6c5509a1
    dart_sha=7558b59d3e4c1155a18227a57cbeef7d03169037cb56c08a7e09dca0b80bf8f5
    otp_sha=0f289b79ad5b73fb206107a0826b1447011412198ae663180625b7683380ec6d
    blood_sha=248d179c4d42c238a05ab8508b5de2c9ee32782290532274e8056393e46d1e90
    node_sha=1d72b6c0f94bed300f455af7a57c373b1b899cf6768c51176b336a200db5de31
    go_sha=6646f0fca41f88090aef3ebbfc2b93a80b33c329f16f8a140302809eea0ebbdb
    ;;
  *)
    echo "unsupported architecture: $(uname -m)" >&2
    exit 1
    ;;
esac
elixir_sha=3e76be45d819bc65f238c308ad29bcc91e06effeb6508a92f57dd65f48371e5c

# Slowest first, so the long builds overlap with everything else.
all=(laravel-rust rust elixir java blood dotnet ruby trigger convex inngest node cli php wordpress python dart go skills)
selected=("$@")
[[ ${#selected[@]} -gt 0 ]] || selected=("${all[@]}")
for pkg in "${selected[@]}"; do
  if [[ " ${all[*]} " != *" $pkg "* ]]; then
    echo "unknown package: $pkg (choose from ${all[*]})" >&2
    exit 2
  fi
done

wants() {
  local pkg
  for pkg in "$@"; do
    [[ " ${selected[*]} " == *" $pkg "* ]] && return 0
  done
  return 1
}

as_root() {
  if [[ "$(id -u)" -eq 0 ]]; then "$@"; else sudo -n "$@"; fi
}

mkdir -p "$home" "$bin" "$home/logs"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Background jobs. Each writes its own log, printed only on failure.
job_pids=()
job_names=()
spawn() {
  local name="$1"
  shift
  (
    trap - EXIT
    set -e
    start=$SECONDS
    "$@" </dev/null
    echo "ok $name ($((SECONDS - start))s)" >&3
  ) 3>&1 >"$home/logs/$name.log" 2>&1 &
  job_pids+=("$!")
  job_names+=("$name")
}
wait_jobs() {
  local i failed=0
  for i in "${!job_pids[@]}"; do
    if ! wait "${job_pids[$i]}"; then
      echo "fail ${job_names[$i]}" >&2
      tail -n 60 "$home/logs/${job_names[$i]}.log" >&2
      failed=1
    fi
  done
  job_pids=()
  job_names=()
  return "$failed"
}

# fetch DIR URL SHA256 [strip]: unpack a verified archive into DIR once.
fetch() {
  local dir="$1" url="$2" sha="$3" strip="${4:-0}"
  [[ -f "$dir/.installed" ]] && return 0
  local tmp
  tmp="$(mktemp -d "$work/dl.XXXXXX")"
  curl -fsSL --retry 4 --retry-delay 2 -o "$tmp/archive" "$url"
  echo "$sha  $tmp/archive" | sha256sum -c --quiet -
  rm -rf "${dir:?}"
  mkdir -p "$dir"
  case "$url" in
    *.zip)
      unzip -q "$tmp/archive" -d "$tmp/out"
      rmdir "$dir"
      if [[ "$strip" == 1 ]]; then mv "$tmp"/out/* "$dir"; else mv "$tmp/out" "$dir"; fi
      ;;
    *) tar -xf "$tmp/archive" -C "$dir" --strip-components="$strip" ;;
  esac
  rm -rf "$tmp"
  touch "$dir/.installed"
}

link() {
  local f
  for f in "$@"; do ln -sfn "$f" "$bin/$(basename "$f")"; done
}

# The PATH without our own shims, to see what the machine already has.
system_which() {
  local d
  local IFS=:
  for d in $PATH; do
    [[ "$d" == "$bin" || "$d" == "$root/packages/python/.venv/bin" ]] && continue
    if [[ -x "$d/$1" && ! -d "$d/$1" ]]; then
      grep -qs 'postshiba-sdks shim' "$d/$1" && continue
      echo "$d/$1"
      return 0
    fi
  done
  return 1
}

# ---- System packages -------------------------------------------------------

apt_pkgs=(build-essential curl unzip xz-utils ca-certificates git)
wants python && apt_pkgs+=(python3 python3-venv)
wants php wordpress && apt_pkgs+=(php-cli php-xml php-mbstring php-curl php-zip composer)
wants blood && apt_pkgs+=(clang)
wants ruby && apt_pkgs+=(libyaml-0-2)
wants elixir && apt_pkgs+=(libncurses6)
if wants java && ! javac -version 2>&1 | grep -Eq 'javac (1[7-9]|[2-9][0-9])'; then
  apt_pkgs+=(openjdk-21-jdk-headless)
fi
if wants dotnet && ! { dotnet --list-sdks 2>/dev/null | grep -q . &&
  dotnet --list-runtimes 2>/dev/null | grep -q '^Microsoft.NETCore.App 8\.'; }; then
  apt_pkgs+=(dotnet-sdk-8.0)
fi

missing_apt=()
for p in "${apt_pkgs[@]}"; do
  dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed' || missing_apt+=("$p")
done

install_apt() {
  [[ ${#missing_apt[@]} -eq 0 ]] && return 0
  local apt=(env DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=300 -qq -y)
  as_root "${apt[@]}" update
  as_root "${apt[@]}" install --no-install-recommends "${missing_apt[@]}"
}

# ---- Toolchains ------------------------------------------------------------

install_node() {
  local node major=0
  if node="$(system_which node)" && system_which npm >/dev/null && [[ ! -d "$home/node-$node_version" ]]; then
    major="$("$node" -p 'process.versions.node.split(".")[0]')"
  fi
  [[ "$major" -ge 20 ]] && return 0
  fetch "$home/node-$node_version" "https://nodejs.org/dist/v$node_version/node-v$node_version-linux-$arch.tar.xz" "$node_sha" 1
  link "$home/node-$node_version/bin/"{node,npm,npx}
}

install_go() {
  if system_which go >/dev/null && [[ ! -d "$home/go-$go_version" ]]; then return 0; fi
  fetch "$home/go-$go_version" "https://go.dev/dl/go$go_version.linux-$go_arch.tar.gz" "$go_sha" 1
  link "$home/go-$go_version/bin/"{go,gofmt}
}

cargo_bin="${CARGO_HOME:-$HOME/.cargo}/bin"
install_rust() {
  export PATH="$PATH:$cargo_bin"
  if ! command -v rustup >/dev/null; then
    curl -fsSL --retry 4 https://sh.rustup.rs -o "$work/rustup-init.sh"
    sh "$work/rustup-init.sh" -y --no-modify-path --profile minimal --default-toolchain none
  fi
  if ! rustup component list --installed --toolchain "$rust_version" 2>/dev/null | grep -q '^clippy' ||
    ! rustup component list --installed --toolchain "$rust_version" 2>/dev/null | grep -q '^rustfmt'; then
    rustup toolchain install "$rust_version" --profile minimal -c rustfmt -c clippy --no-self-update
  fi
  # Scoped to this checkout, so other repositories keep their default Rust.
  rustup override set "$rust_version" --path "$root"
  if ! PATH="${PATH%":$cargo_bin"}" system_which cargo >/dev/null; then
    link "$cargo_bin"/{cargo,rustc,rustup,rustfmt,cargo-clippy,cargo-fmt}
  fi
}

ruby_dir="/opt/hostedtoolcache/Ruby/$ruby_version/$arch"
install_ruby() {
  # These prebuilt Rubies only run from the prefix they were built for.
  if [[ ! -f "$ruby_dir/.installed" ]]; then
    as_root mkdir -p "$ruby_dir"
    as_root chown -R "$(id -u):$(id -g)" "/opt/hostedtoolcache/Ruby/$ruby_version"
    fetch "$ruby_dir" "https://github.com/ruby/ruby-builder/releases/download/ruby-$ruby_version/ruby-$ruby_version-ubuntu-24.04-$arch.tar.gz" "$ruby_sha" 1
  fi
  link "$ruby_dir/bin/"{ruby,gem,bundle,bundler}
}

install_dart() {
  fetch "$home/dart-$dart_version" "https://storage.googleapis.com/dart-archive/channels/stable/release/$dart_version/sdk/dartsdk-linux-$arch-release.zip" "$dart_sha" 1
  link "$home/dart-$dart_version/bin/dart"
  "$bin/dart" --disable-analytics >/dev/null 2>&1 || true
}

install_elixir() {
  local otp="$home/otp-$otp_version" ex="$home/elixir-$elixir_version"
  if [[ ! -f "$otp/.configured" ]]; then
    fetch "$otp" "https://builds.hex.pm/builds/otp/$otp_dir/OTP-$otp_version.tar.gz" "$otp_sha" 1
    (cd "$otp" && ./Install -minimal "$otp")
    touch "$otp/.configured"
  fi
  fetch "$ex" "https://builds.hex.pm/builds/elixir/v$elixir_version.zip" "$elixir_sha"
  link "$otp/bin/"{erl,erlc,escript} "$ex/bin/"{elixir,elixirc,iex,mix}
}

install_blood() {
  fetch "$home/blood-$blood_version" "https://github.com/anomalyco/blood/releases/download/v$blood_version/blood-$blood_version-linux-$blood_arch.tar.gz" "$blood_sha"
  link "$home/blood-$blood_version/blood"
}

echo "==> toolchains"
# Downloads need curl, unzip and xz, so only overlap apt when those exist.
if command -v curl >/dev/null && command -v unzip >/dev/null && command -v xz >/dev/null; then
  spawn apt install_apt
else
  install_apt
fi
wants cli node convex inngest trigger && spawn node-toolchain install_node
wants go && spawn go-toolchain install_go
wants rust laravel-rust && spawn rust-toolchain install_rust
wants ruby && spawn ruby-toolchain install_ruby
wants dart && spawn dart-toolchain install_dart
wants elixir && spawn elixir-toolchain install_elixir
wants blood && spawn blood-toolchain install_blood
wait_jobs

# ---- Environment -----------------------------------------------------------

venv="$root/packages/python/.venv"
extra_path="$venv/bin:$bin"
[[ -x "$cargo_bin/cargo" ]] && extra_path="$extra_path:$cargo_bin"

rust_env=""
if PATH="$PATH:$cargo_bin" rustup toolchain list 2>/dev/null | grep -q "^$rust_version-"; then
  rust_env="export RUSTUP_TOOLCHAIN=$rust_version"
fi

cat >"$home/env" <<EOF
case ":\$PATH:" in
  *":$extra_path:"*) ;;
  *) PATH="$extra_path:\$PATH"; export PATH ;;
esac
$rust_env
export MIX_HOME="$home/mix" HEX_HOME="$home/hex"
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
unset GEM_HOME GEM_PATH BUNDLE_PATH BUNDLE_APP_CONFIG BUNDLE_GEMFILE BUNDLE_DEPLOYMENT BUNDLE_FROZEN BUNDLE_WITHOUT
EOF
# shellcheck source=/dev/null
. "$home/env"

# Let plain commands such as `script/test` find these toolchains too. Inside
# this checkout a shim runs our toolchain. Elsewhere it defers to the next
# command on PATH, and falls back to ours only when there is none.
write_shim() {
  local name="$1" target="$2" fallback="$3" file="$shim_dir/$1"
  if [[ -e "$file" || -L "$file" ]] && ! grep -qs 'postshiba-sdks shim' "$file"; then
    return 0
  fi
  cat >"$work/shim" <<EOF
#!/bin/sh
# postshiba-sdks shim, written by $root/.cursor/install.sh
ours() {
  . "$home/env"
  exec "$target" "\$@"
}
case "\$(pwd -P)/" in
  "$root"/*) [ -x "$target" ] && ours "\$@" ;;
esac
IFS=:
for d in \$PATH; do
  [ "\$d" = "$shim_dir" ] && continue
  [ -x "\$d/$name" ] && [ ! -d "\$d/$name" ] && { unset IFS; exec "\$d/$name" "\$@"; }
done
unset IFS
$fallback
EOF
  cmp -s "$work/shim" "$file" || as_root install -m 0755 "$work/shim" "$file"
}

for f in "$bin"/*; do
  [[ -e "$f" ]] && write_shim "$(basename "$f")" "$f" 'ours "$@"'
done
if wants python; then
  write_shim python3 "$venv/bin/python3" 'echo "python3: command not found" >&2; exit 127'
fi

# ---- Dependencies ----------------------------------------------------------

# once STAMP "INPUTS" CMD...: run CMD unless STAMP already records these inputs.
once() {
  local stamp="$1" inputs="$2" sum
  shift 2
  # shellcheck disable=SC2086
  sum="$( { echo "$inputs"; cat $inputs 2>/dev/null || true; } | sha256sum | cut -d' ' -f1)"
  [[ -f "$stamp" && "$(cat "$stamp")" == "$sum" ]] && return 0
  rm -f "$stamp"
  "$@"
  mkdir -p "$(dirname "$stamp")"
  echo "$sum" >"$stamp"
}

deps_npm() {
  once node_modules/.sdks-stamp "package.json package-lock.json" \
    npm ci --no-audit --no-fund --loglevel=error
}

deps_python() {
  [[ -x .venv/bin/python ]] || "$(system_which python3)" -m venv .venv
  once .venv/.sdks-stamp "pyproject.toml ruff==$ruff_version" \
    .venv/bin/python -m pip install -q --disable-pip-version-check -e '.[dev]' "ruff==$ruff_version"
}

deps_composer() {
  once vendor/.sdks-stamp "composer.json" \
    composer install --no-interaction --no-progress --quiet
}

deps_ruby() {
  local bundler
  bundler="$(awk '/BUNDLED WITH/ { getline; print $1 }' Gemfile.lock)"
  gem list -i bundler -v "$bundler" >/dev/null || gem install bundler -v "$bundler" --no-document
  bundle config set --local path vendor/bundle
  bundle check >/dev/null 2>&1 || BUNDLE_FROZEN=true bundle install --quiet
}

deps_go() {
  go build -o /dev/null ./...
  go test -c -o /dev/null ./...
}

deps_java() {
  local mvn=(./mvnw -q -B -U)
  # Maven Central sometimes drops connections from cloud VMs. Retries go
  # through Google's mirror, under the same id so later builds reuse the files.
  if [[ "${attempt:-1}" -gt 1 && ! -f "$HOME/.m2/settings.xml" ]]; then
    cat >"$work/settings.xml" <<'XML'
<settings><mirrors><mirror>
  <id>central</id><mirrorOf>central</mirrorOf>
  <url>https://maven-central.storage-download.googleapis.com/maven2/</url>
</mirror></mirrors></settings>
XML
    mvn+=(-s "$work/settings.xml")
  fi
  # Maven resolves its test runner only when tests run, so run them once.
  once target/.sdks-stamp "pom.xml" "${mvn[@]}" package
  "${mvn[@]}" test-compile
}

deps_rust() {
  cargo fetch --locked --quiet --target "$(rustc -vV | sed -n "s/^host: //p")"
  cargo test --locked --no-run --quiet
}

deps_dotnet() {
  dotnet build --nologo -v quiet -nodeReuse:false -p:UseSharedCompilation=false
}

deps_elixir() {
  export MIX_ENV=test
  mix local.hex --force --if-missing
  mix local.rebar --force --if-missing
  mix deps.get --check-locked
  mix compile
}

deps_dart() {
  dart pub get
}

deps_blood() {
  blood pkg fetch
  blood check
}

deps_for() {
  cd "$root/packages/$1"
  case "$1" in
    cli | node | convex | inngest | trigger) deps_npm ;;
    php | wordpress) deps_composer ;;
    rust | laravel-rust) deps_rust ;;
    skills) ;;
    *) "deps_$1" ;;
  esac
}

echo "==> dependencies"
# Package registries fail now and then, so retry each package with backoff.
deps_with_retry() {
  local attempt status
  for attempt in 1 2 3; do
    set +e
    (set -e; deps_for "$1")
    status=$?
    set -e
    [[ $status -eq 0 ]] && return 0
    [[ $attempt -lt 3 ]] || return "$status"
    echo "retrying $1"
    sleep $((attempt * 5))
  done
}

for pkg in "${selected[@]}"; do
  spawn "$pkg" deps_with_retry "$pkg"
done
wait_jobs

echo "PostShiba SDKs ready. Run: script/check [build|test|lint|all] [package...]"
