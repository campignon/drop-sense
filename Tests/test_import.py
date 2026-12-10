import copy
import io
import json
import os
import tempfile
import unittest
from contextlib import redirect_stderr
from pathlib import Path
from unittest.mock import Mock, call, patch
from urllib.error import HTTPError
from urllib.request import HTTPRedirectHandler

from scripts.update_drops import ENDPOINT, FIRST, SnapshotChanged, read_api_key, update


class ImportTest(unittest.TestCase):
    def setUp(self):
        environment = patch.dict(os.environ, {"EVERLOOT_API_KEY": ""})
        environment.start()
        self.addCleanup(environment.stop)
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.output = Path(directory.name) / "Drops.lua"
        self.output.write_bytes(b"previous")
        self.next = "/api/rollups/drops?limit=500&offset=2"
        self.pages = [{
            "rates": [
                {"sourceNpcId": 11, "itemId": 12, "kills": 1, "drops": 1},
                {"sourceObjectId": 11, "itemId": 18, "kills": 5, "drops": 1},
            ],
            "unreachable": False, "measuredZeros": [], "offset": 0, "total": 4,
            "totalRates": 3, "next": self.next, "dataAsOf": "2026-11-30T12:00:00Z",
            "attribution": {"credit": "Data from Everloot (https://everloot.app), CC BY-SA 4.0."},
        }]
        second = copy.deepcopy(self.pages[0])
        second.update(rates=[{"sourceNpcId": 13, "itemId": 15, "kills": 100, "drops": 3}],
                      offset=2, next=None, measuredZeros=[{"sourceNpcId": 4415, "kills": 3}])
        self.pages.append(second)

    def fetch(self, url):
        if url == FIRST:
            return self.pages[0]
        self.assertEqual(url, "https://everloot.app" + self.next)
        return self.pages[1]

    def test_complete(self):
        creatures, measured, _ = update(self.output, self.fetch)
        self.assertEqual(creatures, {11: (1, {12: 1}), 13: (100, {15: 3})})
        self.assertEqual(measured, {4415: 3})
        self.assertIn("[11]={1,12,1}", self.output.read_text())
        self.assertNotIn("4415", self.output.read_text())

    def test_dotenv_key_is_used_for_the_import(self):
        del os.environ["EVERLOOT_API_KEY"]
        dotenv = self.output.parent / ".env"
        dotenv.write_text('# Local settings\nOTHER=unused\nEVERLOOT_API_KEY="test-only-token" # local\n',
                          encoding="utf-8-sig")
        responses = [io.BytesIO(json.dumps(page).encode()) for page in self.pages]
        with patch("scripts.update_drops.ROOT", dotenv.parent):
            with patch("scripts.update_drops.urlopen", side_effect=responses) as http:
                update(self.output)
        requests = [entry.args[0] for entry in http.call_args_list]
        self.assertEqual(requests[0].full_url, ENDPOINT + "?limit=5000")
        self.assertTrue(all(req.get_header("Authorization") == "Bearer test-only-token" for req in requests))
        self.assertNotIn("test-only-token", self.output.read_text())
        self.assertNotIn("EVERLOOT_API_KEY", os.environ)

    def test_dotenv_is_optional_and_environment_has_priority(self):
        del os.environ["EVERLOOT_API_KEY"]
        dotenv = self.output.parent / ".env"
        with patch("scripts.update_drops.ROOT", dotenv.parent):
            self.assertEqual(read_api_key(), "")
            dotenv.write_text("EVERLOOT_API_KEY=\n", encoding="utf-8")
            self.assertEqual(read_api_key(), "")
            dotenv.write_text("EVERLOOT_API_KEY=file-token\n", encoding="utf-8")
            self.assertEqual(read_api_key(), "file-token")
            for value in ("environment-token", ""):
                with patch.dict(os.environ, {"EVERLOOT_API_KEY": value}):
                    self.assertEqual(read_api_key(), value)

    def test_api_key_changes_requests_but_not_exported_data(self):
        outputs = []
        token = "test-only-token"
        for key, limit in [("", 500), (token, 5000)]:
            with self.subTest(limit=limit):
                second_url = f"{ENDPOINT}?limit={limit}&offset=2"
                pages = [dict(self.pages[0], next=second_url), self.pages[1]]
                responses = [io.BytesIO(json.dumps(page).encode()) for page in pages]
                with patch.dict(os.environ, {"EVERLOOT_API_KEY": key}):
                    with patch("scripts.update_drops.urlopen", side_effect=responses) as http:
                        update(self.output)
                requests = [entry.args[0] for entry in http.call_args_list]
                self.assertEqual([req.full_url for req in requests], [f"{ENDPOINT}?limit={limit}", second_url])
                for req in requests:
                    self.assertEqual(req.get_header("Authorization"), f"Bearer {key}" if key else None)
                    redirect = HTTPRedirectHandler().redirect_request(req, None, 302, "", {}, "https://example.org/")
                    self.assertIsNone(redirect.get_header("Authorization"))
                outputs.append(self.output.read_bytes())
        self.assertEqual(outputs[0], outputs[1])
        self.assertNotIn(token.encode(), outputs[1])

    def test_invalid_key_errors_preserve_data_and_omit_the_key(self):
        for key, status in [("test-only-token\ninvalid", None), ("test-only-token", 401)]:
            with self.subTest(status=status), patch.dict(os.environ, {"EVERLOOT_API_KEY": key}):
                with patch("scripts.update_drops.urlopen") as http:
                    if status:
                        http.side_effect = HTTPError(FIRST, status, "Unauthorized", {}, None)
                    with self.assertRaises((ValueError, OSError)) as caught:
                        update(self.output)
                    self.assertEqual(http.call_count, 1 if status else 0)
                self.assertIn("EVERLOOT_API_KEY", str(caught.exception))
                self.assertNotIn("test-only-token", str(caught.exception))
                self.assertEqual(self.output.read_bytes(), b"previous")

    def test_snapshot_change_restarts_with_fresh_pages(self):
        first, second = self.pages
        stamp = "2026-11-30T12:10:00Z"
        new_first = dict(first, dataAsOf=stamp, rates=[
            {"sourceNpcId": 20, "itemId": 21, "kills": 4, "drops": 2}, first["rates"][1]])
        new_second = dict(second, dataAsOf=stamp)
        read = Mock(side_effect=[first, new_second, new_first, new_second])
        diagnostics = io.StringIO()
        with redirect_stderr(diagnostics):
            creatures, measured, actual_stamp = update(self.output, read)
        page_two = "https://everloot.app" + self.next
        self.assertEqual(read.call_args_list, [call(FIRST), call(page_two)] * 2)
        self.assertIn("offset 2 (dataAsOf:", diagnostics.getvalue())
        self.assertEqual((creatures, measured, actual_stamp),
                         ({20: (4, {21: 2}), 13: (100, {15: 3})}, {4415: 3}, stamp))
        self.assertNotIn("[11]=", self.output.read_text())
        self.assertIn(stamp, self.output.read_text())

    def test_repeated_snapshot_change_preserves_previous_database(self):
        self.pages[1].update(total=5, totalRates=4)
        read = Mock(wraps=self.fetch)
        with redirect_stderr(io.StringIO()), self.assertRaisesRegex(SnapshotChanged, "totalRates: 3 -> 4"):
            update(self.output, read)
        self.assertEqual(read.call_count, 4)
        self.assertEqual(self.output.read_bytes(), b"previous")

    def test_rate_limit_reports_retry_after_without_restarting(self):
        error = HTTPError(FIRST, 429, "Too Many Requests", {"Retry-After": "120"}, None)
        with patch("scripts.update_drops.urlopen", side_effect=error) as request:
            with self.assertRaisesRegex(OSError, "HTTP 429.*Retry in 120 seconds"):
                update(self.output)
        request.assert_called_once()
        self.assertEqual(self.output.read_bytes(), b"previous")

    def test_failure_after_first_page_preserves_bytes(self):
        for change in ({"unreachable": True}, {"stats": {"unreachable": True}},
                       {"offset": 1},
                       {"rates": []}, {"next": FIRST},
                       {"rates": [{"sourceNpcId": 11, "itemId": 12, "kills": 1, "drops": 1}]},
                       {"rates": [{"sourceNpcId": 11, "itemId": 99, "kills": 1, "drops": 2}]}):
            with self.subTest(change=change):
                original = self.pages[1]
                self.pages[1] = dict(original, **change)
                read = Mock(wraps=self.fetch)
                with self.assertRaises(ValueError):
                    update(self.output, read)
                self.assertEqual(read.call_count, 2)
                self.assertEqual(self.output.read_bytes(), b"previous")
                self.pages[1] = original

    def test_missing_page_and_foreign_next(self):
        def disconnected(url):
            if url != FIRST:
                raise OSError("disconnected")
            return self.pages[0]
        with self.assertRaises(OSError):
            update(self.output, disconnected)
        for key in ("rates", "next", "unreachable"):
            page = dict(self.pages[0])
            del page[key]
            with self.assertRaises(KeyError):
                update(self.output, lambda _: page)
        self.pages[0]["next"] = "https://example.org/api/rollups/drops"
        with self.assertRaises(ValueError):
            update(self.output, self.fetch)
        self.assertEqual(self.output.read_bytes(), b"previous")


if __name__ == "__main__":
    unittest.main()
