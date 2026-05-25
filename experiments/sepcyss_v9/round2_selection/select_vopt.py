#!/usr/bin/env python3
"""Round2 max-min fold-change selection per SepCysS_LEARNING_OBJECTIVE.md"""
import argparse
import csv
from pathlib import Path

THIOLS = [
    "PhC", "PhSe", "GluC", "CysC", "SerC", "AlaC", "ValC", "LeuC",
    "PheC", "TrpC", "HisC", "GlycoC", "BiotinC",
]
WEIGHTS = {
    "GlycoC": 0.20,
    "BiotinC": 0.20,
    "PhC": 0.075,
    "PheC": 0.075,
    "GluC": 0.10,
}


def parse_fold_csv(path):
    rows = []
    with open(path, newline="") as f:
        reader = csv.DictReader(f)
        for row in reader:
            rows.append(row)
    return rows


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--fold-csv", required=True, help="activity_matrix_fold_vs_V9.csv")
    parser.add_argument("--out-csv", required=True)
    parser.add_argument("--min-platform", type=float, default=1.2)
    args = parser.parse_args()

    # Expect columns: mutant_id, thiol_id, fold_vs_V9
    by_mutant = {}
    for row in parse_fold_csv(args.fold_csv):
        mid = row["mutant_id"]
        thiol = row["thiol_id"]
        fold = float(row["fold_vs_V9"])
        by_mutant.setdefault(mid, {})[thiol] = fold

    remaining = [t for t in THIOLS if t not in WEIGHTS]
    w_rest = 0.35 / max(len(remaining), 1)
    weights = {t: WEIGHTS.get(t, w_rest) for t in THIOLS}

    candidates = []
    for mid, folds in by_mutant.items():
        if mid == "V9":
            continue
        if any(folds.get(t, 0) < 1.0 for t in THIOLS if t in folds):
            continue
        f_platform = min(folds.get(t, 0) for t in THIOLS if t in folds)
        if f_platform < args.min_platform:
            continue
        f_weighted = sum(weights.get(t, 0) * folds.get(t, 0) for t in THIOLS if t in folds)
        candidates.append((mid, f_platform, f_weighted, folds))

    candidates.sort(key=lambda x: (-x[1], -x[2]))
    top = candidates[:3]

    Path(args.out_csv).parent.mkdir(parents=True, exist_ok=True)
    with open(args.out_csv, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["mutant_id", "F_platform", "F_weighted"] + THIOLS)
        for mid, fp, fw, folds in top:
            w.writerow([mid, f"{fp:.4f}", f"{fw:.4f}"] + [f"{folds.get(t, float('nan')):.4f}" for t in THIOLS])
    print(f"Selected {len(top)} V_opt candidates -> {args.out_csv}")


if __name__ == "__main__":
    main()
