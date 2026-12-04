from pathlib import Path

import pytest
import yaml

from sarathi.coordinator.gate import lexicon
from sarathi.domain.confirm import classify

REPLIES = yaml.safe_load(
    (Path(__file__).resolve().parents[3].parent / "evals" / "confirm_replies.yaml").read_text(
        encoding="utf-8"
    )
)


@pytest.mark.parametrize("row", REPLIES, ids=[r["id"] for r in REPLIES])
def test_classifier_matches_the_eval_labels(row):
    assert classify(row["reply"], lexicon(row["locale"])).value == row["label"]
