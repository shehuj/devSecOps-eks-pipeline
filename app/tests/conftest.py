import pytest

from src.app import create_app
from src.cart_store import InMemoryCartStore


@pytest.fixture
def cart_store():
    return InMemoryCartStore()


@pytest.fixture
def app(cart_store):
    # Fresh app + fresh store per test — no shared state between tests
    app = create_app(cart_store=cart_store, enable_metrics=False)
    app.config["TESTING"] = True
    return app


@pytest.fixture
def client(app):
    return app.test_client()
