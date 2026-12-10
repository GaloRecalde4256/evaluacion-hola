import os
from urllib.error import URLError
from urllib.request import urlopen

from flask import Flask, abort

app = Flask(__name__)


@app.get("/hola")
def hola():
    chao_url = os.environ.get("CHAO_URL")
    if not chao_url:
        app.logger.error("CHAO_URL is not configured")
        abort(500, description="CHAO_URL is not configured")

    try:
        with urlopen(chao_url, timeout=5) as response:
            return response.read().decode("utf-8")
    except URLError as exc:
        app.logger.warning("Request to CHAO_URL failed: %s", exc)
        abort(502, description="The CHAO service is unavailable")


@app.get("/live")
def health_live():
    return "ok"


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8000)
