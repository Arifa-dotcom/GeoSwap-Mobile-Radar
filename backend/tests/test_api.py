from fastapi.testclient import TestClient

from main import app
import main


class NoDatabase:
    pass


def test_health():
    client = TestClient(app)
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_discover_has_default_radius(monkeypatch):
    class FakeDb:
        def execute(self, statement):
            class Result:
                def all(self):
                    return []
            return Result()

    app.dependency_overrides[main.get_db] = lambda: FakeDb()
    try:
        client = TestClient(app)
        response = client.get("/discover", params={"latitude": 31.5204, "longitude": 74.3587})
        assert response.status_code == 200
        assert response.json()["radius_km"] == 5.0
    finally:
        app.dependency_overrides.clear()


def test_reservation_lock_rejects_unavailable_item(monkeypatch):
    class FakeListing:
        def __init__(self, item_id):
            self.item_id = item_id
            self.listing_status = "Reserved"

    class FakeDb:
        def scalars(self, statement):
            return self

        def all(self):
            return [FakeListing(1), FakeListing(2)]

    fake_db = FakeDb()
    try:
        from negotiation import _lock_swap_items

        _lock_swap_items(fake_db, 1, 2)
        assert False, "Unavailable item should be rejected"
    except Exception as exc:
        assert "not available" in str(exc) or "listing" in str(exc)


def test_verified_user_can_propose_own_available_item_for_target_owner():
    from types import SimpleNamespace

    from negotiation import create_proposal
    from schemas import ProposalCreate

    class Listing:
        def __init__(self, item_id, owner_id):
            self.item_id = item_id
            self.owner_id = owner_id
            self.listing_status = "Available"

    class FakeDb:
        listings = [Listing(1, 10), Listing(2, 20)]
        trade = None

        def scalars(self, statement):
            return self

        def all(self):
            return self.listings

        def add(self, trade):
            self.trade = trade

        def commit(self):
            pass

        def refresh(self, trade):
            trade.trans_id = 100

    result = create_proposal(
        ProposalCreate(
            receiver_id=20,
            item_a_id=1,
            item_b_id=2,
            note="Meet near campus",
        ),
        user=SimpleNamespace(user_id=10),
        db=FakeDb(),
    )

    assert result["status"] == "Pending"
    assert result["item_a_id"] == 1
    assert result["item_b_id"] == 2


def test_moderation_requires_moderator():
    from fastapi import HTTPException

    try:
        main.require_moderator(user=type("User", (), {"account_role": "User"})())
        assert False
    except HTTPException as exc:
        assert exc.status_code == 403


def test_fuzz_coordinates_are_repeatable_but_not_exact():
    from main import fuzz_coordinates

    exact = (31.5204, 74.3587)
    fuzzed = fuzz_coordinates(*exact, item_id=42)
    assert fuzzed != exact
    assert fuzzed == fuzz_coordinates(*exact, item_id=42)
    assert abs(fuzzed[0] - exact[0]) < 0.003
    assert abs(fuzzed[1] - exact[1]) < 0.003
