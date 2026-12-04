import pytest

from sarathi.agents.hisaab.parties import find_party
from sarathi.domain.ledger import Party, PartyKind


def p(id, name, *aliases):
    return Party(id=id, name=name, kind=PartyKind.LABOURER, aliases=list(aliases))


PARTIES = [p("ramu_patel", "रामू पटेल"), p("ramu_yadav", "रामू यादव"), p("shyam", "श्याम", "Shyamu")]


@pytest.mark.parametrize("query", ["श्याम", "Shyam", "shyam ji", "श्याम भैया", "shyaam", "Shyamu"])
def test_one_strong_match_across_scripts_honorifics_and_aliases(query):
    m = find_party(query, PARTIES)
    assert (m.status, m.party.id) == ("found", "shyam")


def test_a_shared_first_name_is_ambiguous_with_both_candidates():
    m = find_party("रामू", PARTIES)
    assert m.status == "ambiguous"
    assert {x.id for x in m.parties} == {"ramu_patel", "ramu_yadav"}


def test_the_full_name_picks_one_of_two_ramus_in_either_script():
    assert find_party("Ramu Yadav", PARTIES).party.id == "ramu_yadav"
    assert find_party("रामू पटेल जी", PARTIES).party.id == "ramu_patel"


def test_unknown_name_matches_nothing():
    assert find_party("गोपाल", PARTIES).status == "none"
