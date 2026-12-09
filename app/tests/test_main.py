"""Unit tests for the Campus Feedback API. They need no database: the tests that
store or read feedback replace the database connection with a fake one.

    python -m pytest app        (from the repo root)
"""

from contextlib import contextmanager
from datetime import datetime, timezone

import pytest
from fastapi.testclient import TestClient

import main

client = TestClient(main.app)


class FakeResult:
    def fetchone(self):
        return (1,)

    def fetchall(self):
        return [(1, "hello", "pod-x", datetime(2026, 12, 11, 9, 0, tzinfo=timezone.utc))]


class FakeConnection:
    def execute(self, *args, **kwargs):
        return FakeResult()


@pytest.fixture
def fake_db(monkeypatch):
    @contextmanager
    def db():
        yield FakeConnection()

    monkeypatch.setattr(main, "db", db)


def test_info_reports_version_and_pod():
    response = client.get("/api/info")
    assert response.status_code == 200
    body = response.json()
    assert {"version", "pod", "banner"} <= body.keys()


def test_liveness_ok():
    assert client.get("/healthz/live").status_code == 200


def test_readiness_ok():
    assert client.get("/healthz/ready").status_code == 200


def test_empty_feedback_rejected():
    assert client.post("/api/feedback", json={"text": ""}).status_code == 422


def test_feedback_over_500_characters_rejected():
    assert client.post("/api/feedback", json={"text": "a" * 501}).status_code == 422


def test_feedback_of_500_characters_accepted(fake_db):
    response = client.post("/api/feedback", json={"text": "a" * 500})
    assert response.status_code == 201
    assert response.json()["id"] == 1


def test_list_feedback(fake_db):
    response = client.get("/api/feedback")
    assert response.status_code == 200
    records = response.json()["records"]
    assert len(records) == 1
    assert records[0]["text"] == "hello"


def test_version_header():
    response = client.get("/api/info")
    assert response.headers["X-App-Version"] == main.VERSION
