#!/usr/bin/env bash
set -euo pipefail

REPO_URL="${AI_NATIVE_PM_REPO:-https://github.com/feixiao/ai-native-pm.git}"
REF="${AI_NATIVE_PM_REF:-main}"

err() {
  echo "❌ $*" >&2
  exit 1
}

# 1. Verify Node.js >= 18
if ! command -v node >/dev/null 2>&1; then
  err "需要 Node.js (>= 18.0.0)，请先安装 Node.js: https://nodejs.org/"
fi

NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)"
if [ "$NODE_MAJOR" -lt 18 ]; then
  err "当前 Node.js 版本为 $(node -v)，需要 >= 18.0.0"
fi

# 2. Fetch repository into an isolated temp directory (never changes caller's cwd)
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ai-native-pm.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

fetch_source() {
  if command -v git >/dev/null 2>&1; then
    if git clone --depth 1 --branch "$REF" --quiet "$REPO_URL" "$TMP_DIR" 2>/dev/null; then
      return 0
    fi
    # Fallback when REF is a commit SHA
    rm -rf "$TMP_DIR"
    mkdir -p "$TMP_DIR"
    if git -C "$TMP_DIR" init -q \
      && git -C "$TMP_DIR" fetch --depth 1 --quiet "$REPO_URL" "$REF" 2>/dev/null \
      && git -C "$TMP_DIR" checkout -q FETCH_HEAD 2>/dev/null; then
      return 0
    fi
  fi

  # Fallback to GitHub archive tarball when git is unavailable
  if command -v curl >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
    case "$REPO_URL" in
      https://github.com/*)
        local base="${REPO_URL%.git}"
        curl -fsSL "${base}/archive/${REF}.tar.gz" | tar -xz -C "$TMP_DIR" --strip-components=1
        return 0
        ;;
    esac
  fi

  err "无法拉取仓库 ${REPO_URL}（分支 ${REF}），请确认已安装 git 或 curl/tar 且网络可达。"
}

fetch_source

CLI_ENTRY="${TMP_DIR}/cli/bin/cli.mjs"
if [ ! -f "$CLI_ENTRY" ]; then
  err "未在仓库中找到 CLI 入口: ${CLI_ENTRY}"
fi

# 3. Dispatch arguments to ai-native-pm CLI
# - No args: default to `add --all`
# - Known subcommand or help/version flag: forward verbatim
# - Flags/skill names (e.g. `-g`, `--all -g`, `pm-prd-copilot`): prepend `add`
if [ "$#" -eq 0 ]; then
  node "$CLI_ENTRY" add --all
  exit $?
fi

case "$1" in
  add|install|list|ls|info|update|upgrade|--help|-h|--version|-v)
    node "$CLI_ENTRY" "$@"
    ;;
  *)
    node "$CLI_ENTRY" add "$@"
    ;;
esac
