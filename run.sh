#!/usr/bin/env bash
# Compile the COBOL program and start the Sunday Oven web app.
set -e
cd "$(dirname "$0")"
mkdir -p cobol/bin
echo "Compiling COBOL..."
cobc -x -free -o cobol/bin/ordercalc cobol/ordercalc.cbl
echo "Starting Sunday Oven on http://localhost:5000"
python3 app.py