#!/usr/bin/env python3
"""Export Top-N candidates from final TTS round to FASTA + summary CSV."""
import argparse
import json
import os
from pathlib import Path


def load_json(path):
    with open(path) as f:
        return json.load(f)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--exp-dir", required=True, help="TTS experiment directory")
    parser.add_argument("--round", type=int, default=10, help="Final round index")
    parser.add_argument("--top-n", type=int, default=20)
    parser.add_argument("--out-fasta", required=True)
    parser.add_argument("--out-csv", required=True)
    parser.add_argument("--baseline-plddt", type=float, default=77.60)
    args = parser.parse_args()

    filtered = Path(args.exp_dir) / f"round_{args.round}" / f"filtered_sequences_round_{args.round}.json"
    if not filtered.exists():
        raise FileNotFoundError(f"Missing {filtered}")

    data = load_json(filtered)
    rows = []
    fasta_lines = []
    rank = 0
    for sample in data:
        sample_id = sample["sample_meta"]["id"]
        for entry in sample["rounds"].get(str(args.round), []):
            seq = entry["seq"]
            score = entry.get("score", {})
            plddt = float(score.get("pLDDT", 0))
            if len(seq) != 360:
                continue
            rank += 1
            if rank > args.top_n:
                break
            sid = f"{sample_id}_rank{rank}"
            rows.append({
                "id": sid,
                "sample_id": sample_id,
                "rank": rank,
                "length": len(seq),
                "pLDDT": plddt,
                "delta_vs_baseline": plddt - args.baseline_plddt,
                "seq": seq,
            })
            fasta_lines.append(f">{sid} pLDDT={plddt:.2f}\n{seq}\n")

    os.makedirs(os.path.dirname(args.out_fasta) or ".", exist_ok=True)
    os.makedirs(os.path.dirname(args.out_csv) or ".", exist_ok=True)
    with open(args.out_fasta, "w") as f:
        f.writelines(fasta_lines)
    with open(args.out_csv, "w") as f:
        f.write("id,sample_id,rank,length,pLDDT,delta_vs_baseline,seq\n")
        for r in rows:
            f.write(f"{r['id']},{r['sample_id']},{r['rank']},{r['length']},{r['pLDDT']:.2f},{r['delta_vs_baseline']:.2f},{r['seq']}\n")
    print(f"Exported {len(rows)} sequences -> {args.out_fasta}")
    print(f"Summary -> {args.out_csv}")


if __name__ == "__main__":
    main()
