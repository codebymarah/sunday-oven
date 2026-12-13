*>****************************************************************
*> SUNDAY OVEN - ORDER CALCULATION ENGINE (GnuCOBOL)
*>
*> INPUT (one line per item, then the word END):
*> ITEM|<code>|<price>|<quantity>|<stock>
*> OUTPUT (one line per item, then one summary line):
*> LINE|<code>|<qty>|<price>|<line total>|<stock left>|<status>
*> SUMMARY|<items>|<subtotal>|<discount>|<delivery>|<total>|
*>         <status>|<message>
*>****************************************************************
 IDENTIFICATION DIVISION.
 PROGRAM-ID. ORDERCALC.

 DATA DIVISION.
 WORKING-STORAGE SECTION.

*> ---- Business rule constants ----
 01 MAX-QTY-PER-ITEM        PIC 9(3)        VALUE 20.
 01 MAX-LINES               PIC 9(3)        VALUE 50.
 01 DISCOUNT-THRESHOLD      PIC 9(7)V99     VALUE 1500.00.
 01 DISCOUNT-RATE           PIC V99         VALUE .10.
 01 FREE-DELIVERY-MIN       PIC 9(7)V99     VALUE 800.00.
 01 DELIVERY-FEE            PIC 9(5)V99     VALUE 60.00.

 *> ---- Input handling ----
 01 WS-INPUT-LINE           PIC X(200).
 01 WS-RECORD-TYPE          PIC X(10).
 01 WS-FIELD-CODE           PIC X(20).
 01 WS-FIELD-PRICE          PIC X(20).
 01 WS-FIELD-QTY            PIC X(20).
 01 WS-FIELD-STOCK          PIC X(20).
 01 WS-DONE                 PIC X           VALUE "N".
 01 WS-BLANK-LINES          PIC 9(3)        VALUE 0.
 01 WS-QTY-NUMBER           PIC S9(7)V99.

 *> ---- Order lines ----
 01 WS-LINE-COUNT           PIC 9(3)        VALUE 0.
 01 WS-IDX                  PIC 9(3).
 01 WS-ORDER-TABLE.
    05 WS-ITEM OCCURS 50 TIMES.
       10 IT-CODE           PIC X(20).
       10 IT-PRICE          PIC 9(5)V99.
       10 IT-QTY            PIC 9(5).
       10 IT-STOCK          PIC 9(5).
       10 IT-LINE-TOTAL     PIC 9(7)V99.
       10 IT-REMAINING      PIC 9(5).
       10 IT-STATUS         PIC X(12).

*> ---- Totals ----
 01 WS-TOTAL-ITEMS          PIC 9(5)        VALUE 0.
 01 WS-SUBTOTAL             PIC 9(7)V99     VALUE 0.
 01 WS-DISCOUNT             PIC 9(7)V99     VALUE 0.
 01 WS-AFTER-DISCOUNT       PIC 9(7)V99     VALUE 0.
 01 WS-DELIVERY             PIC 9(5)V99     VALUE 0.
 01 WS-TOTAL                PIC 9(7)V99     VALUE 0.
 01 WS-INVALID-COUNT        PIC 9(3)        VALUE 0.
 01 WS-ORDER-STATUS         PIC X(10)       VALUE SPACES.
 01 WS-MESSAGE              PIC X(80)       VALUE SPACES.

*> ---- Output formatting ----
 01 WS-ED-MONEY              PIC Z(6)9.99.
 01 WS-ED-QTY                PIC Z(4)9.
 01 WS-OUT-PRICE             PIC X(12).
 01 WS-OUT-LINE-TOTAL        PIC X(12).
 01 WS-OUT-QTY               PIC X(6).
 01 WS-OUT-REMAINING         PIC X(6).
 01 WS-OUT-ITEMS             PIC X(6).
 01 WS-OUT-SUBTOTAL          PIC X(12).
 01 WS-OUT-DISCOUNT          PIC X(12).
 01 WS-OUT-DELIVERY          PIC X(12).
 01 WS-OUT-TOTAL             PIC X(12).

PROCEDURE DIVISION.
MAIN-PROCEDURE.
    PERFORM READ-ORDER-LINES
    PERFORM VALIDATE-AND-PRICE-LINES
    PERFORM COMPUTE-ORDER-TOTALS
    PERFORM WRITE-RESULTS
    STOP RUN.

*> Read ITEM lines from stdin until END (or too many blank lines)
READ-ORDER-LINES.
    PERFORM UNTIL WS-DONE = "Y"
        MOVE SPACES TO WS-INPUT-LINE
        ACCEPT WS-INPUT-LINE
        EVALUATE TRUE
            WHEN WS-INPUT-LINE(1:3) = "END"
                MOVE "Y" TO WS-DONE
            WHEN WS-INPUT-LINE = SPACES
                ADD 1 TO WS-BLANK-LINES
                IF WS-BLANK-LINES > 5
                   MOVE "Y" TO WS-DONE
                END-IF
            WHEN OTHER
                PERFORM STORE-ORDER-LINE
        END-EVALUATE
    END-PERFORM.

STORE-ORDER-LINE.
    MOVE SPACES TO WS-RECORD-TYPE WS-FIELD-CODE WS-FIELD-PRICE
                    WS-FIELD-QTY WS-FIELD-STOCK
    UNSTRING WS-INPUT-LINE DELIMITED BY "|"
        INTO WS-RECORD-TYPE WS-FIELD-CODE WS-FIELD-PRICE
             WS-FIELD-QTY WS-FIELD-STOCK
END-UNSTRING
IF WS-RECORD-TYPE = "ITEM" AND WS-LINE-COUNT < MAX-LINES
   ADD 1 TO WS-LINE-COUNT
   MOVE WS-FIELD-CODE TO IT-CODE(WS-LINE-COUNT)
   MOVE FUNCTION NUMVAL(WS-FIELD-PRICE)
       TO IT-PRICE(WS-LINE-COUNT)
   MOVE FUNCTION NUMVAL(WS-FIELD-STOCK)
       TO IT-STOCK(WS-LINE-COUNT)
   MOVE 0 TO IT-QTY(WS-LINE-COUNT)
   MOVE 0 TO IT-LINE-TOTAL(WS-LINE-COUNT)
   MOVE IT-STOCK(WS-LINE-COUNT)
       TO IT-REMAINING(WS-LINE-COUNT)
   MOVE "OK" TO IT-STATUS(WS-LINE-COUNT)
    PERFORM CHECK-QUANTITY
END-IF.

*> Rules 1 and 2: whole number from 1 to 20, not more than stock
CHECK-QUANTITY.
    IF FUNCTION TEST-NUMVAL(WS-FIELD-QTY) NOT = 0
       MOVE "INVALID-QTY" TO IT-STATUS(WS-LINE-COUNT)
    ELSE
       COMPUTE WS-QTY-NUMBER = FUNCTION NUMVAL(WS-FIELD-QTY)
       EVALUATE TRUE
           WHEN WS-QTY-NUMBER NOT =
                FUNCTION INTEGER-PART(WS-QTY-NUMBER)
               MOVE "INVALID-QTY" TO IT-STATUS(WS-LINE-COUNT)
           WHEN WS-QTY-NUMBER < 1
               MOVE "INVALID-QTY" TO IT-STATUS(WS-LINE-COUNT)
           WHEN WS-QTY-NUMBER > MAX-QTY-PER-ITEM
               MOVE WS-QTY-NUMBER TO IT-QTY(WS-LINE-COUNT)
               MOVE "OVER-LIMIT" TO IT-STATUS(WS-LINE-COUNT)
           WHEN WS-QTY-NUMBER > IT-STOCK(WS-LINE-COUNT)
               MOVE WS-QTY-NUMBER TO IT-QTY(WS-LINE-COUNT)
               MOVE "NO-STOCK" TO IT-STATUS(WS-LINE-COUNT)
           WHEN OTHER
               MOVE WS-QTY-NUMBER TO IT-QTY(WS-LINE-COUNT)
       END-EVALUATE
END-IF
IF IT-STATUS(WS-LINE-COUNT) NOT = "OK"
       ADD 1 TO WS-INVALID-COUNT
END-IF.

*> Rule 3: line total = price x quantity, and remaining stock
VALIDATE-AND-PRICE-LINES.
    PERFORM VARYING WS-IDX FROM 1 BY 1
            UNTIL WS-IDX > WS-LINE-COUNT
        IF IT-STATUS(WS-IDX) = "OK"
            COMPUTE IT-LINE-TOTAL(WS-IDX) ROUNDED =
                IT-PRICE(WS-IDX) * IT-QTY(WS-IDX)
            COMPUTE IT-REMAINING(WS-IDX) =
                IT-STOCK(WS-IDX) - IT-QTY(WS-IDX)
            ADD IT-QTY(WS-IDX) TO WS-TOTAL-ITEMS
            ADD IT-LINE-TOTAL(WS-IDX) TO WS-SUBTOTAL
        END-IF
END-PERFORM.

*> Rules 4 to 6: discount, delivery fee, total and order status
 COMPUTE-ORDER-TOTALS.
     EVALUATE TRUE
         WHEN WS-LINE-COUNT = 0
             MOVE "EMPTY" TO WS-ORDER-STATUS
             MOVE "Your basket is empty. Add a treat first!"
                 TO WS-MESSAGE
             MOVE 0 TO WS-SUBTOTAL
         WHEN WS-INVALID-COUNT > 0
             MOVE "REJECTED" TO WS-ORDER-STATUS
             MOVE "Please fix the highlighted quantities."
                 TO WS-MESSAGE
             PERFORM RESTORE-STOCK
         WHEN OTHER
             MOVE "ACCEPTED" TO WS-ORDER-STATUS
             IF WS-SUBTOTAL >= DISCOUNT-THRESHOLD
                 COMPUTE WS-DISCOUNT ROUNDED =
                     WS-SUBTOTAL * DISCOUNT-RATE
             END-IF
             COMPUTE WS-AFTER-DISCOUNT =
                 WS-SUBTOTAL - WS-DISCOUNT
             IF WS-AFTER-DISCOUNT >= FREE-DELIVERY-MIN
                 MOVE 0 TO WS-DELIVERY
             ELSE
                 MOVE DELIVERY-FEE TO WS-DELIVERY
             END-IF
             COMPUTE WS-TOTAL = WS-AFTER-DISCOUNT + WS-DELIVERY
             EVALUATE TRUE
                 WHEN WS-DISCOUNT > 0
                     MOVE "Sunday Sweet Deal applied: 10% off!"
                         TO WS-MESSAGE
                 WHEN WS-DELIVERY = 0
                     MOVE "You get FREE delivery!" TO WS-MESSAGE
                 WHEN OTHER
                     MOVE "Spend P800 for free delivery."
                         TO WS-MESSAGE
             END-EVALUATE
END-EVALUATE.

*> A rejected order must not deduct any stock
 RESTORE-STOCK.
     MOVE 0 TO WS-SUBTOTAL WS-TOTAL-ITEMS
     PERFORM VARYING WS-IDX FROM 1 BY 1
             UNTIL WS-IDX > WS-LINE-COUNT
         MOVE IT-STOCK(WS-IDX) TO IT-REMAINING(WS-IDX)
         MOVE 0 TO IT-LINE-TOTAL(WS-IDX)
     END-PERFORM.

*> Print the results for the API to read
 WRITE-RESULTS.
      PERFORM VARYING WS-IDX FROM 1 BY 1
              UNTIL WS-IDX > WS-LINE-COUNT
          MOVE IT-QTY(WS-IDX) TO WS-ED-QTY
          MOVE FUNCTION TRIM(WS-ED-QTY) TO WS-OUT-QTY
          MOVE IT-PRICE(WS-IDX) TO WS-ED-MONEY
          MOVE FUNCTION TRIM(WS-ED-MONEY) TO WS-OUT-PRICE
          MOVE IT-LINE-TOTAL(WS-IDX) TO WS-ED-MONEY
          MOVE FUNCTION TRIM(WS-ED-MONEY) TO WS-OUT-LINE-TOTAL
          MOVE IT-REMAINING(WS-IDX) TO WS-ED-QTY
          MOVE FUNCTION TRIM(WS-ED-QTY) TO WS-OUT-REMAINING
          DISPLAY "LINE|" FUNCTION TRIM(IT-CODE(WS-IDX)) "|"
              FUNCTION TRIM(WS-OUT-QTY) "|"
              FUNCTION TRIM(WS-OUT-PRICE) "|"
              FUNCTION TRIM(WS-OUT-LINE-TOTAL) "|"
              FUNCTION TRIM(WS-OUT-REMAINING) "|"
              FUNCTION TRIM(IT-STATUS(WS-IDX))
      END-PERFORM
      MOVE WS-TOTAL-ITEMS TO WS-ED-QTY
      MOVE FUNCTION TRIM(WS-ED-QTY) TO WS-OUT-ITEMS
      MOVE WS-SUBTOTAL TO WS-ED-MONEY
      MOVE FUNCTION TRIM(WS-ED-MONEY) TO WS-OUT-SUBTOTAL
      MOVE WS-DISCOUNT TO WS-ED-MONEY
      MOVE FUNCTION TRIM(WS-ED-MONEY) TO WS-OUT-DISCOUNT
      MOVE WS-DELIVERY TO WS-ED-MONEY
      MOVE FUNCTION TRIM(WS-ED-MONEY) TO WS-OUT-DELIVERY
      MOVE WS-TOTAL TO WS-ED-MONEY
      MOVE FUNCTION TRIM(WS-ED-MONEY) TO WS-OUT-TOTAL
      DISPLAY "SUMMARY|" FUNCTION TRIM(WS-OUT-ITEMS) "|"
          FUNCTION TRIM(WS-OUT-SUBTOTAL) "|"
          FUNCTION TRIM(WS-OUT-DISCOUNT) "|"
          FUNCTION TRIM(WS-OUT-DELIVERY) "|"
          FUNCTION TRIM(WS-OUT-TOTAL) "|"
          FUNCTION TRIM(WS-ORDER-STATUS) "|"
          FUNCTION TRIM(WS-MESSAGE).


