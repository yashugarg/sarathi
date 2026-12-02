# 14: Hisaab: workers, attendance, totals

**What to build:** the rest of the Hisaab agent:

- `hisaab_draft_worker` (add a Worker with Terms);
- `hisaab_draft_attendance` (present / leave / half day plus Piece work in one Draft, with earnings previewed from Terms);
- `get_totals` (Season or month, optional category or Season id; covers "इस महीने कितना खर्च", "सीज़न में कितना मुनाफ़ा");
- `list_entries`;
- Cards `season_summary`, `month_totals` and `entry_list`;
- Hisaab `summary_today()` (top Balances due) for the Roundup.

**Blocked by:** 13 (same package). Follow the `summary_today()` shape 12 sets if it has merged; otherwise agree it in the PR.

**Status:** ready-for-agent

**Owns:** `server/sarathi/agents/hisaab/` (workers, queries)

**Refs:** PRD H-7, H-8, H-9, H-19, H-20, H-22, R-2; PRD §8 journey 6

- [ ] "रामू को साल भर के लिए 60,000 में रखा" → Worker Draft → confirm → Party with Yearly Terms
- [ ] "आज श्याम और गीता आए, रामू छुट्टी पर" + "गीता ने 40 किलो तोड़ा" → one attendance Draft with per-Worker earnings → confirm → Balances updated
- [ ] "सीज़न में कितना मुनाफ़ा?" on the demo seed → `season_summary` with the expected profit literal and the biggest cost category in `speak`
- [ ] Month totals by category match a hand-computed literal for November in the seed
