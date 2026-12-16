import unittest
from unittest.mock import patch
import requests
from app import app  # Change 'app' if your file is named differently

SAMPLE_BOOKS = [
    {"id": 1, "title": "Dune", "genre": "Sci-Fi"},
    {"id": 2, "title": "Foundation", "genre": "Sci-Fi"},
    {"id": 3, "title": "Neuromancer", "genre": "Sci-Fi"},
    {"id": 4, "title": "The Hobbit", "genre": "Fantasy"},
]

SAMPLE_ORDERS = [
    {"bookId": 1, "customer": "Alice", "quantity": 2, "unitPrice": 15.00},
    {"bookId": 2, "customer": "Alice", "quantity": 1, "unitPrice": 12.50},
    {"bookId": 3, "customer": "Bob", "quantity": 5, "unitPrice": 10.00},
    {"bookId": 4, "customer": "Charlie", "quantity": 1, "unitPrice": 20.00},
]


class TestInsightsService(unittest.TestCase):
    def setUp(self):
        self.client = app.test_client()

    def test_health_endpoint(self):
        res = self.client.get("/health")
        self.assertEqual(res.status_code, 200)
        self.assertEqual(res.get_json(), {"status": "ok", "service": "insights-python"})

    @patch("app.get_orders", return_value=SAMPLE_ORDERS)
    @patch("app.get_books", return_value=SAMPLE_BOOKS)
    def test_recommendations_also_bought_and_genre_fallback(self, mock_books, mock_orders):
        # Alice bought book 1 and book 2. Book 3 is also Sci-Fi (fallback).
        res = self.client.get("/api/recommendations?bookId=1")
        self.assertEqual(res.status_code, 200)

        data = res.get_json()
        self.assertEqual(data["bookId"], 1)
        recs = data["recommendations"]

        # Book 2 should be 1st (alsoBought=1), Book 3 should be 2nd (same genre, unitsSold=5)
        self.assertEqual(len(recs), 2)
        self.assertEqual(recs[0]["id"], 2)
        self.assertEqual(recs[0]["alsoBought"], 1)
        self.assertEqual(recs[1]["id"], 3)
        self.assertEqual(recs[1]["alsoBought"], 0)

    @patch("app.get_orders", return_value=SAMPLE_ORDERS)
    @patch("app.get_books", return_value=SAMPLE_BOOKS)
    def test_sales_report(self, mock_books, mock_orders):
        res = self.client.get("/api/reports/sales")
        self.assertEqual(res.status_code, 200)

        data = res.get_json()
        self.assertEqual(data["orders"], 4)
        # (2*15.0) + (1*12.5) + (5*10.0) + (1*20.0) = 112.5
        self.assertEqual(data["totalRevenue"], 112.5)
        # Highest revenue book should be first (Book 3 = $50.0)
        self.assertEqual(data["books"][0]["bookId"], 3)
        self.assertEqual(data["books"][0]["revenue"], 50.0)

    @patch("app.get_books", side_effect=requests.RequestException("Connection refused"))
    def test_upstream_service_failure_returns_502(self, mock_books):
        res = self.client.get("/api/reports/sales")
        self.assertEqual(res.status_code, 502)
        self.assertIn("upstream service failed", res.get_json()["error"])


if __name__ == "__main__":
    unittest.main()
