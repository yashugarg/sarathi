"""Hisaab Agent: money entries (draft -> confirm -> undo), party lookup, Balances."""

from pathlib import Path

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
    ),  # fmt: skip
    actions=(
        ActionDef("entry_confirm", "confirm", t.tap_confirm),
        ActionDef("entry_confirm", "cancel", t.tap_cancel),
        ActionDef("entry_saved", "undo", t.tap_undo),
        ActionDef("clarify", "choose", t.tap_choose),
    ),
    draft_card=draft_card,
)
