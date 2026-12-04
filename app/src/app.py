import json
import logging
import os
import sys
from datetime import datetime, timezone

from flask import Flask, jsonify
from werkzeug.exceptions import HTTPException

from .cart_store import build_cart_store
from .routes import main

SECURITY_HEADERS = {
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Content-Security-Policy": "default-src 'none'; frame-ancestors 'none'",
    "Strict-Transport-Security": "max-age=31536000; includeSubDomains",
    "Cache-Control": "no-store",
}


class JsonFormatter(logging.Formatter):
    def format(self, record):
        payload = {
            "ts": datetime.now(timezone.utc).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "msg": record.getMessage(),
        }
        if record.exc_info:
            payload["exc"] = self.formatException(record.exc_info)
        return json.dumps(payload)


def configure_logging():
    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(JsonFormatter())
    root = logging.getLogger()
    root.handlers = [handler]
    root.setLevel(os.environ.get("LOG_LEVEL", "INFO"))


def _init_metrics(app):
    """Expose /metrics. Under gunicorn, metrics are aggregated across workers
    via PROMETHEUS_MULTIPROC_DIR (set in the Dockerfile / gunicorn.conf.py)."""
    if os.environ.get("PROMETHEUS_MULTIPROC_DIR"):
        from prometheus_flask_exporter.multiprocess import GunicornInternalPrometheusMetrics as Metrics
    else:
        from prometheus_flask_exporter import PrometheusMetrics as Metrics
    metrics = Metrics(app, group_by="endpoint", excluded_paths=["/health", "/ready", "/metrics"])
    metrics.info("app_info", "Flask store", version=os.environ.get("APP_VERSION", "dev"))


def create_app(cart_store=None, enable_metrics=True):
    configure_logging()
    app = Flask(__name__)
    app.config["SESSION_COOKIE_SECURE"] = os.environ.get("COOKIE_SECURE", "false").lower() == "true"
    app.extensions["cart_store"] = cart_store or build_cart_store()
    app.register_blueprint(main)

    @app.after_request
    def _security_headers(response):
        for header, value in SECURITY_HEADERS.items():
            response.headers.setdefault(header, value)
        return response

    @app.errorhandler(HTTPException)
    def _http_error(exc):
        return jsonify({"error": exc.description}), exc.code

    @app.errorhandler(Exception)
    def _unhandled(exc):
        app.logger.exception("Unhandled error")
        return jsonify({"error": "Internal server error"}), 500

    if enable_metrics:
        _init_metrics(app)
    return app


if __name__ == "__main__":
    create_app().run(host="127.0.0.1", port=5000)
