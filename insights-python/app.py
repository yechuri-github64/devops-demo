"""insights-python: recommendations and sales reports for BookNook.

This service has NO database of its own. It asks the other services over HTTP:
  - catalog-java   -> the list of books   (CATALOG_URL)
  - orders-dotnet  -> the list of orders  (ORDERS_URL)
So it only works when Docker networking between containers is set up right.

  GET /api/recommendations?bookId=3  -> books bought by people who bought book 3,
                                        falling back to best sellers in the same genre
  GET /api/reports/sales             -> units and revenue per book
  GET /health                        -> {"status": "ok"}
"""
import os
from collections import Counter, defaultdict

import requests
from flask import Flask, jsonify, request

CATALOG_URL = os.environ.get("CATALOG_URL", "http://localhost:8080")
ORDERS_URL = os.environ.get("ORDERS_URL", "http://localhost:5000")
TIMEOUT = 3  # seconds; never wait forever on another service

app = Flask(__name__)


def get_books():
    r = requests.get(f"{CATALOG_URL}/api/books", timeout=TIMEOUT)
    r.raise_for_status()
    return r.json()


def get_orders():
    r = requests.get(f"{ORDERS_URL}/api/orders", timeout=TIMEOUT)
    r.raise_for_status()
    return r.json()


@app.get("/")
def home():
    return "Hello from insights-python!\n"


@app.get("/health")
def health():
    return jsonify(status="ok", service="insights-python")


@app.get("/api/recommendations")
def recommendations():
    book_id = request.args.get("bookId", type=int)
    try:
        books = {b["id"]: b for b in get_books()}
        orders = get_orders()
    except requests.RequestException as e:
        return jsonify(error=f"upstream service failed: {e}"), 502

    sold = Counter()
    by_customer = defaultdict(set)
    for o in orders:
        sold[o["bookId"]] += o["quantity"]
        by_customer[o["customer"]].add(o["bookId"])

    picks = Counter()
    if book_id is not None:
        # "people who bought this also bought..."
        for bought in by_customer.values():
            if book_id in bought:
                for other in bought - {book_id}:
                    picks[other] += 1
        # fill up with best sellers from the same genre
        genre = books.get(book_id, {}).get("genre")
        for bid, b in books.items():
            if bid != book_id and b["genre"] == genre:
                picks[bid] += 0  # make sure it is in the list
    else:
        picks = Counter({bid: 0 for bid in books})

    ranked = sorted(picks, key=lambda bid: (picks[bid], sold[bid]), reverse=True)
    result = [
        {"id": bid, "title": books[bid]["title"], "genre": books[bid]["genre"],
         "alsoBought": picks[bid], "unitsSold": sold[bid]}
        for bid in ranked if bid in books
    ][:3]
    return jsonify(bookId=book_id, recommendations=result)


@app.get("/api/reports/sales")
def sales_report():
    try:
        books = {b["id"]: b for b in get_books()}
        orders = get_orders()
    except requests.RequestException as e:
        return jsonify(error=f"upstream service failed: {e}"), 502

    rows = defaultdict(lambda: {"units": 0, "revenue": 0.0})
    for o in orders:
        rows[o["bookId"]]["units"] += o["quantity"]
        rows[o["bookId"]]["revenue"] += o["quantity"] * float(o["unitPrice"])

    report = [
        {"bookId": bid, "title": books.get(bid, {}).get("title", "?"),
         "units": v["units"], "revenue": round(v["revenue"], 2)}
        for bid, v in sorted(rows.items(), key=lambda kv: -kv[1]["revenue"])
    ]
    total = round(sum(r["revenue"] for r in report), 2)
    return jsonify(orders=len(orders), totalRevenue=total, books=report)
