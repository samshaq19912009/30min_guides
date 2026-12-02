#!/bin/bash
# 运行单元测试。只装了 Command Line Tools（没装 Xcode）时，SwiftPM 找不到 Swift Testing，
# 这里自动补上它的路径。
set -euo pipefail
cd "$(dirname "$0")"

CLT="/Library/Developer/CommandLineTools/Library/Developer"
if [[ "$(xcode-select -p)" == /Library/Developer/CommandLineTools* && -d "$CLT/Frameworks/Testing.framework" ]]; then
    exec swift test \
        -Xswiftc -F -Xswiftc "$CLT/Frameworks" \
        -Xlinker -rpath -Xlinker "$CLT/Frameworks" \
        -Xlinker -rpath -Xlinker "$CLT/usr/lib" \
        "$@"
fi
exec swift test "$@"
