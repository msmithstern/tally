#lang racket/base

;; Tally's test runner:  racket tests/run-tests.rkt   (or `make test`)
;;
;;   tests/unit/*.rkt, *.rhm       run with `raco test`; must pass
;;   tests/programs/pass/X.rhm     must compile (`raco make`) and run
;;                                 without error; if X.expected exists,
;;                                 stdout must equal it. Its stderr must
;;                                 be empty, unless X.expected-warnings
;;                                 exists: then stderr must contain every
;;                                 non-empty line of it
;;   tests/programs/fail/X.rhm     `raco make` must FAIL, and its error
;;                                 output must contain every non-empty
;;                                 line of X.expected-error
;;   tests/programs/runfail/X.rhm  must compile, then FAIL when run, and
;;                                 its error output must contain every
;;                                 non-empty line of X.expected-error
;;
;; No program's output may contain the synthetic data's account numbers
;; (Tally never prints them).
;;
;; Each program runs in its own process. Exits 1 if anything failed.

(require racket/system racket/port racket/string racket/list racket/file
         racket/runtime-path racket/path)

(define-runtime-path here ".")

(define (beside-racket name)
  (let-values ([(dir _n _d?) (split-path (find-system-path 'exec-file))])
    (define p (build-path (if (path? dir) dir (current-directory)) name))
    (if (file-exists? p) p (find-executable-path name))))

(define racket (beside-racket "racket"))
(define raco (beside-racket "raco"))

;; -> (values ok? stdout stderr)
(define (run exe . args)
  (define out (open-output-string))
  (define err (open-output-string))
  (define ok?
    (parameterize ([current-output-port out] [current-error-port err])
      (apply system* exe args)))
  (values ok? (get-output-string out) (get-output-string err)))

(define (files-in dir . exts)
  (define d (build-path here dir))
  (if (directory-exists? d)
      (sort (for/list ([f (in-list (directory-list d #:build? #t))]
                       #:when (and (file-exists? f)
                                   (member (path-get-extension f) exts)))
              f)
            string<? #:key path->string)
      '()))

(define (with-ext f ext) (path-replace-extension f ext))

;; The non-empty lines of `file` that `text` lacks.
(define (missing-lines file text)
  (filter (lambda (l) (and (not (string=? (string-trim l) ""))
                           (not (string-contains? text l))))
          (file->lines file)))

;; The last-4 account numbers in data/synthetic/cap1_nov.csv.
(define account-numbers '("4821" "7350"))
(define (leaked text)
  (filter (lambda (n) (string-contains? text n)) account-numbers))

(define failures '())
(define passed 0)

(define (fail! name why)
  (set! failures (cons name failures))
  (printf "FAIL  ~a\n~a\n" name
          (string-join (for/list ([l (in-list (string-split why "\n"))]) (string-append "      " l))
                       "\n")))

(define (pass! name)
  (set! passed (add1 passed))
  (printf "ok    ~a\n" name))

(define (short f)
  (path->string (find-relative-path (simplify-path (build-path here ".."))
                                    (simplify-path f))))

;; ----- unit tests -----
(for ([f (in-list (files-in "unit" #".rkt" #".rhm"))])
  (define-values (ok? out err) (run raco "test" (path->string f)))
  (if ok?
      (pass! (short f))
      (fail! (short f) (string-append out err))))

;; ----- programs that must work -----
(for ([f (in-list (files-in "programs/pass" #".rhm"))])
  (define name (short f))
  (define-values (made? _o make-err) (run raco "make" (path->string f)))
  (cond
    [(not made?) (fail! name (string-append "did not compile:\n" make-err))]
    [else
     (define-values (ran? out err) (run racket (path->string f)))
     (define expected-file (with-ext f #".expected"))
     (define warnings-file (with-ext f #".expected-warnings"))
     (cond
       [(not ran?) (fail! name (string-append "failed when run:\n" err))]
       [(pair? (leaked (string-append out err)))
        (fail! name (format "printed an account number: ~a" (leaked (string-append out err))))]
       [(and (file-exists? expected-file)
             (not (equal? out (file->string expected-file))))
        (fail! name (format "output differs.\nexpected:\n~a\ngot:\n~a"
                            (file->string expected-file) out))]
       [(and (not (file-exists? warnings-file)) (not (string=? err "")))
        (fail! name (string-append "unexpected output on stderr:\n" err))]
       [(and (file-exists? warnings-file) (pair? (missing-lines warnings-file err)))
        (fail! name (format "warnings lack:\n~a\nstderr was:\n~a"
                            (string-join (missing-lines warnings-file err) "\n") err))]
       [else (pass! name)])]))

;; ----- programs that must fail when run -----
(for ([f (in-list (files-in "programs/runfail" #".rhm"))])
  (define name (short f))
  (define expected-file (with-ext f #".expected-error"))
  (define-values (made? _o make-err) (run raco "make" (path->string f)))
  (cond
    [(not made?) (fail! name (string-append "did not compile:\n" make-err))]
    [(not (file-exists? expected-file))
     (fail! name (format "missing ~a" (short expected-file)))]
    [else
     (define-values (ran? out err) (run racket (path->string f)))
     (define text (string-append out err))
     (cond
       [ran? (fail! name "ran without error, but it should have failed")]
       [(pair? (leaked text))
        (fail! name (format "printed an account number: ~a" (leaked text)))]
       [(pair? (missing-lines expected-file text))
        (fail! name (format "error output lacks:\n~a\nerror output was:\n~a"
                            (string-join (missing-lines expected-file text) "\n") text))]
       [else (pass! name)])]))

;; ----- programs that must be rejected -----
(for ([f (in-list (files-in "programs/fail" #".rhm"))])
  (define name (short f))
  (define expected-file (with-ext f #".expected-error"))
  (define-values (made? out err) (run raco "make" (path->string f)))
  (cond
    [made? (fail! name "compiled, but it should have been rejected")]
    [(not (file-exists? expected-file))
     (fail! name (format "missing ~a" (short expected-file)))]
    [else
     (define text (string-append out err))
     (define missing (missing-lines expected-file text))
     (cond
       [(pair? (leaked text))
        (fail! name (format "printed an account number: ~a" (leaked text)))]
       [(pair? missing)
        (fail! name (format "error output lacks:\n~a\nerror output was:\n~a"
                            (string-join missing "\n") text))]
       [else (pass! name)])]))

(printf "\n~a passed, ~a failed\n" passed (length failures))
(exit (if (null? failures) 0 1))
