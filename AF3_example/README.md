# AF3 Example (SepCysS V9 dimer + PLP + PhSH)

## Files kept in git

| Path | Purpose |
|------|---------|
| `AfSepCysS_V9dimer_PhSH.json` | Small input JSON (format reference, no embedded MSA) |
| `fixtures/` | Offline parser / MSA-patch unit tests (<100KB) |

## Local-only (gitignored)

| Path | Purpose |
|------|---------|
| `afsepcyss_v9dimer_phsh/afsepcyss_v9dimer_phsh_data.json` | **MSA template** for TTS (`AF3_MSA_DATA_TEMPLATE`); ~6MB |
| `afsepcyss_v9dimer_phsh/` | Full AF3 output from WT run (~65MB) |

TTS patches only the `>query` row in `unpairedMsa` / `pairedMsa` and the protein sequence; homolog rows are reused.

## Cluster usage

See **[AGENTS.md](../AGENTS.md)** section **Cluster AF3 Usage** for bash vs `bjmurun` submission.
