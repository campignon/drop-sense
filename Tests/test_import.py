import copy
import tempfile
import unittest
from pathlib import Path

from scripts.update_drops import FIRST, update


class ImportTest(unittest.TestCase):
    def setUp(self):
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

    def test_failure_after_first_page_preserves_bytes(self):
        for change in ({"unreachable": True}, {"stats": {"unreachable": True}},
                       {"total": 3}, {"dataAsOf": "different"}, {"offset": 1},
                       {"rates": []}, {"next": FIRST},
                       {"rates": [{"sourceNpcId": 11, "itemId": 12, "kills": 1, "drops": 1}]},
                       {"rates": [{"sourceNpcId": 11, "itemId": 99, "kills": 1, "drops": 2}]}):
            with self.subTest(change=change):
                original = self.pages[1]
                self.pages[1] = dict(original, **change)
                with self.assertRaises(ValueError):
                    update(self.output, self.fetch)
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
