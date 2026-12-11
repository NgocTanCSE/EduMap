# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""
run_all.py — run every evaluation in scripts/eval/ and print a one-screen summary.

Offline evaluations (classifier, dedupe fixtures, verification fixtures) always
run. Live evaluations (endpoint latency, live dedupe/verification coverage) run
only when EDUMAP_API points at a deployed host:

    EDUMAP_API=https://edumap-api-lgub.onrender.com python3 scripts/eval/run_all.py

Exit code is non-zero if any evaluation reports a failure, so this can gate CI.
"""

from __future__ import annotations

import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = [
    "eval_news_classifier.py",
    "eval_poi_dedupe.py",
    "eval_verification_precision.py",
]


def main() -> int:
    api = os.getenv("EDUMAP_API", "").strip()
    to_run = list(SCRIPTS)
    if api:
        to_run.append("eval_endpoint_latency.py")

    failures = 0
    for script in to_run:
        print("=" * 72, flush=True)
        print(f"$ {script}" + ("" if api else "  (offline)"), flush=True)
        print("=" * 72, flush=True)
        result = subprocess.run([sys.executable, os.path.join(HERE, script)])
        if result.returncode != 0:
            failures += 1
            print(f"!! {script} returned {result.returncode}")
        print()

    print("=" * 72)
    if failures:
        print(f"FAILED: {failures}/{len(to_run)} evaluations")
    else:
        print(f"PASSED: {len(to_run)}/{len(to_run)} evaluations")
    if not api:
        print("(set EDUMAP_API=… to also measure latency and live coverage)")
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
