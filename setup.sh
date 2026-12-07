#!/usr/bin/env bash
# ==============================================================
#  dev-setup: one-click dev tools installer for Ubuntu
#  Installs / updates everything to the LATEST version.
#
#  Usage:  bash setup.sh
#     or:  sudo apt update && sudo apt install -y curl && \
#          curl -fsSL <raw-url>/setup.sh | bash
#     or:  wget -qO- <raw-url>/setup.sh | bash
#
#  Safe to re-run. Re-running updates everything to the newest release.
# ==============================================================

main() {
  # NOTE: no "set -u": nvm.sh is not compatible with it.
  set -o pipefail
  export DEBIAN_FRONTEND=noninteractive

  # Node channel: "node" = newest Node.js release. Use "--lts" for the LTS line.
  local NODE_CHANNEL="node"

  local GREEN="\033[0;32m" YELLOW="\033[1;33m" RED="\033[0;31m" BLUE="\033[0;34m" NC="\033[0m"
  FAILED=()

  log()  { echo -e "${BLUE}==>${NC} $*"; }
  ok()   { echo -e "${GREEN}[OK]${NC}   $*"; }
  warn() { echo -e "${YELLOW}[NOTE]${NC} $*"; }
  fail() { echo -e "${RED}[FAIL]${NC} $*"; FAILED+=("$*"); }
  have() { command -v "$1" >/dev/null 2>&1; }

  # ---------- Pre-checks ----------
  if [ -r /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    if [ "${ID:-}" != "ubuntu" ] && [[ "${ID_LIKE:-}" != *ubuntu* ]] && [[ "${ID_LIKE:-}" != *debian* ]]; then
      echo -e "${RED}This script is made for Ubuntu/Debian. Detected: ${PRETTY_NAME:-unknown}${NC}"
      return 1
    fi
  fi

  local SUDO=""
  if [ "$(id -u)" -ne 0 ]; then
    if have sudo; then
      SUDO="sudo"
      log "Asking for sudo access..."
      sudo -v || { echo -e "${RED}sudo access is required.${NC}"; return 1; }
    else
      echo -e "${RED}Run as root or install sudo first.${NC}"
      return 1
    fi
  fi

  # ---------- 0. Bootstrap: make sure curl (and friends) exist first ----------
  # Fresh Ubuntu Desktop may not ship curl. Everything below depends on it.
  log "Updating apt and making sure curl is installed..."
  $SUDO apt-get update -y >/dev/null 2>&1 || fail "apt update"
  if have curl; then
    ok "curl (already installed)"
  elif $SUDO apt-get install -y curl </dev/null >/dev/null 2>&1; then
    ok "curl"
  else
    echo -e "${RED}Could not install curl. Check your internet connection and run again.${NC}"
    return 1
  fi

  # ---------- 1. Base packages (latest from Ubuntu repos) ----------
  log "Installing base packages..."

  local APT_PKGS=(
    curl wget git build-essential unzip zip ca-certificates gnupg lsb-release
    jq htop tree ripgrep fzf tmux nano neofetch
    python3 python3-pip python3-venv pipx
    sqlite3
  )
  # 'apt-get install' on an installed package upgrades it to the newest available.
  local pkg
  for pkg in "${APT_PKGS[@]}"; do
    if $SUDO apt-get install -y "$pkg" </dev/null >/dev/null 2>&1; then ok "$pkg"; else fail "$pkg"; fi
  done

  # ---------- 2. PostgreSQL (latest, official PGDG repo) ----------
  log "Setting up PostgreSQL (official PGDG repo for the newest version)..."
  if $SUDO apt-get install -y postgresql-common </dev/null >/dev/null 2>&1 \
     && $SUDO /usr/share/postgresql-common/pgdg/apt.postgresql.org.sh -y </dev/null >/dev/null 2>&1 \
     && $SUDO apt-get install -y postgresql postgresql-contrib </dev/null >/dev/null 2>&1; then
    ok "postgresql"
  else
    fail "postgresql"
  fi

  # ---------- 3. Redis (latest, official Redis repo) ----------
  log "Setting up Redis (official repo for the newest version)..."
  if curl -fsSL https://packages.redis.io/gpg | $SUDO gpg --dearmor --yes -o /usr/share/keyrings/redis-archive-keyring.gpg \
     && echo "deb [signed-by=/usr/share/keyrings/redis-archive-keyring.gpg] https://packages.redis.io/deb $(lsb_release -cs) main" \
          | $SUDO tee /etc/apt/sources.list.d/redis.list >/dev/null \
     && $SUDO apt-get update -y </dev/null >/dev/null 2>&1 \
     && $SUDO apt-get install -y redis </dev/null >/dev/null 2>&1; then
    ok "redis"
  else
    fail "redis"
  fi

  # Start DB services (skipped if systemd is unavailable, e.g. WSL without systemd)
  $SUDO systemctl enable --now postgresql redis-server >/dev/null 2>&1 \
    || warn "Could not start postgresql/redis via systemctl. Start them manually if needed."

  # ---------- 4. nvm (latest) + Node.js (latest) ----------
  export NVM_DIR="$HOME/.nvm"
  local NVM_TAG
  NVM_TAG="$(curl -fsSL https://api.github.com/repos/nvm-sh/nvm/releases/latest 2>/dev/null | jq -r '.tag_name' 2>/dev/null)"
  if [ -z "$NVM_TAG" ] || [ "$NVM_TAG" = "null" ]; then NVM_TAG="v0.40.1"; fi

  log "Installing/updating nvm ($NVM_TAG)..."
  if curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_TAG}/install.sh" | PROFILE=/dev/null bash >/dev/null 2>&1; then
    ok "nvm $NVM_TAG"
  else
    fail "nvm"
  fi

  # Make sure nvm loads in future terminals
  if ! grep -q 'NVM_DIR' "$HOME/.bashrc" 2>/dev/null; then
    {
      echo ''
      echo 'export NVM_DIR="$HOME/.nvm"'
      echo '[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"'
      echo '[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"'
    } >> "$HOME/.bashrc"
  fi

  # shellcheck disable=SC1091
  [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"

  if [ -s "$NVM_DIR/nvm.sh" ]; then
    log "Installing latest Node.js..."
    if nvm install "$NODE_CHANNEL" --latest-npm </dev/null >/dev/null 2>&1 \
       && nvm alias default "$NODE_CHANNEL" >/dev/null 2>&1; then
      nvm use default >/dev/null 2>&1
      ok "node $(node -v)"
    else
      fail "node"
    fi
  else
    fail "nvm not loaded, skipping node"
  fi

  # ---------- 5. Global npm packages (@latest) ----------
  if have npm; then
    log "Installing/updating global npm packages to latest..."
    if npm install -g npm@latest pnpm@latest typescript@latest tsx@latest </dev/null >/dev/null 2>&1; then
      ok "npm, pnpm, typescript, tsx"
    else
      fail "global npm packages"
    fi
  else
    fail "npm not found, skipping pnpm/typescript/tsx"
  fi

  # ---------- 6. Bun (latest) ----------
  local BUN_BIN="$HOME/.bun/bin/bun"
  have bun && BUN_BIN="$(command -v bun)"
  if [ -x "$BUN_BIN" ]; then
    log "Updating Bun..."
    if "$BUN_BIN" upgrade </dev/null >/dev/null 2>&1; then ok "bun updated"; else ok "bun (already latest)"; fi
  else
    log "Installing Bun..."
    if curl -fsSL https://bun.sh/install | bash >/dev/null 2>&1; then ok "bun"; else fail "bun"; fi
  fi

  # ---------- 7. uv (latest) ----------
  local UV_BIN="$HOME/.local/bin/uv"
  have uv && UV_BIN="$(command -v uv)"
  if [ -x "$UV_BIN" ]; then
    log "Updating uv..."
    if "$UV_BIN" self update </dev/null >/dev/null 2>&1; then ok "uv updated"; else ok "uv (already latest)"; fi
  else
    log "Installing uv..."
    if curl -LsSf https://astral.sh/uv/install.sh | sh >/dev/null 2>&1; then ok "uv"; else fail "uv"; fi
  fi

  have pipx && pipx ensurepath >/dev/null 2>&1

  # ---------- Summary ----------
  echo
  log "Installed versions:"
  export PATH="$HOME/.bun/bin:$HOME/.local/bin:$PATH"
  local cmd
  for cmd in git curl node npm pnpm tsc tsx bun uv python3 pipx psql redis-server sqlite3 jq rg fzf tmux nano neofetch; do
    if have "$cmd"; then
      printf "  %-14s %s\n" "$cmd" "$("$cmd" --version 2>&1 | head -n1)"
    else
      printf "  %-14s %s\n" "$cmd" "not found"
    fi
  done

  echo
  if [ ${#FAILED[@]} -eq 0 ]; then
    echo -e "${GREEN}All done!${NC} Run ${YELLOW}source ~/.bashrc${NC} (or open a new terminal) to load nvm, bun and uv."
  else
    echo -e "${RED}Some steps failed:${NC}"
    local f
    for f in "${FAILED[@]}"; do echo "  - $f"; done
    echo "Check your internet connection and re-run the script, or install those manually."
    return 1
  fi
}

# The whole script is wrapped in main() so that "curl ... | bash" reads it fully
# before running (prevents installers from eating the rest of the script via stdin).
main "$@"