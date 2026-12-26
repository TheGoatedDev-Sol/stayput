#!/usr/bin/env bash
# Checks every theorem listed in Launchpad/Check.lean with two more programs that come with Lean: leanchecker, and
# nanoda, which was written separately in Rust. Run `lake build` first. Its files go in the ignored .lake folder.
set -euo pipefail
cd "$(dirname "$0")"
modules=$(ls Launchpad/*.lean | grep -v '/Check\.lean$' | sed 's#/#.#; s#\.lean$##')
theorems=$(sed -n 's/^#print axioms //p' Launchpad/Check.lean | sed '/^Launchpad\./!s/^/Launchpad./')
(lake env leanchecker $modules && echo "leanchecker: accepted $(echo "$modules" | wc -w) files") & first=$!
lake env leanexport Launchpad -- $theorems > .lake/second-check.export
echo '{"export_file_path":".lake/second-check.export","permitted_axioms":["propext","Classical.choice","Quot.sound"],"unpermitted_axiom_hard_error":true,"nat_extension":true,"string_extension":true,"num_threads":4}' > .lake/second-check.json
"$(lean --print-prefix)/bin/nanoda_bin" .lake/second-check.json
echo "nanoda: accepted $(echo "$theorems" | wc -w) theorems"
wait $first
