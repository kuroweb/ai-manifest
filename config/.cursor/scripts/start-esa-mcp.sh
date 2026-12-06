#!/bin/bash

ENV_FILE="$HOME/.config/ai-manifest/.env"

if [ ! -f "$ENV_FILE" ]; then
  echo "Error: .env file not found in $ENV_FILE" >&2
  exit 1
fi

# .envファイルからトークンとチーム名を読み込む
source "$ENV_FILE"

for var in ESA_ACCESS_TOKEN ESA_TEAM_NAME; do
  if [ -z "${!var-}" ]; then
    echo "Error: $var is not set in $ENV_FILE" >&2
    exit 1
  fi
done

docker run --rm -i \
  -e ESA_ACCESS_TOKEN="$ESA_ACCESS_TOKEN" \
  -e ESA_TEAM_NAME="$ESA_TEAM_NAME" \
  ghcr.io/esaio/esa-mcp-server
