#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 [--dry-run]"
  echo "  --dry-run  ホーム配下を変更せず、行う操作だけを表示する"
}

DRY_RUN=false
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=true ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; exit 1 ;;
  esac
done

CONFIG_ROOT="$(cd "$(dirname "$0")/../config" && pwd)"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BACKUP_BASE="$SCRIPT_DIR/backup/$(date +%Y%m%d%H%M%S)"

shopt -s dotglob nullglob

# ホーム配下を変える操作はすべてここを通し、--dry-run では表示だけにする。
run() {
  if [ "$DRY_RUN" = true ]; then
    echo "[dry-run] $*"
  else
    "$@"
  fi
}

path_exists() {
  local path="$1"
  [ -e "$path" ] || [ -L "$path" ]
}

is_system_entry() {
  local name="$1"
  [[ "$name" == .system* ]]
}

# 既存のファイル・ディレクトリ・リンクを、中身ごとバックアップ先へ移す。
backup_path() {
  local dest="$1"
  local backup_dir="$2"
  local name="$3"

  echo "Backing up existing $dest to $backup_dir"
  run mkdir -p "$backup_dir"
  run mv "$dest" "$backup_dir/$name.$(date +%Y%m%d%H%M%S)"
}

# dest を src へのシンボリックリンクにする。既に正しければ何もしない。
link_path() {
  local src="$1"
  local dest="$2"
  local backup_dir="$3"

  if [ ! -e "$src" ]; then
    echo "Warning: Source does not exist: $src (skipping)"
    return 0
  fi

  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
    echo "Already linked: $dest -> $src"
    return 0
  fi

  if path_exists "$dest"; then
    backup_path "$dest" "$backup_dir" "$(basename "$dest")"
  fi
  run ln -s "$src" "$dest"
  echo "Linked $dest -> $src"
}

# config/<target_dir>/<name> を ~/<target_dir>/<name> にリンクする
link_file() {
  local target_dir="$1"
  local name="$2"
  link_path "$CONFIG_ROOT/$target_dir/$name" "$HOME/$target_dir/$name" "$BACKUP_BASE/$target_dir"
}

# config/<name> を ~/<target_dir>/<name> にリンクする
link_root_file() {
  local target_dir="$1"
  local name="$2"
  link_path "$CONFIG_ROOT/$name" "$HOME/$target_dir/$name" "$BACKUP_BASE/$target_dir"
}

ensure_directory() {
  local dir="$1"
  local backup_dir="$2"

  if [ -L "$dir" ] && [[ "$(readlink "$dir")" == "$CONFIG_ROOT/"* ]]; then
    echo "Replacing repo-managed symlink with directory: $dir"
    run rm "$dir"
  elif [ -L "$dir" ] || { [ -e "$dir" ] && [ ! -d "$dir" ]; }; then
    backup_path "$dir" "$backup_dir" "$(basename "$dir")"
  fi

  run mkdir -p "$dir"
}

# config/<tool_dir>/<entry_name>/ の中身を 1 つずつ ~/<tool_dir>/<entry_name>/ にリンクする
link_entries() {
  local tool_dir="$1"
  local entry_name="$2"
  local repo_entry_dir="$CONFIG_ROOT/$tool_dir/$entry_name"
  local home_entry_dir="$HOME/$tool_dir/$entry_name"
  local backup_dir="$BACKUP_BASE/$tool_dir"
  local src
  local dest
  local name

  if [ ! -d "$repo_entry_dir" ]; then
    echo "Warning: Entry directory does not exist: $repo_entry_dir (skipping)"
    return 0
  fi

  ensure_directory "$home_entry_dir" "$backup_dir"

  for dest in "$home_entry_dir"/*; do
    [ -L "$dest" ] || continue

    name="$(basename "$dest")"
    is_system_entry "$name" && continue

    case "$(readlink "$dest")" in
      "$repo_entry_dir"/*)
        if [ ! -e "$repo_entry_dir/$name" ] || [ "$(readlink "$dest")" != "$repo_entry_dir/$name" ]; then
          run rm "$dest"
          echo "Removed stale $entry_name link: $dest"
        fi
        ;;
    esac
  done

  for src in "$repo_entry_dir"/*; do
    name="$(basename "$src")"
    is_system_entry "$name" && continue
    link_path "$src" "$home_entry_dir/$name" "$backup_dir/$entry_name"
  done
}

setup_home_dir() {
  local dir="$1"
  echo "Setting up $dir..."
  run mkdir -p "$HOME/$dir"
}

setup_home_dir ".claude"
link_entries ".claude" "agents"
link_entries ".claude" "rules"
link_entries ".claude" "scripts"
link_file ".claude" "settings.json"
link_root_file ".claude" "CLAUDE.md"
echo ""

setup_home_dir ".cursor"
link_entries ".cursor" "agents"
link_entries ".cursor" "rules"
link_entries ".cursor" "scripts"
link_file ".cursor" "hooks"
link_file ".cursor" "mcp.json"
link_file ".cursor" "hooks.json"
echo ""

setup_home_dir ".codex"
link_entries ".codex" "agents"
link_file ".codex" "hooks.json"
link_root_file ".codex" "AGENTS.md"
echo ""

setup_home_dir ".config/ai-manifest"
link_path "$CONFIG_ROOT/.env" "$HOME/.config/ai-manifest/.env" "$BACKUP_BASE/.config/ai-manifest"
echo ""
