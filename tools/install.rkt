#lang racket/base

;; Installs `#lang tally` from ../tally as a linked package:
;;
;;     racket tools/install.rkt        (run by `make setup`)
;;
;; Does nothing if `tally` already resolves to this directory. Adapted
;; from the Pricing Rules starter kit's install.rkt.

(require racket/system racket/port racket/string racket/runtime-path racket/path)

(define-runtime-path root "..")
(define bundle (simplify-path (path->complete-path (build-path root "tally"))))

(define (beside-racket name)
  (let-values ([(dir _n _d?) (split-path (find-system-path 'exec-file))])
    (define p (build-path (if (path? dir) dir (current-directory)) name))
    (if (file-exists? p) p (find-executable-path name))))

(define raco (beside-racket "raco"))
(unless raco
  (eprintf "Could not find `raco` next to this Racket or on PATH.\n")
  (exit 1))

(unless (directory-exists? bundle)
  (eprintf "Missing ~a; this copy of Tally is incomplete.\n" bundle)
  (exit 1))

;; Is a package named tally listed?
(define (installed?)
  (define out (with-output-to-string (lambda () (system* raco "pkg" "show" "tally"))))
  (for/or ([line (in-list (string-split out "\n"))])
    (define fields (string-split line))
    (and (pair? fields) (string=? (car fields) "tally"))))

;; Where the `tally` collection resolves, or #f.
(define (resolved-dir)
  (with-handlers ([exn:fail? (lambda (_) #f)])
    (define-values (dir _n _d?) (split-path (collection-file-path "info.rkt" "tally")))
    (simplify-path (path->complete-path dir))))

(define (same-dir? a b)
  (equal? (path->directory-path (normalize-path a)) (path->directory-path (normalize-path b))))

(define (install!)
  (printf "installing #lang tally from ~a ...\n" bundle)
  (unless (system* raco "pkg" "install" "--link" "--auto" "--name" "tally"
                   (path->string bundle))
    (eprintf "install failed.\n")
    (exit 1)))

(define here (resolved-dir))
(cond
  [(and here (same-dir? here bundle))
   (printf "tally is already installed from this directory.\n")]
  [here
   (eprintf "A different `tally` collection is installed, at ~a.\n" here)
   (eprintf "Remove it first:  raco pkg remove tally\n")
   (exit 1)]
  [(installed?)
   ;; listed but does not resolve: a link to a directory that is gone
   (printf "removing a `tally` package whose directory no longer exists ...\n")
   (unless (system* raco "pkg" "remove" "tally")
     (eprintf "could not remove it; remove it by hand:  raco pkg remove tally\n")
     (exit 1))
   (install!)]
  [else (install!)])
