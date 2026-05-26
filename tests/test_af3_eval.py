# Copyright (c) 2025 Institute for AI Industry Research (AIR), Tsinghua University, and AI For Science Group, Shanghai Artificial Intelligence Laboratory
# SPDX-License-Identifier: Apache-2.0
"""Unit tests for AF3 MSA patch and output parser."""

import json
import shutil
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "src"
sys.path.insert(0, str(SRC))

from evaluation.af3_msa_patch import (  # noqa: E402
    count_mutations,
    patch_af3_data_json,
    replace_msa_query,
)
from evaluation.af3_output_parser import parse_af3_output  # noqa: E402


FIXTURES = ROOT / "AF3_example" / "fixtures"
FULL_OUT = ROOT / "AF3_example" / "afsepcyss_v9dimer_phsh"


class TestAf3MsaPatch(unittest.TestCase):
    def test_replace_msa_query_only_query(self):
        toy = (FIXTURES / "msa_patch_toy.a3m").read_text()
        mutant = toy.splitlines()[1]
        mutant = mutant[:10] + "A" + mutant[11:]
        patched = replace_msa_query(toy, mutant)
        self.assertIn(">query\n" + mutant, patched)
        self.assertIn(">hit1\n", patched)
        self.assertNotIn(mutant, patched.split(">hit1")[1])

    def test_count_mutations(self):
        self.assertEqual(count_mutations("ACGT", "ACGT"), 0)
        self.assertEqual(count_mutations("ACGT", "ACGA"), 1)


class TestAf3OutputParser(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not FULL_OUT.exists():
            raise unittest.SkipTest("Full AF3 example output not present locally")
        cls.tmp = ROOT / "AF3_example" / "_test_parse_tmp"
        cls.tmp.mkdir(exist_ok=True)
        out_name = "afsepcyss_v9dimer_phsh"
        dest = cls.tmp / out_name
        if dest.exists():
            shutil.rmtree(dest)
        shutil.copytree(FULL_OUT, dest)

    @classmethod
    def tearDownClass(cls):
        if cls.tmp.exists():
            shutil.rmtree(cls.tmp)

    def test_parse_v9_example(self):
        out_dir = self.tmp / "afsepcyss_v9dimer_phsh"
        scores = parse_af3_output(out_dir, "AfSepCysS_V9dimer_PhSH")
        self.assertAlmostEqual(scores["pLDDT"], 86.79, delta=0.1)
        self.assertAlmostEqual(scores["pTM"], 0.54, delta=0.02)
        self.assertEqual(scores["best_seed"], 2)
        self.assertEqual(scores["best_sample"], 0)


if __name__ == "__main__":
    unittest.main()
