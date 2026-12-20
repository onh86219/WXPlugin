#!/bin/sh
set -u

ok=0
warn=0
fail=0

pass() { printf '[OK]   %s\n' "$1"; ok=$((ok + 1)); }
warning() { printf '[WARN] %s\n' "$1"; warn=$((warn + 1)); }
error() { printf '[FAIL] %s\n' "$1"; fail=$((fail + 1)); }

printf '%s\n' 'WXPlugin build environment check' '--------------------------------'

if [ -n "${THEOS:-}" ] && [ -d "$THEOS" ]; then
    pass "THEOS points to an existing directory: $THEOS"
    if [ -f "$THEOS/makefiles/common.mk" ] && [ -f "$THEOS/makefiles/tweak.mk" ]; then
        pass 'Theos common.mk and tweak.mk are present'
    else
        error 'Theos makefiles are incomplete'
    fi
else
    error 'THEOS is unset or does not point to an existing directory'
fi

if command -v make >/dev/null 2>&1; then
    pass "make found: $(command -v make)"
else
    error 'make is not installed'
fi

if command -v clang >/dev/null 2>&1; then
    pass "clang found: $(command -v clang)"
elif command -v xcrun >/dev/null 2>&1; then
    pass 'xcrun found; Apple clang can be queried through the selected SDK'
else
    error 'Neither clang nor xcrun is available'
fi

sdk_found=0
if [ -n "${THEOS:-}" ] && [ -d "$THEOS/sdks" ]; then
    for sdk in "$THEOS"/sdks/iPhoneOS*.sdk; do
        if [ -d "$sdk" ]; then
            pass "iPhoneOS SDK found: $sdk"
            sdk_found=1
            break
        fi
    done
fi
if [ "$sdk_found" -eq 0 ] && command -v xcrun >/dev/null 2>&1; then
    if xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1; then
        pass "iPhoneOS SDK available through xcrun: $(xcrun --sdk iphoneos --show-sdk-path)"
        sdk_found=1
    fi
fi
if [ "$sdk_found" -eq 0 ]; then
    error 'No usable iPhoneOS SDK found under THEOS/sdks or through xcrun'
fi

if command -v ldid >/dev/null 2>&1; then
    pass "ldid found: $(command -v ldid)"
else
    warning 'ldid not found; signing may require the toolchain or TrollFools environment'
fi

if command -v dpkg-deb >/dev/null 2>&1; then
    pass "dpkg-deb found: $(command -v dpkg-deb)"
else
    warning 'dpkg-deb not found; Debian package creation is unavailable in this environment'
fi

printf '\nSummary: %s OK, %s warning(s), %s failure(s)\n' "$ok" "$warn" "$fail"
if [ "$fail" -gt 0 ]; then
    printf '%s\n' 'Environment is not ready for a reliable Theos build.'
    exit 1
fi
printf '%s\n' 'Basic tool checks passed. This does not prove that the project compiles or runs.'
exit 0
