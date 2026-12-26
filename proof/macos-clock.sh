#!/usr/bin/env bash
# macOS: runs testDnsOverride with the clock moved, without rebuilding. The pair in the built
# bundle is replaced by copying. The clock is put back before the script ends.
# usage: macos-clock.sh <outdir> <fixdir> <presentdir>
set -u
out="$1"; fixdir="$2"; presentdir="$3"; mkdir -p "$out"
mono() { python3 -c 'import time; print(int(time.monotonic()))'; }
real0=$(date +%s); mono0=$(mono)
now_real() { echo $(( real0 + $(mono) - mono0 )); }
restore() {
    sudo date -u -f %s "$(now_real)" >/dev/null
    sudo systemsetup -setusingnetworktime on >/dev/null 2>&1 || true
    echo "clock at the end: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
}
trap restore EXIT
sudo systemsetup -setusingnetworktime off >/dev/null 2>&1 || true

put() {
    find src/.build -name 'example.com.cert.pem' -not -path '*/checkouts/*' | while read -r f; do
        cp "$1/example.com.cert.pem" "$f"; cp "$1/example.com.private-key.pem" "$(dirname "$f")/example.com.private-key.pem"
    done
}
cell() {
    name="$1"; dir="$2"; label="$3"; setarg="$4"
    put "$dir"
    if [ "$setarg" != real ]; then sudo date -u "$setarg" >/dev/null; fi
    log="$out/clock-$name-$label.log"
    echo "clock before the test: $(date -u '+%Y-%m-%dT%H:%M:%SZ')" > "$log"
    (cd src && swift test --skip-build --filter 'AsyncAwaitEndToEndTests/testDnsOverride') >> "$log" 2>&1
    rc=$?
    seen=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
    if [ "$setarg" != real ]; then sudo date -u -f %s "$(now_real)" >/dev/null; fi
    status=$(/usr/bin/grep -E "testDnsOverride\]' (passed|failed)" "$log" | sed -E "s/.*' (passed|failed).*/\1/" | tr '\n' ' ')
    echo "files=$name clock_set=$label clock_after_test=$seen exit=$rc testDnsOverride=${status:-not-run}" | tee -a "$out/clock-results.txt"
}
for pass in 1 2; do
    cell fix "$fixdir" real real
    cell fix "$fixdir" 2027-04-03 040312002027
    cell fix "$fixdir" 2040-01-01 010112002040
    cell present "$presentdir" real real
    cell present "$presentdir" 2027-04-01 040112002027
    cell present "$presentdir" 2027-04-03 040312002027
done
put "$fixdir"
