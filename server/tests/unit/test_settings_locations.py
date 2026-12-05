from sarathi.settings import Settings


def test_model_locations_default_to_where_vertex_serves_them(monkeypatch):
    # ADR-0006 exception: Live is us-central1 only, gemini-3.8-flash is `global` only.
    for var in ("GCP_LOCATION", "DIAG_LOCATION"):
        monkeypatch.delenv(var, raising=False)
    s = Settings(_env_file=None)
    assert (s.gcp_location, s.diag_location) == ("us-central1", "global")
