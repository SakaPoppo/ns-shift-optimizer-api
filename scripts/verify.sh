#!/usr/bin/env bash
set -o errexit
set -o nounset
set -o pipefail

cd "$(dirname "$0")/.."

image_tag="${VERIFY_IMAGE_TAG:-ns-shift-optimizer-api:verify}"

docker build -t "$image_tag" .
docker run --rm \
  -e ORTOOLS_NUM_SEARCH_WORKERS=2 \
  -e ORTOOLS_RANDOM_SEED=1 \
  -v "$PWD:/workspace" \
  -w /workspace \
  "$image_tag" \
  sh -c 'ruff check . && python -m pytest -p no:cacheprovider tests'
