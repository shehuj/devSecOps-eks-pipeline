import pytest

from src.app import create_app
from src.cart_store import MAX_CART_ITEMS, InMemoryCartStore


def test_health(client):
    response = client.get("/health")
    assert response.status_code == 200
    assert response.get_json()["status"] == "healthy"


def test_ready(client):
    response = client.get("/ready")
    assert response.status_code == 200


def test_ready_unavailable(cart_store, client, monkeypatch):
    monkeypatch.setattr(cart_store, "ping", lambda: False)
    assert client.get("/ready").status_code == 503


def test_get_products(client):
    response = client.get("/products")
    assert response.status_code == 200
    products = response.get_json()
    assert len(products) > 0
    assert {"id", "name", "price", "stock"} <= products[0].keys()


def test_get_product(client):
    response = client.get("/products/1")
    assert response.status_code == 200
    assert response.get_json()["id"] == 1


def test_get_product_not_found(client):
    response = client.get("/products/9999")
    assert response.status_code == 404
    assert response.get_json()["error"] == "Product not found"


def test_unknown_route_returns_json_404(client):
    response = client.get("/nope")
    assert response.status_code == 404
    assert "error" in response.get_json()


def test_get_cart_empty(client):
    response = client.get("/cart")
    assert response.status_code == 200
    assert response.get_json() == []


def test_add_to_cart(client):
    response = client.post("/cart", json={"product_id": 1, "quantity": 2})
    assert response.status_code == 201
    assert response.get_json()["message"] == "Added to cart"
    cart = client.get("/cart").get_json()
    assert cart == [{"product_id": 1, "name": "Widget A", "quantity": 2, "price": 9.99}]


def test_carts_are_isolated_per_client(app):
    alice, bob = app.test_client(), app.test_client()
    alice.post("/cart", json={"product_id": 1})
    assert len(alice.get("/cart").get_json()) == 1
    assert bob.get("/cart").get_json() == []


def test_add_to_cart_no_product_id(client):
    assert client.post("/cart", json={}).status_code == 400


def test_add_to_cart_non_json(client):
    assert client.post("/cart", data="x", content_type="text/plain").status_code == 400


def test_add_to_cart_product_not_found(client):
    assert client.post("/cart", json={"product_id": 9999}).status_code == 404


@pytest.mark.parametrize("payload", [
    {"product_id": "1"},
    {"product_id": True},
    {"product_id": -1},
    {"product_id": 1, "quantity": 0},
    {"product_id": 1, "quantity": -5},
    {"product_id": 1, "quantity": "abc"},
    {"product_id": 1, "quantity": 1.5},
    {"product_id": 1, "quantity": 101},
])
def test_add_to_cart_invalid_input(client, payload):
    assert client.post("/cart", json=payload).status_code == 400


def test_add_to_cart_insufficient_stock(client):
    # Product 2 has stock 50
    assert client.post("/cart", json={"product_id": 2, "quantity": 51}).status_code == 409


def test_cart_full(client):
    for _ in range(MAX_CART_ITEMS):
        assert client.post("/cart", json={"product_id": 1}).status_code == 201
    assert client.post("/cart", json={"product_id": 1}).status_code == 409


def test_security_headers(client):
    response = client.get("/health")
    assert response.headers["X-Content-Type-Options"] == "nosniff"
    assert response.headers["X-Frame-Options"] == "DENY"
    assert "Content-Security-Policy" in response.headers


def test_unhandled_error_returns_json_500(client, cart_store, monkeypatch):
    def boom(_):
        raise RuntimeError("kaboom")
    monkeypatch.setattr(cart_store, "get", boom)
    response = client.get("/cart")
    assert response.status_code == 500
    assert response.get_json() == {"error": "Internal server error"}


def test_metrics_endpoint():
    app = create_app(cart_store=InMemoryCartStore(), enable_metrics=True)
    client = app.test_client()
    client.get("/products")
    response = client.get("/metrics")
    assert response.status_code == 200
    assert b"flask_http_request_total" in response.data
