#lang racket/base

;; A CSV reader (RFC 4180, plus what bank exports do):
;;
;;   - fields separated by commas, rows by LF, CRLF or CR
;;   - a field may be quoted; inside quotes, "" is a quote, and commas
;;     and newlines are part of the field (Venmo's multi-line disclaimer)
;;   - a byte-order mark at the start of the file is ignored
;;   - empty lines are skipped
;;
;;   (csv_read_file path name)  ->  List of Array(line, List of String)
;;   (csv_read_string text name)
;;
;; Each row is a vector (a Rhombus Array) of the line it starts on and
;; its fields, as a treelist (a Rhombus List) of immutable strings.
;; `name` is how the file is shown in error messages ("name:line: ...").
;; Malformed quoting raises a Tally data error.

(require racket/treelist racket/port racket/file racket/string "errors.rkt")

;;   (data_file dir rel)  ->  the path `rel` names, relative to the
;;                           program's directory `dir`, or #f if there is
;;                           no such file

(provide csv_read_file csv_read_string data_file
         csv_field csv_write_file output_file)

;; Where an export goes: relative to the program's directory, or, when
;; the test-only variable TALLY_TEST_OUT is set, relative to that
;; directory (so the test suite writes nothing into the repository).
(define (output_file dir rel)
  (define test-out (getenv "TALLY_TEST_OUT"))
  (define base
    (cond
      [(and test-out (not (string=? test-out ""))) (string->path test-out)]
      [(path? dir) dir]
      [else (current-directory)]))
  (if (relative-path? rel) (build-path base rel) (string->path rel)))

;; One CSV field, RFC 4180: quoted (with quotes doubled) only if it holds
;; a comma, a quote, CR or LF.
(define (csv_field s)
  (if (regexp-match? #rx"[,\"\r\n]" s)
      (string-append "\"" (regexp-replace* #rx"\"" s "\"\"") "\"")
      s))

;; Writes rows (each a list of strings; treelists are accepted) to path,
;; UTF-8, LF line endings, creating directories as needed. Overwrites.
(define (csv_write_file path rows)
  (define-values (parent _n _d) (split-path path))
  (when (path? parent) (make-directory* parent))
  (call-with-output-file path #:exists 'truncate/replace
    (lambda (out)
      (for ([row rows])
        (write-string (string-join (for/list ([f row]) (csv_field f)) ",") out)
        (write-string "\n" out)))))

(define (data_file dir rel)
  (define p (if (and (path? dir) (relative-path? rel)) (build-path dir rel) (string->path rel)))
  (and (file-exists? p) p))

(define (csv_read_file path name)
  (csv_read_string (call-with-input-file path port->string) name))

(define (csv_read_string text name)
  (define n (string-length text))
  (define start (if (and (> n 0) (char=? (string-ref text 0) #\uFEFF)) 1 0))
  (define (fail line msg) (data_error name line msg))

  ;; State: position, current line, the row being built.
  (let loop ([i start] [line 1] [row-line 1] [fields '()] [rows '()])
    (define (finish-row rows fields)
      ;; An empty line reads as a row with one empty field: skip it.
      (define fs (reverse fields))
      (if (and (= (length fs) 1) (string=? (car fs) ""))
          rows
          (cons (vector row-line (list->treelist fs)) rows)))
    (cond
      [(>= i n)
       (define rows* (if (null? fields) rows (finish-row rows fields)))
       (list->treelist (reverse rows*))]
      [else
       ;; Read one field starting at i.
       (define-values (field j line*)
         (if (char=? (string-ref text i) #\")
             (read-quoted text (add1 i) n line fail)
             (read-plain text i n line)))
       (define fields* (cons (string->immutable-string field) fields))
       (cond
         [(>= j n)
          (list->treelist (reverse (finish-row rows fields*)))]
         [(char=? (string-ref text j) #\,)
          (if (= (add1 j) n)
              ;; "a,b," at end of file: one more empty field.
              (list->treelist (reverse (finish-row rows (cons "" fields*))))
              (loop (add1 j) line* row-line fields* rows))]
         [else
          ;; A newline (CR, LF or CRLF) ends the row.
          (define k (if (and (char=? (string-ref text j) #\return)
                             (< (add1 j) n)
                             (char=? (string-ref text (add1 j)) #\newline))
                        (+ j 2)
                        (add1 j)))
          (loop k (add1 line*) (add1 line*) '() (finish-row rows fields*))])])))

(define (newline-char? c) (or (char=? c #\newline) (char=? c #\return)))

;; An unquoted field runs to the next comma or newline.
(define (read-plain text i n line)
  (let scan ([j i])
    (if (or (>= j n)
            (let ([c (string-ref text j)]) (or (char=? c #\,) (newline-char? c))))
        (values (substring text i j) j line)
        (scan (add1 j)))))

;; A quoted field: i is just after the opening quote. Returns the field,
;; the position after the closing quote, and the line it ends on.
(define (read-quoted text i n line fail)
  (define out (open-output-string))
  (define start-line line)
  (let scan ([j i] [line line])
    (cond
      [(>= j n) (fail start-line "a quoted field is never closed")]
      [else
       (define c (string-ref text j))
       (cond
         [(char=? c #\")
          (cond
            [(and (< (add1 j) n) (char=? (string-ref text (add1 j)) #\"))
             (write-char #\" out)
             (scan (+ j 2) line)]
            [(or (= (add1 j) n)
                 (char=? (string-ref text (add1 j)) #\,)
                 (newline-char? (string-ref text (add1 j))))
             (values (get-output-string out) (add1 j) line)]
            [else (fail line "unexpected text after a closing quote")])]
         [(char=? c #\newline)
          (write-char c out)
          (scan (add1 j) (add1 line))]
         [(char=? c #\return)
          ;; CRLF inside a field counts as one line break.
          (write-char c out)
          (if (and (< (add1 j) n) (char=? (string-ref text (add1 j)) #\newline))
              (begin (write-char #\newline out) (scan (+ j 2) (add1 line)))
              (scan (add1 j) (add1 line)))]
         [else (write-char c out) (scan (add1 j) line)])])))
