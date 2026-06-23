"""
Minimal Python API built with Flask.

Endpoints:
  GET /api/python/hello   -> JSON greeting + timestamp
  GET /api/python/health  -> JSON health check

Flask-CORS is enabled so the browser frontend (different origin) can call it.
Deployed by Ansible: install python3/pip, pip-install flask + flask-cors,
copy this file, and run it under a systemd-style service.
"""
import os
from datetime import datetime, timezone

from flask import Flask, jsonify
from flask_cors import CORS

app = Flask(__name__)
CORS(app)  # allow cross-origin calls from the HTML frontend

PORT = int(os.environ.get("PYTHON_API_PORT", "5000"))


@app.route("/api/python/hello")
def hello():
    return jsonify(
        service="python-api",
        message="Hello from the Python API running on Rocky Linux!",
        language="Python",
        timestamp=datetime.now(timezone.utc).isoformat(),
    )


@app.route("/api/python/health")
def health():
    return jsonify(service="python-api", status="UP")


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=PORT)
