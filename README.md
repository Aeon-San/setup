# setup

One-click setup script for a fresh **Ubuntu** machine. It installs the latest versions of common dev tools.

## Quick start

One command (installs `curl` first, since fresh Ubuntu Desktop may not have it):

```bash
sudo apt update && sudo apt install -y curl && curl -fsSL https://raw.githubusercontent.com/Aeon-San/setup/main/setup.sh | bash
```

Already have `curl`? Just run:

```bash
curl -fsSL https://raw.githubusercontent.com/Aeon-San/setup/main/setup.sh | bash
```

Have `wget` but not `curl`?

```bash
wget -qO- https://raw.githubusercontent.com/Aeon-San/setup/main/setup.sh | bash
```

Prefer to read the script first?

```bash
curl -fsSL https://raw.githubusercontent.com/Aeon-San/setup/main/setup.sh -o setup.sh
less setup.sh
bash setup.sh
```

After it finishes, open a new terminal (or run `source ~/.bashrc`) so `nvm`, `bun` and `uv` are on your PATH.

## What gets installed

| Category | Tools |
|---|---|
| CLI basics | curl, wget, git, build-essential, unzip, zip, jq, htop, tree, ripgrep, fzf, tmux, nano, neofetch |
| JavaScript | nvm, Node.js, npm, pnpm, Bun, TypeScript, tsx |
| Python | python3, pip, venv, pipx, uv |
| Databases | SQLite, PostgreSQL, Redis |

## Notes

- Tested for Ubuntu only. It needs `sudo` access.
- Safe to re-run. Running it again updates everything to the newest release.
- Node.js uses the latest release by default. For LTS, change `NODE_CHANNEL="node"` to `NODE_CHANNEL="--lts"` at the top of `setup.sh`.
- PostgreSQL and Redis come from their official repos to get the newest versions.
- If a step fails, the script continues and lists the failed steps at the end.

## License

MIT