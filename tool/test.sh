#!/bin/sh
# Runs the automated tests (`flutter test`), also on a Mac without Xcode.
# Usage: tool/test.sh [flutter test arguments]
# The first run compiles OpenCV for macOS (about 10 minutes); later runs reuse it.
cd "$(dirname "$0")/.." || exit 1
export PATH="$PWD/tool/no_xcode:/opt/homebrew/bin:$HOME/development/flutter/bin:$PATH"
exec flutter test "$@"
