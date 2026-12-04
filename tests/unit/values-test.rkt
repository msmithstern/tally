#lang racket/base

;; Tests for tally/values.rkt: money and dates.

(require rackunit racket/treelist tally/values)

(define (problem? v rx) (and (string? v) (regexp-match? rx v)))

(test-case "money in each source's notation"
  (check-equal? (parse_money "100") 10000)            ; Capital One
  (check-equal? (parse_money "10.50") 1050)
  (check-equal? (parse_money "10.5") 1050)
  (check-equal? (parse_money "-100.00") -10000)       ; Chase
  (check-equal? (parse_money "850.00") 85000)
  (check-equal? (parse_money "- $100.00") -10000)     ; Venmo
  (check-equal? (parse_money "+ $40.00") 4000)
  (check-equal? (parse_money "$1,234.56") 123456)
  (check-equal? (parse_money " 0.07 ") 7)
  (check-equal? (parse_money "0") 0))
(test-case "bad money"
  (check-true (problem? (parse_money "12.345") #rx"more than two decimal places"))
  (check-true (problem? (parse_money "") #rx"missing amount"))
  (check-true (problem? (parse_money "abc") #rx"not an amount"))
  (check-true (problem? (parse_money "1,23") #rx"not an amount"))
  (check-true (problem? (parse_money "--5") #rx"not an amount")))

(test-case "number literals from programs"
  (check-equal? (number_to_cents 40) 4000)
  (check-equal? (number_to_cents 40.1) 4010)
  (check-equal? (number_to_cents 40.10) 4010)
  (check-equal? (number_to_cents 0.07) 7)
  (check-equal? (number_to_cents -40.0) -4000)
  (check-equal? (number_to_cents 19.99) 1999)
  (check-equal? (number_to_cents 1234567.89) 123456789)
  (check-true (problem? (number_to_cents 40.125) #rx"more than two decimal places"))
  (check-true (problem? (number_to_cents 1e22) #rx"plain decimals")))

(test-case "formatting cents"
  (check-equal? (format_cents 4010) "40.10")
  (check-equal? (format_cents -7) "-0.07")
  (check-equal? (format_cents 0) "0.00")
  (check-equal? (format_cents 123456) "1234.56"))

(define (iso text pattern) (day_to_iso (parse_date text pattern)))

(test-case "dates in each pattern"
  (check-equal? (parse_date "1970-01-01" "YYYY-MM-DD") 0)
  (check-equal? (iso "11/04/2026" "MM/DD/YYYY") "2026-11-04")
  (check-equal? (iso "12/02/26" "MM/DD/YY") "2026-12-02")
  (check-equal? (iso "2026-12-01T20:39:33" "YYYY-MM-DDThh:mm:ss") "2026-12-01")
  (check-equal? (iso "2024-02-29" "YYYY-MM-DD") "2024-02-29")
  (check-equal? (iso "2000-02-29" "YYYY-MM-DD") "2000-02-29")
  (check-equal? (iso "1969-12-31" "YYYY-MM-DD") "1969-12-31")
  (check-equal? (- (parse_date "2027-01-01" "YYYY-MM-DD") (parse_date "2026-12-31" "YYYY-MM-DD")) 1)
  (check-equal? (- (parse_date "2026-03-01" "YYYY-MM-DD") (parse_date "2026-02-28" "YYYY-MM-DD")) 1))
(test-case "every day of 2024 round-trips"
  (define start (parse_date "2024-01-01" "YYYY-MM-DD"))
  (for ([k (in-range 366)])
    (check-equal? (parse_date (day_to_iso (+ start k)) "YYYY-MM-DD") (+ start k))))
(test-case "bad dates"
  (check-true (problem? (parse_date "02/30/2026" "MM/DD/YYYY") #rx"not a valid date"))
  (check-true (problem? (parse_date "2026-02-29" "YYYY-MM-DD") #rx"not a valid date"))
  (check-true (problem? (parse_date "1900-02-29" "YYYY-MM-DD") #rx"not a valid date"))
  (check-true (problem? (parse_date "13/01/2026" "MM/DD/YYYY") #rx"not a valid date"))
  (check-true (problem? (parse_date "2026-11-04" "MM/DD/YYYY") #rx"not a date in the form MM/DD/YYYY"))
  (check-true (problem? (parse_date "" "MM/DD/YYYY") #rx"missing date"))
  (check-true (problem? (parse_date "1/1/2026" "DD.MM.YYYY") #rx"unsupported date pattern")))
(check-equal? (treelist->list date_patterns)
              '("MM/DD/YYYY" "MM/DD/YY" "YYYY-MM-DD" "YYYY-MM-DDThh:mm:ss"))
