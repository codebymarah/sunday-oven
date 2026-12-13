#!/usr/bin/env bash
# Runs sample orders straight through the COBOL program (no web page needed).
set -e
cd "$(dirname "$0")/.."
mkdir -p cobol/bin
cobc -x -free -o cobol/bin/ordercalc cobol/ordercalc.cbl

echo "== 1. Normal order (free delivery) =="
printf 'ITEM|CK01|180.00|2|30\nITEM|BR01|220.00|3|18\nEND\n' | ./cobol/bin/ordercalc

echo "== 2. Big order (10% Sunday Sweet Deal) =="
printf 'ITEM|CK01|180.00|5|30\nITEM|CA02|720.00|1|5\nEND\n' | ./cobol/bin/ordercalc

echo "== 3. Small order (P60 delivery fee) =="
printf 'ITEM|CK03|190.00|1|20\nEND\n' | ./cobol/bin/ordercalc

echo "== 4. Invalid quantities (order rejected) =="
printf 'ITEM|CK01|180.00|abc|30\nITEM|CA03|320.00|9|3\nITEM|CK02|200.00|25|25\nITEM|BR02|240.00|1.5|12\nEND\n' | ./cobol/bin/ordercalc

echo "== 5. Empty basket =="
printf 'END\n' | ./cobol/bin/ordercalc