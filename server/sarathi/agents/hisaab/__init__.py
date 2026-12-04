"""Hisaab Agent: money entries (draft -> confirm -> undo), party lookup, Balances."""

from pathlib import Path

from sarathi.agents.hisaab import reports, workers
from sarathi.agents.hisaab import tools as t
from sarathi.agents.hisaab.cards import draft_card
from sarathi.coordinator.registry import ActionDef, Agent, ToolDef

AGENT = Agent(
    name="hisaab",
    package=Path(__file__).parent,
    tools=(
        ToolDef(
            "find_party", "Find a person in the books by name.", t.PartyArgs, t.find_party_tool
        ),
        ToolDef(
            "hisaab_draft",
            "Start a money entry (payment, advance, purchase, repayment, sale); not saved yet.",
            t.DraftArgs,
            t.hisaab_draft,
            "write",
        ),
        ToolDef(
            "hisaab_amend",
            "Change or complete the open entry draft.",
            t.AmendArgs,
            t.hisaab_amend,
            "write",
        ),
        ToolDef(
            "hisaab_confirm",
            "Save the draft. Only after the farmer said yes.",
            t.DraftRef,
            t.hisaab_confirm,
            "write",
        ),
        ToolDef("hisaab_cancel", "Discard the open draft.", t.DraftRef, t.hisaab_cancel, "write"),
        ToolDef(
            "hisaab_undo",
            "Remove a saved entry; entry_id 'last' for the latest.",
            t.UndoArgs,
            t.hisaab_undo,
            "write",
        ),
        ToolDef("get_balance", "How much is owed to or by a person.", t.BalanceArgs, t.get_balance),
        ToolDef(
            "hisaab_draft_worker",
            "Start adding a worker with Terms (yearly, daily or per unit); not saved yet.",
            workers.WorkerArgs,
            workers.hisaab_draft_worker,
            "write",
        ),
        ToolDef(
            "hisaab_draft_attendance",
            "One Draft for a day's attendance and piece work; call again to add more people.",
            workers.AttendanceArgs,
            workers.hisaab_draft_attendance,
            "write",
        ),
        ToolDef(
            "get_totals",
            "Sales, costs by category and profit for the season or a month.",
            reports.TotalsArgs,
            reports.get_totals,
        ),
        ToolDef(
            "list_entries",
            "Recent saved entries, optionally for one person, kind or since a date.",
            reports.ListArgs,
            reports.list_entries,
        ),
    ),  # fmt: skip
    actions=(
        ActionDef("entry_confirm", "confirm", t.tap_confirm),
        ActionDef("entry_confirm", "cancel", t.tap_cancel),
        ActionDef("entry_saved", "undo", t.tap_undo),
        ActionDef("clarify", "choose", t.tap_choose),
    ),
    draft_card=draft_card,
    summary_today=reports.summary_today,
)
