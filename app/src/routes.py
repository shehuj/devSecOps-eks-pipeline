import secrets

from flask import Blueprint, current_app, g, jsonify, request

from .cart_store import CartFullError
from .models import PRODUCTS, find_product

main = Blueprint("main", __name__)

CART_COOKIE = "cart_id"
MAX_QUANTITY = 100


def _store():
    return current_app.extensions["cart_store"]


def _cart_id() -> str:
    cart_id = request.cookies.get(CART_COOKIE)
    if not cart_id or len(cart_id) > 64:
        cart_id = secrets.token_urlsafe(24)
        g.new_cart_id = cart_id
    return cart_id


@main.after_app_request
def _set_cart_cookie(response):
    new_id = g.pop("new_cart_id", None)
    if new_id:
        response.set_cookie(
            CART_COOKIE, new_id, httponly=True, samesite="Lax",
            secure=current_app.config.get("SESSION_COOKIE_SECURE", False),
            max_age=86400,
        )
    return response


@main.route("/health")
def health():
    """Liveness: the process is up and serving requests."""
    return jsonify({"status": "healthy"}), 200


@main.route("/ready")
def ready():
    """Readiness: dependencies (cart store) are reachable."""
    if not _store().ping():
        return jsonify({"status": "unavailable"}), 503
    return jsonify({"status": "ready"}), 200


@main.route("/products")
def get_products():
    return jsonify([p.to_dict() for p in PRODUCTS.values()])


@main.route("/products/<int:product_id>")
def get_product(product_id):
    product = find_product(product_id)
    if not product:
        return jsonify({"error": "Product not found"}), 404
    return jsonify(product.to_dict())


@main.route("/cart", methods=["GET"])
def get_cart():
    return jsonify(_store().get(_cart_id()))


def _positive_int(value):
    # bool is a subclass of int — reject it explicitly
    if isinstance(value, bool) or not isinstance(value, int):
        return None
    return value if value > 0 else None


@main.route("/cart", methods=["POST"])
def add_to_cart():
    data = request.get_json(silent=True)
    if not isinstance(data, dict) or "product_id" not in data:
        return jsonify({"error": "product_id required"}), 400

    product_id = _positive_int(data["product_id"])
    if product_id is None:
        return jsonify({"error": "product_id must be a positive integer"}), 400

    quantity = _positive_int(data.get("quantity", 1))
    if quantity is None or quantity > MAX_QUANTITY:
        return jsonify({"error": f"quantity must be an integer between 1 and {MAX_QUANTITY}"}), 400

    product = find_product(product_id)
    if not product:
        return jsonify({"error": "Product not found"}), 404
    if quantity > product.stock:
        return jsonify({"error": "Insufficient stock"}), 409

    try:
        _store().add(_cart_id(), {
            "product_id": product.id,
            "name": product.name,
            "quantity": quantity,
            "price": product.price,
        })
    except CartFullError:
        return jsonify({"error": "Cart is full"}), 409
    return jsonify({"message": "Added to cart"}), 201
