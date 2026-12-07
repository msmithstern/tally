#lang racket/base
;; The exported ledger agrees with the Totals line: the sum of effective
;; amounts over spending rows (a spending category, or `uncategorized`
;; with a positive amount; not Transfer, not an income category, not a
;; settled reimbursement) equals the Totals line's Spending.
;; Runs tests/programs/pass/export_ledger.rhm, whose only income
;; category is `Pay`.
(require rackunit racket/system racket/port racket/file racket/string racket/list
         racket/runtime-path tally/csv tally/values racket/treelist)

(define-runtime-path program "../programs/pass/export_ledger.rhm")
(define income-categories '("Pay"))

(define out-dir (make-temporary-directory "tally-export-sum-~a"))
(define stdout
  (parameterize ([current-environment-variables
                  (environment-variables-copy (current-environment-variables))])
    (putenv "TALLY_TEST_OUT" (path->string out-dir))
    (with-output-to-string
      (lambda ()
        (parameterize ([current-error-port (open-output-nowhere)])
          (system* (find-executable-path "racket") (path->string program)))))))

(define rows (for/list ([r (csv_read_file (build-path out-dir "out" "ledger.csv") "ledger.csv")])
               (treelist->list (vector-ref r 1))))
(define header (first rows))
(define (col row name) (list-ref row (index-of header name)))

(define spending-rows
  (for/list ([r (rest rows)]
             #:when (let ([status (col r "status")] [amount (parse_money (col r "amount"))])
                      (cond
                        [(member status '("Transfer")) #f]
                        [(member status income-categories) #f]
                        [(string-prefix? status "settles ") #f]
                        [(equal? status "uncategorized") (> amount 0)]
                        [else #t])))
    r))
(define exported-spending
  (for/sum ([r spending-rows]) (parse_money (col r "effective"))))

(define totals-spending
  (let ([m (regexp-match #px"Total: .*, Spending (-?[0-9.]+)" stdout)])
    (and m (parse_money (cadr m)))))

(check-not-false totals-spending "the Totals line is printed")
(check-equal? exported-spending totals-spending)
(check-equal? (format_cents exported-spending) "1947.98")
(delete-directory/files out-dir)
