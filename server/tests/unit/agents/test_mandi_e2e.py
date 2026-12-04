"""Price question -> Tool calls -> Cards, through the gateway with FakeVoiceProvider."""

from starlette.testclient import TestClient

from sarathi.coordinator.agents import default_agents
from sarathi.coordinator.coordinator import Coordinator
from sarathi.voice import ToolCall
from sarathi.voice.fake import FakeVoiceProvider
from tests.unit.agents.test_mandi import DEWAS, INDORE, make_store
from tests.unit.coordinator.support import Clock, app_for

START = {
    "type": "session.start", "id": "c-001", "ts": "2026-11-20T06:30:00+05:30",
    "mode": "talk", "client_version": "0.1.0+1", "screen": "home", "locale": "hi",
}  # fmt: skip
END = {"type": "session.end", "id": "c-099", "ts": "2026-11-20T06:31:00+05:30"}


async def test_aaj_soybean_ka_bhav_sends_price_today_and_mandi_compare_cards():
    store = await make_store(INDORE, DEWAS)
    farmer = await store.get_farmer("f1")
    await store.put_farmer(farmer.model_copy(update={"id": "demo_ramesh"}))
    clock = Clock()
    coord = Coordinator(store, default_agents(), now=clock)
    provider = FakeVoiceProvider(
        [
            ToolCall("c1", "get_prices_today", {"crop": "soybean"}),
            ToolCall("c2", "compare_mandis", {"crop": "soybean"}),
        ]
    )
    with TestClient(app_for(provider, coord, clock)).websocket_connect(
        "/v1/live", headers={"Authorization": "Bearer good"}
    ) as ws:
        ws.send_json(START)
        assert ws.receive_json()["type"] == "session.ready"
        ws.send_bytes(b"\x00" * 1280)
        msgs = [ws.receive_json() for _ in range(6)]
        ws.send_json(END)
        assert ws.receive_json()["type"] == "session.closed"

    cards = [m for m in msgs if m["type"] == "card"]
    assert [c["card_type"] for c in cards] == ["price_today", "mandi_compare"]
    assert cards[0]["payload"]["rows"][0]["change_paise"] == 12000
    assert [s["agent"] for s in msgs if s["type"] == "agent.status"][0] == "mandi"
