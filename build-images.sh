#!/usr/bin/env bash
# build-images.sh - build the 6 BookNook images, ONE AT A TIME (small laptop, little RAM).
# Usage: ./build-images.sh            (all six)      ./build-images.sh stats-go nginx   (some)
set -euo pipefail
cd "$(dirname "$0")"
services=${*:-stats-go insights-python nginx orders-dotnet catalog-java frontend}
for s in $services; do
  echo "=== building booknook/$s:1.0"
  docker build -t "booknook/$s:1.0" "$s/"      # tag name must match what run-manual.sh uses
done
docker image ls 'booknook/*'
