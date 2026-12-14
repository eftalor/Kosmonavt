#!/bin/zsh
# Quiet build/check wrapper for agents: full output to .build-log, prints errors/warnings and the tail.
cd "${0:A:h}/.."
"$@" > .build-log 2>&1; rc=$?
grep -E "(error|warning):" .build-log | grep -v -E "search path .* not found|Failed frontend|SwiftCompile normal|nonzero exit" | sed 's/\x1b\[[0-9;]*m//g' | sort -u | head -20
tail -2 .build-log | sed 's/\x1b\[[0-9;]*m//g'
exit $rc
