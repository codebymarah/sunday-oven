"""
Sunday Oven API (Python + Flask)
Browser --JSON--> Flask API --stdin--> COBOL
Browser <--JSON-- Flask API <--stdout-- COBOL
This file does NOT calculate any money. COBOL does.
"""

import json
import shutil
import subprocess
import threading
from datetime import datetime
from pathlib import Path

from flask import Flask, jsonify, request, send_from_directory

BASE_DIR = Path(__file__).resolve().parent
COBOL_SOURCE = BASE_DIR / "cobol" / "ordercalc.cbl"
COBOL_PROGRAM = BASE_DIR / "cobol" / "bin" / "ordercalc"
PRODUCTS_FILE = BASE_DIR / "data" / "products.json"
DEFAULT_PRODUCTS_FILE = BASE_DIR / "data" / "products.default.json"
ORDERS_FILE = BASE_DIR / "data" / "orders.json"

STATUS_TEXT = {
    "OK": "OK",
    "INVALID-QTY": "Enter a whole number of at least 1",
    "OVER-LIMIT": "Maximum of 20 per item",
    "NO-STOCK": "Not enough stock",
}

app = Flask(__name__, static_folder="static", static_url_path="")
lock = threading.Lock()



def compile_cobol():
    """Compile the COBOL program if it is missing or outdated."""
    if COBOL_PROGRAM.exists() and COBOL_PROGRAM.stat().st_mtime >= COBOL_SOURCE.stat().st_mtime:
        return
    if shutil.which("cobc") is None:
        raise RuntimeError("GnuCOBOL (cobc) is not installed. Run: sudo apt-get install -y gnucobol")
    COBOL_PROGRAM.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["cobc", "-x", "-free", "-o", str(COBOL_PROGRAM), str(COBOL_SOURCE)], check=True)


def load_products():
    if not PRODUCTS_FILE.exists():
        shutil.copy(DEFAULT_PRODUCTS_FILE, PRODUCTS_FILE)
    return json.loads(PRODUCTS_FILE.read_text(encoding="utf-8"))


def save_products(products):
    PRODUCTS_FILE.write_text(json.dumps(products, indent=2, ensure_ascii=False), encoding="utf-8")


def clean_quantity(value):
    """Pass the quantity to COBOL as text. COBOL decides if it is valid."""
    text = str(value).strip()
    for bad in ("|", "\n", "\r"):
        text = text.replace(bad, "")
    return text[:10]



def run_cobol(order_items, products):
    """Send the order to COBOL through stdin and read what it prints."""
    by_code = {p["code"]: p for p in products}
    lines = []
    for item in order_items:
        product = by_code[item["code"]]
        lines.append(
            f"ITEM|{product['code']}|{product['price']:.2f}|{clean_quantity(item['qty'])}|{product['stock']}"
        )
    lines.append("END")
    cobol_input = "\n".join(lines) + "\n"

    result = subprocess.run(
        [str(COBOL_PROGRAM)], input=cobol_input, capture_output=True, text=True, timeout=10
    )
    if result.returncode != 0:
        raise RuntimeError(f"COBOL program failed: {result.stderr.strip()}")
    cobol_output = result.stdout.strip()

    items, summary = [], {}
    for row in cobol_output.splitlines():
        parts = row.strip().split("|")
        if parts[0] == "LINE":
            code, qty, price, line_total, remaining, status = parts[1:7]
            items.append({
                "code": code,
                "name": by_code[code]["name"],
                "qty": int(qty),
                "price": float(price),
                "line_total": float(line_total),
                "remaining_stock": int(remaining),
                "status": status,
                "status_text": STATUS_TEXT.get(status, status),
            })
        elif parts[0] == "SUMMARY":
            summary = {
                "total_items": int(parts[1]),
                "subtotal": float(parts[2]),
                "discount": float(parts[3]),
                "delivery_fee": float(parts[4]),
                "total": float(parts[5]),
                "status": parts[6],
                "message": parts[7] if len(parts) > 7 else "",
            }
    return {"items": items, "summary": summary,
            "cobol": {"input": cobol_input.strip(), "output": cobol_output}}




def read_order_request():
    """Read the order from the request and check the product codes."""
    body = request.get_json(silent=True) or {}
    order_items = body.get("items", [])
    if not isinstance(order_items, list):
        return None, "items must be a list"
    products = load_products()
    known = {p["code"] for p in products}
    for item in order_items:
        if not isinstance(item, dict) or item.get("code") not in known:
            return None, f"Unknown product: {item.get('code') if isinstance(item, dict) else item}"
    return (order_items, products), None


@app.get("/")
def home():
    return send_from_directory(app.static_folder, "index.html")


@app.get("/api/products")
def get_products():
    return jsonify(load_products())


@app.post("/api/quote")
def quote():
    """Live price check: COBOL calculates the totals, nothing is saved."""
    parsed, error = read_order_request()
    if error:
        return jsonify({"error": error}), 400
    order_items, products = parsed
    return jsonify(run_cobol(order_items, products))


@app.post("/api/order")
def place_order():
    """Place the order: COBOL checks and calculates, then stock is updated."""
    with lock:
        parsed, error = read_order_request()
        if error:
            return jsonify({"error": error}), 400
        order_items, products = parsed
        result = run_cobol(order_items, products)

        if result["summary"].get("status") == "ACCEPTED":
            remaining = {i["code"]: i["remaining_stock"] for i in result["items"]}
            for product in products:
                if product["code"] in remaining:
                    product["stock"] = remaining[product["code"]]
            save_products(products)

            orders = json.loads(ORDERS_FILE.read_text(encoding="utf-8")) if ORDERS_FILE.exists() else []
            order_number = f"SO-{len(orders) + 1:04d}"
            orders.append({
                "order_number": order_number,
                "placed_at": datetime.now().isoformat(timespec="seconds"),
                "items": result["items"],
                "summary": result["summary"],
            })
            ORDERS_FILE.write_text(json.dumps(orders, indent=2, ensure_ascii=False), encoding="utf-8")
            result["order_number"] = order_number

        return jsonify(result)


@app.post("/api/reset")
def reset_stock():
    """Demo helper: put the stock back to the starting numbers."""
    with lock:
        shutil.copy(DEFAULT_PRODUCTS_FILE, PRODUCTS_FILE)
        if ORDERS_FILE.exists():
            ORDERS_FILE.unlink()
    return jsonify({"message": "Stock reset to default."})


if __name__ == "__main__":
    compile_cobol()
    app.run(host="0.0.0.0", port=5000, debug=False)