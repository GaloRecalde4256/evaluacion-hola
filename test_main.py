from io import BytesIO
import os
import unittest
from urllib.error import URLError
from unittest.mock import patch

from main import app


class HolaServiceTests(unittest.TestCase):
    def setUp(self):
        app.config["TESTING"] = True
        self.client = app.test_client()

    def test_hola_endpoint_calls_chao(self):
        chao_response = BytesIO(b"chao")

        with patch.dict(os.environ, {"CHAO_URL": "http://evaluacion-chao:8000/chao"}):
            with patch("main.urlopen", return_value=chao_response) as get:
                response = self.client.get("/hola")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.get_data(as_text=True), "chao")
        get.assert_called_once_with("http://evaluacion-chao:8000/chao", timeout=5)

    def test_hola_requires_chao_url(self):
        with patch.dict(os.environ, {}, clear=True):
            response = self.client.get("/hola")

        self.assertEqual(response.status_code, 500)

    def test_hola_reports_unavailable_chao(self):
        with patch.dict(os.environ, {"CHAO_URL": "http://evaluacion-chao:8000/chao"}):
            with patch(
                "main.urlopen",
                side_effect=URLError("connection failed"),
            ):
                response = self.client.get("/hola")

        self.assertEqual(response.status_code, 502)

    def test_live_endpoint_does_not_depend_on_chao(self):
        response = self.client.get("/live")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.get_data(as_text=True), "ok")


if __name__ == "__main__":
    unittest.main()
