"""Gunicorn settings — all overridable via GUNICORN_* env vars."""
import os
import shutil

# Container must listen on all interfaces; /tmp is an emptyDir (root FS is read-only)
bind = "0.0.0.0:5000"  # nosec B104
workers = int(os.environ.get("GUNICORN_WORKERS", "2"))
threads = int(os.environ.get("GUNICORN_THREADS", "2"))
timeout = int(os.environ.get("GUNICORN_TIMEOUT", "30"))
graceful_timeout = int(os.environ.get("GUNICORN_GRACEFUL_TIMEOUT", "25"))
keepalive = int(os.environ.get("GUNICORN_KEEPALIVE", "75"))  # > ALB idle timeout (60s)
max_requests = 1000
max_requests_jitter = 100
worker_tmp_dir = "/tmp"  # nosec B108
accesslog = "-"
errorlog = "-"
access_log_format = (
    '{"remote":"%(h)s","method":"%(m)s","path":"%(U)s","status":%(s)s,'
    '"bytes":"%(B)s","duration_us":%(D)s,"ua":"%(a)s"}'
)
forwarded_allow_ips = "*"  # behind the ALB; only reachable via the ingress (NetworkPolicy)


def on_starting(server):
    prom_dir = os.environ.get("PROMETHEUS_MULTIPROC_DIR")
    if prom_dir:
        shutil.rmtree(prom_dir, ignore_errors=True)
        os.makedirs(prom_dir, exist_ok=True)



def child_exit(server, worker):
    if os.environ.get("PROMETHEUS_MULTIPROC_DIR"):
        from prometheus_flask_exporter.multiprocess import GunicornInternalPrometheusMetrics
        GunicornInternalPrometheusMetrics.mark_process_dead_on_child_exit(worker.pid)
