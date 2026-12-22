from fastapi.testclient import TestClient

from main import app


def test_admin_queues_and_logs_require_authentication():
    client = TestClient(app)
    for path in (
        "/admin/queue/users",
        "/admin/queue/listings",
        "/admin/queue/reports",
        "/admin/logs",
    ):
        response = client.get(path)
        assert response.status_code == 401
