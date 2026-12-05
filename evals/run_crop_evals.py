"""Crop photo eval (PRD NF-20): top-1 and top-3 accuracy and median latency over evals/crop_photos/.

Run from server/ so the project's environment and Vertex credentials are used:

    cd server && uv run python ../evals/run_crop_evals.py [--min-top3 0.6]

Photos listed in labels.yaml but not downloaded yet (<id>.jpg|jpeg|png) are skipped.
"""

import argparse
import asyncio
import statistics
import sys
import time
from pathlib import Path

import yaml

from sarathi.agents.crop_doctor.kb import load_kb, problems_text
from sarathi.agents.crop_doctor.tools import validate
from sarathi.integrations.diag_model import DiagRequest, GeminiDiagModel
from sarathi.settings import get_settings

DIR = Path(__file__).resolve().parent / "crop_photos"


def _image(photo_id: str) -> Path | None:
    return next(
        (p for e in ("jpg", "jpeg", "png") if (p := DIR / f"{photo_id}.{e}").exists()), None
    )


async def main(min_top3: float | None) -> int:
    labels = yaml.safe_load((DIR / "labels.yaml").read_text(encoding="utf-8"))["photos"]
    model = GeminiDiagModel(get_settings())
    rows = []
    for item in labels:
        path = _image(item["id"])
        if path is None or item["problem_id"] == "none" or not load_kb(item["crop"]):
            continue
        started = time.monotonic()
        result = await model.diagnose(
            DiagRequest(
                image=path.read_bytes(),
                mime="image/png" if path.suffix == ".png" else "image/jpeg",
                crop=item["crop"],
                problems_text=problems_text(item["crop"]),
            )
        )
        latency = time.monotonic() - started
        ids = [p.id for _, p in validate(result.candidates, load_kb(item["crop"]))]
        rows.append((item["id"], item["problem_id"], ids, latency))
        print(f"{item['id']}: want {item['problem_id']}, got {ids} ({latency:.1f}s)")
    if not rows:
        print("no labelled photos downloaded yet: nothing to score")
        return 1
    top1 = sum(r[2][:1] == [r[1]] for r in rows) / len(rows)
    top3 = sum(r[1] in r[2] for r in rows) / len(rows)
    median = statistics.median(r[3] for r in rows)
    print(f"n={len(rows)} top1={top1:.0%} top3={top3:.0%} median_latency={median:.1f}s")
    return 0 if min_top3 is None or top3 >= min_top3 else 1


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--min-top3", type=float, default=None)
    sys.exit(asyncio.run(main(parser.parse_args().min_top3)))
