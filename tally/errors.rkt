#lang racket/base

;; Raising Tally errors that point at the program text.
;;
;;   (static_error message stx)
;;
;; raises exn:fail:syntax whose message starts with the source location
;; of `stx` ("file:line:col: message"). At compile time this stops
;; `raco make`; DrRacket also highlights `stx`, which is in the exn's
;; expression list. `stx` may be #f, in which case there is no location.

(provide static_error location_of line_of)

(define (location-string stx)
  (and (syntax? stx)
       (syntax-source stx)
       (syntax-line stx)
       (srcloc->string (srcloc (syntax-source stx) (syntax-line stx) (syntax-column stx)
                               (syntax-position stx) (syntax-span stx)))))

;; "file:line:col", or "" when unknown.
(define (location_of stx)
  (string->immutable-string (or (location-string stx) "")))

;; The line number of `stx`, or #f.
(define (line_of stx)
  (and (syntax? stx) (syntax-line stx)))

(define (static_error message stx)
  (define where (location-string stx))
  (raise (exn:fail:syntax (if where (string-append where ": " message) message)
                          (current-continuation-marks)
                          (if (syntax? stx) (list stx) '()))))
