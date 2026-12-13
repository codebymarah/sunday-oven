# Sunday Oven

A cozy neighborhood bakery with homemade cookies, brownies and cakes.

## How it works

| Part | Technology | Job |
|---|---|---|
| UI | HTML, CSS, JavaScript (`static/`) | Shows the menu, takes quantities, shows the order summary and receipt |
| API | Python + Flask (`app.py`) | Sends the order to COBOL and returns COBOL's results as JSON |
| Backend | GnuCOBOL (`cobol/ordercalc.cbl`) | Does all the calculations and validations |

1. The customer picks treats and quantities on the page.
2. The page sends the items to the API (`/api/quote` while shopping, `/api/order` on Place order).
3. The API adds each price and stock and sends the order to COBOL through standard input.
4. COBOL checks the quantities and computes line totals, subtotal, discount, delivery fee, total and stock left.
5. The API turns COBOL's output into JSON. If COBOL accepted the order, it saves the new stock and an order number.
6. The page shows the result. The JavaScript never calculates money.

## Business rules (all in COBOL)

| Rule | COBOL paragraph |
|---|---|
| Quantity is a whole number from 1 to 20, not more than the stock | CHECK-QUANTITY |
| Line total = price x quantity, subtotal = sum of lines | VALIDATE-AND-PRICE-LINES |
| 10% off when the subtotal is P1,500 or more | COMPUTE-ORDER-TOTALS |
| Delivery P60, free when the amount is P800 or more | COMPUTE-ORDER-TOTALS |
| Any invalid item rejects the whole order, stock stays the same | RESTORE-STOCK |

## Run it

Open in GitHub Codespaces (Code, Codespaces, Create codespace), wait for setup, then run:

    ./run.sh

Open port 5000 in the Ports tab. To test COBOL alone, run `./tests/test_cobol.sh`.

## API

| Method | Endpoint | What it does |
|---|---|---|
| GET | /api/products | Menu with price and stock |
| POST | /api/quote | COBOL calculates the order, nothing is saved |
| POST | /api/order | COBOL calculates, and if accepted the stock is updated and an order number is returned |
| POST | /api/reset | Puts the stock back to the start |