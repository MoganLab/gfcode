;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 对齐上游 pi packages/coding-agent/src/utils/shell.ts 的 sanitizeBinaryOutput：
;; 清理命令输出中会导致显示错乱或宽度计算崩溃的字符。
;; 注意：本实现工作在字节层（与 (liii tui text-width core) 一致）。
(define-library (liii pi code utils shell)
  (export sanitize-binary-output sanitize-display-text)
  (import (scheme base)
    (liii base)
    (liii error)
    (liii unicode)
    (liii tui text-width core)
  ) ;import
  (begin

    (define (%bv-needs-clean? bv len)
      (let loop
        ((i 0))
        (if (>= i len)
          #f
          (let ((b (bytevector-u8-ref bv i)))
            (cond
             ((and (< b 32) (not (= b 9)) (not (= b 10)) (not (= b 13))) #t)
             ((and (= b 239)
                (< (+ i 2) len)
                (= (bytevector-u8-ref bv (+ i 1)) 191)
                (let ((c (bytevector-u8-ref bv (+ i 2))))
                  (and (>= c 185) (<= c 187))
                ) ;let
              ) ;and
              #t
             ) ;
             ((or (= b 127) (= b 27)) #t)
             ((and (= b 194)
                (< (+ i 1) len)
                (>= (bytevector-u8-ref bv (+ i 1)) 128)
                (<= (bytevector-u8-ref bv (+ i 1)) 159)
              ) ;and
              #t
             ) ;
             (else (loop (+ i 1)))
            ) ;cond
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (%copy-safe-escape-sequence! bv i len keep j)
      (let ((end (%match-ansi bv i len)))
        (cond (end (values end j))
              ((< (+ i 1) len)
               (let ((b (bytevector-u8-ref bv (+ i 1))))
                 (if (or (and (>= b 48) (<= b 63))
                       (and (>= b 32) (<= b 47))
                       (and (>= b 65) (<= b 80))
                       (memv b
                         '(82 83 84 90 99 102 103 104 105 106 107 108 109 110
                           113 114 115 116 117 121)
                       ) ;memv
                     ) ;or
                   (values (+ i 2) j)
                   (values (+ i 1) j)
                 ) ;if
               ) ;let
              ) ;
              (else (values (+ i 1) j))
        ) ;cond
      ) ;let
    ) ;define

    (define (%sanitize-binary-output str)
      (let* ((bv (string->byte-vector str))
             (len (bytevector-length bv))
             (keep (make-bytevector len 0))
            ) ;
        (let loop
          ((i 0) (j 0))
          (if (>= i len)
            (utf8-replace-invalid (byte-vector->string (if (= j len) keep (bytevector-copy keep 0 j)))
            ) ;utf8-replace-invalid
            (let ((b (bytevector-u8-ref bv i)))
              (cond
               ((= b 27)
                (let-values (((next next-j) (%copy-safe-escape-sequence! bv i len keep j)))
                  (loop next next-j)
                ) ;let-values
               ) ;
               ((or (= b 127) (and (< b 32) (not (= b 9)) (not (= b 10)) (not (= b 13))))
                (loop (+ i 1) j)
               ) ;
               ((and (= b 194)
                  (< (+ i 1) len)
                  (>= (bytevector-u8-ref bv (+ i 1)) 128)
                  (<= (bytevector-u8-ref bv (+ i 1)) 159)
                ) ;and
                (let ((end (%match-ansi bv i len)))
                  (if end (loop end j) (loop (+ i 2) j))
                ) ;let
               ) ;
               ((and (< (+ i 2) len)
                  (= b 239)
                  (= (bytevector-u8-ref bv (+ i 1)) 191)
                  (let ((c (bytevector-u8-ref bv (+ i 2))))
                    (and (>= c 185) (<= c 187))
                  ) ;let
                ) ;and
                (loop (+ i 3) j)
               ) ;
               (else (bytevector-u8-set! keep j b) (loop (+ i 1) (+ j 1)))
              ) ;cond
            ) ;let
          ) ;if
        ) ;let
      ) ;let*
    ) ;define

    (define (sanitize-display-text str)
      (sanitize-binary-output (strip-ansi str))
    ) ;define

    (define (sanitize-binary-output str)
      (unless (string? str)
        (type-error "sanitize-binary-output: str must be a string")
      ) ;unless
      (let* ((bv (string->byte-vector str)) (len (bytevector-length bv)))
        (if (%bv-needs-clean? bv len)
          (%sanitize-binary-output str)
          (utf8-replace-invalid str)
        ) ;if
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
