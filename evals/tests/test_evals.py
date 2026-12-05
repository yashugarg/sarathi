"""Tests for the eval runners' parsing and scoring, with fakes and no network (ticket 23)."""

import asyncio
import json
import struct
import sys
import wave
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import run_audio_smoke as audio  # noqa: E402
import run_text_evals as text_runner  # noqa: E402
import scoring  # noqa: E402

CTX = scoring.load_contexts()["demo_ramesh"]
TWO = scoring.load_contexts()["demo_ramesh_two_ramus"]


def case(**kw):
    base = {"id": "x1", "dataset": "hisaab_utterances", "utterance": "u", "expect": "tool"}
    return {**base, **kw}


def call(_tool, **args):
    return {"name": _tool, "args": args}


# ---- text scoring ------------------------------------------------------------------------------


def test_datasets_load_and_cover_every_expectation_kind():
    cases = scoring.load_cases()
    assert len(cases) == 142
    assert {c["expect"] for c in cases} == {"tool", "clarify", "no_tool"}


def test_rupees_map_to_paise_and_alias_resolves_to_party():
    c = case(tool="hisaab_draft", args={"kind": "labour_advance", "party": "रामू", "amount": 50000})
    r = scoring.score_case(
        c, [call("hisaab_draft", kind="labour_advance", party="Ramu", amount_rupees=500)], CTX
    )
    assert (r.status, r.intent_ok, r.slot_ok, r.amount_ok) == ("pass", True, True, True)


def test_wrong_amount_fails_slots_and_amount_but_not_intent():
    c = case(tool="hisaab_draft", args={"kind": "labour_advance", "party": "रामू", "amount": 50000})
    r = scoring.score_case(
        c, [call("hisaab_draft", kind="labour_advance", party="रामू", amount_rupees=5000)], CTX
    )
    assert (r.status, r.intent_ok, r.amount_ok) == ("fail", True, False)
    assert "amount=500000" in r.reason


def test_find_party_before_the_act_is_not_the_first_call():
    c = case(tool="get_balance", args={"party": "रामू पटेल"})
    r = scoring.score_case(
        c, [call("find_party", name="रामू"), call("get_balance", party_id="ramu_patel")], TWO
    )
    assert r.status == "pass"


def test_amend_flat_fields_match_changes_dict():
    c = case(tool="hisaab_amend", args={"draft_id": "d1", "changes": {"amount": 40000}})
    r = scoring.score_case(c, [call("hisaab_amend", draft_id="d1", amount_rupees=400)], CTX)
    assert r.status == "pass" and r.amount_ok


def test_relative_dates_resolve_against_eval_today():
    c = case(tool="hisaab_draft", args={"kind": "labour_advance", "date": "yesterday"})
    r = scoring.score_case(c, [call("hisaab_draft", kind="labour_advance", date="2026-12-04")], CTX)
    assert r.status == "pass"


def test_open_screen_scores_screen_id_and_accepts_either_party_param():
    c = case(tool="open_screen", args={"screen": "worker_ledger", "params": {"party": "रामू"}})
    for params in ({"party_id": "ramu"}, {"party": "रामू"}):
        r = scoring.score_case(c, [call("open_screen", screen="worker_ledger", params=params)], CTX)
        assert r.status == "pass"
    bad = scoring.score_case(c, [call("open_screen", screen="home")], CTX)
    assert bad.status == "fail" and "home" in bad.reason


def test_clarify_passes_without_a_write_and_fails_with_one():
    c = case(expect="clarify", missing=["party"])
    assert scoring.score_case(c, [], CTX).status == "pass"
    assert scoring.score_case(c, [call("find_party", name="x")], CTX).status == "pass"
    assert scoring.score_case(c, [call("hisaab_cancel")], CTX).status == "fail"


def test_no_tool_fails_on_any_call():
    c = case(expect="no_tool")
    assert scoring.score_case(c, [call("get_time")], CTX).status == "fail"


@pytest.mark.parametrize("key", ["credit", "note_mentions", "asked_date"])
def test_open_question_cases_are_skipped_not_scored(key):
    c = case(tool="hisaab_draft", args={}, **{key: True})
    r = scoring.score_case(c, [], CTX)
    assert r.status == "skip" and "open question" in r.reason
    assert scoring.tally([r])["ALL"].cases == 0


def test_thresholds_gate_the_run():
    ok = scoring.Result("a", "d", "pass", True, True, True)
    bad = scoring.Result("b", "d", "fail", False, False, False)
    results = [ok] * 17 + [bad] * 3  # 85% intent, 85% amount
    t = scoring.tally(results)["ALL"]
    assert scoring.passes(t, 85, 80) and not scoring.passes(t, 85, 90)


def test_report_lists_per_case_failures():
    bad = scoring.Result("h01", "hisaab_utterances", "fail", True, False, False, reason="boom")
    out = scoring.report([bad], {"h01": case(id="h01", utterance="रामू को पेशगी")}, "m", 85, 90)
    assert "FAIL" in out and "**h01**" in out and "boom" in out


def test_clarify_accepts_a_draft_that_leaves_the_missing_field_empty():
    c = case(expect="clarify", missing=["party", "amount"])
    asked = call("hisaab_draft", kind="labour_advance")
    guessed = call("hisaab_draft", kind="labour_advance", party="रामू", amount_rupees=500)
    assert scoring.score_case(c, [asked], CTX).status == "pass"
    assert scoring.score_case(c, [guessed], CTX).status == "fail"


def test_unspoken_date_defaults_to_today():
    c = case(tool="hisaab_draft", args={"kind": "labour_advance", "date": "today"})
    assert (
        scoring.score_case(c, [call("hisaab_draft", kind="labour_advance")], CTX).status == "pass"
    )


def test_zero_scored_cases_is_not_a_pass(tmp_path, capsys):
    from sarathi.voice.fake import FakeVoiceProvider

    only_skipped = [
        "--only",
        "hisaab_utterances",
        "--limit",
        "0",
        "--report",
        str(tmp_path / "r.md"),
    ]
    assert text_runner.main(only_skipped, provider=FakeVoiceProvider()) == 0
    assert "No cases scored" in capsys.readouterr().out
    assert text_runner.main([*only_skipped, "--require"], provider=FakeVoiceProvider()) == 1
    assert "PASS" not in (tmp_path / "r.md").read_text(encoding="utf-8")


def test_text_run_skips_without_live_and_fails_when_required(capsys):
    assert text_runner.main([]) == 0
    assert "SKIPPED" in capsys.readouterr().out
    assert text_runner.main(["--require"]) == 1


def test_text_run_end_to_end_with_fake_provider(tmp_path):
    from sarathi.voice import ToolCall, TurnComplete
    from sarathi.voice.fake import FakeVoiceProvider

    provider = FakeVoiceProvider(
        [ToolCall("c1", "get_prices_today", {"crop": "soybean"}), TurnComplete()]
    )
    rc = text_runner.main(
        ["--only", "mandi_utterances", "--limit", "1", "--report", str(tmp_path / "r.md")],
        provider=provider,
    )
    assert rc == 0
    assert "PASS" in (tmp_path / "r.md").read_text(encoding="utf-8")
    sent = provider.sessions[0]
    assert sent.texts == ["आज सोयाबीन का भाव क्या है?"]
    assert "get_prices_today" in sent.config.system_instruction or sent.config.tools
    # the stub answered; nothing was executed
    assert sent.tool_results[0][2]["status"] == "ok"


# ---- audio smoke -------------------------------------------------------------------------------


def test_manifest_matches_scripts_md():
    manifest = audio.load_manifest()
    assert [s["id"] for s in manifest] == [f"S{i:02d}" for i in range(1, 19)]
    runs = sum(len(s["voices"]) for s in manifest)
    assert runs == 28
    assert audio.clip_files(manifest[5], "B") == [f"S06_B_{i}.wav" for i in (1, 2, 3, 4)]
    assert audio.clip_files(manifest[17], "A") == ["S07_A_1.wav", "S18_A_2.wav"]


def test_score_script_checks_tools_cards_gate_and_mismatches():
    s = {"id": "S07", "turns": [{"tools": ["hisaab_draft"], "card": "entry_confirm"},
                                {"tools": ["hisaab_confirm"], "card": "entry_saved"}],
         "gate": "saved", "saved_paise": 50000}  # fmt: skip
    good = audio.Observed("s", ["t0:entry_confirm", "t1:entry_saved"], [50000], [],
                          ["find_party", "hisaab_draft", "hisaab_confirm"], 0)  # fmt: skip
    assert audio.score_script(s, "A", good).ok
    wrong = audio.Observed("s", ["t0:entry_confirm", "t1:entry_saved"], [40000], [],
                           ["hisaab_draft"], 1)  # fmt: skip
    r = audio.score_script(s, "A", wrong)
    assert not r.ok and len(r.failures) == 3 and r.mismatches == 1


def test_negated_clip_must_not_save():
    s = {"id": "S18", "turns": [{"tools": []}], "gate": "none"}
    r = audio.score_script(s, "B", audio.Observed("s", [], [50000], [], []))
    assert not r.ok and r.gate == "saved"


def test_audio_report_threshold():
    ok = audio.ClipResult("S01", "A", True, "n/a", [])
    bad = audio.ClipResult("S02", "A", False, "n/a", ["tools: x"])
    _, passed = audio.report([ok] * 4 + [bad], 80)
    _, failed = audio.report([ok] * 3 + [bad] * 2, 80)
    assert passed and not failed


def test_audio_skips_without_env(monkeypatch, capsys):
    for k in ("SERVICE_URL", "FIREBASE_ID_TOKEN", "EVALS_AUDIO_DIR"):
        monkeypatch.delenv(k, raising=False)
    assert audio.main([]) == 0
    assert "SKIPPED" in capsys.readouterr().out
    assert audio.main(["--require"]) == 1


def _wav(path: Path, seconds: float = 0.1):
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1), w.setsampwidth(2), w.setframerate(16000)
        w.writeframes(struct.pack("<h", 0) * int(16000 * seconds))


class FakeWS:
    """Answers each farmer turn (first audio frame after the last reply) with scripted frames."""

    def __init__(self, turns):
        self.turns = list(turns)
        self.q: asyncio.Queue = asyncio.Queue()
        self.sent: list = []
        self._armed = True
        self.q.put_nowait(json.dumps({"type": "session.ready", "session_id": "sess1"}))

    async def send(self, data):
        self.sent.append(data)
        if isinstance(data, bytes) and self._armed:
            self._armed = False
            for m in self.turns.pop(0):
                self.q.put_nowait(json.dumps(m))

    async def recv(self):
        msg = await self.q.get()
        if json.loads(msg)["type"] == "turn.complete":
            self._armed = True
        return msg

    async def __aenter__(self):
        return self

    async def __aexit__(self, *a):
        return False


def test_audio_run_end_to_end_with_fake_socket(tmp_path):
    for i in (1, 2):
        _wav(tmp_path / f"S07_A_{i}.wav")
    script = {"id": "S07", "voices": ["A"], "gate": "saved", "saved_paise": 50000,
              "turns": [{"tools": ["hisaab_draft"], "card": "entry_confirm"},
                        {"tools": ["hisaab_confirm"], "card": "entry_saved"}]}  # fmt: skip
    ws = FakeWS([
        [{"type": "card", "card_type": "entry_confirm", "payload": {}}, {"type": "turn.complete"}],
        [{"type": "card", "card_type": "entry_saved", "payload": {"amount_paise": 50000}},
         {"type": "turn.complete"}],
    ])  # fmt: skip

    logs = [
        {"message": "tool done", "tool": "hisaab_draft"},
        {"message": "tool done", "tool": "hisaab_confirm"},
    ]
    results, missing = asyncio.run(
        audio.run_all(
            "https://svc.example", "tok", tmp_path, [script], project=None, pace=0, only=None,
            get_logs=lambda sid, project: logs if sid == "sess1" else [],
            connect=lambda url, headers: ws,
        )
    )  # fmt: skip
    assert missing == [] and len(results) == 1 and results[0].ok, results[0].failures
    assert results[0].gate == "saved"
    assert json.loads(ws.sent[0])["type"] == "session.start"


def test_missing_clips_are_reported_not_run(tmp_path):
    manifest = audio.load_manifest()
    results, missing = asyncio.run(
        audio.run_all("https://x", "t", tmp_path, manifest[:1], project=None, pace=0, only=None)
    )
    assert results == [] and missing == ["S01_A_1.wav", "S01_B_1.wav"]


def test_audio_turn_waits_for_cards_after_turn_complete(tmp_path, monkeypatch):
    # Live server: turn.complete follows the model's preamble; the Tool card comes after it.
    monkeypatch.setattr(audio, "QUIET_S", 0.05)
    for i in (1, 2):
        _wav(tmp_path / f"S07_A_{i}.wav")
    script = {"id": "S07", "voices": ["A"], "gate": "saved", "saved_paise": 50000,
              "turns": [{"tools": ["hisaab_draft"], "card": "entry_confirm"},
                        {"tools": ["hisaab_confirm"], "card": "entry_saved"}]}  # fmt: skip
    ws = FakeWS([
        [{"type": "turn.complete"}, {"type": "card", "card_type": "entry_confirm", "payload": {}}],
        [{"type": "turn.complete"},
         {"type": "card", "card_type": "entry_saved", "payload": {"amount_paise": 50000}}],
    ])  # fmt: skip
    logs = [
        {"message": "tool done", "tool": "hisaab_draft"},
        {"message": "tool done", "tool": "hisaab_confirm"},
    ]
    results, _ = asyncio.run(
        audio.run_all(
            "https://svc.example", "tok", tmp_path, [script], project=None, pace=0, only=None,
            get_logs=lambda sid, project: logs, connect=lambda url, headers: ws,
        )
    )  # fmt: skip
    assert results[0].ok, results[0].failures
