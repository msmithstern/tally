#lang racket/base

;; Tests for tally/csv.rkt.

(require rackunit racket/treelist racket/string racket/runtime-path tally/csv)

(define-runtime-path venmo-nov "../../data/synthetic/venmo_nov.csv")

;; Rows as plain lists: ((line field ...) ...)
(define (rows text)
  (for/list ([r (in-treelist (csv_read_string text "t.csv"))])
    (cons (vector-ref r 0) (treelist->list (vector-ref r 1)))))

(define (fails text rx)
  (check-exn (lambda (e) (and (exn:fail:user? e) (regexp-match? rx (exn-message e))))
             (lambda () (csv_read_string text "t.csv"))))

(check-equal? (rows "a,b\n1,2\n") '((1 "a" "b") (2 "1" "2")))
(test-case "no newline at the end"
  (check-equal? (rows "a,b\n1,2") '((1 "a" "b") (2 "1" "2"))))
(test-case "empty fields, including a trailing one"
  (check-equal? (rows "a,,c,\n") '((1 "a" "" "c" "")))
  (check-equal? (rows "a,") '((1 "a" ""))))
(test-case "quoted commas and doubled quotes"
  (check-equal? (rows "\"SQ *JOE'S PIZZA, INC\",-22.10\n")
                '((1 "SQ *JOE'S PIZZA, INC" "-22.10")))
  (check-equal? (rows "\"say \"\"hi\"\"\",x\n") '((1 "say \"hi\"" "x")))
  (check-equal? (rows "\"\",x\n") '((1 "" "x"))))
(test-case "a quoted field spanning lines; later rows keep their line numbers"
  (check-equal? (rows "a,\"line one\nline two\"\nb,c\n")
                '((1 "a" "line one\nline two") (3 "b" "c"))))
(test-case "CRLF and CR line endings"
  (check-equal? (rows "a,b\r\n1,2\r\n") '((1 "a" "b") (2 "1" "2")))
  (check-equal? (rows "a,b\r1,2\r") '((1 "a" "b") (2 "1" "2")))
  (check-equal? (rows "x,\"p\r\nq\"\r\ny,z\r\n") '((1 "x" "p\r\nq") (3 "y" "z"))))
(test-case "a byte-order mark is ignored"
  (check-equal? (rows "\uFEFFa,b\n") '((1 "a" "b"))))
(test-case "empty lines are skipped but counted"
  (check-equal? (rows "a\n\n\nb\n") '((1 "a") (4 "b")))
  (check-equal? (rows "") '()))
(test-case "non-ASCII text"
  (check-equal? (rows "CAFÉ LUNA,🍕 pizza\n") '((1 "CAFÉ LUNA" "🍕 pizza"))))
(test-case "fields are immutable strings (Rhombus String)"
  (check-true (immutable? (cadr (car (rows "a,b\n"))))))
(test-case "malformed quoting"
  (fails "a,\"never closed\nb\n" #rx"^t.csv:1: a quoted field is never closed")
  (fails "a\n\"x\"y,z\n" #rx"^t.csv:2: unexpected text after a closing quote"))

(test-case "the Venmo fixture: preamble, header, and the multi-line disclaimer"
  (define rs (csv_read_file venmo-nov "venmo_nov.csv"))
  (define last (treelist-last rs))
  (check-equal? (vector-ref last 0) 13)
  (check-true (string-prefix? (treelist-last (vector-ref last 1)) "In case of errors"))
  (check-true (string-contains? (treelist-last (vector-ref last 1)) "\n"))
  (check-equal? (treelist-length (vector-ref (treelist-ref rs 2) 1)) 22))
