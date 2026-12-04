#lang racket/base

;; Tally's test runner:  racket tests/run-tests.rkt   (or `make test`)
;;
;;   tests/unit/*.rkt, *.rhm       run with `raco test`; must pass
;;   tests/programs/pass/X.rhm     must compile (`raco make`) and run
;;                                 without error; if X.expected exists,
;;                                 stdout must equal it
;;   tests/programs/fail/X.rhm     `raco make` must FAIL, and its error
;;                                 output must contain every non-empty
;;                                 line of X.expected-error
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
     (cond
       [(not ran?) (fail! name (string-append "failed when run:\n" err))]
       [(and (file-exists? expected-file)
             (not (equal? out (file->string expected-file))))
        (fail! name (format "output differs.\nexpected:\n~a\ngot:\n~a"
                            (file->string expected-file) out))]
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
     (define wanted (filter (lambda (l) (not (string=? (string-trim l) "")))
                            (file->lines expected-file)))
     (define text (string-append out err))
     (define missing (filter (lambda (l) (not (string-contains? text l))) wanted))
     (if (null? missing)
         (pass! name)
         (fail! name (format "error output lacks:\n~a\nerror output was:\n~a"
                             (string-join missing "\n") text)))]))

(printf "\n~a passed, ~a failed\n" passed (length failures))
(exit (if (null? failures) 0 1))
