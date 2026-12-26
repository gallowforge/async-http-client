#!/usr/bin/env bash
# Runs the AsyncAwaitEndToEndTests class at four clocks, twice each.
# The runner's clock is moved with `date -s` and put back before the script ends.
# The tests were compiled before, with the real clock.
# usage: run-cells.sh <label> <outdir>     (container "sw" must be running, sources in /w/src)
set -u
label="$1"; out="$2"; mkdir -p "$out"
CLASS='AsyncHTTPClientTests.AsyncAwaitEndToEndTests'
CERT=w/src/Tests/AsyncHTTPClientTests/Resources/example.com.cert.pem

sudo timedatectl set-ntp false || true
sudo systemctl stop systemd-timesyncd chrony 2>/dev/null || true
real0=$(date +%s); up0=$(cut -d' ' -f1 /proc/uptime)
now_real() { awk -v r="$real0" -v a="$up0" -v b="$(cut -d' ' -f1 /proc/uptime)" 'BEGIN{printf "%d", r+(b-a)+0.5}'; }
restore() {
    sudo date -u -s "@$(now_real)" >/dev/null
    sudo systemctl start chrony 2>/dev/null || true
    sudo timedatectl set-ntp true 2>/dev/null || true
}
trap restore EXIT

: > "$out/results.txt"
for pass in 1 2; do
    for clock in real "2027-04-01 12:00:00" "2027-04-03 12:00:00" "2040-01-01 12:00:00"; do
        name=$(echo "$clock" | cut -d' ' -f1)
        log="$out/$label-$name-run$pass.log"
        if [ "$clock" != real ]; then sudo date -u -s "$clock" >/dev/null; fi
        {
            echo "host clock before the tests: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
            docker exec sw /w/probe-bin
            openssl x509 -in "$CERT" -noout -enddate -checkend 0
            echo "----"
        } > "$log" 2>&1
        docker exec -w /w/src sw swift test --skip-build --filter "$CLASS" >> "$log" 2>&1
        rc=$?
        {
            echo "----"
            echo "swift test exit code: $rc"
            docker exec sw /w/probe-bin
            echo "host clock after the tests: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
        } >> "$log" 2>&1
        if [ "$clock" != real ]; then sudo date -u -s "@$(now_real)" >/dev/null; fi

        seen=$(/usr/bin/grep -c "^Test Case '.*' started" "$log")
        passed=$(/usr/bin/grep -c "^Test Case '.*' passed" "$log")
        failed=$(/usr/bin/grep "^Test Case '.*' failed" "$log" | sed "s/^Test Case '\([^']*\)'.*/\1/" | sort -u | tr '\n' ' ')
        nfailed=$(/usr/bin/grep "^Test Case '.*' failed" "$log" | sort -u | wc -l)
        dns=$(/usr/bin/grep "^Test Case 'AsyncAwaitEndToEndTests.testDnsOverride' \(passed\|failed\)" "$log" | sed "s/.*' \([a-z]*\) .*/\1/" | tr '\n' ' ')
        swiftclock=$(/usr/bin/grep -m1 '^Swift program' "$log" | sed 's/.*Date() = \([^,]*\),.*/\1/')
        echo "files=$label clock=$name run=$pass swift_sees=$swiftclock started=$seen passed=$passed failed=$nfailed exit=$rc testDnsOverride=${dns:-not-run} failing: ${failed:-none}" | tee -a "$out/results.txt"
    done
done
echo "host clock at the end: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
