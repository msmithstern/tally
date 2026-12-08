#lang racket/base

;; Raising Tally errors that point at the program text.
;;
;;   (static_error message stx)
;;
;; raises a Tally error whose message starts with the source location of
;; `stx` ("file:line:col: message"). At compile time this stops `raco
;; make`. `stx` may be #f, in which case there is no location.
;;
;; Tally errors (static and run time) are `exn:fail:tally`, a subtype of
;; exn:fail:user carrying the location as `prop:exn:srclocs`. Racket's
;; default error display prints an exn:fail:user as its message only: no
;; "context...:", "compilation context...:" or "location...:" lines (an
;; exn:fail:syntax would print all three). DrRacket still highlights the
;; location: its REPL and its background expansion both read
;; `exn:srclocs`, and show them for an exn:fail:user too (decided
;; 2026-12-07; checked in drracket/private/debug.rkt, rep.rkt and
;; expanding-place.rkt). Tally's own internal errors (`error`) keep their
;; stack trace: they are bugs.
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

(struct exn:fail:tally exn:fail:user (locs)
  #:property prop:exn:srclocs (lambda (e) (exn:fail:tally-locs e)))

(define (tally-error message stx)
  (define where (location-string stx))
  (raise (exn:fail:tally (string->immutable-string
                          (if where (string-append where ": " message) message))
                         (continuation-marks #f)
                         (if where
                             (list (srcloc (syntax-source stx) (syntax-line stx) (syntax-column stx)
                                           (syntax-position stx) (syntax-span stx)))
                             '()))))

(define (static_error message stx) (tally-error message stx))

(define (run_error message stx) (tally-error message stx))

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
