;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core tools truncate)
  (import (scheme base)
    (scheme char)
    (liii string)
    (liii list)
    (liii unicode)
    (only (liii base) string->byte-vector byte-vector->string)
    (liii pi ai tools trunc-result)
  ) ;import
  (export PI_DEFAULT_MAX_LINES PI_DEFAULT_MAX_BYTES PI_GREP_MAX_LINE_LENGTH
    pi-byte-length pi-format-size pi-truncate-line pi-split-lines
    pi-truncate-head pi-truncate-tail pi-trunc-result pi-trunc-result?
    pi-trunc-result-content pi-trunc-result-truncated pi-trunc-result-truncated?
    pi-trunc-result-truncated-by pi-trunc-result-total-lines
    pi-trunc-result-total-bytes pi-trunc-result-output-lines
    pi-trunc-result-output-bytes pi-trunc-result-first-line-exceeds-limit?
    pi-trunc-result-first-line-truncated pi-trunc-result-last-line-partial?
    pi-trunc-result-last-line-truncated
  ) ;export
  (begin

    (define PI_DEFAULT_MAX_LINES 2000)
    (define PI_DEFAULT_MAX_BYTES 51200)
    (define PI_GREP_MAX_LINE_LENGTH 500)

    ;; 字节长度按原始字节统计（string->byte-vector），不再经 string->utf8：
    ;; 工具输出与文件内容可能含非法 UTF-8 字节（GBK 输出、二进制、被截断的
    ;; 多字节序列），string->utf8 遇非法字节会抛 value-error，使整次工具调用
    ;; 失败（read 的截断统计、并行 bash 的 async-bash 字节计数都走这里）。
    ;; 合法字符串的字节数与 string->utf8 完全一致。
    (define (pi-byte-length str)
      (bytevector-length (string->byte-vector str))
    ) ;define

    (define (pi-format-size bytes)
      (define (%format-scaled divisor unit)
        (let* ((scaled (/ bytes divisor))
               (rounded (/ (round (* scaled 10)) 10))
               (int-part (inexact->exact (floor rounded)))
               (dec-part
                 (inexact->exact (round (* (- rounded int-part) 10)))
               ) ;dec-part
              ) ;
          (string-append (number->string int-part) "." (number->string dec-part) unit)
        ) ;let*
      ) ;define
      (cond ((< bytes 1024) (string-append (number->string bytes) "B"))
            ((< bytes (* 1024 1024)) (%format-scaled 1024.0 "KB"))
            (else (%format-scaled (* 1024.0 1024.0) "MB"))
      ) ;cond
    ) ;define

    (define (pi-truncate-line line . max-chars-opt)
      (let* ((max-chars (if (pair? max-chars-opt) (car max-chars-opt) PI_GREP_MAX_LINE_LENGTH)
             ) ;max-chars
             (valid (utf8-replace-invalid line))
             (len (utf8-string-length valid))
            ) ;
        (if (> len max-chars)
          (values (utf8-substring valid 0 max-chars) #t)
          (values valid #f)
        ) ;if
      ) ;let*
    ) ;define

    (define (pi-split-lines content)
      (cond ((string-null? content) '())
            ((string-ends? content "\n") (drop-right (string-split content "\n") 1))
            (else (string-split content "\n"))
      ) ;cond
    ) ;define

    (define (%trunc-result content truncated by total-lines total-bytes
              out-lines out-bytes flag-key flag-val
            ) ;%trunc-result
      (pi-trunc-result content
        truncated
        by
        total-lines
        total-bytes
        out-lines
        out-bytes
        (if (or (eq? flag-key 'first-line-exceeds-limit?)
              (eq? flag-key 'first-line-truncated)
            ) ;or
          flag-val
          #f
        ) ;if
        (if (or (eq? flag-key 'last-line-partial?) (eq? flag-key 'last-line-truncated))
          flag-val
          #f
        ) ;if
      ) ;pi-trunc-result
    ) ;define

    (define (%finish-head-trunc collected by total-lines total-bytes)
      (let* ((out-lines (reverse collected))
             (out-str (string-join out-lines "\n"))
             (out-bytes (pi-byte-length out-str))
            ) ;
        (%trunc-result out-str
          #t
          by
          total-lines
          total-bytes
          (length out-lines)
          out-bytes
          'first-line-exceeds-limit?
          #f
        ) ;%trunc-result
      ) ;let*
    ) ;define

    (define (%truncate-head-loop lines max-lines max-bytes total-lines total-bytes)
      (let loop
        ((rest lines) (collected '()) (curr-bytes 0) (count 0))
        (cond
         ((or (null? rest) (>= count max-lines))
          (%finish-head-trunc collected
            (if (>= count max-lines) 'lines 'bytes)
            total-lines
            total-bytes
          ) ;%finish-head-trunc
         ) ;
         (else
           (let* ((line (car rest))
                  (line-bytes (+ (pi-byte-length line) (if (null? collected) 0 1)))
                 ) ;
             (if (> (+ curr-bytes line-bytes) max-bytes)
               (%finish-head-trunc collected 'bytes total-lines total-bytes)
               (loop (cdr rest) (cons line collected) (+ curr-bytes line-bytes) (+ count 1))
             ) ;if
           ) ;let*
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-truncate-head content . opts)
      (let* ((max-lines (if (pair? opts) (car opts) PI_DEFAULT_MAX_LINES))
             (max-bytes
               (if (and (pair? opts) (pair? (cdr opts))) (cadr opts) PI_DEFAULT_MAX_BYTES)
             ) ;max-bytes
             (total-bytes (pi-byte-length content))
             (lines (pi-split-lines content))
             (total-lines (length lines))
            ) ;
        (cond ((and (<= total-lines max-lines) (<= total-bytes max-bytes))
               (%trunc-result content
                 #f
                 #f
                 total-lines
                 total-bytes
                 total-lines
                 total-bytes
                 'first-line-exceeds-limit?
                 #f
               ) ;%trunc-result
              ) ;
              ((and (pair? lines) (> (pi-byte-length (car lines)) max-bytes))
               (%trunc-result ""
                 #t
                 'bytes
                 total-lines
                 total-bytes
                 0
                 0
                 'first-line-exceeds-limit?
                 #t
               ) ;%trunc-result
              ) ;
              (else (%truncate-head-loop lines max-lines max-bytes total-lines total-bytes))
        ) ;cond
      ) ;let*
    ) ;define

    (define (%truncate-tail-overflow line max-bytes total-lines total-bytes)
      (let* ((bv (string->byte-vector line))
             (len (bytevector-length bv))
             (start (max 0 (- len max-bytes)))
             (cut-start
               (let loop
                 ((i start))
                 (cond ((>= i len) len)
                       ((let ((b (bytevector-u8-ref bv i)))
                          (and (>= b 128) (<= b 191))
                        ) ;let
                        (loop (+ i 1))
                       ) ;
                       (else i)
                 ) ;cond
               ) ;let
             ) ;cut-start
             (sub-bv (bytevector-copy bv cut-start len))
             (sub-line (utf8-replace-invalid (byte-vector->string sub-bv)))
            ) ;
        (%trunc-result sub-line
          #t
          'bytes
          total-lines
          total-bytes
          1
          (pi-byte-length sub-line)
          'last-line-partial?
          #t
        ) ;%trunc-result
      ) ;let*
    ) ;define

    (define (%truncate-tail-loop lines max-lines max-bytes total-lines total-bytes)
      (let loop
        ((rev-lines (reverse lines)) (collected '()) (curr-bytes 0) (count 0))
        (cond
         ((or (null? rev-lines) (>= count max-lines))
          (let* ((out-str (string-join collected "\n")) (out-bytes (pi-byte-length out-str)))
            (%trunc-result out-str
              #t
              (if (>= count max-lines) 'lines 'bytes)
              total-lines
              total-bytes
              (length collected)
              out-bytes
              'last-line-partial?
              #f
            ) ;%trunc-result
          ) ;let*
         ) ;
         (else
           (let* ((line (car rev-lines))
                  (line-bytes (+ (pi-byte-length line) (if (null? collected) 0 1)))
                 ) ;
             (cond
              ((and (> (+ curr-bytes line-bytes) max-bytes) (null? collected))
               (%truncate-tail-overflow line max-bytes total-lines total-bytes)
              ) ;
              ((> (+ curr-bytes line-bytes) max-bytes)
               (let* ((out-str (string-join collected "\n")) (out-bytes (pi-byte-length out-str)))
                 (%trunc-result out-str
                   #t
                   'bytes
                   total-lines
                   total-bytes
                   (length collected)
                   out-bytes
                   'last-line-partial?
                   #f
                 ) ;%trunc-result
               ) ;let*
              ) ;
              (else (loop (cdr rev-lines)
                      (cons line collected)
                      (+ curr-bytes line-bytes)
                      (+ count 1)
                    ) ;loop
              ) ;else
             ) ;cond
           ) ;let*
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-truncate-tail content . opts)
      (let* ((max-lines (if (pair? opts) (car opts) PI_DEFAULT_MAX_LINES))
             (max-bytes
               (if (and (pair? opts) (pair? (cdr opts))) (cadr opts) PI_DEFAULT_MAX_BYTES)
             ) ;max-bytes
             (total-bytes (pi-byte-length content))
             (lines (pi-split-lines content))
             (total-lines (length lines))
            ) ;
        (if (and (<= total-lines max-lines) (<= total-bytes max-bytes))
          (%trunc-result content
            #f
            #f
            total-lines
            total-bytes
            total-lines
            total-bytes
            'last-line-partial?
            #f
          ) ;%trunc-result
          (%truncate-tail-loop lines max-lines max-bytes total-lines total-bytes)
        ) ;if
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
