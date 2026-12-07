#lang racket/base

;; Raising Tally errors that point at the program text.
;;
;;   (static_error message stx)
;;
;; raises exn:fail:syntax whose message starts with the source location
;; of `stx` ("file:line:col: message"). At compile time this stops
;; `raco make`; DrRacket also highlights `stx`, which is in the exn's
;; expression list. `stx` may be #f, in which case there is no location.
;;
;; At run time (when a program loads its data):
;;
;;   (run_error message stx)        an error at a place in the program
;;   (data_error file line message) an error at a line of a data file
;;   (warn where message)           prints "warning: where: message" to stderr
;;   (warn_record where message kind when subject amount limit partial)
;;                                  the same, and records the warning for
;;                                  `export warnings` (fields are strings)
;;   (recorded_warnings)            the recorded warnings as CSV rows,
;;                                  header first, in the order they were given
;;
;; Run-time errors are exn:fail:user, which Racket prints without a
;; stack trace.

(provide static_error location_of line_of run_error data_error warn
         warn_record recorded_warnings)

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

(define (run_error message stx)
  (define where (location-string stx))
  (raise (exn:fail:user (string->immutable-string
                         (if where (string-append where ": " message) message))
                        (current-continuation-marks))))

(define (data_error file line message)
  (raise (exn:fail:user (string->immutable-string (format "~a:~a: ~a" file line message))
                        (current-continuation-marks))))

(define (warn where message)
  (eprintf "warning: ~a: ~a\n" where message))

;; Run-time warnings, newest first. One program runs per process.
(define recorded '())

(define (warn_record where message kind when subject amount limit partial)
  (warn where message)
  (set! recorded (cons (list kind when subject amount limit (if partial "yes" "no") message)
                       recorded)))

(define (recorded_warnings)
  (cons (list "kind" "period_or_date" "subject" "amount" "limit" "partial" "message")
        (reverse recorded)))
