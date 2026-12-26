#!/usr/bin/env bash
# Runs testDnsOverride on macOS with several certificate pairs, real clock, twice each.
# usage: macos-variants.sh <outdir> <name>=<dir> ...
set -u
out="$1"; shift; mkdir -p "$out"
R=src/Tests/AsyncHTTPClientTests/Resources
for pair in "$@"; do
    name="${pair%%=*}"; dir="${pair#*=}"
    if [ ! -f "$dir/example.com.cert.pem" ]; then echo "variant=$name SKIPPED (no files in $dir)" | tee -a "$out/results.txt"; continue; fi
    cp "$dir/example.com.cert.pem" "$dir/example.com.private-key.pem" "$R/"
    (cd src && swift build --build-tests) > "$out/$name-build.log" 2>&1 || { echo "variant=$name BUILD FAILED" | tee -a "$out/results.txt"; continue; }
    {
        echo "files in the built bundle:"
        find src/.build -name 'example.com.cert.pem' -not -path '*/checkouts/*' -exec shasum -a 256 {} \;
        shasum -a 256 "$R/example.com.cert.pem"
        openssl x509 -in "$R/example.com.cert.pem" -noout -subject -dates
    } > "$out/$name-files.txt" 2>&1
    for run in 1 2; do
        log="$out/$name-run$run.log"
        (cd src && swift test --skip-build --filter 'AsyncAwaitEndToEndTests/testDnsOverride') > "$log" 2>&1
        rc=$?
        status=$(/usr/bin/grep -E "testDnsOverride\]' (passed|failed)" "$log" | sed -E "s/.*' (passed|failed).*/\1/" | tr '\n' ' ')
        dates=$(openssl x509 -in "$R/example.com.cert.pem" -noout -startdate -enddate | tr '\n' ' ')
        echo "variant=$name run=$run clock=$(date -u '+%Y-%m-%dT%H:%M:%SZ') exit=$rc testDnsOverride=${status:-not-run} | $dates" | tee -a "$out/results.txt"
    done
done
