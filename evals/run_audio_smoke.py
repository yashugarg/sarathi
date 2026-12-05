"""Audio smoke eval against the deployed service (ticket 23, HLD §18): the release gate.

Streams the recorded clips (`audio/manifest.yaml`) through `wss://<SERVICE_URL>/v1/live`, then
checks the Tool calls and spoken-number mismatches in Cloud Logging for each session, plus the
cards and the confirm-gate decision seen on the socket. Needs:

    SERVICE_URL=https://...  FIREBASE_ID_TOKEN=<id token>  EVALS_AUDIO_DIR=<clips dir>
    (gcloud authenticated, for the log check; EVALS_GCP_PROJECT overrides the project)

Missing any of them: it says what it skipped and exits 0, unless `--require` (release builds).
Below the pass threshold (default 80% of clips) it exits 1.
"""

import argparse
import asyncio
import json
import os
import subprocess
import sys
import time
import wave
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import yaml

EVALS = Path(__file__).resolve().parent
FRAME_BYTES = 1280  # 40 ms of PCM16 16 kHz mono, what the app sends
FRAME_S = 0.04
TURN_TIMEOUT_S = 45.0
TAIL_SILENCE_S = 1.5  # lets automatic VAD close the farmer turn
QUIET_S = 4.0  # silence after turn.complete that ends a turn


@dataclass
class Observed:
    """What one script run produced, as seen on the socket and in the logs."""

    session_id: str = ""
    cards: list[str] = field(default_factory=list)  # card_type per card, per turn: "t<i>:<type>"
    saved_paise: list[int] = field(default_factory=list)
    errors: list[str] = field(default_factory=list)
    tools: list[str] = field(default_factory=list)  # from logs, in time order
    mismatches: int = 0  # spoken_number_mismatch log lines


@dataclass
class ClipResult:
    script: str
    voice: str
    ok: bool
    gate: str  # saved | none | n/a
    failures: list[str]
    mismatches: int = 0


def load_manifest(path: Path | None = None) -> list[dict[str, Any]]:
    return yaml.safe_load((path or EVALS / "audio" / "manifest.yaml").read_text(encoding="utf-8"))


def clip_files(script: dict[str, Any], voice: str) -> list[str]:
    files = []
    for i, turn in enumerate(script["turns"], 1):
        name = turn.get("file") or f"{script['id']}_{{voice}}_{i}.wav"
        files.append(name.replace("{voice}", voice))
    return files


def read_pcm(path: Path) -> bytes:
    with wave.open(str(path), "rb") as w:
        if (w.getframerate(), w.getnchannels(), w.getsampwidth()) != (16000, 1, 2):
            raise ValueError(f"{path.name}: need 16 kHz mono 16-bit PCM")
        return w.readframes(w.getnframes())


def _subsequence(want: list[str], got: list[str]) -> bool:
    it = iter(got)
    return all(any(w == g for g in it) for w in want)


def score_script(script: dict[str, Any], voice: str, seen: Observed) -> ClipResult:
    fails: list[str] = []
    want_tools = [t for turn in script["turns"] for t in turn.get("tools", [])]
    if not _subsequence(want_tools, seen.tools):
        fails.append(f"tools: expected {want_tools} in order, logs show {seen.tools}")
    for i, turn in enumerate(script["turns"]):
        card = turn.get("card")
        if card and f"t{i}:{card}" not in seen.cards:
            got = [c.split(":", 1)[1] for c in seen.cards if c.startswith(f"t{i}:")]
            fails.append(f"turn {i + 1}: expected card {card}, got {got}")
    gate = "n/a"
    if "gate" in script:
        gate = "saved" if seen.saved_paise else "none"
        if gate != script["gate"]:
            fails.append(f"confirm gate: expected {script['gate']}, got {gate}")
        elif gate == "saved" and script.get("saved_paise") not in (None, seen.saved_paise[-1]):
            fails.append(f"saved {seen.saved_paise[-1]} paise, expected {script['saved_paise']}")
    if seen.mismatches:
        fails.append(f"{seen.mismatches} spoken-number mismatch(es)")
    fails += [f"server error: {e}" for e in seen.errors]
    return ClipResult(script["id"], voice, not fails, gate, fails, seen.mismatches)


def report(results: list[ClipResult], threshold: float) -> tuple[str, bool]:
    done = len(results)
    passed = sum(r.ok for r in results)
    pct = 100 * passed / done if done else 0.0
    ok = done > 0 and pct >= threshold
    lines = [
        "# Audio smoke report",
        "",
        f"Clips run: {done}, passed: {passed} ({pct:.0f}%, threshold {threshold:g}%). "
        f"Result: **{'PASS' if ok else 'FAIL'}**.",
        f"Spoken-number mismatches: {sum(r.mismatches for r in results)}.",
        "",
        "| script | voice | result | confirm gate |",
        "| --- | --- | --- | --- |",
    ]
    lines += [
        f"| {r.script} | {r.voice} | {'pass' if r.ok else 'FAIL'} | {r.gate} |" for r in results
    ]
    bad = [r for r in results if not r.ok]
    if bad:
        lines += ["", "## Failures", ""]
        for r in bad:
            lines.append(f"- **{r.script}/{r.voice}**: " + "; ".join(r.failures))
    return "\n".join(lines) + "\n", ok


# ---- socket driver -----------------------------------------------------------------------------


def _msg(type_: str, n: int, **fields: Any) -> str:
    ts = time.strftime("%Y-%m-%dT%H:%M:%S+05:30", time.gmtime(time.time() + 19800))
    return json.dumps({"type": type_, "id": f"c-{n:03d}", "ts": ts, **fields})


async def run_script(
    ws: Any, script: dict[str, Any], voice: str, clips: Path, *, pace: float = 1.0
) -> Observed:
    """Plays one script's turns on an open socket. `ws` needs `send`, `recv` (websockets API)."""
    seen = Observed()
    await ws.send(
        _msg("session.start", 1, mode="talk", client_version="evals", screen="home", locale="hi")
    )
    n = 1
    ready = json.loads(await asyncio.wait_for(ws.recv(), TURN_TIMEOUT_S))
    if ready.get("type") != "session.ready":
        seen.errors.append(f"no session.ready: {ready}")
        return seen
    seen.session_id = ready["session_id"]

    for i, name in enumerate(clip_files(script, voice)):
        pcm = read_pcm(clips / name) + b"\x00" * int(32000 * TAIL_SILENCE_S)
        for off in range(0, len(pcm), FRAME_BYTES):
            await ws.send(pcm[off : off + FRAME_BYTES])
            if pace:
                await asyncio.sleep(FRAME_S * pace)
        try:
            await _until_turn_complete(ws, seen, i)
        except TimeoutError:
            seen.errors.append(f"turn {i + 1}: no turn.complete in {TURN_TIMEOUT_S:g}s")
            break
    n += 1
    await ws.send(_msg("session.end", n))
    return seen


async def _until_turn_complete(ws: Any, seen: Observed, turn: int) -> None:
    # turn.complete arrives after the model's preamble, before slow Tool cards and the read-back;
    # the farmer only answers once Sarathi goes quiet, so wait for QUIET_S of silence too.
    done = False
    async with asyncio.timeout(TURN_TIMEOUT_S):
        while True:
            try:
                raw = await asyncio.wait_for(ws.recv(), QUIET_S)
            except TimeoutError:
                if done:
                    return
                continue
            if isinstance(raw, bytes):
                continue  # model audio is discarded
            msg = json.loads(raw)
            match msg["type"]:
                case "card":
                    seen.cards.append(f"t{turn}:{msg['card_type']}")
                    if msg["card_type"] == "entry_saved":
                        seen.saved_paise.append(msg["payload"].get("amount_paise", 0))
                case "error":
                    seen.errors.append(msg.get("code", "?"))
                case "turn.complete":
                    done = True
                case "session.closed":
                    raise TimeoutError("session closed early")


def gcloud_logs(session_id: str, project: str | None, wait_s: float = 8.0) -> list[dict[str, Any]]:
    """Server log lines of one session. Cloud Logging lags a few seconds behind the request."""
    time.sleep(wait_s)
    flt = f'resource.type="cloud_run_revision" AND jsonPayload.session_id="{session_id}"'
    cmd = ["gcloud", "logging", "read", flt, "--format=json", "--freshness=1h", "--order=asc"]
    if project:
        cmd += ["--project", project]
    out = subprocess.run(cmd, capture_output=True, text=True, check=True, timeout=120).stdout
    return [e.get("jsonPayload", {}) for e in json.loads(out or "[]")]


def apply_logs(seen: Observed, lines: list[dict[str, Any]]) -> None:
    seen.tools = [ln["tool"] for ln in lines if ln.get("message") == "tool done" and ln.get("tool")]
    seen.mismatches = sum(1 for ln in lines if ln.get("metric") == "spoken_number_mismatch")


async def run_all(
    url: str, token: str, clips: Path, manifest: list[dict[str, Any]], *, project: str | None,
    pace: float, only: set[str] | None, get_logs: Any = gcloud_logs, connect: Any = None,
) -> tuple[list[ClipResult], list[str]]:  # fmt: skip
    if connect is None:
        from websockets.asyncio.client import connect as ws_connect

        def connect(u: str, headers: dict[str, str]):
            return ws_connect(u, additional_headers=headers, max_size=None)

    results: list[ClipResult] = []
    missing: list[str] = []
    for script in manifest:
        if only and script["id"] not in only:
            continue
        for voice in script["voices"]:
            absent = [f for f in clip_files(script, voice) if not (clips / f).exists()]
            if absent:
                missing += absent
                continue
            ws_url = url.replace("https://", "wss://").replace("http://", "ws://").rstrip("/")
            async with connect(ws_url + "/v1/live", {"Authorization": f"Bearer {token}"}) as ws:
                seen = await run_script(ws, script, voice, clips, pace=pace)
            if seen.session_id:
                apply_logs(seen, await asyncio.to_thread(get_logs, seen.session_id, project))
            results.append(score_script(script, voice, seen))
    return results, missing


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--require", action="store_true", help="fail instead of skipping")
    p.add_argument("--live", action="store_true", help="accepted for symmetry with the text eval")
    p.add_argument("--only", action="append", help="script id, repeatable (e.g. S06)")
    p.add_argument("--threshold", type=float, default=80.0)
    p.add_argument("--pace", type=float, default=1.0, help="0 sends frames as fast as possible")
    p.add_argument("--report", default=str(EVALS / "reports" / "audio_report.md"))
    args = p.parse_args(argv)

    env = {k: os.environ.get(k) for k in ("SERVICE_URL", "FIREBASE_ID_TOKEN", "EVALS_AUDIO_DIR")}
    unset = [k for k, v in env.items() if not v]
    if unset:
        print(f"SKIPPED audio smoke: {', '.join(unset)} not set (needs the deployed service, a "
              "Firebase ID token and the recorded clips).")  # fmt: skip
        return 1 if args.require else 0

    results, missing = asyncio.run(
        run_all(
            env["SERVICE_URL"], env["FIREBASE_ID_TOKEN"], Path(env["EVALS_AUDIO_DIR"]),
            load_manifest(), project=os.environ.get("EVALS_GCP_PROJECT"), pace=args.pace,
            only=set(args.only) if args.only else None,
        )
    )  # fmt: skip
    text, ok = report(results, args.threshold)
    if missing:
        text += f"\nSkipped (clips not found): {', '.join(sorted(set(missing)))}\n"
    out = Path(args.report)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(text, encoding="utf-8")
    print(text.splitlines()[2], f"report: {out}")
    if not results:
        print("No clips found: nothing was run.")
        return 1 if args.require else 0
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
