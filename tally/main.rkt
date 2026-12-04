#lang racket/base

;; `#lang tally`.
;;
;; The reader (below) parses the file as Shrubbery notation, as the
;; Pricing Rules starter's `#lang pricing` does. The whole body arrives
;; at `tally-module-begin` as one `(multi (group ...) ...)` syntax
;; object. At compile time it parses every declaration (front.rhm) and
;; runs the static checks (check.rhm); a failure is a syntax error at the
;; offending declaration, so `raco make` fails. Otherwise the module
;; expands to a call that runs the program on the same syntax, passing
;; the program's directory (data files are relative to it).

(require (for-syntax racket/base "front.rhm" "check.rhm")
         "run.rhm")

(provide (rename-out [tally-module-begin #%module-begin]))

;; The directory of a module's source file, or #f (e.g. in a REPL).
(define (program-directory src)
  (and (path? src)
       (let-values ([(dir _name _dir?) (split-path src)])
         (and (path? dir) dir))))

(define-syntax (tally-module-begin stx)
  (syntax-case stx ()
    [(_ body)
     (begin
       (check_program (parse_program #'body))
       #'(#%module-begin
          (run_program (quote-syntax body)
                       (program-directory (variable-reference->module-source
                                           (#%variable-reference))))))]
    [(_)
     #'(#%module-begin (run_program #f #f))]))

(module reader syntax/module-reader
  #:language '(lib "tally/main.rkt")
  #:info (lambda (key default make-default)
           ;; Editor support (lexer, indentation, etc.) comes from Rhombus.
           (define get-info-proc (dynamic-require '(submod rhombus reader) 'get-info-proc))
           (get-info-proc key default make-default))
  #:read (lambda (in) (read-body in #f))
  #:read-syntax (lambda (src in) (read-body in src))
  #:whole-body-readers? #t
  (require shrubbery/parse)
  ;; An empty file parses to eof; the module then has no body.
  (define (read-body in src)
    (define stx (if src (parse-all in #:source src) (parse-all in)))
    (cond
      [(eof-object? stx) '()]
      [src (list stx)]
      [else (list (syntax->datum stx))])))
