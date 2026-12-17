;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app interactive header)
  (export make-pi-header pi-header?)
  (import (scheme base)
    (liii format base)
    (liii format color)
    (liii path)
    (liii string)
    (liii sys)
    (srfi srfi-13)
    (liii tui component)
    (gfcode app version)
    (gfcode app interactive common)
  ) ;import
  (begin

    (define %self-source-file (library-file))

    (define (%dev-mode?)
      (and %self-source-file
        (catch #t
          (lambda ()
            (not (path-starts-with? (path %self-source-file)
                   (path-join (path-home) ".gf" "site-lisp")
                 ) ;path-starts-with?
            ) ;not
          ) ;lambda
          (lambda args #f)
        ) ;catch
      ) ;and
    ) ;define

    (define (%abbreviate-home dir)
      (let* ((posix (path-as-posix (path dir)))
             (home
               (catch #t (lambda () (path-as-posix (path-home))) (lambda args #f))
             ) ;home
            ) ;
        (if (and home (string-prefix? home posix))
          (let ((rest (substring posix (string-length home))))
            (if
              (or (string-null? rest)
                (and (> (string-length rest) 0) (char=? (string-ref rest 0) #\/))
              ) ;or
              (string-append "~" rest)
              posix
            ) ;if
          ) ;let
          posix
        ) ;if
      ) ;let*
    ) ;define

    (define (pi-header? obj)
      (and (component? obj)
        (let ((d (component-data obj)))
          (and (pair? d) (eq? (car d) 'pi-header))
        ) ;let
      ) ;and
    ) ;define

    (define %c-brand '(138 190 183))
    (define %c-dim '(126 136 142))
    (define %c-mid '(157 165 169))
    (define %c-logo-blue '(54 180 229))
    (define %c-logo-green '(147 213 11))
    (define %c-logo-red '(250 66 56))
    (define %c-silver '(192 192 192))

    (define (%fg c . parts)
      (show #f (apply as-true-color (cons c parts)))
    ) ;define

    (define (%fg-bold c . parts)
      (show #f (as-bold (apply as-true-color (cons c parts))))
    ) ;define

    (define %logo-w 15)
    (define %logo-grid (make-vector (* %logo-w 5) #f))
    (define (%logo-idx r c)
      (+ (* r %logo-w) c)
    ) ;define
    (define (%logo-put! r c ch col)
      (vector-set! %logo-grid (%logo-idx r c) (cons ch col))
    ) ;define
    (define (%logo-hbar r c0 len col)
      (let loop
        ((i 0))
        (unless (>= i len)
          (%logo-put! r (+ c0 i) "▄" col)
          (loop (+ i 1))
        ) ;unless
      ) ;let
    ) ;define

    (%logo-hbar 0 5 7 %c-silver)
    (%logo-hbar 1 2 7 %c-silver)
    (%logo-hbar 2 0 11 %c-silver)
    (%logo-put! 2 11 "▖" %c-silver)
    (%logo-hbar 3 2 7 %c-silver)
    (%logo-hbar 4 5 7 %c-silver)
    (%logo-put! 1 10 "▄" %c-logo-blue)
    (%logo-put! 2 12 "▗" %c-logo-green)
    (%logo-put! 2 13 "▖" %c-logo-green)
    (%logo-put! 3 10 "▄" %c-logo-red)

    (define (%logo-cell r c)
      (or (vector-ref %logo-grid (%logo-idx r c)) (cons " " #f))
    ) ;define

    (define (%logo-row r)
      (let loop
        ((c 0) (acc ""))
        (if (>= c %logo-w)
          acc
          (let* ((cl (%logo-cell r c)) (ch (car cl)) (col (cdr cl)))
            (loop (+ c 1) (string-append acc (if col (%fg col ch) ch)))
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (%header-lines version dev-suffix)
      (let* ((dot (%fg %c-mid " · "))
             (line1 (string-append " "
                      (%fg-bold %c-brand "gfcode")
                      (%fg %c-dim " v" version)
                      (or dev-suffix "")
                    ) ;string-append
             ) ;line1
             (line2 (string-append " "
                      (%fg %c-dim "escape")
                      (%fg %c-mid " interrupt")
                      dot
                      (%fg %c-dim "ctrl+c/ctrl+d")
                      (%fg %c-mid " clear/exit")
                      dot
                      (%fg %c-dim "ctrl+z")
                      (%fg %c-mid " undo")
                      dot
                      (%fg %c-dim "/")
                      (%fg %c-mid " commands")
                      dot
                      (%fg %c-dim "!")
                      (%fg %c-mid " bash")
                    ) ;string-append
             ) ;line2
             (line4 (%fg %c-dim
                      " gfcode can explain its own features and look up its docs. Ask it how to use or extend it."
                    ) ;%fg
             ) ;line4
             (texts (list "" line1 line2 "" line4))
            ) ;
        (let loop
          ((r 0) (acc '()))
          (if (>= r 5)
            (reverse (cons "" acc))
            (loop (+ r 1) (cons (string-append (%logo-row r) (list-ref texts r)) acc))
          ) ;if
        ) ;let
      ) ;let*
    ) ;define

    (define (%dev-suffix)
      (if (%dev-mode?)
        (let ((root (pi-code-root)))
          (and root (%fg %c-dim " (" (%abbreviate-home root) ")"))
        ) ;let
        #f
      ) ;if
    ) ;define

    (define (make-pi-header . args)
      (let* ((version (%keyword-value :version args (pi-version)))
             (lines (%header-lines version (%dev-suffix)))
             (comp (make-component :render (lambda (self width) lines)))
            ) ;
        (component-data-set! comp (list 'pi-header version))
        comp
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
