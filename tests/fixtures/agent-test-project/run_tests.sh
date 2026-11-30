#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
gcc -std=c11 -Wall -Wextra -Werror -o build/test_parser tests/test_parser.c src/parser.c
./build/test_parser
