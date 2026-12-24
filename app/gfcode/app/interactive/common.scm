;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app interactive common)
  (export %keyword-value detect-git-branch detect-git-dir make-branch-watcher
    stop-branch-watcher! git-branch-from-head-file
  ) ;export
  (import (scheme base) (liii string) (liii path) (liii fs-watch))
  (begin

    (define (%git-dir-at dir)
      (let ((dot-git (path-join dir ".git")))
        (cond ((path-dir? dot-git) (path->string dot-git))
              ((path-file? dot-git)
               (let* ((text (path-read-text (path->string dot-git)))
                      (first-line
                        (if (string? text) (string-trim-both (car (string-split text "\n"))) "")
                      ) ;first-line
                     ) ;
                 (if (string-starts? first-line "gitdir:")
                   (let ((p (string-trim-both (substring first-line 7 (string-length first-line)))))
                     (if (string-null? p)
                       #f
                       (path->string (if (path-absolute? (path p)) (path p) (path-join dir p)))
                     ) ;if
                   ) ;let
                   #f
                 ) ;if
               ) ;let*
              ) ;
              (else #f)
        ) ;cond
      ) ;let
    ) ;define

    (define (%find-git-dir-upward)
      (let loop
        ((dir (path-cwd)))
        (or (%git-dir-at dir)
          (let ((parent (path-parent dir)))
            (if (string=? (path->string parent) (path->string dir)) #f (loop parent))
          ) ;let
        ) ;or
      ) ;let
    ) ;define

    (define (detect-git-branch)
      (catch #t
        (lambda ()
          (let ((git-dir (%find-git-dir-upward)))
            (and git-dir (git-branch-from-head-file git-dir))
          ) ;let
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    (define (detect-git-dir)
      (catch #t (lambda () (%find-git-dir-upward)) (lambda args #f))
    ) ;define

    (define (git-branch-from-head-file git-dir)
      (catch #t
        (lambda ()
          (let* ((text (path-read-text (string-append git-dir "/HEAD")))
                 (lines (if (string? text) (string-split text "\n") '()))
                 (line (if (pair? lines) (string-trim-both (car lines)) ""))
                ) ;
            (if (string-starts? line "ref: refs/heads/")
              (let ((b (string-trim-both (substring line 16 (string-length line)))))
                (if (string-null? b) #f b)
              ) ;let
              #f
            ) ;if
          ) ;let*
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    (define %branch-watch-callback
      (lambda (ctx ev)
        (let ((ch (car ctx)) (git-dir (cadr ctx)))
          (let ((ends-head?
                  (lambda (s)
                    (and (string? s)
                      (>= (string-length s) 4)
                      (string=? "HEAD" (substring s (- (string-length s) 4) (string-length s)))
                    ) ;and
                  ) ;lambda
                ) ;ends-head?
               ) ;
            (let ((p (fs-event-path ev)) (d (fs-event-dest-path ev)))
              (when (or (string=? p git-dir) (ends-head? p) (ends-head? d))
                (chan-send! ch (list 'branch_changed git-dir) 5000)
              ) ;when
            ) ;let
          ) ;let
        ) ;let
      ) ;lambda
    ) ;define

    (define (make-branch-watcher ch git-dir)
      (catch #t
        (lambda ()
          (if (and (string? git-dir) (not (string-null? git-dir)))
            (let* ((obs (make-fs-observer))
                   (handler (make-fs-event-handler
                              :on-modified %branch-watch-callback
                              :on-created  %branch-watch-callback
                              :on-deleted  %branch-watch-callback
                              :on-moved    %branch-watch-callback
                            ) ;make-fs-event-handler
                   ) ;handler
                  ) ;
              (fs-observer-schedule! obs handler git-dir :context (list ch git-dir))
              (fs-observer-start! obs)
              obs
            ) ;let*
            #f
          ) ;if
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    (define (stop-branch-watcher! obs)
      (catch #t
        (lambda ()
          (if (and obs (fs-observer? obs)) (begin (fs-observer-stop! obs) #t) #f)
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    (define (%keyword-value key opts default)
      (let loop
        ((rest opts))
        (cond ((null? rest) default)
              ((and (pair? (cdr rest)) (eq? (car rest) key)) (cadr rest))
              ((null? (cdr rest)) default)
              (else (loop (cddr rest)))
        ) ;cond
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
