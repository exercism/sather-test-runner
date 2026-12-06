#!/usr/bin/env bash

# Synopsis:
# Run an exercise's tests for a student working locally, printing the
# readable test report rather than writing results.json.

# Usage, from an exercise directory:
# podman run --rm --network none -v .:/solution:ro,Z \
#     --entrypoint /opt/test-runner/bin/run-local.sh \
#     docker.io/exercism/sather-test-runner

set -uo pipefail

cd /solution 2>/dev/null || { echo "The exercise directory was not mounted at /solution." >&2; exit 1; }

tests_file=""
for file in *_test.sa; do
    [[ -f "${file}" && "${file}" != exercism_test.sa ]] && tests_file="${file}"
done
if [[ -z "${tests_file}" ]]; then
    echo "No tests found. Run this from an exercise directory." >&2
    exit 1
fi

# two_fer_test.sa tests class TWO_FER_TEST.
main_class=$(basename "${tests_file}" .sa | tr '[:lower:]' '[:upper:]')

build_dir=$(mktemp -d)
cp ./*.sa "${build_dir}"
cd "${build_dir}" || exit 1
[[ -f exercism_test.sa ]] || cp /opt/test-runner/harness/exercism_test.sa .

# A successful build prints many harmless C compiler warnings, so the
# compiler's output is only shown when the build fails.
# shellcheck disable=SC2035 # sacomp rejects --, and slug-derived names cannot start with -
timeout 60 sacomp -chk *.sa -main "${main_class}" -o tests > compile.log 2>&1
if [[ ! -x tests ]]; then
    cat compile.log
    exit 1
fi

# Lines starting ##EX, and the blank line before each, are for the
# website's test runner, which reads results from them. stdbuf keeps the
# report line-buffered, so the tests that ran before a crash still show;
# a crash's own message says what went wrong, so the notes timeout and
# bash add about the program aborting are dropped.
{ stdbuf -oL timeout 15 ./tests 2>&1 1>&3 |
    grep -v -e '^##EX' -e '^$' \
        -e '^timeout: the monitored command dumped core$' >&4; } 3>&1 4>&2 2>/dev/null
status=${PIPESTATUS[0]}
if (( status == 124 )); then
    echo "The tests timed out after 15 seconds."
fi
exit "${status}"
